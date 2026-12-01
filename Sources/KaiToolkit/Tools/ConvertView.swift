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
    @Published var message: String?
    private var task: Task<Void, Never>?

    var preset: TranscodePreset { TranscodePreset.builtIn.first { $0.id == presetID } ?? TranscodePreset.builtIn[0] }

    func add(_ urls: [URL]) {
        for u in urls where !jobs.contains(where: { $0.input == u }) { jobs.append(ConvertJob(input: u)) }
    }

    func decision(for job: ConvertJob, preference: EnginePreference) -> EngineSelector.Decision {
        EngineSelector.decide(inputExtension: job.input.pathExtension, preset: preset,
                              preference: preference, ffmpegAvailable: ffmpegInstalled)
    }

    var needsFFmpeg: Bool {
        jobs.contains { if case .needsFFmpeg = decision(for: $0, preference: .automatic) { return true } else { return false } }
    }

    func installFFmpeg() {
        installing = true
        message = nil
        Task {
            do {
                for spec in ToolManifest.mediaTools { _ = try await ToolInstaller.install(spec) }
                ffmpegInstalled = ToolLocator.ffmpeg != nil
            } catch {
                message = error.localizedDescription
            }
            installing = false
        }
    }

    func start(preference: EnginePreference) {
        isRunning = true
        let preset = self.preset
        task = Task {
            for i in jobs.indices {
                if Task.isCancelled { break }
                guard jobs[i].state == .waiting else { continue }
                let input = jobs[i].input
                let dir = input.deletingLastPathComponent()
                let existing = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
                let output = dir.appendingPathComponent(OutputNaming.outputName(inputFileName: input.lastPathComponent,
                                                                                 preset: preset, existing: existing))
                switch decision(for: jobs[i], preference: preference) {
                case .use(.apple):
                    jobs[i].engine = .apple
                    jobs[i].state = .running(0)
                    do {
                        try await AppleTranscoder.export(input: input, output: output, preset: preset) { [weak self] p in
                            Task { @MainActor in self?.jobs[i].state = .running(p) }
                        }
                        jobs[i].state = .done(output)
                    } catch {
                        jobs[i].state = .failed(error.localizedDescription)
                    }
                case .use(.ffmpeg):
                    jobs[i].engine = .ffmpeg
                    jobs[i].state = .running(nil)
                    do {
                        let duration = (try? await MediaProbe.probe(input).durationSeconds) ?? 0
                        try await FFmpegRunner.run(input: input, output: output, preset: preset,
                                                   durationSeconds: duration) { [weak self] p in
                            Task { @MainActor in self?.jobs[i].state = .running(p) }
                        }
                        jobs[i].state = .done(output)
                    } catch {
                        jobs[i].state = .failed(error.localizedDescription)
                    }
                case .needsFFmpeg:
                    jobs[i].state = .failed("Bu dönüşüm için FFmpeg gerekli.")
                case .unsupported(let why):
                    jobs[i].state = .failed(why)
                }
            }
            isRunning = false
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
        jobs.removeAll { if case .waiting = $0.state { return false }; if case .running = $0.state { return false }; return true }
    }
}

struct ConvertView: View {
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var model = ConvertModel()

    var body: some View {
        ToolPage(tool: .convert) {
            DropZone(title: "Video ya da ses dosyalarını bırak", allowsDirectories: false, allowsMultiple: true) {
                model.add($0)
            }

            Picker("Hedef format", selection: $model.presetID) {
                ForEach(TranscodePreset.builtIn) { p in
                    Text(p.name).tag(p.id)
                }
            }
            .frame(maxWidth: 420)
            Text(model.preset.detail).font(.caption).foregroundStyle(.secondary)

            if model.needsFFmpeg && !model.ffmpegInstalled {
                HStack {
                    Image(systemName: "shippingbox")
                    Text("Bu format için FFmpeg gerekiyor (~80 MB, bir kez indirilir, doğrulanır).")
                    Button(model.installing ? "İndiriliyor…" : "FFmpeg'i indir") { model.installFFmpeg() }
                        .disabled(model.installing)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.1)))
            }

            List {
                ForEach(model.jobs) { job in
                    HStack {
                        Text(job.input.lastPathComponent).lineLimit(1)
                        Spacer()
                        if let e = job.engine {
                            StatusBadge(text: e == .apple ? "Apple" : "FFmpeg", kind: .neutral)
                        }
                        stateView(job.state)
                    }
                }
            }
            .frame(minHeight: 180)

            HStack {
                if model.isRunning {
                    Button("İptal", role: .cancel) { model.cancel() }
                } else {
                    Button("Dönüştür") { model.start(preference: settings.enginePreference) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(model.jobs.isEmpty)
                    Button("Bitenleri temizle") { model.clearFinished() }
                }
            }
            if let m = model.message { StatusBadge(text: m, kind: .fail) }
        }
    }

    @ViewBuilder
    private func stateView(_ state: ConvertJob.State) -> some View {
        switch state {
        case .waiting:
            Text("Bekliyor").foregroundStyle(.secondary)
        case .running(let p):
            if let p { ProgressView(value: p).frame(width: 120) } else { ProgressView().controlSize(.small) }
        case .done(let url):
            Button("Göster") { revealInFinder(url) }
        case .failed(let m):
            StatusBadge(text: "Hata", kind: .fail).help(m)
        }
    }
}
