import KoppsaColor
import KoppsaEngine
import KoppsaWallpaper
import SwiftUI

// MARK: Working space and the preview

/// Between the working square and the preview's points (doc 10 5.1, 3.1): the engine's CropMap for the display's
/// pixels, with the Finish rotation and zoom, scaled to the preview's size. Handles live only here, over the image,
/// so they never reach an export.
struct WallpaperViewMap: Sendable {
    let crop: CropMap
    /// Preview points per display pixel.
    let scale: Double
    let size: CGSize

    init(display: WallpaperSize, view: CGSize, finish: Finish) {
        crop = CropMap(outputSize: display.width, display.height, finish: finish)
        scale = display.width > 0 ? Double(view.width) / Double(display.width) : 1
        size = view
    }

    func view(_ w: WorkingPoint) -> CGPoint {
        let p = crop.pixel(CGPoint(x: w.x, y: w.y))
        return CGPoint(x: p.x * scale, y: p.y * scale)
    }

    func working(_ p: CGPoint) -> WorkingPoint {
        let w = crop.working(CGPoint(x: p.x / scale, y: p.y / scale))
        return WorkingPoint(x: w.x, y: w.y)
    }

    /// The preview's long side: what sizes on the preview scale with.
    var long: CGFloat { max(size.width, size.height) }

    var centre: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }
}

/// A resolved tone as a SwiftUI colour (sRGB, the engine's output space).
enum WallpaperToneColour {
    static func color(_ t: ResolvedTone) -> Color {
        let rgb = RGB(hex: OKLCH(t.lab).hex) ?? RGB(r: 0.5, g: 0.5, b: 0.5)
        return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: t.alpha)
    }

    /// Opaque, for chips and swatches.
    static func solid(_ t: ResolvedTone) -> Color { color(ResolvedTone(lab: t.lab)) }

    static func hex(_ t: ResolvedTone) -> String { OKLCH(t.lab).hex.lowercased() }
}

// MARK: What a form's handles are

/// A knob: a part of an element or of the form that is dragged, never selected (doc 10 4; screens 73 to 78).
enum HandleKnob: Hashable, Sendable {
    /// Mesh: a tangent end (+1 forward, -1 back) and the spread ring's knob.
    case tangent(point: Int, sign: Int)
    case spread(point: Int)
    /// Linear: the line's start (-1) and end (+1).
    case lineEnd(sign: Int)
    /// Radial: the ellipse's major axis end (radius and rotation) and minor axis end (ratio).
    case ellipseMajor
    case ellipseMinor
    /// Conic: the centre and the start angle.
    case conicCentre
    case startAngle
    /// Aurora: a shape's major axis end (size and rotation) and minor axis end (stretch).
    case shapeMajor(Int)
    case shapeMinor(Int)
    /// Stripes: the divider after stripe i, dragged across (K4a).
    case divider(Int)
}

/// What a press on the preview lands on.
enum HandleHit: Hashable, Sendable {
    case element(WallpaperElement)
    case knob(HandleKnob)
}

/// A ⌥-click on a grid line: where something is inserted (the mesh's rows and columns).
struct HandleLineHit: Hashable, Sendable {
    let horizontal: Bool
    let after: Int
    let share: Double
}

