import CoreGraphics
import Foundation
import ImageIO
import Testing
import KoppsaEngine
@testable import KoppsaWallpaper
@testable import KoppsaStore

/// Audit 6, S2 and S9: the off-main path (the renderer's image over its own buffer, rendered and encoded as one job)
/// makes the same file as the path before it (the job alive until a copy of the output is made, encoded by the
/// caller), kept here as the reference.
enum WallpaperJobFixtures {
    static let eightK = WallpaperSize(width: 7680, height: 4320)
    static let palette = StoreFixtures.fuji().palette

    static func recipe(_ form: WallpaperForm) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: form, palette: palette, seed: 3)
        r.name = "Equivalence \(form.rawValue)"
        return r
    }

    /// The old path: render, copy, encode.
    static func reference(_ recipe: WallpaperRecipe, size: WallpaperSize, format: WallpaperFormat) throws -> Data {
        let image = try WallpaperRenderer.shared().renderCopying(recipe: recipe, palette: palette, size: size)
        return try WallpaperImageFile.data(image, format: format, title: recipe.name)
    }

    static func job(_ recipe: WallpaperRecipe, size: WallpaperSize, format: WallpaperFormat) async throws -> Data {
        try await WallpaperImageJob.make(format: format, title: recipe.name) {
            try await WallpaperRenderer.ready().render(recipe: recipe, palette: palette, size: size)
        }
    }

    /// The file's pixels, decoded to RGBA rows.
    static func pixels(_ data: Data) throws -> (width: Int, height: Int, bytes: [UInt8]) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let space = try #require(image.colorSpace)
        try bytes.withUnsafeMutableBytes { raw in
            let ctx = try #require(CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                             bytesPerRow: w * 4, space: space,
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return (w, h, bytes)
    }
}

@Suite(.serialized) struct WallpaperImageJobTests {
    typealias F = WallpaperJobFixtures

    // Every form at 8K: the same PNG pixels, and the same file bytes (format and metadata) as before.
    @Test(arguments: WallpaperForm.allCases)
    func eightKPNGIsUnchanged(form: WallpaperForm) async throws {
        let recipe = try F.recipe(form)
        let new = try await F.job(recipe, size: F.eightK, format: .png)
        let old = try F.reference(recipe, size: F.eightK, format: .png)
        let a = try F.pixels(new), b = try F.pixels(old)
        #expect(a.width == 7680 && a.height == 4320)
        #expect(a.width == b.width && a.height == b.height)
        #expect(a.bytes == b.bytes, "\(form.rawValue)")
        #expect(new == old, "\(form.rawValue): file bytes")
    }

    // HEIC and JPEG at a smaller size, P3 too: the same bytes.
    @Test func otherFormatsAndP3AreUnchanged() async throws {
        let size = WallpaperSize(width: 1931, height: 1087)
        for form in [WallpaperForm.linear, .mesh, .flow] {
            let recipe = try F.recipe(form)
            for format in WallpaperFormat.allCases {
                #expect(try await F.job(recipe, size: size, format: format)
                        == F.reference(recipe, size: size, format: format), "\(form.rawValue) \(format.rawValue)")
            }
            let p3 = try await WallpaperImageJob.make(format: .png, title: recipe.name) {
                try await WallpaperRenderer.ready().render(recipe: recipe, palette: F.palette, size: size,
                                                           colorSpace: .displayP3)
            }
            let old = try WallpaperImageFile.data(
                WallpaperRenderer.shared().renderCopying(recipe: recipe, palette: F.palette, size: size,
                                                         colorSpace: .displayP3), format: .png, title: recipe.name)
            #expect(p3 == old, "\(form.rawValue) P3")
        }
    }

    // At most two jobs at once; a cancelled job never runs.
    @Test func theGateRunsTwoAtOnceAndDropsCancelledJobs() async throws {
        let gate = WallpaperJobGate(limit: 2)
        let ran = Heard()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<6 {
                group.addTask {
                    try await gate.run {
                        ran.add()
                        try await Task.sleep(for: .milliseconds(20))
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(await gate.mostAtOnce == 2 && ran.count == 6)
        let blocker = Task { try await gate.run { try await Task.sleep(for: .milliseconds(200)) } }
        let blocker2 = Task { try await gate.run { try await Task.sleep(for: .milliseconds(200)) } }
        try await Task.sleep(for: .milliseconds(20))
        let waiting = Task { try await gate.run { ran.add() } }
        waiting.cancel()
        await #expect(throws: CancellationError.self) { try await waiting.value }
        _ = try await (blocker.value, blocker2.value)
        #expect(ran.count == 6)
    }
}
