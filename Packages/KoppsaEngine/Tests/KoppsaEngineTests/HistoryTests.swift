import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct HistoryTests {
    static let reed = ReplayTests.reed
    static let fuji = ReplayTests.fuji
    static let sunrise = ReplayTests.sunrise
    static let night = ReplayTests.night

    static let five: [OperationKind] = [
        .rename("One"),
        .setColor(toneID: fuji, color: OKLCH(hex: "#2a4fc0")!),
        .setLock(toneID: night, locked: true),
        .setDials(DialState(temperature: 0.3, chroma: 0, contrast: 0, fade: 0)),
        .rename("Five"),
    ]

    @Test func undoRedoAndClassicRedoDrop() throws {
        var h = History(start: Fixtures.fujiDawn)
        #expect(!h.canUndo && !h.canRedo)
        var states = [h.current]
        for k in Self.five {
            try h.record(k, date: Date(timeIntervalSinceReferenceDate: 0))
            states.append(h.current)
        }
        #expect(h.current.name == "Five")
        #expect(h.changes(on: h.currentBranch) == 5)
        h.undo(); #expect(h.current == states[4])
        h.undo(); #expect(h.current == states[3])
        #expect(h.canRedo)
        h.redo(); #expect(h.current == states[4])
        #expect(h.current.dials.temperature == 0.3)

        // Recording after an undo drops the redo path from this branch.
        h.undo()
        let nodeCount = h.nodes.count
        try h.record(.rename("Other"))
        #expect(!h.canRedo)
        #expect(h.current.name == "Other")
        #expect(h.nodes.count == nodeCount + 1)  // the old nodes stay in the tree
        #expect(h.changes(on: h.currentBranch) == 4)
        #expect(h.timeline(on: h.currentBranch).map { h.palette(at: $0.id)! }.prefix(4) == states.prefix(4))

        // Undo never goes above the root.
        for _ in 0..<10 { h.undo() }
        #expect(h.current == Fixtures.fujiDawn && !h.canUndo)
    }

    @Test func branchesSwitchAndMakeMain() throws {
        var h = History(start: Fixtures.fujiDawn)
        for k in Self.five.prefix(3) { try h.record(k) }
        let main = h.currentBranch
        let mainHead = h.cursor
        h.undo()  // branch from the second state
        let forkPoint = h.cursor
        h.branch(named: "Warmer dawn")
        let warm = h.currentBranch
        #expect(warm != main && h.cursor == forkPoint)
        try h.record(.setDials(DialState(temperature: 0.6, chroma: 0, contrast: 0, fade: 0)))
        try h.record(.rename("Warmer dawn"))
        let warmHead = h.cursor
        print("main: \(h.changes(on: main)) changes, Warmer dawn: \(h.changes(on: warm)) changes")
        #expect(h.changes(on: main) == 3)
        #expect(h.changes(on: warm) == 4)
        #expect(h.timeline(on: warm).last?.id == warmHead)
        #expect(h.timeline(on: warm).first?.id == h.root)

        h.switchTo(branch: main)
        #expect(h.cursor == mainHead && h.currentBranch == main)
        #expect(h.current.name == "One")
        #expect(h.branches.map(\.name) == ["Main", "Warmer dawn"])

        h.makeMain(warm)
        #expect(h.branches.map(\.id) == [warm, main])
        #expect(h.branches.first { $0.id == warm }?.head == warmHead)
        #expect(h.branches.first { $0.id == main }?.head == mainHead)
        #expect(h.currentBranch == main)  // making main does not switch
        h.switchTo(branch: warm)
        #expect(h.current.name == "Warmer dawn" && h.current.dials.temperature == 0.6)
    }

    @Test func restoreAndPreview() throws {
        var h = History(start: Fixtures.fujiDawn)
        for k in Self.five { try h.record(k) }
        let early = h.timeline(on: h.currentBranch)[1].id
        let cursor = h.cursor
        // Preview does not move the cursor.
        #expect(h.palette(at: early)?.name == "One")
        #expect(h.cursor == cursor)
        try h.restore(early)
        let node = h.nodes[h.cursor]!
        #expect(node.parent == cursor)
        #expect(node.operation?.kind == .restore(nodeID: early))
        #expect(node.operation?.after == h.palette(at: early))
        #expect(h.current == h.palette(at: early))
        #expect(h.changes(on: h.currentBranch) == 6)
        #expect(throws: OperationError.unknownNode) { try h.restore(UUID()) }
    }

    @Test func codableRoundTrip() throws {
        var h = History(start: Fixtures.fujiDawn)
        for k in Self.five { try h.record(k) }
        h.undo()
        h.branch(named: "Warmer dawn")
        try h.record(.shuffleTone(toneID: Self.reed, strength: 0.35, seed: 3))
        let data = try JSONEncoder().encode(h)
        let back = try JSONDecoder().decode(History.self, from: data)
        print("History JSON: \(data.count) bytes for \(h.nodes.count) nodes")
        #expect(back == h)
    }

    @Test func noCandidateShuffleIsNotRecorded() throws {
        var h = History(start: Fixtures.fujiDawn)
        try h.record(.setLock(toneID: Self.night, locked: true))
        let before = h
        #expect(throws: OperationError.noChange) {
            try h.record(.shuffleTone(toneID: Self.night, strength: 0.35, seed: 7))
        }
        #expect(h == before)
    }

    @Test func recordResultForExtractAndRestore() throws {
        var h = History(start: Fixtures.fujiDawn)
        var extracted = Fixtures.fujiDawn
        extracted.name = "From fuji.jpg"
        let date = Date(timeIntervalSinceReferenceDate: 100)
        try h.recordResult(.extract(imageID: Fixtures.fujiDawnImageID, count: 5, seed: 42), after: extracted, date: date)
        #expect(h.current == extracted)
        let node = h.nodes[h.cursor]!
        #expect(node.parent == h.root)
        #expect(node.operation?.before == Fixtures.fujiDawn)
        #expect(node.operation?.after == extracted)
        #expect(node.operation?.date == date)
        #expect(try Operations.replay(node.operation!) == extracted)
        #expect(h.changes(on: h.currentBranch) == 1)
        try h.recordResult(.restore(nodeID: h.root), after: Fixtures.fujiDawn)
        #expect(h.current == Fixtures.fujiDawn && h.changes(on: h.currentBranch) == 2)
        h.undo()
        #expect(h.current == extracted)
    }

    @Test func recordResultRefusesReplayableKinds() throws {
        var h = History(start: Fixtures.fujiDawn)
        let before = h
        #expect(throws: OperationError.useRecord) { try h.recordResult(.rename("x"), after: Fixtures.fujiDawn) }
        #expect(throws: OperationError.useRecord) {
            try h.recordResult(.shuffleTone(toneID: Self.reed, strength: 0.35, seed: 1), after: Fixtures.fujiDawn)
        }
        #expect(h == before)
    }
}
