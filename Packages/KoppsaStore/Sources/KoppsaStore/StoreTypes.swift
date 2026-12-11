import Foundation

/// Where the store takes the time from; tests pass a fixed clock.
public protocol StoreClock: Sendable {
    func now() -> Date
}

/// Where new palette and collection IDs come from; tests pass a sequence.
public protocol IDSource: Sendable {
    func newID() -> UUID
}

public struct SystemClock: StoreClock, Sendable, Hashable, Codable {
    public init() {}
    public func now() -> Date { Date() }
}

public struct RandomIDs: IDSource, Sendable, Hashable, Codable {
    public init() {}
    public func newID() -> UUID { UUID() }
}

public enum StoreError: Error, Sendable, Hashable, Codable, CustomStringConvertible {
    /// The file was written by a newer Koppsa; it is never read or written by this version.
    case newerSchema(found: Int)
    case unsupportedSchema(found: Int)
    case notFound(UUID)
    case notInTrash(UUID)
    case alreadyExists(UUID)
    /// A file that cannot be read; the reason says which and why.
    case unreadable(String)
    case writeFailed(String)
    /// Audit 1, S22: macOS refused the write (no permission, a read-only volume, a locked file), kept apart from
    /// other failures so the app can show its "can't write here" screen.
    case writeDenied(String)
    case invalidCollectionName(String)
    /// A palette name needs 1 to 40 characters after trimming (Your library, screen 61).
    case invalidPaletteName(String)
    case duplicateCollectionName(String)
    case collectionNotFound(UUID)
    case invalidOrder(UUID)
    case invalidCollectionOrder
    case invalidTag(String)
    case imageEncodingFailed
    /// A new history needs its starting state.
    case historyStartMissing
    case unknownHistoryRecord(UUID)
    case duplicateHistoryRecord(UUID)
    /// A preset name needs 1 to 40 characters after trimming.
    case invalidPresetName(String)
    /// Preset names are unique per palette, ignoring case.
    case duplicatePresetName(String)

    public var message: String {
        switch self {
        case .newerSchema(let found): "This file was saved by a newer version of Koppsa (schema \(found))."
        case .unsupportedSchema(let found): "This file has an unknown schema (\(found))."
        case .notFound(let id): "No palette with ID \(id.uuidString)."
        case .notInTrash(let id): "Palette \(id.uuidString) is not in Recently deleted."
        case .alreadyExists(let id): "A palette with ID \(id.uuidString) already exists."
        case .unreadable(let reason): reason
        // Audit 4, A40: "couldn’t" and "can’t", as the app's other failures.
        case .writeFailed(let reason): "The file couldn’t be saved: \(reason)"
        case .writeDenied(let reason): "The file couldn’t be saved here: \(reason)"
        case .invalidCollectionName: "A collection name needs 1 to 40 characters."
        case .invalidPaletteName: "A palette name needs 1 to 40 characters."
        case .duplicateCollectionName(let name): "There is already a collection named \u{201C}\(name)\u{201D}."
        case .collectionNotFound: "That collection no longer exists."
        case .invalidOrder: "The new order must contain exactly the palettes of the collection."
        case .invalidCollectionOrder: "The new order must contain exactly the projects."
        case .invalidTag(let tag): "A tag needs 1 to 32 characters: \u{201C}\(tag)\u{201D}."
        case .imageEncodingFailed: "The thumbnail couldn’t be written."
        case .historyStartMissing: "A new history needs the starting state of the palette."
        case .unknownHistoryRecord(let id): "There is no history record \(id.uuidString)."
        case .duplicateHistoryRecord(let id): "History record \(id.uuidString) already exists."
        case .invalidPresetName: "A preset name needs 1 to 40 characters."
        case .duplicatePresetName(let name): "This palette already has a preset named \u{201C}\(name)\u{201D}."
        }
    }

    public var description: String { message }
}

/// One palette in the listing (doc 06, 4.10).
public struct PaletteSummary: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public let name: String
    public let modified: Date
    /// "#RRGGBB" per tone in sRGB, of the displayed tones (dials applied).
    public let hex: [String]
    public let tags: [String]
    public let libraryOrigin: String?
    /// The newest export of any of its presets, nil when it was never exported.
    public let lastExport: Date?

    public init(id: UUID, name: String, modified: Date, hex: [String], tags: [String], libraryOrigin: String?,
                lastExport: Date? = nil) {
        self.id = id
        self.name = name
        self.modified = modified
        self.hex = hex
        self.tags = tags
        self.libraryOrigin = libraryOrigin
        self.lastExport = lastExport
    }
}

/// A folder in Palettes that could not be read. It is never deleted or overwritten.
public struct UnreadableEntry: Sendable, Hashable, Codable {
    /// Set when the folder name is a palette ID.
    public let id: UUID?
    /// The folder name.
    public let name: String
    public let reason: String

    public init(id: UUID?, name: String, reason: String) {
        self.id = id
        self.name = name
        self.reason = reason
    }
}

public struct StoreListing: Sendable, Hashable, Codable {
    /// Newest modified first.
    public let summaries: [PaletteSummary]
    public let unreadable: [UnreadableEntry]

    public init(summaries: [PaletteSummary], unreadable: [UnreadableEntry]) {
        self.summaries = summaries
        self.unreadable = unreadable
    }
}

/// A palette in Recently deleted.
public struct TrashEntry: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public let deletedAt: Date
    /// 30 minus whole days since deletion, never below 0.
    public let daysLeft: Int
    /// Nil when palette.json cannot be read.
    public let summary: PaletteSummary?

    public init(id: UUID, deletedAt: Date, daysLeft: Int, summary: PaletteSummary?) {
        self.id = id
        self.deletedAt = deletedAt
        self.daysLeft = daysLeft
        self.summary = summary
    }
}

/// Trash/<id>/deleted.json.
struct DeletedMarker: Sendable, Hashable, Codable {
    var schema: Int
    var deletedAt: Date
}

public struct UserCollection: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public var name: String
    public var paletteIDs: [UUID]
    public let created: Date

    public init(id: UUID, name: String, paletteIDs: [UUID], created: Date) {
        self.id = id
        self.name = name
        self.paletteIDs = paletteIDs
        self.created = created
    }
}

/// Collections.json.
public struct CollectionsFile: Sendable, Hashable, Codable {
    public static let currentSchema = 1
    public var schema: Int
    public var collections: [UserCollection]

    public init(schema: Int = CollectionsFile.currentSchema, collections: [UserCollection]) {
        self.schema = schema
        self.collections = collections
    }
}

extension StoreError {
    /// A write's failure as the store reports it: a StoreError as it is; a refusal by macOS (permission, a
    /// read-only volume, a locked file) as `writeDenied`; anything else as `writeFailed` (audit 1, S22).
    static func writing(_ error: Error) -> StoreError {
        if let e = error as? StoreError { return e }
        return isDenied(error) ? .writeDenied(error.localizedDescription) : .writeFailed(error.localizedDescription)
    }

    static func isDenied(_ error: Error) -> Bool {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain,
           [NSFileWriteNoPermissionError, NSFileWriteVolumeReadOnlyError, NSFileReadNoPermissionError].contains(e.code) {
            return true
        }
        if e.domain == NSPOSIXErrorDomain, [Int(EACCES), Int(EPERM), Int(EROFS)].contains(e.code) { return true }
        if let underlying = e.userInfo[NSUnderlyingErrorKey] as? Error { return isDenied(underlying) }
        return false
    }
}
