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