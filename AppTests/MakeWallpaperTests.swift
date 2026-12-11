import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// "Make a wallpaper" wherever a palette opens (doc 10 2): every entry point calls the window's one shared action;
/// unsaved palettes are saved first, once per proposal, as Open in Iterate saves them. Model and source tests only:
/// no window opens, nothing is drawn, and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct MakeWallpaperTests {
    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// A window wired to the test stores, showing `destination`.
    static func window(_ env: WallpaperTests.Env, _ destination: Destination) -> (PaletteSession, WallpapersModel) {
        let model = env.model()
        let session = PaletteSession(destination: destination)
        session.wallpapersModel = model
        session.attach(.live(store: env.palettes, naming: env.data.naming))
        return (session, model)
    }

    static func palettes(_ env: WallpaperTests.Env) async -> [PaletteSummary] { await env.palettes.list().summaries }

    /// The saved wallpapers on palette `id`.
    static func wallpapers(on id: UUID, _ env: WallpaperTests.Env) async -> Int {
        await env.wallpapers.list().entries.filter { $0.recipe.paletteID == id }.count
    }

    static func palette(of wallpaper: UUID, _ env: WallpaperTests.Env) async -> UUID? {
        await env.wallpapers.list().entries.first { $0.id == wallpaper }?.recipe.paletteID
    }

    // MARK: Unsaved palettes

    @Test func seedProposalsAreSavedOnceThenEachPressMakesAWallpaper() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model) = Self.window(env, .seed)
        defer { withExtendedLifetime(model) {} }
        let door = SeedDoorModel()
        let before = door.proposals
        let seed = door.seed
        let id = try await door.makeWallpaper(.mutedCompanion, factory: env.factory, session: session)
        let again = try await door.makeWallpaper(.mutedCompanion, factory: env.factory, session: session)
        #expect(id == again, "one palette for the same proposal")
        let saved = await Self.palettes(env)
        #expect(saved.map(\.id) == [id])
        #expect(await Self.wallpapers(on: id, env) == 2)
        // In Wallpapers, not Iterate; on the new wallpaper, linked by id.
        guard case .wallpaper(let w) = session.destination else { Issue.record("not in Wallpapers"); return }
        #expect(await Self.palette(of: w, env) == id)
        // Saved as Open in Iterate saves it: the card's name, the proposal's tones with the locked seed.
        let doc = try await env.palettes.load(id)
        let proposal = try #require(before.first { $0.kind == .mutedCompanion })
        #expect(doc.name == "Muted companion")
        #expect(doc.palette.tones == proposal.palette.tones)
        #expect(doc.palette.tones.contains { $0.locked })
        // In Recent (the newest palettes).
        #expect(await RecentPalette.newest(in: env.palettes, count: 5).map(\.id).contains(id))
        // The door keeps its state.
        #expect(door.proposals == before && door.seed == seed)
        // Another proposal, or a new seed, saves a new palette.
        let other = try await door.makeWallpaper(.analogous, factory: env.factory, session: session)
        door.setSeed(OKLCH(L: 0.6, C: 0.12, h: 30))
        let reseeded = try await door.makeWallpaper(.mutedCompanion, factory: env.factory, session: session)
        #expect(Set([id, other, reseeded]).count == 3)
        #expect(await Self.palettes(env).count == 3)
        // Open in Iterate saves the same way.
        let opened = try await door.open(.mutedCompanion, factory: env.factory, session: session)
        let openedDoc = try await env.palettes.load(opened)
        let made = try await env.palettes.load(reseeded)
        #expect(openedDoc.name == made.name && openedDoc.palette.tones == made.palette.tones)
    }

    @Test func harmonyIsSavedOncePerSettingsAndADeletedPaletteIsSavedAgain() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model) = Self.window(env, .harmony)
        defer { withExtendedLifetime(model) {} }
        let door = HarmonyDoorModel(moods: [])
        let settings = door.settings
        let id = try await door.makeWallpaper(factory: env.factory, session: session)
        let again = try await door.makeWallpaper(factory: env.factory, session: session)
        #expect(again == id)
        #expect(await Self.palettes(env).count == 1)
        #expect(await Self.wallpapers(on: id, env) == 2)
        let named = try await env.palettes.load(id).name
        #expect(named == door.paletteName)
        #expect(door.settings == settings, "the door keeps its wheel")
        // Deleted later: the wallpapers keep their colours (doc 10 5.3), and the next press saves it again.
        try await env.palettes.delete(id)
        let next = try await door.makeWallpaper(factory: env.factory, session: session)
        #expect(next != id)
        #expect(await Self.wallpapers(on: next, env) == 1)
        // Changed settings: a new palette.
        door.setStructure(door.settings.structure == .triad ? .square : .triad)
        let changed = try await door.makeWallpaper(factory: env.factory, session: session)
        #expect(changed != next)
    }

    @Test func imageResultsAreSavedWithTheirImageOnce() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model) = Self.window(env, .image)
        defer { withExtendedLifetime(model) {} }
        let door = try ImageDoorTests.model()
        await door.open(try ImageDoorTests.fuji)
        let tones = door.tones
        let id = try await door.makeWallpaper(factory: env.factory, session: session)
        let again = try await door.makeWallpaper(factory: env.factory, session: session)
        #expect(again == id)
        #expect(await Self.palettes(env).count == 1)
        #expect(await Self.wallpapers(on: id, env) == 2)
        let doc = try await env.palettes.load(id)
        let imageID = try #require(door.result).imageID
        #expect(doc.name == "fuji" && doc.name == door.paletteName)
        #expect(doc.palette.source == .image(imageID: imageID, fileName: "fuji.jpg"))
        #expect(await env.palettes.originURL(for: id) != nil, "the image link and origin, as Open in Iterate")
        #expect(door.tones == tones && door.result != nil, "the door keeps its result")
    }

    @Test func topicResultsAreSavedWithTheirTopicOnce() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let (session, model) = Self.window(env, .topic)
        defer { withExtendedLifetime(model) {} }
        let door = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        await door.run("calm mount fuji at dawn")
        let proposal = try #require(door.selectedProposal)
        let id = try await door.makeWallpaper(factory: env.factory, session: session)
        let again = try await door.makeWallpaper(factory: env.factory, session: session)
        #expect(again == id)
        #expect(await Self.palettes(env).count == 1)
        #expect(await Self.wallpapers(on: id, env) == 2)
        let doc = try await env.palettes.load(id)
        #expect(doc.name == proposal.label && doc.topic?.text == "calm mount fuji at dawn")
        #expect(door.selectedProposal == proposal && door.state == .results, "the results stay")
        // Another proposal: another palette.
        door.select(number: door.selected == 0 ? 2 : 1)
        let another = try await door.makeWallpaper(factory: env.factory, session: session)
        #expect(another != id)
    }

    // MARK: Saved palettes

    @Test func libraryAndYourLibraryPalettesUseTheSharedAction() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model) = Self.window(env, .library)
        defer { withExtendedLifetime(model) {} }
        let libraryID = try #require(env.catalog.ids(in: .all).first)
        let original = env.catalog.palette(id: libraryID)
        let w = try #require(await session.makeWallpaperNow(from: .library(libraryID)))
        #expect(env.catalog.palette(id: libraryID) == original, "the library original never changes")
        let copy = try #require(await Self.palette(of: w, env))
        let origin = try await env.palettes.load(copy).libraryOrigin
        #expect(origin == libraryID)
        // Your library: a wallpaper on that palette, no new palette.
        let count = await Self.palettes(env).count
        let again = try #require(await session.makeWallpaperNow(from: .yours(copy)))
        #expect(again != w)
        #expect(await Self.palette(of: again, env) == copy)
        #expect(await Self.palettes(env).count == count)
        #expect(session.destination == .wallpaper(again))
    }

    // MARK: Your library's inspector

    @Test func yourLibraryInspectorOpensAndMakesAWallpaperFromTheSelectedPalette() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model) = Self.window(env, .yourLibrary)
        defer { withExtendedLifetime(model) {} }
        let a = try await WallpaperTests.palette(env, 0), b = try await WallpaperTests.palette(env, 1)
        let mine = YourLibraryModel(store: env.palettes, now: Date.init)
        await mine.reload()
        // No selection: no palette, no row.
        #expect(YourLibraryInspector.inspected(mine) == nil)
        mine.selection = b
        let shown = try #require(YourLibraryInspector.inspected(mine))
        #expect(shown.id == b)
        // The row is for one palette only: hidden for none and for several.
        #expect(YourLibraryInspector.showsActions(selected: [b]))
        #expect(!YourLibraryInspector.showsActions(selected: []) && !YourLibraryInspector.showsActions(selected: [a, b]))
        // Make a wallpaper: the shared action on the selected palette, no new palette.
        let before = await Self.palettes(env).count
        YourLibraryInspector.makeWallpaper(b, session: session)
        #expect(await OpenPaletteTests.eventually { session.destination.wallpaperID != nil })
        let w = try #require(session.destination.wallpaperID)
        #expect(await Self.palette(of: w, env) == b)
        #expect(await Self.palettes(env).count == before)
        // Open in Iterate: the double-click path.
        YourLibraryInspector.open(b, model: mine, session: session)
        #expect(session.destination == .palette(b))
        // Wired into the window's inspector on Your library; the buttons call those two paths.
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("case .yourLibrary: return Self.yourLibraryShowsInspector(yourLibrary)")
                && shell.contains("YourLibraryInspector(session: session, model: yourLibrary)"))
        let view = try Self.source("App/YourLibrary/YourLibraryInspector.swift")
        #expect(view.contains("{ model.open(id, in: session) }") && view.contains("session.makeWallpaper(from: .yours(id))"))
        #expect(view.contains("Button { Self.open(id, model: model, session: session) }")
                && view.contains("MakeWallpaperButton(paletteName: name) { Self.makeWallpaper(id, session: session) }"))
        #expect(view.contains("ViewThatFits(in: .horizontal)") && view.contains("spacing: L.actionsGap"))
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains("model.open(c.id, in: session)"))
    }

    // MARK: Every entry point

    @Test func everyEntryPointCallsTheSharedAction() throws {
        // The doors and the Library inspector: the button right after Open in Iterate.
        for (path, call) in [
            ("App/Harmony/HarmonyDoorView.swift", "model.makeWallpaper(factory: factory, session: session)"),
            ("App/Image/ImageDoorView.swift", "model.makeWallpaper(factory: factory, session: session)"),
            ("App/Topic/TopicView.swift", "model.makeWallpaper(factory: factory, session: session)"),
            ("App/Seed/SeedDoorView.swift", "model.makeWallpaper(kind, factory: factory, session: session)"),
            ("App/Library/LibraryInspector.swift", "session.makeWallpaper(from: .library(id))"),
        ] {
            let view = try Self.source(path)
            #expect(view.contains("MakeWallpaperButton(paletteName:"), "\(path)")
            #expect(view.contains(call), "\(path)")
            #expect(view.contains("ViewThatFits(in: .horizontal)"), "\(path): the row wraps, nothing clips")
        }
        // Each door model goes through the session's one action.
        for path in ["App/Seed/SeedDoorModel.swift", "App/Harmony/HarmonyDoorModel.swift",
                     "App/Image/ImageDoorModel.swift", "App/Topic/TopicModel.swift"] {
            let model = try Self.source(path)
            #expect(model.contains("session.makeWallpaper(proposal:"), "\(path)")
            #expect(model.contains("try await createPalette(factory: factory)") || model.contains("try await createPalette(kind, factory: factory)"))
        }
        let shared = try Self.source("App/Session/PaletteSession+Wallpapers.swift")
        #expect(shared.contains("await makeWallpaperNow(from: .yours(id))"))
        #expect(shared.contains("makeWallpaper(from: .yours(id))"), "File and Palette menus, the command palette")
        // Iterate: the palette inspector's header and the menu bar's Palette menu, no shortcut.
        let iterate = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(iterate.contains("session.newWallpaperFromThisPalette()")
                && iterate.contains("MakeWallpaperButton.label(model.name)"))
        let item = try #require(KoppsaMenus.palette.items.first { $0.title == "Make a wallpaper" })
        #expect(item.command == .makeWallpaper)
        #expect(Shortcuts.entry(.makeWallpaper) == nil)
        #expect(try Self.source("App/Commands/KoppsaMenus.swift").contains("case .makeWallpaper: session.newWallpaperFromThisPalette()"))
        #expect(!CommandPaletteModel.actionOrder.contains(.makeWallpaper), "one command palette row, File’s")
        // The ways that were there keep calling it.
        #expect(try Self.source("App/YourLibrary/YourLibraryView.swift").contains("session.makeWallpaper(from: .yours(c.id))"))
        #expect(try Self.source("App/Library/LibraryView.swift").contains("session.makeWallpaper(from: .library(item.id))"))
        #expect(try Self.source("App/Export/ExportDialogs.swift").contains("session.makeWallpaper(from: .yours(id))"))
        #expect(try Self.source("App/Commands/KoppsaMenus.swift").contains("session.newWallpaperFromThisPalette()"))
        #expect(try Self.source("App/Commands/CommandPalette.swift").contains(".newWallpaperFromPalette, .newWallpaper: .wallpaper"))
        // VoiceOver.
        #expect(MakeWallpaperButton.label("Fuji dawn") == "Make a wallpaper from Fuji dawn")
        #expect(MakeWallpaperButton.title == "Make a wallpaper")
    }
}
