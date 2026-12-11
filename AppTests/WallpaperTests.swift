import AppKit
import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// K3: Wallpapers home (85), the empty state (89), the editor shell (73, 87), saving and the editor's history. Views
/// are measured offscreen with NSHostingView; nothing is put on screen.
@MainActor @Suite(.serialized) struct WallpaperTests {
    typealias M = KMetrics.Wallpaper
    static let windows = [CGSize(width: 1440, height: 900), CGSize(width: 1200, height: 760),
                          CGSize(width: 1320, height: 760)]

    struct Env {
        let root: URL
        let palettes: PaletteStore
        let wallpapers: WallpaperStore
        let catalog: LibraryCatalog
        let data: TopicData
        let defaults: UserDefaults
        let suite: String

        var factory: PaletteFactory { PaletteFactory(store: palettes, catalog: catalog, naming: data.naming, defaults: defaults) }

        @MainActor func model() -> WallpapersModel {
            let m = WallpapersModel(store: wallpapers, palettes: palettes, catalog: catalog)
            let factory = factory
            m.fromLibrary = { try await factory.fromLibrary(id: $0) }
            var seeds: [UInt64] = Array(500...560)
            m.seedSource = { seeds.isEmpty ? 999 : seeds.removeFirst() }
            // A fixed main display (screen 73's), so a new Mesh's frame does not depend on the test host.
            m.displaySize = { WallpaperDisplay.drawn }
            // K6: no on-device model names wallpapers in tests (its own tests use a fake).
            m.namer = nil
            return m
        }

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
    }

