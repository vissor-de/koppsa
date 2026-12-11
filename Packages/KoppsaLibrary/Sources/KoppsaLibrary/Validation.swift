import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

/// One problem found in the library (doc 04, 8).
public struct LibraryIssue: Sendable, Hashable, Codable {
    public let file: String
    public let rule: Rule
    public let message: String
    public let isWarning: Bool

    public init(file: String, rule: Rule, message: String, isWarning: Bool) {
        self.file = file
        self.rule = rule
        self.message = message
        self.isWarning = isWarning
    }
}

/// Hard rules h1 to h8 (doc 04, 8.1), warnings w1 to w4 (8.2) and the collections check, in report order.
public enum Rule: String, Sendable, Hashable, Codable, CaseIterable {
    case h1Schema, h2Tones, h3Gamut, h4Distinct, h5Tags, h6Lens, h7Name, h8Source
    case w1NearDuplicate, w2TagDisagreement, w3NotUIReady, w4Crowded
    case collection

    public var isWarning: Bool {
        switch self {
        case .w1NearDuplicate, .w2TagDisagreement, .w3NotUIReady, .w4Crowded: true
        default: false
        }
    }

    // Safe: self is one of allCases.
    var order: Int { Rule.allCases.firstIndex(of: self)! }
}

/// An editorial collection in `library/collections.json` (doc 04, 5.2).
public struct Collection: Sendable, Hashable, Codable {
    public var id: String
    public var title: String
    public var description: String
    public var palettes: [String]
    public var cover: String

    public init(id: String, title: String, description: String, palettes: [String], cover: String) {
        self.id = id
        self.title = title
        self.description = description
        self.palettes = palettes
        self.cover = cover
    }
}

public enum LibraryValidator {
    static let weightTolerance = 0.005
    static let minWeight = 0.03
    static let toneRange = 3...8
    /// Below this paletteDistance two palettes count as one (w1).
    public static let nearDuplicate = 0.04
    static let tagDisagreement = -1.0
    static let textContrast = 4.5
    static let accentContrast = 3.0
    static let crowdedDistance = 0.06
    static let crowdedLimit = 15
    static let collectionsFile = "collections.json"

    // MARK: - Public API

    /// The rules that need only this file: h1 to h8 (without uniqueness across files), w2 and w3.
    public static func validate(file: PaletteFile, fileName: String, data: TopicData) -> [LibraryIssue] {
        sorted(single(file, fileName: fileName, data: data))
    }

    /// Single-file rules for every file, plus uniqueness, w1, w4 and collections.
    public static func validate(library: [String: PaletteFile], retiredIDs: Set<String>, collections: [Collection],
                                data: TopicData) -> [LibraryIssue] {
        var issues = [LibraryIssue]()
        let names = library.keys.sorted()
        // Safe: names are the library's own keys.
        for name in names { issues += single(library[name]!, fileName: name, data: data) }

        // h1: ids unique across palettes and retired ids.
        var seenIDs = [String: String]()
        for name in names {
            // Safe: names are the library's own keys.
            let f = library[name]!
            if retiredIDs.contains(f.id) {
                issues.append(hard(name, .h1Schema, "id “\(f.id)” was retired and can’t be reused"))
            }
            if let other = seenIDs[f.id] {
                issues.append(hard(name, .h1Schema, "id “\(f.id)” is also used by \(other)"))
            } else {
                seenIDs[f.id] = name
            }
        }

        // h7: names unique, case-insensitive (reported on every file after the first).
        var seenNames = [String: String]()
        for name in names {
            // Safe: names are the library's own keys.
            let key = library[name]!.name.lowercased()
            if let other = seenNames[key] {
                issues.append(hard(name, .h7Name, "name “\(library[name]!.name)” is already used by \(other)"))
            } else {
                seenNames[key] = name
            }
        }

        // w1 and w4 over the palettes the engine can build, in id order.
        let built = names.compactMap { name -> (name: String, file: PaletteFile, palette: Palette, labs: [OKLab])? in
            // Safe: names are the library's own keys.
            guard let p = buildable(library[name]!) else { return nil }
            return (name, library[name]!, p, p.tones.map { $0.color.mapped(to: .sRGB).lab })
        }.sorted { $0.file.id != $1.file.id ? $0.file.id < $1.file.id : $0.name < $1.name }
        for j in built.indices {
            for i in 0..<j {
                let d = Proposals.paletteDistance(built[i].palette, built[j].palette)
                if d < nearDuplicate {
                    issues.append(warning(built[j].name, .w1NearDuplicate,
                                          "near-duplicate of \(built[i].file.id) (paletteDistance \(format(d)) < \(format(nearDuplicate)))"))
                }
            }
        }
        let signatures = built.map(\.palette.signature)
        for j in built.indices {
            let near = signatures.indices.filter { $0 != j && signatures[$0].distance(to: signatures[j]) <= crowdedDistance }.count
            if near > crowdedLimit {
                issues.append(warning(built[j].name, .w4Crowded,
                                      "\(near) other palettes within signatureDistance \(format(crowdedDistance)) (limit \(crowdedLimit))"))
            }
        }

        issues += collectionIssues(collections, ids: Set(library.values.map(\.id)), retiredIDs: retiredIDs)
        return sorted(issues)
    }

