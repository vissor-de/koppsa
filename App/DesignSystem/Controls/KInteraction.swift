import SwiftUI

/// Hover and pressed states for every K control (Group 7B), in one place so they can be retuned. Existing tokens
/// only: no new colour values, no shadows, no scale. Only colour changes, over 120 ms ease-out.
///
/// - Filled controls and clickable cards: hover moves each fill stop one surface step (lighter in dark mode, darker
///   in light mode), pressed one step beyond.
/// - Outline controls: hover turns the border from `line` to `text.secondary`; pressed keeps that border and adds the
///   hover fill of the surface beneath.
/// - Rows (sidebar, lists, menus): hover fills with the next surface step from the panel the row sits on; pressed the
///   step beyond. A hovered row is inset so it never touches a selected neighbour.
/// - Disabled: no change.
enum KInteraction {
    enum State: Hashable, Sendable {
        case rest, hover, pressed

        init(hovered: Bool, pressed: Bool) {
            self = pressed ? .pressed : (hovered ? .hover : .rest)
        }

        /// Surface steps away from rest.
        var steps: Int {
            switch self {
            case .rest: 0
            case .hover: 1
            case .pressed: 2
            }
        }
    }

    enum Scheme: Hashable, Sendable { case dark, light }

    static let duration = 0.12
    static let animation = Animation.easeOut(duration: duration)

    /// Audit 2, I56: movement (a knob, a scroll, a window's height) is instant with Reduce Motion on, as Wallpapers'
    /// `KMotion` is. A colour step on hover is not movement and keeps `animation`.
    static func motion(reduceMotion: Bool) -> Animation? { reduceMotion ? nil : animation }

    /// The surface tokens, the ladder hover and pressed step along. Ordered by each mode's own value.
    static let surfaces: [ColorToken] = [
        KColor.bgWindowToken, KColor.wellToken, KColor.bgPanelToken, KColor.bgCardToken, KColor.cardTopToken,
        KColor.ghostTopToken, KColor.bgControlToken, KColor.navSelectedTopToken, KColor.primaryBottomToken,
        KColor.primaryTopToken,
    ]

    static func value(_ t: ColorToken, _ scheme: Scheme) -> RGBA { scheme == .dark ? t.dark : t.light }

    static func luminance(_ c: RGBA) -> Double { 0.2126 * Double(c.r) + 0.7152 * Double(c.g) + 0.0722 * Double(c.b) }

    /// The surface `steps` steps on from a token: lighter in dark mode, darker in light mode; tokens of equal value
    /// count as one step. Stops at the end of the ladder. A token off the ladder steps from its own value.
    static func step(_ token: ColorToken, by steps: Int, scheme: Scheme) -> ColorToken {
        guard steps > 0 else { return token }
        let sign: Double = scheme == .dark ? 1 : -1
        var current = token
        for _ in 0..<steps {
            let here = sign * luminance(value(current, scheme))
            let next = surfaces
                .filter { sign * luminance(value($0, scheme)) > here + 1e-9 }
                .min { sign * luminance(value($0, scheme)) < sign * luminance(value($1, scheme)) }
            guard let next else { break }
            current = next
        }
        return current
    }

    // MARK: Filled controls and clickable cards

    /// A fill's stops in a state; nil when disabled (no change: draw the rest fill).
    static func fill(_ stops: [ColorToken], _ state: State, scheme: Scheme, enabled: Bool = true) -> [ColorToken]? {
        guard enabled, state != .rest else { return nil }
        return stops.map { step($0, by: state.steps, scheme: scheme) }
    }

    // MARK: Outline controls

    static let outlineRest = KColor.lineToken
    static let outlineHover = KColor.textSecondaryToken

    /// The border of an outline control; nil when disabled or at rest.
    static func outlineBorder(_ state: State, enabled: Bool = true) -> ColorToken? {
        guard enabled, state != .rest else { return nil }
        return outlineHover
    }

