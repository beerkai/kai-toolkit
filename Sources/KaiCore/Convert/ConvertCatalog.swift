import Foundation

/// Dosyanın dönüştürme ailesi. Uzantıdan çıkar; platforma özgü kod içermez.
public enum ConvertCategory: String, Codable, CaseIterable, Sendable {
    case video, audio, image, pdf, document, unknown

    public var title: String {
        switch self {
        case .video: return "Video"
        case .audio: return "Ses"
        case .image: return "Görsel"
        case .pdf: return "PDF"
        case .document: return "Belge"
        case .unknown: return "Bilinmiyor"
        }
    }

    public static func detect(fileExtension: String) -> ConvertCategory {
        switch fileExtension.lowercased() {
        case "mov", "mp4", "m4v", "mkv", "avi", "webm", "mxf", "gif":
            return .video
        case "wav", "mp3", "m4a", "aac", "aif", "aiff", "caf", "flac":
            return .audio
        case "jpg", "jpeg", "png", "tif", "tiff", "heic", "heif", "webp", "bmp":
            return .image
        case "pdf":
            return .pdf
        case "txt", "rtf", "rtfd", "html", "htm", "doc", "docx", "odt", "wordml":
            return .document
        case "xls", "xlsx", "ods", "ppt", "pptx", "odp":
            return .document
        default:
            return .unknown
        }
    }
}

/// Hedef biçim. Yazılabilenler platforma göre süzülür (`webpWritable`).
public struct ImageOutputChoice: Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var fileExtension: String
    public var enabled: Bool
    public var disabledReason: String?
    public var usesQuality: Bool
    public var sameAsSource: Bool

    public init(id: String, title: String, fileExtension: String, enabled: Bool, disabledReason: String?, usesQuality: Bool, sameAsSource: Bool) {
        self.id = id
        self.title = title
        self.fileExtension = fileExtension
        self.enabled = enabled
        self.disabledReason = disabledReason
        self.usesQuality = usesQuality
        self.sameAsSource = sameAsSource
    }
}

public struct ConvertTarget: Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var fileExtension: String
    public var category: ConvertCategory
    public var note: String?

    public init(id: String, title: String, fileExtension: String, category: ConvertCategory, note: String? = nil) {
        self.id = id
        self.title = title
        self.fileExtension = fileExtension
        self.category = category
        self.note = note
    }
}

public enum ConvertCatalog {
    public static let documentLimitNote = "Karmaşık düzen, gömülü nesne ve özel fontlar birebir korunmayabilir."

    public static func targets(for category: ConvertCategory, webpWritable: Bool) -> [ConvertTarget] {
        switch category {
        case .video:
            return TranscodePreset.builtIn.filter { $0.kind == .video || $0.kind == .gif || $0.kind == .remux }.map(target(from:))
        case .audio:
            return TranscodePreset.builtIn.filter { $0.kind == .audio }.map(target(from:))
        case .image:
            var list = [
                ConvertTarget(id: "image-jpeg", title: "JPEG", fileExtension: "jpg", category: .image),
                ConvertTarget(id: "image-png", title: "PNG", fileExtension: "png", category: .image),
                ConvertTarget(id: "image-tiff", title: "TIFF", fileExtension: "tiff", category: .image),
                ConvertTarget(id: "image-heic", title: "HEIC", fileExtension: "heic", category: .image),
                ConvertTarget(id: "image-pdf", title: "PDF sayfası", fileExtension: "pdf", category: .image, note: "Tek görsel, tek sayfa.")
            ]
            if webpWritable {
                list.insert(ConvertTarget(id: "image-webp", title: "WebP", fileExtension: "webp", category: .image), at: 4)
            }
            return list
        case .pdf:
            return [
                ConvertTarget(id: "pdf-png", title: "Sayfalar → PNG", fileExtension: "png", category: .pdf),
                ConvertTarget(id: "pdf-jpeg", title: "Sayfalar → JPEG", fileExtension: "jpg", category: .pdf)
            ]
        case .document:
            return [
                ConvertTarget(id: "doc-txt", title: "Düz metin", fileExtension: "txt", category: .document, note: documentLimitNote),
                ConvertTarget(id: "doc-html", title: "HTML", fileExtension: "html", category: .document, note: documentLimitNote),
                ConvertTarget(id: "doc-rtf", title: "RTF", fileExtension: "rtf", category: .document, note: documentLimitNote),
                ConvertTarget(id: "doc-docx", title: "Word (docx)", fileExtension: "docx", category: .document, note: documentLimitNote),
                ConvertTarget(id: "doc-pdf", title: "PDF", fileExtension: "pdf", category: .document, note: documentLimitNote)
            ]
        case .unknown:
            return []
        }
    }

