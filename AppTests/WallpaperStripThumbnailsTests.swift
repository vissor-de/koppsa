import CoreGraphics
import Foundation
import KoppsaEngine
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Doc 10 5.4: the form strip shows what a click gives, refreshed in the background (debounced, low priority, the old
/// image kept until the new one is ready). The store runs with a fake render; no window opens and nothing is drawn.
@MainActor @Suite(.serialized) struct WallpaperStripThumbnailsTests {
    /// A 1 x 1 image, told apart by identity.
    static func image() -> CGImage {
        let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }

    static let recipe = try! WallpaperRecipe.makeDefault(form: .linear, palette: Fixtures.fujiDawn, seed: 1)

    static func key(_ n: Int) -> WallpaperRenderKey {
        WallpaperRenderKey(recipe: recipe, palette: nil, size: WallpaperSize(width: 10 + n, height: 10))
    }

    /// A store whose renders are counted per key and can be held until released.
    final class Fake {
        var calls: [WallpaperRenderKey] = []
        var images: [WallpaperRenderKey: CGImage] = [:]
        var held: [CheckedContinuation<Void, Never>] = []
        var hold = false
        var fail = false

        @MainActor func store() -> WallpaperStripThumbnails {
            let s = WallpaperStripThumbnails()
            s.delay = .milliseconds(60)
            s.cache = WallpaperThumbnails()
            s.render = { [self] key, _ in
                calls.append(key)
                if hold { await withCheckedContinuation { held.append($0) } }
                if fail { return nil }
                let image = WallpaperStripThumbnailsTests.image()
                images[key] = image
                return image
            }
            return s
        }

        func release() {
            let h = held
            held = []
            for c in h { c.resume() }
        }
    }

    @Test func aBurstOfEditsRendersOncePerChangedFormAfterTheDebounce() async throws {
        let fake = Fake()
        let store = fake.store()
        // Opening: every form with no image renders at once, one render each.
        for (i, form) in WallpaperForm.allCases.enumerated() { store.want(form, Self.key(i)) }
        await store.settled()
        #expect(fake.calls.count == 11 && store.images.count == 11)
        fake.calls = []
        // A burst: Linear five times, Radial twice, Conic asked for what it already shows.
        for n in 100..<105 { store.want(.linear, Self.key(n)) }
        store.want(.radial, Self.key(200))
        store.want(.radial, Self.key(201))
        store.want(.conic, Self.key(2))
        // Nothing renders inside the debounce; the old images stay.
        #expect(fake.calls.isEmpty && store.images.count == 11)
        await store.settled()
        #expect(fake.calls == [Self.key(104), Self.key(201)])
        #expect(store.images[.linear] === fake.images[Self.key(104)] && store.shown[.linear] == Self.key(104))
        #expect(store.images[.radial] === fake.images[Self.key(201)])
    }

    @Test func theOldImageStaysUntilTheNewOneIsReadyAndNothingIsEverEmpty() async throws {
        let fake = Fake()
        let store = fake.store()
        store.want(.mesh, Self.key(1))
        await store.settled()
        let old = try #require(store.images[.mesh])
        // A change renders after the debounce; while it renders, the old image is what shows.
        fake.hold = true
        store.want(.mesh, Self.key(2))
        try await Task.sleep(for: .milliseconds(150))
        #expect(fake.calls.last == Self.key(2) && fake.held.count == 1)
        #expect(store.images[.mesh] === old && store.shown[.mesh] == Self.key(1))
        // A newer edit arrives mid-render: the stale result is dropped, the newest one lands in one step.
        store.want(.mesh, Self.key(3))
        fake.release()
        try await Task.sleep(for: .milliseconds(150))
        #expect(store.images[.mesh] === old, "the stale render never shows")
        fake.release()
        await store.settled()
        #expect(store.shown[.mesh] == Self.key(3) && store.images[.mesh] === fake.images[Self.key(3)])
        // A failed render keeps what shows.
        fake.hold = false
        fake.fail = true
        let shown = store.images[.mesh]
        store.want(.mesh, Self.key(4))
        await store.settled()
        #expect(store.images[.mesh] === shown && store.images[.mesh] != nil)
    }

    @Test func aCachedLookShowsAtOnce() async throws {
        let fake = Fake()
        let store = fake.store()
        let cached = Self.image()
        store.cache.insert(Self.key(7), cached)
        store.want(.dots, Self.key(7))
        #expect(store.images[.dots] === cached && fake.calls.isEmpty)
        // A finished strip render goes into the cache too, so reopening the editor shows it at once.
        store.want(.flow, Self.key(8))
        await store.settled()
        let again = fake.store()
        again.cache = store.cache
        again.want(.flow, Self.key(8))
        #expect(again.images[.flow] != nil && fake.calls.count == 1)
    }

    @Test func theStripShowsWhatAClickGives() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await WallpaperTests.editing(env)
        let palette = try #require(editor.formPalette)
        // Not visited: the first-visit mapping from the current form.
        let first = try editor.recipe.switchingForm(to: .radial, palette: palette, aspect: WallpaperDisplay.aspect(editor.display))
        #expect(editor.stripRecipe(.radial)?.formParams == first.formParams)
        // Visited: its saved state.
        editor.switchForm(.radial)
        editor.shuffle()
        let radial = editor.recipe.formParams
        editor.switchForm(.mesh)
        #expect(editor.stripRecipe(.radial)?.formParams == radial)
        // The current form: itself.
        #expect(editor.stripRecipe(.mesh)?.formParams == editor.recipe.formParams)
        // A layout edit that keeps the colours (the Mesh's warp) changes no other form's recipe, so only the Mesh's
        // thumbnail renders again.
        let before = WallpaperForm.allCases.map { editor.stripRecipe($0) }
        editor.apply { r in
            guard case .mesh(var p) = r.formParams else { return }
            p.warp = p.warp > 0.5 ? 0.1 : 0.9
            r.formParams = .mesh(p)
        }
        let after = WallpaperForm.allCases.map { editor.stripRecipe($0) }
        for (i, form) in WallpaperForm.allCases.enumerated() where form != .mesh {
            #expect(before[i] == after[i], "\(form) keeps its key when only the Mesh layout moves")
        }
        withExtendedLifetime(model) {}
    }
}
