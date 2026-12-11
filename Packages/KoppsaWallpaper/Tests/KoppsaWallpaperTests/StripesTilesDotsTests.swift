import Foundation
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import Testing

/// K2b: Stripes, Tiles and Dots (doc 10, 4.8 to 4.10 and 7.4). All from Fuji dawn (Snow, Sunrise, Reed, Fuji, Night).
enum K2b {
    static let table = ToneTable(palette: WP.palette)

    static func lab(_ ref: ToneRef) -> OKLab { table.resolve(ref).lab }

    static func lab(_ name: String) -> OKLab { lab(ToneRef(WP.tone(name))) }

    static func ref(_ name: String) -> ToneRef {
        let t = table.usable.first { $0.name == name }!
        return ToneRef(tone: t.id, lightness: t.lab.L)
    }

    /// Connected areas of pixels that do not show `ground`: their centroid, size in pixels and centre pixel.
    static func blobs(_ px: Pixels, ground: OKLab) -> [(x: Double, y: Double, area: Int)] {
        var seen = [Bool](repeating: false, count: px.width * px.height)
        var out: [(x: Double, y: Double, area: Int)] = []
        for y0 in 0..<px.height {
            for x0 in 0..<px.width where !seen[y0 * px.width + x0] && !BandsTests.shows(px, x0, y0, ground) {
                var stack = [(x0, y0)], sx = 0, sy = 0, n = 0
                seen[y0 * px.width + x0] = true
                while let (x, y) = stack.popLast() {
                    sx += x; sy += y; n += 1
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let nx = x + dx, ny = y + dy
                        guard nx >= 0, ny >= 0, nx < px.width, ny < px.height, !seen[ny * px.width + nx] else { continue }
                        if !BandsTests.shows(px, nx, ny, ground) { seen[ny * px.width + nx] = true; stack.append((nx, ny)) }
                    }
                }
                out.append((Double(sx) / Double(n) + 0.5, Double(sy) / Double(n) + 0.5, n))
            }
        }
        return out
    }
}

@Suite struct StripesTests {
    @Test func defaultIsTwoRepeatsOfTheToneOrderVaried() throws {
        let p = WP.stripesParams(try WP.stripes())
        let names = ["Snow", "Sunrise", "Reed", "Fuji", "Night"]
        #expect(p.stripes.map { WP.name(of: $0.tone) } == names + names)
        #expect(p.angle == 110 && p.widthMode == .varied && p.edge == 0 && p.bend == 0 && p.bendLength == 0.3)
        #expect(p.stripes.allSatisfy { (0.6...1.6).contains($0.width) && $0.softness == 1 })
        #expect(Set(p.stripes.map(\.width)).count == 10)
    }