    /// The fill of a pressed outline control over a surface: the hover step of that surface; nil otherwise.
    static func outlineFill(_ state: State, on surface: ColorToken, scheme: Scheme, enabled: Bool = true) -> ColorToken? {
        guard enabled, state == .pressed else { return nil }
        return step(surface, by: 1, scheme: scheme)
    }

    // MARK: Rows

    /// A row's fill over the panel it sits on; nil when disabled, at rest or selected (the selection keeps its own).
    static func rowFill(_ state: State, on surface: ColorToken = KColor.bgPanelToken, scheme: Scheme,
                        enabled: Bool = true, selected: Bool = false) -> ColorToken? {
        guard enabled, !selected, state != .rest else { return nil }
        return step(surface, by: state.steps, scheme: scheme)
    }

    // MARK: Named mappings for the K styles

    static func buttonStops(_ kind: KButtonStyle.Kind) -> [ColorToken] {
        switch kind {
        case .primary: [KColor.primaryTopToken, KColor.primaryBottomToken]
        case .ghost: [KColor.ghostTopToken, KColor.bgCardToken]
        case .glow: [KColor.glowFillTopToken, KColor.glowFillBottomToken]
        // danger.fill is a colour, not a surface: it has no step and keeps its fill.
        case .destructive: []
        }
    }

    static let iconGhostStops = [KColor.ghostTopToken, KColor.bgCardToken]

    /// A plain icon button (the toolbar) has no fill at rest: it takes the row rule over the window background.
    static func iconPlainFill(_ state: State, scheme: Scheme, enabled: Bool = true, on: Bool = false) -> ColorToken? {
        // A29: a plain icon button that is on (History with its panel open) keeps the hover fill at rest, and
        // steps one further on hover and press, as a selected row keeps its fill; no new colour.
        if on, enabled { return step(KColor.bgWindowToken, by: state.steps + 1, scheme: scheme) }
        return rowFill(state, on: KColor.bgWindowToken, scheme: scheme, enabled: enabled)
    }

    /// An unselected segment: the row rule over the segmented control's well.
    static func segmentFill(_ state: State, scheme: Scheme, enabled: Bool = true, selected: Bool) -> ColorToken? {
        rowFill(state, on: KColor.wellToken, scheme: scheme, enabled: enabled, selected: selected)
    }
    static let cardStops = [KColor.cardTopToken, KColor.bgCardToken]
    static let toggleOffStops = [KColor.bgControlToken]
}

extension EnvironmentValues {
    /// The hover or press of the clickable card a view is inside; the card fill (KCardFill) steps with it.
    @Entry var kInteractionState: KInteraction.State = .rest
}

extension KInteraction.Scheme {
    init(_ scheme: ColorScheme) { self = scheme == .dark ? .dark : .light }
}

extension Array where Element == ColorToken {
    /// The stops as a top-to-bottom gradient (one stop: a flat fill).
    var gradient: LinearGradient {
        LinearGradient(colors: (count == 1 ? self + self : self).map(\.color), startPoint: .top, endPoint: .bottom)
    }
}

/// A clickable card or tile: the card fill steps on hover and press (filled), or the dashed border lightens and the
/// press adds the hover fill (outline).
struct KCardPressStyle<S: InsettableShape>: ButtonStyle {
    let shape: S
    /// True: a card with the card fill. False: an outline tile on a panel.
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        KCardPressBody(shape: shape, filled: filled, pressed: configuration.isPressed, label: configuration.label)
    }
}

private struct KCardPressBody<S: InsettableShape, Label: View>: View {
    let shape: S
    let filled: Bool
    let pressed: Bool
    let label: Label
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let state = KInteraction.State(hovered: hovered, pressed: pressed)
        let scheme = KInteraction.Scheme(colorScheme)
        label
            .environment(\.kInteractionState, filled ? state : .rest)
            .background {
                if !filled, let fill = KInteraction.outlineFill(state, on: KColor.bgPanelToken, scheme: scheme,
                                                                         enabled: isEnabled) {
                    shape.fill(fill.color)
                }
            }
            .overlay {
                if !filled, let border = KInteraction.outlineBorder(state, enabled: isEnabled) {
                    shape.strokeBorder(border.color, style: StrokeStyle(lineWidth: KMetrics.Stroke.hairline,
                                                                        dash: [KMetrics.Iterate.addTileDash,
                                                                               KMetrics.Iterate.addTileDash]))
                }
            }
            .opacity(KMetrics.Control.opacity(enabled: isEnabled))
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}

