import KoppsaEngine
import SwiftUI

/// How a value is written: fixed decimals, a sign on positive values if asked, an optional suffix ("°", "×").
struct KValueFormat: Hashable, Sendable {
    var decimals: Int
    var signed = false
    var suffix = ""

    func string(_ value: Double) -> String {
        let scale = pow(10, Double(decimals))
        var rounded = (value * scale).rounded() / scale
        if rounded == 0 { rounded = 0 }  // no "-0.00"
        let digits = String(format: "%.\(decimals)f", abs(rounded))
        let sign = rounded < 0 ? "-" : (signed ? "+" : "")
        return sign + digits + suffix
    }
}

/// What a dial edits: its name, range, zero point, step and number format.
struct KDialSpec: Hashable, Sendable {
    let name: String
    let range: ClosedRange<Double>
    let zero: Double
    let step: Double
    let format: KValueFormat

    /// The engine defines no step for its values: one step is 1% of the range.
    static func defaultStep(_ range: ClosedRange<Double>) -> Double { (range.upperBound - range.lowerBound) / 100 }

    /// A Mood dial: range and zero point from the engine's `DialState.Dial`; the formats the design shows
    /// (Temperature "+0.24", Chroma "0.122", Contrast "0.71", Fade "0.00").
    static func mood(_ dial: DialState.Dial) -> KDialSpec {
        let format = switch dial {
        case .temperature: KValueFormat(decimals: 2, signed: true)
        case .chroma: KValueFormat(decimals: 3)
        case .contrast, .fade: KValueFormat(decimals: 2)
        }
        let name = switch dial {
        case .temperature: "Temperature"
        case .chroma: "Chroma"
        case .contrast: "Contrast"
        case .fade: "Fade"
        }
        return KDialSpec(name: name, range: dial.range, zero: dial.neutral, step: defaultStep(dial.range), format: format)
    }

    func model(_ value: Double) -> KValueModel { KValueModel(value: value, range: range, zero: zero, step: step) }
}

/// Where everything on a dial sits, from its size and the value's fraction of the range. Angles are in degrees,
/// 0 pointing up and growing clockwise; the sweep runs from -135° (lower left) to +135° (lower right).
struct KDialGeometry: Hashable, Sendable {
    typealias M = KMetrics.Dial

    let size: CGFloat
    let fraction: Double

    var centre: CGPoint { CGPoint(x: size / 2, y: size / 2) }
    var valueAngle: Double { Self.angle(fraction) }
    var trackRadius: CGFloat { size * M.trackRadius }
    var knobRadius: CGFloat { size * M.knobRadius }
    var dot: CGPoint { point(valueAngle, trackRadius) }
    /// Fade at 0.00 draws no arc, only the dot at the start.
    var showsArc: Bool { fraction > 0 }
    /// Ticks 0 ..< litTicks are lit: every tick the value has reached.
    var litTicks: Int { Int((min(max(fraction, 0), 1) * Double(M.tickCount - 1) + 1e-9).rounded(.down)) + 1 }

    static func angle(_ fraction: Double) -> Double { M.startAngle + M.sweep * min(max(fraction, 0), 1) }

    func point(_ angle: Double, _ radius: CGFloat) -> CGPoint {
        let a = angle * .pi / 180
        return CGPoint(x: centre.x + radius * sin(a), y: centre.y - radius * cos(a))
    }

    func tickAngle(_ i: Int) -> Double { M.startAngle + M.sweep * Double(i) / Double(M.tickCount - 1) }

    func tick(_ i: Int) -> (from: CGPoint, to: CGPoint, major: Bool) {
        let major = i % M.majorEvery == 0
        let inner = size * (major ? M.tickInnerMajor : M.tickInnerMinor)
        return (point(tickAngle(i), inner), point(tickAngle(i), size * M.tickOuter), major)
    }

    /// An arc as a polyline, one point per half degree.
    func arc(from a0: Double, to a1: Double, radius: CGFloat) -> [CGPoint] {
        let n = max(2, Int((abs(a1 - a0) * 2).rounded(.up)) + 1)
        return (0..<n).map { point(a0 + (a1 - a0) * Double($0) / Double(n - 1), radius) }
    }

