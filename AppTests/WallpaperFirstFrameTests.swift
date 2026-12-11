import CoreGraphics
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// The first frame of the editor and of Wallpapers home is complete: the form strip's eleven thumbnails and home's
/// first rows are drawn before they show, never an empty thumbnail. Runs on the models over a temporary store, with
/// the engine's renders off screen; no window opens and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct WallpaperFirstFrameTests {
    /// A model on a fresh thumbnail cache whose strip renders are counted (and can fail).
    final class Counter {
        var calls = 0
        var fail = false
        var editorShownAtCall: [Bool] = []
    }

    static func model(_ env: WallpaperTests.Env, _ counter: Counter) -> WallpapersModel {
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        model.stripRender = { [weak model] key, priority in
            counter.calls += 1
            counter.editorShownAtCall.append(model?.editor != nil)
            if counter.fail { return nil }
            return await WallpaperRender.image(key, priority: priority)
        }
        return model
    }

    @Test func openingDrawsAllElevenBeforeTheEditorShowsAndReopeningComesFromMemory() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let counter = Counter()
        let model = Self.model(env, counter)
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .mesh, from: .yours(palette)))
        await model.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        // Every strip image was there before the editor was: all eleven rendered while it was nil.
        #expect(counter.calls == 11 && counter.editorShownAtCall.allSatisfy { !$0 })
        #expect(editor.strip.images.count == 11 && editor.strip.shown.count == 11)
        for form in WallpaperForm.allCases {
            let recipe = try #require(editor.stripRecipe(form))
            let key = try #require(WallpaperThumbnails.key(recipe, palette: editor.palette,
                                                           points: WallpaperThumbnails.defaultStripPoints))
            #expect(editor.strip.shown[form] == key, "\(form) drawn from what a click gives")
        }
        print("FIRSTFRAME open cost \(model.lastOpenCost)")
        // A second wallpaper, with the engine warm: what an opening usually adds.
        let other = try #require(await model.create(form: .rings, from: .yours(palette)))
        await model.show(other, display: WallpaperDisplay.drawn)
        print("FIRSTFRAME warm open cost \(model.lastOpenCost)")
        await model.show(id, display: WallpaperDisplay.drawn)
        counter.calls = 0
        // Reopened in this session: from memory at once, nothing rendered.
        await model.show(nil, display: WallpaperDisplay.drawn)
        counter.calls = 0
        await model.show(id, display: WallpaperDisplay.drawn)
        let again = try #require(model.editor)
        #expect(counter.calls == 0 && again.strip.images.count == 11)
        // Even with the GPU failing, a reopened strip shows its last images.
        await model.show(nil, display: WallpaperDisplay.drawn)
        counter.fail = true
        await model.show(id, display: WallpaperDisplay.drawn)
        #expect(try #require(model.editor).strip.images.count == 11)
    }

    @Test func aFailedRenderOnTheFirstOpeningShowsADrawingNeverNothing() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let counter = Counter()
        counter.fail = true
        let model = Self.model(env, counter)
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .aurora, from: .yours(palette)))
        await model.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        #expect(editor.strip.images.count == 11)
        // Not the forms' pictures: no keys, so the strip asks again when it lays out.
        #expect(editor.strip.shown.isEmpty)
        // The CPU drawing is the colours in order, at the thumbnail's size.
        let image = WallpaperStripThumbnails.cpuDrawing(editor.recipe, palette: editor.palette,
                                                        size: WallpaperSize(width: 144, height: 84))
        #expect(image.width == 144 && image.height == 84)
        // A later render that fails again keeps what shows.
        let before = editor.strip.images
        let linear = try #require(editor.stripRecipe(.linear))
        let key = try #require(WallpaperThumbnails.key(linear, palette: editor.palette, points: CGSize(width: 80, height: 42)))
        editor.strip.delay = .milliseconds(10)
        editor.strip.want(.linear, key)
        await editor.strip.settled()
        #expect(editor.strip.images[.linear] === before[.linear] && editor.strip.images.count == 11)
    }

    @Test func homeDrawsItsFirstRowsBeforeItShowsAndPrefetchesTheNext() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = Self.model(env, Counter())
        let cache = model.thumbnails
        cache.cardPoints = CGSize(width: 240, height: KMetrics.Wallpaper.cardThumbHeight)
        let palette = try await WallpaperTests.palette(env)
        for _ in 0..<16 { _ = try #require(await model.create(form: .linear, from: .yours(palette))) }
        await model.reload()
        let entries = model.entries
        #expect(entries.count == 16)
        func cached(_ i: Int) -> Bool {
            let e = entries[i]
            guard let key = WallpaperThumbnails.key(e.recipe, palette: model.palette(for: e.recipe),
                                                    points: cache.cardPoints!) else { return false }
            return cache.cached(key) != nil
        }
        // Four rows of three, the first starting with the New wallpaper card: the first eleven cards are drawn.
        #expect((0..<11).allSatisfy(cached))
        #expect(!(11..<16).contains(where: cached))
        // Scrolling: a card of row 2 appearing draws rows 3 and 4 ahead (positions up to 14).
        await model.cardAppeared(at: 7).value
        #expect((0..<14).allSatisfy(cached))
        #expect(!cached(14))
        await model.cardAppeared(at: 13).value
        #expect((0..<16).allSatisfy(cached))
    }
}
