import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// Bookmarks as plain paths ("ok:<path>"); anything else cannot be resolved. Counts folder access starts and stops.
final class CountingBookmarks: BookmarkResolver, @unchecked Sendable {
    struct Unresolvable: Error {}
    private let lock = NSLock()
    private var counts = (starts: 0, stops: 0)
    var starts: Int { lock.withLock { counts.starts } }
    var stops: Int { lock.withLock { counts.stops } }

    func makeBookmark(for url: URL) throws -> Data { Data("ok:\(url.path)".utf8) }

    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        let s = String(decoding: data, as: UTF8.self)
        guard s.hasPrefix("ok:") else { throw Unresolvable() }
        return (URL(fileURLWithPath: String(s.dropFirst(3)), isDirectory: true), false)
    }

    func access<T>(_ url: URL, _ body: () throws -> T) rethrows -> T {
        lock.withLock { counts.starts += 1 }
        defer { lock.withLock { counts.stops += 1 } }
        return try body()
    }
}

/// H13b: the colour format control, the destination, Export, the overwrite check (screen 22), done (screen 28), the
/// folder error (screen 35) and Export again, over a temporary store and folder.
@MainActor @Suite(.serialized) struct ExportWriteTests {
    typealias F = OpenPaletteTests

    struct Setup {
        let f: F.Fixture
        let session: PaletteSession
        let bookmarks: CountingBookmarks
        let folder: URL
        var revealed: [[URL]] { box.revealed }
        let box: Box

        final class Box { var revealed = [[URL]](); var chosen: URL? }

        func cleanUp() { f.cleanUp() }
    }