    @Test func widthsFillTheExtent() throws {
        let p = WP.stripesParams(try WP.stripes())
        let total = p.stripes.reduce(0) { $0 + $1.width }
        let edges = [0] + p.boundaries + [1]
        for (k, stripe) in p.stripes.enumerated() { #expect(abs((edges[k + 1] - edges[k]) - stripe.width / total) < 1e-12) }
        // At 90 degrees the extent is the frame's width: the rendered boundaries sit where the widths put them.
        let n = 400
        let px = try WP.render(try WP.stripes { $0.angle = 90; for i in $0.stripes.indices { $0.stripes[i].softness = 0 } }, n, n)
        var found: [Double] = []
        // An antialiased boundary spans up to two pixels: count a run of changes once, at its middle.
        var run: [Int] = []
        for x in 1..<n {
            if Pixels.diff(px[x, n / 2], px[x - 1, n / 2]) > 40 { run.append(x); continue }
            if !run.isEmpty { found.append(Double(run.reduce(0, +)) / Double(run.count) - 0.5); run = [] }
        }
        let expected = p.boundaries.map { $0 * Double(n) }
        #expect(found.count == expected.count)
        for (f, e) in zip(found, expected) { #expect(abs(f - e) <= 1, "boundary at \(f), expected \(e)") }
    }

    @Test func countFollowsTheToneOrder() throws {
        let p = WP.stripesParams(try WP.stripes())
        let more = p.withStripeCount(13, tones: K2b.table, seed: 42)
        #expect(more.stripes.map { WP.name(of: $0.tone) }.suffix(3) == ["Snow", "Sunrise", "Reed"])
        #expect(Array(more.stripes.prefix(10)) == p.stripes)
        #expect(p.withStripeCount(4, tones: K2b.table, seed: 42).stripes == Array(p.stripes.prefix(4)))
        #expect(p.withStripeCount(1, tones: K2b.table, seed: 42).stripes.count == 2)
        #expect(p.withStripeCount(99, tones: K2b.table, seed: 42).stripes.count == 40)
        #expect(p.withWidthMode(.even, seed: 42).stripes.allSatisfy { $0.width == 1 })
    }

    @Test func editingAWidthSetsCustom() throws {
        let p = WP.stripesParams(try WP.stripes())
        let edited = p.settingWidth(3, ofStripe: 2)
        #expect(edited.widthMode == .custom && edited.stripes[2].width == 3)
        #expect(edited.stripes.enumerated().allSatisfy { k, s in k == 2 || s.width == p.stripes[k].width })
        #expect(edited.validated() == edited)
    }

    @Test func angle90WithoutBendGivesStraightVerticalBoundaries() throws {
        let n = 240
        let straight = try WP.render(try WP.stripes { $0.angle = 90 }, n, n)
        var off = 0
        for x in 0..<n { for y in 1..<n where Pixels.diff(straight[x, y], straight[x, 0]) > 2 { off += 1 } }
        #expect(off == 0)
        let bent = try WP.render(try WP.stripes { $0.angle = 90; $0.bend = 0.5 }, n, n)
        var moved = 0
        for x in 0..<n { for y in 1..<n where Pixels.diff(bent[x, y], bent[x, 0]) > 2 { moved += 1 } }
        #expect(moved > 1000)
    }
}

@Suite struct TilesTests {
    /// Every tile Fuji over a Night ground, 12 pt gaps.
    static func plain(_ edit: (inout TilesParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        try WP.tiles {
            $0.stops = [GradientStop(position: 0, tone: K2b.ref("Fuji"))]
            $0.gap = 12
            $0.cornerRadius = 0
            $0.shape = .square
            edit(&$0)
        }
    }

    @Test func defaultFollowsTheDoc() throws {
        let p = WP.tilesParams(try WP.tiles())
        #expect(p.columns == 16 && p.rows == 16 && p.square && p.gap == 6 && p.cornerRadius == 6 && p.shape == .rounded)
        #expect(p.pattern == .gradient && p.gradientAngle == 135 && p.jitter == 0 && p.overrides.isEmpty)
        #expect(p.stops.map { WP.name(of: $0.tone) } == ["Snow", "Sunrise", "Reed", "Fuji", "Night"])
        #expect(WP.name(of: p.ground) == "Night")
    }

    /// Tile starts (ground to tile) along a line of pixels.
    static func starts(_ values: [Bool]) -> [Int] {
        (1..<values.count).filter { values[$0] && !values[$0 - 1] }
    }

    @Test func squareKeepsCellsSquareOnAnyOutput() throws {
        let fuji = K2b.lab("Fuji")
        for (w, h) in [(3456, 2234), (1320, 2868)] {
            let px = try WP.render(try Self.plain(), w, h)
            // The frame's centre lines run along gaps: scan half a cell off them.
            let half = max(w, h) / 32
            let row = Self.starts((0..<w).map { BandsTests.shows(px, $0, h / 2 + half, fuji) })
            let column = Self.starts((0..<h).map { BandsTests.shows(px, w / 2 + half, $0, fuji) })
            let pitchX = Double(row.last! - row.first!) / Double(row.count - 1)
            let pitchY = Double(column.last! - column.first!) / Double(column.count - 1)
            #expect(abs(pitchX - pitchY) < 0.5, "\(w) x \(h): \(pitchX) across, \(pitchY) down")
            #expect(abs(pitchX - Double(max(w, h)) / 16) < 0.5)
        }
    }

    @Test func gradientUsesOnlyPaletteTones() throws {
        let r = try WP.tiles()
        let p = WP.tilesParams(r)
        let drawn = p.drawn(tones: K2b.table, seed: 42)
        let stopTones = Set(p.stops.map(\.tone))
        #expect(drawn.allSatisfy { stopTones.contains($0.tone) })
        #expect(Set(drawn.map(\.tone)).count == 5)
        // On the render, every tile's centre shows one palette tone exactly.
        let n = 480
        let px = try WP.render(r, n, n)
        let labs = p.stops.map { K2b.lab($0.tone) }
        for t in drawn {
            let x = (t.index.column * n + n / 2) / 16, y = (t.index.row * n + n / 2) / 16
            #expect(labs.contains { BandsTests.shows(px, x, y, $0) }, "tile \(t.index) is a mix")
        }
    }

    @Test func overridesApplyToTheirTileOnly() throws {
        let n = 480, cell = 30
        let base = try Self.plain()
        let baseDrawn = WP.tilesParams(base).drawn(tones: K2b.table, seed: 42)
        let basePx = try WP.render(base, n, n)
        let target = TileIndex(column: 3, row: 2)
        for o in [TileOverride(tone: K2b.ref("Sunrise")), TileOverride(hidden: true), TileOverride(fill: .soft(angle: 90))] {
            let r = try Self.plain { $0.overrides = [target: o] }
            let drawn = WP.tilesParams(r).drawn(tones: K2b.table, seed: 42)
            for (a, b) in zip(baseDrawn, drawn) where a.index != target { #expect(a == b) }
            #expect(drawn.first { $0.index == target } != baseDrawn.first { $0.index == target })
            let changed = AuroraTests.changed(basePx, try WP.render(r, n, n))
            #expect(changed.count > 100)
            for (x, y) in changed {
                #expect(x / cell == target.column && y / cell == target.row, "\(o) changed \(x), \(y)")
            }
        }
        // Soft blends toward the next tone in tone order: Fuji to Night.
        let soft = WP.tilesParams(try Self.plain { $0.overrides = [target: TileOverride(fill: .soft(angle: 90))] })
            .drawn(tones: K2b.table, seed: 42).first { $0.index == target }!
        #expect(WP.name(of: soft.soft!.tone) == "Night")
    }

    @Test func jitterZeroIsAPerfectGrid() throws {
        let n = 480, cell = 30
        let drawn = WP.tilesParams(try Self.plain()).drawn(tones: K2b.table, seed: 42)
        #expect(drawn.allSatisfy { $0.offset.dx == 0 && $0.offset.dy == 0 && $0.scale == 1 })
        let grid = try WP.render(try Self.plain(), n, n)
        var off = 0
        for y in 0..<(n - cell) { for x in 0..<(n - cell) where Pixels.diff(grid[x, y], grid[x + cell, y + cell]) > 2 { off += 1 } }
        #expect(off == 0)
        let jittered = try WP.render(try Self.plain { $0.jitter = 0.5 }, n, n)
        var moved = 0
        for y in 0..<(n - cell) { for x in 0..<(n - cell) where Pixels.diff(jittered[x, y], jittered[x + cell, y + cell]) > 2 { moved += 1 } }
        #expect(moved > 1000)
    }

    /// K2c: the default fits the reference view: 10 whole rows at 1440 x 900, the gradient's ends inside it.
    @Test func defaultFitsTheReferenceView() throws {
        let p = WP.tilesParams(try WP.tiles())
        let cell = 1.0 / Double(p.rows)
        #expect(abs(ReferenceView.top / cell - 3) < 1e-12 && abs(ReferenceView.bottom / cell - 13) < 1e-12)
        let px = try WP.render(try WP.tiles(), 1440, 900)
        // 90 px cells from the frame's top: every tile centre in the frame shows a palette tone, and the tiles at the
        // top left are the lightest tone, those at the bottom right the darkest.
        #expect(BandsTests.shows(px, 45, 45, K2b.lab("Snow")))
        #expect(BandsTests.shows(px, 1440 - 45, 900 - 45, K2b.lab("Night")))
        let labs = p.stops.map { K2b.lab($0.tone) }
        for row in 0..<10 {
            for column in 0..<16 { #expect(labs.contains { BandsTests.shows(px, column * 90 + 45, row * 90 + 45, $0) }) }
        }
    }

    @Test func checkerAlternatesTheFirstTwoTones() throws {
        let p = WP.tilesParams(try WP.tiles { $0.pattern = .checker })
        for t in p.drawn(tones: K2b.table, seed: 42) {
            let k = t.index.row * p.columns + t.index.column
            let name = WP.name(of: t.tone)!
            if k % 3 == 2 { #expect(["Reed", "Fuji", "Night"].contains(name)) }
            else { #expect(name == ((t.index.column + t.index.row) % 2 == 0 ? "Snow" : "Sunrise")) }
        }
    }
}

@Suite struct DotsTests {
    @Test func defaultFollowsTheDoc() throws {
        let p = WP.dotsParams(try WP.dots())
        #expect(p.grid == .hex && p.spacing == 24 && p.sizeMin == 2 && p.sizeMax == 18 && p.drive == .both && p.shape == .circle)
        #expect(WP.name(of: p.ground) == "Night")
        #expect(p.start == WorkingPoint(x: 0.06, y: 0.78) && p.end == WorkingPoint(x: 0.94, y: 0.22))
        #expect(p.stops.map { WP.name(of: $0.tone) } == ["Fuji", "Reed", "Sunrise", "Snow"])
    }

    @Test func hexSpacingIsExact() throws {
        let s = 0.05
        for p in [WorkingPoint(x: 0.31, y: 0.47), WorkingPoint(x: 0.5, y: 0.5), WorkingPoint(x: 0.9, y: 0.12)] {
            let centers = DotsParams.centers(near: p, spacing: s, grid: .hex)
            let middle = centers[4]
            let gaps = centers.filter { $0 != middle }.map { hypot($0.x - middle.x, $0.y - middle.y) }.sorted()
            for g in gaps.prefix(6) { #expect(abs(g - s) < 1e-12) }
        }
        // Rendered: every inner dot's nearest neighbour is one spacing away (60 pt at 400 px = 16.67 px).
        let n = 400
        let px = try WP.render(try WP.dots { $0.spacing = 60; $0.sizeMin = 30; $0.sizeMax = 30; $0.drive = .tone }, n, n)
        let dots = K2b.blobs(px, ground: K2b.lab("Night")).filter { $0.x > 30 && $0.x < 370 && $0.y > 30 && $0.y < 370 }
        #expect(dots.count > 300)
        let spacing = 60.0 / 1440 * Double(n)
        for d in dots {
            let nearest = dots.filter { $0.x != d.x || $0.y != d.y }.map { hypot($0.x - d.x, $0.y - d.y) }.min()!
            #expect(abs(nearest - spacing) < 0.3, "dot at \(d.x), \(d.y): nearest \(nearest)")
        }
    }

    @Test func driveSizeKeepsTheColourAndDriveToneKeepsTheSize() throws {
        let n = 400
        let sized = try WP.render(try WP.dots { $0.spacing = 60; $0.drive = .size; $0.sizeMax = 30 }, n, n)
        let snow = K2b.lab("Snow")
        let a = K2b.blobs(sized, ground: K2b.lab("Night")).filter { $0.x > 30 && $0.x < 370 && $0.y > 30 && $0.y < 370 }
        // Dots large enough to have a fully covered centre all show the last stop, Snow.
        #expect(a.filter { $0.area > 30 }.allSatisfy { BandsTests.shows(sized, Int($0.x), Int($0.y), snow) })
        #expect(a.map(\.area).max()! > 10 * a.map(\.area).min()!)

        let toned = try WP.render(try WP.dots { $0.spacing = 60; $0.drive = .tone; $0.sizeMax = 30 }, n, n)
        let b = K2b.blobs(toned, ground: K2b.lab("Night")).filter { $0.x > 30 && $0.x < 370 && $0.y > 30 && $0.y < 370 }
        // Coverage-weighted area: an edge pixel counts by how far it is from the ground toward the dot's own colour
        // (Natural blends are straight in OKLab), so dark and light dots measure alike.
        let ground = K2b.lab("Night")
        func dist(_ a: OKLab, _ b: OKLab) -> Double { ((a.L - b.L) * (a.L - b.L) + (a.a - b.a) * (a.a - b.a) + (a.b - b.b) * (a.b - b.b)).squareRoot() }
        let areas = b.map { d -> Double in
            let cx = Int(d.x), cy = Int(d.y), full = dist(toned.oklch(x: cx, y: cy).lab, ground)
            var sum = 0.0
            for y in (cy - 7)...(cy + 7) { for x in (cx - 7)...(cx + 7) { sum += min(dist(toned.oklch(x: x, y: y).lab, ground) / full, 1) } }
            return sum
        }
        #expect(areas.max()! <= areas.min()! * 1.05, "areas \(areas.min()!) to \(areas.max()!)")
        let lightness = b.map { toned.oklch(x: Int($0.x), y: Int($0.y)).L }
        #expect(lightness.max()! - lightness.min()! > 0.3)
    }

    @Test func swappingStartAndEndReversesTheRamp() throws {
        let n = 400
        let r = try WP.dots { $0.spacing = 60; $0.sizeMax = 30 }
        let p = WP.dotsParams(r)
        let swapped = try WP.dots { $0.spacing = 60; $0.sizeMax = 30; $0.start = p.end; $0.end = p.start }
        let night = K2b.lab("Night")
        func near(_ px: Pixels, _ corner: WorkingPoint) -> (x: Double, y: Double, area: Int) {
            K2b.blobs(px, ground: night).min { hypot($0.x / Double(n) - corner.x, $0.y / Double(n) - corner.y)
                < hypot($1.x / Double(n) - corner.x, $1.y / Double(n) - corner.y) }!
        }
        let a = try WP.render(r, n, n), b = try WP.render(swapped, n, n)
        #expect(near(a, p.start).area < near(a, p.end).area)
        #expect(near(b, p.start).area > near(b, p.end).area)
        let s = near(b, p.start), e = near(a, p.end)
        #expect(BandsTests.shows(b, Int(s.x), Int(s.y), K2b.lab("Snow")))
        #expect(BandsTests.shows(a, Int(e.x), Int(e.y), K2b.lab("Snow")))
    }

    @Test func validationKeepsMinAtOrBelowMax() {
        var p = WP.dotsParams(try! WP.dots())
        p.sizeMin = 50
        p.sizeMax = 10
        p.spacing = 1
        let v = p.validated()
        #expect(v.sizeMin == 10 && v.sizeMax == 10 && v.spacing == 6)
    }
}

@Suite struct StripesTilesDotsDeterminismTests {
    @Test func sameRecipeSameBytes() throws {
        for r in [try WP.stripes(), try WP.tiles { $0.pattern = .random; $0.jitter = 0.5 }, try WP.dots()] {
            #expect(try WP.render(r, 160, 100) == (try WP.render(r, 160, 100)))
        }
        // The seed moves varied widths, random tiles and jitter.
        #expect(try WP.render(try WP.stripes(), 160, 100) != (try WP.render(try WP.stripes(seed: 7), 160, 100)))
        let tiles = { (seed: UInt64) in try WP.tiles(seed: seed) { $0.pattern = .random; $0.jitter = 0.5 } }
        #expect(try WP.render(try tiles(42), 160, 100) != (try WP.render(try tiles(7), 160, 100)))
    }
}
