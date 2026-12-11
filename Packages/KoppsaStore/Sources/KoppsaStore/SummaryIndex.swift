import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaTopic

/// Audit 6, S3 and S5: Your library's sort keys and orders, worked out once per palette and once per listing.
///
/// Each palette's keys (mean lightness, Lab tones, search words) are kept with the summary they came from (its ID,
/// modification date and contents) and are worked out again only when that summary changes. The name and lightness orders are sorted when the listing
/// changes, so choosing a sort picks a list. A search ranks only the palettes it matches, as before. Built off the
/// main actor; a value type.
public struct SummaryIndex: Sendable {
    public enum Order: Sendable, Hashable { case store, name, lightness }

    /// What a palette is sorted and found by.
    public struct Keys: Sendable, Hashable {
        public let meanL: Double
        public let labs: [OKLab]
        public let words: Set<String>

        public init(_ s: PaletteSummary) {
            let tones = s.hex.compactMap { OKLCH(hex: $0) }
            let ls = tones.map(\.L)
            meanL = ls.isEmpty ? 0 : ls.reduce(0, +) / Double(ls.count)
            labs = tones.map(\.lab)
            words = Set(LibraryCatalog.words(s.name) + s.tags.flatMap(LibraryCatalog.words))
        }
    }

    /// The listing, in the store's order (newest first).
    public let summaries: [PaletteSummary]
    /// Keys by position in `summaries`.
    let keys: [Keys]
    /// Keys by the summary they were worked out from (its ID, modification date and contents), for the next listing.
    let cache: [PaletteSummary: Keys]
    public let byName: [PaletteSummary]
    public let byLightness: [PaletteSummary]
    /// How many palettes' keys this listing worked out (the rest were kept).
    public let computed: Int

    public static let empty = SummaryIndex(summaries: [])

    /// The listing's keys and orders, keeping the keys of every palette whose summary is unchanged since `previous`.
    public init(summaries: [PaletteSummary], previous: SummaryIndex? = nil) {
        self.summaries = summaries
        var cache = [PaletteSummary: Keys](minimumCapacity: summaries.count)
        var keys = [Keys]()
        keys.reserveCapacity(summaries.count)
        var computed = 0
        for s in summaries {
            let k: Keys
            if let kept = cache[s] ?? previous?.cache[s] {
                k = kept
            } else {
                k = Keys(s)
                computed += 1
            }
            keys.append(k)
            cache[s] = k
        }
        self.keys = keys
        self.cache = cache
        self.computed = computed

        byName = summaries.sorted {
            let c = $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive, .numeric])
            return c != .orderedSame ? c == .orderedAscending : $0.id.uuidString < $1.id.uuidString
        }
        // As before: mean lightness, then the store's order (the first place of an ID counts). Sorting positions
        // with the same comparison gives the same order as sorting the summaries.
        let order = Dictionary(summaries.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
        byLightness = summaries.indices.sorted { i, j in
            let a = keys[i].meanL, b = keys[j].meanL
            return a != b ? a < b : (order[summaries[i].id] ?? 0) < (order[summaries[j].id] ?? 0)
        }.map { summaries[$0] }
    }

    public func ordered(_ order: Order) -> [PaletteSummary] {
        switch order {
        case .store: summaries
        case .name: byName
        case .lightness: byLightness
        }
    }

    /// The search results in order, nil without a search: a colour by distance, words by how many terms match,
    /// ties in the store's order.
    public func search(_ query: String) -> [PaletteSummary]? {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        switch LibraryCatalog.detect(text) {
        case .colour(let c):
            let lab = c.mapped(to: .sRGB).lab
            return summaries.indices.compactMap { k -> (Int, Double)? in
                let d = keys[k].labs.map { lab.distance(to: $0) }.min() ?? .infinity
                return d <= LibraryCatalog.colourRadius ? (k, d) : nil
            }.sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }.map { summaries[$0.0] }
        case .words(let w):
            var terms = [String]()
            for t in LibraryCatalog.words(w) where !terms.contains(t) { terms.append(t) }
            return summaries.indices.compactMap { k -> (Int, Int)? in
                let n = terms.filter(keys[k].words.contains).count
                return n > 0 ? (k, n) : nil
            }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map { summaries[$0.0] }
        case .similar:
            return nil
        }
    }

    /// The other palettes by paletteDistance, closest first, ties in the store's order.
    public func similar(to id: UUID) -> [PaletteSummary] {
        guard let source = summaries.firstIndex(where: { $0.id == id }) else { return [] }
        let a = keys[source].labs
        var scored = [(k: Int, d: Double)]()
        for k in summaries.indices where summaries[k].id != id {
            scored.append((k, Proposals.paletteDistance(labs: a, keys[k].labs)))
        }
        scored.sort { x, y in x.d != y.d ? x.d < y.d : x.k < y.k }
        return scored.map { summaries[$0.k] }
    }
}
