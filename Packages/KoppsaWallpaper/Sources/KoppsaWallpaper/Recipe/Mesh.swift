import Foundation
import KoppsaColor
import KoppsaEngine

/// One point of a mesh (doc 10, 4.4).
public struct MeshPoint: Sendable, Hashable, Codable {
    /// In the working square. Corners are fixed; edge points stay on their edge.
    public var position: WorkingPoint
    public var tone: ToneRef
    /// 0.2...3: how far the colour reaches.
    public var spread: Double
    /// 0...1: soft cloud (0) to a clear patch (1).
    public var pinch: Double
    /// -90...90 degrees, clockwise, added to the automatic tangent direction.
    public var tangentAngle: Double
    /// 0...2 times the automatic tangent; 1 is automatic.
    public var tangentLength: Double
    /// 0...1.
    public var opacity: Double

    public static let spreadRange = 0.2...3.0
    public static let tangentAngleRange = -90.0...90.0
    public static let tangentLengthRange = 0.0...2.0

    public init(position: WorkingPoint, tone: ToneRef, spread: Double = 1, pinch: Double = 0.3, tangentAngle: Double = 0,
                tangentLength: Double = 1, opacity: Double = 1) {
        self.position = position
        self.tone = tone
        self.spread = spread
        self.pinch = pinch
        self.tangentAngle = tangentAngle
        self.tangentLength = tangentLength
        self.opacity = opacity
    }

    func validated() -> MeshPoint {
        var p = self
        p.position = position.validated()
        p.tone = tone.validated()
        p.spread = WallpaperRange.clamp(spread, Self.spreadRange, or: 1)
        p.pinch = WallpaperRange.clamp(pinch, WallpaperRange.unit, or: 0.3)
        p.tangentAngle = WallpaperRange.clamp(tangentAngle, Self.tangentAngleRange, or: 0)
        p.tangentLength = WallpaperRange.clamp(tangentLength, Self.tangentLengthRange, or: 1)
        p.opacity = WallpaperRange.clamp(opacity, WallpaperRange.unit, or: 1)
        return p
    }
}

/// The rectangle of the working square a mesh's outer points sit on (doc 10, 7.2): corners on its corners, edge
/// points on its edges. A new mesh takes the main display's crop (`crop(aspect:)`), so the grid's corners are the
/// picture's corners; outside it the border strips carry the edge colours outward. Recipes from before K4 have none
/// and get the full square.
public struct MeshFrame: Sendable, Hashable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public static let full = MeshFrame(x: 0, y: 0, width: 1, height: 1)
    /// The smallest side a frame keeps.
    public static let minimumSide = 0.05

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// The centred crop an output of `aspect` (width over height) shows of the working square (doc 10, 5.1): the long
    /// side covers the square.
    public static func crop(aspect: Double) -> MeshFrame {
        guard aspect.isFinite, aspect > 0 else { return .full }
        if aspect >= 1 {
            let h = 1 / aspect
            return MeshFrame(x: 0, y: (1 - h) / 2, width: 1, height: h)
        }
        return MeshFrame(x: (1 - aspect) / 2, y: 0, width: aspect, height: 1)
    }

    /// Inside the square, each side at least `minimumSide`; a damaged value gives the full square.
    func validated() -> MeshFrame {
        guard [x, y, width, height].allSatisfy(\.isFinite) else { return .full }
        let w = min(max(width, Self.minimumSide), 1), h = min(max(height, Self.minimumSide), 1)
        return MeshFrame(x: min(max(x, 0), 1 - w), y: min(max(y, 0), 1 - h), width: w, height: h)
    }

    /// The point at (u, v), 0...1 across and down the frame.
    public func point(_ u: Double, _ v: Double) -> WorkingPoint { WorkingPoint(x: x + u * width, y: y + v * height) }

    /// Where `p` sits across and down the frame (0...1 inside it).
    public func share(_ p: WorkingPoint) -> (u: Double, v: Double) { ((p.x - x) / width, (p.y - y) / height) }
}

/// Mesh (doc 10, 4.4 and 7.2): a grid of colour points, `columns` x `rows`, row by row from the top left.
public struct MeshParams: Sendable, Hashable, Codable {
    /// How tones are assigned to points (doc 10, 3.5): by enabled tones and their weights.
    public enum AutoFill: String, Sendable, Hashable, Codable, CaseIterable {
        /// Cycle through the tones in the user's order.
        case even
        /// By column + row, lightest at the top left.
        case diagonal
        /// By distance from the grid's centre, lightest in the middle.
        case centreLight
        /// Weighted random by the recipe's seed.
        case random
    }

    public var columns: Int
    public var rows: Int
    /// Row-major, `columns` x `rows`.
    public var points: [MeshPoint]
    /// 0...1: bends the grid by the seed at render time (stored positions never change).
    public var warp: Double
    /// 0...1.
    public var smoothness: Double
    public var autoFill: AutoFill
    /// The rectangle the outer points sit on (K4); the full square when a recipe has none.
    public var frame: MeshFrame

