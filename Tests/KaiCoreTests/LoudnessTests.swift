import XCTest
@testable import KaiCore

final class LoudnessTests: XCTestCase {
    private func sine(_ frequency: Double, amplitude: Double, seconds: Double, sampleRate: Double) -> [Float] {
        let n = Int(seconds * sampleRate)
        return (0..<n).map { Float(amplitude * sin(2 * .pi * frequency * Double($0) / sampleRate)) }
    }

    /// BS.1770: 997 Hz, 0 dBFS sinüs tek kanalda -3.01 LUFS verir.
    func testFullScaleSineMono() throws {
        for sr in [44100.0, 48000.0] {
            let m = LoudnessMeter(sampleRate: sr, channelCount: 1)
            m.process(interleaved: sine(997, amplitude: 1, seconds: 5, sampleRate: sr))
            let lufs = try XCTUnwrap(m.result().integratedLUFS)
            XCTAssertEqual(lufs, -3.01, accuracy: 0.05, "sr \(sr)")
            XCTAssertEqual(m.result().samplePeakDBFS, 0, accuracy: 0.01)
        }
    }

    /// Aynı sinyal iki kanalda: 0 LUFS.
    func testFullScaleSineStereo() throws {
        let s = sine(997, amplitude: 1, seconds: 5, sampleRate: 48000)
        let m = LoudnessMeter(sampleRate: 48000, channelCount: 2)
        m.process(planar: [s, s])
        XCTAssertEqual(try XCTUnwrap(m.result().integratedLUFS), 0, accuracy: 0.05)
    }

    func testMinus23Target() throws {
        let amp = pow(10, (-23 + 3.0103) / 20)
        let m = LoudnessMeter(sampleRate: 48000, channelCount: 1)
        m.process(interleaved: sine(997, amplitude: amp, seconds: 5, sampleRate: 48000))
        XCTAssertEqual(try XCTUnwrap(m.result().integratedLUFS), -23, accuracy: 0.05)
    }

    /// Göreli kapı: -20 LUFS bölüm + -40 LUFS bölüm → sessiz kısım hesaba katılmaz (~-20).
    func testRelativeGate() throws {
        let loud = sine(997, amplitude: pow(10, (-20 + 3.0103) / 20), seconds: 10, sampleRate: 48000)
        let quiet = sine(997, amplitude: pow(10, (-40 + 3.0103) / 20), seconds: 10, sampleRate: 48000)
        let m = LoudnessMeter(sampleRate: 48000, channelCount: 1)
        m.process(interleaved: loud + quiet)
        XCTAssertEqual(try XCTUnwrap(m.result().integratedLUFS), -20.07, accuracy: 0.15)
    }

    /// Parça parça beslemek tek seferde beslemekle aynı sonucu vermeli.
    func testChunkedProcessing() throws {
        let s = sine(440, amplitude: 0.3, seconds: 3, sampleRate: 48000)
        let a = LoudnessMeter(sampleRate: 48000, channelCount: 1)
        a.process(interleaved: s)
        let b = LoudnessMeter(sampleRate: 48000, channelCount: 1)
        var i = 0
        while i < s.count {
            let end = min(s.count, i + 1234)
            b.process(interleaved: Array(s[i..<end]))
            i = end
        }
        XCTAssertEqual(try XCTUnwrap(a.result().integratedLUFS), try XCTUnwrap(b.result().integratedLUFS), accuracy: 1e-9)
    }

    func testSilenceAndShortInput() {
        let silent = LoudnessMeter(sampleRate: 48000, channelCount: 2)
        silent.process(interleaved: [Float](repeating: 0, count: 48000 * 2 * 2))
        XCTAssertNil(silent.result().integratedLUFS)

        let short = LoudnessMeter(sampleRate: 48000, channelCount: 1)
        short.process(interleaved: sine(997, amplitude: 1, seconds: 0.2, sampleRate: 48000))
        XCTAssertNil(short.result().integratedLUFS)
    }
}
