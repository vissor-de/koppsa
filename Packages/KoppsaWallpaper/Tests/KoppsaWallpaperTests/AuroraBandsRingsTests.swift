import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// K2a: Aurora, Bands and Rings (doc 10, 4.5 to 4.7 and 7.3). All from Fuji dawn (Snow, Sunrise, Reed, Fuji, Night).
@Suite struct AuroraTests {
    static let table = ToneTable(palette: WP.palette)

    /// Pixels that differ by more than the dither (2 of 255) between two renders.
    static func changed(_ a: Pixels, _ b: Pixels) -> [(Int, Int)] {
        var out: [(Int, Int)] = []
        for y in 0..<a.height { for x in 0..<a.width where Pixels.diff(a[x, y], b[x, y]) > 2 { out.append((x, y)) } }
        return out
    }

    @Test func defaultIsFiveScreenLightsOverTheDarkestTone() throws {
        let p = WP.auroraParams(try WP.aurora())
        #expect(p.shapes.count == 5)
        #expect(WP.name(of: p.ground) == "Night")
        #expect(p.shapes.allSatisfy { WP.name(of: $0.tone) != "Night" && $0.blend == .screen && $0.softness == 0.8 })
        #expect(p.softness == 0.8 && p.glow == 0.2 && p.drift == 0)
        for i in p.shapes.indices {
            for j in p.shapes.indices where j > i {
                let a = p.shapes[i].center, b = p.shapes[j].center
                #expect(hypot(a.x - b.x, a.y - b.y) >= 0.25)
            }
        }
    }

    @Test func orderMatters() throws {
        let normal = try WP.aurora { p in for i in p.shapes.indices { p.shapes[i].blend = .normal } }
        var swapped = normal
        var p = WP.auroraParams(normal)
        p.shapes.swapAt(0, 1)
        swapped.set(\.formParams, .aurora(p))
        let a = try WP.render(normal, 160, 100), b = try WP.render(swapped, 160, 100)
        #expect(Self.changed(a, b).count > 100)
    }

    /// The ground alone: every light at opacity 0.
    static func groundOnly(_ r: WallpaperRecipe) -> WallpaperRecipe {
        var g = r
        var p = WP.auroraParams(r)
        for i in p.shapes.indices { p.shapes[i].opacity = 0 }
        g.set(\.formParams, .aurora(p))
        return g
    }

