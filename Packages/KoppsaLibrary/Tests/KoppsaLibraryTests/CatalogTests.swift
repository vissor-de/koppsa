import CryptoKit
import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaLibrary

/// Fictive fixture palettes, tagged so every catalog case is reachable.
enum FixtureLibrary {
    static let data = ValidationTests.data

    static func file(_ id: String, _ name: String, _ tones: [[Double]], mood: [String], season: [String] = [],
                     material: [String] = [], industry: [String] = [], lens: [String: LensValue] = [:],
                     added: String = "2026-12-01") -> PaletteFile {
        let w = 1.0 / Double(tones.count)
        return PaletteFile(id: id, name: name, tones: tones.map { FileTone(oklch: $0, weight: w) },
                           tags: FileTags(mood: mood, season: season, material: material, industry: industry), lens: lens,
                           source: FileSource(kind: .original, note: ""), curator: "test", added: added, revision: 1)
    }

    static let files: [PaletteFile] = [
        file("kp-0101", "Autumn hush", [[0.93, 0.02, 80], [0.72, 0.04, 70], [0.50, 0.05, 55], [0.25, 0.02, 50]],
             mood: ["calm", "earthy"], season: ["autumn"]),
        file("kp-0102", "Calm harbour", [[0.95, 0.01, 230], [0.70, 0.03, 220], [0.45, 0.04, 240], [0.20, 0.02, 250]],
             mood: ["calm", "soft"], season: ["winter"]),
        file("kp-0103", "Rust ember", [[0.94, 0.02, 70], [0.5517, 0.1299, 42.1], [0.70, 0.12, 60], [0.22, 0.03, 40]],
             mood: ["warm", "bold"], season: ["autumn"]),
        file("kp-0104", "Zéphyr dune", [[0.96, 0.02, 90], [0.82, 0.05, 85], [0.60, 0.06, 75]],
             mood: ["airy", "soft"], material: ["linen"]),
        file("kp-0105", "Roast house", [[0.92, 0.03, 75], [0.58, 0.11, 46], [0.40, 0.08, 45], [0.20, 0.03, 40]],
             mood: ["warm", "earthy"], industry: ["coffee"], lens: ["coffee": .fit]),
        file("kp-0106", "Mint roast", [[0.95, 0.02, 170], [0.70, 0.13, 165], [0.45, 0.10, 200], [0.20, 0.03, 220]],
             mood: ["cool", "fresh"], industry: ["coffee"], lens: ["coffee": .standOut]),
        // A near-duplicate of kp-0101 (paletteDistance well below 0.04).
        file("kp-0107", "Autumn murmur", [[0.93, 0.02, 81], [0.72, 0.04, 71], [0.50, 0.05, 56], [0.25, 0.02, 51]],
             mood: ["quiet", "earthy"]),
    ]

    static func catalog(_ files: [PaletteFile] = files, collections: [KoppsaLibrary.Collection] = []) throws -> LibraryCatalog {
        let entries = try files.map { try LibraryEntry(file: $0, naming: data.naming) }
        return try LibraryCatalog(bundle: LibraryBundle(version: "0.1", contentHash: "fixture", entries: entries,
                                                        collections: collections), data: data)
    }
}

@Suite struct CatalogTests {
    static let data = ValidationTests.data
    static let synthetic = try! LibraryCatalog(bundle: SyntheticLibrary.bundle(count: 500, seed: 0x4B50_4C42), data: data)

    // MARK: - a) Facet collections

