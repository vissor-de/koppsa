import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaWallpaper

/// One element of a wallpaper (doc 10 3): a mesh point, a stop of the colour sequence, a band, a ring or a stripe;
/// from K4 also Radial's centre and focal point, an aurora shape and a band's wave node. Most hold a tone slot; the
/// handles, the stops bar, the Selection card and the tone picker edit it.
enum WallpaperElement: Hashable, Sendable {
    case point(Int)
    case stop(Int)
    case band(Int)
    case ring(Int)
    case stripe(Int)
    /// Radial's centre and focal point (no tone slot of their own).
    case centre
    case focal
    case shape(Int)
    /// A wave node on a band's top edge; it edits that band (its tone is the band's).
    case node(band: Int, node: Int)
    /// A tile, row by row (K4a).
    case tile(Int)
    /// Dots' hidden gradient: its start and end (no tone slot of their own).
    case start
    case end
    /// A Flow push, oldest first.
    case push(Int)

    /// The index in its list; a node gives its band's.
    var index: Int {
        switch self {
        case .point(let i), .stop(let i), .band(let i), .ring(let i), .stripe(let i), .shape(let i), .tile(let i),
             .push(let i): i
        case .node(let b, _): b
        case .centre, .focal, .start, .end: 0
        }
    }

    /// The same kind at another index (a node's band moves).
    func with(index i: Int) -> WallpaperElement {
        switch self {
        case .point: .point(i)
        case .stop: .stop(i)
        case .band: .band(i)
        case .ring: .ring(i)
        case .stripe: .stripe(i)
        case .shape: .shape(i)
        case .node(_, let n): .node(band: i, node: n)
        case .tile: .tile(i)
        case .push: .push(i)
        case .centre, .focal, .start, .end: self
        }
    }

    /// What the stops bar, the card and ⌫ act on: a node stands for its band.
    var owner: WallpaperElement {
        if case .node(let b, _) = self { return .band(b) }
        return self
    }

    /// An element of the colour sequence the stops bar shows.
    var isSequence: Bool {
        switch self {
        case .stop, .band, .ring, .stripe: true
        default: false
        }
    }
}

/// What the stops bar shows for a form (doc 10 3.3): stops with midpoints and easing, or an ordered sequence of
/// elements (Bands, Rings, Stripes) with chips evenly spaced.
enum WallpaperSequenceKind: Equatable {
    case stops
    case elements
}

extension WallpaperRecipe {
    // MARK: Elements

    /// Every element in Tab order (doc 10 5.5): mesh points row by row, stops left to right, bands bottom to top,
    /// rings inside out, stripes left to right.
    var elements: [WallpaperElement] {
        switch formParams {
        case .mesh(let m): return m.points.indices.map { .point($0) }
        case .bands(let p): return p.bands.indices.map { .band($0) }
        case .rings(let p): return p.rings.indices.map { .ring($0) }
        case .stripes(let p): return p.stripes.indices.map { .stripe($0) }
        default:
            if hasStopsBar { return formParams.stops.indices.map { .stop($0) } }
            return []
        }
    }

    /// Tab and ⇧Tab (doc 10 5.5, K4): mesh points row by row; Linear's and Conic's stops along the line and round
    /// the circle; Radial's centre, focal point, then its stops; aurora shapes back to front; each band (bottom of
    /// the stack to the top) followed by its wave nodes left to right; the other forms' sequences.
    var tabOrder: [WallpaperElement] {
        switch formParams {
        case .radial(let p): return [.centre, .focal] + p.stops.indices.map { .stop($0) }
        case .rings(let p): return [.centre] + p.rings.indices.map { .ring($0) }
        case .tiles(let p): return (0..<(p.columns * p.rows)).map { .tile($0) }
        case .dots(let p): return [.start, .end] + p.stops.indices.map { .stop($0) }
        case .flow(let p): return p.stops.indices.map { .stop($0) } + p.pushes.indices.map { .push($0) }
        case .aurora(let p): return p.shapes.indices.map { .shape($0) }
        case .bands(let p):
            return p.bands.indices.flatMap { b -> [WallpaperElement] in
                // Band 0 fills the frame: its edge never shows, so it has no nodes on the preview.
                [.band(b)] + (b == 0 ? [] : p.bands[b].nodes.indices.map { .node(band: b, node: $0) })
            }
        default: return elements
        }
    }

    func contains(_ e: WallpaperElement) -> Bool { tabOrder.contains(e) }

