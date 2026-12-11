import Foundation
import Testing
import KoppsaEngine
import KoppsaWallpaper
@testable import KoppsaStore

/// Audit 1, data loss (S5 to S8 and duplicate names), at the store: autosave never writes a deleted wallpaper,
/// restore always succeeds, saves never overlap and drop no history step, "Saved" waits for the last write, a
/// project's undo takes a free name, and copies are named without stacking " copy".
@Suite(.serialized) struct AuditDataLossTests {
    typealias W = WallpaperStoreTests

    static func until(_ condition: () async -> Bool) async {
        for _ in 0..<5000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        Issue.record("timed out")
    }

    // MARK: S5

    @Test func s5AutosaveAfterDeleteWritesNothingAndRestoreSucceeds() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        let saver = WallpaperAutosaver(store: store, clock: ManualClock())
        var events = saver.events.makeAsyncIterator()
        try await store.delete(made.id)
        var r = made.recipe
        r.set(\.finish.blur, 12)
        await saver.noteChange(WallpaperDocument(recipe: r))
        #expect(await saver.flush() == nil)
        #expect(await events.next() == .paletteGone)
        #expect(await saver.isStopped)
        // Not brought back: only in Recently deleted.
        #expect(await !store.list().entries.contains { $0.id == made.id })
        #expect(await store.trash().contains { $0.id == made.id })
        // A later change is ignored.
        await saver.noteChange(WallpaperDocument(recipe: r))
        #expect(await saver.flush() == nil)
        #expect(await !store.list().entries.contains { $0.id == made.id })
        // Restore succeeds, with the recipe as it was deleted.
        #expect(try await store.restore(made.id) == made.id)
        #expect(try await store.load(made.id).recipe == made.recipe)
    }

    @Test func s5RestoreSucceedsEvenWhenTheIdIsTaken() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        try await store.delete(made.id)
        // What the old autosave did: wrote the deleted wallpaper back.
        var live = made.recipe
        live.name = "Written back"
        // (The store's saves refuse it now, audit 1 S39: the file is written as a version before that would have.)
        _ = try await store.write(WallpaperDocument(recipe: live), touch: true)
        let back = try await store.restore(made.id)
        #expect(back != made.id)
        let ids = await store.list().entries.map(\.id)
        #expect(ids.contains(made.id) && ids.contains(back))
        #expect(try await store.load(back).recipe.name == made.recipe.name)
        #expect(await store.trash().isEmpty)

        let root = StoreFixtures.root()
        let palettes = StoreFixtures.store(root)
        let doc = try await StoreFixtures.create(palettes)
        _ = try await palettes.appendHistory(changes: [HistoryChangeInput(change: HistoryFixtures.cheap(0))],
                                             for: doc.id, naming: HistoryFixtures.naming)
        let steps = try await palettes.loadHistory(for: doc.id).records.count
        try await palettes.delete(doc.id)
        try FileManager.default.copyItem(at: await palettes.trashed(doc.id), to: await palettes.folder(doc.id))
        let restored = try await palettes.restore(doc.id)
        #expect(restored != doc.id)
        #expect(await palettes.list().summaries.count == 2)
        #expect(try await palettes.load(restored).palette.tones == doc.palette.tones)
        #expect(steps > 0)
        #expect(try await palettes.loadHistory(for: restored).records.count == steps)
    }

    // MARK: S6, S7

    @Test func s7SavesNeverOverlapAndKeepEveryHistoryStep() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        var (entry, history) = try await store.open(made.id)
        let clock = ManualClock()
        let saver = WallpaperAutosaver(store: store, clock: clock)
        var events = saver.events.makeAsyncIterator()
        let gate = Gate()
        await saver.setBeforeWrite { await gate.enter() }

        var r = entry.recipe
        r.set(\.finish.blur, 1)
        let one = history.append(r, parent: entry.document.historyCursor, date: Date())
        await saver.noteChange(WallpaperDocument(recipe: r, historyCursor: one.id), records: [one])
        let first = Task { await saver.flush() }
        await Self.until { gate.entries == 1 }
        // While the first save waits: a second change, a second flush and the timer.
        r.set(\.finish.blur, 2)
        let two = history.append(r, parent: one.id, date: Date())
        await saver.noteChange(WallpaperDocument(recipe: r, historyCursor: two.id), records: [two])
        let second = Task { await saver.flush() }
        clock.advance(by: .milliseconds(600))
        gate.open()
        #expect(await first.value == nil)
        #expect(await second.value == nil)
        await saver.settle()

        #expect(await saver.peakConcurrentSaves == 1)
        // The first save reported more waiting; the last one Saved.
        #expect(await events.next().map { if case .savedWithPending = $0 { true } else { false } } == true)
        #expect(await events.next().map { if case .saved = $0 { true } else { false } } == true)
        (entry, history) = try await store.open(made.id)
        #expect(entry.recipe.finish.blur == 2)
        let ids = history.records.map(\.id)
        #expect(ids.filter { $0 == one.id }.count == 1 && ids.filter { $0 == two.id }.count == 1)
        #expect(ids.firstIndex(of: one.id)! < ids.firstIndex(of: two.id)!)
        #expect(entry.document.historyCursor == two.id)
    }

    @Test func s7TheTimerReArmsFromTheChangesMadeDuringASave() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        let clock = ManualClock()
        let saver = WallpaperAutosaver(store: store, clock: clock)
        let gate = Gate()
        await saver.setBeforeWrite { await gate.enter() }
        var r = made.recipe
        r.set(\.finish.blur, 1)
        await saver.noteChange(WallpaperDocument(recipe: r))
        clock.advance(by: .milliseconds(500))
        await Self.until { gate.entries == 1 }
        // A change at 0.5 s while the save runs.
        r.set(\.finish.blur, 2)
        await saver.noteChange(WallpaperDocument(recipe: r))
        gate.open()
        await Self.until {
            let count = await saver.saveInstants.count
            let writing = await saver.isWriting
            return count == 1 && !writing
        }
        // A long drag: a change every 250 ms. The next save comes 5 s after the change at 0.5 s, not at once and
        // not 5 s after the first change.
        for k in 0..<19 {
            clock.advance(by: .milliseconds(250))
            r.set(\.finish.blur, Double(3 + k))
            await saver.noteChange(WallpaperDocument(recipe: r))
            await saver.settle()
        }
        // Now at 5.25 s.
        #expect(await saver.saveInstants.map(\.offset) == [.milliseconds(500)])
        clock.advance(by: .milliseconds(250))
        await saver.settle()
        #expect(await saver.saveInstants.map(\.offset) == [.milliseconds(500), .milliseconds(5500)])
        #expect(try await store.load(made.id).recipe == r)
    }

    @Test func s6PaletteSavedOnlyWhenNothingWaits() async throws {
        let e = try await Editor()
        var events = e.saver.events.makeAsyncIterator()
        let gate = Gate()
        await e.saver.setBeforeWrite { await gate.enter() }
        try await e.change()
        let saver = e.saver
        let flush = Task { await saver.flush() }
        await Self.until { gate.entries == 1 }
        try await e.change()
        gate.open()
        _ = await flush.value
        #expect(await events.next().map { if case .savedWithPending = $0 { true } else { false } } == true)
        #expect(await e.saver.flush() == nil)
        #expect(await events.next().map { if case .saved = $0 { true } else { false } } == true)
    }

    // MARK: S8

    @Test func s8UndoOfDeleteProjectTakesAFreeName() async throws {
        let store = StoreFixtures.store(StoreFixtures.root())
        let doc = try await StoreFixtures.create(store)
        let brand = try await store.createCollection(name: "Brand")
        try await store.add(doc.id, to: brand.id)
        let saved = try #require(await store.collections().first { $0.id == brand.id })
        try await store.deleteCollection(brand.id)
        _ = try await store.createCollection(name: "brand")
        #expect(try await store.restoreCollection(saved, at: 0) == "Brand 2")
        let back = try #require(await store.collections().first { $0.id == brand.id })
        #expect(back.name == "Brand 2" && back.paletteIDs == [doc.id])
        // Again, with "Brand 2" taken too.
        try await store.deleteCollection(brand.id)
        _ = try await store.createCollection(name: "Brand 2")
        #expect(try await store.restoreCollection(saved, at: 0) == "Brand 3")
        // A 40-character name stays within 40.
        let long = UserCollection(id: UUID(), name: String(repeating: "x", count: 40), paletteIDs: [], created: Date())
        _ = try await store.createCollection(name: long.name)
        #expect(try await store.restoreCollection(long, at: 0).count == 40)
    }

    // MARK: Duplicate names

    @Test(arguments: [
        ("Dawn", [String](), "Dawn copy"),
        ("Dawn", ["Dawn copy"], "Dawn copy 2"),
        ("Dawn", ["Dawn copy", "Dawn copy 2"], "Dawn copy 3"),
        ("Dawn copy", [], "Dawn copy 2"),
        ("Dawn copy", ["Dawn copy 2"], "Dawn copy 3"),
        ("Dawn copy 2", [], "Dawn copy 3"),
        ("Dawn copy 9", ["Dawn copy 10"], "Dawn copy 11"),
        ("Dawn copy 1", [], "Dawn copy 1 copy"),
        ("copy", [], "copy copy"),
    ])
    func duplicateNames(_ source: String, _ taken: [String], _ expected: String) {
        #expect(CopyName.make(source, taken: Set(taken), limit: 40) == expected)
    }

    @Test func duplicateNamesStayWithinTheLimit() async throws {
        let forty = String(repeating: "x", count: 40)
        #expect(CopyName.make(forty, taken: [], limit: 40) == String(repeating: "x", count: 35) + " copy")
        #expect(CopyName.make(forty, taken: [String(repeating: "x", count: 35) + " copy"], limit: 40).count == 40)
        #expect(CopyName.make(String(repeating: "x", count: 34) + " copy", taken: [], limit: 40).count <= 40)
        // A palette's copy, from the store.
        let store = StoreFixtures.store(StoreFixtures.root())
        let doc = try await StoreFixtures.create(store, name: forty)
        let copy = try await store.duplicate(doc.id)
        #expect(copy.name.count == 40 && copy.name.hasSuffix(" copy"))
        let again = try await store.duplicate(copy.id)
        #expect(again.name.count == 40 && again.name.hasSuffix(" copy 2"))
    }
}
