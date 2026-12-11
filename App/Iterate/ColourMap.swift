import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import SwiftUI

/// Where things sit on the colour map: hue is the angle (0 to the right, growing anticlockwise), chroma the
/// distance from the centre, 0 ... 0.12 out to the solid ring.
struct ColourMapGeometry: Hashable, Sendable {
    typealias M = KMetrics.ColourMap

    /// What the distance from the centre shows: chroma (0 to 0.12 on the solid ring) or lightness (L 0 at the
    /// centre, L 1 on the solid ring). The angle is the hue in both.
    enum View: Hashable, Sendable { case chroma, light }

    let size: CGFloat
    var view: View = .chroma

    var centre: CGPoint { CGPoint(x: size / 2, y: size / 2) }
    /// The solid ring.
    var radius: CGFloat { size * M.chartRadius }

    static var warmHue: Double { M.warmHue }

    /// The value on the solid ring.
    var maxRadial: Double { view == .chroma ? M.maxChroma : 1 }

    /// The value the distance from the centre shows for a colour.
    func radial(_ c: OKLCH) -> Double { view == .chroma ? c.C : c.L }

    /// A colour's place: its hue, and its chroma (past 0.12 on the solid ring) or lightness.
    func point(_ c: OKLCH) -> CGPoint {
        let r = radius * CGFloat(min(max(radial(c), 0), maxRadial) / maxRadial)
        let a = c.h * .pi / 180
        return CGPoint(x: centre.x + r * cos(a), y: centre.y - r * sin(a))
    }

    /// The radial value (chroma, or lightness kept to 0 ... 1) and the hue at a point.
    func values(at p: CGPoint) -> (r: Double, h: Double) {
        let d = Double(hypot(p.x - centre.x, p.y - centre.y) / radius) * maxRadial
        return (view == .light ? min(d, 1) : d, hue(at: p))
    }

    func hue(at p: CGPoint) -> Double {
        Hue.normalised(atan2(centre.y - p.y, p.x - centre.x) * 180 / .pi)
    }

    /// The end of the axis through the centre at a hue, on the solid ring.
    func axisEnd(hue: Double) -> CGPoint {
        let a = hue * .pi / 180
        return CGPoint(x: centre.x + radius * cos(a), y: centre.y - radius * sin(a))
    }

    /// A dot's radius at the drawn map size (236).
    static func dotRadius(weight: Double) -> CGFloat { M.dotBase + M.dotPerWeight * CGFloat(weight) }

    /// The map at this size over the drawn 236: dots grow with it.
    var scale: CGFloat { size / KMetrics.Iterate.mapSize }

    /// Where a label sits: just outside the hue band along the axis at `hue`, in the map's corner, so it never
    /// lies on the band (where the grey text vanished into the band's colour). `anchor` is the label's corner at
    /// that point: the one pointing back to the centre.
    func labelPoint(hue: Double) -> (point: CGPoint, anchor: UnitPoint) {
        let a = hue * .pi / 180
        let r = size / 2 * M.labelRadius
        let p = CGPoint(x: centre.x + r * cos(a), y: centre.y - r * sin(a))
        let anchor = UnitPoint(x: cos(a) >= 0 ? 0 : 1, y: sin(a) >= 0 ? 1 : 0)
        return (p, anchor)
    }

    /// The largest map that fits a card area.
    static func fitting(_ area: CGSize) -> CGFloat { max(0, min(area.width, area.height)).rounded(.down) }
}

/// Dragging a dot on the colour map (Chroma view): the press picks the dot under it (the one drawn on top, else
/// the nearest centre) and keeps where on the dot it was grabbed; moving sets the tone's displayed hue (the angle)
/// and chroma (the distance from the centre). Nothing changes until the pointer has moved, so a click only selects.
struct ColourMapDrag: Hashable, Sendable {
    let id: UUID
    let locked: Bool
    /// From the press to the dot's centre.
    let grab: CGSize
    let start: CGPoint
    private(set) var moved = false
    private(set) var values: (r: Double, h: Double)?

    static func == (a: ColourMapDrag, b: ColourMapDrag) -> Bool {
        a.id == b.id && a.grab == b.grab && a.start == b.start && a.moved == b.moved && a.values?.r == b.values?.r
            && a.values?.h == b.values?.h
    }
    func hash(into h: inout Hasher) { h.combine(id); h.combine(moved) }

    /// Pointer travel before a press becomes a drag.
    static let slop: CGFloat = 2
    /// Extra reach around a dot for the press, in points.
    static let reach: CGFloat = 3

