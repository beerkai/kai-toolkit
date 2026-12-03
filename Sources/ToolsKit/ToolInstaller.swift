import Foundation
import CryptoKit
import KaiCore

/// Harici araçların yeri: ~/Library/Application Support/KaiToolkit/Tools
public enum ToolLocator {
    public static var toolsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("KaiToolkit/Tools", isDirectory: true)
    }

    /// Önce Kai Toolkit'in indirdiği, sonra sistemde kurulu olan (Homebrew vb.).
    public static func find(_ name: String) -> URL? {
        let fm = FileManager.default
        let own = toolsDirectory.appendingPathComponent(name)
        if fm.isExecutableFile(atPath: own.path) { return own }
        for dir in ToolManifest.systemSearchPaths {
            let p = URL(fileURLWithPath: dir).appendingPathComponent(name)
            if fm.isExecutableFile(atPath: p.path) { return p }
        }
        return nil
    }

    public static var ffmpeg: URL? { find("ffmpeg") }
    public static var ffprobe: URL? { find("ffprobe") }

    public static var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }
}

/// Kullanıcı onayıyla aracı indirir, SHA-256 doğrular, açar ve Tools klasörüne koyar.
/// Doğrulama başarısızsa hiçbir şey kurulmaz.
public enum ToolInstaller {
    public enum InstallError: LocalizedError {
        case unsupportedArchitecture
        case download(String)
        case hashMismatch(expected: String, actual: String)
        case unzip(String)
        case executableMissing(String)

        public var errorDescription: String? {
            switch self {
            case .unsupportedArchitecture: return "Bu indirme bu Mac'in işlemcisine uygun değil."
            case .download(let m): return "İndirme başarısız: \(m)"
            case .hashMismatch: return "İndirilen dosyanın doğrulaması tutmadı; güvenlik için kurulmadı."
            case .unzip(let m): return "Arşiv açılamadı: \(m)"
            case .executableMissing(let n): return "\(n) arşivde bulunamadı."
            }
        }
    }

    public static func install(_ spec: ToolSpec, progress: ((Double) -> Void)? = nil) async throws -> URL {
        if spec.architecture == "arm64" && !ToolLocator.isAppleSilicon { throw InstallError.unsupportedArchitecture }
        guard let url = URL(string: spec.url) else { throw InstallError.download("geçersiz adres") }

        let downloader = DownloadProgressSession { fraction in
            progress?(fraction * 0.85)
        }
        let tempFile: URL
        do {
            tempFile = try await downloader.download(url)
        } catch let error as InstallError {
            throw error
        } catch {
            throw InstallError.download(error.localizedDescription)
        }
        defer { try? FileManager.default.removeItem(at: tempFile) }
        progress?(0.9)

        let actual = try sha256(of: tempFile)
        guard actual == spec.sha256.lowercased() else {
            throw InstallError.hashMismatch(expected: spec.sha256, actual: actual)
        }

        let fm = FileManager.default
        let staging = fm.temporaryDirectory.appendingPathComponent("kai-tool-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", tempFile.path, staging.path]
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw InstallError.unzip("ditto \(ditto.terminationStatus)") }

