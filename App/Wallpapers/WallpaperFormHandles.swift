import KoppsaEngine
import KoppsaWallpaper
import SwiftUI

// K4: the handles of Linear (74), Radial (75), Conic (76), Aurora (77) and Bands (78), on the K3b framework. Every
// position comes from the engine's own geometry (doc 10 7.1 to 7.3), through the preview's map, so a handle sits on
// what the image draws, whatever the rotation and zoom.

private typealias M = KMetrics.Wallpaper

/// Working-space helpers shared by the forms.
enum Geo {
    static func add(_ p: WorkingPoint, _ v: (x: Double, y: Double), _ k: Double = 1) -> WorkingPoint {
        WorkingPoint(x: p.x + v.x * k, y: p.y + v.y * k)
    }

    static func sub(_ a: WorkingPoint, _ b: WorkingPoint) -> (x: Double, y: Double) { (a.x - b.x, a.y - b.y) }

    static func length(_ v: (x: Double, y: Double)) -> Double { hypot(v.x, v.y) }

    static func dot(_ a: (x: Double, y: Double), _ b: (x: Double, y: Double)) -> Double { a.x * b.x + a.y * b.y }

    /// A unit vector at `degrees`, clockwise from across (y runs down).
    static func axis(_ degrees: Double) -> (x: Double, y: Double) {
        let a = degrees * .pi / 180
        return (cos(a), sin(a))
    }

    /// CSS angles (0 up, clockwise) as a unit vector, and back.
    static func css(_ degrees: Double) -> (x: Double, y: Double) {
        let a = degrees * .pi / 180
        return (sin(a), -cos(a))
    }

    static func cssAngle(_ v: (x: Double, y: Double)) -> Double { atan2(v.x, -v.y) * 180 / .pi }

    static func angle(_ v: (x: Double, y: Double)) -> Double { atan2(v.y, v.x) * 180 / .pi }

    static func wrap(_ a: Double) -> Double {
        let r = a.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    /// An ellipse in working space (centre, semi-axes along `x` and the perpendicular), as a preview path.
    static func ellipse(_ c: WorkingPoint, rx: Double, ry: Double, rotation: Double, _ map: WallpaperViewMap) -> Path {
        let x = axis(rotation), y = (x: -x.y, y: x.x)
        var path = Path()
        let n = 96
        for k in 0...n {
            let t = Double(k) / Double(n) * 2 * .pi
            let w = WorkingPoint(x: c.x + rx * cos(t) * x.x + ry * sin(t) * y.x,
                                 y: c.y + rx * cos(t) * x.y + ry * sin(t) * y.y)
            if k == 0 { path.move(to: map.view(w)) } else { path.addLine(to: map.view(w)) }
        }
        path.closeSubpath()
        return path
    }

    /// The nearest distance from `p` to a path's points (sampled outlines).
    static func distance(_ p: CGPoint, to path: Path) -> CGFloat {
        var best = CGFloat.infinity
        var last: CGPoint?
        path.forEach { e in
            switch e {
            case .move(let q): last = q
            case .line(let q):
                if let a = last { best = min(best, HandleHitTest.distance(p, a, q).0) }
                last = q
            default: break
            }
        }
        return best
    }

    static func line(_ a: CGPoint, _ b: CGPoint) -> Path {
        var p = Path()
        p.move(to: a)
        p.addLine(to: b)
        return p
    }

    static func points(_ v: Double) -> Int { Int((v * M.referencePoints).rounded()) }
}

// MARK: Linear (doc 10 4.1; screen 74)

/// A line from a start knob to an end knob (angle and length; ⇧ snaps the angle to 15°), the stops as chips on it
/// that drag along it; a double-click on the line adds a stop there.
@MainActor struct LinearHandles: FormHandles {
    // The end knobs sit 14 pt past the line's ends (K4a), so the first and last stops can be grabbed.
    var allowsMany: Bool { false }
    var allowsAdding: Bool { true }