    /// The stops bar is shown (doc 10 3.3): Linear, Radial, Conic, Dots, Flow, Tiles with the gradient pattern;
    /// Bands, Rings and Stripes as a sequence of their elements.
    var sequenceKind: WallpaperSequenceKind? {
        switch formParams {
        case .linear, .radial, .conic, .dots, .flow: .stops
        case .tiles(let p): p.pattern == .gradient ? .stops : nil
        case .bands, .rings, .stripes: .elements
        case .mesh, .aurora: nil
        }
    }

    var hasStopsBar: Bool { sequenceKind != nil }

    /// The fewest elements the form keeps: two stops, a band, two rings, two stripes; a mesh never loses points to ⌫.
    var minimumElements: Int {
        switch formParams {
        case .bands: BandsParams.countRange.lowerBound
        case .rings: RingsParams.countRange.lowerBound
        case .stripes: StripesParams.countRange.lowerBound
        case .mesh(let m): m.points.count
        default: 2
        }
    }

    /// The most: sixteen stops, the forms' own counts.
    var maximumElements: Int {
        switch formParams {
        case .bands: BandsParams.countRange.upperBound
        case .rings: RingsParams.countRange.upperBound
        case .stripes: StripesParams.countRange.upperBound
        case .mesh(let m): m.points.count
        default: WallpaperRange.maxStops
        }
    }

    // MARK: Tones

    func tone(of e: WallpaperElement) -> ToneRef? {
        switch (e, formParams) {
        case (.point(let i), .mesh(let m)): return m.points[safe: i]?.tone
        case (.band(let i), .bands(let p)): return p.bands[safe: i]?.tone
        case (.ring(let i), .rings(let p)): return p.rings[safe: i]?.tone
        case (.stripe(let i), .stripes(let p)): return p.stripes[safe: i]?.tone
        case (.stop(let i), _): return formParams.stops[safe: i]?.tone
        case (.shape(let i), .aurora(let p)): return p.shapes[safe: i]?.tone
        case (.node(let b, _), .bands(let p)): return p.bands[safe: b]?.tone
        // A tile's own tone is its override; the editor falls back to the pattern's (it needs the tone table).
        case (.tile(let k), .tiles(let p)): return p.overrides[p.tileIndex(k)]?.tone
        default: return nil
        }
    }

    /// Changes an element's tone slot in place (no validation; the editor validates). A tile without a tone of its
    /// own starts from `fallback` (the pattern's tone) and keeps the result as its override.
    mutating func editTone(of e: WallpaperElement, fallback: ToneRef? = nil, _ change: (inout ToneRef) -> Void) {
        switch (e, formParams) {
        case (.tile(let k), .tiles(var p)) where k >= 0 && k < p.columns * p.rows:
            let index = p.tileIndex(k)
            guard var t = p.overrides[index]?.tone ?? fallback else { return }
            change(&t)
            p.overrides[index, default: TileOverride()].tone = t
            formParams = .tiles(p)
        case (.point(let i), .mesh(var m)) where m.points.indices.contains(i):
            change(&m.points[i].tone)
            formParams = .mesh(m)
        case (.band(let i), .bands(var p)) where p.bands.indices.contains(i):
            change(&p.bands[i].tone)
            formParams = .bands(p)
        case (.ring(let i), .rings(var p)) where p.rings.indices.contains(i):
            change(&p.rings[i].tone)
            formParams = .rings(p)
        case (.stripe(let i), .stripes(var p)) where p.stripes.indices.contains(i):
            change(&p.stripes[i].tone)
            formParams = .stripes(p)
        case (.stop(let i), _):
            editStops { stops in
                guard stops.indices.contains(i) else { return }
                change(&stops[i].tone)
            }
        case (.shape(let i), .aurora(var p)) where p.shapes.indices.contains(i):
            change(&p.shapes[i].tone)
            formParams = .aurora(p)
        case (.node(let b, _), .bands):
            editTone(of: .band(b), change)
        default: break
        }
    }

    // MARK: Stops

    var stops: [GradientStop] { formParams.stops }

    /// Changes the stops of a form built on them, unsorted (the editor validates, which sorts by position).
    mutating func editStops(_ change: (inout [GradientStop]) -> Void) {
        switch formParams {
        case .linear(var p): change(&p.stops); formParams = .linear(p)
        case .radial(var p): change(&p.stops); formParams = .radial(p)
        case .conic(var p): change(&p.stops); formParams = .conic(p)
        case .tiles(var p): change(&p.stops); formParams = .tiles(p)
        case .dots(var p): change(&p.stops); formParams = .dots(p)
        case .flow(var p): change(&p.stops); formParams = .flow(p)
        case .mesh, .aurora, .bands, .rings, .stripes: break
        }
    }

