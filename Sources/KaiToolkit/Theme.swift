import AppKit
import SwiftUI

/// Tek vurgu jetonu. Varsayılan sistem rengidir; başka dosyada sabit vurgu yazılmaz.
enum AppAccent: String, CaseIterable, Identifiable, Hashable {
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

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue = AppAccent.system
}

extension EnvironmentValues {
    var appAccent: AppAccent {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }
}

/// Kökteki `.tint` uygulaması. Açık ve koyu mod `colorScheme` ile seçilir.
struct AccentTint: ViewModifier {
    var accent: AppAccent
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .tint(accent.color(for: scheme))
            .environment(\.appAccent, accent)
    }
}

/// Renk, köşe ve kontrol ölçüleri. Bileşenler sayıları buradan okur.
enum Theme {
    static let radiusCard: CGFloat = 10
    static let radiusControl: CGFloat = 8
    static let cardPadding: CGFloat = 16
    static let pageHorizontal: CGFloat = 32
    static let pageVertical: CGFloat = 28
    static let sectionSpacing: CGFloat = 20
    static let controlHeight: CGFloat = 32
    static let progressHeight: CGFloat = 8
    static let iconGap: CGFloat = 6

    static var windowBackground: Color { Color(nsColor: .windowBackgroundColor) }
    static var cardFill: Color { Color(nsColor: .controlBackgroundColor) }
    static var fieldFill: Color { Color(nsColor: .textBackgroundColor) }
    static var separator: Color { Color(nsColor: .separatorColor) }
    static var label: Color { Color(nsColor: .labelColor) }
    static var secondaryLabel: Color { Color(nsColor: .secondaryLabelColor) }

    static let statusOK = Color.green
    static let statusWarn = Color.orange
    static let statusFail = Color.red

    static func accent(_ accent: AppAccent, _ scheme: ColorScheme) -> Color {
        accent.color(for: scheme)
    }

    /// Vurgu zemininin üstüne okunur metin. Açık ve koyu modda parlaklığa göre seçilir.
    static func onAccent(_ accent: AppAccent, _ scheme: ColorScheme) -> Color {
        let base: NSColor
        if accent == .system {
            base = .controlAccentColor
        } else {
            base = NSColor(accent.color(for: scheme))
        }
        let rgb = base.usingColorSpace(.sRGB) ?? base
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        rgb.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        return luminance > 0.62 ? Color(nsColor: .labelColor) : Color.white
    }
}
