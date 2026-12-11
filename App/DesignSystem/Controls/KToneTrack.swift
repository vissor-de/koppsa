import KoppsaColor
import SwiftUI

/// One tone on a track: its id, its value on the track's axis, its colour and name.
struct KTrackTone: Identifiable, Hashable, Sendable {
    let id: String
    var value: Double
    let colour: RGBA
    let name: String
    /// A locked tone can be selected but not moved, by drag or keys.
    var locked = false

    /// A tone read from a hex colour through KoppsaColor, placed on an axis.
    static func from(id: String, name: String, hex: String, axis: KTrackAxis) -> KTrackTone? {
        guard let c = OKLCH(hex: hex), let rgb = RGB(hex: hex) else { return nil }
        func byte(_ v: Double) -> UInt8 { UInt8((min(max(v.finiteOrZero, 0), 1) * 255).rounded()) }
        return KTrackTone(id: id, value: axis == .lightness ? c.L : c.h,
                          colour: RGBA(r: byte(rgb.r), g: byte(rgb.g), b: byte(rgb.b), a: 1), name: name)
    }
}

/// What a track lays its tones out by.
enum KTrackAxis: Hashable, Sendable {
    case lightness, hue

    var spec: KDialSpec { self == .lightness ? .lightness : .hue }
    var title: String { self == .lightness ? "Lightness" : "Hue" }
    /// The ends of the range the tones span: "0.19 to 0.95", "42° to 289°".
    var rangeFormat: KValueFormat { self == .lightness ? KValueFormat(decimals: 2) : KValueFormat(decimals: 0, suffix: "°") }
    var gradient: Gradient { self == .lightness ? KTrackGradient.lightnessTrack : KTrackGradient.hueTrack }
}

/// How the track draws its tones.
enum KTrackStyle: Hashable, Sendable {
    /// Controls "Tracks and steppers": 16 px dots, the selected one ringed white; label and range above.
    case dots
    /// Iterate (screens 13 and 45): 12 x 20 bars over a scale every 0.1; label to the left, range to the right.
    case bars
}

/// Track logic, kept apart from the view so it can be tested: selection, dragging a marker, and arrow keys that
/// move only the selected marker.
struct KTrackModel: Sendable, Hashable {
    enum Input: Sendable, Hashable {
        case select(String)
        case dragBegan(String)
        /// The pointer moved by this share of the track since the drag began: the marker moves by the same amount,
        /// so pressing a marker without moving it changes nothing.
        case dragBy(fraction: Double)
        case dragTo(fraction: Double)
        case dragEnded
        case keyStep(Int)
        case keyRunEnded
    }

    enum Event: Sendable, Hashable {
        case change(String, Double)
        case commit(String, Double)
    }

    let spec: KDialSpec
    private(set) var values: [String: Double]
    private(set) var selection: String?
    private(set) var locked: Set<String>
    private var runID: String?
    private var run: KValueModel?
    /// The dragged marker's value when the drag began.
    private var dragStart: Double?

    init(spec: KDialSpec, tones: [KTrackTone], selection: String?) {
        self.spec = spec
        self.values = Dictionary(tones.map { ($0.id, spec.model($0.value).value) }, uniquingKeysWith: { a, _ in a })
        self.locked = Set(tones.filter(\.locked).map(\.id))
        self.selection = selection
    }

    mutating func sync(_ tones: [KTrackTone], selection: String?) {
        for t in tones where t.id != runID { values[t.id] = spec.model(t.value).value }
        locked = Set(tones.filter(\.locked).map(\.id))
        if runID == nil { self.selection = selection }
    }

    mutating func handle(_ input: Input) -> [Event] {
        switch input {
        case .select(let id):
            let out = endRun()
            selection = id
            return out
        case .dragBegan(let id):
            let out = endRun()
            selection = id
            guard !locked.contains(id) else { return out }
            dragStart = values[id] ?? spec.zero
            return out + start(id, .dragBegan)
        case .dragBy(let f):
            guard let s = dragStart, runID != nil else { return [] }
            let span = spec.range.upperBound - spec.range.lowerBound
            return feed(.dragTo(fraction: span > 0 ? (s - spec.range.lowerBound) / span + f : 0))
        case .dragTo(let f):
            return feed(.dragTo(fraction: f))
        case .keyStep(let n):
            guard let id = selection, !locked.contains(id) else { return [] }
            let out = runID == id ? [] : endRun()
            return out + start(id, .keyStep(n))
        case .dragEnded, .keyRunEnded:
            return endRun()
        }
    }

    private mutating func start(_ id: String, _ input: KValueModel.Input) -> [Event] {
        if runID != id {
            runID = id
            run = spec.model(values[id] ?? spec.zero)
        }
        return feed(input)
    }

