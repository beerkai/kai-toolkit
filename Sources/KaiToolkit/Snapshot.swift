import AppKit
import SwiftUI
import KaiCore

/// CI ekran görüntüsü. Yalnızca `KAITOOLKIT_SNAPSHOT_DIR` doluysa çalışır.
@MainActor
final class SnapshotDirector: ObservableObject {
    static let shared = SnapshotDirector()

    let isActive: Bool
    @Published var tool: Tool = .offload
    @Published var settingsTab: SettingsTab?
    let offload = OffloadModel()
    let convert = ConvertModel()
    let delivery = DeliveryModel()
    let paperwork = PaperworkModel()

    private init() {
        let raw = ProcessInfo.processInfo.environment["KAITOOLKIT_SNAPSHOT_DIR"]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        isActive = !raw.isEmpty
        if isActive { prepare() }
    }

    func prepare() {
        offload.project = "Reklam"
        offload.card = "A001"
        offload.cameraHint = "Sony"
        offload.scanSummary = (212, 183_400_000_000)
        offload.source = URL(fileURLWithPath: "/Volumes/A001", isDirectory: true)
        offload.destinations = [
            URL(fileURLWithPath: "/Volumes/Arsiv", isDirectory: true),
            URL(fileURLWithPath: "/Volumes/Yedek", isDirectory: true)
        ]
        let preset = TranscodePreset.builtIn[0]
        convert.presetID = preset.id
        convert.jobs = [
            ConvertJob(input: URL(fileURLWithPath: "/Users/kai/Stills/kapak.png"), state: .waiting, category: .image, targetID: "image-jpeg"),
            ConvertJob(input: URL(fileURLWithPath: "/Users/kai/Footage/C0001.MP4"), state: .waiting, category: .video, targetID: "h264-web"),
            ConvertJob(input: URL(fileURLWithPath: "/Users/kai/Stills/plan.heic"), state: .waiting, category: .image, targetID: "image-png")
        ]
        convert.pendingStopID = nil
        convert.sessionFolder = URL(fileURLWithPath: "/Users/kai/Footage/Donusturulen", isDirectory: true)
        paperwork.mode = .images
        paperwork.items = [
            PaperItem(url: URL(fileURLWithPath: "/Users/kai/Stills/kapak.heic")),
            PaperItem(url: URL(fileURLWithPath: "/Users/kai/Stills/plan.png")),
            PaperItem(url: URL(fileURLWithPath: "/Users/kai/Stills/renk.jpg"))
        ]
        paperwork.sessionFolder = convert.sessionFolder
        let info = MediaInfo(
            fileName: "reklam_web.mp4", container: "mp4", fileSize: 48_000_000, durationSeconds: 32,
            video: [VideoTrackInfo(codec: "avc1", width: 1920, height: 1080, frameRate: 25, bitRate: 8_000_000)],
            audio: [AudioTrackInfo(codec: "aac ", sampleRate: 48000, channels: 2)],
            loudness: LoudnessResult(integratedLUFS: -14.2, samplePeakDBFS: -1.4, measuredSeconds: 32)
        )
        delivery.file = URL(fileURLWithPath: "/Users/kai/Export/reklam_web.mp4")
        delivery.specID = "youtube-1080"
        delivery.info = info
        delivery.verdict = DeliveryChecker.check(info, against: delivery.spec)
    }

    func showFinishedOffload() {
        let file = OffloadFile(relativePath: "DCIM/100MEDIA/C0001.MP4", size: 183_400_000_000)
        let result = OffloadFileResult(file: file, sourceHash: "ab", destinations: ["/Volumes/Arsiv": .verified, "/Volumes/Yedek": .verified])
        offload.report = OffloadReport(
            settings: OffloadSettings(project: "Reklam", cardLabel: "A001"),
            sourceRoot: "/Volumes/A001",
            destinationRoots: ["/Volumes/Arsiv/20261201_Reklam/A001", "/Volumes/Yedek/20261201_Reklam/A001"],
            startedAt: Date().addingTimeInterval(-120), finishedAt: Date(), results: [result]
        )
        offload.progress = nil
        offload.isRunning = false
    }
}

