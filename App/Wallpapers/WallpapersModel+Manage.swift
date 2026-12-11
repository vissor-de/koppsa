import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper

/// K5: managing wallpapers (doc 10 5.3, 5.4): opening with the history and a missing palette, rename, duplicate,
/// delete and restore, freeze and follow, Reset form, and palettes edited, deleted or restored elsewhere.
extension WallpapersModel {
    // MARK: Opening

    /// The store's wallpaper with its history; a wallpaper following a palette that is gone (not frozen) is frozen
    /// first, as one step: from its last resolved tones ("Palette deleted, colours kept"), else with the first
    /// Starting point's tones mapped by lightness ("Palette not found, colours replaced").
    func openWithPalette(_ id: UUID) async throws -> (WallpaperEntry, WallpaperHistory, PaletteDocument?) {
        var (entry, history) = try await store.open(id)
        let doc = try? await palettes.load(entry.recipe.paletteID)
        guard doc == nil, entry.recipe.frozen == nil else { return (entry, history, doc) }
        let starting = startingPoints.first.flatMap { catalog?.palette(id: $0) }
        try await store.change(id, touch: false) { d in Self.freezeMissing(&d, starting: starting) }
        (entry, history) = try await store.open(id)
        return (entry, history, nil)
    }

    /// Freezes a wallpaper whose palette is gone: its last colours, else `starting`'s tones by lightness.
    nonisolated static func freezeMissing(_ d: inout WallpaperDocument, starting: Palette?) {
        guard d.recipe.frozen == nil else { return }
        if let last = d.lastResolved, !last.isEmpty {
            d.recipe.frozen = last.map(\.frozen)
            d.paletteNote = .deleted
        } else if let starting {
            var r = d.recipe.onPalette(starting, id: starting.id, roles: nil, from: nil, roles: nil)
            r.paletteID = d.recipe.paletteID
            r.frozen = FrozenTone.freeze(starting)
            d.recipe = r
            d.paletteNote = .notFound
        }
    }

    // MARK: Rename (screen 61's pattern)

    /// Rename from the editor header, the toolbar or a home card: trimmed, at most 80 characters, empty keeps the
    /// old name. One step in the wallpaper's history.
    func rename(_ id: UUID, to raw: String) async {
        if let editor, editor.recipe.id == id {
            editor.rename(raw)
            return
        }
        guard let name = WallpaperRecipe.cleanName(raw) else { return }
        let before = try? await store.load(id).document
        do {
            let after = try await store.change(id) { $0.recipe.name = name }
            recordHome(.edit(id, name: "Rename wallpaper", before: before, after: after.document))
            await changed()
        } catch {
            onError("Couldn’t rename the wallpaper")
        }
    }

    // MARK: Duplicate (⌘D)

    /// "<name> copy" with a new id, the same recipe and output, no exports or desktop record, a fresh history.
    /// Returns its id; the caller opens it.
    func duplicate(_ id: UUID) async -> UUID? {
        if let editor, editor.recipe.id == id { await editor.flush() }
        do {
            let copy = try await store.duplicate(id)
            recordHome(.duplicate(source: id, copy: copy.id))
            selection = copy.id
            await changed()
            return copy.id
        } catch {
            onError("Couldn’t duplicate the wallpaper")
            return nil
        }
    }

    // MARK: Delete and restore

    /// ⌘⌫ or Delete in the wallpaper menu: into Recently deleted, no dialog; ⌘Z right after brings it back. An
    /// editor showing it is written and closed first.
    /// The card after `id` in home's order, else the one before it; nil when it was the only one.
    nonisolated static func neighbour(of id: UUID, in ids: [UUID]) -> UUID? {
        guard let i = ids.firstIndex(of: id) else { return nil }
        if i + 1 < ids.count { return ids[i + 1] }
        return i > 0 ? ids[i - 1] : nil
    }

    func delete(_ id: UUID) async {
        await closeEditor(of: id)
        // Audit 1, S5: and every other window's editor on it.
        await OpenSessions.shared.closeWallpaper(id)
        // Audit 2, I41: the selection goes to the neighbour (the next card, the previous at the end), not the first.
        let neighbour = Self.neighbour(of: id, in: entries.map(\.id))
        do {
            try await store.delete(id)
            recordHome(.delete(id))
            if selection == id { selection = neighbour }
            await changed()
        } catch {
            onError("Couldn’t delete the wallpaper")
        }
    }

    /// This window's editor on `id`, if any, writes its last changes and closes.
    func closeEditor(of id: UUID) async {
        guard let editor, editor.recipe.id == id else { return }
        await editor.flush()
        editor.close()
        self.editor = nil
    }

    /// ⌘Z on Wallpapers home right after a delete.
    var canUndoDelete: Bool { if case .delete = homeUndo.last { true } else { false } }

    func undoDelete() async {
        guard canUndoDelete else { return }
        await undoHome()
    }

    /// Restore from Recently deleted, or ⌘Z. Returns the id it came back with.
    @discardableResult func restore(_ id: UUID) async -> UUID? {
        do {
            let back = try await WallpaperRestore.restore(id, wallpapers: store, palettes: palettes)
            selection = back
            await changed()
            return back
        } catch {
            onError("Couldn’t restore the wallpaper")
            return nil
        }
    }

    // MARK: Freeze, follow, Reset form

    /// Freeze colours: the editor does it as a step; on a home card through the store.
    /// K5a (doc 10 2): "Make a wallpaper" from a palette's context menu, Export done or the command palette: a Mesh
    /// from that palette, opened in this window's editor.
    @discardableResult func makeWallpaper(from source: WallpaperPaletteSource, in session: PaletteSession) async -> UUID? {
        guard let id = await create(form: .mesh, from: source) else { return nil }
        session.destination = .wallpaper(id)
        return id
    }