    static func env() async throws -> Env {
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-k3-\(UUID().uuidString)")
        let suite = "koppsa-k3-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        return Env(root: root, palettes: PaletteStore(root: root), wallpapers: WallpaperStore(root: root),
                   catalog: catalog, data: data, defaults: defaults, suite: suite)
    }

    /// A Your library palette from the library's n-th Starting point.
    static func palette(_ env: Env, _ n: Int = 0) async throws -> UUID {
        let ids = StartModel.startingPoints(in: env.catalog, count: Int.max).map(\.libraryID)
        return try await env.factory.fromLibrary(id: ids[n])
    }

    /// A window on Wallpapers with an editor open on a new Mesh.
    static func editing(_ env: Env) async throws -> (PaletteSession, WallpapersModel, WallpaperEditorModel) {
        let id = try await palette(env)
        let model = env.model()
        let wallpaper = try #require(await model.create(form: .mesh, from: .yours(id)))
        let session = PaletteSession()
        session.wallpapersModel = model
        session.destination = .wallpaper(wallpaper)
        await model.show(wallpaper, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        editor.seedSource = { 4242 }
        return (session, model, editor)
    }

    static func services() throws -> AppServices { try PanelFitTests.services() }

    static func fitting<V: View>(_ view: V, width: CGFloat, _ services: AppServices) -> CGSize {
        NSHostingView(rootView: view.environment(services).frame(width: width).fixedSize(horizontal: false, vertical: true))
            .fittingSize
    }

    static func ideal<V: View>(_ view: V, _ services: AppServices) -> CGSize {
        NSHostingView(rootView: view.environment(services).fixedSize()).fittingSize
    }

    // MARK: Home (85) and the empty state (89)

    @Test func homeAndEmptyStateFitWithoutClipping() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        let services = try Self.services()
        let session = PaletteSession()
        let model = env.model()
        await model.reload(session: session)
        #expect(model.isEmpty)
        // The empty state: three cards; Aurora is Alpine dawn (kp-0117).
        #expect(model.startCards.map(\.kind) == [.mesh, .aurora, .pick])
        // Alpine dawn (kp-0117) when the library has it, else the second Starting point.
        let auroraID = env.catalog.entry(id: WallpapersModel.auroraLibraryID) != nil
            ? WallpapersModel.auroraLibraryID : StartModel.startingPoints(in: env.catalog, count: 2)[1].libraryID
        let auroraName = try #require(env.catalog.entry(id: auroraID)).file.name
        #expect(model.startCards[1].title == "Aurora from \(auroraName)")
        #expect(model.startCards[1].meta == "\(auroraName) · Library, \(auroraID)")
        #expect(model.pickStrips.count == 3)

        for window in Self.windows {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            let empty = Self.fitting(WallpapersHomeView(session: session, model: model), width: box.width, services)
            #expect(empty.width <= box.width + 0.5 && empty.height <= box.height, "empty at \(window): \(empty) in \(box)")
            let inspector = PanelFitTests.inspectorContent(window)
            let side = Self.fitting(WallpaperEmptyInspector(), width: inspector.width, services)
            #expect(side.height <= inspector.height, "empty inspector at \(window): \(side.height)")
        }

        // Home with wallpapers: three columns, New wallpaper first; the page scrolls as one, never in a box.
        let id = try await Self.palette(env)
        for form in [WallpaperForm.mesh, .aurora, .linear, .flow] { _ = await model.create(form: form, from: .yours(id)) }
        await model.reload(session: session)
        #expect(model.entries.count == 4)
        #expect(model.subtitle == "4 wallpapers, each made only from its palette’s tones.")
        let entry = try #require(model.selected)
        for window in Self.windows {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            let home = Self.fitting(WallpapersHomeView(session: session, model: model), width: box.width, services)
            #expect(home.width <= box.width + 0.5, "home at \(window): \(home.width) in \(box.width)")
            let inspector = PanelFitTests.inspectorContent(window)
            let side = Self.fitting(WallpaperHomeInspector(session: session, model: model, entry: entry),
                                    width: inspector.width, services)
            #expect(side.height <= inspector.height, "home inspector at \(window): \(side.height) in \(inspector.height)")
        }
        session.destination = .wallpapers
        #expect(MainArea.pageScroll(session) == .scroll)
        session.destination = .wallpaper(entry.id)
        #expect(MainArea.pageScroll(session) == .none)
    }

    @Test func cardTextAndAges() {
        let now = Date(timeIntervalSince1970: 1_765_000_000)
        #expect(WallpaperAge.card(now.addingTimeInterval(-120), now: now) == "2 min")
        #expect(WallpaperAge.card(now.addingTimeInterval(-3600), now: now) == "1 h")
        #expect(WallpaperAge.inspector(now.addingTimeInterval(-120), now: now) == "2 min ago")
        #expect(WallpaperNames.rule(palette: "Fuji dawn", form: .mesh) == "Dawn fabric")
        #expect(WallpaperComposition.directionText(0) == "bottom to top")
        #expect(WallpaperComposition.directionText(90) == "left to right")
    }

    // MARK: The editor (73, 87)

    @Test func editorPreviewIsFullyVisibleWithoutAScroll() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        let services = try Self.services()
        let (session, model, editor) = try await Self.editing(env)
        let view = WallpaperEditorView(session: session, model: model, editor: editor)
        for window in Self.windows {
            for sidebar in [true, false] {
                let box = ShellLayout.mainContentSize(window: window, sidebarVisible: sidebar, inspector: true)
                let header = Self.fitting(view.header, width: box.width, services).height
                let strip = Self.fitting(view.formStrip, width: box.width, services).height
                let row = Self.fitting(view.actionRow, width: box.width, services)
                // The strip and the action row stay whole: the row's labels shorten before anything clips (87).
                #expect(row.width <= box.width + 0.5, "action row at \(window): \(row.width) in \(box.width)")
                let left = box.height - header - strip - row.height - 3 * M.editorGap
                let preview = WallpaperDisplay.fit(aspect: editor.display, in: CGSize(width: box.width, height: left))
                #expect(preview.width <= box.width && preview.height <= left, "preview at \(window)")
                #expect(preview.height >= 200, "preview too small at \(window): \(preview)")
                // The aspect is the display's.
                let aspect = Double(editor.display.width) / Double(editor.display.height)
                #expect(abs(preview.width / preview.height - aspect) < 0.01)
            }
        }
        #expect(MainArea.pageScroll(session) == .none)
        #expect(!MainArea.scrollsAsOne(session))
    }

    @Test func thePreviewRendersAndKeepsTheLatestRequest() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await Self.editing(env)
        editor.requestPreview(points: CGSize(width: 320, height: 207))
        editor.requestPreview(points: CGSize(width: 400, height: 259))
        await editor.previewSettled()
        let image = try #require(editor.preview)
        #expect(image.width == 800 && image.height == 518)
        // A change keeps the old image until the new one is there, then shows the new one.
        editor.shuffle()
        #expect(editor.preview != nil)
        await editor.previewSettled()
        #expect(editor.previewKey?.recipe == editor.recipe)
    }

    // MARK: History: one step per finished gesture

    @Test func formShuffleAndPaletteAreOneUndoStepEach() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await Self.editing(env)
        let start = editor.recipe

        editor.switchForm(.aurora)
        #expect(editor.recipe.form == .aurora && editor.undoStack.count == 1)
        #expect(editor.recipe.id == start.id && editor.recipe.name == start.name && editor.recipe.seed == start.seed)
        editor.undo()
        #expect(editor.recipe == start && editor.canRedo)
        editor.redo()
        #expect(editor.recipe.form == .aurora)
        editor.undo()

        editor.shuffle()
        #expect(editor.recipe.seed == 4242 && editor.undoStack.count == 1)
        editor.undo()
        #expect(editor.recipe == start)

        editor.shuffleTones()
        #expect(editor.undoStack.count == 1 && editor.recipe != start)
        editor.undo()
        #expect(editor.recipe == start)

        // Another palette: form and composition kept, one step.
        let other = try await Self.palette(env, 1)
        await model.choosePalette(.yours(other))
        #expect(editor.recipe.paletteID == other && editor.recipe.form == .mesh && editor.undoStack.count == 1)
        if case .mesh(let a) = start.formParams, case .mesh(let b) = editor.recipe.formParams {
            #expect(a.columns == b.columns && a.rows == b.rows && a.warp == b.warp)
            #expect(a.points.map(\.position) == b.points.map(\.position))
        } else {
            Issue.record("not a mesh")
        }
        editor.undo()
        #expect(editor.recipe == start && editor.document?.id == start.paletteID)

        // A slider drag is one step however many values it passes.
        for v in stride(from: 0.1, through: 0.9, by: 0.1) {
            editor.live { r in if case .mesh(var p) = r.formParams { p.warp = v; r.formParams = .mesh(p) } }
        }
        editor.commit()
        #expect(editor.undoStack.count == 1)
        editor.undo()
        #expect(editor.recipe == start)
    }

    @Test func liveChangesLandWithinAFrame() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await Self.editing(env)
        var times: [Double] = []
        for i in 0..<60 {
            let t = ContinuousClock.now
            editor.live { r in r.finish.grainAmount = Double(i) / 60 }
            times.append(Double((ContinuousClock.now - t).components.attoseconds) / 1e15)
        }
        editor.commit()
        let median = times.sorted()[times.count / 2]
        #expect(median < 16, "median \(median) ms")
    }

    @Test func changesAreSavedAndTheSidebarCounts() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await Self.editing(env)
        editor.switchForm(.rings)
        #expect(!editor.saved)
        #expect(await editor.flush() == nil)
        #expect(editor.saved)
        let saved = try await env.wallpapers.load(editor.recipe.id)
        #expect(saved.recipe.form == .rings)
        let sidebar = SidebarModel()
        await sidebar.reload(wallpapers: env.wallpapers)
        #expect(sidebar.wallpapersCount == 1)
        editor.close()
    }

    // MARK: Keys (doc 10 10)

    @Test func theWallpaperKeysDoWhatDocTenSays() async throws {
        let env = try await Self.env()
        defer { env.cleanUp() }
        #expect(Shortcuts.keys(.wallpapers) == KeyCombo("w", [.option, .command]))
        #expect(Shortcuts.keys(.nextForm) == KeyCombo("]", .command))
        #expect(Shortcuts.keys(.previousForm) == KeyCombo("[", .command))

        // ⌥⌘W opens Wallpapers home.
        let (session, model, editor) = try await Self.editing(env)
        let env2 = CommandEnvironment(newWindow: { _ in Issue.record("⌘N opened a window on Wallpapers home") })
        CommandRouter.perform(.wallpapers, session: PaletteSession(), env: env2)
        let fresh = PaletteSession()
        CommandRouter.perform(.wallpapers, session: fresh, env: env2)
        #expect(fresh.destination == .wallpapers)

        // Space shuffles, ⇧Space shuffles the tones, each one step (K5a: the editor's own keys; the Palette menu's
        // shuffles are off while a wallpaper is open).
        #expect(!CommandState(session: session).isEnabled(.shuffleUnlocked))
        #expect(CommandState(session: session).reason(.shuffleUnlocked) == "Works on palettes, not wallpapers")
        let start = editor.recipe
        CommandRouter.perform(.shuffleWallpaper, session: session, env: env2)
        #expect(editor.recipe.seed == 4242 && editor.undoStack.count == 1)
        CommandRouter.perform(.undo, session: session, env: env2)
        #expect(editor.recipe == start)
        CommandRouter.perform(.shuffleWallpaperTones, session: session, env: env2)
        #expect(editor.undoStack.count == 1 && editor.recipe.form == .mesh)
        CommandRouter.perform(.undo, session: session, env: env2)

        // ⌘] and ⌘[: the next and previous form in the strip, round the ends.
        CommandRouter.perform(.nextForm, session: session, env: env2)
        #expect(editor.recipe.form == .aurora)
        CommandRouter.perform(.previousForm, session: session, env: env2)
        CommandRouter.perform(.previousForm, session: session, env: env2)
        #expect(editor.recipe.form == .conic)
        editor.switchForm(.linear)
        CommandRouter.perform(.previousForm, session: session, env: env2)
        #expect(editor.recipe.form == .flow)

        // ⌘N on Wallpapers home: a Mesh from the open palette, named after it, opened in the editor.
        await editor.flush()
        session.destination = .wallpapers
        await model.show(nil, display: WallpaperDisplay.drawn)
        let before = await env.wallpapers.count()
        CommandRouter.perform(.newWindow, session: session, env: env2)
        for _ in 0..<200 where session.destination == .wallpapers { await Task.yield() }
        try await Task.sleep(for: .milliseconds(50))
        #expect(await env.wallpapers.count() == before + 1)
        let id = try #require(session.destination.wallpaperID)
        let made = try await env.wallpapers.load(id)
        #expect(made.recipe.form == .mesh)
        let paletteName = try await env.palettes.load(made.recipe.paletteID).name
        // K6: "<palette's last word> fabric" (doc 10 5.6), " 2" as the first Mesh from this palette has the name.
        #expect(made.recipe.name == WallpaperNames.rule(palette: paletteName, form: .mesh) + " 2")
    }
}
