import Foundation
import KaiCore

public struct OffloadProgress: Sendable {
    public var fileIndex: Int
    public var fileCount: Int
    public var currentFile: String
    public var bytesDone: Int64
    public var bytesTotal: Int64
    /// MB/s, ilk saniyelerde nil.
    public var throughput: Double?
    /// Bu ana kadar doğrulanan dosya sayısı.
    public var verifiedCount: Int
    /// Bu ana kadar sorunlu dosya sayısı.
    public var problemCount: Int

    public var fraction: Double { bytesTotal > 0 ? Double(bytesDone) / Double(bytesTotal) : 0 }
}

public enum OffloadError: LocalizedError {
    case sourceMissing
    case noDestinations
    case destinationInsideSource(String)
    case notEnoughSpace([String])
    case emptySource

    public var errorDescription: String? {
        switch self {
        case .sourceMissing: return "Kaynak bulunamadı."
        case .noDestinations: return "En az bir hedef seç."
        case .destinationInsideSource(let p): return "Hedef, kaynağın içinde olamaz: \(p)"
        case .notEnoughSpace(let list): return "Yetersiz alan: " + list.joined(separator: ", ")
        case .emptySource: return "Kaynakta kopyalanacak dosya yok."
        }
    }
}

/// Kart yedekleme işini baştan sona yürütür. UI'dan bağımsızdır; `run` iptal edilebilir bir Task içinde çağrılır.
public final class OffloadEngine {
    public let source: URL
    public let destinationRoots: [URL]
    public let settings: OffloadSettings
    public let appVersion: String

    public init(source: URL, destinationRoots: [URL], settings: OffloadSettings, appVersion: String) {
        self.source = source
        self.destinationRoots = destinationRoots
        self.settings = settings
        self.appVersion = appVersion
    }

