import Foundation

/// Bir medya dosyasının teknik özeti. MediaKit (AVFoundation) ya da ffprobe doldurur.
public struct MediaInfo: Codable, Equatable, Sendable {
    public var fileName: String
    /// Küçük harf uzantı: "mov", "mp4"...
    public var container: String
    public var fileSize: Int64
    public var durationSeconds: Double
    public var video: [VideoTrackInfo]
    public var audio: [AudioTrackInfo]
    /// Ölçüldüyse doldurulur (uzun sürebilir).
    public var loudness: LoudnessResult?

    public init(fileName: String, container: String, fileSize: Int64, durationSeconds: Double,
                video: [VideoTrackInfo] = [], audio: [AudioTrackInfo] = [], loudness: LoudnessResult? = nil) {
        self.fileName = fileName
        self.container = container.lowercased()
        self.fileSize = fileSize
        self.durationSeconds = durationSeconds
        self.video = video
        self.audio = audio
        self.loudness = loudness
    }
}

public struct VideoTrackInfo: Codable, Equatable, Sendable {
    /// FourCC: "avc1", "hvc1", "apch"... (bkz. `VideoCodec`)
    public var codec: String
    /// Döndürme uygulanmış görüntü boyutu (dikey video 1080×1920 görünür).
    public var width: Int
    public var height: Int
    public var frameRate: Double
    /// bit/s, bilinmiyorsa nil.
    public var bitRate: Double?

    public init(codec: String, width: Int, height: Int, frameRate: Double, bitRate: Double? = nil) {
        self.codec = codec
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.bitRate = bitRate
    }
}

public struct AudioTrackInfo: Codable, Equatable, Sendable {
    /// FourCC: "aac ", "lpcm"... (boşluklar korunur)
    public var codec: String
    public var sampleRate: Double
    public var channels: Int

    public init(codec: String, sampleRate: Double, channels: Int) {
        self.codec = codec
        self.sampleRate = sampleRate
        self.channels = channels
    }
}

/// Kullanıcı dostu codec adları. Bilinmeyenlerde FourCC gösterilir.
public enum VideoCodec {
    public static let names: [String: String] = [
        "avc1": "H.264", "avc3": "H.264",
        "hvc1": "HEVC", "hev1": "HEVC",
        "apco": "ProRes 422 Proxy", "apcs": "ProRes 422 LT", "apcn": "ProRes 422",
        "apch": "ProRes 422 HQ", "ap4h": "ProRes 4444", "ap4x": "ProRes 4444 XQ",
        "av01": "AV1", "vp09": "VP9", "jpeg": "Motion JPEG", "mp4v": "MPEG-4"
    ]

    public static let h264: Set<String> = ["avc1", "avc3"]
    public static let hevc: Set<String> = ["hvc1", "hev1"]
    public static let proRes: Set<String> = ["apco", "apcs", "apcn", "apch", "ap4h", "ap4x"]

    public static func displayName(_ fourCC: String) -> String {
        names[fourCC] ?? fourCC.trimmingCharacters(in: .whitespaces)
    }
}

public enum AudioCodec {
    public static let names: [String: String] = [
        "aac ": "AAC", "lpcm": "PCM", "alac": "ALAC", ".mp3": "MP3", "ac-3": "AC-3", "ec-3": "E-AC-3", "opus": "Opus"
    ]

    public static func displayName(_ fourCC: String) -> String {
        names[fourCC] ?? fourCC.trimmingCharacters(in: .whitespaces)
    }
}
