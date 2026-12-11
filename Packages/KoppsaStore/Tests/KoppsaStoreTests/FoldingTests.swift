import Foundation
import Testing
@testable import KoppsaStore

@Suite struct FoldingTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    // g) Batched folding: appends up to 5,500 records never rewrite the file; the 5,501st folds to the newest 5,000
    //    plus inserted snapshots, with an atomic replace; states are unchanged.
    @Test func folding() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let start = H.start(F.small())
        let first = try await H.chain(store, doc.id, count: 5000, start: start, batch: 1000, change: { i, _ in H.cheap(i) })
        let before = try await store.loadHistory(for: doc.id)
        #expect(before.records.filter { !H.isSnapshot($0) }.count == 5000)
        let beforeStates = try before.states(naming: H.naming)

        let replaced = Replaced()
        await store.setReplaceHook { temporary, destination in
            replaced.add(destination.lastPathComponent)
            try PaletteStore.rename(temporary, destination)
        }
        func plainCount() async throws -> Int {
            try await F.store(root).loadHistory(for: doc.id).records.filter { !H.isSnapshot($0) }.count
        }
        let last = before.records.last { !H.isSnapshot($0) }!
        let a = try await H.chain(store, doc.id, count: 499, start: start, parent: last.id, from: first.states[last.id]!,
                                  batch: 499, offset: 5000, change: { i, _ in H.cheap(i) })
        #expect(replaced.names.isEmpty)
        #expect(try await plainCount() == 5499)
        let aLast = a.records.last { !H.isSnapshot($0) }!
        let b = try await H.chain(store, doc.id, count: 1, start: start, parent: aLast.id, from: a.states[aLast.id]!,
                                  batch: 1, offset: 5499, change: { i, _ in H.cheap(i) })
        #expect(replaced.names.isEmpty)
        #expect(try await plainCount() == 5500)
        let bLast = b.records.last { !H.isSnapshot($0) }!
        let c = try await H.chain(store, doc.id, count: 1, start: start, parent: bLast.id, from: b.states[bLast.id]!,
                                  batch: 1, offset: 5500, change: { i, _ in H.cheap(i) })
        #expect(replaced.names == ["history.jsonl"])
        await store.setReplaceHook(nil)
        let more = (records: a.records + b.records + c.records,
                    states: a.states.merging(b.states) { x, _ in x }.merging(c.states) { x, _ in x })

        let after = try await F.store(root).loadHistory(for: doc.id)
        let plain = after.records.filter { !H.isSnapshot($0) }
        #expect(plain.count == 5000)
        let allPlain = before.records.filter { !H.isSnapshot($0) } + more.records.filter { !H.isSnapshot($0) }
        #expect(plain.map(\.id) == allPlain.suffix(5000).map(\.id))
        // One inserted snapshot: the dropped parent of the oldest kept record, under the same ID.
        let oldest = plain[0]
        let root0 = try #require(after.records.first { $0.id == oldest.parent })
        #expect(H.isSnapshot(root0) && root0.parent == nil)
        #expect(root0.change == .snapshot(beforeStates[oldest.parent!]!))
        #expect(after.records.filter { H.isSnapshot($0) && $0.parent == nil }.count == 1)
        #expect(after.records.map(\.seq) == after.records.map(\.seq).sorted())

        let afterStates = try after.states(naming: H.naming)
        for r in plain {
            let expected = beforeStates[r.id] ?? more.states[r.id]
            #expect(afterStates[r.id] == expected)
        }
        for r in plain.suffix(30) { #expect(try after.state(at: r.id, naming: H.naming) == afterStates[r.id]) }
        try? FileManager.default.removeItem(at: root)
    }
}

final class Replaced: @unchecked Sendable {
    private let lock = NSLock()
    private var list = [String]()
    func add(_ s: String) { lock.withLock { list.append(s) } }
    var names: [String] { lock.withLock { list } }
}
