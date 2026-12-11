import Foundation
import Testing
import KoppsaEngine
import KoppsaWallpaper
@testable import KoppsaStore

/// Audit 1, S28: every name the store makes fits 40 characters: a new palette (a door, an image file, the library,
/// a topic), a duplicate, a project and a wallpaper (new, Make a wallpaper, duplicate).
struct AuditNameTests {
    /// Long multi-word, no space, emoji, and a long name ending in punctuation.
    static let inputs = [
        "The quiet harbour at dawn with fishing boats and gulls",
        String(repeating: "q", count: 64),
        String(repeating: "🌅", count: 45),
        "Moss, stone, fern, bark, lichen, peat, cloud.",
    ]

    static func tidy(_ name: String) -> Bool {
        guard let first = name.first, let last = name.last else { return false }
        return name.count <= 40 && !first.isWhitespace && !last.isWhitespace && !last.isPunctuation
    }

    @Test(arguments: inputs) func aNewPaletteNameFits(_ raw: String) async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = StoreFixtures.store(root)
        // Before the fix the store kept the name as given.
        let doc = try await StoreFixtures.create(store, name: raw)
        #expect(Self.tidy(doc.name) && doc.name == NameClip.clip(raw))
        #expect(Self.tidy(try await store.load(doc.id).name))
        // Its duplicate too.
        let copy = try await store.duplicate(doc.id)
        #expect(copy.name.count <= 40 && copy.name.hasSuffix(" copy"))
        // And it can be renamed to itself: the name passes the store's own rule.
        #expect(try await store.rename(doc.id, to: doc.name) == doc.name)
    }

    /// Projects: the app names a new one "New project N"; the store refuses a longer name rather than cutting it,
    /// and the rename field stops at 40 as the user types.
    @Test(arguments: inputs) func aLongProjectNameIsRefused(_ raw: String) async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = StoreFixtures.store(root)
        if raw.count > 40 {
            await #expect(throws: StoreError.self) { try await store.createCollection(name: raw) }
        }
        let c = try await store.createCollection(name: NameClip.clip(raw))
        #expect(Self.tidy(c.name))
    }

    @Test(arguments: inputs) func aNewWallpaperNameFits(_ raw: String) async throws {
        let store = WallpaperManageTests.store()
        var recipe = try WallpaperManageTests.recipe()
        recipe.name = raw
        let made = try await store.create(recipe)
        #expect(Self.tidy(made.recipe.name) && made.recipe.name == NameClip.clip(raw))
        let copy = try await store.duplicate(made.id)
        #expect(copy.recipe.name.count <= 40 && copy.recipe.name.hasSuffix(" copy"))
        // A typed name: cut the same way.
        #expect(WallpaperRecipe.cleanName(raw).map(Self.tidy) == true)
    }

    @Test func aFortyCharacterNameDuplicatesWithinForty() async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = StoreFixtures.store(root)
        let forty = "Northern lights over the frozen fjord ab"
        #expect(forty.count == 40)
        let doc = try await StoreFixtures.create(store, name: forty)
        let copy = try await store.duplicate(doc.id)
        #expect(copy.name == "Northern lights over the frozen copy")
    }
}
