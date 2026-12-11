import Foundation
import KoppsaEngine
import KoppsaWallpaper
import Testing
@testable import KoppsaStore

/// K3: saving wallpapers (doc 10, 2).
@Suite struct WallpaperStoreTests {
    static func recipe(_ form: WallpaperForm = .mesh, seed: UInt64 = 7) throws -> WallpaperRecipe {
        try WallpaperRecipe.makeDefault(form: form, palette: Fixtures.fujiDawn, seed: seed)
    }

    @Test func createSaveLoadRoundTrip() async throws {
        let root = StoreFixtures.root()
        let clock = TestClock()
        let store = WallpaperStore(root: root, clock: clock, ids: SequentialIDs())
        let made = try await store.create(try Self.recipe())
        #expect(made.id == StoreFixtures.id(1001))
        #expect(made.edited == StoreFixtures.start)
        #expect(FileManager.default.fileExists(atPath: root.appendingPathComponent("Wallpapers/\(made.id.uuidString).json").path))
        #expect(try await store.load(made.id) == made)

        var changed = made.recipe
        changed.set(\.finish.grainAmount, 0.4)
        clock.advance(seconds: 90)
        let saved = try await store.save(changed)
        let loaded = try await store.load(made.id)
        #expect(loaded.recipe == changed)
        #expect(loaded.edited == StoreFixtures.start + 90)
        #expect(saved == loaded)
        // No temporary files left behind.
        let names = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Wallpapers").path)
        // K5: and its history beside it.
        #expect(names.sorted() == ["\(made.id.uuidString).history.jsonl", "\(made.id.uuidString).json"])
    }

    // MARK: The document (K4b)

