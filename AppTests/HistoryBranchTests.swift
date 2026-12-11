import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H10: Split finished (screen 57), undo and redo, the history panel (screen 26), Previous shuffle, branches and
/// Compare (screen 16), over a temporary store.
@MainActor @Suite(.serialized) struct HistoryBranchTests {
    typealias F = OpenPaletteTests

    static func fuji(_ session: PaletteSession) -> Tone {
        session.shown.tones.first { $0.hex == "#1F40B6" }!
    }

    /// The saved cursor, history and the state at each record on the path to the cursor.
    static func saved(_ f: F.Fixture) async throws -> (cursor: UUID, log: HistoryLog, path: [UUID], states: [HistoryState]) {
        let doc = try await f.store.load(f.id)
        let log = try await f.store.loadHistory(for: f.id)
        let cursor = try #require(doc.historyCursor)
        let path = log.path(to: cursor)
        return (cursor, log, path, try path.map { try log.state(at: $0, naming: f.naming) })
    }

    static func reopen(_ session: PaletteSession, _ f: F.Fixture) async -> PaletteSession {
        await session.flush()
        session.destination = .start
        await session.settled()
        return await F.open(f)
    }

    // MARK: a) Split distance, explanation, main area (screen 57)

    @Test func distancePreviewsLiveAndCommitsOnceWithKeepSplit() async throws {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = Self.fuji(session)
        session.select(tone.id)
        let before = session.document!.palette
        session.beginSplit()
        #expect(session.splitModel?.distance == Palette.splitDistance)
        session.setSplitDistance(0.193)
        #expect(session.splitState?.distance == 0.19)
        let expected = try before.splitting(tone.id, mode: .lightness, distance: 0.19)
        #expect(session.shown == expected)
        session.setSplitDistance(0.9)
        #expect(session.splitState?.distance == 0.40)
        session.setSplitDistance(0.19)
        #expect(session.changeCount == 0)
        #expect(session.keepSplit())
        #expect(session.document!.palette == expected)
        await session.flush()
        let log = try await f.store.loadHistory(for: f.id)
        let splits = log.records.compactMap { r -> OperationKind? in
            if case .palette(let k) = r.change, case .split = k { k } else { nil }
        }
        #expect(splits == [.split(toneID: tone.id, mode: .lightness, distance: 0.19)])
    }

    @Test func defaultDistanceRecordsTheOldOperation() async throws {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = Self.fuji(session)
        session.select(tone.id)
        session.beginSplit()
        session.setSplitMode(.hue)
        #expect(session.keepSplit())
        await session.flush()
        let log = try await f.store.loadHistory(for: f.id)
        #expect(log.records.contains { $0.change == .palette(.split(toneID: tone.id, mode: .hue)) })
    }

    @Test func explanationUsesTheRealSplit() async throws {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = Self.fuji(session)
        session.select(tone.id)
        session.beginSplit()
        session.setSplitDistance(0.19)
        let model = try #require(session.splitModel)
        let name = session.toneName(tone)
        // The lighter result first (screen 57), so the light half's L leads.
        let light = model.results[0], deep = model.results[1]
        #expect(light.L > deep.L)
        let share = Int((tone.weight / session.document!.palette.tones.reduce(0) { $0 + $1.weight } * 100).rounded())
        let text = model.explanation
        print("H10 split explanation: \(text)")
        #expect(text.hasPrefix("\(name) covered \(share)% of the "))
        #expect(text.contains("so one tone was doing two jobs."))
        #expect(text.contains(String(format: "The light half (L %.2f) suits accents", light.L)))
        #expect(text.contains(String(format: "the deep half (L %.2f)", deep.L)))
        #expect(text.contains(String(format: "%.2f apart", light.L - deep.L)))
        #expect(!text.contains("OKL"))
        session.setSplitMode(.hue)
        let hue = try #require(session.splitModel).explanation
        #expect(hue.contains("°"))
        session.setSplitMode(.chroma)
        #expect(try #require(session.splitModel).explanation.contains("apart"))
    }

    @Test func mainAreaBracketAndToneCount() async throws {
        let f = try await MissingSplitTests.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = Self.fuji(session)
        session.select(tone.id)
        #expect(session.splitBracket == nil)
        session.beginSplit()
        let bracket = try #require(session.splitBracket)
        #expect(bracket.title == "Split from \(session.toneName(tone))")
        #expect(bracket.first == 3 && bracket.count == 2)
        #expect(session.shown.tones.count == 6)
        // Fewer tones takes the split back (Merge back); More tones is not drawn as active.
        #expect(session.canFewerTones && !session.canMoreTones)
        session.fewerTones()
        #expect(session.splitState == nil)
        #expect(session.shown == session.document!.palette)
        #expect(session.shown.tones.count == 5)
        #expect(!session.canFewerTones)
    }

    // MARK: b) Undo and redo

