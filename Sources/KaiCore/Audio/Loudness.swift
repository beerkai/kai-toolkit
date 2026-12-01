import Foundation

/// ITU-R BS.1770-4 / EBU R128 entegre loudness (LUFS) ölçer. Saf Swift, akış destekli.
///
/// - K-ağırlıklı filtre (iki biquad), katsayılar her örnekleme hızı için yeniden hesaplanır
///   (libebur128 / pyloudnorm ile aynı yöntem).
/// - 400 ms bloklar, %75 örtüşme (100 ms adım), -70 LUFS mutlak ve -10 LU göreli kapı.
/// - Örnek tepe (sample peak) dBFS. True peak (4× oversampling) TASK-D3.
public final class LoudnessMeter {
    public let sampleRate: Double
    public let channelCount: Int
    /// BS.1770 kanal ağırlıkları. Varsayılan: L, R, C = 1.0; surround = 1.41; LFE = 0.
    public let weights: [Double]

    private var stage1: [Biquad]
    private var stage2: [Biquad]
    private let subBlockLength: Int
    private var subBlockFill = 0
    private var subBlockSums: [Double]
    /// Her 100 ms alt blok için ağırlıklı ortalama kare enerji.
    private var subBlockEnergies: [Double] = []
    private var peak: Double = 0

    public init(sampleRate: Double, channelCount: Int, weights: [Double]? = nil) {
        precondition(sampleRate > 0 && channelCount > 0)
        self.sampleRate = sampleRate
        self.channelCount = channelCount
        self.weights = weights ?? LoudnessMeter.defaultWeights(channelCount: channelCount)
        let (s1, s2) = LoudnessMeter.kWeightingCoefficients(sampleRate: sampleRate)
        stage1 = Array(repeating: s1, count: channelCount)
        stage2 = Array(repeating: s2, count: channelCount)
        subBlockLength = max(1, Int((sampleRate * 0.1).rounded()))
        subBlockSums = Array(repeating: 0, count: channelCount)
    }

    /// 1–2 kanal: 1.0; 5.1 (L R C LFE Ls Rs): [1, 1, 1, 0, 1.41, 1.41]. Diğerleri: 1.0.
    public static func defaultWeights(channelCount: Int) -> [Double] {
        if channelCount == 6 { return [1, 1, 1, 0, 1.41, 1.41] }
        return Array(repeating: 1.0, count: channelCount)
    }

    /// Araya geçmiş (interleaved) Float32 örnekler: [L0, R0, L1, R1, ...].
    public func process(interleaved samples: UnsafeBufferPointer<Float>) {
        let frames = samples.count / channelCount
        var index = 0
        for _ in 0..<frames {
            for c in 0..<channelCount {
                let x = Double(samples[index])
                index += 1
                let ax = abs(x)
                if ax > peak { peak = ax }
                let y = stage2[c].process(stage1[c].process(x))
                subBlockSums[c] += y * y
            }
            subBlockFill += 1
            if subBlockFill == subBlockLength { closeSubBlock() }
        }
    }

    public func process(interleaved samples: [Float]) {
        samples.withUnsafeBufferPointer { process(interleaved: $0) }
    }

    /// Kanal başına ayrı diziler (planar). Tüm dizilerin uzunluğu aynı olmalı.
    public func process(planar channels: [[Float]]) {
        precondition(channels.count == channelCount)
        guard let frames = channels.first?.count else { return }
        var interleaved = [Float](repeating: 0, count: frames * channelCount)
        for f in 0..<frames {
            for c in 0..<channelCount { interleaved[f * channelCount + c] = channels[c][f] }
        }
        process(interleaved: interleaved)
    }

    public func result() -> LoudnessResult {
        LoudnessResult(
            integratedLUFS: LoudnessMeter.integrated(subBlockEnergies: subBlockEnergies),
            samplePeakDBFS: peak > 0 ? 20 * log10(peak) : -.infinity,
            measuredSeconds: Double(subBlockEnergies.count) * 0.1
        )
    }

    // MARK: - İç

    private func closeSubBlock() {
        var energy = 0.0
        for c in 0..<channelCount {
            energy += weights[c] * (subBlockSums[c] / Double(subBlockLength))
            subBlockSums[c] = 0
        }
        subBlockEnergies.append(energy)
        subBlockFill = 0
    }

    static func loudness(ofEnergy z: Double) -> Double {
        z > 0 ? -0.691 + 10 * log10(z) : -.infinity
    }

    /// 400 ms blok = ardışık 4 alt bloğun ortalaması (eşit uzunlukta oldukları için).
    static func integrated(subBlockEnergies e: [Double]) -> Double? {
        guard e.count >= 4 else { return nil }
        var blocks: [Double] = []
        blocks.reserveCapacity(e.count - 3)
        for i in 0...(e.count - 4) {
            blocks.append((e[i] + e[i + 1] + e[i + 2] + e[i + 3]) / 4)
        }
        let absGated = blocks.filter { loudness(ofEnergy: $0) > -70 }
        guard !absGated.isEmpty else { return nil }
        let relativeThreshold = loudness(ofEnergy: absGated.reduce(0, +) / Double(absGated.count)) - 10
        let gated = absGated.filter { loudness(ofEnergy: $0) > relativeThreshold }
        guard !gated.isEmpty else { return nil }
        return loudness(ofEnergy: gated.reduce(0, +) / Double(gated.count))
    }

    /// BS.1770 K-ağırlığı: yüksek raf (head effect) + yüksek geçiren (RLB).
    static func kWeightingCoefficients(sampleRate fs: Double) -> (Biquad, Biquad) {
        // Aşama 1 — high shelf
        var f0 = 1681.974450955533
        let gainDB = 3.999843853973347
        var q = 0.7071752369554196
        var k = tan(Double.pi * f0 / fs)
        let vh = pow(10, gainDB / 20)
        let vb = pow(vh, 0.4996667741545416)
        var a0 = 1 + k / q + k * k
        let shelf = Biquad(
            b0: (vh + vb * k / q + k * k) / a0,
            b1: 2 * (k * k - vh) / a0,
            b2: (vh - vb * k / q + k * k) / a0,
            a1: 2 * (k * k - 1) / a0,
            a2: (1 - k / q + k * k) / a0
        )
        // Aşama 2 — high pass
        f0 = 38.13547087602444
        q = 0.5003270373238773
        k = tan(Double.pi * f0 / fs)
        a0 = 1 + k / q + k * k
        let highPass = Biquad(
            b0: 1, b1: -2, b2: 1,
            a1: 2 * (k * k - 1) / a0,
            a2: (1 - k / q + k * k) / a0
        )
        return (shelf, highPass)
    }
}

public struct LoudnessResult: Codable, Equatable, Sendable {
    /// Ölçülebilir sinyal yoksa (sessiz ya da 400 ms'den kısa) nil.
    public var integratedLUFS: Double?
    public var samplePeakDBFS: Double
    public var measuredSeconds: Double

    public init(integratedLUFS: Double?, samplePeakDBFS: Double, measuredSeconds: Double) {
        self.integratedLUFS = integratedLUFS
        self.samplePeakDBFS = samplePeakDBFS
        self.measuredSeconds = measuredSeconds
    }
}

/// Direct Form I biquad.
struct Biquad {
    let b0, b1, b2, a1, a2: Double
    private var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

    init(b0: Double, b1: Double, b2: Double, a1: Double, a2: Double) {
        self.b0 = b0; self.b1 = b1; self.b2 = b2; self.a1 = a1; self.a2 = a2
    }

    mutating func process(_ x: Double) -> Double {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x
        y2 = y1; y1 = y
        return y
    }
}
