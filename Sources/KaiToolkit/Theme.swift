import AppKit
import SwiftUI

/// Tek vurgu jetonu. Varsayılan Kai kırmızısıdır; başka dosyada sabit vurgu yazılmaz.
enum AppAccent: String, CaseIterable, Identifiable, Hashable {
    case kaiRed
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .kaiRed: return "Kai kırmızısı"
        case .system: return "Sistem vurgu rengi"
        }
    }

    func color(for scheme: ColorScheme) -> Color {
        switch self {
        case .kaiRed:
            return scheme == .dark
                ? Color(red: 0xFF / 255, green: 0x4A / 255, blue: 0x30 / 255)
                : Color(red: 0xF2 / 255, green: 0x3A / 255, blue: 0x22 / 255)
        case .system:
            return .accentColor
        }
    }
}

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue = AppAccent.kaiRed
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
    /// Hata, vurgu kırmızısından ayrı bordo. Rozetlerde simgeyle birlikte kullanılır.
    static var statusFail: Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { appearance in
            let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return dark
                ? NSColor(srgbRed: 0xE8 / 255, green: 0x8A / 255, blue: 0x90 / 255, alpha: 1)
                : NSColor(srgbRed: 0x6E / 255, green: 0x14 / 255, blue: 0x1C / 255, alpha: 1)
        }))
    }

    static func accent(_ accent: AppAccent, _ scheme: ColorScheme) -> Color {
        accent.color(for: scheme)
    }

    /// Hover açıklar, basılı koyulaştırır. Sistem renginde opaklık yeter.
    static func accentFill(_ accent: AppAccent, _ scheme: ColorScheme, hover: Bool, pressed: Bool) -> Color {
        if accent == .system {
            return accent.color(for: scheme).opacity(pressed ? 0.82 : (hover ? 0.92 : 1))
        }
        let base = NSColor(accent.color(for: scheme)).usingColorSpace(.sRGB) ?? NSColor(accent.color(for: scheme))
        let amount: CGFloat = pressed ? -0.14 : (hover ? 0.10 : 0)
        return Color(nsColor: mix(base, amount: amount))
    }

    /// Birincil buton yazısı. Kai kırmızısında her zaman #FFFFFF.
    static func onAccent(_ accent: AppAccent, _ scheme: ColorScheme) -> Color {
        if accent == .kaiRed { return Color.white }
        let base = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .controlAccentColor
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        base.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let luminance = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        return luminance > 0.62 ? Color(nsColor: .labelColor) : Color.white
    }

    private static func mix(_ color: NSColor, amount: CGFloat) -> NSColor {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        if amount >= 0 {
            red += (1 - red) * amount
            green += (1 - green) * amount
            blue += (1 - blue) * amount
        } else {
            let scale = 1 + amount
            red *= scale
            green *= scale
            blue *= scale
        }
        return NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}