    func freezeColours(_ id: UUID) async {
        if let editor, editor.recipe.id == id { return editor.freezeColours() }
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        let palette = palette(for: entry.recipe)
        do {
            let after = try await store.change(id) { d in
                if let palette {
                    d.recipe.frozen = FrozenTone.freeze(palette)
                } else if let last = d.lastResolved, !last.isEmpty {
                    d.recipe.frozen = last.map(\.frozen)
                }
            }
            recordHome(.edit(id, name: "Freeze colours", before: entry.document, after: after.document))
            await changed()
        } catch {
            onError("Couldn’t freeze the colours")
        }
    }

    /// Follow palette: the palette's colours again; the note goes.
    func followPalette(_ id: UUID) async {
        if let editor, editor.recipe.id == id { return editor.followPaletteColours() }
        guard let entry = entries.first(where: { $0.id == id }), palette(for: entry.recipe) != nil else { return }
        do {
            let after = try await store.change(id) { d in
                d.recipe.frozen = nil
                d.paletteNote = nil
            }
            recordHome(.edit(id, name: "Follow palette", before: entry.document, after: after.document))
            await changed()
        } catch {
            onError("Couldn’t follow the palette")
        }
    }

    /// Whether Follow palette can be offered for a home card.
    func canFollow(_ entry: WallpaperEntry) -> Bool { entry.recipe.frozen != nil && palette(for: entry.recipe) != nil }

    /// Reset form: the form's default for its palette (or its frozen colours) again. One step.
    func resetForm(_ id: UUID) async {
        if let editor, editor.recipe.id == id { return editor.resetForm() }
        guard let entry = entries.first(where: { $0.id == id }),
              let palette = palette(for: entry.recipe) ?? Self.frozenPalette(entry.recipe) else { return }
        let aspect = WallpaperDisplay.aspect(displaySize())
        do {
            let after = try await store.change(id) { d in
                d.recipe = try d.recipe.resettingForm(palette: palette, aspect: aspect)
            }
            recordHome(.edit(id, name: "Reset form", before: entry.document, after: after.document))
            await changed()
        } catch {
            onError("Couldn’t reset the form")
        }
    }

    /// Frozen colours as a palette, for the form defaults.
    nonisolated static func frozenPalette(_ recipe: WallpaperRecipe) -> Palette? {
        guard let frozen = recipe.frozen, !frozen.isEmpty else { return nil }
        let tones = frozen.map { Tone(id: $0.id, color: $0.color, name: $0.name, weight: 1, salience: 0, role: nil,
                                      locked: false, origin: .manual) }
        return try? Palette(id: recipe.paletteID, name: recipe.name, tones: tones, source: .manual)
    }

    // MARK: Palettes changing elsewhere

    /// A palette was saved: thumbnails and the open editor draw its new tones.
    func paletteSaved(_ doc: PaletteDocument) {
        if documents[doc.id] != nil { setDocument(doc) }
        editor?.paletteSaved(doc)
    }

    func changed() async {
        onChange()
        await reload()
    }
}

/// K5: palettes deleted or restored in Your library reach every window's wallpapers (doc 10 5.3).
@MainActor enum WallpaperPaletteEvents {
    /// The open wallpaper editors of every window.
    static var editors: [WallpaperEditorModel] {
        OpenSessions.shared.sessions.compactMap { $0.wallpapersModel?.editor }
    }

    /// Every wallpaper following the palette is frozen with its colours and noted; open editors do it as a step.
    static func paletteDeleted(_ id: UUID, palette: Palette?, store: WallpaperStore?) async {
        let open = editors.filter { $0.recipe.paletteID == id }
        for editor in open { editor.paletteDeleted(id) }
        await store?.paletteDeleted(id, palette: palette, excluding: Set(open.map(\.recipe.id)))
    }

    /// The note goes; the colours stay frozen.
    static func paletteRestored(_ doc: PaletteDocument?, id: UUID, store: WallpaperStore?) async {
        let open = editors.filter { $0.recipe.paletteID == id }
        if let doc { for editor in open { editor.paletteRestored(doc) } }
        await store?.paletteRestored(id, excluding: Set(open.map(\.recipe.id)))
    }

    /// A palette's autosave landed: every window's wallpapers following it draw the new tones.
    static func paletteSaved(_ doc: PaletteDocument) {
        for session in OpenSessions.shared.sessions { session.wallpapersModel?.paletteSaved(doc) }
    }
}

/// Restoring a wallpaper from Recently deleted (doc 10 5.3), from Wallpapers' ⌘Z or the Recently deleted page.
enum WallpaperRestore {
    /// Back in Wallpapers. If its palette is gone (deleted while the wallpaper was in Recently deleted, so it was not
    /// frozen with the others), it comes back frozen with its last colours and the inspector's note.
    @discardableResult
    static func restore(_ id: UUID, wallpapers: WallpaperStore, palettes: PaletteStore) async throws -> UUID {
        let id = try await wallpapers.restore(id)
        let entry = try await wallpapers.load(id)
        guard entry.recipe.frozen == nil, !(await palettes.contains(entry.recipe.paletteID)) else { return id }
        _ = try await wallpapers.change(id, touch: false) { d in
            guard d.recipe.frozen == nil, let last = d.lastResolved, !last.isEmpty else { return }
            d.recipe.frozen = last.map(\.frozen)
            d.paletteNote = .deleted
        }
        return id
    }
}