    /// The line in working space as the kernel runs it: through the centre along the angle, its length spanning
    /// length x (|sin| + |cos|) (doc 10 7.1).
    static func line(_ p: LinearParams) -> (dir: (x: Double, y: Double), length: Double) {
        let a = p.angle * .pi / 180
        return (Geo.css(p.angle), p.length * (abs(sin(a)) + abs(cos(a))))
    }

    static func point(_ p: LinearParams, _ t: Double) -> WorkingPoint {
        let l = line(p)
        return Geo.add(WorkingPoint(x: 0.5, y: 0.5), l.dir, l.length * (t - 0.5))
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.linear else { return HandleDrawing() }
        var out = HandleDrawing(knobsOnTop: true)
        // Screen 74 after phase K: the line runs out to the knobs, 14 pt past its ends.
        let k = Self.knobs(p, ctx)
        out.guides.append(.init(path: Geo.line(k.start, k.end), style: .axis))
        let selected = Set(ctx.selection)
        let order = p.stops.indices.sorted { (selected.contains(.stop($0)) ? 1 : 0) < (selected.contains(.stop($1)) ? 1 : 0) }
        for i in order {
            out.handles.append(.init(element: .stop(i), centre: ctx.map.view(Self.point(p, p.stops[i].position)),
                                     fill: ctx.colour(p.stops[i].tone), radius: M.stopHandleRadius,
                                     selectedRadius: M.stopHandleSelectedRadius))
        }
        out.knobs.append(.init(knob: .lineEnd(sign: -1), centre: k.start, style: .solid))
        out.knobs.append(.init(knob: .lineEnd(sign: 1), centre: k.end, style: .solid))
        return out
    }

    /// The pointer for a knob at `knob` grabbed at `ctx.grab`: the knob moves by the drag, from where it is (a knob
    /// shown on the preview's edge is off it). Without a grab, the pointer itself.
    static func following(_ p: CGPoint, knob: CGPoint, _ ctx: HandleContext) -> CGPoint {
        guard let grab = ctx.grab else { return p }
        let shown = CGPoint(x: min(max(knob.x, 0), ctx.map.size.width), y: min(max(knob.y, 0), ctx.map.size.height))
        // Only a knob grabbed on its edge dot follows; one on the preview goes to the pointer as before.
        guard shown != knob, HandleHitTest.dist(shown, grab) <= M.spreadKnob + M.hitSlop else { return p }
        return CGPoint(x: knob.x + p.x - grab.x, y: knob.y + p.y - grab.y)
    }

    /// The end knobs, 14 pt past the line's ends along it (K4a), so the end stops are free to grab.
    static func knobs(_ p: LinearParams, _ ctx: HandleContext) -> (start: CGPoint, end: CGPoint) {
        let a = ctx.map.view(point(p, 0)), b = ctx.map.view(point(p, 1))
        let d = line(p).dir, u = ctx.viewDirection(d.x, d.y), r = M.lineKnobReach
        return (CGPoint(x: a.x - u.dx * r, y: a.y - u.dy * r), CGPoint(x: b.x + u.dx * r, y: b.y + u.dy * r))
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .stop(let i) = e, let p = ctx.recipe.linear, let s = p.stops[safe: i] else { return nil }
        return ctx.map.view(Self.point(p, s.position))
    }

    /// A stop moves along the line by the part of the drag that runs along it.
    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let p = start.linear, case .stop(let i)? = elements.last, let s = p.stops[safe: i] else { return elements }
        let l = Self.line(p)
        let along = Geo.dot(ctx.working(delta), l.dir)
        let landed = WallpaperSequence.moveStop(i, to: s.position + along / max(l.length, 1e-9), in: &r)
        return [.stop(landed)]
    }

