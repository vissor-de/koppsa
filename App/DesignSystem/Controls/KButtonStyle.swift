import AppKit
import SwiftUI

extension EnvironmentValues {
    /// Draws every control in its focused state, for the design gallery only.
    @Entry var kForceFocus = false
}

/// No system focus ring, keyboard-only outline: the one focus indicator in the app. A quiet 1 pt outline just
/// outside the focused control's shape, in the existing grey with the most contrast against the control's surface
/// (`KFocusOutline`), shown only while keyboard navigation is on (`KKeyboardNavigation`: from a Tab or Shift-Tab to
/// the next click). Never blue, never a gradient; text fields never wear it (their caret says where the keys go).
struct FocusBorder<S: InsettableShape>: View {
    let shape: S
    /// What the control is drawn on, for the outline's grey.
    var surface: ColorToken = KColor.bgPanelToken
    /// False only for a drop target's outline, which shows while something is dragged over it (a mouse drag).
    var keyboardOnly = true
    @Environment(\.kForceFocus) private var forceFocus

    var body: some View {
        if Self.shows(keyboardOnly: keyboardOnly, navigating: KKeyboardNavigation.shared.active, forced: forceFocus) {
            shape.inset(by: -KMetrics.Control.focusRingWidth)
                .strokeBorder(KFocusOutline.token(on: surface).color, lineWidth: KMetrics.Control.focusRingWidth)
                .allowsHitTesting(false)
        }
    }

    static func shows(keyboardOnly: Bool, navigating: Bool, forced: Bool) -> Bool { !keyboardOnly || navigating || forced }
}

/// The keyboard outline's grey: of the app's existing mid greys (never text.primary, the ink), the one with the most
/// contrast against the surface, in each appearance. No new colour value.
enum KFocusOutline {
    static let candidates = [KColor.textSecondaryToken, KColor.textTertiaryToken, KColor.textHintToken,
                             KColor.textFaintToken, KColor.checkboxStrokeToken]

    static func best(on surface: ColorToken, _ scheme: KInteraction.Scheme) -> ColorToken {
        let ground = KInteraction.value(surface, scheme)
        return candidates.max { contrast(KInteraction.value($0, scheme), ground) < contrast(KInteraction.value($1, scheme), ground) }!
    }

    static func token(on surface: ColorToken) -> ColorToken {
        let dark = best(on: surface, .dark), light = best(on: surface, .light)
        return ColorToken(name: "focus.outline", dark: dark.dark, light: light.light, source: .lightOf(light.name))
    }

