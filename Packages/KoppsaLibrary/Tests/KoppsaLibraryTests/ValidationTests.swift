import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaLibrary

/// Doc 04, 8 and 16: palette file schema and validation. Fixture palettes are fictive.
@Suite struct ValidationTests {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let data: TopicData = {
        let lib = repo.appendingPathComponent("library")
        return try! TopicData(vocabulary: Data(contentsOf: lib.appendingPathComponent("vocabulary.json")),
                              industries: Data(contentsOf: lib.appendingPathComponent("industries.json")),
                              naming: Data(contentsOf: lib.appendingPathComponent("naming.json")))
    }()

    static func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    static func valid() throws -> PaletteFile { try PaletteFile.migrate(fixture("kp-0001")) }

    static func issues(_ f: PaletteFile, fileName: String? = nil) -> [LibraryIssue] {
        LibraryValidator.validate(file: f, fileName: fileName ?? f.id + ".json", data: data)
    }

    static func hard(_ issues: [LibraryIssue]) -> [LibraryIssue] { issues.filter { !$0.isWarning } }

    static func show(_ issues: [LibraryIssue]) -> String {
        issues.map { "\($0.isWarning ? "warning: " : "")\($0.file): \($0.rule.rawValue): \($0.message)" }.joined(separator: "\n")
    }

    /// Expects exactly one hard issue of `rule` whose message contains `text`.
    static func expectFails(_ f: PaletteFile, _ rule: Rule, _ text: String, fileName: String? = nil,
                            sourceLocation: SourceLocation = #_sourceLocation) {
        let hard = Self.hard(Self.issues(f, fileName: fileName))
        #expect(hard.contains { $0.rule == rule && $0.message.contains(text) }, "\(show(hard))", sourceLocation: sourceLocation)
    }

    // MARK: - a to f (doc 04, 16)

    /// a) A valid palette file passes with no hard issues.
    @Test func validFilePasses() throws {
        let f = try Self.valid()
        let issues = Self.issues(f)
        print("valid fixture issues: \(issues.isEmpty ? "none" : Self.show(issues))")
        #expect(Self.hard(issues).isEmpty, "\(Self.show(issues))")
        #expect(Self.hard(LibraryValidator.validate(library: ["kp-0001.json": f], retiredIDs: [], collections: [], data: Self.data)).isEmpty)
    }

