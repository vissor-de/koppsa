import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K1: the Metal renderer, Linear and Radial (doc 10, 3.3, 3.4, 3.6, 4.1, 4.2, 5.1). No window is ever opened.
@Suite struct RendererTests {
    /// The expected 8-bit sRGB of an OKLab colour (no dither).
    static func srgb(_ lab: OKLab) -> SIMD3<Int> {
        let e = lab.linearRGB(in: .sRGB).encoded
        func b(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return SIMD3(b(e.r), b(e.g), b(e.b))
    }

    @Test func outputIsExactSizeSRGB() async throws {
        let image = try await WP.renderer().render(recipe: WP.linear(), palette: WP.palette,
                                                   size: WallpaperSize(width: 333, height: 77))
        #expect(image.width == 333 && image.height == 77)
        #expect(image.bitsPerComponent == 8)
        #expect(image.colorSpace?.name == CGColorSpace.sRGB)
    }

    @Test func sizesOutsideTheRangeThrow() throws {
        for (w, h) in [(15, 100), (100, 8193), (0, 0)] {
            #expect(throws: WallpaperError.sizeOutOfRange(width: w, height: h)) { try WP.render(WP.linear(), w, h) }
        }
    }

    /// Hard stops at 0, 0.5 and 1, across: edges at the midpoints, a quarter and three quarters of 320.
    @Test func hardStopsLandOnExactColumns() throws {
        let tones = ["Snow", "Reed", "Night"].map { WP.tone($0) }
        let recipe = try WP.linear {
            $0.angle = 90
            // Corner to corner of the working square (the default now fits the desktop view instead).
            $0.length = 1
            $0.stops = tones.enumerated().map { GradientStop(position: Double($0) / 2, tone: ToneRef($1), easing: .hard) }
        }
        let px = try WP.render(recipe, 320, 200)
        let expected = tones.map { Self.srgb(OKLCH($0.color.lab).mapped(to: .sRGB).lab) }
        for y in stride(from: 0, to: 200, by: 7) {
            for x in 0..<320 {
                let band = x < 80 ? 0 : x < 240 ? 1 : 2
                #expect(Pixels.diff(px[x, y], expected[band]) <= 1, "x \(x) y \(y)")
            }
        }
    }

    /// Mirror: the sequence ping-pongs, so the picture is symmetric about where it turns (t = 1 at x = 0.75).
    @Test func mirrorIsSymmetric() throws {
        let recipe = try WP.linear { $0.angle = 90; $0.length = 0.5; $0.repeatMode = .mirror }
        let px = try WP.render(recipe, 320, 200)
        var worst = 0
        for y in [0, 99, 199] {
            for k in 0..<80 { worst = max(worst, Pixels.diff(px[240 + k, y], px[239 - k, y])) }
        }
        #expect(worst <= 2)
        #expect(Pixels.diff(px[240, 100], px[160, 100]) > 20)
    }

    /// Focal distance 0 is the plain radial: t = distance from the centre over the radius.
    @Test func radialWithoutFocalIsThePlainRadial() throws {
        let snow = WP.tone("Snow"), night = WP.tone("Night")
        let recipe = try WP.radial {
            $0.center = WorkingPoint(x: 0.5, y: 0.5)
            $0.radius = 0.5
            $0.focalAngle = 123
            $0.stops = [GradientStop(position: 0, tone: ToneRef(snow), easing: .linear),
                        GradientStop(position: 1, tone: ToneRef(night))]
        }
        let px = try WP.render(recipe, 200, 200)
        let a = OKLCH(snow.color.lab).mapped(to: .sRGB).lab, b = OKLCH(night.color.lab).mapped(to: .sRGB).lab
        var worst = 0
        for y in stride(from: 0, to: 200, by: 9) {
            for x in stride(from: 0, to: 200, by: 9) {
                let d = ((Double(x) + 0.5 - 100) / 200, (Double(y) + 0.5 - 100) / 200)
                let t = min((d.0 * d.0 + d.1 * d.1).squareRoot() / 0.5, 1)
                let lab = OKLab(L: a.L + (b.L - a.L) * t, a: a.a + (b.a - a.a) * t, b: a.b + (b.b - a.b) * t)
                worst = max(worst, Pixels.diff(px[x, y], Self.srgb(lab)))
            }
        }
        #expect(worst <= 2)
        var focal = recipe
        guard case .radial(var p) = focal.formParams else { return }
        p.focalDistance = 0.6
        focal.set(\.formParams, .radial(p))
        #expect(try WP.render(focal, 200, 200) != px)
    }

    /// Sunrise to Fuji (near complementary): Vivid keeps more chroma half way than Natural, Soft less.
    @Test func blendStylesChangeMidChroma() throws {
        let pair = [WP.tone("Sunrise"), WP.tone("Fuji")]
        func chroma(_ blend: Finish.Blend) throws -> Double {
            var r = try WP.linear {
                $0.angle = 90
                $0.stops = [GradientStop(position: 0, tone: ToneRef(pair[0]), easing: .linear),
                            GradientStop(position: 1, tone: ToneRef(pair[1]))]
            }
            r.set(\.finish.blend, blend)
            return try WP.render(r, 320, 20).oklch(x: 160, y: 10).C
        }
        let natural = try chroma(.natural), vivid = try chroma(.vivid), soft = try chroma(.soft)
        #expect(vivid > natural * 3)
        // Soft is Natural at 85 % chroma (8-bit rounding aside).
        #expect(abs(soft / natural - 0.85) < 0.05)
    }

    /// Doc 10, 5.1: every size shows the same picture, cropped from the centre.
    @Test func sizesCropTheSameSquare() throws {
        let recipe = try WP.radial()
        let wide = try WP.render(recipe, 3456, 2234), tall = try WP.render(recipe, 1320, 2868)
        #expect(Pixels.diff(wide[1728, 1117], tall[660, 1434]) <= 2)
        // The portrait is the square's centre column.
        let square = try WP.render(recipe, 2868, 2868)
        var worst = 0
        for y in stride(from: 0, to: 2868, by: 97) {
            for x in stride(from: 0, to: 1320, by: 53) { worst = max(worst, Pixels.diff(tall[x, y], square[x + 774, y])) }
        }
        #expect(worst <= 2)
    }

    @Test func sameRecipeSameBytes() throws {
        var r = try WP.radial { $0.focalDistance = 0.4 }
        r.set(\.finish, WP.fullFinish)
        #expect(try WP.render(r, 640, 400) == WP.render(r, 640, 400))
    }

    /// The seed moves the grain and nothing else: without grain two seeds give the same bytes.
    @Test func seedsChangeOnlyTheGrain() throws {
        var a = try WP.linear()
        var b = a
        b.set(\.seed, 9_000_000_001)
        #expect(try WP.render(a, 320, 200) == WP.render(b, 320, 200))
        a.set(\.finish.grainAmount, 0.5)
        b.set(\.finish.grainAmount, 0.5)
        let pa = try WP.render(a, 320, 200), pb = try WP.render(b, 320, 200)
        #expect(pa != pb)
        // Mono grain at 0.5 moves lightness by at most 0.06 each way, so two seeds differ by at most 0.12.
        var worstL = 0.0
        for y in stride(from: 0, to: 200, by: 3) {
            for x in stride(from: 0, to: 320, by: 3) { worstL = max(worstL, abs(pa.oklch(x: x, y: y).L - pb.oklch(x: x, y: y).L)) }
        }
        #expect(worstL > 0.05 && worstL < 0.125)
    }

    @Test func wideBlurIsSmooth() throws {
        var r = try WP.linear { $0.stops = $0.stops.map { var s = $0; s.easing = .hard; return s } }
        r.set(\.finish.blur, 100)
        let px = try WP.render(r, 1440, 900)
        // Hard edges blurred by sigma 33 px: neighbours differ by little everywhere along a row.
        var worst = 0
        for x in 1..<1440 { worst = max(worst, Pixels.diff(px[x, 450], px[x - 1, 450])) }
        #expect(worst <= 4)
    }
}

/// K1 to K2c goldens (Tests/Golden/Wallpaper), all from Fuji dawn. `scripts/update-wallpaper-goldens.sh` rewrites them.
@Suite struct WallpaperGoldenTests {
    static func cases() throws -> [(String, WallpaperRecipe, Int, Int)] {
        let hardMirror = try WP.linear {
            $0.repeatMode = .mirror
            $0.length = 0.5
            $0.stops = $0.stops.map { var s = $0; s.easing = .hard; return s }
        }
        var focalVivid = try WP.radial { $0.focalDistance = 0.6; $0.focalAngle = 225 }
        focalVivid.set(\.finish.blend, .vivid)
        var finishAll = try WP.linear()
        finishAll.set(\.finish, WP.fullFinish)
        let sweep = try WP.conic { $0.sweep = 180; $0.repeatCount = 2 }
        let pinchSpread = try WP.mesh {
            let i = $0.index(column: 2, row: 1)
            $0.points[i].spread = 1.35
            $0.points[i].pinch = 0.8
            $0.points[i].tangentAngle = 24
            $0.points[i].tangentLength = 1.32
        }
        let table = ToneTable(palette: WP.palette)
        let random = try WP.mesh { $0 = $0.resized(columns: 6, rows: 6, tones: table, seed: 42).autoFilled(.random, tones: table, seed: 42) }
        var multiplyGlow = try WP.aurora {
            $0.glow = 1
            for i in $0.shapes.indices where i % 2 == 1 { $0.shapes[i].blend = .multiply }
        }
        multiplyGlow.set(\.finish.blend, .vivid)
        let nodesDirection = try WP.bands {
            $0.direction = 60
            $0.bands[1].nodes = [0.1, -0.15, 0.2, 0, -0.2, 0.05]
            $0.bands[2].nodes = [-0.1, 0.1, -0.05, 0.15]
        }
        let ellipseWobble = try WP.rings { $0.ellipseRatio = 1.8; $0.rotation = 30; $0.wobble = 0.8; $0.repeatCount = 2 }
        let bendEven = try WP.stripes { $0 = $0.withWidthMode(.even, seed: 42); $0.bend = 0.6; $0.bendLength = 0.4; $0.edge = 0.5 }
        let circleChecker = try WP.tiles { $0.shape = .circle; $0.pattern = .checker; $0.jitter = 0.6; $0.columns = 16 }
        let squareLineTone = try WP.dots { $0.grid = .square; $0.shape = .line; $0.drive = .tone; $0.spacing = 16; $0.sizeMax = 12 }
        let stretchContrast = try WP.flow { $0.stretchAngle = 60; $0.stretchAmount = 0.8; $0.contrast = 0.9; $0.detail = 5 }
        let pushes = try WP.flow { $0.pushes = WP.threeStrokes }
        return [("linear-default-320x200", try WP.linear(), 320, 200),
                ("flow-default-320x200", try WP.flow(), 320, 200),
                ("flow-stretch-contrast-200x320", stretchContrast, 200, 320),
                ("flow-pushes-320x200", pushes, 320, 200),
                ("stripes-default-320x200", try WP.stripes(), 320, 200),
                ("stripes-bend-even-200x320", bendEven, 200, 320),
                ("tiles-default-320x200", try WP.tiles(), 320, 200),
                ("tiles-circle-checker-jitter-320x200", circleChecker, 320, 200),
                ("dots-default-320x200", try WP.dots(), 320, 200),
                ("dots-square-line-tone-200x320", squareLineTone, 200, 320),
                ("aurora-default-320x200", try WP.aurora(), 320, 200),
                ("aurora-multiply-glow-200x320", multiplyGlow, 200, 320),
                ("bands-default-320x200", try WP.bands(), 320, 200),
                ("bands-nodes-direction60-320x200", nodesDirection, 320, 200),
                ("rings-default-320x200", try WP.rings(), 320, 200),
                ("rings-ellipse-wobble-repeat2-320x200", ellipseWobble, 320, 200),
                ("conic-default-320x200", try WP.conic(), 320, 200),
                ("conic-sweep180-repeat2-320x200", sweep, 320, 200),
                ("mesh-default-320x200", try WP.mesh(), 320, 200),
                ("mesh-pinch-spread-200x320", pinchSpread, 200, 320),
                ("mesh-6x6-random-320x200", random, 320, 200),
                ("linear-mirror-hard-320x200", hardMirror, 320, 200),
                ("radial-default-320x200", try WP.radial(), 320, 200),
                ("radial-focal-vivid-200x320", focalVivid, 200, 320),
                ("finish-all-320x200", finishAll, 320, 200)]
    }

