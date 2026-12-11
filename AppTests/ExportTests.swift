import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H13a: Export part 1 (screens 21, 63, 64 and 65): formats, options, the live code preview and presets, over a
/// temporary store with Fuji dawn.
@MainActor @Suite(.serialized) struct ExportTests {
    typealias S = SystemizeTests
    typealias F = OpenPaletteTests

    static func open() async throws -> (F.Fixture, PaletteSession) {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        let session = await F.open(f)
        #expect(session.show(.export))
        return (f, session)
    }

    /// Every file each format writes, straight from the exporters, for the session's token system and options.
    static func expected(_ session: PaletteSession, _ format: ExportFormat) throws -> [ExportFile] {
        let system = try S.tokens(session), context = session.exportContext, p = session.exportDraft
        switch format {
        case .css: return [ExportFile(name: CSSExporter.fileName, contents: try CSSExporter.export(system, context: context, options: p.css))]
        case .tailwind:
            return [ExportFile(name: TailwindExporter.fileName,
                               contents: try TailwindExporter.export(system, context: context, options: p.tailwind))]
        case .dtcg: return try DTCGExporter.export(system, context: context, options: p.dtcg)
        case .markdown:
            return [ExportFile(name: MarkdownExporter.fileName,
                               contents: try MarkdownExporter.export(system, context: context, options: p.markdown))]
        }
    }

    // MARK: Stage

