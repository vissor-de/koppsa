import Foundation
@testable import KoppsaWallpaper
import Testing

/// K3b: the grid the handles draw on, and a row or column added on a grid line (doc 10 3.1; screen 73).
@Suite struct MeshEditingTests {
    static func params() throws -> MeshParams {
        guard case .mesh(let m) = try WP.mesh().formParams else { throw CancellationError() }
        return m
    }

    @Test func aColumnGoesInBetweenAndKeepsTheRest() throws {
        let m = try Self.params()
        let wide = try #require(m.insertingColumn(after: 1, at: 0.3))
        #expect(wide.columns == m.columns + 1 && wide.rows == m.rows && wide.points.count == wide.columns * wide.rows)
        for r in 0..<m.rows {
            let a = m.points[m.index(column: 1, row: r)].position
            let b = m.points[m.index(column: 2, row: r)].position
            let new = wide.points[wide.index(column: 2, row: r)]
            #expect(abs(new.position.x - (a.x + (b.x - a.x) * 0.3)) < 1e-9)
            // The nearer neighbour's tone, the automatic tangent.
            #expect(new.tone == m.points[m.index(column: 1, row: r)].tone)
            #expect(new.tangentAngle == 0 && new.tangentLength == 1)
            for c in 0..<m.columns {
                #expect(wide.points[wide.index(column: c <= 1 ? c : c + 1, row: r)] == m.points[m.index(column: c, row: r)])
            }
        }
    }

    @Test func aRowGoesInBetweenAndNeverPastSix() throws {
        let m = try Self.params()
        let tall = try #require(m.insertingRow(after: 2, at: 0.8))
        #expect(tall.rows == m.rows + 1 && tall.points.count == tall.columns * tall.rows)
        #expect(tall.points[tall.index(column: 0, row: 3)].tone == m.points[m.index(column: 0, row: 3)].tone)
        var full = m
        while let next = full.insertingRow(after: 0, at: 0.5) { full = next }
        #expect(full.rows == MeshParams.sideRange.upperBound)
        #expect(m.insertingColumn(after: m.columns - 1, at: 0.5) == nil)
    }

    @Test func theDrawnGridPassesThroughThePoints() throws {
        let m = try Self.params()
        let drawn = MeshGrid.drawnPositions(m, seed: 42)
        let segments = MeshGrid.segments(m, seed: 42)
        #expect(segments.count == m.rows * (m.columns - 1) + m.columns * (m.rows - 1))
        for s in segments {
            let start = s.horizontal ? m.index(column: s.from, row: s.line) : m.index(column: s.line, row: s.from)
            let end = s.horizontal ? m.index(column: s.from + 1, row: s.line) : m.index(column: s.line, row: s.from + 1)
            #expect(hypot(s.points.first!.x - drawn[start].x, s.points.first!.y - drawn[start].y) < 1e-9)
            #expect(hypot(s.points.last!.x - drawn[end].x, s.points.last!.y - drawn[end].y) < 1e-9)
        }
    }
}
