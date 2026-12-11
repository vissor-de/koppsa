import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaWallpaper
import Testing
@testable import KoppsaStore

/// K5: a wallpaper's persistent history, rename and duplicate, Recently deleted, and palettes going and coming back
/// (doc 10 5.3, 5.4).
@Suite struct WallpaperManageTests {
    static func recipe(_ form: WallpaperForm = .linear, seed: UInt64 = 7) throws -> WallpaperRecipe {
        var r = try WallpaperRecipe.makeDefault(form: form, palette: Fixtures.fujiDawn, seed: seed)
        r.paletteID = Fixtures.fujiDawn.id
        r.name = "Dawn"
        return r
    }

    static func store(_ root: URL = StoreFixtures.root(), clock: TestClock = TestClock()) -> WallpaperStore {
        WallpaperStore(root: root, clock: clock, ids: SequentialIDs())
    }

    // MARK: History

    @Test func historyAppendsReloadsAndUndoesAcrossAReload() async throws {
        let root = StoreFixtures.root()
        let store = Self.store(root)
        let made = try await store.create(try Self.recipe())
        var (entry, history) = try await store.open(made.id)
        #expect(history.count == 1 && entry.document.historyCursor == history.records[0].id)

        // Three steps, saved as the editor's autosave does: records first, then the document with the cursor.
        var doc = entry.document
        for grain in [0.1, 0.2, 0.3] {
            doc.recipe.set(\.finish.grainAmount, grain)
            let r = history.append(doc.recipe, parent: doc.historyCursor, date: StoreFixtures.start)
            doc.historyCursor = r.id
            try await store.save(doc, appending: [r])
        }
        // A new store reads it back (a relaunch).
        let again = Self.store(root)
        (entry, history) = try await again.open(made.id)
        #expect(history.count == 4)
        #expect(history.records.map(\.seq) == [1, 2, 3, 4])
        #expect(entry.recipe.finish.grainAmount == 0.3)
        // Undo twice, as the editor does: the cursor moves to the parent; the document stores it.
        var cursor = entry.document.historyCursor
        cursor = history.parent(of: cursor)?.id
        cursor = history.parent(of: cursor)?.id
        doc = entry.document
        doc.recipe = history.record(cursor)!.recipe
        doc.historyCursor = cursor
        try await again.save(doc, appending: [])
        // After another relaunch, redo goes forward again and undo once more back to the start.
        let third = Self.store(root)
        (entry, history) = try await third.open(made.id)
        #expect(history.count == 4, "no step added: the recipe matches the cursor")
        #expect(entry.recipe.finish.grainAmount == 0.1)
        #expect(history.newestChild(of: entry.document.historyCursor)?.recipe.finish.grainAmount == 0.2)
        #expect(history.parent(of: entry.document.historyCursor)?.recipe == made.recipe)
        #expect(history.parent(of: history.parent(of: entry.document.historyCursor)?.id) == nil)
    }

    @Test func historyFoldsAt550BackTo500KeepingTheCursor() async throws {
        let store = Self.store()
        let made = try await store.create(try Self.recipe())
        var (entry, history) = try await store.open(made.id)
        var doc = entry.document
        var batch: [WallpaperHistoryRecord] = []
        for i in 1...549 {
            doc.recipe.seed = UInt64(i)
            let r = history.append(doc.recipe, parent: doc.historyCursor, date: StoreFixtures.start)
            doc.historyCursor = r.id
            batch.append(r)
            if batch.count == 61 {
                try await store.save(doc, appending: batch)
                batch = []
            }
        }
        try await store.save(doc, appending: batch)
        #expect(try await store.loadHistory(made.id).count == 550, "not past 550 yet")
        doc.recipe.seed = 9999
        let r = history.append(doc.recipe, parent: doc.historyCursor, date: StoreFixtures.start)
        doc.historyCursor = r.id
        try await store.save(doc, appending: [r])
        let folded = try await store.loadHistory(made.id)
        #expect(folded.count == 500)
        #expect(folded.records.last?.id == r.id && folded.records.first?.seq == 52)
        #expect(folded.records.first?.parent == nil, "the oldest kept step starts the history")
        #expect(history.folded(keeping: r.id) == folded, "the editor's own fold gives the same history")
        (entry, history) = try await store.open(made.id)
        #expect(entry.document.historyCursor == r.id && history.count == 500)

        // A cursor far back is kept through a fold.
        var h = WallpaperHistory()
        var first: UUID?
        for i in 0..<551 {
            let rec = h.append(made.recipe, parent: h.records.last?.id, date: StoreFixtures.start)
            if i == 3 { first = rec.id }
        }
        let kept = try #require(h.folded(keeping: first))
        #expect(kept.count == 501 && kept.contains(first!))
    }

