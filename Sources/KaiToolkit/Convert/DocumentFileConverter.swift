import AppKit
import CoreText
import Foundation
import KaiCore
import PDFKit
import ToolsKit

enum DocumentFileConverter {
    enum Failure: LocalizedError {
        case textutil(Int32)
        case unreadable
        case libreOfficeNeeded

        var errorDescription: String? {
            switch self {
            case .textutil(let code): return "textutil dönüşümü başarısız oldu (\(code)). Kaynak duruyor."
            case .unreadable: return "Belge okunamadı. Kaynak duruyor."
            case .libreOfficeNeeded: return "LibreOffice gerekli – indir. Bu biçim textutil ile açılamıyor."
            }
        }
    }

    static func convert(input: URL, output: URL) throws {
        let ext = input.pathExtension
        let format = output.pathExtension.lowercased()
        if ext.lowercased() == "pdf" {
            try pdfToDocument(input: input, output: output, format: format)
            return
        }
        if ConvertCatalog.needsLibreOffice(fileExtension: ext) {
            guard LibreOfficeLocator.soffice != nil else { throw Failure.libreOfficeNeeded }
            try LibreOfficeRunner.convert(input: input, output: output)
            return
        }
        if format == "pdf", LibreOfficeLocator.soffice != nil {
            try LibreOfficeRunner.convert(input: input, output: output)
            return
        }
        if format == "pdf" {
            try writePDF(input: input, output: output)
            return
        }
        guard ConvertCatalog.textutilReads(ext) else { throw Failure.libreOfficeNeeded }
        try runTextutil(input: input, output: output, format: format)
    }

    private static func pdfToDocument(input: URL, output: URL, format: String) throws {
        guard let document = PDFDocument(url: input) else { throw Failure.unreadable }
        let text = document.string ?? ""
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, LibreOfficeLocator.soffice != nil {
            try LibreOfficeRunner.convert(input: input, output: output)
            return
        }
        let txt = FileManager.default.temporaryDirectory.appendingPathComponent("kai-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: txt) }
        try text.write(to: txt, atomically: true, encoding: .utf8)
        if format == "txt" {
            if FileManager.default.fileExists(atPath: output.path) { try FileManager.default.removeItem(at: output) }
            try FileManager.default.copyItem(at: txt, to: output)
            return
        }
        try runTextutil(input: txt, output: output, format: format)
    }

    private static func runTextutil(input: URL, output: URL, format: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/textutil")
        process.arguments = ["-convert", format, "-output", output.path, input.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: output.path) else {
            try? FileManager.default.removeItem(at: output)
            throw Failure.textutil(process.terminationStatus)
        }
    }

    /// textutil PDF yazamaz. RTF okunur, sade sayfalara çizilir. Karmaşık düzen korunmaz.
    private static func writePDF(input: URL, output: URL) throws {
        let rtf = FileManager.default.temporaryDirectory.appendingPathComponent("kai-\(UUID().uuidString).rtf")
        defer { try? FileManager.default.removeItem(at: rtf) }
        try runTextutil(input: input, output: rtf, format: "rtf")
        let text = try NSAttributedString(url: rtf, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let margin: CGFloat = 54
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        var consumed = 0
        let length = text.length
        var media = page
        guard let consumer = CGDataConsumer(url: output as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &media, auxiliaryInfo: nil) else {
            throw Failure.unreadable
        }
        while consumed < length {
            let content = CGRect(x: margin, y: margin, width: page.width - margin * 2, height: page.height - margin * 2)
            let path = CGPath(rect: content, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: consumed, length: 0), path, nil)
            let visible = CTFrameGetVisibleStringRange(frame)
            if visible.length == 0 { break }
            ctx.beginPDFPage(nil)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: page.height)
            ctx.scaleBy(x: 1, y: -1)
            CTFrameDraw(frame, ctx)
            ctx.restoreGState()
            ctx.endPDFPage()
            consumed += visible.length
        }
        ctx.closePDF()
        guard consumed > 0, FileManager.default.fileExists(atPath: output.path) else { throw Failure.unreadable }
    }
}
