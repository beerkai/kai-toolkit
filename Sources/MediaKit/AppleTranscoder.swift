import Foundation
import AVFoundation
import KaiCore

/// Apple motoru: AVAssetExportSession. Donanım hızlandırmalı, ek indirme gerektirmez.
public enum AppleTranscoder {
    public enum ExportError: LocalizedError {
        case presetUnavailable(String)
        case incompatible
        case failed(String)
        case cancelled

        public var errorDescription: String? {
            switch self {
            case .presetUnavailable(let p): return "Apple motoru bu ayarı desteklemiyor: \(p)"
            case .incompatible: return "Bu dosya seçilen ayarla dışa aktarılamıyor."
            case .failed(let m): return "Dönüştürme başarısız: \(m)"
            case .cancelled: return "İptal edildi"
            }
        }
    }

    static func fileType(for ext: String) -> AVFileType {
        switch ext.lowercased() {
        case "mov": return .mov
        case "m4a": return .m4a
        case "m4v": return .m4v
        default: return .mp4
        }
    }

    /// - progress: 0...1 (yaklaşık 4 Hz)
    public static func export(input: URL, output: URL, preset: TranscodePreset,
                              progress: @escaping (Double) -> Void) async throws {
        guard let presetName = preset.avExportPreset else { throw ExportError.presetUnavailable(preset.name) }
        let asset = AVURLAsset(url: input)
        let fileType = fileType(for: preset.outputExtension)
        // Eşzamanlı klasik API (macOS 10.9+). `await` ile çağrı macOS 15'teki async
        // yüklemeyi seçer ve macOS 14 hedefini kırar.
        guard AVAssetExportSession.compatibility(ofExportPreset: presetName, with: asset, outputFileType: fileType) else {
            throw ExportError.incompatible
        }
        guard let session = AVAssetExportSession(asset: asset, presetName: presetName) else {
            throw ExportError.presetUnavailable(presetName)
        }
        session.outputURL = output
        session.outputFileType = fileType
        session.shouldOptimizeForNetworkUse = fileType == .mp4

        // macOS 14 hedefi: klasik API + ilerleme yoklaması. (macOS 15+ `export(to:as:)` TASK-C3.)
        let poller = Task {
            while !Task.isCancelled {
                progress(Double(session.progress))
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        defer { poller.cancel() }

        await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                session.exportAsynchronously { c.resume() }
            }
        } onCancel: {
            session.cancelExport()
        }

        switch session.status {
        case .completed:
            progress(1)
        case .cancelled:
            try? FileManager.default.removeItem(at: output)
            throw ExportError.cancelled
        default:
            try? FileManager.default.removeItem(at: output)
            throw ExportError.failed(session.error?.localizedDescription ?? "bilinmeyen hata")
        }
    }
}
