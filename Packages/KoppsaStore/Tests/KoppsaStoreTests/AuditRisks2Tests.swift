import Foundation
import Testing
import KoppsaWallpaper
@testable import KoppsaStore

/// Audit 1, S39: no store save brings a deleted wallpaper back.
struct AuditRisks2Tests {
    @Test func s39NoSaveWritesADeletedWallpaperBack() async throws {
        let store = WallpaperStore(root: StoreFixtures.root(), clock: TestClock(), ids: SequentialIDs())
        let made = try await store.create(try WallpaperStoreTests.recipe())
        try await store.delete(made.id)
        var r = made.recipe
        r.name = "Written back"
        // Before the fix each of these wrote the file again, next to the copy in Recently deleted.
        await #expect(throws: StoreError.notFound(made.id)) { try await store.save(r) }
        await #expect(throws: StoreError.notFound(made.id)) { try await store.save(WallpaperDocument(recipe: r)) }
        await #expect(throws: StoreError.notFound(made.id)) {
            try await store.save(WallpaperDocument(recipe: r), appending: [])
        }
        #expect(!FileManager.default.fileExists(atPath: store.url(made.id).path))
        #expect(await !store.list().entries.contains { $0.id == made.id })
        // It comes back only by Restore, as it was.
        #expect(try await store.restore(made.id) == made.id)
        #expect(try await store.load(made.id).recipe == made.recipe)
    }
}
