import SwiftUI

enum KaiButtonRole {
    case primary
    case secondary
    case destructive
}

struct KaiChoice<Value: Hashable>: Identifiable {
    var id: Value { value }
    let value: Value
    let title: String
}

struct StepHint: Identifiable {
    enum Phase { case done, current, waiting }
    let id: Int
    let title: String
    let phase: Phase
}

/// Birincil, ikincil ve tehlikeli eylem. Yükseklik, ikon ve durumlar Theme'den gelir.
struct KaiButton: View {
    let title: String
    var systemImage: String?
    var role: KaiButtonRole = .secondary
    var helpText: String?
    var shortcut: KeyboardShortcut?
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.iconGap) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .lineLimit(1)
            }
            .font(.body.weight(role == .primary ? .semibold : .regular))
            .padding(.horizontal, 14)
            .frame(minHeight: Theme.controlHeight)
        }
        .buttonStyle(KaiButtonChrome(role: role, hovering: hovering && isEnabled))
        .modifier(ShortcutModifier(shortcut: shortcut))
        .onHover { hovering = $0 }
        .help(helpText ?? "")
        .accessibilityLabel(title)
        .accessibilityHint(helpText ?? "")
    }
}

struct KaiIconButton: View {
    let systemImage: String
    let label: String
    var helpText: String?
    let action: () -> Void

    @State private var hovering = false
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.body)
                .foregroundStyle(hovering ? Theme.accent(accent, scheme) : Theme.secondaryLabel)
                .frame(width: Theme.controlHeight, height: Theme.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(helpText ?? label)
        .accessibilityLabel(label)
    }
}

struct KaiField: View {
    let label: String
    var helpText: String?
    var prompt: String = ""
    @Binding var text: String
    var monospaced = false

    @FocusState private var focused: Bool
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(monospaced ? .system(.body, design: .monospaced) : .body)
                .focused($focused)
                .padding(.horizontal, 10)
                .frame(minHeight: Theme.controlHeight)
                .background(RoundedRectangle(cornerRadius: Theme.radiusControl).fill(Theme.fieldFill))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.radiusControl)
                        .strokeBorder(focused ? Theme.accent(accent, scheme) : Theme.separator, lineWidth: focused ? 1.5 : 1)
                )
            if let helpText, !helpText.isEmpty {
                Text(helpText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

struct KaiDateField: View {
    let label: String
    var helpText: String?
    @Binding var date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            DatePicker("", selection: $date, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.field)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.radiusControl).fill(Theme.fieldFill))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.radiusControl)
                        .strokeBorder(Theme.separator, lineWidth: 1)
                )
            if let helpText {
                Text(helpText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct KaiStepper: View {
    let label: String
    var helpText: String?
    @Binding var value: Int
    var range: ClosedRange<Int>

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            HStack(spacing: 0) {
                KaiIconButton(systemImage: "minus", label: "Azalt") {
                    value = max(range.lowerBound, value - 1)
                }
                Text("\(value)")
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity)
                KaiIconButton(systemImage: "plus", label: "Artır") {
                    value = min(range.upperBound, value + 1)
                }
            }
            .frame(minHeight: Theme.controlHeight)
            .background(RoundedRectangle(cornerRadius: Theme.radiusControl).fill(Theme.fieldFill))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusControl)
                    .strokeBorder(Theme.separator, lineWidth: 1)
            )
            if let helpText {
                Text(helpText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
            }
        }
    }
}

struct KaiMenuPicker<Selection: Hashable>: View {
    let label: String
    var helpText: String?
    @Binding var selection: Selection
    let options: [KaiChoice<Selection>]

    @State private var open = false
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    private var currentTitle: String {
        options.first { $0.value == selection }?.title ?? "Seç"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            Button {
                open.toggle()
            } label: {
                HStack(spacing: Theme.iconGap) {
                    Text(currentTitle)
                        .lineLimit(1)
                        .foregroundStyle(Theme.label)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondaryLabel)
                }
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: Theme.controlHeight, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.radiusControl).fill(Theme.fieldFill))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.radiusControl)
                        .strokeBorder(open ? Theme.accent(accent, scheme) : Theme.separator, lineWidth: open ? 1.5 : 1)
                )
            }
            .buttonStyle(.plain)
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(options) { option in
                        Button {
                            selection = option.value
                            open = false
                        } label: {
                            HStack {
                                Text(option.title)
                                    .foregroundStyle(Theme.label)
                                Spacer(minLength: 12)
                                if option.value == selection {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Theme.accent(accent, scheme))
                                }
                            }
                            .padding(.horizontal, 10)
                            .frame(minHeight: Theme.controlHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
                .frame(minWidth: 220)
            }
            .accessibilityLabel(label)
            .accessibilityValue(currentTitle)
            if let helpText {
                Text(helpText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct KaiSegmentPicker<Selection: Hashable>: View {
    let label: String
    var helpText: String?
    @Binding var selection: Selection
    let options: [KaiChoice<Selection>]

    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.secondaryLabel)
            HStack(spacing: 4) {
                ForEach(options) { option in
                    let selected = option.value == selection
                    Button {
                        selection = option.value
                    } label: {
                        Text(option.title)
                            .font(.body.weight(selected ? .semibold : .regular))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: Theme.controlHeight)
                            .foregroundStyle(selected ? Theme.accent(accent, scheme) : Theme.secondaryLabel)
                            .background(
                                RoundedRectangle(cornerRadius: Theme.radiusControl - 2)
                                    .fill(selected ? Theme.accent(accent, scheme).opacity(0.16) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : AccessibilityTraits())
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: Theme.radiusControl).fill(Theme.fieldFill))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusControl)
                    .strokeBorder(Theme.separator, lineWidth: 1)
            )
            if let helpText {
                Text(helpText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

struct KaiCheckbox: View {
    let title: String
    var helpText: String?
    @Binding var isOn: Bool

    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isOn ? Theme.accent(accent, scheme) : Theme.fieldFill)
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(isOn ? Theme.accent(accent, scheme) : Theme.separator, lineWidth: 1)
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.onAccent(accent, scheme))
                    }
                }
                .frame(width: 16, height: 16)
                .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body)
                        .foregroundStyle(Theme.label)
                        .multilineTextAlignment(.leading)
                    if let helpText {
                        Text(helpText)
                            .font(.caption)
                            .foregroundStyle(Theme.secondaryLabel)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "açık" : "kapalı")
        .help(helpText ?? title)
    }
}