    /// An end knob: the angle points at it from the centre (or away, for the start), the length reaches it.
    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard case .lineEnd(let sign) = knob, let lp = start.linear else { return }
        // Grabbed on the preview's edge, the knob follows the pointer from its own place.
        let p = Self.following(p, knob: sign < 0 ? Self.knobs(lp, ctx).start : Self.knobs(lp, ctx).end, ctx)
        // The knob sits a reach past the end: the end is that much short of the pointer, toward the centre.
        let c = ctx.map.view(WorkingPoint(x: 0.5, y: 0.5))
        let dv = CGVector(dx: p.x - c.x, dy: p.y - c.y), dl = hypot(dv.dx, dv.dy)
        guard dl > 1e-6 else { return }
        let reach = min(M.lineKnobReach, dl - 1e-3)
        let w = ctx.map.working(CGPoint(x: p.x - dv.dx / dl * reach, y: p.y - dv.dy / dl * reach))
        var v = Geo.sub(w, WorkingPoint(x: 0.5, y: 0.5))
        if sign < 0 { v = (-v.x, -v.y) }
        guard Geo.length(v) > 1e-6 else { return }
        var angle = Geo.cssAngle(v)
        if snap { angle = HandleHitTest.snapAngle(angle) }
        let a = angle * .pi / 180
        let length = 2 * Geo.length(v) / (abs(sin(a)) + abs(cos(a)))
        r.editLinear {
            $0.angle = Geo.wrap(angle)
            $0.length = length
        }
    }

    func add(at p: CGPoint, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? {
        guard let lp = r.linear else { return nil }
        let a = ctx.map.view(Self.point(lp, 0)), b = ctx.map.view(Self.point(lp, 1))
        let (d, t) = HandleHitTest.distance(p, a, b)
        guard d <= M.lineHit + M.hitSlop else { return nil }
        return WallpaperSequence.addStop(at: t, in: &r).map { .stop($0) }
    }

    /// Scroll over a stop changes nothing (doc 10 4.1 has no size on a stop).
    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? { nil }

    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard case .stop(let i) = e, let s = recipe.stops[safe: i] else { return "" }
        return "\(Int((s.position * 100).rounded()))%"
    }
}

// MARK: Radial (doc 10 4.2; screen 75)