enum Snapshot {
    private static var started = false

    @MainActor
    static func runIfRequested() {
        guard !started, SnapshotDirector.shared.isActive else { return }
        started = true
        let raw = ProcessInfo.processInfo.environment["KAITOOLKIT_SNAPSHOT_DIR"]!
        let dir = URL(fileURLWithPath: raw, isDirectory: true)
        Task { @MainActor in
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                try await capture(to: dir)
                try Data("ok".utf8).write(to: dir.appendingPathComponent("READY"))
                for _ in 0..<30 {
                    if FileManager.default.fileExists(atPath: dir.appendingPathComponent("DONE").path) { break }
                    try await Task.sleep(nanoseconds: 500_000_000)
                }
            } catch {
                try? Data("\(error)".utf8).write(to: dir.appendingPathComponent("ERROR.txt"))
                fputs("snapshot: \(error)\n", stderr)
            }
            NSApp.terminate(nil)
        }
    }

    @MainActor
    private static func capture(to dir: URL) async throws {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        let window = try await waitForWindow()
        window.setContentSize(NSSize(width: 1100, height: 740))
        window.center()
        window.makeKeyAndOrderFront(nil)

        let director = SnapshotDirector.shared
        try await shoot("offload", tool: .offload, window: window, dir: dir) {}
        try await shoot("offload-bitti", tool: .offload, window: window, dir: dir) {
            director.showFinishedOffload()
        }
        try await shoot("donustur", tool: .convert, window: window, dir: dir) {}
        try await shoot("teslim", tool: .delivery, window: window, dir: dir) {}
        try await shoot("proje", tool: .project, window: window, dir: dir) {}
        try await shoot("adlandir", tool: .rename, window: window, dir: dir) {}
        try await shoot("altyazi", tool: .subtitle, window: window, dir: dir) {}
        try await shoot("belgelendirme", tool: .paperwork, window: window, dir: dir) {}
        for tab in SettingsTab.allCases {
            try await shootSettings(tab.rawValue, tab: tab, window: window, dir: dir)
        }
        try await openSettingsByClick(main: window, dir: dir)
    }

    /// Kenar çubuğundaki Ayarlar düğmesine basar ve açılan pencereyi kaydeder.
    @MainActor
    private static func openSettingsByClick(main: NSWindow, dir: URL) async throws {
        main.makeKeyAndOrderFront(nil)
        pump()
        guard let button = findButton(in: main.contentView, identifier: "kai-open-settings", title: "Ayarlar") else {
            let titles = buttonTitles(in: main.contentView).joined(separator: ", ")
            fputs("snapshot: Ayarlar düğmesi bulunamadı. düğmeler: \(titles)\n", stderr)
            throw CocoaError(.fileReadNoSuchFile)
        }
        button.performClick(nil)
        for _ in 0..<40 {
            pump()
            let opened = NSApp.windows.first { window in
                window !== main && window.contentView != nil && (window.isVisible || window.isKeyWindow)
            }
            if let opened {
                opened.setContentSize(NSSize(width: 720, height: 640))
                try await Task.sleep(nanoseconds: 400_000_000)
                pump()
                try write(opened, to: dir.appendingPathComponent("ayarlar-pencere.png"))
                try Data("ok".utf8).write(to: dir.appendingPathComponent("SETTINGS_OPENED"))
                return
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        let titles = NSApp.windows.map { $0.title }.joined(separator: " | ")
        fputs("snapshot: Ayarlar penceresi açılmadı. pencereler: \(titles)\n", stderr)
        throw CocoaError(.fileReadNoSuchFile)
    }

    private static func buttonTitles(in view: NSView?) -> [String] {
        guard let view else { return [] }
        var names: [String] = []
        if let button = view as? NSButton {
            let label = button.title.isEmpty ? button.attributedTitle.string : button.title
            names.append(label.isEmpty ? (button.accessibilityLabel() ?? "?") : label)
        }
        for child in view.subviews { names.append(contentsOf: buttonTitles(in: child)) }
        return names
    }

    private static func findButton(in view: NSView?, identifier: String, title: String) -> NSButton? {
        guard let view else { return nil }
        if let button = view as? NSButton {
            let label = button.title.isEmpty ? button.attributedTitle.string : button.title
            let access = button.accessibilityIdentifier() ?? ""
            let spoken = button.accessibilityLabel() ?? ""
            if access == identifier || spoken == title || label == title || label.hasPrefix("Ayarlar") {
                return button
            }
        }
        for child in view.subviews {
            if let found = findButton(in: child, identifier: identifier, title: title) { return found }
        }
        return nil
    }

    @MainActor
    private static func shootSettings(_ name: String, tab: SettingsTab, window: NSWindow, dir: URL) async throws {
        let director = SnapshotDirector.shared
        director.settingsTab = tab
        for dark in [false, true] {
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            NSApp.appearance = appearance
            window.appearance = appearance
            try await Task.sleep(nanoseconds: 700_000_000)
            pump()
            let suffix = dark ? "-dark" : ""
            try write(window, to: dir.appendingPathComponent("ayarlar-\(name)\(suffix).png"))
        }
        director.settingsTab = nil
    }

    @MainActor
    private static func shoot(_ name: String, tool: Tool, window: NSWindow, dir: URL, prepare: () -> Void) async throws {
        prepare()
        SnapshotDirector.shared.settingsTab = nil
        SnapshotDirector.shared.tool = tool
        let showQueue = name == "donustur"
        if showQueue {
            window.setContentSize(NSSize(width: 1100, height: 980))
        }
        for dark in [false, true] {
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            NSApp.appearance = appearance
            window.appearance = appearance
            try await Task.sleep(nanoseconds: 900_000_000)
            pump()
            if showQueue { revealQueue(in: window) }
            pump()
            let suffix = dark ? "-dark" : ""
            try write(window, to: dir.appendingPathComponent("\(name)\(suffix).png"))
        }
        if showQueue {
            window.setContentSize(NSSize(width: 1100, height: 740))
        }
    }

    /// Dönüştür sayfası kuyruğu alta iter. Görsel satır kadrajda kalsın.
    private static func revealQueue(in window: NSWindow) {
        guard let root = window.contentView, let scroll = tallestScroll(in: root), let doc = scroll.documentView else { return }
        let clip = scroll.contentView
        let overflow = doc.bounds.height - clip.bounds.height
        guard overflow > 8 else { return }
        let y: CGFloat = doc.isFlipped ? overflow : 0
        clip.scroll(to: NSPoint(x: 0, y: y))
        scroll.reflectScrolledClipView(clip)
    }

    private static func tallestScroll(in view: NSView) -> NSScrollView? {
        var best: NSScrollView?
        var bestHeight: CGFloat = 0
        func walk(_ current: NSView) {
            if let scroll = current as? NSScrollView, let doc = scroll.documentView, doc.bounds.height > bestHeight {
                bestHeight = doc.bounds.height
                best = scroll
            }
            for child in current.subviews { walk(child) }
        }
        walk(view)
        return best
    }

    @MainActor
    private static func waitForWindow() async throws -> NSWindow {
        for _ in 0..<40 {
            if let window = NSApp.windows.first(where: { $0.contentView != nil && $0.title == "Kai Toolkit" })
                ?? NSApp.windows.first(where: { $0.contentView != nil }) {
                return window
            }
            try await Task.sleep(nanoseconds: 100_000_000)
            pump()
        }
        throw CocoaError(.fileNoSuchFile)
    }

    private static func pump() {
        for _ in 0..<6 {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
    }

    @MainActor
    private static func write(_ window: NSWindow, to url: URL) throws {
        window.layoutIfNeeded()
        let view = window.contentView?.superview ?? window.contentView!
        view.layoutSubtreeIfNeeded()
        let bounds = view.bounds
        guard bounds.width > 10, bounds.height > 10 else { throw CocoaError(.coderInvalidValue) }
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int((bounds.width * scale).rounded()),
            pixelsHigh: Int((bounds.height * scale).rounded()),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { throw CocoaError(.coderInvalidValue) }
        rep.size = bounds.size
        view.cacheDisplay(in: bounds, to: rep)
        guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.coderInvalidValue) }
        try data.write(to: url, options: .atomic)
    }
}
