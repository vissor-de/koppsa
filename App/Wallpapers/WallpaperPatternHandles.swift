import KoppsaEngine
import KoppsaWallpaper
import SwiftUI

// K4a: the handles of Rings (79), Stripes (80), Tiles (81), Dots (82) and Flow's pushes (83), on the K3b and K4
// framework. Positions come from the engine's own geometry (doc 10 7.3 to 7.5) through the preview's map.

private typealias M = KMetrics.Wallpaper

/// The next tone after `ref` in the palette's order (the tones that are on), for a split's second half.
@MainActor enum NextTone {
    static func after(_ ref: ToneRef, _ table: ToneTable?) -> ToneRef {
        guard let usable = table?.usable, !usable.isEmpty else { return ref }
        let i = usable.firstIndex { $0.id == ref.tone } ?? -1
        let t = usable[(i + 1) % usable.count]
        return ToneRef(tone: t.id, lightness: t.lab.L)
    }
}

/// A rounded rectangle in working space, drawn on the preview (the map may turn it).
private func roundedRect(center c: WorkingPoint, half h: (x: Double, y: Double), radius r: Double,
                         _ map: WallpaperViewMap) -> Path {
    let r = max(0, min(r, min(h.x, h.y)))
    var path = Path()
    let corners: [(cx: Double, cy: Double, start: Double)] = [
        (c.x + h.x - r, c.y - h.y + r, -90), (c.x + h.x - r, c.y + h.y - r, 0),
        (c.x - h.x + r, c.y + h.y - r, 90), (c.x - h.x + r, c.y - h.y + r, 180),
    ]
    var first = true
    for k in corners {
        for s in 0...6 {
            let a = (k.start + Double(s) * 15) * .pi / 180
            let p = map.view(WorkingPoint(x: k.cx + r * cos(a), y: k.cy + r * sin(a)))
            if first { path.move(to: p); first = false } else { path.addLine(to: p) }
        }
    }
    path.closeSubpath()
    return path
}

// MARK: Rings (doc 10 4.7; screen 79)

