import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
@testable import Koppsa

private final class ShellBundleToken {}

/// A clock that moves one hour forward on every reading, so palettes get distinct modified dates.
private final class StepClock: StoreClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ start: Date) { current = start }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        current = current.addingTimeInterval(3600)
        return current
    }
}

/// H2: window shell, sidebar, rail and session.
@MainActor @Suite struct ShellTests {
    // MARK: a) Minimum window size

    @Test func minimumWindowSizeMatchesDoc07() throws {
        #expect(KMetrics.Window.minWidth == 1200)
        #expect(KMetrics.Window.minHeight == 760)
        #expect(KMetrics.Window.railBelow == 1320)
        let doc = try DesignSystemTests.doc07()
        let min = try #require(doc.firstMatch(of: /Minimum window \*\*(\d+) x (\d+)\*\*/))
        #expect(CGFloat(Int(min.1)!) == KMetrics.Window.minWidth)
        #expect(CGFloat(Int(min.2)!) == KMetrics.Window.minHeight)
        let rail = try #require(doc.firstMatch(of: /Below \*\*(\d+)\*\* wide the sidebar folds into a (\d+) px icon rail/))
        #expect(CGFloat(Int(rail.1)!) == KMetrics.Window.railBelow)
        #expect(CGFloat(Int(rail.2)!) == KMetrics.Shell.railWidth)
        let inspector = try #require(doc.firstMatch(of: /The inspector stays a (\d+) px column/))
        #expect(CGFloat(Int(inspector.1)!) == KMetrics.Shell.inspectorWidth)
    }

    // MARK: b) Rail threshold

    @Test func railBelow1320() {
        #expect(ShellLayout.sidebarStyle(windowWidth: 1319) == .rail)
        #expect(ShellLayout.sidebarStyle(windowWidth: 1319.5) == .rail)
        #expect(ShellLayout.sidebarStyle(windowWidth: 1320) == .full)
        #expect(ShellLayout.sidebarStyle(windowWidth: 1200) == .rail)
        #expect(ShellLayout.sidebarStyle(windowWidth: 1440) == .full)
        #expect(ShellLayout.sidebarWidth(.rail) == 64)
        #expect(ShellLayout.sidebarWidth(.full) == 232)
    }

    // MARK: c) Stage commands

    @Test func stageCommandsWorkOnlyForAPalette() {
        let session = PaletteSession()
        #expect(session.destination == .start)
        #expect(!session.canChangeStage)
        #expect(!session.showsStageSwitcher)
        for (i, stage) in Stage.allCases.enumerated() {
            #expect(stage.shortcutNumber == i + 1)
            #expect(!session.show(stage))
            #expect(session.stage == .iterate)
        }
        for d in [Destination.topic, .library, .image, .seed, .harmony, .yourLibrary] {
            session.destination = d
            #expect(!session.show(.export))
            #expect(session.stage == .iterate)
        }
        session.destination = .palette(UUID())
        #expect(session.canChangeStage && session.showsStageSwitcher)
        for stage in Stage.allCases.reversed() {
            #expect(session.show(stage))
            #expect(session.stage == stage)
        }
    }

    @Test func destinationsRoundTripForSceneStorage() {
        let id = UUID()
        for d in [Destination.start, .topic, .library, .image, .seed, .harmony, .yourLibrary, .palette(id)] {
            #expect(Destination(storageValue: d.storageValue) == d)
        }
        #expect(Destination(storageValue: "nonsense") == nil)
        #expect(Destination(storageValue: "palette:not-a-uuid") == nil)
    }

    @Test func sidebarAndInspectorToggle() {
        let session = PaletteSession()
        #expect(session.sidebarVisible && session.inspectorVisible)
        session.toggleSidebar()
        session.toggleInspector()
        #expect(!session.sidebarVisible && !session.inspectorVisible)
    }

