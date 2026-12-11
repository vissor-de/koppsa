import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
@testable import KoppsaStore

@Suite struct HistoryTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    // a) Append and reload; seq and parents; snapshots at the start and after every 50 records.
    @Test func appendAndReload() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let start = H.start()
        #expect(try await store.loadHistory(for: doc.id).records.isEmpty)

        var (written, _) = try await H.chain(store, doc.id, count: 1, start: start, batch: 1)
        #expect(written.count == 2)                                            // start snapshot, then the record
        let more = try await H.chain(store, doc.id, count: 119, start: start, parent: written.last!.id,
                                     from: try H.apply(written[1].change, to: start), batch: 30, offset: 1)
        written += more.records
        let log = try await store.loadHistory(for: doc.id)
        #expect(log.ignoredLastLine == nil)
        #expect(log.records == written)
        #expect(log.records.map(\.seq) == Array(1...123))
        let snapshots = log.records.filter(H.isSnapshot)
        #expect(snapshots.count == 3)
        #expect(snapshots[0].seq == 1 && snapshots[0].parent == nil)
        #expect(snapshots[0].change == .snapshot(start))
        let plain = log.records.filter { !H.isSnapshot($0) }
        #expect(plain.count == 120)
        #expect(plain[0].parent == snapshots[0].id)
        for k in 1..<plain.count { #expect(plain[k].parent == plain[k - 1].id) }
        #expect(snapshots[1].parent == plain[49].id && snapshots[1].seq == plain[49].seq + 1)
        #expect(snapshots[2].parent == plain[99].id && snapshots[2].seq == plain[99].seq + 1)
        #expect(snapshots.map(\.id) == [F.id(1002), F.id(1003), F.id(1004)])      // from the store's IDSource
        #expect(log.heads.map(\.id) == [plain.last!.id])

        let text = String(decoding: try Data(contentsOf: H.historyURL(root, doc.id)), as: UTF8.self)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines.count == 125 && lines.last == "")                       // header + 123 records + final newline
        #expect(lines[0] == "{\"kind\":\"header\",\"paletteID\":\"\(doc.id.uuidString)\",\"schema\":1}")
        #expect(lines[2].hasPrefix("{\"change\":{\"palette\":"))
        try? FileManager.default.removeItem(at: root)
    }

    // b) state(at:) for every record equals the state reached by applying the changes one by one.
    @Test func stateAtEveryRecord() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let (_, states) = try await H.chain(store, doc.id, count: 120, start: H.start(), batch: 7)
        let log = try await store.loadHistory(for: doc.id)
        #expect(states.count == 120)
        for (id, expected) in states {
            #expect(try log.state(at: id, naming: H.naming) == expected)
        }
        let all = try log.states(naming: H.naming)
        for (id, expected) in states { #expect(all[id] == expected) }
        try? FileManager.default.removeItem(at: root)
    }

    // c) Going back to record 10 and appending makes a second head; both heads' states are right.
    @Test func branches() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let start = H.start()
        let main = try await H.chain(store, doc.id, count: 30, start: start)
        let plain = main.records.filter { !H.isSnapshot($0) }
        let tenth = plain[9]
        let side = try await H.chain(store, doc.id, count: 5, start: start, parent: tenth.id, from: main.states[tenth.id]!,
                                     offset: 500)
        let log = try await store.loadHistory(for: doc.id)
        let heads = log.heads.map(\.id)
        let sidePlain = side.records.filter { !H.isSnapshot($0) }
        #expect(Set(heads) == [plain.last!.id, sidePlain.last!.id])
        #expect(try log.state(at: plain.last!.id, naming: H.naming) == main.states[plain.last!.id])
        #expect(try log.state(at: sidePlain.last!.id, naming: H.naming) == side.states[sidePlain.last!.id])
        #expect(log.children(of: tenth.id).map(\.id) == [plain[10].id, sidePlain[0].id])
        let branches = log.branches
        #expect(branches.map(\.head) == [plain.last!.id, sidePlain.last!.id])     // main first
        #expect(branches[1].timeline.prefix(11) == log.path(to: tenth.id)[...])
        #expect(branches[1].timeline.last == sidePlain.last!.id)
        #expect(branches.map(\.changes) == [30, 15])
        #expect(log.path(to: sidePlain[0].id).first == log.records[0].id)
        try? FileManager.default.removeItem(at: root)
    }

    // d) Replaying the same palette operations through the engine's History and through HistoryLog gives identical
    //    palettes, for every kind.
    @Test func agreesWithEngineHistory() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let start = H.start()
        var engine = History(start: start.palette)
        var log = HistoryLog(records: [])
        let snap = log.append(.snapshot(start), parent: nil, id: F.id(1), date: F.start)
        var parent = snap.id
        var ids = [UUID](), kinds = Set<String>()
        var n = 10

        func record(_ kind: OperationKind) throws {
            try engine.record(kind, date: F.start)
            n += 1
            let r = log.append(.palette(kind), parent: parent, id: F.id(n), date: F.start)
            parent = r.id
            ids.append(r.id)
            kinds.insert(String(describing: kind).components(separatedBy: "(").first!)
        }
        func recordResult(_ kind: OperationKind, _ after: Palette) throws {
            if case .restore(let nodeID) = kind { try engine.restore(nodeID) } else { try engine.recordResult(kind, after: after, date: F.start) }
            n += 1
            let r = log.append(.result(engine.current), parent: parent, id: F.id(n), date: F.start)
            parent = r.id
            ids.append(r.id)
            kinds.insert(String(describing: kind).components(separatedBy: "(").first!)
        }

        var p: Palette { engine.current }
        try recordResult(.extract(imageID: Fixtures.fujiDawnImageID, count: 5, seed: 1), Fixtures.fujiDawn)
        try record(.shuffleTone(toneID: p.tones[1].id, strength: 0.6, seed: 11))
        var seed: UInt64 = 1
        while (try? Operations.apply(.shufflePalette(mode: .keepMood, strength: 0.6, seed: seed), to: p)) == nil { seed += 1 }
        try record(.shufflePalette(mode: .keepMood, strength: 0.6, seed: seed))
        try record(.setDials(DialState(temperature: 0.3, chroma: 0.1, contrast: -0.2, fade: 0.1)))
        try record(.split(toneID: p.tones[2].id, mode: .lightness))
        try record(.merge(p.tones[2].id, p.tones[3].id))
        try record(.setColor(toneID: p.tones[0].id, color: OKLCH(L: 0.9, C: 0.02, h: 280)))
        try record(.setLock(toneID: p.tones[0].id, locked: true))
        try record(.reorder(p.tones.map(\.id).reversed()))
        try record(.rename("Dusk"))
        let suggestion = try #require(WhatsMissing.suggestions(for: p).first)
        try record(.addSuggestion(suggestion))
        try record(.remove(toneID: p.tones.first { !$0.locked }!.id))
        let restoreTo = engine.timeline(on: engine.branches[0].id)[3].id
        try recordResult(.restore(nodeID: restoreTo), p)
        #expect(kinds == ["extract", "shuffleTone", "shufflePalette", "setDials", "split", "merge", "setColor", "setLock",
                          "reorder", "rename", "addSuggestion", "remove", "restore"])

        let timeline = engine.timeline(on: engine.branches[0].id).dropFirst()
        #expect(timeline.count == ids.count)
        for (node, id) in zip(timeline, ids) {
            #expect(try log.state(at: id, naming: H.naming).palette == node.operation!.after)
        }

        // The same through the store.
        let written = try await store.appendHistory(log.records, for: doc.id, naming: H.naming)
        #expect(written.count == ids.count + 1)
        let loaded = try await store.loadHistory(for: doc.id)
        for (node, id) in zip(timeline, ids) {
            #expect(try loaded.state(at: id, naming: H.naming).palette == node.operation!.after)
        }
        try? FileManager.default.removeItem(at: root)
    }

    // e) Token edits and role changes restore the right tokens.
    @Test func tokensAndRoles() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let start = H.start()
        let rampID = start.tokens.ramps.first { $0.kind == .palette }!.id
        let oldName = start.tokens.ramps.first { $0.id == rampID }!.name
        var roles = start.roles
        let otherAccent = start.palette.tones.first { tone in
            tone.color.C > 0.08 && start.tokens.ramps.first { $0.anchorToneIDs.contains(tone.id) }?.id
                != start.tokens.semantic.first { $0.id == "accent" }!.light.rampID
        }!
        roles.accent = .tone(otherAccent.id)
        let changes: [HistoryChange] = [
            .palette(.rename("A")),
            .tokens(.renameRamp(rampID: rampID, to: "clay")),
            .tokens(.repoint(tokenID: "text.muted", mode: .light, to: StepRef(rampID: "neutral", step: 8))),
            .roles(roles),
            .palette(.setDials(DialState(temperature: 0.2, chroma: 0, contrast: 0, fade: 0))),
        ]
        let (records, states) = try await H.chain(store, doc.id, count: changes.count, start: start,
                                                  change: { i, _ in changes[i] })
        let plain = records.filter { !H.isSnapshot($0) }
        let log = try await store.loadHistory(for: doc.id)
        func tokens(_ k: Int) throws -> TokenSystem { try log.state(at: plain[k].id, naming: H.naming).tokens }
        #expect(try tokens(0).ramps.first { $0.id == rampID }!.name == oldName)       // before the rename
        #expect(try tokens(1).ramps.first { $0.id == rampID }!.name == "clay")
        #expect(try tokens(4).ramps.first { $0.id == rampID }!.name == "clay")      // kept through rebuilds
        #expect(try tokens(2).semantic.first { $0.id == "text.muted" }!.light.step == 8)
        #expect(try tokens(1).semantic.first { $0.id == "text.muted" }!.light.step != 8)
        let accentRamp = start.tokens.ramps.first { $0.anchorToneIDs.contains(otherAccent.id) }!.id
        #expect(try tokens(3).semantic.first { $0.id == "accent" }!.light.rampID == accentRamp)
        #expect(try tokens(2).semantic.first { $0.id == "accent" }!.light.rampID != accentRamp)
        #expect(try log.state(at: plain[3].id, naming: H.naming).roles == roles)
        for r in plain { #expect(try log.state(at: r.id, naming: H.naming) == states[r.id]) }
        try? FileManager.default.removeItem(at: root)
    }

    // f) A cut last line is ignored and reported; a damaged middle line makes the file unreadable and untouched.
    @Test func crashSafety() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let start = H.start()
        let first = try await H.chain(store, doc.id, count: 12, start: start)
        let url = H.historyURL(root, doc.id)
        let full = try Data(contentsOf: url)
        try full.dropLast(40).write(to: url)                                     // a crash mid-append

        let log = try await F.store(root).loadHistory(for: doc.id)
        #expect(log.records == Array(first.records.dropLast()))
        #expect(log.ignoredLastLine?.contains("14") == true)

        // Appending after the cut drops the partial line first.
        let plain = log.records.filter { !H.isSnapshot($0) }
        _ = try await H.chain(store, doc.id, count: 2, start: start, parent: plain.last!.id,
                              from: first.states[plain.last!.id]!, offset: 900)
        let again = try await F.store(root).loadHistory(for: doc.id)
        #expect(again.ignoredLastLine == nil && again.records.count == log.records.count + 2)

        // A damaged line in the middle.
        var lines = try Data(contentsOf: url).split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        lines[5] = Data("{\"change\":".utf8)[...]
        let damaged = Data(lines.joined(separator: [UInt8(ascii: "\n")]))
        try damaged.write(to: url)
        // Audit 1, S19: set aside as history.damaged.jsonl, never thrown; a new history starts.
        let fresh = F.store(root)
        #expect(try await fresh.loadHistory(for: doc.id).damagedSetAside != nil)
        #expect(try Data(contentsOf: url.deletingLastPathComponent().appendingPathComponent("history.damaged.jsonl")) == damaged)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        try? FileManager.default.removeItem(at: root)
    }

    @Test func rules() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let r = HistoryRecord(id: F.id(5), parent: nil, seq: 0, date: F.start, change: H.cheap(0))
        await #expect(throws: StoreError.historyStartMissing) { try await store.appendHistory([r], for: doc.id, naming: H.naming) }
        let bad = HistoryRecord(id: F.id(6), parent: F.id(99), seq: 0, date: F.start, change: H.cheap(0))
        await #expect(throws: StoreError.unknownHistoryRecord(F.id(99))) {
            try await store.appendHistory([bad], for: doc.id, start: H.start(), naming: H.naming)
        }
        #expect(!F.exists(H.historyURL(root, doc.id)))
        await #expect(throws: StoreError.notFound(F.id(3))) { try await store.loadHistory(for: F.id(3)) }
        try? FileManager.default.removeItem(at: root)
    }

    // The history moves with the folder and is copied by duplicate, with the new palette ID in its header.
    @Test func historyMovesAndCopies() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        _ = try await H.chain(store, doc.id, count: 3, start: H.start())
        let log = try await store.loadHistory(for: doc.id)
        var withCursor = try await store.load(doc.id)
        withCursor.historyCursor = log.records.last!.id
        try await store.save(withCursor)
        let copy = try await store.duplicate(doc.id)
        #expect(copy.historyCursor == log.records.last!.id)
        #expect(try await store.loadHistory(for: copy.id).records == log.records)
        let header = String(decoding: try Data(contentsOf: H.historyURL(root, copy.id)), as: UTF8.self).split(separator: "\n")[0]
        #expect(header.contains(copy.id.uuidString))
        try await store.delete(doc.id)
        #expect(F.exists(root.appendingPathComponent("Trash/\(doc.id.uuidString)/history.jsonl")))
        try await store.restore(doc.id)
        #expect(try await store.loadHistory(for: doc.id).records == log.records)
        #expect(try await store.load(doc.id).historyCursor == log.records.last!.id)
        try? FileManager.default.removeItem(at: root)
    }
}
