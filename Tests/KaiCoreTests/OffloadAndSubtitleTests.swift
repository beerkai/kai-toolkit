import XCTest
@testable import KaiCore

final class OffloadModelTests: XCTestCase {
    func testIgnoredFiles() {
        XCTAssertTrue(OffloadFilter.isIgnored(relativePath: ".DS_Store"))
        XCTAssertTrue(OffloadFilter.isIgnored(relativePath: "DCIM/._A001.MOV"))
        XCTAssertTrue(OffloadFilter.isIgnored(relativePath: ".Spotlight-V100/Store-V2/x"))
        XCTAssertFalse(OffloadFilter.isIgnored(relativePath: "PRIVATE/M4ROOT/CLIP/C0001.MP4"))
    }

    func testDestinationSubfolder() {
        let d = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 9))!
        let s = OffloadSettings(project: "Bal Reklamı", cardLabel: "A001")
        XCTAssertEqual(OffloadPlanner.destinationSubfolder(settings: s, date: d), "20261201_Bal_Reklami/A001")
        let empty = OffloadSettings(project: "", cardLabel: "")
        XCTAssertEqual(OffloadPlanner.destinationSubfolder(settings: empty, date: d), "20261201_Proje/Kart")
    }

    func testInsufficientSpace() {
        let short = OffloadPlanner.insufficientSpace(totalBytes: 100_000,
                                                     freeBytesByDestination: ["/A": 101_000, "/B": 103_000])
        XCTAssertEqual(short, ["/A"]) // %2 pay: 102_000 gerekir
    }

    func testReportSafety() {
        let file = OffloadFile(relativePath: "C0001.MP4", size: 10)
        let ok = OffloadFileResult(file: file, sourceHash: "aa", destinations: ["/A": .verified, "/B": .verified])
        let bad = OffloadFileResult(file: file, sourceHash: "aa",
                                    destinations: ["/A": .verified, "/B": .mismatch(expected: "aa", actual: "bb")])
        let base = OffloadReport(settings: OffloadSettings(), sourceRoot: "/card", destinationRoots: ["/A", "/B"],
                                 startedAt: Date(), finishedAt: Date(), results: [ok])
        XCTAssertTrue(base.isSafeToFormat)
        var failed = base
        failed.results = [ok, bad]
        XCTAssertFalse(failed.isSafeToFormat)
        XCTAssertEqual(failed.failedCount, 1)
        XCTAssertTrue(failed.plainTextSummary().contains("FORMATLAMA"))
        XCTAssertTrue(failed.csv().hasPrefix("path,size,xxh64,status\n\"C0001.MP4\",10,aa,OK\n"))
        var empty = base
        empty.results = []
        XCTAssertFalse(empty.isSafeToFormat)
    }

    func testMHL() {
        let d = Date(timeIntervalSince1970: 1_764_581_400) // 2025-12-01T09:30:00Z
        let xml = MHLWriter.xml(entries: [.init(relativePath: "A&B/<clip>.mov", size: 42, modificationDate: nil, xxh64: "0123456789abcdef")],
                                creator: .init(toolVersion: "0.1.0", hostName: "mac"), date: d, ignorePatterns: [".DS_Store"])
        XCTAssertTrue(xml.contains("<hashlist version=\"2.0\" xmlns=\"urn:ASC:MHL:v2.0\">"))
        XCTAssertTrue(xml.contains("<path size=\"42\">A&amp;B/&lt;clip&gt;.mov</path>"))
        XCTAssertTrue(xml.contains("<xxh64 action=\"original\" hashdate=\"2025-12-01T09:30:00Z\">0123456789abcdef</xxh64>"))
        XCTAssertEqual(MHLWriter.fileName(generation: 1, folderName: "A001", date: d), "0001_A001_2025-12-01_093000Z.mhl")
    }
}

final class SubtitleTests: XCTestCase {
    func testSRT() {
        let doc = SubtitleDocument(language: "tr", segments: [
            SubtitleSegment(start: 1.5, end: 3.25, text: "Merhaba"),
            SubtitleSegment(start: 0, end: 1.6, text: "  İlk  "),
            SubtitleSegment(start: 4, end: 4, text: "boş süre"),
            SubtitleSegment(start: 5, end: 6, text: "   ")
        ])
        XCTAssertEqual(doc.srt(), "1\n00:00:00,000 --> 00:00:01,500\nİlk\n\n2\n00:00:01,500 --> 00:00:03,250\nMerhaba\n\n")
        XCTAssertTrue(doc.vtt().hasPrefix("WEBVTT\n\n00:00:00.000 --> 00:00:01.500\n"))
    }

    func testWrap() {
        XCTAssertEqual(SubtitleLayout.wrap("kısa satır", maxLineLength: 42), ["kısa satır"])
        let lines = SubtitleLayout.wrap("Bu altyazı satırı kırk iki karakterden kesinlikle daha uzun olacak", maxLineLength: 42)
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines.allSatisfy { $0.count <= 42 })
    }

    func testTimecode() {
        XCTAssertEqual(Timecode.srt(3661.5), "01:01:01,500")
        XCTAssertEqual(Timecode.vtt(0.0004), "00:00:00.000")
        XCTAssertEqual(Timecode.duration(3725), "1:02:05")
        XCTAssertEqual(Timecode.duration(65), "1:05")
        // String(format:) nokta basıyordu; arayüz Türkçe "1,2 GB" ister. Test silinmedi, beklenen değer güncellendi.
        XCTAssertEqual(ByteFormat.string(1_234_567_890), "1,2 GB")
        XCTAssertEqual(ByteFormat.string(183_400_000_000), "183,4 GB")
        XCTAssertEqual(ByteFormat.string(999), "999 B")
    }
}