/// The centre; the dashed ellipse with a solid knob at its major axis end (radius and rotation) and a hollow one at
/// its minor axis end (ratio); the focal point, in the first stop's tone, joined to the centre by a dashed line.
@MainActor struct RadialHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { false }

    struct Shape {
        let c: WorkingPoint
        let x: (x: Double, y: Double)
        let y: (x: Double, y: Double)
        let rx: Double
        let ry: Double
        var majorIsX: Bool { rx >= ry }
        var major: WorkingPoint { majorIsX ? Geo.add(c, x, rx) : Geo.add(c, y, ry) }
        var minor: WorkingPoint { majorIsX ? Geo.add(c, y, ry) : Geo.add(c, x, rx) }
    }

    /// The ellipse as the kernel maps it: rx = radius x ratio across its own x axis, ry = radius, turned clockwise.
    static func shape(_ p: RadialParams) -> Shape {
        let x = Geo.axis(p.rotation)
        return Shape(c: p.center, x: x, y: (-x.y, x.x), rx: p.radius * p.ellipseRatio, ry: p.radius)
    }

    /// The focal point: focal distance x (cos, sin) of the focal angle in the ellipse's unit circle.
    static func focal(_ p: RadialParams) -> WorkingPoint {
        let s = shape(p), a = p.focalAngle * .pi / 180
        let f = (x: p.focalDistance * cos(a), y: p.focalDistance * sin(a))
        return WorkingPoint(x: s.c.x + s.rx * f.x * s.x.x + s.ry * f.y * s.y.x,
                            y: s.c.y + s.rx * f.x * s.x.y + s.ry * f.y * s.y.y)
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.radial else { return HandleDrawing() }
        let s = Self.shape(p), map = ctx.map
        var out = HandleDrawing()
        out.guides.append(.init(path: Geo.ellipse(s.c, rx: s.rx, ry: s.ry, rotation: p.rotation, map), style: .dashed))
        let c = map.view(s.c), f = map.view(Self.focal(p))
        out.guides.append(.init(path: Geo.line(c, f), style: .outline))
        out.knobs.append(.init(knob: .ellipseMajor, centre: map.view(s.major), style: .solid))
        out.knobs.append(.init(knob: .ellipseMinor, centre: map.view(s.minor), style: .hollow))
        let light = KColor.wallpaperHandleRing
        let centre = HandleDrawing.Handle(element: .centre, centre: c, fill: light, radius: M.centreHandleRadius,
                                          selectedRadius: M.centreHandleRadius)
        let focal = HandleDrawing.Handle(element: .focal, centre: f,
                                         fill: p.stops.first.map { ctx.colour($0.tone) } ?? KColor.well,
                                         radius: M.focalHandleRadius, selectedRadius: M.focalHandleRadius,
                                         halo: (light, M.focalHalo))
        out.handles = ctx.selection.contains(.centre) ? [focal, centre] : [centre, focal]
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard let p = ctx.recipe.radial else { return nil }
        switch e {
        case .centre: return ctx.map.view(p.center)
        case .focal: return ctx.map.view(Self.focal(p))
        default: return nil
        }
    }

    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let p = start.radial else { return elements }
        let d = ctx.working(delta)
        for e in elements {
            switch e {
            case .centre: r.editRadial { $0.center = Geo.add(p.center, d) }
            case .focal:
                let target = Geo.add(Self.focal(p), d)
                r.editRadial { $0 = Self.setting(focal: target, in: p) }
            default: break
            }
        }
        return elements
    }

    /// The focal point moved to `w`: its distance (at most 0.95 of the radius) and angle in the ellipse's own axes.
    static func setting(focal w: WorkingPoint, in p: RadialParams) -> RadialParams {
        let s = shape(p), v = Geo.sub(w, s.c)
        let q = (x: Geo.dot(v, s.x) / max(s.rx, 1e-9), y: Geo.dot(v, s.y) / max(s.ry, 1e-9))
        var out = p
        out.focalDistance = min(Geo.length(q), WallpaperRange.focalDistance.upperBound)
        if Geo.length(q) > 1e-9 { out.focalAngle = Geo.wrap(atan2(q.y, q.x) * 180 / .pi) }
        return out
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard let rp = start.radial else { return }
        let s = Self.shape(rp)
        let v = Geo.sub(ctx.map.working(p), s.c)
        let len = Geo.length(v)
        guard len > 1e-6 else { return }
        switch knob {
        case .ellipseMajor:
            // Radius and rotation together: the major axis reaches the knob.
            var a = Geo.angle(v)
            if snap { a = HandleHitTest.snapAngle(a) }
            r.editRadial {
                if s.majorIsX {
                    $0.rotation = Geo.wrap(a)
                    $0.radius = len / rp.ellipseRatio
                } else {
                    $0.rotation = Geo.wrap(a - 90)
                    $0.radius = len
                }
            }
        case .ellipseMinor:
            // The ratio: the minor axis reaches the knob, the major axis stays.
            let m = max(abs(Geo.dot(v, s.majorIsX ? s.y : s.x)), 1e-6)
            let range = WallpaperRange.ellipseRatio
            r.editRadial {
                if s.majorIsX {
                    let ratio = min(max(s.rx / m, range.lowerBound), range.upperBound)
                    $0.ellipseRatio = ratio
                    $0.radius = s.rx / ratio
                } else {
                    $0.ellipseRatio = min(max(m / s.ry, range.lowerBound), range.upperBound)
                }
            }
        default: break
        }
    }

    /// Scroll over the centre or the ellipse: the radius.
    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? {
        guard let rp = ctx.recipe.radial else { return nil }
        let s = Self.shape(rp)
        let c = ctx.map.view(s.c)
        if HandleHitTest.dist(c, p) <= M.centreHandleRadius + M.hitSlop { return [.centre] }
        let outline = Geo.ellipse(s.c, rx: s.rx, ry: s.ry, rotation: rp.rotation, ctx.map)
        return Geo.distance(p, to: outline) <= M.lineHit + M.hitSlop ? [.centre] : nil
    }

    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {
        guard !softness, elements.contains(.centre) else { return }
        r.editRadial { $0.radius += steps * M.radiusScrollStep }
    }

    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String? {
        switch e {
        case .centre: "Centre"
        case .focal: "Focal"
        default: nil
        }
    }

    /// "45 pt · 207°" for the focal point; the radius for the centre.
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard let p = recipe.radial else { return "" }
        switch e {
        case .focal: return Self.focalText(p)
        case .centre: return "radius \(Geo.points(p.radius)) pt"
        default: return ""
        }
    }

    static func focalOffset(_ p: RadialParams) -> Double { Geo.length(Geo.sub(focal(p), p.center)) }

    static func focalText(_ p: RadialParams) -> String {
        "\(Geo.points(focalOffset(p))) pt · \(Int(p.focalAngle.rounded()) % 360)°"
    }
}

