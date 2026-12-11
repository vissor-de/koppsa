import Foundation
import Testing
import KoppsaColor
import KoppsaTopic
@testable import KoppsaLibrary

#if !DEBUG
/// f) Release only, run serially: `swift test -c release --no-parallel --filter Performance`.
@Suite(.serialized) struct LibraryPerformanceTests {
    static func ms(_ d: Duration) -> Double {
        Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    /// 500 seeded synthetic palettes: build (validate, derive, encode) under 2 s, first load under 50 ms.
    @Test func buildAndFirstLoad() async throws {
        let folder = try SyntheticLibrary.folder(count: 500, seed: 0x4B50_4C42)
        defer { try? FileManager.default.removeItem(at: folder.root) }
        let clock = ContinuousClock()

        var result: LibraryBuilder.Result?
        var data = Data()
        let build = try clock.measure {
            result = try LibraryBuilder.build(root: folder.root)
            if let bundle = result?.bundle { data = try LibraryBundleCodec.encode(bundle) }
        }
        let r = try #require(result)
        #expect(r.issues.filter { !$0.isWarning }.isEmpty, "\(r.issues.filter { !$0.isWarning }.prefix(5))")
        let bundle = try #require(r.bundle)
        #expect(bundle.entries.count == 500)

        let url = folder.root.appendingPathComponent("library.bin")
        try data.write(to: url)
        let service = LibraryService(url: url)
        var loaded: LibraryBundle?
        let load = try await clock.measure { loaded = try await service.bundle() }
        #expect(loaded == bundle)

        let warnings = Dictionary(grouping: r.issues.filter(\.isWarning), by: \.rule).mapValues(\.count)
        print(String(format: "library performance: build %.1f ms (budget 2000), first load %.1f ms (budget 50), library.bin %d bytes",
                     Self.ms(build), Self.ms(load), data.count)
              + ", warnings \(warnings.sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue) \($0.value)" })")
        #expect(Self.ms(build) < 2000)
        #expect(Self.ms(load) < 50)
    }

    /// j) Slowest of 5 on the 500-palette library: catalog build under 50 ms, every query under 5 ms.
    @Test func catalogQueries() async throws {
        let data = ValidationTests.data
        let bundle = try SyntheticLibrary.bundle(count: 500, seed: 0x4B50_4C42)
        let clock = ContinuousClock()
        var times = [(name: String, budget: Double, ms: [Double])]()
        func record(_ name: String, _ budget: Double, _ run: () async throws -> Void) async rethrows {
            var ms = [Double]()
            for _ in 0..<5 { ms.append(Self.ms(try await clock.measure { try await run() })) }
            times.append((name, budget, ms))
        }

        var catalog: LibraryCatalog?
        try await record("catalog build", 50) { catalog = try LibraryCatalog(bundle: bundle, data: data) }
        let c = try #require(catalog)

        let ref = try #require(c.facetCollections().first?.collections.first?.ref)
        let filters = LibraryFilters(base: .light, contrast: .high)
        var count = 0
        await record("facet collection + 2 filters", 5) { count = c.ids(in: ref, filters: filters).count }
        #expect(count > 0)
        await record("words \"calm autumn\"", 5) { count = await c.search(.words("calm autumn")).count }
        #expect(count > 0)
        guard case let .colour(colour) = LibraryCatalog.detect("#B4532A") else { Issue.record("not a colour"); return }
        await record("colour #B4532A", 5) { count = await c.search(.colour(colour)).count }
        #expect(count > 0)
        await record("similar kp-0001", 5) { count = await c.search(.similar(id: "kp-0001")).count }
        #expect(count > 0)
        let target = TargetBuilder.build(await KeywordInterpreter().interpret("calm", data: data), data: data).plain
        await record("libraryCandidates calm", 5) { count = c.libraryCandidates(for: target).count }
        #expect(count == 12)
        let signature = c.palettes[17].signature
        await record("nearestLibraryPalettes 12", 5) { count = c.nearestLibraryPalettes(to: signature, limit: 12).count }
        await record("libraryTones", 5) { count = c.libraryTones(near: signature).count }
        #expect(count > 0)
        let ids = c.ids(in: .all)
        await record("500 shuffle-bag next", 5) {
            var bag = ShuffleBag(ids: ids, seed: 3)
            for _ in 0..<500 { _ = bag.next() }
        }

        for t in times {
            let slowest = t.ms.max()!
            print(String(format: "catalog performance %@: slowest %.3f ms (budget %.0f ms), runs %@", t.name, slowest, t.budget,
                         t.ms.map { String(format: "%.3f", $0) }.joined(separator: " ")))
            #expect(slowest < t.budget, "\(t.name)")
        }
    }

    /// H11b-2: one curator draft against the 500-palette library (n comparisons, not every pair), under 20 ms;
    /// the same issues as the full validator for that file.
    @Test func oneDraftAgainstTheLibrary() throws {
        let data = ValidationTests.data
        let files = SyntheticLibrary.files(count: 500, seed: 0x4B50_4C42)
        let library = Dictionary(uniqueKeysWithValues: files.map { ($0.id + ".json", $0) })
        var draft = files[41]
        draft.id = "kp-0501"
        draft.name = "Draft"
        let clock = ContinuousClock()
        var context: LibraryValidator.DraftLibrary?
        let prepare = clock.measure { context = LibraryValidator.DraftLibrary(library: library, retiredIDs: [], data: data) }
        let c = try #require(context)
        var issues = [LibraryIssue]()
        var times = [Double]()
        for _ in 0..<5 {
            times.append(Self.ms(clock.measure { issues = LibraryValidator.validate(draft: draft, fileName: "kp-0501.json", against: c) }))
        }
        var cold = [LibraryIssue]()
        let coldTime = Self.ms(clock.measure {
            cold = LibraryValidator.validate(draft: draft, fileName: "kp-0501.json", library: library, retiredIDs: [], data: data)
        })
        var all = library
        all["kp-0501.json"] = draft
        let full = LibraryValidator.validate(library: all, retiredIDs: [], collections: [], data: data).filter { $0.file == "kp-0501.json" }
        #expect(issues == full)
        #expect(cold == full)
        let slowest = times.max()!
        print(String(format: "one-draft validation over 500: %.2f ms slowest of 5 (budget 20), %.2f ms with the library prepared in the call, prepare %.1f ms",
                     slowest, coldTime, Self.ms(prepare)))
        #expect(slowest < 20)
        #expect(coldTime < 20)
    }
}
#endif