    public static let sideRange = 2...6

    public init(columns: Int = 4, rows: Int = 4, points: [MeshPoint], warp: Double = 0.35, smoothness: Double = 0.70,
                autoFill: AutoFill = .diagonal, frame: MeshFrame = .full) {
        self.columns = columns
        self.rows = rows
        self.points = points
        self.warp = warp
        self.smoothness = smoothness
        self.autoFill = autoFill
        self.frame = frame
    }

    /// A regular grid on `frame` with every point on `tone`; fill it with `autoFilled`.
    public init(columns: Int, rows: Int, tone: ToneRef, autoFill: AutoFill = .diagonal, frame: MeshFrame = .full) {
        let c = min(max(columns, 2), 6), r = min(max(rows, 2), 6)
        self.init(columns: c, rows: r,
                  points: (0..<(c * r)).map { MeshPoint(position: Self.regular($0 % c, $0 / c, c, r, frame), tone: tone) },
                  autoFill: autoFill, frame: frame)
    }

    enum CodingKeys: String, CodingKey { case columns, rows, points, warp, smoothness, autoFill, frame }

    /// Schema 1 stays: a recipe without `frame` (before K4) decodes with the full square.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        columns = try c.decode(Int.self, forKey: .columns)
        rows = try c.decode(Int.self, forKey: .rows)
        points = try c.decode([MeshPoint].self, forKey: .points)
        warp = try c.decode(Double.self, forKey: .warp)
        smoothness = try c.decode(Double.self, forKey: .smoothness)
        autoFill = try c.decode(AutoFill.self, forKey: .autoFill)
        frame = try c.decodeIfPresent(MeshFrame.self, forKey: .frame) ?? .full
    }

    static func regular(_ col: Int, _ row: Int, _ columns: Int, _ rows: Int, _ frame: MeshFrame = .full) -> WorkingPoint {
        frame.point(Double(col) / Double(columns - 1), Double(row) / Double(rows - 1))
    }

    /// A point's place on the regular grid of this mesh's frame.
    public func home(column: Int, row: Int) -> WorkingPoint { Self.regular(column, row, columns, rows, frame) }

    /// The mesh moved onto `newFrame`: every point keeps its place across and down the frame.
    public func framed(_ newFrame: MeshFrame) -> MeshParams {
        var p = self
        let f = newFrame.validated()
        let old = frame.validated()
        p.frame = f
        for i in p.points.indices {
            let s = old.share(points[i].position)
            p.points[i].position = f.point(s.u, s.v)
        }
        return p.validated()
    }

    public func index(column: Int, row: Int) -> Int { row * columns + column }

    /// Where a point may sit: corners fixed, edge points on their edge.
    public enum Pin: Sendable { case corner, horizontalEdge, verticalEdge, free }

    public func pin(column c: Int, row r: Int) -> Pin {
        let onX = c == 0 || c == columns - 1, onY = r == 0 || r == rows - 1
        switch (onX, onY) {
        case (true, true): return .corner
        case (false, true): return .horizontalEdge
        case (true, false): return .verticalEdge
        case (false, false): return .free
        }
    }

    /// Clamped; a point list of the wrong length is trimmed or padded (a damaged file); corners pinned and edge points
    /// projected back onto their edge.
    public func validated() -> MeshParams {
        var p = self
        p.columns = min(max(columns, Self.sideRange.lowerBound), Self.sideRange.upperBound)
        p.rows = min(max(rows, Self.sideRange.lowerBound), Self.sideRange.upperBound)
        p.warp = WallpaperRange.clamp(warp, WallpaperRange.unit, or: 0.35)
        p.smoothness = WallpaperRange.clamp(smoothness, WallpaperRange.unit, or: 0.7)
        p.frame = frame.validated()
        let count = p.columns * p.rows
        var pts = Array(points.prefix(count))
        if pts.count < count, let last = pts.last ?? points.last {
            for i in pts.count..<count {
                var q = last
                q.position = Self.regular(i % p.columns, i / p.columns, p.columns, p.rows, p.frame)
                pts.append(q)
            }
        }
        for i in pts.indices {
            var q = pts[i].validated()
            let c = i % p.columns, r = i / p.columns
            let home = Self.regular(c, r, p.columns, p.rows, p.frame)
            // Projected onto the frame: corners on its corners, edge points on its edges within its span.
            let f = p.frame
            switch p.pin(column: c, row: r) {
            case .corner: q.position = home
            case .horizontalEdge:
                q.position.y = home.y
                q.position.x = min(max(q.position.x, f.x), f.x + f.width)
            case .verticalEdge:
                q.position.x = home.x
                q.position.y = min(max(q.position.y, f.y), f.y + f.height)
            case .free: break
            }
            pts[i] = q
        }
        p.points = pts
        return p
    }

    /// Interior and edge points back on the regular grid, tangents automatic; tones, spreads, pinches and opacity kept.
    public func relaxed() -> MeshParams {
        var p = self
        for i in p.points.indices {
            p.points[i].position = Self.regular(i % columns, i / columns, columns, rows, frame)
            p.points[i].tangentAngle = 0
            p.points[i].tangentLength = 1
        }
        return p.validated()
    }

    /// A new grid size: positions on the new regular grid; a point that still exists at the same (column, row) keeps
    /// its tone and its own values; new points get the tone `autoFill` gives them.
    public func resized(columns newColumns: Int, rows newRows: Int, tones table: ToneTable, seed: UInt64) -> MeshParams {
        let c = min(max(newColumns, 2), 6), r = min(max(newRows, 2), 6)
        let fresh = MeshParams(columns: c, rows: r, tone: points.first?.tone ?? ToneRef(tone: UUID(), lightness: 0.5),
                               autoFill: autoFill, frame: frame).autoFilled(autoFill, tones: table, seed: seed)
        var out = fresh
        out.warp = warp
        out.smoothness = smoothness
        for row in 0..<r {
            for col in 0..<c where col < columns && row < rows {
                var kept = points[index(column: col, row: row)]
                kept.position = Self.regular(col, row, c, r, frame)
                out.points[out.index(column: col, row: row)] = kept
            }
        }
        return out.validated()
    }

    /// Tones assigned to every point by `mode` (stored as the new auto-fill mode) from the usable tones and their
    /// weights. Positions and the points' own values are kept.
    public func autoFilled(_ mode: AutoFill, tones table: ToneTable, seed: UInt64) -> MeshParams {
        var p = self
        p.autoFill = mode
        let tones = table.usable.filter { $0.weight > 0 }
        let pool = tones.isEmpty ? table.usable : tones
        guard !pool.isEmpty else { return p }
        let n = points.count
        let refs = pool.map { ToneRef(tone: $0.id, lightness: $0.lab.L) }
        let weights = tones.isEmpty ? pool.map { _ in 1.0 } : pool.map(\.weight)
        var assigned = [Int](repeating: 0, count: n)
        switch mode {
        case .even:
            // Smooth weighted round robin: equal weights cycle in tone order.
            var current = [Double](repeating: 0, count: pool.count)
            let total = weights.reduce(0, +)
            for i in 0..<n {
                for k in current.indices { current[k] += weights[k] }
                // Safe: the pool is not empty.
                let pick = current.indices.max { current[$0] < current[$1] || (current[$0] == current[$1] && $0 > $1) }!
                current[pick] -= total
                assigned[i] = pick
            }
        case .diagonal, .centreLight:
            let counts = Self.apportion(n, weights)
            let byLight = pool.indices.sorted { pool[$0].lab.L != pool[$1].lab.L ? pool[$0].lab.L > pool[$1].lab.L : $0 < $1 }
            let sequence = byLight.flatMap { [Int](repeating: $0, count: counts[$0]) }
            let cx = Double(columns - 1) / 2, cy = Double(rows - 1) / 2
            func key(_ i: Int) -> Double {
                let c = Double(i % columns), r = Double(i / columns)
                return mode == .diagonal ? c + r : ((c - cx) * (c - cx) + (r - cy) * (r - cy)).squareRoot()
            }
            let order = (0..<n).sorted { key($0) != key($1) ? key($0) < key($1) : $0 < $1 }
            for (slot, i) in order.enumerated() { assigned[i] = sequence[slot] }
        case .random:
            var rng = SplitMix64(seed: seed ^ 0x6d65_7368_6669_6c6c)
            let total = weights.reduce(0, +)
            for i in 0..<n {
                var x = Double(rng.next() >> 11) / Double(1 << 53) * total
                var pick = pool.count - 1
                for k in weights.indices {
                    if x < weights[k] { pick = k; break }
                    x -= weights[k]
                }
                assigned[i] = pick
            }
        }
        for i in 0..<n { p.points[i].tone = refs[assigned[i]] }
        return p
    }

    /// `n` slots split by weight, largest remainders first (ties to the earlier tone).
    static func apportion(_ n: Int, _ weights: [Double]) -> [Int] {
        let total = weights.reduce(0, +)
        let exact = weights.map { total > 0 ? Double(n) * $0 / total : Double(n) / Double(weights.count) }
        var counts = exact.map { Int($0.rounded(.down)) }
        let order = exact.indices.sorted {
            let a = exact[$0] - Double(counts[$0]), b = exact[$1] - Double(counts[$1])
            return a != b ? a > b : $0 < $1
        }
        var left = n - counts.reduce(0, +)
        for k in order where left > 0 {
            counts[k] += 1
            left -= 1
        }
        return counts
    }
}
