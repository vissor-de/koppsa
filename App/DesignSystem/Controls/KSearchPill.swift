import SwiftUI

/// The toolbar search pill (doc 07 2.5, Controls "Icons and keys", screens 02 and 13): compact, search.pill fill,
/// a 14 px search icon and ⌘K in Geist Mono 11, text.secondary. It opens search; it is not a wide field.
struct KSearchPill: View {
    var label = "Search or run a command"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: KMetrics.SearchPill.gap) {
                Icon(.search, size: KMetrics.SearchPill.icon)
                ShortcutGlyphs(modifiers: [.command], key: "K")
            }
        }
        .buttonStyle(KSearchPillStyle())
        .focusEffectDisabled()
        .accessibilityLabel(label)
        .accessibilityHint(KShortcutHint.text("Command K"))
    }
}

private struct KSearchPillStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Body(label: configuration.label, pressed: configuration.isPressed) }

    struct Body<Label: View>: View {
        let label: Label
        let pressed: Bool
        @State private var hovered = false
        @Environment(\.isFocused) private var focusReported
        /// This control's own focus, never the page's (`KControlFocus`).
        private var isFocused: Bool { KControlFocus.own(focusReported) }
        @Environment(\.kForceFocus) private var forceFocus
        @Environment(\.colorScheme) private var colorScheme

        var body: some View {
            let shape = Capsule(style: .continuous)
            // Audit 2, I57: the pill's fill steps on hover and press, as a filled control's does.
            let state = KInteraction.State(hovered: hovered, pressed: pressed)
            let fill = KInteraction.fill([KColor.searchPillToken], state, scheme: KInteraction.Scheme(colorScheme))?
                .first ?? KColor.searchPillToken
            label
                .foregroundStyle(KColor.textSecondary)
                .padding(.horizontal, KMetrics.SearchPill.paddingX)
                .frame(height: KMetrics.SearchPill.height)
                .background(fill.color, in: shape)
                .onHover { hovered = $0 }
                .animation(KInteraction.animation, value: state)
                .overlay { if isFocused || forceFocus { FocusBorder(shape: shape) } }
                .contentShape(shape)
        }
    }
}

/// The search field (screen 23, Your library): 260 x 36, well fill, line stroke, a 15 px search icon and the
/// placeholder in text.hint 13 px. A clear button (the x icon at the field icon's size and colour) shows while
/// there is text; Escape clears too.
struct KSearchField: View {
    let placeholder: String
    @Binding var text: String
    var width: CGFloat = KMetrics.SearchPill.fieldWidth

    @FocusState private var focused: Bool
    @Environment(\.kForceFocus) private var forceFocus

    init(_ placeholder: String, text: Binding<String>, width: CGFloat = KMetrics.SearchPill.fieldWidth) {
        self.placeholder = placeholder
        self._text = text
        self.width = width
    }

    var body: some View {
        let shape = Capsule(style: .continuous)
        HStack(spacing: KMetrics.SearchPill.fieldGap) {
            Icon(.search, size: KMetrics.SearchPill.fieldIcon).foregroundStyle(KColor.textHint)
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(KColor.textSecondary))
                .textFieldStyle(.plain)
                .textStyle(KType.callout)
                .foregroundStyle(KColor.textPrimary)
                .focused($focused)
                // Esc clears the text being searched for (the window's EscapeRouter runs it).
                .escapeLayer(.field, active: focused && !text.isEmpty) { text = ""; return true }
                .accessibilityLabel(placeholder)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Icon(.x, size: KMetrics.SearchPill.fieldIcon).foregroundStyle(KColor.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, KMetrics.SearchPill.fieldPaddingX)
        .frame(width: width, height: KMetrics.SearchPill.fieldHeight)
        .background(KColor.well, in: shape)
        // No system focus ring, keyboard-only outline: a text field wears none, its caret says it has the keys.
        .overlay {
            shape.strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline)
        }
    }
}
