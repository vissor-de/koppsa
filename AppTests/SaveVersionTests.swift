import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import Testing
@testable import Koppsa

/// H17: ⌘S Save version (doc 07 1 and 7.1, screen 26): a named marker on the current history record, listed under
/// Saved versions; clicking one previews it like any history entry. Saving adds no history record.
@MainActor @Suite(.serialized) struct SaveVersionTests {
    typealias F = OpenPaletteTests

    @Test func saveVersionMarksTheCurrentRecordAndSurvivesARelaunch() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(CommandState(session: session).isEnabled(.saveVersion))
        #expect(!CommandState(session: PaletteSession()).isEnabled(.saveVersion))
        #expect(Shortcuts.table.contains { $0.command == .saveVersion && $0.keys == KeyCombo("s", .command) })
        session.apply(.setLock(toneID: session.shown.tones[2].id, locked: true))
        await session.syncHistory()
        let records = try #require(session.history).records.count
        let cursor = try #require(session.cursorID)

        CommandRouter.perform(.saveVersion, session: session)
        #expect(await F.eventually { session.document?.versions.count == 1 })
        let v = try #require(session.document?.versions.first)
        #expect(v.recordID == cursor && v.name == "Version 1")
        await session.flush()
        #expect(try await f.store.loadHistory(for: f.id).records.count == records)
        // The same record is marked once.
        #expect(await session.saveVersion() == false)

        #expect(session.renameVersion(cursor, to: "First pass"))
        #expect(!session.renameVersion(cursor, to: "   "))
        await session.flush()

        // Relaunch: a new window reads it back.
        let again = await F.open(f)
        #expect(again.document?.versions.map(\.name) == ["First pass"])
        #expect(again.document?.versions.first?.recordID == cursor)
    }

    @Test func clickingAVersionPreviewsItsState() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.apply(.setLock(toneID: session.shown.tones[2].id, locked: true))
        #expect(await session.saveVersion())
        let marked = try #require(session.document?.versions.first?.recordID)
        let then = session.shown
        session.apply(.setLock(toneID: session.shown.tones[3].id, locked: true))
        await session.openHistory()

        let panel = try #require(session.historyPanel)
        #expect(panel.versions.map(\.name) == ["Version 1"])
        #expect(panel.versions.first?.isPreviewed == false)
        session.previewVersion(marked)
        #expect(session.historyPreviewID == marked)
        #expect(session.shown.tones.map(\.locked) == then.tones.map(\.locked))
        #expect(session.historyPanel?.versions.first?.isPreviewed == true)
        // Restore this moves there.
        #expect(await session.restoreHistoryPreview())
        #expect(session.cursorID == marked)
    }

    @Test func versionsAreListedNewestFirst() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        // A palette with no change yet has no history record to mark.
        #expect(await session.saveVersion() == false)
        session.apply(.setLock(toneID: session.shown.tones[1].id, locked: true))
        #expect(await session.saveVersion())
        session.apply(.setLock(toneID: session.shown.tones[2].id, locked: true))
        #expect(await session.saveVersion())
        await session.openHistory()
        #expect(session.historyPanel?.versions.map(\.name) == ["Version 2", "Version 1"])
        #expect(session.historyPanel?.versions.allSatisfy { $0.time.count == 5 } == true)
    }

    // Step 0 d), changed in Group 10 (D53): the tone menu's Find similar in library looks for that tone, with the
    // Library's colour search; the Palette menu item keeps the whole palette's similar view.
    @Test func toneMenuFindSimilarOpensTheLibrarySimilarView() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.displayed.tones[1]
        session.perform(.findSimilar, on: tone.id)
        #expect(session.destination == .library)
        #expect(session.pendingLibraryQuery == tone.hex.lowercased())
        #expect(session.pendingSimilar == nil)
    }
}