    /// The conic ring blends from the last stop back to the first.
    var stopsWrap: Bool {
        if case .conic = formParams { return true }
        return false
    }

    // MARK: Mesh

    var mesh: MeshParams? {
        if case .mesh(let m) = formParams { return m }
        return nil
    }

    mutating func editMesh(_ change: (inout MeshParams) -> Void) {
        guard case .mesh(var m) = formParams else { return }
        change(&m)
        formParams = .mesh(m)
    }

    // MARK: Linear, Radial, Conic, Aurora, Bands (K4)

    var linear: LinearParams? { if case .linear(let p) = formParams { p } else { nil } }
    var radial: RadialParams? { if case .radial(let p) = formParams { p } else { nil } }
    var conic: ConicParams? { if case .conic(let p) = formParams { p } else { nil } }
    var aurora: AuroraParams? { if case .aurora(let p) = formParams { p } else { nil } }
    var bands: BandsParams? { if case .bands(let p) = formParams { p } else { nil } }

    mutating func editLinear(_ change: (inout LinearParams) -> Void) {
        guard case .linear(var p) = formParams else { return }
        change(&p)
        formParams = .linear(p)
    }

    mutating func editRadial(_ change: (inout RadialParams) -> Void) {
        guard case .radial(var p) = formParams else { return }
        change(&p)
        formParams = .radial(p)
    }

    mutating func editConic(_ change: (inout ConicParams) -> Void) {
        guard case .conic(var p) = formParams else { return }
        change(&p)
        formParams = .conic(p)
    }

    mutating func editAurora(_ change: (inout AuroraParams) -> Void) {
        guard case .aurora(var p) = formParams else { return }
        change(&p)
        formParams = .aurora(p)
    }

    mutating func editShape(_ i: Int, _ change: (inout AuroraShape) -> Void) {
        editAurora { p in
            guard p.shapes.indices.contains(i) else { return }
            change(&p.shapes[i])
        }
    }

    mutating func editBand(_ i: Int, _ change: (inout Band) -> Void) {
        guard case .bands(var p) = formParams, p.bands.indices.contains(i) else { return }
        change(&p.bands[i])
        formParams = .bands(p)
    }

    // MARK: Rings, Stripes, Tiles, Dots, Flow (K4a)

    var rings: RingsParams? { if case .rings(let p) = formParams { p } else { nil } }
    var stripes: StripesParams? { if case .stripes(let p) = formParams { p } else { nil } }
    var tiles: TilesParams? { if case .tiles(let p) = formParams { p } else { nil } }
    var dots: DotsParams? { if case .dots(let p) = formParams { p } else { nil } }
    var flow: FlowParams? { if case .flow(let p) = formParams { p } else { nil } }

    mutating func editRings(_ change: (inout RingsParams) -> Void) {
        guard case .rings(var p) = formParams else { return }
        change(&p)
        formParams = .rings(p)
    }

    mutating func editRing(_ i: Int, _ change: (inout Ring) -> Void) {
        editRings { p in
            guard p.rings.indices.contains(i) else { return }
            change(&p.rings[i])
        }
    }

    mutating func editStripes(_ change: (inout StripesParams) -> Void) {
        guard case .stripes(var p) = formParams else { return }
        change(&p)
        formParams = .stripes(p)
    }

    mutating func editTiles(_ change: (inout TilesParams) -> Void) {
        guard case .tiles(var p) = formParams else { return }
        change(&p)
        formParams = .tiles(p)
    }

    /// A tile's override, made when missing; an override that changes nothing is dropped.
    mutating func editTile(_ k: Int, _ change: (inout TileOverride) -> Void) {
        editTiles { p in
            guard k >= 0, k < p.columns * p.rows else { return }
            let index = p.tileIndex(k)
            var o = p.overrides[index] ?? TileOverride()
            change(&o)
            p.overrides[index] = o == TileOverride() ? nil : o
        }
    }

    mutating func editDots(_ change: (inout DotsParams) -> Void) {
        guard case .dots(var p) = formParams else { return }
        change(&p)
        formParams = .dots(p)
    }

    mutating func editFlow(_ change: (inout FlowParams) -> Void) {
        guard case .flow(var p) = formParams else { return }
        change(&p)
        formParams = .flow(p)
    }

    mutating func editPoint(_ i: Int, _ change: (inout MeshPoint) -> Void) {
        editMesh { m in
            guard m.points.indices.contains(i) else { return }
            change(&m.points[i])
        }
    }
}

// MARK: Stop edits (doc 10 3.3)

