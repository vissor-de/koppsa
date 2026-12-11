import Foundation
import KoppsaTokens

/// An export format, always in this order (doc 05, 8).
public enum ExportFormat: String, Sendable, Hashable, Codable, CaseIterable {
    case css, tailwind, dtcg, markdown

    /// In `allCases` order, without duplicates.
    public static func normalised(_ formats: [ExportFormat]) -> [ExportFormat] {
        let set = Set(formats)
        return allCases.filter { set.contains($0) }
    }
}

/// A file Koppsa wrote, by name, with the SHA-256 (lowercase hex) of its bytes.
public struct WrittenFile: Sendable, Hashable, Codable {
    public let name: String
    public let sha256: String

    public init(name: String, sha256: String) {
        self.name = name
        self.sha256 = sha256
    }
}

/// Formats, options per format and the destination folder, saved with the palette (doc 05, 9).
public struct ExportPreset: Sendable, Hashable, Codable, Identifiable {
    public static let nameLength = 1...40

    public let id: UUID
    public var name: String
    /// Kept in `ExportFormat` order, without duplicates.
    public var formats: [ExportFormat] {
        didSet { if formats != ExportFormat.normalised(formats) { formats = ExportFormat.normalised(formats) } }
    }
    public var css: CSSOptions
    public var tailwind: TailwindOptions
    public var dtcg: DTCGOptions
    public var markdown: MarkdownOptions
    /// Hex, oklch or both, for every format (doc 05, 8). Written only when not `.both`, so older presets read the same.
    public var colorFormat: ColorFormat = .both
    /// A security-scoped bookmark to the destination folder.
    public var destinationBookmark: Data?
    /// The folder's path, for display only.
    public var destinationPath: String?
    /// Sorted by name.
    public var lastWritten: [WrittenFile]
    public var lastExport: Date?
    /// "Don't ask again for files Koppsa wrote" (screen 22, E83): a file there with Koppsa's header is replaced
    /// without the overwrite check. Files without the header are still asked about. Written only when on.
    public var replacesKoppsaFiles = false

    public init(id: UUID, name: String, formats: [ExportFormat], css: CSSOptions = CSSOptions(),
                tailwind: TailwindOptions = TailwindOptions(), dtcg: DTCGOptions = DTCGOptions(),
                markdown: MarkdownOptions = MarkdownOptions(), destinationBookmark: Data? = nil,
                destinationPath: String? = nil, lastWritten: [WrittenFile] = [], lastExport: Date? = nil) {
        self.id = id
        self.name = name
        self.formats = ExportFormat.normalised(formats)
        self.css = css
        self.tailwind = tailwind
        self.dtcg = dtcg
        self.markdown = markdown
        self.destinationBookmark = destinationBookmark
        self.destinationPath = destinationPath
        self.lastWritten = lastWritten.sorted { $0.name < $1.name }
        self.lastExport = lastExport
    }

    enum CodingKeys: String, CodingKey {
        case id, name, formats, css, tailwind, dtcg, markdown, colorFormat, destinationBookmark, destinationPath, lastWritten,
             lastExport, replacesKoppsaFiles
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        formats = ExportFormat.normalised(try c.decode([ExportFormat].self, forKey: .formats))
        css = try c.decode(CSSOptions.self, forKey: .css)
        tailwind = try c.decode(TailwindOptions.self, forKey: .tailwind)
        dtcg = try c.decode(DTCGOptions.self, forKey: .dtcg)
        markdown = try c.decode(MarkdownOptions.self, forKey: .markdown)
        colorFormat = try c.decodeIfPresent(ColorFormat.self, forKey: .colorFormat) ?? .both
        destinationBookmark = try c.decodeIfPresent(Data.self, forKey: .destinationBookmark)
        destinationPath = try c.decodeIfPresent(String.self, forKey: .destinationPath)
        lastWritten = try c.decode([WrittenFile].self, forKey: .lastWritten)
        lastExport = try c.decodeIfPresent(Date.self, forKey: .lastExport)
        replacesKoppsaFiles = try c.decodeIfPresent(Bool.self, forKey: .replacesKoppsaFiles) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(formats, forKey: .formats)
        try c.encode(css, forKey: .css)
        try c.encode(tailwind, forKey: .tailwind)
        try c.encode(dtcg, forKey: .dtcg)
        try c.encode(markdown, forKey: .markdown)
        if colorFormat != .both { try c.encode(colorFormat, forKey: .colorFormat) }
        try c.encodeIfPresent(destinationBookmark, forKey: .destinationBookmark)
        try c.encodeIfPresent(destinationPath, forKey: .destinationPath)
        try c.encode(lastWritten, forKey: .lastWritten)
        try c.encodeIfPresent(lastExport, forKey: .lastExport)
        if replacesKoppsaFiles { try c.encode(true, forKey: .replacesKoppsaFiles) }
    }
}

public enum ExportError: Error, Sendable, Hashable, Codable, CustomStringConvertible {
    /// The destination bookmark is missing or cannot be resolved, or the folder no longer exists: ask for a folder.
    case destinationMissing
    /// A file in the destination changed between the plan and the write; nothing was written.
    case changedSincePlan
    /// A conflict in the plan has no resolution; nothing was written.
    case missingResolution(String)
    case presetNotFound(UUID)
    /// Export again needs a preset that was used before.
    case noLastPreset

    public var message: String {
        switch self {
        case .destinationMissing: "The export folder can no longer be found. Choose it again."
        case .changedSincePlan: "Files in the export folder changed in the meantime. Nothing was written; export again."
        case .missingResolution(let name): "Choose what to do with \(name)."
        case .presetNotFound: "That export preset no longer exists."
        case .noLastPreset: "Export once before exporting again."
        }
    }

    public var description: String { message }
}

/// Makes and resolves destination bookmarks; tests inject their own.
public protocol BookmarkResolver: Sendable {
    func makeBookmark(for url: URL) throws -> Data
    func resolve(_ data: Data) throws -> (url: URL, isStale: Bool)
    /// Runs `body` with access to the folder. The default starts and always stops security-scoped access.
    func access<T>(_ url: URL, _ body: () throws -> T) rethrows -> T
}

extension BookmarkResolver {
    public func access<T>(_ url: URL, _ body: () throws -> T) rethrows -> T {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        return try body()
    }
}

/// App-scoped security-scoped bookmarks (the sandbox's files.bookmarks.app-scope entitlement).
public struct SecurityScopedBookmarks: BookmarkResolver, Hashable {
    public init() {}

    public func makeBookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    public func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        var stale = false
        let url = try URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
                          bookmarkDataIsStale: &stale)
        return (url, stale)
    }

    public func access<T>(_ url: URL, _ body: () throws -> T) rethrows -> T {
        let started = url.startAccessingSecurityScopedResource()
        defer { if started { url.stopAccessingSecurityScopedResource() } }
        return try body()
    }
}
