import Foundation
import Testing
@testable import KoppsaStore

@Suite struct ListingTests {
    typealias F = StoreFixtures

    // b) Newest first; corrupt files and non-UUID folders are listed as unreadable and left alone.
    @Test func listing() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let first = try await F.create(store, name: "First")
        clock.advance(seconds: 60)
        let second = try await F.create(store, name: "Second", libraryOrigin: "kp-0001")
        clock.advance(seconds: 60)
        let third = try await F.create(store, name: "Third")
        clock.advance(seconds: 60)
        try await store.save(first)     // first is now the newest

        let corrupt = try await F.create(store, name: "Corrupt")
        let corruptURL = F.paletteJSON(root, corrupt.id)
        try Data("{ \"schema\": 1, \"name\": ".utf8).write(to: corruptURL)
        let stray = root.appendingPathComponent("Palettes/not-a-palette", isDirectory: true)
        try FileManager.default.createDirectory(at: stray, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: stray.appendingPathComponent("note.txt"))
        let empty = root.appendingPathComponent("Palettes/\(F.id(9).uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)

        let listing = await store.list()
        #expect(listing.summaries.map(\.name) == ["First", "Third", "Second"])
        let s = listing.summaries[2]
        #expect(s.id == second.id && s.modified == F.start + 60 && s.libraryOrigin == "kp-0001" && s.tags.isEmpty)
        #expect(s.hex == second.palette.displayed.tones.map(\.hex))
        #expect(s.hex.count == 5)

        let unreadable = Dictionary(uniqueKeysWithValues: listing.unreadable.map { ($0.name, $0) })
        #expect(unreadable.count == 3)
        #expect(unreadable[corrupt.id.uuidString]?.id == corrupt.id)
        #expect(unreadable["not-a-palette"]?.id == nil)
        #expect(unreadable[F.id(9).uuidString]?.reason.contains("palette.json") == true)
        #expect(listing.unreadable.allSatisfy { !$0.reason.isEmpty })

        // Untouched on disk, also after a failed save over the corrupt file.
        await #expect(throws: StoreError.self) { try await store.save(corrupt) }
        await #expect(throws: StoreError.self) { try await store.load(corrupt.id) }
        #expect(String(decoding: try Data(contentsOf: corruptURL), as: UTF8.self) == "{ \"schema\": 1, \"name\": ")
        #expect(String(decoding: try Data(contentsOf: stray.appendingPathComponent("note.txt")), as: UTF8.self) == "keep")
        #expect(F.exists(empty))
        _ = third
        try? FileManager.default.removeItem(at: root)
    }

    @Test func emptyRoot() async {
        let root = F.root()
        let listing = await F.store(root).list()
        #expect(listing.summaries.isEmpty && listing.unreadable.isEmpty)
        try? FileManager.default.removeItem(at: root)
    }
}
