import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import Observation
import SwiftUI

/// The palette editor of curator mode (doc 04 10.2, screen 29) for one draft in the queue: its name, tags and
/// lens, source and accent marker, and the live quality checklist from LibraryValidator. Every edit is written to the
/// draft at once.
@Observable @MainActor final class CuratorEditor {
    @ObservationIgnored unowned let service: CuratorService
    let draftID: UUID
    /// The suggestion Tab has moved to.
    private(set) var focusedSuggestion: TagSuggestion?

    @ObservationIgnored private var suggestionCache: (palette: Palette, list: [TagSuggestion])?

    /// Nil when the draft is already gone.
    init?(service: CuratorService, draftID: UUID) {
        guard let d = service.draft(draftID) else { return nil }
        self.service = service
        self.draftID = draftID
        last = d
    }

    /// The draft as it is now (a removed draft reads as the last one seen).
    var draft: CuratorDraft {
        if let d = service.draft(draftID) { last = d; return d }
        return last
    }
    @ObservationIgnored private var last: CuratorDraft

    private func mutate(_ change: (inout CuratorDraft) -> Void) {
        guard var d = service.draft(draftID) else { return }
        change(&d)
        service.update(d)
    }

    var name: String {
        get { draft.name }
        set { mutate { $0.name = newValue } }
    }
    var sourceKind: SourceKind {
        get { draft.sourceKind }
        set { mutate { $0.sourceKind = newValue } }
    }
    var sourceNote: String {
        get { draft.sourceNote }
        set { mutate { $0.sourceNote = newValue } }
    }
    var accentToneID: UUID? {
        get { draft.accentToneID }
        set { mutate { $0.accentToneID = newValue } }
    }
    var lens: [String: LensValue] { draft.lens }
    var tagSet: FileTags { draft.tags }

    var library: CuratorLibrary? { service.library }
    var data: TopicData? { library?.data }
    /// B93: the id the draft was given in the queue, the one Accept writes.
    var nextID: String { draft.paletteID ?? library?.nextID ?? "" }
    var fileName: String { nextID + ".json" }
    /// The id shown beside the name: the same id.
    var queueID: String { service.queueID(of: draft) }

    /// The palette as it looks, the dials applied.
    var palette: Palette { draft.palette.displayed }

    // MARK: Tags

    func tags(_ facet: Facet) -> [String] { Self.values(tagSet, facet) }

    nonisolated static func values(_ t: FileTags, _ facet: Facet) -> [String] {
        switch facet {
        case .mood: t.mood
        case .season: t.season
        case .material: t.material
        case .place: t.place
        case .era: t.era
        case .light: t.light
        case .audience: t.audience
        case .industry: t.industry
        }
    }

    nonisolated static func set(_ t: inout FileTags, _ facet: Facet, _ values: [String]) {
        switch facet {
        case .mood: t.mood = values
        case .season: t.season = values
        case .material: t.material = values
        case .place: t.place = values
        case .era: t.era = values
        case .light: t.light = values
        case .audience: t.audience = values
        case .industry: t.industry = values
        }
    }

    /// Adds a tag; an industry gets a lens at once (the given one, else fit), since h6 needs one.
    func addTag(_ facet: Facet, _ id: String, lens value: LensValue? = nil) {
        guard !tags(facet).contains(id) else { return }
        mutate { d in
            Self.set(&d.tags, facet, Self.values(d.tags, facet) + [id])
            if facet == .industry { d.lens[id] = value ?? .fit }
        }
    }

    func removeTag(_ facet: Facet, _ id: String) {
        mutate { d in
            Self.set(&d.tags, facet, Self.values(d.tags, facet).filter { $0 != id })
            if facet == .industry { d.lens[id] = nil }
        }
    }

    func setLens(_ industry: String, _ value: LensValue) {
        guard tagSet.industry.contains(industry) else { return }
        mutate { $0.lens[industry] = value }
    }

    // MARK: Suggestions (doc 04 4.2 and 10.3)

    var suggestions: [TagSuggestion] {
        let p = palette
        guard let data else { return [] }
        if let c = suggestionCache, c.palette == p { return c.list }
        let list = TagSuggestions.suggest(for: p, data: data)
        suggestionCache = (p, list)
        return list
    }

    /// Adds or removes a suggested tag; an industry takes the suggestion's lens.
    func toggle(_ s: TagSuggestion) {
        if tags(s.facet).contains(s.id) { removeTag(s.facet, s.id) } else { addTag(s.facet, s.id, lens: s.lens) }
    }

    /// Tab: the next suggestion, round to the first after the last.
    func nextSuggestion() {
        let list = suggestions
        guard !list.isEmpty else { focusedSuggestion = nil; return }
        if let f = focusedSuggestion, let i = list.firstIndex(of: f) {
            focusedSuggestion = list[(i + 1) % list.count]
        } else {
            focusedSuggestion = list[0]
        }
    }

