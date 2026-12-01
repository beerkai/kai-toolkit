import Foundation
import AVFoundation
import CoreMedia
import CoreGraphics
import KaiCore

/// AVFoundation ile medya dosyasının teknik bilgisini çıkarır.
/// AVFoundation'ın okuyamadığı formatlar (MKV, MXF...) için ffprobe yolu TASK-D4.
public enum MediaProbe {
    public enum ProbeError: LocalizedError {
        case unreadable(String)
        public var errorDescription: String? {
            if case .unreadable(let n) = self { return "\(n) okunamadı. Bu format için FFmpeg gerekebilir." }
            return nil
        }
    }

    public static func probe(_ url: URL) async throws -> MediaInfo {
        let asset = AVURLAsset(url: url)
        let duration: CMTime
        let tracks: [AVAssetTrack]
        do {
            duration = try await asset.load(.duration)
            tracks = try await asset.load(.tracks)
        } catch {
            throw ProbeError.unreadable(url.lastPathComponent)
        }
        let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)

        var video: [VideoTrackInfo] = []
        var audio: [AudioTrackInfo] = []
        for track in tracks {
            let formats = (try? await track.load(.formatDescriptions)) ?? []
            let mediaType = try await track.load(.mediaType)
            switch mediaType {
            case .video:
                let natural = (try? await track.load(.naturalSize)) ?? .zero
                let transform = (try? await track.load(.preferredTransform)) ?? .identity
                let rect = CGRect(origin: .zero, size: natural).applying(transform)
                let fps = (try? await track.load(.nominalFrameRate)) ?? 0
                let rate = (try? await track.load(.estimatedDataRate)) ?? 0
                let codec = formats.first.map { fourCC(CMFormatDescriptionGetMediaSubType($0)) } ?? "?"
                video.append(VideoTrackInfo(codec: codec,
                                            width: Int(abs(rect.width).rounded()),
                                            height: Int(abs(rect.height).rounded()),
                                            frameRate: Double(fps),
                                            bitRate: rate > 0 ? Double(rate) : nil))
            case .audio:
                var sampleRate = 0.0
                var channels = 0
                var codec = "?"
                if let f = formats.first {
                    codec = fourCC(CMFormatDescriptionGetMediaSubType(f))
                    if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(f)?.pointee {
                        sampleRate = asbd.mSampleRate
                        channels = Int(asbd.mChannelsPerFrame)
                    }
                }
                audio.append(AudioTrackInfo(codec: codec, sampleRate: sampleRate, channels: channels))
            default:
                break
            }
        }

        return MediaInfo(fileName: url.lastPathComponent,
                         container: url.pathExtension,
                         fileSize: size,
                         durationSeconds: duration.isNumeric ? duration.seconds : 0,
                         video: video, audio: audio)
    }

    /// 0x61766331 → "avc1"
    static func fourCC(_ code: FourCharCode) -> String {
        let bytes = [UInt8((code >> 24) & 0xFF), UInt8((code >> 16) & 0xFF), UInt8((code >> 8) & 0xFF), UInt8(code & 0xFF)]
        return String(bytes: bytes, encoding: .macOSRoman) ?? String(code)
    }
}
