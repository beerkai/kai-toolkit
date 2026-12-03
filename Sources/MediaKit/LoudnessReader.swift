import Foundation
import AVFoundation
import CoreMedia
import KaiCore

/// Dosyanın ilk ses izini Float32 PCM olarak okuyup BS.1770 loudness ölçer.
public enum LoudnessReader {
    public enum ReadError: LocalizedError {
        case noAudio
        case readerFailed(String)
        public var errorDescription: String? {
            switch self {
            case .noAudio: return "Dosyada ses izi yok."
            case .readerFailed(let m): return "Ses okunamadı: \(m)"
            }
        }
    }

    /// - progress: 0...1
    public static func measure(_ url: URL, progress: ((Double) -> Void)? = nil) async throws -> LoudnessResult {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw ReadError.noAudio }
        let duration = try await asset.load(.duration).seconds
        let formats = try await track.load(.formatDescriptions)
        guard let asbd = formats.first.flatMap({ CMAudioFormatDescriptionGetStreamBasicDescription($0)?.pointee }) else {
            throw ReadError.noAudio
        }
        let sampleRate = asbd.mSampleRate
        let channels = Int(asbd.mChannelsPerFrame)

        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false
        ]
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw ReadError.readerFailed("çıkış eklenemedi") }
        reader.add(output)
        guard reader.startReading() else { throw ReadError.readerFailed(reader.error?.localizedDescription ?? "?") }

        let meter = LoudnessMeter(sampleRate: sampleRate, channelCount: max(1, channels))
        var scratch = [Float]()
        while let buffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            let count = length / MemoryLayout<Float>.size
            if scratch.count < count { scratch = [Float](repeating: 0, count: count) }
            let status = scratch.withUnsafeMutableBytes { raw in
                CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: raw.baseAddress!)
            }
            guard status == kCMBlockBufferNoErr else { continue }
            scratch.withUnsafeBufferPointer { ptr in
                meter.process(interleaved: UnsafeBufferPointer(rebasing: ptr[0..<count]))
            }
            if let progress, duration > 0 {
                let t = CMSampleBufferGetPresentationTimeStamp(buffer).seconds
                progress(min(1, max(0, t / duration)))
            }
        }
        if reader.status == .failed { throw ReadError.readerFailed(reader.error?.localizedDescription ?? "?") }
        progress?(1)
        return meter.result()
    }
}
