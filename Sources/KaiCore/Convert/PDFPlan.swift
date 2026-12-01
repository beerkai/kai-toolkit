import Foundation

public enum PDFPageBox: String, Codable, CaseIterable, Sendable {
    case a4, letter, image

    public var title: String {
        switch self {
        case .a4: return "A4"
        case .letter: return "Letter"
        case .image: return "Görsel boyutu"
        }
    }

    /// Punto. `image` için nil; sayfa görselden gelir.
    public var points: (width: Double, height: Double)? {
        switch self {
        case .a4: return (595.28, 841.89)
        case .letter: return (612, 792)
        case .image: return nil
        }
    }
}

public struct PDFBuildPlan: Equatable, Sendable {
    public var page: PDFPageBox
    public var marginPoints: Double
    public var dpi: Int

    public init(page: PDFPageBox = .a4, marginPoints: Double = 36, dpi: Int = 150) {
        self.page = page
        self.marginPoints = marginPoints
        self.dpi = dpi
    }

    public var clampedMargin: Double { min(144, max(0, marginPoints)) }
    public var clampedDPI: Int { min(600, max(72, dpi)) }
}
