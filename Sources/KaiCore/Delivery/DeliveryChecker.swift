import Foundation

public enum CheckStatus: String, Codable, Sendable {
    case pass, warn, fail, skipped
}

public struct DeliveryCheck: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var expected: String
    public var actual: String
    public var status: CheckStatus

    public init(id: String, title: String, expected: String, actual: String, status: CheckStatus) {
        self.id = id; self.title = title; self.expected = expected; self.actual = actual; self.status = status
    }
}

public struct DeliveryVerdict: Codable, Equatable, Sendable {
    public var checks: [DeliveryCheck]
    public var hasFailures: Bool { checks.contains { $0.status == .fail } }
    public var hasWarnings: Bool { checks.contains { $0.status == .warn } }
    /// "Uygun", "Uyarılarla uygun", "Uygun değil"
    public var summary: String {
        hasFailures ? "Uygun değil" : (hasWarnings ? "Uyarılarla uygun" : "Uygun")
    }
}

public enum DeliveryChecker {
    /// Kare hızı toleransı: 29.97 ↔ 30000/1001 eşleşir, 29.97 ↔ 30 eşleşmez.
    static let frameRateTolerance = 0.02

    public static func check(_ info: MediaInfo, against spec: DeliverySpec) -> DeliveryVerdict {
        var c: [DeliveryCheck] = []

        if let allowed = spec.containers {
            c.append(rule("container", "Kapsayıcı",
                          expected: allowed.map { $0.uppercased() }.joined(separator: " / "),
                          actual: info.container.uppercased(),
                          ok: allowed.map { $0.lowercased() }.contains(info.container)))
        }

        let v = info.video.first
        if spec.videoCodecs != nil || spec.resolutions != nil || spec.frameRates != nil || spec.maxVideoBitRate != nil {
            if v == nil {
                c.append(DeliveryCheck(id: "video", title: "Video izi", expected: "Var", actual: "Yok", status: .fail))
            }
        }
        if let v {
            if let codecs = spec.videoCodecs {
                c.append(rule("vcodec", "Video codec",
                              expected: uniqueNames(codecs.map(VideoCodec.displayName)),
                              actual: VideoCodec.displayName(v.codec),
                              ok: codecs.contains(v.codec)))
            }
            if let res = spec.resolutions {
                let actual = Resolution(v.width, v.height)
                c.append(rule("resolution", "Çözünürlük",
                              expected: res.map(\.label).joined(separator: " / "),
                              actual: actual.label,
                              ok: res.contains(actual)))
            }
            if let rates = spec.frameRates {
                let ok = rates.contains { abs($0 - v.frameRate) < frameRateTolerance }
                c.append(rule("fps", "Kare hızı",
                              expected: rates.map(fps).joined(separator: " / "),
                              actual: fps(v.frameRate), ok: ok))
            }
            if let maxBR = spec.maxVideoBitRate, let br = v.bitRate {
                c.append(rule("vbitrate", "Video bit hızı",
                              expected: "≤ \(mbps(maxBR))", actual: mbps(br), ok: br <= maxBR))
            }
        }

        let a = info.audio.first
        if spec.audioCodecs != nil || spec.audioSampleRate != nil || spec.audioChannels != nil {
            if a == nil {
                c.append(DeliveryCheck(id: "audio", title: "Ses izi", expected: "Var", actual: "Yok", status: .fail))
            }
        }
        if let a {
            if let codecs = spec.audioCodecs {
                c.append(rule("acodec", "Ses codec",
                              expected: uniqueNames(codecs.map(AudioCodec.displayName)),
                              actual: AudioCodec.displayName(a.codec), ok: codecs.contains(a.codec)))
            }
            if let sr = spec.audioSampleRate {
                c.append(rule("samplerate", "Örnekleme hızı",
                              expected: khz(sr), actual: khz(a.sampleRate), ok: abs(sr - a.sampleRate) < 1))
            }
            if let ch = spec.audioChannels {
                c.append(rule("channels", "Kanal sayısı",
                              expected: channels(ch), actual: channels(a.channels), ok: ch == a.channels))
            }
        }

        if let target = spec.loudnessTarget {
            let tol = spec.loudnessTolerance ?? 1
            let expected = String(format: "%.1f LUFS ± %.1f", target, tol)
            if let measured = info.loudness?.integratedLUFS {
                let ok = abs(measured - target) <= tol
                c.append(DeliveryCheck(id: "loudness", title: "Ses yüksekliği", expected: expected,
                                       actual: String(format: "%.1f LUFS", measured),
                                       status: ok ? .pass : (spec.loudnessIsAdvisory ? .warn : .fail)))
            } else {
                c.append(DeliveryCheck(id: "loudness", title: "Ses yüksekliği", expected: expected,
                                       actual: info.loudness == nil ? "Ölçülmedi" : "Ölçülemedi (sessiz)",
                                       status: .skipped))
            }
        }
        if let peakMax = spec.peakMax {
            let expected = String(format: "≤ %.1f dBFS", peakMax)
            if let peak = info.loudness?.samplePeakDBFS {
                let ok = peak <= peakMax
                c.append(DeliveryCheck(id: "peak", title: "Tepe seviyesi", expected: expected,
                                       actual: peak.isFinite ? String(format: "%.1f dBFS", peak) : "Sessiz",
                                       status: ok ? .pass : (spec.loudnessIsAdvisory ? .warn : .fail)))
            } else {
                c.append(DeliveryCheck(id: "peak", title: "Tepe seviyesi", expected: expected,
                                       actual: "Ölçülmedi", status: .skipped))
            }
        }

        if let minD = spec.minDuration {
            c.append(rule("mindur", "En kısa süre", expected: "≥ \(Timecode.duration(minD))",
                          actual: Timecode.duration(info.durationSeconds), ok: info.durationSeconds >= minD))
        }
        if let maxD = spec.maxDuration {
            c.append(rule("maxdur", "En uzun süre", expected: "≤ \(Timecode.duration(maxD))",
                          actual: Timecode.duration(info.durationSeconds), ok: info.durationSeconds <= maxD))
        }
        if let maxSize = spec.maxFileSize {
            c.append(rule("size", "Dosya boyutu", expected: "≤ \(ByteFormat.string(maxSize))",
                          actual: ByteFormat.string(info.fileSize), ok: info.fileSize <= maxSize))
        }

        return DeliveryVerdict(checks: c)
    }

    // MARK: - Biçimlendirme

    private static func rule(_ id: String, _ title: String, expected: String, actual: String, ok: Bool) -> DeliveryCheck {
        DeliveryCheck(id: id, title: title, expected: expected, actual: actual, status: ok ? .pass : .fail)
    }

    private static func uniqueNames(_ names: [String]) -> String {
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }.sorted().joined(separator: " / ")
    }

    public static func fps(_ v: Double) -> String {
        abs(v - v.rounded()) < 0.001 ? String(format: "%.0f fps", v) : String(format: "%.3f fps", v)
    }

    static func mbps(_ bitsPerSecond: Double) -> String { String(format: "%.1f Mb/s", bitsPerSecond / 1_000_000) }

    static func khz(_ hz: Double) -> String {
        let k = hz / 1000
        return abs(k - k.rounded()) < 0.001 ? String(format: "%.0f kHz", k) : String(format: "%.1f kHz", k)
    }

    static func channels(_ n: Int) -> String {
        switch n {
        case 1: return "Mono"
        case 2: return "Stereo"
        case 6: return "5.1"
        default: return "\(n) kanal"
        }
    }
}
