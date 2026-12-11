import CoreGraphics
import Foundation
import ImageIO
import KoppsaColor
import KoppsaEngine
@testable import KoppsaWallpaper
import UniformTypeIdentifiers

/// 8-bit RGBA pixels of a render, rows from the top.
struct Pixels: Equatable {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init(_ image: CGImage) {
        let width = image.width, height = image.height
        self.width = width
        self.height = height
        var out = [UInt8](repeating: 0, count: width * height * 4)
        // Safe: an sRGB colour space always exists.
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        out.withUnsafeMutableBytes { raw in
            // Same colour space as the render, so drawing copies the bytes.
            let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: width * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = out
    }

    subscript(x: Int, y: Int) -> SIMD3<Int> {
        let i = (y * width + x) * 4
        return SIMD3(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
    }

    /// The largest channel difference between two pixels.
    static func diff(_ a: SIMD3<Int>, _ b: SIMD3<Int>) -> Int {
        let d = a &- b
        return max(abs(d.x), abs(d.y), abs(d.z))
    }

    /// OKLCH of a pixel.
    func oklch(x: Int, y: Int) -> OKLCH {
        let p = self[x, y]
        return OKLCH(RGB(r: Double(p.x) / 255, g: Double(p.y) / 255, b: Double(p.z) / 255))
    }
}

enum WP {
    static var palette: Palette { Fixtures.fujiDawn }

    static func tone(_ name: String, in palette: Palette = Fixtures.fujiDawn) -> Tone {
        // Safe: test names from the fixture.
        palette.tones.first { $0.name == name }!
    }

    static func renderer() throws -> WallpaperRenderer { try WallpaperRenderer.shared() }

    static func render(_ recipe: WallpaperRecipe, palette: Palette? = Fixtures.fujiDawn, _ w: Int, _ h: Int) throws -> Pixels {
        Pixels(try renderer().renderNow(recipe: recipe, palette: palette, size: WallpaperSize(width: w, height: h)))
    }

    static func linear(_ edit: (inout LinearParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .linear, palette: Fixtures.fujiDawn, seed: 42)
        guard case .linear(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .linear(p))
        return r
    }

    static func radial(_ edit: (inout RadialParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .radial, palette: Fixtures.fujiDawn, seed: 42)
        guard case .radial(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .radial(p))
        return r
    }

    static func conic(_ edit: (inout ConicParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .conic, palette: Fixtures.fujiDawn, seed: 42)
        guard case .conic(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .conic(p))
        return r
    }

    static func mesh(_ edit: (inout MeshParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .mesh, palette: Fixtures.fujiDawn, seed: 42)
        guard case .mesh(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .mesh(p))
        return r
    }

    static func aurora(seed: UInt64 = 42, _ edit: (inout AuroraParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .aurora, palette: Fixtures.fujiDawn, seed: seed)
        guard case .aurora(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .aurora(p))
        return r
    }

    static func bands(seed: UInt64 = 42, _ edit: (inout BandsParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .bands, palette: Fixtures.fujiDawn, seed: seed)
        guard case .bands(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .bands(p))
        return r
    }

    static func rings(seed: UInt64 = 42, _ edit: (inout RingsParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .rings, palette: Fixtures.fujiDawn, seed: seed)
        guard case .rings(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .rings(p))
        return r
    }

    static func auroraParams(_ r: WallpaperRecipe) -> AuroraParams {
        guard case .aurora(let p) = r.formParams else { fatalError() }
        return p
    }

    static func bandsParams(_ r: WallpaperRecipe) -> BandsParams {
        guard case .bands(let p) = r.formParams else { fatalError() }
        return p
    }

    static func ringsParams(_ r: WallpaperRecipe) -> RingsParams {
        guard case .rings(let p) = r.formParams else { fatalError() }
        return p
    }