    /// The value arc's gradient as SVG draws `x1=0 y1=1 x2=1 y2=0` in the arc's bounding box: t = 0 at the lower
    /// left corner, t = 1 at the upper right, lines of equal t parallel to the other diagonal. Returned as a start
    /// and end point that give the same t everywhere in user space.
    static func boxGradient(_ points: [CGPoint]) -> (start: CGPoint, end: CGPoint) {
        let xs = points.map(\.x), ys = points.map(\.y)
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0, minY = ys.min() ?? 0, maxY = ys.max() ?? 0
        let w = max(maxX - minX, 0.001), h = max(maxY - minY, 0.001)
        // t = ((x - minX)/w - (y - minY)/h + 1) / 2, so grad t = (1/2w, -1/2h).
        let gx = 1 / (2 * w), gy = -1 / (2 * h)
        let len2 = gx * gx + gy * gy
        let start = CGPoint(x: minX, y: maxY)
        return (start, CGPoint(x: start.x + gx / len2, y: start.y + gy / len2))
    }

    /// Circular drag: the change in angle round the centre between two pointer positions, as a fraction of the
    /// sweep. Positions within 4 pt of the centre give no movement.
    static func dragFraction(from p0: CGPoint, to p1: CGPoint, centre: CGPoint) -> Double {
        func angle(_ p: CGPoint) -> Double? {
            let dx = p.x - centre.x, dy = p.y - centre.y
            guard dx * dx + dy * dy >= 16 else { return nil }
            return atan2(dx, -dy) * 180 / .pi
        }
        guard let a0 = angle(p0), let a1 = angle(p1) else { return 0 }
        var d = a1 - a0
        while d > 180 { d -= 360 }
        while d <= -180 { d += 360 }
        return d / M.sweep
    }
}

/// A Mood dial (doc 07 2.5 and 6.3; Controls "Mood dials", Wheels, screens 13, 45 and 56): 37 ticks over 270°, the
/// track, the value arc in the glow gradient, the knob, the dot at the arc's end, the value in mono at the centre
/// and the name under it.
///
/// Turn it by dragging round it (circular), the scroll wheel, or the arrow keys (one step per press); double-click
/// resets it to zero. `value` follows every change; `onCommit` runs once when a drag, key run or scroll ends.
struct KDial: View {
    let spec: KDialSpec
    @Binding var value: Double
    var size: CGFloat = KMetrics.Dial.screen
    var onCommit: (Double) -> Void = { _ in }

    @State private var model: KValueModel
    @State private var lastPoint: CGPoint?
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

    init(_ spec: KDialSpec, value: Binding<Double>, size: CGFloat = KMetrics.Dial.screen,
         onCommit: @escaping (Double) -> Void = { _ in }) {
        self.spec = spec
        self._value = value
        self.size = size
        self.onCommit = onCommit
        self._model = State(initialValue: spec.model(value.wrappedValue))
    }

    /// The value's text style: Geist Mono at 0.13 of the dial's size, as each file sets it.
    static func valueStyle(_ size: CGFloat) -> TextStyle {
        switch size {
        case KMetrics.Dial.controls: KType.dialValue
        case KMetrics.Dial.board: KType.dialValueLarge
        default: KType.dialValueSmall
        }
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
        VStack(spacing: KMetrics.Dial.labelGap) {
            KDialFace(geometry: KDialGeometry(size: size, fraction: model.fraction),
                      text: spec.format.string(model.value), style: Self.valueStyle(size), scheme: scheme)
                .frame(width: size, height: size)
                // Audit 2, I58: the focus ring round the face when the dial has the keys.
                .overlay { if focused { FocusBorder(shape: Circle()).allowsHitTesting(false) } }
                .contentShape(Circle())
                .gesture(drag)
                .simultaneousGesture(TapGesture(count: 2).onEnded { apply(.reset) })
                .kScrollWheel { input in
                    apply(.scroll(steps: input.steps))
                    if input.ended { apply(.scrollEnded) }
                }
            Text(spec.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow], phases: [.down, .repeat, .up]) { press in
                KControlKeys.mark()
            if press.phase == .up {
                apply(.keyRunEnded)
            } else {
                apply(.keyStep(press.key == .upArrow || press.key == .rightArrow ? 1 : -1))
            }
            return .handled
        }
        .onChange(of: value) { _, v in if v != model.value { model.sync(v) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.name)
        .accessibilityValue(spec.format.string(model.value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: apply(.step(1))
            case .decrement: apply(.step(-1))
            @unknown default: break
            }
        }
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .local)
            .onChanged { g in
                if let last = lastPoint {
                    apply(.dragBy(fraction: KDialGeometry.dragFraction(from: last, to: g.location,
                                                                       centre: CGPoint(x: size / 2, y: size / 2))))
                } else {
                    apply(.dragBegan)
                }
                lastPoint = g.location
            }
            .onEnded { _ in
                apply(.dragEnded)
                lastPoint = nil
            }
    }
}

