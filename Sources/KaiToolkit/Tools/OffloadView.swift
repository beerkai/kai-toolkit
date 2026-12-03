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
                    let message = UserCopy.failed("Yedekleme", error)
                    self?.errorMessage = message
                    WorkSession.shared.end()
                    RecentJobs.shared.record(tool: "Kart Yedekle", summary: message, succeeded: false)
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
    @State private var confirmCancel = false

    @MainActor
    init(model: OffloadModel? = nil) {
        _model = StateObject(wrappedValue: model ?? OffloadModel())
    }

    var body: some View {
        ToolPage(tool: .offload, steps: steps) {
            HStack(alignment: .top, spacing: 20) {
                SectionCard(title: "Kaynak") { sourceCard }
                SectionCard(title: "Hedefler") { destinationCard }
            }
            .disabled(model.isRunning)

            SectionCard(title: "Ayarlar") {
                HStack(alignment: .top, spacing: 16) {
                    KaiField(label: "Proje", helpText: "Klasör adında kullanılır. Boş bırakılırsa yalnızca tarih ve kart etiketi yazılır.", prompt: "Reklam", text: $model.project)
                    KaiField(label: "Kart etiketi", helpText: "Kartın üzerindeki ad. Örnek: A001.", prompt: "A001", text: $model.card)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Klasör")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                        Text(folderPreview)
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(Theme.label)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
                            .help("Hedefte oluşacak klasör. Desen Ayarlar'dan değişir.")
                        Text("Salt okunur önizleme")
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                NoticeBanner(text: message, kind: .fail)
            }

            HStack(alignment: .center, spacing: 12) {
                if let hint = blockedReason {
                    DisabledHint(text: hint)
                }
                Spacer(minLength: 12)
                if model.isRunning {
                    KaiButton(title: "İptal", systemImage: "stop.fill", role: .secondary, helpText: "Yarım kopyalar silinir. Kaynak karta dokunulmaz.", shortcut: .cancelAction) {
                        confirmCancel = true
                    }
                } else if model.report != nil {
                    KaiButton(title: "Raporu aç", systemImage: "doc.text", role: .secondary, helpText: "Doğrulama raporunu açar.") {
                        model.openReport()
                    }
                    if let first = model.report?.destinationRoots.first {
                        KaiButton(title: "Klasörü Finder'da göster", systemImage: "folder", role: .secondary, helpText: "Hedef klasörü Finder'da seçer.") {
                            revealInFinder(URL(fileURLWithPath: first))
                        }
                    }
                    KaiButton(title: "Yeni kart", systemImage: "plus", role: .primary, helpText: "Kaynağı temizler. Yeni bir kart seçebilirsiniz.", shortcut: .defaultAction) {
                        model.newCard()
                    }
                } else {
                    KaiButton(
                        title: "Yedeklemeyi başlat",
                        systemImage: "arrow.down.doc",
                        role: .primary,
                        helpText: "Kartı hedeflere kopyalar ve geri okuyarak doğrular. Kaynak silinmez.",
                        shortcut: .defaultAction
                    ) {
                        model.start(settings: settings)
                    }
                    .disabled(!model.canStart)
                }
            }
        }
        .alert("Yedekleme iptal edilsin mi?", isPresented: $confirmCancel) {
            Button("İptal et", role: .destructive) { model.cancel() }
            Button("Çalışmaya devam", role: .cancel) {}
        } message: {
            Text("Tamamlanmamış kopyalar silinir. Kaynak karta dokunulmaz.")
        }
    }

    private var steps: [StepHint] {
        let sourceDone = (model.scanSummary?.fileCount ?? 0) > 0
        let destDone = !model.destinations.isEmpty && model.shortDestinations(pattern: settings.offloadFolderPattern).isEmpty
        let finished = model.report != nil
        return [
            StepHint(id: 1, title: "Kaynak", phase: sourceDone || finished ? .done : .current),
            StepHint(id: 2, title: "Hedef", phase: finished || destDone ? .done : (sourceDone ? .current : .waiting)),
            StepHint(id: 3, title: "Başlat", phase: finished ? .done : (model.canStart || model.isRunning ? .current : .waiting))
        ]
    }

    private var blockedReason: String? {
        if model.isRunning || model.report != nil { return nil }
        if model.source == nil { return "1. Kaynak: kartı veya klasörü bırakın. Sistem dosyaları kopyalanmaz." }
        if model.isScanning { return "Kart taranıyor. Dosya sayısı belli olunca başlatılabilir." }
        if (model.scanSummary?.fileCount ?? 0) == 0 { return "Kopyalanacak dosya yok. .DS_Store ve ._ dosyaları sayılmaz." }
        if model.destinations.isEmpty { return "2. Hedef: en az bir disk veya klasör ekleyin." }
        if !model.shortDestinations(pattern: settings.offloadFolderPattern).isEmpty {
            return "Bir hedefte yer yok. O hedefi kaldırın veya boşaltın; başlat o zaman açılır."
        }
        return nil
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
                        if model.report == nil {
                            KaiIconButton(systemImage: "xmark.circle.fill", label: "Kaynağı kaldır", helpText: "Seçilen kartı temizler. Diske dokunmaz.") {
                                model.chooseSource(nil)
                            }
                        }
                    }
                    if model.isScanning {
                        Text("Taranıyor…").font(.caption).foregroundStyle(.secondary)
                    } else if let summary = model.scanSummary {
                        Text("\(summary.fileCount) dosya · \(ByteFormat.string(summary.bytes))")
                            .font(.body.weight(.semibold))
                    }
                }
            } else {
                DropZone(title: "Kartı ya da klasörü bırak", detail: "Kök klasörü seçin. .DS_Store kopyalanmaz.", allowsDirectories: true, allowsMultiple: false, shortcut: "o") {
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
                    removable: VolumeInfo.isRemovable(destination),
                    canRemove: model.report == nil
                ) {
                    model.destinations.removeAll { $0 == destination }
                }
            }
            if model.report == nil {
                DropZone(title: model.destinations.isEmpty ? "Hedef disk ya da klasör ekle" : "Başka hedef ekle",
                         detail: "Birden fazla disk seçebilirsiniz.",
                         allowsDirectories: true, allowsMultiple: true) { urls in
                    for url in urls where !model.destinations.contains(url) {
                        model.destinations.append(url)
                    }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: report.isSafeToFormat ? "checkmark.circle.fill" : "xmark.octagon.fill")
                    .font(.title)
                    .foregroundStyle(report.isSafeToFormat ? Theme.statusOK : Theme.statusFail)
                Text(report.isSafeToFormat
                     ? "GÜVENLİ — kart formatlanabilir"
                     : "\(report.failedCount) dosyada sorun — FORMATLAMA")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.label)
            }
            Text(report.isSafeToFormat
                 ? "Kaynak silinmedi. Sonraki adım sağ altta: klasörü Finder'da açın veya yeni karta geçin."
                 : "Formatlamayın. Raporu açıp sorunlu dosyaya bakın.")
                .font(.callout)
                .foregroundStyle(Theme.secondaryLabel)
        }
        .modifier(CardChrome())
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
