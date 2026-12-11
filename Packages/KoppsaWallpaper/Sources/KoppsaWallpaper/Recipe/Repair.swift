import Foundation
import KoppsaColor
import os

/// What validation repairs (audit 1, S1 and S2): no file may leave a form below its fewest elements, as the editor
/// and the renderers count on them. A collection that is short is filled from the wallpaper's own colours, in
/// order, as a form visited for the first time takes them (doc 10 3); every other field is kept.
///
/// The fewest, per form:
/// - Linear, Radial, Conic, Flow, Dots, Tiles: 2 stops (the editor's minimum; a lone stop is doubled).
/// - Mesh: one point per grid cell corner (columns x rows); a list with none is rebuilt as the regular grid.
/// - Aurora: 3 shapes. Bands: 1 band. Rings: 2 rings. Stripes: 2 stripes.
/// - Flow pushes have none (no push is a plain field); pushes under 2 points are dropped by `validated()`.
/// - The saved states of other forms (schema 3) are repaired the same way.
///
/// The colours, without a palette: the form's own colours, then the saved forms', then the frozen tones, then a
/// neutral grey; a reference to a tone the palette lacks draws its nearest tone by lightness, as any such
/// reference does.
extension WallpaperRecipe {
    static let repairLog = Logger(subsystem: "app.koppsa.wallpaper", category: "repair")

    /// The neutral grey a wallpaper with no colours at all is repaired with.
    public static let repairGrey = ToneRef(tone: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
                                           lightness: 0.5, custom: OKLCH(L: 0.5, C: 0, h: 0))

    /// The colours repairs take, in order, each once; never empty.
    var repairColours: [ToneRef] {
        var refs = formParams.colourRefs + savedForms.flatMap(\.formParams.colourRefs)
        refs += (frozen ?? []).map { ToneRef(tone: $0.id, lightness: $0.color.L) }
        var seen: Set<ToneRef> = []
        let order = refs.filter { seen.insert($0).inserted }
        return order.isEmpty ? [Self.repairGrey] : order
    }
}

extension FormParams {
    /// Every colour the form draws with, in element order; no palette needed.
    var colourRefs: [ToneRef] {
        func byPosition(_ s: [GradientStop]) -> [ToneRef] {
            s.enumerated().sorted { $0.element.position != $1.element.position
                ? $0.element.position < $1.element.position : $0.offset < $1.offset }.map(\.element.tone)
        }
        switch self {
        case .linear(let p): return byPosition(p.stops)
        case .radial(let p): return byPosition(p.stops)
        case .conic(let p): return byPosition(p.stops)
        case .flow(let p): return byPosition(p.stops)
        case .dots(let p): return byPosition(p.stops) + [p.ground]
        case .tiles(let p): return byPosition(p.stops) + p.shares.map(\.tone) + [p.ground]
        case .mesh(let p): return p.points.map(\.tone)
        case .aurora(let p): return p.shapes.map(\.tone) + [p.ground]
        case .bands(let p): return p.bands.map(\.tone)
        case .rings(let p): return p.rings.map(\.tone)
        case .stripes(let p): return p.stripes.map(\.tone)
        }
    }

    /// Whether a collection is below its fewest (cheap; `repaired` does the work).
    var needsRepair: Bool {
        switch self {
        case .linear(let p): p.stops.count < Self.minimumStops
        case .radial(let p): p.stops.count < Self.minimumStops
        case .conic(let p): p.stops.count < Self.minimumStops
        case .flow(let p): p.stops.count < Self.minimumStops
        case .dots(let p): p.stops.count < Self.minimumStops
        case .tiles(let p): p.stops.count < Self.minimumStops
        case .mesh(let p): p.points.count != p.columns * p.rows
        case .aurora(let p): p.shapes.count < AuroraParams.countRange.lowerBound
        case .bands(let p): p.bands.count < BandsParams.countRange.lowerBound
        case .rings(let p): p.rings.isEmpty
        case .stripes(let p): p.stripes.count < StripesParams.countRange.lowerBound
        }
    }

    /// Fewest elements of the form's main collection (see `WallpaperRecipe` repair).
    static let minimumStops = 2