    private mutating func feed(_ input: KValueModel.Input) -> [Event] {
        guard let id = runID, var m = run else { return [] }
        let events = m.handle(input)
        run = m
        values[id] = m.value
        return events.map { e in
            switch e {
            case .change(let v): .change(id, v)
            case .commit(let v): .commit(id, v)
            }
        }
    }

    private mutating func endRun() -> [Event] {
        guard runID != nil else { return [] }
        let out = feed(.dragEnded)
        runID = nil
        run = nil
        dragStart = nil
        return out
    }
}

/// Where a value sits along a track of a given inner width (inside the 1 px border): 10 px in from each end.
struct KTrackGeometry: Hashable, Sendable {
    let width: CGFloat
    let range: ClosedRange<Double>
    var inset: CGFloat = KMetrics.Track.inset

    var usable: CGFloat { width - 2 * inset }

    func x(_ value: Double) -> CGFloat {
        let span = range.upperBound - range.lowerBound
        let f = span > 0 ? (value - range.lowerBound) / span : 0
        return inset + CGFloat(f) * usable
    }

    func value(at x: CGFloat) -> Double {
        guard usable > 0 else { return range.lowerBound }
        let f = min(max(Double((x - inset) / usable), 0), 1)
        return range.lowerBound + f * (range.upperBound - range.lowerBound)
    }

    func fraction(at x: CGFloat) -> Double { usable > 0 ? Double((x - inset) / usable) : 0 }
}

/// The lightness and hue tracks (doc 07 2.5): a well with the gradient line and every tone on it. Drag a marker to
/// move it (`onChange` live, `onCommit` when the drag ends); click selects; the arrow keys move only the selected
/// marker, one step per press.
struct KToneTrack: View {
    let axis: KTrackAxis
    let tones: [KTrackTone]
    @Binding var selection: String?
    var style: KTrackStyle = .dots
    var onChange: (String, Double) -> Void = { _, _ in }
    var onCommit: (String, Double) -> Void = { _, _ in }

    @State private var model: KTrackModel
    @State private var width: CGFloat = 0
    @State private var dragging: String?
    @Environment(\.colorScheme) private var scheme

    init(_ axis: KTrackAxis, tones: [KTrackTone], selection: Binding<String?>, style: KTrackStyle = .dots,
         onChange: @escaping (String, Double) -> Void = { _, _ in },
         onCommit: @escaping (String, Double) -> Void = { _, _ in }) {
        self.axis = axis
        self.tones = tones
        self._selection = selection
        self.style = style
        self.onChange = onChange
        self.onCommit = onCommit
        self._model = State(initialValue: KTrackModel(spec: axis.spec, tones: tones, selection: selection.wrappedValue))
    }

    func apply(_ input: KTrackModel.Input) {
        for event in model.handle(input) {
            switch event {
            case .change(let id, let v): onChange(id, v)
            case .commit(let id, let v): onCommit(id, v)
            }
        }
        if selection != model.selection { selection = model.selection }
    }

    private var rangeText: (String, String) {
        let vs = tones.map { model.values[$0.id] ?? $0.value }
        return (axis.rangeFormat.string(vs.min() ?? 0), axis.rangeFormat.string(vs.max() ?? 0))
    }