    /// The dot a press at `p` takes, nil when it is on no dot.
    static func begin(at p: CGPoint, dots: [ColourMapDot], locked: Set<UUID>) -> ColourMapDrag? {
        let hits = dots.enumerated().filter { hypot($0.element.centre.x - p.x, $0.element.centre.y - p.y) <= $0.element.radius + reach }
        // Drawn last is on top.
        guard let dot = hits.last?.element else { return nil }
        return ColourMapDrag(id: dot.id, locked: locked.contains(dot.id),
                             grab: CGSize(width: dot.centre.x - p.x, height: dot.centre.y - p.y), start: p)
    }

    /// The pointer is at `p`: the displayed radial value (chroma or lightness, by the geometry's view) and hue the
    /// dot now shows, nil while it has not moved past the slop or when the tone is locked.
    mutating func move(to p: CGPoint, geometry: ColourMapGeometry) -> (r: Double, h: Double)? {
        if !moved, hypot(p.x - start.x, p.y - start.y) < Self.slop { return nil }
        moved = true
        guard !locked else { return nil }
        let v = geometry.values(at: CGPoint(x: p.x + grab.width, y: p.y + grab.height))
        values = v
        return v
    }
}

/// One tone on the map, from the displayed palette (the dials applied).
struct ColourMapDot: Hashable, Sendable, Identifiable {
    let id: UUID
    let centre: CGPoint
    let radius: CGFloat
    let colour: OKLCH

    /// The ring round a dot: unselected, 1.5 px of the foreground at 0.7 just inside its edge; selected, a 2 pt gap
    /// in the card's colour, then a 2 px ring at full opacity. `outset` is the ring's centre line past the dot.
    static func rings(selected: Bool) -> (width: CGFloat, opacity: Double, gap: CGFloat?, outset: CGFloat) {
        typealias M = KMetrics.ColourMap
        return selected
            ? (M.selectedRing, 1, M.selectedGap, M.selectedGap + M.selectedRing / 2)
            : (M.dotRing, M.dotRingOpacity, nil, -M.dotRing / 2)
    }

    static func dots(_ palette: Palette, geometry: ColourMapGeometry) -> [ColourMapDot] {
        palette.displayed.tones.map { t in
            ColourMapDot(id: t.id, centre: geometry.point(t.color),
                         radius: ColourMapGeometry.dotRadius(weight: t.weight) * geometry.scale,
                         colour: t.color)
        }
    }
}

/// Draws the map's fixed parts as one bitmap from KoppsaColor: the hue band (every hue at L 0.76, C 0.13, mapped
/// into sRGB by the engine), the chroma rings, the hue ticks, the axes and the warm axis. Rendered once per size,
/// scale and appearance; the cache hands back the same image object after that.
final class ColourMapRenderer: @unchecked Sendable {
    typealias M = KMetrics.ColourMap

    struct Key: Hashable, Sendable {
        let size: CGFloat
        let scale: CGFloat
        let dark: Bool
        var view: ColourMapGeometry.View = .chroma
    }

    static let shared = ColourMapRenderer()

    /// Wedges of the hue band per full turn (half a degree each).
    static let wedges = 720

    /// Audit 2, I52: the bitmaps kept, the most recently used last. A live resize draws a size per frame; only the
    /// last few are kept (sizes are whole points, `ColourMapGeometry.fitting`).
    static let kept = 6

    private let lock = NSLock()
    private var images: [Key: CGImage] = [:]
    private var order: [Key] = []

    var count: Int { lock.withLock { images.count } }

    /// Nil at a size with no pixels.
    func image(size: CGFloat, scale: CGFloat, scheme: ColorScheme, view: ColourMapGeometry.View = .chroma) -> CGImage? {
        let key = Key(size: size, scale: scale, dark: scheme == .dark, view: view)
        lock.lock()
        defer { lock.unlock() }
        if let image = images[key] {
            order.removeAll { $0 == key }
            order.append(key)
            return image
        }
        guard let image = Self.render(size: size, scale: scale, scheme: scheme, view: view) else { return nil }
        images[key] = image
        order.append(key)
        while order.count > Self.kept { images[order.removeFirst()] = nil }
        return image
    }

    /// The band's colour at a hue, as 0 ... 1 sRGB components.
    static func ringColour(hue: Double) -> (r: Double, g: Double, b: Double) {
        let e = OKLCH(L: M.bandLightness, C: M.bandChroma, h: Hue.normalised(hue)).mapped(to: .sRGB).encoded(in: .sRGB)
        return (min(max(e.r, 0), 1), min(max(e.g, 0), 1), min(max(e.b, 0), 1))
    }

