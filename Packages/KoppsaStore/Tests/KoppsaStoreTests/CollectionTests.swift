import Foundation
import Testing
@testable import KoppsaStore

@Suite struct CollectionTests {
    typealias F = StoreFixtures

    // h) Collections and tags.
    @Test func collections() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        #expect(try await store.collections().isEmpty)
        #expect(!F.exists(root.appendingPathComponent("Collections.json")))
        let a = try await F.create(store, name: "A")
        let b = try await F.create(store, name: "B")
        let c = try await F.create(store, name: "C")

        let clients = try await store.createCollection(name: "  Clients  ")
        #expect(clients.name == "Clients" && clients.created == F.start && clients.paletteIDs.isEmpty)
        clock.advance(seconds: 5)
        let drafts = try await store.createCollection(name: "Drafts")
        await #expect(throws: StoreError.duplicateCollectionName("clients")) { try await store.createCollection(name: "clients") }
        await #expect(throws: StoreError.invalidCollectionName("   ")) { try await store.createCollection(name: "   ") }
        let long = String(repeating: "x", count: 41)
        await #expect(throws: StoreError.invalidCollectionName(long)) { try await store.createCollection(name: long) }
        _ = try await store.createCollection(name: String(repeating: "y", count: 40))

        try await store.renameCollection(drafts.id, to: "Ideas")
        try await store.renameCollection(clients.id, to: "CLIENTS")          // same name, other case: allowed
        await #expect(throws: StoreError.duplicateCollectionName("Ideas")) { try await store.renameCollection(clients.id, to: "Ideas") }
        await #expect(throws: StoreError.collectionNotFound(F.id(5))) { try await store.renameCollection(F.id(5), to: "X") }

        try await store.add(a.id, to: clients.id)
        try await store.add(b.id, to: clients.id)
        try await store.add(c.id, to: clients.id)
        try await store.add(a.id, to: clients.id)                            // already in: no change
        try await store.add(b.id, to: drafts.id)
        try await store.remove(b.id, from: clients.id)
        try await store.reorder(clients.id, to: [c.id, a.id])
        await #expect(throws: StoreError.self) { try await store.reorder(clients.id, to: [c.id]) }
        await #expect(throws: StoreError.self) { try await store.reorder(clients.id, to: [c.id, b.id]) }

        var all = try await store.collections()
        #expect(all.map(\.name) == ["CLIENTS", "Ideas", String(repeating: "y", count: 40)])
        #expect(all[0].paletteIDs == [c.id, a.id])
        #expect(all[1].paletteIDs == [b.id])
        #expect(all[1].created == F.start + 5)

        try await store.deleteCollection(drafts.id)
        all = try await store.collections()
        #expect(all.map(\.id).contains(drafts.id) == false)
        #expect(await store.list().summaries.count == 3)                  // the palettes stay

        // The file round-trips with schema 1.
        let data = try Data(contentsOf: root.appendingPathComponent("Collections.json"))
        let file = try PaletteStore.decoder.decode(CollectionsFile.self, from: data)
        #expect(file.schema == 1 && file.collections == all)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func unreadableCollectionsAreNeverOverwritten() async throws {
        let root = F.root()
        let store = F.store(root)
        let a = try await F.create(store)
        let url = root.appendingPathComponent("Collections.json")
        try Data("not json".utf8).write(to: url)
        await #expect(throws: StoreError.self) { try await store.collections() }
        await #expect(throws: StoreError.self) { try await store.createCollection(name: "New") }
        try await store.delete(a.id)
        await #expect(throws: StoreError.self) { try await store.deletePermanently(a.id) }
        #expect(await store.trash().map(\.id) == [a.id])                      // nothing removed
        #expect(String(decoding: try Data(contentsOf: url), as: UTF8.self) == "not json")
        try? FileManager.default.removeItem(at: root)
    }

    @Test func tags() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let doc = try await F.create(store)
        clock.advance(seconds: 10)
        try await store.setTags([" Warm ", "coffee", "WARM", "Dental Clinic", "coffee"], for: doc.id)
        let loaded = try await store.load(doc.id)
        #expect(loaded.tags == ["warm", "coffee", "dental clinic"])
        #expect(loaded.modified == F.start + 10)
        #expect(await store.list().summaries[0].tags == ["warm", "coffee", "dental clinic"])

        let long = String(repeating: "t", count: 33)
        await #expect(throws: StoreError.invalidTag(long)) { try await store.setTags(["ok", long], for: doc.id) }
        await #expect(throws: StoreError.invalidTag("  ")) { try await store.setTags(["  "], for: doc.id) }
        try await store.setTags([String(repeating: "T", count: 32)], for: doc.id)
        #expect(try await store.load(doc.id).tags == [String(repeating: "t", count: 32)])
        try await store.setTags([], for: doc.id)
        #expect(try await store.load(doc.id).tags.isEmpty)
        #expect(try PaletteDocument.normalisedTags(["B", "a", "b"]) == ["b", "a"])
        try? FileManager.default.removeItem(at: root)
    }
}
