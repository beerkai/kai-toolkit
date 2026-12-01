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
    private let transcriber: Transcriber = UnavailableTranscriber()

    var body: some View {
        ToolPage(tool: .subtitle) {
            DropZone(title: file?.lastPathComponent ?? "Video ya da ses dosyasını bırak",
                     allowsDirectories: false, allowsMultiple: false) { file = $0.first }
                .frame(maxWidth: 420)

            Form {
                Picker("Dil", selection: $language) {
                    Text("Türkçe").tag("tr")
                    Text("İngilizce").tag("en")
                    Text("Otomatik").tag("auto")
                }
                Picker("Model", selection: $model) {
                    ForEach(WhisperModelChoice.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
            .formStyle(.grouped)
            .frame(maxWidth: 420)

            HStack {
                Button("SRT oluştur") { run() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(file == nil || progress != nil)
                if let p = progress { ProgressView(value: p).frame(width: 160) }
                if let output { Button("Göster") { revealInFinder(output) } }
            }
            if let message { StatusBadge(text: message, kind: output == nil ? .warn : .ok) }
        }
    }

    private func run() {
        guard let file else { return }
        message = nil
        output = nil
        progress = 0
        Task {
            do {
                let doc = try await transcriber.transcribe(file, language: language == "auto" ? nil : language) { p in
                    Task { @MainActor in progress = p }
                }
                let out = file.deletingPathExtension().appendingPathExtension("\(language).srt")
                try doc.srt().write(to: out, atomically: true, encoding: .utf8)
                output = out
                message = "\(doc.segments.count) satır yazıldı."
            } catch {
                message = error.localizedDescription
            }
            progress = nil
        }
    }
}
