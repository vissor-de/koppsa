import Foundation
import KoppsaEngine

/// The bent grid of a mesh (doc 10, 7.2): warp, tangents, and the triangles the render pipeline draws.
enum MeshGeometry {
    /// Quads per patch side.
    static let tessellation = 32
    /// How far past the frame the border strips reach, in working units (so rotation, zoom and any output aspect
    /// never show a gap, whatever the mesh's frame).
    static let skirt = 4.0

    typealias Vec = SIMD2<Double>

    /// The positions drawn: the stored ones, moved by warp x 0.18 of a cell in a direction from the seed and the
    /// point's index. Interior points move freely, edge points along their edge, corners never.
    static func warpedPositions(_ m: MeshParams, seed: UInt64) -> [Vec] {
        let f = m.frame
        let cellW = f.width / Double(m.columns - 1), cellH = f.height / Double(m.rows - 1)
        return m.points.enumerated().map { i, point in
            var p = Vec(point.position.x, point.position.y)
            let pin = m.pin(column: i % m.columns, row: i / m.columns)
            guard m.warp > 0, pin != .corner else { return p }
            var rng = SplitMix64(seed: seed &+ 0x9e37_79b9_7f4a_7c15 &* UInt64(i + 1))
            let angle = Double(rng.next() >> 11) / Double(1 << 53) * 2 * .pi
            let d = Vec(m.warp * 0.18 * cellW * cos(angle), m.warp * 0.18 * cellH * sin(angle))
            switch pin {
            case .horizontalEdge: p.x += d.x
            case .verticalEdge: p.y += d.y
            case .free: p += d
            case .corner: break
            }
            return Vec(min(max(p.x, f.x), f.x + f.width), min(max(p.y, f.y), f.y + f.height))
        }
    }

    /// Row (u) and column (v) tangents per point: Catmull-Rom from the neighbours (one-sided at the edges), turned by
    /// the point's tangentAngle and scaled by its tangentLength. A tangent that runs along the frame's edge is never
    /// turned, so the frame stays covered.
    static func tangents(_ m: MeshParams, _ pos: [Vec]) -> (u: [Vec], v: [Vec]) {
        let c = m.columns, r = m.rows
        func at(_ col: Int, _ row: Int) -> Vec { pos[row * c + col] }
        var tu = [Vec](), tv = [Vec]()
        for i in pos.indices {
            let col = i % c, row = i / c
            var u = col == 0 ? at(1, row) - at(0, row)
                : col == c - 1 ? at(col, row) - at(col - 1, row) : (at(col + 1, row) - at(col - 1, row)) / 2
            var v = row == 0 ? at(col, 1) - at(col, 0)
                : row == r - 1 ? at(col, row) - at(col, row - 1) : (at(col, row + 1) - at(col, row - 1)) / 2
            let point = m.points[i]
            let a = point.tangentAngle * .pi / 180
            func turn(_ t: Vec) -> Vec { Vec(t.x * cos(a) - t.y * sin(a), t.x * sin(a) + t.y * cos(a)) }
            let pin = m.pin(column: col, row: row)
            if pin != .corner && pin != .horizontalEdge { u = turn(u) }
            if pin != .corner && pin != .verticalEdge { v = turn(v) }
            tu.append(u * point.tangentLength)
            tv.append(v * point.tangentLength)
        }
        return (tu, tv)
    }