    static func open() async throws -> Setup {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        let folder = f.root.appendingPathComponent("Project", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let bookmarks = CountingBookmarks()
        var env = f.environment
        env.bookmarks = bookmarks
        let session = PaletteSession()
        let box = Setup.Box()
        box.chosen = folder
        session.chooseFolder = { _ in box.chosen }
        session.revealInFinder = { box.revealed.append($0) }
        session.attach(env)
        session.destination = .palette(f.id)
        await session.settled()
        #expect(session.show(.export))
        return Setup(f: f, session: session, bookmarks: bookmarks, folder: folder, box: box)
    }

    static func text(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    @Test func pathsDiffsAndNames() {
        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir!)
        #expect(PaletteSession.displayPath(home + "/Sites/lake") == "~/Sites/lake")
        #expect(PaletteSession.displayPath("/Volumes/Work") == "/Volumes/Work")
        #expect(PaletteSession.diff(old: "a\nb\nc\n", new: "a\nx\nc\ny\n") == "+2 \u{2212}1")
        #expect(PaletteSession.size(6800) == "6.8 KB")
        let taken = [ExportPreset(id: UUID(), name: "Project", formats: [.css])]
        #expect(PaletteSession.presetName(for: URL(fileURLWithPath: "/x/Project"), taken: taken) == "Project 2")
    }

    // MARK: Colour format control

    @Test func theColourFormatControlSetsThePreset() async throws {
        let s = try await Self.open()
        defer { s.cleanUp() }
        #expect(s.session.exportDraft.colorFormat == .both)
        s.session.setExportColorFormat(.hex)
        let model = try #require(s.session.exportScreen)
        #expect(model.options.colorFormat == .hex && !model.contents.contains("@supports"))
        let system = try #require(s.session.document?.tokens)
        #expect(model.contents == (try CSSExporter.export(system, context: s.session.exportContext,
                                                         options: s.session.exportDraft.css, colorFormat: .hex)))
    }

    // MARK: Destination and b) first export, then nothing changed

    @Test func firstExportWritesAndShowsDoneThenNothingChanged() async throws {
        let s = try await Self.open()
        defer { s.cleanUp() }
        var model = try #require(s.session.exportScreen)
        #expect(model.destination == nil && !model.canExport)
        #expect(model.exportTitle == "Export 7 files")
        await s.session.chooseExportDestination()
        model = try #require(s.session.exportScreen)
        #expect(model.destination == PaletteSession.displayPath(s.folder.path) && model.canExport)
        // Choosing a folder with no saved preset saves one, named after the folder.
        let stored = try await s.f.store.load(s.f.id).presets
        #expect(stored.map(\.name) == ["Project"] && stored[0].destinationBookmark == Data("ok:\(s.folder.path)".utf8))
        #expect(s.session.exportPresetID == stored[0].id)

        await s.session.exportNow()
        guard case .done(let done) = s.session.exportFlow else { Issue.record("expected done"); return }
        #expect(done.title == "7 files exported")
        #expect(done.rows.map(\.name) == [CSSExporter.fileName, TailwindExporter.fileName] + DTCGExporter.fileNames
                + [MarkdownExporter.fileName, ExportWriter.presetFileName])
        #expect(done.rows.map(\.kind) == ["CSS", "Tailwind v4", "DTCG primitives", "DTCG light", "DTCG dark", "For AI tools",
                                            "Settings for re-export"])
        #expect(done.subtitle.hasPrefix("Fuji dawn, \(try #require(s.session.document).tokens.semantic.count) tokens, light and dark, in "))
        #expect(done.path == PaletteSession.displayPath(s.folder.path) && done.folder.path == s.folder.path)
        for name in done.rows.map(\.name) {
            #expect(FileManager.default.fileExists(atPath: s.folder.appendingPathComponent(name).path))
        }
        #expect(try Self.text(s.folder.appendingPathComponent(CSSExporter.fileName))
                == (try CSSExporter.export(try #require(s.session.document).tokens, context: s.session.exportContext,
                                           options: s.session.exportDraft.css)))
        let doc = try await s.f.store.load(s.f.id)
        #expect(doc.lastPresetID == stored[0].id && doc.presets[0].lastWritten.count == 7)
        #expect(s.session.document?.lastPresetID == stored[0].id)
        // Show in Finder selects the files written.
        s.session.showExportInFinder()
        #expect(s.box.revealed.last?.map(\.lastPathComponent) == done.rows.map(\.name))
        s.session.closeExportFlow()
        #expect(s.session.exportFlow == nil)

        // Again, nothing changed: nothing written.
        let before = try FileManager.default.attributesOfItem(atPath: s.folder.appendingPathComponent(CSSExporter.fileName).path)
        await s.session.exportNow()
        guard case .done(let again) = s.session.exportFlow else { Issue.record("expected done"); return }
        #expect(again.written.isEmpty && again.title == "0 of 7 files exported")
        #expect(again.rows.allSatisfy { $0.status == .unchanged })
        let after = try FileManager.default.attributesOfItem(atPath: s.folder.appendingPathComponent(CSSExporter.fileName).path)
        #expect(before[.modificationDate] as? Date == after[.modificationDate] as? Date)
    }

    // MARK: c) A hand-edited file

    static func editedSetup() async throws -> (Setup, URL) {
        let s = try await Self.open()
        await s.session.chooseExportDestination()
        await s.session.exportNow()
        s.session.closeExportFlow()
        let css = s.folder.appendingPathComponent(CSSExporter.fileName)
        try Data((try Self.text(css) + "/* mine */\n").utf8).write(to: css)
        await s.session.exportNow()
        return (s, css)
    }

    @Test func aHandEditedFileAsksAndOverwriteReplacesIt() async throws {
        let (s, css) = try await Self.editedSetup()
        defer { s.cleanUp() }
        guard case .conflicts(let dialog) = s.session.exportFlow else { Issue.record("expected the dialog"); return }
        #expect(dialog.title == "1 of 7 files already exist")
        #expect(dialog.subtitle == "In \(PaletteSession.displayPath(s.folder.path)). \(CSSExporter.fileName) was changed since Koppsa last wrote it. "
                + "Overwrite, or save the new version next to it?")
        #expect(dialog.rows.map(\.name) == [CSSExporter.fileName] && dialog.rows[0].diff == "+0 −1")
        #expect(dialog.replaceTitle == "Replace 1 file")
        #expect(try Self.text(css).hasSuffix("/* mine */\n"))   // nothing written yet
        await s.session.resolveExportConflicts(.overwrite)
        guard case .done(let done) = s.session.exportFlow else { Issue.record("expected done"); return }
        #expect(done.written == [CSSExporter.fileName])
        #expect(!(try Self.text(css)).contains("/* mine */"))
    }

    @Test func saveNextToKeepsBoth() async throws {
        let (s, css) = try await Self.editedSetup()
        defer { s.cleanUp() }
        await s.session.resolveExportConflicts(.saveNextTo)
        guard case .done(let done) = s.session.exportFlow else { Issue.record("expected done"); return }
        #expect(done.written == ["koppsa-tokens 2.css"])
        #expect(try Self.text(css).hasSuffix("/* mine */\n"))
        #expect(FileManager.default.fileExists(atPath: s.folder.appendingPathComponent("koppsa-tokens 2.css").path))
        // The edited file is no longer tracked: next time it is a conflict again.
        s.session.closeExportFlow()
        await s.session.exportNow()
        guard case .conflicts = s.session.exportFlow else { Issue.record("expected the dialog"); return }
    }

    @Test func skipLeavesTheFileAndCancelWritesNothing() async throws {
        let (s, css) = try await Self.editedSetup()
        defer { s.cleanUp() }
        await s.session.resolveExportConflicts([CSSExporter.fileName: .skip])
        guard case .done(let done) = s.session.exportFlow else { Issue.record("expected done"); return }
        #expect(done.skipped == [CSSExporter.fileName] && done.written.isEmpty)
        #expect(done.rows.first { $0.name == CSSExporter.fileName }?.status == .skipped)
        #expect(try Self.text(css).hasSuffix("/* mine */\n"))
        // Cancel: nothing is written.
        s.session.closeExportFlow()
        await s.session.exportNow()
        s.session.closeExportFlow()
        #expect(try s.session.exportFlow == nil && Self.text(css).hasSuffix("/* mine */\n"))
    }

    @Test func otherConflictReasonsAndAChangeBeforeTheWrite() async throws {
        let s = try await Self.open()
        defer { s.cleanUp() }
        await s.session.chooseExportDestination()
        // Not Koppsa's: a stranger's colors.md; not tracked: a Koppsa header Koppsa has no record of.
        try Data("# My notes\n".utf8).write(to: s.folder.appendingPathComponent(MarkdownExporter.fileName))
        try Data("/* Generated by Koppsa 0.9. Palette: Old. 2026-01-01. Do not edit by hand. */\n".utf8)
            .write(to: s.folder.appendingPathComponent(TailwindExporter.fileName))
        await s.session.exportNow()
        guard case .conflicts(let dialog) = s.session.exportFlow else { Issue.record("expected the dialog"); return }
        #expect(dialog.title == "2 of 7 files already exist")
        #expect(dialog.subtitle == "In \(PaletteSession.displayPath(s.folder.path)). \(TailwindExporter.fileName) has Koppsa’s header, but Koppsa has "
                + "no record of writing it. \(MarkdownExporter.fileName) was not written by Koppsa. Overwrite, or save the "
                + "new versions next to them?")
        // A file changes between the check and the write: nothing is written.
        try Data("# Changed again\n".utf8).write(to: s.folder.appendingPathComponent(MarkdownExporter.fileName))
        await s.session.resolveExportConflicts(.overwrite)
        #expect(s.session.exportFlow == nil)
        #expect(s.session.exportMessage == ExportError.changedSincePlan.message)
        #expect(!FileManager.default.fileExists(atPath: s.folder.appendingPathComponent(CSSExporter.fileName).path))
    }

    // MARK: d) A missing folder

    @Test func aMissingFolderShowsTheErrorAndChoosingAFolderExports() async throws {
        let s = try await Self.open()
        defer { s.cleanUp() }
        await s.session.chooseExportDestination()
        try FileManager.default.removeItem(at: s.folder)
        await s.session.exportNow()
        guard case .folderError(let error) = s.session.exportFlow else { Issue.record("expected the folder error"); return }
        #expect(error.title == "Koppsa can’t write to this folder")
        #expect(error.subtitle == "Nothing was written. 0 of 7 files.")
        #expect(error.path == PaletteSession.displayPath(s.folder.path))
        let other = s.f.root.appendingPathComponent("Elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        s.box.chosen = other
        await s.session.chooseFolderAndRetry()
        guard case .done(let done) = s.session.exportFlow else { Issue.record("expected done"); return }
        #expect(done.written.count == 7 && done.folder.path == other.path)
        let stored = try await s.f.store.load(s.f.id).presets
        #expect(stored[0].destinationBookmark == Data("ok:\(other.path)".utf8) && stored[0].destinationPath == other.path)
    }

    // MARK: e) Export again

    @Test func exportAgainWritesQuietlyOrOpensTheDialog() async throws {
        let s = try await Self.open()
        defer { s.cleanUp() }
        // No preset yet: opens Export.
        s.session.show(.iterate)
        await s.session.exportAgain()
        #expect(s.session.stage == .export && s.session.exportFlow == nil)
        await s.session.chooseExportDestination()
        await s.session.exportNow()
        s.session.closeExportFlow()
        // A palette change, then ⇧⌘E from Iterate: written without opening Export.
        s.session.show(.iterate)
        let tone = try #require(s.session.shown.tones.first)
        #expect(s.session.apply(.setColor(toneID: tone.id, color: OKLCH(L: 0.5, C: 0.12, h: 30))))
        await s.session.exportAgain()
        #expect(s.session.stage == .iterate && s.session.exportFlow == nil)
        let toast = try #require(s.session.exportToast)
        #expect(toast.written.contains(CSSExporter.fileName))
        #expect(try Self.text(s.folder.appendingPathComponent(CSSExporter.fileName))
                == (try CSSExporter.export(try #require(s.session.document).tokens, context: s.session.exportContext,
                                           options: s.session.exportDraft.css)))
        // With a conflict: Export opens with the dialog.
        let css = s.folder.appendingPathComponent(CSSExporter.fileName)
        try Data((try Self.text(css) + "/* mine */\n").utf8).write(to: css)
        #expect(s.session.apply(.setColor(toneID: tone.id, color: OKLCH(L: 0.6, C: 0.1, h: 60))))
        s.session.show(.iterate)
        await s.session.exportAgain()
        #expect(s.session.stage == .export)
        guard case .conflicts = s.session.exportFlow else { Issue.record("expected the dialog"); return }
        // Disabled with no open palette.
        #expect(s.session.canExportAgain)
        s.session.destination = .start
        await s.session.settled()
        #expect(!s.session.canExportAgain)
    }

    // MARK: f) One folder access per export

    @Test func folderAccessStartsAndStopsOncePerExport() async throws {
        let s = try await Self.open()
        defer { s.cleanUp() }
        await s.session.chooseExportDestination()
        #expect(s.bookmarks.starts == 0)
        await s.session.exportNow()
        #expect(s.bookmarks.starts == 1 && s.bookmarks.stops == 1)
        s.session.closeExportFlow()
        await s.session.exportAgain()
        #expect(s.bookmarks.starts == 2 && s.bookmarks.stops == 2)
    }
}
