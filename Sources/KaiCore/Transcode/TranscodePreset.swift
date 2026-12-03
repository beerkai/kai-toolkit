import Foundation

/// Dönüştürme hazır ayarı. Her ayar Apple motoru (AVAssetExportSession) ve/veya FFmpeg ile çalışır.
public struct TranscodePreset: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case video, audio, gif, remux }

    public var id: String
    public var name: String
    public var detail: String
    public var kind: Kind
    /// Çıktı uzantısı (noktasız).
    public var outputExtension: String
    /// Dosya adına eklenecek sonek: "klip_web.mp4"
    public var suffix: String
    /// AVAssetExportSession preset adı (ör. "AVAssetExportPreset1920x1080"). nil → yalnızca FFmpeg.
    public var avExportPreset: String?
    /// FFmpeg kodlama argümanları (girdi/çıktı ve ilerleme hariç). nil → yalnızca Apple motoru.
    public var ffmpegArguments: [String]?

    public init(id: String, name: String, detail: String, kind: Kind, outputExtension: String, suffix: String,
                avExportPreset: String?, ffmpegArguments: [String]?) {
        self.id = id; self.name = name; self.detail = detail; self.kind = kind
        self.outputExtension = outputExtension; self.suffix = suffix
        self.avExportPreset = avExportPreset; self.ffmpegArguments = ffmpegArguments
    }
}

public extension TranscodePreset {
    /// Uzun kenarı 1920 ile sınırlar; küçük kaynakları büyütmez. Dikey videoda da doğru çalışır.
    static let scaleLongEdge1920 = "scale='if(gt(iw,ih),min(1920,iw),-2)':'if(gt(iw,ih),-2,min(1920,ih))'"

    static let builtIn: [TranscodePreset] = [
        TranscodePreset(
            id: "h264-web", name: "H.264 · Web / sosyal", detail: "1080p'ye kadar, MP4, AAC 192k — müşteri önizleme ve sosyal medya",
            kind: .video, outputExtension: "mp4", suffix: "web",
            avExportPreset: "AVAssetExportPreset1920x1080",
            ffmpegArguments: ["-vf", scaleLongEdge1920, "-c:v", "libx264", "-preset", "medium", "-crf", "20",
                              "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"]),
        TranscodePreset(
            id: "h264-master", name: "H.264 · Yüksek kalite", detail: "Orijinal çözünürlük, MP4",
            kind: .video, outputExtension: "mp4", suffix: "hq",
            avExportPreset: "AVAssetExportPresetHighestQuality",
            ffmpegArguments: ["-c:v", "libx264", "-preset", "slow", "-crf", "16", "-pix_fmt", "yuv420p",
                              "-c:a", "aac", "-b:a", "320k", "-movflags", "+faststart"]),
        TranscodePreset(
            id: "hevc", name: "HEVC · Küçük dosya", detail: "Orijinal çözünürlük, donanım hızlandırmalı",
            kind: .video, outputExtension: "mp4", suffix: "hevc",
            avExportPreset: "AVAssetExportPresetHEVCHighestQuality",
            ffmpegArguments: ["-c:v", "hevc_videotoolbox", "-q:v", "60", "-tag:v", "hvc1",
                              "-c:a", "aac", "-b:a", "256k", "-movflags", "+faststart"]),
        TranscodePreset(
            id: "prores-422", name: "ProRes 422", detail: "Kurgu için, MOV + PCM",
            kind: .video, outputExtension: "mov", suffix: "prores422",
            avExportPreset: "AVAssetExportPresetAppleProRes422LPCM",
            ffmpegArguments: ["-c:v", "prores_ks", "-profile:v", "2", "-pix_fmt", "yuv422p10le",
                              "-c:a", "pcm_s24le"]),
        TranscodePreset(
            id: "prores-hq", name: "ProRes 422 HQ", detail: "Master / renk, MOV + PCM",
            kind: .video, outputExtension: "mov", suffix: "proreshq",
            avExportPreset: nil,
            ffmpegArguments: ["-c:v", "prores_ks", "-profile:v", "3", "-pix_fmt", "yuv422p10le",
                              "-c:a", "pcm_s24le"]),
        TranscodePreset(
            id: "prores-proxy", name: "ProRes Proxy", detail: "Hafif kurgu kopyası, uzun kenar 1920",
            kind: .video, outputExtension: "mov", suffix: "proxy",
            avExportPreset: nil,
            ffmpegArguments: ["-vf", scaleLongEdge1920, "-c:v", "prores_ks", "-profile:v", "0",
                              "-pix_fmt", "yuv422p10le", "-c:a", "pcm_s16le"]),
        TranscodePreset(
            id: "audio-wav", name: "WAV 48 kHz 24-bit", detail: "Ses kurgusu / miks",
            kind: .audio, outputExtension: "wav", suffix: "",
            avExportPreset: nil,
            ffmpegArguments: ["-vn", "-c:a", "pcm_s24le", "-ar", "48000"]),
        TranscodePreset(
            id: "audio-m4a", name: "AAC (M4A) 256k", detail: "Paylaşım için ses",
            kind: .audio, outputExtension: "m4a", suffix: "",
            avExportPreset: "AVAssetExportPresetAppleM4A",
            ffmpegArguments: ["-vn", "-c:a", "aac", "-b:a", "256k"]),
        TranscodePreset(
            id: "audio-mp3", name: "MP3 320k", detail: "Her yerde çalan ses",
            kind: .audio, outputExtension: "mp3", suffix: "",
            avExportPreset: nil,
            ffmpegArguments: ["-vn", "-c:a", "libmp3lame", "-b:a", "320k"]),
        TranscodePreset(
            id: "gif", name: "GIF", detail: "720 px, 15 fps, paletli",
            kind: .gif, outputExtension: "gif", suffix: "",
            avExportPreset: nil,
            ffmpegArguments: ["-vf", "fps=15,scale=720:-1:flags=lanczos,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse",
                              "-loop", "0"]),
        TranscodePreset(
            id: "remux-mp4", name: "MP4'e çevir (yeniden kodlamadan)", detail: "MKV/MOV → MP4, kalite kaybı yok, saniyeler sürer",
            kind: .remux, outputExtension: "mp4", suffix: "",
            avExportPreset: nil,
            ffmpegArguments: ["-c", "copy", "-movflags", "+faststart"])
    ]
}