/// The centre; the rings' boundaries as faint dashed ellipses; the selected ring's outer boundary solid, with one
/// knob at its major axis end: its distance is the ring's width, its angle the shared rotation (screen 79; the ratio
/// is in the inspector, K4b). A click selects the ring whose colour shows there; ⌥-drag moves that ring's own offset;
/// a double-click splits it.
@MainActor struct RingsHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { false }

    struct Outline {
        let c: WorkingPoint
        let inner: Double
        /// The ring's outer boundary (its stored width past the inner; the last ring's too, though it reaches on).
        let outer: Double
        let x: (x: Double, y: Double)
        let y: (x: Double, y: Double)
        let ratio: Double
        var majorIsX: Bool { ratio >= 1 }
        var major: WorkingPoint { majorIsX ? Geo.add(c, x, outer * ratio) : Geo.add(c, y, outer) }
        var minor: WorkingPoint { majorIsX ? Geo.add(c, y, outer) : Geo.add(c, x, outer * ratio) }
    }

    /// Ring i's first drawn ring, as the kernel places it.
    static func outline(_ p: RingsParams, _ i: Int, seed: UInt64) -> Outline? {
        guard let d = p.drawn(seed: seed).first(where: { $0.ring == i }), let ring = p.rings[safe: i] else { return nil }
        let x = Geo.axis(p.rotation)
        return Outline(c: d.center, inner: d.inner, outer: d.inner + ring.width, x: x, y: (-x.y, x.x),
                       ratio: p.ellipseRatio)
    }

    static func selectedRing(_ ctx: HandleContext) -> Int? {
        if case .ring(let i)? = ctx.primary { return i }
        return nil
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.rings else { return HandleDrawing() }
        var out = HandleDrawing()
        let selected = Self.selectedRing(ctx)
        let drawn = p.drawn(seed: ctx.recipe.seed)
        let first = selected.flatMap { s in drawn.firstIndex { $0.ring == s } }
        for (j, d) in drawn.enumerated().dropLast() where j != first {
            out.guides.append(.init(path: Geo.ellipse(d.center, rx: d.outer * p.ellipseRatio, ry: d.outer,
                                                      rotation: p.rotation, ctx.map), style: .faint))
        }
        if let s = selected, let o = Self.outline(p, s, seed: ctx.recipe.seed) {
            out.guides.append(.init(path: Geo.ellipse(o.c, rx: o.outer * o.ratio, ry: o.outer, rotation: p.rotation, ctx.map),
                                    style: .boundary))
            out.knobs.append(.init(knob: .ellipseMajor, centre: ctx.map.view(o.major), style: .solid))
        }
        out.handles.append(.init(element: .centre, centre: ctx.map.view(p.center), fill: KColor.wallpaperHandleRing,
                                 radius: M.centreHandleRadius, selectedRadius: M.centreHandleRadius))
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard let p = ctx.recipe.rings else { return nil }
        switch e {
        case .centre: return ctx.map.view(p.center)
        case .ring(let i): return Self.outline(p, i, seed: ctx.recipe.seed).map { ctx.map.view($0.major) }
        default: return nil
        }
    }

    /// Knobs and the centre first, then the ring whose colour shows at `p`.
    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit? {
        if let h = HandleHitTest.hit(p, drawing(ctx), ctx) { return h }
        guard let rp = ctx.recipe.rings, CGRect(origin: .zero, size: ctx.map.size).contains(p) else { return nil }
        return .element(.ring(rp.ring(at: ctx.map.working(p), seed: ctx.recipe.seed)))
    }

    /// The centre moves the centre; ⌥ on a ring moves that ring's own offset (within the engine's range).
    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let p = start.rings else { return elements }
        let d = ctx.working(delta)
        for e in elements {
            switch e {
            case .centre: r.editRings { $0.center = Geo.add(p.center, d) }
            case .ring(let i) where ctx.alternate && p.rings.indices.contains(i):
                let o = p.rings[i].offset, range = Ring.offsetRange
                r.editRing(i) {
                    $0.offset = Ring.Offset(dx: min(max(o.dx + d.x, range.lowerBound), range.upperBound),
                                            dy: min(max(o.dy + d.y, range.lowerBound), range.upperBound))
                }
            default: break
            }
        }
        return elements
    }

    /// The knob: the ring's width (the rings outside keep theirs; the curve becomes Custom) and the shared rotation
    /// (⇧ 15°).
    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard let rp = start.rings, let i = Self.selectedRing(ctx), let o = Self.outline(rp, i, seed: start.seed) else { return }
        let v = Geo.sub(ctx.map.working(p), o.c)
        let len = Geo.length(v)
        guard len > 1e-6 else { return }
        switch knob {
        case .ellipseMajor:
            var a = Geo.angle(v)
            if snap { a = HandleHitTest.snapAngle(a) }
            let outer = o.majorIsX ? len / o.ratio : len
            r.editRings {
                $0 = $0.settingWidth(max(outer - o.inner, Ring.widthRange.lowerBound), ofRing: i)
                $0.rotation = Geo.wrap(o.majorIsX ? a : a - 90)
            }
        default: break
        }
    }

    /// Scroll: the ring's width; ⌥ its edge.
    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {
        for case .ring(let i) in elements {
            guard let ring = r.rings?.rings[safe: i] else { continue }
            if softness {
                r.editRing(i) { $0.edge += steps * M.softnessScrollStep }
            } else {
                r.editRings { $0 = $0.settingWidth(max(ring.width + steps * M.ringWidthScrollStep, Ring.widthRange.lowerBound), ofRing: i) }
            }
        }
    }

    /// Double-click: two rings of half the width; the outer half takes the next tone in order.
    func split(_ e: WallpaperElement, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? {
        guard case .ring(let i) = e, var p = r.rings, let ring = p.rings[safe: i],
              p.rings.count < RingsParams.countRange.upperBound else { return nil }
        var outer = ring
        outer.width = ring.width / 2
        outer.tone = NextTone.after(ring.tone, ctx.table)
        p.rings[i].width = ring.width / 2
        p.rings.insert(outer, at: i + 1)
        p.widthCurve = .custom
        r.formParams = .rings(p)
        return .ring(i + 1)
    }

    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String? {
        e == .centre ? "Centre" : nil
    }

    /// "width 70 pt" (screen 79).
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard let p = recipe.rings else { return "" }
        switch e {
        case .ring(let i): return "width \(Geo.points(p.rings[safe: i]?.width ?? 0)) pt"
        case .centre: return "\(Int((p.center.x * 100).rounded()))% · \(Int((p.center.y * 100).rounded()))%"
        default: return ""
        }
    }
}