    @Test func facetCollections() throws {
        let c = Self.synthetic
        let facets = c.facetCollections()
        #expect(facets.map(\.facet) == Facet.allCases.filter { f in facets.contains { $0.facet == f } })
        #expect(facets.first?.facet == .mood)
        var listed = 0
        for (facet, collections) in facets {
            for col in collections {
                guard case let .facet(f, id) = col.ref else { Issue.record("not a facet ref"); continue }
                #expect(f == facet)
                let members = c.ids(in: col.ref)
                #expect(col.count == members.count && col.count >= 5)
                let title = facet == .industry ? Self.data.industries.first { $0.id == id }?.forms.first
                                               : Self.data.vocabulary.first { $0.id == id }?.forms.first
                #expect(col.title == title)
                // Order: tag position, then added (newest first), then id.
                let keys = members.map { m -> (Int, String, String) in
                    let file = c.entry(id: m)!.file
                    return (facet.tags(file.tags).firstIndex(of: id)!, file.added, file.id)
                }
                for (a, b) in zip(keys, keys.dropFirst()) {
                    #expect(a.0 < b.0 || (a.0 == b.0 && (a.1 > b.1 || (a.1 == b.1 && a.2 < b.2))), "\(id): \(a) before \(b)")
                }
                listed += 1
            }
            for (a, b) in zip(collections, collections.dropFirst()) {
                #expect(a.count > b.count || (a.count == b.count && a.title < b.title))
            }
        }
        // Words with fewer than 5 palettes are left out.
        for facet in Facet.allCases {
            for (id, members) in c.facetMembers[facet] ?? [:] where members.count < 5 {
                #expect(!(facets.first { $0.facet == facet }?.collections.contains { $0.ref == .facet(facet, id: id) } ?? false))
            }
        }
        print("facet collections: \(facets.map { "\($0.facet.rawValue) \($0.collections.count)" }), \(listed) in all")

        // Fixtures: three palettes tagged autumn are not enough.
        #expect(try FixtureLibrary.catalog().facetCollections().isEmpty)
        let editorial = KoppsaLibrary.Collection(id: "starting-points", title: "Starting points", description: "",
                                                 palettes: ["kp-0105", "kp-0101"], cover: "kp-0101")
        let f = try FixtureLibrary.catalog(collections: [editorial])
        #expect(f.editorialCollections() == [editorial])
        #expect(f.ids(in: .editorial(id: "starting-points")) == ["kp-0105", "kp-0101"])
        #expect(f.ids(in: .all) == FixtureLibrary.files.map(\.id).sorted())
    }

    // MARK: - b) Filters

    @Test func filters() throws {
        let c = Self.synthetic
        let all = c.ids(in: .all)
        func flags(_ id: String) -> FilterFlags { c.entry(id: id)!.flags }
        func check(_ f: LibraryFilters, _ expected: (FilterFlags) -> Bool, _ name: String) {
            let got = c.ids(in: .all, filters: f)
            #expect(got == all.filter { expected(flags($0)) }, "\(name)")
            #expect(!got.isEmpty, "\(name) is empty")
            print("filter \(name): \(got.count)")
        }
        check(LibraryFilters(toneCount: 5), { $0.toneCount == 5 }, "tones 5")
        check(LibraryFilters(base: .light), { $0.base == .light }, "light")
        check(LibraryFilters(base: .dark), { $0.base == .dark }, "dark")
        check(LibraryFilters(intensity: .vivid), { $0.intensity == .vivid }, "vivid")
        check(LibraryFilters(temperature: .warm), { $0.temperature == .warm }, "warm")
        check(LibraryFilters(contrast: .high), { $0.contrast == .high }, "high contrast")
        check(LibraryFilters(uiReadyOnly: true), { $0.uiReady }, "UI ready")
        check(LibraryFilters(intensity: .balanced, temperature: .cool), { $0.intensity == .balanced && $0.temperature == .cool },
              "balanced + cool")

        // The base filter never returns mid palettes; mid palettes exist and appear under any.
        #expect(all.contains { flags($0).base == .mid })
        for base in [FilterFlags.Base.light, .dark] {
            #expect(c.ids(in: .all, filters: LibraryFilters(base: base)).allSatisfy { flags($0).base != .mid })
        }
        #expect(c.ids(in: .all, filters: LibraryFilters(base: .mid)).isEmpty)

        // Inside a collection: its order kept, filter applied.
        let ref = try #require(c.facetCollections().first?.collections.first?.ref)
        let filtered = c.ids(in: ref, filters: LibraryFilters(contrast: .high, uiReadyOnly: true))
        #expect(filtered == c.ids(in: ref).filter { flags($0).contrast == .high && flags($0).uiReady })
    }