    static func stripes(seed: UInt64 = 42, _ edit: (inout StripesParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .stripes, palette: Fixtures.fujiDawn, seed: seed)
        guard case .stripes(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .stripes(p))
        return r
    }

    static func stripesParams(_ r: WallpaperRecipe) -> StripesParams {
        guard case .stripes(let p) = r.formParams else { fatalError() }
        return p
    }

    static func tiles(seed: UInt64 = 42, _ edit: (inout TilesParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .tiles, palette: Fixtures.fujiDawn, seed: seed)
        guard case .tiles(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .tiles(p))
        return r
    }

    static func tilesParams(_ r: WallpaperRecipe) -> TilesParams {
        guard case .tiles(let p) = r.formParams else { fatalError() }
        return p
    }

    static func dots(seed: UInt64 = 42, _ edit: (inout DotsParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .dots, palette: Fixtures.fujiDawn, seed: seed)
        guard case .dots(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .dots(p))
        return r
    }

    static func dotsParams(_ r: WallpaperRecipe) -> DotsParams {
        guard case .dots(let p) = r.formParams else { fatalError() }
        return p
    }

    static func flow(seed: UInt64 = 42, _ edit: (inout FlowParams) -> Void = { _ in }) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: .flow, palette: Fixtures.fujiDawn, seed: seed)
        guard case .flow(var p) = r.formParams else { fatalError() }
        edit(&p)
        r.set(\.formParams, .flow(p))
        return r
    }

    static func flowParams(_ r: WallpaperRecipe) -> FlowParams {
        guard case .flow(let p) = r.formParams else { fatalError() }
        return p
    }

    /// Three fixed push strokes: an arc, a line and a wave.
    static var threeStrokes: [FlowPush] {
        let arc = (0..<40).map { i -> WorkingPoint in
            let a = Double(i) / 39 * .pi
            return WorkingPoint(x: 0.3 + 0.18 * cos(a), y: 0.5 - 0.18 * sin(a))
        }
        let line = (0..<20).map { WorkingPoint(x: 0.55 + 0.3 * Double($0) / 19, y: 0.62) }
        let wave = (0..<60).map { i -> WorkingPoint in
            let x = 0.1 + 0.8 * Double(i) / 59
            return WorkingPoint(x: x, y: 0.35 + 0.06 * sin(x * 4 * .pi))
        }
        return [FlowPush(points: arc, radius: 0.06, strength: 0.8), FlowPush(points: line, radius: 0.1, strength: 1),
                FlowPush(points: wave, radius: 0.04, strength: 0.6)]
    }

    static func meshParams(_ r: WallpaperRecipe) -> MeshParams {
        guard case .mesh(let p) = r.formParams else { fatalError() }
        return p
    }

    static func name(of ref: ToneRef) -> String? {
        Fixtures.fujiDawn.tones.first { $0.id == ref.tone }?.name
    }

    /// The Finish used by the finish-all golden and the timings.
    static let fullFinish = Finish(grainAmount: 0.3, grainSize: .medium, grainTinted: true, blur: 20, falloff: -0.4,
                                   rotation: 30, zoom: 1.2)

    // MARK: Goldens

    /// Packages/KoppsaWallpaper/Tests/Golden/Wallpaper.
    static let goldenFolder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Golden/Wallpaper")

    static var updatingGoldens: Bool { ProcessInfo.processInfo.environment["KOPPSA_UPDATE_GOLDENS"] == "1" }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func readPNG(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// Share of pixels with a channel more than 2/255 off, and the largest difference.
    static func compare(_ a: Pixels, _ b: Pixels) -> (overShare: Double, worst: Int) {
        var over = 0, worst = 0
        for y in 0..<a.height {
            for x in 0..<a.width {
                let d = Pixels.diff(a[x, y], b[x, y])
                worst = max(worst, d)
                if d > 2 { over += 1 }
            }
        }
        return (Double(over) / Double(a.width * a.height), worst)
    }
}
