import Foundation

public enum LocaleNumber {
    /// Türkçe ondalık (virgül). `String(format:)` koşucunun dilini kullandığı için
    /// POSIX ile yazılıp nokta virgüle çevrilir; CI'da da "1,2" kalır.
    public static func string(_ value: Double, fractionDigits: Int = 1) -> String {
        let posix: String
        switch fractionDigits {
        case 0:
            posix = String(format: "%.0f", locale: Locale(identifier: "en_US_POSIX"), value)
        case 2:
            posix = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
        default:
            posix = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        return posix.replacingOccurrences(of: ".", with: ",")
    }
}

public enum ByteFormat {
    /// 1000 tabanlı (Finder ile aynı): "1,2 GB". Ayırıcı her zaman Türkçe virgüldür.
    public static func string(_ bytes: Int64) -> String {
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(bytes)
        var i = 0
        while value >= 1000 && i < units.count - 1 {
            value /= 1000
            i += 1
        }
        if i == 0 { return "\(bytes) B" }
        return LocaleNumber.string(value) + " " + units[i]
    }
}

public enum Timecode {
    /// SRT: "01:02:03,456"
    public static func srt(_ seconds: Double) -> String { format(seconds, separator: ",") }
    /// WebVTT: "01:02:03.456"
    public static func vtt(_ seconds: Double) -> String { format(seconds, separator: ".") }

    /// Süre gösterimi: "1:02:03" veya "2:03".
    public static func duration(_ seconds: Double) -> String {
        let total = Int(max(0, seconds).rounded())
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    private static func format(_ seconds: Double, separator: String) -> String {
        let totalMs = Int((max(0, seconds) * 1000).rounded())
        let h = totalMs / 3_600_000
        let m = (totalMs % 3_600_000) / 60_000
        let s = (totalMs % 60_000) / 1000
        let ms = totalMs % 1000
        return String(format: "%02d:%02d:%02d", h, m, s) + separator + String(format: "%03d", ms)
    }
}

public enum FileNameSanitizer {
    /// Türkçe karakterleri ASCII'ye indirger (NLE, sunucu ve Windows uyumu için).
    public static func asciiFold(_ s: String) -> String {
        let map: [Character: String] = [
            "ç": "c", "Ç": "C", "ğ": "g", "Ğ": "G", "ı": "i", "İ": "I",
            "ö": "o", "Ö": "O", "ş": "s", "Ş": "S", "ü": "u", "Ü": "U"
        ]
        var out = ""
        for ch in s {
            if let r = map[ch] { out += r } else { out.append(ch) }
        }
        // Kalan aksanlar (é, â ...)
        return out.folding(options: [.diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    /// Dosya/klasör adı için güvenli hale getirir. Boşluklar `spaceReplacement` ile değişir.
    public static func sanitize(_ s: String, ascii: Bool = true, spaceReplacement: String = "_") -> String {
        var t = ascii ? asciiFold(s) : s
        let forbidden: Set<Character> = ["/", ":", "\\", "*", "?", "\"", "<", ">", "|"]
        t = String(t.map { forbidden.contains($0) ? "-" : $0 })
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        t = t.split(whereSeparator: { $0 == " " || $0 == "\t" }).joined(separator: spaceReplacement)
        while t.hasPrefix(".") { t.removeFirst() }
        return t
    }
}

public enum FileNameParts {
    /// "klip.final.mov" → ("klip.final", "mov"); ".gizli" → (".gizli", ""); "README" → ("README", "")
    public static func split(_ name: String) -> (stem: String, ext: String) {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return (name, "") }
        return (String(name[..<dot]), String(name[name.index(after: dot)...]))
    }
}
