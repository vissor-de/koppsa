#if !DEBUG
import Foundation
import Testing
import KoppsaTokens
@testable import KoppsaStore

/// Release-only timing. Run with `swift test -c release --no-parallel --filter Performance`.
@Suite struct HistoryPerformanceTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    static func time(_ label: String, _ body: () async throws -> Void) async rethrows -> Double {
        var slowest = 0.0
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            try await body()
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        print(String(format: "%@: slowest of 5 %.3f ms", label, slowest))
        return slowest
    }

    // h) state(at:) 49 records after a snapshot, every one a palette change with a token rebuild (8 tones).
    @Test func stateWorstCase() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store, content: F.eightTones())
        let start = H.start(F.eightTones())
        let (records, _) = try await H.chain(store, doc.id, count: 99, start: start, batch: 99, change: { i, s in
            let tone = s.palette.tones[i % s.palette.tones.count]
            var c = tone.color
            c.L = min(0.95, max(0.1, c.L + (i % 2 == 0 ? 0.004 : -0.004)))
            return .palette(.setColor(toneID: tone.id, color: c))
        })
        let log = try await store.loadHistory(for: doc.id)
        let target = records.last { !H.isSnapshot($0) }!
        #expect(log.path(to: target.id).count == 100)                 // start snapshot + 99 records
        #expect(PaletteStore.recordsSinceSnapshot(log) == 49)        // 49 records after the snapshot of record 50
        let slowest = try await Self.time("state(at:), 49 palette changes after a snapshot, 8 tones") {
            _ = try log.state(at: target.id, naming: H.naming)
        }
        #expect(slowest < 50)
        try? FileManager.default.removeItem(at: root)
    }

    // h) loadHistory for 5,000 records; appendHistory of one record (no fold); the folding append (the 5,501st record).
    @Test func loadAndAppend() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let first = try await H.chain(store, doc.id, count: 5000, start: H.start(F.small()), batch: 1000, change: { i, _ in H.cheap(i) })
        let size = try Data(contentsOf: H.historyURL(root, doc.id)).count
        var count = 0
        let load = try await Self.time("loadHistory, 5,000 records + 101 snapshots (\(size / 1024) KB)") {
            count = try await F.store(root).loadHistory(for: doc.id).records.count
        }
        #expect(count == 5000 + 101)
        #expect(load < 150)

        var parent = first.records.last { !H.isSnapshot($0) }!.id
        _ = try await store.loadHistory(for: doc.id)
        var n = 0
        func record() -> HistoryRecord {
            n += 1
            let r = HistoryRecord(id: UUID(), parent: parent, seq: 0, date: F.start, change: H.cheap(n))
            parent = r.id
            return r
        }
        let append = try await Self.time("appendHistory, one record (no fold)") {
            _ = try await store.appendHistory([record()], for: doc.id, naming: H.naming)
        }
        #expect(append < 5)

        // Each run refills to 5,500 records (untimed), then times the append of the 5,501st, which folds to 5,000.
        var slowest = 0.0
        for _ in 0..<5 {
            let plain = try await store.loadHistory(for: doc.id).plainCount
            _ = try await store.appendHistory((0..<(5500 - plain)).map { _ in record() }, for: doc.id, naming: H.naming)
            #expect(try await store.loadHistory(for: doc.id).plainCount == 5500)
            let t0 = DispatchTime.now().uptimeNanoseconds
            _ = try await store.appendHistory([record()], for: doc.id, naming: H.naming)
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
            #expect(try await store.loadHistory(for: doc.id).plainCount == 5000)
        }
        print(String(format: "appendHistory, the folding append (5,501st record): slowest of 5 %.3f ms", slowest))
        #expect(slowest < 50)
        try? FileManager.default.removeItem(at: root)
    }
}
#endif