public enum TranscodeEngine: String, Codable, Sendable {
    case apple, ffmpeg
}

public enum EnginePreference: String, Codable, CaseIterable, Hashable, Sendable {
    /// Mümkünse Apple, değilse FFmpeg (önerilen).
    case automatic
    case preferFFmpeg
    case appleOnly
}

public enum EngineSelector {
    /// AVFoundation'ın güvenilir okuyabildiği girdiler.
    public static let appleReadable: Set<String> = [
        "mov", "mp4", "m4v", "m4a", "mp3", "wav", "aif", "aiff", "caf", "aac", "3gp"
    ]

    public enum Decision: Equatable, Sendable {
        case use(TranscodeEngine)
        /// FFmpeg gerekiyor ama kurulu değil → kullanıcıya indirme teklif et.
        case needsFFmpeg
        /// Bu ayar Apple motoruyla yapılamıyor ve kullanıcı yalnızca Apple'ı seçti.
        case unsupported(String)
    }

    public static func decide(inputExtension: String, preset: TranscodePreset,
                              preference: EnginePreference, ffmpegAvailable: Bool) -> Decision {
        let appleOK = preset.avExportPreset != nil && appleReadable.contains(inputExtension.lowercased())
        let ffmpegOK = preset.ffmpegArguments != nil

        switch preference {
        case .appleOnly:
            return appleOK ? .use(.apple) : .unsupported("Bu dönüşüm Apple motoruyla yapılamıyor. Ayarlardan FFmpeg'i aç.")
        case .preferFFmpeg:
            if ffmpegOK && ffmpegAvailable { return .use(.ffmpeg) }
            if appleOK { return .use(.apple) }
            return ffmpegOK ? .needsFFmpeg : .unsupported("Desteklenmeyen dönüşüm.")
        case .automatic:
            if appleOK { return .use(.apple) }
            if ffmpegOK { return ffmpegAvailable ? .use(.ffmpeg) : .needsFFmpeg }
            return .unsupported("Desteklenmeyen dönüşüm.")
        }
    }
}

public enum OutputNaming {
    /// "klip.MXF" + preset(suffix "web", ext "mp4") → "klip_web.mp4". Çakışmada "klip_web (2).mp4".
    /// Girdiyle aynı ad çıkarsa (ör. sonek boş ve aynı uzantı) "_kai" eklenir; kaynak asla ezilmez.
    public static func outputName(inputFileName: String, preset: TranscodePreset, existing: Set<String>) -> String {
        let base = FileNameParts.split(inputFileName).stem
        var stem = preset.suffix.isEmpty ? base : "\(base)_\(preset.suffix)"
        if "\(stem).\(preset.outputExtension)".lowercased() == inputFileName.lowercased() {
            stem += "_kai"
        }
        let lowerExisting = Set(existing.map { $0.lowercased() })
        var candidate = "\(stem).\(preset.outputExtension)"
        var n = 2
        while lowerExisting.contains(candidate.lowercased()) {
            candidate = "\(stem) (\(n)).\(preset.outputExtension)"
            n += 1
        }
        return candidate
    }
}
