import Foundation
import Testing
import KoppsaColor
import KoppsaTopic
@testable import KoppsaLibrary

/// H11b-2: one draft against an existing library (curator checklist) equals the full validator for that file.
@Suite struct DraftValidationTests {
    static let library = Dictionary(uniqueKeysWithValues: SyntheticLibrary.files(count: 60, seed: 0x4B50_4C42).map {
        ($0.id + ".json", $0)
    })

    static func full(_ draft: PaletteFile, _ fileName: String, retired: Set<String>) -> [LibraryIssue] {
        var all = library
        all[fileName] = draft
        return LibraryValidator.validate(library: all, retiredIDs: retired, collections: [], data: ValidationTests.data)
            .filter { $0.file == fileName }
    }

    static func one(_ draft: PaletteFile, _ fileName: String, retired: Set<String>) -> [LibraryIssue] {
        LibraryValidator.validate(draft: draft, fileName: fileName,
                                  against: LibraryValidator.DraftLibrary(library: library, retiredIDs: retired,
                                                                         data: ValidationTests.data))
    }

    static func check(_ draft: PaletteFile, retired: Set<String> = []) {
        let name = draft.id + ".json"
        let a = one(draft, name, retired: retired), b = full(draft, name, retired: retired)
        #expect(a == b, "\(draft.id) \(draft.name): one \(a.map(\.message)) full \(b.map(\.message))")
    }

    @Test func aNewDraftMatchesTheFullValidator() {
        var draft = SyntheticLibrary.files(count: 1, seed: 99)[0]
        draft.id = "kp-0061"
        Self.check(draft)
        draft.name = "Test New"
        Self.check(draft)
    }

    @Test func aNearDuplicateIsReportedOnTheDraft() throws {
        var draft = try #require(Self.library["kp-0007.json"])
        draft.id = "kp-0061"
        draft.name = "Copy"
        let issues = Self.one(draft, "kp-0061.json", retired: [])
        #expect(issues.contains { $0.rule == .w1NearDuplicate && $0.message.contains("kp-0007") })
        Self.check(draft)
    }

    @Test func aTakenNameAndARetiredOrUsedIDFail() throws {
        var draft = try #require(Self.library["kp-0012.json"])
        draft.id = "kp-0061"
        // Same name, case ignored.
        draft.name = draft.name.uppercased()
        #expect(Self.one(draft, "kp-0061.json", retired: []).contains { $0.rule == .h7Name })
        Self.check(draft)
        // A retired id.
        draft.name = "Fresh"
        #expect(Self.one(draft, "kp-0061.json", retired: ["kp-0061"]).contains { $0.rule == .h1Schema })
        Self.check(draft, retired: ["kp-0061"])
        // An id another file uses (reported on the later file name).
        draft.id = "kp-0003"
        let issues = Self.one(draft, "kp-0061.json", retired: [])
        #expect(issues.contains { $0.rule == .h1Schema && $0.message.contains("also used by kp-0003.json") })
        let b = Self.full(draft, "kp-0061.json", retired: [])
        #expect(issues == b)
    }

    @Test func aCrowdedDraftMatches() throws {
        // Every library palette as a draft in turn, under a new id: both checks agree, crowded or not.
        for (i, file) in Self.library.values.sorted(by: { $0.id < $1.id }).prefix(12).enumerated() {
            var draft = file
            draft.id = String(format: "kp-%04d", 100 + i)
            draft.name = "Draft \(i)"
            Self.check(draft)
        }
    }
}
