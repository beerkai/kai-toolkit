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

    let id: UUID
    let input: URL
    var category: ConvertCategory
    var targetID: String
    var state: State
    var engine: TranscodeEngine?

    init(id: UUID = UUID(), input: URL, state: State = .waiting, engine: TranscodeEngine? = nil,
         category: ConvertCategory? = nil, targetID: String? = nil) {
        self.id = id
        self.input = input
        self.state = state
        self.engine = engine
        let detected = category ?? ConvertCategory.detect(fileExtension: input.pathExtension)
        self.category = detected
        if let targetID {
            self.targetID = targetID
        } else if detected == .image {
            self.targetID = ConvertCatalog.defaultImageChoiceID(sourceExtension: input.pathExtension, webpWritable: true)
        } else {
            self.targetID = ConvertCatalog.defaultTargetID(for: detected, webpWritable: true) ?? ""
        }
    }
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
            jobs.append(ConvertJob(input: url, targetID: defaultTarget(for: url)))
        }
    }

    func setTarget(_ id: UUID, _ targetID: String) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        let job = jobs[index]
        if job.category == .image {
            let choice = ConvertCatalog.imageChoices(sourceExtension: job.input.pathExtension, webpWritable: webpAllowed)
                .first { $0.id == targetID }
            if choice?.enabled == false {
                message = choice?.disabledReason ?? "WebP için FFmpeg gerekli"
                return
            }
        }
        jobs[index].targetID = targetID
        if message == "WebP için FFmpeg gerekli" { message = nil }
    }

    var showsImageQuality: Bool {
        jobs.contains { job in
            guard job.category == .image else { return false }
            return ConvertCatalog.imageChoices(sourceExtension: job.input.pathExtension, webpWritable: webpAllowed)
                .first { $0.id == job.targetID }?.usesQuality == true
        }
    }

    var webpInstallHint: Bool {
        !webpAllowed && jobs.contains { $0.category == .image }
    }

    private func defaultTarget(for url: URL) -> String? {
        let category = ConvertCategory.detect(fileExtension: url.pathExtension)
        if category == .video || category == .audio { return presetID }
        return ConvertCatalog.defaultTargetID(for: category, webpWritable: webpAllowed)
    }

    var webpAllowed: Bool { ImageFileConverter.canWriteWebP() || ToolLocator.ffmpeg != nil }

    func targets(for job: ConvertJob) -> [ConvertTarget] {
        ConvertCatalog.targets(for: job.category, webpWritable: webpAllowed)
    }

    func decision(for job: ConvertJob, preference: EnginePreference) -> EngineSelector.Decision {
        let chosen = TranscodePreset.builtIn.first { $0.id == job.targetID } ?? preset
        return EngineSelector.decide(inputExtension: job.input.pathExtension, preset: chosen,
                                     preference: preference, ffmpegAvailable: ffmpegInstalled)
    }

    func needsFFmpeg(preference: EnginePreference) -> Bool {
        jobs.contains { job in
            guard job.category == .video || job.category == .audio else { return false }
            if case .needsFFmpeg = decision(for: job, preference: preference) { return true }
            return false
        }
    }

    var needsLibreOffice: Bool {
        jobs.contains { ConvertCatalog.needsLibreOffice(fileExtension: $0.input.pathExtension) && LibreOfficeLocator.soffice == nil }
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
        if settings.outputFolderPolicy == .askEachTime && sessionFolder == nil {
            pickDestination(settings: settings)
            guard sessionFolder != nil else {
                message = "Hedef klasör seçilmedi. Dönüştürme başlamadı. Kaynak dosyalar duruyor."
                return
            }
        }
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
            self.finishNotice(settings: settings, title: "Dönüştürme bitti", body: "\(self.doneCount) dosya hazır")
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
        let input = jobs[index].input
        let preset = TranscodePreset.builtIn.first { $0.id == jobs[index].targetID } ?? self.preset
        let directory: URL
        do {
            directory = try preparedFolder(for: input, settings: settings)
        } catch {
            setFailed(id, error.localizedDescription)
            return
        }
        let job = jobs[index]
        if job.category == .image || job.category == .document || job.category == .pdf {
            await convertFile(id, job: job, directory: directory, settings: settings)
            return
        }
        if job.category == .unknown {
            setFailed(id, "Bu dosya türü dönüştürülemiyor.")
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
        switch decision(for: job, preference: preference) {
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

    private func convertFile(_ id: UUID, job: ConvertJob, directory: URL, settings: AppSettings) async {
        let imageChoice = job.category == .image
            ? ConvertCatalog.imageChoices(sourceExtension: job.input.pathExtension, webpWritable: webpAllowed).first { $0.id == job.targetID }
            : nil
        guard job.category != .image || imageChoice?.enabled == true else {
            setFailed(id, imageChoice?.disabledReason ?? "WebP için FFmpeg gerekli")
            return
        }
        guard let target = imageChoice.map({
            ConvertTarget(id: $0.id, title: $0.title, fileExtension: $0.fileExtension, category: .image, note: $0.disabledReason)
        }) ?? ConvertCatalog.target(id: job.targetID, webpWritable: webpAllowed) else {
            setFailed(id, "Bu dosya için uygun hedef biçim yok.")
            return
        }
        if ConvertCatalog.needsLibreOffice(fileExtension: job.input.pathExtension), LibreOfficeLocator.soffice == nil {
            setFailed(id, "LibreOffice gerekli – indir. Ayarlar → Araçlar.")
            return
        }
        var reserved = Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
        reserved.insert(job.input.lastPathComponent)
        let stem = FileNameParts.split(job.input.lastPathComponent).stem
        let output = directory.appendingPathComponent(
            OutputNaming.uniqueCopy(stem: stem, ext: target.fileExtension, existing: reserved)
        )
        markRunning(id)
        do {
            switch job.category {
            case .image:
                if target.fileExtension.lowercased() == "webp", !ImageFileConverter.canWriteWebP(), let ffmpeg = ToolLocator.ffmpeg {
                    try await runFFmpegImage(ffmpeg, input: job.input, output: output, settings: settings)
                } else if target.id == "image-pdf" {
                    try PDFComposer.imagesToPDF(files: [job.input], output: output, plan: settings.pdfPlan)
                } else {
                    try ImageFileConverter.convert(input: job.input, output: output, options: settings.imageOptions)
                }
                setDone(id, output)
            case .pdf:
                let pages = try PDFComposer.exportPages(pdf: job.input, folder: directory, format: target.fileExtension, plan: settings.pdfPlan, existing: &reserved)
                setDone(id, pages[0])
            case .document:
                try DocumentFileConverter.convert(input: job.input, output: output)
                setDone(id, output)
            default:
                setFailed(id, "Bu dosya türü dönüştürülemiyor.")
            }
        } catch {
            try? FileManager.default.removeItem(at: output)
            setFailed(id, cancelledMessage(error))
        }
    }

    private func runFFmpegImage(_ ffmpeg: URL, input: URL, output: URL, settings: AppSettings) async throws {
        let process = Process()
        process.executableURL = ffmpeg
        let quality = max(1, min(100, Int((settings.imageQuality * 100).rounded())))
        var args = ["-y", "-i", input.path]
        switch settings.imageOptions.resize {
        case .original:
            break
        case .longEdge(let edge):
            let edge = max(edge, 1)
            args += ["-vf", "scale='if(gt(iw,ih),min(\(edge),iw),-2)':'if(gt(iw,ih),-2,min(\(edge),ih))'"]
        case .percent(let percent):
            let percent = max(percent, 1)
            args += ["-vf", "scale=trunc(iw*\(percent)/100/2)*2:trunc(ih*\(percent)/100/2)*2"]
        }
        if !settings.imageOptions.keepMetadata {
            args += ["-map_metadata", "-1"]
        }
        args += ["-c:v", "libwebp", "-quality", "\(quality)", output.path]
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ImageFileConverter.Failure.cannotWrite
        }
    }

    private func markRunning(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        jobs[index].state = .running(nil)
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

    private func finishNotice(settings: AppSettings, title: String, body: String) {
        if settings.notifyOnFinish { Notifier.post(title: title, body: body) }
        if settings.soundOnFinish { NSSound.beep() }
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
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @StateObject private var model: ConvertModel
    @State private var confirmCancel = false

    @MainActor
    init(model: ConvertModel? = nil) {
        _model = StateObject(wrappedValue: model ?? ConvertModel())
    }

    var body: some View {
        ToolPage(tool: .convert, steps: steps) {
            DropZone(title: "Dosya bırak", detail: "Video, ses, görsel veya belge. Karışık kuyruk olur. Kaynak silinmez.",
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
                    label: "Video ayarı",
                    helpText: outputNote,
                    selection: $model.presetID,
                    options: TranscodePreset.builtIn.filter { $0.kind != .audio }.map { KaiChoice(value: $0.id, title: $0.name) }
                )
                .frame(maxWidth: 320)
                .disabled(model.isRunning)
            }

            if model.needsFFmpeg(preference: settings.enginePreference) && !model.ffmpegInstalled {
                ffmpegBanner
            }
            if model.needsLibreOffice {
                NoticeBanner(text: "LibreOffice gerekli – indir. Hesap tablosu ve sunum Ayarlar → Araçlar'dan kurulur. Dosya repoya girmez.", kind: .warn)
            }
            if model.jobs.contains(where: { $0.category == .image }) {
                imageOptions
            }
            if model.webpInstallHint {
                HStack(alignment: .center, spacing: 12) {
                    Text("WebP için FFmpeg gerekli. ImageIO bu Mac'te WebP yazamıyor.")
                        .foregroundStyle(Theme.label)
                    Spacer()
                    KaiButton(title: "FFmpeg'i indir", systemImage: "arrow.down.circle", role: .secondary, helpText: "SHA-256 ile doğrulanır. Kurulunca WebP açılır.") {
                        model.installFFmpeg()
                    }
                    .disabled(model.installing)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: Theme.radiusCard).fill(Theme.statusWarn.opacity(0.12)))
            }
            if model.jobs.contains(where: { $0.category == .document }) {
                Text(ConvertCatalog.documentLimitNote)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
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
                    TableColumn("Tür") { (job: ConvertJob) in
                        Text(job.category.title)
                    }
                    TableColumn("Hedef") { (job: ConvertJob) in
                        if job.category == .image {
                            let choices = ConvertCatalog.imageChoices(
                                sourceExtension: job.input.pathExtension,
                                webpWritable: model.webpAllowed
                            )
                            Picker("Hedef", selection: Binding(
                                get: { job.targetID },
                                set: { model.setTarget(job.id, $0) }
                            )) {
                                ForEach(choices) { choice in
                                    Text(choice.title).tag(choice.id).disabled(!choice.enabled)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .disabled(model.isRunning)
                            .help(choices.first { $0.id == job.targetID }?.disabledReason ?? "Görsel çıktı formatı")
                        } else {
                            let options = model.targets(for: job)
                            if options.isEmpty {
                                Text("—").foregroundStyle(Theme.secondaryLabel)
                            } else {
                                Picker("Hedef", selection: Binding(
                                    get: { job.targetID },
                                    set: { model.setTarget(job.id, $0) }
                                )) {
                                    ForEach(options) { target in
                                        Text(target.title).tag(target.id)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .disabled(model.isRunning)
                            }
                        }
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

    private var outputNote: String {
        if let folder = model.sessionFolder {
            return "Çıktı seçilen klasöre yazılır: \(folder.path). Kaynağın üzerine yazılmaz."
        }
        switch settings.outputFolderPolicy {
        case .besideSource:
            return "Çıktı, her dosyanın yanındaki Donusturulen klasörüne yeni bir adla yazılır."
        case .lastChosen:
            if let path = settings.resolvedOutputFolder()?.path {
                return "Çıktı seçilen klasöre yazılır: \(path). Kaynağın üzerine yazılmaz."
            }
            return "Henüz klasör seçilmedi. Çıktı, kaynağın yanındaki Donusturulen klasörüne yazılır."
        case .askEachTime:
            return "Dönüştürmeden önce hedef klasör sorulur. Kaynağın üzerine yazılmaz."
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
        if model.jobs.isEmpty { return "1. Dosya bırakın. Video, ses, görsel ve belge aynı kuyrukta durur." }
        if model.needsFFmpeg(preference: settings.enginePreference) && !model.ffmpegInstalled {
            return "Bu format FFmpeg ister. İndirme bitmeden Dönüştür açılmaz."
        }
        let waiting = model.jobs.contains { $0.state == .waiting }
        if !waiting { return "Bekleyen dosya yok. Yeni dosya bırakın veya listeyi temizleyin." }
        return nil
    }

    private var imageOptions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Görsel")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryLabel)
            HStack(spacing: 12) {
                KaiSegmentPicker(
                    label: "Boyut",
                    selection: $settings.imageResizeRaw,
                    options: [
                        KaiChoice(value: "original", title: "Özgün"),
                        KaiChoice(value: "longEdge", title: "Uzun kenar"),
                        KaiChoice(value: "percent", title: "Yüzde")
                    ]
                )
                if settings.imageResizeRaw == "longEdge" {
                    KaiStepper(label: "Piksel", value: $settings.imageLongEdge, range: 0...8000)
                }
                if settings.imageResizeRaw == "percent" {
                    KaiStepper(label: "Yüzde", value: $settings.imagePercent, range: 1...400)
                }
            }
            KaiCheckbox(title: "Metadata'yı koru", helpText: "Kapalıysa konum ve kamera bilgisi yazılmaz.", isOn: $settings.keepImageMetadata)
            if model.showsImageQuality {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kalite \(Int((settings.imageQuality * 100).rounded()))")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryLabel)
                    Slider(value: $settings.imageQuality, in: 0.1...1)
                        .tint(Theme.accent(accent, scheme))
                    Text("JPEG ve WebP için. PNG, HEIC ve TIFF sıkıştırma kullanmaz.")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryLabel)
                }
            }
            if !ImageFileConverter.canWriteWebP() {
                Text(ToolLocator.ffmpeg == nil
                     ? "WebP yazma bu macOS ImageIO'da yok. FFmpeg kurulursa WebP onunla yazılır."
                     : "WebP, ImageIO yazamadığı için FFmpeg ile yazılır.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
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
        if job.category == .image {
            let ext = job.input.pathExtension.lowercased()
            let webp = job.targetID == "image-webp" || (job.targetID == "image-same" && ext == "webp")
            if webp, !ImageFileConverter.canWriteWebP() {
                StatusBadge(text: model.webpAllowed ? "FFmpeg" : "FFmpeg gerekli", kind: model.webpAllowed ? .neutral : .warn)
            } else {
                StatusBadge(text: "ImageIO", kind: .neutral)
            }
        } else if let engine = job.engine {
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