    @Test func aCutOffLastLineIsIgnoredAndDroppedByTheNextAppend() async throws {
        let root = StoreFixtures.root()
        let store = Self.store(root)
        let made = try await store.create(try Self.recipe())
        var (entry, history) = try await store.open(made.id)
        var doc = entry.document
        doc.recipe.seed = 42
        let r = history.append(doc.recipe, parent: doc.historyCursor, date: StoreFixtures.start)
        doc.historyCursor = r.id
        try await store.save(doc, appending: [r])
        // A crash mid-append: half a line at the end.
        let url = store.historyURL(made.id)
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"date":1,"id":"00000000-0000-"#.utf8))
        try handle.close()

        let again = Self.store(root)
        let read = try await again.loadHistory(made.id)
        #expect(read.count == 2 && read.ignoredLastLine)
        (entry, history) = try await again.open(made.id)
        #expect(entry.recipe.seed == 42 && history.count == 2)
        doc = entry.document
        doc.recipe.seed = 43
        let next = history.append(doc.recipe, parent: doc.historyCursor, date: StoreFixtures.start)
        doc.historyCursor = next.id
        try await again.save(doc, appending: [next])
        let after = try await Self.store(root).loadHistory(made.id)
        #expect(after.count == 3 && !after.ignoredLastLine)
        #expect(after.records.map(\.recipe.seed) == [made.recipe.seed, 42, 43])
    }

    @Test func aDamagedLineBeforeTheLastIsKeptAsideAndANewHistoryStarts() async throws {
        let root = StoreFixtures.root()
        let store = Self.store(root)
        let made = try await store.create(try Self.recipe())
        let url = store.historyURL(made.id)
        var text = try String(contentsOf: url, encoding: .utf8)
        text += "not json\n" + text.split(separator: "\n").last! + "\n"
        try text.write(to: url, atomically: true, encoding: .utf8)
        await #expect(throws: StoreError.self) { try await store.loadHistory(made.id) }
        let (entry, history) = try await store.open(made.id)
        #expect(history.count == 1 && history.records[0].recipe == entry.recipe)
        #expect(FileManager.default.fileExists(atPath: store.folder.appendingPathComponent("\(made.id.uuidString).history.damaged.jsonl").path))
    }

    @Test func oldDocumentsGetAStartingSnapshotKeepingTheirDate() async throws {
        let root = StoreFixtures.root()
        let clock = TestClock()
        let store = Self.store(root, clock: clock)
        var recipe = try Self.recipe()
        recipe.id = StoreFixtures.id(77)
        // A K3 file (the recipe alone) and a K4b one (no cursor), both without history.
        try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        try WallpaperStore.encoder.encode(recipe).write(to: store.folder.appendingPathComponent("\(recipe.id.uuidString).json"))
        var k4b = recipe
        k4b.id = StoreFixtures.id(78)
        try WallpaperStore.encoder.encode(WallpaperDocument(recipe: k4b))
            .write(to: store.folder.appendingPathComponent("\(k4b.id.uuidString).json"))
        // Both files carry a fixed date, not the wall clock's: two writes a moment apart could straddle a second
        // (the flake audit 1 recorded), and each file is compared with its own date.
        let written = Date(timeIntervalSince1970: 1_700_000_000)
        for r in [recipe, k4b] {
            try FileManager.default.setAttributes([.modificationDate: written],
                                                  ofItemAtPath: store.folder.appendingPathComponent("\(r.id.uuidString).json").path)
        }
        clock.advance(seconds: 600)
        for r in [recipe, k4b] {
            let before = try await store.load(r.id).edited
            #expect(before == written)
            let (entry, history) = try await store.open(r.id)
            #expect(history.count == 1 && history.records[0].recipe == r && history.records[0].parent == nil)
            #expect(entry.document.historyCursor == history.records[0].id)
            #expect(entry.edited == before, "opening is no edit")
            // Opened again: nothing more is added.
            #expect(try await store.open(r.id).history.count == 1)
        }
        #expect(try await store.load(recipe.id).document.historyCursor != nil)
    }

    // MARK: Rename and duplicate