    /// The collection rules on their own (collections.json against the palette ids and retired ids).
    public static func validate(collections: [Collection], paletteIDs: Set<String>, retiredIDs: Set<String>) -> [LibraryIssue] {
        sorted(collectionIssues(collections, ids: paletteIDs, retiredIDs: retiredIDs))
    }

    static func collectionIssues(_ collections: [Collection], ids: Set<String>, retiredIDs: Set<String>) -> [LibraryIssue] {
        var issues = [LibraryIssue]()
        var seenCollections = Set<String>()
        for c in collections {
            if !seenCollections.insert(c.id).inserted {
                issues.append(hard(collectionsFile, .collection, "collection id “\(c.id)” is used twice"))
            }
            for p in c.palettes {
                if retiredIDs.contains(p) {
                    issues.append(hard(collectionsFile, .collection, "collection “\(c.id)” names retired palette “\(p)”"))
                } else if !ids.contains(p) {
                    issues.append(hard(collectionsFile, .collection, "collection “\(c.id)” names missing palette “\(p)”"))
                }
            }
            if !c.palettes.contains(c.cover) {
                issues.append(hard(collectionsFile, .collection, "collection “\(c.id)” cover “\(c.cover)” is not one of its palettes"))
            }
        }
        return issues
    }

    // MARK: - One draft against a library (curator mode)

    /// An existing library prepared once for validating drafts against it: each file's engine palette and
    /// signature are built here, not on every check.
    public struct DraftLibrary: Sendable {
        struct Entry: Sendable {
            let name: String
            let file: PaletteFile
            let palette: Palette?
            let signature: MoodSignature?
        }
        let entries: [Entry]
        let retiredIDs: Set<String>
        let data: TopicData

        public init(library: [String: PaletteFile], retiredIDs: Set<String>, data: TopicData) {
            entries = library.keys.sorted().map { name in
                // Safe: names are the library's own keys.
                let p = buildable(library[name]!)
                return Entry(name: name, file: library[name]!, palette: p, signature: p?.signature)
            }
            self.retiredIDs = retiredIDs
            self.data = data
        }
    }

    /// The issues `validate(library:retiredIDs:collections:data:)` reports for `fileName` when the draft is added
    /// to the library under that name (a file of that name in the library is replaced). The near-duplicate and
    /// crowded checks compare the draft with each library palette once: n comparisons, never every pair.
    public static func validate(draft: PaletteFile, fileName: String, against library: DraftLibrary) -> [LibraryIssue] {
        var issues = single(draft, fileName: fileName, data: library.data)
        let others = library.entries.filter { $0.name != fileName }

        // h1: a retired id; an id a file with an earlier name already uses.
        if library.retiredIDs.contains(draft.id) {
            issues.append(hard(fileName, .h1Schema, "id “\(draft.id)” was retired and can’t be reused"))
        }
        if let first = others.first(where: { $0.file.id == draft.id && $0.name < fileName }) {
            issues.append(hard(fileName, .h1Schema, "id “\(draft.id)” is also used by \(first.name)"))
        }
        // h7: a name an earlier file already uses, case ignored.
        let key = draft.name.lowercased()
        if let first = others.first(where: { $0.file.name.lowercased() == key && $0.name < fileName }) {
            issues.append(hard(fileName, .h7Name, "name “\(draft.name)” is already used by \(first.name)"))
        }

        // w1 (reported on the later of the two in id order) and w4.
        if let p = buildable(draft) {
            for o in others {
                guard let op = o.palette else { continue }
                let earlier = o.file.id != draft.id ? o.file.id < draft.id : o.name < fileName
                guard earlier else { continue }
                let d = Proposals.paletteDistance(op, p)
                if d < nearDuplicate {
                    issues.append(warning(fileName, .w1NearDuplicate,
                                          "near-duplicate of \(o.file.id) (paletteDistance \(format(d)) < \(format(nearDuplicate)))"))
                }
            }
            let signature = p.signature
            let near = others.filter { $0.signature.map { $0.distance(to: signature) <= crowdedDistance } ?? false }.count
            if near > crowdedLimit {
                issues.append(warning(fileName, .w4Crowded,
                                      "\(near) other palettes within signatureDistance \(format(crowdedDistance)) (limit \(crowdedLimit))"))
            }
        }
        return sorted(issues)
    }