    /// Chroma view: the chroma rings, ticks, axes and the warm axis. Light view: the same band, ticks and axes,
    /// faint guides at L 0.25, 0.5 and 0.75 inside the solid ring (L 1), and no warm axis.
    static func render(size: CGFloat, scale: CGFloat, scheme: ColorScheme, view: ColourMapGeometry.View = .chroma) -> CGImage? {
        let px = Int((size * scale).rounded())
        // A zero or absurd size makes no bitmap context: nothing is drawn rather than trapping.
        guard px > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // y down, in points.
        ctx.translateBy(x: 0, y: CGFloat(px))
        ctx.scaleBy(x: scale, y: -scale)

        func colour(_ token: ColorToken, _ opacity: Double = 1) -> CGColor {
            let c = token.rgba(scheme)
            // Safe: four components in sRGB always make a colour.
            return CGColor(colorSpace: space, components: [CGFloat(c.r) / 255, CGFloat(c.g) / 255, CGFloat(c.b) / 255,
                                                           CGFloat(c.a * opacity)])!
        }
        let g = ColourMapGeometry(size: size)
        let c = g.centre
        func p(_ deg: Double, _ r: CGFloat) -> CGPoint {
            let a = deg * .pi / 180
            return CGPoint(x: c.x + r * cos(a), y: c.y - r * sin(a))
        }

        // The hue band, clipped to its annulus; wedges without antialiasing so no seam shows, in one layer at 0.9.
        let half = size / 2
        let inner = half * M.bandInner, outer = half * M.bandOuter
        ctx.saveGState()
        let annulus = CGMutablePath()
        annulus.addEllipse(in: CGRect(x: c.x - outer, y: c.y - outer, width: 2 * outer, height: 2 * outer))
        annulus.addEllipse(in: CGRect(x: c.x - inner, y: c.y - inner, width: 2 * inner, height: 2 * inner))
        ctx.addPath(annulus)
        ctx.clip(using: .evenOdd)
        ctx.setAlpha(M.bandOpacity)
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        ctx.setShouldAntialias(false)
        let step = 360.0 / Double(wedges)
        let overlap = step * 0.1
        for i in 0..<wedges {
            let mid = Double(i) * step
            let a0 = mid - step / 2 - overlap, a1 = mid + step / 2 + overlap
            let rgb = ringColour(hue: mid)
            ctx.setFillColor(CGColor(colorSpace: space, components: [rgb.r, rgb.g, rgb.b, 1])!)  // Safe: as above.
            ctx.beginPath()
            ctx.move(to: p(a0, inner - 1))
            ctx.addLine(to: p(a0, outer + 1))
            ctx.addLine(to: p(a1, outer + 1))
            ctx.addLine(to: p(a1, inner - 1))
            ctx.closePath()
            ctx.fillPath()
        }
        ctx.endTransparencyLayer()
        ctx.restoreGState()

        ctx.setShouldAntialias(true)
        ctx.setLineWidth(M.line)

        // Chroma rings at 0.03, 0.06, 0.09 (dashed) and 0.12 (solid); in Light view the same quarters are
        // L 0.25, 0.5 and 0.75, drawn fainter, and L 1 is the solid ring.
        for k in 1...M.rings {
            let r = g.radius * CGFloat(k) / CGFloat(M.rings)
            let guide = view == .light && k < M.rings
            ctx.setStrokeColor(guide ? colour(KColor.bgControlToken, M.lightGuideOpacity) : colour(KColor.bgControlToken))
            ctx.setLineDash(phase: 0, lengths: k < M.rings ? M.ringDash : [])
            ctx.strokeEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
        ctx.setLineDash(phase: 0, lengths: [])

        // Hue ticks.
        for i in 0..<(360 / M.tickStep) {
            let major = i % M.majorEvery == 0
            let deg = Double(i * M.tickStep)
            ctx.setStrokeColor(colour(major ? KColor.iterateMapTickMajorToken : KColor.iterateMapTickMinorToken))
            ctx.strokeLineSegments(between: [p(deg, g.radius * (major ? M.tickInnerMajor : M.tickInnerMinor)),
                                             p(deg, g.radius)])
        }

        // Axes.
        ctx.setStrokeColor(colour(KColor.lineToken))
        ctx.strokeLineSegments(between: [p(180, g.radius), p(0, g.radius), p(90, g.radius), p(270, g.radius)])

        // The warm axis (Chroma view only).
        guard view == .chroma else { return ctx.makeImage() }
        ctx.setStrokeColor(colour(KColor.glowFromToken, M.warmOpacity))
        ctx.setLineDash(phase: 0, lengths: M.warmDash)
        ctx.strokeLineSegments(between: [g.axisEnd(hue: M.warmHue + 180), g.axisEnd(hue: M.warmHue)])

        return ctx.makeImage()
    }
}

/// The colour map card on Iterate (screens 13, 45, 56): "Colour map", the Chroma / Light switch, and the map of
/// the displayed tones by hue (the angle) and chroma or lightness (the distance from the centre), each dot sized by
/// its tone's weight. The map takes the largest square the card has below its header. Dragging a dot moves its
/// tone's hue and chroma (Chroma view) or hue and lightness (Light view, chroma kept, within the gamut): previewed
/// while dragging, one change on release; a locked tone stays put. A press selects the tone and keeps Iterate's
/// layout. The view chosen is the window's (PaletteSession.colourMapView).
struct ColourMapCard: View {
    typealias M = KMetrics.ColourMap
    let session: PaletteSession
    let palette: Palette