/// The colour sequence's edits, shared by the stops bar, the keyboard and the tests. Each takes and returns the
/// recipe and the element that ends up selected; none validates (the editor does).
enum WallpaperSequence {
    /// The index a stop lands at once the stops are sorted: by its position, after any stop already there.
    static func sortedIndex(of stop: GradientStop, in stops: [GradientStop], from original: Int) -> Int {
        let sorted = stops.enumerated()
            .sorted { $0.element.position != $1.element.position ? $0.element.position < $1.element.position : $0.offset < $1.offset }
        return sorted.firstIndex { $0.offset == original } ?? original
    }

    /// Moves stop `i` to `position` (0...1); returns its index after sorting.
    static func moveStop(_ i: Int, to position: Double, in r: inout WallpaperRecipe) -> Int {
        var landed = i
        r.editStops { stops in
            guard stops.indices.contains(i) else { return }
            stops[i].position = min(max(position, 0), 1)
            landed = sortedIndex(of: stops[i], in: stops, from: i)
            stops = sortedStops(stops)
        }
        return landed
    }

    static func sortedStops(_ stops: [GradientStop]) -> [GradientStop] {
        stops.enumerated()
            .sorted { $0.element.position != $1.element.position ? $0.element.position < $1.element.position : $0.offset < $1.offset }
            .map(\.element)
    }

    /// A stop at `position` with the colour already there: the two neighbours' tones mixed at the share the
    /// position sits between them (a palette mix, never a free colour). Nil at sixteen stops.
    static func addStop(at position: Double, in r: inout WallpaperRecipe) -> Int? {
        let stops = r.stops
        guard stops.count < WallpaperRange.maxStops, !stops.isEmpty else { return nil }
        let x = min(max(position, 0), 1)
        let after = stops.firstIndex { $0.position > x }
        let tone: ToneRef
        let easing: Easing
        if let after, after > 0 {
            let a = stops[after - 1], b = stops[after]
            let w = b.position - a.position
            let share = w > 1e-9 ? (x - a.position) / w : 0
            var t = share < 0.5 ? a.tone : b.tone
            if t.mix == nil, a.tone.tone != b.tone.tone, share > 0.02, share < 0.98 {
                let other = share < 0.5 ? b.tone : a.tone
                t.mix = ToneRef.Mix(tone: other.tone, lightness: other.lightness,
                                    amount: share < 0.5 ? share : 1 - share)
            }
            tone = t
            easing = a.easing
        } else {
            let edge = after == nil ? stops[stops.count - 1] : stops[0]
            tone = edge.tone
            easing = edge.easing
        }
        var landed = 0
        r.editStops { s in
            s.append(GradientStop(position: x, tone: tone, easing: easing))
            landed = sortedIndex(of: s[s.count - 1], in: s, from: s.count - 1)
            s = sortedStops(s)
        }
        return landed
    }

    /// Removes the elements, never below the form's minimum. True when something went.
    @discardableResult static func remove(_ elements: [WallpaperElement], in r: inout WallpaperRecipe) -> Bool {
        let indices = Set(elements.map(\.index))
        let count = r.elements.count
        guard !indices.isEmpty, count - indices.count >= r.minimumElements else { return false }
        func keep<T>(_ list: [T]) -> [T] { list.enumerated().filter { !indices.contains($0.offset) }.map(\.element) }
        switch r.formParams {
        case .bands(var p):
            p.bands = keep(p.bands)
            r.formParams = .bands(respread(p))
        case .rings(var p): p.rings = keep(p.rings); r.formParams = .rings(p)
        case .stripes(var p): p.stripes = keep(p.stripes); r.formParams = .stripes(p)
        case .mesh: return false
        default: r.editStops { $0 = keep($0) }
        }
        return true
    }

    /// Stops spaced evenly (0, 1/(n-1), ... 1), in their order.
    static func distribute(_ r: inout WallpaperRecipe) {
        let wrap = r.stopsWrap
        r.editStops { s in
            let n = s.count
            guard n > 1 else { return }
            let last = wrap ? Double(n) : Double(n - 1)
            for i in s.indices { s[i].position = Double(i) / last }
        }
    }

