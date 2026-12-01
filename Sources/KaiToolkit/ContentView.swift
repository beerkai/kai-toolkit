import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ToolsKit

struct ContentView: View {
    @State private var selection: Tool? = .offload
    @State private var ffmpegReady = false

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    Section("ARAÇLAR") {
                        ForEach(Tool.allCases) { tool in
                            Label(tool.title, systemImage: tool.symbol)
                                .tag(tool)
                        }
                    }
                }
                .listStyle(.sidebar)
                sidebarFooter
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            switch selection ?? .offload {
            case .offload: OffloadView()
            case .convert: ConvertView()
            case .delivery: DeliveryView()
            case .project: ProjectView()
            case .rename: RenameView()
            case .subtitle: SubtitleView()
            }
        }
        .background { toolShortcuts }
        .onAppear { refreshTools() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshTools()
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("v\(AppInfo.version)")
            Label(ffmpegReady ? "FFmpeg hazır" : "FFmpeg yok",
                  systemImage: ffmpegReady ? "checkmark.circle" : "circle.dashed")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var toolShortcuts: some View {
        ForEach(Array(Tool.allCases.enumerated()), id: \.element.id) { index, tool in
            Button(tool.title) { selection = tool }
                .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private func refreshTools() {
        ffmpegReady = ToolLocator.ffmpeg != nil
    }
}

/// Araç sayfalarının ortak iskeleti: başlık + içerik.
struct ToolPage<Content: View>: View {
    let tool: Tool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(tool.title).font(.title2.weight(.semibold))
                Text(tool.subtitle).foregroundStyle(.secondary)
            }
            content
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle(tool.title)
    }
}

/// Dosya/klasör bırakma alanı. Tıklayınca seçim paneli açar.
struct DropZone: View {
    let title: String
    let allowsDirectories: Bool
    let allowsMultiple: Bool
    let onPick: ([URL]) -> Void
    @State private var isTargeted = false

    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary.opacity(0.5))
            .background(RoundedRectangle(cornerRadius: 12).fill(isTargeted ? Color.accentColor.opacity(0.08) : .clear))
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down").font(.title2)
                    Text(title)
                    Text("ya da tıklayıp seç").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 110)
            .contentShape(Rectangle())
            .onTapGesture { openPanel() }
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                loadURLs(providers)
                return true
            }
    }

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = allowsDirectories
        panel.canChooseFiles = !allowsDirectories
        panel.allowsMultipleSelection = allowsMultiple
        if panel.runModal() == .OK { onPick(panel.urls) }
    }

    private func loadURLs(_ providers: [NSItemProvider]) {
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for p in providers {
            group.enter()
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                if let url { lock.lock(); urls.append(url); lock.unlock() }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            let filtered = allowsMultiple ? urls : Array(urls.prefix(1))
            if !filtered.isEmpty { onPick(filtered) }
        }
    }
}

struct StatusBadge: View {
    enum Kind { case ok, warn, fail, neutral }
    let text: String
    let kind: Kind

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.15)))
            .foregroundStyle(color)
    }

    private var color: Color {
        switch kind {
        case .ok: return .green
        case .warn: return .orange
        case .fail: return .red
        case .neutral: return .secondary
        }
    }
}

func revealInFinder(_ url: URL) {
    NSWorkspace.shared.activateFileViewerSelecting([url])
}