    /// The same, preparing the library in the call.
    public static func validate(draft: PaletteFile, fileName: String, library: [String: PaletteFile],
                                retiredIDs: Set<String>, data: TopicData) -> [LibraryIssue] {
        validate(draft: draft, fileName: fileName, against: DraftLibrary(library: library, retiredIDs: retiredIDs, data: data))
    }

    // MARK: - Single-file rules

    static func single(_ f: PaletteFile, fileName: String, data: TopicData) -> [LibraryIssue] {
        var issues = [LibraryIssue]()
        func fail(_ rule: Rule, _ message: String) { issues.append(hard(fileName, rule, message)) }

        // h1
        if f.schema != PaletteFile.currentSchema { fail(.h1Schema, "schema \(f.schema) is not 1") }
        if f.id.range(of: #"^kp-[0-9]{4}$"#, options: .regularExpression) == nil {
            fail(.h1Schema, "id “\(f.id)” is not kp- followed by four digits")
        }
        if fileName != f.id + ".json" { fail(.h1Schema, "file name “\(fileName)” does not match id “\(f.id)”") }
        if !isISODate(f.added) { fail(.h1Schema, "added “\(f.added)” is not a valid yyyy-MM-dd date") }
        if f.revision < 1 { fail(.h1Schema, "revision \(f.revision) is below 1") }
        if f.curator.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { fail(.h1Schema, "curator is empty") }

        // h2
        if !toneRange.contains(f.tones.count) { fail(.h2Tones, "\(f.tones.count) tones, expected 3 to 8") }
        for (i, t) in f.tones.enumerated() {
            let n = i + 1
            guard t.oklch.count == 3 else {
                fail(.h2Tones, "tone \(n) oklch has \(t.oklch.count) numbers, expected 3")
                continue
            }
            let (L, C, h) = (t.oklch[0], t.oklch[1], t.oklch[2])
            if !(0...1).contains(L) { fail(.h2Tones, "tone \(n) L \(L) is outside 0...1") }
            if !(C >= 0) { fail(.h2Tones, "tone \(n) C \(C) is below 0") }
            if !(h >= 0 && h < 360) { fail(.h2Tones, "tone \(n) h \(h) is outside 0..<360") }
            if t.weight < minWeight { fail(.h2Tones, "tone \(n) weight \(format(t.weight)) is below \(format(minWeight))") }
        }
        let sum = f.tones.reduce(0) { $0 + $1.weight }
        if abs(sum - 1) > weightTolerance + 1e-9 { fail(.h2Tones, "weights sum to \(format(sum)), expected 1.00 ± 0.005") }
        let accents = f.tones.filter { $0.accent == true }.count
        if accents > 1 { fail(.h2Tones, "\(accents) tones marked accent, at most 1 allowed") }

        // h3 and h4, on tones with three numbers.
        let colours = f.tones.enumerated().compactMap { i, t -> (Int, OKLCH)? in
            t.oklch.count == 3 ? (i + 1, OKLCH(L: t.oklch[0], C: t.oklch[1], h: t.oklch[2])) : nil
        }
        for (n, c) in colours where !c.isInGamut(.displayP3) {
            fail(.h3Gamut, "tone \(n) oklch(\(format(c.L)) \(format(c.C)) \(format(c.h))) is outside Display P3")
        }
        for a in colours.indices {
            for b in colours.indices where b > a {
                let d = colours[a].1.lab.distance(to: colours[b].1.lab)
                if d < Threshold.distinct {
                    fail(.h4Distinct, "tones \(colours[a].0) and \(colours[b].0) are ΔE_OK \(format(d)) apart, below \(format(Threshold.distinct))")
                }
            }
        }

        // h5
        if f.tags.mood.count < 2 { fail(.h5Tags, "\(f.tags.mood.count) mood tags, at least 2 required") }
        if f.tags.facets.filter({ $0.name != "mood" }).allSatisfy({ $0.values.isEmpty }) {
            fail(.h5Tags, "no tag outside mood, at least 1 required")
        }
        let groups = Dictionary(grouping: data.vocabulary, by: \.group).mapValues { Set($0.map(\.id)) }
        let industries = Set(data.industries.map(\.id))
        for facet in f.tags.facets {
            let known: Set<String>
            let place: String
            if facet.name == "industry" {
                known = industries
                place = "industries.json"
            } else {
                // Safe: every facet but industry (handled above) is a VocabularyGroup name.
                known = groups[VocabularyGroup(rawValue: facet.name)!] ?? []
                place = "vocabulary group \(facet.name)"
            }
            var seen = Set<String>()
            for value in facet.values {
                if !known.contains(value) { fail(.h5Tags, "tag “\(value)” not in \(place)") }
                if !seen.insert(value).inserted { fail(.h5Tags, "tag “\(value)” appears twice in \(facet.name)") }
            }
        }

        // h6
        for industry in f.tags.industry where f.lens[industry] == nil { fail(.h6Lens, "industry “\(industry)” has no lens value") }
        for key in f.lens.keys.sorted() where !f.tags.industry.contains(key) {
            fail(.h6Lens, "lens key “\(key)” is not an industry tag")
        }

        // h7 (uniqueness is a library rule)
        let words = f.name.split(whereSeparator: \.isWhitespace).count
        if !(1...3).contains(words) { fail(.h7Name, "name “\(f.name)” has \(words) words, expected 1 to 3") }

        // h8
        if f.source.kind == .historical && f.source.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fail(.h8Source, "historical source needs a note")
        }

