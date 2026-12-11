import KoppsaColor
import KoppsaWallpaper
import SwiftUI

/// The stops bar under the preview (doc 10 3.3; screens 74 to 83): the colour sequence as a strip, a chip per stop
/// (drag along to move, off the bar to remove, click to select, double-click for the tone picker), midpoint
/// diamonds (10% to 90%), easing on a segment's right-click, Distribute evenly, Reverse and the form's repeat.
/// Bands, Rings and Stripes show their elements in order instead: chips evenly spaced, dragged to reorder, no
/// midpoints or easing. Focused: ← → select, ⌥← ⌥→ move a stop 1%, ⌫ removes.
///
/// Every frame draws from one immutable `WallpaperStopsBarLayout` built from the recipe once: chips and midpoint
/// segments are values keyed by their element, and no ForEach closure reads the live recipe by index. A recipe
/// whose form has no bar (Tiles leaving the gradient pattern, a form switch) gives an empty layout, so the frame
/// SwiftUI draws before it removes the bar draws nothing.
struct WallpaperStopsBar: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    private enum Press {
        case chip(WallpaperElement, startX: CGFloat)
        case midpoint(WallpaperElement)
        case empty
    }

    @State private var press: Press?
    @State private var tearing = false
    @State private var pointer: CGPoint?
    @State private var lastChipClick: (time: TimeInterval, element: WallpaperElement)?
    @State private var hoverX: CGFloat = 0
    @FocusState private var focused: Bool

    private var recipe: WallpaperRecipe { editor.recipe }

    var body: some View {
        let layout = WallpaperStopsBarLayout(recipe, selection: editor.selection)
        // Everything beside the bar sits on the strip's centre line, not the bar's (whose chips hang below the
        // strip). The row stays the bar's height, its bottom where it was: a button reaches 3 above the row.
        HStack(alignment: .stopsStripCentre, spacing: M.stopsGap) {
            Self.label(layout.kind == .elements ? Self.sequenceName(recipe) : "Stops")
            bar(layout)
                .alignmentGuide(.stopsStripCentre) { _ in Self.stripCentre }
            if layout.kind == .stops {
                Self.button(.distributeHorizontal, "Distribute evenly") { editor.distributeStops() }
            }
            Self.button(.arrowsReverse, "Reverse") { editor.reverseSequence() }
            repeatMenu
        }
        .frame(height: M.stopsHeight, alignment: .bottom)
    }

    /// The strip's centre from the bar's top.
    static let stripCentre = M.stopsStripTop + M.stopsStripHeight / 2

    /// The row's text, optically centred on the strip: the middle of its x-height, not of its line box.
    static func label(_ text: String) -> some View {
        Text(text)
            .textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            .frame(width: M.stopsLabelWidth, alignment: .leading)
            .stripCentredText()
    }

    static func sequenceName(_ r: WallpaperRecipe) -> String {
        switch r.formParams {
        case .bands: "Bands"
        case .rings: "Rings"
        case .stripes: "Stripes"
        default: "Stops"
        }
    }

    // MARK: The bar

    /// Where each element's chip sits, 0...1 along the bar (empty when the form has no bar).
    static func positions(_ r: WallpaperRecipe) -> [Double] {
        WallpaperStopsBarLayout(r).chips.map(\.position)
    }

    private func bar(_ layout: WallpaperStopsBarLayout) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .topLeading) {
                strip(width: w)
                diamonds(layout, width: w)
                chips(layout, width: w)
            }
            .contentShape(Rectangle())
            .gesture(drag(width: w, layout: layout))
            .onContinuousHover { phase in if case .active(let p) = phase { hoverX = p.x / max(w, 1) } }
            .contextMenu { easingMenu(layout) }
        }
        .frame(height: M.stopsHeight)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: [.down, .repeat]) { key($0) }
        // K5a: Tab reaches the bar after the last element; it wears the app's focus ring while it has the keys.
        .overlay {
            if focused {
                FocusBorder(shape: RoundedRectangle(cornerRadius: M.stopsHeight / 2, style: .continuous)
                    .inset(by: -M.focusRingOffset))
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: editor.keyFocus) { _, f in focused = f == .stopsBar }
        .onChange(of: focused) { _, f in if f, editor.keyFocus != .stopsBar { editor.keyFocus = .stopsBar } }
        .overlay(alignment: .topLeading) { picker(layout) }
        // K5a: its chips read like the elements on the preview.
        .overlay { axChips(layout) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(layout.kind == .elements ? Self.sequenceName(recipe) : "Stops")
    }

    private func axChips(_ layout: WallpaperStopsBarLayout) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            ForEach(layout.chips) { chip in
                WallpaperElementAX(editor: editor, element: chip.id)
                    .frame(width: M.stopsChipSelected, height: M.stopsChipSelected)
                    .offset(x: CGFloat(chip.position) * w - M.stopsChipSelected / 2,
                            y: M.stopsChipCentre - M.stopsChipSelected / 2)
            }
        }
        .allowsHitTesting(false)
    }

    private func strip(width: CGFloat) -> some View {
        let colours = Self.strip(recipe, table: editor.toneTable, samples: max(Int(width / 2), 2))
        return Canvas { gc, size in
            let step = size.width / CGFloat(colours.count)
            for (k, c) in colours.enumerated() {
                gc.fill(Path(CGRect(x: CGFloat(k) * step, y: 0, width: step + 0.5, height: size.height)), with: .color(c))
            }
        }
        .frame(width: width, height: M.stopsStripHeight)
        .clipShape(RoundedRectangle(cornerRadius: M.stopsStripHeight / 2, style: .continuous))
        .offset(y: M.stopsStripTop)
        .allowsHitTesting(false)
    }

    private func diamonds(_ layout: WallpaperStopsBarLayout, width w: CGFloat) -> some View {
        ForEach(layout.segments) { segment in
            let x = CGFloat(segment.diamond) * w
            Rectangle()
                .fill(KColor.bgPanel)
                .overlay { Rectangle().strokeBorder(KColor.textSecondary, lineWidth: M.stopsDiamondRing) }
                .frame(width: M.stopsDiamond, height: M.stopsDiamond)
                .rotationEffect(.degrees(45))
                .offset(x: x - M.stopsDiamond / 2, y: M.stopsChipCentre - M.stopsDiamond / 2)
                .allowsHitTesting(false)
        }
    }

    private func chips(_ layout: WallpaperStopsBarLayout, width w: CGFloat) -> some View {
        let table = editor.toneTable
        return ForEach(layout.chips) { chip in
            let on = chip.selected
            let d = on ? M.stopsChipSelected : M.stopsChip
            let fill = chip.tone.flatMap { r in table.map { WallpaperToneColour.solid($0.resolve(r)) } } ?? KColor.well
            let dragged = tearing && on
            Circle().fill(fill)
                .overlay { Circle().strokeBorder(KColor.wallpaperHandleRing, lineWidth: M.stopsChipRing) }
                .overlay {
                    if on { Circle().inset(by: -M.stopsChipRing - M.stopsChipRing / 2).stroke(KColor.textPrimary, lineWidth: M.stopsChipRing) }
                }
                .overlay(alignment: .topTrailing) { WallpaperToneMark(kind: .init(chip.tone)) }
                .frame(width: d, height: d)
                .opacity(dragged ? 0.5 : 1)
                .offset(x: CGFloat(chip.position) * w - d / 2,
                        y: (dragged ? (pointer?.y ?? M.stopsChipCentre) : M.stopsChipCentre) - d / 2)
                .allowsHitTesting(false)
        }
    }

    // MARK: Mouse

    private func drag(width w: CGFloat, layout: WallpaperStopsBarLayout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                pointer = g.location
                if press == nil { begin(at: g.startLocation, width: w, layout: layout) }
                let x = Double(min(max(g.location.x / max(w, 1), 0), 1))
                switch press {
                case .chip(let e, _):
                    tearing = abs(g.location.y - M.stopsChipCentre) > M.stopsTearOff
                        && recipe.elements.count > recipe.minimumElements
                    if tearing { return }
                    if case .stop = e, let current = editor.primary {
                        editor.dragStop(current.index, to: x)
                    } else if let current = editor.primary {
                        let n = recipe.elements.count
                        editor.dragElement(current, toSlot: Int((x * Double(max(n - 1, 1))).rounded()))
                    }
                case .midpoint(let left):
                    // The segment as it is now (the drag may outlive the layout it started in).
                    guard let s = WallpaperStopsBarLayout(recipe).segments.first(where: { $0.id == left }) else { return }
                    let w = s.rightPosition - s.leftPosition
                    if w > 1e-6 { editor.dragMidpoint(left.index, to: (x - s.leftPosition) / w) }
                case .empty, nil: break
                }
            }
            .onEnded { g in
                let moved = hypot(g.translation.width, g.translation.height) > 2
                switch press {
                case .chip(let e, _):
                    if tearing, let current = editor.primary {
                        editor.tearOff(current)
                    } else {
                        editor.endBarDrag()
                        if !moved { chipClick(e) }
                    }
                case .midpoint:
                    editor.endBarDrag()
                case .empty:
                    if !moved { editor.addOnBar(at: Double(min(max(g.location.x / max(w, 1), 0), 1))) }
                case nil: break
                }
                press = nil
                tearing = false
                pointer = nil
            }
    }

    private func begin(at p: CGPoint, width w: CGFloat, layout: WallpaperStopsBarLayout) {
        focused = true
        let reach = M.stopsChipSelected / 2 + 2
        if let chip = layout.chip(nearest: Double(p.x / max(w, 1))),
           abs(CGFloat(chip.position) * w - p.x) <= reach, p.y >= M.stopsChipCentre - reach {
            editor.commit()
            editor.select(chip.id)
            press = .chip(chip.id, startX: CGFloat(chip.position) * w)
            return
        }
        for segment in layout.segments {
            let x = CGFloat(segment.diamond) * w
            if abs(x - p.x) <= M.stopsDiamond, abs(p.y - M.stopsChipCentre) <= M.stopsDiamond {
                editor.commit()
                press = .midpoint(segment.id)
                return
            }
        }
        press = .empty
    }

    /// A click selects (the Selection card shows it); a second click on the same chip opens the tone picker.
    private func chipClick(_ e: WallpaperElement) {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastChipClick, last.element == e, now - last.time <= NSEvent.doubleClickInterval {
            lastChipClick = nil
            editor.openTonePicker(.bar)
            return
        }
        lastChipClick = (now, editor.primary ?? e)
    }

    // MARK: Easing (right-click a segment)

    static let easings: [(Easing, String)] = [(.smooth, "Smooth"), (.linear, "Linear"), (.easeIn, "Ease in"),
                                               (.easeOut, "Ease out"), (.hard, "Hard")]

    /// The segment under the pointer (the last stop at or before it), from the layout's values.
    @ViewBuilder private func easingMenu(_ layout: WallpaperStopsBarLayout) -> some View {
        if let segment = layout.segment(at: Double(hoverX)) {
            ForEach(Self.easings, id: \.0) { e, title in
                Button { editor.setEasing(segment.id.index, e) } label: {
                    if e == segment.easing { Label(title, systemImage: "checkmark") } else { Text(title) }
                }
            }
        }
    }

    // MARK: Buttons

    static func button(_ icon: TablerIcon, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Icon(icon, size: KMetrics.Stepper.compactIcon).foregroundStyle(KColor.textSecondary)
                .frame(width: M.stopsButton, height: M.stopsButton)
                .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                .kGradientStroke(Circle(), .card)
                .contentShape(Circle())
        }
        .buttonStyle(KStateButtonStyle(focus: .circle))
        .focusEffectDisabled()
        .accessibilityLabel(label)
        .help(label)
    }

    /// "Repeat: None" opening the form's repeat options (Linear, Radial: None, Repeat, Mirror; Conic: Loop to 6×;
    /// Rings: None to 4×). Forms without a repeat show none.
    @ViewBuilder private var repeatMenu: some View {
        if let options = Self.repeatOptions(recipe) {
            Self.repeatMenu(options) { editor.apply($0.set) }
        }
    }

    static func repeatMenu(_ options: [RepeatOption], apply: @escaping (RepeatOption) -> Void) -> some View {
        Menu {
            // Keyed by title: the options differ per form (Conic's six loops, Linear's three modes).
            ForEach(options, id: \.title) { o in
                Button(o.title) { apply(o) }
            }
        } label: {
            // Audit 2, I72: a value menu shows its chevron and the row hover.
            HStack(spacing: KMetrics.Space.x4) {
                Text("Repeat: " + (options.first { $0.current }?.title ?? ""))
                    .textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                Icon(.chevronDown, size: KMetrics.Wallpaper.valueMenuChevron).foregroundStyle(KColor.textHint)
            }
            .padding(.horizontal, KMetrics.Space.x4)
            .kRowHover(radius: KMetrics.Wallpaper.valueMenuRadius, surface: KColor.bgPanelToken)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .stripCentredText()
    }

    struct RepeatOption {
        let title: String
        let current: Bool
        let set: (inout WallpaperRecipe) -> Void
    }

    static func repeatOptions(_ r: WallpaperRecipe) -> [RepeatOption]? {
        let modes: [(RepeatMode, String)] = [(.none, "None"), (.repeat, "Repeat"), (.mirror, "Mirror")]
        switch r.formParams {
        case .linear(let p):
            return modes.map { m, t in
                RepeatOption(title: t, current: p.repeatMode == m) { if case .linear(var q) = $0.formParams { q.repeatMode = m; $0.formParams = .linear(q) } }
            }
        case .radial(let p):
            return modes.map { m, t in
                RepeatOption(title: t, current: p.repeatMode == m) { if case .radial(var q) = $0.formParams { q.repeatMode = m; $0.formParams = .radial(q) } }
            }
        case .conic(let p):
            return ConicParams.repeatRange.map { n in
                RepeatOption(title: n == 1 ? "Loop" : "\(n)×", current: p.repeatCount == n) {
                    if case .conic(var q) = $0.formParams { q.repeatCount = n; $0.formParams = .conic(q) }
                }
            }
        case .rings(let p):
            return RingsParams.repeatRange.map { n in
                RepeatOption(title: n == 1 ? "None" : "\(n)×", current: p.repeatCount == n) {
                    if case .rings(var q) = $0.formParams { q.repeatCount = n; $0.formParams = .rings(q) }
                }
            }
        default: return nil
        }
    }

    // MARK: Keyboard

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let option = press.modifiers.contains(.option)
        switch press.key {
        case .leftArrow:
            if option { editor.nudgeStop(-M.stopsNudge) } else { editor.selectAdjacent(-1) }
            return .handled
        case .rightArrow:
            if option { editor.nudgeStop(M.stopsNudge) } else { editor.selectAdjacent(1) }
            return .handled
        case .delete, .deleteForward:
            editor.removeSelection()
            return .handled
        case .return:
            editor.openTonePicker(.bar)
            return .handled
        case .tab:
            editor.tab(press.modifiers.contains(.shift) ? -1 : 1)
            return .handled
        default:
            return .ignored
        }
    }

    // MARK: The picker over the bar

    /// The picker over the selected chip, in the popover panel: centred on the chip, its bottom 12 above the bar's
    /// bottom (as drawn), flipped below or beside when the screen has no room.
    static let pickerSpec = WallpaperPopoverPlacement.Spec(side: .above, gap: KMetrics.Wallpaper.stopsGap - KMetrics.Wallpaper.stopsHeight,
                                                           cross: .center)

    private func picker(_ layout: WallpaperStopsBarLayout) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let x = editor.primary.flatMap { e in layout.chips.first { $0.id == e } }.map { CGFloat($0.position) * w } ?? w / 2
            Color.clear
                .frame(width: 0, height: geo.size.height)
                .wallpaperPanel(isPresented: editor.tonePicker == .bar, spec: Self.pickerSpec, design: .tonePicker,
                                onClose: { editor.closeTonePicker() }) {
                    WallpaperTonePickerPanelContent(editor: editor)
                }
                .position(x: x, y: geo.size.height / 2)
        }
        .allowsHitTesting(false)
    }

    // MARK: The strip's colours

    /// The sequence sampled along the bar in OKLab, as the engine blends it (doc 10 7.1): each segment's progress
    /// biased by its midpoint, eased, then the blend style. Element sequences blend evenly from tone to tone.
    static func strip(_ r: WallpaperRecipe, table: ToneTable?, samples: Int) -> [Color] {
        guard let table else { return [KColor.well] }
        var stops: [(Double, OKLab, Double, Easing)]
        if r.sequenceKind == .stops {
            stops = r.stops.map { ($0.position, table.resolve($0.tone).lab, $0.midpoint, $0.easing) }
        } else {
            let tones = r.elements.compactMap { r.tone(of: $0) }
            let n = tones.count
            stops = tones.enumerated().map { (n > 1 ? Double($0.offset) / Double(n - 1) : 0, table.resolve($0.element).lab, 0.5, .smooth) }
        }
        guard !stops.isEmpty else { return [KColor.well] }
        let blend = r.finish.blend
        let wrap = r.stopsWrap
        return (0..<samples).map { k in
            let t = (Double(k) + 0.5) / Double(samples)
            let lab = sample(t, stops, wrap: wrap, blend: blend)
            return WallpaperToneColour.solid(ResolvedTone(lab: OKLCH(lab).mapped(to: .sRGB).lab))
        }
    }

    static func ease(_ s: Double, _ m: Double, _ e: Easing) -> Double {
        if e == .hard { return s >= m ? 1 : 0 }
        let x = pow(s, log(0.5) / log(min(max(m, 0.01), 0.99)))
        switch e {
        case .linear: return x
        case .easeIn: return x * x
        case .easeOut: return 1 - (1 - x) * (1 - x)
        default: return x * x * (3 - 2 * x)
        }
    }

    static func mix(_ a: OKLab, _ b: OKLab, _ e: Double, _ blend: Finish.Blend) -> OKLab {
        var r = OKLab(L: a.L + (b.L - a.L) * e, a: a.a + (b.a - a.a) * e, b: a.b + (b.b - a.b) * e)
        switch blend {
        case .vivid:
            let c = hypot(r.a, r.b), target = hypot(a.a, a.b) + (hypot(b.a, b.b) - hypot(a.a, a.b)) * e
            if c > 1e-5 { r.a *= target / c; r.b *= target / c }
        case .soft:
            r.a *= 0.85
            r.b *= 0.85
        case .natural: break
        }
        return r
    }

    static func sample(_ t: Double, _ s: [(Double, OKLab, Double, Easing)], wrap: Bool, blend: Finish.Blend) -> OKLab {
        let n = s.count
        if n == 1 { return mix(s[0].1, s[0].1, 0, blend) }
        if wrap, t < s[0].0 || t >= s[n - 1].0 {
            let w = 1 + s[0].0 - s[n - 1].0
            let x = t >= s[n - 1].0 ? t - s[n - 1].0 : t + 1 - s[n - 1].0
            let p = w > 1e-6 ? min(max(x / w, 0), 1) : 1
            return mix(s[n - 1].1, s[0].1, ease(p, s[n - 1].2, s[n - 1].3), blend)
        }
        if t <= s[0].0 { return mix(s[0].1, s[0].1, 0, blend) }
        if t >= s[n - 1].0 { return mix(s[n - 1].1, s[n - 1].1, 0, blend) }
        for i in 0..<(n - 1) where t < s[i + 1].0 {
            let w = s[i + 1].0 - s[i].0
            let p = w > 1e-6 ? min(max((t - s[i].0) / w, 0), 1) : 1
            return mix(s[i].1, s[i + 1].1, ease(p, s[i].2, s[i].3), blend)
        }
        return s[n - 1].1
    }
}

