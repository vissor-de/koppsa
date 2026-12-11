import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import KoppsaTopic
@testable import KoppsaStore

/// Audit 6, S1: HistoryStates gives exactly the states the old full replay gave (HistoryReferenceReplay.swift),
/// from checkpoints every 64 changes and at most 32 recent states.
@Suite struct HistoryStatesTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    // MARK: Random histories

    /// A small seeded generator (SplitMix64), so every sequence can be run again.
    struct Rng {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }
        mutating func unit() -> Double { Double(next() % 1_000_000) / 1_000_000 }
    }

    /// One random change valid for `s`: adds (split, or a restore with a tone more), removes, reorders, tone edits
    /// (colour, lock, shuffle), shifts (dials, palette shuffle), restores (an earlier palette), roles and tokens.
    static func change(_ rng: inout Rng, for s: HistoryState, earlier: [Palette]) -> HistoryChange {
        let tones = s.palette.tones
        let tone = tones[rng.int(tones.count)]
        switch rng.int(12) {
        case 0 where tones.count < 4:
            return .palette(.split(toneID: tone.id, mode: SplitMode.allCases[rng.int(3)], distance: nil))
        case 0:
            return .palette(.remove(toneID: tone.id))
        case 1:
            return .palette(.remove(toneID: tone.id))
        case 2:
            var ids = tones.map(\.id)
            for k in ids.indices.reversed() { ids.swapAt(k, rng.int(k + 1)) }
            return .palette(.reorder(ids))
        case 3, 4:
            var c = tone.color
            c.L = min(0.95, max(0.08, c.L + (rng.unit() - 0.5) * 0.1))
            if rng.int(2) == 0 { c.h = (c.h + rng.unit() * 40).truncatingRemainder(dividingBy: 360) }
            return .palette(.setColor(toneID: tone.id, color: c))
        case 5:
            return .palette(.setLock(toneID: tone.id, locked: !tone.locked))
        case 6:
            return .palette(.shuffleTone(toneID: tone.id, strength: 0.5, seed: rng.next()))
        case 7:
            return .palette(.setDials(DialState(temperature: rng.unit() - 0.5, chroma: (rng.unit() - 0.5) / 2,
                                                contrast: 0, fade: rng.unit() / 4)))
        case 8:
            return .palette(.shufflePalette(mode: .keepMood, strength: 0.4, seed: rng.next()))
        case 9:
            return .result(earlier[rng.int(earlier.count)])
        case 10:
            return .roles(Roles.automatic(for: s.palette))
        default:
            return .tokens(.setPinned(tokenID: "text.muted", rng.int(2) == 0))
        }
    }

    /// A random history: mostly a line, sometimes a branch from an earlier record (an undo then an edit), sometimes
    /// a snapshot written after a record. Changes the engine refuses are left out.
    static func history(seed: UInt64, count: Int, naming: Naming) -> HistoryLog {
        var rng = Rng(state: seed)
        let start = H.start(F.small())
        var log = HistoryLog(records: [])
        let root = log.append(.snapshot(start), parent: nil, id: UUID(), date: Date(timeIntervalSince1970: 0))
        var states = [root.id: start]
        var nodes = [root.id]
        var palettes = [start.palette]
        var parent = root.id
        var tries = 0
        while nodes.count < count + 1 && tries < count * 4 {
            tries += 1
            if rng.int(8) == 0 { parent = nodes[rng.int(nodes.count)] }
            // Safe: every node has a state.
            let s = states[parent]!
            let c = change(&rng, for: s, earlier: palettes)
            guard let next = try? HistoryLog.applying(c, to: s, naming: naming) else { continue }
            let r = log.append(c, parent: parent, id: UUID(), date: Date(timeIntervalSince1970: Double(nodes.count)))
            states[r.id] = next
            nodes.append(r.id)
            palettes.append(next.palette)
            parent = r.id
            if rng.int(20) == 0 {
                log.append(.snapshot(next), parent: r.id, id: UUID(), date: r.date)
            }
        }
        return log
    }

    /// The log's first `n` records, as a history read before the rest was saved.
    static func prefix(_ log: HistoryLog, _ n: Int) -> HistoryLog { HistoryLog(records: Array(log.records.prefix(n))) }

    // a) Seeded random edit sequences (50 in the default run, all 200 when KOPPSA_SPEED is set): every state equals the old full replay, read cold, through the recent
    //    states, along a visit, and after the history grew save by save. Every 20th sequence runs past two
    //    checkpoints (130 to 159 records); the rest have 1 to 40. Two cases of alternate seeds: in a debug build, colour
    //    conversion on many threads at once spends its time on shared reference counts.
    @Test(arguments: 0..<2)
    func equalsFullReplay(chunk: Int) throws {
        let naming = try JSONDecoder().decode(Naming.self, from: JSONEncoder().encode(H.naming))
        let seeds = ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil ? 200 : 50
        for seed in stride(from: chunk, to: seeds, by: 2) { try Self.check(seed: seed, naming: naming) }
    }

    static func check(seed: Int, naming: Naming) throws {
        let count = seed % 20 == 0 ? 130 + seed % 30 : 1 + (seed * 37) % 40
        let log = history(seed: UInt64(seed) &* 0x5851_F42D_4C95_7F2D &+ 1, count: count, naming: naming)
        let reference = try log.states(naming: naming)

        // Cold: built at once. Every state is at most 63 changes from a checkpoint or snapshot; a visit along every
        // record gives each one, and the longest replays and a random sample are run in full.
        var cold = try HistoryStates(log: log, naming: naming)
        let order = log.records.filter { reference[$0.id] != nil }.map(\.id)
        var lengths = [UUID: Int]()
        for id in order {
            lengths[id] = try cold.replayLength(to: id)
            #expect(lengths[id]! < HistoryStates.checkpointEvery)
        }
        var rng = Rng(state: UInt64(seed))
        let longest = order.sorted { lengths[$0]! > lengths[$1]! }.prefix(4)
        for id in Array(longest) + (0..<4).map({ _ in order[rng.int(order.count)] }) {
            #expect(try cold.replay(to: id) == reference[id])
        }
        var seen = 0
        try cold.visit(order) { r, after, _ in
            seen += 1
            #expect(after == reference[r.id])
        }
        #expect(seen == reference.count)
        // Through the recent states, in a random order.
        let ids = order
        for _ in 0..<min(24, ids.count * 2) {
            let id = ids[rng.int(ids.count)]
            #expect(try cold.state(at: id) == reference[id])
        }
        #expect(cold.recent.count <= HistoryStates.recentLimit)

        // Save by save: a first read, then appends of one to five records.
        var n = 1 + rng.int(max(1, log.records.count))
        var grown = try HistoryStates(log: prefix(log, n), naming: naming)
        while n < log.records.count {
            n = min(log.records.count, n + 1 + rng.int(5))
            try grown.update(to: prefix(log, n))
            let last = log.records[n - 1]
            if !last.change.isSnapshot { #expect(grown.cached(last.id) == reference[last.id]) }
        }
        for (id, s) in grown.checkpoints { #expect(s == reference[id]) }
        for id in order { #expect(try grown.replayLength(to: id) < HistoryStates.checkpointEvery) }
        // A visit along every record gives each state and its parent's.
        var visited = 0
        try grown.visit(order) { r, after, before in
            visited += 1
            #expect(after == reference[r.id])
            #expect(before == r.parent.flatMap { reference[$0] })
        }
        #expect(visited == reference.count)
        // Palettes and roles alone, along every record, are the states' own.
        var looked = 0
        try grown.visitLooks(order) { r, after, before in
            looked += 1
            // Safe: every visited record has a reference state.
            let s = reference[r.id]!
            #expect(after == HistoryLook(s))
            #expect(before == r.parent.flatMap { reference[$0] }.map(HistoryLook.init))
        }
        #expect(looked == reference.count)
    }

    // MARK: Edge cases

    /// A line of `changes` palette edits after the first snapshot, with no snapshot written after any.
    static func line(_ changes: Int) throws -> HistoryLog {
        var log = HistoryLog(records: [])
        var s = H.start(F.small())
        var parent = log.append(.snapshot(s), parent: nil, id: UUID(), date: Date()).id
        for i in 0..<changes {
            let c = H.change(i, for: s)
            s = try HistoryLog.applying(c, to: s, naming: H.naming)
            parent = log.append(c, parent: parent, id: UUID(), date: Date()).id
        }
        return log
    }

    @Test func emptyHistory() throws {
        let empty = HistoryLog(records: [])
        var states = try HistoryStates(log: empty, naming: H.naming)
        #expect(states.checkpoints.isEmpty && states.recent.isEmpty)
        #expect(throws: StoreError.self) { try states.replay(to: UUID()) }
        // The first save after an empty history is an append.
        let log = try Self.line(3)
        #expect(HistoryStates.extends(log, empty))
        try states.update(to: log)
        for (id, s) in try log.states(naming: H.naming) { #expect(try states.state(at: id) == s) }
    }

    @Test func singleRecord() throws {
        let log = try Self.line(0)
        var states = try HistoryStates(log: log, naming: H.naming)
        let root = log.records[0]
        #expect(states.cached(root.id) == H.start(F.small()))
        #expect(try states.state(at: root.id) == H.start(F.small()))
        #expect(states.distance(root.id) == 0 && states.checkpoints.isEmpty)
    }

    // 64 records (the snapshot and 63 changes) need no checkpoint; 65 have one, at the 64th change.
    @Test(arguments: [64, 65])
    func checkpointBoundary(records: Int) throws {
        let log = try Self.line(records - 1)
        let reference = try log.states(naming: H.naming)
        let states = try HistoryStates(log: log, naming: H.naming)
        #expect(states.checkpoints.count == (records == 65 ? 1 : 0))
        if records == 65 {
            let last = log.records[64]
            #expect(states.distance(last.id) == 64)
            #expect(states.checkpoints[last.id] == reference[last.id])
            #expect(try states.replayLength(to: last.id) == 0)
        }
        #expect(try states.replayLength(to: log.records[63].id) == 63)
        for (id, s) in reference { #expect(try states.replay(to: id) == s) }
    }

    // A restore to the first record's palette gives that palette back, and the first record keeps its own state.
    @Test func restoreToRecordZero() throws {
        var log = try Self.line(70)
        let start = H.start(F.small())
        let restore = log.append(.result(start.palette), parent: log.records.last!.id, id: UUID(), date: Date())
        let reference = try log.states(naming: H.naming)
        var states = try HistoryStates(log: log, naming: H.naming)
        #expect(try states.state(at: restore.id) == reference[restore.id])
        #expect(try states.state(at: restore.id).palette == start.palette)
        #expect(try states.state(at: log.records[0].id) == start)
    }

    // Undo walks from 130 changes back across the checkpoints at 128 and 64, with nothing recent but the cursor.
    @Test func undoAcrossCheckpoints() throws {
        let log = try Self.line(130)
        let reference = try log.states(naming: H.naming)
        var states = try HistoryStates(log: log, naming: H.naming)
        #expect(states.checkpoints.count == 2)
        var cursor = log.records.last!.id
        #expect(try states.state(at: cursor) == reference[cursor])
        while let parent = log.record(cursor)?.parent {
            #expect(try states.state(at: parent) == reference[parent])
            #expect(try states.replayLength(to: parent) < HistoryStates.checkpointEvery)
            cursor = parent
        }
        #expect(states.recent.count == HistoryStates.recentLimit)
        // Redo all the way back is served the same way.
        for r in log.records.dropFirst() { #expect(try states.state(at: r.id) == reference[r.id]) }
    }

    // A fold (records dropped from the front) starts the states again and keeps the recent ones still there.
    @Test func foldStartsAgain() throws {
        let log = try Self.line(90)
        var states = try HistoryStates(log: log, naming: H.naming)
        let reference = try log.states(naming: H.naming)
        let keep = log.records[80].id
        _ = try states.state(at: keep)
        // The newest 40 changes, from a snapshot of the 50th.
        let cut = log.records[50]
        // Safe: every change has a state.
        var records = [HistoryRecord(id: UUID(), parent: nil, seq: 1, date: cut.date, change: .snapshot(reference[cut.id]!))]
        for (k, r) in log.records[51...].enumerated() {
            records.append(HistoryRecord(id: r.id, parent: k == 0 ? records[0].id : r.parent, seq: k + 2, date: r.date,
                                         change: r.change))
        }
        let folded = HistoryLog(records: records)
        #expect(!HistoryStates.extends(folded, log))
        try states.update(to: folded)
        #expect(states.recent[keep] == reference[keep])
        for r in folded.records.dropFirst() { #expect(try states.replay(to: r.id) == reference[r.id]) }
    }
}