    /// b) A tag not in the vocabulary names the tag and the file.
    @Test func unknownTag() throws {
        var f = try Self.valid()
        f.tags.material = ["velvett"]
        let hard = Self.hard(Self.issues(f))
        #expect(hard.contains { $0.rule == .h5Tags && $0.file == "kp-0001.json" && $0.message == "tag “velvett” not in vocabulary group material" },
                "\(Self.show(hard))")
    }

    /// c) Two tones at ΔE_OK 0.05 fail h4.
    @Test func tonesTooClose() throws {
        var f = try Self.valid()
        f.tones[2].oklch = [0.6900, 0.0800, 70.00]  // tone 2 is L 0.74, same C and h: ΔE_OK 0.05
        Self.expectFails(f, .h4Distinct, "tones 2 and 3 are ΔE_OK 0.050 apart")
    }

    /// d) Weights summing to 0.98 fail h2.
    @Test func weightsSumTo098() throws {
        var f = try Self.valid()
        f.tones[4].weight = 0.08
        Self.expectFails(f, .h2Tones, "weights sum to 0.980")
    }

    /// e) A duplicate name in different case fails h7.
    @Test func duplicateNameDifferentCase() throws {
        let a = try Self.valid()
        var b = a
        b.id = "kp-0002"
        b.name = "EMBER FIELD"
        let issues = LibraryValidator.validate(library: ["kp-0001.json": a, "kp-0002.json": b], retiredIDs: [], collections: [], data: Self.data)
        #expect(Self.hard(issues).map(\.rule) == [.h7Name], "\(Self.show(issues))")
        #expect(issues.contains { $0.rule == .h7Name && $0.file == "kp-0002.json" && $0.message.contains("EMBER FIELD") })
    }

    /// f) A palette tagged calm with Cmean 0.20 gets a tag-disagreement warning.
    @Test func calmButVivid() throws {
        var f = try Self.valid()
        f.tags.mood = ["calm", "bold"]
        f.tones = [
            FileTone(oklch: [0.6500, 0.2000, 30.00], weight: 0.25),
            FileTone(oklch: [0.7500, 0.2000, 145.00], weight: 0.25),
            FileTone(oklch: [0.5500, 0.2000, 265.00], weight: 0.25),
            FileTone(oklch: [0.6000, 0.2000, 330.00], weight: 0.25),
        ]
        let issues = Self.issues(f)
        print(String(format: "calm but vivid: Cmean %.3f; ", try f.palette().signature.Cmean) + Self.show(issues))
        #expect(abs(try f.palette().signature.Cmean - 0.20) < 0.001)
        #expect(Self.hard(issues).isEmpty, "\(Self.show(issues))")
        #expect(issues.contains { $0.rule == .w2TagDisagreement && $0.isWarning && $0.message.contains("\u{201C}calm\u{201D}") }, "\(Self.show(issues))")
    }

    // MARK: - g) Every other hard rule

    @Test func missingFacetKey() throws {
        #expect(throws: DecodingError.self) { try PaletteFile.migrate(Self.fixture("missing-facet")) }
        let folder = try TempLibrary(palettes: ["kp-0003.json": Self.fixture("missing-facet")])
        let loaded = try LibraryFolder.load(root: folder.root)
        #expect(loaded.palettes.isEmpty)
        #expect(loaded.decodeErrors.count == 1)
        let e = try #require(loaded.decodeErrors.first)
        #expect(e.file == "kp-0003.json" && e.rule == .h1Schema && e.message.contains("audience"), "\(e.message)")
    }

    @Test func unsupportedSchema() throws {
        #expect(throws: PaletteFileError.unsupportedSchema(2)) { try PaletteFile.migrate(Self.fixture("schema-2")) }
    }

    @Test func wrongFileName() throws {
        Self.expectFails(try Self.valid(), .h1Schema, "file name “kp-0009.json” does not match id “kp-0001”", fileName: "kp-0009.json")
    }

    @Test func badID() throws {
        var f = try Self.valid()
        f.id = "kp-01"
        Self.expectFails(f, .h1Schema, "id “kp-01” is not kp- followed by four digits")
    }

    @Test func retiredIDReused() throws {
        let issues = LibraryValidator.validate(library: ["kp-0001.json": try Self.valid()], retiredIDs: ["kp-0001"], collections: [], data: Self.data)
        #expect(Self.hard(issues).contains { $0.rule == .h1Schema && $0.message == "id “kp-0001” was retired and can’t be reused" })
    }

    @Test func badDate() throws {
        var f = try Self.valid()
        f.added = "2026-02-30"
        Self.expectFails(f, .h1Schema, "added “2026-02-30” is not a valid yyyy-MM-dd date")
    }

    @Test func revisionAndCurator() throws {
        var f = try Self.valid()
        f.revision = 0
        f.curator = " "
        Self.expectFails(f, .h1Schema, "revision 0 is below 1")
        Self.expectFails(f, .h1Schema, "curator is empty")
    }

    @Test func toneCount() throws {
        var f = try Self.valid()
        f.tones = Array(f.tones.prefix(2))
        f.tones[0].weight = 0.60
        f.tones[1].weight = 0.40
        Self.expectFails(f, .h2Tones, "2 tones, expected 3 to 8")
    }

    @Test func twoAccents() throws {
        var f = try Self.valid()
        f.tones[0].accent = true
        Self.expectFails(f, .h2Tones, "2 tones marked accent, at most 1 allowed")
    }

    @Test func weightBelowMinimum() throws {
        var f = try Self.valid()
        f.tones[3].weight = 0.02
        f.tones[0].weight = 0.48
        Self.expectFails(f, .h2Tones, "tone 4 weight 0.020 is below 0.030")
    }

    @Test func oklchRanges() throws {
        var f = try Self.valid()
        f.tones[1].oklch = [0.7400, 0.0800]
        f.tones[2].oklch = [1.2000, 0.1100, 360.00]
        Self.expectFails(f, .h2Tones, "tone 2 oklch has 2 numbers, expected 3")
        Self.expectFails(f, .h2Tones, "tone 3 L 1.2 is outside 0...1")
        Self.expectFails(f, .h2Tones, "tone 3 h 360.0 is outside 0..<360")
    }

    @Test func outsideDisplayP3() throws {
        var f = try Self.valid()
        f.tones[2].oklch = [0.5000, 0.4000, 150.00]
        Self.expectFails(f, .h3Gamut, "tone 3 oklch(0.500 0.400 150.00) is outside Display P3")
    }

    @Test func tagRules() throws {
        var f = try Self.valid()
        f.tags.mood = ["warm", "warm"]
        f.tags.place = ["wood"]
        Self.expectFails(f, .h5Tags, "tag “warm” appears twice in mood")
        Self.expectFails(f, .h5Tags, "tag “wood” not in vocabulary group place")
        var g = try Self.valid()
        g.tags = FileTags(mood: ["warm"])
        g.lens = [:]
        Self.expectFails(g, .h5Tags, "1 mood tags, at least 2 required")
        Self.expectFails(g, .h5Tags, "no tag outside mood, at least 1 required")
        var h = try Self.valid()
        h.tags.industry = ["coffee", "spaceships"]
        h.lens["spaceships"] = .fit
        Self.expectFails(h, .h5Tags, "tag “spaceships” not in industries.json")
    }

    @Test func industryWithoutLens() throws {
        var f = try Self.valid()
        f.tags.industry = ["coffee", "bakery"]
        Self.expectFails(f, .h6Lens, "industry “bakery” has no lens value")
    }

    @Test func lensKeyWithoutIndustry() throws {
        var f = try Self.valid()
        f.lens["tech"] = .standOut
        Self.expectFails(f, .h6Lens, "lens key “tech” is not an industry tag")
    }

    @Test func fourWordName() throws {
        var f = try Self.valid()
        f.name = "Ember field at dusk"
        Self.expectFails(f, .h7Name, "name “Ember field at dusk” has 4 words, expected 1 to 3")
    }

    @Test func historicalWithoutNote() throws {
        var f = try Self.valid()
        f.source = FileSource(kind: .historical, note: "")
        Self.expectFails(f, .h8Source, "historical source needs a note")
    }

    @Test func collections() throws {
        let f = try Self.valid()
        let cs = [
            KoppsaLibrary.Collection(id: "starting-points", title: "Starting points", description: "", palettes: ["kp-0001", "kp-0404"], cover: "kp-0001"),
            KoppsaLibrary.Collection(id: "starting-points", title: "Again", description: "", palettes: ["kp-0001", "kp-0007"], cover: "kp-0002"),
        ]
        let issues = LibraryValidator.validate(library: ["kp-0001.json": f], retiredIDs: ["kp-0007"], collections: cs, data: Self.data)
        let messages = Self.hard(issues).filter { $0.rule == .collection && $0.file == "collections.json" }.map(\.message)
        #expect(messages.contains("collection “starting-points” names missing palette “kp-0404”"), "\(messages)")
        #expect(messages.contains("collection “starting-points” names retired palette “kp-0007”"), "\(messages)")
        #expect(messages.contains("collection “starting-points” cover “kp-0002” is not one of its palettes"), "\(messages)")
        #expect(messages.contains("collection id “starting-points” is used twice"), "\(messages)")
    }

    // MARK: - h) Cross-file warnings

    @Test func nearDuplicate() throws {
        let a = try Self.valid()
        var b = a
        b.id = "kp-0002"
        b.name = "Ember meadow"
        b.tones[1].oklch[0] = 0.7500
        let issues = LibraryValidator.validate(library: ["kp-0001.json": a, "kp-0002.json": b], retiredIDs: [], collections: [], data: Self.data)
        let w1 = issues.filter { $0.rule == .w1NearDuplicate }
        #expect(w1.count == 1 && w1[0].file == "kp-0002.json" && w1[0].isWarning && w1[0].message.hasPrefix("near-duplicate of kp-0001"),
                "\(Self.show(issues))")
        #expect(Self.hard(issues).isEmpty)
    }

    @Test func crowdedRegion() throws {
        let base = try Self.valid()
        var library = [String: PaletteFile]()
        for i in 0..<17 {
            var f = base
            f.id = String(format: "kp-%04d", 101 + i)
            f.name = "Ember \(i + 1)"
            f.tones = f.tones.map { FileTone(oklch: [$0.oklch[0], $0.oklch[1], $0.oklch[2] + Double(i) * 0.5], weight: $0.weight, accent: $0.accent) }
            library[f.id + ".json"] = f
        }
        let issues = LibraryValidator.validate(library: library, retiredIDs: [], collections: [], data: Self.data)
        let w4 = issues.filter { $0.rule == .w4Crowded }
        #expect(w4.count == 17, "\(Self.show(w4))")
        #expect(w4.allSatisfy { $0.isWarning && $0.message.hasPrefix("16 other palettes within signatureDistance 0.060") })
        #expect(Self.hard(issues).isEmpty, "\(Self.show(Self.hard(issues)))")
    }

    @Test func issuesAreSorted() throws {
        var f = try Self.valid()
        f.name = "One two three four"
        f.tags.material = ["velvett"]
        f.source = FileSource(kind: .historical, note: "")
        let issues = Self.issues(f, fileName: "kp-0009.json")
        #expect(issues.map(\.rule) == [.h1Schema, .h5Tags, .h7Name, .h8Source], "\(Self.show(issues))")
    }

    // MARK: - i) Writer

    @Test func writerRoundTripAndGolden() throws {
        for name in ["kp-0001", "golden-kp-0002"] {
            let bytes = try Self.fixture(name)
            let file = try PaletteFile.migrate(bytes)
            let written = PaletteFileWriter.encode(file)
            #expect(try PaletteFile.migrate(written) == file, "\(name)")
            #expect(written == bytes, "\(name):\n\(String(decoding: written, as: UTF8.self))")
        }
    }

    @Test func writerIgnoresLocale() throws {
        let file = try PaletteFile.migrate(Self.fixture("golden-kp-0002"))
        let before = PaletteFileWriter.encode(file)
        let previous = String(cString: setlocale(LC_ALL, nil))
        #expect(setlocale(LC_ALL, "de_DE.UTF-8") != nil)
        let german = PaletteFileWriter.encode(file)
        setlocale(LC_ALL, previous)
        #expect(german == before)
        #expect(String(decoding: german, as: UTF8.self).contains("0.9350, 0.0120, 240.50"))
    }

    @Test func enginePalette() throws {
        let f = try Self.valid()
        let p = try f.palette()
        #expect(p.source == .library(paletteID: "kp-0001"))
        #expect(p.tones.allSatisfy { $0.origin == .library(paletteID: "kp-0001") })
        #expect(p.tones.map(\.weight) == f.tones.map(\.weight))
        #expect(try f.palette() == p)
    }
}

/// A temporary repository with the real topic data and the given palette files.
struct TempLibrary {
    let root: URL

    init(palettes: [String: Data], retired: [String: Data] = [:], collections: Data? = nil, version: String = "0.1") throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-library-\(UUID().uuidString)")
        let lib = root.appendingPathComponent("library")
        for folder in ["palettes", "retired"] {
            try FileManager.default.createDirectory(at: lib.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        for name in ["vocabulary.json", "industries.json", "naming.json"] {
            try FileManager.default.copyItem(at: ValidationTests.repo.appendingPathComponent("library").appendingPathComponent(name),
                                             to: lib.appendingPathComponent(name))
        }
        for (name, data) in palettes { try data.write(to: lib.appendingPathComponent("palettes").appendingPathComponent(name)) }
        for (name, data) in retired { try data.write(to: lib.appendingPathComponent("retired").appendingPathComponent(name)) }
        if let collections { try collections.write(to: lib.appendingPathComponent("collections.json")) }
        try Data((version + "\n").utf8).write(to: lib.appendingPathComponent("VERSION"))
    }
}
