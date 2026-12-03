import SwiftUI
import KaiCore

/// Kalıcı kullanıcı ayarları (UserDefaults).
///
/// `@AppStorage` bir `View` özelliği olarak tasarlanmıştır; `ObservableObject` içinde
/// macOS 14+ SDK'da derlenmez ve `objectWillChange` de üretmez. Aynı anahtarlar
/// `@Published` + UserDefaults ile korunur.
@MainActor
final class AppSettings: ObservableObject {
    @Published var enginePreferenceRaw: String {
        didSet { Self.store(enginePreferenceRaw, forKey: Key.engine) }
    }
    @Published var offloadFolderPattern: String {
        didSet { Self.store(offloadFolderPattern, forKey: Key.folderPattern) }
    }
    @Published var offloadVerify: Bool {
        didSet { Self.store(offloadVerify, forKey: Key.verify) }
    }
    @Published var offloadMHL: Bool {
        didSet { Self.store(offloadMHL, forKey: Key.mhl) }
    }
    @Published var asciiNames: Bool {
        didSet { Self.store(asciiNames, forKey: Key.ascii) }
    }
    @Published var outputNextToSource: Bool {
        didSet { Self.store(outputNextToSource, forKey: Key.outputNextToSource) }
    }
    @Published var outputFolderPolicyRaw: String {
        didSet { Self.store(outputFolderPolicyRaw, forKey: Key.outputFolderPolicy) }
    }
    @Published var lastOutputFolder: String {
        didSet { Self.store(lastOutputFolder, forKey: Key.lastOutputFolder) }
    }
    @Published var imageQuality: Double {
        didSet { Self.store(imageQuality, forKey: Key.imageQuality) }
    }
    @Published var imageLongEdge: Int {
        didSet { Self.store(imageLongEdge, forKey: Key.imageLongEdge) }
    }
    @Published var imagePercent: Int {
        didSet { Self.store(imagePercent, forKey: Key.imagePercent) }
    }
    @Published var imageResizeRaw: String {
        didSet { Self.store(imageResizeRaw, forKey: Key.imageResize) }
    }
    @Published var keepImageMetadata: Bool {
        didSet { Self.store(keepImageMetadata, forKey: Key.keepMetadata) }
    }
    @Published var pdfPageRaw: String {
        didSet { Self.store(pdfPageRaw, forKey: Key.pdfPage) }
    }
    @Published var pdfMargin: Double {
        didSet { Self.store(pdfMargin, forKey: Key.pdfMargin) }
    }
    @Published var pdfDPI: Int {
        didSet { Self.store(pdfDPI, forKey: Key.pdfDPI) }
    }
    @Published var parallelJobs: Int {
        didSet { Self.store(SettingsRules.clampParallel(parallelJobs), forKey: Key.parallel) }
    }
    @Published var notifyOnFinish: Bool {
        didSet { Self.store(notifyOnFinish, forKey: Key.notify) }
    }
    @Published var soundOnFinish: Bool {
        didSet { Self.store(soundOnFinish, forKey: Key.sound) }
    }
    @Published var checkForUpdates: Bool {
        didSet { Self.store(checkForUpdates, forKey: Key.updates) }
    }
    @Published var appearanceRaw: String {
        didSet { Self.store(appearanceRaw, forKey: Key.appearance) }
    }
    @Published var defaultPresetID: String {
        didSet { Self.store(defaultPresetID, forKey: Key.defaultPreset) }
    }
    @Published var accentRaw: String {
        didSet { Self.store(accentRaw, forKey: Key.accent) }
    }

    var accent: AppAccent {
        get { AppAccent(rawValue: accentRaw) ?? .kaiRed }
        set { accentRaw = newValue.rawValue }
    }

    var enginePreference: EnginePreference {
        get { EnginePreference(rawValue: enginePreferenceRaw) ?? .automatic }
        set { enginePreferenceRaw = newValue.rawValue }
    }

    var outputFolderPolicy: OutputFolderPolicy {
        get { OutputFolderPolicy(rawValue: outputFolderPolicyRaw) ?? .lastChosen }
        set { outputFolderPolicyRaw = newValue.rawValue }
    }

