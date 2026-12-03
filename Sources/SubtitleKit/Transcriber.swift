import Foundation
import KaiCore

/// Konuşmayı yazıya döken motor. Uygulama yalnızca bu protokolü bilir.
public protocol Transcriber {
    /// - language: "tr", "en" ya da nil (otomatik algıla)
    /// - progress: 0...1
    func transcribe(_ url: URL, language: String?, progress: @escaping (Double) -> Void) async throws -> SubtitleDocument
}

public enum TranscriberError: LocalizedError {
    case notAvailable

    public var errorDescription: String? {
        "Altyazı motoru henüz eklenmedi (TASK-S1: WhisperKit / argmax-oss-swift)."
    }
}

/// TASK-S1 tamamlanana kadar kullanılan yer tutucu.
public struct UnavailableTranscriber: Transcriber {
    public init() {}

    public func transcribe(_ url: URL, language: String?, progress: @escaping (Double) -> Void) async throws -> SubtitleDocument {
        throw TranscriberError.notAvailable
    }
}

/// Hugging Face `argmaxinc/whisperkit-coreml` klasör adları (2026-12-01 ağaç listesiyle doğrulandı).
/// Türkçe için "small" ve üstü önerilir.
public enum WhisperModelChoice: String, CaseIterable, Hashable, Sendable {
    case base = "openai_whisper-base"
    case small = "openai_whisper-small"
    case largeTurbo = "openai_whisper-large-v3-v20240930_turbo"

    public var label: String {
        switch self {
        case .base: return "Hızlı (base)"
        case .small: return "Dengeli (small)"
        case .largeTurbo: return "En iyi (large v3 turbo)"
        }
    }
}
