import Foundation
import KoppsaStore
import Observation

/// One palette in the sidebar's Recent group.
struct RecentPalette: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    /// "#RRGGBB" per tone, for the strip.
    let hex: [String]
    let modified: Date

    init(_ summary: PaletteSummary) {
        id = summary.id
        name = summary.name
        hex = summary.hex
        modified = summary.modified
    }

    /// The age as screen 02 writes it: "now", "2 h", "yesterday", "3 Dec". Within the hour is "now"; earlier the
    /// same day is whole hours; the day before is "yesterday"; anything older is the day and short month.
    static func age(of date: Date, now: Date, calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 3600 { return "now" }
        if calendar.isDate(date, inSameDayAs: now) { return "\(Int(seconds / 3600)) h" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) { return "yesterday" }
        let style = Date.FormatStyle(date: .omitted, time: .omitted, locale: AppLocale.text,
                                     calendar: calendar, timeZone: calendar.timeZone)
            .day(.defaultDigits).month(.abbreviated)
        return date.formatted(style)
    }
}

extension RecentPalette {
    /// File > Open recent: the newest palettes in the store.
    static func newest(in store: PaletteStore, count: Int) async -> [RecentPalette] {
        await store.list().summaries.sorted { $0.modified > $1.modified }.prefix(count).map(RecentPalette.init)
    }
}

/// The items of the sidebar and the rail.
enum SidebarItem: String, CaseIterable, Hashable, Sendable {
    case start, library, yourLibrary, topic, image, seed, harmony, settings
    /// Wallpapers (doc 10 2): under Your library, with the count of saved wallpapers.
    case wallpapers
    /// Your library's trash, at the end of the views (no screen draws it; H14a).
    case recentlyDeleted
    /// Curator mode's Curate group (doc 06 4.12): the palette editor (screen 29, with the intake queue and the
    /// dashboard) and the collections editor.
    case paletteEditor, collectionsEditor

    static let views: [SidebarItem] = [.start, .library, .yourLibrary, .wallpapers, .recentlyDeleted]
    static let doors: [SidebarItem] = [.topic, .image, .seed, .harmony]

    /// The Curate group: only when curator mode is on.
    static func curate(on: Bool) -> [SidebarItem] { on ? [.paletteEditor, .collectionsEditor] : [] }

    var title: String {
        switch self {
        case .start: "Start"
        case .library: "Library"
        case .yourLibrary: "Your library"
        case .wallpapers: "Wallpapers"
        case .recentlyDeleted: "Recently deleted"
        case .topic: "Topic"
        case .image: "Image"
        case .seed: "Seed colour"
        case .harmony: "Harmony"
        case .settings: "Settings"
        case .paletteEditor: "Palette editor"
        case .collectionsEditor: "Collections editor"
        }
    }

    var icon: TablerIcon {
        switch self {
        case .start: .smartHome
        case .library: .books
        case .yourLibrary: .palette
        case .wallpapers: .wallpaper
        case .recentlyDeleted: .trash
        case .topic: .message
        case .image: .photo
        case .seed: .droplet
        case .harmony: .circles
        case .settings: .settings
        case .paletteEditor: .pencil
        case .collectionsEditor: .stack2
        }
    }

    /// The shortcut drawn beside the item (doc 07 section 7): ⌥⌘T, ⌥⌘I, ⌥⌘S, ⌥⌘R and ⌘,.
    var shortcut: (modifiers: [TablerIcon], key: String)? {
        switch self {
        case .topic: ([.option, .command], "T")
        case .image: ([.option, .command], "I")
        case .seed: ([.option, .command], "S")
        case .harmony: ([.option, .command], "R")
        case .settings: ([.command], ",")
        default: nil
        }
    }

    var destination: Destination? {
        switch self {
        case .start: .start
        case .library: .library
        case .yourLibrary: .yourLibrary
        case .wallpapers: .wallpapers
        case .recentlyDeleted: .recentlyDeleted
        case .topic: .topic
        case .image: .image
        case .seed: .seed
        case .harmony: .harmony
        case .paletteEditor: .curator
        case .collectionsEditor: .collections
        case .settings: nil
        }
    }

    /// The filled entry for the page shown, derived from the route alone (never stored), so it is right however
    /// the page was reached: each view and each door fills itself; an open palette (any stage) fills its row in
    /// Recent, or Your library when it is not listed there.
    static func selection(for destination: Destination, recent: [UUID]) -> SidebarSelection {
        switch destination {
        case .start: .item(.start)
        case .topic: .item(.topic)
        case .image: .item(.image)
        case .seed: .item(.seed)
        case .harmony: .item(.harmony)
        case .library: .item(.library)
        case .yourLibrary: .item(.yourLibrary)
        case .recentlyDeleted: .item(.recentlyDeleted)
        case .curator: .item(.paletteEditor)
        case .collections: .item(.collectionsEditor)
        case .palette(let id): recent.contains(id) ? .recent(id) : .item(.yourLibrary)
        case .wallpapers, .wallpaper: .item(.wallpapers)
        }
    }
}

/// The one filled entry in the sidebar or rail: an item, or a palette in Recent.
enum SidebarSelection: Hashable, Sendable {
    case item(SidebarItem)
    case recent(UUID)

    func isSelected(_ item: SidebarItem) -> Bool { self == .item(item) }
    func isSelected(recent id: UUID) -> Bool { self == .recent(id) }
}

/// What the sidebar lists: the recent palettes and the two counts.
@Observable @MainActor final class SidebarModel {
    private(set) var recent: [RecentPalette] = []
    private(set) var yourLibraryCount: Int?
    /// Recently deleted: deleted palettes plus deleted wallpapers (doc 10 5.3), nil until either is read.
    private(set) var recentlyDeletedCount: Int?
    private var deletedPalettes: Int?
    private var deletedWallpapers: Int?
    private(set) var libraryCount: Int?
    /// Saved wallpapers (doc 10 2).
    private(set) var wallpapersCount: Int?

    /// The newest palettes, at most as many as the design shows.
    nonisolated static func recent(from summaries: [PaletteSummary]) -> [RecentPalette] {
        summaries.sorted { $0.modified > $1.modified }.prefix(KMetrics.Shell.recentCount).map(RecentPalette.init)
    }

    func reload(from store: PaletteStore) async {
        let listing = await store.list()
        recent = Self.recent(from: listing.summaries)
        yourLibraryCount = listing.summaries.count
        deletedPalettes = await store.trash().count
        updateDeleted()
    }

    private func updateDeleted() {
        guard deletedPalettes != nil || deletedWallpapers != nil else { return }
        recentlyDeletedCount = (deletedPalettes ?? 0) + (deletedWallpapers ?? 0)
    }

    func update(libraryCount: Int?) { self.libraryCount = libraryCount }

    /// The Wallpapers count, and the wallpapers' share of Recently deleted.
    func reload(wallpapers store: WallpaperStore) async {
        wallpapersCount = await store.count()
        deletedWallpapers = await store.trash().count
        updateDeleted()
    }

    func open(_ palette: RecentPalette, in session: PaletteSession) {
        session.destination = .palette(palette.id)
    }
}

/// Audit 4, A41: the language every date, relative time and size is written in: English, as the app's copy, whatever
/// the Mac's language (doc 06; the app is in English only for now). Machine dates (file names, headers) use POSIX.
enum AppLocale {
    static let text = Locale(identifier: "en_GB")

    /// "2 minutes ago", "yesterday".
    static func relative(_ date: Date, now: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = text
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: now)
    }
}