    /// Space: toggles the suggestion Tab moved to.
    func toggleFocusedSuggestion() {
        guard let f = focusedSuggestion, suggestions.contains(f) else { return }
        toggle(f)
    }

    /// The tag rows the panel draws, one per facet in file order: the tags, then the suggestions not yet taken.
    var rows: [CuratorTagRow] {
        let list = suggestions
        return CuratorTagRow.facets.map { facet in
            var chips = tags(facet).map { id in
                CuratorChip(facet: facet, id: id, selected: true,
                            weak: list.first { $0.facet == facet && $0.id == id }?.weak ?? false,
                            lens: facet == .industry ? lens[id] : nil, suggestion: list.first { $0.facet == facet && $0.id == id })
            }
            for s in list where s.facet == facet && !tags(facet).contains(s.id) {
                chips.append(CuratorChip(facet: facet, id: s.id, selected: false, weak: s.weak, lens: s.lens, suggestion: s))
            }
            let taken = Set(tags(facet))
            let more = vocabulary(facet).filter { !taken.contains($0) }
            return CuratorTagRow(facet: facet, chips: chips, more: more)
        }
    }

    /// Every word the facet allows: the vocabulary group, or the industries.
    func vocabulary(_ facet: Facet) -> [String] {
        guard let data else { return [] }
        return facet == .industry ? data.industries.map(\.id)
            : data.vocabulary.filter { $0.group.rawValue == facet.rawValue }.map(\.id)
    }

    // MARK: The file

    /// The palette file as Accept would write it (doc 04 3): tones from the palette as it looks, weights to two
    /// places summing to 1.00, the accent marker, tags in vocabulary order of entry, lens for every industry.
    func file(added: String) -> PaletteFile { Self.file(for: draft, id: nextID, added: added) }

    static func file(for draft: CuratorDraft, id: String, added: String) -> PaletteFile {
        let p = draft.palette.displayed.normalisedWeights()
        let weights = roundedWeights(p.tones.map(\.weight))
        let tones = zip(p.tones, weights).map { tone, w in
            FileTone(oklch: rounded(tone.color), weight: w, accent: tone.id == draft.accentToneID ? true : nil)
        }
        return PaletteFile(id: id, name: draft.name.trimmingCharacters(in: .whitespacesAndNewlines), tones: tones,
                           tags: draft.tags, lens: draft.lens.filter { draft.tags.industry.contains($0.key) },
                           source: FileSource(kind: draft.sourceKind,
                                              note: draft.sourceNote.trimmingCharacters(in: .whitespacesAndNewlines)),
                           curator: CuratorService.curatorName, added: added, revision: 1)
    }

    /// L and C to four places, h to two, h kept below 360.
    static func rounded(_ c: OKLCH) -> [Double] {
        func r(_ x: Double, _ places: Double) -> Double { (x * places).rounded() / places }
        var h = r(c.h, 100)
        if h >= 360 { h -= 360 }
        return [r(c.L, 10_000), r(max(0, c.C), 10_000), h]
    }

    /// Weights to two places; the rounding remainder goes to the largest weight, so they sum to 1.00.
    static func roundedWeights(_ w: [Double]) -> [Double] {
        guard !w.isEmpty else { return [] }
        var r = w.map { ($0 * 100).rounded() / 100 }
        let rest = (100 - r.reduce(0) { $0 + ($1 * 100).rounded() }) / 100
        if let i = r.indices.max(by: { r[$0] < r[$1] }) { r[i] = ((r[i] + rest) * 100).rounded() / 100 }
        return r
    }

    static func today(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    // MARK: Checklist (doc 04 8)

    /// The draft's issues from LibraryValidator against the library (one pass).
    var issues: [LibraryIssue] { service.issues(for: draft) }

    /// One row per rule, hard ones first.
    var checklist: [CuratorCheck] {
        let issues = issues
        let draft = file(added: Self.today())
        return CuratorCheck.rules.map { rule in
            let mine = issues.filter { $0.rule == rule }
            let state: CuratorCheck.State = mine.isEmpty ? .pass : (rule.isWarning ? .warn : .fail)
            return CuratorCheck(rule: rule, state: state, value: mine.first?.message ?? CuratorCheck.passValue(rule, draft))
        }
    }

    var hardFailures: [CuratorCheck] { checklist.filter { $0.state == .fail } }
    var canAccept: Bool { library != nil && !issues.contains { !$0.isWarning } }
}

/// A row of the tag panel: label, chips, and the + menu with the facet's other words.
struct CuratorTagRow: Hashable {
    static let facets: [Facet] = [.mood, .light, .season, .material, .place, .era, .audience, .industry]
    let facet: Facet
    let chips: [CuratorChip]
    let more: [String]