// MARK: Stripes (doc 10 4.8; screen 80)

/// Each divider between two stripes a draggable line (the active one light, with a grip; the selected stripe's
/// other edge faint and dashed); a click selects the stripe there, a double-click splits it. The angle is set in the
/// inspector (screen 80 draws no angle line; K4b).
@MainActor struct StripesHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { false }

    static let centre = WorkingPoint(x: 0.5, y: 0.5)

    /// The divider after stripe i as a line across the preview (bend included).
    static func divider(_ p: StripesParams, _ i: Int, _ map: WallpaperViewMap) -> Path {
        guard let b = p.boundaries[safe: i] else { return Path() }
        var path = Path()
        for k in 0...96 {
            let along = -1.0 + 2.0 * Double(k) / 96
            let q = map.view(p.point(across: b, along: along))
            if k == 0 { path.move(to: q) } else { path.addLine(to: q) }
        }
        return path
    }

    /// The divider under `p`, nearest first.
    static func dividerHit(_ p: CGPoint, _ ctx: HandleContext) -> Int? {
        guard let sp = ctx.recipe.stripes else { return nil }
        let near = sp.boundaries.indices.map { ($0, Geo.distance(p, to: divider(sp, $0, ctx.map))) }
            .filter { $0.1 <= M.lineHit + M.hitSlop }
        return near.min { $0.1 < $1.1 }?.0
    }

    static func activeDivider(_ ctx: HandleContext) -> Int? {
        if case .divider(let i)? = ctx.activeKnob { return i }
        return ctx.hover.flatMap { dividerHit($0, ctx) }
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.stripes else { return HandleDrawing() }
        var out = HandleDrawing()
        let active = Self.activeDivider(ctx)
        if case .stripe(let s)? = ctx.primary {
            for i in [s - 1, s] where p.boundaries.indices.contains(i) && i != active {
                out.guides.append(.init(path: Self.divider(p, i, ctx.map), style: .divider))
            }
        }
        if let i = active, let b = p.boundaries[safe: i] {
            out.guides.append(.init(path: Self.divider(p, i, ctx.map), style: .axis))
            out.knobs.append(.init(knob: .divider(i), centre: ctx.map.view(p.point(across: b, along: 0)), style: .solid))
        }
        return out
    }

    /// A stripe's middle on the angle line.
    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .stripe(let i) = e, let p = ctx.recipe.stripes, p.stripes.indices.contains(i) else { return nil }
        let b = [0] + p.boundaries + [1]
        return ctx.map.view(p.point(across: (b[i] + b[i + 1]) / 2, along: 0))
    }

    /// A divider, then the stripe whose colour shows at `p`.
    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit? {
        guard let sp = ctx.recipe.stripes else { return nil }
        if let i = Self.dividerHit(p, ctx) { return .knob(.divider(i)) }
        guard CGRect(origin: .zero, size: ctx.map.size).contains(p) else { return nil }
        return .element(.stripe(sp.stripe(at: ctx.map.working(p))))
    }

    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] { elements }

    /// A divider moves width between its two stripes, their sum kept.
    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard let sp = start.stripes else { return }
        switch knob {
        case .divider(let i):
            r.editStripes { $0 = Self.movingDivider(i, to: sp.across(ctx.map.working(p)), in: sp) }
        default: break
        }
    }

    /// Divider i at `s` (0...1 across): stripe i and i + 1 share their total; Custom.
    static func movingDivider(_ i: Int, to s: Double, in p: StripesParams) -> StripesParams {
        let b = p.boundaries
        guard b.indices.contains(i) else { return p }
        let total = p.stripes.reduce(0) { $0 + $1.width }
        let lo = i > 0 ? b[i - 1] : 0, hi = i + 1 < b.count ? b[i + 1] : 1
        let least = Stripe.widthRange.lowerBound / total * 1.001
        let at = min(max(s, lo + least), hi - least)
        var out = p
        let pair = p.stripes[i].width + p.stripes[i + 1].width
        out.stripes[i].width = (at - lo) * total
        out.stripes[i + 1].width = pair - out.stripes[i].width
        out.widthMode = .custom
        return out
    }

    /// Scroll: the stripe's width (5% a step); ⌥ its softness (0.5 pt a step).
    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {
        for case .stripe(let i) in elements {
            guard let s = r.stripes?.stripes[safe: i] else { continue }
            if softness {
                r.editStripes { if $0.stripes.indices.contains(i) { $0.stripes[i].softness = s.softness + steps * M.stripeSoftnessScrollStep } }
            } else {
                r.editStripes { $0 = $0.settingWidth(s.width * (1 + steps * M.stripeWidthScrollStep), ofStripe: i) }
            }
        }
    }

    /// Double-click: two halves; the second takes the next tone in order.
    func split(_ e: WallpaperElement, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? {
        guard case .stripe(let i) = e, var p = r.stripes, let s = p.stripes[safe: i],
              p.stripes.count < StripesParams.countRange.upperBound else { return nil }
        var second = s
        second.width = s.width / 2
        second.tone = NextTone.after(s.tone, ctx.table)
        p.stripes[i].width = s.width / 2
        p.stripes.insert(second, at: i + 1)
        p.widthMode = .custom
        r.formParams = .stripes(p)
        return .stripe(i + 1)
    }

    /// A stripe's width in pt (at 1440): its share of the extent.
    static func points(_ p: StripesParams, _ i: Int) -> Int {
        let total = p.stripes.reduce(0) { $0 + $1.width }
        guard let s = p.stripes[safe: i], total > 0 else { return 0 }
        return Geo.points(s.width / total * p.extent)
    }

    /// "width 14%": the stripe's share of the extent (screen 80).
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard case .stripe(let i) = e, let p = recipe.stripes else { return "" }
        return "width \(Self.percent(p, i))%"
    }

    /// A stripe's share of all the stripes, in whole percent.
    static func percent(_ p: StripesParams, _ i: Int) -> Int {
        let total = p.stripes.reduce(0) { $0 + $1.width }
        guard let s = p.stripes[safe: i], total > 0 else { return 0 }
        return Int((s.width / total * 100).rounded())
    }
}

