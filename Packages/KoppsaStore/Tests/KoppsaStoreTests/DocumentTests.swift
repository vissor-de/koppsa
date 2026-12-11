import Foundation
import Testing
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaStore

@Suite struct DocumentTests {
    typealias F = StoreFixtures

    // a) create, save and load round-trip; pretty-printed, sorted keys; identical bytes for the same clock.
    @Test func roundTrip() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let content = F.fuji()
        let topic = await F.topic()
        #expect(!topic.matched.isEmpty)
        let doc = try await F.create(store, content: content, topic: topic, libraryOrigin: "kp-0003")

        #expect(doc.schema == 1)
        #expect(doc.id == F.id(1001))
        #expect(doc.created == F.start && doc.modified == F.start)
        let loaded = try await store.load(doc.id)
        #expect(loaded == doc)
        #expect(loaded.palette == content.palette && loaded.roles == content.roles)
        #expect(loaded.palette.dials == DialState(temperature: 0.25, chroma: -0.1, contrast: 0, fade: 0.05))
        #expect(loaded.tokens == content.tokens)
        #expect(loaded.topic == topic)
        #expect(loaded.libraryOrigin == "kp-0003")

        let url = F.paletteJSON(root, doc.id)
        let bytes = try Data(contentsOf: url)
        let text = String(decoding: bytes, as: UTF8.self)
        #expect(text.hasPrefix("{\n  \"created\" : \"2026-12-07T10:00:00Z\",\n  \"id\" : \"00000000-0000-0000-0000-000000001001\","))
        let keys = text.split(separator: "\n").filter { $0.hasPrefix("  \"") }.map { $0.split(separator: "\"")[1] }
        #expect(keys == ["created", "id", "libraryOrigin", "modified", "name", "palette", "roles", "schema", "tags",
                         "tokens", "topic"])

        // Saving twice with the same clock gives identical bytes.
        try await store.save(loaded)
        let again = try Data(contentsOf: url)
        #expect(again == bytes)
        try await store.save(loaded)
        #expect(try Data(contentsOf: url) == bytes)

        // A later save sets modified from the clock, in whole seconds.
        clock.advance(seconds: 90.75)
        try await store.save(loaded)
        let later = try await store.load(doc.id)
        #expect(later.modified == F.start + 90)
        #expect(later.created == F.start)
        #expect(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("\"modified\" : \"2026-12-07T10:01:30Z\""))
        try? FileManager.default.removeItem(at: root)
    }

    // H10: branch names, head record ID to name. Schema stays 1; files without them read as none and keep their bytes.
    @Test func branchNames() async throws {
        let root = F.root()
        let store = F.store(root, clock: TestClock())
        let doc = try await F.create(store)
        #expect(doc.branchNames.isEmpty)
        let url = F.paletteJSON(root, doc.id)
        let plain = try Data(contentsOf: url)
        #expect(!String(decoding: plain, as: UTF8.self).contains("branchNames"))
        #expect(try PaletteDocument.decode(from: plain).branchNames.isEmpty)

        var named = doc
        let head = F.id(77)
        named.branchNames = [head: "Warmer dawn"]
        try await store.save(named)
        let loaded = try await store.load(doc.id)
        #expect(loaded.branchNames == [head: "Warmer dawn"])
        #expect(loaded.schema == 1)
        #expect(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("\"branchNames\""))

        var cleared = loaded
        cleared.branchNames = [:]
        try await store.save(cleared)
        #expect(try Data(contentsOf: url) == plain)
        try? FileManager.default.removeItem(at: root)
    }

    // H17: saved versions, a named marker on a history record. Schema stays 1; files without them read as none and
    // keep their bytes.
    @Test func savedVersions() async throws {
        let root = F.root()
        let store = F.store(root, clock: TestClock())
        let doc = try await F.create(store)
        #expect(doc.versions.isEmpty)
        let url = F.paletteJSON(root, doc.id)
        let plain = try Data(contentsOf: url)
        #expect(!String(decoding: plain, as: UTF8.self).contains("versions"))
        #expect(try PaletteDocument.decode(from: plain).versions.isEmpty)

        var saved = doc
        let date = Date(timeIntervalSince1970: 1_796_000_000)
        saved.versions = [SavedVersion(recordID: F.id(5), name: "First pass", date: date),
                          SavedVersion(recordID: F.id(9), name: "Sent to studio", date: date.addingTimeInterval(780))]
        try await store.save(saved)
        let loaded = try await store.load(doc.id)
        #expect(loaded.versions == saved.versions)
        #expect(loaded.schema == 1)
        #expect(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("\"versions\""))

        var cleared = loaded
        cleared.versions = []
        try await store.save(cleared)
        #expect(try Data(contentsOf: url) == plain)
        try? FileManager.default.removeItem(at: root)
    }

    // c) A schema 2 file is never read or written.
    @Test func newerSchema() async throws {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        let url = F.paletteJSON(root, doc.id)
        let text = try String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(of: "\"schema\" : 1", with: "\"schema\" : 2")
        try Data(text.utf8).write(to: url)
        let bytes = try Data(contentsOf: url)

        await #expect(throws: StoreError.newerSchema(found: 2)) { try await store.load(doc.id) }
        await #expect(throws: StoreError.newerSchema(found: 2)) { try await store.save(doc) }
        await #expect(throws: StoreError.newerSchema(found: 2)) { try await store.setTags(["a"], for: doc.id) }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(throws: StoreError.newerSchema(found: 2)) {
            try PaletteDocument.decode(from: bytes)
        }
        let listing = await store.list()
        #expect(listing.summaries.isEmpty)
        #expect(listing.unreadable.map(\.name) == [doc.id.uuidString])
        try? FileManager.default.removeItem(at: root)
    }
}
