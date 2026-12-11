import SwiftUI

/// The stage switcher (screens 13 and 49 to 51; Wheels "Stage switcher"): a pill well with the card stroke, and one
/// segment per stage with its number in mono 11 before the name. The active segment uses the primary style. It is
/// its own control because it differs from KSegmented: a card stroke on the well, 32 high segments, the numbers.
struct KStageSwitcher: View {
    @Binding var stage: Stage

    @FocusState private var focused: Bool
    @State private var hovered: Stage?
    @Environment(\.kForceFocus) private var forceFocus
    @Environment(\.colorScheme) private var colorScheme

    private var navigator: KSegmentedNavigator<Stage> { KSegmentedNavigator(values: Stage.allCases) }

    var body: some View {
        let well = Capsule(style: .continuous)
        HStack(spacing: KMetrics.StageSwitcher.gap) {
            ForEach(Stage.allCases, id: \.self) { segment($0) }
        }
        .padding(KMetrics.StageSwitcher.wellInset)
        .background(KColor.well, in: well)
        .overlay {
            if focused || forceFocus { FocusBorder(shape: well) }
        }
        .kGradientStroke(well, .card)
        .fixedSize()
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(.leftArrow) { press(.left) }
        .onKeyPress(.rightArrow) { press(.right) }
        .onKeyPress(.home) { press(.home) }
        .onKeyPress(.end) { press(.end) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Stage")
    }

    private func press(_ key: KSegmentedNavigator<Stage>.Key) -> KeyPress.Result {
        stage = navigator.selection(after: key, from: stage)
        return .handled
    }

    private func segment(_ value: Stage) -> some View {
        let selected = value == stage
        let shape = Capsule(style: .continuous)
        return HStack(spacing: KMetrics.StageSwitcher.numberGap) {
            Text("\(value.shortcutNumber)").textStyle(KType.monoKey)
                .foregroundStyle(selected ? KColor.stageNumberSelected : KColor.textTertiary)
            Text(value.title).textStyle(selected ? KType.segmentSelected : KType.segment)
                .foregroundStyle(selected ? KColor.textPrimary : KColor.textSecondary)
        }
        .lineLimit(1)
        .padding(.horizontal, KMetrics.StageSwitcher.paddingX)
        .frame(height: KMetrics.StageSwitcher.height)
        .background {
            if selected {
                KGradient.primaryFill.clipShape(shape.inset(by: 1))
            } else if let fill = KInteraction.segmentFill(KInteraction.State(hovered: hovered == value, pressed: false),
                                                          scheme: KInteraction.Scheme(colorScheme), selected: false) {
                // Audit 2, I57: an unselected segment steps as KSegmented's do (the row rule over the well).
                shape.fill(fill.color)
            }
        }
        .overlay { if selected { shape.strokeBorder(KGradient.primaryStroke, lineWidth: KMetrics.Stroke.hairline) } }
        .contentShape(shape)
        .onHover { hovered = $0 ? value : (hovered == value ? nil : hovered) }
        .animation(KInteraction.animation, value: hovered == value)
        .onTapGesture { stage = value }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value.title)
        .accessibilityHint(KShortcutHint.text("Command \(value.shortcutNumber)"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { stage = value }
    }
}
