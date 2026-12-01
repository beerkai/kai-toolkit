import SwiftUI
import AppKit
import KaiCore
import OffloadKit

/// Klasör yapısından kamera ipucu. Emin değilsek nil — yanlış marka göstermeyiz.
enum CameraHint {
    static func detect(at root: URL) -> String? {
        let fm = FileManager.default
        func exists(_ relative: String) -> Bool {
            fm.fileExists(atPath: root.appendingPathComponent(relative).path)
        }
        if exists("PRIVATE/M4ROOT") || exists("PRIVATE/XDROOT") || exists("PRIVATE/AVCHD") {
            return "Sony"
        }
        if exists("DCIM") { return "Genel" }
        return nil
    }
}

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
    @Published var scanSummary: (fileCount: Int, bytes: Int64)?
    @Published var cameraHint: String?
    @Published var isScanning = false
    private var task: Task<Void, Never>?
    private var scanTask: Task<Void, Never>?

    func shortDestinations(pattern: String) -> Set<String> {
        guard let bytes = scanSummary?.bytes, bytes > 0 else { return [] }
        var free: [String: Int64] = [:]
        for destination in destinations {
            free[destination.path] = OffloadEngine.freeSpace(at: destination) ?? Int64.max
        }
        return Set(OffloadPlanner.insufficientSpace(totalBytes: bytes, freeBytesByDestination: free))
    }

    var canStart: Bool {
        guard source != nil, !destinations.isEmpty, !isRunning, !isScanning else { return false }
        guard let count = scanSummary?.fileCount, count > 0 else { return false }
        return shortDestinations(pattern: "").isEmpty
    }

    func chooseSource(_ url: URL?) {
        scanTask?.cancel()
        source = url
        report = nil
        errorMessage = nil
        progress = nil
        scanSummary = nil
        cameraHint = nil
        guard let url else { isScanning = false; return }
        if card == "A001" || card.isEmpty { card = url.lastPathComponent }
        isScanning = true
        scanTask = Task.detached { [weak self] in
            let files = (try? OffloadEngine.scan(url)) ?? []
            let hint = CameraHint.detect(at: url)
            let bytes = files.reduce(Int64(0)) { $0 + $1.size }
            await MainActor.run {
                guard let self, self.source == url else { return }
                self.scanSummary = (files.count, bytes)
                self.cameraHint = hint
                self.isScanning = false
            }
        }
    }

    func newCard() {
        task?.cancel()
        task = nil
        isRunning = false
        chooseSource(nil)
        card = "A001"
    }

    func start(settings: AppSettings) {
        guard let source, canStart else { return }
        let job = OffloadSettings(folderPattern: settings.offloadFolderPattern, project: project, cardLabel: card,
                                  verifyByReadBack: settings.offloadVerify, writeMHL: settings.offloadMHL)
        let engine = OffloadEngine(source: source, destinationRoots: destinations, settings: job, appVersion: AppInfo.version)
        report = nil
        errorMessage = nil
        isRunning = true
        WorkSession.shared.begin("Yedekleme sürüyor, iptal edilsin mi?") { [weak self] in self?.cancel() }
        task = Task.detached(priority: .userInitiated) { [weak self] in
            do {
                let result = try await engine.run { update in
                    Task { @MainActor in self?.progress = update }
                }
                await MainActor.run {
                    self?.report = result
                    self?.isRunning = false
                    WorkSession.shared.end()
                    RecentJobs.shared.record(
                        tool: "Kart Yedekle",
                        summary: result.isSafeToFormat ? "\(result.settings.cardLabel) güvenli" : "\(result.failedCount) dosyada sorun",
                        succeeded: result.isSafeToFormat
                    )
                    Notifier.post(title: result.isSafeToFormat ? "Yedek doğrulandı" : "Yedekte sorun var",
                                  body: "\(result.settings.cardLabel): \(result.results.count) dosya")
                }
            } catch is CancellationError {
                await MainActor.run {
                    self?.isRunning = false
                    self?.errorMessage = "İptal edildi. Yarım kopyalar silindi."
                    WorkSession.shared.end()
                    RecentJobs.shared.record(tool: "Kart Yedekle", summary: "İptal edildi", succeeded: false)
                }
            } catch {
                await MainActor.run {
                    self?.isRunning = false
                    self?.errorMessage = error.localizedDescription
                    WorkSession.shared.end()
                    RecentJobs.shared.record(tool: "Kart Yedekle", summary: error.localizedDescription, succeeded: false)
                }
            }
        }
    }

    func cancel() { task?.cancel() }

    func openReport() {
        guard let folder = report?.destinationRoots.first else { return }
        let root = URL(fileURLWithPath: folder, isDirectory: true)
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        if let txt = files.filter({ $0.lastPathComponent.hasPrefix("KaiOffload_") && $0.pathExtension == "txt" }).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }).first {
            NSWorkspace.shared.open(txt)
        } else {
            revealInFinder(root)
        }
    }
}

