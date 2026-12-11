import AppKit
import Foundation
import ImageIO
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import Testing
import UniformTypeIdentifiers
@testable import Koppsa

/// Curator mode (doc 04 9 and 10, doc 06 4.12, doc 08 9.1, screen 29): the hidden setting, the repo folder, the
/// intake queue with the editor, the dashboard inspector, the collections editor and the header. Every repo folder
/// and drafts folder is a temporary one and every setting lives in its own UserDefaults suite.
@MainActor @Suite(.serialized) struct CuratorTests {
    typealias F = OpenPaletteTests

    /// A UserDefaults suite of its own, removed by `cleanUp`.
    struct Defaults {
        let name = "koppsa-curator-\(UUID().uuidString)"
        var store: UserDefaults { UserDefaults(suiteName: name)! }
        func cleanUp() { UserDefaults().removePersistentDomain(forName: name) }
    }

    /// Temporary folders for one test: the repo checkout, the drafts folder, and an images folder.
    struct World {
        let defaults = Defaults()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-curator-\(UUID().uuidString)")
        var repo: URL { root.appendingPathComponent("repo") }
        var drafts: URL { root.appendingPathComponent("drafts") }
        var images: URL { root.appendingPathComponent("images") }

        @MainActor func service() -> CuratorService {
            CuratorService(defaults: defaults.store, draftsFolder: drafts)
        }

        func cleanUp() {
            defaults.cleanUp()
            try? FileManager.default.removeItem(at: root)
        }
    }

    static let olive = PaletteFile(id: "kp-0005", name: "Olive grove", tones: [
        FileTone(oklch: [0.9567, 0.0147, 98.29], weight: 0.2),
        FileTone(oklch: [0.8331, 0.0525, 101.39], weight: 0.2),
        FileTone(oklch: [0.6240, 0.0801, 104.22], weight: 0.2, accent: true),
        FileTone(oklch: [0.4349, 0.0601, 104.91], weight: 0.2),
        FileTone(oklch: [0.2317, 0.0249, 104.68], weight: 0.2),
    ], tags: FileTags(mood: ["earthy", "warm"], season: ["autumn"]), lens: [:],
       source: FileSource(kind: .original, note: ""), curator: "visar", added: "2026-12-01", revision: 1)

