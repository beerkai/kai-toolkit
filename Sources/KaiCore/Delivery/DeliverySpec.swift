import Foundation

/// Bir teslim şartnamesi: müşteri, platform ya da yayın kuruluşunun istediği değerler.
/// Tüm alanlar opsiyoneldir; boş bırakılan kural kontrol edilmez.
/// Hazır şablonlar başlangıç değeridir — platform kuralları değişir, kullanıcı JSON olarak düzenleyebilir.
public struct DeliverySpec: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var note: String?

    public var containers: [String]?
    /// İzin verilen video FourCC'leri (ör. ["avc1","hvc1"]).
    public var videoCodecs: [String]?
    /// İzin verilen çözünürlükler, ör. [Resolution(1920,1080)].
    public var resolutions: [Resolution]?
    public var frameRates: [Double]?
    public var maxVideoBitRate: Double?

    public var audioCodecs: [String]?
    public var audioSampleRate: Double?
    public var audioChannels: Int?

    public var loudnessTarget: Double?
    /// Hedefin ± toleransı (LU).
    public var loudnessTolerance: Double?
    /// Tepe sınırı (dBFS). True peak ölçülene kadar sample peak ile karşılaştırılır.
    public var peakMax: Double?

    public var minDuration: Double?
    public var maxDuration: Double?
    public var maxFileSize: Int64?

    /// true ise ses kuralları yalnızca uyarı üretir (platformlar zaten normalize ediyor).
    public var loudnessIsAdvisory: Bool

    public init(id: String, name: String, note: String? = nil,
                containers: [String]? = nil, videoCodecs: [String]? = nil, resolutions: [Resolution]? = nil,
                frameRates: [Double]? = nil, maxVideoBitRate: Double? = nil,
                audioCodecs: [String]? = nil, audioSampleRate: Double? = nil, audioChannels: Int? = nil,
                loudnessTarget: Double? = nil, loudnessTolerance: Double? = nil, peakMax: Double? = nil,
                minDuration: Double? = nil, maxDuration: Double? = nil, maxFileSize: Int64? = nil,
                loudnessIsAdvisory: Bool = false) {
        self.id = id; self.name = name; self.note = note
        self.containers = containers; self.videoCodecs = videoCodecs; self.resolutions = resolutions
        self.frameRates = frameRates; self.maxVideoBitRate = maxVideoBitRate
        self.audioCodecs = audioCodecs; self.audioSampleRate = audioSampleRate; self.audioChannels = audioChannels
        self.loudnessTarget = loudnessTarget; self.loudnessTolerance = loudnessTolerance; self.peakMax = peakMax
        self.minDuration = minDuration; self.maxDuration = maxDuration; self.maxFileSize = maxFileSize
        self.loudnessIsAdvisory = loudnessIsAdvisory
    }

    /// Ses ölçümü gerektiriyor mu (uzun sürer, kullanıcıya söylenmeli).
    public var needsLoudness: Bool { loudnessTarget != nil || peakMax != nil }
}

public struct Resolution: Codable, Equatable, Hashable, Sendable {
    public var width: Int
    public var height: Int
    public init(_ width: Int, _ height: Int) { self.width = width; self.height = height }
    public var label: String { "\(width)×\(height)" }
}

public extension DeliverySpec {
    /// Varsayılan şablonlar. Değerler 2026 sonu itibarıyla yaygın kabul görenlerdir;
    /// müşteri şartnamesi her zaman önce gelir.
    static let builtIn: [DeliverySpec] = [
        DeliverySpec(
            id: "youtube-1080", name: "YouTube 1080p",
            note: "YouTube yüklemeyi yeniden kodlar; ses ~-14 LUFS'a normalize edilir.",
            containers: ["mp4", "mov"], videoCodecs: Array(VideoCodec.h264.union(VideoCodec.hevc)),
            resolutions: [Resolution(1920, 1080)], frameRates: [23.976, 24, 25, 29.97, 30, 50, 59.94, 60],
            audioCodecs: ["aac "], audioSampleRate: 48000, audioChannels: 2,
            loudnessTarget: -14, loudnessTolerance: 1, peakMax: -1,
            loudnessIsAdvisory: true),
        DeliverySpec(
            id: "youtube-4k", name: "YouTube 4K",
            containers: ["mp4", "mov"], videoCodecs: Array(VideoCodec.h264.union(VideoCodec.hevc)),
            resolutions: [Resolution(3840, 2160)], frameRates: [23.976, 24, 25, 29.97, 30, 50, 59.94, 60],
            audioCodecs: ["aac "], audioSampleRate: 48000, audioChannels: 2,
            loudnessTarget: -14, loudnessTolerance: 1, peakMax: -1,
            loudnessIsAdvisory: true),
        DeliverySpec(
            id: "instagram-reels", name: "Instagram Reels / TikTok (9:16)",
            note: "Süre ve boyut limitleri platformda sık değişir; ihtiyaca göre düzenle.",
            containers: ["mp4", "mov"], videoCodecs: Array(VideoCodec.h264.union(VideoCodec.hevc)),
            resolutions: [Resolution(1080, 1920)], frameRates: [23.976, 24, 25, 29.97, 30, 50, 59.94, 60],
            audioCodecs: ["aac "], audioSampleRate: 48000, audioChannels: 2,
            loudnessTarget: -14, loudnessTolerance: 2, peakMax: -1,
            loudnessIsAdvisory: true),
        DeliverySpec(
            id: "broadcast-r128", name: "Yayın — EBU R128 (1080p25)",
            note: "Kanalın teknik şartnamesiyle karşılaştır.",
            containers: ["mov", "mxf"], videoCodecs: ["apch", "apcn"],
            resolutions: [Resolution(1920, 1080)], frameRates: [25],
            audioCodecs: ["lpcm"], audioSampleRate: 48000, audioChannels: 2,
            loudnessTarget: -23, loudnessTolerance: 0.5, peakMax: -1),
        DeliverySpec(
            id: "client-master", name: "Müşteri master (ProRes 422 HQ)",
            containers: ["mov"], videoCodecs: ["apch"],
            audioCodecs: ["lpcm"], audioSampleRate: 48000, audioChannels: 2)
    ]
}
