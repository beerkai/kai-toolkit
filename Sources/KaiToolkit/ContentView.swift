import SwiftUI
import AppKit
import ToolsKit

struct ContentView: View {
    @State private var selection: Tool? = .offload
    @State private var ffmpegReady = false
    @ObservedObject private var recent = RecentJobs.shared
    @ObservedObject private var snapshot = SnapshotDirector.shared
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var colorScheme

    private var toolSelection: Binding<Tool?> {
        if snapshot.isActive {
            return Binding(get: { snapshot.tool }, set: { snapshot.tool = $0 ?? .offload })
        }
        return $selection
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(selection: toolSelection) {
                    Section("ARAÇLAR") {
                        ForEach(Tool.allCases) { tool in
                            SidebarToolRow(
                                tool: tool,
                                selected: toolSelection.wrappedValue == tool,
                                accent: accent
                            )
                            .tag(tool)
                        }
                    }
                }
                .listStyle(.sidebar)
                .tint(Theme.accent(accent, colorScheme))
                .background(SidebarSystemHighlight(usesKaiRed: accent == .kaiRed))
                Button {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                } label: {
                    Label("Ayarlar", systemImage: "gearshape")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .help("Ayarlar (⌘,)")
                sidebarFooter
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
        } detail: {
            if snapshot.isActive, let tab = snapshot.settingsTab {
                SettingsPane(tab: Binding(get: { tab }, set: { snapshot.settingsTab = $0 }))
            } else {
                switch toolSelection.wrappedValue ?? .offload {
                case .offload:
                    OffloadView(model: snapshot.isActive ? snapshot.offload : OffloadModel())
                case .convert:
                    ConvertView(model: snapshot.isActive ? snapshot.convert : ConvertModel())
                case .delivery:
                    DeliveryView(model: snapshot.isActive ? snapshot.delivery : DeliveryModel())
                case .project: ProjectView()
                case .rename: RenameView()
                case .subtitle: SubtitleView()
                case .paperwork:
                    PaperworkView(model: snapshot.isActive ? snapshot.paperwork : nil)
                }
            }
        }
        .background { toolShortcuts }
        .background(WindowControlTint(accent: accent))
        .onAppear {
            refreshTools()
            Snapshot.runIfRequested()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshTools()
        }
    }

    private var sidebarFooter: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !recent.items.isEmpty {
                Text("SON İŞLER")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(recent.items.prefix(3)) { job in
                    Label(job.summary, systemImage: job.succeeded ? "checkmark.circle" : "exclamationmark.circle")
                        .font(.caption2)
                        .lineLimit(1)
                        .help("\(job.tool) · \(job.summary)")
                }
            }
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
