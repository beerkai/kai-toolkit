import Foundation

/// Akış (streaming) destekli xxHash64. Kart yedeklemede kopyalanan her bayt bu hash'ten geçer.
/// Referans: https://github.com/Cyan4973/xxHash/blob/dev/doc/xxhash_spec.md
/// ASC MHL'de "xxh64" olarak yazılır (16 haneli küçük harf hex, big-endian gösterim).
public struct XXH64 {
    private static let p1: UInt64 = 0x9E37_79B1_85EB_CA87
    private static let p2: UInt64 = 0xC2B2_AE3D_27D4_EB4F
    private static let p3: UInt64 = 0x1656_67B1_9E37_79F9
    private static let p4: UInt64 = 0x85EB_CA77_C2B2_AE63
    private static let p5: UInt64 = 0x27D4_EB2F_1656_67C5

    private let seed: UInt64
    private var v1: UInt64
    private var v2: UInt64
    private var v3: UInt64
    private var v4: UInt64
    private var totalLength: UInt64 = 0
    /// 32 baytlık şerit tamamlanmamış artıklar.
    private var buffer: [UInt8] = []

    public init(seed: UInt64 = 0) {
        self.seed = seed
        v1 = seed &+ XXH64.p1 &+ XXH64.p2
        v2 = seed &+ XXH64.p2
        v3 = seed
        v4 = seed &- XXH64.p1
        buffer.reserveCapacity(32)
    }

    /// Tek seferlik hash.
    public static func hash(_ data: Data, seed: UInt64 = 0) -> UInt64 {
        var h = XXH64(seed: seed)
        h.update(data)
        return h.digest()
    }

    public static func hash(_ bytes: [UInt8], seed: UInt64 = 0) -> UInt64 {
        var h = XXH64(seed: seed)
        h.update(bytes)
        return h.digest()
    }

    public mutating func update(_ data: Data) {
        data.withUnsafeBytes { update(raw: $0) }
    }

    public mutating func update(_ bytes: [UInt8]) {
        bytes.withUnsafeBytes { update(raw: $0) }
    }

    public mutating func update(raw: UnsafeRawBufferPointer) {
        let count = raw.count
        guard count > 0, let base = raw.baseAddress else { return }
        totalLength &+= UInt64(count)
        var offset = 0

        // Önce bekleyen artıkları 32'ye tamamla.
        if !buffer.isEmpty {
            let need = 32 - buffer.count
            let take = min(need, count)
            buffer.append(contentsOf: UnsafeRawBufferPointer(start: base, count: take))
            offset = take
            if buffer.count < 32 { return }
            // Yerel kopya: self.buffer okunurken self'i değiştirmek exclusivity ihlali olur.
            let stripe = buffer
            stripe.withUnsafeBytes { consumeStripe($0.baseAddress!) }
            buffer.removeAll(keepingCapacity: true)
        }

        // Tam 32 baytlık şeritler, kopyalamadan.
        while count - offset >= 32 {
            consumeStripe(base + offset)
            offset += 32
        }

        if offset < count {
            buffer.append(contentsOf: UnsafeRawBufferPointer(start: base + offset, count: count - offset))
        }
    }

    public func digest() -> UInt64 {
        var h: UInt64
        if totalLength >= 32 {
            h = rotl(v1, 1) &+ rotl(v2, 7) &+ rotl(v3, 12) &+ rotl(v4, 18)
            h = XXH64.mergeRound(h, v1)
            h = XXH64.mergeRound(h, v2)
            h = XXH64.mergeRound(h, v3)
            h = XXH64.mergeRound(h, v4)
        } else {
            h = seed &+ XXH64.p5
        }
        h &+= totalLength

        buffer.withUnsafeBytes { raw in
            var i = 0
            let n = raw.count
            while n - i >= 8 {
                let k = XXH64.round(0, readLE64(raw, i))
                h ^= k
                h = rotl(h, 27) &* XXH64.p1 &+ XXH64.p4
                i += 8
            }
            if n - i >= 4 {
                h ^= UInt64(readLE32(raw, i)) &* XXH64.p1
                h = rotl(h, 23) &* XXH64.p2 &+ XXH64.p3
                i += 4
            }
            while i < n {
                h ^= UInt64(raw[i]) &* XXH64.p5
                h = rotl(h, 11) &* XXH64.p1
                i += 1
            }
        }

        h ^= h >> 33
        h &*= XXH64.p2
        h ^= h >> 29
        h &*= XXH64.p3
        h ^= h >> 32
        return h
    }

    /// MHL / rapor gösterimi: 16 haneli küçük harf hex.
    public func hexDigest() -> String { XXH64.hex(digest()) }

    public static func hex(_ value: UInt64) -> String {
        let s = String(value, radix: 16)
        return String(repeating: "0", count: max(0, 16 - s.count)) + s
    }

    // MARK: - İç

    private mutating func consumeStripe(_ p: UnsafeRawPointer) {
        v1 = XXH64.round(v1, UInt64(littleEndian: p.loadUnaligned(fromByteOffset: 0, as: UInt64.self)))
        v2 = XXH64.round(v2, UInt64(littleEndian: p.loadUnaligned(fromByteOffset: 8, as: UInt64.self)))
        v3 = XXH64.round(v3, UInt64(littleEndian: p.loadUnaligned(fromByteOffset: 16, as: UInt64.self)))
        v4 = XXH64.round(v4, UInt64(littleEndian: p.loadUnaligned(fromByteOffset: 24, as: UInt64.self)))
    }

    private static func round(_ acc: UInt64, _ input: UInt64) -> UInt64 {
        var a = acc &+ (input &* p2)
        a = (a << 31) | (a >> 33)
        return a &* p1
    }

    private static func mergeRound(_ acc: UInt64, _ val: UInt64) -> UInt64 {
        var a = acc ^ round(0, val)
        a = a &* p1 &+ p4
        return a
    }
}

@inline(__always) private func rotl(_ x: UInt64, _ r: UInt64) -> UInt64 {
    (x << r) | (x >> (64 - r))
}

@inline(__always) private func readLE64(_ raw: UnsafeRawBufferPointer, _ i: Int) -> UInt64 {
    UInt64(littleEndian: raw.loadUnaligned(fromByteOffset: i, as: UInt64.self))
}

@inline(__always) private func readLE32(_ raw: UnsafeRawBufferPointer, _ i: Int) -> UInt32 {
    UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: i, as: UInt32.self))
}
