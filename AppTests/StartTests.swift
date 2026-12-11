import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
import UniformTypeIdentifiers
@testable import Koppsa

/// A clock that moves one hour forward on every reading.
private final class HourClock: StoreClock, @unchecked Sendable {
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

/// H3: app services, PaletteFactory, Start and the image drop.
@MainActor @Suite(.serialized) struct StartTests {
    /// A temporary store, its own defaults, and the real bundled catalog.
    struct Fixture {
        let root: URL
        let store: PaletteStore
        let defaults: UserDefaults
        let suite: String
        let catalog: LibraryCatalog
        let topicData: TopicData

        func cleanUp() {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
    }

    static func fixture() async throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-start-\(UUID().uuidString)")
        let suite = "koppsa-start-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let topicData = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: topicData).catalog()
        let store = PaletteStore(root: root, clock: HourClock(Date(timeIntervalSince1970: 1_800_000_000)))
        return Fixture(root: root, store: store, defaults: defaults, suite: suite, catalog: catalog, topicData: topicData)
    }

    static func startingPointIDs(_ catalog: LibraryCatalog) throws -> [String] {
        try #require(catalog.editorialCollections().first { $0.id == StartModel.startingPointsCollection }).palettes
    }

    // MARK: Services

    @Test func servicesLoadTheBundledData() async throws {
        let services = AppServices(store: nil, library: .bundled(data: try AppServices.bundledTopicData()),
                                   topicData: try AppServices.bundledTopicData())
        await services.load()
        let catalog = try #require(services.catalog)
        #expect(catalog.bundle.entries.count > 0)
        #expect(services.naming != nil)
        #expect(services.libraryCount == catalog.bundle.entries.count)
    }

    @Test func servicesSurviveAMissingLibrary() async throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("no-library-\(UUID()).bin")
        let services = AppServices(store: nil, library: LibraryService(url: missing, data: nil), topicData: nil)
        await services.load()
        #expect(services.catalog == nil)
        #expect(services.libraryCount == nil)
    }

    // MARK: a) PaletteFactory

    @Test func fromLibraryCopiesTheLibraryPalette() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let id = try Self.startingPointIDs(f.catalog)[0]
        let entryBefore = try #require(f.catalog.entry(id: id))
        let libraryPalette = try #require(f.catalog.palette(id: id))

        let factory = PaletteFactory(store: f.store, catalog: f.catalog, naming: f.topicData.naming, defaults: f.defaults)
        let newID = try await factory.fromLibrary(id: id)