/// The hover and press fill behind a row (sidebar, collections, menus, history): the next surface step of the panel
/// it sits on, inset by half the rows' gap so a hovered row never touches a selected one.
struct KRowBackground: View {
    let state: KInteraction.State
    var selected = false
    var radius: CGFloat = KMetrics.Shell.itemRadius
    var surface: ColorToken = KColor.bgPanelToken
    /// A row that is itself a surface (an About link's well) draws that surface at rest, full height.
    var drawsSurface = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if let fill = KInteraction.rowFill(state, on: surface, scheme: KInteraction.Scheme(colorScheme),
                                           enabled: isEnabled, selected: selected) {
            shape.fill(fill.color).padding(.vertical, drawsSurface ? 0 : KMetrics.Shell.rowFillInsetY)
        } else if drawsSurface {
            shape.fill(surface.color)
        }
    }
}

/// A row button: the label over the row's hover and press fill.
struct KRowButtonStyle: ButtonStyle {
    var selected = false
    var radius: CGFloat = KMetrics.Shell.itemRadius
    var surface: ColorToken = KColor.bgPanelToken
    var drawsSurface = false

    func makeBody(configuration: Configuration) -> some View {
        KRowButtonBody(selected: selected, radius: radius, surface: surface, drawsSurface: drawsSurface,
                       pressed: configuration.isPressed, label: configuration.label)
    }
}

private struct KRowButtonBody<Label: View>: View {
    let selected: Bool
    let radius: CGFloat
    let surface: ColorToken
    let drawsSurface: Bool
    let pressed: Bool
    let label: Label
    @State private var hovered = false
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }

    var body: some View {
        let state = KInteraction.State(hovered: hovered, pressed: pressed)
        label
            .background {
                KRowBackground(state: state, selected: selected, radius: radius, surface: surface,
                               drawsSurface: drawsSurface)
            }
            // Audit 2, I58: the focus ring, as KButtonStyle draws it; I68: 1 in from the top and bottom, as the fill.
            .overlay {
                if isFocused {
                    KFocusShapeBorder(shape: .rounded(radius)).allowsHitTesting(false)
                        .padding(.vertical, drawsSurface ? 0 : KMetrics.Shell.rowFillInsetY)
                }
            }
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}

/// Hover for a row that is not a button (tap gestures): the row's hover fill.
struct KRowHover: ViewModifier {
    var selected = false
    var radius: CGFloat = KMetrics.Shell.itemRadius
    var surface: ColorToken = KColor.bgPanelToken
    @State private var hovered = false

    func body(content: Content) -> some View {
        let state = KInteraction.State(hovered: hovered, pressed: false)
        content
            .background { KRowBackground(state: state, selected: selected, radius: radius, surface: surface) }
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}

extension View {
    /// Hover for a row that is not a button; a selected row keeps its own fill.
    func kRowHover(selected: Bool = false, radius: CGFloat = KMetrics.Shell.itemRadius,
                   surface: ColorToken = KColor.bgPanelToken) -> some View {
        modifier(KRowHover(selected: selected, radius: radius, surface: surface))
    }
}

/// A focusable control that shows the design's focus ring (the glow border) when it has keyboard focus, in place of
/// the system ring (F24: `kFocusable` alone showed nothing).
struct KFocusRing<S: InsettableShape>: ViewModifier {
    let shape: S
    /// Audit 2, I86: a control that takes focus from the keyboard only (Tab with keyboard navigation), never from
    /// a click, so a click on it never takes the page's arrow keys.
    var keyboardOnly = false
    @FocusState private var focused: Bool

