import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import Testing
@testable import Koppsa

/// H5a: the Library door (screens 07, 08, 68, 69) over the real bundled catalog.
@MainActor @Suite(.serialized) struct LibraryTests {
    static func model() async throws -> LibraryModel {
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        return LibraryModel(catalog: catalog, naming: data.naming, licence: AppServices.bundledLibraryLicence())
    }

    // MARK: a) Collections

    @Test func collectionListMatchesTheCatalog() async throws {
        let m = try await Self.model()
        let editorial = m.catalog.editorialCollections()
        let facets = m.catalog.facetCollections()
        #expect(!editorial.isEmpty && !facets.isEmpty)
        let groups = m.groups
        #expect(groups.count == editorial.count + facets.count)
        for (g, c) in zip(groups, editorial) {
            #expect(g.kind == .editorial(c.id))
            #expect(g.title == c.title)
            #expect(g.count == m.catalog.ids(in: .editorial(id: c.id)).count)
        }
        let facetGroups = Array(groups.dropFirst(editorial.count))
        #expect(facetGroups.map(\.kind) == facets.map { LibraryGroup.Kind.facet($0.facet) })
        let order = facetGroups.compactMap { g -> Int? in
            if case .facet(let f) = g.kind { return Facet.allCases.firstIndex(of: f) } else { return nil }
        }
        #expect(order == order.sorted())
        for (g, f) in zip(facetGroups, facets) {
            #expect(g.title == f.facet.rawValue.capitalized)
            #expect(g.collections == f.collections)
            #expect(g.count == f.collections.map(\.count).reduce(0, +))
            for c in f.collections { #expect(m.catalog.ids(in: c.ref).count == c.count) }
        }

        // Selecting a collection shows its palettes in the collection's order, and expands its facet.
        let first = try #require(facets.first?.collections.first)
        await m.select(first.ref)
        #expect(m.items.map(\.id) == m.catalog.ids(in: first.ref))
        #expect(m.expanded == facets.first?.facet)
        #expect(m.prefix(of: first.ref) == "\(facets[0].facet.rawValue.capitalized) /")
        #expect(m.title(of: .all) == "Library")
        #expect(m.licence == "CC BY 4.0")
    }

    // MARK: b) Search inside a collection with filters

    @Test func searchStaysInsideTheCollectionAndFilters() async throws {
        let m = try await Self.model()
        let collection = try #require(m.catalog.facetCollections().first?.collections.first)
        let firstID = try #require(m.catalog.ids(in: collection.ref).first)
        let entry = try #require(m.catalog.entry(id: firstID))
        let word = try #require(entry.file.tags.mood.first)
        let filters = LibraryFilters(toneCount: entry.flags.toneCount, intensity: entry.flags.intensity)

        await m.select(collection.ref)
        await m.setFilters(filters)
        await m.setQuery(word)
        let allowed = Set(m.catalog.ids(in: collection.ref, filters: filters))
        #expect(!m.items.isEmpty)
        #expect(m.items.contains { $0.id == firstID })
        #expect(m.items.allSatisfy { allowed.contains($0.id) })
        let expected = await m.catalog.search(.words(word), in: collection.ref, filters: filters,
                                              limit: m.catalog.bundle.entries.count).map(\.id)
        #expect(m.items.map(\.id) == expected)

        // Without text the grid is the collection with the filters again.
        await m.setQuery("")
        #expect(m.items.map(\.id) == m.catalog.ids(in: collection.ref, filters: filters))
    }

    // MARK: c) Colour search

    @Test func colourSearchOrdersByClosestTone() async throws {
        let m = try await Self.model()
        await m.setQuery("#B4532A")
        let colour = try #require(m.queryColour)
        let lab = colour.mapped(to: .sRGB).lab
        #expect(!m.items.isEmpty)
        let distances = m.items.map { item -> Double in
            let palette = m.catalog.palette(id: item.id)!
            return Proposals.distanceLabs(palette).map { lab.distance(to: $0) }.min()!
        }
        #expect(distances == distances.sorted())
        #expect(distances.allSatisfy { $0 <= LibraryCatalog.colourRadius })
    }

    // MARK: d) Shuffle

    @Test func shuffleShowsEveryPaletteOnceBeforeARepeat() async throws {
        let m = try await Self.model()
        let session = PaletteSession()
        let ids = m.catalog.ids(in: .all)
        var seen = [String]()
        for _ in ids { seen.append(try #require(await m.shuffle(in: session, seed: 7))) }
        #expect(Set(seen) == Set(ids))
        #expect(seen.count == ids.count)
        #expect(m.selectedID == seen.last)
        let bag = try #require(session.libraryShuffle)
        // The next round starts; the bag is the same one.
        _ = await m.shuffle(in: session, seed: 99)
        #expect(session.libraryShuffle?.bag.ids == bag.bag.ids)
        #expect(session.libraryShuffle?.filters == LibraryFilters())

        // A filter change starts a new bag over the filtered set, again each palette once.
        let entry = try #require(m.catalog.entry(id: ids[0]))
        let filters = LibraryFilters(intensity: entry.flags.intensity)
        await m.setFilters(filters)
        let filtered = m.catalog.ids(in: .all, filters: filters)
        var again = [String]()
        for _ in filtered { again.append(try #require(await m.shuffle(in: session, seed: 7))) }
        #expect(session.libraryShuffle?.filters == filters)
        #expect(session.libraryShuffle?.bag.ids == filtered)
        #expect(Set(again) == Set(filtered) && again.count == filtered.count)

        // A collection change starts a new bag too.
        let collection = try #require(m.catalog.facetCollections().first?.collections.first)
        await m.resetFilters()
        await m.select(collection.ref)
        _ = await m.shuffle(in: session, seed: 7)
        #expect(session.libraryShuffle?.collection == collection.ref)
        #expect(session.libraryShuffle?.bag.ids == m.catalog.ids(in: collection.ref))
    }

    // MARK: e) No results

    @Test func noResultsForAnImpossibleFilterAndResetClearsIt() async throws {
        let m = try await Self.model()
        let missing = try #require((3...8).first { m.catalog.ids(in: .all, filters: LibraryFilters(toneCount: $0)).isEmpty })
        #expect(!m.showsNoResults)
        await m.setFilters(LibraryFilters(toneCount: missing, uiReadyOnly: true))
        #expect(m.items.isEmpty)
        #expect(m.showsNoResults)
        #expect(m.activeFilterCount == 2)
        #expect(m.emptyExplanation.hasPrefix("The library has no \(missing)-tone, UI-ready palette."))
        #expect(m.nearest.count == min(KMetrics.Library.nearCount, m.catalog.bundle.entries.count))
        #expect(m.options(for: .tones).first { $0.title == "\(missing)" }?.count == 0)

        await m.resetFilters()
        #expect(!m.showsNoResults)
        #expect(m.items.map(\.id) == m.catalog.ids(in: .all))
        #expect(m.nearest.isEmpty && m.emptyExplanation.isEmpty)
        #expect(m.selectedID == m.items.first?.id)
    }

    @Test func filterMenusAsDrawn() async throws {
        let m = try await Self.model()
        #expect(LibraryFilter.allCases.map(\.title) == ["Tones", "Base", "Intensity", "Temperature", "Contrast"])
        #expect(m.options(for: .temperature).map(\.title) == ["Any", "Warm", "Neutral", "Cool"])
        #expect(m.options(for: .intensity).map(\.title) == ["Any", "Soft", "Balanced", "Vivid"])
        #expect(m.options(for: .tones).map(\.title) == ["Any", "3", "4", "5", "6", "7", "8"])
        #expect(m.valueTitle(for: .temperature) == "Any")
        let total = m.catalog.bundle.entries.count
        let temperature = m.options(for: .temperature)
        #expect(temperature[0].count == total && temperature[0].selected)
        #expect(temperature.dropFirst().map(\.count).reduce(0, +) == total)
        await m.setFilters(try #require(temperature.last).filters)
        #expect(m.valueTitle(for: .temperature) == "Cool")
        #expect(m.items.count == temperature.last?.count)

        // The range drawn under the temperature rows uses doc 04's bands.
        #expect(FilterFlags.temperature(LibraryModel.temperatureCoolBelow - 0.001) == .cool)
        #expect(FilterFlags.temperature(LibraryModel.temperatureCoolBelow) == .neutral)
        #expect(FilterFlags.temperature(LibraryModel.temperatureWarmAbove) == .neutral)
        #expect(FilterFlags.temperature(LibraryModel.temperatureWarmAbove + 0.001) == .warm)
        #expect(LibraryModel.rangeText(LibraryModel.temperatureRange(.cool)) == "−1.0 to −0.25")
    }

    // MARK: Similar and the inspector

    @Test func similarFromTheWholeLibraryClosestFirst() async throws {
        let m = try await Self.model()
        let id = try #require(m.items.first?.id)
        await m.findSimilar(id)
        #expect(m.similar == SimilarState(source: .library(id), mode: .wholePalette))
        #expect(!m.similarItems.contains { $0.id == id })
        let d = m.similarItems.compactMap(\.distance)
        #expect(d.count == m.similarItems.count && d == d.sorted())
        await m.setSimilarMode(.mood)
        #expect(m.similar?.mode == .mood)
        #expect(m.similarItems.count == m.catalog.bundle.entries.count - 1)
        let signature = try #require(m.catalog.entry(id: id)).signature
        for item in m.similarItems {
            #expect(abs(item.distance! - m.catalog.entry(id: item.id)!.signature.distance(to: signature)) < 1e-12)
        }

        // Hues only: the catalog's hue distance, closest first, as a plain number.
        await m.setSimilarMode(.hues)
        #expect(m.similar?.mode == .hues)
        #expect(m.similarItems.count == m.catalog.bundle.entries.count - 1)
        let source = try #require(m.catalog.palette(id: id))
        let hues = m.similarItems.compactMap(\.distance)
        #expect(hues == hues.sorted() && hues.count == m.similarItems.count)
        for item in m.similarItems {
            #expect(abs(item.distance! - LibraryCatalog.hueDistance(source, m.catalog.palette(id: item.id)!)) < 1e-12)
        }
        #expect(LibraryView.distanceText(0.1234, mode: .hues) == "0.123")
        #expect(LibraryView.distanceText(0.1234, mode: .wholePalette) == "ΔE 0.123")
        m.clearSimilar()
        #expect(m.similar == nil && m.similarItems.isEmpty)
    }

    @Test func inspectorDetailComesFromTheCatalog() async throws {
        let m = try await Self.model()
        let id = try #require(m.selectedID)
        let d = try #require(m.selectedDetail)
        let entry = try #require(m.catalog.entry(id: id))
        #expect(d.name == entry.file.name)
        #expect(d.subtitle == "Library · \(id)")
        #expect(d.tones.map(\.hex) == entry.srgbHex)
        #expect(d.tags.count == entry.file.tags.facets.flatMap(\.values).count)
        #expect(d.uiReady == entry.uiReady)
        #expect(d.textContrast >= 1)
    }

    // MARK: f) Opening

    @Test func openingCopiesTheLibraryPalette() async throws {
        let m = try await Self.model()
        let data = try AppServices.bundledTopicData()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-library-\(UUID().uuidString)")
        let suite = "koppsa-library-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = PaletteStore(root: root)
        let factory = PaletteFactory(store: store, catalog: m.catalog, naming: data.naming, defaults: defaults)
        let session = PaletteSession(destination: .library)
        let id = try #require(m.selectedID)
        let before = try #require(m.catalog.entry(id: id))

        let newID = try await m.open(id, factory: factory, session: session)
        #expect(session.destination == .palette(newID))
        let doc = try await store.load(newID)
        #expect(doc.libraryOrigin == id)
        #expect(doc.name == before.file.name)
        #expect(doc.palette == m.catalog.palette(id: id))
        #expect(m.catalog.entry(id: id) == before)
    }
}
