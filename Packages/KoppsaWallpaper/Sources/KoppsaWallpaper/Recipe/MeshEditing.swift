import Foundation

/// What the editor's mesh handles need (doc 10, 3.1 and 4.4; screen 73): the points where the image draws them, the
/// bent grid lines through them, each point's tangent, and inserting a row or a column where a grid line was clicked.
/// Everything comes from `MeshGeometry`, so the handles sit exactly on the rendered grid.
public enum MeshGrid {
    /// The positions the image draws (stored positions moved by warp), row by row.
    public static func drawnPositions(_ m: MeshParams, seed: UInt64) -> [WorkingPoint] {
        MeshGeometry.warpedPositions(m.validated(), seed: seed).map { WorkingPoint(x: $0.x, y: $0.y) }
    }

    /// The row (u) and column (v) tangents the image uses at each drawn point, in working units per cell.
    public static func tangents(_ m: MeshParams, seed: UInt64) -> (u: [WorkingPoint], v: [WorkingPoint]) {
        let v = m.validated()
        let (tu, tv) = MeshGeometry.tangents(v, MeshGeometry.warpedPositions(v, seed: seed))
        return (tu.map { WorkingPoint(x: $0.x, y: $0.y) }, tv.map { WorkingPoint(x: $0.x, y: $0.y) })
    }

    /// The automatic tangents (angle 0, length 1) at the drawn points: what a point's tangent angle and length are
    /// measured against.
    public static func automaticTangents(_ m: MeshParams, seed: UInt64) -> (u: [WorkingPoint], v: [WorkingPoint]) {
        var plain = m.validated()
        for i in plain.points.indices {
            plain.points[i].tangentAngle = 0
            plain.points[i].tangentLength = 1
        }
        // Warp does not depend on the tangents, so the drawn positions are the same.
        return tangents(plain, seed: seed)
    }

    /// One curve of the grid: along a row (`horizontal`) or a column, between point `index` and the next point on it.
    public struct Segment: Sendable, Hashable {
        public let horizontal: Bool
        /// The row (horizontal) or column (vertical) the curve runs along.
        public let line: Int
        /// The column (horizontal) or row (vertical) the segment starts at.
        public let from: Int
        /// `samples + 1` points from one grid point to the next.
        public let points: [WorkingPoint]
    }

    /// Every grid line as Hermite curves, the way the patches' edges are drawn.
    public static func segments(_ m: MeshParams, seed: UInt64, samples: Int = 16) -> [Segment] {
        let v = m.validated()
        let pos = MeshGeometry.warpedPositions(v, seed: seed)
        let (tu, tv) = MeshGeometry.tangents(v, pos)
        let c = v.columns, r = v.rows, n = max(samples, 1)
        func hermite(_ p0: SIMD2<Double>, _ p1: SIMD2<Double>, _ t0: SIMD2<Double>, _ t1: SIMD2<Double>) -> [WorkingPoint] {
            (0...n).map { k in
                let s = Double(k) / Double(n), s2 = s * s, s3 = s2 * s
                let p = (2 * s3 - 3 * s2 + 1) * p0 + (-2 * s3 + 3 * s2) * p1 + (s3 - 2 * s2 + s) * t0 + (s3 - s2) * t1
                return WorkingPoint(x: p.x, y: p.y)
            }
        }
        var out = [Segment]()
        for row in 0..<r {
            for col in 0..<(c - 1) {
                let a = row * c + col, b = a + 1
                out.append(Segment(horizontal: true, line: row, from: col, points: hermite(pos[a], pos[b], tu[a], tu[b])))
            }
        }
        for col in 0..<c {
            for row in 0..<(r - 1) {
                let a = row * c + col, b = a + c
                out.append(Segment(horizontal: false, line: col, from: row, points: hermite(pos[a], pos[b], tv[a], tv[b])))
            }
        }
        return out
    }
}

extension MeshParams {
    /// A column inserted between columns `after` and `after + 1`, a share `t` (0...1) of the way across: each new
    /// point sits that share between its two neighbours on its row and copies the nearer one's tone, spread, pinch
    /// and opacity, tangents automatic. Every existing point keeps its place, tone and values. Nil at six columns.
    public func insertingColumn(after col: Int, at t: Double) -> MeshParams? {
        guard columns < Self.sideRange.upperBound, (0..<(columns - 1)).contains(col) else { return nil }
        let share = min(max(t, 0.05), 0.95)
        var pts = [MeshPoint]()
        for row in 0..<rows {
            for c in 0..<columns {
                pts.append(points[index(column: c, row: row)])
                if c == col {
                    let a = points[index(column: col, row: row)], b = points[index(column: col + 1, row: row)]
                    pts.append(Self.between(a, b, share))
                }
            }
        }
        var p = self
        p.columns += 1
        p.points = pts
        return p.validated()
    }

    /// A row inserted between rows `after` and `after + 1`, as `insertingColumn`. Nil at six rows.
    public func insertingRow(after row: Int, at t: Double) -> MeshParams? {
        guard rows < Self.sideRange.upperBound, (0..<(rows - 1)).contains(row) else { return nil }
        let share = min(max(t, 0.05), 0.95)
        var pts = [MeshPoint]()
        for r in 0..<rows {
            for c in 0..<columns { pts.append(points[index(column: c, row: r)]) }
            if r == row {
                for c in 0..<columns {
                    let a = points[index(column: c, row: row)], b = points[index(column: c, row: row + 1)]
                    pts.append(Self.between(a, b, share))
                }
            }
        }
        var p = self
        p.rows += 1
        p.points = pts
        return p.validated()
    }

    private static func between(_ a: MeshPoint, _ b: MeshPoint, _ t: Double) -> MeshPoint {
        var q = t < 0.5 ? a : b
        q.position = WorkingPoint(x: a.position.x + (b.position.x - a.position.x) * t,
                                  y: a.position.y + (b.position.y - a.position.y) * t)
        q.tangentAngle = 0
        q.tangentLength = 1
        return q
    }
}
