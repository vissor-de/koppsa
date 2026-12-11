import SwiftUI

/// Keyboard movement in a segmented control, kept apart from the view so it can be tested: left and right step
/// (stopping at the ends), Home and End jump.
struct KSegmentedNavigator<Value: Hashable> {
    enum Key: Hashable, Sendable { case left, right, home, end }

    let values: [Value]

    func selection(after key: Key, from current: Value) -> Value {
        guard !values.isEmpty else { return current }
        let i = values.firstIndex(of: current) ?? 0
        switch key {
        case .left: return values[max(0, i - 1)]
        case .right: return values[min(values.count - 1, i + 1)]
        case .home: return values[0]
        case .end: return values[values.count - 1]
        }
    }
}

/// The segmented control (doc 07 2.5, Controls "Choice"): a pill well with the active segment in the primary style.
struct KSegmented<Value: Hashable>: View {
    enum Size: Hashable, Sendable {
        /// 30 high, 13 px labels (Controls).
        case regular
        /// 28 high, 13 px labels (screens 17, 68).
        case compact
        /// 24 high, 12 px labels (screen 45).
        case small
        /// 26 high, 12 px labels (screen 09's tone count).
        case tones
        /// 24 high, 12 px labels, 6 each side when filling (the wallpaper inspector, screens 73 to 83).
        case tight
        /// 34 high, 13 px labels (screen 67's Kind, beside the name field).
        case field

        var height: CGFloat {
            switch self {
            case .regular: KMetrics.Segmented.regular
            case .compact: KMetrics.Segmented.compact
            case .small, .tight: KMetrics.Segmented.small
            case .tones: KMetrics.Segmented.tones
            case .field: KMetrics.Segmented.field
            }
        }
    }

    let label: String
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    var size: Size = .regular
    /// Screen 12b: the well stretched to the width offered, each segment its label's width plus an equal share of
    /// the rest (CSS `flex: 1 1 auto`); never narrower than the labels need, so nothing truncates.
    var fills = false
    /// Audit 2, I36: a segment's sentence, shown on hover and read as its VoiceOver hint.
    var help: ((Value) -> String?)? = nil

    @FocusState private var focused: Bool
    @Environment(\.kForceFocus) private var forceFocus
    @Environment(\.isEnabled) private var isEnabled

    init(_ label: String, selection: Binding<Value>, options: [(value: Value, title: String)], size: Size = .regular,
         fills: Bool = false, help: ((Value) -> String?)? = nil) {
        self.label = label
        self._selection = selection
        self.options = options
        self.size = size
        self.fills = fills
        self.help = help
    }

    private var navigator: KSegmentedNavigator<Value> { KSegmentedNavigator(values: options.map(\.value)) }

    func press(_ key: KSegmentedNavigator<Value>.Key) -> KeyPress.Result {
        KControlKeys.mark()
        selection = navigator.selection(after: key, from: selection)
        return .handled
    }

    var body: some View {
        let well = Capsule(style: .continuous)
        SegmentRowLayout(spacing: KMetrics.Segmented.gap, fills: fills) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                if let text = help?(option.value) {
                    segment(option.value, option.title).help(text).accessibilityHint(text)
                } else {
                    segment(option.value, option.title)
                }
            }
        }
        .padding(KMetrics.Segmented.wellPadding)
        .background(KColor.well, in: well)
        .overlay {
            if focused || forceFocus {
                FocusBorder(shape: well)
            } else {
                well.strokeBorder(KColor.wellStroke, lineWidth: KMetrics.Stroke.hairline)
            }
        }
        .fixedSize(horizontal: !fills, vertical: true)
        .opacity(KMetrics.Control.opacity(enabled: isEnabled))
        // Audit 2, I86: focus from the keyboard only (Tab), never a click, so a click on a segment never takes the
        // page's arrow keys (Harmony's wheel keeps them).
        .focusable(interactions: .activate)
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.leftArrow) { press(.left) }
        .onKeyPress(.rightArrow) { press(.right) }
        .onKeyPress(.home) { press(.home) }
        .onKeyPress(.end) { press(.end) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func segment(_ value: Value, _ title: String) -> some View {
        KSegment(title: title, selected: value == selection, small: size == .small || size == .tones || size == .tight,
                 height: size.height,
                 paddingX: fills ? (size == .tight ? KMetrics.Segmented.tightFillPaddingX : KMetrics.Segmented.fillPaddingX)
                     : KMetrics.Segmented.segmentPaddingX) {
            selection = value
        }
    }
}

/// One segment: the selected one in the primary style; the others take the row hover over the well.
private struct KSegment: View {
    let title: String
    let selected: Bool
    let small: Bool
    let height: CGFloat
    let paddingX: CGFloat
    let choose: () -> Void
    @State private var hovered = false
    @GestureState private var pressed = false
    @State private var size: CGSize = .zero
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let shape = Capsule(style: .continuous)
        let state = KInteraction.State(hovered: hovered, pressed: pressed)
        Text(title)
            .textStyle(selected ? (small ? KType.captionStrong : KType.segmentSelected)
                                : (small ? KType.captionMedium : KType.segment))
            .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, paddingX)
            // Its label's width, or the width the row gives it (filling, screen 12b).
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                if selected {
                    KGradient.primaryFill.clipShape(shape.inset(by: 1))
                } else if let fill = KInteraction.segmentFill(state, scheme: KInteraction.Scheme(colorScheme),
                                                              enabled: isEnabled, selected: selected) {
                    shape.inset(by: 1).fill(fill.color)
                }
            }
            .overlay {
                if selected { shape.strokeBorder(KGradient.primaryStroke, lineWidth: KMetrics.Stroke.hairline) }
            }
            .contentShape(shape)
            .onHover { hovered = $0 }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            // Audit 2, I74: a release outside the segment cancels it, as a system button's.
            .gesture(DragGesture(minimumDistance: 0).updating($pressed) { _, p, _ in p = true }
                .onEnded { v in if isEnabled, KPress.releasedInside(v.location, size: size) { choose() } })
            .animation(KInteraction.animation, value: state)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { choose() }
    }
}

/// The segments in a row: at their own widths, or (filling) each its own width plus an equal share of the width
/// offered past them. Never narrower than the segments need.
struct SegmentRowLayout: Layout {
    var spacing: CGFloat
    var fills: Bool

    private func widths(_ subviews: Subviews, offered: CGFloat?) -> [CGFloat] {
        let own = subviews.map { $0.sizeThatFits(.unspecified).width.rounded(.up) }
        let least = own.reduce(0, +) + spacing * CGFloat(max(0, own.count - 1))
        guard fills, let offered, offered.isFinite, offered > least, !own.isEmpty else { return own }
        let extra = (offered - least) / CGFloat(own.count)
        return own.map { $0 + extra }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = widths(subviews, offered: proposal.width)
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: w.reduce(0, +) + spacing * CGFloat(max(0, w.count - 1)), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(subviews, offered: bounds.width)
        var x = bounds.minX
        for (i, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: w[i], height: bounds.height))
            x += w[i] + spacing
        }
    }
}