    /// B63 (Group 15): screen 69's free temperature range keeps the palettes whose mood temperature lies in it,
    /// bounds included, in place of the band.
    @Test func freeTemperatureRange() throws {
        let c = Self.synthetic
        func t(_ id: String) -> Double { c.entry(id: id)!.signature.temperature }
        let range = -1.0 ... -0.2
        let got = c.ids(in: .all, filters: LibraryFilters(temperatureRange: range))
        #expect(!got.isEmpty && got == c.ids(in: .all).filter { range.contains(t($0)) })
        #expect(got.count > c.ids(in: .all, filters: LibraryFilters(temperature: .cool)).count)
        // With other filters: AND.
        let both = c.ids(in: .all, filters: LibraryFilters(uiReadyOnly: true, temperatureRange: range))
        #expect(both == got.filter { c.entry(id: $0)!.flags.uiReady })
        let decoded = try JSONDecoder().decode(LibraryFilters.self,
                                               from: JSONEncoder().encode(LibraryFilters(temperatureRange: range)))
        #expect(decoded.temperatureRange == range)
        #expect(try JSONDecoder().decode(LibraryFilters.self, from: Data(#"{"uiReadyOnly":false}"#.utf8)).temperatureRange == nil)
    }

    // MARK: - c) detect

    @Test func detect() throws {
        for text in ["#B4532A", "#b45", "oklch(0.55 0.15 40)", "oklch(55% 0.15 40)"] {
            guard case .colour = LibraryCatalog.detect(text) else { Issue.record("\(text) is not a colour"); continue }
        }
        #expect(LibraryCatalog.detect("calm autumn") == .words("calm autumn"))
        #expect(LibraryCatalog.detect("#B4532") == .words("#B4532"))
        #expect(LibraryCatalog.detect("oklch(0.55 0.15 40)") == .colour(OKLCH(L: 0.55, C: 0.15, h: 40)))
        #expect(LibraryCatalog.detect("oklch(55% 0.15 40)") == .colour(OKLCH(L: 0.55, C: 0.15, h: 40)))
        guard case let .colour(c) = LibraryCatalog.detect("#B4532A") else { return }
        #expect(c.hex == "#B4532A")
        guard case let .colour(short) = LibraryCatalog.detect("#b45") else { return }
        #expect(short.hex == "#BB4455")
    }

    // MARK: - d) Words

    @Test func words() async throws {
        let c = try FixtureLibrary.catalog()
        let hits = await c.search(.words("calm autumn"), interpreter: KeywordInterpreter(useEmbedding: false))
        print("words \"calm autumn\": \(hits.map { "\($0.id) \(Int($0.detail))" })")
        #expect(hits.first?.id == "kp-0101" && hits.first?.detail == 2)
        #expect(Set(hits.map(\.id)) == ["kp-0101", "kp-0102", "kp-0103"])
        #expect(hits.dropFirst().allSatisfy { $0.detail == 1 })
        #expect(hits.map(\.rank) == hits.indices.map { Double($0 + 1) })

        // An unresolved word matches a whole word of a name, case- and accent-insensitive.
        let zephyr = await c.search(.words("ZEPHYR"), interpreter: KeywordInterpreter(useEmbedding: false))
        #expect(zephyr.map(\.id) == ["kp-0104"])
        #expect(await c.search(.words("zeph"), interpreter: KeywordInterpreter(useEmbedding: false)).isEmpty)

        // Collection and filters apply.
        let light = await c.search(.words("calm autumn"), filters: LibraryFilters(temperature: .cool),
                                   interpreter: KeywordInterpreter(useEmbedding: false))
        #expect(light.allSatisfy { c.entry(id: $0.id)!.flags.temperature == .cool })
    }