    var title: String { facet.rawValue.prefix(1).uppercased() + facet.rawValue.dropFirst() }
}

struct CuratorChip: Hashable {
    let facet: Facet
    let id: String
    let selected: Bool
    /// A word the suggestions added although it does not fit (doc 04 4.2).
    let weak: Bool
    let lens: LensValue?
    let suggestion: TagSuggestion?

    var title: String {
        guard facet == .industry, let lens else { return id }
        return "\(id) · \(lens.title)"
    }
}

extension LensValue {
    var title: String { self == .fit ? "fit" : "stand-out" }
}

extension SourceKind {
    /// As screen 29's footer writes it: "own work".
    var title: String {
        switch self {
        case .original: "own work"
        case .reference: "reference"
        case .historical: "historical"
        }
    }
}

/// One checklist row.
struct CuratorCheck: Hashable {
    enum State: Hashable { case pass, warn, fail }
    static let rules: [Rule] = [.h1Schema, .h2Tones, .h3Gamut, .h4Distinct, .h5Tags, .h6Lens, .h7Name, .h8Source,
                                .w1NearDuplicate, .w2TagDisagreement, .w3NotUIReady, .w4Crowded]
    let rule: Rule
    let state: State
    /// The mono value at the end of the row: what passed, or the first issue.
    let value: String

    var title: String {
        switch rule {
        case .h1Schema: "File and id"
        case .h2Tones: "3 to 8 tones, weights sum to 1"
        case .h3Gamut: "Inside Display P3"
        case .h4Distinct: "Tones are distinct"
        case .h5Tags: "Two moods and one more tag"
        case .h6Lens: "Every industry has a lens"
        case .h7Name: "Name is unique"
        case .h8Source: "Source"
        case .w1NearDuplicate: "No near duplicate"
        case .w2TagDisagreement: "Moods agree with the colours"
        case .w3NotUIReady: "Text pair at 4.5 or more"
        case .w4Crowded: "Not crowded"
        case .collection: "Collections"
        }
    }

    static func passValue(_ rule: Rule, _ f: PaletteFile) -> String {
        switch rule {
        case .h1Schema: f.id
        case .h2Tones: "\(f.tones.count) tones"
        case .h3Gamut: "all \(f.tones.count)"
        case .h5Tags:
            "\(f.tags.facets.reduce(0) { $0 + $1.values.count }) tags"
        case .h6Lens: f.tags.industry.isEmpty ? "none" : "\(f.tags.industry.count)"
        case .h7Name: f.name
        case .h8Source: f.source.kind.title
        default: ""
        }
    }
}

/// The editor's keys (doc 04 10.3): Return (and ⌘Return as screen 29 draws) accept, Delete reject, Tab through
/// the suggestions, Space toggles the one Tab is on, arrow keys move through the queue.
enum CuratorKey {
    enum Action: Hashable, Sendable { case accept, reject, nextSuggestion, toggleSuggestion, next, previous }

    /// Audit 2, I22: whether the curator takes a key. Never while the name is edited or a sheet or alert is over the
    /// window, and Tab and Space only when there is a suggestion to work: otherwise they go on to the window (the
    /// key-view loop, a focused button) instead of being swallowed.
    static func takes(_ action: Action, renaming: Bool, hasEditor: Bool, hasSuggestions: Bool,
                      overlayOpen: Bool) -> Bool {
        guard !renaming, !overlayOpen else { return false }
        switch action {
        case .nextSuggestion, .toggleSuggestion: return hasEditor && hasSuggestions
        case .accept, .reject: return hasEditor
        case .next, .previous: return true
        }
    }

    static func action(key: KeyEquivalent, modifiers: EventModifiers) -> Action? {
        let mods = modifiers.intersection([.shift, .option, .command, .control])
        switch key {
        case .return where mods.isEmpty || mods == .command: return .accept
        case .delete where mods.isEmpty, .deleteForward where mods.isEmpty: return .reject
        case .tab where mods.isEmpty: return .nextSuggestion
        case .space where mods.isEmpty: return .toggleSuggestion
        case .downArrow where mods.isEmpty: return .next
        case .upArrow where mods.isEmpty: return .previous
        default: return nil
        }
    }
}

// MARK: Session

extension PaletteSession {
    /// "Send to curator" (Palette menu): the open palette joins the intake queue (or updates its draft) and the
    /// curator screen opens. Only in curator mode, with the repo folder chosen.
    @discardableResult func sendToCurator(_ service: CuratorService) -> Bool {
        guard service.isOn, let doc = document else { return false }
        guard service.repo != nil || service.ensureRepo() != nil else { return false }
        var accent: UUID?
        if case .tone(let id) = doc.roles.accent { accent = id }
        service.send(palette: doc.palette, name: doc.name, documentID: doc.id, accentToneID: accent)
        destination = .curator
        return true
    }
}
