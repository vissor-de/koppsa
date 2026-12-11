import Foundation
@testable import KoppsaWallpaper
import Testing

/// K4: the Mesh frame (doc 10 7.2), the rectangle of the working square the mesh is laid out on.
@Suite struct MeshFrameTests {
    static func params() throws -> MeshParams {
        guard case .mesh(let m) = try WP.mesh().formParams else { throw CancellationError() }
        return m
    }

    @Test func aRecipeWithoutAFrameDecodesAsTheFullSquare() throws {
        var m = try Self.params()
        m.frame = .crop(aspect: 1.6)
        let data = try JSONEncoder().encode(m)
        var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["frame"] != nil)
        json.removeValue(forKey: "frame")
        let old = try JSONDecoder().decode(MeshParams.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.frame == .full)
        #expect(try JSONDecoder().decode(MeshParams.self, from: data).frame == m.frame)
    }

    @Test func theCropIsTheCentredRectangleOfTheAspect() {
        let wide = MeshFrame.crop(aspect: 1.6)
        #expect(wide.x == 0 && wide.width == 1 && abs(wide.height - 0.625) < 1e-12 && abs(wide.y - 0.1875) < 1e-12)
        let tall = MeshFrame.crop(aspect: 0.5)
        #expect(tall.y == 0 && tall.height == 1 && abs(tall.width - 0.5) < 1e-12 && abs(tall.x - 0.25) < 1e-12)
        #expect(MeshFrame.crop(aspect: 1) == .full)
    }

    @Test func cornersPinAndEdgePointsSlideAlongTheFrame() throws {
        let m0 = try Self.params()
        let frame = MeshFrame.crop(aspect: 1.6)
        let m = MeshParams(columns: 4, rows: 3, tone: m0.points[0].tone, frame: frame)
        var bent = m
        for i in bent.points.indices { bent.points[i].position = WorkingPoint(x: 0.97, y: 0.02) }
        let v = bent.validated()
        for r in 0..<m.rows {
            for c in 0..<m.columns {
                let p = v.points[v.index(column: c, row: r)].position
                let corner = (c == 0 || c == m.columns - 1) && (r == 0 || r == m.rows - 1)
                if corner { #expect(p == m.home(column: c, row: r)) }
                if r == 0 { #expect(abs(p.y - frame.y) < 1e-12) }
                if r == m.rows - 1 { #expect(abs(p.y - (frame.y + frame.height)) < 1e-12) }
                if c == 0 { #expect(abs(p.x - frame.x) < 1e-12) }
                if c == m.columns - 1 { #expect(abs(p.x - (frame.x + frame.width)) < 1e-12) }
                // Edge points stay within their edge's span.
                if r == 0 || r == m.rows - 1 { #expect(p.x >= frame.x - 1e-12 && p.x <= frame.x + frame.width + 1e-12) }
                if c == 0 || c == m.columns - 1 { #expect(p.y >= frame.y - 1e-12 && p.y <= frame.y + frame.height + 1e-12) }
            }
        }
        // Relax and a new size lay out on the frame too.
        let relaxed = v.relaxed()
        #expect(relaxed.points[relaxed.index(column: 1, row: 1)].position == relaxed.home(column: 1, row: 1))
        #expect(abs(m.home(column: 0, row: 0).y - frame.y) < 1e-12)
    }
}
