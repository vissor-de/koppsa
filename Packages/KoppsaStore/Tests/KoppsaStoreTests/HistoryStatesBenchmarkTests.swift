#if !DEBUG
import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
@testable import KoppsaStore

/// Audit 6, S1 and S30: the history without the full replay, measured. Release only, serial, best of 5, and only
/// when KOPPSA_SPEED is set, like the other speed harnesses.
/// Run with: KOPPSA_SPEED=1 swift test -c release --filter HistoryStatesBenchmark
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct HistoryStatesBenchmarkTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    static func ms(_ body: () throws -> Void) rethrows -> Double {
        let t0 = DispatchTime.now().uptimeNanoseconds
        try body()
        return Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
    }

    /// The best of `runs`.
    static func best(_ runs: Int = 5, _ body: () throws -> Void) rethrows -> Double {
        var times = [Double]()
        for _ in 0..<runs { times.append(try ms(body)) }
        return times.min()!
    }

    static func setColor(_ i: Int, _ s: HistoryState) -> HistoryChange {
        let tone = s.palette.tones[i % s.palette.tones.count]
        var c = tone.color
        c.L = min(0.95, max(0.1, c.L + (i % 2 == 0 ? 0.004 : -0.004)))
        return .palette(.setColor(toneID: tone.id, color: c))
    }

    /// Encoded size of the states the cache holds, in bytes.
    static func held(_ s: HistoryStates) throws -> Int {
        let e = JSONEncoder()
        return try s.checkpoints.values.reduce(0) { $0 + (try e.encode($1).count) }
            + s.recent.values.reduce(0) { $0 + (try e.encode($1).count) }
    }

    /// Fills the recent states (32 records spread over the history), then measures what the cache holds.
    static func filled(_ log: HistoryLog) throws -> HistoryStates {
        var s = try HistoryStates(log: log, naming: H.naming)
        let ids = log.records.filter { !$0.change.isSnapshot }.map(\.id)
        for k in 0..<HistoryStates.recentLimit { _ = try s.state(at: ids[k * ids.count / HistoryStates.recentLimit]) }
        return s
    }

    /// The slowest cold rebuild (nothing recent) over the records with the longest replays and a spread of others.
    static func coldWorst(_ log: HistoryLog) throws -> (ms: Double, length: Int) {
        let s = try HistoryStates(log: log, naming: H.naming)
        let ids = log.records.filter { !$0.change.isSnapshot }.map(\.id)
        let lengths = try Dictionary(uniqueKeysWithValues: ids.map { ($0, try s.replayLength(to: $0)) })
        let longest = ids.sorted { lengths[$0]! > lengths[$1]! }.prefix(20)
        let spread = stride(from: 0, to: ids.count, by: max(1, ids.count / 20)).map { ids[$0] }
        var worst = 0.0
        for id in Array(longest) + spread { worst = max(worst, try best { _ = try s.replay(to: id) }) }
        return (worst, lengths.values.max() ?? 0)
    }

    // The history as the app writes it (a snapshot after every 50 changes), 8 tones.
    @Test(arguments: [500, 2000, 5000])
    func afterASave(count: Int) async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store, content: F.eightTones())
        // One change past the count: the last save is a plain one, with no snapshot written after it.
        _ = try await H.chain(store, doc.id, count: count + 1, start: H.start(F.eightTones()), batch: 1000,
                              change: Self.setColor)
        let log = try await store.loadHistory(for: doc.id)
        // The history before the last save: without the last change and the snapshot written after it.
        let last = log.records.lastIndex { !$0.change.isSnapshot }!
        let before = HistoryLog(records: Array(log.records[..<last]))
        let cursor = log.records[last].id, parent = log.records[last].parent!

        let replay = try Self.best(3) { _ = try log.states(naming: H.naming) }
        let load = try Self.best { _ = try HistoryStates(log: log, naming: H.naming) }
        var previous = try HistoryStates(log: before, naming: H.naming)
        _ = try previous.state(at: parent)
        // Everything a save costs: the new record's state from its parent's, then the toolbar's two lookups.
        var lookups = 0.0
        let save = try Self.best {
            var s = previous
            try s.update(to: log)
            lookups = Self.ms { _ = s.cached(cursor); _ = s.cached(parent) }
        }
        var after = previous
        try after.update(to: log)
        #expect(after.cached(cursor) == (try log.state(at: cursor, naming: H.naming)))
        let cold = try Self.coldWorst(log)
        let bytes = try Self.held(Self.filled(log))
        print(String(format: "SPEED history %d records, 8 tones: full replay (before) %.1f ms; load with checkpoints "
                     + "%.2f ms; after a save %.3f ms (of which the main actor's lookups %.4f ms); cold rebuild worst "
                     + "%.2f ms (%d changes); cache %.2f MB encoded",
                     count, replay, load, save, lookups, cold.ms, cold.length, Double(bytes) / 1_048_576))
        #expect(save < 5)
        #expect(cold.ms < 20)
        #expect(Double(bytes) < 8 * 1_048_576)
        try? FileManager.default.removeItem(at: root)
    }

    // The worst case for the checkpoints: 5,000 changes with no snapshot written after any (a file from before
    // snapshots, or a long branch), 8 tones.
    @Test func noSnapshots() throws {
        var log = HistoryLog(records: [])
        var s = H.start(F.eightTones())
        var parent = log.append(.snapshot(s), parent: nil, id: UUID(), date: Date()).id
        for i in 0..<5000 {
            let c = Self.setColor(i, s)
            s = try HistoryLog.applying(c, to: s, naming: H.naming)
            parent = log.append(c, parent: parent, id: UUID(), date: Date()).id
        }
        let load = try Self.best(3) { _ = try HistoryStates(log: log, naming: H.naming) }
        let states = try Self.filled(log)
        let cold = try Self.coldWorst(log)
        let bytes = try Self.held(states)
        // One more change, as a save appends it.
        let next = Self.setColor(5000, s)
        var grown = log
        grown.append(next, parent: parent, id: UUID(), date: Date())
        var previous = try HistoryStates(log: log, naming: H.naming)
        _ = try previous.state(at: parent)
        let save = try Self.best {
            var t = previous
            try t.update(to: grown)
        }
        print(String(format: "SPEED history 5000 changes, no stored snapshots, 8 tones: load %.1f ms (off the main "
                     + "actor, %d checkpoints); after a save %.3f ms; cold rebuild worst %.2f ms (%d changes); cache "
                     + "%.2f MB encoded", load, states.checkpoints.count, save, cold.ms, cold.length,
                     Double(bytes) / 1_048_576))
        #expect(cold.length < HistoryStates.checkpointEvery)
        #expect(save < 5)
        #expect(cold.ms < 20)
        #expect(Double(bytes) < 8 * 1_048_576)
    }

    // S30: the delete dialog's counts against reading the whole history, 5,000 changes, 8 tones.
    @Test func deleteDialogCounts() async throws {
        let root = F.root()
        let doc = try await F.create(F.store(root), content: F.eightTones())
        _ = try await H.chain(F.store(root), doc.id, count: 5000, start: H.start(F.eightTones()), batch: 1000,
                              change: Self.setColor)
        var counts = HistoryCounts(changes: 0, branches: 0), log = HistoryLog(records: [])
        var full = [Double](), light = [Double]()
        for _ in 0..<5 {
            let a = F.store(root), b = F.store(root)
            let t0 = DispatchTime.now().uptimeNanoseconds
            log = try await a.loadHistory(for: doc.id)
            let t1 = DispatchTime.now().uptimeNanoseconds
            counts = try await b.historyCounts(for: doc.id)
            let t2 = DispatchTime.now().uptimeNanoseconds
            full.append(Double(t1 - t0) / 1e6)
            light.append(Double(t2 - t1) / 1e6)
        }
        #expect(counts == HistoryCounts(changes: log.records.filter { !$0.change.isSnapshot }.count,
                                        branches: max(0, log.branches.count - 1)))
        print(String(format: "SPEED delete dialog counts, 5000 changes: loadHistory %.1f ms, historyCounts %.1f ms",
                     full.min()!, light.min()!))
        try? FileManager.default.removeItem(at: root)
    }
}
#endif
