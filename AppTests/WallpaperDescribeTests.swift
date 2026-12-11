import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// K6 (doc 10 5.6; screens 92 and 93): Describe it in the editor and the suggested names. Logic and source tests
/// only: nothing is put on screen, and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct WallpaperDescribeTests {
    typealias W = WallpaperTests
    static let sentence = "calm foggy morning over the lake, soft and grainy"

    /// A model that answers after `delay` with `fields`.
    struct FakeModel: WallpaperIntentModel {
        var fields = WallpaperModelFields()
        var delay = 0.0
        func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields {
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            return fields
        }
    }

    static func describing(_ env: W.Env) async throws -> (PaletteSession, WallpapersModel, WallpaperEditorModel,
                                                          WallpaperDescribeModel) {
        let (session, model, editor) = try await W.editing(env)
        let d = editor.describe
        d.describer = WallpaperWordsDescriber()
        d.markDelay = 0
        return (session, model, editor, d)
    }

    static func type(_ d: WallpaperDescribeModel, _ text: String) async {
        d.textChanged(text)
        await d.markTask?.value
    }

    // MARK: The field

    @Test func wordsAreMarkedAfterTheKeysPause() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, _, d) = try await Self.describing(env)
        #expect(!d.isOpen)
        d.open()
        #expect(d.isOpen && d.focusRequest == 1)

        // Not before the pause: 150 ms in the app.
        #expect(KMetrics.Wallpaper.describeMarkDelay == 0.15)
        d.markDelay = 5
        d.textChanged("calm")
        #expect(d.marks == nil, "nothing marked while the keys run")
        d.markDelay = 0
        await Self.type(d, Self.sentence)
        let marks = try #require(d.marks)
        #expect(marks.understood == ["calm", "foggy", "morning", "soft", "grainy"])
        #expect(marks.unknown == ["lake"])
        let s = d.summary
        #expect(s.understood == "5 words understood" && s.unknown == ["lake"])
        #expect(WallpaperDescribeModel.list(s.unknown) + WallpaperDescribeModel.unknownTail(1)
                == "lake is not in the vocabulary, ignored")
        #expect(WallpaperDescribeModel.scope == "Changes form, layout and finish. The palette stays.")

        // The field's colours: understood words primary with a dotted underline, the unknown greyed, the rest plain.
        let attrs = WallpaperDescribeTextField.attributes(marks, text: Self.sentence)
        #expect(attrs.count == 6)
        let lake = (Self.sentence as NSString).range(of: "lake")
        let lakeAttrs = try #require(attrs.first { $0.0 == lake }?.1)
        #expect((lakeAttrs[.foregroundColor] as? NSColor) == KColor.textSecondaryToken.nsColor)
        #expect(lakeAttrs[.underlineStyle] == nil)
        let calm = try #require(attrs.first { $0.0 == NSRange(location: 0, length: 4) }?.1)
        #expect((calm[.underlineStyle] as? Int) == NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue)
        #expect(!attrs.contains { $0.0 == (Self.sentence as NSString).range(of: "over") }, "stop words stay plain")
        // A stale marking (the text moved on) colours nothing.
        #expect(WallpaperDescribeTextField.attributes(marks, text: "calm").isEmpty)
    }

    @Test func returnAppliesOneUndoStepAndShowsWhatChanged() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor, d) = try await Self.describing(env)
        let before = editor.recipe
        let steps = editor.undoStack.count
        d.open()
        await Self.type(d, Self.sentence)
        d.submit()
        await d.settle()
        let applied = try #require(d.applied)
        #expect(editor.undoStack.count == steps + 1, "one step")
        #expect(editor.recipe.form == .mesh, "no form word: the form stays")
        #expect(editor.recipe.finish.grainAmount == 0.3 && editor.recipe.finish.blend == .soft)
        #expect(editor.recipe.paletteID == before.paletteID && editor.recipe.name == before.name, "never renames")
        #expect(applied.form == "Mesh" && applied.paletteName == editor.paletteName)
        #expect(applied.changes.contains("softness 0.85") && applied.changes.contains("grain 0.30 medium"))
        #expect(d.text == Self.sentence, "the text is kept")

        // Undo (⌘Z) takes the one step back and collapses the row.
        d.undo()
        #expect(editor.recipe == before && !d.isOpen && d.applied == nil)
    }

    @Test func anyOtherEditOrEscCollapsesTheAppliedRow() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor, d) = try await Self.describing(env)
        d.open()
        await Self.type(d, "waves")
        d.submit()
        await d.settle()
        #expect(d.applied != nil && editor.recipe.form == .bands, "a form word switches the form")
        editor.shuffle()
        #expect(!d.isOpen && d.applied == nil, "another edit collapses it to the pill")

        d.open()
        d.submit()
        await d.settle()
        #expect(d.applied != nil)
        d.close()
        #expect(!d.isOpen && d.applied == nil, "Esc")
        // Typing again after an applied change goes back to the typing state.
        d.open()
        d.submit()
        await d.settle()
        await Self.type(d, "waves and grain")
        #expect(d.applied == nil && d.isOpen)
    }

    @Test func nothingUnderstoodChangesNothing() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor, d) = try await Self.describing(env)
        let before = editor.recipe
        let steps = editor.undoStack.count
        d.open()
        await Self.type(d, "the lake by the pier")
        #expect(d.summary.understood == nil, "the line shows the hint")
        d.submit()
        await d.settle()
        #expect(d.nothingUnderstood && d.applied == nil)
        #expect(editor.recipe == before && editor.undoStack.count == steps)
        #expect(WallpaperDescribeModel.hint == "Try words about mood, texture or shape, like calm, grainy or waves")
    }

    @Test func theEngineLabelAndTheModelPath() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor, d) = try await Self.describing(env)
        #expect(d.engineLabel == "Built-in words")
        let night = try #require(IntentTone.of(ToneTable(recipe: editor.recipe, palette: editor.palette)).first)
        d.describer = WallpaperHybridDescriber(model: FakeModel(fields: WallpaperModelFields(form: "aurora",
                                                                                              groundTone: night.name)))
        #expect(d.engineLabel == "On-device model")
        d.open()
        await Self.type(d, Self.sentence)
        d.submit()
        #expect(d.running, "the quiet progress state")
        await d.settle()
        #expect(!d.running && editor.recipe.form == .aurora)
        #expect(d.applied?.changes.contains("\(night.name) as ground") == true)

        // A model that is too slow: the built-in words, silently.
        d.close()
        d.describer = WallpaperHybridDescriber(model: FakeModel(fields: WallpaperModelFields(form: "rings"), delay: 5),
                                               timeout: 0.1)
        d.open()
        await Self.type(d, "grainy")
        d.submit()
        await d.settle()
        #expect(editor.recipe.form == .aurora && d.applied != nil)
        // The app's choice follows the hidden setting.
        #expect(WallpaperDescribers.preferred(forceKeyword: true).engine == .words)
    }

    // MARK: ⌘J

    @Test func commandJOpensAndClosesTheField() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (session, model, editor, d) = try await Self.describing(env)
        #expect(Shortcuts.keys(.describeWallpaper) == KeyCombo("j", .command))
        #expect(KoppsaMenus.view.items.contains { $0.command == .describeWallpaper && $0.title == "Describe it" })
        #expect(ShortcutSheet.columns.flatMap { $0 }.first { $0.title == "Wallpapers" }?.rows
            .contains { $0.title == "Describe it" } == true)
        #expect(CommandPaletteModel.title(of: .describeWallpaper) == "Describe it")
        #expect(CommandPaletteSources(session: session).actions.contains { $0.command == .describeWallpaper })
        let state = CommandState(session: session)
        #expect(state.isEnabled(.describeWallpaper))
        CommandRouter.perform(.describeWallpaper, session: session)
        #expect(d.isOpen)
        CommandRouter.perform(.describeWallpaper, session: session)
        #expect(!d.isOpen)
        // Off away from the editor, saying why.
        let home = PaletteSession()
        home.wallpapersModel = model
        home.destination = .wallpapers
        #expect(CommandState(session: home).reason(.describeWallpaper) == "Open a wallpaper first")
        withExtendedLifetime(editor) {}
    }

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func thePillAndTheRowAreInTheEditor() throws {
        let view = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(view.contains("fromButton(compact: compact)\n                if !editor.describe.isOpen { WallpaperDescribePill"))
        #expect(view.contains("if editor.describe.isOpen {\n                WallpaperDescribeRow(describe: editor.describe)"))
        let row = try Self.source("App/Wallpapers/WallpaperDescribeView.swift")
        // The pill drops to its sparkle at the minimum window (87); the sparkle is text.secondary in light (88).
        #expect(view.contains("WallpaperDescribePill(describe: editor.describe, iconOnly: compact)"))
        #expect(row.contains("if !iconOnly {") && row.contains(".help(iconOnly ? \"Describe it (⌘J)\""))
        for part in ["Icon(.sparkles, size: M.describeIcon).foregroundStyle(KColor.wallpaperDescribeSparkle)",
                     "Icon(.sparkles, size: M.fromChevron).foregroundStyle(KColor.wallpaperDescribeSparkle)", "Text(\"↵\")",
                     "Icon(.check, size: M.describeCheck).foregroundStyle(KColor.statusOk)",
                     "\"Palette unchanged: \\(applied.paletteName)\"", "Text(\"⌘Z\")", "Text(\"⌘J\")",
                     ".opacity(M.describeBorderOpacity)", "KColor.swatchStroke"] {
            #expect(row.contains(part), "\(part)")
        }
    }

    // MARK: Names

    @Test func newWallpapersAreNamedByTheRuleAndNumbered() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let id = try await W.palette(env)
        let model = env.model()
        let doc = try await env.palettes.load(id)
        let word = WallpaperNames.rule(palette: doc.name, form: .mesh)
        let a = try #require(await model.create(form: .mesh, from: .yours(id)))
        let b = try #require(await model.create(form: .mesh, from: .yours(id)))
        let c = try #require(await model.create(form: .flow, from: .yours(id)))
        let names = await env.wallpapers.list().entries.reduce(into: [UUID: String]()) { $0[$1.id] = $1.recipe.name }
        #expect(names[a] == word && names[b] == "\(word) 2")
        #expect(names[c] == WallpaperNames.rule(palette: doc.name, form: .flow))
        #expect(word.hasSuffix(" fabric") && word.first?.isUppercase == true)
    }

    struct FakeNamer: WallpaperNamer {
        var name = "night haze"
        var delay = 0.0
        func name(palette: String, form: WallpaperForm, tones: [String]) async throws -> String {
            if delay > 0 { try await Task.sleep(for: .seconds(delay)) }
            return name
        }
    }

    @Test func aModelNameReplacesTheRuleOnlyInTimeAndBeforeARename() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let id = try await W.palette(env)
        let model = env.model()
        func name(_ w: UUID) async -> String? { await env.wallpapers.list().entries.first { $0.id == w }?.recipe.name }

        // In time: replaces the rule's name.
        model.namer = FakeNamer()
        let a = try #require(await model.create(form: .aurora, from: .yours(id)))
        await model.naming?.value
        #expect(await name(a) == "Night haze")

        // Too late (past 1 s): the rule's name stays.
        model.namer = FakeNamer(name: "quiet tide", delay: 3)
        model.nameDeadline = 0.2
        let b = try #require(await model.create(form: .mesh, from: .yours(id)))
        let rule = await name(b)
        await model.naming?.value
        #expect(await name(b) == rule && rule?.hasSuffix(" fabric") == true)

        // Renamed before the model answered: the user's name stays.
        model.namer = FakeNamer(name: "quiet tide", delay: 0.3)
        model.nameDeadline = WallpaperNames.modelDeadline
        let c = try #require(await model.create(form: .mesh, from: .yours(id)))
        await model.rename(c, to: "Mine")
        await model.naming?.value
        #expect(await name(c) == "Mine")

        // A blocked or malformed name is refused.
        model.namer = FakeNamer(name: "blood moon")
        let d = try #require(await model.create(form: .rings, from: .yours(id)))
        await model.naming?.value
        #expect(await name(d)?.hasSuffix(" ripple") == true)
        #expect(WallpaperNames.modelDeadline == 1)
    }

    @Test func anOpenEditorTakesTheModelNameAsAStep() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor) = try await W.editing(env)
        let id = try await W.palette(env)
        model.namer = FakeNamer(delay: 0.2)
        let w = try #require(await model.create(form: .dots, from: .yours(id)))
        await model.show(w, display: WallpaperDisplay.drawn)
        let opened = try #require(model.editor)
        #expect(opened.recipe.id == w && opened.recipe.name.hasSuffix(" field"))
        await model.naming?.value
        #expect(opened.recipe.name == "Night haze")
        opened.undo()
        #expect(opened.recipe.name.hasSuffix(" field"), "⌘Z gives the rule’s name back")
        withExtendedLifetime(editor) {}
    }
}
