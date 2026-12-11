#if !DEBUG
import Foundation
import Testing
@testable import KoppsaStore

/// Audit 6, S3 and S5: Your library at 2,000 palettes, before (the old code, kept as SummaryReference) and after.
/// Release only, serial, best of 5, when KOPPSA_SPEED is set.
/// Run with: KOPPSA_SPEED=1 swift test -c release --filter SummaryIndexBenchmark
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct SummaryIndexBenchmarkTests {
    static func best(_ runs: Int = 5, _ body: () -> Void) -> Double {
        var times = [Double]()
        for _ in 0..<runs {
            let t0 = DispatchTime.now().uptimeNanoseconds
            body()
            times.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
        }
        return times.min()!
    }

    @Test func twoThousandPalettes() {
        let list = SummaryFixtures.make()
        var index = SummaryIndex.empty
        let first = Self.best { index = SummaryIndex(summaries: list) }
        // One palette edited: its keys again, the orders again.
        var edited = list
        let s = edited.remove(at: 1000)
        edited.insert(PaletteSummary(id: s.id, name: "Edited", modified: s.modified + 1e7, hex: s.hex.reversed(),
                                     tags: s.tags, libraryOrigin: nil), at: 0)
        let edit = Self.best { _ = SummaryIndex(summaries: edited, previous: index) }

        var lines = [String(format: "first keys and orders (off the main actor) %.1f ms; after one edit %.1f ms",
                            first, edit)]
        for (name, order) in [("recent", SummaryIndex.Order.store), ("name", .name), ("lightness", .lightness)] {
            let before = Self.best(order == .lightness ? 3 : 5) { _ = SummaryReference.sorted(list, order) }
            let after = Self.best { _ = index.ordered(order) }
            lines.append(String(format: "sort %@: before %.2f ms, after %.4f ms", name, before, after))
            #expect(after < 16)
        }
        for q in ["a", "autumn", "fuji dawn", "#2048bd", "zzqx"] {
            let before = Self.best { _ = SummaryReference.ranked(list, query: q) }
            let after = Self.best { _ = index.search(q) }
            lines.append(String(format: "search %@: before %.2f ms, after %.2f ms", q, before, after))
            #expect(after < 8)
        }
        let similarBefore = Self.best { _ = SummaryReference.ranked(list, query: "", similarTo: list[10].id) }
        let similarAfter = Self.best { _ = index.similar(to: list[10].id) }
        lines.append(String(format: "find similar: before %.1f ms, after %.1f ms", similarBefore, similarAfter))
        for l in lines { print("SPEED your library 2000: \(l)") }
        #expect(first < 300)
    }
}
#endif