    @Test func undoAndRedoStepThroughThePathExactly() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(!session.canUndo && !session.canRedo)
        #expect(await session.undo() == false)
        let unlocked = session.shown.tones.first { !$0.locked }!
        #expect(session.shuffleUnlocked())
        #expect(session.canUndo)
        session.toggleLock(unlocked.id)
        #expect(session.shuffleUnlocked())
        await session.flush()
        let s = try await Self.saved(f)
        #expect(s.path.count == 4)
        #expect(session.document!.palette == s.states[3].palette)
        let toolbarStrip = { session.shown.tones.map(\.color) }
        for i in stride(from: 2, through: 0, by: -1) {
            #expect(await session.undo())
            #expect(session.document!.historyCursor == s.path[i])
            #expect(session.document!.palette == s.states[i].palette)
            #expect(session.document!.tokens == s.states[i].tokens)
            #expect(session.document!.roles == s.states[i].roles)
            #expect(toolbarStrip() == s.states[i].palette.tones.map(\.color))
        }
        #expect(!session.canUndo && session.canRedo)
        #expect(await session.undo() == false)
        #expect(session.document!.historyCursor == s.path[0])
        for i in 1...3 {
            #expect(await session.redo())
            #expect(session.document!.historyCursor == s.path[i])
            #expect(session.document!.palette == s.states[i].palette)
            #expect(session.document!.tokens == s.states[i].tokens)
        }
        #expect(!session.canRedo)
        #expect(await session.redo() == false)
        await session.flush()
        #expect(try await f.store.loadHistory(for: f.id).records.count == s.log.records.count)
    }

    // MARK: c) A change after undo is a branch

    @Test func changeAfterUndoMakesASecondHead() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        #expect(session.shuffleUnlocked())
        await session.flush()
        let first = try await Self.saved(f)
        #expect(await session.undo())
        let fork = first.path[first.path.count - 2]
        #expect(session.shuffleUnlocked())
        await session.flush()
        let log = try await f.store.loadHistory(for: f.id)
        #expect(log.heads.count == 2)
        #expect(log.children(of: fork).count == 2)
        #expect(log.record(first.cursor) != nil)
        #expect(try log.state(at: first.cursor, naming: f.naming) == first.states.last!)
        let now = try #require(try await f.store.load(f.id).historyCursor)
        #expect(now != first.cursor && log.record(now)?.parent == fork)
        #expect(try log.state(at: now, naming: f.naming).palette == session.document!.palette)
        // Redo from the fork follows the child visited last: the new one.
        #expect(await session.undo())
        #expect(await session.redo())
        #expect(session.document!.historyCursor == now)
    }

    // MARK: d) The cursor is saved, not recorded

    @Test func movingTheCursorSavesItAndReopeningRestoresIt() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        #expect(session.shuffleUnlocked())
        await session.flush()
        let s = try await Self.saved(f)
        #expect(await session.undo())
        #expect(session.saveState == .unsaved)
        await session.flush()
        let doc = try await f.store.load(f.id)
        #expect(doc.historyCursor == s.path[1])
        #expect(doc.palette == s.states[1].palette)
        #expect(try await f.store.loadHistory(for: f.id).records.count == s.log.records.count)
        let again = await Self.reopen(session, f)
        #expect(again.document?.historyCursor == s.path[1])
        #expect(again.palette == s.states[1].palette)
        #expect(again.canRedo && again.canUndo)
        #expect(await again.redo())
        #expect(again.document!.palette == s.states[2].palette)
    }

    // MARK: e) Previous shuffle

    @Test func previousShuffleReturnsToTheStateBeforeTheLastShuffle() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(!session.canPreviousShuffle)
        let tones = session.shown.tones.filter { !$0.locked }
        session.toggleLock(tones[0].id)
        let beforeShuffle = session.document!.palette
        #expect(session.shuffleUnlocked())
        #expect(session.canPreviousShuffle)
        session.toggleLock(tones[1].id)
        #expect(await session.previousShuffle())
        #expect(session.document!.palette == beforeShuffle)
        await session.flush()
        let s = try await Self.saved(f)
        #expect(s.states.last!.palette == beforeShuffle)
        #expect(!session.canPreviousShuffle)
        #expect(await session.previousShuffle() == false)
    }

    // MARK: f) The history panel (screen 26)

    @Test func historyPanelListsChangesInPlainWordsAndRestoreMovesTheCursor() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked }!
        let name = session.toneName(tone)
        session.toggleLock(tone.id)
        #expect(session.shuffleUnlocked())
        let other = session.shown.tones.first { !$0.locked }!
        let L = session.shown.displayed.tones.first { $0.id == other.id }!.color.L
        session.commitLightness(other.id, L + 0.05)
        session.dialStep(.temperature, steps: 10)
        session.dialEnd(.temperature)
        await session.openHistory()
        #expect(session.historyOpen)
        let panel = try #require(session.historyPanel)
        let titles = panel.entries.map(\.title)
        print("H10 history titles: \(titles)")
        #expect(panel.subtitle == "4 changes today")
        #expect(titles.count == 5)
        #expect(titles[0].hasPrefix("Mood temperature "))
        #expect(titles[1].hasPrefix("\(session.toneName(other)) lightness "))
        let unlockedCount = session.shown.tones.count - 2
        #expect(titles[2] == "Shuffled \(unlockedCount) unlocked tones")
        #expect(titles[3] == "Locked \(name)")
        #expect(titles[4] == "Opened from a seed colour")
        #expect(panel.entries[0].isCurrent && panel.entries.dropFirst().allSatisfy { !$0.isCurrent })
        #expect(panel.entries.allSatisfy { $0.time.count == 5 && $0.time.contains(":") })
        #expect(panel.entries.allSatisfy { !$0.strip.isEmpty })

        session.historyFilter = .shuffles
        #expect(session.historyPanel?.entries.map(\.title) == [titles[2]])
        session.historyFilter = .edits
        #expect(session.historyPanel?.entries.count == 3)
        session.historyFilter = .all

        // Clicking an entry previews it (screen 26); Restore this moves the cursor there, with no new record.
        let s = try await Self.saved(f)
        let target = panel.entries[2]
        let cursor = session.document!.historyCursor
        session.previewHistory(target.id)
        let preview = try #require(session.historyPreview)
        #expect(preview.title == "Previewing \(target.time)")
        #expect(preview.since == "From \(target.time) to now")
        #expect(preview.rows.count == session.document!.palette.tones.count)
        #expect(session.historyPanel?.entries[2].isPreviewed == true)
        #expect(session.document!.historyCursor == cursor)
        let targetState = try s.log.state(at: target.id, naming: f.naming)
        #expect(session.shown == targetState.palette)
        session.escape()
        #expect(session.historyPreview == nil)
        #expect(session.shown == session.document!.palette)
        session.previewHistory(target.id)
        #expect(await session.restoreHistoryPreview())
        #expect(session.document!.historyCursor == target.id)
        #expect(session.document!.palette == targetState.palette)
        #expect(session.historyPanel?.entries.first { $0.isCurrent }?.id == target.id)
        await session.flush()
        #expect(try await f.store.loadHistory(for: f.id).records.count == s.log.records.count)
        session.closeHistory()
        #expect(!session.historyOpen)
    }

    // MARK: g) Branches and Compare (screen 16)

    @Test func branchesListEveryHeadSwitchMovesAndNamesSurviveReopening() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        #expect(session.shuffleUnlocked())
        await session.flush()
        let main = try await Self.saved(f)
        // At the end of the line Branch is available too (D2, D97: see CommandsEscapeTests); here it starts mid-line.
        #expect(await session.undo())
        #expect(session.canBranch)
        #expect(await session.newBranch())
        var branches = session.branchList
        #expect(branches.count == 2)
        #expect(branches[0].isMain && branches[0].name == session.document!.name && branches[0].label == "main")
        #expect(branches[0].head == main.cursor && branches[0].changes == 2)
        #expect(branches[1].name == "Branch 2" && branches[1].isCurrent && !branches[0].isCurrent)
        #expect(session.document!.historyCursor == branches[1].head)
        #expect(session.document!.palette == main.states[1].palette)
        await session.openHistory()
        #expect(session.historyPanel?.entries.first?.title == "Started branch Branch 2")

        // Switching moves the cursor to that head.
        #expect(await session.switchBranch(to: branches[0].head))
        #expect(session.document!.historyCursor == main.cursor)
        #expect(session.document!.palette == main.states.last!.palette)
        #expect(session.branchList[0].isCurrent)

        // A change on the named branch keeps its name on the new head.
        #expect(await session.switchBranch(to: branches[1].head))
        let marker = branches[1].head
        #expect(session.shuffleUnlocked())
        await session.syncHistory()
        branches = session.branchList
        #expect(branches.count == 2 && branches[1].name == "Branch 2")
        #expect(branches[1].head == session.document!.historyCursor && branches[1].head != marker)
        #expect(session.document!.branchNames == [branches[1].head: "Branch 2"])

        // Compare: main first, then the others, with the drawn figures and differences from main.
        await session.openCompare()
        let compare = try #require(session.compareModel)
        #expect(compare.columns.count == 2)
        #expect(compare.columns[0].isMain && compare.columns[1].isCurrent)
        #expect(compare.columns[0].metrics.map(\.title) == ["Temperature", "Lightness", "Chroma", "Text on ground", "Accent on ground"])
        #expect(compare.columns[0].metrics.allSatisfy { $0.delta == nil })
        #expect(compare.columns[1].metrics.allSatisfy { $0.delta != nil })
        #expect(compare.graph.lanes.count == 2)
        session.closeCompare()
        #expect(session.compareModel == nil)

        let again = await Self.reopen(session, f)
        #expect(again.branchList.map(\.name) == [again.document!.name, "Branch 2"])
        #expect(again.document!.branchNames[branches[1].head] == "Branch 2")
    }
}
