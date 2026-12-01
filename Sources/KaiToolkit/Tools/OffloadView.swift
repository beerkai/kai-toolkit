import SwiftUI
import AppKit
import KaiCore
import OffloadKit

@MainActor
final class OffloadModel: ObservableObject {
    @Published var source: URL?
    @Published var destinations: [URL] = []
    @Published var project = ""
    @Published var card = "A001"
    @Published var progress: OffloadProgress?
    @Published var report: OffloadReport?
    @Published var errorMessage: String?
    @Published var isRunning = false
    private var task: Task<Void, Never>?

    var canStart: Bool { source != nil && !destinations.isEmpty && !isRunning }

    func start(settings: AppSettings) {
        guard let source else { return }
        let s = OffloadSettings(folderPattern: settings.offloadFolderPattern, project: project, cardLabel: card,
                                verifyByReadBack: settings.offloadVerify, writeMHL: settings.offloadMHL)
        let engine = OffloadEngine(source: source, destinationRoots: destinations, settings: s, appVersion: AppInfo.version)
        report = nil
        errorMessage = nil
        isRunning = true
        task = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let r = try await engine.run { p in
                    Task { @MainActor in self?.progress = p }
                }
                await MainActor.run {
                    self?.report = r
                    self?.isRunning = false
                    Notifier.post(title: r.isSafeToFormat ? "Yedek doğrulandı" : "Yedekte sorun var",
                                  body: "\(r.settings.cardLabel): \(r.results.count) dosya")
                }
            } catch is CancellationError {
                await MainActor.run { self?.isRunning = false; self?.errorMessage = "İptal edildi." }
            } catch {
                await MainActor.run { self?.isRunning = false; self?.errorMessage = error.localizedDescription }
            }
        }
    }

    func cancel() { task?.cancel() }
}

struct OffloadView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model = OffloadModel()

    var body: some View {
        ToolPage(tool: .offload) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Kaynak kart").font(.headline)
                    if let s = model.source {
                        pathRow(s) { model.source = nil }
                    } else {
                        DropZone(title: "Kartı ya da klasörü bırak", allowsDirectories: true, allowsMultiple: false) {
                            model.source = $0.first
                            if model.card == "A001", let name = $0.first?.lastPathComponent { model.card = name }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hedefler").font(.headline)
                    ForEach(model.destinations, id: \.self) { d in
                        pathRow(d) { model.destinations.removeAll { $0 == d } }
                    }
                    DropZone(title: "Hedef disk/klasör ekle", allowsDirectories: true, allowsMultiple: true) { urls in
                        for u in urls where !model.destinations.contains(u) { model.destinations.append(u) }
                    }
                }
            }

            Form {
                TextField("Proje", text: $model.project)
                TextField("Kart etiketi", text: $model.card)
                LabeledContent("Klasör") {
                    Text(OffloadPlanner.destinationSubfolder(
                        settings: OffloadSettings(folderPattern: settings.offloadFolderPattern,
                                                  project: model.project, cardLabel: model.card),
                        date: Date()))
                    .font(.system(.body, design: .monospaced))
                }
                Toggle("Hedeften geri okuyarak doğrula (önerilen)", isOn: $settings.offloadVerify)
                Toggle("ASC MHL yaz", isOn: $settings.offloadMHL)
            }
            .formStyle(.grouped)
            .frame(maxWidth: 560)

            HStack {
                if model.isRunning {
                    Button("İptal", role: .cancel) { model.cancel() }
                } else {
                    Button("Yedeklemeyi başlat") { model.start(settings: settings) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!model.canStart)
                }
            }

            if let p = model.progress, model.isRunning {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: p.fraction)
                    Text("\(p.fileIndex + 1)/\(p.fileCount) · \(p.currentFile)").font(.caption).lineLimit(1)
                    Text("\(ByteFormat.string(p.bytesDone)) / \(ByteFormat.string(p.bytesTotal))"
                         + (p.throughput.map { String(format: " · %.0f MB/s", $0) } ?? ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }

            if let r = model.report {
                VStack(alignment: .leading, spacing: 8) {
                    StatusBadge(text: r.isSafeToFormat ? "GÜVENLİ — kart formatlanabilir" : "\(r.failedCount) dosyada sorun — formatlama",
                                kind: r.isSafeToFormat ? .ok : .fail)
                    ScrollView {
                        Text(r.plainTextSummary())
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 180)
                    HStack {
                        ForEach(r.destinationRoots, id: \.self) { d in
                            Button("Finder'da göster: \(URL(fileURLWithPath: d).deletingLastPathComponent().lastPathComponent)") {
                                revealInFinder(URL(fileURLWithPath: d))
                            }
                        }
                    }
                }
            }

            if let e = model.errorMessage {
                StatusBadge(text: e, kind: .fail)
            }
        }
    }

    private func pathRow(_ url: URL, remove: @escaping () -> Void) -> some View {
        HStack {
            Image(systemName: "externaldrive")
            Text(url.path).lineLimit(1).truncationMode(.middle)
            Spacer()
            if let free = OffloadEngine.freeSpace(at: url) {
                Text(ByteFormat.string(free) + " boş").font(.caption).foregroundStyle(.secondary)
            }
            Button(action: remove) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .disabled(model.isRunning)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
    }
}
