import Foundation
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Recently deleted counts wallpapers (doc 10 5.3): the sidebar's count is deleted palettes plus deleted
/// wallpapers, after every way in and out; the page lists and restores wallpapers; the Wallpapers count follows.
/// Stores in a temporary folder; no window opens and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct RecentlyDeletedCountTests {
    /// The test stores over a clock the test moves.
    static func env() async throws -> (WallpaperTests.Env, LibraryClock) {
        let base = try await WallpaperTests.env()
        let clock = LibraryClock(YourLibraryTests.start)
        let env = WallpaperTests.Env(root: base.root, palettes: PaletteStore(root: base.root, clock: clock),
                                     wallpapers: WallpaperStore(root: base.root, clock: clock), catalog: base.catalog,
                                     data: base.data, defaults: base.defaults, suite: base.suite)
        return (env, clock)
    }

    /// The sidebar as the window reloads it: palettes, then wallpapers.
    static func sidebar(_ env: WallpaperTests.Env) async -> SidebarModel {
        let s = SidebarModel()
        await s.reload(from: env.palettes)
        await s.reload(wallpapers: env.wallpapers)
        return s
    }

    static func counts(_ env: WallpaperTests.Env) async -> (deleted: Int?, wallpapers: Int?) {
        let s = await sidebar(env)
        return (s.recentlyDeletedCount, s.wallpapersCount)
    }

    static func page(_ env: WallpaperTests.Env, _ clock: LibraryClock) async -> YourLibraryModel {
        let page = YourLibraryModel(store: env.palettes, now: { clock.now() })
        page.wallpapers = env.wallpapers
        await page.reload()
        return page
    }

    @Test func theCountIsDeletedPalettesPlusDeletedWallpapers() async throws {
        let (env, clock) = try await Self.env()
        defer { env.cleanUp() }
        let model = env.model()
        var heard = 0
        model.onChange = { heard += 1 }
        let p1 = try await WallpaperTests.palette(env, 0), p2 = try await WallpaperTests.palette(env, 1)
        let w1 = try #require(await model.create(form: .mesh, from: .yours(p1)))
        clock.advance(seconds: 60)
        let w2 = try #require(await model.create(form: .aurora, from: .yours(p1)))
        clock.advance(seconds: 60)
        var c = await Self.counts(env)
        #expect(c.deleted == 0 && c.wallpapers == 2)

        // A wallpaper (⌘⌫ in the editor, the … menu and a home card all end in this delete): counted at once,
        // and Wallpapers hears of it, so every window's sidebar reloads.
        await model.delete(w1)
        clock.advance(seconds: 60)
        c = await Self.counts(env)
        #expect(c.deleted == 1 && c.wallpapers == 1)
        #expect(heard >= 1)
        // ⌘Z right after.
        await model.undoDelete()
        c = await Self.counts(env)
        #expect(c.deleted == 0 && c.wallpapers == 2)
        // A palette, then a wallpaper: both counted.
        try await env.palettes.delete(p2)
        clock.advance(seconds: 60)
        c = await Self.counts(env)
        #expect(c.deleted == 1)
        await model.delete(w1)
        clock.advance(seconds: 60)
        c = await Self.counts(env)
        #expect(c.deleted == 2 && c.wallpapers == 1)

        // The page: the wallpaper with its thumbnail, name, days left and the "Wallpaper" mark, newest first.
        let page = await Self.page(env, clock)
        var wallpaperHeard = 0
        page.onWallpapersChange = { wallpaperHeard += 1 }
        #expect(page.trash.map(\.id).first == w1, "deleted last, listed first")
        let card = try #require(page.trash.first { $0.id == w1 })
        let name = try #require(page.wallpaperTrash.first { $0.entry.id == w1 }).entry.document.recipe.name
        #expect(card.wallpaper != nil && card.subline == "30 days left" && card.name == name && !name.isEmpty)
        #expect(page.trashCount == "1 palette, 1 wallpaper")
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains("badge: t.wallpaper == nil ? nil : \"Wallpaper\""))

        // Restore from the page.
        await page.restore(w1)
        c = await Self.counts(env)
        #expect(c.deleted == 1 && c.wallpapers == 2 && wallpaperHeard == 1)
        // Delete permanently from the page.
        await model.delete(w1)
        c = await Self.counts(env)
        #expect(c.deleted == 2)
        await page.reload()
        page.askDeleteNow(w1)
        await page.confirmTrashDelete()
        c = await Self.counts(env)
        #expect(c.deleted == 1 && c.wallpapers == 1 && wallpaperHeard == 2)
        // Empty: palettes and wallpapers both go.
        await model.delete(w2)
        await page.reload()
        #expect(page.trash.count == 2)
        page.askEmptyTrash()
        await page.confirmTrashDelete()
        c = await Self.counts(env)
        #expect(c.deleted == 0 && c.wallpapers == 0 && wallpaperHeard == 3)
        await page.reload()
        #expect(page.trash.isEmpty)
        // The header's Empty without its alert, too.
        let w3 = try #require(await model.create(form: .mesh, from: .yours(p1)))
        await model.delete(w3)
        await page.reload()
        await page.emptyTrash()
        c = await Self.counts(env)
        #expect(c.deleted == 0 && wallpaperHeard == 4)
    }

    @Test func thePurgeTakesBothAfterThirtyDays() async throws {
        let (env, clock) = try await Self.env()
        defer { env.cleanUp() }
        let model = env.model()
        let p1 = try await WallpaperTests.palette(env, 0), p2 = try await WallpaperTests.palette(env, 1)
        let w = try #require(await model.create(form: .mesh, from: .yours(p1)))
        await model.delete(w)
        try await env.palettes.delete(p2)
        #expect(await Self.counts(env).deleted == 2)
        clock.advance(days: 29)
        _ = try await env.palettes.purgeExpired()
        _ = try await env.wallpapers.purgeExpired(desktopInUse: [])
        #expect(await Self.counts(env).deleted == 2, "29 days: both wait")
        clock.advance(days: 1)
        _ = try await env.palettes.purgeExpired()
        _ = try await env.wallpapers.purgeExpired(desktopInUse: [])
        #expect(await Self.counts(env).deleted == 0)
    }

    @Test func aWallpaperWhosePaletteWentComesBackFrozenWithTheNote() async throws {
        let (env, clock) = try await Self.env()
        defer { env.cleanUp() }
        let model = env.model()
        let p = try await WallpaperTests.palette(env, 0)
        let a = try #require(await model.create(form: .mesh, from: .yours(p)))
        let b = try #require(await model.create(form: .aurora, from: .yours(p)))
        // Both deleted first, then their palette: the palette's freeze only reaches saved wallpapers.
        await model.delete(a)
        await model.delete(b)
        let palette = try? await env.palettes.load(p).palette
        try await env.palettes.delete(p)
        await WallpaperPaletteEvents.paletteDeleted(p, palette: palette, store: env.wallpapers)
        clock.advance(seconds: 60)
        // From the Recently deleted page.
        let page = await Self.page(env, clock)
        await page.restore(a)
        let restored = try await env.wallpapers.load(a)
        #expect(restored.recipe.frozen?.isEmpty == false && restored.document.paletteNote == .deleted)
        // From Wallpapers' ⌘Z path.
        await model.restore(b)
        let back = try await env.wallpapers.load(b)
        #expect(back.recipe.frozen?.isEmpty == false && back.document.paletteNote == .deleted)
        #expect(await Self.counts(env).deleted == 1, "the palette waits")
        // A wallpaper whose palette is still there comes back following it, unchanged.
        let q = try await WallpaperTests.palette(env, 1)
        let c = try #require(await model.create(form: .mesh, from: .yours(q)))
        await model.delete(c)
        await model.undoDelete()
        let following = try await env.wallpapers.load(c)
        #expect(following.recipe.frozen == nil && following.document.paletteNote == nil)
    }

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }
}