    /// Kaynaktaki dosyaları listeler (yok sayılanlar hariç), göreli yola göre sıralı.
    public static func scan(_ root: URL) throws -> [OffloadFile] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: []) else {
            throw OffloadError.sourceMissing
        }
        let rootPath = root.standardizedFileURL.path
        var files: [OffloadFile] = []
        for case let url as URL in e {
            let values = try url.resourceValues(forKeys: Set(keys))
            guard values.isRegularFile == true else { continue }
            var rel = url.standardizedFileURL.path
            if rel.hasPrefix(rootPath) { rel.removeFirst(rootPath.count) }
            while rel.hasPrefix("/") { rel.removeFirst() }
            if OffloadFilter.isIgnored(relativePath: rel) { continue }
            files.append(OffloadFile(relativePath: rel, size: Int64(values.fileSize ?? 0),
                                     modificationDate: values.contentModificationDate))
        }
        return files.sorted { $0.relativePath < $1.relativePath }
    }

    public static func freeSpace(at url: URL) -> Int64? {
        let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        if let important = v?.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
        return v?.volumeAvailableCapacity.map(Int64.init)
    }

    public func run(progress: @escaping (OffloadProgress) -> Void) async throws -> OffloadReport {
        let started = Date()
        guard FileManager.default.fileExists(atPath: source.path) else { throw OffloadError.sourceMissing }
        guard !destinationRoots.isEmpty else { throw OffloadError.noDestinations }
        let srcPath = source.standardizedFileURL.path + "/"
        for d in destinationRoots where (d.standardizedFileURL.path + "/").hasPrefix(srcPath) {
            throw OffloadError.destinationInsideSource(d.path)
        }

        let files = try OffloadEngine.scan(source)
        guard !files.isEmpty else { throw OffloadError.emptySource }
        let total = files.reduce(Int64(0)) { $0 + $1.size }

        var free: [String: Int64] = [:]
        for d in destinationRoots { free[d.path] = OffloadEngine.freeSpace(at: d) ?? Int64.max }
        let short = OffloadPlanner.insufficientSpace(totalBytes: total, freeBytesByDestination: free)
        if !short.isEmpty { throw OffloadError.notEnoughSpace(short) }

        let sub = OffloadPlanner.destinationSubfolder(settings: settings, date: started)
        let targets = destinationRoots.map { $0.appendingPathComponent(sub, isDirectory: true) }

        var results: [OffloadFileResult] = []
        var done: Int64 = 0
        var verified = 0
        var problems = 0
        func emit(index: Int, name: String, doneNow: Int64) {
            let elapsed = Date().timeIntervalSince(started)
            progress(OffloadProgress(fileIndex: index, fileCount: files.count, currentFile: name,
                                     bytesDone: doneNow, bytesTotal: total,
                                     throughput: elapsed > 2 ? Double(doneNow) / 1_000_000 / elapsed : nil,
                                     verifiedCount: verified, problemCount: problems))
        }
        for (i, file) in files.enumerated() {
            try Task.checkCancellation()
            let src = source.appendingPathComponent(file.relativePath)
            let dests = targets.map { $0.appendingPathComponent(file.relativePath) }
            let base = done
            do {
                let (hash, perDest) = try FileCopier.copy(source: src, destinations: dests,
                                                          verifyByReadBack: settings.verifyByReadBack) { bytes in
                    emit(index: i, name: file.relativePath, doneNow: base + bytes)
                }
                var byRoot: [String: FileVerification] = [:]
                for (j, d) in dests.enumerated() { byRoot[targets[j].path] = perDest[d] ?? .failed("sonuç yok") }
                let item = OffloadFileResult(file: file, sourceHash: hash, destinations: byRoot)
                results.append(item)
                if item.isOK { verified += 1 } else { problems += 1 }
            } catch FileCopier.CopyError.cancelled {
                throw CancellationError()
            } catch {
                var byRoot: [String: FileVerification] = [:]
                for t in targets { byRoot[t.path] = .failed(error.localizedDescription) }
                results.append(OffloadFileResult(file: file, sourceHash: nil, destinations: byRoot))
                problems += 1
            }
            done += file.size
            emit(index: i, name: file.relativePath, doneNow: done)
        }

        let report = OffloadReport(settings: settings, sourceRoot: source.path,
                                   destinationRoots: targets.map(\.path),
                                   startedAt: started, finishedAt: Date(), results: results)
        writeReports(report, to: targets)
        return report
    }

    /// Her hedefe: rapor .txt, .csv ve (açıksa) ascmhl/ altına .mhl
    func writeReports(_ report: OffloadReport, to targets: [URL]) {
        let fm = FileManager.default
        let stamp = MHLWriter.isoFormatter().string(from: report.finishedAt).replacingOccurrences(of: ":", with: "")
        for t in targets {
            try? fm.createDirectory(at: t, withIntermediateDirectories: true)
            let base = "KaiOffload_\(FileNameSanitizer.sanitize(settings.cardLabel))_\(stamp)"
            try? report.plainTextSummary().write(to: t.appendingPathComponent(base + ".txt"), atomically: true, encoding: .utf8)
            try? report.csv().write(to: t.appendingPathComponent(base + ".csv"), atomically: true, encoding: .utf8)

            guard settings.writeMHL else { continue }
            let entries = report.results.compactMap { r -> MHLWriter.Entry? in
                guard let h = r.sourceHash, r.destinations[t.path]?.isOK == true else { return nil }
                return MHLWriter.Entry(relativePath: r.file.relativePath, size: r.file.size,
                                       modificationDate: r.file.modificationDate, xxh64: h)
            }
            let mhlDir = t.appendingPathComponent("ascmhl", isDirectory: true)
            try? fm.createDirectory(at: mhlDir, withIntermediateDirectories: true)
            let existing = (try? fm.contentsOfDirectory(atPath: mhlDir.path))?.filter { $0.hasSuffix(".mhl") }.count ?? 0
            let name = MHLWriter.fileName(generation: existing + 1, folderName: t.lastPathComponent, date: report.finishedAt)
            let xml = MHLWriter.xml(entries: entries,
                                    creator: .init(toolVersion: appVersion, hostName: ProcessInfo.processInfo.hostName),
                                    date: report.finishedAt, ignorePatterns: OffloadFilter.ignorePatterns())
            try? xml.write(to: mhlDir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }
}
