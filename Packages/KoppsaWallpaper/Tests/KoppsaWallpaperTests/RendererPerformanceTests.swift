import CoreGraphics
import Foundation
import XCTest
@testable import KoppsaWallpaper

/// K1 to K2c timings: every form with the full Finish, end to end including the CGImage. Release only:
/// `KOPPSA_PERF=1 swift test -c release --filter RendererPerformanceTests`. Budgets (doc 10, 7): 1440 x 900 16 ms,
/// 6016 x 3384 1 s, 7680 x 4320 2 s.
final class RendererPerformanceTests: XCTestCase {
    static var perf: Bool { ProcessInfo.processInfo.environment["KOPPSA_PERF"] == "1" }

    /// `count` pushes of 256 points: seeded wavy strokes across the frame, radius 0.08.
    static func strokes(_ count: Int, lastPoints: Int = 256) -> [FlowPush] {
        (0..<count).map { k in
            let y0 = 0.1 + 0.8 * Double(k) / Double(max(count - 1, 1)), phase = Double(k) * 0.7
            let n = k == count - 1 ? lastPoints : 256
            let points = (0..<n).map { i -> WorkingPoint in
                let s = Double(i) / 255
                return WorkingPoint(x: 0.05 + 0.9 * s, y: y0 + 0.08 * sin(s * 9 + phase))
            }
            return FlowPush(points: points, radius: 0.08, strength: 0.7)
        }
    }

    /// The editor re-renders on every drag step: 63 finished pushes and one growing by 16 points a step, each step a
    /// new recipe, 1440 x 900, full Finish.
    func testFlowWhileDragging1440() throws {
        guard Self.perf else { throw XCTSkip("Timings run with KOPPSA_PERF=1 in Release") }
        let renderer = try WallpaperRenderer.shared()
        let size = WallpaperSize(width: 1440, height: 900)
        var runs = [Double]()
        for step in 0..<16 {
            var recipe = try WP.flow { $0.detail = 6; $0.pushes = Self.strokes(64, lastPoints: 16 * (step + 1)) }
            recipe.set(\.finish, WP.fullFinish)
            let t0 = CFAbsoluteTimeGetCurrent()
            let image = try renderer.renderNow(recipe: recipe, palette: WP.palette, size: size)
            runs.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
            XCTAssertEqual(image.width, 1440)
        }
        let sorted = runs.dropFirst().sorted()
        let median = sorted[sorted.count / 2]
        print(String(format: "K TIME flow while dragging 1440 x 900: median %.1f ms (max %.1f), budget 16 ms", median, sorted.last!))
        XCTAssertLessThan(median, 16)
    }

    /// A Flow the renderer has not seen: every push moved by a different tiny amount each run, so no cached field
    /// is reused and the whole field is built (opening a wallpaper with 64 pushes).
    func testFlowColdField1440() throws {
        guard Self.perf else { throw XCTSkip("Timings run with KOPPSA_PERF=1 in Release") }
        let renderer = try WallpaperRenderer.shared()
        let size = WallpaperSize(width: 1440, height: 900)
        var runs = [Double]()
        for run in 0..<6 {
            var recipe = try WP.flow {
                $0.detail = 6
                $0.pushes = Self.strokes(64).map { p in
                    var p = p
                    p.points = p.points.map { WorkingPoint(x: $0.x + 1e-4 * Double(run), y: $0.y) }
                    return p
                }
            }
            recipe.set(\.finish, WP.fullFinish)
            let t0 = CFAbsoluteTimeGetCurrent()
            _ = try renderer.renderNow(recipe: recipe, palette: WP.palette, size: size)
            runs.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        }
        let sorted = runs.dropFirst().sorted()
        print(String(format: "K TIME flow cold field 1440 x 900: median %.1f ms (runs %@)", sorted[sorted.count / 2],
                     sorted.map { String(format: "%.1f", $0) }.joined(separator: ", ")))
        XCTAssertLessThan(sorted[sorted.count / 2], 16)
    }

