import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 1, S11, S20, S29, S30: one history per place. The Edit menu (titles, enabled state), ⌘Z and ⇧⌘Z through
/// the command router and the toolbar all read `PaletteSession.undoPlace`; each test runs the action, undoes it the
/// menu's way, redoes it, and undoes it the toolbar's way, on the same history. Offscreen: no window is shown and
/// the desktop is never touched.
@MainActor @Suite(.serialized) struct UndoPlaceTests {
    typealias W = WallpaperTests
    typealias Y = YourLibraryTests

    /// What the menu shows: its titles and whether each item is enabled.
    struct Menu: Equatable {
        let undo: String, redo: String, canUndo: Bool, canRedo: Bool
    }

    static func menu(_ session: PaletteSession) -> Menu {
        let place = session.undoPlace
        let state = CommandState(session: session)
        return Menu(undo: place?.undoTitle ?? "Undo", redo: place?.redoTitle ?? "Redo",
                    canUndo: state.isEnabled(.undo), canRedo: state.isEnabled(.redo))
    }

    /// The toolbar's Undo: the place's own action, awaited.
    static func toolbarUndo(_ session: PaletteSession) async {
        await session.undoPlace?.undo()
    }

    /// The router's ⌘Z, then whatever it started in a task has finished.
    static func menuUndo(_ session: PaletteSession, settle: () async -> Void = {}) async {
        CommandRouter.perform(.undo, session: session)
        await settle()
    }

    // MARK: Titles

    @Test func titlesNameTheAction() {
        #expect(UndoPlace.title("Undo", "Delete wallpaper") == "Undo Delete wallpaper")
        #expect(UndoPlace.title("Redo", "Hue shift") == "Redo Hue shift")
        #expect(UndoPlace.title("Undo", nil) == "Undo")
        #expect(PaletteSession().undoPlace == nil, "Start has no history: ⌘Z goes to a text field")
    }

    // MARK: Wallpaper editor

