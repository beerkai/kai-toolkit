import XCTest
import Foundation
import KaiCore
import MediaKit
import OffloadKit

/// Kart, disk ve kamera olmadan CI'da çalışan uçtan uca testler.
/// Klipler `scripts/fixtures.sh` ile üretilir (Build işi ffmpeg kurar).
final class IntegrationTests: XCTestCase {
    private var temp: URL!

    override func setUpWithError() throws {
        temp = FileManager.default.temporaryDirectory.appendingPathComponent("kai-it-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        FileCopier.afterWriteForTesting = nil
    }

    override func tearDownWithError() throws {
        FileCopier.afterWriteForTesting = nil
        try? FileManager.default.removeItem(at: temp)
    }

    func testOffloadTwoDestinationsIsSafeAndSkipsSystemFiles() async throws {
        let card = try fixturesCard()
        let destA = temp.appendingPathComponent("disk-a", isDirectory: true)
        let destB = temp.appendingPathComponent("disk-b", isDirectory: true)
        let engine = OffloadEngine(source: card, destinationRoots: [destA, destB],
                                   settings: settings(), appVersion: "test")
        let report = try await engine.run { _ in }

        XCTAssertTrue(report.isSafeToFormat, report.plainTextSummary())
        XCTAssertEqual(report.failedCount, 0)
        XCTAssertEqual(report.results.count, 3, "C0001, C0002 ve CLIPINFO kopyalanmalı; sistem dosyaları değil")

        for root in report.destinationRoots.map({ URL(fileURLWithPath: $0) }) {
            let names = try relativeNames(under: root)
            XCTAssertTrue(names.contains { $0.hasSuffix("C0001.MP4") && !$0.contains("._") })
            XCTAssertTrue(names.contains { $0.hasSuffix("C0002.MOV") })
            XCTAssertFalse(names.contains { $0 == ".DS_Store" || $0.hasSuffix("/.DS_Store") || $0.hasPrefix("._") || $0.contains("/._") })
            let mhl = try FileManager.default.contentsOfDirectory(at: root.appendingPathComponent("ascmhl"), includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "mhl" }
            XCTAssertEqual(mhl.count, 1)
            let xml = try String(contentsOf: mhl[0], encoding: .utf8)
            let paths = xml.split(separator: "\n").filter { $0.contains("<path") }
            XCTAssertTrue(paths.contains { $0.contains("C0001.MP4") })
            XCTAssertFalse(paths.contains { $0.contains("._") || $0.contains(".DS_Store") })
        }
    }

    func testCorruptedDestinationIsMismatchAndNotSafe() async throws {
        let card = try fixturesCard()
        let destA = temp.appendingPathComponent("good", isDirectory: true)
        let destB = temp.appendingPathComponent("bad", isDirectory: true)
        let badPath = destB.path
        FileCopier.afterWriteForTesting = { part in
            guard part.path.contains(badPath) else { return }
            var data = (try? Data(contentsOf: part)) ?? Data()
            if data.isEmpty {
                data = Data([0xFF])
            } else {
                data[0] ^= 0x5A
            }
            try? data.write(to: part)
        }
        let engine = OffloadEngine(source: card, destinationRoots: [destA, destB],
                                   settings: settings(), appVersion: "test")
        let report = try await engine.run { _ in }

        XCTAssertFalse(report.isSafeToFormat, report.plainTextSummary())
        let mismatches = report.results.flatMap { $0.destinations.values }.filter {
            if case .mismatch = $0 { return true }
            return false
        }
        XCTAssertFalse(mismatches.isEmpty, report.plainTextSummary())
    }

    func testBroadcastClipLoudnessAndDelivery() async throws {
        let url = try fixture("clips/broadcast-23.mov")
        var info = try await MediaProbe.probe(url)
        let loudness = try await LoudnessReader.measure(url)
        let measured = try XCTUnwrap(loudness.integratedLUFS, "entegrasyon LUFS ölçülemedi")
        XCTAssertEqual(measured, -23, accuracy: 0.5, "ölçülen \(measured) LUFS")
        info.loudness = loudness

        let spec = try XCTUnwrap(DeliverySpec.builtIn.first { $0.id == "broadcast-r128" })
        let verdict = DeliveryChecker.check(info, against: spec)
        let detail = verdict.checks.map { "\($0.id): \($0.actual) [\($0.status.rawValue)] beklenen \($0.expected)" }.joined(separator: "\n")
        let loudnessCheck = try XCTUnwrap(verdict.checks.first { $0.id == "loudness" })
        XCTAssertEqual(loudnessCheck.status, .pass, detail)
        XCTAssertFalse(verdict.hasFailures, detail)
        XCTAssertEqual(verdict.summary, "Uygun", detail)
    }

    func testAppleTranscoderWebMatchesDuration() async throws {
        let input = try fixture("clips/broadcast-23.mov")
        let source = try await MediaProbe.probe(input)
        let preset = try XCTUnwrap(TranscodePreset.builtIn.first { $0.id == "h264-web" })
        let output = temp.appendingPathComponent("web.mp4")
        try await AppleTranscoder.export(input: input, output: output, preset: preset) { _ in }
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path))
        let exported = try await MediaProbe.probe(output)
        XCTAssertEqual(exported.durationSeconds, source.durationSeconds, accuracy: 0.1,
                       "çıktı \(exported.durationSeconds) sn, kaynak \(source.durationSeconds) sn")
        XCTAssertFalse(exported.video.isEmpty)
    }

    // MARK: - Yardımcılar

    private func settings() -> OffloadSettings {
        OffloadSettings(folderPattern: "{date:yyyyMMdd}_{project}/{card}",
                        project: "Test", cardLabel: "A001",
                        verifyByReadBack: true, writeMHL: true)
    }

    private func fixturesRoot() throws -> URL {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
        let card = root.appendingPathComponent("card")
        if !FileManager.default.fileExists(atPath: card.path) {
            XCTFail("Fixtures yok. scripts/fixtures.sh çalışmamış: \(root.path)")
            throw CocoaError(.fileNoSuchFile)
        }
        return root
    }

    private func fixturesCard() throws -> URL {
        try fixturesRoot().appendingPathComponent("card", isDirectory: true)
    }

    private func fixture(_ relative: String) throws -> URL {
        let url = try fixturesRoot().appendingPathComponent(relative)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), url.path)
        return url
    }

    private func relativeNames(under root: URL) throws -> [String] {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else {
            return []
        }
        let prefix = root.standardizedFileURL.path
        var names: [String] = []
        for case let url as URL in enumerator {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey])
            guard values.isRegularFile == true else { continue }
            var rel = url.standardizedFileURL.path
            if rel.hasPrefix(prefix) { rel.removeFirst(prefix.count) }
            while rel.hasPrefix("/") { rel.removeFirst() }
            names.append(rel)
        }
        return names
    }
}
