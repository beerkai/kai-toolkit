import Foundation

public enum FFmpegCommand {
    /// Tam argüman listesi (çalıştırılabilir dosya adı hariç). Shell kullanılmaz; her öğe ayrı argv.
    public static func arguments(input: String, output: String, preset: TranscodePreset) -> [String] {
        var args = ["-hide_banner", "-nostdin", "-y", "-i", input]
        args += preset.ffmpegArguments ?? []
        args += ["-progress", "pipe:1", "-nostats", output]
        return args
    }
}

/// `-progress pipe:1` çıktısını (anahtar=değer satırları) okur.
public struct FFmpegProgressParser {
    public private(set) var outTimeSeconds: Double = 0
    public private(set) var speed: Double?
    public private(set) var finished = false
    public let durationSeconds: Double

    public init(durationSeconds: Double) {
        self.durationSeconds = durationSeconds
    }

    /// 0...1, süre bilinmiyorsa nil.
    public var fraction: Double? {
        if finished { return 1 }
        guard durationSeconds > 0 else { return nil }
        return min(1, max(0, outTimeSeconds / durationSeconds))
    }

    public mutating func consume(line raw: String) {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let eq = line.firstIndex(of: "=") else { return }
        let key = String(line[..<eq])
        let value = String(line[line.index(after: eq)...])
        switch key {
        case "out_time_us", "out_time_ms":
            // FFmpeg'de out_time_ms da mikro saniyedir (tarihsel hata).
            if let us = Double(value) { outTimeSeconds = us / 1_000_000 }
        case "out_time":
            if let s = FFmpegProgressParser.parseClock(value) { outTimeSeconds = s }
        case "speed":
            speed = Double(value.replacingOccurrences(of: "x", with: "").trimmingCharacters(in: .whitespaces))
        case "progress":
            if value == "end" { finished = true }
        default:
            break
        }
    }

    /// "00:01:02.500000" → 62.5
    static func parseClock(_ s: String) -> Double? {
        let parts = s.split(separator: ":")
        guard parts.count == 3, let h = Double(parts[0]), let m = Double(parts[1]), let sec = Double(parts[2]) else { return nil }
        return h * 3600 + m * 60 + sec
    }
}
