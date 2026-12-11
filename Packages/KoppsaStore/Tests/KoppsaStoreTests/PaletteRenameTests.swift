import Foundation
import Testing
import KoppsaTokens
@testable import KoppsaStore

/// H14a: Your library's rename (screen 61) and the listing's export date (screen 23's "Exported" line and badge).
@Suite struct PaletteRenameTests {
    typealias F = StoreFixtures

    @Test func renameTrimsAndKeepsTheNameRules() async throws {
        let root = F.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let doc = try await F.create(store, content: F.fuji())
        clock.advance(seconds: 60)
        #expect(try await store.rename(doc.id, to: "  Lake hours  ") == "Lake hours")
        let loaded = try await store.load(doc.id)
        #expect(loaded.name == "Lake hours" && loaded.modified == F.start + 60)
        #expect(loaded.palette == doc.palette && loaded.tokens == doc.tokens)
        // The same rule as collections and presets: 1 to 40 characters after trimming. Names need not be unique.
        await #expect(throws: StoreError.invalidPaletteName("   ")) { try await store.rename(doc.id, to: "   ") }
        let long = String(repeating: "a", count: 41)
        await #expect(throws: StoreError.invalidPaletteName(long)) { try await store.rename(doc.id, to: long) }
        #expect(try await store.rename(doc.id, to: String(repeating: "a", count: 40)).count == 40)
        #expect(StoreError.invalidPaletteName("").message == "A palette name needs 1 to 40 characters.")
        await #expect(throws: StoreError.notFound(F.id(9))) { try await store.rename(F.id(9), to: "x") }
        let other = try await F.create(store, content: F.fuji())
        #expect(try await store.rename(other.id, to: String(repeating: "a", count: 40)).count == 40)
    }

    @Test func theListingCarriesTheLastExport() async throws {
        let s = try await ExportSetup()
        #expect(await s.store.list().summaries[0].lastExport == nil)
        s.clock.advance(seconds: 3600)
        _ = try await s.store.export(paletteID: s.doc.id, presetID: ExportSetup.presetID, appVersion: "1.0",
                                     resolver: s.bookmarks)
        let summary = await s.store.list().summaries[0]
        // The export's save sets modified at the same moment.
        #expect(summary.lastExport == StoreFixtures.start + 3600 && summary.modified == summary.lastExport)
    }
}
