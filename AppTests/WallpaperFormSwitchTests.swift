import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Doc 10 3: switching form in the editor never loses colours and never changes the palette; each form keeps its own
/// state; a switch is one history step. Runs on the editor's model over a temporary store; no window opens and the
/// desktop picture is never touched.
@MainActor @Suite(.serialized) struct WallpaperFormSwitchTests {
    static let teal = OKLCH(L: 0.62, C: 0.13, h: 190)

    /// The new Mesh with edited colours: a Mix on point 0, a hue shift on point 5, point 10 custom. One step.
    static func editColours(_ editor: WallpaperEditorModel) throws {
        let night = try #require(editor.tones.last)
        editor.apply { r in
            guard case .mesh(var p) = r.formParams else { return }
            p.points[0].tone.mix = .init(night, amount: 0.4)
            p.points[5].tone.hueShift = 30
            p.points[10].tone = p.points[10].tone.customised(teal)
            r.formParams = .mesh(p)
        }
    }

    static func sequence(_ editor: WallpaperEditorModel) throws -> [ToneRef] {
        let table = try ToneTable(recipe: editor.recipe, palette: editor.formPalette)
        return editor.recipe.colourSequence(tones: table).map(\.tone)
    }

    @Test func everySwitchPathKeepsThePaletteAndTheColoursAndUndoesInOneStep() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await WallpaperTests.editing(env)
        let link = editor.recipe.paletteID
        try Self.editColours(editor)
        let mesh = editor.recipe
        let meshColours = try Self.sequence(editor)
        let steps = editor.undoStack.count

        // The form strip.
        editor.switchForm(.radial)
        #expect(editor.recipe.form == .radial && editor.recipe.paletteID == link)
        #expect(editor.recipe.formParams.stops.map(\.tone) == meshColours)
        #expect(editor.undoStack.count == steps + 1)
        let radial = editor.recipe
        // The current form changes nothing (no step).
        editor.switchForm(.radial)
        #expect(editor.recipe == radial && editor.undoStack.count == steps + 1)
        // ⌘]: Conic, round the circle with the same colours.
        editor.stepForm(1)
        #expect(editor.recipe.form == .conic && editor.recipe.paletteID == link)
        #expect(editor.recipe.formParams.stops.map(\.tone) == meshColours)
        // Describe it to Linear (unvisited): the colours come along, then its changes.
        let describe = editor.describe
        describe.describer = WallpaperWordsDescriber()
        describe.markDelay = 0
        describe.open()
        describe.textChanged("a soft sweep")
        await describe.markTask?.value
        describe.submit()
        await describe.settle()
        describe.close()
        #expect(editor.recipe.form == .linear && editor.recipe.paletteID == link)
        #expect(Set(editor.recipe.formParams.stops.map(\.tone)).isSubset(of: Set(meshColours)))
        let described = editor.recipe

        // Back to Mesh by the strip: exactly as it was.
        editor.switchForm(.mesh)
        #expect(editor.recipe.formParams == mesh.formParams && editor.recipe.seed == mesh.seed)
        #expect(Set(editor.recipe.savedForms.map(\.form)) == [.radial, .conic, .linear])

        // Undo walks back through every switch with each form's state; redo returns; nothing is lost.
        editor.undo()
        #expect(editor.recipe == described)
        editor.undo()
        #expect(editor.recipe.form == .conic)
        editor.undo()
        #expect(editor.recipe == radial)
        editor.undo()
        #expect(editor.recipe == mesh)
        for _ in 0..<4 { editor.redo() }
        #expect(editor.recipe.form == .mesh && editor.recipe.formParams == mesh.formParams)
        #expect(editor.recipe.state(of: .radial)?.formParams == radial.formParams)
        #expect(editor.recipe.state(of: .linear)?.formParams == described.formParams)

        // Reset form resets Mesh only.
        editor.resetForm()
        #expect(editor.recipe.formParams != mesh.formParams && editor.recipe.paletteID == link)
        #expect(editor.recipe.state(of: .radial)?.formParams == radial.formParams)
        editor.undo()
        #expect(editor.recipe.formParams == mesh.formParams)

        // Saved: schema 3 with every form's state; the file reads back the same.
        let id = editor.recipe.id
        await editor.flush()
        let entry = try await env.wallpapers.load(id)
        #expect(entry.recipe.schema == 3 && entry.recipe == editor.recipe)
        // The form strip shows a visited form as it was left.
        #expect(editor.stripRecipe(.radial)?.formParams == radial.formParams)
        withExtendedLifetime(model) {}
    }

    @Test func aStripThumbnailOrPreviewNeverRendersForASavedState() throws {
        // The render key leaves the other forms' states out, so a switch elsewhere never starts a render.
        var r = try WallpaperRecipe.makeDefault(form: .mesh, palette: Fixtures.fujiDawn, seed: 1)
        let plain = WallpaperRenderKey(recipe: r, palette: Fixtures.fujiDawn, size: WallpaperSize(width: 32, height: 20))
        r.savedForms = [FormState(formParams: (try WallpaperRecipe.makeDefault(form: .linear, palette: Fixtures.fujiDawn,
                                                                               seed: 1)).formParams, seed: 1)]
        let withSaved = WallpaperRenderKey(recipe: r, palette: Fixtures.fujiDawn, size: WallpaperSize(width: 32, height: 20))
        #expect(plain == withSaved && withSaved.recipe.savedForms.isEmpty)
    }
}
