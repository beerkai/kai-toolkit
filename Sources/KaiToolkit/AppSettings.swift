import SwiftUI
import KaiCore

/// Kalıcı kullanıcı ayarları (UserDefaults).
@MainActor
final class AppSettings: ObservableObject {
    @AppStorage("enginePreference") var enginePreferenceRaw: String = EnginePreference.automatic.rawValue
    @AppStorage("offload.folderPattern") var offloadFolderPattern: String = OffloadSettings().folderPattern
    @AppStorage("offload.verify") var offloadVerify: Bool = true
    @AppStorage("offload.mhl") var offloadMHL: Bool = true
    @AppStorage("names.ascii") var asciiNames: Bool = true
    @AppStorage("convert.outputNextToSource") var outputNextToSource: Bool = true

    var enginePreference: EnginePreference {
        get { EnginePreference(rawValue: enginePreferenceRaw) ?? .automatic }
        set { enginePreferenceRaw = newValue.rawValue }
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