    /// WCAG contrast of two opaque colours.
    static func contrast(_ a: RGBA, _ b: RGBA) -> Double {
        func channel(_ v: UInt8) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func lum(_ c: RGBA) -> Double { 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b) }
        let (x, y) = (lum(a), lum(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}

/// Keyboard navigation is on from a Tab or Shift-Tab until the next mouse press, and on again at the next Tab. Read
/// by `FocusBorder` and `KControlFocus`; fed by the app's one event monitor (`KControlKeys`).
@Observable @MainActor final class KKeyboardNavigation {
    static let shared = KKeyboardNavigation()
    private(set) var active = false

    static let tabKeyCode: UInt16 = 48

    /// Each event before it reaches the views.
    func observe(_ type: NSEvent.EventType, keyCode: UInt16?) {
        switch type {
        case .keyDown where keyCode == Self.tabKeyCode: if !active { active = true }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown: if active { active = false }
        default: break
        }
    }

    /// A placed menu's arrow keys move its keyboard highlight: keyboard navigation too.
    func began() { if !active { active = true } }
}

/// Buttons as drawn in design/brand/Controls (doc 07 2.3). All are pills; a shortcut can sit inside at 11 px mono.
struct KButtonStyle: ButtonStyle {
    enum Kind: Hashable, Sendable {
        /// Dark grey fill, light stroke, white label 600. Never white.
        case primary
        /// Card fill and stroke, label 500.
        case ghost
        /// Dark fill with the glow gradient as its border, label 600.
        case glow
        /// danger.fill, white label and icon, no stroke.
        case destructive
    }

    enum Size: Hashable, Sendable {
        /// 40 high (Controls).
        case regular
        /// 44 high (Start, Generate).
        case large
        /// 40 high with a 13 px label (Topic actions, screen 04).
        case compact
        /// 36 high, 14 at the sides (Topic example words, screen 06).
        case chip
        /// 32 high, 14 at the sides, 12 px label (built-in engine notice, screen 55).
        case small
        /// 34 high, 12 at the sides, 13 px label 400, parts 6 apart (Library filter bar, screen 07).
        case filter
        /// 32 high, 14 at the sides, 13 px label (Seed Open, Harmony mood words; screens 11 and 12).
        case chipCompact
        /// 56 high, 16 at the sides, 14 px label (Seed Pick from screen, screen 11).
        case tall
        /// 34 high, 14 at the sides, 13 px label (Iterate Branch, Compare, What's missing; screen 13).
        case action
        /// 44 high, 16 at the sides, 13 px label (Iterate Shuffle one, screen 13).
        case largeCompact
        /// 36 high, 12 px labels (screen 14's tone actions).
        case inspector
        /// 36 high, 14 at the sides, 13 px label (screen 26's Back to now and Restore this, screen 16's branch
        /// actions).
        case medium
        /// 28 high, 14 at the sides, 12 px label 500 (screen 21's Copy).
        case code
        /// 48 high, 16 at the sides, 15 px label (screen 21's Export).
        case export

        var height: CGFloat {
            switch self {
            case .regular, .compact: KMetrics.Button.height
            case .large: KMetrics.Button.largeHeight
            case .chip: KMetrics.Button.chipHeight
            case .small, .chipCompact: KMetrics.Button.smallHeight
            case .filter: KMetrics.Library.filterHeight
            case .tall: KMetrics.Button.tallHeight
            case .action: KMetrics.Button.actionHeight
            case .largeCompact: KMetrics.Button.largeHeight
            case .inspector, .medium: KMetrics.Button.chipHeight
            case .code: KMetrics.Button.codeHeight
            case .export: KMetrics.Button.exportHeight
            }
        }

        var paddingX: CGFloat {
            switch self {
            case .regular, .large, .compact, .tall, .largeCompact, .export: KMetrics.Button.paddingX
            case .chip, .small, .chipCompact, .action, .inspector, .medium, .code: KMetrics.Button.smallPaddingX
            case .filter: KMetrics.Library.filterPaddingX
            }
        }

        /// Between the label's parts.
        var gap: CGFloat { self == .filter ? KMetrics.Library.filterInnerGap : KMetrics.Button.gap }

        /// The label: 600 for primary, 500 otherwise, at the size's text size.
        func label(_ kind: Kind) -> TextStyle {
            switch self {
            case .compact, .chipCompact, .action, .largeCompact, .medium: kind == .ghost ? KType.segment : KType.segmentSelected
            // Audit 3, D43 (screen 15): a small primary button's label is 12/600.
            case .small: kind == .primary ? KType.captionStrong : KType.captionMedium
            case .inspector, .code: KType.captionMedium
            case .filter: KType.callout
            case .export: kind == .ghost ? KType.bodyLargeStrong : KType.sectionTitle
            default: kind == .ghost ? KType.buttonSecondary : KType.buttonPrimary
            }
        }
    }

    var kind: Kind = .primary
    var size: Size = .regular
    /// The sides, when a screen draws them wider than the size's (the wallpaper editor's Export, 18).
    var paddingX: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        KButtonBody(kind: kind, size: size, paddingX: paddingX ?? size.paddingX, pressed: configuration.isPressed,
                    label: configuration.label)
    }
}

private struct KButtonBody<Label: View>: View {
    let kind: KButtonStyle.Kind
    let size: KButtonStyle.Size
    let paddingX: CGFloat
    let pressed: Bool
    let label: Label
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }
    @Environment(\.kForceFocus) private var forceFocus
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovered = false

    private var state: KInteraction.State { KInteraction.State(hovered: hovered, pressed: pressed) }

    var body: some View {
        let shape = Capsule(style: .continuous)
        HStack(spacing: size.gap) { label }
            .textStyle(size.label(kind))
            .foregroundStyle(kind == .destructive ? KColor.dangerLabel : KColor.textPrimary)
            .lineLimit(1)
            .padding(.horizontal, paddingX)
            .frame(height: size.height)
            .background { fill.clipShape(shape.inset(by: kind == .destructive ? 0 : 1)) }
            .overlay { border(shape) }
            .contentShape(shape)
            .environment(\.kShortcutColor, kind == .primary ? KColor.primaryShortcut : KColor.textHint)
            .opacity(KMetrics.Control.opacity(enabled: isEnabled))
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }

    @ViewBuilder private var fill: some View {
        if let stops = KInteraction.fill(KInteraction.buttonStops(kind), state, scheme: KInteraction.Scheme(colorScheme),
                                         enabled: isEnabled), !stops.isEmpty {
            stops.gradient
        } else {
            restFill
        }
    }

    @ViewBuilder private var restFill: some View {
        switch kind {
        case .primary: KGradient.primaryFill
        case .ghost: KGradient.ghostFill
        case .glow: KGradient.glowFill
        case .destructive: KColor.dangerFill
        }
    }