    /// A repo checkout: library/palettes with kp-0005, library/retired with kp-0009, VERSION 0.1 (as the repo has it), collections.json,
    /// and the three topic data files copied from the app's resources.
    static func makeRepo(_ root: URL, palettes: Bool = true) throws {
        let library = root.appendingPathComponent("library")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        guard palettes else { return }
        try FileManager.default.createDirectory(at: library.appendingPathComponent("palettes"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: library.appendingPathComponent("retired"), withIntermediateDirectories: true)
        for name in ["vocabulary", "industries", "naming"] {
            let url = try #require(Bundle.main.url(forResource: name, withExtension: "json"))
            try FileManager.default.copyItem(at: url, to: library.appendingPathComponent("\(name).json"))
        }
        try PaletteFileWriter.encode(olive).write(to: library.appendingPathComponent("palettes/kp-0005.json"))
        try Data(#"{ "id": "kp-0009", "reason": "test" }"#.utf8)
            .write(to: library.appendingPathComponent("retired/kp-0009.json"))
        try Data("0.1\n".utf8).write(to: library.appendingPathComponent("VERSION"))
        try CollectionsWriter.encode([KoppsaLibrary.Collection(id: "starting-points", title: "Starting points",
                                                               description: "One palette.", palettes: ["kp-0005"],
                                                               cover: "kp-0005")])
            .write(to: library.appendingPathComponent("collections.json"))
    }

    /// A curator service on a fresh repo, with the mode on.
    static func ready(_ w: World) throws -> CuratorService {
        try makeRepo(w.repo)
        w.defaults.store.set(true, forKey: CuratorService.modeKey)
        let service = w.service()
        #expect(service.setRepo(w.repo) == .ok)
        return service
    }

    /// Fuji dawn's tones at equal weights: its own smallest tone (2%) is below the library's 3% (h2).
    static func evenFuji(_ name: String = "Fuji dawn") throws -> Palette {
        try Palette(name: name, tones: Fixtures.fujiDawn.tones.map { Tone(color: $0.color, weight: 1) }, source: .manual)
    }

    /// A draft that passes every hard rule once tagged.
    static func tagged(_ service: CuratorService, _ name: String) throws -> CuratorDraft {
        let draft = service.add(palette: try evenFuji(name), name: name)
        let editor = try #require(service.editor(for: draft.id))
        editor.addTag(.mood, "calm")
        editor.addTag(.mood, "cool")
        editor.addTag(.light, "dawn")
        return try #require(service.draft(draft.id))
    }

    /// Writes a 60 x 40 PNG in three colour bands.
    static func writeImage(_ url: URL, colours: [(CGFloat, CGFloat, CGFloat)]) throws {
        let ctx = try #require(CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for (i, c) in colours.enumerated() {
            ctx.setFillColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
            ctx.fill(CGRect(x: CGFloat(i) * 20, y: 0, width: 20, height: 40))
        }
        let image = try #require(ctx.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        #expect(CGImageDestinationFinalize(dest))
    }

    /// Every file under a folder, as relative paths.
    static func files(under root: URL) -> [String] {
        guard let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        return e.compactMap { ($0 as? URL) }.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .map { String($0.standardizedFileURL.path.dropFirst(root.standardizedFileURL.path.count + 1)) }.sorted()
    }

    // MARK: Off by default: no Curate group, no curator menu items

    @Test func curatorModeIsOffByDefaultAndHidden() {
        let w = World()
        defer { w.cleanUp() }
        let service = w.service()
        #expect(!service.isOn)
        #expect(SidebarItem.curate(on: service.isOn).isEmpty)
        #expect(KoppsaCommands.curatorItems(curatorOn: service.isOn).isEmpty)
        #expect(!KoppsaCommands.curatorItems(curatorOn: true).contains { $0.lowercased().contains("curator mode") })

        w.defaults.store.set(true, forKey: CuratorService.modeKey)
        #expect(service.isOn)
        #expect(SidebarItem.curate(on: service.isOn) == [.paletteEditor, .collectionsEditor])
        #expect(SidebarItem.paletteEditor.title == "Palette editor")
        #expect(SidebarItem.collectionsEditor.title == "Collections editor")
        #expect(SidebarItem.paletteEditor.destination == .curator)
        #expect(SidebarItem.collectionsEditor.destination == .collections)
        #expect(KoppsaCommands.curatorItems(curatorOn: service.isOn) == ["Send to curator"])
        #expect(!SidebarItem.views.contains(.paletteEditor) && !SidebarItem.doors.contains(.paletteEditor))
        #expect(Destination(storageValue: Destination.curator.storageValue) == .curator)
        #expect(Destination(storageValue: Destination.collections.storageValue) == .collections)
    }

    // MARK: Repo folder check

    @Test func aFolderWithoutLibraryPalettesIsRefused() throws {
        let w = World()
        defer { w.cleanUp() }
        let bare = w.root.appendingPathComponent("bare")
        try Self.makeRepo(bare, palettes: false)
        #expect(CuratorService.check(bare) == .missingPalettes)
        let service = w.service()
        #expect(service.setRepo(bare) == .missingPalettes)
        #expect(service.repo == nil)
        #expect(CuratorService.missingPalettesMessage == "The folder needs library/palettes.")
        try Data().write(to: bare.appendingPathComponent("library/palettes"))
        #expect(CuratorService.check(bare) == .missingPalettes)

        try Self.makeRepo(w.repo)
        #expect(service.setRepo(w.repo) == .ok)
        #expect(service.repo?.standardizedFileURL == w.repo.standardizedFileURL)
        #expect(service.libraryVersion == "0.1")
        #expect(service.pillTitle == "Library 0.1 in progress")
    }

    /// H12a a): the pill shows library/VERSION of the chosen repo, read again on reload, never a fixed number.
    @Test func pillShowsTheRepoVersionFile() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        #expect(service.pillTitle == "Library 0.1 in progress")
        try Data("0.2\n".utf8).write(to: w.repo.appendingPathComponent("library/VERSION"))
        service.reloadLibrary()
        #expect(service.libraryVersion == "0.2")
        #expect(service.pillTitle == "Library 0.2 in progress")
        #expect(!service.pillTitle.contains("1.5"))
    }