/// What the overlay draws, back to front: guides, then knobs, then the handles, the selected ones last. A handle or
/// knob outside the visible preview is drawn as half a dot on the nearest edge (`onEdge`), where it can still be
/// grabbed; guides are clipped to the preview.
struct HandleDrawing {
    enum GuideStyle {
        /// Mesh grid lines (white 42%).
        case line
        /// The spread ring and Radial's ellipse (white 70%, dashed).
        case dashed
        /// The mesh tangent (#f4f4f5, 1.25).
        case tangent
        /// Linear's line and Conic's start line (white 90%, 1.25).
        case axis
        /// Aurora's outline and Radial's focal line (white 80%, dashed).
        case outline
        /// Conic's circle guide (white 65%, dashed).
        case circle
        /// Rings' other boundaries and hidden tiles (white 45%, dashed; screen 79; K4a).
        case faint
        /// The selected ring's outer boundary (white 85%, 1; screen 79).
        case boundary
        /// The selected stripe's other edge (white 50%, 1.25, dashed; screen 80).
        case divider
        /// Selected tiles (#f4f4f5, 2; screen 81).
        case selection
        /// Flow's pushes (white 45%, 1.5) and the selected one (white 90%, 1.5).
        case push
        case pushSelected
        /// The stroke being painted (white 75%, 1.5, dashed; screen 83).
        case trail
        /// The push brush (white 90%, 1).
        case brush
    }
    struct Guide {
        let path: Path
        let style: GuideStyle
    }
    enum KnobStyle {
        /// A solid light dot (spread, major axes, line ends, start angle).
        case solid
        /// A dark centre in a light ring (tangent ends, minor axes).
        case hollow
        /// A centre handle: a light dot with a light ring (Conic's centre).
        case centre
    }
    struct Knob {
        let knob: HandleKnob
        var centre: CGPoint
        let style: KnobStyle
        var onEdge = false
    }
    struct Handle {
        let element: WallpaperElement
        var centre: CGPoint
        let fill: Color
        var radius: CGFloat = KMetrics.Wallpaper.handleRadius
        var selectedRadius: CGFloat = KMetrics.Wallpaper.handleSelectedRadius
        /// The selected halo's colour and radius; nil: the fill at selectedRadius + 6.
        var halo: (color: Color, radius: CGFloat)?
        var onEdge = false
    }

    var guides: [Guide] = []
    var knobs: [Knob] = []
    var handles: [Handle] = []
    /// Knobs drawn over the handles (Linear's ends sit on its end stops, Conic's centre on top; screens 74, 76).
    var knobsOnTop = false

    /// Handles and knobs outside `size` moved onto its nearest edge (part 2 of K4).
    func fitted(to size: CGSize) -> HandleDrawing {
        let rect = CGRect(origin: .zero, size: size)
        func clamp(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, rect.minX), rect.maxX), y: min(max(p.y, rect.minY), rect.maxY))
        }
        var out = self
        for k in out.knobs.indices where !rect.insetBy(dx: -0.5, dy: -0.5).contains(out.knobs[k].centre) {
            out.knobs[k].centre = clamp(out.knobs[k].centre)
            out.knobs[k].onEdge = true
        }
        for h in out.handles.indices where !rect.insetBy(dx: -0.5, dy: -0.5).contains(out.handles[h].centre) {
            out.handles[h].centre = clamp(out.handles[h].centre)
            out.handles[h].onEdge = true
        }
        return out
    }
}

/// Everything a form's handles need for one frame.
struct HandleContext {
    let recipe: WallpaperRecipe
    let table: ToneTable?
    let map: WallpaperViewMap
    let selection: [WallpaperElement]
    /// The pointer over the preview (Aurora shows the hovered shape's outline).
    var hover: CGPoint?
    /// The knob being dragged (Stripes shows its divider as active).
    var activeKnob: HandleKnob?
    /// ⇧ and ⌥ held during the drag (Dots snaps its own line; Rings moves a ring's own offset).
    var snap = false
    var alternate = false
    /// Where a knob drag was pressed: knobs drawn on the preview's edge (their place is off it) follow the pointer
    /// from there instead of jumping to it (Linear, Stripes).
    var grab: CGPoint?

    var primary: WallpaperElement? { selection.last }

    func colour(_ ref: ToneRef) -> Color {
        guard let table else { return KColor.well }
        return WallpaperToneColour.solid(table.resolve(ref))
    }

