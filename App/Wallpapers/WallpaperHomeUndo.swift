import Foundation
import KoppsaStore
import KoppsaWallpaper

/// One step of Wallpapers home's history (audit 1, S11).
enum WallpaperHomeStep: Hashable, Sendable {
    /// Into Recently deleted; undo restores it.
    case delete(UUID)
    /// A copy made; undo removes the copy for good (it was only just made), redo makes it again.
    case duplicate(source: UUID, copy: UUID)
    /// A card's rename, freeze, follow or Reset form: the document's recipe and note before and after.
    case edit(UUID, name: String, before: WallpaperDocument?, after: WallpaperDocument)

    var name: String {
        switch self {
        case .delete: "Delete wallpaper"
        case .duplicate: "Duplicate wallpaper"
        case .edit(_, let name, _, _): name
        }
    }
}

extension WallpapersModel {
    var homeUndoName: String? { homeUndo.last?.name }
    var homeRedoName: String? { homeRedo.last?.name }

    /// A new step: redo is gone.
    func recordHome(_ step: WallpaperHomeStep) {
        homeUndo.append(step)
        homeRedo = []
    }

    /// ⌘Z on Wallpapers home. A step whose store call fails goes back on its stack.
    @discardableResult func undoHome() async -> Bool {
        guard let step = homeUndo.popLast() else { return false }
        guard let done = await run(step, undoing: true) else {
            homeUndo.append(step)
            return false
        }
        homeRedo.append(done)
        return true
    }

    /// ⇧⌘Z on Wallpapers home.
    @discardableResult func redoHome() async -> Bool {
        guard let step = homeRedo.popLast() else { return false }
        guard let done = await run(step, undoing: false) else {
            homeRedo.append(step)
            return false
        }
        homeUndo.append(done)
        return true
    }

    /// Undoes or redoes a step; returns the step that takes it back again (ids can change: a duplicate made again
    /// has a new one), nil when the store refused.
    private func run(_ step: WallpaperHomeStep, undoing: Bool) async -> WallpaperHomeStep? {
        do {
            switch step {
            case .delete(let id):
                if undoing {
                    let back = try await WallpaperRestore.restore(id, wallpapers: store, palettes: palettes)
                    selection = back
                    await changed()
                    return .delete(back)
                }
                await closeEditor(of: id)
                await OpenSessions.shared.closeWallpaper(id)
                try await store.delete(id)
                if selection == id { selection = nil }
                await changed()
                return step
            case .duplicate(let source, let copy):
                if undoing {
                    await closeEditor(of: copy)
                    await OpenSessions.shared.closeWallpaper(copy)
                    try await store.delete(copy)
                    try await store.deletePermanently(copy)
                    if selection == copy { selection = source }
                    await changed()
                    return step
                }
                let again = try await store.duplicate(source)
                selection = again.id
                await changed()
                return .duplicate(source: source, copy: again.id)
            case .edit(let id, let name, let before, let after):
                guard let target = undoing ? before : after else { return nil }
                if let editor, editor.recipe.id == id { await closeEditor(of: id) }
                try await store.change(id) { d in
                    d.recipe = target.recipe
                    d.paletteNote = target.paletteNote
                }
                selection = id
                await changed()
                return .edit(id, name: name, before: before, after: after)
            }
        } catch {
            onError("Couldn’t \(undoing ? "undo" : "redo") \(step.name.lowercased())")
            return nil
        }
    }
}