    @Test func nameRules() {
        #expect(WallpaperRecipe.cleanName("  Dawn fabric \n") == "Dawn fabric")
        #expect(WallpaperRecipe.cleanName("   ") == nil && WallpaperRecipe.cleanName("") == nil)
        #expect(WallpaperRecipe.cleanName(String(repeating: "a", count: 95))?.count == 40)
        #expect(WallpaperRecipe.cleanName(String(repeating: "a", count: 39) + " bc")?.count == 39, "no space left at the end")
    }

    @Test func renameOnHomeIsOneHistoryStep() async throws {
        let store = Self.store()
        let made = try await store.create(try Self.recipe())
        try await store.change(made.id) { $0.recipe.name = "Morning" }
        let (entry, history) = try await store.open(made.id)
        #expect(entry.recipe.name == "Morning" && history.count == 2)
        #expect(history.parent(of: entry.document.historyCursor)?.recipe.name == "Dawn")
    }

    @Test func duplicateNamesAndContents() async throws {
        let store = Self.store()
        let made = try await store.create(try Self.recipe(), output: WallpaperOutput(target: .preset(name: "4k"), format: .heic))
        var doc = try await store.load(made.id).document
        doc.export = WallpaperExportRecord(lastFolderPath: "/tmp/x", files: [.init(name: "a.png", sha256: "aa", date: StoreFixtures.start)])
        doc.desktop = WallpaperDesktopRecord(lastSet: StoreFixtures.start, displays: ["Built-in Retina"])
        try await store.save(doc)

        let copy = try await store.duplicate(made.id)
        #expect(copy.recipe.name == "Dawn copy" && copy.id != made.id)
        var a = copy.recipe, b = made.recipe
        a.id = b.id
        a.name = b.name
        #expect(a == b, "the same recipe")
        #expect(copy.document.output == doc.output)
        #expect(copy.document.export == WallpaperExportRecord() && copy.document.desktop == WallpaperDesktopRecord())
        let (_, history) = try await store.open(copy.id)
        #expect(history.count == 1 && history.records[0].recipe == copy.recipe)

        #expect(try await store.duplicate(made.id).recipe.name == "Dawn copy 2")
        #expect(try await store.duplicate(made.id).recipe.name == "Dawn copy 3")
        // Audit 1: no stacked " copy": a copy of "Dawn copy" takes the next free number.
        #expect(try await store.duplicate(copy.id).recipe.name == "Dawn copy 4")
        #expect(WallpaperStore.copyName(String(repeating: "x", count: 80), taken: []).count == 40)
    }

    // MARK: Recently deleted

    @Test func deleteRestoreAndTheThirtyDayPurge() async throws {
        let root = StoreFixtures.root()
        let clock = TestClock()
        let store = Self.store(root, clock: clock)
        let made = try await store.create(try Self.recipe())
        try await store.change(made.id) { $0.recipe.name = "Dusk" }
        try await store.delete(made.id)
        #expect(await store.list().entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.historyURL(made.id).path))
        let trashed = root.appendingPathComponent("Trash/Wallpapers/\(made.id.uuidString)")
        #expect(FileManager.default.fileExists(atPath: trashed.appendingPathComponent("deleted.json").path))
        let listed = await store.trash()
        #expect(listed.map(\.id) == [made.id] && listed[0].daysLeft == 30 && listed[0].document.recipe.name == "Dusk")
        // The palettes' trash still reads: the wallpapers' folder is no palette.
        #expect(await PaletteStore(root: root, clock: clock, ids: SequentialIDs()).trash().isEmpty)

        try await store.restore(made.id)
        #expect(await store.trash().isEmpty)
        let (entry, history) = try await store.open(made.id)
        #expect(entry.recipe.name == "Dusk" && history.count == 2, "the history came back with it")

        try await store.delete(made.id)
        clock.advance(days: 29)
        #expect(try await store.purgeExpired(desktopInUse: []).isEmpty)
        #expect(await store.trash().first?.daysLeft == 1)
        clock.advance(days: 1)
        #expect(try await store.purgeExpired(desktopInUse: []) == [made.id])
        #expect(await store.trash().isEmpty && !FileManager.default.fileExists(atPath: trashed.path))
    }

