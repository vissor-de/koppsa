import Foundation

/// Audit 6, S21: the 30 searches whose results and ranking must not change.
enum SearchEquivalence {
    static let queries = [
        "c", "ca", "cal", "calm", "calm autumn", "autumn", "warm", "cool sunset", "bold", "soft pastel",
        "ocean", "forest green", "very warm", "not dark", "a bit muted", "fintech", "healthcare", "coffee shop",
        "retro", "minimal", "x", "zzz", "Énergie", "night city", "spring morning", "#B4532A", "#abc",
        "oklch(0.7 0.1 200)", "luxury brand", "playful kids",
    ]

    /// FNV-1a over the ids in order: one number for the whole ranking.
    static func digest(_ ids: [String]) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for id in ids {
            for b in id.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
            h = (h ^ 0x0a) &* 0x100_0000_01b3
        }
        return h
    }
}

import Testing
@testable import KoppsaLibrary

/// Audit 6, S21: preparing the search ahead changes no result and no ranking. The expected rankings were taken
/// from the code before the change, over the 2,000-palette synthetic library: the count, a digest of every id in
/// order, and the first three ids.
@Suite(.serialized) struct SearchEquivalenceTests {
    static let expected: [String: (count: Int, digest: UInt64, first: [String])] = [
        "c": (0, 14695981039346656037, []),
        "ca": (0, 14695981039346656037, []),
        "cal": (0, 14695981039346656037, []),
        "calm": (169, 12363816453073127215, ["kp-0568", "kp-1318", "kp-1980"]),
        "calm autumn": (598, 5705992414993930203, ["kp-0254", "kp-1354", "kp-0521"]),
        "autumn": (468, 18181047400332242153, ["kp-0978", "kp-1574", "kp-1726"]),
        "warm": (166, 3491496132474271974, ["kp-0086", "kp-0111", "kp-0141"]),
        "cool sunset": (382, 12690995133488630309, ["kp-1534", "kp-1864", "kp-0233"]),
        "bold": (186, 18307379071203361983, ["kp-0929", "kp-0993", "kp-1653"]),
        "soft pastel": (177, 8737603535203098891, ["kp-1011", "kp-1651", "kp-1756"]),
        "ocean": (0, 14695981039346656037, []),
        "forest green": (0, 14695981039346656037, []),
        "very warm": (166, 4369917180705020186, ["kp-0086", "kp-0141", "kp-0331"]),
        "not dark": (0, 14695981039346656037, []),
        "a bit muted": (170, 2952087687360890026, ["kp-0509", "kp-0741", "kp-0177"]),
        "fintech": (32, 4964974202263890418, ["kp-0003", "kp-0833", "kp-0018"]),
        "healthcare": (21, 17819038041619671744, ["kp-0728", "kp-1023", "kp-1923"]),
        "coffee shop": (21, 2108116380182053146, ["kp-1135", "kp-0604", "kp-0383"]),
        "retro": (153, 1083402922890638851, ["kp-1869", "kp-1793", "kp-0504"]),
        "minimal": (178, 10384133481009984119, ["kp-0040", "kp-0420", "kp-0439"]),
        "x": (0, 14695981039346656037, []),
        "zzz": (0, 14695981039346656037, []),
        "Énergie": (0, 14695981039346656037, []),
        "night city": (338, 9341167110750518453, ["kp-1893", "kp-1983", "kp-0019"]),
        "spring morning": (712, 9494104524581787680, ["kp-0633", "kp-0974", "kp-0716"]),
        "#B4532A": (77, 6961740732379937946, ["kp-1484", "kp-1445", "kp-1824"]),
        "#abc": (1077, 3897012073788198181, ["kp-1324", "kp-1749", "kp-1400"]),
        "oklch(0.7 0.1 200)": (212, 1828951182950920988, ["kp-0017", "kp-0232", "kp-1021"]),
        "luxury brand": (24, 14176461266054218478, ["kp-1337", "kp-0527", "kp-1257"]),
        "playful kids": (389, 4006292183845853442, ["kp-0974", "kp-1251", "kp-0285"]),
    ]

    @Test func thirtySearchesRankAsBeforeWithTheSearchPrepared() async throws {
        #expect(SearchEquivalence.queries.count == 30 && Set(SearchEquivalence.queries) == Set(Self.expected.keys))
        let catalog = try LibraryCatalog(bundle: try SyntheticLibrary.bundle(count: 2000, seed: 0x4B50_4C42),
                                         data: ValidationTests.data)
        await LibraryCatalog.prepareSearch()
        for q in SearchEquivalence.queries {
            let ids = await catalog.search(LibraryCatalog.detect(q), limit: 2000).map(\.id)
            let want = try #require(Self.expected[q])
            #expect(ids.count == want.count, "\(q)")
            #expect(SearchEquivalence.digest(ids) == want.digest, "\(q)")
            #expect(Array(ids.prefix(3)) == want.first, "\(q)")
        }
    }
}
