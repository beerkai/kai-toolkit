import Foundation
import KaiCore

/// FFmpeg'i alt süreç olarak çalıştırır; `-progress pipe:1` ile ilerlemeyi okur. İptal edilebilir.
public enum FFmpegRunner {
    public enum RunError: LocalizedError {
        case notInstalled
        case failed(code: Int32, log: String)
        case cancelled

        public var errorDescription: String? {
            switch self {
            case .notInstalled: return "FFmpeg kurulu değil."
            case .failed(let code, let log): return "FFmpeg hata verdi (\(code)).\n\(log)"
            case .cancelled: return "İptal edildi"
            }
        }
    }

    public static func run(input: URL, output: URL, preset: TranscodePreset, durationSeconds: Double,
                           progress: @escaping (Double?) -> Void) async throws {
        guard let ffmpeg = ToolLocator.ffmpeg else { throw RunError.notInstalled }
        let process = Process()
        process.executableURL = ffmpeg
        process.arguments = FFmpegCommand.arguments(input: input.path, output: output.path, preset: preset)
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err

        let parserBox = ParserBox(FFmpegProgressParser(durationSeconds: durationSeconds))
        out.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            let fraction = parserBox.consume(text)
            progress(fraction)
        }
        let logBox = LogBox()
        err.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if !data.isEmpty { logBox.append(data) }
        }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                process.terminationHandler = { _ in c.resume() }
                do { try process.run() } catch { c.resume(throwing: error) }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }

        out.fileHandleForReading.readabilityHandler = nil
        err.fileHandleForReading.readabilityHandler = nil

        if Task.isCancelled || process.terminationReason == .uncaughtSignal {
            try? FileManager.default.removeItem(at: output)
            throw RunError.cancelled
        }
        guard process.terminationStatus == 0 else {
            try? FileManager.default.removeItem(at: output)
            throw RunError.failed(code: process.terminationStatus, log: logBox.tail(lines: 12))
        }
        progress(1)
    }
}

/// readabilityHandler arka plan kuyruğunda çalışır; durum kilitle korunur.
final class ParserBox: @unchecked Sendable {
    private var parser: FFmpegProgressParser
    private var pending = ""
    private let lock = NSLock()

    init(_ parser: FFmpegProgressParser) { self.parser = parser }

    func consume(_ text: String) -> Double? {
        lock.lock(); defer { lock.unlock() }
        pending += text
        var lines = pending.components(separatedBy: "\n")
        pending = lines.removeLast()
        for line in lines { parser.consume(line: line) }
        return parser.fraction
    }
}

final class LogBox: @unchecked Sendable {
    private var data = Data()
    private let lock = NSLock()

    func append(_ d: Data) {
        lock.lock(); defer { lock.unlock() }
        data.append(d)
        if data.count > 256_000 { data = data.suffix(128_000) }
    }

    func tail(lines n: Int) -> String {
        lock.lock(); defer { lock.unlock() }
        let text = String(decoding: data, as: UTF8.self)
        return text.split(separator: "\n").suffix(n).joined(separator: "\n")
    }
}
