import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// K2c: Flow (doc 10, 4.11 and 7.5). All from Fuji dawn.
@Suite struct FlowTests {
    static let line = FlowPush(points: (0..<30).map { WorkingPoint(x: 0.25 + 0.5 * Double($0) / 29, y: 0.5) },
                               radius: 0.05, strength: 1)

    @Test func defaultFollowsTheDoc() throws {
        let p = WP.flowParams(try WP.flow())
        #expect(p.scale == 0.5 && p.swirl == 0.6 && p.detail == 3 && p.stretchAmount == 0 && p.contrast == 0.45)
        #expect(p.pushes.isEmpty)
        #expect(p.stops.map { WP.name(of: $0.tone) } == ["Snow", "Sunrise", "Reed", "Fuji", "Night"])
        #expect(p.stops.map(\.position) == [0, 0.25, 0.5, 0.75, 1])
    }

    @Test func sameRecipeSameBytesAndTheSeedMovesOnlyTheField() throws {
        let r = try WP.flow { $0.pushes = WP.threeStrokes }
        #expect(try WP.render(r, 160, 100) == (try WP.render(r, 160, 100)))
        let other = try WP.flow(seed: 7) { $0.pushes = WP.threeStrokes }
        #expect(WP.flowParams(other).stops == WP.flowParams(r).stops)
        #expect(AuroraTests.changed(try WP.render(r, 160, 100), try WP.render(other, 160, 100)).count > 1000)
    }

    /// Working-space distance from a point to a push's path.
    static func distance(_ x: Double, _ y: Double, to push: FlowPush) -> Double {
        zip(push.points, push.points.dropFirst()).map { a, b in
            let abx = b.x - a.x, aby = b.y - a.y, len2 = abx * abx + aby * aby
            let s = len2 > 0 ? min(max(((x - a.x) * abx + (y - a.y) * aby) / len2, 0), 1) : 0
            return hypot(x - (a.x + s * abx), y - (a.y + s * aby))
        }.min()!
    }

    @Test func aPushChangesOnlyNearItsStroke() throws {
        let n = 300
        let plain = try WP.render(try WP.flow(), n, n)
        let pushed = try WP.render(try WP.flow { $0.pushes = [Self.line] }, n, n)
        var near = 0
        for (x, y) in AuroraTests.changed(plain, pushed) {
            let d = Self.distance((Double(x) + 0.5) / Double(n), (Double(y) + 0.5) / Double(n), to: Self.line)
            #expect(d <= 2 * Self.line.radius, "\(x), \(y) changed \(d) from the stroke")
            near += 1
        }
        #expect(near > 500)
    }

    @Test func pushesAreOrderDependent() throws {
        let cross = FlowPush(points: (0..<30).map { WorkingPoint(x: 0.5, y: 0.25 + 0.5 * Double($0) / 29) }, radius: 0.08, strength: 1)
        let a = try WP.render(try WP.flow { $0.pushes = [Self.line, cross] }, 200, 200)
        let b = try WP.render(try WP.flow { $0.pushes = [cross, Self.line] }, 200, 200)
        #expect(AuroraTests.changed(a, b).count > 50)
    }

    @Test func clearedGivesTheNoPushImage() throws {
        let pushed = try WP.flow { $0.pushes = WP.threeStrokes }
        var cleared = pushed
        cleared.set(\.formParams, .flow(WP.flowParams(pushed).cleared()))
        #expect(WP.flowParams(cleared).pushes.isEmpty)
        #expect(try WP.render(cleared, 200, 120) == (try WP.render(try WP.flow(), 200, 120)))
    }

    @Test func the65thPushMergesTheOldestTwo() throws {
        var p = WP.flowParams(try WP.flow())
        for k in 0..<64 {
            let y = Double(k) / 64
            p = p.adding(FlowPush(points: [WorkingPoint(x: 0.1, y: y), WorkingPoint(x: 0.9, y: y)],
                                  radius: 0.01 + 0.001 * Double(k), strength: k.isMultiple(of: 2) ? 0.2 : 0.8))
        }
        #expect(p.pushes.count == 64)
        let first = p.pushes[0], second = p.pushes[1]
        let more = p.adding(Self.line)
        #expect(more.pushes.count == 64)
        #expect(more.pushes[0].points == first.points + second.points)
        #expect(more.pushes[0].radius == max(first.radius, second.radius))
        #expect(abs(more.pushes[0].strength - 0.5) < 1e-12)
        #expect(Array(more.pushes[1..<63]) == Array(p.pushes[2...]))
        #expect(more.pushes.last == Self.line)
    }

    @Test func validationClampsPushes() {
        let p = FlowParams(stops: WP.flowParams(try! WP.flow()).stops, pushes: [
            FlowPush(points: [WorkingPoint(x: 0.5, y: 0.5)]),
            FlowPush(points: (0..<600).map { WorkingPoint(x: Double($0) / 600, y: 3) }, radius: 9, strength: -1),
        ]).validated()
        #expect(p.pushes.count == 1)
        #expect(p.pushes[0].points.count == 256 && p.pushes[0].points.allSatisfy { $0.y == 1.5 })
        #expect(p.pushes[0].radius == 0.5 && p.pushes[0].strength == 0)
    }

    /// Pixels between two stop tones (nearer than 0.03 to none of them).
    static func blended(_ px: Pixels, _ labs: [OKLab]) -> Int {
        var n = 0
        for y in 0..<px.height { for x in 0..<px.width where !labs.contains(where: { BandsTests.shows(px, x, y, $0) }) { n += 1 } }
        return n
    }

    @Test func contrastNarrowsTheBlends() throws {
        let labs = WP.flowParams(try WP.flow()).stops.map { K2b.lab($0.tone) }
        let soft = Self.blended(try WP.render(try WP.flow { $0.contrast = 0 }, 240, 150), labs)
        let sharp = Self.blended(try WP.render(try WP.flow { $0.contrast = 1 }, 240, 150), labs)
        #expect(sharp * 3 < soft, "blended pixels: \(soft) at contrast 0, \(sharp) at 1")
    }
}