    var body: some View {
        switch style {
        case .dots:
            VStack(spacing: KMetrics.Space.x8) {
                HStack {
                    Text(axis.title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    Spacer(minLength: KMetrics.Space.x8)
                    Text("\(rangeText.0) to \(rangeText.1)").textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                }
                well
            }
        case .bars:
            HStack(spacing: KMetrics.Track.rowGap) {
                Text(axis.title).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .frame(width: KMetrics.Track.labelWidth, alignment: .leading)
                well
                HStack(spacing: KMetrics.Track.rangeGap) {
                    Text(rangeText.0)
                    Text("to").foregroundStyle(KColor.trackRangeJoin)
                    Text(rangeText.1)
                }
                .textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                .fixedSize()
            }
        }
    }

    private var well: some View {
        let geometry = KTrackGeometry(width: width, range: axis.spec.range)
        return ZStack(alignment: .topLeading) {
            KTrackLine(axis: axis, style: style, scheme: scheme)
            ForEach(tones) { tone in
                marker(tone)
                    .position(x: geometry.x(model.values[tone.id] ?? tone.value), y: KMetrics.Track.height / 2 - 1)
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("track"))
                        .onChanged { g in
                            if dragging != tone.id {
                                dragging = tone.id
                                apply(.dragBegan(tone.id))
                            }
                            apply(.dragBy(fraction: geometry.usable > 0 ? Double(g.translation.width / geometry.usable) : 0))
                        }
                        .onEnded { _ in
                            apply(.dragEnded)
                            dragging = nil
                        })
            }
        }
        .coordinateSpace(.named("track"))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .padding(KMetrics.Stroke.hairline)
        .frame(height: KMetrics.Track.height)
        .kWell(radius: KMetrics.Track.radius)
        // Audit 2, I58: the focus ring when it has the keys.
        .modifier(KFocusRing(shape: RoundedRectangle(cornerRadius: KMetrics.Track.radius, style: .continuous)))
        .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow], phases: [.down, .repeat, .up]) { press in
                KControlKeys.mark()
            if press.phase == .up {
                apply(.keyRunEnded)
            } else {
                apply(.keyStep(press.key == .upArrow || press.key == .rightArrow ? 1 : -1))
            }
            return .handled
        }
        .onChange(of: tones) { _, t in model.sync(t, selection: selection) }
        .onChange(of: selection) { _, s in model.sync(tones, selection: s) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(axis.title)
    }

    /// Whether a marker is drawn as the selected one: in both styles (doc 07 2.5, "the selected one ringed"; D13).
    static func ringsSelected(_ id: String, selection: String?) -> Bool { selection == id }

    /// The ring round a bar marker: the light handle ring when selected (as the dots), else the bar ring.
    static func barRing(selected: Bool) -> Color { selected ? KColor.handleRing : KColor.markerBarRing }

    @ViewBuilder private func marker(_ tone: KTrackTone) -> some View {
        let selected = Self.ringsSelected(tone.id, selection: model.selection)
        let fill = tone.colour.color
        // F59: the subtle light handle border at 1 px: no dark outline in either mode.
        let border = KColor.handleBorder
        Group {
            switch style {
            case .dots:
                Circle().fill(fill)
                    .overlay(Circle().strokeBorder(border, lineWidth: KMetrics.Stroke.hairline))
                    .frame(width: KMetrics.Track.dot, height: KMetrics.Track.dot)
                    // CSS outline: a ring outside the border box.
                    .overlay(Circle()
                        .strokeBorder(selected ? KColor.handleRing : KColor.markerRing, lineWidth: KMetrics.Track.dotRing)
                        .frame(width: KMetrics.Track.dot + 2 * KMetrics.Track.dotRing,
                               height: KMetrics.Track.dot + 2 * KMetrics.Track.dotRing))
            case .bars:
                let r = KMetrics.Track.barMarkerRadius, ring = KMetrics.Track.barMarkerRing
                RoundedRectangle(cornerRadius: r, style: .continuous).fill(fill)
                    .overlay(RoundedRectangle(cornerRadius: r, style: .continuous)
                        .strokeBorder(border, lineWidth: KMetrics.Stroke.hairline))
                    .frame(width: KMetrics.Track.barMarkerWidth, height: KMetrics.Track.barMarkerHeight)
                    .overlay(RoundedRectangle(cornerRadius: r + ring, style: .continuous)
                        .strokeBorder(Self.barRing(selected: selected), lineWidth: ring)
                        .frame(width: KMetrics.Track.barMarkerWidth + 2 * ring,
                               height: KMetrics.Track.barMarkerHeight + 2 * ring))
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tone.name)
        .accessibilityValue(axis.spec.format.string(model.values[tone.id] ?? tone.value))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityAction { apply(.select(tone.id)) }
        .accessibilityAdjustableAction { direction in
            apply(.select(tone.id))
            apply(.keyStep(direction == .increment ? 1 : -1))
            apply(.keyRunEnded)
        }
    }
}

typealias KLightnessTrack = KToneTrack

/// The gradient line and, for the Iterate style, the scale under it.
private struct KTrackLine: View {
    let axis: KTrackAxis
    let style: KTrackStyle
    let scheme: ColorScheme

    var body: some View {
        Canvas { context, size in
            typealias M = KMetrics.Track
            let g = KTrackGeometry(width: size.width, range: 0...1)
            let line = CGRect(x: M.inset, y: (size.height - M.barHeight) / 2, width: g.usable, height: M.barHeight)
            context.fill(Path(roundedRect: line, cornerRadius: M.barHeight / 2),
                         with: .linearGradient(axis.gradient, startPoint: CGPoint(x: line.minX, y: line.midY),
                                               endPoint: CGPoint(x: line.maxX, y: line.midY)))
            guard style == .bars else { return }
            for k in 0...10 {
                let long = k % 5 == 0
                let h = long ? M.scaleLong : M.scaleShort
                let token = long ? KColor.trackScaleMajorToken : KColor.trackScaleMinorToken
                context.fill(Path(CGRect(x: g.x(Double(k) / 10) - 0.5, y: size.height - M.scaleBottom - h, width: 1, height: h)),
                             with: .color(token.color(scheme)))
            }
        }
        .accessibilityHidden(true)
    }
}
