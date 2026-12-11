import Foundation
import KoppsaWallpaper

/// Audit 1, S11: a wallpaper history step in words, for "Undo …" and "Redo …" in the Edit menu and the toolbar.
/// The step is named by what changed between the recipe before it and the one after.
enum WallpaperStepName {
    static func name(from before: WallpaperRecipe?, to after: WallpaperRecipe) -> String {
        guard let before else { return "Change" }
        if before.form != after.form { return "Change form" }
        if before.name != after.name { return "Rename wallpaper" }
        if before.paletteID != after.paletteID { return "Change palette" }
        if (before.frozen == nil) != (after.frozen == nil) { return after.frozen == nil ? "Follow palette" : "Freeze colours" }
        if before.frozen != after.frozen { return "Edit colours" }
        if before.seed != after.seed { return "Shuffle" }
        if before.tones != after.tones { return "Edit tones" }
        if before.finish != after.finish { return finishName(before.finish, after.finish) }
        if before.formParams != after.formParams { return "Edit \(after.form.title)" }
        return "Change"
    }

    static func finishName(_ a: Finish, _ b: Finish) -> String {
        if a.grainAmount != b.grainAmount || a.grainSize != b.grainSize || a.grainTinted != b.grainTinted { return "Grain" }
        if a.blur != b.blur { return "Blur" }
        if a.falloff != b.falloff { return "Falloff" }
        if a.rotation != b.rotation { return "Rotation" }
        if a.zoom != b.zoom { return "Zoom" }
        if a.blend != b.blend { return "Blend" }
        return "Finish"
    }
}

extension WallpaperEditorModel {
    /// What ⌘Z takes back; nil when there is nothing to undo.
    var undoActionName: String? {
        guard canUndo else { return nil }
        if let start = gestureStart, start != recipe { return WallpaperStepName.name(from: start, to: recipe) }
        guard let parent = history.parent(of: cursor) else { return nil }
        return WallpaperStepName.name(from: parent.recipe, to: history.record(cursor)?.recipe ?? recipe)
    }

    /// What ⇧⌘Z does again; nil when there is nothing to redo.
    var redoActionName: String? {
        guard let next = history.newestChild(of: cursor) else { return nil }
        return WallpaperStepName.name(from: history.record(cursor)?.recipe ?? recipe, to: next.recipe)
    }
}