struct OffloadView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model: OffloadModel

    @MainActor
    init(model: OffloadModel? = nil) {
        _model = StateObject(wrappedValue: model ?? OffloadModel())
    }

    var body: some View {
        ToolPage(tool: .offload) {
            HStack(alignment: .top, spacing: 20) {
                SectionCard(title: "Kaynak") { sourceCard }
                SectionCard(title: "Hedefler") { destinationCard }
            }
            .disabled(model.isRunning)

            SectionCard(title: "Ayarlar") {
                HStack(alignment: .top, spacing: 16) {
                    labeled("Proje") {
                        TextField("Proje", text: $model.project)
                            .textFieldStyle(.roundedBorder)
                    }
                    labeled("Kart etiketi") {
                        TextField("Kart", text: $model.card)
                            .textFieldStyle(.roundedBorder)
                    }
                    labeled("Klasör") {
                        Text(folderPreview)
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .disabled(model.isRunning)

            if let progress = model.progress, model.isRunning {
                ProgressPanel(
                    title: "Yedekleniyor",
                    fraction: progress.fraction,
                    trailing: trailing(progress),
                    currentFile: progress.currentFile,
                    badges: [
                        ("\(progress.verifiedCount) doğrulandı", .ok),
                        ("\(progress.problemCount) sorun", progress.problemCount > 0 ? .fail : .neutral)
                    ]
                )
            }

            if let report = model.report {
                resultRow(report)
            }

            if let message = model.errorMessage {
                StatusBadge(text: message, kind: .fail)
            }

            HStack {
                Spacer()
                if model.isRunning {
                    Button("İptal") { model.cancel() }
                        .keyboardShortcut(.cancelAction)
                }
                Button("Yedeklemeyi başlat") { model.start(settings: settings) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canStart)
            }
        }
    }

    private var sourceCard: some View {
        Group {
            if let source = model.source {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "sdcard")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(VolumeInfo.displayName(source))
                                .lineLimit(1)
                                .help(source.path)
                            if let hint = model.cameraHint {
                                Text(hint == "Genel" ? "Genel kamera kartı" : hint)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button { model.chooseSource(nil) } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Kaldır")
                    }
                    if model.isScanning {
                        Text("Taranıyor…").font(.caption).foregroundStyle(.secondary)
                    } else if let summary = model.scanSummary {
                        Text("\(summary.fileCount) dosya · \(ByteFormat.string(summary.bytes))")
                            .font(.body.weight(.semibold))
                    }
                }
            } else {
                DropZone(title: "Kartı ya da klasörü bırak", allowsDirectories: true, allowsMultiple: false, shortcut: "o") {
                    model.chooseSource($0.first)
                }
            }
        }
    }

    private var destinationCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            let short = model.shortDestinations(pattern: settings.offloadFolderPattern)
            ForEach(model.destinations, id: \.self) { destination in
                VolumeRow(
                    url: destination,
                    freeBytes: OffloadEngine.freeSpace(at: destination),
                    insufficient: short.contains(destination.path),
                    removable: VolumeInfo.isRemovable(destination)
                ) {
                    model.destinations.removeAll { $0 == destination }
                }
            }
            DropZone(title: "Hedef disk ya da klasör ekle", allowsDirectories: true, allowsMultiple: true) { urls in
                for url in urls where !model.destinations.contains(url) {
                    model.destinations.append(url)
                }
            }
        }
    }

    private var folderPreview: String {
        OffloadPlanner.destinationSubfolder(
            settings: OffloadSettings(folderPattern: settings.offloadFolderPattern, project: model.project, cardLabel: model.card),
            date: Date()
        )
    }

    private func resultRow(_ report: OffloadReport) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: report.isSafeToFormat ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .font(.title)
                    .foregroundStyle(report.isSafeToFormat ? Color.green : Color.red)
                Text(report.isSafeToFormat
                     ? "GÜVENLİ — kart formatlanabilir"
                     : "\(report.failedCount) dosyada sorun — FORMATLAMA")
                    .font(.title3.weight(.semibold))
            }
            HStack(spacing: 8) {
                Button("Raporu aç") { model.openReport() }
                if let first = report.destinationRoots.first {
                    Button("Finder'da göster") { revealInFinder(URL(fileURLWithPath: first)) }
                }
                Button("Yeni kart") { model.newCard() }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }

    private func labeled<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func trailing(_ progress: OffloadProgress) -> String {
        var parts = ["\(ByteFormat.string(progress.bytesDone)) / \(ByteFormat.string(progress.bytesTotal))"]
        if let speed = progress.throughput {
            parts.append(String(format: "%.0f MB/s", speed))
            let remaining = Double(progress.bytesTotal - progress.bytesDone) / (speed * 1_000_000)
            if remaining.isFinite, remaining > 1 {
                parts.append("~\(Timecode.duration(remaining)) kaldı")
            }
        }
        return parts.joined(separator: " · ")
    }
}