// MARK: The snapshot

/// One frame of the stops bar, built once from the recipe: what kind of bar it is, a chip per element and a
/// midpoint segment between each pair of neighbouring stops. Every value a ForEach closure needs is inside its item,
/// keyed by the element (stops carry no identity of their own in the recipe, so their element is their key). Total:
/// any recipe gives a valid layout; a form without a bar, or fewer than two stops, gives no segments.
struct WallpaperStopsBarLayout: Equatable {
    struct Chip: Identifiable, Equatable {
        let id: WallpaperElement
        /// 0...1 along the bar.
        let position: Double
        let tone: ToneRef?
        let selected: Bool
    }

    struct Segment: Identifiable, Equatable {
        /// The left stop's element.
        var id: WallpaperElement { left }
        let left: WallpaperElement
        let right: WallpaperElement
        let leftPosition: Double
        let rightPosition: Double
        let midpoint: Double
        let easing: Easing
        /// Where the diamond sits, 0...1 along the bar.
        var diamond: Double { leftPosition + (rightPosition - leftPosition) * midpoint }
    }

    let kind: WallpaperSequenceKind?
    let chips: [Chip]
    let segments: [Segment]

    init(_ r: WallpaperRecipe, selection: [WallpaperElement] = []) {
        let selected = Set(selection)
        kind = r.sequenceKind
        switch kind {
        case .stops:
            let stops = r.stops
            chips = stops.enumerated().map { k, s in
                Chip(id: .stop(k), position: s.position, tone: s.tone, selected: selected.contains(.stop(k)))
            }
            segments = Self.segments(stops)
        case .elements:
            let elements = r.elements
            let n = elements.count
            chips = elements.enumerated().map { k, e in
                Chip(id: e, position: n > 1 ? Double(k) / Double(n - 1) : 0.5, tone: r.tone(of: e),
                     selected: selected.contains(e))
            }
            segments = []
        case nil:
            chips = []
            segments = []
        }
    }