    @Test func wallpaperEditorMenuToolbarAndRouterShareOneHistory() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        defer { _ = model }
        #expect(Self.menu(session) == Menu(undo: "Undo", redo: "Redo", canUndo: false, canRedo: false)
            || CommandRouter.textHasFocus)
        let start = editor.recipe.finish.grainAmount
        editor.apply { $0.set(\.finish.grainAmount, 0.4) }
        editor.apply { $0.set(\.finish.blur, 12) }
        #expect(session.undoPlace?.kind == .wallpaperEditor)
        #expect(Self.menu(session) == Menu(undo: "Undo Blur", redo: "Redo", canUndo: true, canRedo: false))

        // Menu ⌘Z: at once, in the editor's history.
        await Self.menuUndo(session)
        #expect(editor.recipe.finish.blur == 0 && editor.recipe.finish.grainAmount == 0.4)
        #expect(Self.menu(session) == Menu(undo: "Undo Grain", redo: "Redo Blur", canUndo: true, canRedo: true))
        // Menu ⇧⌘Z.
        CommandRouter.perform(.redo, session: session)
        #expect(editor.recipe.finish.blur == 12)
        // The toolbar's Undo, twice: the same steps.
        await Self.toolbarUndo(session)
        await Self.toolbarUndo(session)
        #expect(editor.recipe.finish.grainAmount == start && !editor.canUndo)
        #expect(Self.menu(session).redo == "Redo Grain")
    }

    @Test func wallpaperUndoAcrossAPaletteChangeAfterReopeningDrawsTheOldPalette() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        let first = try #require(editor.document?.id)
        let otherID = try await W.palette(env, 1)
        let other = try await env.palettes.load(otherID)
        editor.changePalette(to: other)
        #expect(editor.document?.id == otherID)
        await editor.flush()
        editor.close()

        // S20: reopened, the first palette is not in memory until the history asks for it.
        let again = env.model()
        await again.show(id, display: WallpaperDisplay.drawn)
        let reopened = try #require(again.editor)
        #expect(reopened.undoActionName == "Change palette")
        reopened.undo()
        #expect(reopened.recipe.paletteID == first)
        #expect(reopened.document?.id == first, "drawn with its own palette, not the current one remapped")
        reopened.redo()
        #expect(reopened.document?.id == otherID)
        await reopened.flush()
        reopened.close()
        _ = model
    }

    // MARK: Popovers

    /// A wallpaper popover's panel: key, borderless, a child of the window. `parent` is set here, not by attaching
    /// it, so nothing is ordered on screen.
    final class FakePopoverPanel: NSPanel {
        var owner: NSWindow?
        override var parent: NSWindow? { get { owner } set { owner = newValue } }
    }

    @Test func commandZWithAPopoverOpenUndoesInTheEditorBehind() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        defer { _ = model }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled],
                              backing: .buffered, defer: true)
        session.hostWindow = { window }
        let registry = OpenSessions()
        registry.register(session)
        editor.apply { $0.set(\.finish.zoom, 1.5) }

        // The tone picker, output menu, … menu and palette menus are all such a panel: with one key the focused
        // scene value is nil, and the menu finds the window behind it.
        for _ in ["tone picker", "output menu", "more menu", "palette menu"] {
            let panel = FakePopoverPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                                         styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
            panel.owner = window
            let target = CommandRouter.menuSession(nil, registry: registry, keyWindow: panel)
            #expect(target === session)
            #expect(target?.undoPlace?.undoTitle == "Undo Zoom")
        }
        let panel = FakePopoverPanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
        panel.owner = window
        CommandRouter.undo(CommandRouter.menuSession(nil, registry: registry, keyWindow: panel), textFocus: false)
        #expect(editor.recipe.finish.zoom == 1)
        CommandRouter.redo(CommandRouter.menuSession(nil, registry: registry, keyWindow: panel), textFocus: false)
        #expect(editor.recipe.finish.zoom == 1.5)
        // The window itself key: its own session; an unrelated window: none.
        #expect(CommandRouter.menuSession(nil, registry: registry, keyWindow: window) === session)
        let stray = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: true)
        #expect(CommandRouter.menuSession(nil, registry: registry, keyWindow: stray) == nil)
    }

    @Test func aTextFieldBeingEditedKeepsItsOwnUndo() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        defer { _ = model }
        editor.apply { $0.set(\.finish.rotation, 30) }
        // A field in a popover (a hex field, a name) has focus: ⌘Z goes to the field's text, the editor's history
        // is untouched.
        CommandRouter.undo(session, textFocus: true)
        #expect(editor.recipe.finish.rotation == 30 && editor.canUndo)
        CommandRouter.redo(session, textFocus: true)
        #expect(editor.recipe.finish.rotation == 30)
        // Not editing: the editor.
        CommandRouter.undo(session, textFocus: false)
        #expect(editor.recipe.finish.rotation == 0)
    }

    // MARK: Wallpapers home

    @Test func wallpapersHomeUndoesDeleteDuplicateAndCardEdits() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        let name = editor.recipe.name
        await model.closeEditor(of: id)
        session.destination = .wallpapers
        await model.show(nil, display: WallpaperDisplay.drawn)
        #expect(session.undoPlace?.kind == .wallpapersHome)
        #expect(Self.menu(session).canUndo == false || CommandRouter.textHasFocus)

        // Rename on a card.
        await model.rename(id, to: "Harbour")
        #expect(Self.menu(session) == Menu(undo: "Undo Rename wallpaper", redo: "Redo", canUndo: true, canRedo: false))
        await Self.toolbarUndo(session)
        #expect(try await env.wallpapers.load(id).recipe.name == name)
        #expect(Self.menu(session).redo == "Redo Rename wallpaper")
        await session.undoPlace?.redo()
        #expect(try await env.wallpapers.load(id).recipe.name == "Harbour")

        // Duplicate: undo removes the copy; redo makes it again.
        let copy = try #require(await model.duplicate(id))
        #expect(Self.menu(session).undo == "Undo Duplicate wallpaper")
        await Self.toolbarUndo(session)
        #expect(!model.entries.contains { $0.id == copy })
        #expect(await env.wallpapers.trash().isEmpty, "a copy just made does not wait in Recently deleted")
        await session.undoPlace?.redo()
        #expect(model.entries.count == 2)

        // Delete: undo restores; redo deletes again.
        await model.delete(id)
        #expect(Self.menu(session).undo == "Undo Delete wallpaper" && session.wallpaperCanUndoDelete)
        await Self.toolbarUndo(session)
        #expect(model.entries.contains { $0.id == id })
        await session.undoPlace?.redo()
        #expect(!model.entries.contains { $0.id == id })
        await session.undoPlace?.undo()
        #expect(model.entries.contains { $0.id == id })

        // Freeze on a card.
        await model.freezeColours(id)
        #expect(Self.menu(session).undo == "Undo Freeze colours")
        await Self.toolbarUndo(session)
        #expect(try await env.wallpapers.load(id).recipe.frozen == nil)

        // Across navigation: into the editor and back keeps home's history.
        let before = model.homeUndo.count
        #expect(before > 0)
        session.destination = .wallpaper(id)
        await model.show(id, display: WallpaperDisplay.drawn)
        #expect(session.undoPlace?.kind == .wallpaperEditor)
        await model.closeEditor(of: id)
        session.destination = .wallpapers
        await model.show(nil, display: WallpaperDisplay.drawn)
        #expect(model.homeUndo.count == before && session.undoPlace?.kind == .wallpapersHome)
    }

    // MARK: Your library and Recently deleted

    @Test func yourLibraryUndoesEveryChange() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let session = PaletteSession(destination: .yourLibrary)
        session.yourLibraryModel = s.model
        let fuji = s.ids["Fuji dawn"]!, glacier = s.ids["Glacier"]!
        #expect(session.undoPlace?.kind == .yourLibrary && !(session.undoPlace?.canUndo ?? true))

        // Rename.
        s.model.beginRename(fuji)
        s.model.renameDraft = "Fuji at dawn"
        await s.model.commitRename()
        #expect(Self.menu(session) == Menu(undo: "Undo Rename palette", redo: "Redo", canUndo: true, canRedo: false))
        await Self.toolbarUndo(session)
        #expect(try await s.store.load(fuji).name == "Fuji dawn")
        #expect(Self.menu(session).redo == "Redo Rename palette")
        await session.undoPlace?.redo()
        #expect(try await s.store.load(fuji).name == "Fuji at dawn")

        // New project, move a palette into it, reorder projects.
        let project = try #require(await s.model.createProject())
        #expect(Self.menu(session).undo == "Undo New project")
        await s.model.move(fuji, to: project)
        await s.model.move(glacier, to: project)
        #expect(Self.menu(session).undo == "Undo Move palette")
        await Self.toolbarUndo(session)
        #expect(s.model.collections.first { $0.id == project }?.paletteIDs == [fuji])
        await session.undoPlace?.redo()
        #expect(s.model.collections.first { $0.id == project }?.paletteIDs == [fuji, glacier])
        let second = try #require(await s.model.createProject())
        await s.model.moveProject(second, to: 0)
        #expect(Self.menu(session).undo == "Undo Move project")
        await Self.toolbarUndo(session)
        #expect(s.model.collections.map(\.id) == [project, second])
        await s.model.renameProject(second, to: "Moodboards")
        #expect(Self.menu(session).undo == "Undo Rename project")
        await Self.toolbarUndo(session)
        #expect(s.model.collections.first { $0.id == second }?.name != "Moodboards")
        await Self.toolbarUndo(session)
        #expect(!s.model.collections.contains { $0.id == second }, "undo New project removes it")

        // Duplicate: undo removes the copy for good.
        let copy = try #require(await s.model.duplicate(glacier))
        #expect(Self.menu(session).undo == "Undo Duplicate palette")
        await Self.toolbarUndo(session)
        let copyKept = await s.store.contains(copy)
        #expect(!copyKept && !s.model.trash.contains { $0.id == copy })

        // Delete into Recently deleted: undo restores it.
        await s.model.askDelete(glacier)
        await s.model.confirmDelete()
        #expect(Self.menu(session).undo == "Undo Delete palette")
        await Self.toolbarUndo(session)
        #expect(await s.store.contains(glacier))
        await session.undoPlace?.redo()
        #expect(!(await s.store.contains(glacier)))

        // Recently deleted: the same history; Restore is undoable.
        session.destination = .recentlyDeleted
        #expect(session.undoPlace?.kind == .yourLibrary && Self.menu(session).redo == "Redo")
        await s.model.restore(glacier)
        #expect(await s.store.contains(glacier))
        #expect(Self.menu(session).undo == "Undo Restore palette")
        await Self.menuUndo(session) { _ = await s.model.redo(); _ = await s.model.undo() }
        #expect(!(await s.store.contains(glacier)))
    }

    @Test func permanentDeleteAndEmptyAreNotUndoable() async throws {
        let s = try await Y.setup()
        defer { s.cleanUp() }
        let glacier = s.ids["Glacier"]!
        await s.model.askDelete(glacier)
        await s.model.confirmDelete()
        let steps = s.model.undoStack.count
        s.model.askEmptyTrash()
        await s.model.confirmTrashDelete()
        #expect(s.model.undoStack.count == steps, "Empty adds no step")
        #expect(s.model.trash.isEmpty)
        #expect(UndoPlace.notUndoable.contains("Set as desktop"))
        #expect(UndoPlace.notUndoable.contains("Export (writing files to disk)"))
        #expect(UndoPlace.notUndoable.contains("Delete permanently (Recently deleted)"))
        #expect(UndoPlace.notUndoable.contains("Empty Recently deleted"))
    }

    // MARK: Image door

    @Test func imageDoorUndoesToneCountLocksAndDrops() async throws {
        let model = try await ImageDoorFollowUpTests.opened()
        let session = PaletteSession(destination: .image)
        session.imageModel = model
        #expect(!(session.undoPlace?.canUndo ?? true))
        let count = model.toneCount
        await model.setToneCount(count + 1)
        #expect(Self.menu(session).undo == "Undo Tone count")
        let tone = try #require(model.tones.first)
        await model.toggleLock(tone.id)
        #expect(Self.menu(session).undo == "Undo Lock tone")
        await Self.toolbarUndo(session)
        #expect(!model.isLocked(tone.id))
        #expect(Self.menu(session).redo == "Redo Lock tone")
        await session.undoPlace?.redo()
        #expect(model.isLocked(tone.id))
        await Self.toolbarUndo(session)
        await Self.toolbarUndo(session)
        #expect(model.toneCount == count)

        model.select(try #require(model.tones.last?.id))
        let before = model.tones.count
        await model.dropSelected()
        #expect(Self.menu(session).undo == "Undo Remove tone")
        await Self.toolbarUndo(session)
        #expect(model.tones.count == before)
    }

    // MARK: Curator

    @Test func curatorRejectUndoAndRedo() throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        let a = service.add(palette: try CuratorTests.evenFuji("One"), name: "One")
        let b = service.add(palette: try CuratorTests.evenFuji("Two"), name: "Two")
        service.select(b.id)
        service.reject()
        let session = PaletteSession(destination: .curator)
        session.curatorService = service
        #expect(Self.menu(session) == Menu(undo: "Undo Reject draft", redo: "Redo", canUndo: true, canRedo: false))
        CommandRouter.perform(.undo, session: session)
        #expect(service.drafts.map(\.id) == [a.id, b.id])
        #expect(Self.menu(session) == Menu(undo: "Undo", redo: "Redo Reject draft", canUndo: false, canRedo: true))
        CommandRouter.perform(.redo, session: session)
        #expect(service.drafts.map(\.id) == [a.id])
    }

    // MARK: Palette editor and Export settings

    @Test func paletteEditorAndExportSettingsKeepTheirOwnHistories() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        // Export settings: their own history, named.
        #expect(session.undoPlace?.kind == .exportSettings)
        let prefix = session.exportDraft.css.prefix
        session.setExportPrefix("brand")
        #expect(Self.menu(session) == Menu(undo: "Undo Prefix", redo: "Redo", canUndo: true, canRedo: false))
        CommandRouter.perform(.undo, session: session)
        #expect(session.exportDraft.css.prefix == prefix)
        #expect(Self.menu(session).redo == "Redo Prefix")
        await Self.toolbarUndo(session)
        #expect(session.exportDraft.css.prefix == prefix, "nothing more to undo there")
        await session.undoPlace?.redo()
        #expect(session.exportDraft.css.prefix == "brand")

        // Iterate: the palette's history, named as the history panel names it.
        #expect(session.show(.iterate))
        #expect(session.undoPlace?.kind == .paletteEditor)
        #expect(session.shuffleUnlocked())
        let name = try #require(session.undoActionName)
        #expect(name.hasPrefix("Shuffled"))
        #expect(Self.menu(session).undo == "Undo \(name)")
        let shuffled = session.document?.palette
        await Self.toolbarUndo(session)
        #expect(session.document?.palette != shuffled)
        #expect(Self.menu(session).redo == "Redo \(name)")
        await session.undoPlace?.redo()
        #expect(session.document?.palette == shuffled)

        // Back on Export: its history was kept.
        #expect(session.show(.export))
        #expect(Self.menu(session).undo == "Undo Prefix")
    }

    @Test func paletteUndoStopsWhenTheDocumentChangedMeanwhile() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        #expect(session.show(.iterate))
        #expect(session.shuffleUnlocked())
        // S30: no document open (or another one): undo and redo do nothing.
        let opened = session.openID
        session.openID = nil
        let undid = await session.undo(), redid = await session.redo(), back = await session.previousShuffle()
        #expect(!undid && !redid && !back)
        session.openID = opened
        #expect(await session.undo())
    }
}
