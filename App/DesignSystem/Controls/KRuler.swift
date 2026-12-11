import KoppsaEngine
import SwiftUI

extension KDialSpec {
    /// OKLCH lightness, 0 ... 1, written "0.431" (Controls, Rulers).
    static let lightness = KDialSpec(name: "Lightness", range: 0...1, zero: 0, step: defaultStep(0...1),
                                     format: KValueFormat(decimals: 3))
    /// Hue in degrees, 0 ... 360, written "266.0°" (Controls, Rulers).
    static let hue = KDialSpec(name: "Hue", range: 0...360, zero: 0, step: defaultStep(0...360),
                               format: KValueFormat(decimals: 1, suffix: "°"))
    /// The harmony stretch: range from the engine's `HarmonySettings.stretchRange`, zero point 1 (no stretch),
    /// written "1.00×" (Wheels).
    static let stretch = KDialSpec(name: "Stretch", range: HarmonySettings.stretchRange, zero: 1,
                                   step: defaultStep(HarmonySettings.stretchRange),
                                   format: KValueFormat(decimals: 2, suffix: "×"))
}

/// Steppers (Controls, Rulers and "Tones"): two ghost pill buttons with minus and plus, the value between them.
struct KStepper: View {
    enum Size: Hashable, Sendable {
        /// Rulers: 24 px buttons, value in mono 13 in a 58 px slot.
        case small
        /// Tones: 28 px buttons, value in mono 15 in a 32 px slot.
        case regular
        /// Wallpaper Composition (screens 73 to 83): 24 px buttons with 15 px glyphs, value in mono 12 centred in
        /// a 40 px slot, 4 apart.
        case compact

        var button: CGFloat {
            switch self {
            case .small, .compact: KMetrics.Stepper.small
            case .regular: KMetrics.Stepper.regular
            }
        }
        var valueWidth: CGFloat {
            switch self {
            case .small: KMetrics.Stepper.smallValueWidth
            case .regular: KMetrics.Stepper.regularValueWidth
            case .compact: KMetrics.Stepper.compactValueWidth
            }
        }
        var style: TextStyle {
            switch self {
            case .small: KType.mono13
            case .regular: KType.mono15
            case .compact: KType.mono12
            }
        }
        var icon: CGFloat { self == .compact ? KMetrics.Stepper.compactIcon : KMetrics.Stepper.icon }
    }

    let value: String
    var size: Size = .small
    let decreaseLabel: String
    let increaseLabel: String
    let decrease: () -> Void
    let increase: () -> Void
    /// Audit 2, I73: at a limit the button is disabled and dimmed, as the app's disabled controls are.
    var canDecrease = true
    var canIncrease = true

    var body: some View {
        HStack(spacing: KMetrics.Stepper.gap) {
            button(.minus, decreaseLabel, decrease, enabled: canDecrease)
            Text(value).textStyle(size.style).foregroundStyle(KColor.textPrimary)
                .frame(width: size.valueWidth)
                .lineLimit(1)
            button(.plus, increaseLabel, increase, enabled: canIncrease)
        }
    }

    private func button(_ icon: TablerIcon, _ label: String, _ action: @escaping () -> Void,
                        enabled: Bool) -> some View {
        Button(action: action) {
            Icon(icon, size: size.icon).foregroundStyle(KColor.textSecondary)
                .frame(width: size.button, height: size.button)
                .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                .kGradientStroke(Circle(), .card)
                .contentShape(Circle())
        }
        .buttonStyle(KStateButtonStyle(focus: .circle))
        .focusEffectDisabled()
        .disabled(!enabled)
        .opacity(KMetrics.Control.opacity(enabled: enabled))
        .kValueMotion(value: enabled)
        .accessibilityLabel(label)
    }
}

/// Where the ruler's parts sit in a well of a given width.
struct KRulerGeometry: Hashable, Sendable {
    typealias M = KMetrics.Ruler

    let width: CGFloat
    /// 41 ticks; the wallpaper inspector's compact ruler has 31.
    var tickCount = M.tickCount
    /// Long, middle and short tick heights.
    var tickLong = M.tickLong
    var tickMid = M.tickMid
    var tickShort = M.tickShort

    var usable: CGFloat { width - 2 * M.paddingX }

    /// CSS `justify-content: space-between` of the one-pixel ticks between the 10 px paddings.
    func tickX(_ i: Int) -> CGFloat { M.paddingX + CGFloat(i) * (usable - 1) / CGFloat(tickCount - 1) }

    func tickHeight(_ i: Int) -> CGFloat { i % 10 == 0 ? tickLong : (i % 5 == 0 ? tickMid : tickShort) }

    /// The needle's centre for a fraction of the range.
    func needleX(_ fraction: Double) -> CGFloat { M.paddingX + CGFloat(min(max(fraction, 0), 1)) * usable }

    func fraction(at x: CGFloat) -> Double { usable > 0 ? Double((x - M.paddingX) / usable) : 0 }
}

/// A ruler (doc 07 2.5; Controls "Rulers", Wheels "Stretch", screen 14): the name and a stepper above, then a 36 px
/// well with 41 ticks (long every 10, middle every 5), a white needle with a small head, and an optional colour
/// track along the bottom. Drag along it, scroll on it, or step with the arrows and the stepper.
struct KRuler: View {
    let spec: KDialSpec
    @Binding var value: Double
    var bar: Gradient?
    /// Screen 13's Shuffle strength shows its value without the stepper.
    var stepper = true
    var onCommit: (Double) -> Void = { _ in }
    /// Where the colour along the bar leaves sRGB or Display P3 (the wallpaper tone picker's Custom tab).
    var edges: [KGamutEdge] = []

