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
    @Published var accentRaw: String {
        didSet { Self.store(accentRaw, forKey: Key.accent) }
    }

    var accent: AppAccent {
        get { AppAccent(rawValue: accentRaw) ?? .system }
        set { accentRaw = newValue.rawValue }
    }

    var enginePreference: EnginePreference {
        get { EnginePreference(rawValue: enginePreferenceRaw) ?? .automatic }
        set { enginePreferenceRaw = newValue.rawValue }
    }

    init() {
        let defaults = UserDefaults.standard
        enginePreferenceRaw = defaults.string(forKey: Key.engine) ?? EnginePreference.automatic.rawValue
        offloadFolderPattern = defaults.string(forKey: Key.folderPattern) ?? OffloadSettings().folderPattern
        offloadVerify = Self.bool(defaults, Key.verify, default: true)
        offloadMHL = Self.bool(defaults, Key.mhl, default: true)
        asciiNames = Self.bool(defaults, Key.ascii, default: true)
        outputNextToSource = Self.bool(defaults, Key.outputNextToSource, default: true)
        accentRaw = defaults.string(forKey: Key.accent) ?? AppAccent.system.rawValue
    }

    private enum Key {
        static let engine = "enginePreference"
        static let folderPattern = "offload.folderPattern"
        static let verify = "offload.verify"
        static let mhl = "offload.mhl"
        static let ascii = "names.ascii"
        static let outputNextToSource = "convert.outputNextToSource"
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
    case offload, convert, delivery, project, rename, subtitle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .offload: return "Kart Yedekle"
        case .convert: return "Dönüştür"
        case .delivery: return "Teslim Kontrol"
        case .project: return "Proje Kur"
        case .rename: return "Yeniden Adlandır"
        case .subtitle: return "Altyazı"
        }
    }

    var subtitle: String {
        switch self {
        case .offload: return "Kartı çoklu diske doğrulayarak kopyala"
        case .convert: return "Video ve ses formatı değiştir"
        case .delivery: return "Export'u şartnameye göre kontrol et"
        case .project: return "Standart klasör yapısını oluştur"
        case .rename: return "Footage'ı toplu adlandır"
        case .subtitle: return "Konuşmadan SRT üret"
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
        }
    }
}
