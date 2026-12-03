import XCTest
@testable import KaiCore

final class ConvertCatalogTests: XCTestCase {
    func testCategoryDetection() {
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "HEIC"), .image)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "webp"), .image)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "docx"), .document)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "PDF"), .pdf)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "mov"), .video)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "wav"), .audio)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "xyz"), .unknown)
    }

    func testOfficeNeedsLibreOffice() {
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "xlsx"), .document)
        XCTAssertEqual(ConvertCategory.detect(fileExtension: "PPTX"), .document)
        XCTAssertTrue(ConvertCatalog.needsLibreOffice(fileExtension: "ods"))
        XCTAssertFalse(ConvertCatalog.needsLibreOffice(fileExtension: "docx"))
        XCTAssertTrue(ConvertCatalog.textutilReads("odt"))
        XCTAssertFalse(ConvertCatalog.textutilReads("xlsx"))
    }

    func testImageChoicesExcludeSourceAndKeepWebPVisible() {
        let png = ConvertCatalog.imageChoices(sourceExtension: "PNG", webpWritable: false)
        XCTAssertEqual(png.map(\.id), ["image-jpeg", "image-webp", "image-heic", "image-tiff", "image-same"])
        XCTAssertEqual(png.first { $0.id == "image-jpeg" }?.title, "JPEG")
        XCTAssertEqual(png.first { $0.id == "image-webp" }?.enabled, false)
        XCTAssertEqual(png.first { $0.id == "image-webp" }?.disabledReason, "WebP için FFmpeg gerekli")
        XCTAssertEqual(png.first { $0.id == "image-same" }?.fileExtension, "png")
        XCTAssertFalse(png.contains { $0.title == "PNG" })
        XCTAssertTrue(png.allSatisfy { !$0.id.hasPrefix("h264") })

        let jpeg = ConvertCatalog.imageChoices(sourceExtension: "jpeg", webpWritable: true)
        XCTAssertTrue(jpeg.contains { $0.id == "image-png" && $0.enabled })
        XCTAssertTrue(jpeg.contains { $0.id == "image-webp" && $0.enabled && $0.usesQuality })
        XCTAssertFalse(jpeg.contains { $0.title == "JPEG" })
        XCTAssertEqual(jpeg.first { $0.id == "image-same" }?.usesQuality, true)

        let webp = ConvertCatalog.imageChoices(sourceExtension: "webp", webpWritable: false)
        XCTAssertEqual(webp.first { $0.id == "image-jpeg" }?.enabled, true)
        XCTAssertEqual(webp.first { $0.id == "image-same" }?.enabled, false)

        let heic = ConvertCatalog.imageChoices(sourceExtension: "HEIC", webpWritable: true).map(\.id)
        XCTAssertTrue(heic.contains("image-jpeg"))
        XCTAssertTrue(heic.contains("image-png"))
        let tiff = ConvertCatalog.imageChoices(sourceExtension: "tif", webpWritable: true).map(\.title)
        XCTAssertTrue(tiff.contains("JPEG"))
        XCTAssertTrue(tiff.contains("PNG"))

        XCTAssertEqual(ConvertCatalog.defaultImageChoiceID(sourceExtension: "png", webpWritable: false), "image-jpeg")
        XCTAssertEqual(ConvertCatalog.defaultImageChoiceID(sourceExtension: "jpg", webpWritable: false), "image-png")
    }

    func testWebPWriteIsOptional() {
        let hidden = ConvertCatalog.targets(for: .image, webpWritable: false).map(\.id)
        XCTAssertFalse(hidden.contains("image-webp"))
        let shown = ConvertCatalog.targets(for: .image, webpWritable: true).map(\.id)
        XCTAssertTrue(shown.contains("image-webp"))
        XCTAssertEqual(ConvertCatalog.defaultTargetID(for: .image, webpWritable: false), "image-jpeg")
        XCTAssertTrue(ConvertCatalog.targets(for: .unknown, webpWritable: true).isEmpty)
    }

    func testUniqueCopyStartsAtOneAndSkipsSource() {
        XCTAssertEqual(OutputNaming.uniqueCopy(stem: "foto", ext: "jpg", existing: []), "foto.jpg")
        XCTAssertEqual(OutputNaming.uniqueCopy(stem: "foto", ext: "jpg", existing: ["foto.jpg"]), "foto (1).jpg")
        XCTAssertEqual(OutputNaming.uniqueCopy(stem: "foto", ext: "jpg", existing: ["foto.jpg", "foto (1).jpg"]), "foto (2).jpg")
        XCTAssertEqual(OutputNaming.uniqueCopy(stem: "Foto", ext: "jpg", existing: ["FOTO (1).JPG"]), "Foto.jpg")
    }

    func testOutputFolderPolicy() {
        let file = URL(fileURLWithPath: "/Kart/DCIM/C0001.MP4")
        let beside = OutputFolder.besideSource(file: file)
        XCTAssertEqual(beside.lastPathComponent, "Donusturulen")
        XCTAssertEqual(OutputFolder.resolve(policy: .besideSource, source: file, lastChosen: nil, asked: nil)?.path, beside.path)
        let chosen = URL(fileURLWithPath: "/Arsiv/cikti", isDirectory: true)
        XCTAssertEqual(OutputFolder.resolve(policy: .lastChosen, source: file, lastChosen: chosen, asked: nil)?.path, chosen.path)
        XCTAssertEqual(OutputFolder.resolve(policy: .lastChosen, source: file, lastChosen: nil, asked: nil)?.path, beside.path)
        XCTAssertNil(OutputFolder.resolve(policy: .askEachTime, source: file, lastChosen: chosen, asked: nil))
        XCTAssertEqual(OutputFolder.resolve(policy: .askEachTime, source: file, lastChosen: nil, asked: chosen)?.path, chosen.path)
    }

    func testImageResizeDoesNotEnlargeLongEdge() {
        let original = ImageExportOptions(resize: .original)
        XCTAssertEqual(original.pixelSize(width: 4000, height: 2000).0, 4000)
        let edge = ImageExportOptions(resize: .longEdge(1920))
        XCTAssertEqual(edge.pixelSize(width: 4000, height: 2000).0, 1920)
        XCTAssertEqual(edge.pixelSize(width: 800, height: 600).0, 800)
        let percent = ImageExportOptions(resize: .percent(50))
        XCTAssertEqual(percent.pixelSize(width: 4000, height: 2000).0, 2000)
        XCTAssertEqual(percent.pixelSize(width: 4000, height: 2000).1, 1000)
    }

    func testDocumentRoutesAndClamps() {
        XCTAssertTrue(ConvertCatalog.documentCanConvert(to: "doc-pdf"))
        XCTAssertFalse(ConvertCatalog.documentCanConvert(to: "image-jpeg"))
        XCTAssertFalse(ConvertCatalog.documentLimitNote.isEmpty)
        XCTAssertEqual(SettingsRules.clampParallel(0), 1)
        XCTAssertEqual(SettingsRules.clampParallel(9), 4)
        XCTAssertEqual(SettingsRules.clampQuality(2), 1)
        XCTAssertEqual(SettingsRules.clampLongEdge(-3), 0)
        XCTAssertEqual(SettingsRules.clampPercent(0), 1)
        XCTAssertTrue(VersionCompare.isNewer("v0.2.0", than: "0.1.9"))
        XCTAssertFalse(VersionCompare.isNewer("0.1.0", than: "0.1.0"))
        XCTAssertEqual(PDFBuildPlan(page: .a4, marginPoints: 36, dpi: 150).clampedDPI, 150)
        XCTAssertEqual(PDFBuildPlan(dpi: 10).clampedDPI, 72)
    }
}