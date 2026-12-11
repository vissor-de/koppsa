import Foundation
import Testing
import KoppsaWallpaper
@testable import KoppsaStore

/// Audit 1, risks part 1, at the store: wallpaper files from a newer Koppsa or with a damaged export entry (S34),
/// and Recently deleted entries whose files cannot be read (S35).
struct AuditRisks1Tests {
    typealias F = StoreFixtures
    typealias W = WallpaperStoreTests

    static func setDate(_ date: Date, of url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
    }

    // MARK: S34

    @Test func s34AWallpaperFromANewerKoppsaIsNeitherReadNorOverwritten() async throws {
        let store = WallpaperStore(root: F.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        let file = store.url(made.id)
        // A newer version's file: schema 2 and an output target this version does not know.
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["schema"] = 2
        json["output"] = ["target": ["window": ["id": 7]], "format": "avif", "showCrops": true]
        let newer = try JSONSerialization.data(withJSONObject: json)
        try newer.write(to: file)
        // Before the fix it read as the main display and PNG, and every save wrote that back.
        await #expect(throws: StoreError.newerSchema(found: 2)) { try await store.load(made.id) }
        await #expect(throws: StoreError.self) { try await store.save(made.recipe) }
        await #expect(throws: StoreError.self) { try await store.save(made.document) }
        #expect(try Data(contentsOf: file) == newer, "the newer file is left as it was")
        // This version's own files carry the schema.
        let other = try await store.create(try W.recipe(seed: 9))
        let saved = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: store.url(other.id))) as? [String: Any])
        #expect(saved["schema"] as? Int == 1)
    }

    @Test func s34OneDamagedExportEntryLosesOnlyItself() throws {
        let json = """
        {"lastFolderPath": "/Users/me/Pictures", "files": [
          {"name": "Dawn 3456x2234.png", "sha256": "aa", "date": 800000000},
          {"name": "Dawn 5120x2880.png", "sha256": "bb", "date": "not a date"},
          {"name": "Dawn 1179x2556.png", "sha256": "cc", "date": 800000100}
        ]}
        """
        let record = try JSONDecoder().decode(WallpaperExportRecord.self, from: Data(json.utf8))
        // Before the fix one bad date emptied the list, and the next export took Koppsa's files for someone else's.
        #expect(record.files.map(\.name) == ["Dawn 3456x2234.png", "Dawn 1179x2556.png"])
        #expect(record.lastFolderPath == "/Users/me/Pictures")
    }

    // MARK: S35

    @Test func s35APaletteWhoseDeletedMarkerIsDamagedIsPurgedByItsFolderDate() async throws {
        let root = F.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let doc = try await F.create(store)
        try await store.delete(doc.id)
        let folder = await store.trashed(doc.id)
        try Data("{\"deletedAt\":".utf8).write(to: folder.appendingPathComponent("deleted.json"))
        try Self.setDate(clock.now(), of: folder)
        #expect(try await store.purgeExpired().isEmpty, "not before its 30 days")
        clock.advance(days: 31)
        // Before the fix it was left out of the list and never purged.
        #expect(try await store.purgeExpired() == [doc.id])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func s35AWallpaperWhoseDocumentCannotBeReadIsPurgedByItsMarker() async throws {
        let root = F.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = WallpaperStore(root: root, clock: clock, ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        try await store.delete(made.id)
        let folder = store.trashed(made.id)
        try Data("{ damaged".utf8).write(to: folder.appendingPathComponent(store.url(made.id).lastPathComponent))
        clock.advance(days: 31)
        // Before the fix the unreadable document kept it out of the purge for good.
        #expect(try await store.purgeExpired(desktopInUse: []) == [made.id])
        #expect(!FileManager.default.fileExists(atPath: folder.path))
    }

    @Test func s35AWallpaperWithNoReadableMarkerIsPurgedByItsFolderDate() async throws {
        let root = F.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = WallpaperStore(root: root, clock: clock, ids: SequentialIDs())
        let made = try await store.create(try W.recipe())
        try await store.delete(made.id)
        let folder = store.trashed(made.id)
        try FileManager.default.removeItem(at: folder.appendingPathComponent("deleted.json"))
        try Self.setDate(clock.now(), of: folder)
        #expect(try await store.purgeExpired(desktopInUse: []).isEmpty)
        clock.advance(days: 31)
        #expect(try await store.purgeExpired(desktopInUse: []) == [made.id])
    }
}