    public static func target(id: String, webpWritable: Bool) -> ConvertTarget? {
        for category in ConvertCategory.allCases {
            if let found = targets(for: category, webpWritable: webpWritable).first(where: { $0.id == id }) {
                return found
            }
        }
        return nil
    }

    public static func defaultTargetID(for category: ConvertCategory, webpWritable: Bool) -> String? {
        switch category {
        case .video: return "h264-web"
        case .audio: return "audio-m4a"
        case .image: return "image-jpeg"
        case .pdf: return "pdf-png"
        case .document: return "doc-pdf"
        case .unknown: return nil
        }
    }

    /// textutil'in çevirdiği belge biçimleri. PDF ayrıca metinden üretilir.
    public static func documentCanConvert(to targetID: String) -> Bool {
        ["doc-txt", "doc-html", "doc-rtf", "doc-docx", "doc-pdf"].contains(targetID)
    }

    /// Görsel satırının hedef menüsü. Video ayarı burada yok.
    /// Kaynak formatı «Aynı format, yeniden boyutlandır» olur.
    /// WebP yazılamıyorsa satır durur; nedeni `disabledReason`.
    public static func imageChoices(sourceExtension: String, webpWritable: Bool) -> [ImageOutputChoice] {
        let source = canonicalImage(sourceExtension)
        let formats: [(id: String, title: String, ext: String, kind: String, quality: Bool)] = [
            ("image-jpeg", "JPEG", "jpg", "jpeg", true),
            ("image-png", "PNG", "png", "png", false),
            ("image-webp", "WebP", "webp", "webp", true),
            ("image-heic", "HEIC", "heic", "heic", false),
            ("image-tiff", "TIFF", "tiff", "tiff", false)
        ]
        var choices: [ImageOutputChoice] = []
        var matched = false
        for format in formats {
            let isSource = format.kind == source
            if isSource { matched = true; continue }
            let webpBlocked = format.kind == "webp" && !webpWritable
            choices.append(ImageOutputChoice(
                id: format.id,
                title: webpBlocked ? "WebP — FFmpeg gerekli" : format.title,
                fileExtension: format.ext,
                enabled: !webpBlocked,
                disabledReason: webpBlocked ? "WebP için FFmpeg gerekli" : nil,
                usesQuality: format.quality,
                sameAsSource: false
            ))
        }
        if matched, let same = formats.first(where: { $0.kind == source }) {
            let blocked = same.kind == "webp" && !webpWritable
            choices.append(ImageOutputChoice(
                id: "image-same",
                title: "Aynı format, yeniden boyutlandır",
                fileExtension: same.ext,
                enabled: !blocked,
                disabledReason: blocked ? "WebP için FFmpeg gerekli" : nil,
                usesQuality: same.quality,
                sameAsSource: true
            ))
        }
        return choices
    }

    public static func defaultImageChoiceID(sourceExtension: String, webpWritable: Bool) -> String {
        let choices = imageChoices(sourceExtension: sourceExtension, webpWritable: webpWritable).filter(\.enabled)
        if canonicalImage(sourceExtension) != "jpeg", choices.contains(where: { $0.id == "image-jpeg" }) {
            return "image-jpeg"
        }
        if canonicalImage(sourceExtension) != "png", choices.contains(where: { $0.id == "image-png" }) {
            return "image-png"
        }
        return choices.first?.id ?? "image-jpeg"
    }

