import Foundation

/// `{anahtar}`, `{date:yyyyMMdd}` ve `{counter:3}` belirteçlerini işler.
/// Proje klasörü, kart yedekleme ve toplu yeniden adlandırma aynı motoru kullanır.
public enum TokenRenderer {
    /// - values: anahtar → değer (anahtarlar küçük harfle eşlenir).
    /// - counter: `{counter}` / `{counter:3}` için sayı (nil ise belirteç olduğu gibi kalır).
    /// Bilinmeyen belirteçler olduğu gibi bırakılır; `unknownTokens` ile yakalanabilir.
    public static func render(_ pattern: String, values: [String: String], date: Date = Date(), counter: Int? = nil) -> String {
        var out = ""
        var i = pattern.startIndex
        let lowered = Dictionary(values.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        while i < pattern.endIndex {
            let ch = pattern[i]
            if ch == "{", let close = pattern[i...].firstIndex(of: "}") {
                let body = String(pattern[pattern.index(after: i)..<close])
                if let replacement = resolve(body, values: lowered, date: date, counter: counter) {
                    out += replacement
                } else {
                    out += "{" + body + "}"
                }
                i = pattern.index(after: close)
            } else {
                out.append(ch)
                i = pattern.index(after: i)
            }
        }
        return out
    }

    /// Desendeki tüm belirteç adları (küçük harf, parametresiz): "date", "counter", "project"...
    public static func tokens(in pattern: String) -> [String] {
        var result: [String] = []
        var i = pattern.startIndex
        while let open = pattern[i...].firstIndex(of: "{"),
              let close = pattern[open...].firstIndex(of: "}") {
            let body = pattern[pattern.index(after: open)..<close]
            let name = body.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
            result.append(name.lowercased())
            i = pattern.index(after: close)
        }
        return result
    }

    private static func resolve(_ body: String, values: [String: String], date: Date, counter: Int?) -> String? {
        let parts = body.split(separator: ":", maxSplits: 1).map(String.init)
        guard let rawName = parts.first else { return nil }
        let name = rawName.lowercased()
        let arg = parts.count > 1 ? parts[1] : nil
        switch name {
        case "date":
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone.current
            f.dateFormat = arg ?? "yyyyMMdd"
            return f.string(from: date)
        case "counter":
            guard let counter else { return nil }
            let width = arg.flatMap(Int.init) ?? 1
            let s = String(counter)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        default:
            return values[name]
        }
    }
}
