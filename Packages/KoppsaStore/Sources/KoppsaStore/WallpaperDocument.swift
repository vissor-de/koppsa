import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaWallpaper

/// What a wallpaper is rendered at (doc 10 5; K4b): a display of this Mac, every display (one image each), a common
/// size, or a custom size.
public enum WallpaperTarget: Sendable, Hashable, Codable {
    /// A display by its CoreGraphics id; when it is not connected, the main display stands in.
    case display(id: UInt32)
    case allDisplays
    /// A common size by its id (`WallpaperPreset.all`).
    case preset(name: String)
    case custom(width: Int, height: Int)

    /// The main display now.
    public static var mainDisplay: WallpaperTarget { .display(id: CGMainDisplayID()) }
}

/// The file format of an export.
public enum WallpaperFormat: String, Sendable, Hashable, Codable, CaseIterable {
    case png, heic, jpeg

    /// The file name's extension.
    public var fileExtension: String {
        switch self {
        case .png: "png"
        case .heic: "heic"
        case .jpeg: "jpg"
        }
    }

    public var title: String {
        switch self {
        case .png: "PNG"
        case .heic: "HEIC"
        case .jpeg: "JPEG"
        }
    }
}

/// The output settings (doc 10 5; screens 86 and 91). Not part of the picture: changing them is no history step.
public struct WallpaperOutput: Sendable, Hashable, Codable {
    public var target: WallpaperTarget
    public var format: WallpaperFormat
    /// "Show crop of other sizes": the other displays' crops drawn over the preview.
    public var showCrops: Bool

    public init(target: WallpaperTarget = .mainDisplay, format: WallpaperFormat = .png, showCrops: Bool = false) {
        self.target = target
        self.format = format
        self.showCrops = showCrops
    }

    enum CodingKeys: String, CodingKey { case target, format, showCrops }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        target = (try? c.decodeIfPresent(WallpaperTarget.self, forKey: .target)) ?? .mainDisplay
        format = (try? c.decodeIfPresent(WallpaperFormat.self, forKey: .format)) ?? .png
        showCrops = (try? c.decodeIfPresent(Bool.self, forKey: .showCrops)) ?? false
    }
}

/// Exports so far (doc 10 5.2): the folder, remembered as a security-scoped bookmark, and every file Koppsa wrote
/// for this wallpaper with its content hash, so a later export replaces only its own files.
public struct WallpaperExportRecord: Sendable, Hashable, Codable {
    public struct File: Sendable, Hashable, Codable {
        public var name: String
        /// SHA-256 of the file's bytes, lowercase hex.
        public var sha256: String
        public var date: Date

        public init(name: String, sha256: String, date: Date) {
            self.name = name
            self.sha256 = sha256
            self.date = date
        }
    }

    public var lastFolderBookmark: Data?
    /// The folder's path when it was chosen, to name it when it can no longer be reached.
    public var lastFolderPath: String?
    public var files: [File]

    public init(lastFolderBookmark: Data? = nil, lastFolderPath: String? = nil, files: [File] = []) {
        self.lastFolderBookmark = lastFolderBookmark
        self.lastFolderPath = lastFolderPath
        self.files = files
    }

    /// The newest export's date.
    public var lastDate: Date? { files.map(\.date).max() }

    enum CodingKeys: String, CodingKey { case lastFolderBookmark, lastFolderPath, files }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastFolderBookmark = try? c.decodeIfPresent(Data.self, forKey: .lastFolderBookmark)
        lastFolderPath = try? c.decodeIfPresent(String.self, forKey: .lastFolderPath)
        // Audit 1, S34: file by file, so one damaged entry loses only itself, not every file Koppsa wrote.
        var kept: [File] = []
        if var list = try? c.nestedUnkeyedContainer(forKey: .files) {
            while !list.isAtEnd {
                if let file = try? list.decode(File.self) { kept.append(file) } else { _ = try? list.decode(Skipped.self) }
            }
        }
        files = kept
    }

    /// Any JSON value, read past.
    private struct Skipped: Decodable { init(from decoder: any Decoder) throws {} }
}

/// The last Set as desktop (doc 10 5): when, and on which displays.
public struct WallpaperDesktopRecord: Sendable, Hashable, Codable {
    public var lastSet: Date?
    public var displays: [String]

    public init(lastSet: Date? = nil, displays: [String] = []) {
        self.lastSet = lastSet
        self.displays = displays
    }

    enum CodingKeys: String, CodingKey { case lastSet, displays }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastSet = try? c.decodeIfPresent(Date.self, forKey: .lastSet)
        displays = (try? c.decodeIfPresent([String].self, forKey: .displays)) ?? []
    }
}

/// A tone as the wallpaper last drew it (K5): kept with every save, so its colours are known even when the palette
/// is gone (doc 10 5.3).
public struct WallpaperResolvedTone: Sendable, Hashable, Codable {
    public var id: UUID
    public var name: String?
    public var lab: OKLab
    public var alpha: Double

    public init(id: UUID, name: String? = nil, lab: OKLab, alpha: Double = 1) {
        self.id = id
        self.name = name
        self.lab = lab
        self.alpha = alpha
    }

