import SwiftUI

/// Tek vurgu jetonu. Varsayılan sistem rengidir; başka dosyada sabit vurgu yazılmaz.
enum AppAccent: String, CaseIterable, Identifiable {
    case system
    case kaiGold
    case graphite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Sistem"
        case .kaiGold: return "Kai altını"
        case .graphite: return "Grafit"
        }
    }

    func color(for scheme: ColorScheme) -> Color {
        switch self {
        case .system:
            return .accentColor
        case .kaiGold:
            // Açık temada beyaz metin için koyulaştırılmış Golden Frame (4.8:1).
            return scheme == .dark
                ? Color(red: 200 / 255, green: 169 / 255, blue: 110 / 255)
                : Color(red: 138 / 255, green: 109 / 255, blue: 47 / 255)
        case .graphite:
            return scheme == .dark
                ? Color(red: 174 / 255, green: 174 / 255, blue: 178 / 255)
                : Color(red: 90 / 255, green: 90 / 255, blue: 95 / 255)
        }
    }
}

/// Kökteki `.tint` uygulaması. Açık ve koyu mod `colorScheme` ile seçilir.
struct AccentTint: ViewModifier {
    var accent: AppAccent
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.tint(accent.color(for: scheme))
    }
}
