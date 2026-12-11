import Foundation
import Testing
import KoppsaEngine
import KoppsaTokens
@testable import KoppsaStore

/// Bookmarks as plain paths: "ok:<path>" or "stale:<path>"; anything else cannot be resolved. Counts accesses.
final class TestBookmarks: BookmarkResolver, @unchecked Sendable {
    struct Unresolvable: Error {}
    private let lock = NSLock()
    private var count = 0
    var accesses: Int { lock.withLock { count } }

    func makeBookmark(for url: URL) throws -> Data { Data("ok:\(url.path)".utf8) }

    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        let s = String(decoding: data, as: UTF8.self)
        if s.hasPrefix("ok:") { return (URL(fileURLWithPath: String(s.dropFirst(3)), isDirectory: true), false) }
        if s.hasPrefix("stale:") { return (URL(fileURLWithPath: String(s.dropFirst(6)), isDirectory: true), true) }
        throw Unresolvable()
    }

    func access<T>(_ url: URL, _ body: () throws -> T) rethrows -> T {
        lock.withLock { count += 1 }
        return try body()
    }
}

/// One palette with a project folder and an all-formats preset.
struct ExportSetup {
    typealias F = StoreFixtures
    static let utc = TimeZone(identifier: "UTC")!
    static let presetID = F.id(500)
    static let version = "1.0"

    let root: URL
    let folder: URL
    let clock: TestClock
    let store: PaletteStore
    let bookmarks = TestBookmarks()
    var doc: PaletteDocument

    init(content: F.Content = F.fuji(), addPreset: Bool = true) async throws {
        root = F.root()
        folder = root.appendingPathComponent("Project", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        clock = TestClock()
        store = Self.store(root, clock)
        doc = try await F.create(store, content: content)
        if addPreset { try await store.addPreset(preset(), to: doc.id) }
    }

    static func store(_ root: URL, _ clock: TestClock = TestClock()) -> PaletteStore {
        PaletteStore(root: root, clock: clock, ids: SequentialIDs(), timeZone: utc)
    }

    func preset(id: UUID = presetID, name: String = "Web", folder: URL? = nil) throws -> ExportPreset {
        let f = folder ?? self.folder
        return ExportPreset(id: id, name: name, formats: KoppsaStore.ExportFormat.allCases,
                            destinationBookmark: try bookmarks.makeBookmark(for: f), destinationPath: f.path)
    }

    /// The KoppsaTokens exporters' output for a document, by file name.
    static func expected(_ doc: PaletteDocument) throws -> [String: String] {
        let context = ExportContext(appVersion: version, paletteName: doc.name, date: "2026-12-07")
        var out = [String: String]()
        out[CSSExporter.fileName] = try CSSExporter.export(doc.tokens, context: context, options: CSSOptions())
        out[TailwindExporter.fileName] = try TailwindExporter.export(doc.tokens, context: context, options: TailwindOptions())
        for f in try DTCGExporter.export(doc.tokens, context: context, options: DTCGOptions()) { out[f.name] = f.contents }
        out[MarkdownExporter.fileName] = try MarkdownExporter.export(doc.tokens, context: context, options: MarkdownOptions())
        // E80: the preset beside the files.
        let preset = ExportPreset(id: presetID, name: "Web", formats: KoppsaStore.ExportFormat.allCases)
        out[ExportWriter.presetFileName] = try ExportWriter.presetFile(preset, context: context).contents
        return out
    }

    static let names = ["koppsa-tokens.css", "koppsa-theme.css", "primitives.tokens.json", "light.tokens.json",
                        "dark.tokens.json", "colors.md", ExportWriter.presetFileName]

    func url(_ name: String) -> URL { folder.appendingPathComponent(name) }
    func read(_ name: String) throws -> String { try String(contentsOf: url(name), encoding: .utf8) }
    func write(_ text: String, _ name: String) throws { try Data(text.utf8).write(to: url(name)) }

    /// Every file in the project folder with its bytes.
    func snapshot() throws -> [String: Data] {
        var out = [String: Data]()
        for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
            out[name] = try Data(contentsOf: url(name))
        }
        return out
    }