    @Test func screenNeverDarkensAndMultiplyNeverLightens() throws {
        for blend in [AuroraShape.Blend.screen, .multiply] {
            let r = try WP.aurora { p in
                p.glow = 0
                for i in p.shapes.indices { p.shapes[i].blend = blend }
            }
            let lit = try WP.render(r, 160, 100), ground = try WP.render(Self.groundOnly(r), 160, 100)
            var moved = 0
            for y in 0..<100 {
                for x in 0..<160 {
                    let d = lit[x, y] &- ground[x, y]
                    if blend == .screen { #expect(min(d.x, d.y, d.z) >= -2, "screen darkened \(x), \(y)") }
                    else { #expect(max(d.x, d.y, d.z) <= 2, "multiply lightened \(x), \(y)") }
                    if max(abs(d.x), abs(d.y), abs(d.z)) > 2 { moved += 1 }
                }
            }
            // Over Night, multiply barely shows, but screen lights most of the frame.
            if blend == .screen { #expect(moved > 160 * 100 / 2) }
        }
    }

    /// Three small round lights: 0 and 1 overlap, 2 stands apart.
    static func threeLights(glow: Double) throws -> WallpaperRecipe {
        try WP.aurora { p in
            p.glow = glow
            p.softness = 0.5
            let tones = p.shapes.map(\.tone)
            p.shapes = [WorkingPoint(x: 0.35, y: 0.5), WorkingPoint(x: 0.48, y: 0.5), WorkingPoint(x: 0.8, y: 0.5)]
                .enumerated().map { i, c in
                    AuroraShape(center: c, size: 0.12, stretch: 1, softness: 0.5, opacity: 1, tone: tones[i], blend: .screen)
                }
        }
    }

    @Test func glowChangesOnlyWhereLightsOverlap() throws {
        let off = try Self.threeLights(glow: 0), on = try Self.threeLights(glow: 1)
        let w = 160, h = 160
        let a = try WP.render(off, w, h), b = try WP.render(on, w, h)
        let p = WP.auroraParams(on)
        let map = CropMap(outputSize: w, h)
        let e = min(max(0.5 * (0.4 + 0.6 * p.softness), 0.02), 1)
        func alpha(_ s: AuroraShape, _ x: Double, _ y: Double) -> Double {
            let r = hypot(x - s.center.x, y - s.center.y) / s.size
            let t = min(max((r - (1 - e)) / e, 0), 1)
            return 1 - t * t * (3 - 2 * t)
        }
        var differs = 0
        for y in 0..<h {
            for x in 0..<w {
                let wx = map.a * (Double(x) + 0.5) + map.b * (Double(y) + 0.5) + map.tx
                let wy = map.c * (Double(x) + 0.5) + map.d * (Double(y) + 0.5) + map.ty
                let covered = p.shapes.reduce(0) { $0 + alpha($1, wx, wy) }
                let d = Pixels.diff(a[x, y], b[x, y])
                if covered <= 1 { #expect(d <= 2, "glow changed \(x), \(y) with summed alpha \(covered)") }
                if d > 2 { differs += 1 }
            }
        }
        #expect(differs > 50)
    }

    @Test func driftMovesLightsAtRenderTimeOnly() throws {
        let still = try WP.aurora()
        let drifting = try WP.aurora { $0.drift = 1 }
        #expect(WP.auroraParams(drifting).shapes.map(\.center) == WP.auroraParams(still).shapes.map(\.center))
        let centers = WP.auroraParams(drifting).driftedCenters(seed: 42)
        for (c, s) in zip(centers, WP.auroraParams(still).shapes) {
            #expect(abs(hypot(c.x - s.center.x, c.y - s.center.y) - 0.25) < 1e-9)
        }
        #expect(AuroraTests.changed(try WP.render(still, 160, 100), try WP.render(drifting, 160, 100)).count > 100)
    }

    @Test func shapeCountAddsAtTheFrontAndDropsTheFront() throws {
        let p = WP.auroraParams(try WP.aurora())
        let more = p.withShapeCount(8, tones: Self.table, seed: 42)
        #expect(more.shapes.count == 8)
        #expect(Array(more.shapes.prefix(5)) == p.shapes)
        for s in more.shapes.suffix(3) {
            #expect((0.45...0.70).contains(s.size))
            #expect(WP.name(of: s.tone) != "Night")
        }
        let fewer = p.withShapeCount(4, tones: Self.table, seed: 42)
        #expect(fewer.shapes == Array(p.shapes.prefix(4)))
        #expect(p.withShapeCount(1, tones: Self.table, seed: 42).shapes.count == 3)
        #expect(p.withShapeCount(40, tones: Self.table, seed: 42).shapes.count == 12)
        // Adding then removing gets the same lights back.
        #expect(more.withShapeCount(5, tones: Self.table, seed: 42) == p)
    }

    @Test func validationClamps() throws {
        var p = WP.auroraParams(try WP.aurora())
        p.shapes[0].center = WorkingPoint(x: 2, y: -1)
        p.shapes[0].size = 9
        p.shapes[0].stretch = 0
        p.glow = .nan
        let v = p.validated()
        #expect(v.shapes[0].center.x == 1.3 && v.shapes[0].center.y == -0.3)
        #expect(v.shapes[0].size == 1.2 && v.shapes[0].stretch == 1)
        #expect(v.glow == 0.2)
    }
}

@Suite struct BandsTests {
    static let size = 160

    /// Where a render shows a tone: within 0.03 in OKLab of it.
    static func shows(_ px: Pixels, _ x: Int, _ y: Int, _ lab: OKLab) -> Bool {
        let c = px.oklch(x: x, y: y).lab
        return ((c.L - lab.L) * (c.L - lab.L) + (c.a - lab.a) * (c.a - lab.a) + (c.b - lab.b) * (c.b - lab.b)).squareRoot() < 0.03
    }

    @Test func defaultIsOneBandPerToneLightestAtTheBack() throws {
        let p = WP.bandsParams(try WP.bands())
        #expect(p.bands.map { WP.name(of: $0.tone) } == ["Snow", "Sunrise", "Reed", "Fuji", "Night"])
        #expect(p.bands.map(\.offset).enumerated().allSatisfy { i, o in
            abs(o - [0, 0.26, 0.4467, 0.6333, 0.82][i]) < 1e-3
        })
        #expect(p.bands.map(\.phase) == [0, 50, 100, 150, 200])
        #expect(p.bands.allSatisfy { $0.waveHeight == 0.05 && $0.waveLength == 0.5 && $0.edge == 0.3 && $0.nodes == [0, 0, 0, 0, 0, 0] })
        #expect(p.variation == 0.4 && p.depth == 0.3 && p.direction == 0 && p.heightScale == 1 && p.lengthScale == 1)
    }

    @Test func nodesMoveOnlyTheirBandsEdge() throws {
        let plain = try WP.bands { $0.depth = 0; $0.edge = 0 }
        let bent = try WP.bands { $0.depth = 0; $0.edge = 0; $0.bands[2].nodes = [0.2, -0.2, 0.15, -0.1, 0.2, 0] }
        let n = Self.size
        let a = try WP.render(plain, n, n), b = try WP.render(bent, n, n)
        let reed = AuroraTests.table.resolve(WP.bandsParams(plain).bands[2].tone).lab
        // Pixels near Reed in either render, grown by 2 for the antialiased edge.
        var near = Set<Int>()
        for y in 0..<n {
            for x in 0..<n where Self.shows(a, x, y, reed) || Self.shows(b, x, y, reed) {
                for dy in -2...2 { for dx in -2...2 { near.insert((y + dy) * n + x + dx) } }
            }
        }
        let changed = AuroraTests.changed(a, b)
        #expect(changed.count > 200)
        for (x, y) in changed { #expect(near.contains(y * n + x), "\(x), \(y) changed away from Reed's edge") }
    }

    @Test func direction90TurnsTheStackClockwise() throws {
        let n = Self.size
        let up = try WP.render(try WP.bands(), n, n), right = try WP.render(try WP.bands { $0.direction = 90 }, n, n)
        // Turned 90 clockwise: pixel (x, y) shows what (y, n - 1 - x) showed.
        var off = 0
        for y in 0..<n { for x in 0..<n where Pixels.diff(right[x, y], up[y, n - 1 - x]) > 2 { off += 1 } }
        #expect(off == 0)
        // The front band (Night) now sits on the left.
        let night = AuroraTests.table.resolve(WP.bandsParams(try WP.bands()).bands[4].tone).lab
        #expect(Self.shows(right, 2, n / 2, night))
    }

    @Test func depthLightensOnlyBandsBehindTheFront() throws {
        let n = Self.size
        let flat = try WP.render(try WP.bands { $0.depth = 0 }, n, n), deep = try WP.render(try WP.bands { $0.depth = 1 }, n, n)
        let night = AuroraTests.table.resolve(WP.bandsParams(try WP.bands()).bands[4].tone).lab
        var lighter = 0
        for y in 0..<n {
            for x in 0..<n {
                let l0 = flat.oklch(x: x, y: y).L, l1 = deep.oklch(x: x, y: y).L
                if Self.shows(flat, x, y, night) { #expect(Pixels.diff(flat[x, y], deep[x, y]) <= 2) }
                #expect(l1 >= l0 - 0.005)
                if l1 > l0 + 0.01 { lighter += 1 }
            }
        }
        #expect(lighter > n * n / 2)
    }

    @Test func bandZeroCoversTheFrame() throws {
        let n = Self.size
        let normal = try WP.render(try WP.bands(), n, n)
        let moved = try WP.render(try WP.bands { $0.bands[0].offset = 0.6; $0.bands[0].waveHeight = 0.3 }, n, n)
        #expect(AuroraTests.changed(normal, moved).isEmpty)
        // One band alone fills the frame with its tone.
        let alone = try WP.render(try WP.bands { $0.bands = [$0.bands[1]]; $0.depth = 0 }, n, n)
        let sunrise = AuroraTests.table.resolve(WP.bandsParams(try WP.bands()).bands[1].tone).lab
        for (x, y) in [(0, 0), (n - 1, 0), (0, n - 1), (n - 1, n - 1), (n / 2, n / 2)] { #expect(Self.shows(alone, x, y, sunrise)) }
    }

    @Test func validationKeepsFourToEightNodes() {
        let tone = WP.bandsParams(try! WP.bands()).bands[0].tone
        let few = Band(tone: tone, offset: 0.5, nodes: [0.5]).validated()
        #expect(few.nodes == [0.2, 0, 0, 0])
        let many = Band(tone: tone, offset: 0.5, nodes: Array(repeating: -1, count: 12)).validated()
        #expect(many.nodes == Array(repeating: -0.2, count: 8))
    }
}

@Suite struct RingsTests {
    static func innerSum(_ p: RingsParams) -> Double {
        let n = p.rings.count
        return (0..<(n * p.repeatCount - 1)).reduce(0.0) { $0 + p.rings[$1 % n].width }
    }

    @Test func defaultIsOneRingPerToneLightestInside() throws {
        let p = WP.ringsParams(try WP.rings())
        #expect(p.rings.map { WP.name(of: $0.tone) } == ["Snow", "Sunrise", "Reed", "Fuji", "Night"])
        #expect(p.center == WorkingPoint(x: 0.70, y: 0.60))
        #expect(p.widthCurve == .grow && p.ellipseRatio == 1 && p.rotation == 0 && p.wobble == 0 && p.repeatCount == 1)
        #expect(p.rings.allSatisfy { $0.edge == 0.5 })
    }

    @Test func curvesFillNineTenthsOfTheWayToTheFarthestCorner() throws {
        for (curve, factor) in [(RingsParams.WidthCurve.even, 1.0), (.grow, 1.25), (.shrink, 0.8)] {
            let p = WP.ringsParams(try WP.rings { $0.widthCurve = curve })
            #expect(abs(Self.innerSum(p) - 0.9 * p.farthestCorner) < 1e-9, "\(curve)")
            for k in 1..<p.rings.count { #expect(abs(p.rings[k].width / p.rings[k - 1].width - factor) < 1e-9) }
        }
    }

    @Test func aHandEditSwitchesToCustom() throws {
        let p = WP.ringsParams(try WP.rings())
        let edited = p.settingWidth(0.3, ofRing: 1)
        #expect(edited.widthCurve == .custom)
        #expect(edited.rings[1].width == 0.3)
        #expect(edited.rings.enumerated().allSatisfy { k, r in k == 1 || r.width == p.rings[k].width })
        // Custom keeps hand widths through validation.
        #expect(edited.validated() == edited)
    }

    @Test func repeatTwoDoublesTheRings() throws {
        let one = WP.ringsParams(try WP.rings()), two = WP.ringsParams(try WP.rings { $0.repeatCount = 2 })
        #expect(one.drawn(seed: 42).count == 5 && two.drawn(seed: 42).count == 10)
        #expect(two.drawn(seed: 42).map(\.ring) == [0, 1, 2, 3, 4, 0, 1, 2, 3, 4])
        #expect(abs(Self.innerSum(two) - 0.9 * two.farthestCorner) < 1e-9)
    }

    @Test func theOuterRingReachesEveryCorner() throws {
        for center in [WorkingPoint(x: 0.7, y: 0.6), WorkingPoint(x: 0, y: 0), WorkingPoint(x: 0.5, y: 0.5)] {
            let p = WP.ringsParams(try WP.rings { $0.center = center; $0.widthCurve = .custom; $0.rings = $0.rings.map {
                var r = $0; r.width = 0.01; return r
            } })
            #expect(p.drawn(seed: 42).last!.outer > 2)
        }
        // At the default the square's far corner shows the outer ring, Night.
        let px = try WP.render(try WP.rings { $0.rings = $0.rings.map { var r = $0; r.edge = 0; return r } }, 200, 200)
        let night = AuroraTests.table.resolve(WP.ringsParams(try WP.rings()).rings[4].tone).lab
        #expect(BandsTests.shows(px, 0, 0, night))
    }

    /// K2b: the curves fit the centred 16:10 crop, so a desktop shows every ring of the default.
    @Test func theDefaultShowsEveryToneOnADesktop() throws {
        let p = WP.ringsParams(try WP.rings())
        let px = try WP.render(try WP.rings(), 1440, 900)
        for ring in p.rings {
            let lab = AuroraTests.table.resolve(ring.tone).lab
            var count = 0
            for y in stride(from: 0, to: 900, by: 3) {
                for x in stride(from: 0, to: 1440, by: 3) where BandsTests.shows(px, x, y, lab) { count += 1 }
            }
            #expect(count > 200, "\(WP.name(of: ring.tone) ?? "?") shows on \(count) sampled pixels")
        }
    }

    @Test func ratioOneIsCircular() throws {
        let n = 200
        let a = try WP.render(try WP.rings { $0.center = WorkingPoint(x: 0.5, y: 0.5) }, n, n)
        let b = try WP.render(try WP.rings { $0.center = WorkingPoint(x: 0.5, y: 0.5); $0.rotation = 37 }, n, n)
        #expect(AuroraTests.changed(a, b).isEmpty)
        // Mirror symmetric across both axes and the diagonal.
        var off = 0
        for y in 0..<n {
            for x in 0..<n {
                let p = a[x, y]
                for q in [a[n - 1 - x, y], a[x, n - 1 - y], a[y, x]] where Pixels.diff(p, q) > 2 { off += 1 }
            }
        }
        #expect(off == 0)
        let oval = try WP.render(try WP.rings { $0.center = WorkingPoint(x: 0.5, y: 0.5); $0.ellipseRatio = 2 }, n, n)
        #expect(!AuroraTests.changed(a, oval).isEmpty)
    }
}

@Suite struct AuroraBandsRingsDeterminismTests {
    @Test func sameRecipeSameBytesAndTheSeedMatters() throws {
        let pairs: [(WallpaperRecipe, WallpaperRecipe)] = [
            (try WP.aurora { $0.drift = 0.5 }, try WP.aurora(seed: 7) { $0.drift = 0.5 }),
            (try WP.bands(), try WP.bands(seed: 7)),
            (try WP.rings { $0.wobble = 1 }, try WP.rings(seed: 7) { $0.wobble = 1 }),
        ]
        for (r, other) in pairs {
            let a = try WP.render(r, 160, 100), b = try WP.render(r, 160, 100)
            #expect(a == b)
            #expect(a != (try WP.render(other, 160, 100)))
        }
    }
}