    /// The sequence the other way round: positions mirrored, midpoints and easings follow their segments.
    static func reverse(_ r: inout WallpaperRecipe) {
        switch r.formParams {
        case .bands(var p):
            let tones = p.bands.map(\.tone).reversed()
            for (i, t) in tones.enumerated() { p.bands[i].tone = t }
            r.formParams = .bands(p)
        case .rings(var p): p.rings.reverse(); r.formParams = .rings(p)
        case .stripes(var p): p.stripes.reverse(); r.formParams = .stripes(p)
        default:
            r.editStops { s in
                let n = s.count
                guard n > 1 else { return }
                var out = s.reversed().map { stop -> GradientStop in
                    var q = stop
                    q.position = 1 - stop.position
                    return q
                }
                // Segment k now runs from reversed stop k to k + 1, which was segment n - 2 - k.
                for k in 0..<(n - 1) {
                    out[k].midpoint = 1 - s[n - 2 - k].midpoint
                    out[k].easing = reversed(s[n - 2 - k].easing)
                }
                out[n - 1].midpoint = s[n - 1].midpoint
                out[n - 1].easing = s[n - 1].easing
                s = out
            }
        }
    }

    private static func reversed(_ e: Easing) -> Easing {
        switch e {
        case .easeIn: .easeOut
        case .easeOut: .easeIn
        default: e
        }
    }

    /// Sets the blend half way point of the segment after stop `i` (10% to 90%).
    static func setMidpoint(_ i: Int, _ m: Double, in r: inout WallpaperRecipe) {
        r.editStops { s in
            guard s.indices.contains(i) else { return }
            s[i].midpoint = min(max(m, WallpaperRange.midpoint.lowerBound), WallpaperRange.midpoint.upperBound)
        }
    }

    static func setEasing(_ i: Int, _ e: Easing, in r: inout WallpaperRecipe) {
        r.editStops { s in
            guard s.indices.contains(i) else { return }
            s[i].easing = e
        }
    }

    /// Element `from` moved to slot `to` in an element sequence (Bands keep their offsets in place, so only the
    /// order of the bands changes; Rings and Stripes move whole). Returns the slot it landed in.
    static func reorder(_ from: Int, to: Int, in r: inout WallpaperRecipe) -> Int {
        func move<T>(_ list: inout [T]) -> Int {
            guard list.indices.contains(from) else { return from }
            let j = min(max(to, 0), list.count - 1)
            let item = list.remove(at: from)
            list.insert(item, at: j)
            return j
        }
        switch r.formParams {
        case .bands(var p):
            let offsets = p.bands.map(\.offset)
            let j = move(&p.bands)
            for k in p.bands.indices { p.bands[k].offset = offsets[k] }
            r.formParams = .bands(p)
            return j
        case .rings(var p): let j = move(&p.rings); r.formParams = .rings(p); return j
        case .stripes(var p): let j = move(&p.stripes); r.formParams = .stripes(p); return j
        default: return from
        }
    }

    /// Element `i` of a sequence copied in after it (the bar's click on empty space, ⌥-drag). Nil at the most.
    static func duplicate(_ i: Int, in r: inout WallpaperRecipe) -> Int? {
        guard r.elements.count < r.maximumElements else { return nil }
        switch r.formParams {
        case .bands(var p):
            guard p.bands.indices.contains(i) else { return nil }
            p.bands.insert(p.bands[i], at: i + 1)
            r.formParams = .bands(respread(p))
        case .rings(var p):
            guard p.rings.indices.contains(i) else { return nil }
            p.rings.insert(p.rings[i], at: i + 1)
            r.formParams = .rings(p)
        case .stripes(var p):
            guard p.stripes.indices.contains(i) else { return nil }
            p.stripes.insert(p.stripes[i], at: i + 1)
            r.formParams = .stripes(p)
        default: return nil
        }
        return i + 1
    }

    /// An element added to a sequence at a share `x` of the bar: a copy of the nearest chip's element, in the slot
    /// the click falls in.
    static func addElement(at x: Double, in r: inout WallpaperRecipe) -> Int? {
        let n = r.elements.count
        guard n > 0 else { return nil }
        let slot = Int((min(max(x, 0), 1) * Double(n)).rounded())
        let nearest = min(max(slot - (slot > 0 ? 1 : 0), 0), n - 1)
        guard let j = duplicate(nearest, in: &r) else { return nil }
        let target = min(slot, n)
        return reorder(j, to: target, in: &r)
    }

    /// Bands' offsets spread again as the default spreads them, after the count changed.
    private static func respread(_ p: BandsParams) -> BandsParams {
        var q = p
        let m = q.bands.count
        for k in q.bands.indices {
            q.bands[k].offset = k == 0 ? 0 : m == 2 ? 0.54 : 0.26 + (0.82 - 0.26) * Double(k - 1) / Double(m - 2)
        }
        return q
    }
}

extension TilesParams {
    /// Tile k, row by row.
    func tileIndex(_ k: Int) -> TileIndex { TileIndex(column: k % columns, row: k / columns) }

    func tileNumber(_ index: TileIndex) -> Int { index.row * columns + index.column }
}
