import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// K5: managing wallpapers in the app (doc 10 5.3, 5.4): undo across a relaunch, rename, duplicate, delete and
/// restore, Recently deleted, freeze and follow, palettes deleted or missing, the falloff of a crop preview and the
/// handles over its dimmed part. Offscreen; the desktop is never touched.
@MainActor @Suite(.serialized) struct WallpaperManageTests {
    typealias W = WallpaperTests

    /// The palette with its first tone moved (an edit in another window).
    static func edited(_ doc: PaletteDocument) -> PaletteDocument {
        var d = doc
        var c = d.palette.tones[0].color
        c.h = (c.h + 120).truncatingRemainder(dividingBy: 360)
        c.C = max(c.C, 0.12)
        d.palette.tones[0].color = c
        return d
    }

    // MARK: History

    @Test func undoAndRedoSurviveARelaunch() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        let start = editor.recipe
        editor.apply { $0.set(\.finish.grainAmount, 0.31) }
        editor.apply { $0.set(\.finish.grainAmount, 0.62) }
        #expect(editor.undoStack.count == 2)
        await editor.flush()
        editor.close()

        // A relaunch: a new window's model opens it from disk.
        let again = env.model()
        await again.show(id, display: WallpaperDisplay.drawn)
        let reopened = try #require(again.editor)
        #expect(reopened.recipe.finish.grainAmount == 0.62)
        #expect(reopened.canUndo && !reopened.canRedo)
        reopened.undo()
        #expect(reopened.recipe.finish.grainAmount == 0.31)
        reopened.undo()
        #expect(reopened.recipe == start && !reopened.canUndo)
        await reopened.flush()
        reopened.close()

