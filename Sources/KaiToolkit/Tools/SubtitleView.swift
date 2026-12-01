import SwiftUI
import AppKit
import KaiCore
import SubtitleKit

struct SubtitleView: View {
    @State private var file: URL?
    @State private var language = "tr"
    @State private var model = WhisperModelChoice.small
    @State private var progress: Double?
    @State private var message: String?
    @State private var output: URL?
    @State private var task: Task<Void, Never>?
    private let transcriber: Transcriber = UnavailableTranscriber()

    var body: some View {
        ToolPage(tool: .subtitle) {
            HStack(alignment: .top, spacing: 20) {
                SectionCard(title: "Kaynak") {
                    DropZone(title: file?.lastPathComponent ?? "Video ya da ses dosyasını bırak",
                             allowsDirectories: false, allowsMultiple: false, shortcut: "o") { file = $0.first }
                }
                SectionCard(title: "Ayarlar") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Dil", selection: $language) {
                            Text("Türkçe").tag("tr")
                            Text("İngilizce").tag("en")
                            Text("Otomatik").tag("auto")
                        }
                        Picker("Model", selection: $model) {
                            ForEach(WhisperModelChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        Text("Model ilk kullanımda indirilir. Satırlar 42 karakter ve en fazla 2 satır.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            SectionCard(title: "Önizleme") {
                if let progress {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(progress < 0.85 ? "Model indiriliyor…" : "Yazıya dökülüyor…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ProgressView(value: progress)
                    }
                } else if let message, output == nil {
                    StatusBadge(text: message, kind: .warn)
                } else if file == nil {
                    EmptyState(symbol: "captions.bubble", title: "Dosya yok", detail: "Video ya da ses bırak, SRT cihazda üretilir.")
                } else if output == nil {
                    Text("SRT henüz yok. Sağ alttan oluştur.")
                        .foregroundStyle(.secondary)
                } else {
                    Text(message ?? "SRT hazır.")
                }
            }
            HStack {
                if let output { Button("Göster") { revealInFinder(output) } }
                Spacer()
                Button("SRT oluştur") { run() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(file == nil || progress != nil)
            }
        }
    }

    private func run() {
        guard let file else { return }
        message = nil
        output = nil
        progress = 0
        let job = Task { @MainActor in
            do {
                let doc = try await transcriber.transcribe(file, language: language == "auto" ? nil : language) { p in
                    Task { @MainActor in progress = p }
                }
                let out = file.deletingPathExtension().appendingPathExtension("\(language).srt")
                try doc.srt().write(to: out, atomically: true, encoding: .utf8)
                output = out
                message = "\(doc.segments.count) satır yazıldı."
                RecentJobs.shared.record(tool: "Altyazı", summary: message ?? "SRT yazıldı", succeeded: true)
            } catch {
                message = error.localizedDescription
                RecentJobs.shared.record(tool: "Altyazı", summary: error.localizedDescription, succeeded: false)
            }
            progress = nil
            WorkSession.shared.end()
        }
        task = job
        WorkSession.shared.begin("Altyazı sürüyor, iptal edilsin mi?") { job.cancel() }
    }
}
