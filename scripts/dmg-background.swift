import AppKit
import Foundation

// 640×480 pt. Ok, grafit: vurgu rengi henüz seçilmedi.
let points = NSSize(width: 640, height: 480)
let scale: CGFloat = 2
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "background.png"

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(points.width * scale),
    pixelsHigh: Int(points.height * scale),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("arka plan üretilemedi\n", stderr)
    exit(1)
}
rep.size = points

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSColor(srgbRed: 0xF4 / 255, green: 0xF4 / 255, blue: 0xF5 / 255, alpha: 1).setFill()
NSBezierPath(rect: NSRect(origin: .zero, size: points)).fill()

let accent = NSColor(srgbRed: 0x3A / 255, green: 0x3A / 255, blue: 0x3E / 255, alpha: 1)
let iconCenterFromTop: CGFloat = 198
let arrowY = points.height - iconCenterFromTop
accent.setFill()
NSBezierPath(rect: NSRect(x: 300, y: arrowY - 1.5, width: 22, height: 3)).fill()
let head = NSBezierPath()
head.move(to: NSPoint(x: 318, y: arrowY - 7))
head.line(to: NSPoint(x: 332, y: arrowY))
head.line(to: NSPoint(x: 318, y: arrowY + 7))
head.close()
head.fill()

let title = "Uygulamalar klasörüne sürükle" as NSString
let attrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 18, weight: .semibold),
    .foregroundColor: NSColor(srgbRed: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255, alpha: 1)
]
let box = title.size(withAttributes: attrs)
title.draw(at: NSPoint(x: (points.width - box.width) / 2, y: 148), withAttributes: attrs)

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fputs("arka plan üretilemedi\n", stderr)
    exit(1)
}
do {
    try png.write(to: URL(fileURLWithPath: out))
} catch {
    fputs("\(error)\n", stderr)
    exit(1)
}