    /// A working-space length as preview points (the map is a similarity: scale, rotation, zoom).
    func viewLength(_ w: Double) -> CGFloat {
        let a = map.view(WorkingPoint(x: 0.5, y: 0.5)), b = map.view(WorkingPoint(x: 0.5 + w, y: 0.5))
        return hypot(b.x - a.x, b.y - a.y)
    }

    /// The preview direction of a working-space direction, unit length.
    func viewDirection(_ dx: Double, _ dy: Double) -> CGVector {
        let a = map.view(WorkingPoint(x: 0.5, y: 0.5)), b = map.view(WorkingPoint(x: 0.5 + dx * 0.01, y: 0.5 + dy * 0.01))
        let l = max(hypot(b.x - a.x, b.y - a.y), 1e-9)
        return CGVector(dx: (b.x - a.x) / l, dy: (b.y - a.y) / l)
    }

    /// A preview vector as a working-space vector.
    func working(_ v: CGVector) -> (x: Double, y: Double) {
        let a = map.working(CGPoint(x: 0, y: 0)), b = map.working(CGPoint(x: v.dx, y: v.dy))
        return (b.x - a.x, b.y - a.y)
    }
}

/// A form's handles on the preview (doc 10 3.1, 4). Every edit takes the recipe as it was when the gesture began
/// (`start`), so a drag is computed from where it started and never drifts; the editor makes the run one step.
@MainActor protocol FormHandles {
    /// Several elements can be selected with a box.
    var allowsMany: Bool { get }
    /// Double-click on empty preview and ⌥-drag add elements.
    var allowsAdding: Bool { get }

    func drawing(_ ctx: HandleContext) -> HandleDrawing
    /// Where an element sits on the preview (possibly outside it), for the label chip, the tone picker and snapping.
    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint?
    /// The knob or element under `p`, nearest first; nil on empty preview.
    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit?
    /// A grid line under `p` (⌥-click), when the form has lines to add on.
    func lineHit(_ p: CGPoint, _ ctx: HandleContext) -> HandleLineHit?