    func exportAgain(_ store: PaletteStore? = nil) async throws -> ExportAgainResult {
        try await (store ?? self.store).exportAgain(paletteID: doc.id, appVersion: Self.version, resolver: bookmarks)
    }

    func plan() async throws -> ExportPlan {
        try await store.exportPlan(paletteID: doc.id, presetID: Self.presetID, appVersion: Self.version, resolver: bookmarks)
    }

    func perform(_ plan: ExportPlan, _ resolutions: [String: Resolution] = [:]) async throws -> ExportResult {
        try await store.performExport(paletteID: doc.id, presetID: Self.presetID, plan: plan, resolutions: resolutions,
                                      resolver: bookmarks)
    }

    /// The first export: plan and write, all files created.
    @discardableResult
    func firstExport() async throws -> ExportResult { try await perform(plan()) }

    /// Renames the palette and moves one tone, so every exported file changes; saves the document.
    mutating func changePalette(_ name: String = "Fuji dusk", store: PaletteStore? = nil) async throws {
        let store = store ?? self.store
        var d = try await store.load(doc.id)
        let tone = d.palette.tones[1]
        var c = tone.color
        c.L = min(0.95, c.L + 0.03)
        d.palette = try Operations.apply(.setColor(toneID: tone.id, color: c), to: d.palette)
        d.tokens = TokenSystem.rebuild(from: d.tokens, palette: d.palette, roles: d.roles, naming: HistoryFixtures.naming)
        d.name = name
        try await store.save(d)
        doc = try await store.load(doc.id)
    }

    static func sha(_ s: String) -> String { ExportWriter.sha256(Data(s.utf8)) }

    func cleanUp() { try? FileManager.default.removeItem(at: root) }
}

extension ExportAgainResult {
    var result: ExportResult? { if case .done(let r) = self { return r }; return nil }
    var plan: ExportPlan? { if case .needsResolution(let p) = self { return p }; return nil }
}

extension ExportPlan {
    var actions: [String: PlanAction] { Dictionary(uniqueKeysWithValues: items.map { ($0.file.name, $0.action) }) }
}

@Suite struct ExportTests {
    typealias F = StoreFixtures
    typealias S = ExportSetup

