#if !DEBUG
import Foundation
import Testing
@testable import KoppsaStore

/// Release-only timing. Run with `swift test -c release --no-parallel --filter Performance`.
@Suite struct StorePerformanceTests {
    typealias F = StoreFixtures

    // j) list() over 500 palettes under 50 ms.
    @Test func listFiveHundred() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let content = F.fuji()
        for i in 0..<500 {
            clock.advance(seconds: 1)
            try await F.create(store, name: "Palette \(i)", content: content)
        }
        var slowest = 0.0, count = 0
        for _ in 0..<5 {
            let fresh = F.store(root, clock: clock)        // nothing cached
            let start = DispatchTime.now().uptimeNanoseconds
            count = await fresh.list().summaries.count
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        let size = try Data(contentsOf: F.paletteJSON(root, F.id(1001))).count
        print(String(format: "list() over %d palettes (%d bytes each): slowest of 5 %.3f ms", count, size, slowest))
        #expect(count == 500)
        #expect(slowest < 50)
        try? FileManager.default.removeItem(at: root)
    }

    // j) save of a document with an 8-tone token system under 10 ms.
    @Test func saveEightTones() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store, name: "Eight", content: F.eightTones(), topic: await F.topic())
        var slowest = 0.0
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            try await store.save(doc)
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        let size = try Data(contentsOf: F.paletteJSON(root, doc.id)).count
        print(String(format: "save, 8 tones (%d ramps, %d bytes): slowest of 5 %.3f ms", doc.tokens.ramps.count, size, slowest))
        #expect(slowest < 10)
        try? FileManager.default.removeItem(at: root)
    }
}
#endif
