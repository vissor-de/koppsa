#if !DEBUG
import Foundation
import Testing
@testable import KoppsaLibrary

/// Audit 6 (docs/audit/06-speed.md): the palette library at 2,000 invented entries. Prints only; runs when
/// KOPPSA_SPEED is set. Run with: KOPPSA_SPEED=1 swift test -c release --filter SpeedAudit
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct SpeedAuditLibraryTests {
    /// Audit 6, S21: the first keystroke after launch. The app prepares the search off the main actor once the
    /// library is ready; the first one-letter search, awaited whole from the main actor (an upper bound on the
    /// main actor's share), then stays under 8 ms at 2,000 palettes. Before: 34.5 ms. Runs first, in a fresh
    /// process, so nothing else has loaded the language models.
    @MainActor @Test func aFirstKeystrokeAfterLaunch() async throws {
        let catalog = try LibraryCatalog(bundle: try SyntheticLibrary.bundle(count: 2000, seed: 0x4B50_4C42),
                                         data: ValidationTests.data)
        await LibraryCatalog.prepareSearch()
        let clock = ContinuousClock()
        let t = try await clock.measure {
            // As LibraryModel.refresh does with no results: the search, then the no-results ranking's search.
            _ = await catalog.search(LibraryCatalog.detect("c"), limit: 2000)
            _ = await catalog.search(.words("c"), limit: 2000)
            try Task.checkCancellation()
        }
        let ms = Double(t.components.seconds) * 1000 + Double(t.components.attoseconds) / 1e15
        print("SPEED library 2,000: first keystroke \"c\" after the search is prepared: \(String(format: "%.2f", ms)) ms")
        #expect(ms < 8)
    }

    @Test func twoThousandEntries() async throws {
        let data = ValidationTests.data
        let bundle = try SyntheticLibrary.bundle(count: 2000, seed: 0x4B50_4C42)
        let clock = ContinuousClock()
        func ms(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }
        func line(_ name: String, _ run: () async throws -> Void) async rethrows {
            var t = [Double]()
            for _ in 0..<5 { t.append(ms(try await clock.measure { try await run() })) }
            print("SPEED library 2,000: \(name): slowest \(String(format: "%.2f", t.max()!)) ms of 5")
        }
        var catalog: LibraryCatalog?
        try await line("catalog build") { catalog = try LibraryCatalog(bundle: bundle, data: data) }
        let c = try #require(catalog)
        await line("all ids, no filter") { _ = c.ids(in: .all, filters: .init()) }
        await line("words \"calm autumn\"") { _ = await c.search(.words("calm autumn")) }
        guard case let .colour(colour) = LibraryCatalog.detect("#B4532A") else { return }
        await line("colour #B4532A") { _ = await c.search(.colour(colour)) }
        await line("words, one letter \"c\" (first keystroke)") { _ = await c.search(.words("c")) }
    }
}
#endif