    @Test func nextIDCountsRetiredIDs() throws {
        let files = ["kp-0005.json": Self.olive]
        #expect(CuratorService.nextID(palettes: files, retiredIDs: ["kp-0009"]) == "kp-0010")
        #expect(CuratorService.nextID(palettes: files, retiredIDs: []) == "kp-0006")
        #expect(CuratorService.nextID(palettes: [:], retiredIDs: []) == "kp-0001")
    }

    // MARK: Send to curator

    @Test func sendToCuratorAddsTheOpenPaletteToTheQueue() async throws {
        let w = World()
        defer { w.cleanUp() }
        try Self.makeRepo(w.repo)
        let service = w.service()
        #expect(service.setRepo(w.repo) == .ok)
        let f = try await MissingSplitTests.fixture(try Self.evenFuji(), name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(!session.sendToCurator(service))
        #expect(service.drafts.isEmpty)
        w.defaults.store.set(true, forKey: CuratorService.modeKey)
        #expect(session.sendToCurator(service))
        #expect(session.destination == .curator)
        #expect(service.drafts.count == 1)
        let draft = try #require(service.drafts.first)
        #expect(draft.name == "Fuji dawn" && draft.documentID == f.id)
        #expect(service.selectedID == draft.id)
        // Sending it again updates the same draft.
        session.destination = .palette(f.id)
        await session.settled()
        #expect(session.sendToCurator(service))
        #expect(service.drafts.count == 1)
    }

    // MARK: Accept, Reject, Skip (d)

    @Test func acceptWritesAValidFileAndMovesOn() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let a = try Self.tagged(service, "Fuji dawn")
        let b = try Self.tagged(service, "Lake hours")
        service.select(a.id)
        #expect(service.queueID(of: a) == "kp-0010" && service.queueID(of: b) == "kp-0011")
        let editor = try #require(service.editor)
        #expect(editor.canAccept, "\(editor.hardFailures.map(\.value))")
        let url = try #require(try service.accept(today: "2026-12-07"))
        #expect(url.lastPathComponent == "kp-0010.json")
        #expect(service.drafts.map(\.id) == [b.id])
        #expect(service.selectedID == b.id)
        // The next draft takes the next id.
        #expect(service.queueID(of: try #require(service.draft(b.id))) == "kp-0011")

        let folder = try LibraryFolder.load(root: w.repo)
        let written = try #require(folder.palettes["kp-0010.json"])
        #expect(written.id == "kp-0010" && written.name == "Fuji dawn" && written.curator == "visar")
        #expect(written.added == "2026-12-07" && written.revision == 1)
        #expect(written.tags.mood == ["calm", "cool"] && written.tags.light == ["dawn"])
        #expect(written.tones.filter { $0.accent == true }.count == 1)
        let issues = LibraryValidator.validate(library: folder.palettes, retiredIDs: folder.retiredIDs,
                                               collections: folder.collections, data: folder.data)
        #expect(issues.filter { !$0.isWarning }.isEmpty, "\(issues.map(\.message))")
        #expect(try Data(contentsOf: url) == PaletteFileWriter.encode(written))
    }