    /// The midpoint segments of a stop list: one per neighbouring pair, none for fewer than two stops.
    static func segments(_ stops: [GradientStop]) -> [Segment] {
        zip(stops.indices, stops.indices.dropFirst()).map { i, j in
            Segment(left: .stop(i), right: .stop(j), leftPosition: stops[i].position, rightPosition: stops[j].position,
                    midpoint: stops[i].midpoint, easing: stops[i].easing)
        }
    }

    /// The chip nearest `x` (0...1).
    func chip(nearest x: Double) -> Chip? {
        chips.min { abs($0.position - x) < abs($1.position - x) }
    }

    /// The segment under `x` (0...1): the last one starting at or before it, else the first.
    func segment(at x: Double) -> Segment? {
        segments.last { $0.leftPosition <= x } ?? segments.first
    }
}

extension VerticalAlignment {
    private enum StopsStripCentre: AlignmentID {
        static func defaultValue(in d: ViewDimensions) -> CGFloat { d[VerticalAlignment.center] }
    }

    /// The stops bar row's line: the gradient strip's centre, which the label, buttons and Repeat menu share.
    static let stopsStripCentre = VerticalAlignment(StopsStripCentre.self)
}

extension View {
    /// Caption text on the stops bar's line by the middle of its x-height (the baseline less half the x-height).
    func stripCentredText() -> some View {
        alignmentGuide(.stopsStripCentre) { d in d[.firstTextBaseline] - KType.caption.nsFont.xHeight / 2 }
    }
}