// MARK: Conic (doc 10 4.3; screen 76)

/// The centre, a dashed circle guide (0.2 of the preview's long side, visual only) with the stops as chips at
/// their angles, dragged round it, and a start-angle knob on a line from the centre past the circle.
@MainActor struct ConicHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { false }

    /// The span one repeat of the stops covers: sweep over repeat count.
    static func span(_ p: ConicParams) -> Double { p.sweep / Double(max(p.repeatCount, 1)) }

    /// A stop's angle from the start (its label, "150°").
    static func angle(of s: GradientStop, _ p: ConicParams) -> Double { s.position * span(p) }

    private func guide(_ ctx: HandleContext) -> (c: CGPoint, r: CGFloat)? {
        guard let p = ctx.recipe.conic else { return nil }
        return (ctx.map.view(p.center), M.conicGuidePerLong * ctx.map.long)
    }

    private func onCircle(_ degrees: Double, _ ctx: HandleContext, reach: CGFloat = 0) -> CGPoint? {
        guard let g = guide(ctx) else { return nil }
        let d = Geo.css(degrees), v = ctx.viewDirection(d.x, d.y)
        return CGPoint(x: g.c.x + (g.r + reach) * v.dx, y: g.c.y + (g.r + reach) * v.dy)
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.conic, let g = guide(ctx) else { return HandleDrawing() }
        var out = HandleDrawing(knobsOnTop: true)
        out.guides.append(.init(path: Path(ellipseIn: CGRect(x: g.c.x - g.r, y: g.c.y - g.r, width: 2 * g.r, height: 2 * g.r)),
                                style: .circle))
        if let end = onCircle(p.startAngle, ctx, reach: M.conicStartReach) {
            out.guides.append(.init(path: Geo.line(g.c, end), style: .axis))
            out.knobs.append(.init(knob: .startAngle, centre: end, style: .solid))
        }
        let selected = Set(ctx.selection)
        let order = p.stops.indices.sorted { (selected.contains(.stop($0)) ? 1 : 0) < (selected.contains(.stop($1)) ? 1 : 0) }
        for i in order {
            guard let c = position(of: .stop(i), ctx) else { continue }
            out.handles.append(.init(element: .stop(i), centre: c, fill: ctx.colour(p.stops[i].tone),
                                     radius: M.stopHandleRadius, selectedRadius: M.stopHandleSelectedRadius))
        }
        out.knobs.append(.init(knob: .conicCentre, centre: g.c, style: .centre))
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .stop(let i) = e, let p = ctx.recipe.conic, let s = p.stops[safe: i] else { return nil }
        return onCircle(p.startAngle + Self.angle(of: s, p), ctx)
    }

    /// A stop goes round the circle to the pointer's angle; past the end of the span it holds at the nearer end.
    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let p = start.conic, case .stop(let i)? = elements.last,
              let from = position(of: .stop(i), HandleContext(recipe: start, table: ctx.table, map: ctx.map,
                                                             selection: ctx.selection)) else { return elements }
        let w = ctx.map.working(CGPoint(x: from.x + delta.dx, y: from.y + delta.dy))
        let rel = Geo.wrap(Geo.cssAngle(Geo.sub(w, p.center)) - p.startAngle)
        let span = Self.span(p)
        let position = rel <= span ? rel / span : (rel > span + (360 - span) / 2 ? 0 : 1)
        return [.stop(WallpaperSequence.moveStop(i, to: position, in: &r))]
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard let cp = start.conic else { return }
        let w = ctx.map.working(p)
        switch knob {
        case .conicCentre:
            r.editConic { $0.center = w }
        case .startAngle:
            let v = Geo.sub(w, cp.center)
            guard Geo.length(v) > 1e-6 else { return }
            var a = Geo.cssAngle(v)
            if snap { a = HandleHitTest.snapAngle(a) }
            r.editConic { $0.startAngle = Geo.wrap(a) }
        default: break
        }
    }

    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? { nil }

    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard case .stop(let i) = e, let p = recipe.conic, let s = p.stops[safe: i] else { return "" }
        return "\(Int(Self.angle(of: s, p).rounded()))°"
    }
}

