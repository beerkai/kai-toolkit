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

    func check() {
        guard let file else { return }
        task?.cancel()
        error = nil
        verdict = nil
        let spec = self.spec
        task = Task {
            do {
                status = "Dosya inceleniyor…"
                var info = try await MediaProbe.probe(file)
                if spec.needsLoudness && !info.audio.isEmpty {
                    status = "Ses yüksekliği ölçülüyor…"
                    loudnessProgress = 0
                    info.loudness = try await LoudnessReader.measure(file) { [weak self] p in
                        Task { @MainActor in self?.loudnessProgress = p }
                    }
                }
                self.info = info
                verdict = DeliveryChecker.check(info, against: spec)
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
            }
            status = nil
            loudnessProgress = nil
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
    @StateObject private var model = DeliveryModel()

    var body: some View {
        ToolPage(tool: .delivery) {
            HStack(alignment: .top, spacing: 16) {
                DropZone(title: model.file?.lastPathComponent ?? "Export dosyasını bırak",
                         allowsDirectories: false, allowsMultiple: false) {
                    model.file = $0.first
                    model.info = nil
                    model.check()
                }
                .frame(maxWidth: 360)

                VStack(alignment: .leading, spacing: 8) {
                    Picker("Şartname", selection: $model.specID) {
                        ForEach(DeliverySpec.builtIn) { Text($0.name).tag($0.id) }
                    }
                    .onChange(of: model.specID) { _, _ in model.recheck() }
                    if let note = model.spec.note {
                        Text(note).font(.caption).foregroundStyle(.secondary)
                    }
                    if let s = model.status {
                        HStack {
                            if let p = model.loudnessProgress { ProgressView(value: p).frame(width: 140) } else { ProgressView().controlSize(.small) }
                            Text(s).font(.caption)
                        }
                    }
                }
            }

            if let v = model.verdict {
                StatusBadge(text: v.summary, kind: v.hasFailures ? .fail : (v.hasWarnings ? .warn : .ok))
                Table(v.checks) {
                    TableColumn("Kontrol") { (c: DeliveryCheck) in Text(c.title) }
                    TableColumn("Beklenen") { (c: DeliveryCheck) in Text(c.expected) }
                    TableColumn("Dosya") { (c: DeliveryCheck) in Text(c.actual) }
                    TableColumn("Sonuç") { (c: DeliveryCheck) in
                        switch c.status {
                        case .pass: StatusBadge(text: "Uygun", kind: .ok)
                        case .warn: StatusBadge(text: "Uyarı", kind: .warn)
                        case .fail: StatusBadge(text: "Uygun değil", kind: .fail)
                        case .skipped: StatusBadge(text: "—", kind: .neutral)
                        }
                    }
                }
                .frame(minHeight: 260)
            }

            if let e = model.error { StatusBadge(text: e, kind: .fail) }
        }
    }
}