    /// K2c: the default mesh keeps the approved colour (mean OKLab chroma 0.099 before K2b, 0.069 after it).
    @Test func defaultMeshKeepsItsColour() throws {
        let px = try WP.render(try WP.mesh(), 320, 200)
        var sum = 0.0
        for y in 0..<200 { for x in 0..<320 { sum += px.oklch(x: x, y: y).C } }
        #expect(sum / Double(320 * 200) >= 0.090)
    }

    @Test func matchTheGoldens() throws {
        for (name, recipe, w, h) in try Self.cases() {
            let image = try WP.renderer().renderNow(recipe: recipe, palette: WP.palette,
                                                    size: WallpaperSize(width: w, height: h))
            let url = WP.goldenFolder.appendingPathComponent(name + ".png")
            if WP.updatingGoldens {
                try FileManager.default.createDirectory(at: WP.goldenFolder, withIntermediateDirectories: true)
                try WP.writePNG(image, to: url)
                continue
            }
            let golden = try #require(WP.readPNG(url), "missing \(name).png: run scripts/update-wallpaper-goldens.sh")
            let a = Pixels(image), b = Pixels(golden)
            #expect(a.width == b.width && a.height == b.height, "\(name)")
            let (over, worst) = WP.compare(a, b)
            #expect(over <= 0.005, "\(name): \(over * 100) % of pixels more than 2/255 off")
            #expect(worst <= 6, "\(name): \(worst)/255")
        }
    }
}
