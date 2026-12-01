import AppKit
import Foundation
import ImageIO
import KaiCore
import PDFKit

enum PDFComposer {
    enum Failure: LocalizedError {
        case empty
        case unreadable(String)
        case cannotWrite

        var errorDescription: String? {
            switch self {
            case .empty: return "PDF için dosya yok."
            case .unreadable(let name): return "\(name) okunamadı. Kaynak duruyor."
            case .cannotWrite: return "PDF yazılamadı. Kaynak duruyor."
            }
        }
    }

    static func imagesToPDF(files: [URL], output: URL, plan: PDFBuildPlan) throws {
        guard !files.isEmpty else { throw Failure.empty }
        let doc = PDFDocument()
        for file in files {
            guard let image = NSImage(contentsOf: file) else { throw Failure.unreadable(file.lastPathComponent) }
            let page = pdfPage(image: image, plan: plan)
            doc.insert(page, at: doc.pageCount)
        }
        guard doc.write(to: output) else { throw Failure.cannotWrite }
    }

    static func merge(pdfs: [URL], output: URL) throws {
        guard pdfs.count >= 2 else { throw Failure.empty }
        let doc = PDFDocument()
        for file in pdfs {
            guard let part = PDFDocument(url: file) else { throw Failure.unreadable(file.lastPathComponent) }
            for index in 0..<part.pageCount {
                guard let page = part.page(at: index) else { continue }
                doc.insert(page, at: doc.pageCount)
            }
        }
        guard doc.pageCount > 0, doc.write(to: output) else { throw Failure.cannotWrite }
    }

    /// Her sayfa ayrı dosya. Ad çakışmasında ` (1)`.
    static func exportPages(pdf: URL, folder: URL, format: String, plan: PDFBuildPlan, existing: inout Set<String>) throws -> [URL] {
        guard let doc = PDFDocument(url: pdf) else { throw Failure.unreadable(pdf.lastPathComponent) }
        let stem = pdf.deletingPathExtension().lastPathComponent
        let scale = CGFloat(plan.clampedDPI) / 72
        var written: [URL] = []
        for index in 0..<doc.pageCount {
            guard let page = doc.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let pixel = NSSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
            let image = NSImage(size: pixel)
            image.lockFocus()
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fill(CGRect(origin: .zero, size: pixel))
                ctx.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: ctx)
            }
            image.unlockFocus()
            guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { continue }
            let name = OutputNaming.uniqueCopy(stem: "\(stem)-sayfa-\(index + 1)", ext: format, existing: existing)
            let url = folder.appendingPathComponent(name)
            let data: Data?
            if format == "jpg" {
                data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
            } else {
                data = rep.representation(using: .png, properties: [:])
            }
            guard let data else { throw Failure.cannotWrite }
            try data.write(to: url, options: .atomic)
            existing.insert(name)
            written.append(url)
        }
        guard !written.isEmpty else { throw Failure.cannotWrite }
        return written
    }

    private static func pdfPage(image: NSImage, plan: PDFBuildPlan) -> PDFPage {
        let margin = CGFloat(plan.clampedMargin)
        if let fixed = plan.page.points {
            let pageRect = CGRect(x: 0, y: 0, width: fixed.width, height: fixed.height)
            let fitted = aspectFit(image.size, into: pageRect.insetBy(dx: margin, dy: margin))
            let canvas = NSImage(size: pageRect.size)
            canvas.lockFocus()
            NSColor.white.setFill()
            pageRect.fill()
            image.draw(in: fitted)
            canvas.unlockFocus()
            return PDFPage(image: canvas) ?? PDFPage()
        }
        let size = NSSize(width: image.size.width + margin * 2, height: image.size.height + margin * 2)
        let canvas = NSImage(size: size)
        canvas.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        image.draw(in: NSRect(x: margin, y: margin, width: image.size.width, height: image.size.height))
        canvas.unlockFocus()
        return PDFPage(image: canvas) ?? PDFPage()
    }

    private static func aspectFit(_ size: NSSize, into bounds: CGRect) -> CGRect {
        let scale = min(bounds.width / max(size.width, 1), bounds.height / max(size.height, 1))
        let w = size.width * scale
        let h = size.height * scale
        return CGRect(x: bounds.midX - w / 2, y: bounds.midY - h / 2, width: w, height: h)
    }
}
