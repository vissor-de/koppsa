import Foundation
import KoppsaColor
import KoppsaEngine

/// A tile's place in the grid.
public struct TileIndex: Sendable, Hashable, Codable {
    public var column: Int
    public var row: Int

    public init(column: Int, row: Int) {
        self.column = column
        self.row = row
    }
}

/// What the user changed on one tile (doc 10, 4.9).
public struct TileOverride: Sendable, Hashable, Codable {
    public enum Fill: Sendable, Hashable, Codable {
        case flat
        /// A blend across the tile toward the next tone in tone order, along `angle` (degrees, CSS).
        case soft(angle: Double)
    }

    /// Nil keeps the pattern's tone.
    public var tone: ToneRef?
    public var fill: Fill
    /// pt at 1440 wide; nil keeps the grid's corners.
    public var cornerRadius: Double?
    public var hidden: Bool

    public init(tone: ToneRef? = nil, fill: Fill = .flat, cornerRadius: Double? = nil, hidden: Bool = false) {
        self.tone = tone
        self.fill = fill
        self.cornerRadius = cornerRadius
        self.hidden = hidden
    }

    func validated() -> TileOverride {
        var o = self
        o.tone = tone?.validated()
        if case .soft(let a) = fill { o.fill = .soft(angle: WallpaperRange.angle(a)) }
        o.cornerRadius = cornerRadius.map { WallpaperRange.clamp($0, TilesParams.radiusRange, or: 0) }
        return o
    }
}

/// Tiles (doc 10, 4.9 and 7.4): a grid over the working square, the ground in the gaps.
public struct TilesParams: Sendable, Hashable, Codable {
    public enum Shape: String, Sendable, Hashable, Codable, CaseIterable {
        case square, rounded, circle, pill
    }

    public enum Pattern: String, Sendable, Hashable, Codable, CaseIterable {
        case sequence, checker, diagonal, gradient, random
    }

    /// 2...48 across the working square.
    public var columns: Int
    /// 2...48 down the working square; with `square` it follows the columns.
    public var rows: Int
    /// Rows follow the columns, so cells are square in the working space (and on any output).
    public var square: Bool
    /// pt at 1440 wide (0...40) between tiles.
    public var gap: Double
    /// pt at 1440 wide (0...60), for Rounded.
    public var cornerRadius: Double
    public var shape: Shape
    public var pattern: Pattern
    /// Degrees, CSS, for the Gradient pattern.
    public var gradientAngle: Double
    /// The colour sequence of the Gradient pattern.
    public var stops: [GradientStop]
    /// 0...1: seeded offsets (up to 0.3 cell) and scales (1 +- 0.25).
    public var jitter: Double
    public var ground: ToneRef
    public var overrides: [TileIndex: TileOverride]
    /// How much of the wallpaper each slot covered when the form was first opened from another (doc 10 3): the
    /// patterns' weights. A slot of the stops without one counts by its stops. Kept only for slots in the stops.
    public var shares: [ColourSlot]

    public static let countRange = 2...48
    public static let gapRange = 0.0...40.0
    public static let radiusRange = 0.0...60.0

    public init(columns: Int = 16, rows: Int = 16, square: Bool = true, gap: Double = 6, cornerRadius: Double = 6,
                shape: Shape = .rounded, pattern: Pattern = .gradient, gradientAngle: Double = 135,
                stops: [GradientStop], jitter: Double = 0, ground: ToneRef, overrides: [TileIndex: TileOverride] = [:],
                shares: [ColourSlot] = []) {
        self.columns = columns
        self.rows = rows
        self.square = square
        self.gap = gap
        self.cornerRadius = cornerRadius
        self.shape = shape
        self.pattern = pattern
        self.gradientAngle = gradientAngle
        self.stops = stops
        self.jitter = jitter
        self.ground = ground
        self.overrides = overrides
        self.shares = shares
    }

    enum CodingKeys: String, CodingKey {
        case columns, rows, square, gap, cornerRadius, shape, pattern, gradientAngle, stops, jitter, ground, overrides,
             shares
    }

