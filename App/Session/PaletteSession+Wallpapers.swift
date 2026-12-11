import AppKit
import Foundation
import KoppsaStore

/// K3: Wallpapers in a window (doc 10 2): the editor this window shows, its undo, and the palette menu's labels.
extension PaletteSession {
    /// The wallpaper editor, while this window shows a wallpaper.
    var wallpaperEditor: WallpaperEditorModel? {
        guard let id = destination.wallpaperID, let editor = wallpapersModel?.editor, editor.recipe.id == id else {
            return nil
        }
        return editor
    }

    /// ⌘E and ⇧⌘E in the editor (K4b): its toasts over the preview.
    func exportWallpaper(again: Bool) {
        guard let model = wallpapersModel, let editor = wallpaperEditor else { return }
        let id = editor.recipe.id
        Task { await model.export(id, again: again) { editor.show($0, action: $1) } }
    }

    /// K5: ⌘Z on Wallpapers home right after a delete.
    var wallpaperCanUndoDelete: Bool { destination == .wallpapers && wallpapersModel?.canUndoDelete == true }

    /// K5: ⌘D in the editor or on a selected home card: the copy opens.
    func duplicateWallpaper() {
        guard let model = wallpapersModel,
              let id = wallpaperEditor?.recipe.id ?? (destination == .wallpapers ? model.selection : nil) else { return }
        Task { if let copy = await model.duplicate(id) { destination = .wallpaper(copy) } }
    }

    /// K5a: File > Set as desktop picture and the command palette's row: every display, toasts over the preview.
    func setDesktopWallpaper() {
        guard let model = wallpapersModel, let editor = wallpaperEditor else { return }
        let id = editor.recipe.id
        Task { await model.setDesktop(id, only: nil) { editor.show($0, action: $1) } }
    }

    /// K5a: File > New wallpaper from this palette, Palette > Make a wallpaper and the command palette's row: the
    /// shared action on the open palette.
    func newWallpaperFromThisPalette() {
        guard let id = document?.id else { return }
        makeWallpaper(from: .yours(id))
    }

    /// "Make a wallpaper" (doc 10 2): the one action every entry point calls. A Mesh from the palette, opened in
    /// this window's editor; an open palette is written first; a library palette is copied, never changed.
    func makeWallpaper(from source: WallpaperPaletteSource) {
        Task { await makeWallpaperNow(from: source) }
    }

    /// The shared action, awaited: the new wallpaper's id.
    @discardableResult func makeWallpaperNow(from source: WallpaperPaletteSource) async -> UUID? {
        guard let model = wallpapersModel else { return nil }
        if case .yours(let id) = source, document?.id == id { await flush() }
        return await model.makeWallpaper(from: source, in: self)
    }

    /// "Make a wallpaper" on a palette that is not saved yet (Image door, Seed and Harmony proposals, Topic
    /// results): `create` saves it exactly as Open in Iterate does, once per proposal (`memo`), then the shared
    /// action makes the wallpaper. The door keeps its state. Returns the palette's id.
    @discardableResult
    func makeWallpaper(proposal key: AnyHashable, memo: ProposalPaletteMemo,
                       create: () async throws -> UUID) async throws -> UUID {
        let id = try await memo.palette(for: key, store: environment?.store, create: create)
        await makeWallpaperNow(from: .yours(id))
        return id
    }

    /// K5a: the wallpaper menu's items from the menu bar and the command palette: on the open wallpaper, else on
    /// home's selected card.
    func performWallpaperMenu(_ id: CommandID) {
        guard let model = wallpapersModel else { return }
        let editor = wallpaperEditor
        guard let wallpaper = editor?.recipe.id ?? (destination == .wallpapers ? model.selection : nil) else { return }
        let place: WallpaperRenamePlace = editor == nil ? .card : .header
        let action: WallpaperMenu.Action? = switch id {
        case .renameWallpaper: .rename
        case .deleteWallpaper: .delete
        case .changePalette: .changePalette
        case .freezeColours: .freeze
        case .followPalette: .follow
        default: nil
        }
        if let action { model.perform(action, on: wallpaper, session: self, place: place) }
    }

    var wallpaperCanUndo: Bool { wallpaperEditor?.canUndo ?? false }
    var wallpaperCanRedo: Bool { wallpaperEditor?.canRedo ?? false }

    /// Where another window's palette is open, as the palette menu says it (screen 90): "tab 2" for a tab of this
    /// window, else "other window".
    func tabLabel(of other: PaletteSession) -> String {
        guard let mine = hostWindow(), let theirs = other.hostWindow(),
              let tabs = mine.tabbedWindows, let i = tabs.firstIndex(of: theirs) else { return "other window" }
        return "tab \(i + 1)"
    }
}

/// The palette a door saved for "Make a wallpaper" (doc 10 2): pressing it again on the same proposal reuses that
/// palette (one palette, two wallpapers); a changed proposal, or a palette since deleted, saves a new one.
@MainActor final class ProposalPaletteMemo {
    private(set) var key: AnyHashable?
    private(set) var id: UUID?

    func palette(for key: AnyHashable, store: PaletteStore?,
                 create: () async throws -> UUID) async throws -> UUID {
        if key == self.key, let id, await Self.exists(id, in: store) { return id }
        let new = try await create()
        self.key = key
        self.id = new
        return new
    }

    private static func exists(_ id: UUID, in store: PaletteStore?) async -> Bool {
        guard let store else { return true }
        return await store.list().summaries.contains { $0.id == id }
    }
}
