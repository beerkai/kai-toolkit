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
    private var task: Task<Void, Never>?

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

    func start(preference: EnginePreference) {
        isRunning = true
        WorkSession.shared.begin("Dönüştürme sürüyor, iptal edilsin mi?") { [weak self] in self?.cancel() }
        let preset = self.preset
        task = Task {
            for index in jobs.indices {
                if Task.isCancelled { break }
                guard jobs[index].state == .waiting else { continue }
                let input = jobs[index].input
                let directory = input.deletingLastPathComponent()
                let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
                let output = directory.appendingPathComponent(
                    OutputNaming.outputName(inputFileName: input.lastPathComponent, preset: preset, existing: existing)
                )
                switch decision(for: jobs[index], preference: preference) {
                case .use(.apple):
                    jobs[index].engine = .apple
                    jobs[index].state = .running(0)
                    do {
                        try await AppleTranscoder.export(input: input, output: output, preset: preset) { [weak self] fraction in
                            Task { @MainActor in self?.jobs[index].state = .running(fraction) }
                        }
                        jobs[index].state = .done(output)
                    } catch {
                        jobs[index].state = .failed(UserCopy.failed("Dönüştürme", error))
                    }
                case .use(.ffmpeg):
                    jobs[index].engine = .ffmpeg
                    jobs[index].state = .running(nil)
                    do {
                        let duration = (try? await MediaProbe.probe(input).durationSeconds) ?? 0
                        try await FFmpegRunner.run(input: input, output: output, preset: preset,
                                                   durationSeconds: duration) { [weak self] fraction in
                            Task { @MainActor in self?.jobs[index].state = .running(fraction) }
                        }
                        jobs[index].state = .done(output)
                    } catch {
                        jobs[index].state = .failed(UserCopy.failed("Dönüştürme", error))
                    }
                case .needsFFmpeg:
                    jobs[index].state = .failed("Bu dönüşüm için FFmpeg gerekli.")
                case .unsupported(let reason):
                    jobs[index].state = .failed(reason)
                }
            }
            isRunning = false
            WorkSession.shared.end()
            RecentJobs.shared.record(tool: "Dönüştür", summary: "\(doneCount) dosya hazır", succeeded: doneCount > 0)
            Notifier.post(title: "Dönüştürme bitti", body: "\(doneCount) dosya hazır")
        }
    }

    func cancel() { task?.cancel() }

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
                        Text(job.input.lastPathComponent).lineLimit(1).help(job.input.path)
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
                .frame(minHeight: 180)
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
                        model.start(preference: settings.enginePreference)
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