struct KaiProgress: View {
    var fraction: Double?

    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    @State private var slide = false

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.separator.opacity(0.45))
                Capsule()
                    .fill(Theme.accent(accent, scheme))
                    .frame(width: barWidth(in: width))
                    .offset(x: fraction == nil && slide ? width * 0.62 : 0)
            }
        }
        .frame(height: Theme.progressHeight)
        .onAppear {
            guard fraction == nil else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                slide = true
            }
        }
        .accessibilityValue(fraction.map { "\(Int(($0 * 100).rounded())) yüzde" } ?? "sürüyor")
    }

    private func barWidth(in width: CGFloat) -> CGFloat {
        if let fraction {
            return width * min(1, max(0, fraction))
        }
        return max(48, width * 0.28)
    }
}

struct StepHints: View {
    let steps: [StepHint]
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 14) {
            ForEach(steps) { step in
                HStack(spacing: 6) {
                    ZStack {
                        Circle().fill(fill(step.phase))
                        Text(step.phase == .done ? "✓" : "\(step.id)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(foreground(step.phase))
                    }
                    .frame(width: 20, height: 20)
                    Text(step.title)
                        .font(.caption.weight(step.phase == .current ? .semibold : .regular))
                        .foregroundStyle(step.phase == .waiting ? Theme.secondaryLabel : Theme.label)
                        .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Adım \(step.id) \(step.title)")
            }
        }
        .fixedSize(horizontal: true, vertical: true)
    }

    private func fill(_ phase: StepHint.Phase) -> Color {
        switch phase {
        case .done: return Theme.statusOK.opacity(0.18)
        case .current: return Theme.accent(accent, scheme)
        case .waiting: return Theme.separator.opacity(0.35)
        }
    }

    private func foreground(_ phase: StepHint.Phase) -> Color {
        switch phase {
        case .done: return Theme.statusOK
        case .current: return Theme.onAccent(accent, scheme)
        case .waiting: return Theme.secondaryLabel
        }
    }
}

struct DisabledHint: View {
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "info.circle")
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.caption)
        .foregroundStyle(Theme.secondaryLabel)
        .accessibilityLabel(text)
    }
}

struct NoticeBanner: View {
    let text: String
    var kind: StatusBadge.Kind = .fail

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .font(.callout)
        .foregroundStyle(color)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.radiusCard).fill(color.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusCard).strokeBorder(color.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch kind {
        case .ok: return "checkmark.circle.fill"
        case .warn: return "exclamationmark.triangle.fill"
        case .fail: return "xmark.octagon.fill"
        case .neutral: return "info.circle.fill"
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

enum UserCopy {
    static func failed(_ action: String, _ error: Error) -> String {
        let detail = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        if detail.isEmpty { return "\(action) tamamlanamadı." }
        return "\(action) tamamlanamadı. \(detail)"
    }
}

private struct KaiButtonChrome: ButtonStyle {
    var role: KaiButtonRole
    var hovering: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appAccent) private var accent

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .foregroundStyle(foreground)
            .background(
                RoundedRectangle(cornerRadius: Theme.radiusControl)
                    .fill(fill(pressed: pressed))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusControl)
                    .strokeBorder(border(pressed: pressed), lineWidth: role == .primary && isEnabled ? 0 : 1)
            )
            .opacity(isEnabled ? 1 : 0.42)
    }

    private var foreground: Color {
        switch role {
        case .primary:
            return isEnabled ? Theme.onAccent(accent, scheme) : Theme.secondaryLabel
        case .secondary:
            return Theme.label
        case .destructive:
            return Theme.statusFail
        }
    }

    private func fill(pressed: Bool) -> Color {
        switch role {
        case .primary:
            guard isEnabled else { return Theme.separator.opacity(0.35) }
            return Theme.accent(accent, scheme).opacity(pressed ? 0.82 : (hovering ? 0.92 : 1))
        case .secondary:
            guard isEnabled else { return Theme.cardFill }
            if pressed { return Theme.separator.opacity(0.28) }
            if hovering { return Theme.accent(accent, scheme).opacity(0.08) }
            return Theme.cardFill
        case .destructive:
            if pressed { return Theme.statusFail.opacity(0.24) }
            if hovering { return Theme.statusFail.opacity(0.16) }
            return Theme.statusFail.opacity(0.10)
        }
    }

    private func border(pressed: Bool) -> Color {
        switch role {
        case .primary:
            return Color.clear
        case .secondary:
            return hovering && isEnabled ? Theme.accent(accent, scheme).opacity(0.45) : Theme.separator
        case .destructive:
            return Theme.statusFail.opacity(pressed ? 0.7 : 0.4)
        }
    }
}

private struct ShortcutModifier: ViewModifier {
    var shortcut: KeyboardShortcut?

    func body(content: Content) -> some View {
        if let shortcut {
            content.keyboardShortcut(shortcut)
        } else {
            content
        }
    }
}
