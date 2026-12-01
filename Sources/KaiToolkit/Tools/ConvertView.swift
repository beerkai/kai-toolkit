import SwiftUI
import AppKit
import KaiCore
import MediaKit
import ToolsKit

struct ConvertJob: Identifiable {
    enum State: Equatable {
        case waiting
        case running(Double?)
        case done(URL)
        case failed(String)
    }

    let id = UUID()
    let input: URL
    var state: State = .waiting
    var engine: TranscodeEngine?
}

@MainActor
final class ConvertModel: ObservableObject {
    @Published var jobs: [ConvertJob] = []
    @Published var presetID = TranscodePreset.builtIn[0].id
    @Published var isRunning = false
    @Published var ffmpegInstalled = ToolLocator.ffmpeg != nil
    @Published var installing = false
    @Published var installFraction: Double?
    @Published var message: String?
    @Published var pendingStopID: UUID?
    @Published var sessionFolder: URL?
    private var task: Task<Void, Never>?
    private var jobTasks: [UUID: Task<Void, Never>] = [:]
    private var removeAfterCancel: Set<UUID> = []

    var preset: TranscodePreset { TranscodePreset.builtIn.first { $0.id == presetID } ?? TranscodePreset.builtIn[0] }

    func add(_ urls: [URL]) {
        for url in urls where !jobs.contains(where: { $0.input == url }) {
            jobs.append(ConvertJob(input: url))
        }
    }

    func decision(for job: ConvertJob, preference: EnginePreference) -> EngineSelector.Decision {
        EngineSelector.decide(inputExtension: job.input.pathExtension, preset: preset,
                              preference: preference, ffmpegAvailable: ffmpegInstalled)
    }

    func needsFFmpeg(preference: EnginePreference) -> Bool {
        jobs.contains {
            if case .needsFFmpeg = decision(for: $0, preference: preference) { return true }
            return false
        }
    }

    func installFFmpeg() {
        installing = true
        installFraction = 0
        message = nil
        Task {
            do {
                let tools = ToolManifest.mediaTools
                for (index, spec) in tools.enumerated() {
                    _ = try await ToolInstaller.install(spec) { fraction in
                        let overall = (Double(index) + fraction) / Double(max(tools.count, 1))
                        Task { @MainActor in self.installFraction = overall }
                    }
                }
                ffmpegInstalled = ToolLocator.ffmpeg != nil
            } catch {
                message = UserCopy.failed("FFmpeg kurulumu", error)
            }
            installing = false
            installFraction = nil
        }
    }

    /// Bekleyen, biten ve hatalı satır onay olmadan listeden çıkar. Çıktı silinmez.
    /// Çalışan satır onay ister; onay `confirmStop` ile süreci durdurur, yarım çıktıyı siler ve satırı kaldırır.
    func dismiss(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        switch jobs[index].state {
        case .running:
            pendingStopID = id
        case .waiting, .done, .failed:
            jobs.remove(at: index)
        }
    }

    func confirmStop() {
        guard let id = pendingStopID else { return }
        pendingStopID = nil
        removeAfterCancel.insert(id)
        jobTasks[id]?.cancel()
    }

    func cancelStopPrompt() { pendingStopID = nil }

    func start(preference: EnginePreference, settings: AppSettings) {
        isRunning = true
        WorkSession.shared.begin("Dönüştürme sürüyor, iptal edilsin mi?") { [weak self] in self?.cancel() }
        task = Task { @MainActor in
            let ids = self.jobs.filter { $0.state == .waiting }.map(\.id)
            for id in ids {
                if Task.isCancelled { break }
                guard self.jobs.contains(where: { $0.id == id && $0.state == .waiting }) else { continue }
                let child = Task { @MainActor in
                    await self.convert(id, preference: preference, settings: settings)
                }
                self.jobTasks[id] = child
                await child.value
                self.jobTasks[id] = nil
            }
            self.isRunning = false
            WorkSession.shared.end()
            RecentJobs.shared.record(tool: "Dönüştür", summary: "\(self.doneCount) dosya hazır", succeeded: self.doneCount > 0)
            Notifier.post(title: "Dönüştürme bitti", body: "\(self.doneCount) dosya hazır")
        }
    }

    func destinationSummary(settings: AppSettings) -> String {
        if let sessionFolder { return sessionFolder.path }
        switch settings.outputFolderPolicy {
        case .besideSource:
            return "Her dosyanın yanında / \(OutputFolder.subfolderName)"
        case .lastChosen:
            return settings.resolvedOutputFolder()?.path ?? "Henüz seçilmedi — kaynağın yanında \(OutputFolder.subfolderName)"
        case .askEachTime:
            return "Dönüştürmeden önce sorulacak"
        }
    }