    func time(_ label: String, _ w: Int, _ h: Int, budgetMS: Double) throws {
        guard Self.perf else { throw XCTSkip("Timings run with KOPPSA_PERF=1 in Release") }
        let table = ToneTable(palette: WP.palette)
        var recipe: WallpaperRecipe = switch label {
        case let l where l.hasPrefix("aurora"):
            try WP.aurora { $0 = $0.withShapeCount(12, tones: table, seed: 42) }
        case let l where l.hasPrefix("bands"):
            // Eight bands: the five tones, then three more.
            try WP.bands { p in
                p.bands = (0..<8).map { k in
                    var b = p.bands[k % p.bands.count]
                    b.offset = k == 0 ? 0 : 0.1 * Double(k)
                    b.nodes = [0.05, -0.05, 0.1, 0, -0.1, 0.05]
                    return b
                }
            }
        case let l where l.hasPrefix("rings"):
            try WP.rings { p in p.rings = (0..<24).map { p.rings[$0 % p.rings.count] }; p.wobble = 0.5 }
        case let l where l.hasPrefix("stripes"):
            try WP.stripes { $0 = $0.withStripeCount(40, tones: table, seed: 42); $0.bend = 0.5; $0.edge = 0.5 }
        case let l where l.hasPrefix("tiles"):
            try WP.tiles { $0.columns = 48; $0.jitter = 0.5; $0.overrides = [TileIndex(column: 3, row: 3): TileOverride(fill: .soft(angle: 45))] }
        case let l where l.hasPrefix("dots"):
            try WP.dots { $0.spacing = 6 }
        case let l where l.hasPrefix("flow"):
            try WP.flow { $0.detail = 6; $0.pushes = Self.strokes(64) }
        case "linear": try WP.linear()
        case "radial": try WP.radial { $0.focalDistance = 0.4 }
        case "conic": try WP.conic()
        case "mesh 4 x 4": try WP.mesh()
        default: try WP.mesh { $0 = $0.resized(columns: 6, rows: 6, tones: table, seed: 42) }
        }
        recipe.set(\.finish, WP.fullFinish)
        // The worst case: no blur, so pass 1 runs at the full output size.
        if label.hasSuffix("no blur") { recipe.set(\.finish.blur, 0) }
        let renderer = try WallpaperRenderer.shared()
        let size = WallpaperSize(width: w, height: h)
        _ = try renderer.renderNow(recipe: recipe, palette: WP.palette, size: size)
        var runs = [Double]()
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTClockMetric()], options: options) {
            let t0 = CFAbsoluteTimeGetCurrent()
            let image = try? renderer.renderNow(recipe: recipe, palette: WP.palette, size: size)
            runs.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
            XCTAssertEqual(image?.width, w)
        }
        let sorted = runs.suffix(5).sorted()
        let median = sorted[sorted.count / 2]
        print(String(format: "K TIME %@ %d x %d: median %.1f ms (runs %@), budget %.0f ms, setup %.1f ms", label,
                     w, h, median, sorted.map { String(format: "%.1f", $0) }.joined(separator: ", "), budgetMS,
                     renderer.setupSeconds * 1000))
        XCTAssertLessThan(median, budgetMS)
    }

    func testLinear1440() throws { try time("linear", 1440, 900, budgetMS: 16) }
    func testLinear6K() throws { try time("linear", 6016, 3384, budgetMS: 1000) }
    func testLinear8K() throws { try time("linear", 7680, 4320, budgetMS: 2000) }
    func testRadial1440() throws { try time("radial", 1440, 900, budgetMS: 16) }
    func testRadial6K() throws { try time("radial", 6016, 3384, budgetMS: 1000) }
    func testRadial8K() throws { try time("radial", 7680, 4320, budgetMS: 2000) }
    func testConic1440() throws { try time("conic", 1440, 900, budgetMS: 16) }
    func testConic6K() throws { try time("conic", 6016, 3384, budgetMS: 1000) }
    func testConic8K() throws { try time("conic", 7680, 4320, budgetMS: 2000) }
    func testMesh41440() throws { try time("mesh 4 x 4", 1440, 900, budgetMS: 16) }
    func testMesh46K() throws { try time("mesh 4 x 4", 6016, 3384, budgetMS: 1000) }
    func testMesh48K() throws { try time("mesh 4 x 4", 7680, 4320, budgetMS: 2000) }
    func testMesh61440() throws { try time("mesh 6 x 6", 1440, 900, budgetMS: 16) }
    func testMesh66K() throws { try time("mesh 6 x 6", 6016, 3384, budgetMS: 1000) }
    func testMesh68K() throws { try time("mesh 6 x 6", 7680, 4320, budgetMS: 2000) }
    func testMesh6NoBlur8K() throws { try time("mesh 6 x 6 no blur", 7680, 4320, budgetMS: 2000) }
    func testAurora1440() throws { try time("aurora 12", 1440, 900, budgetMS: 16) }
    func testAurora6K() throws { try time("aurora 12", 6016, 3384, budgetMS: 1000) }
    func testAurora8K() throws { try time("aurora 12", 7680, 4320, budgetMS: 2000) }
    func testAuroraNoBlur8K() throws { try time("aurora 12 no blur", 7680, 4320, budgetMS: 2000) }
    func testBands1440() throws { try time("bands 8", 1440, 900, budgetMS: 16) }
    func testBands6K() throws { try time("bands 8", 6016, 3384, budgetMS: 1000) }
    func testBands8K() throws { try time("bands 8", 7680, 4320, budgetMS: 2000) }
    func testBandsNoBlur8K() throws { try time("bands 8 no blur", 7680, 4320, budgetMS: 2000) }
    func testRings1440() throws { try time("rings 24", 1440, 900, budgetMS: 16) }
    func testRings6K() throws { try time("rings 24", 6016, 3384, budgetMS: 1000) }
    func testRings8K() throws { try time("rings 24", 7680, 4320, budgetMS: 2000) }
    func testFlow1440() throws { try time("flow detail 6, 64 pushes", 1440, 900, budgetMS: 16) }
    func testFlow6K() throws { try time("flow detail 6, 64 pushes", 6016, 3384, budgetMS: 1000) }
    func testFlow8K() throws { try time("flow detail 6, 64 pushes", 7680, 4320, budgetMS: 2000) }
    func testFlowNoBlur8K() throws { try time("flow detail 6, 64 pushes no blur", 7680, 4320, budgetMS: 2000) }
    func testRingsNoBlur8K() throws { try time("rings 24 no blur", 7680, 4320, budgetMS: 2000) }
    func testStripes1440() throws { try time("stripes 40", 1440, 900, budgetMS: 16) }
    func testStripes6K() throws { try time("stripes 40", 6016, 3384, budgetMS: 1000) }
    func testStripes8K() throws { try time("stripes 40", 7680, 4320, budgetMS: 2000) }
    func testStripesNoBlur8K() throws { try time("stripes 40 no blur", 7680, 4320, budgetMS: 2000) }
    func testTiles1440() throws { try time("tiles 48 x 48", 1440, 900, budgetMS: 16) }
    func testTiles6K() throws { try time("tiles 48 x 48", 6016, 3384, budgetMS: 1000) }
    func testTiles8K() throws { try time("tiles 48 x 48", 7680, 4320, budgetMS: 2000) }
    func testTilesNoBlur8K() throws { try time("tiles 48 x 48 no blur", 7680, 4320, budgetMS: 2000) }
    func testDots1440() throws { try time("dots spacing 6", 1440, 900, budgetMS: 16) }
    func testDots6K() throws { try time("dots spacing 6", 6016, 3384, budgetMS: 1000) }
    func testDots8K() throws { try time("dots spacing 6", 7680, 4320, budgetMS: 2000) }
    func testDotsNoBlur8K() throws { try time("dots spacing 6 no blur", 7680, 4320, budgetMS: 2000) }
}
