import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
@testable import Koppsa

/// A store clock the tests move by hand.
final class LibraryClock: StoreClock, @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date
    init(_ date: Date) { self.date = date }
    func now() -> Date { lock.withLock { date } }
    func advance(seconds: Double) { lock.withLock { date += seconds } }
    func advance(days: Double) { advance(seconds: days * 86_400) }
}

/// H14a: Your library (screens 23, 36, 59, 60, 61) and Recently deleted, over a temporary store.
@MainActor @Suite(.serialized) struct YourLibraryTests {
    /// 2026-12-07T10:00:00Z.
    static let start = Date(timeIntervalSince1970: 1_796_637_600)

    struct Setup {
        let root: URL
        let clock: LibraryClock
        let store: PaletteStore
        let naming: Naming
        let model: YourLibraryModel
        var ids: [String: UUID] = [:]

        func cleanUp() { try? FileManager.default.removeItem(at: root) }

        /// The store as a relaunch sees it: a new store over the same folder.
        @MainActor func relaunched() -> YourLibraryModel {
            YourLibraryModel(store: PaletteStore(root: root, clock: clock), now: { [clock] in clock.now() })
        }
    }

    static func palette(_ name: String, _ hex: [String]) -> Palette {
        try! Palette(name: name, tones: hex.map { Tone(color: OKLCH(hex: $0)!, weight: 1 / Double(hex.count)) },
                     source: .manual)
    }

    /// Created a minute apart, in this order: Glacier, Fuji dawn, Velvet night, Crème brûlée, Cobalt bay.
    static let content: [(String, [String])] = [
        ("Glacier", ["#f2f8fb", "#cfe6f0", "#8cc4dc", "#3d8fb3", "#123447"]),
        ("Fuji dawn", ["#efeeff", "#fdaa24", "#c85c2e", "#1f40b6", "#050d39"]),
        ("Velvet night", ["#efe6ec", "#c58fa8", "#8a3f62", "#4a1f3a", "#1b0f1a"]),
        ("Crème brûlée", ["#f7ede3", "#e9b98f", "#c97b5a", "#6e4a5e", "#231a26"]),
        ("Cobalt bay", ["#f2f4f5", "#cdd6db", "#2048bd", "#4e6573", "#1d2a31"]),
    ]

    static func setup(_ content: [(String, [String])] = content) async throws -> Setup {
        let naming = try AppServices.bundledTopicData().naming
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-h14a-\(UUID().uuidString)")
        let clock = LibraryClock(start)
        let store = PaletteStore(root: root, clock: clock)
        var ids = [String: UUID]()
        for (name, hex) in content {
            let p = palette(name, hex)
            let roles = Roles.automatic(for: p)
            let doc = try await store.create(name: name, palette: p, roles: roles,
                                             tokens: TokenSystem.build(palette: p, roles: roles, naming: naming),
                                             topic: nil, libraryOrigin: nil)
            ids[name] = doc.id
            clock.advance(seconds: 60)
        }
        let model = YourLibraryModel(store: store, now: { [clock] in clock.now() })
        await model.reload()
        return Setup(root: root, clock: clock, store: store, naming: naming, model: model, ids: ids)
    }

    static func names(_ m: YourLibraryModel) -> [String] { m.palettes.map(\.name) }

    // MARK: c) Grid and sort