    @Test func acceptIsImpossibleWithAHardFailure() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let draft = service.add(palette: try Self.evenFuji(), name: "Fuji dawn")
        let editor = try #require(service.editor(for: draft.id))
        editor.addTag(.mood, "calm")
        editor.addTag(.light, "dawn")
        #expect(!editor.canAccept)
        #expect(service.state(of: try #require(service.draft(draft.id))) == .notReady)
        #expect(editor.checklist.contains { $0.rule == .h5Tags && $0.state == .fail })
        #expect(try service.accept(today: "2026-12-07") == nil)
        #expect(Self.files(under: w.repo.appendingPathComponent("library/palettes")) == ["kp-0005.json"])
        editor.addTag(.mood, "cool")
        #expect(editor.canAccept)
        editor.name = "olive GROVE"
        #expect(!editor.canAccept)
        #expect(editor.checklist.contains { $0.rule == .h7Name && $0.state == .fail })
        #expect(editor.checklist.map(\.rule) == [.h1Schema, .h2Tones, .h3Gamut, .h4Distinct, .h5Tags, .h6Lens, .h7Name,
                                                 .h8Source, .w1NearDuplicate, .w2TagDisagreement, .w3NotUIReady, .w4Crowded])
        editor.name = "Fuji dawn"
        editor.sourceKind = .historical
        #expect(!editor.canAccept)
        editor.sourceNote = "Hokusai, 1830"
        #expect(editor.canAccept)
    }

    @Test func checklistEqualsTheFullValidatorForTheDraft() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let draft = try Self.tagged(service, "Olive copy")
        let editor = try #require(service.editor(for: draft.id))
        let file = editor.file(added: CuratorEditor.today())
        let library = try #require(service.library)
        var all = library.palettes
        all[editor.fileName] = file
        let full = LibraryValidator.validate(library: all, retiredIDs: library.retiredIDs, collections: [],
                                             data: library.data).filter { $0.file == editor.fileName }
        #expect(editor.issues == full)
    }

    @Test func rejectRemovesAndSkipKeeps() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let a = service.add(palette: try Self.evenFuji("One"), name: "One")
        let b = service.add(palette: try Self.evenFuji("Two"), name: "Two")
        let c = service.add(palette: try Self.evenFuji("Three"), name: "Three")
        service.select(a.id)
        service.skip()
        #expect(service.selectedID == b.id && service.drafts.count == 3)
        service.reject()
        #expect(service.drafts.map(\.id) == [a.id, c.id])
        #expect(service.selectedID == c.id)
        // Skip at the end goes round to the first.
        service.skip()
        #expect(service.selectedID == a.id)
        // Arrow keys move through the queue.
        service.moveSelection(by: 1)
        #expect(service.selectedID == c.id)
        service.moveSelection(by: 1)
        #expect(service.selectedID == c.id)
        service.moveSelection(by: -1)
        #expect(service.selectedID == a.id)
        // Nothing was written to the repo.
        #expect(Self.files(under: w.repo.appendingPathComponent("library/palettes")) == ["kp-0005.json"])
        #expect(CuratorKey.action(key: .return, modifiers: []) == .accept)
        #expect(CuratorKey.action(key: .return, modifiers: [.command]) == .accept)
        #expect(CuratorKey.action(key: .delete, modifiers: []) == .reject)
        #expect(CuratorKey.action(key: .tab, modifiers: []) == .nextSuggestion)
        #expect(CuratorKey.action(key: .space, modifiers: []) == .toggleSuggestion)
        #expect(CuratorKey.action(key: .downArrow, modifiers: []) == .next)
        #expect(CuratorKey.action(key: .upArrow, modifiers: []) == .previous)
    }

    @Test func queueStatesAndReadyCount() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        _ = service.add(palette: try Self.evenFuji("Raw"), name: "Raw")
        let ready = try Self.tagged(service, "Fuji dawn")
        #expect(service.state(of: try #require(service.draft(ready.id))) != .notReady)
        #expect(service.readyCount == 1)
        #expect(service.queueTitle == "1 ready of 2")
    }

    // MARK: Import (c)

    @Test func importingAFolderOfThreeImagesGivesThreeDraftsAndCopiesNothing() async throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        try FileManager.default.createDirectory(at: w.images, withIntermediateDirectories: true)
        try Self.writeImage(w.images.appendingPathComponent("harbour.png"), colours: [(0.9, 0.95, 1), (0.2, 0.4, 0.6), (0.05, 0.1, 0.15)])
        try Self.writeImage(w.images.appendingPathComponent("desert.png"), colours: [(0.95, 0.9, 0.8), (0.8, 0.5, 0.2), (0.3, 0.15, 0.05)])
        try Self.writeImage(w.images.appendingPathComponent("forest.png"), colours: [(0.85, 0.95, 0.8), (0.2, 0.5, 0.2), (0.05, 0.15, 0.05)])
        try Data("not an image".utf8).write(to: w.images.appendingPathComponent("notes.txt"))
        let repoBefore = Self.files(under: w.repo)
        let imagesBefore = Self.files(under: w.images)

        let added = await service.importImages([w.images])
        #expect(added == 3)
        #expect(service.drafts.count == 3)
        #expect(Set(service.drafts.map(\.name)) == ["harbour", "desert", "forest"])
        #expect(service.drafts.allSatisfy { !$0.palette.tones.isEmpty })

        // No image anywhere but where it was; the drafts folder holds one JSON per draft.
        #expect(Self.files(under: w.repo) == repoBefore)
        #expect(Self.files(under: w.images) == imagesBefore)
        let draftFiles = Self.files(under: w.drafts)
        #expect(draftFiles.count == 3 && draftFiles.allSatisfy { $0.hasSuffix(".json") })

        // A relaunch reads them back, in the same order.
        let again = w.service()
        #expect(again.drafts == service.drafts)
    }

    // MARK: Suggestions

    @Test func suggestionsMarkWeakOnesAndToggle() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let draft = service.add(palette: try Self.evenFuji(), name: "Fuji dawn")
        let editor = try #require(service.editor(for: draft.id))
        let data = try #require(service.library).data
        let expected = TagSuggestions.suggest(for: draft.palette.displayed, data: data)
        #expect(editor.suggestions == expected)
        let chips = editor.rows.flatMap(\.chips)
        for s in expected {
            let chip = try #require(chips.first { $0.facet == s.facet && $0.id == s.id })
            #expect(chip.weak == s.weak)
            #expect(!chip.selected)
        }
        #expect(editor.focusedSuggestion == nil)
        editor.nextSuggestion()
        #expect(editor.focusedSuggestion == expected.first)
        editor.toggleFocusedSuggestion()
        let first = expected[0]
        #expect(editor.tags(first.facet).contains(first.id))
        editor.toggleFocusedSuggestion()
        #expect(!editor.tags(first.facet).contains(first.id))
        for _ in expected.indices { editor.nextSuggestion() }
        #expect(editor.focusedSuggestion == expected.first, "Tab wraps round")
        if let industry = expected.first(where: { $0.facet == .industry }) {
            editor.toggle(industry)
            #expect(editor.lens[industry.id] == industry.lens)
            editor.toggle(industry)
            #expect(editor.lens[industry.id] == nil)
        }
        editor.addTag(.industry, "coffee")
        #expect(editor.lens["coffee"] == .fit)
        editor.setLens("coffee", .standOut)
        #expect(editor.lens["coffee"] == .standOut)
        #expect(!editor.checklist.contains { $0.rule == .h6Lens && $0.state == .fail })
        // Edits persist with the draft.
        #expect(w.service().draft(draft.id)?.lens["coffee"] == .standOut)
    }

    // MARK: Dashboard (e)

    @Test func dashboardGapsEqualLibraryReport() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let folder = try LibraryFolder.load(root: w.repo)
        let entries = try folder.palettes.values.map { try LibraryEntry(file: $0, naming: folder.data.naming) }
        let report = try LibraryReport.make(entries: entries, data: folder.data)
        let dashboard = try #require(service.dashboard)
        #expect(dashboard.report == report)
        #expect(dashboard.gaps == report.gaps)

        // Coverage after this batch counts the ready drafts too.
        let draft = try Self.tagged(service, "Fuji dawn")
        let after = try #require(service.dashboard)
        let calm = try #require(after.coverage(.mood).first { $0.word == "calm" })
        #expect(calm.count == 1)
        #expect(calm.want == LibraryReport.scaled(LibraryReport.wordMinimum, n: 2))

        // A coverage word filters the queue.
        _ = service.add(palette: try Self.evenFuji("Other"), name: "Other")
        service.toggleFilter(.mood, "calm")
        #expect(service.visibleDrafts.map(\.id) == [draft.id])
        service.toggleFilter(.mood, "calm")
        #expect(service.visibleDrafts.count == 2)
    }

    @Test func nearDuplicateCardNamesTheClosestPalette() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let copy = try Self.olive.palette()
        let draft = service.add(palette: copy, name: "Olive copy")
        service.select(draft.id)
        let near = try #require(service.dashboard?.nearDuplicate)
        #expect(near.id == "kp-0005" && near.name == "Olive grove")
        #expect(near.distance < 0.04)
        #expect(near.text.hasPrefix("Olive copy sits "))
        #expect(near.text.hasSuffix(" from Olive grove, kp-0005. Below 0.04 the library counts them as one."))
    }

    // MARK: Collections (f)

    @Test func collectionsEditorRoundTripsAndValidates() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        let collections = try #require(service.collectionsEditor())
        #expect(collections.collections.map(\.id) == ["starting-points"])
        let id = collections.create(title: "Lake hours")
        #expect(id == "lake-hours")
        collections.rename(id, title: "Lake mornings")
        collections.setDescription(id, "Quiet water.")
        collections.add("kp-0005", to: id)
        collections.setCover(id, "kp-0005")
        collections.move(id, by: -1)
        #expect(collections.collections.map(\.id) == ["lake-hours", "starting-points"])
        #expect(collections.issues.isEmpty)
        try collections.save()

        let url = w.repo.appendingPathComponent("library/collections.json")
        let bytes = try Data(contentsOf: url)
        let decoded = try JSONDecoder().decode([KoppsaLibrary.Collection].self, from: bytes)
        #expect(decoded == collections.collections)
        #expect(CollectionsWriter.encode(decoded) == bytes)
        let folder = try LibraryFolder.load(root: w.repo)
        #expect(LibraryValidator.validate(library: folder.palettes, retiredIDs: folder.retiredIDs,
                                          collections: folder.collections, data: folder.data)
            .filter { $0.rule == .collection }.isEmpty)
        // A cover outside the collection fails the collection rule and is not saved.
        collections.remove("kp-0005", from: id)
        #expect(!collections.issues.isEmpty)
        #expect(throws: (any Error).self) { try collections.save() }
        #expect(try Data(contentsOf: url) == bytes)
    }

    // MARK: Publish batch (g)

    /// Group 5 (B104): Publish batch accepts every ready draft under its shown id, then checks the library; nothing
    /// outside library/palettes changes.
    @Test func publishBatchWritesTheReadyDraftsAndChecksTheLibrary() throws {
        let w = World()
        defer { w.cleanUp() }
        let service = try Self.ready(w)
        // A file beside library/ that must never be touched.
        try Data("keep".utf8).write(to: w.repo.appendingPathComponent("README.md"))
        let ready = try Self.tagged(service, "Fuji dawn")
        let notReady = service.add(palette: try Self.evenFuji("Lake hours"), name: "Lake hours")
        #expect(ready.paletteID == "kp-0010" && notReady.paletteID == "kp-0011")
        let result = try service.publishBatch(today: "2026-12-08")
        #expect(result.written == ["kp-0010"])
        #expect(result.palettes == 2 && result.problems == 0)
        #expect(result.message.hasPrefix("Wrote 1 palette: kp-0010. The library has 2 palettes, no problems"))
        #expect(service.drafts.map(\.id) == [notReady.id])
        #expect(Self.files(under: w.repo) == ["README.md", "library/VERSION", "library/collections.json",
                                              "library/industries.json", "library/naming.json",
                                              "library/palettes/kp-0005.json", "library/palettes/kp-0010.json",
                                              "library/retired/kp-0009.json", "library/vocabulary.json"])
        #expect(try String(contentsOf: w.repo.appendingPathComponent("README.md"), encoding: .utf8) == "keep")
    }
}