// MARK: Tiles (doc 10 4.9; screen 81)

/// The tile under the pointer outlined; a click selects a tile, a drag a range, ⌘-click adds or removes one; the
/// selection outlined in light (one outline round a whole range); hidden tiles dashed while the handles show.
@MainActor struct TilesHandles: FormHandles {
    var allowsMany: Bool { true }
    var allowsAdding: Bool { false }

    static func tile(at p: CGPoint, _ ctx: HandleContext, clamped: Bool = false) -> Int? {
        guard let tp = ctx.recipe.tiles else { return nil }
        let w = ctx.map.working(p)
        var c = Int(floor(w.x * Double(tp.columns))), r = Int(floor(w.y * Double(tp.rows)))
        if clamped {
            c = min(max(c, 0), tp.columns - 1)
            r = min(max(r, 0), tp.rows - 1)
        }
        guard c >= 0, r >= 0, c < tp.columns, r < tp.rows else { return nil }
        return r * tp.columns + c
    }

    /// Tile k's outline, `outset` view points outside it.
    static func outline(_ p: TilesParams, _ k: Int, seed: UInt64, _ ctx: HandleContext, outset: CGFloat) -> Path {
        let s = p.shape(of: p.tileIndex(k), seed: seed)
        let o = Double(outset) / Double(max(ctx.viewLength(1), 1e-6))
        return roundedRect(center: s.center, half: (s.half.x + o, s.half.y + o), radius: s.radius + o, ctx.map)
    }

    /// The selection's columns and rows when it is a whole rectangle.
    static func block(_ selection: [WallpaperElement], _ p: TilesParams) -> (c0: Int, r0: Int, c1: Int, r1: Int)? {
        let ks = Set(selection.compactMap { e -> Int? in if case .tile(let k) = e { k } else { nil } })
        guard !ks.isEmpty else { return nil }
        let cols = ks.map { $0 % p.columns }, rows = ks.map { $0 / p.columns }
        // Safe: ks is not empty.
        let b = (c0: cols.min()!, r0: rows.min()!, c1: cols.max()!, r1: rows.max()!)
        return (b.c1 - b.c0 + 1) * (b.r1 - b.r0 + 1) == ks.count ? b : nil
    }