    func body(content: Content) -> some View {
        content
            .focusable(interactions: keyboardOnly ? .activate : .automatic)
            .focusEffectDisabled()
            .focused($focused)
            .overlay { if focused { FocusBorder(shape: shape).allowsHitTesting(false) } }
    }
}

/// Hover for a clickable card drawn with `kCard` that takes taps rather than being a Button (Library and Your library
/// grids): its card fill steps on hover. Press is the button style's (KCardPressStyle) where the card is a Button.
struct KCardHover: ViewModifier {
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let state = KInteraction.State(hovered: hovered && isEnabled, pressed: false)
        content
            .environment(\.kInteractionState, state)
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}

extension View {
    func kCardHover() -> some View { modifier(KCardHover()) }
}

/// Audit 2, I57 (decided): a colour or picture item (a swatch, a tone card, a thumbnail) brightens its ring on
/// hover: a hairline in `KColor.itemRingHover` over its own, no lift and no scale. The ring comes and goes as a
/// small value change (KMotion; instant with Reduce Motion).
struct KRingHover<S: InsettableShape>: ViewModifier {
    let shape: S
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        let shown = hovered && isEnabled
        content
            .overlay {
                shape.strokeBorder(KColor.itemRingHover, lineWidth: KMetrics.Stroke.hairline)
                    .opacity(shown ? 1 : 0)
                    .allowsHitTesting(false)
                    .kValueMotion(value: shown)
            }
            .onHover { hovered = $0 }
    }
}

extension View {
    func kRingHover<S: InsettableShape>(_ shape: S) -> some View { modifier(KRingHover(shape: shape)) }
}

/// Audit 2, I72 (decided): a wallpaper card's thin outline while the card (under `kCardHover`) is hovered, drawn
/// just outside the picture as the selection's 2 pt outline is; the same ring colour as I57's items.
struct KHoverOutline<S: InsettableShape>: View {
    let shape: S
    @Environment(\.kInteractionState) private var state

    var body: some View {
        let hovered: Bool = state != .rest
        let line: CGFloat = KMetrics.Stroke.hairline
        let ring = shape.inset(by: -line).strokeBorder(KColor.itemRingHover, lineWidth: line)
        return ring
            .opacity(hovered ? 1 : 0)
            .allowsHitTesting(false)
            .kValueMotion(value: hovered)
    }
}

/// A plain button whose drawn surfaces follow its hover and press: the label gets `kInteractionState`, which the
/// card fill (KCardFill) and the ghost fill (KGhostFill) step by. For custom buttons drawn with those fills.
/// Audit 2, I58: with keyboard focus it draws the focus ring in `focus`'s shape, as KButtonStyle does.
struct KStateButtonStyle: ButtonStyle {
    var focus: KFocusShape = .capsule

    func makeBody(configuration: Configuration) -> some View {
        KStateButtonBody(pressed: configuration.isPressed, focus: focus, label: configuration.label)
    }
}

/// The shape a custom button's focus ring takes.
enum KFocusShape: Hashable, Sendable {
    case capsule, circle
    case rounded(CGFloat)
}

/// The focus ring (FocusBorder) in a `KFocusShape`.
struct KFocusShapeBorder: View {
    let shape: KFocusShape

    var body: some View {
        switch shape {
        case .capsule: FocusBorder(shape: Capsule())
        case .circle: FocusBorder(shape: Circle())
        case .rounded(let r): FocusBorder(shape: RoundedRectangle(cornerRadius: r, style: .continuous))
        }
    }
}

/// Audit 2, I58: a plain button (a colour swatch, a picture) that draws the focus ring when it has keyboard focus.
struct KPlainFocusButtonStyle: ButtonStyle {
    var focus: KFocusShape

    func makeBody(configuration: Configuration) -> some View {
        KPlainFocusBody(focus: focus, label: configuration.label)
    }
}