    /// Every route fills exactly the entry for its page, whichever way it was reached (the selection is the route's).
    @Test func sidebarSelectionFollowsEveryRoute() {
        let listed = UUID(), unlisted = UUID()
        let recent = [UUID(), listed]
        let cases: [(Destination, SidebarSelection)] = [
            (.start, .item(.start)), (.library, .item(.library)), (.yourLibrary, .item(.yourLibrary)),
            (.recentlyDeleted, .item(.recentlyDeleted)), (.topic, .item(.topic)), (.image, .item(.image)),
            (.seed, .item(.seed)), (.harmony, .item(.harmony)), (.curator, .item(.paletteEditor)),
            (.collections, .item(.collectionsEditor)), (.palette(listed), .recent(listed)),
            (.palette(unlisted), .item(.yourLibrary)),
        ]
        for (destination, expected) in cases {
            let s = SidebarItem.selection(for: destination, recent: recent)
            #expect(s == expected, "\(destination)")
            // Exactly one entry is filled.
            let items = SidebarItem.allCases.filter { s.isSelected($0) }
            let recents = recent.filter { s.isSelected(recent: $0) }
            #expect(items.count + recents.count == 1, "\(destination)")
        }
        // However the route changes (sidebar, shortcut, menu, Open in Iterate, back), the session's destination
        // is all the sidebar reads.
        let session = PaletteSession()
        for (command, destination) in [(CommandID.image, Destination.image), (.topic, .topic), (.seed, .seed),
                                        (.harmony, .harmony), (.library, .library)] {
            CommandRouter.perform(command, session: session)
            #expect(session.destination == destination)
            let item = try? #require(SidebarItem.allCases.first { $0.destination == destination })
            #expect(SidebarItem.selection(for: session.destination, recent: []) == item.map(SidebarSelection.item))
        }
    }

    // MARK: d) Sidebar recent list

    static func naming() throws -> Naming {
        let url = try #require(Bundle(for: ShellBundleToken.self).url(forResource: "naming", withExtension: "json"))
        return try JSONDecoder().decode(Naming.self, from: Data(contentsOf: url))
    }

    @Test func recentListsStorePalettesNewestFirst() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-shell-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PaletteStore(root: root, clock: StepClock(Date(timeIntervalSince1970: 1_800_000_000)))
        let palette = Fixtures.fujiDawn
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: try Self.naming())
        var created = [PaletteDocument]()
        for name in ["Fuji dawn", "Sage studio", "Coastal noon"] {
            created.append(try await store.create(name: name, palette: palette, roles: roles, tokens: tokens,
                                                  topic: nil, libraryOrigin: nil))
        }

        let model = SidebarModel()
        await model.reload(from: store)
        #expect(model.recent.map(\.name) == ["Coastal noon", "Sage studio", "Fuji dawn"])
        #expect(model.recent.map(\.id) == created.reversed().map(\.id))
        #expect(model.recent.allSatisfy { $0.hex.count == 5 })
        #expect(model.yourLibraryCount == 3)

        let session = PaletteSession()
        model.open(model.recent[1], in: session)
        #expect(session.destination == .palette(created[1].id))
        #expect(SidebarItem.selection(for: session.destination, recent: model.recent.map(\.id))
                == .recent(created[1].id))
    }

    @Test func recentShowsAtMostFour() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let summaries = (0..<6).map { i in
            PaletteSummary(id: UUID(), name: "P\(i)", modified: now.addingTimeInterval(-Double(i) * 60), hex: ["#000000"],
                           tags: [], libraryOrigin: nil)
        }
        #expect(SidebarModel.recent(from: summaries).map(\.name) == ["P0", "P1", "P2", "P3"])
        #expect(KMetrics.Shell.recentCount == 4)
    }

    @Test func recentAgesAsDrawn() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 15)))
        func age(_ seconds: Double) -> String {
            RecentPalette.age(of: now.addingTimeInterval(-seconds), now: now, calendar: calendar)
        }
        #expect(age(0) == "now")
        #expect(age(59 * 60) == "now")
        #expect(age(2 * 3600) == "2 h")
        #expect(age(15 * 3600) == "15 h")
        #expect(age(16 * 3600) == "yesterday")
        #expect(age(24 * 3600) == "yesterday")
        #expect(age(4 * 24 * 3600) == "3 Dec")
    }
}
