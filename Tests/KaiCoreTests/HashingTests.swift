import XCTest
@testable import KaiCore

final class XXH64Tests: XCTestCase {
    // Referans değerler python-xxhash 3.x ile üretildi.
    func testKnownVectors() {
        XCTAssertEqual(XXH64.hex(XXH64.hash([UInt8]())), "ef46db3751d8e999")
        XCTAssertEqual(XXH64.hex(XXH64.hash(Array("a".utf8))), "d24ec4f1a98c6e5b")
        XCTAssertEqual(XXH64.hex(XXH64.hash(Array("abc".utf8))), "44bc2cf5ad770999")
        XCTAssertEqual(XXH64.hex(XXH64.hash(Array("Nobody inspects the spammish repetition".utf8))), "fbcea83c8a378bf1")
        XCTAssertEqual(XXH64.hex(XXH64.hash(Array("abc".utf8), seed: 42)), "13c1d910702770e6")
        let ramp = (0..<1024).map { UInt8($0 % 256) }
        XCTAssertEqual(XXH64.hex(XXH64.hash(ramp)), "6f3914f18fe4df57")
    }

    /// Parça boyutu ne olursa olsun akış sonucu tek seferlik hash ile aynı olmalı.
    func testStreamingMatchesOneShot() {
        var rng = SplitMix64(seed: 7)
        for length in [0, 1, 3, 4, 7, 8, 15, 31, 32, 33, 63, 64, 65, 100, 1000, 4097] {
            let data = (0..<length).map { _ in UInt8(truncatingIfNeeded: rng.next()) }
            let expected = XXH64.hash(data)
            for chunk in [1, 5, 31, 32, 33, 1 << 16] {
                var h = XXH64()
                var i = 0
                while i < data.count {
                    let end = min(data.count, i + chunk)
                    h.update(Array(data[i..<end]))
                    i = end
                }
                XCTAssertEqual(h.digest(), expected, "length \(length) chunk \(chunk)")
            }
        }
    }

    func testHexIsZeroPadded() {
        XCTAssertEqual(XXH64.hex(0xff), "00000000000000ff")
    }
}

/// Testler için deterministik üreteç.
struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