    // MARK: - e) Colour

    @Test func colourSearch() async throws {
        for c in [try FixtureLibrary.catalog(), Self.synthetic] {
            guard case let .colour(colour) = LibraryCatalog.detect("#B4532A") else { Issue.record("not a colour"); return }
            let hits = await c.search(.colour(colour), limit: 1000)
            let lab = colour.mapped(to: .sRGB).lab
            func closest(_ id: String) -> Double { Proposals.distanceLabs(c.palette(id: id)!).map { lab.distance(to: $0) }.min()! }
            #expect(!hits.isEmpty)
            for h in hits {
                #expect(h.detail <= 0.08 && abs(closest(h.id) - h.detail) < 1e-12)
            }
            for (a, b) in zip(hits, hits.dropFirst()) { #expect(a.detail < b.detail || (a.detail == b.detail && a.id < b.id)) }
            let found = Set(hits.map(\.id))
            #expect(c.ids(in: .all).filter { !found.contains($0) }.allSatisfy { closest($0) > 0.08 })
            print("colour #B4532A: \(hits.count) hits, first \(hits.prefix(3).map { "\($0.id) \($0.detail)" })")
        }
        let fixtures = try FixtureLibrary.catalog()
        let hits = await fixtures.search(.colour(OKLCH(L: 0.5517, C: 0.1299, h: 42.1)))
        #expect(hits.first?.id == "kp-0103")
    }

    // MARK: - f) Similar

    @Test func similar() async throws {
        let c = try FixtureLibrary.catalog()
        let hits = await c.search(.similar(id: "kp-0101"))
        print("similar to kp-0101: \(hits.map { "\($0.id) \($0.detail)" })")
        #expect(!hits.contains { $0.id == "kp-0101" })
        #expect(Proposals.paletteDistance(c.palette(id: "kp-0101")!, c.palette(id: "kp-0107")!) < 0.04)
        #expect(!hits.contains { $0.id == "kp-0107" })
        #expect(hits.count == FixtureLibrary.files.count - 2)
        for h in hits {
            #expect(abs(h.detail - Proposals.paletteDistance(c.palette(id: "kp-0101")!, c.palette(id: h.id)!)) < 1e-12)
        }
        for (a, b) in zip(hits, hits.dropFirst()) { #expect(a.detail < b.detail || (a.detail == b.detail && a.id < b.id)) }
        #expect(await c.search(.similar(id: "kp-9999")).isEmpty)
    }

    // MARK: - g) Shuffle bag

    @Test func shuffleBag() throws {
        let ids = (1...40).map { "kp-\(1000 + $0)" }
        var bag = ShuffleBag(ids: ids, seed: 9)
        var rounds = [[String]]()
        for _ in 0..<5 { rounds.append((0..<40).map { _ in bag.next()! }) }
        for r in rounds { #expect(Set(r).count == 40 && Set(r) == Set(ids)) }
        for (a, b) in zip(rounds, rounds.dropFirst()) { #expect(b.first != a.last) }

        var again = ShuffleBag(ids: ids, seed: 9)
        #expect((0..<200).map { _ in again.next()! } == rounds.flatMap { $0 })

        // Encode and decode mid-round, then continue identically.
        var original = ShuffleBag(ids: ids, seed: 11)
        for _ in 0..<57 { _ = original.next() }
        var restored = try JSONDecoder().decode(ShuffleBag.self, from: JSONEncoder().encode(original))
        #expect(restored == original)
        #expect((0..<100).map { _ in restored.next()! } == (0..<100).map { _ in original.next()! })

        var empty = ShuffleBag(ids: [], seed: 1)
        #expect(empty.next() == nil)
        var one = ShuffleBag(ids: ["kp-0001"], seed: 1)
        #expect([one.next(), one.next()] == ["kp-0001", "kp-0001"])
        #expect(ShuffleBag(ids: ids, seed: 9) != ShuffleBag(ids: ids, seed: 10))
    }

    // MARK: - h) libraryCandidates

    static func targets(_ text: String, lens: LensMode) async -> TopicTargets {
        TargetBuilder.build(await KeywordInterpreter(useEmbedding: false).interpret(text, data: data), data: data, lens: lens)
    }

    @Test func libraryCandidatesLens() async throws {
        let c = try FixtureLibrary.catalog()
        let fit = try #require(await Self.targets("coffee", lens: .fitIn).fitIn)
        #expect(fit.matchedIDs == ["coffee"] && fit.lens == .fitIn)
        let fitCandidates = c.libraryCandidates(for: fit, limit: 100)
        print("coffee fit in: \(fitCandidates.map { "\($0.palette.name) \($0.collection)" })")
        #expect(fitCandidates.contains { $0.palette.name == "Roast house" && $0.collection == "facet/industry/coffee" })
        #expect(!fitCandidates.contains { $0.palette.name == "Mint roast" && $0.collection.hasPrefix("facet/") })

        let out = try #require(await Self.targets("coffee", lens: .standOut).standOut)
        #expect(out.lens == .standOut)
        let outCandidates = c.libraryCandidates(for: out, limit: 100)
        print("coffee stand out: \(outCandidates.map { "\($0.palette.name) \($0.collection)" })")
        #expect(outCandidates.contains { $0.palette.name == "Mint roast" && $0.collection == "facet/industry/coffee" })
        #expect(!outCandidates.contains { $0.palette.name == "Roast house" && $0.collection.hasPrefix("facet/") })

        // Word tags: both calm palettes, by score then id.
        let calm = await Self.targets("calm", lens: .mixed).plain
        #expect(calm.matchedIDs == ["calm"] && calm.lens == .plain)
        let calmCandidates = c.libraryCandidates(for: calm, limit: 100)
        for name in ["Autumn hush", "Calm harbour"] {
            #expect(calmCandidates.contains { $0.palette.name == name && $0.collection == "facet/mood/calm" })
        }
        let scores = calmCandidates.map { Proposals.score($0.palette, target: calm, library: true) }
        #expect(zip(scores, scores.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(c.libraryCandidates(for: calm, limit: 1).count == 1)
    }

    @Test func libraryCandidatesTopShare() async {
        let c = Self.synthetic
        let target = await Self.targets("calm", lens: .mixed).plain
        let candidates = c.libraryCandidates(for: target, limit: 10_000)
        let byID = Dictionary(uniqueKeysWithValues: candidates.map { ($0.palette.id, $0.collection) })
        let tagged = c.ids(in: .facet(.mood, id: "calm"))
        for id in tagged { #expect(byID[c.palette(id: id)!.id] == "facet/mood/calm") }
        let ranked = c.palettes.sorted {
            let a = Proposals.score($0, target: target, library: true), b = Proposals.score($1, target: target, library: true)
            return a != b ? a > b : $0.name < $1.name
        }
        let top = ranked.prefix(25)  // 5 % of 500
        for p in top {
            let tags = c.entry(id: p.name.replacingOccurrences(of: "Test ", with: "kp-"))!.file.tags.mood
            #expect(byID[p.id] == (tags.contains("calm") ? "facet/mood/calm" : "score"))
        }
        #expect(candidates.count == Set(tagged).union(top.map { $0.name.replacingOccurrences(of: "Test ", with: "kp-") }).count)
        let scoreCount = candidates.filter { $0.collection == "score" }.count
        print("calm candidates over 500: \(tagged.count) tagged, \(scoreCount) from the top 5 %, \(candidates.count) in all")
        #expect(scoreCount >= 1)
        #expect(c.libraryCandidates(for: target).count == 12)
    }

    // MARK: - i) Library candidates in proposals

    static func digest(_ set: ProposalSet) -> String {
        var text = ""
        for p in set.proposals {
            text += p.palette.tones.map(\.hex).joined(separator: " ")
            text += "|" + p.label + "|" + String(format: "%.6f", p.score) + "\n"
        }
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @Test func proposalsWithLibrary() async throws {
        // Fixtures made from calm-looking palettes: the generator's own calm proposals for another seed, tagged calm.
        let source = await Proposals.make(text: "calm", data: Self.data, seed: 7)
        let files = source.proposals.prefix(4).enumerated().map { i, p in
            FixtureLibrary.file("kp-020\(i + 1)", "Still \(["pond", "moss", "slate", "linen"][i])",
                                p.palette.tones.map { [$0.color.L, $0.color.C, $0.color.h] }, mood: ["calm", "quiet"])
        }
        let catalog = try FixtureLibrary.catalog(files + FixtureLibrary.files)
        let set = await Proposals.make(text: "calm", data: Self.data, lens: .mixed, seed: 42, library: catalog)
        let fromLibrary = set.proposals.filter { $0.collection != nil }
        print("calm with library: \(set.proposals.map { "\($0.label) \($0.collection ?? "-")" })")
        #expect(!fromLibrary.isEmpty)
        for p in fromLibrary {
            let target = set.targets.plain
            #expect(abs(p.score - Proposals.score(p.palette, target: target, library: true)) < 1e-12)
            #expect(abs(p.score - Proposals.score(p.palette, target: target, library: false) - 0.3) < 1e-12)
        }

        // NoLibrary still matches the stored digests.
        let calm = await Proposals.make(text: "calm", data: Self.data, seed: 42)
        let fuji = await Proposals.make(text: "mount fuji at dawn", data: Self.data, seed: 42)
        let more = Proposals.moreLike(calm.proposals[2], in: calm, data: Self.data, seed: 7)
        #expect(Self.digest(calm) == "d65db1814d2afa0e943fa3e56038964bfbe657efb03a8b00bc3bbdbe44ea79cc")
        #expect(Self.digest(fuji) == "9e76c1da25fde1978a4985e4e1646f874127fc027ce37e1cefb35fe920a5053c")
        #expect(Self.digest(more) == "9637387407881afd7aff53dee5837f0fbdf235122ce6567102f14d90302316c1")
    }

    // MARK: - Engine interfaces and the service

    @Test func nearestAndTones() async throws {
        let c = Self.synthetic
        let sig = c.palettes[17].signature
        let nearest = c.nearestLibraryPalettes(to: sig, limit: 10)
        #expect(nearest.count == 10 && nearest.first == c.palettes[17])
        let d = nearest.map { $0.signature.distance(to: sig) }
        #expect(zip(d, d.dropFirst()).allSatisfy { $0 <= $1 })

        let tones = c.libraryTones(near: sig)
        let within = c.palettes.filter { $0.signature.distance(to: sig) <= 0.15 }
        #expect(Set(tones.map(\.color)).count == tones.count)
        #expect(Set(tones.map(\.color)) == Set(within.flatMap { $0.tones.map(\.color) }))
        #expect(Array(tones.prefix(c.palettes[17].tones.count)) == c.palettes[17].tones)
        print("libraryTones near kp-0018: \(tones.count) tones from \(within.count) palettes")

        // LibraryService builds the catalog once.
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-catalog-\(UUID().uuidString).bin")
        try LibraryBundleCodec.encode(FixtureLibrary.catalog().bundle).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let service = LibraryService(url: url, data: Self.data)
        #expect(try await service.catalog().ids(in: .all) == FixtureLibrary.files.map(\.id).sorted())
        await #expect(throws: LibraryService.LoadError.noTopicData) { try await LibraryService(url: url).catalog() }
    }
}
