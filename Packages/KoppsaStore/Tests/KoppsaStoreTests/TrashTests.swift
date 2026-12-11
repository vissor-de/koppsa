import Foundation
import Testing
@testable import KoppsaStore

@Suite struct TrashTests {
    typealias F = StoreFixtures

    // d) duplicate names and copied files.
    @Test func duplicate() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let original = try await F.create(store, name: "Fuji dawn", topic: await F.topic(), libraryOrigin: "kp-0002")
        try await store.setTags(["Warm"], for: original.id)
        let folder = root.appendingPathComponent("Palettes/\(original.id.uuidString)")
        _ = try await HistoryFixtures.chain(store, original.id, count: 2, start: HistoryFixtures.start())
        let history = try await store.loadHistory(for: original.id)
        try Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]).write(to: folder.appendingPathComponent("origin.jpg"))

        clock.advance(seconds: 3600)
        let copy = try await store.duplicate(original.id)
        #expect(copy.name == "Fuji dawn copy")
        #expect(copy.id != original.id)
        #expect(copy.created == F.start + 3600 && copy.modified == F.start + 3600)
        let source = try await store.load(original.id)
        #expect(copy.palette == source.palette && copy.roles == source.roles)
        #expect(copy.tokens == source.tokens && copy.topic == source.topic && copy.tags == ["warm"])
        #expect(copy.libraryOrigin == "kp-0002")
        #expect(try await store.load(copy.id) == copy)
        let copyFolder = root.appendingPathComponent("Palettes/\(copy.id.uuidString)")
        #expect(try await store.loadHistory(for: copy.id).records == history.records)
        #expect(F.exists(copyFolder.appendingPathComponent("history.jsonl")))
        #expect(try Data(contentsOf: copyFolder.appendingPathComponent("origin.jpg")) == Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]))

        let second = try await store.duplicate(original.id)
        #expect(second.name == "Fuji dawn copy 2")
        let third = try await store.duplicate(original.id)
        #expect(third.name == "Fuji dawn copy 3")

        // Without history or thumbnail, nothing extra is created.
        let plain = try await F.create(store, name: "Plain")
        let plainCopy = try await store.duplicate(plain.id)
        let plainFolder = root.appendingPathComponent("Palettes/\(plainCopy.id.uuidString)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: plainFolder.path) == ["palette.json"])
        await #expect(throws: StoreError.notFound(F.id(5))) { try await store.duplicate(F.id(5)) }
        try? FileManager.default.removeItem(at: root)
    }

    // e) delete, daysLeft, restore with collection membership kept.
    @Test func deleteAndRestore() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let doc = try await F.create(store)
        let other = try await F.create(store, name: "Other")
        let collection = try await store.createCollection(name: "Clients")
        try await store.add(doc.id, to: collection.id)
        let bytes = try Data(contentsOf: F.paletteJSON(root, doc.id))

        clock.advance(seconds: 30)
        try await store.delete(doc.id)
        #expect(!F.exists(root.appendingPathComponent("Palettes/\(doc.id.uuidString)")))
        let trashed = root.appendingPathComponent("Trash/\(doc.id.uuidString)")
        #expect(try Data(contentsOf: trashed.appendingPathComponent("palette.json")) == bytes)
        let deleted = String(decoding: try Data(contentsOf: trashed.appendingPathComponent("deleted.json")), as: UTF8.self)
        #expect(deleted == "{\n  \"deletedAt\" : \"2026-12-07T10:00:30Z\",\n  \"schema\" : 1\n}")
        #expect(await store.list().summaries.map(\.id) == [other.id])

        var trash = await store.trash()
        #expect(trash.map(\.id) == [doc.id])
        #expect(trash[0].daysLeft == 30 && trash[0].deletedAt == F.start + 30)
        #expect(trash[0].summary?.name == "Fuji dawn")
        clock.advance(days: 29)
        #expect(await store.trash()[0].daysLeft == 1)
        clock.advance(days: 1)
        trash = await store.trash()
        #expect(trash[0].daysLeft == 0)
        clock.advance(days: 5)
        #expect(await store.trash()[0].daysLeft == 0)

        try await store.restore(doc.id)
        #expect(await store.trash().isEmpty)
        #expect(!F.exists(trashed))
        #expect(!F.exists(root.appendingPathComponent("Palettes/\(doc.id.uuidString)/deleted.json")))
        #expect(try Data(contentsOf: F.paletteJSON(root, doc.id)) == bytes)
        #expect(try await store.load(doc.id) == doc)
        #expect(try await store.collections()[0].paletteIDs == [doc.id])
        await #expect(throws: StoreError.notInTrash(doc.id)) { try await store.restore(doc.id) }
        await #expect(throws: StoreError.notFound(F.id(5))) { try await store.delete(F.id(5)) }
        try? FileManager.default.removeItem(at: root)
    }

    @Test func trashOrderIsNewestDeletedFirst() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let a = try await F.create(store, name: "A")
        let b = try await F.create(store, name: "B")
        try await store.delete(b.id)
        clock.advance(days: 2)
        try await store.delete(a.id)
        let trash = await store.trash()
        #expect(trash.map(\.id) == [a.id, b.id])
        #expect(trash.map(\.daysLeft) == [30, 28])
        try? FileManager.default.removeItem(at: root)
    }

    // f) purgeExpired at 30 days; deletePermanently and emptyTrash also leave collections.
    @Test func permanentRemoval() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let old = try await F.create(store, name: "Old")
        let young = try await F.create(store, name: "Young")
        let kept = try await F.create(store, name: "Kept")
        let collection = try await store.createCollection(name: "All")
        for id in [old.id, young.id, kept.id] { try await store.add(id, to: collection.id) }

        try await store.delete(old.id)
        clock.advance(days: 1)
        try await store.delete(young.id)
        clock.advance(days: 29)          // old: 30 days, young: 29 days
        #expect(try await store.purgeExpired() == [old.id])
        #expect(await store.trash().map(\.id) == [young.id])
        #expect(!F.exists(root.appendingPathComponent("Trash/\(old.id.uuidString)")))
        #expect(try await store.collections()[0].paletteIDs == [young.id, kept.id])
        #expect(try await store.purgeExpired().isEmpty)
        clock.advance(days: 1)
        #expect(try await store.purgeExpired() == [young.id])
        #expect(try await store.collections()[0].paletteIDs == [kept.id])

        // deletePermanently
        let a = try await F.create(store, name: "A")
        try await store.add(a.id, to: collection.id)
        try await store.delete(a.id)
        try await store.deletePermanently(a.id)
        #expect(await store.trash().isEmpty)
        #expect(try await store.collections()[0].paletteIDs == [kept.id])
        await #expect(throws: StoreError.notInTrash(a.id)) { try await store.deletePermanently(a.id) }
        await #expect(throws: StoreError.notInTrash(kept.id)) { try await store.deletePermanently(kept.id) }

        // emptyTrash
        let b = try await F.create(store, name: "B")
        let c = try await F.create(store, name: "C")
        let second = try await store.createCollection(name: "Second")
        try await store.add(b.id, to: collection.id)
        try await store.add(c.id, to: second.id)
        try await store.add(kept.id, to: second.id)
        try await store.delete(b.id)
        try await store.delete(c.id)
        try await store.emptyTrash()
        #expect(await store.trash().isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("Trash").path).isEmpty)
        #expect(try await store.collections().map(\.paletteIDs) == [[kept.id], [kept.id]])
        #expect(await store.list().summaries.map(\.name) == ["Kept"])
        try? FileManager.default.removeItem(at: root)
    }
}