    /// The same tone as a frozen colour of the recipe.
    public var frozen: FrozenTone { FrozenTone(id: id, name: name, color: OKLCH(lab)) }
}

/// Why a wallpaper's colours were frozen for it (doc 10 5.3 and 5.4; K5), shown in its inspector.
public enum WallpaperPaletteNote: String, Sendable, Hashable, Codable {
    /// Its palette went to Recently deleted, or is gone and the last colours were known.
    case deleted
    /// Its palette is gone and its colours were not known: the first Starting point's tones stand in.
    case notFound

    public var text: String {
        switch self {
        case .deleted: "Palette deleted, colours kept"
        case .notFound: "Palette not found, colours replaced"
        }
    }
}

/// A wallpaper's file (K4b): the recipe, the output settings, the export record and the last Set as desktop; K5 adds
/// the history's cursor, the last resolved tones and the palette note. A file holding only a recipe (K3 to K4a)
/// reads as one with the defaults: the main display, PNG, no crops shown, no history yet.
public struct WallpaperDocument: Sendable, Hashable, Codable {
    /// Audit 1, S34: the file's schema. A file from a newer Koppsa is never read or written by this version, as
    /// palette.json is not. A version that adds a target, a format or a field whose loss matters raises it.
    public static let currentSchema = 1

    public var recipe: WallpaperRecipe
    public var output: WallpaperOutput
    public var export: WallpaperExportRecord
    public var desktop: WallpaperDesktopRecord
    /// The history record the wallpaper shows (`<id>.history.jsonl`); nil before its history starts.
    public var historyCursor: UUID?
    /// The tones the last save drew with.
    public var lastResolved: [WallpaperResolvedTone]?
    public var paletteNote: WallpaperPaletteNote?

    public init(recipe: WallpaperRecipe, output: WallpaperOutput = WallpaperOutput(),
                export: WallpaperExportRecord = WallpaperExportRecord(),
                desktop: WallpaperDesktopRecord = WallpaperDesktopRecord(), historyCursor: UUID? = nil,
                lastResolved: [WallpaperResolvedTone]? = nil, paletteNote: WallpaperPaletteNote? = nil) {
        self.recipe = recipe
        self.output = output
        self.export = export
        self.desktop = desktop
        self.historyCursor = historyCursor
        self.lastResolved = lastResolved
        self.paletteNote = paletteNote
    }

    enum CodingKeys: String, CodingKey {
        case schema, recipe, output, export, desktop, historyCursor, lastResolved, paletteNote
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard c.contains(.recipe) else {
            // A K3 to K4a file: the recipe itself.
            self.init(recipe: try WallpaperRecipe(from: decoder))
            return
        }
        // A document without a schema is from before it (schema 1). A file holding only a recipe has the recipe's
        // own schema at the top, read by the recipe.
        if let schema = try c.decodeIfPresent(Int.self, forKey: .schema), schema > Self.currentSchema {
            throw StoreError.newerSchema(found: schema)
        }
        self.init(recipe: try c.decode(WallpaperRecipe.self, forKey: .recipe),
                  output: (try? c.decodeIfPresent(WallpaperOutput.self, forKey: .output)) ?? WallpaperOutput(),
                  export: (try? c.decodeIfPresent(WallpaperExportRecord.self, forKey: .export)) ?? WallpaperExportRecord(),
                  desktop: (try? c.decodeIfPresent(WallpaperDesktopRecord.self, forKey: .desktop)) ?? WallpaperDesktopRecord(),
                  historyCursor: try? c.decodeIfPresent(UUID.self, forKey: .historyCursor),
                  lastResolved: try? c.decodeIfPresent([WallpaperResolvedTone].self, forKey: .lastResolved),
                  paletteNote: try? c.decodeIfPresent(WallpaperPaletteNote.self, forKey: .paletteNote))
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.currentSchema, forKey: .schema)
        try c.encode(recipe, forKey: .recipe)
        try c.encode(output, forKey: .output)
        try c.encode(export, forKey: .export)
        try c.encode(desktop, forKey: .desktop)
        try c.encodeIfPresent(historyCursor, forKey: .historyCursor)
        try c.encodeIfPresent(lastResolved, forKey: .lastResolved)
        try c.encodeIfPresent(paletteNote, forKey: .paletteNote)
    }

    /// The document schema a stored file declares, read without decoding the rest; nil when it has none, holds only
    /// a recipe (whose `schema` is the recipe's), or is not JSON.
    static func storedSchema(_ data: Data) -> Int? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any], json["recipe"] != nil else {
            return nil
        }
        return json["schema"] as? Int
    }

    public func validated() -> WallpaperDocument {
        var d = self
        d.recipe = recipe.validated()
        if case .custom(let w, let h) = output.target {
            let r = WallpaperSize.sideRange
            d.output.target = .custom(width: min(max(w, r.lowerBound), r.upperBound),
                                      height: min(max(h, r.lowerBound), r.upperBound))
        }
        return d
    }
}