    /// A whole range's outline: its cells less half the gap, outset like a tile's, rounded as screen 81.
    static func blockOutline(_ b: (c0: Int, r0: Int, c1: Int, r1: Int), _ p: TilesParams, _ ctx: HandleContext) -> Path {
        let cell = (x: 1 / Double(p.columns), y: 1 / Double(p.rows)), g = p.gap / 1440 / 2
        let unit = 1 / Double(max(ctx.viewLength(1), 1e-6))
        let o = Double(M.tileOutlineOutset) * unit
        let x0 = Double(b.c0) * cell.x + g - o, x1 = Double(b.c1 + 1) * cell.x - g + o
        let y0 = Double(b.r0) * cell.y + g - o, y1 = Double(b.r1 + 1) * cell.y - g + o
        return roundedRect(center: WorkingPoint(x: (x0 + x1) / 2, y: (y0 + y1) / 2), half: ((x1 - x0) / 2, (y1 - y0) / 2),
                           radius: Double(M.tileRangeRadius) * unit, ctx.map)
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.tiles else { return HandleDrawing() }
        var out = HandleDrawing()
        let seed = ctx.recipe.seed
        for (index, o) in p.overrides where o.hidden {
            out.guides.append(.init(path: Self.outline(p, p.tileNumber(index), seed: seed, ctx, outset: 0), style: .faint))
        }
        let selected = Set(ctx.selection)
        if let hover = ctx.hover, let k = Self.tile(at: hover, ctx), !selected.contains(.tile(k)) {
            out.guides.append(.init(path: Self.outline(p, k, seed: seed, ctx, outset: M.tileOutlineOutset), style: .axis))
        }
        if let b = Self.block(ctx.selection, p), ctx.selection.count > 1 {
            out.guides.append(.init(path: Self.blockOutline(b, p, ctx), style: .selection))
        } else {
            for case .tile(let k) in ctx.selection {
                out.guides.append(.init(path: Self.outline(p, k, seed: seed, ctx, outset: M.tileOutlineOutset),
                                        style: .selection))
            }
        }
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .tile(let k) = e, let p = ctx.recipe.tiles, k >= 0, k < p.columns * p.rows else { return nil }
        return ctx.map.view(p.shape(of: p.tileIndex(k), seed: ctx.recipe.seed).center)
    }

    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit? {
        Self.tile(at: p, ctx).map { .element(.tile($0)) }
    }

    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] { elements }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {}

    /// Every tile between the one pressed and the one under `p`; the pressed one first, the far corner last (the
    /// arrows extend from there).
    func range(from e: WallpaperElement, to p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? {
        guard case .tile(let a) = e, let tp = ctx.recipe.tiles, let b = Self.tile(at: p, ctx, clamped: true) else { return nil }
        return Self.range(a, b, columns: tp.columns)
    }

    static func range(_ a: Int, _ b: Int, columns: Int) -> [WallpaperElement] {
        let c0 = min(a % columns, b % columns), c1 = max(a % columns, b % columns)
        let r0 = min(a / columns, b / columns), r1 = max(a / columns, b / columns)
        var all = [Int]()
        for r in r0...r1 { for c in c0...c1 { all.append(r * columns + c) } }
        let middle = all.filter { $0 != a && $0 != b }
        return ([a] + middle + (a == b ? [] : [b])).map { .tile($0) }
    }

    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? { nil }

    /// ⌫ hides the tiles (an override); hidden tiles stay selectable.
    func canRemove(_ elements: [WallpaperElement], _ recipe: WallpaperRecipe) -> Bool {
        guard let p = recipe.tiles else { return false }
        return elements.contains { e in
            guard case .tile(let k) = e else { return false }
            return p.overrides[p.tileIndex(k)]?.hidden != true
        }
    }

    func remove(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> Bool {
        guard canRemove(elements, r) else { return false }
        for case .tile(let k) in elements { r.editTile(k) { $0.hidden = true } }
        return true
    }

    /// The chip names the selection as a whole, above its top left (screen 81).
    func chip(_ ctx: HandleContext) -> (element: WallpaperElement, at: CGPoint)? {
        guard let p = ctx.recipe.tiles, let e = ctx.primary else { return nil }
        let paths = ctx.selection.compactMap { e -> CGRect? in
            guard case .tile(let k) = e else { return nil }
            return Self.outline(p, k, seed: ctx.recipe.seed, ctx, outset: M.tileOutlineOutset).boundingRect
        }
        guard let box = paths.dropFirst().reduce(paths.first, { $0?.union($1) }) else { return nil }
        return (e, CGPoint(x: box.minX - M.chipOffsetX, y: box.minY - M.tileChipAbove - M.chipOffsetY))
    }

    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String? { "" }

    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String { "" }

    static func count(_ n: Int) -> String { n == 1 ? "1 tile" : "\(n) tiles" }

    /// The chip: "6 tiles selected", "1 tile selected" (screen 81).
    static func chipCount(_ n: Int) -> String { count(n) + " selected" }
}

// MARK: Dots (doc 10 4.10; screen 82)

/// The hidden gradient as Linear's line (screen 82): a light line from start to end with the stops on it as chips,
/// dragged along it (the stops bar stays too); the start and end are light dots 14 pt past the line's ends, as
/// Linear's knobs (K4a), so the end stops stay free to grab. Dragging an end moves it (⇧ holds the line to 15°).
@MainActor struct DotsHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { true }
    var snapsItself: Bool { true }

    static func point(_ p: DotsParams, _ t: Double) -> WorkingPoint {
        WorkingPoint(x: p.start.x + (p.end.x - p.start.x) * t, y: p.start.y + (p.end.y - p.start.y) * t)
    }

    /// The start and end dots: a reach past the line's ends, along it.
    static func ends(_ p: DotsParams, _ ctx: HandleContext) -> (start: CGPoint, end: CGPoint) {
        let a = ctx.map.view(p.start), b = ctx.map.view(p.end)
        let l = max(hypot(b.x - a.x, b.y - a.y), 1e-9), r = M.lineKnobReach
        let u = CGVector(dx: (b.x - a.x) / l, dy: (b.y - a.y) / l)
        return (CGPoint(x: a.x - u.dx * r, y: a.y - u.dy * r), CGPoint(x: b.x + u.dx * r, y: b.y + u.dy * r))
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.dots else { return HandleDrawing() }
        var out = HandleDrawing()
        // Screen 82 after phase K: the line runs out to the end dots, 14 pt past start and end.
        let e = Self.ends(p, ctx)
        out.guides.append(.init(path: Geo.line(e.start, e.end), style: .axis))
        // The ends look like Linear's knobs: a light dot (the ring adds its width).
        let r = M.spreadKnob - M.handleRing / 2
        for (element, c) in [(WallpaperElement.start, e.start), (.end, e.end)] {
            out.handles.append(.init(element: element, centre: c, fill: KColor.wallpaperHandleRing, radius: r,
                                     selectedRadius: r))
        }
        let selected = Set(ctx.selection)
        let order = p.stops.indices.sorted { (selected.contains(.stop($0)) ? 1 : 0) < (selected.contains(.stop($1)) ? 1 : 0) }
        for i in order {
            out.handles.append(.init(element: .stop(i), centre: ctx.map.view(Self.point(p, p.stops[i].position)),
                                     fill: ctx.colour(p.stops[i].tone), radius: M.stopHandleRadius,
                                     selectedRadius: M.stopHandleSelectedRadius))
        }
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard let p = ctx.recipe.dots else { return nil }
        switch e {
        case .start: return Self.ends(p, ctx).start
        case .end: return Self.ends(p, ctx).end
        case .stop(let i): return p.stops[safe: i].map { ctx.map.view(Self.point(p, $0.position)) }
        default: return nil
        }
    }

    /// An end moves with the pointer (⇧ holds the line's angle to 15° steps, its length as dragged); a stop moves
    /// along the line by the part of the drag that runs along it.
    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let p = start.dots else { return elements }
        if case .stop(let i)? = elements.last, let s = p.stops[safe: i] {
            let a = ctx.map.view(p.start), b = ctx.map.view(p.end)
            let v = CGVector(dx: b.x - a.x, dy: b.y - a.y), l2 = max(v.dx * v.dx + v.dy * v.dy, 1e-9)
            let along = (delta.dx * v.dx + delta.dy * v.dy) / l2
            let landed = WallpaperSequence.moveStop(i, to: s.position + along, in: &r)
            return [.stop(landed)]
        }
        for e in elements where e == .start || e == .end {
            let moving = e == .start ? p.start : p.end, other = e == .start ? p.end : p.start
            let from = ctx.map.view(moving), anchor = ctx.map.view(other)
            var to = CGPoint(x: from.x + delta.dx, y: from.y + delta.dy)
            if ctx.snap {
                let v = CGVector(dx: to.x - anchor.x, dy: to.y - anchor.y), l = hypot(v.dx, v.dy)
                let a = HandleHitTest.snapAngle(atan2(v.dy, v.dx) * 180 / .pi) * .pi / 180
                to = CGPoint(x: anchor.x + l * cos(a), y: anchor.y + l * sin(a))
            }
            let w = ctx.map.working(to)
            r.editDots { if e == .start { $0.start = w } else { $0.end = w } }
        }
        return elements
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {}

    /// A double-click on the line adds a stop there, as Linear.
    func add(at p: CGPoint, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? {
        guard let dp = r.dots else { return nil }
        let (d, t) = HandleHitTest.distance(p, ctx.map.view(dp.start), ctx.map.view(dp.end))
        guard d <= M.lineHit + M.hitSlop else { return nil }
        return WallpaperSequence.addStop(at: t, in: &r).map { .stop($0) }
    }

    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? { nil }

    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String? {
        switch e {
        case .start: "Start"
        case .end: "End"
        default: nil
        }
    }

    /// Ends: the gradient's length in pt. Stops: "70% · dot 8 pt", the dot's size there (screen 82).
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard let p = recipe.dots else { return "" }
        switch e {
        case .start, .end: return "\(Self.length(p)) pt"
        case .stop(let i):
            guard let s = p.stops[safe: i] else { return "" }
            return "\(Int((s.position * 100).rounded()))% · dot \(Self.dotSize(p, at: s.position)) pt"
        default: return ""
        }
    }

    static func length(_ p: DotsParams) -> Int { Geo.points(hypot(p.end.x - p.start.x, p.end.y - p.start.y)) }

    /// The dot's size at `t` along the gradient, in pt, as the kernel draws it (Tone alone keeps the largest).
    static func dotSize(_ p: DotsParams, at t: Double) -> Int {
        let size = p.drive == .tone ? p.sizeMax : p.sizeMin + (p.sizeMax - p.sizeMin) * min(max(t, 0), 1)
        return Int(size.rounded())
    }
}

