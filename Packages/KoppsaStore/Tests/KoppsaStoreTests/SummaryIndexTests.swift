import Foundation
import Testing
import KoppsaColor
import KoppsaLibrary
import KoppsaTopic
@testable import KoppsaStore

/// Audit 6, S3 and S5: Your library's orders and searches from SummaryIndex equal the old ones, which are kept here
/// as the reference (they ran in YourLibraryModel until batch 2).
enum SummaryReference {
    static func meanL(_ s: PaletteSummary) -> Double {
        let ls = s.hex.compactMap { OKLCH(hex: $0)?.L }
        return ls.isEmpty ? 0 : ls.reduce(0, +) / Double(ls.count)
    }

    static func labs(_ s: PaletteSummary) -> [OKLab] { s.hex.compactMap { OKLCH(hex: $0)?.lab } }

    static func sorted(_ list: [PaletteSummary], _ order: SummaryIndex.Order) -> [PaletteSummary] {
        switch order {
        case .store: return list
        case .name:
            return list.sorted {
                let c = $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive, .numeric])
                return c != .orderedSame ? c == .orderedAscending : $0.id.uuidString < $1.id.uuidString
            }
        case .lightness:
            let order = Dictionary(list.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
            return list.sorted {
                let a = meanL($0), b = meanL($1)
                return a != b ? a < b : (order[$0.id] ?? 0) < (order[$1.id] ?? 0)
            }
        }
    }

    static func ranked(_ summaries: [PaletteSummary], query: String, similarTo: UUID? = nil) -> [PaletteSummary]? {
        if let id = similarTo {
            guard let source = summaries.first(where: { $0.id == id }) else { return [] }
            let a = labs(source)
            return summaries.filter { $0.id != id }
                .map { ($0, Proposals.paletteDistance(labs: a, labs($0))) }
                .enumerated().sorted { x, y in
                    x.element.1 != y.element.1 ? x.element.1 < y.element.1 : x.offset < y.offset
                }.map(\.element.0)
        }
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        switch LibraryCatalog.detect(text) {
        case .colour(let c):
            let lab = c.mapped(to: .sRGB).lab
            return summaries.enumerated().compactMap { k, s -> (Int, Double, PaletteSummary)? in
                let d = labs(s).map { lab.distance(to: $0) }.min() ?? .infinity
                return d <= LibraryCatalog.colourRadius ? (k, d, s) : nil
            }.sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }.map(\.2)
        case .words(let w):
            var terms = [String]()
            for t in LibraryCatalog.words(w) where !terms.contains(t) { terms.append(t) }
            return summaries.enumerated().compactMap { k, s -> (Int, Int, PaletteSummary)? in
                let words = Set(LibraryCatalog.words(s.name) + s.tags.flatMap(LibraryCatalog.words))
                let n = terms.filter(words.contains).count
                return n > 0 ? (k, n, s) : nil
            }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.map(\.2)
        case .similar:
            return nil
        }
    }
}

/// 2,000 invented palettes, newest first: names with shared words, case and accent variants and numbers; equal
/// lightness and empty palettes for ties; a few copied folders (the same ID twice).
enum SummaryFixtures {
    static let words = ["Autumn", "autumn", "Äutumn", "Fuji", "dawn", "Dusk", "Reed", "harbour", "Moss", "Ember",
                        "Slate", "Tide", "Palette 2", "Palette 10", "palette 1", "Koppsa", "Sea", "Café", "cafe"]
    static let tags = ["warm", "cool", "brand", "web", "print", "winter"]