        // And again: the cursor was saved; redo goes forward.
        let third = env.model()
        await third.show(id, display: WallpaperDisplay.drawn)
        let editor3 = try #require(third.editor)
        #expect(editor3.recipe == start && editor3.canRedo)
        editor3.redo()
        editor3.redo()
        #expect(editor3.recipe.finish.grainAmount == 0.62)
        // A new step after an undo drops the redo branch from undo's view.
        editor3.undo()
        editor3.apply { $0.set(\.finish.grainAmount, 0.1) }
        #expect(!editor3.canRedo)
        await editor3.flush()
        editor3.close()
        _ = model
    }

    // MARK: Rename

    @Test func renameRules() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        let steps = editor.undoStack.count
        await model.rename(id, to: "  Morning haze  ")
        #expect(editor.recipe.name == "Morning haze" && editor.undoStack.count == steps + 1)
        await model.rename(id, to: "   ")
        #expect(editor.recipe.name == "Morning haze", "empty keeps the old name")
        await model.rename(id, to: String(repeating: "n", count: 120))
        #expect(editor.recipe.name.count == 40, "audit 1, S28: names stop at 40")
        editor.undo()
        #expect(editor.recipe.name == "Morning haze")
        await editor.flush()

        // On a home card (no editor on it): through the store, also one step.
        session(model).destination = .wallpapers
        await model.show(nil, display: WallpaperDisplay.drawn)
        await model.rename(id, to: "Dusk")
        let (entry, history) = try await env.wallpapers.open(id)
        #expect(entry.recipe.name == "Dusk")
        #expect(history.parent(of: entry.document.historyCursor)?.recipe.name == "Morning haze")
        // The menu's Rename opens the card's field.
        model.perform(.rename, on: id, session: session(model), place: .card)
        #expect(model.renameRequest == WallpaperRenameRequest(id: id, place: .card))
    }

    private func session(_ model: WallpapersModel) -> PaletteSession {
        let s = PaletteSession()
        s.wallpapersModel = model
        return s
    }

    // MARK: Duplicate

    @Test func duplicateMakesAFreshCopyAndOpensIt() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        editor.output.target = .preset(name: "4k")
        editor.exportRecord = WallpaperExportRecord(lastFolderPath: "/tmp", files: [.init(name: "x.png", sha256: "00", date: Date())])
        editor.apply { $0.set(\.finish.blur, 4) }
        let name = editor.recipe.name
        // ⌘D is on in the editor and on a selected home card.
        #expect(CommandState(session: session).isEnabled(.duplicateWallpaper))
        let copyID = try #require(await model.duplicate(id))
        let copy = try await env.wallpapers.load(copyID)
        #expect(copy.recipe.name == "\(name) copy" && copyID != id)
        #expect(copy.recipe.finish.blur == 4 && copy.document.output.target == .preset(name: "4k"))
        #expect(copy.document.export.files.isEmpty && copy.document.desktop.lastSet == nil)
        #expect(try await env.wallpapers.open(copyID).history.count == 1)
        let second = try #require(await model.duplicate(id))
        #expect(try await env.wallpapers.load(second).recipe.name == "\(name) copy 2")

        session.destination = .wallpapers
        await model.show(nil, display: WallpaperDisplay.drawn)
        model.selection = copyID
        #expect(CommandState(session: session).isEnabled(.duplicateWallpaper))
    }

    // MARK: Delete and restore

    @Test func deleteUndoAndRecentlyDeleted() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        editor.apply { $0.set(\.finish.grainAmount, 0.5) }
        // Delete in the editor's menu: home, the editor written and closed, no dialog.
        model.perform(.delete, on: id, session: session, place: .header)
        #expect(session.destination == .wallpapers)
        await model.delete(id)
        #expect(model.editor == nil && !model.entries.contains { $0.id == id })
        #expect(await env.wallpapers.trash().map(\.id) == [id])
        #expect(await env.wallpapers.trash().first?.document.recipe.finish.grainAmount == 0.5, "its last change was written")
        // ⌘Z right after brings it back.
        #expect(session.wallpaperCanUndoDelete)
        #expect(CommandState(session: session).isEnabled(.undo))
        await model.undoDelete()
        #expect(model.entries.contains { $0.id == id } && !model.canUndoDelete)

        // Recently deleted lists it with the palettes, newest deletion first, marked Wallpaper; Restore puts it back.
        let library = YourLibraryModel(store: env.palettes)
        library.wallpapers = env.wallpapers
        var changes = 0
        library.onWallpapersChange = { changes += 1 }
        let paletteID = try await W.palette(env, 1)
        try await env.palettes.delete(paletteID)
        await model.delete(id)
        await library.reload()
        let cards = library.trash
        #expect(cards.map(\.id).contains(id) && cards.map(\.id).contains(paletteID))
        let card = try #require(cards.first { $0.id == id })
        #expect(card.wallpaper?.recipe.id == id && card.subline == "30 days left")
        #expect(cards.first?.deletedAt ?? .distantPast >= cards.last?.deletedAt ?? .distantFuture)
        #expect(library.trashCount == "1 palette, 1 wallpaper")
        await library.restore(id)
        #expect(changes == 1)
        #expect(try await env.wallpapers.load(id).id == id)
        await library.reload()
        #expect(!library.trash.contains { $0.id == id })
    }

    // MARK: Freeze and follow

    @Test func freezeFollowAndAPaletteEdit() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        let paletteDoc = try await env.palettes.load(editor.recipe.paletteID)
        let before = try #require(editor.resolvedTones)
        // A palette edit reaches a following wallpaper.
        let edited = Self.edited(paletteDoc)
        model.paletteSaved(edited)
        let following = try #require(editor.resolvedTones)
        #expect(following != before)
        let renderer = try WallpaperRenderer.shared()
        let size = WallpaperSize(width: 64, height: 40)
        let a = try await renderer.render(recipe: editor.recipe, palette: paletteDoc.palette, size: size)
        let b = try await renderer.render(recipe: editor.recipe, palette: edited.palette, size: size)
        #expect(a.dataProvider?.data as Data? != b.dataProvider?.data as Data?)

        // Freeze: one step; a later edit changes nothing.
        let steps = editor.undoStack.count
        editor.freezeColours()
        #expect(editor.isFrozen && editor.undoStack.count == steps + 1 && editor.canFollowPalette)
        model.paletteSaved(paletteDoc)
        #expect(editor.resolvedTones == following)
        let c = try await renderer.render(recipe: editor.recipe, palette: paletteDoc.palette, size: size)
        let d = try await renderer.render(recipe: editor.recipe, palette: edited.palette, size: size)
        #expect(c.dataProvider?.data as Data? == d.dataProvider?.data as Data?)

        // Follow palette: one step, the palette's tones again.
        editor.followPaletteColours()
        #expect(!editor.isFrozen && editor.undoStack.count == steps + 2)
        #expect(editor.resolvedTones == before)

        // lastResolved is saved with the document.
        await editor.flush()
        #expect(try await env.wallpapers.load(editor.recipe.id).document.lastResolved == editor.resolvedTones)
        // The menu offers Follow palette in Freeze colours' place.
        #expect(WallpaperMenu.items(frozen: false).map(\.1)
                == ["Rename", "Duplicate", "Freeze colours", "Change palette…", "Reset form", "Delete"])
        #expect(WallpaperMenu.items(frozen: true)[2].1 == "Follow palette")
    }

    // MARK: Palette deleted or missing

    @Test func aPaletteMovedToRecentlyDeletedFreezesItsFollowers() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor) = try await W.editing(env)
        let paletteID = editor.recipe.paletteID
        let other = try #require(await model.create(form: .linear, from: .yours(paletteID)))
        OpenSessions.shared.register(session)

        // Your library's delete, wired as the window wires it.
        let library = YourLibraryModel(store: env.palettes)
        library.wallpapers = env.wallpapers
        library.onPaletteDeleted = { id, palette in
            await WallpaperPaletteEvents.paletteDeleted(id, palette: palette, store: env.wallpapers)
        }
        library.onPaletteRestored = { id in
            let doc = try? await env.palettes.load(id)
            await WallpaperPaletteEvents.paletteRestored(doc, id: id, store: env.wallpapers)
        }
        await library.reload()
        let shown = try #require(editor.resolvedTones)
        let name = try #require(editor.document?.name)
        await library.askDelete(paletteID)
        await library.confirmDelete()
        #expect(!(await env.palettes.contains(paletteID)))
        // The open editor: frozen with its colours as one step, and the note.
        #expect(editor.isFrozen && editor.paletteNote == .deleted && editor.resolvedTones == shown)
        #expect(!editor.canFollowPalette)
        editor.undo()
        #expect(editor.isFrozen, "undo keeps colours while the palette is gone")
        editor.redo()
        // The other one, on disk.
        let stored = try await env.wallpapers.load(other)
        #expect(stored.recipe.frozen != nil && stored.document.paletteNote == .deleted)
        // Screen 95: the note names the palette, which is in Recently deleted, in the open editor and when opened.
        #expect(editor.deletedPaletteName == name)
        #expect(WallpaperPaletteNoteView.detail(.deleted, paletteName: name) == "\(name) is in Recently deleted.")
        #expect(WallpaperPaletteNoteView.detail(.deleted, paletteName: nil) == "Its colours stay as they were.")
        #expect(WallpaperPaletteNoteView.detail(.notFound, paletteName: nil) == "Its colours come from a starting palette.")
        let first = editor.recipe.id
        await model.show(other, display: WallpaperDisplay.drawn)
        #expect(model.editor?.paletteNote == .deleted && model.editor?.deletedPaletteName == name)
        await model.show(first, display: WallpaperDisplay.drawn)
        let reopened = try #require(model.editor)
        #expect(reopened.paletteNote == .deleted && reopened.deletedPaletteName == name)

        // Restored: the note goes, the colours stay frozen, Follow palette is offered.
        await library.restore(paletteID)
        #expect(reopened.paletteNote == nil && reopened.isFrozen && reopened.canFollowPalette)
        let back = try await env.wallpapers.load(other)
        #expect(back.document.paletteNote == nil && back.recipe.frozen != nil)
        #expect(WallpaperPaletteNote.deleted.text == "Palette deleted, colours kept")
    }

    @Test func aMissingPaletteOpensFrozenWithOrWithoutTheLastColours() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        let id = editor.recipe.id
        let paletteID = editor.recipe.paletteID
        let shown = try #require(editor.resolvedTones)
        await editor.flush()
        let bare = try #require(await model.create(form: .rings, from: .yours(paletteID)))
        await model.show(nil, display: WallpaperDisplay.drawn)
        // The palette gone for good, with no event (another Mac, an old file).
        try await env.palettes.delete(paletteID)
        try await env.palettes.deletePermanently(paletteID)
        // One with lastResolved (saved by the editor), one without (never opened in the editor).
        var doc = try await env.wallpapers.load(bare).document
        doc.lastResolved = nil
        try await env.wallpapers.save(doc)

        await model.show(id, display: WallpaperDisplay.drawn)
        let e1 = try #require(model.editor)
        #expect(e1.isFrozen && e1.paletteNote == .deleted)
        let kept = try #require(e1.resolvedTones)
        #expect(kept.map(\.id) == shown.map(\.id))
        #expect(zip(kept, shown).allSatisfy { abs($0.lab.L - $1.lab.L) + abs($0.lab.a - $1.lab.a) + abs($0.lab.b - $1.lab.b) < 1e-9 },
                "the last colours, as they were")

        await model.show(bare, display: WallpaperDisplay.drawn)
        let e2 = try #require(model.editor)
        let first = try #require(model.startingPoints.first.flatMap { env.catalog.palette(id: $0) })
        #expect(e2.isFrozen && e2.paletteNote == .notFound)
        #expect(e2.recipe.frozen == FrozenTone.freeze(first))
        #expect(e2.recipe.paletteID == paletteID)
        #expect(WallpaperPaletteNote.notFound.text == "Palette not found, colours replaced")
        // Every tone slot points at a frozen tone.
        let ids = Set(e2.recipe.frozen!.map(\.id))
        #expect(e2.recipe.formParams.toneRefs.allSatisfy { ids.contains($0.tone) })
    }

    // MARK: The crop preview (Part 0)

    @Test func theBrightPartOfAPortraitPreviewEqualsTheExport() async throws {
        let s = try await WallpaperOutputTests.setup()
        defer { s.cleanUp() }
        s.editor.apply { $0.set(\.finish.falloff, -0.7) }
        s.editor.output.target = .preset(name: "iphone")
        let canvasSize = WallpaperSize(width: 400, height: 400)
        let frame = try #require(s.editor.canvas.frame(in: canvasSize))
        #expect(frame.height == 400 && abs(Double(frame.width) - 400 * 1320 / 2868) <= 2)
        let key = WallpaperRenderKey(recipe: s.editor.recipe, palette: s.editor.palette, size: canvasSize, frame: frame)
        let preview = try #require(await WallpaperRender.image(key))
        let export = try await WallpaperRenderer.shared().render(recipe: s.editor.recipe, palette: s.editor.palette,
                                                                 size: frame)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let a = Self.bytes(preview, space), b = Self.bytes(export, space)
        let ox = (canvasSize.width - frame.width) / 2, oy = (canvasSize.height - frame.height) / 2
        var worst = 0
        for y in 0..<frame.height {
            for x in 0..<frame.width {
                for k in 0..<3 {
                    let pa = Int(a[((y + oy) * canvasSize.width + x + ox) * 4 + k]), pb = Int(b[(y * frame.width + x) * 4 + k])
                    worst = max(worst, abs(pa - pb))
                }
            }
        }
        #expect(worst <= 2, "within 2/255: \(worst)")
        // A plain preview (the output fills it) has no frame.
        s.editor.output.target = .mainDisplay
        s.model.outputs.screens = { [] }
        s.editor.screens = []
        #expect(s.editor.canvas.frame(in: canvasSize) == nil)
    }

    static func bytes(_ image: CGImage, _ space: CGColorSpace) -> [UInt8] {
        let w = image.width, h = image.height
        var out = [UInt8](repeating: 0, count: w * h * 4)
        out.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return out
    }

    @Test func handlesOverTheDimmedPartRespond() async throws {
        let s = try await WallpaperOutputTests.setup()
        defer { s.cleanUp() }
        s.editor.output.target = .preset(name: "iphone")
        let size = CGSize(width: 470, height: 470)
        let ctx = try #require(s.editor.handleContext(size))
        let handles = try #require(s.editor.handles)
        let c = s.editor.canvas
        let bright = c.viewRect(c.target, in: size)
        // Mesh points outside the bright crop are hit, selected and dragged like any other (corners stay on the
        // frame's corners, so some of them do not move).
        let outside = handles.drawing(ctx).fitted(to: size).handles.filter { !bright.contains($0.centre) }
        #expect(outside.count >= 4)
        var moved = 0
        for h in outside {
            guard case .element(let e)? = handles.hit(h.centre, ctx) else {
                Issue.record("no element under a dimmed handle at \(h.centre)")
                continue
            }
            let before = s.editor.recipe
            s.editor.select(e)
            #expect(s.editor.selection == [e])
            s.editor.beginDrag()
            s.editor.dragSelection(by: CGVector(dx: 6, dy: 6), snap: false, size: size)
            s.editor.endDrag()
            if s.editor.recipe != before { moved += 1 }
        }
        #expect(moved >= 2, "dimmed handles that move: \(moved)")
        #expect(s.editor.canUndo)
    }
}