    @Test func commandFourOpensExport() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        #expect(session.stage == .export)
        let model = try #require(session.exportScreen)
        // As drawn: all four formats on, CSS shown first.
        #expect(model.rows.map(\.format) == ExportFormat.allCases && model.rows.allSatisfy(\.on))
        #expect(model.rows.map(\.title) == ["CSS custom properties", "Tailwind v4", "Design Tokens JSON", "colors.md"])
        #expect(model.rows.map(\.detail) == ["koppsa-tokens.css", "koppsa-theme.css", "3 files, DTCG 2025.10",
                                             "For Claude Code and other AI tools"])
        #expect(model.format == .css)
        let system = try S.tokens(session)
        #expect(model.summary == "4 formats, 7 files, \(system.semantic.count) tokens")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        #expect(session.exportContext.appVersion == version && session.exportContext.paletteName == "Fuji dawn")
        #expect(session.exportContext.date.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil)
    }

    // MARK: a) The preview is the exporter's output, byte for byte

    @Test func previewEqualsTheExportersForEveryFormatAndFile() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        for format in ExportFormat.allCases {
            session.selectExportFormat(format)
            let files = try Self.expected(session, format)
            let model = try #require(session.exportScreen)
            #expect(model.files == files.map(\.name))
            for file in files {
                session.selectExportFile(file.name)
                let shown = try #require(session.exportScreen)
                #expect(shown.file == file.name)
                #expect(Data(shown.contents.utf8) == Data(file.contents.utf8))
            }
        }
        #expect(try #require(session.exportScreen).files == DTCGExporter.fileNames || session.exportFormat != .dtcg)
        // Copy puts the shown file on the pasteboard.
        let pasteboard = NSPasteboard(name: .init("koppsa-export-\(UUID().uuidString)"))
        session.pasteboard = pasteboard
        session.copyExportFile()
        #expect(pasteboard.string(forType: .string) == session.exportScreen?.contents)
    }

    // MARK: b) Options and palette changes update the preview

    @Test func optionsAndPaletteChangesUpdateThePreview() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let before = try #require(session.exportScreen).contents
        session.setExportDarkSwitch(.system)
        #expect(session.exportDraft.css.darkSwitch == .system && session.exportDraft.tailwind.darkSwitch == .system
                && session.exportDraft.markdown.css.darkSwitch == .system)
        let system = try #require(session.exportScreen).contents
        #expect(try system != before && system == Self.expected(session, .css)[0].contents)
        session.setExportDarkSelector("[data-mode=\"night\"]")
        session.setExportDarkSwitch(.both)
        #expect(try #require(session.exportScreen).contents.contains("[data-mode=\"night\"]"))
        session.setExportOnlyStepsInUse(true)
        #expect(session.exportDraft.css.onlyStepsInUse)
        #expect(try #require(session.exportScreen).contents == (try Self.expected(session, .css))[0].contents)
        // A palette change: the header names the palette, the values follow the tones.
        let tone = try #require(session.shown.tones.first)
        let shown = try #require(session.exportScreen).contents
        #expect(session.apply(.setColor(toneID: tone.id, color: OKLCH(L: 0.5, C: 0.12, h: 30))))
        let changed = try #require(session.exportScreen).contents
        #expect(try changed != shown && changed == Self.expected(session, .css)[0].contents)
        #expect(session.apply(.rename("Lake hours")))
        #expect(try #require(session.exportScreen).contents.contains("Palette: Lake hours."))
    }

    // MARK: c) An invalid prefix or selector shows the error and keeps the last valid preview

    @Test func anInvalidPrefixShowsTheErrorAndKeepsTheLastValidPreview() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let valid = try #require(session.exportScreen).contents
        session.setExportPrefix("Brand Colours")
        var model = try #require(session.exportScreen)
        #expect(model.error == TokenError.invalidPrefix("Brand Colours").message)
        #expect(model.contents == valid)
        session.setExportPrefix("brand")
        model = try #require(session.exportScreen)
        #expect(model.error == nil && model.contents.contains("--brand-color-") && model.contents != valid)
        let branded = model.contents
        session.setExportDarkSelector("[data-theme=\"dark\"")
        model = try #require(session.exportScreen)
        #expect(model.error != nil && model.contents == branded)
        do {
            _ = try CSSExporter.export(try S.tokens(session), context: session.exportContext, options: session.exportDraft.css)
            Issue.record("the selector should be refused")
        } catch let e as TokenError {
            #expect(model.error == e.message)
        }
    }

    // MARK: d) No format checked

    @Test func noFormatCheckedShowsTheHint() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        // Audit 2, I67: with the formats on and no folder yet, the hint says what Export waits for.
        #expect(try #require(session.exportScreen).hint == "Choose a destination folder.")
        for format in ExportFormat.allCases { session.setExportFormat(format, on: false) }
        let model = try #require(session.exportScreen)
        #expect(model.rows.allSatisfy { !$0.on } && session.exportDraft.formats.isEmpty)
        #expect(model.hint == "Choose at least one format.")
        #expect(model.summary == "0 formats, 0 files, \(try S.tokens(session).semantic.count) tokens")
        session.setExportFormat(.markdown, on: true)
        #expect(try #require(session.exportScreen).hint == "Choose a destination folder.")
        #expect(try #require(session.exportScreen).summary.hasPrefix("1 format, 2 files, "))
    }

    // MARK: e) Presets through the store, across a relaunch

    @Test func presetsGoThroughTheStoreAndSurviveARelaunch() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        #expect(session.exportPresetID == nil)
        session.setExportDarkSwitch(.attribute)
        #expect(await session.saveExportPreset("Website tokens") == nil)
        var stored = try await f.store.load(f.id).presets
        #expect(stored.map(\.name) == ["Website tokens"] && stored[0].css.darkSwitch == .attribute)
        #expect(session.exportPresetID == stored[0].id && session.exportScreen?.presetName == "Website tokens")
        // Duplicate names are refused, ignoring case; a name needs 1 to 40 characters.
        #expect(await session.saveExportPreset("website TOKENS") == StoreError.duplicatePresetName("website TOKENS").message)
        #expect(await session.saveExportPreset("   ") == StoreError.invalidPresetName("   ").message)
        #expect(await session.saveExportPreset(String(repeating: "a", count: 41)) != nil)
        // Option changes on a saved preset are stored with it (Website tokens loses DTCG here); a second preset
        // starts from the setup shown.
        session.setExportFormat(.dtcg, on: false)
        #expect(await session.saveExportPreset("App") == nil)
        session.setExportOnlyStepsInUse(true)
        await session.exportSettled()
        stored = try await f.store.load(f.id).presets
        #expect(stored.map(\.name) == ["Website tokens", "App"])
        #expect(stored[1].formats == [.css, .tailwind, .markdown] && stored[1].css.onlyStepsInUse)
        #expect(stored[0].formats == [.css, .tailwind, .markdown] && !stored[0].css.onlyStepsInUse)
        // Switching.
        session.selectExportPreset(stored[0].id)
        #expect(!session.exportDraft.css.onlyStepsInUse && session.exportDraft.css.darkSwitch == .attribute)
        #expect(session.exportScreen?.presets.map(\.name) == ["Website tokens", "App"])
        // Renaming, refused then done.
        #expect(await session.renameExportPreset("app") == StoreError.duplicatePresetName("app").message)
        #expect(await session.renameExportPreset("Site tokens") == nil)
        #expect(try await f.store.load(f.id).presets.map(\.name) == ["Site tokens", "App"])
        // Deleting.
        session.selectExportPreset(stored[1].id)
        #expect(await session.deleteExportPreset() == nil)
        #expect(session.exportPresetID == nil)
        #expect(try await f.store.load(f.id).presets.map(\.name) == ["Site tokens"])
        // A later palette change keeps the presets in palette.json.
        #expect(session.apply(.rename("Lake hours")))
        await session.flush()
        #expect(try await f.store.load(f.id).presets.map(\.name) == ["Site tokens"])

        // Relaunch: a new session on the same store.
        await session.flush()
        session.destination = .start
        await session.settled()
        let again = await F.open(f)
        #expect(again.show(.export))
        #expect(again.exportScreen?.presets.map(\.name) == ["Site tokens"])
        #expect(again.exportPresetID == stored[0].id && again.exportDraft.css.darkSwitch == .attribute)
    }
}