        guard let found = findExecutable(named: spec.executableName, in: staging) else {
            throw InstallError.executableMissing(spec.executableName)
        }
        try fm.createDirectory(at: ToolLocator.toolsDirectory, withIntermediateDirectories: true)
        let dest = ToolLocator.toolsDirectory.appendingPathComponent(spec.executableName)
        if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
        try fm.moveItem(at: found, to: dest)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dest.path)
        removeQuarantine(dest)
        progress?(1)
        return dest
    }

    /// DMG'yi doğrular, salt okunur bağlar, `.app` paketini Tools klasörüne kopyalar, sonra ayırır.
    public static func installDiskImage(_ spec: DiskImageSpec, progress: ((Double) -> Void)? = nil) async throws -> URL {
        if spec.architecture == "arm64" && !ToolLocator.isAppleSilicon { throw InstallError.unsupportedArchitecture }
        if spec.architecture == "x86_64" && ToolLocator.isAppleSilicon { throw InstallError.unsupportedArchitecture }
        guard let url = URL(string: spec.url) else { throw InstallError.download("geçersiz adres") }
        let downloader = DownloadProgressSession { fraction in progress?(fraction * 0.85) }
        let tempFile = try await downloader.download(url)
        defer { try? FileManager.default.removeItem(at: tempFile) }
        let actual = try sha256(of: tempFile)
        guard actual == spec.sha256.lowercased() else {
            throw InstallError.hashMismatch(expected: spec.sha256, actual: actual)
        }
        progress?(0.9)
        let mount = try mountImage(tempFile)
        defer { detachImage(mount) }
        let app = mount.appendingPathComponent(spec.bundleName)
        guard FileManager.default.fileExists(atPath: app.path) else {
            throw InstallError.executableMissing(spec.bundleName)
        }
        try FileManager.default.createDirectory(at: ToolLocator.toolsDirectory, withIntermediateDirectories: true)
        let dest = ToolLocator.toolsDirectory.appendingPathComponent(spec.bundleName)
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.copyItem(at: app, to: dest)
        removeQuarantine(dest)
        progress?(1)
        return dest
    }

    public static func removeInstalled(named name: String) throws {
        let url = ToolLocator.toolsDirectory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let own = ToolLocator.toolsDirectory.path
        guard url.path.hasPrefix(own) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private static func mountImage(_ dmg: URL) throws -> URL {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = ["attach", "-nobrowse", "-readonly", "-plist", dmg.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard process.terminationStatus == 0,
              let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw InstallError.unzip("DMG bağlanamadı")
        }
        for entity in entities {
            if let point = entity["mount-point"] as? String { return URL(fileURLWithPath: point, isDirectory: true) }
        }
        throw InstallError.unzip("DMG bağlama noktası yok")
    }

    private static func detachImage(_ mount: URL) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        process.arguments = ["detach", mount.path, "-quiet"]
        try? process.run()
        process.waitUntilExit()
    }

    static func sha256(of url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try h.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func findExecutable(named name: String, in dir: URL) -> URL? {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { return nil }
        for case let u as URL in e where u.lastPathComponent == name { return u }
        return nil
    }

    /// İndirme bayt ilerlemesini `URLSessionDownloadDelegate` ile bildirir.
    final class DownloadProgressSession: NSObject, URLSessionDownloadDelegate {
        private let onProgress: (Double) -> Void
        private var continuation: CheckedContinuation<URL, Error>?
        private var storedFile: URL?
        private var storedError: Error?
        private lazy var session: URLSession = URLSession(configuration: .default, delegate: self, delegateQueue: nil)

        init(onProgress: @escaping (Double) -> Void) {
            self.onProgress = onProgress
        }

        func download(_ url: URL) async throws -> URL {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                self.session.downloadTask(with: url).resume()
            }
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                        didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                        totalBytesExpectedToWrite: Int64) {
            guard totalBytesExpectedToWrite > 0 else { return }
            onProgress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
        }

        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent("kai-dl-\(UUID().uuidString)")
            do {
                try FileManager.default.moveItem(at: location, to: dest)
                storedFile = dest
            } catch {
                storedError = error
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            session.finishTasksAndInvalidate()
            if let error {
                continuation?.resume(throwing: error)
            } else if let http = task.response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                continuation?.resume(throwing: ToolInstaller.InstallError.download("HTTP \(http.statusCode)"))
            } else if let storedError {
                continuation?.resume(throwing: storedError)
            } else if let storedFile {
                continuation?.resume(returning: storedFile)
            } else {
                continuation?.resume(throwing: ToolInstaller.InstallError.download("dosya yok"))
            }
            continuation = nil
        }
    }

    /// URLSession indirmeleri genelde karantina almaz; yine de temizle (yalnızca kendi indirdiğimiz dosya).
    static func removeQuarantine(_ url: URL) {
        _ = url.withUnsafeFileSystemRepresentation { path in
            removexattr(path!, "com.apple.quarantine", 0)
        }
    }
}
