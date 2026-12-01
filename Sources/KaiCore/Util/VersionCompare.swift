import Foundation

public enum AppearanceChoice: String, Codable, CaseIterable, Sendable {
    case system, light, dark

    public var title: String {
        switch self {
        case .system: return "Sistem"
        case .light: return "Açık"
        case .dark: return "Koyu"
        }
    }
}

public enum VersionCompare {
    /// "v0.2.0" ile "0.1.0" karşılaştırır. Ağ çağrısı yok.
    public static func isNewer(_ latest: String, than current: String) -> Bool {
        let a = parts(latest)
        let b = parts(current)
        let count = max(a.count, b.count)
        for i in 0..<count {
            let l = i < a.count ? a[i] : 0
            let c = i < b.count ? b[i] : 0
            if l != c { return l > c }
        }
        return false
    }

    private static func parts(_ raw: String) -> [Int] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        return body.split(whereSeparator: { $0 == "." || $0 == "-" }).map { Int($0) ?? 0 }
    }
}