    /// The form with every collection at its fewest at least, filled from `colours` (never empty); nil when nothing
    /// needed repair.
    func repaired(_ colours: [ToneRef], seed: UInt64) -> FormParams? {
        let colours = colours.isEmpty ? [WallpaperRecipe.repairGrey] : colours
        func cycle(_ n: Int, from start: Int = 0) -> [ToneRef] { (0..<n).map { colours[(start + $0) % colours.count] } }
        func count(_ range: ClosedRange<Int>) -> Int { min(max(colours.count, range.lowerBound), range.upperBound) }
        /// Short stop lists: none become one per colour (2 to 16), evenly; a lone stop is doubled at the far end.
        func stops(_ s: [GradientStop], wrap: Bool = false) -> [GradientStop]? {
            guard s.count < Self.minimumStops else { return nil }
            if let only = s.first {
                var far = only
                far.position = wrap ? 0.5 : (only.position < 0.5 ? 1 : 0)
                return [only, far].sorted { $0.position < $1.position }
            }
            let refs = cycle(count(Self.minimumStops...WallpaperRange.maxStops))
            let n = refs.count
            return refs.enumerated().map { i, t in
                GradientStop(position: wrap ? Double(i) / Double(n) : Double(i) / Double(max(n - 1, 1)), tone: t)
            }
        }
        switch self {
        case .linear(var p):
            guard let s = stops(p.stops) else { return nil }
            p.stops = s
            return .linear(p.validated())
        case .radial(var p):
            guard let s = stops(p.stops) else { return nil }
            p.stops = s
            return .radial(p.validated())
        case .conic(var p):
            guard let s = stops(p.stops, wrap: true) else { return nil }
            p.stops = s
            return .conic(p.validated())
        case .flow(var p):
            guard let s = stops(p.stops) else { return nil }
            p.stops = s
            return .flow(p.validated())
        case .dots(var p):
            guard let s = stops(p.stops) else { return nil }
            p.stops = s
            return .dots(p.validated())
        case .tiles(var p):
            guard let s = stops(p.stops) else { return nil }
            p.stops = s
            return .tiles(p.validated())
        case .mesh(var p):
            let n = p.columns * p.rows
            guard p.points.count != n else { return nil }
            // `validated()` pads a short list from its last point; only an empty list reaches here: the regular grid,
            // the colours along the diagonal fill as a first visit gives them.
            var grid = MeshParams(columns: p.columns, rows: p.rows, tone: colours[0], autoFill: p.autoFill, frame: p.frame)
            func key(_ i: Int) -> Int { i % grid.columns + i / grid.columns }
            let order = (0..<grid.points.count).sorted { key($0) != key($1) ? key($0) < key($1) : $0 < $1 }
            let counts = MeshParams.apportion(grid.points.count, colours.map { _ in 1 })
            let filled = colours.indices.flatMap { [Int](repeating: $0, count: counts[$0]) }
            for (slot, i) in order.enumerated() where slot < filled.count { grid.points[i].tone = colours[filled[slot]] }
            p.points = grid.points
            return .mesh(p.validated())
        case .aurora(var p):
            let least = AuroraParams.countRange.lowerBound
            guard p.shapes.count < least else { return nil }
            let lights = colours.filter { $0 != p.ground }
            let pool = lights.isEmpty ? colours : lights
            let centres = [WorkingPoint(x: 0.25, y: 0.35), WorkingPoint(x: 0.7, y: 0.3), WorkingPoint(x: 0.5, y: 0.72)]
            for k in p.shapes.count..<least {
                p.shapes.append(AuroraShape(center: centres[k % centres.count], size: 0.45, tone: pool[k % pool.count]))
            }
            return .aurora(p.validated())
        case .bands(var p):
            guard p.bands.count < BandsParams.countRange.lowerBound else { return nil }
            let refs = cycle(count(BandsParams.countRange))
            let n = refs.count
            p.bands = refs.enumerated().map { k, t in
                let offset = k == 0 ? 0 : n == 2 ? 0.54 : 0.26 + (0.82 - 0.26) * Double(k - 1) / Double(max(n - 2, 1))
                return Band(tone: t, offset: offset, phase: Double(k) * 50)
            }
            return .bands(p.validated())
        case .rings(var p):
            // A lone ring is doubled by `validated()`; none are one per colour (2 to 24).
            guard p.rings.isEmpty else { return nil }
            p.rings = cycle(count(RingsParams.countRange)).map { Ring(tone: $0, width: 0.1) }
            return .rings(p.validated())
        case .stripes(var p):
            let least = StripesParams.countRange.lowerBound
            guard p.stripes.count < least else { return nil }
            if p.stripes.isEmpty {
                p.stripes = cycle(count(StripesParams.countRange)).map { Stripe(tone: $0) }
            } else {
                let tones = cycle(least, from: 1)
                while p.stripes.count < least { p.stripes.append(Stripe(tone: tones[p.stripes.count], width: 1)) }
            }
            return .stripes(p.validated())
        }
    }
}
