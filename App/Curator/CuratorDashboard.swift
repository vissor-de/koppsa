import Foundation
import KoppsaLibrary
import KoppsaTopic
import Observation

/// The dashboard (doc 04 9) as screen 29's inspector draws it: coverage after this batch for one facet, the mood
/// words as bars with the thin one called out, and the near-duplicate card for the selected draft. Numbers come
/// from LibraryReport over the repo's library and the ready drafts.
struct CuratorDashboard {
    struct Coverage: Hashable, Sendable {
        let facet: Facet
        let word: String
        let count: Int
        let want: Int
        var thin: Bool { count < want }
        var fraction: Double { want > 0 ? min(1, Double(count) / Double(want)) : 1 }
        var title: String { word.prefix(1).uppercased() + word.dropFirst() }
        var value: String { "\(count) / \(want)" }
    }

    struct NearDuplicate: Hashable, Sendable {
        let id: String
        let name: String
        let distance: Double
        /// The library palette's tones as hex, for its strip.
        let hex: [String]
        let draftName: String

        var text: String {
            "\(draftName) sits \(String(format: "%.3f", distance)) from \(name), \(id). Below "
                + "\(String(format: "%.2f", LibraryValidator.nearDuplicate)) the library counts them as one."
        }
    }

    static let rowLimit = 5

    let report: LibraryReport
    /// Every tag set counted: the library's palettes and the ready drafts.
    let tags: [FileTags]
    let data: TopicData
    let selected: CuratorDraft?
    let suggestions: [TagSuggestion]
    let nearDuplicate: NearDuplicate?

    init(report: LibraryReport, tags: [FileTags], data: TopicData, selected: CuratorDraft?, suggestions: [TagSuggestion],
         near: NearDuplicate?) {
        self.report = report
        self.tags = tags
        self.data = data
        self.selected = selected
        self.suggestions = suggestions
        nearDuplicate = near
    }

    /// The report's gaps, in its order (the same list library-report prints).
    var gaps: [LibraryReport.Gap] { report.gaps }

    func want(_ facet: Facet) -> Int {
        LibraryReport.scaled(facet == .industry ? LibraryReport.industryMinimum : LibraryReport.wordMinimum, n: report.palettes)
    }

    /// Every word of a facet with its count after this batch and the report's target.
    func coverage(_ facet: Facet) -> [Coverage] {
        let words = facet == .industry ? data.industries.map(\.id)
            : data.vocabulary.filter { $0.group.rawValue == facet.rawValue }.map(\.id)
        let w = want(facet)
        return words.map { word in
            Coverage(facet: facet, word: word, count: tags.filter { CuratorEditor.values($0, facet).contains(word) }.count, want: w)
        }
    }

    /// The facet the coverage block shows: the selected draft's first tagged facet after mood (in file order), else
    /// Place as screen 29 draws.
    var focusFacet: Facet {
        guard let d = selected else { return .place }
        return CuratorTagRow.facets.dropFirst().first { !CuratorEditor.values(d.tags, $0).isEmpty } ?? .place
    }

    /// Up to five rows: the draft's own words in that facet, then the thinnest others.
    var focusRows: [Coverage] { rows(focusFacet) }

    /// "Mood, palettes per word": the draft's moods and suggested moods, then the thinnest, up to five.
    var moodRows: [Coverage] { rows(.mood) }

    private func rows(_ facet: Facet) -> [Coverage] {
        let all = coverage(facet)
        var chosen = [String]()
        if let d = selected { chosen += CuratorEditor.values(d.tags, facet) }
        chosen += suggestions.filter { $0.facet == facet && !$0.weak }.map(\.id)
        var out = [Coverage]()
        for word in chosen where !out.contains(where: { $0.word == word }) {
            if let c = all.first(where: { $0.word == word }) { out.append(c) }
        }
        for c in all.sorted(by: { $0.count != $1.count ? $0.count < $1.count : $0.word < $1.word })
        where out.count < Self.rowLimit && !out.contains(where: { $0.word == c.word }) {
            out.append(c)
        }
        return Array(out.prefix(Self.rowLimit))
    }

    /// The bar heights: each count against the largest shown.
    var moodScale: Int { max(1, moodRows.map(\.count).max() ?? 1) }