    func revealDestination(settings: AppSettings) -> URL? {
        if let sessionFolder { return sessionFolder }
        if let saved = settings.resolvedOutputFolder() { return saved }
        return jobs.first.map { OutputFolder.besideSource(file: $0.input).deletingLastPathComponent() }
    }

    func pickDestination(settings: AppSettings) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Hedef klasör"
        panel.message = "Dönüşen dosyalar buraya yazılır. Kaynak dosyalar değişmez."
        if panel.runModal() == .OK, let url = panel.url {
            sessionFolder = url
            settings.rememberOutputFolder(url)
        }
    }

    private func convert(_ id: UUID, preference: EnginePreference, settings: AppSettings) async {
        guard let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].state == .waiting else { return }
        let preset = self.preset
        let input = jobs[index].input
        let directory: URL
        do {
            directory = try preparedFolder(for: input, settings: settings)
        } catch {
            setFailed(id, error.localizedDescription)
            return
        }
        let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
        let plain = OutputNaming.outputName(inputFileName: input.lastPathComponent, preset: preset, existing: [])
        let parts = FileNameParts.split(plain)
        var reserved = existing
        reserved.insert(input.lastPathComponent)
        let output = directory.appendingPathComponent(
            OutputNaming.uniqueCopy(stem: parts.stem, ext: parts.ext, existing: reserved)
        )
        switch decision(for: jobs[index], preference: preference) {
        case .use(.apple):
            jobs[index].engine = .apple
            jobs[index].state = .running(0)
            do {
                try await AppleTranscoder.export(input: input, output: output, preset: preset) { [weak self] fraction in
                    Task { @MainActor in self?.setProgress(id, fraction) }
                }
                setDone(id, output)
            } catch {
                setFailed(id, cancelledMessage(error))
            }
        case .use(.ffmpeg):
            jobs[index].engine = .ffmpeg
            jobs[index].state = .running(nil)
            do {
                let duration = (try? await MediaProbe.probe(input).durationSeconds) ?? 0
                try await FFmpegRunner.run(input: input, output: output, preset: preset,
                                           durationSeconds: duration) { [weak self] fraction in
                    Task { @MainActor in self?.setProgress(id, fraction) }
                }
                setDone(id, output)
            } catch {
                setFailed(id, cancelledMessage(error))
            }
        case .needsFFmpeg:
            jobs[index].state = .failed("Bu dönüşüm için FFmpeg gerekli.")
        case .unsupported(let reason):
            jobs[index].state = .failed(reason)
        }
    }

    private func setProgress(_ id: UUID, _ fraction: Double?) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        if case .running = jobs[index].state {
            jobs[index].state = .running(fraction)
        }
    }

    private func setDone(_ id: UUID, _ output: URL) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].state = .done(output)
    }

    private func setFailed(_ id: UUID, _ message: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        if removeAfterCancel.contains(id) {
            removeAfterCancel.remove(id)
            jobs.remove(at: index)
            return
        }
        jobs[index].state = .failed(message)
    }

    private func cancelledMessage(_ error: Error) -> String {
        if error is CancellationError { return cancelCopy }
        if let run = error as? FFmpegRunner.RunError, case .cancelled = run { return cancelCopy }
        if let export = error as? AppleTranscoder.ExportError, case .cancelled = export { return cancelCopy }
        return UserCopy.failed("Dönüştürme", error)
    }

    private var cancelCopy: String { "İptal edildi. Yarım çıktı silindi. Kaynak dosyaya dokunulmadı." }

    private func preparedFolder(for input: URL, settings: AppSettings) throws -> URL {
        let chosen = sessionFolder ?? OutputFolder.resolve(
            policy: settings.outputFolderPolicy,
            source: input,
            lastChosen: settings.resolvedOutputFolder(),
            asked: nil
        )
        guard let folder = chosen else {
            throw FolderWriteError.needsChoice
        }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw FolderWriteError.notWritable(folder.path)
        }
        guard FileManager.default.isWritableFile(atPath: folder.path) else {
            throw FolderWriteError.notWritable(folder.path)
        }
        return folder
    }

    func cancel() {
        task?.cancel()
        for job in jobTasks.values { job.cancel() }
    }

    var doneCount: Int {
        jobs.filter { job in
            if case .done = job.state { return true }
            return false
        }.count
    }

    func clearFinished() {
        jobs.removeAll { job in
            if case .waiting = job.state { return false }
            if case .running = job.state { return false }
            return true
        }
    }
}

