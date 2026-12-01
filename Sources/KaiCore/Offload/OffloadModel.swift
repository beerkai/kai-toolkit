import Foundation

/// Kartta bulunan tek dosya (kaynak köküne göre göreli yol).
public struct OffloadFile: Codable, Equatable, Sendable {
    public var relativePath: String
    public var size: Int64
    public var modificationDate: Date?

    public init(relativePath: String, size: Int64, modificationDate: Date? = nil) {
        self.relativePath = relativePath
        self.size = size
        self.modificationDate = modificationDate
    }
}

/// Bir yedekleme işinin ayarları.
public struct OffloadSettings: Codable, Equatable, Sendable {
    /// Hedef klasörün altına açılacak alt klasör deseni. Belirteçler: {project} {card} {date:yyyyMMdd}
    public var folderPattern: String
    public var project: String
    public var cardLabel: String
    /// Kopyadan sonra hedefi diskten yeniden okuyarak hash'i karşılaştır (önerilen).
    public var verifyByReadBack: Bool
    /// Her hedefe ASC MHL v2 yaz.
    public var writeMHL: Bool

    public init(folderPattern: String = "{date:yyyyMMdd}_{project}/{card}",
                project: String = "",
                cardLabel: String = "A001",
                verifyByReadBack: Bool = true,
                writeMHL: Bool = true) {
        self.folderPattern = folderPattern
        self.project = project
        self.cardLabel = cardLabel
        self.verifyByReadBack = verifyByReadBack
        self.writeMHL = writeMHL
    }
}

public enum OffloadFilter {
    /// Kamera kartlarında kopyalanmaması gereken sistem dosyaları.
    public static let ignoredNames: Set<String> = [
        ".DS_Store", ".Spotlight-V100", ".Trashes", ".fseventsd", ".TemporaryItems",
        ".DocumentRevisions-V100", "System Volume Information", "$RECYCLE.BIN", "ascmhl"
    ]

    /// Yol bileşenlerinden herhangi biri yok sayılıyorsa ya da "._" AppleDouble dosyasıysa true.
    public static func isIgnored(relativePath: String) -> Bool {
        let parts = relativePath.split(separator: "/").map(String.init)
        if parts.contains(where: { ignoredNames.contains($0) }) { return true }
        if let last = parts.last, last.hasPrefix("._") { return true }
        return false
    }

    public static func ignorePatterns() -> [String] {
        Array(ignoredNames).sorted() + ["._*"]
    }
}

public enum OffloadPlanner {
    /// Desen → hedef alt klasör (ör. "20261201_Reklam/A001"). Bileşenler ayrı ayrı temizlenir.
    public static func destinationSubfolder(settings: OffloadSettings, date: Date) -> String {
        let values = [
            "project": settings.project.isEmpty ? "Proje" : settings.project,
            "card": settings.cardLabel.isEmpty ? "Kart" : settings.cardLabel
        ]
        let rendered = TokenRenderer.render(settings.folderPattern, values: values, date: date)
        return rendered
            .split(separator: "/")
            .map { FileNameSanitizer.sanitize(String($0)) }
            .filter { !$0.isEmpty }
            .joined(separator: "/")
    }

    /// Her hedef için gereken bayt vs. boş alan. Yetmeyen hedefleri döndürür.
    public static func insufficientSpace(totalBytes: Int64,
                                         freeBytesByDestination: [String: Int64],
                                         safetyMargin: Double = 0.02) -> [String] {
        let need = Int64(Double(totalBytes) * (1 + safetyMargin))
        return freeBytesByDestination
            .filter { $0.value < need }
            .map(\.key)
            .sorted()
    }
}

public enum FileVerification: Codable, Equatable, Sendable {
    case verified
    case mismatch(expected: String, actual: String)
    case failed(String)

    public var isOK: Bool { if case .verified = self { return true } else { return false } }

    public var label: String {
        switch self {
        case .verified: return "doğrulandı"
        case let .mismatch(expected, actual): return "hash uyuşmuyor (beklenen \(expected), okunan \(actual))"
        case let .failed(message): return "hata: \(message)"
        }
    }
}

public struct OffloadFileResult: Codable, Equatable, Sendable {
    public var file: OffloadFile
    public var sourceHash: String?
    /// Hedef kök yolu → doğrulama durumu.
    public var destinations: [String: FileVerification]

    public init(file: OffloadFile, sourceHash: String?, destinations: [String: FileVerification]) {
        self.file = file
        self.sourceHash = sourceHash
        self.destinations = destinations
    }

    public var isOK: Bool { sourceHash != nil && !destinations.isEmpty && destinations.values.allSatisfy(\.isOK) }
}

public struct OffloadReport: Codable, Equatable, Sendable {
    public var settings: OffloadSettings
    public var sourceRoot: String
    public var destinationRoots: [String]
    public var startedAt: Date
    public var finishedAt: Date
    public var results: [OffloadFileResult]

    public init(settings: OffloadSettings, sourceRoot: String, destinationRoots: [String],
                startedAt: Date, finishedAt: Date, results: [OffloadFileResult]) {
        self.settings = settings
        self.sourceRoot = sourceRoot
        self.destinationRoots = destinationRoots
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.results = results
    }

    public var totalBytes: Int64 { results.reduce(0) { $0 + $1.file.size } }
    public var failedCount: Int { results.filter { !$0.isOK }.count }
    /// Kart ancak her dosya her hedefte doğrulandıysa formatlanabilir.
    public var isSafeToFormat: Bool { !results.isEmpty && failedCount == 0 }

    /// Ekipte paylaşılacak düz metin özet.
    public func plainTextSummary() -> String {
        let seconds = max(0.001, finishedAt.timeIntervalSince(startedAt))
        let mbps = Double(totalBytes) / 1_000_000 / seconds
        var lines: [String] = []
        lines.append("Kai Toolkit — Kart yedekleme raporu")
        lines.append("Proje: \(settings.project)   Kart: \(settings.cardLabel)")
        lines.append("Kaynak: \(sourceRoot)")
        for d in destinationRoots { lines.append("Hedef: \(d)") }
        lines.append("Dosya: \(results.count)   Boyut: \(ByteFormat.string(totalBytes))   Hız: \(String(format: "%.0f", mbps)) MB/s")
        lines.append("Doğrulama: xxHash64\(settings.verifyByReadBack ? " (hedeften geri okuma)" : "")")
        lines.append(isSafeToFormat ? "SONUÇ: GÜVENLİ — kart formatlanabilir." : "SONUÇ: \(failedCount) dosyada SORUN var — kartı FORMATLAMA.")
        for r in results where !r.isOK {
            for (dest, v) in r.destinations.sorted(by: { $0.key < $1.key }) where !v.isOK {
                lines.append("  ✗ \(r.file.relativePath) → \(dest): \(v.label)")
            }
            if r.sourceHash == nil { lines.append("  ✗ \(r.file.relativePath): kaynak okunamadı") }
        }
        return lines.joined(separator: "\n")
    }

    /// Dosya başına CSV (Excel/Numbers).
    public func csv() -> String {
        var rows = ["path,size,xxh64,status"]
        for r in results {
            let status = r.isOK ? "OK" : "FAIL"
            let path = "\"" + r.file.relativePath.replacingOccurrences(of: "\"", with: "\"\"") + "\""
            rows.append("\(path),\(r.file.size),\(r.sourceHash ?? ""),\(status)")
        }
        return rows.joined(separator: "\n") + "\n"
    }
}
