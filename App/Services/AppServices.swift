import AppKit
import Foundation
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import KoppsaWallpaper
import Observation
import os

/// What the screens share, created once at launch and passed through the environment: the palette store, the
/// library and its catalog, the topic data and the token naming. A part that fails to load is logged and left nil;
/// the screens that need it show their empty state.
@Observable @MainActor final class AppServices {
    static let log = Logger(subsystem: "de.vissor.koppsa", category: "services")

    /// Under the test runner no store is opened, so the hosted test app never touches Application Support.
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    let store: PaletteStore?
    /// K3: the wallpapers, next to the palettes under the store's root (nil with no store).
    let wallpaperStore: WallpaperStore?
    let library: LibraryService
    let topicData: TopicData?
    let defaults: UserDefaults
    /// Settings (screens 25, 30 to 32), kept in the same defaults.
    let settings: AppSettings
    /// The Image door's extraction, with its cluster cache, shared by every window.
    let extraction = ExtractionService()
    /// Curator mode (doc 04 10.1): off unless the hidden launch setting is on.
    let curator: CuratorService
    /// The update check (build plan I1): never on the network under the test runner.
    let updates: UpdateChecker

    private(set) var catalog: LibraryCatalog?
    /// Topic proposals, once the topic data is there (with the catalog as library candidates when it loaded).
    private(set) var proposals: ProposalService?
    /// Moves on every change to the store this app makes, so lists reload.
    private(set) var storeRevision = 0

    var naming: Naming? { topicData?.naming }

    /// The library's licence name from LICENSE-LIBRARY.md (doc 04 section 12), or nil when the file is missing.
    static func bundledLibraryLicence(bundle: Bundle = .main) -> String? {
        guard let url = bundle.url(forResource: "LICENSE-LIBRARY", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return LibraryModel.licence(fromLicenceFile: text)
    }
    var libraryCount: Int? { catalog?.bundle.entries.count }

    init(store: PaletteStore?, library: LibraryService, topicData: TopicData?, defaults: UserDefaults = .standard) {
        self.store = store
        wallpaperStore = store.map { WallpaperStore(root: $0.root) }
        self.library = library
        self.topicData = topicData
        self.defaults = defaults
        settings = AppSettings(defaults: defaults)
        curator = CuratorService(defaults: defaults, draftsFolder: Self.isTesting ? nil : CuratorDraftStore.live())
        // Audit 2, I48: a known repo's library is read at launch, in the background, so Curator opens with it.
        if !Self.isTesting { curator.restoreRepo(background: true) }
        updates = UpdateChecker.live(settings: settings)
    }

    /// The services the app runs with.
    static func live() -> AppServices {
        var store: PaletteStore?
        if !isTesting {
            do {
                store = PaletteStore(root: try PaletteStore.defaultRoot())
            } catch {
                log.error("Palette store unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
        var topicData: TopicData?
        do {
            topicData = try bundledTopicData()
        } catch {
            log.error("Topic data unavailable: \(String(describing: error), privacy: .public)")
        }
        let services = AppServices(store: store, library: .bundled(data: topicData), topicData: topicData)
        if !isTesting { services.updates.startAutomaticChecks() }
        return services
    }

    /// vocabulary.json, industries.json and naming.json from the app's resources.
    static func bundledTopicData(bundle: Bundle = .main) throws -> TopicData {
        func read(_ name: String) throws -> Data {
            guard let url = bundle.url(forResource: name, withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).json"])
            }
            return try Data(contentsOf: url)
        }
        return try TopicData(vocabulary: read("vocabulary"), industries: read("industries"), naming: read("naming"))
    }

    /// Reads the library and builds its catalog. Safe to call more than once.
    func load() async {
        guard !loaded else { return }
        loaded = true
        await purgeTrash()
        // Audit 6, S4: changes made outside the app (Finder, sync, another copy of Koppsa) reach the store's index,
        // and the windows reload as for the app's own changes.
        if let store, !Self.isTesting {
            await store.startWatching { Task { @MainActor [weak self] in self?.storeChanged() } }
        }
        // Audit 1, S35: and again when the app comes back to the front, at most hourly, so a session left running
        // for days does not keep entries past their 30 days.
        if trashObserver == nil {
            trashObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification, object: nil, queue: nil
            ) { [weak self] _ in
                Task { @MainActor in await self?.purgeTrashIfDue() }
            }
        }
        do {
            catalog = try await library.catalog()
            // Audit 6, S21: the first search keystroke's language models, loaded now on a background thread.
            Task.detached(priority: .utility) { await LibraryCatalog.prepareSearch() }
        } catch {
            Self.log.error("Library unavailable: \(String(describing: error), privacy: .public)")
        }
        if let topicData { proposals = ProposalService(data: topicData, library: catalog, defaults: defaults) }
    }

    private var loaded = false

    // MARK: Recently deleted

    /// The time now, for the purge's hourly rhythm (tests move it).
    @ObservationIgnored var now: () -> Date = Date.init
    @ObservationIgnored private var lastPurge: Date?
    @ObservationIgnored private var trashObserver: NSObjectProtocol?
    static let purgeEvery: TimeInterval = 3600

    /// Recently deleted keeps palettes and wallpapers 30 days (doc 06 4.10, doc 10 5.3): older ones go. Lists reload
    /// when anything went.
    func purgeTrash() async {
        lastPurge = now()
        var removed = 0
        if let store {
            do {
                removed += try await store.purgeExpired().count
            } catch {
                Self.log.error("Recently deleted not purged: \(String(describing: error), privacy: .public)")
            }
        }
        // Audit 1, S9: rejected curator drafts too, on the same 30 days.
        curator.store.purgeRejected()
        // K5: wallpapers too; their desktop images only when no display shows one (doc 10 5.3).
        if let wallpaperStore, !Self.isTesting {
            do {
                removed += try await wallpaperStore.purgeExpired(desktopInUse: WallpaperScreens.desktopImages()).count
            } catch {
                Self.log.error("Wallpapers not purged: \(String(describing: error), privacy: .public)")
            }
        }
        if removed > 0 { storeChanged() }
    }

    /// The app became active: purges when the last purge is an hour old or more.
    func purgeTrashIfDue() async {
        guard loaded else { return }
        if let lastPurge, now().timeIntervalSince(lastPurge) < Self.purgeEvery { return }
        await purgeTrash()
    }

    func storeChanged() { storeRevision += 1 }

    /// K3: moves on every wallpaper written, so the sidebar's count and Wallpapers home reload.
    private(set) var wallpaperRevision = 0
    /// The window whose autosave moved `wallpaperRevision` last, nil for any other change (audit 1, S7): that window
    /// does not reload for its own write.
    private(set) var wallpaperWriter: ObjectIdentifier?
    func wallpapersChanged(by writer: ObjectIdentifier? = nil) {
        wallpaperWriter = writer
        wallpaperRevision += 1
    }

    /// The factory for new palettes, once the catalog and naming are there.
    var factory: PaletteFactory? {
        guard let store, let catalog, let naming else { return nil }
        return PaletteFactory(store: store, catalog: catalog, naming: naming, defaults: defaults)
    }
}

/// UserDefaults is documented as thread-safe; the SDK does not mark it Sendable yet.
extension UserDefaults: @retroactive @unchecked Sendable {}
