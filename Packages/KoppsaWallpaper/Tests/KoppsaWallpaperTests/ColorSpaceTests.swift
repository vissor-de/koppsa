import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K4b: renders in sRGB or Display P3 (doc 10 5): OKLab to linear P3 in the kernels, tones mapped to the gamut.
@Suite struct WallpaperColorSpaceTests {
    /// A red inside Display P3 and outside sRGB.
    static let wideRed = OKLCH(L: 0.64, C: 0.285, h: 29)

    /// Fuji dawn with Sunrise replaced by the wide red (same id, so the default recipes use it).
    static var widePalette: Palette {
        let fuji = Fixtures.fujiDawn
        let tones = fuji.tones.map { t -> Tone in
            guard t.name == "Sunrise" else { return t }
            return Tone(id: t.id, color: wideRed, name: t.name, weight: t.weight, salience: t.salience, role: t.role,
                        locked: t.locked, origin: t.origin)
        }
        // Safe: the fixture's five tones.
        return try! Palette(id: fuji.id, name: "Wide dawn", tones: tones, source: fuji.source)
    }

    /// A Linear whose stops are all Sunrise, with no grain: one flat colour.
    static func flat() throws -> WallpaperRecipe {
        let sunrise = WP.tone("Sunrise")
        var r = try WP.linear { $0.stops = $0.stops.map { var s = $0; s.tone = ToneRef(sunrise); return s } }
        r.set(\.finish.grainAmount, 0)
        return r
    }

    /// The image's 8-bit pixel at (x, y) in `space`.
    static func pixel(_ image: CGImage, in space: CGColorSpace, x: Int, y: Int) -> SIMD3<Int> {
        bytes(image, in: space)[x, y, image.width]
    }

    /// The image drawn into `space`, 8-bit RGBX, rows from the top.
    static func bytes(_ image: CGImage, in space: CGColorSpace) -> [UInt8] {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        bytes.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return bytes
    }

    static func expected(_ c: OKLCH, _ gamut: Gamut) -> SIMD3<Int> {
        let e = c.mapped(to: gamut).encoded(in: gamut)
        func q(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return SIMD3(q(e.r), q(e.g), q(e.b))
    }

    @Test func theWideToneIsOutsideSRGBAndInsideP3() {
        #expect(!Self.wideRed.isInGamut(.sRGB) && Self.wideRed.isInGamut(.displayP3))
        #expect(ToneTable(palette: Self.widePalette).hasWideTones)
        #expect(!ToneTable(palette: Fixtures.fujiDawn).hasWideTones)
    }

    @Test func aP3RenderCarriesDisplayP3AndKeepsTheWideTone() throws {
        let renderer = try WP.renderer()
        let size = WallpaperSize(width: 64, height: 40)
        let p3Space = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let srgbSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let p3 = try renderer.renderNow(recipe: try Self.flat(), palette: Self.widePalette, size: size, colorSpace: .displayP3)
        #expect(p3.colorSpace?.name == CGColorSpace.displayP3)
        #expect(p3.width == 64 && p3.height == 40)
        let got = Self.pixel(p3, in: p3Space, x: 32, y: 20)
        #expect(Pixels.diff(got, Self.expected(Self.wideRed, .displayP3)) <= 2, "\(got)")
        // The sRGB render maps the tone into sRGB.
        let srgb = try renderer.renderNow(recipe: try Self.flat(), palette: Self.widePalette, size: size, colorSpace: .sRGB)
        #expect(srgb.colorSpace?.name == CGColorSpace.sRGB)
        let s = Self.pixel(srgb, in: srgbSpace, x: 32, y: 20)
        #expect(Pixels.diff(s, Self.expected(Self.wideRed, .sRGB)) <= 2, "\(s)")
        // In P3, the P3 render is more saturated than the sRGB one: the red channel lead is larger.
        let sInP3 = Self.pixel(srgb, in: p3Space, x: 32, y: 20)
        #expect(got.x - got.y > sInP3.x - sInP3.y + 4, "p3 \(got) srgb-in-p3 \(sInP3) want \(Self.expected(Self.wideRed, .displayP3)) srgb \(s)")
    }

    @Test func anSRGBPaletteRendersTheSameInEitherSpace() throws {
        let renderer = try WP.renderer()
        let size = WallpaperSize(width: 80, height: 50)
        let srgbSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let a = try renderer.renderNow(recipe: try WP.linear(), palette: WP.palette, size: size, colorSpace: .sRGB)
        let b = try renderer.renderNow(recipe: try WP.linear(), palette: WP.palette, size: size, colorSpace: .displayP3)
        // Drawn into sRGB, the P3 render lands on the same colours.
        for (x, y) in [(5, 5), (40, 25), (75, 45)] {
            #expect(Pixels.diff(Self.pixel(a, in: srgbSpace, x: x, y: y), Self.pixel(b, in: srgbSpace, x: x, y: y)) <= 3)
        }
    }

    @Test func outOfMemoryNamesTheSize() {
        let e = WallpaperError.outOfMemory(width: 8192, height: 8192)
        #expect(e == .outOfMemory(width: 8192, height: 8192))
    }
}

extension WallpaperGoldenTests {
    /// K4b: one Display P3 golden, the default Linear from a palette with a tone outside sRGB.
    @Test func matchTheP3Golden() throws {
        let name = "linear-p3-wide-320x200"
        let image = try WP.renderer().renderNow(recipe: try WP.linear(), palette: WallpaperColorSpaceTests.widePalette,
                                                size: WallpaperSize(width: 320, height: 200), colorSpace: .displayP3)
        let url = WP.goldenFolder.appendingPathComponent(name + ".png")
        if WP.updatingGoldens {
            try FileManager.default.createDirectory(at: WP.goldenFolder, withIntermediateDirectories: true)
            try WP.writePNG(image, to: url)
            return
        }
        let golden = try #require(WP.readPNG(url), "missing \(name).png: run scripts/update-wallpaper-goldens.sh")
        #expect(golden.colorSpace?.name == CGColorSpace.displayP3)
        let p3 = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let a = WallpaperColorSpaceTests.bytes(image, in: p3), b = WallpaperColorSpaceTests.bytes(golden, in: p3)
        var over = 0, worst = 0
        for y in stride(from: 0, to: 200, by: 4) {
            for x in stride(from: 0, to: 320, by: 4) {
                let d = Pixels.diff(a[x, y, 320], b[x, y, 320])
                worst = max(worst, d)
                if d > 2 { over += 1 }
            }
        }
        #expect(Double(over) / Double(80 * 50) <= 0.005, "\(name): \(over) samples more than 2/255 off")
        #expect(worst <= 6, "\(name): \(worst)/255")
    }
}

extension Array where Element == UInt8 {
    /// The RGB at (x, y) of RGBX bytes `width` pixels wide.
    subscript(x: Int, y: Int, width: Int) -> SIMD3<Int> {
        let i = (y * width + x) * 4
        return SIMD3(Int(self[i]), Int(self[i + 1]), Int(self[i + 2]))
    }
}