    @Test func aRecipeOnlyFileReadsWithTheOutputDefaults() async throws {
        let root = StoreFixtures.root()
        let store = WallpaperStore(root: root, clock: TestClock(), ids: SequentialIDs())
        var recipe = try Self.recipe(.linear)
        recipe.id = StoreFixtures.id(77)
        // A K3 to K4a file: the recipe alone.
        let folder = root.appendingPathComponent("Wallpapers", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try WallpaperStore.encoder.encode(recipe).write(to: folder.appendingPathComponent("\(recipe.id.uuidString).json"))
        let entry = try await store.load(recipe.id)
        #expect(entry.recipe == recipe)
        #expect(entry.document.output == WallpaperOutput(target: .mainDisplay, format: .png, showCrops: false))
        #expect(entry.document.export == WallpaperExportRecord() && entry.document.desktop == WallpaperDesktopRecord())
        #expect(await store.list().entries.map(\.id) == [recipe.id])
    }

    @Test func theDocumentRoundTripsAndARecipeSaveKeepsTheRest() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try Self.recipe(), output: WallpaperOutput(target: .display(id: 5)))
        #expect(made.document.output.target == .display(id: 5))
        var doc = made.document
        doc.output = WallpaperOutput(target: .custom(width: 1320, height: 2868), format: .heic, showCrops: true)
        doc.export = WallpaperExportRecord(lastFolderBookmark: Data([1, 2, 3]), lastFolderPath: "/tmp/w",
                                           files: [.init(name: "a 1x1.png", sha256: "ab", date: StoreFixtures.start)])
        doc.desktop = WallpaperDesktopRecord(lastSet: StoreFixtures.start, displays: ["Built-in Retina", "Studio Display"])
        try await store.save(doc)
        #expect(try await store.load(made.id).document == doc)
        // A recipe saved alone (the editor's autosave of K3) keeps the output, exports and desktop record.
        var r = doc.recipe
        r.set(\.finish.grainAmount, 0.2)
        try await store.save(r)
        let loaded = try await store.load(made.id).document
        #expect(loaded.recipe == r && loaded.output == doc.output && loaded.export == doc.export && loaded.desktop == doc.desktop)
        // Custom sizes are kept within 16 to 8192.
        doc.output.target = .custom(width: 9000, height: 3)
        try await store.save(doc)
        #expect(try await store.load(made.id).document.output.target == .custom(width: 8192, height: 16))
        // Every target encodes and decodes.
        for t: WallpaperTarget in [.display(id: 9), .allDisplays, .preset(name: "ipad"), .custom(width: 640, height: 480)] {
            let data = try JSONEncoder().encode(WallpaperOutput(target: t))
            #expect(try JSONDecoder().decode(WallpaperOutput.self, from: data).target == t)
        }
    }

    @Test func listIsSortedByLastEdited() async throws {
        let clock = TestClock()
        let store = WallpaperStore(root: StoreFixtures.root(), clock: clock, ids: SequentialIDs())
        let a = try await store.create(try Self.recipe(.mesh))
        clock.advance(seconds: 10)
        let b = try await store.create(try Self.recipe(.aurora))
        clock.advance(seconds: 10)
        _ = try await store.save(a.recipe)
        let listing = await store.list()
        #expect(listing.entries.map(\.id) == [a.id, b.id])
        #expect(await store.count() == 2)
    }

    @Test func aBrokenFileIsSkippedNeverDeleted() async throws {
        let root = StoreFixtures.root()
        let store = WallpaperStore(root: root, clock: TestClock(), ids: SequentialIDs())
        let good = try await store.create(try Self.recipe())
        let folder = root.appendingPathComponent("Wallpapers")
        let broken = folder.appendingPathComponent("\(UUID().uuidString).json")
        try Data("{\"schema\": 1, \"form\": ".utf8).write(to: broken)
        // A form a newer Koppsa added.
        var json = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("\(good.id.uuidString).json"))) as! [String: Any]
        // K4b: the recipe sits under "recipe" in the file.
        var recipe = json["recipe"] as! [String: Any]
        recipe["form"] = "glass"
        recipe["formParams"] = ["glass": [:]]
        let newID = UUID().uuidString
        recipe["id"] = newID
        json["recipe"] = recipe
        let later = folder.appendingPathComponent("\(newID).json")
        try JSONSerialization.data(withJSONObject: json).write(to: later)

        let listing = await store.list()
        #expect(listing.entries.map(\.id) == [good.id])
        #expect(listing.skipped.count == 2)
        #expect(listing.skipped.contains { $0.reason.contains("glass") })
        #expect(FileManager.default.fileExists(atPath: broken.path))
        #expect(FileManager.default.fileExists(atPath: later.path))
    }

    @Test func autosaveTiming() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try Self.recipe())
        let clock = ManualClock()
        let saver = WallpaperAutosaver(store: store, clock: clock)
        var r = made.recipe

        // 500 ms after the last change.
        r.set(\.finish.blur, 10)
        await saver.noteChange(WallpaperDocument(recipe: r))
        clock.advance(by: .milliseconds(400))
        await saver.settle()
        #expect(await saver.saveInstants.isEmpty)
        clock.advance(by: .milliseconds(100))
        await saver.settle()
        #expect(await saver.saveInstants.map(\.offset) == [.milliseconds(500)])
        #expect(try await store.load(made.id).recipe == r)

        // Changes every 250 ms keep pushing it back, but never past 5 s after the first (at 0.5 s).
        for k in 0..<20 {
            r.set(\.finish.blur, Double(k))
            await saver.noteChange(WallpaperDocument(recipe: r))
            clock.advance(by: .milliseconds(250))
            await saver.settle()
        }
        let instants = await saver.saveInstants.map(\.offset)
        #expect(instants.count == 2)
        #expect(instants.last == .milliseconds(500) + .milliseconds(5000))

        // Flush writes at once.
        r.set(\.finish.blur, 55)
        await saver.noteChange(WallpaperDocument(recipe: r))
        #expect(await saver.flush() == nil)
        #expect(try await store.load(made.id).recipe.finish.blur == 55)
        #expect(await saver.saveInstants.count == 3)
    }
}
