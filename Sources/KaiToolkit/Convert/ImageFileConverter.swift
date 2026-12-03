import CoreGraphics
import Foundation
import ImageIO
import KaiCore

enum ImageFileConverter {
    enum Failure: LocalizedError {
        case unreadable
        case cannotWrite

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Görsel okunamadı. Kaynak duruyor."
            case .cannotWrite: return "Görsel yazılamadı. Kaynak duruyor."
            }
        }
    }

    static func canWriteWebP() -> Bool {
        let ids = CGImageDestinationCopyTypeIdentifiers() as NSArray
        return ids.contains("org.webmproject.webp") || ids.contains("public.webp")
    }

    static func convert(input: URL, output: URL, options: ImageExportOptions) throws {
        guard let source = CGImageSourceCreateWithURL(input as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw Failure.unreadable
        }
        let size = options.pixelSize(width: image.width, height: image.height)
        let scaled = try redraw(image, width: size.0, height: size.1)
        let type = uti(for: output.pathExtension)
        guard let dest = CGImageDestinationCreateWithURL(output as CFURL, type as CFString, 1, nil) else {
            throw Failure.cannotWrite
        }
        var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: options.quality]
        if options.keepMetadata, let meta = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            for (key, value) in meta where key != kCGImagePropertyOrientation {
                props[key] = value
            }
            props[kCGImageDestinationLossyCompressionQuality] = options.quality
        }
        CGImageDestinationAddImage(dest, scaled, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure.cannotWrite }
    }

    private static func uti(for ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg": return "public.jpeg"
        case "png": return "public.png"
        case "tif", "tiff": return "public.tiff"
        case "heic", "heif": return "public.heic"
        case "webp": return "org.webmproject.webp"
        default: return "public.jpeg"
        }
    }

    private static func redraw(_ image: CGImage, width: Int, height: Int) throws -> CGImage {
        if width == image.width && height == image.height { return image }
        guard let ctx = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { throw Failure.cannotWrite }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let out = ctx.makeImage() else { throw Failure.cannotWrite }
        return out
    }
}