/// The dial's drawing. Colours are resolved per appearance here, since the Canvas draws them itself.
struct KDialFace: View {
    let geometry: KDialGeometry
    let text: String
    let style: TextStyle
    let scheme: ColorScheme
    /// The track arc and the handle, times this (1 at the design's sizes; the Mood dials use their size over 88).
    /// Ticks, the face line and the handle's border keep their widths: only their positions follow the dial.
    var strokeScale: CGFloat = 1
    /// The value's baseline offset, times this (it follows the value's text size).
    var textScale: CGFloat = 1

    var body: some View {
        Canvas { context, _ in
            let g = geometry
            let k = strokeScale
            typealias M = KMetrics.Dial

            for i in 0..<M.tickCount {
                let t = g.tick(i)
                var line = Path()
                line.move(to: t.from)
                line.addLine(to: t.to)
                let token = i < g.litTicks ? KColor.dialTickOnToken : KColor.dialTickOffToken
                context.stroke(line, with: .color(token.color(scheme)),
                               style: StrokeStyle(lineWidth: t.major ? M.tickMajorWidth : M.tickMinorWidth, lineCap: .round))
            }

            let arcStyle = StrokeStyle(lineWidth: M.arcWidth * k, lineCap: .round, lineJoin: .round)
            let track = g.arc(from: M.startAngle, to: M.startAngle + M.sweep, radius: g.trackRadius)
            context.stroke(Path { $0.addLines(track) }, with: .color(KColor.bgControlToken.color(scheme)), style: arcStyle)

            if g.showsArc {
                let arc = g.arc(from: M.startAngle, to: g.valueAngle, radius: g.trackRadius)
                let ends = KDialGeometry.boxGradient(arc)
                let gradient = Gradient(colors: [KColor.glowFromToken.color(scheme), KColor.glowToToken.color(scheme)])
                context.stroke(Path { $0.addLines(arc) },
                               with: .linearGradient(gradient, startPoint: ends.start, endPoint: ends.end), style: arcStyle)
            }

            let r = g.knobRadius
            let knob = Path(ellipseIn: CGRect(x: g.centre.x - r, y: g.centre.y - r, width: 2 * r, height: 2 * r))
            let knobGradient = Gradient(colors: [KColor.dialKnobCentreToken.color(scheme), KColor.dialKnobEdgeToken.color(scheme)])
            context.fill(knob, with: .radialGradient(knobGradient,
                                                     center: CGPoint(x: g.centre.x, y: g.centre.y - r + 2 * r * M.knobGradientCentreY),
                                                     startRadius: 0, endRadius: 2 * r * M.knobGradientRadius))
            // A hairline in the border colour, so the face keeps its edge on the card; never a heavy ring.
            context.stroke(knob, with: .color(KColor.lineToken.color(scheme)), lineWidth: M.knobStroke)

            let d = g.dot, dr = M.dotRadius * k
            let dot = Path(ellipseIn: CGRect(x: d.x - dr, y: d.y - dr, width: 2 * dr, height: 2 * dr))
            context.fill(dot, with: .color(KColor.textPrimaryToken.color(scheme)))
            // F60: a 1 px border in the subtle light handle border: no dark outline, no shadow.
            context.stroke(dot, with: .color(KColor.handleBorderToken.color(scheme)), lineWidth: M.handleBorder)

            // text-anchor middle, baseline 4.5 below the centre.
            let label = context.resolve(Text(text).font(style.font).foregroundColor(KColor.textPrimaryToken.color(scheme)))
            let measured = label.measure(in: CGSize(width: g.size * 2, height: g.size))
            let baseline = label.firstBaseline(in: measured)
            context.draw(label, in: CGRect(x: g.centre.x - measured.width / 2,
                                           y: g.centre.y + M.valueBaseline * textScale - baseline,
                                           width: measured.width, height: measured.height))
        }
        .accessibilityHidden(true)
    }
}