    /// The button's own outline, always; keyboard focus adds the system ring outside it, only while this button
    /// holds focus. Screen 13's Shuffle unlocked: the glow is its one outline.
    @ViewBuilder private func border(_ shape: Capsule) -> some View {
        switch kind {
        case .primary: shape.strokeBorder(KGradient.primaryStroke, lineWidth: KMetrics.Stroke.hairline)
        case .ghost: shape.strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline)
        case .glow: KGlowBorder(shape: shape)
        case .destructive: EmptyView()
        }
        if isFocused || forceFocus {
            // Audit 2, I75 (decided): on the glow button the ring sits 2 pt outside its border.
            if kind == .glow {
                FocusBorder(shape: shape.inset(by: -KMetrics.Control.glowFocusOffset))
            } else {
                FocusBorder(shape: shape)
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var kShortcutColor: Color = KColor.textHint
}

/// A shortcut inside a button, Geist Mono 11: #8a8c92 in primary buttons, text.hint in ghost ones.
struct ButtonShortcut: View {
    let text: String
    /// Audit 3, D28: modifier keys drawn as Tabler glyphs before the key, as every other shortcut.
    var modifiers: [TablerIcon] = []
    @Environment(\.kShortcutColor) private var color

    init(text: String) { self.text = text }
    init(modifiers: [TablerIcon], key: String) { self.text = key; self.modifiers = modifiers }

    var body: some View {
        Group {
            if modifiers.isEmpty {
                Text(text).textStyle(KType.monoKey)
            } else {
                ShortcutGlyphs(modifiers: modifiers, key: text, style: KType.monoKey)
            }
        }
        .foregroundStyle(color)
        .accessibilityHidden(true)
    }
}

/// Icon-only buttons (Controls, Icons and keys): 32 x 32 pills with a 17 px icon.
struct KIconButtonStyle: ButtonStyle {
    enum Kind: Hashable, Sendable {
        /// Toolbar: no fill, icon text.secondary.
        case plain
        /// Card fill and stroke, icon text.primary.
        case ghost
    }

    var kind: Kind = .plain
    /// A29: a toggle that is on (plain kind).
    var isOn = false

    func makeBody(configuration: Configuration) -> some View {
        KIconButtonBody(kind: kind, isOn: isOn, pressed: configuration.isPressed, label: configuration.label)
    }
}

private struct KIconButtonBody<Label: View>: View {
    let kind: KIconButtonStyle.Kind
    var isOn = false
    let pressed: Bool
    let label: Label
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }
    @Environment(\.kForceFocus) private var forceFocus
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovered = false

    var body: some View {
        let shape = Circle()
        let state = KInteraction.State(hovered: hovered, pressed: pressed)
        let scheme = KInteraction.Scheme(colorScheme)
        label
            .foregroundStyle(kind == .plain && !isOn ? KColor.textSecondary : KColor.textPrimary)
            .frame(width: KMetrics.Button.iconOnly, height: KMetrics.Button.iconOnly)
            .background {
                if kind == .ghost {
                    (KInteraction.fill(KInteraction.iconGhostStops, state, scheme: scheme, enabled: isEnabled)
                        ?? KInteraction.iconGhostStops).gradient.clipShape(shape.inset(by: 1))
                } else if let fill = KInteraction.iconPlainFill(state, scheme: scheme, enabled: isEnabled, on: isOn) {
                    // Toolbar icons: a row-like fill over the window.
                    shape.fill(fill.color)
                }
            }
            .overlay {
                if kind == .ghost {
                    shape.strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline)
                }
                if isFocused || forceFocus { FocusBorder(shape: shape) }
            }
            .contentShape(shape)
            .opacity(KMetrics.Control.opacity(enabled: isEnabled))
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}

/// An icon-only button with its accessibility label.
struct KIconButton: View {
    let icon: TablerIcon
    let label: String
    var kind: KIconButtonStyle.Kind = .plain
    /// A29: drawn on (a toggle whose panel is open).
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) { Icon(icon, size: KMetrics.Button.iconOnlyGlyph) }
            .buttonStyle(KIconButtonStyle(kind: kind, isOn: isOn))
            .focusEffectDisabled()
            .accessibilityLabel(label)
    }
}

/// K5a: a text link (Export done's "Make a wallpaper" in the dialog's title row, screen 28, doc 10 2): 13 pt
/// medium in text.secondary with its icon, text.primary on hover and press, no underline and no fill (doc 06 9);
/// 32 high, 4 at the sides.
/// Audit 2, I57: `inline`, the same colours on a link set in its own text style and box (Start's section links);
/// I58: the focus ring with the keys.
struct KLinkButtonStyle: ButtonStyle {
    var inline = false
    /// The link's height when not inline: the button's 40, or a screen's own (28's Make a wallpaper, 32).
    var height: CGFloat = KMetrics.Button.height

    func makeBody(configuration: Configuration) -> some View {
        KLinkLabel(label: configuration.label, pressed: configuration.isPressed, inline: inline, height: height)
    }
}

private struct KLinkLabel<Label: View>: View {
    let label: Label
    let pressed: Bool
    let inline: Bool
    let height: CGFloat
    @State private var hovered = false
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }

    var body: some View {
        Group {
            if inline {
                label
            } else {
                label
                    .textStyle(KType.segment)
                    .padding(.horizontal, KMetrics.Space.x4)
                    .frame(height: height)
            }
        }
        .foregroundStyle(hovered || pressed ? KColor.textPrimary : KColor.textSecondary)
        .contentShape(Rectangle())
        .overlay { if isFocused { KFocusShapeBorder(shape: .rounded(KMetrics.Space.x4)).allowsHitTesting(false) } }
        .onHover { hovered = $0 }
    }
}