private struct KPlainFocusBody<Label: View>: View {
    let focus: KFocusShape
    let label: Label
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }

    var body: some View {
        label.overlay { if isFocused { KFocusShapeBorder(shape: focus).allowsHitTesting(false) } }
    }
}

struct KStateButtonBody<Label: View>: View {
    let pressed: Bool
    let focus: KFocusShape
    let label: Label
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }

    var body: some View {
        let state = KInteraction.State(hovered: hovered && isEnabled, pressed: pressed && isEnabled)
        label
            .overlay { if isFocused { KFocusShapeBorder(shape: focus).allowsHitTesting(false) } }
            .environment(\.kInteractionState, state)
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}

/// The ghost fill (button.ghost.top to bg.card), stepped by the enclosing button's hover or press.
struct KGhostFill: View {
    @Environment(\.kInteractionState) private var state
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        (KInteraction.fill(KInteraction.iconGhostStops, state, scheme: KInteraction.Scheme(colorScheme), enabled: isEnabled)
            ?? KInteraction.iconGhostStops).gradient
    }
}

/// Audit 2, I74: a press acts on its release only when the pointer is still inside the control, as a system button
/// does (dragging out cancels it).
enum KPress {
    static func releasedInside(_ location: CGPoint, size: CGSize) -> Bool {
        CGRect(origin: .zero, size: size).contains(location)
    }
}

/// Audit 2, I83: a dialog over the window takes the keys as it appears (so typing never reaches a field behind its
/// scrim), and Tab stays inside it. Return and Esc still reach its default and cancel buttons through their
/// shortcuts. A dialog that focuses its own field passes `takesFocus: false`.
/// Audit 6, S18: Shift-Tab stays inside too (it arrives as "\u{19}", not as Tab). A dialog that names its controls
/// (`kDialogFocus(cycling:focus:)`) has Tab and Shift-Tab move through them, wrapping at both ends.
struct KDialogFocus: ViewModifier {
    var takesFocus = true
    /// Moves focus one control on (true) or back; nil: Tab and Shift-Tab stay where they are.
    var step: ((_ forward: Bool) -> Void)?
    @FocusState private var held: Bool

    func body(content: Content) -> some View {
        if takesFocus {
            content
                .focusable()
                .focusEffectDisabled()
                .focused($held)
                .onAppear { held = true }
                .onKeyPress(keys: KDialogKeys.tabs) { press in tab(press) }
        } else {
            content.onKeyPress(keys: KDialogKeys.tabs) { press in tab(press) }
        }
    }

    private func tab(_ press: KeyPress) -> KeyPress.Result {
        step?(!KDialogKeys.isBackward(key: press.key, shift: press.modifiers.contains(.shift)))
        return .handled
    }
}

/// Audit 6, S18: the keys a dialog's trap takes, and where Tab and Shift-Tab move focus among its controls.
enum KDialogKeys {
    /// Shift-Tab's character.
    static let backTab = KeyEquivalent("\u{19}")
    static let tabs: Set<KeyEquivalent> = [.tab, backTab]

    static func isBackward(key: KeyEquivalent, shift: Bool) -> Bool { key == backTab || shift }

    /// The control after `current` (Tab) or before it (Shift-Tab) in the dialog's order, wrapping at both ends.
    /// From the dialog itself (nil), Tab goes to the first control and Shift-Tab to the last. With no controls,
    /// focus stays on the dialog.
    static func next<C: Equatable>(in ring: [C], from current: C?, forward: Bool) -> C? {
        guard !ring.isEmpty else { return current }
        guard let current, let i = ring.firstIndex(of: current) else { return forward ? ring.first : ring.last }
        return ring[(i + (forward ? 1 : ring.count - 1)) % ring.count]
    }
}

extension View {
    func kDialogFocus(takesFocus: Bool = true) -> some View { modifier(KDialogFocus(takesFocus: takesFocus)) }