    @State private var drag: ColourMapDrag?
    /// Audit 2, I79: the cursor this map pushed (the Image door's pick crosshair is pushed and popped the same way).
    @State private var pushed: ColourMapCursor = .none
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: KMetrics.Iterate.mapGap) {
            // Audit 4, A12 (decided): where the title and the switch do not fit side by side (1320 to about 1363 wide,
            // with the full sidebar), the switch moves under the title.
            ViewThatFits(in: .horizontal) {
                HStack {
                    title
                    Spacer(minLength: KMetrics.Space.x8)
                    viewSwitch
                }
                VStack(alignment: .leading, spacing: KMetrics.Space.x8) {
                    title
                    viewSwitch
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            GeometryReader { geo in
                map(size: ColourMapGeometry.fitting(geo.size), view: session.colourMapView)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    private var title: some View {
        Text("Colour map").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary).fixedSize()
    }

    private var viewSwitch: some View {
        KSegmented("Colour map view",
                   selection: Binding(get: { session.colourMapView }, set: { session.colourMapView = $0 }),
                   options: [(ColourMapGeometry.View.chroma, "Chroma"), (.light, "Light")], size: .small)
            .fixedSize()
            .focusEffectDisabled()
    }

    private func map(size: CGFloat, view: ColourMapGeometry.View) -> some View {
        let g = ColourMapGeometry(size: size, view: view)
        let dots = ColourMapDot.dots(palette, geometry: g)
        let locked = Set(palette.tones.filter(\.locked).map(\.id))
        let selected = Set(session.selection)
        return ZStack(alignment: .topLeading) {
            if let image = ColourMapRenderer.shared.image(size: size, scale: displayScale, scheme: scheme, view: view) {
                Image(decorative: image, scale: displayScale)
            }
            Canvas { context, _ in
                // Group 6 (D16): the light foreground in both modes, never a dark outline.
                let foreground = KColor.handleRing
                let card = KColor.bgCardToken.color(scheme)
                for d in dots {
                    let rect = CGRect(x: d.centre.x - d.radius, y: d.centre.y - d.radius, width: 2 * d.radius,
                                      height: 2 * d.radius)
                    let ring = ColourMapDot.rings(selected: selected.contains(d.id))
                    if let gap = ring.gap {
                        // The card's colour between the dot and its selection ring.
                        let o = rect.insetBy(dx: -gap / 2, dy: -gap / 2)
                        context.stroke(Path(ellipseIn: o), with: .color(card), lineWidth: gap)
                    }
                    context.fill(Path(ellipseIn: rect), with: .color(KTrackGradient.colour(d.colour)))
                    let outset = ring.outset
                    context.stroke(Path(ellipseIn: rect.insetBy(dx: -outset, dy: -outset)),
                                   with: .color(foreground.opacity(ring.opacity)), lineWidth: ring.width)
                }
            }
            ForEach(ColourMapLabels.labels(g), id: \.text) { l in label(l.text, at: (l.point, l.anchor)) }
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        // Audit 2, I79: an open hand over a dot, a closed hand while dragging it, not allowed over a locked one.
        .onContinuousHover { phase in
            switch phase {
            case .active(let p):
                setCursor(ColourMapCursor.at(p, dots: dots, locked: locked, dragging: drag.map { $0.locked ? false : true }))
            case .ended:
                if drag == nil { setCursor(.none) }
            }
        }
        .onDisappear { setCursor(.none) }
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { v in
                if drag == nil {
                    guard let d = ColourMapDrag.begin(at: v.startLocation, dots: dots, locked: locked) else { return }
                    drag = d
                    session.select(d.id)
                    setCursor(d.locked ? .notAllowed : .closed)
                }
                guard var d = drag else { return }
                if let value = d.move(to: v.location, geometry: g) { session.previewMap(d.id, value, view: view) }
                drag = d
            }
            .onEnded { v in
                if let d = drag, let value = d.values { session.commitMap(d.id, value, view: view) }
                // Audit 2, I79: a press off every dot clears the selection, as a click on Iterate's empty space does.
                if drag == nil, ColourMapDrag.begin(at: v.startLocation, dots: dots, locked: locked) == nil {
                    session.clickEmptySpace()
                }
                drag = nil
                setCursor(ColourMapCursor.at(v.location, dots: dots, locked: locked, dragging: nil))
            })
        // Audit 4, A29: one element per dot, "Sunrise, hue 42, chroma 0.140", that selects its tone.
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Colour map of the \(dots.count) tones by hue and \(view == .chroma ? "chroma" : "lightness")")
        .accessibilityChildren {
            VStack {
                ForEach(dots) { d in
                    Circle()
                        .accessibilityLabel(Self.spoken(name: toneName(d.id), colour: d.colour, view: view))
                        .accessibilityAddTraits(session.selection.contains(d.id) ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { session.select(d.id) }
                }
            }
        }
    }

    private func toneName(_ id: UUID) -> String {
        palette.tones.first { $0.id == id }.map(session.toneName) ?? "Tone"
    }

    static func spoken(name: String, colour: OKLCH, view: ColourMapGeometry.View) -> String {
        let second = view == .chroma ? "chroma " + NumberFormat.fixed(colour.C, 3) : "lightness " + NumberFormat.fixed(colour.L, 2)
        return "\(name), hue \(Int(colour.h.rounded())), \(second)"
    }

    private func setCursor(_ c: ColourMapCursor) {
        guard c != pushed else { return }
        if pushed != .none { NSCursor.pop() }
        c.cursor?.push()
        pushed = c
    }

    /// A label with its `anchor` corner at `place.point`.
    private func label(_ text: String, at place: (point: CGPoint, anchor: UnitPoint)) -> some View {
        Text(text).textStyle(KType.micro).foregroundStyle(KColor.textSecondary)
            .fixedSize()
            .alignmentGuide(.leading) { d in d.width * place.anchor.x - place.point.x }
            .alignmentGuide(.top) { d in d.height * place.anchor.y - place.point.y }
            .allowsHitTesting(false)
    }
}

/// The map's words: "warm" and "cool" at the ends of the warm axis in Chroma view; "dark" under the centre (L 0)
/// and "light" outside the solid ring (L 1) in Light view. Each sits with its `anchor` corner at `point`.
enum ColourMapLabels {
    struct Label: Hashable, Sendable {
        let text: String
        let point: CGPoint
        let anchor: UnitPoint
    }

    static func labels(_ g: ColourMapGeometry) -> [Label] {
        typealias M = KMetrics.ColourMap
        switch g.view {
        case .chroma:
            let warm = g.labelPoint(hue: M.warmHue), cool = g.labelPoint(hue: M.warmHue + 180)
            return [Label(text: "warm", point: warm.point, anchor: warm.anchor),
                    Label(text: "cool", point: cool.point, anchor: cool.anchor)]
        case .light:
            let light = g.labelPoint(hue: M.warmHue)
            return [Label(text: "dark", point: CGPoint(x: g.centre.x, y: g.centre.y + M.darkLabelOffset * g.scale),
                          anchor: .top),
                    Label(text: "light", point: light.point, anchor: light.anchor)]
        }
    }
}

/// Audit 2, I79: the map's pointer: over a dot an open hand (not allowed on a locked one), a closed hand while a
/// dot is dragged, the arrow elsewhere.
enum ColourMapCursor: Hashable {
    case none, open, closed, notAllowed

    /// `dragging`: nil with no drag; true while an unlocked dot is dragged, false while a locked one is pressed.
    static func at(_ p: CGPoint, dots: [ColourMapDot], locked: Set<UUID>, dragging: Bool?) -> ColourMapCursor {
        if let dragging { return dragging ? .closed : .notAllowed }
        guard let hit = ColourMapDrag.begin(at: p, dots: dots, locked: locked) else { return .none }
        return hit.locked ? .notAllowed : .open
    }

    var cursor: NSCursor? {
        switch self {
        case .none: nil
        case .open: .openHand
        case .closed: .closedHand
        case .notAllowed: .operationNotAllowed
        }
    }
}