    /// The elements moved by `delta` view points from where they were in `start`; returns them as they are after
    /// the move (stops re-sort as they pass each other).
    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement]
    /// A knob dragged to `p`; `snap` (⇧) holds angles to 15° steps.
    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe)
    /// What a scroll at `p` changes; nil lets the scroll go on (default: the selected element under the pointer).
    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]?
    /// Scroll: the main size, or (⌥) the softness, by `steps`.
    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe)
    /// Double-click at `p`: a new element there, selected.
    func add(at p: CGPoint, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement?
    /// ⌥-drag: copies of the elements, which the drag then moves.
    func duplicate(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> [WallpaperElement]
    /// ⌥-click on a line.
    func insert(at line: HandleLineHit, into r: inout WallpaperRecipe) -> Bool
    /// ⌫: whether the elements can go, and taking them away.
    func canRemove(_ elements: [WallpaperElement], _ recipe: WallpaperRecipe) -> Bool
    func remove(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> Bool

    /// Double-click on an element: split it (Rings, Stripes); the new element, selected.
    func split(_ e: WallpaperElement, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement?
    /// A press on `e` dragged to `p` selects a range instead of moving (Tiles); nil moves.
    func range(from e: WallpaperElement, to p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]?
    /// ⇧ is the form's own (Dots holds its line to 15°), not the shared snapping.
    var snapsItself: Bool { get }
    /// What the label chip names and where it sits: the selected element, or (Tiles) the selection as a whole.
    func chip(_ ctx: HandleContext) -> (element: WallpaperElement, at: CGPoint)?

    /// The label chip's name in place of the tone's ("Focal"), nil for the tone's dot and name; "" for no name.
    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String?
    /// The label chip's value: "spread 1.35", "28%", "Screen · 0.90".
    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String
}

extension FormHandles {
    func lineHit(_ p: CGPoint, _ ctx: HandleContext) -> HandleLineHit? { nil }
    func insert(at line: HandleLineHit, into r: inout WallpaperRecipe) -> Bool { false }
    func add(at p: CGPoint, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? { nil }
    func duplicate(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> [WallpaperElement] { [] }
    func canRemove(_ elements: [WallpaperElement], _ recipe: WallpaperRecipe) -> Bool { false }
    func remove(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> Bool { false }
    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {}
    func chipTitle(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String? { nil }
    func split(_ e: WallpaperElement, _ ctx: HandleContext, into r: inout WallpaperRecipe) -> WallpaperElement? { nil }
    func range(from e: WallpaperElement, to p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? { nil }
    var snapsItself: Bool { false }

    func chip(_ ctx: HandleContext) -> (element: WallpaperElement, at: CGPoint)? {
        guard ctx.selection.count == 1, let e = ctx.primary, let p = position(of: e, ctx) else { return nil }
        return (e, p)
    }

    func scrollTarget(at p: CGPoint, _ ctx: HandleContext) -> [WallpaperElement]? {
        guard case .element(let e)? = hit(p, ctx), ctx.selection.contains(e) else { return nil }
        return ctx.selection
    }

    func hit(_ p: CGPoint, _ ctx: HandleContext) -> HandleHit? { HandleHitTest.hit(p, drawing(ctx), ctx) }
}

enum HandleHitTest {
    typealias M = KMetrics.Wallpaper

    /// Knobs first, then handles, nearest first, on the drawing as shown (off-preview ones on the edge).
    static func hit(_ p: CGPoint, _ drawing: HandleDrawing, _ ctx: HandleContext) -> HandleHit? {
        let d = drawing.fitted(to: ctx.map.size)
        let knobReach = M.spreadKnob + M.hitSlop
        if let k = d.knobs.min(by: { dist($0.centre, p) < dist($1.centre, p) }), dist(k.centre, p) <= knobReach {
            return .knob(k.knob)
        }
        let selected = Set(ctx.selection)
        let near = d.handles.filter {
            dist($0.centre, p) <= (selected.contains($0.element) ? $0.selectedRadius : $0.radius) + M.hitSlop
        }
        if let h = near.min(by: { dist($0.centre, p) < dist($1.centre, p) }) { return .element(h.element) }
        return nil
    }

    static func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

    /// Distance from `p` to the segment a–b, and where along it (0...1) the nearest point is.
    static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> (CGFloat, Double) {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        let t = len2 > 0 ? min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / len2, 0), 1) : 0
        let q = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
        return (hypot(p.x - q.x, p.y - q.y), Double(t))
    }

    /// ⇧: an angle (degrees) to the nearest 15°.
    static func snapAngle(_ a: Double) -> Double { (a / M.snapAngle).rounded() * M.snapAngle }
}

enum WallpaperHandleSet {
    /// The form's handles: every form has them from K4a.
    @MainActor static func handles(for form: WallpaperForm) -> FormHandles? {
        switch form {
        case .mesh: MeshHandles()
        case .linear: LinearHandles()
        case .radial: RadialHandles()
        case .conic: ConicHandles()
        case .aurora: AuroraHandles()
        case .bands: BandsHandles()
        case .rings: RingsHandles()
        case .stripes: StripesHandles()
        case .tiles: TilesHandles()
        case .dots: DotsHandles()
        case .flow: FlowHandles()
        }
    }
}

// MARK: Snapping (doc 10 3.1)

enum HandleSnap {
    /// ⇧-drag: the move from `start` toward `target` held to 15° steps, then each axis pulled onto the centre lines
    /// or another element's x or y within 8 pt.
    static func snap(start: CGPoint, target: CGPoint, centre: CGPoint, others: [CGPoint]) -> CGPoint {
        typealias M = KMetrics.Wallpaper
        let d = CGVector(dx: target.x - start.x, dy: target.y - start.y)
        let length = hypot(d.dx, d.dy)
        var p = target
        if length > 0 {
            let step = M.snapAngle * .pi / 180
            let a = (atan2(d.dy, d.dx) / step).rounded() * step
            p = CGPoint(x: start.x + length * cos(a), y: start.y + length * sin(a))
        }
        let xs = [centre.x] + others.map(\.x), ys = [centre.y] + others.map(\.y)
        if let x = xs.min(by: { abs($0 - p.x) < abs($1 - p.x) }), abs(x - p.x) <= M.snapDistance { p.x = x }
        if let y = ys.min(by: { abs($0 - p.y) < abs($1 - p.y) }), abs(y - p.y) <= M.snapDistance { p.y = y }
        return p
    }
}

// MARK: Mesh (doc 10 4.4; screen 73)

/// The mesh's points as round handles on the bent grid; the selected point's tangent (two mirrored knobs) and spread
/// ring (a knob on its right). Corners stay on the frame's corners, edge points slide along the frame's edges (the
/// engine pins them; K4).
@MainActor struct MeshHandles: FormHandles {
    typealias M = KMetrics.Wallpaper
    var allowsMany: Bool { true }
    var allowsAdding: Bool { false }

    /// Spread and pinch per scroll step.
    static let spreadStep = 0.05
    static let pinchStep = 0.02

    func drawing(_ ctx: HandleContext) -> HandleDrawing {
        guard let m = ctx.recipe.mesh else { return HandleDrawing() }
        var out = HandleDrawing()
        let map = ctx.map
        for segment in MeshGrid.segments(m, seed: ctx.recipe.seed) {
            var path = Path()
            path.addLines(segment.points.map(map.view))
            out.guides.append(.init(path: path, style: .line))
        }
        let drawn = MeshGrid.drawnPositions(m, seed: ctx.recipe.seed).map(map.view)
        if ctx.selection.count == 1, case .point(let i)? = ctx.primary, drawn.indices.contains(i) {
            let c = drawn[i]
            let r = spreadRadius(m.points[i].spread, map)
            out.guides.append(.init(path: Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                                    style: .dashed))
            out.knobs.append(.init(knob: .spread(point: i), centre: CGPoint(x: c.x + r, y: c.y), style: .solid))
            if let ends = tangentEnds(i, m, ctx.recipe.seed, map) {
                for (sign, end) in [(1, ends.0), (-1, ends.1)] {
                    var line = Path()
                    line.move(to: c)
                    line.addLine(to: end)
                    out.guides.append(.init(path: line, style: .tangent))
                    out.knobs.append(.init(knob: .tangent(point: i, sign: sign), centre: end, style: .hollow))
                }
            }
        }
        let selected = Set(ctx.selection)
        let ordered = drawn.indices.sorted { (selected.contains(.point($0)) ? 1 : 0) < (selected.contains(.point($1)) ? 1 : 0) }
        for i in ordered {
            out.handles.append(.init(element: .point(i), centre: drawn[i], fill: ctx.colour(m.points[i].tone)))
        }
        return out
    }

    func position(of e: WallpaperElement, _ ctx: HandleContext) -> CGPoint? {
        guard case .point(let i) = e, let m = ctx.recipe.mesh else { return nil }
        return MeshGrid.drawnPositions(m, seed: ctx.recipe.seed)[safe: i].map(ctx.map.view)
    }

    func spreadRadius(_ spread: Double, _ map: WallpaperViewMap) -> CGFloat {
        CGFloat(spread) * M.spreadRingPerUnit * map.long
    }

    /// The tangent drawn at a point: the row tangent, or the column tangent on the top and bottom edges (the row
    /// tangent there runs along the frame and never turns). Corners have none.
    static func tangentIndex(_ i: Int, _ m: MeshParams) -> (useV: Bool, show: Bool) {
        switch m.pin(column: i % m.columns, row: i / m.columns) {
        case .corner: (false, false)
        case .horizontalEdge: (true, true)
        case .verticalEdge, .free: (false, true)
        }
    }

    /// The tangent's two ends on the preview: the point plus and minus a third of the tangent (its Bézier handles).
    func tangentEnds(_ i: Int, _ m: MeshParams, _ seed: UInt64, _ map: WallpaperViewMap) -> (CGPoint, CGPoint)? {
        let which = Self.tangentIndex(i, m)
        guard which.show else { return nil }
        let pos = MeshGrid.drawnPositions(m, seed: seed)
        let t = MeshGrid.tangents(m, seed: seed)
        guard let p = pos[safe: i], let v = (which.useV ? t.v : t.u)[safe: i] else { return nil }
        let a = WorkingPoint(x: p.x + v.x / 3, y: p.y + v.y / 3)
        let b = WorkingPoint(x: p.x - v.x / 3, y: p.y - v.y / 3)
        return (map.view(a), map.view(b))
    }

    func lineHit(_ p: CGPoint, _ ctx: HandleContext) -> HandleLineHit? {
        guard let m = ctx.recipe.mesh else { return nil }
        var best: (CGFloat, HandleLineHit)?
        for segment in MeshGrid.segments(m, seed: ctx.recipe.seed) {
            let pts = segment.points.map(ctx.map.view)
            for k in 1..<pts.count {
                let (d, t) = Self.distance(p, pts[k - 1], pts[k])
                guard d <= M.lineHit, best.map({ d < $0.0 }) ?? true else { continue }
                let share = (Double(k - 1) + t) / Double(pts.count - 1)
                // A row's line (horizontal) gets a new column; a column's line a new row.
                best = (d, HandleLineHit(horizontal: segment.horizontal, after: segment.from, share: share))
            }
        }
        return best?.1
    }

    func move(_ elements: [WallpaperElement], by delta: CGVector, start: WallpaperRecipe, ctx: HandleContext,
              into r: inout WallpaperRecipe) -> [WallpaperElement] {
        let map = ctx.map
        guard let m = start.mesh else { return elements }
        let drawn = MeshGrid.drawnPositions(m, seed: start.seed)
        var next = m
        for e in elements {
            guard case .point(let i) = e, let from = drawn[safe: i] else { continue }
            if m.pin(column: i % m.columns, row: i / m.columns) == .corner { continue }
            let v = map.view(from)
            let to = map.working(CGPoint(x: v.x + delta.dx, y: v.y + delta.dy))
            // The stored position moves as the drawn one does (warp is a fixed offset per point).
            next.points[i].position.x = m.points[i].position.x + (to.x - from.x)
            next.points[i].position.y = m.points[i].position.y + (to.y - from.y)
        }
        // Validation pins the corners and keeps edge points on their edge (of the frame).
        r.formParams = .mesh(next.validated())
        return elements
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool, start: WallpaperRecipe, ctx: HandleContext,
                  into r: inout WallpaperRecipe) {
        guard let m = start.mesh else { return }
        let targets = ctx.selection.compactMap { e -> Int? in if case .point(let i) = e { i } else { nil } }
        switch knob {
        case .spread(let i):
            guard let c = MeshGrid.drawnPositions(m, seed: start.seed)[safe: i].map(ctx.map.view) else { return }
            let spread = Double(dist(c, p) / (M.spreadRingPerUnit * ctx.map.long))
            let value = min(max(spread, MeshPoint.spreadRange.lowerBound), MeshPoint.spreadRange.upperBound)
            r.editMesh { mm in for j in Set(targets + [i]) where mm.points.indices.contains(j) { mm.points[j].spread = value } }
        case .tangent(let i, let sign):
            guard let (angle, length) = Self.tangent(i, sign: sign, to: p, m, start.seed, ctx.map) else { return }
            r.editPoint(i) {
                $0.tangentAngle = angle
                $0.tangentLength = length
            }
        default: break
        }
    }

    /// The tangent angle and length that put the knob (`sign` +1 the forward end, -1 the back end) at `p`: the
    /// angle from the automatic tangent to the dragged one, the length their ratio. The other end mirrors it.
    static func tangent(_ i: Int, sign: Int, to p: CGPoint, _ m: MeshParams, _ seed: UInt64,
                        _ map: WallpaperViewMap) -> (Double, Double)? {
        let which = tangentIndex(i, m)
        guard which.show, let c = MeshGrid.drawnPositions(m, seed: seed)[safe: i] else { return nil }
        let auto = MeshGrid.automaticTangents(m, seed: seed)
        guard let a = (which.useV ? auto.v : auto.u)[safe: i] else { return nil }
        let w = map.working(p)
        let v = (x: Double(sign) * (w.x - c.x) * 3, y: Double(sign) * (w.y - c.y) * 3)
        let la = hypot(a.x, a.y), lv = hypot(v.x, v.y)
        guard la > 1e-9 else { return nil }
        let angle = atan2(a.x * v.y - a.y * v.x, a.x * v.x + a.y * v.y) * 180 / .pi
        let length = lv / la
        return (min(max(angle, MeshPoint.tangentAngleRange.lowerBound), MeshPoint.tangentAngleRange.upperBound),
                min(max(length, MeshPoint.tangentLengthRange.lowerBound), MeshPoint.tangentLengthRange.upperBound))
    }

    func scroll(_ elements: [WallpaperElement], steps: Double, softness: Bool, into r: inout WallpaperRecipe) {
        for case .point(let i) in elements {
            r.editPoint(i) { p in
                if softness {
                    p.pinch = min(max(p.pinch + steps * Self.pinchStep, 0), 1)
                } else {
                    p.spread = min(max(p.spread + steps * Self.spreadStep, MeshPoint.spreadRange.lowerBound),
                                   MeshPoint.spreadRange.upperBound)
                }
            }
        }
    }

    func insert(at line: HandleLineHit, into r: inout WallpaperRecipe) -> Bool {
        guard let m = r.mesh else { return false }
        let next = line.horizontal ? m.insertingColumn(after: line.after, at: line.share)
            : m.insertingRow(after: line.after, at: line.share)
        guard let next else { return false }
        r.formParams = .mesh(next)
        return true
    }

    /// A point goes with its column, or with its row once two columns are left; never below 2 x 2.
    func canRemove(_ elements: [WallpaperElement], _ recipe: WallpaperRecipe) -> Bool {
        guard let m = recipe.mesh, !elements.isEmpty else { return false }
        return m.columns > MeshParams.sideRange.lowerBound || m.rows > MeshParams.sideRange.lowerBound
    }

    func remove(_ elements: [WallpaperElement], into r: inout WallpaperRecipe) -> Bool {
        guard let m = r.mesh, canRemove(elements, r) else { return false }
        let points = elements.compactMap { e -> Int? in if case .point(let i) = e { i } else { nil } }
        let byColumn = m.columns > MeshParams.sideRange.lowerBound
        var drop = Set(points.map { byColumn ? $0 % m.columns : $0 / m.columns })
        let left = (byColumn ? m.columns : m.rows) - MeshParams.sideRange.lowerBound
        if drop.count > left { drop = Set(drop.sorted().prefix(left)) }
        var next = m
        next.points = m.points.enumerated().filter { i, _ in
            !drop.contains(byColumn ? i % m.columns : i / m.columns)
        }.map(\.element)
        if byColumn { next.columns -= drop.count } else { next.rows -= drop.count }
        r.formParams = .mesh(next.validated())
        return true
    }

    func chipValue(_ e: WallpaperElement, _ recipe: WallpaperRecipe) -> String {
        guard case .point(let i) = e, let p = recipe.mesh?.points[safe: i] else { return "" }
        return "spread " + String(format: "%.2f", p.spread)
    }

    private func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { HandleHitTest.dist(a, b) }

    static func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> (CGFloat, Double) { HandleHitTest.distance(p, a, b) }
}
