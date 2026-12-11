import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K2: Conic (doc 10, 4.3 and 7.2). No window is ever opened.
@Suite struct ConicTests {
    /// Doc 10, 4.3: centre 50 % / 55 %, full sweep, hue order (near-greys after, light to dark).
    @Test func defaultIsHueOrder() throws {
        guard case .conic(let p) = try WP.conic().formParams else { Issue.record("not conic"); return }
        #expect(p.center == WorkingPoint(x: 0.50, y: 0.55))
        #expect(p.startAngle == 200 && p.sweep == 360 && p.centreSoftness == 0.4 && p.repeatCount == 1)
        #expect(p.stops.map(\.position) == [0, 0.2, 0.4, 0.6, 0.8])
        let tones = p.stops.map { ref in WP.palette.tones.first { $0.id == ref.tone.tone }! }
        let coloured = tones.prefix { $0.color.C >= 0.03 }
        #expect(coloured.map(\.color.h) == coloured.map(\.color.h).sorted())
        #expect(tones.dropFirst(coloured.count).allSatisfy { $0.color.C < 0.03 })
        #expect(Set(tones.map(\.id)) == Set(WP.palette.tones.map(\.id)))
    }

    /// Pixels just either side of a ray from the centre, at several distances.
    static func across(_ px: Pixels, centre: CGPoint, angle: Double) -> Int {
        let a = angle * .pi / 180
        let dir = CGPoint(x: sin(a), y: -cos(a)), side = CGPoint(x: cos(a), y: sin(a))
        var worst = 0
        for r in stride(from: 30.0, through: 80, by: 10) {
            let p = CGPoint(x: centre.x + dir.x * r, y: centre.y + dir.y * r)
            let a = px[Int(p.x - side.x * 1.5), Int(p.y - side.y * 1.5)]
            let b = px[Int(p.x + side.x * 1.5), Int(p.y + side.y * 1.5)]
            worst = max(worst, Pixels.diff(a, b))
        }
        return worst
    }

    @Test func fullSweepHasNoSeam() throws {
        let snow = WP.tone("Snow")
        let recipe = try WP.conic {
            $0.centreSoftness = 0
            $0.stops = [GradientStop(position: 0, tone: ToneRef(snow)), GradientStop(position: 0.4, tone: ToneRef(WP.tone("Reed"))),
                        GradientStop(position: 0.7, tone: ToneRef(WP.tone("Fuji"))), GradientStop(position: 1, tone: ToneRef(snow))]
        }
        let px = try WP.render(recipe, 320, 200)
        // Centre (0.50, 0.55) of the working square: pixel (160, 116).
        #expect(Self.across(px, centre: CGPoint(x: 160, y: 116), angle: 200) <= 2)
    }

    @Test func halfSweepHasNoSeamAtEitherEnd() throws {
        let px = try WP.render(try WP.conic { $0.sweep = 180; $0.centreSoftness = 0 }, 320, 200)
        #expect(Self.across(px, centre: CGPoint(x: 160, y: 116), angle: 200) <= 3)
        #expect(Self.across(px, centre: CGPoint(x: 160, y: 116), angle: 20) <= 3)
    }

    /// Three repeats: turning the start by one sector (120 degrees) gives the same picture; by half a sector not.
    @Test func repeatsAreIdenticalSectors() throws {
        func render(_ start: Double) throws -> Pixels {
            try WP.render(try WP.conic { $0.repeatCount = 3; $0.startAngle = start; $0.centreSoftness = 0 }, 300, 300)
        }
        let a = try render(10), b = try render(130), c = try render(70)
        #expect(WP.compare(a, b).worst <= 1)
        #expect(WP.compare(a, c).worst > 40)
    }

    @Test func centreSoftnessOnlyChangesTheCentre() throws {
        let hard = try WP.render(try WP.conic { $0.centreSoftness = 0 }, 320, 200)
        let soft = try WP.render(try WP.conic { $0.centreSoftness = 1 }, 320, 200)
        // Radius 0.35 of the short side: 70 px around (160, 116).
        var outside = 0
        for y in 0..<200 {
            for x in 0..<320 where hypot(Double(x) + 0.5 - 160, Double(y) + 0.5 - 116) > 71 {
                outside = max(outside, Pixels.diff(hard[x, y], soft[x, y]))
            }
        }
        #expect(outside == 0)
        #expect(Pixels.diff(hard[150, 110], soft[150, 110]) > 10)
    }
}

/// K2: Mesh (doc 10, 4.4 and 7.2).
@Suite struct MeshTests {
    @Test func defaultIsDocumented() throws {
        let m = WP.meshParams(try WP.mesh())
        #expect(m.columns == 4 && m.rows == 4 && m.points.count == 16)
        #expect(m.autoFill == .diagonal && m.warp == 0.35 && m.smoothness == 0.70)
        #expect(m.points.allSatisfy { $0.spread == 1 && $0.pinch == 0.3 && $0.tangentAngle == 0 && $0.tangentLength == 1 && $0.opacity == 1 })
        #expect(m == m.relaxed())
    }

