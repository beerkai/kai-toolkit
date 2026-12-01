import AppKit
import Foundation

/// kai. wordmark. Kare 1024 referansı:
/// squircle inset %7, köşe 0.223, gradyan #FC4B2C → #EE2C1C,
/// "kai" #FDFAF3, nokta #4A4849.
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
    let top = NSColor(srgbRed: 0xFC / 255, green: 0x4B / 255, blue: 0x2C / 255, alpha: 1)
    let bottom = NSColor(srgbRed: 0xEE / 255, green: 0x2C / 255, blue: 0x1C / 255, alpha: 1)
    NSGradient(colors: [bottom, top])?.draw(in: plate, angle: 90)

    let fontSize = pixels * (360.0 / 1024.0)
    let font = roundedBold(fontSize)
    let cream = NSColor(srgbRed: 0xFD / 255, green: 0xFA / 255, blue: 0xF3 / 255, alpha: 1)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: cream,
        .kern: -0.022 * fontSize
    ]
    let word = "kai" as NSString
    let wordSize = word.size(withAttributes: attrs)
    // Referansta metin ortası x=478 (ortadan sola), dikey merkez tuval ortası.
    let anchorX = pixels * (478.0 / 1024.0)
    let baseline = pixels / 2 - (font.ascender + font.descender) / 2
    word.draw(at: NSPoint(x: anchorX - wordSize.width / 2, y: baseline), withAttributes: attrs)

    var dotRadius = pixels * (32.0 / 1024.0)
    if pixels <= 16 { dotRadius = max(dotRadius, 1.7) }
    else if pixels <= 32 { dotRadius = max(dotRadius, 2.4) }
    let dot = NSRect(
        x: pixels * (782.0 / 1024.0) - dotRadius,
        y: pixels * ((1024.0 - 622.0) / 1024.0) - dotRadius,
        width: dotRadius * 2,
        height: dotRadius * 2
    )
    NSColor(srgbRed: 0x4A / 255, green: 0x48 / 255, blue: 0x49 / 255, alpha: 1).setFill()
    NSBezierPath(ovalIn: dot).fill()

    image.unlockFocus()
    return image
}

func roundedBold(_ size: CGFloat) -> NSFont {
    let bold = NSFont.systemFont(ofSize: size, weight: .bold)
    if let rounded = bold.fontDescriptor.withDesign(.rounded),
       let font = NSFont(descriptor: rounded, size: size) {
        return font
    }
    return bold
}

func writePNG(_ image: NSImage, to url: URL) throws {
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        throw CocoaError(.coderInvalidValue)
    }
    try png.write(to: url, options: .atomic)
}
