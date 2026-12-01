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
    @State private var confirmCancel = false

    private var languageOptions: [KaiChoice<String>] {
        [
            KaiChoice(value: "tr", title: "Türkçe"),
            KaiChoice(value: "en", title: "İngilizce"),
            KaiChoice(value: "auto", title: "Otomatik")
        ]
    }

    var body: some View {
        ToolPage(tool: .subtitle, steps: steps) {
            HStack(alignment: .top, spacing: 20) {
                SectionCard(title: "Kaynak") {
                    if output != nil {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(file?.lastPathComponent ?? "Dosya")
                                .font(.body.weight(.semibold))
                                .lineLimit(2)
                                .help(file?.path ?? "")
                            Text("SRT bu dosyanın yanına yazıldı. Kaynak videoya dokunulmadı.")
                                .font(.caption)
                                .foregroundStyle(Theme.secondaryLabel)
                        }
                    } else {
                        DropZone(title: file?.lastPathComponent ?? "Video ya da ses dosyasını bırak",
                                 detail: "SRT cihazda üretilir. Kaynak silinmez.",
                                 allowsDirectories: false, allowsMultiple: false, shortcut: "o") { file = $0.first }
                            .disabled(progress != nil)
                    }
                }
                SectionCard(title: "Ayarlar") {
                    VStack(alignment: .leading, spacing: 10) {
                        KaiSegmentPicker(label: "Dil", helpText: "Konuşma dili. Otomatik, modeli kendi seçtirir.",
                                         selection: $language, options: languageOptions)
                        KaiMenuPicker(label: "Model",
                                      helpText: "İlk kullanımda indirilir. Satırlar 42 karakter ve en fazla 2 satır.",
                                      selection: $model,
                                      options: WhisperModelChoice.allCases.map { KaiChoice(value: $0, title: $0.label) })
                    }
                }
                .disabled(progress != nil || output != nil)
            }
            SectionCard(title: "Önizleme") {
                if let progress {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(progress < 0.85 ? "Model indiriliyor. Bu ilk seferde sürer; sonraki dosyalarda atlanır." : "Konuşma yazıya dökülüyor…")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                        KaiProgress(fraction: progress)
                    }
                } else if let message, output == nil {
                    NoticeBanner(text: message, kind: .warn)
                } else if file == nil {
                    EmptyState(symbol: "captions.bubble", title: "Dosya yok", detail: "1. Video veya ses bırakın. 2. Dil ve modeli seçin. 3. SRT oluşturun.")
                } else if output == nil {
                    DisabledHint(text: "Dosya hazır. Sağ alttaki «SRT oluştur» konuşmayı cihazda yazıya döker.")
                } else {
                    Text(message ?? "SRT hazır.")
                        .foregroundStyle(Theme.label)
                }
            }
            HStack(alignment: .center, spacing: 12) {
                if let hint = blockedReason {
                    DisabledHint(text: hint)
                }
                Spacer(minLength: 12)
                if progress != nil {
                    KaiButton(title: "İptal", systemImage: "stop.fill", role: .secondary, helpText: "Yazıya dökme durur. Yarım SRT yazılmaz.", shortcut: .cancelAction) {
                        confirmCancel = true
                    }
                }
                if let output {
                    KaiButton(title: "SRT'yi Finder'da göster", systemImage: "folder", role: .secondary, helpText: "Yazılan altyazı dosyasını seçer.") {
                        revealInFinder(output)
                    }
                    KaiButton(title: "Yeni dosya", systemImage: "plus", role: .primary, helpText: "Kaynağı temizler.", shortcut: .defaultAction) {
                        file = nil
                        self.output = nil
                        message = nil
                    }
                } else {
                    KaiButton(title: "SRT oluştur", systemImage: "captions.bubble", role: .primary,
                              helpText: "Konuşmayı SRT olarak kaynağın yanına yazar. Video değişmez.", shortcut: .defaultAction) {
                        run()
                    }
                    .disabled(file == nil || progress != nil)
                }
            }
        }
        .alert("Altyazı iptal edilsin mi?", isPresented: $confirmCancel) {
            Button("İptal et", role: .destructive) { task?.cancel() }
            Button("Çalışmaya devam", role: .cancel) {}
        } message: {
            Text("Yazıya dökme durur. Yarım SRT dosyası yazılmaz.")
        }
    }

    private var steps: [StepHint] {
        let hasFile = file != nil
        let running = progress != nil
        let done = output != nil
        return [
            StepHint(id: 1, title: "Dosya", phase: hasFile || done ? .done : .current),
            StepHint(id: 2, title: "Dil", phase: hasFile || done ? .done : .waiting),
            StepHint(id: 3, title: "SRT", phase: done ? .done : (running || hasFile ? .current : .waiting))
        ]
    }

    private var blockedReason: String? {
        if progress != nil || output != nil { return nil }
        if file == nil { return "1. Dosya: video veya ses bırakın. Model ilk seferde indirilir." }
        return nil
    }

    private func run() {
        guard let file else { return }
        message = nil
        output = nil
        progress = 0
        let job = Task { @MainActor in
            do {
                let doc = try await WhisperTranscriber(model: model).transcribe(file, language: language == "auto" ? nil : language) { p in
                    Task { @MainActor in progress = p }
                }
                let out = file.deletingPathExtension().appendingPathExtension("\(language).srt")
                try doc.srt().write(to: out, atomically: true, encoding: .utf8)
                output = out
                message = "\(doc.segments.count) satır yazıldı."
                RecentJobs.shared.record(tool: "Altyazı", summary: message ?? "SRT yazıldı", succeeded: true)
            } catch {
                message = UserCopy.failed("Altyazı", error)
                RecentJobs.shared.record(tool: "Altyazı", summary: message ?? "", succeeded: false)
            }
            progress = nil
            WorkSession.shared.end()
        }
        task = job
        WorkSession.shared.begin("Altyazı sürüyor, iptal edilsin mi?") { job.cancel() }
    }
}