struct ConvertView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model: ConvertModel
    @State private var confirmCancel = false

    @MainActor
    init(model: ConvertModel? = nil) {
        _model = StateObject(wrappedValue: model ?? ConvertModel())
    }

    var body: some View {
        ToolPage(tool: .convert, steps: steps) {
            DropZone(title: "Video ya da ses dosyalarını bırak", detail: "Birden fazla dosya seçebilirsiniz. Kaynağın üzerine yazılmaz.",
                     allowsDirectories: false, allowsMultiple: true, shortcut: "o") {
                model.add($0)
            }
            .disabled(model.isRunning)

            DestinationFolderBar(
                summary: model.destinationSummary(settings: settings),
                revealURL: model.revealDestination(settings: settings)
            ) {
                model.pickDestination(settings: settings)
            }
            .disabled(model.isRunning)

            HStack(alignment: .top, spacing: 16) {
                Text(model.preset.detail)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 22)
                KaiMenuPicker(
                    label: "Hedef format",
                    helpText: "Çıktı kaynağın yanına, yeni bir adla yazılır.",
                    selection: $model.presetID,
                    options: TranscodePreset.builtIn.map { KaiChoice(value: $0.id, title: $0.name) }
                )
                .frame(maxWidth: 320)
                .disabled(model.isRunning)
            }

            if model.needsFFmpeg(preference: settings.enginePreference) && !model.ffmpegInstalled {
                ffmpegBanner
            }

            if model.jobs.isEmpty {
                EmptyState(symbol: "film.stack", title: "Kuyruk boş", detail: "1. Dosya bırakın. 2. Formatı seçin. 3. Dönüştür'e basın.")
            } else {
                Table(model.jobs) {
                    TableColumn("Dosya") { (job: ConvertJob) in
                        QueueFileCell(name: job.input.lastPathComponent, path: job.input.path,
                                      forceVisible: SnapshotDirector.shared.isActive) {
                            model.dismiss(job.id)
                        }
                    }
                    TableColumn("Format") { (_: ConvertJob) in
                        Text(model.preset.name).lineLimit(1)
                    }
                    TableColumn("Motor") { (job: ConvertJob) in
                        engineBadge(job)
                    }
                    TableColumn("Durum") { (job: ConvertJob) in
                        stateView(job.state)
                    }
                }
                .frame(height: 150)
            }

            if model.pendingStopID != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Dönüştürme durdurulsun mu? Yarım kalan çıktı silinecek.")
                        .foregroundStyle(Theme.label)
                    HStack(spacing: 8) {
                        KaiButton(title: "Durdur", systemImage: "stop.fill", role: .destructive, helpText: "Süreç sonlanır, yarım dosya silinir. Kaynak durur.") {
                            model.confirmStop()
                        }
                        KaiButton(title: "Vazgeç", role: .secondary, helpText: "Dönüştürme sürer.") {
                            model.cancelStopPrompt()
                        }
                    }
                }
                .modifier(CardChrome())
            }

            if let message = model.message { NoticeBanner(text: message, kind: .fail) }

            HStack(alignment: .center, spacing: 12) {
                if let hint = blockedReason {
                    DisabledHint(text: hint)
                }
                Spacer(minLength: 12)
                if model.isRunning {
                    KaiButton(title: "İptal", systemImage: "stop.fill", role: .secondary, helpText: "Süren dönüşüm durur. Bitmiş dosyalar kalır.", shortcut: .cancelAction) {
                        confirmCancel = true
                    }
                } else {
                    KaiButton(title: "Bitenleri temizle", systemImage: "trash", role: .destructive, helpText: "Listeden biten ve hatalı satırları siler. Dosyalara dokunmaz.") {
                        model.clearFinished()
                    }
                    .disabled(!hasFinished)
                    KaiButton(title: "Dönüştür", systemImage: "arrow.triangle.2.circlepath", role: .primary,
                              helpText: "Bekleyen dosyaları seçilen formata çevirir. Kaynak silinmez.", shortcut: .defaultAction) {
                        model.start(preference: settings.enginePreference, settings: settings)
                    }
                    .disabled(blockedReason != nil)
                }
            }
        }
        .alert("Dönüştürme iptal edilsin mi?", isPresented: $confirmCancel) {
            Button("İptal et", role: .destructive) { model.cancel() }
            Button("Çalışmaya devam", role: .cancel) {}
        } message: {
            Text("Süren dosya yarım kalabilir. Bitmiş çıktılar durur. Kaynak silinmez.")
        }
    }

    private var hasFinished: Bool {
        model.jobs.contains { job in
            if case .waiting = job.state { return false }
            if case .running = job.state { return false }
            return true
        }
    }

    private var steps: [StepHint] {
        let hasFiles = !model.jobs.isEmpty
        let ready = hasFiles && !model.needsFFmpeg(preference: settings.enginePreference) || (hasFiles && model.ffmpegInstalled)
        let started = model.isRunning || model.doneCount > 0
        return [
            StepHint(id: 1, title: "Dosya", phase: hasFiles ? .done : .current),
            StepHint(id: 2, title: "Format", phase: hasFiles ? .done : .waiting),
            StepHint(id: 3, title: "Dönüştür", phase: started ? .current : (ready && hasFiles ? .current : .waiting))
        ]
    }

    private var blockedReason: String? {
        if model.isRunning { return nil }
        if model.jobs.isEmpty { return "1. Dosya: video veya ses bırakın. Kaynağın üzerine yazılmaz." }
        if model.needsFFmpeg(preference: settings.enginePreference) && !model.ffmpegInstalled {
            return "Bu format FFmpeg ister. İndirme bitmeden Dönüştür açılmaz."
        }
        let waiting = model.jobs.contains { $0.state == .waiting }
        if !waiting { return "Bekleyen dosya yok. Yeni dosya bırakın veya listeyi temizleyin." }
        return nil
    }

    private var ffmpegBanner: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "shippingbox")
                .foregroundStyle(Theme.statusWarn)
            VStack(alignment: .leading, spacing: 6) {
                Text("Bu format için FFmpeg gerekiyor. Bir kez indirilir, SHA-256 ile doğrulanır.")
                    .foregroundStyle(Theme.label)
                if let fraction = model.installFraction {
                    KaiProgress(fraction: fraction)
                        .frame(maxWidth: 280)
                }
            }
            Spacer()
            KaiButton(title: model.installing ? "İndiriliyor…" : "FFmpeg'i indir", systemImage: "arrow.down.circle", role: .secondary,
                      helpText: "FFmpeg ve ffprobe indirilir, özeti doğrulanır, sonra kurulur.") {
                model.installFFmpeg()
            }
            .disabled(model.installing)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: Theme.radiusCard).fill(Theme.statusWarn.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).strokeBorder(Theme.statusWarn.opacity(0.35), lineWidth: 1))
    }

    @ViewBuilder
    private func engineBadge(_ job: ConvertJob) -> some View {
        if let engine = job.engine {
            StatusBadge(text: engine == .apple ? "Apple" : "FFmpeg", kind: .neutral)
        } else {
            switch model.decision(for: job, preference: settings.enginePreference) {
            case .use(.apple):
                StatusBadge(text: "Apple", kind: .neutral)
            case .use(.ffmpeg):
                StatusBadge(text: "FFmpeg", kind: .neutral)
            case .needsFFmpeg:
                StatusBadge(text: "FFmpeg gerekli", kind: .warn)
            case .unsupported:
                StatusBadge(text: "Desteklenmiyor", kind: .fail)
            }
        }
    }

    @ViewBuilder
    private func stateView(_ state: ConvertJob.State) -> some View {
        switch state {
        case .waiting:
            Text("Bekliyor").foregroundStyle(.secondary)
        case .running(let fraction):
            KaiProgress(fraction: fraction).frame(width: 120)
        case .done(let url):
            KaiButton(title: "Göster", systemImage: "folder", role: .secondary, helpText: "Çıktıyı Finder'da seçer.") {
                revealInFinder(url)
            }
        case .failed(let message):
            StatusBadge(text: "Hata", kind: .fail).help(message)
        }
    }
}

private enum FolderWriteError: LocalizedError {
    case needsChoice
    case notWritable(String)

    var errorDescription: String? {
        switch self {
        case .needsChoice:
            return "Hedef klasör seçilmedi. Klasör seçin ya da Ayarlar'dan «kaynağın yanında»yı açın."
        case .notWritable(let path):
            return "Hedef klasöre yazılamıyor: \(path). Başka bir klasör seçin. Kaynak dosya duruyor."
        }
    }
}

private struct QueueFileCell: View {
    let name: String
    let path: String
    var forceVisible: Bool
    let remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 6) {
            Text(name)
                .lineLimit(1)
                .help(path)
            Spacer(minLength: 4)
            KaiIconButton(systemImage: "xmark", label: "Kuyruktan kaldır", helpText: "Bekleyen satırı çıkarır. Çalışan işi durdurur ve yarım çıktıyı siler. Biten çıktı diskte kalır.") {
                remove()
            }
            .opacity(forceVisible || hover ? 1 : 0)
            .accessibilityLabel("Kuyruktan kaldır")
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}
