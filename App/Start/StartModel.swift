import Foundation
import KoppsaLibrary
import KoppsaStore
import Observation

/// A library palette on Start.
struct StartPalette: Identifiable, Hashable, Sendable {
    let libraryID: String
    let name: String
    let hex: [String]
    /// The words under the name: the palette's first two mood tags.
    let detail: String

    var id: String { libraryID }
}

/// The five doors on Start (screens 01, 02), with their ⌥⌘ keys (doc 07 section 7.1).
enum StartDoor: String, CaseIterable, Hashable, Sendable {
    case topic, library, image, seed, harmony

    var destination: Destination {
        switch self {
        case .topic: .topic
        case .library: .library
        case .image: .image
        case .seed: .seed
        case .harmony: .harmony
        }
    }

    var key: String {
        switch self {
        case .topic: "T"
        case .library: "L"
        case .image: "I"
        case .seed: "S"
        case .harmony: "R"
        }
    }

    var title: String {
        switch self {
        case .topic: "Topic"
        case .library: "Library"
        case .image: "Image"
        case .seed: "Seed colour"
        case .harmony: "Harmony"
        }
    }

    var icon: TablerIcon {
        switch self {
        case .topic: .message
        case .library: .books
        case .image: .photo
        case .seed: .droplet
        case .harmony: .circles
        }
    }

    /// The line under the title. Library's count comes from the catalog.
    func line(libraryCount: Int?) -> String {
        switch self {
        case .topic: "Describe the work, get eight directions"
        case .library: libraryCount.map { "\($0) curated palettes by mood and place" } ?? "Curated palettes by mood and place"
        case .image: "Drop a reference, catch its tones"
        case .seed: "Start from the one colour you have"
        case .harmony: "Turn the wheel, build the structure"
        }
    }
}

/// What Start shows: first launch or normal, the starting points and the palettes to continue.
@Observable @MainActor final class StartModel {
    /// doc 04 section 5.2.
    nonisolated static let startingPointsCollection = "starting-points"
    /// The example topic on first launch (doc 07 section 4) and the words the Topic door shows for it (screen 01).
    static let exampleTopic = "mount fuji at dawn"
    static let exampleWords = ["dawn", "fuji", "snow"]

    /// Audit 1, S31: the topic field's text as typed, kept with the window across doors.
    var topicDraft = ""
    private(set) var loaded = false
    private(set) var isFirstLaunch = false
    /// In collection order, as many as first launch draws.
    private(set) var startingPoints: [StartPalette] = []
    /// Newest first, as many as drawn.
    private(set) var recent: [RecentPalette] = []

    /// First launch while the store is empty and no palette has been created yet.
    nonisolated static func isFirstLaunch(paletteCount: Int, defaults: UserDefaults) -> Bool {
        paletteCount == 0 && !defaults.bool(forKey: PaletteFactory.createdFirstPaletteKey)
    }

    nonisolated static func startingPoints(in catalog: LibraryCatalog, count: Int) -> [StartPalette] {
        guard let collection = catalog.editorialCollections().first(where: { $0.id == startingPointsCollection }) else {
            return []
        }
        return collection.palettes.compactMap { id in
            catalog.entry(id: id).map { entry in
                StartPalette(libraryID: id, name: entry.file.name, hex: entry.srgbHex,
                             detail: entry.file.tags.mood.prefix(2).joined(separator: ", "))
            }
        }
        .prefix(count).map { $0 }
    }

    func reload(store: PaletteStore?, catalog: LibraryCatalog?, defaults: UserDefaults) async {
        let summaries = await store?.list().summaries ?? []
        isFirstLaunch = Self.isFirstLaunch(paletteCount: summaries.count, defaults: defaults)
        recent = summaries.sorted { $0.modified > $1.modified }.prefix(KMetrics.Start.continueCount).map(RecentPalette.init)
        startingPoints = catalog.map { Self.startingPoints(in: $0, count: KMetrics.Start.firstLaunchStartingPoints) } ?? []
        loaded = true
    }

    /// Generate: the Topic door with the text, or the empty Topic door when there is none.
    static func generate(_ text: String, in session: PaletteSession) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        session.pendingTopicText = trimmed.isEmpty ? nil : trimmed
        session.destination = .topic
    }

    /// Generate (or Return) from the field: the typed topic goes to the Topic door and the field empties, as it did
    /// when the field's text lived in the view.
    func generateDraft(in session: PaletteSession) {
        Self.generate(topicDraft, in: session)
        topicDraft = ""
    }

    /// Return in the topic field does what Generate does.
    static func submit(_ text: String, in session: PaletteSession) { generate(text, in: session) }
}

extension RecentPalette {
    /// The age under a Continue card (screen 02): "now" within the hour (as the sidebar), "2 h ago" earlier the same
    /// day, "yesterday", the weekday within the last six days, then the day and short month.
    static func continueAge(of date: Date, now: Date, calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 3600 { return "now" }
        if calendar.isDate(date, inSameDayAs: now) { return "\(Int(seconds / 3600)) h ago" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: now)).day ?? 0
        let locale = AppLocale.text
        if days == 1 { return "yesterday" }
        if days < 7 {
            return date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar,
                                                   timeZone: calendar.timeZone).weekday(.wide))
        }
        return date.formatted(Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar,
                                               timeZone: calendar.timeZone).day(.defaultDigits).month(.abbreviated))
    }
}
