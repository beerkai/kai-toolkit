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
                message = error.localizedDescription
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
                        jobs[index].state = .failed(error.localizedDescription)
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
                        jobs[index].state = .failed(error.localizedDescription)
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

    @MainActor
    init(model: ConvertModel? = nil) {
        _model = StateObject(wrappedValue: model ?? ConvertModel())
    }

    var body: some View {
        ToolPage(tool: .convert) {
            DropZone(title: "Video ya da ses dosyalarını bırak", allowsDirectories: false, allowsMultiple: true, shortcut: "o") {
                model.add($0)
            }
            .disabled(model.isRunning)

            HStack(alignment: .firstTextBaseline) {
                Text(model.preset.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Picker("Hedef format", selection: $model.presetID) {
                    ForEach(TranscodePreset.builtIn) { preset in
                        Text(preset.name).tag(preset.id)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 280)
                .disabled(model.isRunning)
            }

            if model.needsFFmpeg(preference: settings.enginePreference) && !model.ffmpegInstalled {
                ffmpegBanner
            }

            if model.jobs.isEmpty {
                EmptyState(symbol: "film.stack", title: "Kuyruk boş", detail: "Dönüştürülecek video ya da ses dosyalarını bırak.")
            } else {
                Table(model.jobs) {
                    TableColumn("Dosya") { (job: ConvertJob) in
                        Text(job.input.lastPathComponent).lineLimit(1)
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
                .frame(minHeight: 220)
            }

            HStack {
                Spacer()
                if model.isRunning {
                    Button("İptal") { model.cancel() }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button("Bitenleri temizle") { model.clearFinished() }
                        .disabled(model.jobs.isEmpty)
                }
                Button("Dönüştür") { model.start(preference: settings.enginePreference) }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.jobs.isEmpty || model.isRunning)
            }
            if let message = model.message { StatusBadge(text: message, kind: .fail) }
        }
    }

    private var ffmpegBanner: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "shippingbox")
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text("Bu format için FFmpeg gerekiyor. Bir kez indirilir, SHA-256 ile doğrulanır.")
                if let fraction = model.installFraction {
                    ProgressView(value: fraction)
                        .frame(maxWidth: 280)
                }
            }
            Spacer()
            Button(model.installing ? "İndiriliyor…" : "FFmpeg'i indir") { model.installFFmpeg() }
                .disabled(model.installing)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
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
            if let fraction {
                ProgressView(value: fraction).frame(width: 120)
            } else {
                ProgressView().controlSize(.small)
            }
        case .done(let url):
            Button("Göster") { revealInFinder(url) }
        case .failed(let message):
            StatusBadge(text: "Hata", kind: .fail).help(message)
        }
    }
}
