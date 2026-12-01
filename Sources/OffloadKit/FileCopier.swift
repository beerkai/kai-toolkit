import Foundation
import KaiCore
#if canImport(Darwin)
import Darwin
#endif

/// Tek dosyayı kaynaktan bir kez okuyup tüm hedeflere yazar; okurken xxHash64 hesaplar.
/// Hedefe önce `.kaipart` uzantılı geçici adla yazılır, doğrulanınca gerçek ada taşınır.
/// Böylece yarım kalmış bir kopya asla "tamamlanmış" görünmez.
public struct FileCopier {
    public static let chunkSize = 8 * 1024 * 1024
    public static let partialExtension = "kaipart"

    /// Geri okuma doğrulamasından hemen önce çağrılır; argüman `.kaipart` yoludur.
    /// Yalnızca testler bozulma senaryosu için set eder. Üretimde nil kalır.
    public static var afterWriteForTesting: ((URL) -> Void)?

    public enum CopyError: LocalizedError {
        case cannotOpenSource(String)
        case cannotCreate(String)
        case cancelled

        public var errorDescription: String? {
            switch self {
            case .cannotOpenSource(let p): return "Kaynak açılamadı: \(p)"
            case .cannotCreate(let p): return "Hedef oluşturulamadı: \(p)"
            case .cancelled: return "İptal edildi"
            }
        }
    }

    /// - progress: o ana kadar okunan bayt (bu dosya için).
    /// - returns: kaynak hash'i (hex) ve hedef başına sonuç.
    public static func copy(source: URL, destinations: [URL], verifyByReadBack: Bool,
                            progress: (Int64) -> Void) throws -> (String, [URL: FileVerification]) {
        guard let input = FileHandle(forReadingAtPath: source.path) else {
            throw CopyError.cannotOpenSource(source.path)
        }
        defer { try? input.close() }
        disableCache(input)

        let fm = FileManager.default
        var outputs: [(final: URL, part: URL, handle: FileHandle)] = []
        var results: [URL: FileVerification] = [:]
        for dest in destinations {
            let part = dest.appendingPathExtension(partialExtension)
            do {
                try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fm.fileExists(atPath: part.path) { try fm.removeItem(at: part) }
                guard fm.createFile(atPath: part.path, contents: nil),
                      let h = FileHandle(forWritingAtPath: part.path) else {
                    throw CopyError.cannotCreate(part.path)
                }
                outputs.append((dest, part, h))
            } catch {
                results[dest] = .failed(error.localizedDescription)
            }
        }

        var hasher = XXH64()
        var readTotal: Int64 = 0
        var writeFailed: [URL: String] = [:]
        do {
            while true {
                if Task.isCancelled { throw CopyError.cancelled }
                let chunk = try autoreleasepool { try input.read(upToCount: chunkSize) } ?? Data()
                if chunk.isEmpty { break }
                hasher.update(chunk)
                readTotal += Int64(chunk.count)
                for o in outputs where writeFailed[o.final] == nil {
                    do { try o.handle.write(contentsOf: chunk) } catch { writeFailed[o.final] = error.localizedDescription }
                }
                progress(readTotal)
            }
        } catch {
            for o in outputs {
                try? o.handle.close()
                try? fm.removeItem(at: o.part)
            }
            throw error
        }

        let sourceHash = hasher.hexDigest()
        let attrs = try? fm.attributesOfItem(atPath: source.path)
        let modDate = attrs?[.modificationDate] as? Date

        for o in outputs {
            do {
                try o.handle.synchronize()
                try o.handle.close()
            } catch {
                writeFailed[o.final] = writeFailed[o.final] ?? error.localizedDescription
            }
            if let message = writeFailed[o.final] {
                results[o.final] = .failed(message)
                try? fm.removeItem(at: o.part)
                continue
            }
            FileCopier.afterWriteForTesting?(o.part)
            if verifyByReadBack {
                do {
                    let readBack = try hashFile(o.part)
                    if readBack != sourceHash {
                        results[o.final] = .mismatch(expected: sourceHash, actual: readBack)
                        continue // .kaipart bırakılır: inceleme için.
                    }
                } catch {
                    results[o.final] = .failed(error.localizedDescription)
                    continue
                }
            }
            do {
                if fm.fileExists(atPath: o.final.path) { try fm.removeItem(at: o.final) }
                try fm.moveItem(at: o.part, to: o.final)
                if let modDate { try? fm.setAttributes([.modificationDate: modDate], ofItemAtPath: o.final.path) }
                results[o.final] = .verified
            } catch {
                results[o.final] = .failed(error.localizedDescription)
            }
        }
        return (sourceHash, results)
    }

    /// Diskten okuyarak xxHash64 (önbellek kapalı → gerçekten diskteki veri okunur).
    public static func hashFile(_ url: URL) throws -> String {
        guard let h = FileHandle(forReadingAtPath: url.path) else { throw CopyError.cannotOpenSource(url.path) }
        defer { try? h.close() }
        disableCache(h)
        var hasher = XXH64()
        while true {
            if Task.isCancelled { throw CopyError.cancelled }
            let chunk = try autoreleasepool { try h.read(upToCount: chunkSize) } ?? Data()
            if chunk.isEmpty { break }
            hasher.update(chunk)
        }
        return hasher.hexDigest()
    }

    private static func disableCache(_ handle: FileHandle) {
        #if canImport(Darwin)
        _ = fcntl(handle.fileDescriptor, F_NOCACHE, 1)
        #endif
    }
}

#if !canImport(ObjectiveC)
@inline(__always) func autoreleasepool<T>(invoking body: () throws -> T) rethrows -> T { try body() }
#endif