    /// Son klasör. Sandbox yoksa yol yeter; bookmark varsa onu çözer.
    func resolvedOutputFolder() -> URL? {
        if let data = UserDefaults.standard.data(forKey: Key.folderBookmark) {
            var stale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
                _ = url.startAccessingSecurityScopedResource()
                return url
            }
        }
        return lastOutputFolder.isEmpty ? nil : URL(fileURLWithPath: lastOutputFolder, isDirectory: true)
    }

    var appearance: AppearanceChoice {
        get { AppearanceChoice(rawValue: appearanceRaw) ?? .system }
        set { appearanceRaw = newValue.rawValue }
    }

    var imageOptions: ImageExportOptions {
        let resize: ImageResize
        switch imageResizeRaw {
        case "longEdge": resize = .longEdge(max(1, imageLongEdge))
        case "percent": resize = .percent(SettingsRules.clampPercent(imagePercent))
        default: resize = .original
        }
        return ImageExportOptions(resize: resize, quality: SettingsRules.clampQuality(imageQuality), keepMetadata: keepImageMetadata)
    }

    var pdfPlan: PDFBuildPlan {
        PDFBuildPlan(page: PDFPageBox(rawValue: pdfPageRaw) ?? .a4, marginPoints: pdfMargin, dpi: pdfDPI)
    }

    func rememberOutputFolder(_ url: URL) {
        lastOutputFolder = url.path
        let data = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(data, forKey: Key.folderBookmark)
    }

    init() {
        let defaults = UserDefaults.standard
        enginePreferenceRaw = defaults.string(forKey: Key.engine) ?? EnginePreference.automatic.rawValue
        offloadFolderPattern = defaults.string(forKey: Key.folderPattern) ?? OffloadSettings().folderPattern
        offloadVerify = Self.bool(defaults, Key.verify, default: true)
        offloadMHL = Self.bool(defaults, Key.mhl, default: true)
        asciiNames = Self.bool(defaults, Key.ascii, default: true)
        outputNextToSource = Self.bool(defaults, Key.outputNextToSource, default: true)
        outputFolderPolicyRaw = defaults.string(forKey: Key.outputFolderPolicy) ?? OutputFolderPolicy.lastChosen.rawValue
        lastOutputFolder = defaults.string(forKey: Key.lastOutputFolder) ?? ""
        imageQuality = defaults.object(forKey: Key.imageQuality) == nil ? 0.85 : defaults.double(forKey: Key.imageQuality)
        imageLongEdge = defaults.object(forKey: Key.imageLongEdge) == nil ? 0 : defaults.integer(forKey: Key.imageLongEdge)
        imagePercent = defaults.object(forKey: Key.imagePercent) == nil ? 100 : defaults.integer(forKey: Key.imagePercent)
        imageResizeRaw = defaults.string(forKey: Key.imageResize) ?? "original"
        keepImageMetadata = Self.bool(defaults, Key.keepMetadata, default: true)
        pdfPageRaw = defaults.string(forKey: Key.pdfPage) ?? PDFPageBox.a4.rawValue
        pdfMargin = defaults.object(forKey: Key.pdfMargin) == nil ? 36 : defaults.double(forKey: Key.pdfMargin)
        pdfDPI = defaults.object(forKey: Key.pdfDPI) == nil ? 150 : defaults.integer(forKey: Key.pdfDPI)
        parallelJobs = SettingsRules.clampParallel(defaults.object(forKey: Key.parallel) == nil ? 1 : defaults.integer(forKey: Key.parallel))
        notifyOnFinish = Self.bool(defaults, Key.notify, default: true)
        soundOnFinish = Self.bool(defaults, Key.sound, default: false)
        checkForUpdates = Self.bool(defaults, Key.updates, default: false)
        appearanceRaw = defaults.string(forKey: Key.appearance) ?? AppearanceChoice.system.rawValue
        defaultPresetID = defaults.string(forKey: Key.defaultPreset) ?? "h264-web"
        accentRaw = defaults.string(forKey: Key.accent) ?? AppAccent.kaiRed.rawValue
    }

    private enum Key {
        static let engine = "enginePreference"
        static let folderPattern = "offload.folderPattern"
        static let verify = "offload.verify"
        static let mhl = "offload.mhl"
        static let ascii = "names.ascii"
        static let outputNextToSource = "convert.outputNextToSource"
        static let outputFolderPolicy = "convert.outputFolderPolicy"
        static let lastOutputFolder = "convert.lastOutputFolder"
        static let folderBookmark = "convert.folderBookmark"
        static let imageQuality = "convert.imageQuality"
        static let imageLongEdge = "convert.imageLongEdge"
        static let imagePercent = "convert.imagePercent"
        static let imageResize = "convert.imageResize"
        static let keepMetadata = "convert.keepMetadata"
        static let pdfPage = "paper.pdfPage"
        static let pdfMargin = "paper.pdfMargin"
        static let pdfDPI = "paper.pdfDPI"
        static let parallel = "convert.parallelJobs"
        static let notify = "work.notify"
        static let sound = "work.sound"
        static let updates = "general.checkUpdates"
        static let appearance = "appearance.mode"
        static let defaultPreset = "convert.defaultPreset"
        static let accent = "appearance.accent"
    }

    private static func bool(_ defaults: UserDefaults, _ key: String, default fallback: Bool) -> Bool {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return defaults.bool(forKey: key)
    }

    private static func store(_ value: Any, forKey key: String) {
        UserDefaults.standard.set(value, forKey: key)
    }
}

enum Tool: String, CaseIterable, Identifiable {
    case offload, convert, delivery, project, rename, subtitle, paperwork

    var id: String { rawValue }

    var title: String {
        switch self {
        case .offload: return "Kart Yedekle"
        case .convert: return "Dönüştür"
        case .delivery: return "Teslim Kontrol"
        case .project: return "Proje Kur"
        case .rename: return "Yeniden Adlandır"
        case .subtitle: return "Altyazı"
        case .paperwork: return "Belgelendirme"
        }
    }

    var subtitle: String {
        switch self {
        case .offload: return "Kartı çoklu diske doğrulayarak kopyala"
        case .convert: return "Video, ses, görsel ve belge dönüştür"
        case .delivery: return "Export'u şartnameye göre kontrol et"
        case .project: return "Standart klasör yapısını oluştur"
        case .rename: return "Footage'ı toplu adlandır"
        case .subtitle: return "Konuşmadan SRT üret"
        case .paperwork: return "PDF ve belge işleri"
        }
    }

    var symbol: String {
        switch self {
        case .offload: return "sdcard"
        case .convert: return "arrow.triangle.2.circlepath"
        case .delivery: return "checkmark.seal"
        case .project: return "folder.badge.plus"
        case .rename: return "character.cursor.ibeam"
        case .subtitle: return "captions.bubble"
        case .paperwork: return "doc.richtext"
        }
    }
}
