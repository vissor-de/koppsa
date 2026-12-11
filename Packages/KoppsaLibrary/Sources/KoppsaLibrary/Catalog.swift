import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

/// The facets of doc 04, 4.1, in display order.
public enum Facet: String, Sendable, Hashable, Codable, CaseIterable {
    case mood, season, material, place, era, light, audience, industry

    /// The palette's tags for this facet, in file order.
    func tags(_ t: FileTags) -> [String] {
        switch self {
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
}

/// A browsable set of palettes (doc 04, 5).
public enum CollectionRef: Sendable, Hashable, Codable {
    case all
    case facet(Facet, id: String)
    case editorial(id: String)
}

/// An automatic collection: one vocabulary word or industry with enough tagged palettes (doc 04, 5.1).
public struct FacetCollection: Sendable, Hashable, Codable {
    public let ref: CollectionRef
    public let title: String
    public let count: Int

    public init(ref: CollectionRef, title: String, count: Int) {
        self.ref = ref
        self.title = title
        self.count = count
    }
}

/// The filter bar (doc 04, 6.1). nil means any. The base filter selects light or dark; mid palettes appear only
/// under any, so `.mid` matches nothing.
public struct LibraryFilters: Sendable, Hashable, Codable {
    public var toneCount: Int?
    public var base: FilterFlags.Base?
    public var intensity: FilterFlags.Intensity?
    public var temperature: FilterFlags.TemperatureBand?
    public var contrast: FilterFlags.ContrastBand?
    public var uiReadyOnly: Bool
    /// A free temperature range (screen 69's "Or pick a range") on the -1 to 1 scale, bounds included; it replaces
    /// the band while set.
    public var temperatureRange: ClosedRange<Double>?

    public init(toneCount: Int? = nil, base: FilterFlags.Base? = nil, intensity: FilterFlags.Intensity? = nil,
                temperature: FilterFlags.TemperatureBand? = nil, contrast: FilterFlags.ContrastBand? = nil,
                uiReadyOnly: Bool = false, temperatureRange: ClosedRange<Double>? = nil) {
        self.toneCount = toneCount
        self.base = base
        self.intensity = intensity
        self.temperature = temperature
        self.contrast = contrast
        self.uiReadyOnly = uiReadyOnly
        self.temperatureRange = temperatureRange
    }

    /// All filters combine with AND; `temperature` is the palette's mood temperature, for a free range.
    public func accepts(_ f: FilterFlags, temperature t: Double) -> Bool {
        if let temperatureRange, !temperatureRange.contains(t) { return false }
        return accepts(f)
    }

    /// All filters but a free temperature range combine with AND.
    public func accepts(_ f: FilterFlags) -> Bool {
        if let toneCount, f.toneCount != toneCount { return false }
        if let base, base == .mid || f.base != base { return false }
        if let intensity, f.intensity != intensity { return false }
        if let temperature, f.temperature != temperature { return false }
        if let contrast, f.contrast != contrast { return false }
        if uiReadyOnly && !f.uiReady { return false }
        return true
    }
}

/// What the search field holds (doc 04, 7.2).
public enum SearchInput: Sendable, Hashable {
    case words(String)
    case colour(OKLCH)
    case similar(id: String, mode: SimilarityMode = .whole)
}

/// What a similar search compares (build plan H6): the whole palette (paletteDistance), the mood signature
/// (signatureDistance) or the chromatic hues only (`LibraryCatalog.hueDistance`).
public enum SimilarityMode: String, Sendable, Hashable, Codable, CaseIterable {
    case whole, mood, hues
}

/// One search result. `rank` is the 1-based position in the results; `detail` is the number of terms matched
/// (words), the closest tone's ΔE_OK (colour) or the paletteDistance (similar).
public struct SearchHit: Sendable, Hashable, Codable {
    public let id: String
    public let rank: Double
    public let detail: Double

    public init(id: String, rank: Double, detail: Double) {
        self.id = id
        self.rank = rank
        self.detail = detail
    }
}

/// The in-memory query layer over a library bundle (doc 04, 5 to 7). Every query is a linear scan.
public struct LibraryCatalog: Sendable {
    public let bundle: LibraryBundle
    public let data: TopicData
    /// Engine palettes, in entry (id) order.
    public let palettes: [Palette]
    let entries: [LibraryEntry]
    let index: [String: Int]
    /// Per entry: sRGB-mapped OKLab per tone (what paletteDistance and colour search compare).
    let labs: [[OKLab]]
    let signatures: [MoodSignature]
    /// Per entry: every tag of every facet.
    let tagSets: [Set<String>]
    /// Per entry: the folded whole words of the name.
    let nameWords: [Set<String>]
    /// Per facet and tag ID: member indices in collection order.
    let facetMembers: [Facet: [String: [Int]]]
    let titles: [Facet: [String: String]]
    let industryIDs: Set<String>
    let vocabularyGroups: [String: Facet]

    public init(bundle: LibraryBundle, data: TopicData) throws {
        self.bundle = bundle
        self.data = data
        let entries = bundle.entries.sorted { $0.file.id < $1.file.id }
        self.entries = entries
        palettes = try entries.map { try $0.file.palette() }
        index = Dictionary(entries.enumerated().map { ($0.element.file.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
        labs = palettes.map(Proposals.distanceLabs)
        signatures = entries.map(\.signature)
        tagSets = entries.map { e in Set(Facet.allCases.flatMap { $0.tags(e.file.tags) }) }
        nameWords = entries.map { Set(Self.words($0.file.name)) }

        var members = [Facet: [String: [Int]]]()
        for facet in Facet.allCases {
            var byTag = [String: [(position: Int, i: Int)]]()
            for (i, e) in entries.enumerated() {
                for (position, tag) in facet.tags(e.file.tags).enumerated() { byTag[tag, default: []].append((position, i)) }
            }
            members[facet] = byTag.mapValues { list in
                list.sorted { a, b in
                    if a.position != b.position { return a.position < b.position }
                    let da = entries[a.i].file.added, db = entries[b.i].file.added
                    if da != db { return da > db }
                    return entries[a.i].file.id < entries[b.i].file.id
                }.map(\.i)
            }
        }
        facetMembers = members

        var titles = [Facet: [String: String]]()
        var groups = [String: Facet]()
        for v in data.vocabulary {
            guard let facet = Facet(rawValue: v.group.rawValue) else { continue }
            titles[facet, default: [:]][v.id] = v.forms.first ?? v.id
            groups[v.id] = facet
        }
        for i in data.industries { titles[.industry, default: [:]][i.id] = i.forms.first ?? i.id }
        self.titles = titles
        vocabularyGroups = groups
        industryIDs = Set(data.industries.map(\.id))
    }

    /// Words of a name or query, case- and accent-insensitive.
    public static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split { !($0.isLetter || $0.isNumber) }.map(String.init)
    }

    public func entry(id: String) -> LibraryEntry? { index[id].map { entries[$0] } }
    public func palette(id: String) -> Palette? { index[id].map { palettes[$0] } }

    // MARK: - Collections (doc 04, 5)

    public static let minimumFacetCount = 5

    /// Words and industries with at least 5 palettes, per facet in display order; inside a facet by count
    /// (largest first), then title. Facets with none are left out.
    public func facetCollections() -> [(facet: Facet, collections: [FacetCollection])] {
        Facet.allCases.compactMap { facet in
            let list = (facetMembers[facet] ?? [:]).compactMap { id, members -> FacetCollection? in
                guard members.count >= Self.minimumFacetCount, let title = titles[facet]?[id] else { return nil }
                return FacetCollection(ref: .facet(facet, id: id), title: title, count: members.count)
            }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.title < $1.title }
            return list.isEmpty ? nil : (facet, list)
        }
    }

    /// collections.json order.
    public func editorialCollections() -> [Collection] { bundle.collections }

    public func ids(in ref: CollectionRef) -> [String] { indices(in: ref).map { entries[$0].file.id } }

    public func ids(in ref: CollectionRef, filters: LibraryFilters) -> [String] {
        indices(in: ref, filters: filters).map { entries[$0].file.id }
    }

    func indices(in ref: CollectionRef) -> [Int] {
        switch ref {
        case .all: Array(entries.indices)
        case let .facet(facet, id): facetMembers[facet]?[id] ?? []
        case let .editorial(id): bundle.collections.first { $0.id == id }?.palettes.compactMap { index[$0] } ?? []
        }
    }

    func indices(in ref: CollectionRef, filters: LibraryFilters) -> [Int] {
        indices(in: ref).filter { filters.accepts(entries[$0].flags, temperature: signatures[$0].temperature) }
    }

    // MARK: - Search (doc 04, 7.2)

    /// "#RGB", "#RRGGBB" (sRGB) or "oklch(L C h)", with L as 0...1 or a percentage, is a colour; anything else is words.
    public static func detect(_ text: String) -> SearchInput {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.range(of: "^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$", options: .regularExpression) != nil, let rgb = RGB(hex: t) {
            return .colour(OKLCH(OKLab(rgb.linear)))
        }
        let number = #"([0-9]*\.?[0-9]+)"#
        let pattern = #"^oklch\(\s*"# + number + #"(%?)\s+"# + number + #"\s+"# + number + #"\s*\)$"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
           let m = regex.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) {
            func group(_ i: Int) -> String { Range(m.range(at: i), in: t).map { String(t[$0]) } ?? "" }
            if var L = Double(group(1)), let C = Double(group(3)), let h = Double(group(4)) {
                if group(2) == "%" { L /= 100 }
                if (0...1).contains(L) { return .colour(OKLCH(L: L, C: C, h: h.truncatingRemainder(dividingBy: 360))) }
            }
        }
        return .words(text)
    }

    public static let colourRadius = 0.08

    /// Audit 6, S21: what the first word search would build on its own, built now on a background thread. Results
    /// and ranking are unchanged.
    public static func prepareSearch() async {
        await Task.detached(priority: .utility) { KeywordInterpreter.prepare() }.value
    }

    public func search(_ input: SearchInput, in ref: CollectionRef = .all, filters: LibraryFilters = .init(),
                       interpreter: some TopicInterpreter = KeywordInterpreter(), limit: Int = 60) async -> [SearchHit] {
        let candidates = indices(in: ref, filters: filters)
        let ordered: [(i: Int, detail: Double)]
        switch input {
        case .words(let text):
            let parse = await interpreter.interpret(text, data: data)
            ordered = words(parse, candidates: candidates)
        case .colour(let c):
            ordered = colour(c, candidates: candidates)
        case .similar(let id, let mode):
            ordered = similar(id, mode: mode, candidates: candidates)
        }
        return ordered.prefix(max(0, limit)).enumerated().map {
            SearchHit(id: entries[$0.element.i].file.id, rank: Double($0.offset + 1), detail: $0.element.detail)
        }
    }

    /// Terms: the matched IDs, then the words the interpreter left unresolved. Ranked by distinct terms matched,
    /// then the doc 03 9.2 score against the combined target, then id.
    func words(_ parse: ParseResult, candidates: [Int]) -> [(i: Int, detail: Double)] {
        var ids = [String]()
        for m in parse.matched where !ids.contains(m.id) { ids.append(m.id) }
        let chars = Array(parse.text)
        var unresolved = [String]()
        for span in parse.ignored {
            let start = max(0, span.start), end = min(chars.count, span.start + span.length)
            guard start < end else { continue }
            for w in Self.words(String(chars[start..<end])) where !unresolved.contains(w) { unresolved.append(w) }
        }
        guard !ids.isEmpty || !unresolved.isEmpty else { return [] }
        let targets = TargetBuilder.build(parse, data: data, lens: .fitIn)
        let target = targets.fitIn ?? targets.plain

        var hits = [(i: Int, count: Int, score: Double)]()
        for i in candidates {
            let count = ids.filter { tagSets[i].contains($0) }.count + unresolved.filter { nameWords[i].contains($0) }.count
            guard count > 0 else { continue }
            hits.append((i, count, Proposals.score(palettes[i], target: target, library: false)))
        }
        return hits.sorted { a, b in
            if a.count != b.count { return a.count > b.count }
            if a.score != b.score { return a.score > b.score }
            return entries[a.i].file.id < entries[b.i].file.id
        }.map { ($0.i, Double($0.count)) }
    }

    /// Palettes with a tone within ΔE_OK 0.08, closest tone first, then id.
    func colour(_ c: OKLCH, candidates: [Int]) -> [(i: Int, detail: Double)] {
        let lab = c.mapped(to: .sRGB).lab
        return candidates.compactMap { i -> (i: Int, detail: Double)? in
            let d = labs[i].map { lab.distance(to: $0) }.min() ?? .infinity
            return d <= Self.colourRadius ? (i, d) : nil
        }.sorted { $0.detail != $1.detail ? $0.detail < $1.detail : entries[$0.i].file.id < entries[$1.i].file.id }
    }

    /// Every other palette by paletteDistance, then id; itself and near-duplicates (below 0.04) left out.
    func similar(_ id: String, mode: SimilarityMode = .whole, candidates: [Int]) -> [(i: Int, detail: Double)] {
        guard let source = index[id] else { return [] }
        return candidates.compactMap { i -> (i: Int, detail: Double)? in
            guard i != source else { return nil }
            switch mode {
            case .whole:
                let d = Proposals.paletteDistance(labs: labs[source], labs[i])
                return d < LibraryValidator.nearDuplicate ? nil : (i, d)
            case .mood:
                return (i, signatures[i].distance(to: signatures[source]))
            case .hues:
                return (i, Self.hueDistance(palettes[source], palettes[i]))
            }
        }.sorted { $0.detail != $1.detail ? $0.detail < $1.detail : entries[$0.i].file.id < entries[$1.i].file.id }
    }

    /// Find similar in library for any palette, in the library or not (build plan H16): every library palette by
    /// the mode's distance (paletteDistance, signatureDistance or hueDistance), then id; nothing is left out, so a
    /// palette identical to a library palette finds it first.
    public func similar(to palette: Palette, mode: SimilarityMode = .whole, limit: Int = .max) -> [SearchHit] {
        let source = Proposals.distanceLabs(palette)
        let signature = palette.signature
        let ordered = entries.indices.map { i -> (i: Int, detail: Double) in
            switch mode {
            case .whole: (i, Proposals.paletteDistance(labs: source, labs[i]))
            case .mood: (i, signatures[i].distance(to: signature))
            case .hues: (i, Self.hueDistance(palette, palettes[i]))
            }
        }.sorted { $0.detail != $1.detail ? $0.detail < $1.detail : entries[$0.i].file.id < entries[$1.i].file.id }
        return ordered.prefix(max(0, limit)).enumerated().map {
            SearchHit(id: entries[$0.element.i].file.id, rank: Double($0.offset + 1), detail: $0.element.detail)
        }
    }

    /// Tones at or above this chroma carry a hue for the hue-only similarity.
    public static let hueChromaFloor = 0.04

    /// Hue-only distance in 0...1 (build plan H6): over A's chromatic tones, the tone-weighted mean of the smallest
    /// circular hue difference to any of B's chromatic tones; averaged with the same from B to A; in degrees
    /// divided by 180. Palettes without chromatic tones are 0 from each other and 1 from anything chromatic.
    public static func hueDistance(_ a: Palette, _ b: Palette) -> Double {
        let ha = chromaticHues(a), hb = chromaticHues(b)
        if ha.isEmpty || hb.isEmpty { return ha.isEmpty && hb.isEmpty ? 0 : 1 }
        return (directedHue(ha, hb) + directedHue(hb, ha)) / 2 / 180
    }

    static func chromaticHues(_ p: Palette) -> [(h: Double, w: Double)] {
        p.tones.filter { $0.color.C >= hueChromaFloor }.map { ($0.color.h, $0.weight) }
    }

    static func directedHue(_ from: [(h: Double, w: Double)], _ to: [(h: Double, w: Double)]) -> Double {
        var sum = 0.0, weights = 0.0
        for t in from {
            var best = 180.0
            for u in to {
                let d = abs((t.h - u.h).truncatingRemainder(dividingBy: 360))
                best = min(best, min(d, 360 - d))
            }
            sum += t.w * best
            weights += t.w
        }
        return weights > 0 ? sum / weights : 0
    }

    // MARK: - Engine interfaces (doc 04, 7.4)

    /// Palettes by signatureDistance (doc 02, 6), then id.
    public func nearestLibraryPalettes(to signature: MoodSignature, limit: Int) -> [Palette] {
        byDistance(to: signature).prefix(max(0, limit)).map { palettes[$0.i] }
    }

    func byDistance(to signature: MoodSignature) -> [(i: Int, d: Double)] {
        // Entries are in id order, so a stable sort on distance keeps id order for ties.
        signatures.enumerated().map { ($0.offset, $0.element.distance(to: signature)) }
            .sorted { $0.d != $1.d ? $0.d < $1.d : $0.i < $1.i }
    }

    /// Tones of the palettes within `maxDistance`, palettes by distance then id, tones in palette order;
    /// a tone with exactly the colour of an earlier one is left out.
    public func libraryTones(near signature: MoodSignature, maxDistance: Double = 0.15) -> [Tone] {
        var seen = Set<OKLCH>()
        var tones = [Tone]()
        for (i, d) in byDistance(to: signature) where d <= maxDistance {
            for t in palettes[i].tones where seen.insert(t.color).inserted { tones.append(t) }
        }
        return tones
    }

    public static let topShare = 0.05

    /// Palettes tagged with a word or industry that set the target (lens respected), plus the top 5 % by score
    /// against the target (at least 1); by score, then id; cut to `limit`.
    public func libraryCandidates(for target: MoodTarget, limit: Int = 12) -> [LibraryCandidate] {
        guard !palettes.isEmpty else { return [] }
        var collection = [Int: String]()
        for id in target.matchedIDs {
            if industryIDs.contains(id) {
                let wanted: LensValue? = switch target.lens {
                case .fitIn: .fit
                case .standOut: .standOut
                case .plain: nil
                }
                for i in facetMembers[.industry]?[id] ?? [] where collection[i] == nil {
                    if let wanted, entries[i].file.lens[id] != wanted { continue }
                    collection[i] = "facet/industry/\(id)"
                }
            } else if let facet = vocabularyGroups[id] {
                for i in facetMembers[facet]?[id] ?? [] where collection[i] == nil {
                    collection[i] = "facet/\(facet.rawValue)/\(id)"
                }
            }
        }
        let scores = palettes.map { Proposals.score($0, target: target, library: true) }
        func better(_ a: Int, _ b: Int) -> Bool { scores[a] != scores[b] ? scores[a] > scores[b] : a < b }
        let top = max(1, Int((Self.topShare * Double(palettes.count)).rounded(.up)))
        for i in palettes.indices.sorted(by: better).prefix(top) where collection[i] == nil { collection[i] = "score" }
        return collection.keys.sorted(by: better).prefix(max(0, limit)).map {
            // Safe: collection is filled for every index it filters on.
            LibraryCandidate(palette: palettes[$0], collection: collection[$0]!)
        }
    }
}

extension LibraryCatalog: LibraryCandidateSource {
    public func candidates(for target: MoodTarget, limit: Int) -> [LibraryCandidate] {
        libraryCandidates(for: target, limit: limit)
    }
}
