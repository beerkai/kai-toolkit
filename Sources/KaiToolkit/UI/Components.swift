import SwiftUI
import AppKit
import KaiCore
import OffloadKit
import UniformTypeIdentifiers

struct PageHeader: View {
    let tool: Tool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tool.title)
                .font(.title2.weight(.bold))
            Text(tool.subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased(with: Locale(identifier: "tr")))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }
}

/// Araç sayfalarının ortak iskeleti.
struct ToolPage<Content: View>: View {
    let tool: Tool
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PageHeader(tool: tool)
            content
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct DropZone: View {
    let title: String
    let allowsDirectories: Bool
    let allowsMultiple: Bool
    var shortcut: KeyEquivalent? = nil
    let onPick: ([URL]) -> Void
    @State private var isTargeted = false

    var body: some View {
        RoundedRectangle(cornerRadius: 10)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .foregroundStyle(isTargeted ? Color.accentColor : Color(nsColor: .separatorColor))
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isTargeted ? Color.accentColor.opacity(0.08) : Color(nsColor: .controlBackgroundColor).opacity(0.35))
            )
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.title2)
                        .foregroundStyle(isTargeted ? Color.accentColor : Color.secondary)
                    Text(title)
                    Text("ya da tıklayıp seç")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minHeight: 110)
            .contentShape(Rectangle())
            .onTapGesture { openPanel() }
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                loadURLs(providers)
                return true
            }
            .accessibilityLabel(title)
            .accessibilityHint("Dosya seçmek için tıklayın veya bırakın")
            .accessibilityAddTraits(.isButton)
            .background {
                if let shortcut {
                    Button("Seç", action: openPanel)
                        .keyboardShortcut(shortcut, modifiers: .command)
                        .opacity(0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    private func openPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = allowsDirectories
        panel.canChooseFiles = !allowsDirectories
        panel.allowsMultipleSelection = allowsMultiple
        panel.prompt = "Seç"
        if panel.runModal() == .OK { onPick(panel.urls) }
    }

    private func loadURLs(_ providers: [NSItemProvider]) {
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for provider in providers {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let found = item as? URL {
                    url = found
                } else {
                    url = nil
                }
                if let url {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
            }
        }
        group.notify(queue: .main) {
            let filtered = allowsMultiple ? urls : Array(urls.prefix(1))
            if !filtered.isEmpty { onPick(filtered) }
        }
    }
}

struct VolumeRow: View {
    let url: URL
    var freeBytes: Int64?
    var insufficient = false
    var removable = true
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: removable ? "externaldrive.fill" : "externaldrive")
                .foregroundStyle(.secondary)
            Text(VolumeInfo.displayName(url))
                .lineLimit(1)
                .help(url.path)
            Spacer(minLength: 8)
            if insufficient {
                StatusBadge(text: "Yetersiz alan", kind: .fail)
            } else if let freeBytes {
                Text(ByteFormat.string(freeBytes) + " boş")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kaldır")
        }
    }
}

struct ProgressPanel: View {
    let title: String
    var fraction: Double?
    var trailing: String
    var currentFile: String?
    var badges: [(text: String, kind: StatusBadge.Kind)] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(trailing)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let fraction {
                GeometryReader { geo in
                    let width = geo.size.width * min(1, max(0, fraction))
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color(nsColor: .separatorColor).opacity(0.45))
                        Capsule().fill(Color.accentColor).frame(width: width)
                    }
                }
                .frame(height: 8)
                .accessibilityValue("\(Int((fraction * 100).rounded())) yüzde")
            } else {
                ProgressView()
                    .controlSize(.small)
            }
            if let currentFile {
                Text(currentFile)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if !badges.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                        StatusBadge(text: badge.text, kind: badge.kind)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1))
    }
}

struct StatusBadge: View {
    enum Kind { case ok, warn, fail, neutral }

    let text: String
    let kind: Kind

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.15)))
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch kind {
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.octagon.fill"
        case .neutral: return "circle.fill"
        }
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

struct EmptyState: View {
    let symbol: String
    let title: String
    var detail: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(title)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .accessibilityElement(children: .combine)
    }
}

func revealInFinder(_ url: URL) {
    NSWorkspace.shared.activateFileViewerSelecting([url])
}

enum VolumeInfo {
    /// Birim adı. Aynı diskte iki klasörü ayırmak için son bileşen eklenir; tam yol yalnızca ipucundadır.
    static func displayName(_ url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.volumeNameKey])
        if let volume = values?.volumeName, !volume.isEmpty {
            let folder = url.lastPathComponent
            if folder.isEmpty || folder == volume || url.path == "/" { return volume }
            return "\(volume) · \(folder)"
        }
        return url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
    }

    static func freeBytes(at url: URL) -> Int64? {
        OffloadEngine.freeSpace(at: url)
    }

    static func isRemovable(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsInternalKey])
        if values?.volumeIsRemovable == true || values?.volumeIsEjectable == true { return true }
        if values?.volumeIsInternal == false { return true }
        return false
    }
}
