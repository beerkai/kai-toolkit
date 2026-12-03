import Foundation
import KaiCore
import WhisperKit

/// Cihazda WhisperKit. Model ilk kullanımda indirilir; ilerleme 0...1.
public struct WhisperTranscriber: Transcriber {
    public var model: WhisperModelChoice

    public init(model: WhisperModelChoice = .small) {
        self.model = model
    }

    public func transcribe(_ url: URL, language: String?, progress: @escaping (Double) -> Void) async throws -> SubtitleDocument {
        let box = ProgressRelay(progress)
        let folder = try await WhisperKit.download(variant: model.rawValue) { update in
            box.report(update.fractionCompleted * 0.8)
        }
        let pipe = try await WhisperKit(WhisperKitConfig(modelFolder: folder.path, verbose: false, download: false))
        box.report(0.85)

        let automatic = language == nil || language == "auto"
        let options = DecodingOptions(
            language: automatic ? nil : language,
            usePrefillPrompt: true,
            detectLanguage: automatic,
            withoutTimestamps: false
        )
        let results = try await pipe.transcribe(audioPath: url.path, decodeOptions: options) { (_: TranscriptionProgress) -> Bool? in
            box.report(0.92)
            return true
        }

        var segments: [SubtitleSegment] = []
        let whitespace = CharacterSet.whitespacesAndNewlines
        for result in results {
            for segment in result.segments {
                let text = segment.text.trimmingCharacters(in: whitespace)
                guard !text.isEmpty, segment.end > segment.start else { continue }
                segments.append(SubtitleSegment(start: Double(segment.start), end: Double(segment.end), text: text))
            }
        }
        if segments.isEmpty {
            let text = results.map { $0.text }.joined(separator: " ").trimmingCharacters(in: whitespace)
            if !text.isEmpty {
                segments.append(SubtitleSegment(start: 0, end: 0.5, text: text))
            }
        }
        let detected = results.first?.language
        let code = (detected?.isEmpty == false ? detected! : nil) ?? language ?? "und"
        box.report(1)
        return SubtitleDocument(language: code, segments: segments)
    }
}

/// `@Sendable` indirme geri çağrısından arayüz ilerlemesine köprü.
private final class ProgressRelay: @unchecked Sendable {
    private let callback: (Double) -> Void
    init(_ callback: @escaping (Double) -> Void) { self.callback = callback }
    func report(_ value: Double) { callback(value) }
}