        let doc = try await f.store.load(newID)
        #expect(doc.id == newID)
        #expect(doc.palette == libraryPalette)
        #expect(doc.name == entryBefore.file.name)
        #expect(doc.libraryOrigin == id)
        let roles = Roles.automatic(for: libraryPalette)
        #expect(doc.roles == roles)
        #expect(doc.tokens == TokenSystem.build(palette: libraryPalette, roles: roles, naming: f.topicData.naming))
        #expect(f.catalog.entry(id: id) == entryBefore)
        #expect(f.catalog.palette(id: id) == libraryPalette)
        await #expect(throws: PaletteFactory.FactoryError.self) { try await factory.fromLibrary(id: "kp-nope") }
    }

    // MARK: b) First launch

    @Test func firstLaunchUntilTheFirstPalette() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        #expect(StartModel.isFirstLaunch(paletteCount: await f.store.list().summaries.count, defaults: f.defaults))
        let factory = PaletteFactory(store: f.store, catalog: f.catalog, naming: f.topicData.naming, defaults: f.defaults)
        _ = try await factory.fromLibrary(id: try Self.startingPointIDs(f.catalog)[0])
        #expect(f.defaults.bool(forKey: PaletteFactory.createdFirstPaletteKey))
        #expect(!StartModel.isFirstLaunch(paletteCount: await f.store.list().summaries.count, defaults: f.defaults))
        // The flag alone keeps Start normal after every palette is deleted.
        #expect(!StartModel.isFirstLaunch(paletteCount: 0, defaults: f.defaults))
    }

    // MARK: c) Start lists

    @Test func startingPointsInCollectionOrderAtTheDrawnCounts() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let ids = try Self.startingPointIDs(f.catalog)
        #expect(KMetrics.Start.firstLaunchStartingPoints == 8)
        #expect(KMetrics.Start.startingPoints == 4)
        for count in [KMetrics.Start.firstLaunchStartingPoints, KMetrics.Start.startingPoints] {
            let points = StartModel.startingPoints(in: f.catalog, count: count)
            #expect(points.map(\.libraryID) == Array(ids.prefix(count)))
            for p in points {
                let entry = try #require(f.catalog.entry(id: p.libraryID))
                #expect(p.name == entry.file.name)
                #expect(p.hex == entry.srgbHex)
            }
        }
    }

    @Test func continueListsStorePalettesNewestFirst() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let factory = PaletteFactory(store: f.store, catalog: f.catalog, naming: f.topicData.naming, defaults: f.defaults)
        var created = [UUID]()
        for id in try Self.startingPointIDs(f.catalog).prefix(5) { created.append(try await factory.fromLibrary(id: id)) }

        let model = StartModel()
        await model.reload(store: f.store, catalog: f.catalog, defaults: f.defaults)
        #expect(!model.isFirstLaunch)
        #expect(KMetrics.Start.continueCount == 4)
        #expect(model.recent.map(\.id) == Array(created.reversed().prefix(4)))
        let summaries = await f.store.list().summaries
        #expect(model.recent.map(\.hex) == Array(summaries.prefix(4)).map(\.hex))
    }

    @Test func continueAgesAsDrawn() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        // Monday 7 December 2026, 15:00.
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 15)))
        func age(_ hours: Double) -> String {
            RecentPalette.continueAge(of: now.addingTimeInterval(-hours * 3600), now: now, calendar: calendar)
        }
        #expect(age(0.5) == "now")
        #expect(age(2) == "2 h ago")
        #expect(age(20) == "yesterday")
        #expect(age(24 * 3) == "Friday")
        #expect(age(24 * 6) == "Tuesday")
        #expect(age(24 * 7) == "30 Nov")
    }

    // MARK: d) Generate and Return

    @Test func generatePutsTheTopicInTheSession() {
        let session = PaletteSession()
        #expect(session.pendingTopicText == nil)
        StartModel.generate("mount fuji at dawn", in: session)
        #expect(session.destination == .topic)
        #expect(session.pendingTopicText == "mount fuji at dawn")

        let returned = PaletteSession()
        StartModel.submit("  quiet bakery \n", in: returned)
        #expect(returned.destination == .topic)
        #expect(returned.pendingTopicText == "quiet bakery")

        let empty = PaletteSession()
        StartModel.generate("   ", in: empty)
        #expect(empty.destination == .topic)
        #expect(empty.pendingTopicText == nil)
    }

    @Test func doorShortcutsAndDestinations() {
        #expect(StartDoor.allCases.map(\.destination) == [.topic, .library, .image, .seed, .harmony])
        #expect(StartDoor.allCases.map(\.key) == ["T", "L", "I", "S", "R"])
    }

    // MARK: e) Image drop

    @Test func dropAcceptsOnlyImageFiles() {
        for name in ["a.png", "b.JPG", "c.jpeg", "d.heic", "e.tiff", "f.tif", "g.webp", "h.pdf"] {
            #expect(ImageDrop.accepts(URL(fileURLWithPath: "/tmp/\(name)")), "\(name)")
        }
        for name in ["a.txt", "b.mov", "c.zip", "d.swift", "e.gif", "f.svg", "noextension"] {
            #expect(!ImageDrop.accepts(URL(fileURLWithPath: "/tmp/\(name)")), "\(name)")
        }
        #expect(!ImageDrop.accepts(URL(string: "https://example.com/a.png")!))
    }

    @Test func dropSetsThePendingImage() {
        let url = URL(fileURLWithPath: "/tmp/fuji-dawn.jpg")
        for start in [Destination.start, .library, .palette(UUID())] {
            let session = PaletteSession(destination: start)
            #expect(ImageDrop.receive(url, in: session))
            #expect(session.pendingImageURL == url)
            #expect(session.destination == .image)
        }
        // C3 (Group 16): a file the door cannot read goes there too, to be told why; a folder is not taken.
        let text = PaletteSession()
        #expect(ImageDrop.receive(URL(fileURLWithPath: "/tmp/notes.txt"), in: text))
        #expect(text.destination == .image)
        let session = PaletteSession()
        #expect(!ImageDrop.receive(URL(fileURLWithPath: "/tmp/folder", isDirectory: true), in: session))
        #expect(session.pendingImageURL == nil)
        #expect(session.destination == .start)
    }

    @Test func dropDetailLineAsDrawn() {
        #expect(ImageDrop.detail(name: "fuji-dawn.jpg", pixelSize: CGSize(width: 2576, height: 1610))
                == "fuji-dawn.jpg · 2576 × 1610 · stays on your Mac")
        #expect(ImageDrop.detail(name: "fuji-dawn.jpg", pixelSize: nil) == "fuji-dawn.jpg · stays on your Mac")
    }
}