    /// The same trap, with Tab and Shift-Tab moving through `ring`, the dialog's controls in order.
    func kDialogFocus<C: Hashable>(cycling ring: [C], focus: FocusState<C?>.Binding) -> some View {
        modifier(KDialogFocus(takesFocus: true, step: { forward in
            focus.wrappedValue = KDialogKeys.next(in: ring, from: focus.wrappedValue, forward: forward)
        }))
    }
}

/// Audit 4, A27: reordering without a drag. "Move earlier" and "Move later" (a menu item and a VoiceOver action) take
/// one step, as the Curator's Move up and Move left do.
enum KReorder {
    static let earlier = "Move earlier"
    static let later = "Move later"

    /// The order with `id` one place earlier (step −1) or later (+1); nil at either end or when it is not there.
    nonisolated static func stepped<ID: Equatable>(_ ids: [ID], moving id: ID, by step: Int) -> [ID]? {
        guard let from = ids.firstIndex(of: id) else { return nil }
        let to = from + step
        guard ids.indices.contains(to), to != from else { return nil }
        var out = ids
        out.swapAt(from, to)
        return out
    }
}

/// Keyboard focus on a control. SwiftUI's `isFocused` is the nearest focusable ancestor's: a button holds focus only
/// with Keyboard navigation on, so without it the flag is the page's (each page is focusable for its keys) and every
/// button on a focused page would wear the outline. A style shows focus only when buttons can hold it and the keys
/// moved it there (a Tab since the last click: `KKeyboardNavigation`), so the flag is the control's own.
enum KControlFocus {
    /// Keyboard navigation (System Settings): buttons take focus with Tab.
    @MainActor static var buttonsTakeFocus: Bool { NSApp?.isFullKeyboardAccessEnabled ?? false }

    static func shows(reported: Bool, buttonsTakeFocus: Bool, tabbed: Bool = true) -> Bool {
        reported && buttonsTakeFocus && tabbed
    }

    @MainActor static func own(_ reported: Bool) -> Bool {
        shows(reported: reported, buttonsTakeFocus: buttonsTakeFocus, tabbed: KKeyboardNavigation.shared.active)
    }
}

// MARK: Menu rows

extension KInteraction {
    /// A menu row's fill: the chosen row menu.selected, a hovered or pressed row menu.row.hover; nil at rest or
    /// disabled. Both sit 1 in from the row's top and bottom, so filled rows never touch.
    static func menuRowFill(_ state: State, selected: Bool, enabled: Bool = true) -> ColorToken? {
        if selected { return KColor.menuSelectedToken }
        guard enabled, state != .rest else { return nil }
        return KColor.menuRowHoverToken
    }
}

/// Every placed menu's row (the size menu, the ⋯ menu, the palette menus, Library's filter menus): plain, no
/// outline; only the chosen and the hovered row fill (`KInteraction.menuRowFill`), inset so they never touch; the
/// focus ring only on the focused row.
struct KMenuRowStyle: ButtonStyle {
    var selected = false
    var radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        KMenuRowBody(selected: selected, radius: radius, pressed: configuration.isPressed, label: configuration.label)
    }
}

private struct KMenuRowBody<Label: View>: View {
    let selected: Bool
    let radius: CGFloat
    let pressed: Bool
    let label: Label
    @State private var hovered = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var focusReported
    /// This control's own focus, never the page's (`KControlFocus`).
    private var isFocused: Bool { KControlFocus.own(focusReported) }

    var body: some View {
        let state = KInteraction.State(hovered: hovered, pressed: pressed)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        label
            .background {
                if let fill = KInteraction.menuRowFill(state, selected: selected, enabled: isEnabled) {
                    shape.fill(fill.color).padding(.vertical, KMetrics.Shell.rowFillInsetY)
                }
            }
            .overlay {
                if isFocused {
                    FocusBorder(shape: shape).padding(.vertical, KMetrics.Shell.rowFillInsetY)
                }
            }
            .onHover { hovered = $0 }
            .animation(KInteraction.animation, value: state)
    }
}
