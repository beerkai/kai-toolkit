import XCTest
@testable import KaiCore

final class DeliveryTests: XCTestCase {
    private func youtube() -> DeliverySpec { DeliverySpec.builtIn.first { $0.id == "youtube-1080" }! }
    private func broadcast() -> DeliverySpec { DeliverySpec.builtIn.first { $0.id == "broadcast-r128" }! }

    private func goodYouTubeFile() -> MediaInfo {
        MediaInfo(fileName: "film.mp4", container: "MP4", fileSize: 500_000_000, durationSeconds: 90,
                  video: [VideoTrackInfo(codec: "avc1", width: 1920, height: 1080, frameRate: 25)],
                  audio: [AudioTrackInfo(codec: "aac ", sampleRate: 48000, channels: 2)],
                  loudness: LoudnessResult(integratedLUFS: -14.4, samplePeakDBFS: -1.5, measuredSeconds: 90))
    }

    func testPassingFile() {
        let v = DeliveryChecker.check(goodYouTubeFile(), against: youtube())
        XCTAssertFalse(v.hasFailures, "\(v.checks.filter { $0.status != .pass })")
        XCTAssertFalse(v.hasWarnings)
        XCTAssertEqual(v.summary, "Uygun")
    }

    func testWrongResolutionFails() {
        var f = goodYouTubeFile()
        f.video[0].width = 1280; f.video[0].height = 720
        let v = DeliveryChecker.check(f, against: youtube())
        XCTAssertEqual(v.checks.first { $0.id == "resolution" }?.status, .fail)
        XCTAssertEqual(v.summary, "Uygun değil")
    }

    func testAdvisoryLoudnessWarnsOnly() {
        var f = goodYouTubeFile()
        f.loudness = LoudnessResult(integratedLUFS: -9, samplePeakDBFS: -0.2, measuredSeconds: 90)
        let v = DeliveryChecker.check(f, against: youtube())
        XCTAssertEqual(v.checks.first { $0.id == "loudness" }?.status, .warn)
        XCTAssertEqual(v.checks.first { $0.id == "peak" }?.status, .warn)
        XCTAssertEqual(v.summary, "Uyarılarla uygun")
    }

    func testBroadcastLoudnessIsStrict() {
        let f = MediaInfo(fileName: "master.mov", container: "mov", fileSize: 1, durationSeconds: 30,
                          video: [VideoTrackInfo(codec: "apch", width: 1920, height: 1080, frameRate: 25)],
                          audio: [AudioTrackInfo(codec: "lpcm", sampleRate: 48000, channels: 2)],
                          loudness: LoudnessResult(integratedLUFS: -21.9, samplePeakDBFS: -3, measuredSeconds: 30))
        let v = DeliveryChecker.check(f, against: broadcast())
        XCTAssertEqual(v.checks.first { $0.id == "loudness" }?.status, .fail)
        XCTAssertEqual(v.checks.first { $0.id == "vcodec" }?.status, .pass)
    }

    func testFrameRateTolerance() {
        var f = goodYouTubeFile()
        f.video[0].frameRate = 30000.0 / 1001.0
        XCTAssertEqual(DeliveryChecker.check(f, against: youtube()).checks.first { $0.id == "fps" }?.status, .pass)
        let strict = DeliverySpec(id: "x", name: "x", frameRates: [30])
        XCTAssertEqual(DeliveryChecker.check(f, against: strict).checks.first { $0.id == "fps" }?.status, .fail)
    }

    func testMissingLoudnessIsSkipped() {
        var f = goodYouTubeFile()
        f.loudness = nil
        let v = DeliveryChecker.check(f, against: youtube())
        XCTAssertEqual(v.checks.first { $0.id == "loudness" }?.status, .skipped)
    }

    func testMissingAudioTrackFails() {
        var f = goodYouTubeFile()
        f.audio = []
        XCTAssertEqual(DeliveryChecker.check(f, against: youtube()).checks.first { $0.id == "audio" }?.status, .fail)
    }

    func testBuiltInSpecsHaveUniqueIDs() {
        XCTAssertEqual(Set(DeliverySpec.builtIn.map(\.id)).count, DeliverySpec.builtIn.count)
    }
}