        // w2 and w3 need an engine palette.
        if let palette = buildable(f) {
            for mood in f.tags.mood where groups[.mood]?.contains(mood) == true {
                let s = Proposals.score(palette, target: singleWordTarget(mood, data: data), library: false)
                if s < tagDisagreement {
                    issues.append(warning(fileName, .w2TagDisagreement,
                                          "mood tag “\(mood)” scores \(format(s)), below \(format(tagDisagreement))"))
                }
            }
            if let reason = notUIReady(palette) { issues.append(warning(fileName, .w3NotUIReady, reason)) }
        }
        return issues
    }

    // MARK: - Helpers

    /// The engine palette, when the file's tones can form one (3 numbers each, a tone count the engine accepts).
    static func buildable(_ f: PaletteFile) -> Palette? {
        guard f.tones.allSatisfy({ $0.oklch.count == 3 }) else { return nil }
        return try? f.palette()
    }

    /// Doc 04, 4.2 step 1: a single-word MoodTarget (doc 03, 7).
    static func singleWordTarget(_ id: String, data: TopicData) -> MoodTarget {
        let term = MatchedTerm(id: id, kind: .vocabulary, modifier: .none, span: TextSpan(start: 0, length: id.count), method: .exact)
        return TargetBuilder.build(ParseResult(text: id, matched: [term], ignored: []), data: data).plain
    }

    /// Doc 04, 6: default role mapping, text on background >= 4.5, accent >= 3.0, no synthesised tones.
    /// Returns why the palette is not UI ready, or nil when it is.
    static func notUIReady(_ p: Palette) -> String? {
        let map = Roles.automatic(for: p)
        let sources: [(String, RoleSource)] = [("background", map.background), ("surface", map.surface), ("text", map.text),
                                               ("accent", map.accent), ("highlight", map.highlight)]
        if let synthesised = sources.first(where: { if case .synthesised = $0.1 { true } else { false } }) {
            return "default \(synthesised.0) role needs a synthesised tone"
        }
        let bg = Roles.color(map.background, in: p)
        let text = WCAG.ratio(Roles.color(map.text, in: p), bg)
        if text < textContrast { return "text on background is \(format(text)):1, below \(format(textContrast)):1" }
        let accent = WCAG.ratio(Roles.color(map.accent, in: p), bg)
        if accent < accentContrast { return "accent on background is \(format(accent)):1, below \(format(accentContrast)):1" }
        return nil
    }

    static func isISODate(_ s: String) -> Bool {
        guard s.range(of: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#, options: .regularExpression) != nil else { return false }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        f.isLenient = false
        guard let date = f.date(from: s) else { return false }
        return f.string(from: date) == s
    }

    static func format(_ x: Double) -> String { PaletteFileWriter.number(x, decimals: x.magnitude < 1 ? 3 : 2) }

    static func hard(_ file: String, _ rule: Rule, _ message: String) -> LibraryIssue {
        LibraryIssue(file: file, rule: rule, message: message, isWarning: false)
    }

    static func warning(_ file: String, _ rule: Rule, _ message: String) -> LibraryIssue {
        LibraryIssue(file: file, rule: rule, message: message, isWarning: true)
    }

    /// By file, then rule order, then message.
    public static func sorted(_ issues: [LibraryIssue]) -> [LibraryIssue] {
        issues.sorted {
            if $0.file != $1.file { return $0.file < $1.file }
            if $0.rule != $1.rule { return $0.rule.order < $1.rule.order }
            return $0.message < $1.message
        }
    }
}