    /// Files before the slot shares read with none.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        columns = try c.decode(Int.self, forKey: .columns)
        rows = try c.decode(Int.self, forKey: .rows)
        square = try c.decode(Bool.self, forKey: .square)
        gap = try c.decode(Double.self, forKey: .gap)
        cornerRadius = try c.decode(Double.self, forKey: .cornerRadius)
        shape = try c.decode(Shape.self, forKey: .shape)
        pattern = try c.decode(Pattern.self, forKey: .pattern)
        gradientAngle = try c.decode(Double.self, forKey: .gradientAngle)
        stops = try c.decode([GradientStop].self, forKey: .stops)
        jitter = try c.decode(Double.self, forKey: .jitter)
        ground = try c.decode(ToneRef.self, forKey: .ground)
        overrides = try c.decode([TileIndex: TileOverride].self, forKey: .overrides)
        shares = try c.decodeIfPresent([ColourSlot].self, forKey: .shares) ?? []
    }

    /// Clamped; overrides outside the grid are dropped.
    public func validated() -> TilesParams {
        var p = self
        p.columns = min(max(columns, Self.countRange.lowerBound), Self.countRange.upperBound)
        p.rows = square ? p.columns : min(max(rows, Self.countRange.lowerBound), Self.countRange.upperBound)
        p.gap = WallpaperRange.clamp(gap, Self.gapRange, or: 6)
        p.cornerRadius = WallpaperRange.clamp(cornerRadius, Self.radiusRange, or: 6)
        p.gradientAngle = WallpaperRange.angle(gradientAngle)
        p.stops = stops.validatedStops()
        p.jitter = WallpaperRange.clamp(jitter, WallpaperRange.unit, or: 0)
        p.ground = ground.validated()
        p.overrides = overrides.filter { $0.key.column >= 0 && $0.key.column < p.columns && $0.key.row >= 0 && $0.key.row < p.rows }
            .mapValues { $0.validated() }
        let inStops = Set(p.stops.map(\.tone))
        var seen = Set<ToneRef>()
        p.shares = shares.map { ColourSlot(tone: $0.tone.validated(), share: WallpaperRange.clamp($0.share, WallpaperRange.unit, or: 0)) }
            .filter { inStops.contains($0.tone) && seen.insert($0.tone).inserted }
        return p
    }

    /// The default (doc 10, 4.9 and 7.4): 16 columns, square (so the reference view shows exactly 10 whole rows, its
    /// edges on cell boundaries), gap 6 pt, rounded 6 pt, Gradient at 135 degrees with stops
    /// from the lightest tone to the darkest, jitter 0, the darkest tone as ground.
    public static func makeDefault(tones table: ToneTable) -> TilesParams {
        let byLightness = table.usable.enumerated()
            .sorted { $0.element.lab.L != $1.element.lab.L ? $0.element.lab.L > $1.element.lab.L : $0.offset < $1.offset }
            .map(\.element)
        let n = byLightness.count
        let stops = byLightness.enumerated().map { i, t in
            GradientStop(position: n > 1 ? Double(i) / Double(n - 1) : 0, tone: ToneRef(tone: t.id, lightness: t.lab.L))
        }
        // Safe: a tone table always has a usable tone.
        let darkest = byLightness.last!
        return TilesParams(stops: stops, ground: ToneRef(tone: darkest.id, lightness: darkest.lab.L)).validated()
    }

    /// One tile as drawn.
    struct Drawn: Hashable {
        var index: TileIndex
        var tone: ToneRef
        /// Soft fill: the tone it blends toward, and the angle.
        var soft: (tone: ToneRef, angle: Double)?
        /// Offset of its centre, in cells.
        var offset: (dx: Double, dy: Double)
        var scale: Double
        /// pt; nil keeps the shape's corners.
        var cornerRadius: Double?
        var hidden: Bool

        static func == (a: Drawn, b: Drawn) -> Bool {
            a.index == b.index && a.tone == b.tone && a.soft?.tone == b.soft?.tone && a.soft?.angle == b.soft?.angle
                && a.offset.dx == b.offset.dx && a.offset.dy == b.offset.dy && a.scale == b.scale
                && a.cornerRadius == b.cornerRadius && a.hidden == b.hidden
        }

        func hash(into h: inout Hasher) { h.combine(index) }
    }

    /// 4 x 4 Bayer thresholds (0...15).
    static let bayer: [Int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

    /// The slots every pattern colours from, in order, with their weights (doc 10 4.9): the stops' slots, each once
    /// in stop order, weighted by share (`shares`, else its stops over all stops) times its tone's weight (a custom
    /// colour weighs 1). When the stops are exactly the palette's usable tones, unedited and with no shares, they
    /// take the palette's order and weights, as Tiles always drew them.
    public func patternSlots(tones table: ToneTable) -> (refs: [ToneRef], weights: [Double]) {
        let usable = table.usable
        let plain = shares.isEmpty && stops.allSatisfy { !$0.tone.isCustom && !$0.tone.isAdjusted && $0.tone.mix == nil }
            && Set(stops.map(\.tone.tone)) == Set(usable.map(\.id))
        if plain || stops.isEmpty {
            return (usable.map { ToneRef(tone: $0.id, lightness: $0.lab.L) }, usable.map(\.weight))
        }
        let ordered = stops.enumerated().sorted { $0.element.position != $1.element.position
            ? $0.element.position < $1.element.position : $0.offset < $1.offset }.map(\.element.tone)
        var refs: [ToneRef] = []
        for r in ordered where !refs.contains(r) { refs.append(r) }
        let weights = refs.map { r -> Double in
            let share = shares.first { $0.tone == r }?.share
                ?? Double(ordered.filter { $0 == r }.count) / Double(ordered.count)
            let tone = r.isCustom ? 1 : (table.entries.first { $0.id == r.tone }?.weight ?? 1)
            return share * tone
        }
        return (refs, weights)
    }

    /// Every tile, row by row: the pattern's tone, then the overrides, then the seeded jitter.
    func drawn(tones table: ToneTable, seed: UInt64) -> [Drawn] {
        let (refs, weights) = patternSlots(tones: table)
        let m = refs.count
        var d = Draw.rng(seed, .tileDither, 0)
        let ox = Int(Draw.unit(&d) * 4), oy = Int(Draw.unit(&d) * 4)
        let a = gradientAngle * .pi / 180
        // The gradient runs across the reference view (doc 10, 7.1), so its ends show on a desktop; tiles above and
        // below the view take the end tones.
        let view = ReferenceView.self
        let dir = (sin(a), -cos(a)), extent = abs(sin(a)) * view.width + abs(cos(a)) * view.height
        var out: [Drawn] = []
        out.reserveCapacity(columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let k = row * columns + column
                var r = Draw.rng(seed, .tilePattern, k)
                let tone: ToneRef
                switch pattern {
                case .sequence:
                    tone = refs[k % m]
                case .diagonal:
                    tone = refs[(column + row) % m]
                case .random:
                    tone = refs[Draw.weighted(weights, &r)]
                case .checker:
                    // The first two slots alternate; every third cell (row by row) takes one of the others by weight.
                    if m > 2, k % 3 == 2 {
                        tone = refs[2 + Draw.weighted(Array(weights.dropFirst(2)), &r)]
                    } else {
                        tone = refs[min((column + row) % 2, m - 1)]
                    }
                case .gradient:
                    let cx = (Double(column) + 0.5) / Double(columns), cy = (Double(row) + 0.5) / Double(rows)
                    let t = min(max(((cx - 0.5) * dir.0 + (cy - 0.5) * dir.1) / extent + 0.5, 0), 1)
                    tone = Self.snapped(stops, t: t, threshold: (Double(Self.bayer[((row + oy) % 4) * 4 + (column + ox) % 4]) + 0.5) / 16,
                                        or: ground)
                }
                var tile = Drawn(index: TileIndex(column: column, row: row), tone: tone, soft: nil, offset: (0, 0),
                                 scale: 1, cornerRadius: nil, hidden: false)
                if let o = overrides[tile.index] {
                    if let t = o.tone { tile.tone = t }
                    if case .soft(let angle) = o.fill {
                        // An override (not a pattern): toward the next tone in the palette's tone order.
                        let usable = table.usable
                        let i = usable.firstIndex { $0.id == tile.tone.tone } ?? -1
                        let next = usable[(i + 1) % usable.count]
                        tile.soft = (ToneRef(tone: next.id, lightness: next.lab.L), angle)
                    }
                    tile.cornerRadius = o.cornerRadius
                    tile.hidden = o.hidden
                }
                if jitter > 0 {
                    let j = Self.jittered(jitter, k, seed: seed)
                    tile.offset = j.offset
                    tile.scale = j.scale
                }
                out.append(tile)
            }
        }
        return out
    }

    /// Tile k's seeded jitter: its offset in cells and its scale.
    static func jittered(_ jitter: Double, _ k: Int, seed: UInt64) -> (offset: (dx: Double, dy: Double), scale: Double) {
        var j = Draw.rng(seed, .tileJitter, k)
        let (ux, uy) = Draw.direction(&j)
        let amount = jitter * 0.3 * Draw.unit(&j)
        return ((ux * amount, uy * amount), 1 + jitter * 0.25 * (2 * Draw.unit(&j) - 1))
    }

    /// A tile as the kernel draws it (K4a handles): its centre, half width and height, and corner radius, in working
    /// units, jitter and the override's corner radius included.
    public func shape(of index: TileIndex, seed: UInt64) -> (center: WorkingPoint, half: (x: Double, y: Double), radius: Double) {
        let k = index.row * columns + index.column
        let j = jitter > 0 ? Self.jittered(jitter, k, seed: seed) : (offset: (dx: 0.0, dy: 0.0), scale: 1.0)
        let cell = (x: 1 / Double(columns), y: 1 / Double(rows))
        let c = WorkingPoint(x: (Double(index.column) + 0.5 + j.offset.dx) * cell.x,
                             y: (Double(index.row) + 0.5 + j.offset.dy) * cell.y)
        let g = gap / 1440
        var h = (x: max((cell.x - g) * 0.5 * j.scale, 0), y: max((cell.y - g) * 0.5 * j.scale, 0))
        var r = 0.0
        switch shape {
        case .square: r = 0
        case .rounded: r = cornerRadius / 1440
        case .circle:
            let m = min(h.x, h.y)
            h = (m, m)
            r = m
        case .pill: r = min(h.x, h.y)
        }
        if let o = overrides[index]?.cornerRadius { r = o / 1440 }
        return (c, h, min(r, min(h.x, h.y)))
    }

    /// The tone a tile shows: the pattern's, or its override's (K4a's tone chip and picker).
    public func tone(of index: TileIndex, tones table: ToneTable, seed: UInt64) -> ToneRef? {
        guard index.column >= 0, index.row >= 0, index.column < columns, index.row < rows else { return nil }
        if let t = overrides[index]?.tone { return t }
        return drawn(tones: table, seed: seed)[index.row * columns + index.column].tone
    }

    /// The stop tone at `t`, snapped: within a segment the later stop wins where the share past the first is above
    /// `threshold`, so tiles stay pure tones and the border between two mixes them.
    /// No stops (validation never leaves none) draws `fallback`, never a trap.
    static func snapped(_ stops: [GradientStop], t: Double, threshold: Double, or fallback: ToneRef) -> ToneRef {
        guard let first = stops.first, let last = stops.last else { return fallback }
        if stops.count == 1 || t <= first.position { return first.tone }
        if t >= last.position { return last.tone }
        for i in 0..<(stops.count - 1) where t < stops[i + 1].position {
            let w = stops[i + 1].position - stops[i].position
            let f = w > 1e-9 ? (t - stops[i].position) / w : 1
            return f > threshold ? stops[i + 1].tone : stops[i].tone
        }
        return last.tone
    }
}
