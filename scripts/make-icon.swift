import AppKit
import Foundation

/// Kai Toolkit ikonu. Vurgu rengi henüz seçilmediği için grafit zemin + beyaz kart simgesi.
/// Kullanım: make-icon <çıktı-klasörü>
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/Icon", isDirectory: true)
let iconset = root.appendingPathComponent("AppIcon.iconset", isDirectory: true)
do {
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}

let specs: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
]

do {
    for (name, pixels) in specs {
        try writePNG(render(pixels), to: iconset.appendingPathComponent("\(name).png"))
    }
    try writePNG(render(1024), to: root.appendingPathComponent("AppIcon-1024.png"))
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
fputs("ikon: \(iconset.path)\n", stderr)

func render(_ pixels: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: pixels, height: pixels))
    image.lockFocus()
    NSColor.clear.setFill()
    NSRect(x: 0, y: 0, width: pixels, height: pixels).fill()

    let inset = pixels * 0.07
    let box = NSRect(x: inset, y: inset, width: pixels - inset * 2, height: pixels - inset * 2)
    let plate = NSBezierPath(roundedRect: box, xRadius: box.width * 0.223, yRadius: box.height * 0.223)
    NSColor(srgbRed: 58 / 255, green: 58 / 255, blue: 62 / 255, alpha: 1).setFill()
    plate.fill()

    let point = max(8, pixels * 0.46)
    let config = NSImage.SymbolConfiguration(pointSize: point, weight: .semibold)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
    if let symbol = NSImage(systemSymbolName: "sdcard.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let side = pixels * 0.52
        let origin = NSPoint(x: (pixels - side) / 2, y: (pixels - side) / 2 - pixels * 0.02)
        symbol.isTemplate = false
        symbol.draw(in: NSRect(origin: origin, size: NSSize(width: side, height: side)),
                    from: .zero, operation: .sourceOver, fraction: 1)
    }
    image.unlockFocus()
    return image
}

func writePNG(_ image: NSImage, to url: URL) throws {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        throw CocoaError(.coderInvalidValue)
    }
    try png.write(to: url, options: .atomic)
}
