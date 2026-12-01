import SwiftUI
import AppKit
import KaiCore
import MediaKit

@MainActor
final class DeliveryModel: ObservableObject {
    @Published var file: URL?
    @Published var specID = DeliverySpec.builtIn[0].id
    @Published var info: MediaInfo?
    @Published var verdict: DeliveryVerdict?
    @Published var status: String?
    @Published var loudnessProgress: Double?
    @Published var error: String?
    private var task: Task<Void, Never>?

    var spec: DeliverySpec { DeliverySpec.builtIn.first { $0.id == specID } ?? DeliverySpec.builtIn[0] }

    func choose(_ url: URL?) {
        file = url
        info = nil
        verdict = nil
        error = nil
        if url != nil { check() }
    }

    func check() {
        guard let file else { return }
        task?.cancel()
        error = nil
        verdict = nil
        let spec = self.spec
        WorkSession.shared.begin("Kontrol sürüyor, iptal edilsin mi?") { [weak self] in self?.task?.cancel() }
        task = Task {
            do {
                status = "Dosya inceleniyor…"
                var info = try await MediaProbe.probe(file)
                if spec.needsLoudness && !info.audio.isEmpty {
                    status = "Ses yüksekliği ölçülüyor…"
                    loudnessProgress = 0
                    info.loudness = try await LoudnessReader.measure(file) { [weak self] fraction in
                        Task { @MainActor in self?.loudnessProgress = fraction }
                    }
                }
                self.info = info
                verdict = DeliveryChecker.check(info, against: spec)
                RecentJobs.shared.record(tool: "Teslim Kontrol", summary: verdict?.summary ?? "Bitti", succeeded: verdict?.hasFailures == false)
            } catch is CancellationError {
                RecentJobs.shared.record(tool: "Teslim Kontrol", summary: "İptal edildi", succeeded: false)
            } catch {
                self.error = error.localizedDescription
                RecentJobs.shared.record(tool: "Teslim Kontrol", summary: error.localizedDescription, succeeded: false)
            }
            status = nil
            loudnessProgress = nil
            WorkSession.shared.end()
        }
    }

    /// Şartname değişince yeniden ölçmeden kontrol et (loudness ölçülmüşse).
    func recheck() {
        guard let info else { return }
        if spec.needsLoudness && info.loudness == nil && !info.audio.isEmpty { check(); return }
        verdict = DeliveryChecker.check(info, against: spec)
    }
}

struct DeliveryView: View {
    @StateObject private var model: DeliveryModel

    @MainActor
    init(model: DeliveryModel? = nil) {
        _model = StateObject(wrappedValue: model ?? DeliveryModel())
    }

    var body: some View {
        ToolPage(tool: .delivery) {
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    if let info = model.info {
                        fileCard(info)
                    } else {
                        DropZone(title: model.file?.lastPathComponent ?? "Export dosyasını bırak",
                                 allowsDirectories: false, allowsMultiple: false, shortcut: "o") {
                            model.choose($0.first)
                        }
                        .frame(minHeight: 160)
                    }
                }
                .frame(maxWidth: 360)

                VStack(alignment: .leading, spacing: 8) {
                    Picker("Şartname", selection: $model.specID) {
                        ForEach(DeliverySpec.builtIn) { spec in
                            Text(spec.name).tag(spec.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: model.specID) { _, _ in model.recheck() }
                    if let note = model.spec.note {
                        Text(note).font(.caption).foregroundStyle(.secondary)
                    }
                    if let status = model.status {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                if model.loudnessProgress == nil { ProgressView().controlSize(.small) }
                                Text(status).font(.caption)
                            }
                            if let fraction = model.loudnessProgress {
                                ProgressView(value: fraction)
                            }
                        }
                    }
                    if model.file == nil {
                        Text("Kontrol edilecek export'u soldan seç.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let verdict = model.verdict {
                StatusBadge(text: verdict.summary,
                            kind: verdict.hasFailures ? .fail : (verdict.hasWarnings ? .warn : .ok))
                Table(verdict.checks) {
                    TableColumn("Kontrol") { (check: DeliveryCheck) in Text(check.title) }
                    TableColumn("Beklenen") { (check: DeliveryCheck) in Text(check.expected) }
                    TableColumn("Dosya") { (check: DeliveryCheck) in Text(check.actual) }
                    TableColumn("Sonuç") { (check: DeliveryCheck) in
                        switch check.status {
                        case .pass: StatusBadge(text: "Uygun", kind: .ok)
                        case .warn: StatusBadge(text: "Uyarı", kind: .warn)
                        case .fail: StatusBadge(text: "Uygun değil", kind: .fail)
                        case .skipped: StatusBadge(text: "—", kind: .neutral)
                        }
                    }
                }
                .frame(minHeight: 260)
            }

            if let error = model.error { StatusBadge(text: error, kind: .fail) }
        }
    }

    private func fileCard(_ info: MediaInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "film")
                    .foregroundStyle(.secondary)
                Text(info.fileName)
                    .font(.body.weight(.semibold))
                    .lineLimit(2)
                Spacer()
                Button("Değiştir") { model.choose(nil) }
                    .buttonStyle(.borderless)
            }
            summaryLine("Kapsayıcı", info.container.uppercased())
            if let video = info.video.first {
                summaryLine("Görüntü", "\(VideoCodec.displayName(video.codec)) · \(video.width)×\(video.height)")
                summaryLine("Kare hızı", DeliveryChecker.fps(video.frameRate))
            }
            if let audio = info.audio.first {
                summaryLine("Ses", "\(AudioCodec.displayName(audio.codec)) · \(audio.channels) kanal")
            }
            summaryLine("Süre", Timecode.duration(info.durationSeconds))
            summaryLine("Boyut", ByteFormat.string(info.fileSize))
            if let loudness = info.loudness?.integratedLUFS {
                summaryLine("LUFS", String(format: "%.1f", loudness))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    private func summaryLine(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).font(.system(.body, design: .monospaced))
        }
        .font(.callout)
    }
}
