import Foundation
import Testing
@testable import KoppsaStore

/// Audit 6, S30: the delete dialog's counts, read from the history's lines, match the history as loaded.
@Suite struct HistoryCountsTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    static func expected(_ log: HistoryLog) -> HistoryCounts {
        HistoryCounts(changes: log.records.filter { !$0.change.isSnapshot }.count, branches: max(0, log.branches.count - 1))
    }

    @Test func countsMatchTheLoadedHistory() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        #expect(try await F.store(root).historyCounts(for: doc.id) == HistoryCounts(changes: 0, branches: 0))
        let (main, _) = try await H.chain(store, doc.id, count: 120, start: H.start(), batch: 40)
        // Two branches from the middle of the line.
        let fork = main.filter { !H.isSnapshot($0) }[60]
        _ = try await H.chain(store, doc.id, count: 5, start: H.start(), parent: fork.id, batch: 5, offset: 500)
        _ = try await H.chain(store, doc.id, count: 3, start: H.start(), parent: fork.id, batch: 3, offset: 600)
        let log = try await F.store(root).loadHistory(for: doc.id)
        #expect(Self.expected(log) == HistoryCounts(changes: 128, branches: 2))
        // A fresh store reads the lines; the store that wrote them counts its cached history.
        #expect(try await F.store(root).historyCounts(for: doc.id) == Self.expected(log))
        #expect(try await store.historyCounts(for: doc.id) == Self.expected(log))

        // Every line the store writes is read from its bytes, and gives what decoding gives.
        let data = try Data(contentsOf: H.historyURL(root, doc.id))
        var start = 0, lines = [Range<Int>]()
        for (k, byte) in data.enumerated() where byte == 0x0A { lines.append(start..<k); start = k + 1 }
        for range in lines.dropFirst() {
            let scanned = try #require(PaletteStore.scan(data, range))
            let decoded = try PaletteStore.decoder.decode(PaletteStore.RecordOutline.self, from: data.subdata(in: range))
            #expect(scanned.id == decoded.id && scanned.parent == decoded.parent
                    && scanned.change.isSnapshot == decoded.change.isSnapshot)
        }

        // A cut-off last line is left out, as loading does.
        var cut = data
        cut.append(contentsOf: Array("{\"change\":{\"palette\":".utf8))
        try cut.write(to: H.historyURL(root, doc.id))
        #expect(try await F.store(root).historyCounts(for: doc.id) == Self.expected(log))
        try? FileManager.default.removeItem(at: root)
    }
}
