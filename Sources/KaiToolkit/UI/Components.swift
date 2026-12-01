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
                .foregroundStyle(Theme.label)
            Text(tool.subtitle)
                .font(.body)
                .foregroundStyle(Theme.secondaryLabel)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CardChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.radiusCard).fill(Theme.cardFill))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusCard)
                    .strokeBorder(Theme.separator, lineWidth: 1)
            )
    }
}

struct SectionCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title.uppercased(with: Locale(identifier: "tr")))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondaryLabel)
            content
        }
        .modifier(CardChrome())
    }
}

/// Araç sayfalarının ortak iskeleti. Adımlar başlığın sağında durur; alta yeni satır açmaz.
struct ToolPage<Content: View>: View {
    let tool: Tool
    var steps: [StepHint] = []
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.sectionSpacing) {
                HStack(alignment: .top, spacing: 16) {
                    PageHeader(tool: tool)
                    if !steps.isEmpty {
                        StepHints(steps: steps)
                            .padding(.top, 4)
                    }
                }
                content
            }
            .padding(.horizontal, Theme.pageHorizontal)
            .padding(.vertical, Theme.pageVertical)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(Theme.windowBackground)
        .tint(Theme.accent(accent, scheme))
    }
}

struct DropZone: View {
    let title: String
    var detail: String = "ya da tıklayıp seç"
    let allowsDirectories: Bool
    let allowsMultiple: Bool
    var shortcut: KeyEquivalent? = nil
    let onPick: ([URL]) -> Void

    @State private var isTargeted = false
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tint = Theme.accent(accent, scheme)
        RoundedRectangle(cornerRadius: Theme.radiusCard)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            .foregroundStyle(isTargeted ? tint : Theme.separator)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusCard)
                    .fill(isTargeted ? tint.opacity(0.08) : Theme.cardFill.opacity(0.35))
            )
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down")
                        .font(.title2)
                        .foregroundStyle(isTargeted ? tint : Theme.secondaryLabel)
                    Text(title)
                        .foregroundStyle(Theme.label)
                        .multilineTextAlignment(.center)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryLabel)
                        .multilineTextAlignment(.center)
                }
                .padding(12)
            }
            .frame(height: 120)
            .contentShape(Rectangle())
            .onTapGesture { openPanel() }
            .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
                loadURLs(providers)
                return true
            }
            .accessibilityLabel(title)
            .accessibilityHint(detail)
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
    var canRemove = true
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: removable ? "externaldrive.fill" : "externaldrive")
                .foregroundStyle(Theme.secondaryLabel)
            Text(VolumeInfo.displayName(url))
                .foregroundStyle(Theme.label)
                .lineLimit(1)
                .help(url.path)
            Spacer(minLength: 8)
            if insufficient {
                StatusBadge(text: "Yetersiz alan", kind: .fail)
            } else if let freeBytes {
                Text(ByteFormat.string(freeBytes) + " boş")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
            if canRemove {
                KaiIconButton(systemImage: "xmark.circle.fill", label: "Kaldır", helpText: "Bu hedefi listeden çıkarır. Diske yazılmış dosyaya dokunmaz.") {
                    onRemove()
                }
            }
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
                Text(title).font(.headline).foregroundStyle(Theme.label)
                Spacer()
                Text(trailing)
                    .font(.callout)
                    .foregroundStyle(Theme.secondaryLabel)
                    .lineLimit(1)
            }
            KaiProgress(fraction: fraction)
            if let currentFile {
                Text(currentFile)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Theme.label)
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
        .modifier(CardChrome())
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
        case .ok: return Theme.statusOK
        case .warn: return Theme.statusWarn
        case .fail: return Theme.statusFail
        case .neutral: return Theme.secondaryLabel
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
                .foregroundStyle(Theme.secondaryLabel)
            Text(title)
                .foregroundStyle(Theme.label)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .padding(8)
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
