import SwiftUI

/// The toggle (doc 07 2.5, Controls "Choice"): 40 x 24 track, 18 px knob inset 3. On: track #6f7177, knob
/// text.primary at the right. Off: track bg.control, knob #6e7076 at the left.
struct KToggleStyle: ToggleStyle {
    /// Between the label and the track: 8 (Controls), 10 on screen 09.
    var gap: CGFloat = KMetrics.Space.x8

    func makeBody(configuration: Configuration) -> some View {
        KToggleBody(configuration: configuration, gap: gap)
    }
}

private struct KToggleBody: View {
    let configuration: ToggleStyleConfiguration
    let gap: CGFloat
    @FocusState private var focused: Bool
    @Environment(\.kForceFocus) private var forceFocus
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false
    @GestureState private var pressed = false
    @State private var size: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = KInteraction.State(hovered: hovered && isEnabled, pressed: pressed && isEnabled)
        HStack(spacing: gap) {
            configuration.label
            KToggleTrack(isOn: configuration.isOn, focused: focused || forceFocus, state: state)
        }
        .opacity(KMetrics.Control.opacity(enabled: isEnabled))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // Audit 2, I74: a release outside the toggle cancels it, as a system button's.
        .gesture(DragGesture(minimumDistance: 0).updating($pressed) { _, p, _ in p = true }
            .onEnded { v in if isEnabled, KPress.releasedInside(v.location, size: size) { configuration.isOn.toggle() } })
        // The knob slides as the press ends; instant with Reduce Motion (I56). Audit 2, I74: and on Space and
        // VoiceOver, which change `isOn` with no press.
        .animation(KInteraction.motion(reduceMotion: reduceMotion), value: state)
        .animation(KInteraction.motion(reduceMotion: reduceMotion), value: configuration.isOn)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.space) {
            KControlKeys.mark()
            configuration.isOn.toggle()
            return .handled
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAction { configuration.isOn.toggle() }
    }
}

struct KToggleTrack: View {
    let isOn: Bool
    var focused = false
    var state: KInteraction.State = .rest
    @Environment(\.colorScheme) private var colorScheme

    /// Off, the track is a surface (bg.control) and steps on hover and press; on, toggle.on has no surface step past
    /// it in either mode and stays.
    private var trackFill: Color {
        if isOn { return KColor.toggleOn }
        return (KInteraction.fill(KInteraction.toggleOffStops, state, scheme: KInteraction.Scheme(colorScheme))?.first
            ?? KColor.bgControlToken).color
    }

    var body: some View {
        let track = Capsule(style: .continuous)
        ZStack(alignment: isOn ? .trailing : .leading) {
            track.fill(trackFill)
            Circle()
                .fill(isOn ? KColor.toggleOnKnob : KColor.toggleOffKnob)
                .frame(width: KMetrics.Toggle.knob, height: KMetrics.Toggle.knob)
                .padding(KMetrics.Toggle.inset)
        }
        .frame(width: KMetrics.Toggle.width, height: KMetrics.Toggle.height)
        .overlay { if focused { FocusBorder(shape: track) } }
    }
}

/// A labelled toggle.
struct KToggle: View {
    let title: String
    @Binding var isOn: Bool
    /// False where a row's own label names the switch: the title is then only its accessibility label.
    var showsTitle = true

    init(_ title: String, isOn: Binding<Bool>, showsTitle: Bool = true) {
        self.title = title
        self._isOn = isOn
        self.showsTitle = showsTitle
    }

    var body: some View {
        if showsTitle {
            Toggle(isOn: $isOn) {
                Text(title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
            .toggleStyle(KToggleStyle())
        } else {
            Toggle(isOn: $isOn) { EmptyView() }
                .toggleStyle(KToggleStyle(gap: 0))
                .accessibilityLabel(title)
        }
    }
}

/// The checkbox (screen 22, audit 3, D73): checked, the primary button's fill with a 12 px check; unchecked, a well.
/// The label is callout in text.secondary, 10 after the box. Keyboard focus draws the app's ring round the box.
struct KCheckbox: View {
    typealias M = KMetrics.Checkbox
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.radius, style: .continuous)
        Button { isOn.toggle() } label: {
            HStack(spacing: M.gap) {
                ZStack {
                    if isOn {
                        KGradient.primaryFill.clipShape(shape)
                        Icon(.check, size: M.check, stroke: M.checkStroke).foregroundStyle(KColor.textPrimary)
                    } else {
                        // Audit 4, A7 (Visar, option B): the well's fill with its own outline, 3:1 on the dialog.
                        shape.fill(KColor.well)
                            .overlay(shape.strokeBorder(KColor.checkboxStroke, lineWidth: KMetrics.Stroke.hairline))
                    }
                }
                .frame(width: M.box, height: M.box)
                .kRingHover(shape)
                Text(title).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.radius)))
        .focusEffectDisabled()
        .accessibilityLabel(title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}