    @Test func desktopImagesStayWhileADisplayUsesOne() async throws {
        let root = StoreFixtures.root()
        let clock = TestClock()
        let store = Self.store(root, clock: clock)
        let a = try await store.create(try Self.recipe())
        let b = try await store.create(try Self.recipe(seed: 9))
        for id in [a.id, b.id] {
            try FileManager.default.createDirectory(at: store.desktopFolder(id), withIntermediateDirectories: true)
            try Data([1]).write(to: store.desktopFolder(id).appendingPathComponent("Built-in Retina 2026-12-09 10.00.00.png"))
        }
        try await store.delete(a.id)
        try await store.delete(b.id)
        clock.advance(days: 31)
        // A fake desktop reader: one display shows a's image.
        let shown: Set<URL> = [store.desktopFolder(a.id).appendingPathComponent("Built-in Retina 2026-12-09 10.00.00.png")]
        #expect(Set(try await store.purgeExpired(desktopInUse: shown)) == [a.id, b.id])
        #expect(FileManager.default.fileExists(atPath: store.desktopFolder(a.id).path), "in use: kept")
        #expect(!FileManager.default.fileExists(atPath: store.desktopFolder(b.id).path))
        // Once no display shows it, the next purge removes the leftover folder.
        try await store.purgeExpired(desktopInUse: [])
        #expect(!FileManager.default.fileExists(atPath: store.desktopFolder(a.id).path))
        // A saved wallpaper's images are never touched.
        let c = try await store.create(try Self.recipe(seed: 3))
        try FileManager.default.createDirectory(at: store.desktopFolder(c.id), withIntermediateDirectories: true)
        try await store.purgeExpired(desktopInUse: [])
        #expect(FileManager.default.fileExists(atPath: store.desktopFolder(c.id).path))
    }

    // MARK: Palettes going and coming back

    @Test func aDeletedPaletteFreezesItsFollowersAndARestoreRemovesTheNote() async throws {
        let store = Self.store()
        let following = try await store.create(try Self.recipe())
        var frozenRecipe = try Self.recipe(seed: 2)
        frozenRecipe.frozen = FrozenTone.freeze(Fixtures.fujiDawn)
        let alreadyFrozen = try await store.create(frozenRecipe)
        var other = try Self.recipe(seed: 3)
        other.paletteID = UUID()
        let elsewhere = try await store.create(other)
        let openInEditor = try await store.create(try Self.recipe(seed: 4))

        let changed = await store.paletteDeleted(Fixtures.fujiDawn.id, palette: Fixtures.fujiDawn,
                                                 excluding: [openInEditor.id])
        #expect(changed == [following.id])
        let (entry, history) = try await store.open(following.id)
        #expect(entry.recipe.frozen == FrozenTone.freeze(Fixtures.fujiDawn))
        #expect(entry.document.paletteNote == .deleted && history.count == 2)
        #expect(entry.edited == following.edited, "not an edit of the user's")
        #expect(try await store.load(alreadyFrozen.id).document.paletteNote == nil)
        #expect(try await store.load(elsewhere.id).document == elsewhere.document)
        #expect(try await store.load(openInEditor.id).recipe.frozen == nil)

        #expect(await store.paletteRestored(Fixtures.fujiDawn.id) == [following.id])
        let restored = try await store.load(following.id)
        #expect(restored.document.paletteNote == nil && restored.recipe.frozen != nil, "stays frozen")
    }

    @Test func aDeletedPaletteWithoutItsTonesFreezesFromTheLastResolved() async throws {
        let store = Self.store()
        let made = try await store.create(try Self.recipe())
        var doc = try await store.load(made.id).document
        doc.lastResolved = [WallpaperResolvedTone(id: UUID(), name: "Ink", lab: OKLab(L: 0.2, a: 0, b: 0))]
        try await store.save(doc)
        await store.paletteDeleted(Fixtures.fujiDawn.id, palette: nil)
        let entry = try await store.load(made.id)
        #expect(entry.recipe.frozen?.map(\.name) == ["Ink"] && entry.document.paletteNote == .deleted)
        #expect(entry.document.lastResolved == doc.lastResolved, "lastResolved is saved and kept")
    }

    @Test func documentFieldsRoundTrip() throws {
        let doc = WallpaperDocument(recipe: try Self.recipe(), historyCursor: StoreFixtures.id(5),
                                    lastResolved: [WallpaperResolvedTone(id: StoreFixtures.id(6), lab: OKLab(L: 0.5, a: 0.1, b: -0.1), alpha: 0.5)],
                                    paletteNote: .notFound)
        let data = try WallpaperStore.encoder.encode(doc)
        #expect(try JSONDecoder().decode(WallpaperDocument.self, from: data) == doc)
        #expect(WallpaperPaletteNote.deleted.text == "Palette deleted, colours kept")
        #expect(WallpaperPaletteNote.notFound.text == "Palette not found, colours replaced")
    }
}