    /// Triangles (x, y in working space; u, v in grid cells): the border strips first, then each patch, a bicubic
    /// Hermite (Ferguson) patch through its four points with their tangents, cut into 32 x 32 quads.
    static func triangles(_ m: MeshParams, seed: UInt64) -> [SIMD4<Float>] {
        let pos = warpedPositions(m, seed: seed)
        let (tu, tv) = tangents(m, pos)
        let c = m.columns, n = tessellation
        func h(_ s: Double) -> (Double, Double, Double, Double) {
            let s2 = s * s, s3 = s2 * s
            return (2 * s3 - 3 * s2 + 1, -2 * s3 + 3 * s2, s3 - 2 * s2 + s, s3 - s2)
        }
        /// The point at (s, t) of the patch whose top left point is (col, row).
        func surface(_ col: Int, _ row: Int, _ s: Double, _ t: Double) -> Vec {
            let i00 = row * c + col, i10 = i00 + 1, i01 = i00 + c, i11 = i01 + 1
            let (a0, a1, a2, a3) = h(s), (b0, b1, b2, b3) = h(t)
            var p = a0 * b0 * pos[i00] + a1 * b0 * pos[i10] + a0 * b1 * pos[i01] + a1 * b1 * pos[i11]
            p += a2 * b0 * tu[i00] + a3 * b0 * tu[i10] + a2 * b1 * tu[i01] + a3 * b1 * tu[i11]
            p += a0 * b2 * tv[i00] + a1 * b2 * tv[i10] + a0 * b3 * tv[i01] + a1 * b3 * tv[i11]
            return p
        }
        var out = [SIMD4<Float>]()
        out.reserveCapacity((c - 1) * (m.rows - 1) * n * n * 6 + 8 * (c + m.rows) * n * 6)
        func vertex(_ p: Vec, _ u: Double, _ v: Double) -> SIMD4<Float> { SIMD4(Float(p.x), Float(p.y), Float(u), Float(v)) }
        func quad(_ a: SIMD4<Float>, _ b: SIMD4<Float>, _ cc: SIMD4<Float>, _ d: SIMD4<Float>) {
            out += [a, b, cc, a, cc, d]
        }

        // Border strips: each frame edge pushed outward, keeping the edge's grid coordinates.
        let lastC = Double(c - 1), lastR = Double(m.rows - 1)
        func edge(_ samples: [(Vec, Double, Double)], _ normal: Vec) {
            for k in 1..<samples.count {
                let (p0, u0, v0) = samples[k - 1], (p1, u1, v1) = samples[k]
                quad(vertex(p0, u0, v0), vertex(p1, u1, v1), vertex(p1 + normal * skirt, u1, v1),
                     vertex(p0 + normal * skirt, u0, v0))
            }
        }
        var top = [(Vec, Double, Double)](), bottom = top, left = top, right = top
        for col in 0..<(c - 1) {
            for k in 0...n where col == 0 || k > 0 {
                let s = Double(k) / Double(n)
                top.append((surface(col, 0, s, 0), Double(col) + s, 0))
                bottom.append((surface(col, m.rows - 2, s, 1), Double(col) + s, lastR))
            }
        }
        for row in 0..<(m.rows - 1) {
            for k in 0...n where row == 0 || k > 0 {
                let t = Double(k) / Double(n)
                left.append((surface(0, row, 0, t), 0, Double(row) + t))
                right.append((surface(c - 2, row, 1, t), lastC, Double(row) + t))
            }
        }
        edge(top, Vec(0, -1))
        edge(bottom, Vec(0, 1))
        edge(left, Vec(-1, 0))
        edge(right, Vec(1, 0))
        for (corner, dx, dy) in [(0, -1.0, -1.0), (c - 1, 1.0, -1.0), ((m.rows - 1) * c, -1.0, 1.0),
                                 (m.rows * c - 1, 1.0, 1.0)] {
            let p = pos[corner], uv = (Double(corner % c), Double(corner / c))
            quad(vertex(p, uv.0, uv.1), vertex(p + Vec(dx * skirt, 0), uv.0, uv.1),
                 vertex(p + Vec(dx, dy) * skirt, uv.0, uv.1), vertex(p + Vec(0, dy * skirt), uv.0, uv.1))
        }

        for row in 0..<(m.rows - 1) {
            for col in 0..<(c - 1) {
                var grid = [SIMD4<Float>]()
                grid.reserveCapacity((n + 1) * (n + 1))
                for j in 0...n {
                    for k in 0...n {
                        let s = Double(k) / Double(n), t = Double(j) / Double(n)
                        grid.append(vertex(surface(col, row, s, t), Double(col) + s, Double(row) + t))
                    }
                }
                for j in 0..<n {
                    for k in 0..<n {
                        let i = j * (n + 1) + k
                        quad(grid[i], grid[i + 1], grid[i + n + 2], grid[i + n + 1])
                    }
                }
            }
        }
        return out
    }
}
