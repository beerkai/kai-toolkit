import XCTest
@testable import KaiCore

final class TranscodeTests: XCTestCase {
    private func preset(_ id: String) -> TranscodePreset { TranscodePreset.builtIn.first { $0.id == id }! }

    func testBuiltInPresetsAreUsable() {
        XCTAssertEqual(Set(TranscodePreset.builtIn.map(\.id)).count, TranscodePreset.builtIn.count)
        for p in TranscodePreset.builtIn {
            XCTAssertTrue(p.avExportPreset != nil || p.ffmpegArguments != nil, p.id)
        }
    }

    func testEngineSelection() {
        // MOV → H.264 web: Apple motoru
        XCTAssertEqual(EngineSelector.decide(inputExtension: "MOV", preset: preset("h264-web"),
                                             preference: .automatic, ffmpegAvailable: false), .use(.apple))
        // MKV Apple'da okunmaz → FFmpeg gerekir
        XCTAssertEqual(EngineSelector.decide(inputExtension: "mkv", preset: preset("h264-web"),
                                             preference: .automatic, ffmpegAvailable: false), .needsFFmpeg)
        XCTAssertEqual(EngineSelector.decide(inputExtension: "mkv", preset: preset("h264-web"),
                                             preference: .automatic, ffmpegAvailable: true), .use(.ffmpeg))
        // ProRes HQ yalnızca FFmpeg
        XCTAssertEqual(EngineSelector.decide(inputExtension: "mov", preset: preset("prores-hq"),
                                             preference: .automatic, ffmpegAvailable: true), .use(.ffmpeg))
        if case .unsupported = EngineSelector.decide(inputExtension: "mov", preset: preset("prores-hq"),
                                                      preference: .appleOnly, ffmpegAvailable: true) {} else {
            XCTFail("appleOnly + yalnızca-FFmpeg ayarı desteklenmemeli")
        }
        XCTAssertEqual(EngineSelector.decide(inputExtension: "mov", preset: preset("h264-web"),
                                             preference: .preferFFmpeg, ffmpegAvailable: true), .use(.ffmpeg))
    }

    func testOutputNamingNeverOverwrites() {
        let p = preset("h264-web")
        XCTAssertEqual(OutputNaming.outputName(inputFileName: "klip.MXF", preset: p, existing: []), "klip_web.mp4")
        XCTAssertEqual(OutputNaming.outputName(inputFileName: "klip.mov", preset: p, existing: ["klip_web.mp4", "Klip_web (2).MP4"]),
                       "klip_web (3).mp4")
        // Sonek yok + aynı uzantı → kaynak ezilmemeli
        XCTAssertEqual(OutputNaming.outputName(inputFileName: "film.mp4", preset: preset("remux-mp4"), existing: ["film.mp4"]),
                       "film_kai.mp4")
    }

    func testFFmpegArguments() {
        let args = FFmpegCommand.arguments(input: "/a b/in.mov", output: "/out/x.mp4", preset: preset("h264-web"))
        XCTAssertEqual(Array(args.prefix(5)), ["-hide_banner", "-nostdin", "-y", "-i", "/a b/in.mov"])
        XCTAssertEqual(args.last, "/out/x.mp4")
        XCTAssertTrue(args.contains("libx264"))
        XCTAssertTrue(args.contains("pipe:1"))
    }

    func testProgressParser() {
        var p = FFmpegProgressParser(durationSeconds: 100)
        XCTAssertEqual(p.fraction, 0)
        for line in ["frame=10", "out_time_us=25000000", "speed=2.5x", "progress=continue"] { p.consume(line: line) }
        XCTAssertEqual(p.fraction ?? -1, 0.25, accuracy: 1e-9)
        XCTAssertEqual(p.speed ?? -1, 2.5, accuracy: 1e-9)
        p.consume(line: "out_time=00:01:02.500000")
        XCTAssertEqual(p.outTimeSeconds, 62.5, accuracy: 1e-9)
        p.consume(line: "out_time_us=N/A")
        XCTAssertEqual(p.outTimeSeconds, 62.5, accuracy: 1e-9)
        p.consume(line: "progress=end")
        XCTAssertEqual(p.fraction, 1)

        let unknown = FFmpegProgressParser(durationSeconds: 0)
        XCTAssertNil(unknown.fraction)
    }
}
