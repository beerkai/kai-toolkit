import Foundation
import KaiCore

public enum LibreOfficeLocator {
    public static var installedApp: URL? {
        let own = ToolLocator.toolsDirectory.appendingPathComponent("LibreOffice.app")
        if FileManager.default.fileExists(atPath: own.path) { return own }
        let system = URL(fileURLWithPath: "/Applications/LibreOffice.app")
        if FileManager.default.fileExists(atPath: system.path) { return system }
        return nil
    }

    public static var soffice: URL? {
        guard let app = installedApp else { return nil }
        let bin = app.appendingPathComponent("Contents/MacOS/soffice")
        return FileManager.default.isExecutableFile(atPath: bin.path) ? bin : nil
    }

    public static var isOwnCopy: Bool {
        guard let app = installedApp else { return false }
        return app.path.hasPrefix(ToolLocator.toolsDirectory.path)
    }

    public static func version() -> String? {
        guard let soffice else { return nil }
        let process = Process()
        process.executableURL = soffice
        process.arguments = ["--version"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do { try process.run() } catch { return nil }
        process.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

public enum LibreOfficeRunner {
    public enum RunError: LocalizedError {
        case missing
        case failed(Int32)

        public var errorDescription: String? {
            switch self {
            case .missing: return "LibreOffice kurulu değil."
            case .failed(let code): return "LibreOffice dönüşümü başarısız oldu (\(code)). Kaynak duruyor."
            }
        }
    }

    /// `soffice --headless --convert-to`. Çıktı adı çakışırsa taşınır; kaynak silinmez.
    public static func convert(input: URL, output: URL) throws {
        guard let soffice = LibreOfficeLocator.soffice else { throw RunError.missing }
        let format = output.pathExtension.lowercased()
        let outdir = output.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: outdir, withIntermediateDirectories: true)
        let profile = FileManager.default.temporaryDirectory.appendingPathComponent("kai-lo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: profile) }

        let process = Process()
        process.executableURL = soffice
        process.arguments = [
            "--headless", "--norestore", "--nolockcheck",
            "-env:UserInstallation=file://\(profile.path)",
            "--convert-to", format,
            "--outdir", outdir.path,
            input.path
        ]
        try process.run()
        process.waitUntilExit()
        let produced = outdir.appendingPathComponent(input.deletingPathExtension().lastPathComponent).appendingPathExtension(format)
        if produced.path != output.path, FileManager.default.fileExists(atPath: produced.path) {
            if FileManager.default.fileExists(atPath: output.path) { try? FileManager.default.removeItem(at: output) }
            try FileManager.default.moveItem(at: produced, to: output)
        }
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: output.path) else {
            try? FileManager.default.removeItem(at: output)
            throw RunError.failed(process.terminationStatus)
        }
    }
}