    /// "bold is thin. Topic results for bold words repeat after 9 palettes." for the thinnest mood shown.
    var thinMoodText: String? {
        guard let t = moodRows.filter(\.thin).min(by: { $0.count < $1.count }) else { return nil }
        return "\(t.word) is thin. Topic results for \(t.word) words repeat after \(t.count) palette\(t.count == 1 ? "" : "s")."
    }
}

/// The collections editor (doc 04 5.2): create, rename, describe, reorder and set the cover of the editorial
/// collections, then write library/collections.json in its stable format. Checked with the validator's collection
/// rules; a list with problems is not written.
@Observable @MainActor final class CuratorCollections {
    struct InvalidCollections: Error {}

    let repo: URL
    private(set) var collections: [KoppsaLibrary.Collection]
    let paletteIDs: Set<String>
    let retiredIDs: Set<String>
    /// The library's palettes, for the add menu and the strips.
    let palettes: [PaletteFile]
    private(set) var saved: [KoppsaLibrary.Collection]

    init(repo: URL, collections: [KoppsaLibrary.Collection], paletteIDs: Set<String>, retiredIDs: Set<String>,
         palettes: [PaletteFile]) {
        self.repo = repo
        self.collections = collections
        saved = collections
        self.paletteIDs = paletteIDs
        self.retiredIDs = retiredIDs
        self.palettes = palettes
    }

    var url: URL { repo.appendingPathComponent("library/collections.json") }
    var issues: [LibraryIssue] {
        LibraryValidator.validate(collections: collections, paletteIDs: paletteIDs, retiredIDs: retiredIDs)
    }
    var hasChanges: Bool { collections != saved }

    /// A new collection at the end; its id is the title in lower case with dashes, made unique.
    @discardableResult func create(title: String) -> String {
        let base = Self.slug(title)
        var id = base, n = 2
        while collections.contains(where: { $0.id == id }) { id = "\(base)-\(n)"; n += 1 }
        collections.append(KoppsaLibrary.Collection(id: id, title: title, description: "", palettes: [], cover: ""))
        return id
    }

    static func slug(_ title: String) -> String {
        let parts = title.lowercased().split { !($0.isLetter || $0.isNumber) || !$0.isASCII }
        return parts.isEmpty ? "collection" : parts.joined(separator: "-")
    }

    private func edit(_ id: String, _ change: (inout KoppsaLibrary.Collection) -> Void) {
        guard let i = collections.firstIndex(where: { $0.id == id }) else { return }
        change(&collections[i])
    }

    func rename(_ id: String, title: String) { edit(id) { $0.title = title } }
    func setDescription(_ id: String, _ text: String) { edit(id) { $0.description = text } }
    func setCover(_ id: String, _ palette: String) { edit(id) { $0.cover = palette } }

    func add(_ palette: String, to id: String) {
        edit(id) { c in
            guard !c.palettes.contains(palette) else { return }
            c.palettes.append(palette)
            if c.cover.isEmpty { c.cover = palette }
        }
    }

    func remove(_ palette: String, from id: String) { edit(id) { $0.palettes.removeAll { $0 == palette } } }

    /// Moves a collection up (negative) or down in the list.
    func move(_ id: String, by step: Int) {
        guard let i = collections.firstIndex(where: { $0.id == id }) else { return }
        let j = max(0, min(collections.count - 1, i + step))
        guard i != j else { return }
        let c = collections.remove(at: i)
        collections.insert(c, at: j)
    }

    /// Moves a palette inside its collection.
    func move(_ palette: String, in id: String, by step: Int) {
        edit(id) { c in
            guard let i = c.palettes.firstIndex(of: palette) else { return }
            let j = max(0, min(c.palettes.count - 1, i + step))
            guard i != j else { return }
            c.palettes.insert(c.palettes.remove(at: i), at: j)
        }
    }

    func delete(_ id: String) { collections.removeAll { $0.id == id } }

    /// Writes library/collections.json (only that file); refuses while a collection rule fails.
    func save() throws {
        guard issues.isEmpty else { throw InvalidCollections() }
        try CollectionsWriter.encode(collections).write(to: url, options: .atomic)
        saved = collections
    }
}