    @State private var model: KValueModel
    @State private var width: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    init(_ spec: KDialSpec, value: Binding<Double>, bar: Gradient? = nil, stepper: Bool = true,
         edges: [KGamutEdge] = [], onCommit: @escaping (Double) -> Void = { _ in }) {
        self.spec = spec
        self._value = value
        self.bar = bar
        self.edges = edges
        self.stepper = stepper
        self.onCommit = onCommit
        self._model = State(initialValue: spec.model(value.wrappedValue))
    }

    func apply(_ input: KValueModel.Input) {
        for event in model.handle(input) {
            switch event {
            case .change(let v): value = v
            case .commit(let v): onCommit(v)
            }
        }
    }

    var body: some View {
        VStack(spacing: KMetrics.Ruler.headerGap) {
            HStack {
                // Audit 4, A33: the name and value are the well's to say, once; the stepper's buttons stay.
                Text(spec.name).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    .accessibilityHidden(true)
                Spacer(minLength: KMetrics.Space.x8)
                if stepper {
                    KStepper(value: spec.format.string(model.value), size: .small,
                             decreaseLabel: "Decrease \(spec.name)", increaseLabel: "Increase \(spec.name)",
                             decrease: { apply(.step(-1)) }, increase: { apply(.step(1)) },
                             canDecrease: model.value > model.range.lowerBound,
                             canIncrease: model.value < model.range.upperBound)
                } else {
                    Text(spec.format.string(model.value)).textStyle(KType.mono13).foregroundStyle(KColor.textPrimary)
                        .accessibilityHidden(true)
                }
            }
            well
        }
        .onChange(of: value) { _, v in if v != model.value { model.sync(v) } }
    }

    private var well: some View {
        // The parts are placed inside the 1 px border, as CSS places them in the padding box.
        KRulerFace(fraction: model.fraction, bar: bar, scheme: scheme, edges: edges)
            .padding(KMetrics.Stroke.hairline)
            .frame(height: KMetrics.Ruler.height)
            .kWell(radius: KMetrics.Ruler.radius)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let inner = KRulerGeometry(width: width - 2 * KMetrics.Stroke.hairline)
                    apply(.dragTo(fraction: inner.fraction(at: g.location.x - KMetrics.Stroke.hairline)))
                }
                .onEnded { _ in apply(.dragEnded) })
            .kScrollWheel { input in
                apply(.scroll(steps: input.steps))
                if input.ended { apply(.scrollEnded) }
            }
            // Audit 2, I58: the focus ring when it has the keys.
            .modifier(KFocusRing(shape: RoundedRectangle(cornerRadius: KMetrics.Ruler.radius, style: .continuous),
                                 keyboardOnly: true))
            .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow], phases: [.down, .repeat, .up]) { press in
                KControlKeys.mark()
                if press.phase == .up {
                    apply(.keyRunEnded)
                } else {
                    apply(.keyStep(press.key == .upArrow || press.key == .rightArrow ? 1 : -1))
                }
                return .handled
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spec.name)
            .accessibilityValue(spec.format.string(model.value))
            .accessibilityHint(KGamutEdge.description(edges) ?? "")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: apply(.step(1))
                case .decrement: apply(.step(-1))
                @unknown default: break
                }
            }
    }
}

/// The ruler's drawing inside its well.
struct KRulerFace: View {
    let fraction: Double
    let bar: Gradient?
    let scheme: ColorScheme
    var edges: [KGamutEdge] = []

    var body: some View {
        Canvas { context, size in
            typealias M = KMetrics.Ruler
            let g = KRulerGeometry(width: size.width)
            for i in 0..<M.tickCount {
                let h = g.tickHeight(i)
                let token = h == M.tickLong ? KColor.rulerTickMajorToken
                    : (h == M.tickMid ? KColor.rulerTickMidToken : KColor.rulerTickMinorToken)
                context.fill(Path(CGRect(x: g.tickX(i), y: M.paddingTop, width: 1, height: h)),
                             with: .color(token.color(scheme)))
            }
            if let bar {
                let rect = CGRect(x: M.paddingX, y: size.height - M.barBottom - M.barHeight,
                                  width: g.usable, height: M.barHeight)
                context.fill(Path(roundedRect: rect, cornerRadius: M.barHeight / 2),
                             with: .linearGradient(bar, startPoint: CGPoint(x: rect.minX, y: rect.midY),
                                                   endPoint: CGPoint(x: rect.maxX, y: rect.midY)))
            }
            KGamutEdge.draw(edges, in: context, height: size.height, inset: M.needleInset, x: { g.needleX($0) },
                            scheme: scheme)
            let x = g.needleX(fraction)
            let needle = KColor.textPrimaryToken.color(scheme)
            context.fill(Path(roundedRect: CGRect(x: x - M.needleWidth / 2, y: M.needleInset, width: M.needleWidth,
                                                  height: size.height - 2 * M.needleInset),
                              cornerRadius: M.needleRadius), with: .color(needle))
            var head = Path()
            head.move(to: CGPoint(x: x - M.headWidth / 2, y: M.headTop))
            head.addLine(to: CGPoint(x: x + M.headWidth / 2, y: M.headTop))
            head.addLine(to: CGPoint(x: x, y: M.headTop + M.headHeight))
            head.closeSubpath()
            context.fill(head, with: .color(needle))
        }
        .accessibilityHidden(true)
    }
}
