import AppKit
import SwiftUI

/// Kenar çubuğu seçimi sistem vurgu rengini kullanır. Kai kırmızısındayken
/// sistem pill'i kapatılır; satır kendi kırmızı zeminini çizer.
struct SidebarSystemHighlight: NSViewRepresentable {
    var usesKaiRed: Bool

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let kai = usesKaiRed
        DispatchQueue.main.async {
            guard let root = nsView.window?.contentView else { return }
            for outline in outlines(in: root) {
                outline.selectionHighlightStyle = kai ? .none : .sourceList
            }
        }
    }

    private func outlines(in view: NSView) -> [NSOutlineView] {
        var found: [NSOutlineView] = []
        if let outline = view as? NSOutlineView { found.append(outline) }
        for child in view.subviews { found.append(contentsOf: outlines(in: child)) }
        return found
    }
}

/// Açık menü ve tarih alanı sistem mavisini kullanabiliyor. Kai kırmızısında onların simgesi de kırmızı olur.
struct WindowControlTint: NSViewRepresentable {
    var accent: AppAccent
    @Environment(\.colorScheme) private var scheme

    func makeNSView(context: Context) -> NSView { NSView(frame: .zero) }

    func updateNSView(_ nsView: NSView, context: Context) {
        let color: NSColor? = accent == .kaiRed ? NSColor(Theme.accent(.kaiRed, scheme)) : nil
        DispatchQueue.main.async {
            guard let root = nsView.window?.contentView else { return }
            apply(root, color: color)
        }
    }

    private func apply(_ view: NSView, color: NSColor?) {
        if let popup = view as? NSPopUpButton { popup.contentTintColor = color }
        for child in view.subviews { apply(child, color: color) }
    }
}

/// Kenar çubuğundaki Ayarlar.
///
/// Kök neden: düğme `NSApp.sendAction(showSettingsWindow:)` çağırıyordu ve
/// `to: nil` first responder'dan başlıyordu. SwiftUI düğmesi o zincirde Settings
/// sahnesini taşımıyor; eylem sessizce false dönüyor, pencere açılmıyordu.
/// `SettingsLink` macOS 14 Settings sahnesini açar. Aynı satırdaki AppKit
/// düğmesi `openSettings` yedeğini taşır; anlık görüntü onu başlıktan bulup basar.
struct OpenSettingsButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        SettingsLink {
            Label("Ayarlar", systemImage: "gearshape")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("kai-open-settings")
        .accessibilityLabel("Ayarlar")
        .help("Ayarlar (⌘,)")
        .simultaneousGesture(TapGesture().onEnded { openSettings() })
        .background(SettingsPressTarget { openSettings() })
    }
}

/// Anlık görüntünün bulduğu gerçek NSButton. `SettingsLink` başlığını AppKit'e yazmıyor.
private struct SettingsPressTarget: NSViewRepresentable {
    var action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "Ayarlar", target: context.coordinator, action: #selector(Coordinator.press))
        button.identifier = NSUserInterfaceItemIdentifier("kai-open-settings")
        button.setAccessibilityIdentifier("kai-open-settings")
        button.setAccessibilityLabel("Ayarlar")
        button.bezelStyle = .recessed
        button.isBordered = false
        button.alphaValue = 0.02
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        button.identifier = NSUserInterfaceItemIdentifier("kai-open-settings")
        if button.title.isEmpty { button.title = "Ayarlar" }
    }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func press() { action() }
    }
}

struct SettingsMenuButton: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Ayarlar…") {
            openSettings()
        }
        .keyboardShortcut(",", modifiers: .command)
    }
}

struct SidebarToolRow: View {
    let tool: Tool
    let selected: Bool
    let accent: AppAccent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let kai = accent == .kaiRed && selected
        Label(tool.title, systemImage: tool.symbol)
            .foregroundStyle(kai ? Color.white : Color.primary)
            .padding(.vertical, 3)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if kai {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Theme.accent(.kaiRed, scheme))
                }
            }
            .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
    }
}