// MARK: Flow (doc 10 4.11; screen 83)

/// The pushes as faint stroke lines (the selected one light); a click on one selects it, ⌫ deletes it. Painting is
/// the overlay's brush (WallpaperEditorModel's stroke).
@MainActor struct FlowHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { false }

    static func path(_ push: FlowPush, _ map: WallpaperViewMap) -> Path {
        var path = Path()
        for (k, w) in push.points.enumerated() {
            if k == 0 { path.move(to: map.view(w)) } else { path.addLine(to: map.view(w)) }
        }
        return path
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.flow else { return HandleDrawing() }
        var out = HandleDrawing()
        for (i, push) in p.pushes.enumerated() {
            out.guides.append(.init(path: Self.path(push, ctx.map), style: ctx.selection.contains(.push(i)) ? .pushSelected : .push))
        }
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .push(let i) = e, let last = ctx.recipe.flow?.pushes[safe: i]?.points.last else { return nil }
        return ctx.map.view(last)
    }

    /// The newest push whose line is under `p`.
    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit? {
        guard let fp = ctx.recipe.flow else { return nil }
        for i in fp.pushes.indices.reversed() where Geo.distance(p, to: Self.path(fp.pushes[i], ctx.map)) <= M.lineHit + M.hitSlop {
            return .element(.push(i))
        }
        return nil
    }

    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] { elements }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {}

    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? { nil }

    func canRemove(_ elements: [WallpaperElement], _ recipe: WallpaperRecipe) -> Bool {
        elements.contains { if case .push = $0 { true } else { false } }
    }

    func remove(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> Bool {
        let drop = Set(elements.compactMap { e -> Int? in if case .push(let i) = e { i } else { nil } })
        guard !drop.isEmpty else { return false }
        r.editFlow { $0.pushes = $0.pushes.enumerated().filter { !drop.contains($0.offset) }.map(\.element) }
        return true
    }

    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String? { "Push" }

    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard case .push(let i) = e else { return "" }
        return "stroke \(i + 1)"
    }
}
