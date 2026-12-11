import Foundation
import KoppsaStore
import Testing
@testable import Koppsa

/// Audit 6, S4: a sidebar move and a window opening read the store's index, never the palette folders; a store
/// write updates the index without a full scan. Counts only, no clocks; a temporary store, no window.
@MainActor @Suite(.serialized) struct StoreScanCountTests {
    /// What a window's reload reads from the palette store (ShellView.reload): the sidebar, recent palettes, the
    /// command palette's list, Your library and Recently deleted, Start and the library's saved marks.
    static func reload(_ store: PaletteStore, library: YourLibraryModel, start: StartModel, sidebar: SidebarModel,
                       saved: LibraryModel?) async {
        await sidebar.reload(from: store)
        _ = await RecentPalette.newest(in: store, count: KoppsaMenus.recentCount)
        _ = await CommandPaletteLists.yourPalettes(in: store)
        await library.reload()
        await start.reload(store: store, catalog: nil, defaults: UserDefaults(suiteName: "koppsa-scan-\(UUID())")!)
        await saved?.refreshSaved(store)
    }

    @Test func sidebarMovesAndNewWindowsReadNoFolders() async throws {
        let s = try await YourLibraryTests.setup()
        defer { s.cleanUp() }
        try await s.store.delete(s.ids["Glacier"]!)
        // The first window: the index is built once.
        let sidebar = SidebarModel(), start = StartModel()
        await Self.reload(s.store, library: s.model, start: start, sidebar: sidebar, saved: nil)
        let built = await s.store.scanCounts
        #expect(built.fullScans == 1)
        // Sidebar moves in that window.
        for _ in 0..<4 { await Self.reload(s.store, library: s.model, start: start, sidebar: sidebar, saved: nil) }
        #expect(await s.store.scanCounts == built)
        // A second window: its own models over the same store.
        let other = YourLibraryModel(store: s.store, now: { [clock = s.clock] in clock.now() })
        await Self.reload(s.store, library: other, start: StartModel(), sidebar: SidebarModel(), saved: nil)
        #expect(await s.store.scanCounts == built)
        #expect(other.palettes.map(\.id) == s.model.palettes.map(\.id))
        #expect(sidebar.recentlyDeletedCount == 1)
    }

    @Test func storeWritesDoNotRescan() async throws {
        let s = try await YourLibraryTests.setup()
        defer { s.cleanUp() }
        await s.model.reload()
        let built = await s.store.scanCounts
        try await s.store.rename(s.ids["Fuji dawn"]!, to: "Fuji morning")
        _ = try await s.store.duplicate(s.ids["Cobalt bay"]!)
        try await s.store.delete(s.ids["Velvet night"]!)
        try await s.store.restore(s.ids["Velvet night"]!)
        await s.model.reload()
        #expect(await s.store.scanCounts.fullScans == built.fullScans)
        #expect(s.model.palettes.contains { $0.name == "Fuji morning" })
        #expect(s.model.palettes.count == YourLibraryTests.content.count + 1)
    }
}