    @Test func theGridListsTheStoresPalettesNewestFirst() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        #expect(s.model.sort == .recent)
        #expect(Self.names(s.model) == ["Cobalt bay", "Crème brûlée", "Velvet night", "Fuji dawn", "Glacier"])
        #expect(s.model.palettes.map(\.id) == (await s.store.list()).summaries.map(\.id))
        // Each card: the strip from the real hex values, the name and the age (screen 23).
        let card = try #require(s.model.card(s.ids["Fuji dawn"]!))
        let stored = try #require(await s.store.list().summaries.first { $0.id == s.ids["Fuji dawn"]! })
        #expect(card.hex == stored.hex && card.hex.map { $0.lowercased() } == Self.content[1].1)
        #expect(card.name == "Fuji dawn" && !card.exported)
        #expect(card.subline == "Edited now")
        #expect(s.model.subtitle == "5 palettes")
        #expect(!s.model.isEmpty)
        // Without projects every palette is in Unsorted.
        #expect(s.model.sections.map(\.title) == ["Unsorted"] && s.model.sections[0].countText == "5 palettes")
    }

    @Test func sortByNameAndLightness() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        await s.model.setSort(.name)
        #expect(Self.names(s.model) == ["Cobalt bay", "Crème brûlée", "Fuji dawn", "Glacier", "Velvet night"])
        await s.model.setSort(.lightness)
        let meanL = Dictionary(uniqueKeysWithValues: Self.content.map { name, hex in
            (name, hex.map { OKLCH(hex: $0)!.L }.reduce(0, +) / Double(hex.count))
        })
        #expect(Self.names(s.model) == Self.content.map(\.0).sorted { meanL[$0]! < meanL[$1]! })
        #expect(Self.names(s.model).first == "Velvet night" && Self.names(s.model).last == "Glacier")
        // Project: each project's own order, Unsorted newest first.
        await s.model.setSort(.project)
        #expect(s.model.sections.map(\.title) == ["Unsorted"])
        #expect(s.model.sections[0].cards.map(\.name) == ["Cobalt bay", "Crème brûlée", "Velvet night", "Fuji dawn", "Glacier"])
    }

    @Test func cardAges() {
        let now = Self.start
        let day = 86_400.0
        #expect(YourLibraryModel.subline(modified: now - 120, lastExport: nil, now: now) == "Edited now")
        #expect(YourLibraryModel.subline(modified: now - 7200, lastExport: nil, now: now) == "Edited 2 h ago")
        #expect(YourLibraryModel.subline(modified: now - day, lastExport: nil, now: now) == "Edited yesterday")
        #expect(YourLibraryModel.subline(modified: now - 4 * day, lastExport: nil, now: now) == "Edited 3 Dec")
        // The export is the last thing that happened: "Exported"; an edit after it: "Edited".
        #expect(YourLibraryModel.subline(modified: now - 6 * day, lastExport: now - 6 * day, now: now) == "Exported 1 Dec")
        #expect(YourLibraryModel.subline(modified: now - 7200, lastExport: now - 6 * day, now: now) == "Edited 2 h ago")
    }

    // MARK: d) Search

    @Test func wordSearchMatchesNamesAndTags() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        try await s.store.setTags(["dawn", "lakes"], for: s.ids["Glacier"]!)
        await s.model.reload()
        await s.model.setQuery("dawn")
        #expect(Set(Self.names(s.model)) == ["Fuji dawn", "Glacier"])
        #expect(Self.names(s.model) == ["Glacier", "Fuji dawn"])     // newest first among equals (the tags saved Glacier)
        // Case and accents fold; more matched words rank first.
        await s.model.setQuery("CREME")
        #expect(Self.names(s.model) == ["Crème brûlée"])
        await s.model.setQuery("lakes glacier")
        #expect(Self.names(s.model) == ["Glacier"])
        await s.model.setQuery("fuji dawn")
        #expect(Self.names(s.model) == ["Fuji dawn", "Glacier"])
        await s.model.setQuery("nothing here")
        #expect(s.model.palettes.isEmpty)
        await s.model.setQuery("")
        #expect(s.model.palettes.count == 5)
    }

    @Test func colourSearchFindsTonesWithinTheRadiusClosestFirst() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        await s.model.setQuery("#1f40b6")
        // Fuji dawn holds the colour itself; Cobalt bay's #2048bd is within ΔE 0.08; nothing else is.
        #expect(Self.names(s.model) == ["Fuji dawn", "Cobalt bay"])
        let lab = OKLCH(hex: "#1f40b6")!.lab
        let d = OKLCH(hex: "#2048bd")!.lab.distance(to: lab)
        #expect(d > 0 && d <= 0.08)
        // The oklch form, as the library search reads it.
        let c = OKLCH(hex: "#1f40b6")!
        await s.model.setQuery(String(format: "oklch(%.4f %.4f %.2f)", c.L, c.C, c.h))
        #expect(Self.names(s.model) == ["Fuji dawn", "Cobalt bay"])
    }

    @Test func similarListsTheOthersByPaletteDistance() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!
        await s.model.findSimilar(fuji)
        let labs = Dictionary(uniqueKeysWithValues: Self.content.map { name, hex in (name, hex.map { OKLCH(hex: $0)!.lab }) })
        let expected = Self.content.map(\.0).filter { $0 != "Fuji dawn" }.sorted {
            Proposals.paletteDistance(labs: labs["Fuji dawn"]!, labs[$0]!) < Proposals.paletteDistance(labs: labs["Fuji dawn"]!, labs[$1]!)
        }
        #expect(Self.names(s.model) == expected)
        #expect(!s.model.palettes.contains { $0.id == fuji })
        #expect(s.model.similarTo == fuji)
        // Typing clears it.
        await s.model.setQuery("glacier")
        #expect(s.model.similarTo == nil && Self.names(s.model) == ["Glacier"])
    }

    // MARK: e) Rename, duplicate, projects: through the store, after a relaunch too

    @Test func renameDuplicateAndProjectsGoThroughTheStore() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!
        // Rename (screen 61): the drawn field, the store's rule.
        s.model.beginRename(fuji)
        #expect(s.model.renaming == fuji && s.model.renameDraft == "Fuji dawn")
        s.model.renameDraft = "  Fuji at dawn "
        #expect(await s.model.commitRename() == nil)
        #expect(s.model.renaming == nil)
        #expect(try await s.store.load(fuji).name == "Fuji at dawn")
        s.model.beginRename(fuji)
        s.model.renameDraft = "   "
        #expect(await s.model.commitRename() == "A palette name needs 1 to 40 characters.")
        s.model.cancelRename()
        #expect(try await s.store.load(fuji).name == "Fuji at dawn")
        // Duplicate: "<name> copy".
        let copy = try #require(await s.model.duplicate(fuji))
        #expect(try await s.store.load(copy).name == "Fuji at dawn copy")
        #expect(s.model.palettes.contains { $0.id == copy })
        // Projects: create, rename, move palettes in, reorder, move one out, delete another.
        let lake = try #require(await s.model.createProject())
        #expect(try await s.store.collections().map(\.name) == ["New project"])
        #expect(await s.model.renameProject(lake, to: "Lake Hours") == nil)
        let halden = try #require(await s.model.createProject())
        // Group 5 (F20): a taken name gets " 2".
        #expect(await s.model.renameProject(halden, to: "lake hours") == nil)
        #expect(try await s.store.collections().map(\.name) == ["Lake Hours", "lake hours 2"])
        #expect(await s.model.renameProject(halden, to: "Halden clinic") == nil)
        await s.model.move(fuji, to: lake)
        await s.model.move(s.ids["Glacier"]!, to: lake)
        await s.model.move(s.ids["Velvet night"]!, to: halden)
        await s.model.reorder(lake, [s.ids["Glacier"]!, fuji])
        // Moving to another project takes it out of the first.
        await s.model.move(s.ids["Velvet night"]!, to: lake)
        await s.model.move(s.ids["Velvet night"]!, to: nil)
        let temp = try #require(await s.model.createProject())
        await s.model.deleteProject(temp)
        await s.model.setSort(.project)

        for m in [s.model, s.relaunched()] {
            await m.reload()
            await m.setSort(.project)
            #expect(m.sections.map(\.title) == ["Lake Hours", "Halden clinic", "Unsorted"])
            #expect(m.sections[0].cards.map(\.name) == ["Glacier", "Fuji at dawn"])
            #expect(m.sections[0].countText == "2 palettes" && m.sections[1].countText == "0 palettes")
            #expect(m.sections[2].cards.map(\.name) == ["Fuji at dawn copy", "Cobalt bay", "Crème brûlée", "Velvet night"])
            #expect(m.subtitle == "6 palettes in 2 projects")
            #expect(m.projectID(of: fuji) == lake && m.projectID(of: s.ids["Velvet night"]!) == nil)
            #expect(m.palettes.contains { $0.name == "Fuji at dawn copy" })
        }
        let stored = try await s.store.collections()
        #expect(stored.map(\.name) == ["Lake Hours", "Halden clinic"])
        #expect(stored[0].paletteIDs == [s.ids["Glacier"]!, fuji] && stored[1].paletteIDs.isEmpty)
    }

    // MARK: f) Delete, Recently deleted

    @Test func deleteAsksThenMovesToTrashAndAnOpenWindowGoesToStart() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let fuji = s.ids["Fuji dawn"]!
        // An open window shows Fuji dawn, with history.
        let session = PaletteSession()
        session.attach(.live(store: s.store, naming: s.naming))
        session.destination = .palette(fuji)
        await session.settled()
        #expect(session.document?.id == fuji)
        session.apply(.setLock(toneID: session.shown.tones[1].id, locked: true))
        await session.flush()
        OpenSessions.shared.register(session)
        let records = try await s.store.loadHistory(for: fuji).records.count
        #expect(records >= 2)
        let lake = try #require(await s.model.createProject())
        await s.model.move(fuji, to: lake)

        // ⌘⌫ or the menu: the dialog first (screen 60), nothing moves yet.
        await s.model.askDelete(fuji)
        let dialog = try #require(s.model.deleteDialog)
        #expect(dialog.title == "Delete Fuji dawn?" && dialog.hex.map { $0.lowercased() } == Self.content[1].1)
        #expect(dialog.detail == "1 change goes with it.")
        #expect(YourLibraryModel.goesWith(changes: 38, branches: 2) == "38 changes and 2 branches go with it.")
        #expect(YourLibraryModel.goesWith(changes: 1, branches: 1) == "1 change and 1 branch go with it.")
        #expect(YourLibraryModel.goesWith(changes: 0, branches: 0) == "Nothing else goes with it.")
        #expect(await s.store.contains(fuji))
        s.model.cancelDelete()
        #expect(s.model.deleteDialog == nil)
        #expect(await s.store.contains(fuji))

        await s.model.askDelete(fuji)
        await s.model.confirmDelete()
        #expect(s.model.deleteDialog == nil)
        #expect(!(await s.store.contains(fuji)))
        #expect(session.destination == .start && session.document == nil)
        #expect(!s.model.palettes.contains { $0.id == fuji })
        let trash = s.model.trash
        #expect(trash.map(\.id) == [fuji] && trash[0].subline == "30 days left" && trash[0].name == "Fuji dawn")
        // The collection keeps it while it waits.
        #expect(try await s.store.collections()[0].paletteIDs == [fuji])

        // Restore brings it back with its history and its project.
        s.clock.advance(days: 2)
        await s.model.reload()
        #expect(s.model.trash[0].subline == "28 days left")
        await s.model.restore(fuji)
        #expect(await s.store.contains(fuji))
        #expect(s.model.trash.isEmpty)
        #expect(try await s.store.loadHistory(for: fuji).records.count == records)
        #expect(s.model.projectID(of: fuji) == lake)

        // Delete permanently: asked first, then gone with its collection entries.
        await s.model.askDelete(fuji)
        await s.model.confirmDelete()
        s.model.askDeleteNow(fuji)
        let permanent = try #require(s.model.trashConfirm)
        #expect(permanent.title == "Delete Fuji dawn permanently?" && permanent.message == "This can\u{2019}t be undone.")
        await s.model.confirmTrashDelete()
        #expect(s.model.trash.isEmpty)
        #expect(await s.store.trash().isEmpty)
        #expect(!(await s.store.contains(fuji)))
        #expect(try await s.store.collections()[0].paletteIDs.isEmpty)
    }

    @Test func thePaletteMenuIsExactlyWhatScreen59Draws() {
        // K5a: Make a wallpaper (doc 10 2) before Delete.
        #expect(YourLibraryMenu.items.map(\.title) == ["Open", "Rename", "Duplicate", "Move to project", "Export again",
                                                       "Make a wallpaper", "Delete"])
        #expect(YourLibraryMenu.items.map(\.dividerAbove) == [false, false, false, false, false, false, true])
        #expect(YourLibrarySort.drawn.map(\.title) == ["Recent", "Name", "Project"])
    }

    @Test func emptyLibraryIsTheEmptyState() async throws {
        let s = try await Self.setup([])
        defer { s.cleanUp() }
        #expect(s.model.isEmpty && s.model.subtitle == "0 palettes")
        #expect(YourLibraryModel.emptyTitle == "Nothing saved yet")
    }

    // MARK: g) Purge at launch

    @Test func launchPurgesTrashOlderThanThirtyDays() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        try await s.store.delete(s.ids["Glacier"]!)
        s.clock.advance(days: 1)
        try await s.store.delete(s.ids["Fuji dawn"]!)
        s.clock.advance(days: 29)
        let services = AppServices(store: s.store, library: .bundled(data: try AppServices.bundledTopicData()),
                                   topicData: try AppServices.bundledTopicData())
        await services.load()
        // Glacier waited 30 days and is gone; Fuji dawn waited 29.
        #expect(await s.store.trash().map(\.id) == [s.ids["Fuji dawn"]!])
    }
}