    static func make(count: Int = 2000, seed: UInt64 = 7) -> [PaletteSummary] {
        var rng = HistoryStatesTests.Rng(state: seed)
        let base = Date(timeIntervalSince1970: 1_800_000_000)
        var out = [PaletteSummary]()
        for i in 0..<count {
            let name = "\(words[rng.int(words.count)]) \(words[rng.int(words.count)])" + (rng.int(4) == 0 ? " \(rng.int(30))" : "")
            let tones = rng.int(10) == 0 ? 0 : 3 + rng.int(6)
            // A few lightness steps only, so equal mean lightness is common.
            let hex = (0..<tones).map { _ in
                OKLCH(L: 0.2 + 0.1 * Double(rng.int(7)), C: 0.02 * Double(rng.int(6)), h: 30 * Double(rng.int(12)))
                    .hex
            }
            let id = i % 400 == 399 ? out[i - 1].id : UUID(uuid: (UInt8(i % 256), UInt8(i / 256), 0, 0, 0, 0, 0, 0,
                                                                     0, 0, 0, 0, 0, 0, 0, UInt8(rng.int(256))))
            out.append(PaletteSummary(id: id, name: name, modified: base - Double(i) * 60, hex: hex,
                                      tags: (0..<rng.int(3)).map { _ in tags[rng.int(tags.count)] }, libraryOrigin: nil))
        }
        return out
    }

    /// 30 searches: empty, blank, one letter, no match, a word every palette has, words, several words, colours.
    static let queries = ["", "   ", "a", "zzqx", "koppsa", "autumn", "Autumn", "äutumn", "fuji dawn", "dawn fuji",
                          "dusk", "reed harbour", "moss", "ember slate tide", "palette", "palette 2", "10", "café",
                          "cafe", "warm", "cool brand", "winter sea", "#2048bd", "#b4532a", "#ffffff", "#000000",
                          "oklch(0.6 0.1 250)", "2048bd", "sea warm reed", "E"]
}

@Suite struct SummaryIndexTests {
    static let all: [PaletteSummary] = {
        // Every palette has "Koppsa" as a tag, so one search matches all of them.
        SummaryFixtures.make().map {
            PaletteSummary(id: $0.id, name: $0.name, modified: $0.modified, hex: $0.hex, tags: $0.tags + ["koppsa"],
                           libraryOrigin: nil)
        }
    }()

    @Test(arguments: [SummaryIndex.Order.store, .name, .lightness])
    func equalsTheOldOrdersAndSearches(order: SummaryIndex.Order) {
        let list = Self.all
        let index = SummaryIndex(summaries: list)
        let sorted = SummaryReference.sorted(list, order)
        #expect(index.ordered(order) == sorted)
        for q in SummaryFixtures.queries {
            let old = SummaryReference.ranked(list, query: q) ?? sorted
            let new = index.search(q) ?? index.ordered(order)
            #expect(new == old, "query \(q)")
        }
        #expect(index.search("koppsa")?.count == list.count)
        #expect(index.search("zzqx") == [])
    }

    @Test func findSimilarEqualsTheOld() {
        let list = Array(Self.all.prefix(600))
        let index = SummaryIndex(summaries: list)
        for k in [0, 7, 399, 598] {
            #expect(index.similar(to: list[k].id) == SummaryReference.ranked(list, query: "", similarTo: list[k].id))
        }
        #expect(index.similar(to: UUID()) == [])
    }

    // Changing one palette works out only its keys; every order is still the old one.
    @Test func anEditRecomputesOnlyItsKey() {
        var list = Self.all
        let first = SummaryIndex(summaries: list)
        #expect(first.computed == list.count)
        let same = SummaryIndex(summaries: list, previous: first)
        #expect(same.computed == 0)
        let k = 1234
        let s = list[k]
        // Edited: newer, renamed, darker; it moves to the front, as the store lists the newest first.
        let edited = PaletteSummary(id: s.id, name: "Abyss \(s.name)", modified: s.modified + 86_400 * 400,
                                    hex: s.hex.map { _ in "#101010" }, tags: s.tags, libraryOrigin: nil)
        list.remove(at: k)
        list.insert(edited, at: 0)
        let next = SummaryIndex(summaries: list, previous: first)
        #expect(next.computed == 1)
        for order in [SummaryIndex.Order.store, .name, .lightness] {
            #expect(next.ordered(order) == SummaryReference.sorted(list, order))
        }
        #expect(next.search("abyss") == [edited])
    }
}