    @Test func cornersAndEdgesStayPinned() throws {
        var m = WP.meshParams(try WP.mesh())
        for i in m.points.indices { m.points[i].position = WorkingPoint(x: 0.4, y: 0.6) }
        let v = m.validated()
        #expect(v.points[0].position == WorkingPoint(x: 0, y: 0))
        #expect(v.points[15].position == WorkingPoint(x: 1, y: 1))
        #expect(v.points[1].position == WorkingPoint(x: 0.4, y: 0))      // top edge: y pinned
        #expect(v.points[4].position == WorkingPoint(x: 0, y: 0.6))      // left edge: x pinned
        #expect(v.points[5].position == WorkingPoint(x: 0.4, y: 0.6))    // interior: free
    }

    @Test func warpNeverMovesCorners() throws {
        var m = WP.meshParams(try WP.mesh())
        m.warp = 1
        let pos = MeshGeometry.warpedPositions(m, seed: 7)
        for i in [0, 3, 12, 15] { #expect(pos[i] == SIMD2(m.points[i].position.x, m.points[i].position.y)) }
        #expect(pos[1].y == 0 && pos[1].x != m.points[1].position.x)
        #expect(pos[4].x == 0 && pos[4].y != m.points[4].position.y)
        #expect(pos[5] != SIMD2(m.points[5].position.x, m.points[5].position.y))
        // Stored positions never change.
        #expect(m.points == WP.meshParams(try WP.mesh()).points)
    }

    static func changed(_ a: Pixels, _ b: Pixels) -> Int {
        var n = 0
        for y in 0..<a.height { for x in 0..<a.width where Pixels.diff(a[x, y], b[x, y]) > 2 { n += 1 } }
        return n
    }

    @Test func widerSpreadReachesFurther() throws {
        let base = try WP.render(try WP.mesh { $0.warp = 0 }, 240, 240)
        let wide = try WP.render(try WP.mesh { $0.warp = 0; $0.points[5].spread = 3 }, 240, 240)
        let narrow = try WP.render(try WP.mesh { $0.warp = 0; $0.points[5].spread = 0.5 }, 240, 240)
        #expect(Self.changed(base, wide) > Self.changed(base, narrow))
    }

    /// Point (1, 1) Snow among Night: with pinch 1 the colour holds flat around the point.
    @Test func pinchMakesAPlateau() throws {
        let snow = ToneRef(WP.tone("Snow")), night = ToneRef(WP.tone("Night"))
        func drop(_ pinch: Double, neighbours: Double = 0) throws -> Double {
            let px = try WP.render(try WP.mesh {
                $0.warp = 0
                for i in $0.points.indices { $0.points[i].tone = night; $0.points[i].pinch = neighbours }
                $0.points[5].tone = snow
                $0.points[5].pinch = pinch
            }, 300, 300)
            // The point sits at (100, 100); 0.3 of a cell away is 30 px. Averages, so the dither does not count:
            // a 5 x 5 patch on the point against 64 pixels on the circle 30 px away.
            var centre = 0.0, ring = 0.0
            for dy in -2...2 { for dx in -2...2 { centre += px.oklch(x: 100 + dx, y: 100 + dy).L / 25 } }
            for k in 0..<64 {
                let a = Double(k) / 64 * 2 * .pi
                ring += px.oklch(x: 100 + Int((30 * cos(a)).rounded()), y: 100 + Int((30 * sin(a)).rounded())).L / 64
            }
            return centre - ring
        }
        // Neighbours at pinch 0, so only the point's own pinch differs: measured 0.29 of the soft drop.
        let soft = try drop(0), plateau = try drop(1)
        #expect(plateau < soft / 2)
        // Among neighbours at the default pinch 0.3 their own sharp falloff makes most of the drop near the point:
        // pinch 1 still flattens it (measured 0.73), but cannot halve it at any boost (3 to 20 tried in K2c).
        let softAmongDefaults = try drop(0, neighbours: 0.3), plateauAmongDefaults = try drop(1, neighbours: 0.3)
        #expect(plateauAmongDefaults < 0.8 * softAmongDefaults)
    }

    @Test func tangentsBendTheImage() throws {
        let base = try WP.render(try WP.mesh(), 240, 160)
        #expect(try WP.render(try WP.mesh { $0.points[5].tangentAngle = 30 }, 240, 160) != base)
        #expect(try WP.render(try WP.mesh { $0.points[6].tangentLength = 1.8 }, 240, 160) != base)
    }

    @Test func relaxedIsARegularGrid() throws {
        var m = WP.meshParams(try WP.mesh())
        m.points[5].position = WorkingPoint(x: 0.5, y: 0.2)
        m.points[5].tangentAngle = 40
        m.points[5].spread = 2
        let r = m.relaxed()
        for (i, p) in r.points.enumerated() {
            #expect(p.position == WorkingPoint(x: Double(i % 4) / 3, y: Double(i / 4) / 3))
            #expect(p.tangentAngle == 0 && p.tangentLength == 1)
        }
        #expect(r.points[5].spread == 2)
        #expect(r.points.map(\.tone) == m.points.map(\.tone))
    }

    @Test func resizeKeepsTheTonesThatStillExist() throws {
        var m = WP.meshParams(try WP.mesh())
        m.points[5].tone = ToneRef(WP.tone("Sunrise"))
        let table = ToneTable(palette: WP.palette)
        let big = m.resized(columns: 5, rows: 6, tones: table, seed: 42)
        #expect(big.columns == 5 && big.rows == 6 && big.points.count == 30)
        for r in 0..<4 { for c in 0..<4 { #expect(big.points[big.index(column: c, row: r)].tone == m.points[m.index(column: c, row: r)].tone) } }
        let filled = m.resized(columns: 5, rows: 6, tones: table, seed: 42).points[big.index(column: 4, row: 5)].tone
        #expect(filled == m.autoFilled(.diagonal, tones: table, seed: 42).resized(columns: 5, rows: 6, tones: table, seed: 42)
            .points[big.index(column: 4, row: 5)].tone)
        let small = m.resized(columns: 2, rows: 3, tones: table, seed: 42)
        #expect(small.points[small.index(column: 1, row: 1)].tone == m.points[5].tone)
        #expect(small.points.last?.position == WorkingPoint(x: 1, y: 1))
    }

    /// Doc 10, 3.5 and 4.4 on Fuji dawn (16 points, five tones at weight 1: Snow 4, the others 3 each).
    @Test func autoFillOrders() throws {
        let table = ToneTable(palette: WP.palette)
        let m = WP.meshParams(try WP.mesh())
        let even = m.autoFilled(.even, tones: table, seed: 1).points.map { WP.name(of: $0.tone)! }
        #expect(Array(even.prefix(7)) == ["Snow", "Sunrise", "Reed", "Fuji", "Night", "Snow", "Sunrise"])

        let diagonal = m.autoFilled(.diagonal, tones: table, seed: 1).points
        #expect(WP.name(of: diagonal[0].tone) == "Snow")
        #expect(WP.name(of: diagonal[15].tone) == "Night")
        let byDiagonal = (0..<16).sorted { ($0 % 4 + $0 / 4, $0) < ($1 % 4 + $1 / 4, $1) }.map { diagonal[$0].tone.lightness }
        #expect(byDiagonal == byDiagonal.sorted(by: >))

        let centre = m.autoFilled(.centreLight, tones: table, seed: 1).points
        #expect([5, 6, 9, 10].allSatisfy { WP.name(of: centre[$0].tone) == "Snow" })
        #expect(WP.name(of: centre[15].tone) == "Night")

        let random = m.autoFilled(.random, tones: table, seed: 1).points.map(\.tone)
        #expect(random == m.autoFilled(.random, tones: table, seed: 1).points.map(\.tone))
        #expect(random != m.autoFilled(.random, tones: table, seed: 2).points.map(\.tone))
        #expect(Set(random.map(\.tone)).isSubset(of: Set(WP.palette.tones.map(\.id))))

        // Weights: a tone at weight 0 is left out; a tone switched off too.
        var settings = ToneSettings(order: WP.palette.tones.map(\.id))
        settings.entries[0].weight = 0
        settings.entries[1].enabled = false
        let some = m.autoFilled(.even, tones: ToneTable(palette: WP.palette, settings: settings), seed: 1).points
        #expect(!some.contains { ["Snow", "Sunrise"].contains(WP.name(of: $0.tone)) })
    }

    @Test func sameRecipeSameBytes() throws {
        var r = try WP.mesh()
        r.set(\.finish, WP.fullFinish)
        #expect(try WP.render(r, 480, 300) == WP.render(r, 480, 300))
    }

    @Test func roundTripsAndClamps() throws {
        var r = try WP.mesh { $0.points[5].spread = 9; $0.warp = 4; $0.columns = 9 }
        let m = WP.meshParams(r)
        #expect(m.points[5].spread == 3 && m.warp == 1 && m.columns == 6 && m.points.count == 24)
        r = try WP.mesh()
        #expect(try JSONDecoder().decode(WallpaperRecipe.self, from: JSONEncoder().encode(r)) == r)
        let conic = try WP.conic { $0.sweep = 10; $0.repeatCount = 9 }
        guard case .conic(let p) = conic.formParams else { return }
        #expect(p.sweep == 90 && p.repeatCount == 6)
        #expect(try JSONDecoder().decode(WallpaperRecipe.self, from: JSONEncoder().encode(conic)) == conic)
    }
}