// MARK: Aurora (doc 10 4.5; screen 77)

/// Each shape's centre in its tone; the hovered and selected shapes' dashed outlines; for the selected shape a solid
/// knob at its major axis end (size and rotation) and a hollow one at its minor axis end (stretch). Double-click
/// adds a shape, ⌥-drag duplicates (up to 12), ⌫ removes (down to 3).
@MainActor struct AuroraHandles: FormHandles {
    var allowsMany: Bool { true }
    var allowsAdding: Bool { true }

    /// The size a shape added by double-click starts at (doc 10 4.5).
    static let addedSize = 0.45

    static func centres(_ r: WallpaperRecipe) -> [WorkingPoint] { r.aurora?.driftedCenters(seed: r.seed) ?? [] }

    static func outline(_ s: AuroraShape, at c: WorkingPoint, _ map: WallpaperViewMap) -> Path {
        Geo.ellipse(c, rx: s.size, ry: s.size / s.stretch, rotation: s.rotation, map)
    }

    /// The frontmost shape whose outline holds `p`.
    static func shape(at p: CGPoint, _ ctx: HandleContext) -> Int? {
        guard let a = ctx.recipe.aurora else { return nil }
        let w = ctx.map.working(p), centres = centres(ctx.recipe)
        return a.shapes.indices.reversed().first { i in
            let s = a.shapes[i], v = Geo.sub(w, centres[i]), x = Geo.axis(s.rotation)
            let u = Geo.dot(v, x) / s.size, t = Geo.dot(v, (-x.y, x.x)) / (s.size / s.stretch)
            return u * u + t * t <= 1
        }
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let a = ctx.recipe.aurora else { return HandleDrawing() }
        let centres = Self.centres(ctx.recipe), map = ctx.map
        var out = HandleDrawing()
        var outlined = Set(ctx.selection.compactMap { e -> Int? in if case .shape(let i) = e { i } else { nil } })
        if let hover = ctx.hover, let i = Self.shape(at: hover, ctx) { outlined.insert(i) }
        for i in outlined.sorted() where a.shapes.indices.contains(i) {
            out.guides.append(.init(path: Self.outline(a.shapes[i], at: centres[i], map), style: .outline))
        }
        if ctx.selection.count == 1, case .shape(let i)? = ctx.primary, a.shapes.indices.contains(i) {
            let s = a.shapes[i], x = Geo.axis(s.rotation)
            out.knobs.append(.init(knob: .shapeMajor(i), centre: map.view(Geo.add(centres[i], x, s.size)), style: .solid))
            out.knobs.append(.init(knob: .shapeMinor(i), centre: map.view(Geo.add(centres[i], (-x.y, x.x), s.size / s.stretch)),
                                   style: .hollow))
        }
        let selected = Set(ctx.selection)
        let order = a.shapes.indices.sorted { (selected.contains(.shape($0)) ? 1 : 0) < (selected.contains(.shape($1)) ? 1 : 0) }
        for i in order {
            out.handles.append(.init(element: .shape(i), centre: map.view(centres[i]), fill: ctx.colour(a.shapes[i].tone),
                                     radius: M.shapeHandleRadius, selectedRadius: M.shapeHandleSelectedRadius))
        }
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .shape(let i) = e else { return nil }
        return Self.centres(ctx.recipe)[safe: i].map(ctx.map.view)
    }

    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let a = start.aurora else { return elements }
        let d = ctx.working(delta)
        for case .shape(let i) in elements where a.shapes.indices.contains(i) {
            r.editShape(i) { $0.center = Geo.add(a.shapes[i].center, d) }
        }
        return elements
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard let a = start.aurora else { return }
        let centres = Self.centres(start)
        switch knob {
        case .shapeMajor(let i):
            guard let c = centres[safe: i] else { return }
            let v = Geo.sub(ctx.map.working(p), c)
            guard Geo.length(v) > 1e-6 else { return }
            var angle = Geo.angle(v)
            if snap { angle = HandleHitTest.snapAngle(angle) }
            r.editShape(i) {
                $0.size = Geo.length(v)
                $0.rotation = Geo.wrap(angle)
            }
        case .shapeMinor(let i):
            guard let c = centres[safe: i], let s = a.shapes[safe: i] else { return }
            let x = Geo.axis(s.rotation)
            let m = abs(Geo.dot(Geo.sub(ctx.map.working(p), c), (-x.y, x.x)))
            r.editShape(i) { $0.stretch = s.size / max(m, 1e-6) }
        default: break
        }
    }

    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {
        for case .shape(let i) in elements {
            r.editShape(i) {
                if softness { $0.softness += steps * M.softnessScrollStep } else { $0.size += steps * M.shapeSizeScrollStep }
            }
        }
    }

    /// A shape at `p`: the next one the count would add (its tone drawn by weight), centred there, size 0.45.
    func add(at p: CGPoint, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? {
        guard let a = r.aurora, let table = ctx.table, a.shapes.count < AuroraParams.countRange.upperBound else { return nil }
        let n = a.shapes.count
        var next = a.withShapeCount(n + 1, tones: table, seed: r.seed)
        guard next.shapes.count == n + 1 else { return nil }
        let w = ctx.map.working(p)
        // Stored so the drawn centre (after drift) lands under the pointer.
        let drift = Geo.sub(next.driftedCenters(seed: r.seed)[n], next.shapes[n].center)
        next.shapes[n].center = WorkingPoint(x: w.x - drift.x, y: w.y - drift.y)
        next.shapes[n].size = Self.addedSize
        r.formParams = .aurora(next)
        return .shape(n)
    }

    /// ⌥-drag: copies at the front, in order, up to 12.
    func duplicate(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard var a = r.aurora else { return [] }
        var copies = [WallpaperElement]()
        for case .shape(let i) in elements.sorted(by: { $0.index < $1.index })
        where a.shapes.indices.contains(i) && a.shapes.count < AuroraParams.countRange.upperBound {
            a.shapes.append(a.shapes[i])
            copies.append(.shape(a.shapes.count - 1))
        }
        r.formParams = .aurora(a)
        return copies
    }

    func canRemove(_ elements: [WallpaperElement], _ recipe: WallpaperRecipe) -> Bool {
        guard let a = recipe.aurora else { return false }
        let drop = Set(elements.compactMap { e -> Int? in if case .shape(let i) = e { i } else { nil } })
        return !drop.isEmpty && a.shapes.count - drop.count >= AuroraParams.countRange.lowerBound
    }

    func remove(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> Bool {
        guard canRemove(elements, r), var a = r.aurora else { return false }
        let drop = Set(elements.map(\.index))
        a.shapes = a.shapes.enumerated().filter { !drop.contains($0.offset) }.map(\.element)
        r.formParams = .aurora(a)
        return true
    }

    /// "Screen · 0.90": the blend and the opacity.
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard case .shape(let i) = e, let s = recipe.aurora?.shapes[safe: i] else { return "" }
        return Self.blendTitle(s.blend) + " · " + String(format: "%.2f", s.opacity)
    }

    static func blendTitle(_ b: AuroraShape.Blend) -> String {
        switch b {
        case .normal: "Normal"
        case .screen: "Screen"
        case .softLight: "Soft"
        case .multiply: "Multiply"
        }
    }
}

