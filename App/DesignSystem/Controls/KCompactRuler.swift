import SwiftUI

/// The compact ruler of the wallpaper inspector (screens 73 to 83): the name in 13 secondary and the value in mono 12
/// above, 5 apart, then a 24 px well (radius 9) with 31 ticks (long every 10, middle every 5) and a plain 2 px needle.
/// Drag along it, scroll on it or step with the arrow keys; each run ends in one commit (one undo step).
struct KCompactRuler: View {
    typealias W = KMetrics.Wallpaper
    let spec: KDialSpec
    @Binding var value: Double
    var onCommit: (Double) -> Void = { _ in }
    /// Shown instead of the value ("mixed" for a selection that differs, "35% Reed").
    var valueText: String?
    /// Where the colour along the track leaves sRGB or Display P3 (the tone picker).
    var edges: [KGamutEdge] = []

    @State private var model: KValueModel
    @State private var width: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    init(_ spec: KDialSpec, value: Binding<Double>, valueText: String? = nil, edges: [KGamutEdge] = [],
         onCommit: @escaping (Double) -> Void = { _ in }) {
        self.spec = spec
        self._value = value
        self.valueText = valueText
        self.edges = edges
        self.onCommit = onCommit
        self._model = State(initialValue: spec.model(value.wrappedValue))
    }

    static func geometry(width: CGFloat) -> KRulerGeometry {
        KRulerGeometry(width: width, tickCount: W.rulerTicks, tickLong: W.rulerTickLong, tickMid: W.rulerTickMid,
                       tickShort: W.rulerTickShort)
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
        VStack(spacing: W.rulerHeaderGap) {
            // Audit 4, A33: the header's name and value are the well's to say, once.
            HStack {
                Text(spec.name).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                Spacer(minLength: KMetrics.Space.x8)
                Text(spokenValue).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
            }
            .accessibilityHidden(true)
            well
        }
        .onChange(of: value) { _, v in if v != model.value { model.sync(v) } }
    }

    /// What the header shows and VoiceOver says: the caller's text ("mixed") or the formatted value.
    private var spokenValue: String { valueText ?? spec.format.string(model.value) }

    private var well: some View {
        KCompactRulerFace(fraction: model.fraction, scheme: scheme, edges: edges)
            .padding(KMetrics.Stroke.hairline)
            .frame(height: W.rulerHeight)
            .kWell(radius: W.rulerRadius)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let inner = Self.geometry(width: width - 2 * KMetrics.Stroke.hairline)
                    apply(.dragTo(fraction: inner.fraction(at: g.location.x - KMetrics.Stroke.hairline)))
                }
                .onEnded { _ in apply(.dragEnded) })
            .kScrollWheel { input in
                apply(.scroll(steps: input.steps))
                if input.ended { apply(.scrollEnded) }
            }
            // Audit 2, I58: the focus ring when it has the keys.
            .modifier(KFocusRing(shape: RoundedRectangle(cornerRadius: W.rulerRadius, style: .continuous), keyboardOnly: true))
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
            .accessibilityHint(KGamutEdge.description(edges) ?? "")
            // Audit 4, A32: the value shown, "mixed" included, not the number under it.
            .accessibilityValue(spokenValue)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: apply(.step(1))
                case .decrement: apply(.step(-1))
                @unknown default: break
                }
            }
    }
}

/// The compact ruler's drawing inside its well's border: the ticks from 4 below the top, the needle 3 from the top
/// and bottom.
struct KCompactRulerFace: View {
    typealias W = KMetrics.Wallpaper
    let fraction: Double
    let scheme: ColorScheme
    var edges: [KGamutEdge] = []

    var body: some View {
        Canvas { context, size in
            let g = KCompactRuler.geometry(width: size.width)
            KGamutEdge.draw(edges, in: context, height: size.height, inset: W.rulerNeedleInset,
                            x: { g.needleX($0) }, scheme: scheme)
            for i in 0..<W.rulerTicks {
                let h = g.tickHeight(i)
                let token = h == W.rulerTickLong ? KColor.rulerTickMajorToken
                    : (h == W.rulerTickMid ? KColor.rulerTickMidToken : KColor.rulerTickMinorToken)
                context.fill(Path(CGRect(x: g.tickX(i), y: W.rulerPaddingTop, width: 1, height: h)),
                             with: .color(token.color(scheme)))
            }
            let x = g.needleX(fraction)
            let inset = W.rulerNeedleInset
            context.fill(Path(roundedRect: CGRect(x: x - KMetrics.Ruler.needleWidth / 2, y: inset,
                                                  width: KMetrics.Ruler.needleWidth, height: size.height - 2 * inset),
                              cornerRadius: KMetrics.Ruler.needleRadius),
                         with: .color(KColor.textPrimaryToken.color(scheme)))
        }
        .accessibilityHidden(true)
    }
}
