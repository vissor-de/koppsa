import CoreGraphics
import Foundation
import KoppsaWallpaper
import os
import Testing
@testable import Koppsa

/// The GPU warmed at launch and the preview ready on the editor's first frame. Runs on the models over a temporary
/// store with the engine's renders off screen; no window opens, the desktop picture is never touched and the sizes are
/// kept in a test suite's own defaults, never the app's.
@MainActor @Suite(.serialized) struct WallpaperWarmUpTests {
    /// Counts the warm-up's work across threads.
    final class Count: Sendable {
        private let lock = OSAllocatedUnfairLock(initialState: (started: 0, finished: 0))
        func start() { lock.withLock { $0.started += 1 } }
        func finish() { lock.withLock { $0.finished += 1 } }
        var started: Int { lock.withLock { $0.started } }
        var finished: Int { lock.withLock { $0.finished } }
    }

    static func defaults() -> (UserDefaults, String) {
        let name = "koppsa.tests.layout.\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test func theWarmUpRunsOnceAndAnEarlyOpeningWaitsForIt() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let count = Count()
        let warm = WallpaperWarmUp()
        warm.work = {
            count.start()
            try? await Task.sleep(for: .milliseconds(150))
            count.finish()
        }
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        model.warmUp = warm
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .mesh, from: .yours(palette)))
        // Launch starts it; an opening right after finds it running.
        warm.start()
        warm.start()
        #expect(count.finished == 0)
        await model.show(id, display: WallpaperDisplay.drawn)
        #expect(model.editor != nil)
        #expect(warm.starts == 1 && count.started == 1 && count.finished == 1)
        #expect(model.lastOpenCost >= .milliseconds(100), "the opening waited for the warm-up")
    }

    @Test func thePreviewIsDrawnBeforeTheEditorShowsWithARememberedRoom() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (defaults, name) = Self.defaults()
        defer { UserDefaults().removePersistentDomain(forName: name) }
        let earlier = WallpaperLayoutMemory(defaults: defaults)
        earlier.notePreviewRoom(CGSize(width: 700, height: 420))
        earlier.save()
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        model.warmUp = WallpaperWarmUp()
        model.layout = WallpaperLayoutMemory(defaults: defaults)
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .aurora, from: .yours(palette)))
        await model.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        let expected = editor.previewSize(room: CGSize(width: 700, height: 420))
        #expect(editor.previewPoints == expected)
        let image = try #require(editor.preview)
        #expect(image.width == Int((expected.width * KMetrics.Wallpaper.renderScale).rounded()))
    }

    @Test func withNoRememberedRoomThePreviewSizeComesFromTheWindow() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (defaults, name) = Self.defaults()
        defer { UserDefaults().removePersistentDomain(forName: name) }
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        model.warmUp = WallpaperWarmUp()
        model.layout = WallpaperLayoutMemory(defaults: defaults)
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .linear, from: .yours(palette)))
        await model.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        let content = WallpaperEditorLayout.keyWindowContent()
            ?? CGSize(width: KMetrics.Window.defaultWidth, height: KMetrics.Window.defaultHeight)
        let room = WallpaperEditorLayout.previewRoom(content: content, stopsBar: editor.recipe.hasStopsBar)
        #expect(editor.previewPoints == editor.previewSize(room: room))
        #expect(editor.preview != nil)
        // At the default window: 1440 x 900 less the sidebar, inspector, padding and the editor's rows.
        let standard = WallpaperEditorLayout.previewRoom(content: CGSize(width: 1440, height: 900), stopsBar: false)
        #expect(Int(standard.width) == 1440 - 48 - 232 - 320 - 56)
        #expect(standard.height > 400 && standard.height < 700)
    }

    @Test func aFailedPreviewRenderOnOpeningStillShowsAPicture() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        model.warmUp = WallpaperWarmUp()
        model.previewRender = { _ in nil }
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .bands, from: .yours(palette)))
        await model.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        let image = try #require(editor.preview)
        let points = try #require(editor.previewPoints)
        #expect(image.width == Int((points.width * KMetrics.Wallpaper.renderScale).rounded()))
    }

    @Test func aSizeChangeKeepsTheOldImageUntilTheExactRenderLands() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await WallpaperTests.editing(env)
        editor.requestPreview(points: CGSize(width: 400, height: 250))
        await editor.previewSettled()
        let old = try #require(editor.preview)
        editor.requestPreview(points: CGSize(width: 600, height: 375))
        #expect(editor.preview === old, "never empty while the exact size renders")
        await editor.previewSettled()
        let new = try #require(editor.preview)
        #expect(new !== old && new.width == Int(600 * KMetrics.Wallpaper.renderScale))
    }

    @Test func rememberedSizesRoundTripThroughDefaultsAfterTheDebounce() async throws {
        let (defaults, name) = Self.defaults()
        defer { UserDefaults().removePersistentDomain(forName: name) }
        let memory = WallpaperLayoutMemory(defaults: defaults)
        memory.delay = .milliseconds(30)
        memory.notePreviewRoom(CGSize(width: 100, height: 100))
        memory.notePreviewRoom(CGSize(width: 812, height: 507))
        memory.noteStrip(CGSize(width: 74, height: 42))
        memory.noteCard(CGSize(width: 251, height: 156))
        // Nothing written while the sizes still change.
        #expect(defaults.array(forKey: WallpaperLayoutMemory.previewKey) == nil)
        await memory.settled()
        let next = WallpaperLayoutMemory(defaults: defaults)
        #expect(next.previewRoom == CGSize(width: 812, height: 507))
        #expect(next.strip == CGSize(width: 74, height: 42))
        #expect(next.card == CGSize(width: 251, height: 156))
        // Thumbnails take the remembered sizes over the first launch's guess.
        let thumbnails = WallpaperThumbnails()
        thumbnails.layout = next
        #expect(thumbnails.stripSize == CGSize(width: 74, height: 42))
        #expect(thumbnails.cardSize == CGSize(width: 251, height: 156))
    }

    // MARK: Measured (run alone, each in a fresh process, for the report)

    @Test func measureFirstOpenAfterTheWarmUp() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        let warm = WallpaperWarmUp()
        model.warmUp = warm
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .mesh, from: .yours(palette)))
        let start = ContinuousClock.now
        warm.start()
        await warm.wait()
        print("WARMUP warm-up took \(ContinuousClock.now - start)")
        await model.show(id, display: WallpaperDisplay.drawn)
        print("WARMUP first open after warm-up \(model.lastOpenCost)")
        let editor = try #require(model.editor)
        #expect(editor.preview != nil)
        // What the opening's preview alone costs, at the same size, re-rendered.
        let points = try #require(editor.previewPoints)
        let previewStart = ContinuousClock.now
        editor.requestPreview(points: CGSize(width: points.width - 1, height: points.height - 1))
        await editor.previewSettled()
        print("WARMUP preview alone \(ContinuousClock.now - previewStart) at \(points)")
        // A second wallpaper, everything warm.
        let other = try #require(await model.create(form: .rings, from: .yours(palette)))
        await model.show(other, display: WallpaperDisplay.drawn)
        print("WARMUP second open \(model.lastOpenCost)")
    }

    @Test func measureFirstOpenRacingTheWarmUp() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        model.thumbnails = WallpaperThumbnails()
        let warm = WallpaperWarmUp()
        model.warmUp = warm
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .mesh, from: .yours(palette)))
        warm.start()
        await model.show(id, display: WallpaperDisplay.drawn)
        print("WARMUP first open racing warm-up \(model.lastOpenCost)")
        #expect(warm.starts == 1 && model.editor?.preview != nil)
    }
}