    public static func canonicalImage(_ ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg": return "jpeg"
        case "tif", "tiff": return "tiff"
        case "heic", "heif": return "heic"
        case "webp": return "webp"
        case "png": return "png"
        default: return ext.lowercased()
        }
    }

    /// Hesap tablosu ve sunum textutil ile açılmaz; LibreOffice gerekir.
    public static func needsLibreOffice(fileExtension: String) -> Bool {
        ["xls", "xlsx", "ods", "ppt", "pptx", "odp"].contains(fileExtension.lowercased())
    }

    public static func textutilReads(_ fileExtension: String) -> Bool {
        ["txt", "rtf", "rtfd", "html", "htm", "doc", "docx", "odt", "wordml"].contains(fileExtension.lowercased())
    }

    private static func target(from preset: TranscodePreset) -> ConvertTarget {
        let category: ConvertCategory = preset.kind == .audio ? .audio : .video
        return ConvertTarget(id: preset.id, title: preset.name, fileExtension: preset.outputExtension, category: category, note: preset.detail)
    }
}

public enum ImageResize: Equatable, Sendable {
    case original
    case longEdge(Int)
    case percent(Int)
}

public struct ImageExportOptions: Equatable, Sendable {
    public var resize: ImageResize
    public var quality: Double
    public var keepMetadata: Bool

    public init(resize: ImageResize = .original, quality: Double = 0.85, keepMetadata: Bool = true) {
        self.resize = resize
        self.quality = quality
        self.keepMetadata = keepMetadata
    }

    /// Piksel boyutu. Uzun kenar büyütmez. Yüzde 100 özgün boyuttadır.
    public func pixelSize(width: Int, height: Int) -> (Int, Int) {
        let w = max(width, 1)
        let h = max(height, 1)
        switch resize {
        case .original:
            return (w, h)
        case .longEdge(let edge):
            let edge = max(edge, 1)
            let long = max(w, h)
            guard long > edge else { return (w, h) }
            let scale = Double(edge) / Double(long)
            return (max(1, Int((Double(w) * scale).rounded())), max(1, Int((Double(h) * scale).rounded())))
        case .percent(let percent):
            let p = max(percent, 1)
            let scale = Double(p) / 100
            return (max(1, Int((Double(w) * scale).rounded())), max(1, Int((Double(h) * scale).rounded())))
        }
    }
}

public enum OutputFolderPolicy: String, Codable, CaseIterable, Sendable {
    /// Her dosyanın yanında `Donusturulen`.
    case besideSource
    /// Son seçilen klasör. Yoksa kaynağın yanı.
    case lastChosen
    /// Dönüştürmeden önce sor.
    case askEachTime

    public var title: String {
        switch self {
        case .besideSource: return "Kaynağın yanında"
        case .lastChosen: return "Son seçilen klasör"
        case .askEachTime: return "Her seferinde sor"
        }
    }
}

public enum OutputFolder {
    public static let subfolderName = "Donusturulen"

    public static func besideSource(file: URL) -> URL {
        file.deletingLastPathComponent().appendingPathComponent(subfolderName, isDirectory: true)
    }

    /// `nil`: kullanıcıya sormak gerekir (yalnızca `.askEachTime` ve seçim yokken).
    public static func resolve(policy: OutputFolderPolicy, source: URL, lastChosen: URL?, asked: URL?) -> URL? {
        switch policy {
        case .besideSource:
            return besideSource(file: source)
        case .lastChosen:
            return lastChosen ?? besideSource(file: source)
        case .askEachTime:
            return asked
        }
    }
}

public enum SettingsRules {
    public static func clampParallel(_ n: Int) -> Int { min(4, max(1, n)) }
    public static func clampQuality(_ q: Double) -> Double { min(1, max(0.1, (q * 100).rounded() / 100)) }
    public static func clampLongEdge(_ n: Int) -> Int { n <= 0 ? 0 : min(16_000, n) }
    public static func clampPercent(_ n: Int) -> Int { min(400, max(1, n)) }
}

public extension OutputNaming {
    /// Çakışmada ilk ek ` (1)`. Kaynak adını `existing` içine koy; üzerine yazılmaz.
    public static func uniqueCopy(stem: String, ext: String, existing: Set<String>) -> String {
        let lower = Set(existing.map { $0.lowercased() })
        let first = "\(stem).\(ext)"
        if !lower.contains(first.lowercased()) { return first }
        var n = 1
        while n < 10_000 {
            let candidate = "\(stem) (\(n)).\(ext)"
            if !lower.contains(candidate.lowercased()) { return candidate }
            n += 1
        }
        return "\(stem) (\(n)).\(ext)"
    }
}