    // Presets: names, format order, persistence.
    @Test func presets() async throws {
        let s = try await S(addPreset: false)
        defer { s.cleanUp() }
        var p = try s.preset()
        p.formats = [.markdown, .css, .markdown, .dtcg]
        #expect(p.formats == [.css, .dtcg, .markdown])
        p.name = "  Web  "
        try await s.store.addPreset(p, to: s.doc.id)
        #expect(try await s.store.load(s.doc.id).presets.map(\.name) == ["Web"])
        await #expect(throws: StoreError.duplicatePresetName("WEB")) {
            try await s.store.addPreset(s.preset(id: F.id(501), name: "WEB"), to: s.doc.id)
        }
        await #expect(throws: StoreError.invalidPresetName("   ")) {
            try await s.store.addPreset(s.preset(id: F.id(501), name: "   "), to: s.doc.id)
        }
        await #expect(throws: StoreError.invalidPresetName(String(repeating: "x", count: 41))) {
            try await s.store.addPreset(s.preset(id: F.id(501), name: String(repeating: "x", count: 41)), to: s.doc.id)
        }
        try await s.store.addPreset(s.preset(id: F.id(501), name: String(repeating: "x", count: 40)), to: s.doc.id)
        var renamed = try await s.store.load(s.doc.id).presets[0]
        renamed.name = "App"
        try await s.store.updatePreset(renamed, in: s.doc.id)
        try await s.store.setLastPreset(F.id(501), for: s.doc.id)
        var doc = try await S.store(s.root).load(s.doc.id)
        #expect(doc.presets.map(\.name) == ["App", String(repeating: "x", count: 40)])
        #expect(doc.lastPresetID == F.id(501))
        try await s.store.removePreset(F.id(501), from: s.doc.id)
        doc = try await s.store.load(s.doc.id)
        #expect(doc.presets.map(\.id) == [S.presetID])
        #expect(doc.lastPresetID == nil)

        // A document written before presets existed decodes with none.
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: F.paletteJSON(s.root, s.doc.id))) as! [String: Any]
        json["presets"] = nil
        json["lastPresetID"] = nil
        let old = try PaletteDocument.decode(from: JSONSerialization.data(withJSONObject: json))
        #expect(old.presets.isEmpty && old.lastPresetID == nil)
    }

    // a) First export of all four formats: 6 files equal to the exporters' output, 6 hashes, lastPresetID set.
    @Test func firstExport() async throws {
        let s = try await S()
        defer { s.cleanUp() }
        let plan = try await s.plan()
        #expect(plan.items.map(\.file.name) == S.names)
        #expect(plan.items.allSatisfy { $0.action == .create })
        let result = try await s.perform(plan)
        #expect(result.written == S.names)
        #expect(result.skipped.isEmpty)
        let expected = try S.expected(s.doc)
        #expect(try s.snapshot().keys.sorted() == S.names.sorted())
        for name in S.names { #expect(try s.read(name) == expected[name]) }
        let doc = try await s.store.load(s.doc.id)
        #expect(doc.lastPresetID == S.presetID)
        let preset = doc.presets[0]
        #expect(preset.lastWritten.map(\.name) == S.names.sorted())
        #expect(preset.lastWritten.allSatisfy { $0.sha256 == S.sha(expected[$0.name]!) })
        #expect(preset.lastExport == F.start)
        #expect(s.bookmarks.accesses == 2)      // one for the plan, one for the write
    }

    // b) Export again with nothing changed: every item unchanged, nothing written.
    @Test func nothingChanged() async throws {
        let s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        let before = try s.snapshot()
        let writes = await s.store.writeLog.count
        s.clock.advance(seconds: 60)
        let result = try #require(try await s.exportAgain().result)
        #expect(result.written.isEmpty && result.skipped.isEmpty)
        #expect(try s.snapshot() == before)
        // Only palette.json (lastExport) is written, no export file.
        #expect(await s.store.writeLog.dropFirst(writes).allSatisfy { $0 == "palette.json" })
        let plan = try await s.plan()
        #expect(plan.items.allSatisfy { $0.action == .unchanged })
    }

    // c) Change the palette, export again: files are overwritten silently.
    @Test func overwriteAfterChange() async throws {
        var s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        try await s.changePalette()
        #expect(try await s.plan().items.allSatisfy { $0.action == .overwrite })
        let result = try #require(try await s.exportAgain().result)
        #expect(result.written == S.names)
        let expected = try S.expected(s.doc)
        for name in S.names { #expect(try s.read(name) == expected[name]) }
        let preset = try await s.store.load(s.doc.id).presets[0]
        #expect(preset.lastWritten.allSatisfy { $0.sha256 == S.sha(expected[$0.name]!) })
    }

    // d) A hand-edited koppsa-tokens.css: only it is in conflict; overwrite, saveNextTo and skip.
    @Test func handEdited() async throws {
        var s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        try await s.changePalette()
        let edited = try s.read("koppsa-tokens.css") + "/* mine */\n"
        try s.write(edited, "koppsa-tokens.css")

        let plan = try #require(try await s.exportAgain().plan)
        let conflicts = plan.items.filter { if case .conflict = $0.action { return true }; return false }
        #expect(conflicts.map(\.file.name) == ["koppsa-tokens.css"])
        #expect(conflicts[0].action == .conflict(.editedSinceLastExport))
        #expect(try s.read("koppsa-tokens.css") == edited)          // nothing written yet
        #expect(try s.read("colors.md") != S.expected(s.doc)["colors.md"])

        // A missing resolution throws before anything is written.
        let before = try s.snapshot()
        await #expect(throws: ExportError.missingResolution("koppsa-tokens.css")) { try await s.perform(plan) }
        #expect(try s.snapshot() == before)

        // skip: everything else is written, the edited file stays.
        let skipped = try await s.perform(plan, ["koppsa-tokens.css": .skip])
        #expect(skipped.skipped == ["koppsa-tokens.css"])
        #expect(skipped.written == S.names.filter { $0 != "koppsa-tokens.css" })
        #expect(try s.read("koppsa-tokens.css") == edited)
        let expected = try S.expected(s.doc)
        #expect(try s.read("colors.md") == expected["colors.md"])
        var tracked = try await s.store.load(s.doc.id).presets[0].lastWritten.map(\.name)
        #expect(!tracked.contains("koppsa-tokens.css"))

        // saveNextTo: "koppsa-tokens 2.css", then "koppsa-tokens 3.css"; never tracked.
        for n in 2...3 {
            let p = try #require(try await s.exportAgain().plan)
            #expect(p.actions["koppsa-tokens.css"] == .conflict(.notTracked))
            let r = try await s.perform(p, ["koppsa-tokens.css": .saveNextTo])
            #expect(r.written == ["koppsa-tokens \(n).css"])
            #expect(try s.read("koppsa-tokens \(n).css") == expected["koppsa-tokens.css"])
            #expect(try s.read("koppsa-tokens.css") == edited)
        }
        tracked = try await s.store.load(s.doc.id).presets[0].lastWritten.map(\.name)
        #expect(tracked == S.names.filter { $0 != "koppsa-tokens.css" }.sorted())

        // overwrite
        let p = try #require(try await s.exportAgain().plan)
        let r = try await s.perform(p, ["koppsa-tokens.css": .overwrite])
        #expect(r.written == ["koppsa-tokens.css"])
        #expect(try s.read("koppsa-tokens.css") == expected["koppsa-tokens.css"])
        let preset = try await s.store.load(s.doc.id).presets[0]
        #expect(preset.lastWritten.map(\.name) == S.names.sorted())
        #expect(try await s.exportAgain().result?.written == [])

        // Overwrite of a file edited since the last export (the stored hash differs).
        try s.write(s.read("koppsa-theme.css") + "\n", "koppsa-theme.css")
        let p2 = try #require(try await s.exportAgain().plan)
        #expect(p2.actions["koppsa-theme.css"] == .conflict(.editedSinceLastExport))
        _ = try await s.perform(p2, ["koppsa-theme.css": .overwrite])
        #expect(try s.read("koppsa-theme.css") == expected["koppsa-theme.css"])
    }

    // e) Foreign file, untracked Koppsa file, broken JSON.
    @Test func conflictReasons() async throws {
        let s = try await S()
        defer { s.cleanUp() }
        try s.write(":root { --brand: red; }\n", "koppsa-tokens.css")
        let older = try TailwindExporter.export(s.doc.tokens, context: ExportContext(appVersion: "0.9", paletteName: "Old",
                                                                                     date: "2026-01-01"),
                                                options: TailwindOptions())
        try s.write(older, "koppsa-theme.css")
        try s.write("{ \"$description\": \"Generated by Koppsa 1.0", "light.tokens.json")
        let olderMD = try MarkdownExporter.export(s.doc.tokens, context: ExportContext(appVersion: "0.9", paletteName: "Old",
                                                                                      date: "2026-01-01"),
                                                  options: MarkdownOptions())
        try s.write(olderMD, "colors.md")
        try s.write("{ \"$description\": \"Made by hand\" }\n", "dark.tokens.json")
        let actions = try await s.plan().actions
        #expect(actions["koppsa-tokens.css"] == .conflict(.notKoppsaFile))
        #expect(actions["koppsa-theme.css"] == .conflict(.notTracked))
        #expect(actions["light.tokens.json"] == .conflict(.notKoppsaFile))
        #expect(actions["dark.tokens.json"] == .conflict(.notKoppsaFile))
        #expect(actions["colors.md"] == .conflict(.notTracked))
        #expect(actions["primitives.tokens.json"] == .create)
        // A Koppsa JSON file with no stored hash.
        let expected = try S.expected(s.doc)
        try s.write(expected["dark.tokens.json"]!.replacingOccurrences(of: "\"bg\"", with: "\"page\""), "dark.tokens.json")
        #expect(try await s.plan().actions["dark.tokens.json"] == .conflict(.notTracked))
        // A header that only appears later in the file is not Koppsa's.
        try s.write("/* mine */\n" + expected["koppsa-tokens.css"]!, "koppsa-tokens.css")
        #expect(try await s.plan().actions["koppsa-tokens.css"] == .conflict(.notKoppsaFile))
    }

    // f) Relaunch: a new store on the same root resolves the bookmark and exports again.
    @Test func relaunch() async throws {
        var s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        let fresh = S.store(s.root)
        try await s.changePalette("After relaunch", store: fresh)
        let result = try #require(try await s.exportAgain(fresh).result)
        #expect(result.written == S.names)
        let expected = try S.expected(s.doc)
        for name in S.names { #expect(try s.read(name) == expected[name]) }
        #expect(try await s.exportAgain(S.store(s.root)).result?.written == [])
    }

    // g) A stale bookmark is refreshed and saved; a missing folder or bad bookmark gives destinationMissing.
    @Test func bookmarks() async throws {
        let s = try await S()
        defer { s.cleanUp() }
        var preset = try await s.store.load(s.doc.id).presets[0]
        preset.destinationBookmark = Data("stale:\(s.folder.path)".utf8)
        try await s.store.updatePreset(preset, in: s.doc.id)
        try await s.store.setLastPreset(S.presetID, for: s.doc.id)
        #expect(try await s.exportAgain().result?.written == S.names)
        let saved = try await S.store(s.root).load(s.doc.id).presets[0]
        #expect(saved.destinationBookmark == Data("ok:\(s.folder.path)".utf8))
        #expect(saved.destinationPath == s.folder.path)

        try FileManager.default.removeItem(at: s.folder)
        await #expect(throws: ExportError.destinationMissing) { try await s.exportAgain() }
        #expect(!F.exists(s.folder))

        preset = try await s.store.load(s.doc.id).presets[0]
        preset.destinationBookmark = Data("garbage".utf8)
        try await s.store.updatePreset(preset, in: s.doc.id)
        await #expect(throws: ExportError.destinationMissing) { try await s.exportAgain() }
        preset.destinationBookmark = nil
        try await s.store.updatePreset(preset, in: s.doc.id)
        await #expect(throws: ExportError.destinationMissing) { try await s.exportAgain() }
    }

    // h) A file edited between plan and write: changedSincePlan, nothing written.
    @Test func changedSincePlan() async throws {
        var s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        try await s.changePalette()
        let plan = try await s.plan()
        try s.write(s.read("colors.md") + "edit\n", "colors.md")
        let before = try s.snapshot()
        let lastWritten = try await s.store.load(s.doc.id).presets[0].lastWritten
        await #expect(throws: ExportError.changedSincePlan) { try await s.perform(plan) }
        #expect(try s.snapshot() == before)
        #expect(try await s.store.load(s.doc.id).presets[0].lastWritten == lastWritten)
        // A file created since the plan counts too.
        try FileManager.default.removeItem(at: s.url("dark.tokens.json"))
        let plan2 = try await s.plan()
        try s.write("x", "dark.tokens.json")
        await #expect(throws: ExportError.changedSincePlan) { try await s.perform(plan2, ["colors.md": .overwrite]) }
    }

    // i) An injected failure at the replace leaves the old file unchanged and no temporary file behind.
    @Test func atomicWrite() async throws {
        var s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        try await s.changePalette()
        let before = try s.read("koppsa-tokens.css")
        await s.store.setReplaceHook { temporary, destination in
            if destination.lastPathComponent == "koppsa-tokens.css" {
                #expect(temporary.deletingLastPathComponent() == destination.deletingLastPathComponent())
                throw StoreError.writeFailed("injected")
            }
            try PaletteStore.rename(temporary, destination)
        }
        await #expect(throws: StoreError.writeFailed("injected")) { try await s.exportAgain() }
        #expect(try s.read("koppsa-tokens.css") == before)
        #expect(try s.snapshot().keys.sorted() == S.names.sorted())
    }

    // j) Under the de_DE locale the written bytes are identical.
    @Test func germanLocale() async throws {
        let s = try await S()
        defer { s.cleanUp() }
        try await s.firstExport()
        let english = try s.snapshot()

        let other = s.root.appendingPathComponent("Other", isDirectory: true)
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        try await s.store.addPreset(s.preset(id: F.id(501), name: "German", folder: other), to: s.doc.id)
        let saved = String(cString: setlocale(LC_ALL, nil))
        let savedLang = ProcessInfo.processInfo.environment["LANG"]
        let defaults = UserDefaults.standard
        let savedAppleLocale = defaults.object(forKey: "AppleLocale"), savedLanguages = defaults.object(forKey: "AppleLanguages")
        defer {
            setlocale(LC_ALL, saved)
            if let savedLang { setenv("LANG", savedLang, 1) } else { unsetenv("LANG") }
            defaults.set(savedAppleLocale, forKey: "AppleLocale")
            defaults.set(savedLanguages, forKey: "AppleLanguages")
        }
        setenv("LANG", "de_DE.UTF-8", 1)
        defaults.set("de_DE", forKey: "AppleLocale")
        defaults.set(["de-DE"], forKey: "AppleLanguages")
        #expect(setlocale(LC_ALL, "de_DE.UTF-8") != nil)
        #expect(String(cString: localeconv().pointee.decimal_point) == ",")
        let plan = try await s.store.exportPlan(paletteID: s.doc.id, presetID: F.id(501), appVersion: S.version,
                                                resolver: s.bookmarks)
        _ = try await s.store.performExport(paletteID: s.doc.id, presetID: F.id(501), plan: plan, resolutions: [:],
                                            resolver: s.bookmarks)
        var german = [String: Data]()
        for name in try FileManager.default.contentsOfDirectory(atPath: other.path) {
            german[name] = try Data(contentsOf: other.appendingPathComponent(name))
        }
        // The preset file names its preset ("German" here), so it is compared apart: the same but for the name.
        let preset = ExportWriter.presetFileName
        #expect(german.filter { $0.key != preset } == english.filter { $0.key != preset })
        let g = String(decoding: german[preset] ?? Data(), as: UTF8.self)
        #expect(g.contains("\"name\" : \"German\"") && !g.contains(",5"))
    }

    // k) Real security-scoped bookmarks to a temporary folder.
    @Test func securityScopedBookmarks() throws {
        let root = F.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appendingPathComponent("Destination", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let resolver = SecurityScopedBookmarks()
        let data: Data
        do {
            data = try resolver.makeBookmark(for: folder)
        } catch {
            // Recorded, not faked: the test process cannot create security-scoped bookmarks here.
            print("ExportTests.securityScopedBookmarks skipped: makeBookmark failed outside the sandbox: \(error)")
            withKnownIssue("Security-scoped bookmarks cannot be created in this test process: \(error)") {
                throw error
            }
            return
        }
        #expect(!data.isEmpty)
        let (url, stale) = try resolver.resolve(data)
        #expect(!stale)
        #expect(url.standardizedFileURL.resolvingSymlinksInPath().path
                == folder.standardizedFileURL.resolvingSymlinksInPath().path)
        let written = try resolver.access(url) { () throws -> Bool in
            try Data("x".utf8).write(to: url.appendingPathComponent("probe.txt"))
            return FileManager.default.fileExists(atPath: url.appendingPathComponent("probe.txt").path)
        }
        #expect(written)
    }
}
