import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import Testing
@testable import KoppsaWallpaper

/// K5: a render that shows more than the output (the portrait and crop previews, doc 10 5.1) measures the light
/// falloff on the output's frame and counts grain and dither from its corner, so inside the frame it equals the
/// export at the frame's size.
@Suite struct OutputFrameTests {
    static func compare(_ big: CGImage, at origin: (x: Int, y: Int), _ small: CGImage) -> Int {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let a = WallpaperColorSpaceTests.bytes(big, in: space), b = WallpaperColorSpaceTests.bytes(small, in: space)
        var worst = 0
        for y in 0..<small.height {
            for x in 0..<small.width {
                worst = max(worst, Pixels.diff(a[x + origin.x, y + origin.y, big.width], b[x, y, small.width]))
            }
        }
        return worst
    }

    @Test(arguments: [(300, 300, 138, 300), (320, 210, 320, 180), (240, 240, 240, 150)])
    func theFrameInsideALargerRenderEqualsTheExport(_ w: Int, _ h: Int, _ fw: Int, _ fh: Int) throws {
        var recipe = try WP.linear()
        recipe.set(\.finish.falloff, -0.6)
        recipe.set(\.finish.grainAmount, 0.35)
        let renderer = try WP.renderer()
        let preview = try renderer.renderNow(recipe: recipe, palette: WP.palette, size: WallpaperSize(width: w, height: h),
                                             frame: WallpaperSize(width: fw, height: fh))
        let export = try renderer.renderNow(recipe: recipe, palette: WP.palette, size: WallpaperSize(width: fw, height: fh))
        #expect(Self.compare(preview, at: ((w - fw) / 2, (h - fh) / 2), export) <= 2)
        // Without the frame, the falloff is measured on the whole render: the corners of the frame differ.
        let whole = try renderer.renderNow(recipe: recipe, palette: WP.palette, size: WallpaperSize(width: w, height: h))
        if (w, h) != (fw, fh) { #expect(Self.compare(whole, at: ((w - fw) / 2, (h - fh) / 2), export) > 2) }
    }

    @Test func noFrameIsTheWholeRender() throws {
        let renderer = try WP.renderer()
        var recipe = try WP.radial()
        recipe.set(\.finish, WP.fullFinish)
        let size = WallpaperSize(width: 160, height: 100)
        let a = Pixels(try renderer.renderNow(recipe: recipe, palette: WP.palette, size: size))
        let b = Pixels(try renderer.renderNow(recipe: recipe, palette: WP.palette, size: size, frame: size))
        #expect(a == b)
    }
}
