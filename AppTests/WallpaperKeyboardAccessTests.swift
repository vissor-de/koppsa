import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// K5a: the ways into Wallpapers from elsewhere, the menu bar, the shortcuts sheet, the keyboard, VoiceOver, reduce
/// motion and light mode (doc 10 2 and 5.5, doc 06 6.7 and 8, doc 07 2.1). Logic and source tests only: nothing is
/// put on screen, and the desktop picture is a fake.
@MainActor @Suite(.serialized) struct WallpaperKeyboardAccessTests {
    typealias W = WallpaperTests
    typealias AX = WallpaperAccessibility

    static func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
        await OpenPaletteTests.eventually(condition)
    }

    /// Waits for the window to go to a wallpaper other than `other`, then opens it as the editor view would.
    static func opened(_ session: PaletteSession, _ model: WallpapersModel, other: UUID? = nil) async -> WallpaperEditorModel? {
        guard await eventually({ session.destination.wallpaperID != nil && session.destination.wallpaperID != other }),
              let id = session.destination.wallpaperID else { return nil }
        await model.show(id, display: WallpaperDisplay.drawn)
        return session.wallpaperEditor
    }

    // MARK: Command palette

    @Test func theCommandPaletteOffersWallpaperRowsOnlyWhereTheyWork() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        var sources = CommandPaletteSources(session: session)
        sources.wallpapers = [.init(id: editor.recipe.id, name: "Dawn fabric", detail: "Mesh wallpaper")]
        let commands = Set(sources.actions.map(\.command))
        for id: CommandID in [.shuffleWallpaper, .shuffleWallpaperTones, .exportWallpaper, .setAsDesktop, .freezeColours,
                              .changePalette, .duplicateWallpaper, .renameWallpaper, .toggleHandles, .wallpapers] {
            #expect(commands.contains(id), "\(id) while a wallpaper is open")
        }
        #expect(!commands.contains(.followPalette), "Follow palette only when frozen")
        #expect(commands.contains(.newWallpaperFromPalette) && !commands.contains(.shuffleUnlocked))
        #expect(CommandPaletteModel.title(of: .wallpapers) == "Open Wallpapers")
        #expect(CommandPaletteModel.title(of: .newWallpaperFromPalette) == "New wallpaper from this palette")

        // Switch to <form> for all 11 forms, the current one marked; Open <name> for each saved wallpaper.
        let switches = CommandPaletteModel.items(for: "switch to", sources: sources).filter { $0.id.hasPrefix("form:") }
        #expect(switches.count == WallpaperForm.allCases.count)
        #expect(switches.first { $0.title == "Switch to Mesh" }?.detail == "current")
        #expect(CommandPaletteModel.items(for: "", sources: sources).allSatisfy { !$0.id.hasPrefix("form:") })
        let open = CommandPaletteModel.items(for: "dawn fab", sources: sources)
        #expect(open.contains { $0.title == "Open Dawn fabric" && $0.action == .openWallpaper(editor.recipe.id) })

        // They do what they say.
        let palette = CommandPaletteModel(sources: sources)
        palette.perform = { CommandRouter.perform($0, session: session) }
        palette.query = "switch to aurora"
        let row = try #require(palette.items.firstIndex { $0.action == .switchForm(.aurora) })
        palette.select(row)
        palette.run()
        #expect(editor.recipe.form == .aurora && editor.undoStack.count == 1)
        session.destination = .wallpapers
        CommandRouter.perform(.openWallpaper(editor.recipe.id), session: session)
        #expect(session.destination == .wallpaper(editor.recipe.id))

        // With no wallpaper open: no forms, none of the editor's actions.
        let home = PaletteSession()
        home.wallpapersModel = model
        home.destination = .wallpapers
        let homeSources = CommandPaletteSources(session: home)
        #expect(homeSources.forms.isEmpty)
        #expect(!homeSources.actions.contains { [.shuffleWallpaper, .exportWallpaper, .setAsDesktop].contains($0.command) })
        withExtendedLifetime(model) {}
    }

    @Test func newWallpaperFromThisPaletteMakesAMeshFromTheOpenPalette() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let f = try await OpenPaletteTests.fixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let session = await OpenPaletteTests.open(f)
        let store = WallpaperStore(root: f.root)
        let model = WallpapersModel(store: store, palettes: f.store, catalog: env.catalog)
        model.namer = nil
        model.seedSource = { 7 }
        model.displaySize = { WallpaperDisplay.drawn }
        session.wallpapersModel = model

        let state = CommandState(session: session)
        #expect(state.isEnabled(.newWallpaperFromPalette))
        #expect(KoppsaMenus.file.items.contains { $0.command == .newWallpaperFromPalette })
        #expect(CommandPaletteSources(session: session).actions.contains { $0.command == .newWallpaperFromPalette })
        CommandRouter.perform(.newWallpaperFromPalette, session: session)
        let editor = try #require(await Self.opened(session, model))
        #expect(editor.recipe.form == .mesh && editor.recipe.paletteID == f.id)
        #expect(session.destination == .wallpaper(editor.recipe.id))

        // Screen 71b: while a wallpaper is open the item stays on (a new one from the wallpaper's palette); the Palette
        // menu's items are off with the note, and File's Export… and Palette's New token… are not shown.
        let open = CommandState(session: session)
        #expect(open.isEnabled(.newWallpaperFromPalette))
        let before = await store.count()
        CommandRouter.perform(.newWallpaperFromPalette, session: session)
        #expect(await Self.eventually { await store.count() == before + 1 })
        #expect(open.inWallpapers && !KoppsaMenus.visible(.export, inWallpapers: true)
                && !KoppsaMenus.visible(.newToken, inWallpapers: true) && KoppsaMenus.visible(.export, inWallpapers: false))
        #expect(KoppsaMenus.paletteNote == "Works on palettes, not wallpapers")
        for id in CommandState.paletteOnly {
            #expect(!open.isEnabled(id) && open.reason(id) == "Works on palettes, not wallpapers", "\(id)")
        }
        withExtendedLifetime(model) {}
    }

    @Test func makeAWallpaperFromLibraryYourLibraryAndExportDone() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        #expect(YourLibraryMenu.items.contains { $0.title == "Make a wallpaper" && $0.action == .makeWallpaper })
        #expect(ExportDoneDialog.makeWallpaper == "Make a wallpaper")

        let model = env.model()
        let session = PaletteSession()
        session.wallpapersModel = model
        let yours = try await W.palette(env)
        session.makeWallpaper(from: .yours(yours))
        let first = try #require(await Self.opened(session, model))
        #expect(first.recipe.paletteID == yours && first.recipe.form == .mesh)

        let libraryID = try #require(StartModel.startingPoints(in: env.catalog, count: 2).last?.libraryID)
        session.makeWallpaper(from: .library(libraryID))
        let second = try #require(await Self.opened(session, model, other: first.recipe.id))
        #expect(second.recipe.form == .mesh && second.recipe.paletteID != yours)
        withExtendedLifetime(model) {}
    }

    // MARK: Menu bar

    @Test func theMenuItemsWorkOnlyWhereTheyWorkAndSayWhyNot() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        #expect(KoppsaMenus.edit.items.compactMap(\.command) == [.renameWallpaper, .duplicateWallpaper, .deleteWallpaper])
        #expect(KoppsaMenus.view.items.compactMap(\.command).contains(.wallpapers))

        let inEditor = CommandState(session: session)
        for id: CommandID in [.exportWallpaper, .setAsDesktop, .renameWallpaper, .duplicateWallpaper, .toggleHandles,
                              .nextForm, .previousForm, .wallpapers] {
            #expect(inEditor.isEnabled(id), "\(id) in the editor")
        }
        #expect(!inEditor.isEnabled(.deleteWallpaper) && inEditor.reason(.deleteWallpaper) != nil)
        #expect(!inEditor.isEnabled(.exportWallpaperAgain), "nothing exported yet")

        session.destination = .wallpapers
        model.selection = nil
        let home = CommandState(session: session)
        for id: CommandID in [.exportWallpaper, .setAsDesktop, .toggleHandles, .nextForm, .renameWallpaper,
                              .duplicateWallpaper, .deleteWallpaper] {
            #expect(!home.isEnabled(id), "\(id) on home with nothing selected")
        }
        #expect(home.isEnabled(.newWallpaper))
        model.selection = editor.recipe.id
        let selected = CommandState(session: session)
        #expect(selected.isEnabled(.renameWallpaper) && selected.isEnabled(.duplicateWallpaper)
                && selected.isEnabled(.deleteWallpaper))

        let palette = PaletteSession()
        let away = CommandState(session: palette)
        #expect(!away.isEnabled(.renameWallpaper) && !away.isEnabled(.exportWallpaper) && away.isEnabled(.wallpapers))

        // Every disabled item in every menu says why, in each of these places.
        session.destination = .wallpaper(editor.recipe.id)
        for state in [CommandState(session: session), selected, away] {
            for menu in KoppsaMenus.menus {
                for item in menu.items {
                    guard let id = item.command, !state.isEnabled(id) else { continue }
                    #expect(state.reason(id) != nil, "\(menu.title) > \(item.title)")
                }
            }
        }
        withExtendedLifetime(model) {}
    }

    @Test func theMenuItemsDoWhatTheySay() async throws {
        let s = try await WallpaperOutputTests.setup()
        defer { s.cleanUp() }
        let session = PaletteSession()
        session.wallpapersModel = s.model
        session.destination = .wallpaper(s.editor.recipe.id)
        await s.model.reload(session: session)

        // Set as desktop picture: on the fake desktop, every screen.
        CommandRouter.perform(.setAsDesktop, session: session)
        #expect(await Self.eventually { !s.desktop.sets.isEmpty })
        await WallpaperOutputTests.settle(s.model)

        // Rename: the header's field.
        CommandRouter.perform(.renameWallpaper, session: session)
        #expect(s.model.renameRequest?.id == s.editor.recipe.id && s.model.renameRequest?.place == .header)

        // Duplicate (⌘D): a fresh copy, opened.
        let original = s.editor.recipe.id
        let before = try await s.env.wallpapers.list().entries.count
        CommandRouter.perform(.duplicateWallpaper, session: session)
        let copy = try #require(await Self.opened(session, s.model, other: original))
        #expect(try await s.env.wallpapers.list().entries.count == before + 1)

        // Freeze colours, then Follow palette.
        CommandRouter.perform(.freezeColours, session: session)
        #expect(await Self.eventually { s.model.editor?.recipe.frozen != nil })
        #expect(CommandState(session: session).isEnabled(.followPalette))

        // Delete (⌘⌫) on home: the selected card goes to Recently deleted.
        session.destination = .wallpapers
        await s.model.reload(session: session)
        s.model.selection = copy.recipe.id
        CommandRouter.perform(.deleteWallpaper, session: session)
        #expect(await Self.eventually {
            (try? await s.env.wallpapers.list().entries.contains { $0.id == copy.recipe.id }) == false
        })
    }

    // MARK: Shortcuts sheet

    @Test func theSheetHasAWallpapersGroupThatSearchFinds() {
        let groups = ShortcutSheet.columns.flatMap { $0 }
        let group = try? #require(groups.first { $0.title == "Wallpapers" })
        let keys = group?.rows.map { $0.keys.map(\.display).joined(separator: " ") } ?? []
        // Screen 37 after phase K: tab alone, ⇧ with "arrows", no ⌘⌫ on home.
        for k in ["⌥⌘W", "⌘N", "Space", "⇧Space", "H", "tab", "← → ↑ ↓", "⇧arrows", "↵", "1 … 9", "⌫", "⌘]", "⌘[", "⌘E",
                  "⇧⌘E", "⌘D", "⌘J"] {
            #expect(keys.contains { $0.contains(k) }, "\(k) in the Wallpapers group")
        }
        let found = ShortcutSheet.filter("tone picker").flatMap { $0 }
        #expect(found.map(\.title) == ["Wallpapers"])
        #expect(ShortcutSheet.filter("⌥⌘W").flatMap { $0 }.flatMap(\.rows).map(\.title) == ["Open Wallpapers"])
        // Screen 37 after phase K: the rows in the order drawn, and the sheet 1360 wide with columns 24 apart.
        #expect(group?.rows.map(\.title) == ["Open Wallpapers", "New (on home)", "Shuffle", "Shuffle tones", "Handles",
                                             "Elements", "Nudge", "Nudge 10 pt", "Tone picker", "Assign tone", "Remove",
                                             "Forms", "Export", "Duplicate", "Describe it"])
        #expect(keys == ["⌥⌘W", "⌘N", "Space", "⇧Space", "H", "tab", "← → ↑ ↓", "⇧arrows", "↵", "1 … 9", "⌫", "⌘] ⌘[",
                         "⌘E ⇧⌘E", "⌘D", "⌘J"])
        #expect(KMetrics.ShortcutSheet.width == 1360 && KMetrics.ShortcutSheet.columnGap == 24)
    }

    // MARK: Keyboard

    @Test func theEditorKeysAndTheFocusOrder() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        #expect(Shortcuts.command(in: .wallpaper, characters: " ", modifiers: []) == .shuffleWallpaper)
        #expect(Shortcuts.command(in: .wallpaper, characters: " ", modifiers: .shift) == .shuffleWallpaperTones)
        #expect(Shortcuts.command(in: .wallpaper, characters: "\u{7f}", modifiers: []) == .removeElements)
        #expect(Shortcuts.command(in: .wallpaper, characters: "4", modifiers: []) == .assignTone)

        // Mesh: Tab through the points row by row, then the form strip (no stops bar), then the points again.
        let order = editor.recipe.tabOrder
        editor.selection = []
        editor.tab(1)
        #expect(editor.primary == order.first && editor.keyFocus == .elements)
        for _ in 1..<order.count { editor.tab(1) }
        #expect(editor.primary == order.last)
        editor.tab(1)
        #expect(editor.keyFocus == .formStrip && editor.selection.isEmpty && editor.stripCursor == .mesh)
        editor.tab(1)
        #expect(editor.keyFocus == .elements && editor.primary == order.first)
        editor.tab(-1)
        #expect(editor.keyFocus == .formStrip)
        editor.tab(-1)
        #expect(editor.keyFocus == .elements && editor.primary == order.last)

        // The form strip: ← → move its cursor, Return switches (one step).
        editor.tab(1)
        editor.moveStripCursor(-1)
        editor.moveStripCursor(-1)
        #expect(editor.stripCursor == .radial)
        editor.switchToStripCursor()
        #expect(editor.recipe.form == .radial && editor.undoStack.count == 1)

        // A form with a stops bar: the elements, the bar, the strip; ⇧Tab back the same way.
        editor.switchForm(.linear)
        editor.keyFocus = .elements
        editor.selection = [try #require(editor.recipe.tabOrder.last)]
        editor.tab(1)
        #expect(editor.keyFocus == .stopsBar && editor.primary?.isSequence == true)
        editor.tab(1)
        #expect(editor.keyFocus == .formStrip)
        editor.tab(-1)
        #expect(editor.keyFocus == .stopsBar)
        editor.tab(-1)
        #expect(editor.keyFocus == .elements && editor.primary == editor.recipe.tabOrder.last)

        // Space, ⇧Space and ⌫ in the editor, each one step.
        let steps = editor.undoStack.count
        CommandRouter.perform(.shuffleWallpaper, session: session)
        CommandRouter.perform(.shuffleWallpaperTones, session: session)
        #expect(editor.undoStack.count == steps + 2)
        withExtendedLifetime(model) {}
    }

    @Test func theHomeGridWorksWithoutAMouse() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        session.destination = .wallpapers
        await model.reload(session: session)
        model.selection = editor.recipe.id

        // The Menu key and ⇧F10 open the card's menu; its items are the … menu's, and they run.
        #expect(WallpaperCardMenu.isMenuKey(characters: "\u{F735}", shift: false))
        #expect(WallpaperCardMenu.isMenuKey(characters: "\u{F70D}", shift: true))
        #expect(!WallpaperCardMenu.isMenuKey(characters: "\u{F70D}", shift: false))
        var ran: [WallpaperMenu.Action] = []
        let menu = WallpaperCardMenu.make(frozen: false, canFollow: false) { ran.append($0) }
        #expect(menu.items.filter { !$0.isSeparatorItem }.map(\.title) == WallpaperMenu.items(frozen: false).map(\.1))
        #expect(menu.items.firstIndex { $0.isSeparatorItem } == menu.items.count - 2, "Delete under a divider")
        let rename = try #require(menu.items.first { $0.title == "Rename" })
        _ = (rename.target as? WallpaperCardMenu.Target)?.fire()
        #expect(ran == [.rename])
        let frozen = WallpaperCardMenu.make(frozen: true, canFollow: false) { _ in }
        #expect(frozen.items.first { $0.title == "Follow palette" }?.isEnabled == false)

        // ⌘N, ⌘D and ⌘⌫ on home are menu items, on only with a card selected (⌘N always).
        let state = CommandState(session: session)
        #expect(state.isEnabled(.newWallpaper) && state.isEnabled(.duplicateWallpaper) && state.isEnabled(.deleteWallpaper))
        #expect(Shortcuts.keys(.deleteWallpaper) == KeyCombo(.delete, .command))
        #expect(Shortcuts.keys(.duplicateWallpaper) == KeyCombo("d", .command))
        withExtendedLifetime(model) {}
    }

    // MARK: VoiceOver

    @Test func eachFormReadsItsElements() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)

        let preview = AX.previewLabel(editor)
        #expect(preview == "Mesh wallpaper from \(editor.paletteName), \(editor.outputSize.width) by \(editor.outputSize.height)")

        let columns = try #require(editor.recipe.mesh?.columns)
        let mesh = AX.element(.point(columns + 2), editor)
        #expect(mesh.label.hasPrefix("Mesh point, column 3, row 2"))
        #expect(mesh.value?.hasPrefix("spread ") == true && mesh.adjustable)

        let expected: [(WallpaperForm, (WallpaperRecipe) -> WallpaperElement?, String, String?)] = [
            (.linear, { _ in .stop(1) }, "Linear stop 2 of ", " percent"),
            (.aurora, { _ in .shape(2) }, "Aurora shape 3 of ", "size "),
            (.bands, { _ in .band(1) }, "Band 2", "wave height "),
            (.rings, { _ in .ring(2) }, "Ring 3", "width "),
            (.stripes, { _ in .stripe(3) }, "Stripe 4", "width "),
            (.tiles, { r in r.tiles.map { .tile($0.columns + 4) } }, "Tile, column 5, row 2", "corner radius "),
            (.dots, { _ in .start }, "Dots start", nil),
            (.flow, { r in r.flow?.pushes.isEmpty == false ? .push(0) : nil }, "Flow push 1", nil),
        ]
        for (form, pick, label, value) in expected {
            editor.switchForm(form)
            guard let e = pick(editor.recipe) else { continue }
            let ax = AX.element(e, editor)
            #expect(ax.label.hasPrefix(label), "\(form): \(ax.label)")
            if let value { #expect(ax.value?.contains(value) == true, "\(form): \(ax.value ?? "nil")") } else {
                #expect(ax.value == nil && !ax.adjustable, "\(form)")
            }
        }
        // Rings and stripes read as the brief writes them.
        editor.switchForm(.rings)
        #expect(AX.element(.ring(0), editor).value?.hasSuffix(" points") == true)
        editor.switchForm(.stripes)
        #expect(AX.element(.stripe(0), editor).value?.hasSuffix(" percent") == true)

        // Home cards and tone picker swatches.
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(AX.cardLabel(name: "Dawn fabric", form: .mesh, palette: "Fuji dawn", edited: now.addingTimeInterval(-7200),
                             now: now) == "Dawn fabric, Mesh wallpaper from Fuji dawn, edited 2 hours ago")
        #expect(AX.cardLabel(name: "Calm", form: .aurora, palette: nil, edited: now, now: now)
                == "Calm, Aurora wallpaper from frozen colours, edited just now")
        #expect(AX.swatchLabel(name: "Sunrise", index: 2) == "Sunrise, tone 3")
        withExtendedLifetime(model) {}
    }

    @Test func incrementAndDecrementStepTheMainSize() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)

        let spread = try #require(editor.recipe.mesh?.points[5].spread)
        let steps = editor.undoStack.count
        #expect(AX.adjust(.point(5), by: 1, editor))
        #expect(abs((editor.recipe.mesh?.points[5].spread ?? 0) - min(spread + 0.05, MeshPoint.spreadRange.upperBound)) < 1e-9)
        #expect(editor.undoStack.count == steps + 1)
        AX.adjust(.point(5), by: -1, editor)
        #expect(abs((editor.recipe.mesh?.points[5].spread ?? 0) - spread) < 1e-9)

        editor.switchForm(.linear)
        let p = editor.recipe.stops[1].position
        AX.adjust(.stop(1), by: -1, editor)
        #expect(abs(editor.recipe.stops[1].position - (p - 0.01)) < 1e-9)

        editor.switchForm(.rings)
        let w = try #require(editor.recipe.rings?.rings[1].width)
        AX.adjust(.ring(1), by: 1, editor)
        let w2 = try #require(editor.recipe.rings?.rings[1].width)
        #expect(abs((w2 - w) * KMetrics.Wallpaper.referencePoints - 1) < 1e-6, "one point")

        editor.switchForm(.aurora)
        let size = try #require(editor.recipe.aurora?.shapes[0].size)
        AX.adjust(.shape(0), by: 1, editor)
        #expect(abs((editor.recipe.aurora?.shapes[0].size ?? 0) - min(size + 0.05, AuroraShape.sizeRange.upperBound)) < 1e-9)

        editor.switchForm(.dots)
        let before = editor.recipe
        #expect(AX.step(.start) == nil && !AX.adjust(.start, by: 1, editor) && editor.recipe == before)
        withExtendedLifetime(model) {}
    }

    @Test func customActionsAppearOnlyWhereTheyWork() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        editor.requestPreview(points: WallpaperHandlesTests.preview)

        // An inner mesh point moves every way; a corner does not move.
        let inner = AX.actions(.point(5), editor)
        #expect(Set(inner).isSuperset(of: [.changeTone, .moveLeft, .moveRight, .moveUp, .moveDown]))
        let corner = AX.actions(.point(0), editor)
        #expect(!corner.contains(.moveLeft) && !corner.contains(.moveUp))
        #expect(inner.contains(.remove) == editor.canRemove([.point(5)]))

        // A move is one 10 pt nudge, one step.
        let steps = editor.undoStack.count
        let start = editor.recipe
        AX.perform(.moveRight, on: .point(5), editor)
        #expect(editor.recipe != start && editor.undoStack.count == steps + 1 && editor.primary == .point(5))

        // Linear at its two-stop minimum: no Remove; with a third stop, Remove.
        editor.switchForm(.linear)
        while editor.recipe.stops.count > 2 {
            editor.select(.stop(0))
            editor.removeSelection()
        }
        #expect(!AX.actions(.stop(0), editor).contains(.remove))
        #expect(AX.actions(.stop(0), editor).contains(.changeTone))

        // Dots start: no tone of its own, no Remove.
        editor.switchForm(.dots)
        let start2 = AX.actions(.start, editor)
        #expect(!start2.contains(.remove))
        #expect(start2.contains(.changeTone) == (editor.tone(of: .start) != nil))

        // Change tone opens the tone picker on the element.
        editor.switchForm(.aurora)
        AX.perform(.changeTone, on: .shape(1), editor)
        #expect(editor.tonePicker != nil && editor.primary == .shape(1))
        withExtendedLifetime(model) {}
    }

    // MARK: Reduce motion and light mode

    @Test func wallpaperViewsAnimateOnlyThroughKMotion() throws {
        // The previews never animate (no crossfade on shuffles or form switches, Aurora and Flow stay still). The
        // only motion in the wallpaper area is KMotion's: inspector cards, editor rows and popover values,
        // each instant with Reduce Motion.
        let folder = AppSource.root.appendingPathComponent("App/Wallpapers")
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            for word in ["withAnimation", "TimelineView", "CADisplayLink"] {
                #expect(!text.contains(word), "\(file) uses \(word)")
            }
            for line in text.split(separator: "\n") where line.contains(".animation(") {
                #expect(line.contains(".animation(KMotion."), "\(file): \(line)")
            }
            for line in text.split(separator: "\n") where line.contains(".transition(") {
                #expect(line.contains(".transition(KMotion.transition)"), "\(file): \(line)")
            }
        }
        // The preview (in the editor's file) has none of its own.
        let editorFile = try String(contentsOf: folder.appendingPathComponent("WallpaperEditorView.swift"), encoding: .utf8)
        let start = try #require(editorFile.range(of: "struct WallpaperPreview"))
        let rest = editorFile[start.upperBound...]
        let preview = rest[..<(rest.range(of: "\nstruct ")?.lowerBound ?? rest.endIndex)]
        #expect(!preview.isEmpty && !preview.contains(".animation(") && !preview.contains(".transition("))
    }

    @Test func everyWallpaperColourHasALightValueAndNoViewUsesARawColour() throws {
        let tokens = KColor.all.filter { $0.name.hasPrefix("wallpaper.") }
        #expect(tokens.count >= 15)
        for t in tokens {
            #expect(t.source != .fixedDark && t.source != .unmatched, "\(t.name) has a light value")
            if case .drawn = t.source, t.dark == t.light {
                #expect(KColor.drawnSameInBoth.contains(t.name), "\(t.name): same in both only where 88 draws it so")
            }
        }
        // The one colour built from numbers draws a palette tone (WallpaperToneColour), which is data, not chrome.
        let folder = AppSource.root.appendingPathComponent("App/Wallpapers")
        for file in try FileManager.default.contentsOfDirectory(atPath: folder.path) where file.hasSuffix(".swift") {
            var text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            if file == "WallpaperHandles.swift" {
                let tone = "return Color(.sRGB, red: rgb.r, green: rgb.g, blue: rgb.b, opacity: t.alpha)"
                #expect(text.contains(tone))
                text = text.replacingOccurrences(of: tone, with: "")
            }
            for raw in ["Color.white", "Color.black", "Color(red", "Color(white", "Color(hex", "NSColor(", "Color(.sRGB",
                        ".foregroundStyle(.white", ".foregroundStyle(.black"] {
                #expect(!text.contains(raw), "\(file) uses \(raw)")
            }
        }
    }

    // MARK: The final screens (phase K close)

    @Test func theFinalScreensDetails() async throws {
        // 94: the wallpaper menu's rows, icons and keys; Delete last, in the danger text.
        #expect(WallpaperMenu.items(frozen: false).map(\.1)
                == ["Rename", "Duplicate", "Freeze colours", "Change palette…", "Reset form", "Delete"])
        #expect(WallpaperMenu.items(frozen: false).map { WallpaperMenuPopover.icon($0.0) }
                == [.pencil, .copy, .lock, .palette, .refresh, .trash])
        // Audit 2, I76: ⌘⌫ beside Delete too, as the context menu shows it.
        #expect(WallpaperMenu.items(frozen: false).compactMap { WallpaperMenuPopover.key($0.0) } == ["⌘D", "⌘⌫"])
        #expect(KMetrics.Wallpaper.wallpaperMenuWidth == 248 && KMetrics.Wallpaper.wallpaperMenuRowHeight == 34)
        // 73 and 88: the sparkle is glow.to in dark and text.secondary in light.
        #expect(KColor.wallpaperDescribeSparkleToken.dark == KColor.glowToToken.dark)
        #expect(KColor.wallpaperDescribeSparkleToken.light == KColor.textSecondaryToken.light)

        // 86, 91, 95: the Output card shows with nothing selected; 73, 83, 92, 93 draw none.
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await W.editing(env)
        #expect(WallpaperInspectorView.showsOutputCard(editor))
        editor.selectNext(1)
        #expect(!editor.selection.isEmpty && !WallpaperInspectorView.showsOutputCard(editor))
        editor.selection = []
        editor.describe.open()
        #expect(!WallpaperInspectorView.showsOutputCard(editor))
        editor.describe.close()
        editor.switchForm(.flow)
        #expect(!WallpaperInspectorView.showsOutputCard(editor))
    }
}