// MARK: Bands (doc 10 4.6; screen 78)

/// A click anywhere selects the band whose colour shows there; the selected band's wave nodes sit on its top edge
/// and drag only across the band; dragging the band's body moves its offset. Band 0 fills the frame, so its edge and
/// nodes never show.
@MainActor struct BandsHandles: FormHandles {
    var allowsMany: Bool { false }
    var allowsAdding: Bool { false }

    static func node(_ b: Int, _ k: Int, _ p: BandsParams, seed: UInt64) -> WorkingPoint {
        let x = BandsParams.nodeX(k, count: p.bands[b].nodes.count)
        return p.workingPoint(WorkingPoint(x: x, y: p.edge(b, at: x, seed: seed)))
    }

    /// The band whose nodes show: the selected band or the band of the selected node.
    static func shownBand(_ ctx: HandleContext) -> Int? {
        guard let b = ctx.primary?.owner, case .band(let i) = b, i > 0 else { return nil }
        return i
    }

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let p = ctx.recipe.bands, let b = Self.shownBand(ctx), p.bands.indices.contains(b) else { return HandleDrawing() }
        var out = HandleDrawing()
        let fill = ctx.colour(p.bands[b].tone)
        let active = ctx.primary
        let order = p.bands[b].nodes.indices.sorted {
            (active == .node(band: b, node: $0) ? 1 : 0) < (active == .node(band: b, node: $1) ? 1 : 0)
        }
        for k in order {
            out.handles.append(.init(element: .node(band: b, node: k),
                                     centre: ctx.map.view(Self.node(b, k, p, seed: ctx.recipe.seed)), fill: fill,
                                     radius: M.nodeHandleRadius, selectedRadius: M.nodeHandleSelectedRadius))
        }
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard let p = ctx.recipe.bands else { return nil }
        switch e {
        case .node(let b, let k) where p.bands.indices.contains(b) && p.bands[b].nodes.indices.contains(k):
            return ctx.map.view(Self.node(b, k, p, seed: ctx.recipe.seed))
        case .band(let b) where p.bands.indices.contains(b):
            // The middle of its edge (band 0: its offset line).
            let y = b == 0 ? p.bands[0].offset : p.edge(b, at: 0.5, seed: ctx.recipe.seed)
            return ctx.map.view(p.workingPoint(WorkingPoint(x: 0.5, y: y)))
        default: return nil
        }
    }

    /// Nodes first, then the band whose colour shows at `p`.
    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit? {
        if let h = HandleHitTest.hit(p, drawing(ctx), ctx) { return h }
        guard let bp = ctx.recipe.bands, let b = bp.band(at: ctx.map.working(p), seed: ctx.recipe.seed) else { return nil }
        return .element(.band(b))
    }

    /// A node moves across the band only (its own offset, -0.2 to 0.2); the band's body moves its offset.
    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        guard let p = start.bands else { return elements }
        let d = ctx.working(delta)
        let across = p.bandVector(d.x, d.y).y
        for e in elements {
            switch e {
            case .node(let b, let k) where p.bands.indices.contains(b) && p.bands[b].nodes.indices.contains(k):
                let range = Band.nodeRange
                r.editBand(b) { $0.nodes[k] = min(max(p.bands[b].nodes[k] + across, range.lowerBound), range.upperBound) }
            case .band(let b) where p.bands.indices.contains(b):
                r.editBand(b) { $0.offset = p.bands[b].offset + across }
            default: break
            }
        }
        return elements
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {}

    /// Scroll over the selected band (or its node): wave height; ⌥ the edge.
    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? {
        guard case .element(let e)? = hit(p, ctx), let primary = ctx.primary,
              e == primary || e.owner == primary.owner else { return nil }
        return [primary.owner]
    }

    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {
        for e in Set(elements.map(\.owner)) {
            guard case .band(let b) = e else { continue }
            r.editBand(b) {
                if softness { $0.edge += steps * M.softnessScrollStep } else { $0.waveHeight += steps * M.waveHeightScrollStep }
            }
        }
    }

    /// "node 4 · +18 pt" while a node is active, otherwise "offset 0.45".
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard let p = recipe.bands else { return "" }
        switch e {
        case .node(let b, let k):
            guard let v = p.bands[safe: b]?.nodes[safe: k] else { return "" }
            let pts = Geo.points(v)
            return "node \(k + 1) · \(pts > 0 ? "+" : "")\(pts) pt"
        case .band(let b):
            guard let band = p.bands[safe: b] else { return "" }
            return "offset " + String(format: "%.2f", band.offset)
        default: return ""
        }
    }
}
