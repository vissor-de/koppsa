import Foundation
import KoppsaEngine
import KoppsaTopic
import KoppsaTokens

/// How a palette came from a topic (doc 03, 12): enough to rebuild the proposal set exactly.
public struct TopicProvenance: Sendable, Hashable, Codable {
    public var text: String
    /// The matched vocabulary and industry IDs, in text order.
    public var matched: [String]
    public var targets: TopicTargets
    public var lens: LensMode
    public var seed: UInt64

    public init(text: String, matched: [String], targets: TopicTargets, lens: LensMode, seed: UInt64) {
        self.text = text
        self.matched = matched
        self.targets = targets
        self.lens = lens
        self.seed = seed
    }
}

/// One saved palette, Palettes/<id>/palette.json (doc 08, 5.1).
/// A saved version (doc 07: ⌘S saves a named version into history): a name on one history record, and when it was
/// saved. Saving one adds no history record.
public struct SavedVersion: Sendable, Hashable, Codable {
    public let recordID: UUID
    public var name: String
    public let date: Date

    public init(recordID: UUID, name: String, date: Date) {
        self.recordID = recordID
        self.name = name
        self.date = date
    }
}

public struct PaletteDocument: Sendable, Hashable, Codable {
    public static let currentSchema = 1
    public static let tagLength = 1...32

    public var schema: Int
    public let id: UUID
    public var name: String
    public let created: Date
    public var modified: Date
    /// The palette with its own dial state (`palette.dials`), the only copy of the dials.
    public var palette: Palette
    public var roles: RoleMap
    public var tokens: TokenSystem
    public var topic: TopicProvenance?
    public var tags: [String]
    /// The library palette ID it was copied from, if any.
    public var libraryOrigin: String?
    /// The history record whose state the palette shows now (history.jsonl).
    public var historyCursor: UUID?
    /// Export presets saved with the palette (doc 05, 9).
    public var presets: [ExportPreset]
    /// The preset Export again reruns.
    public var lastPresetID: UUID?
    /// Branch names (build step H10): head record ID in history.jsonl to the name. The history file stores none;
    /// written only when there are some, as an object keyed by the ID's string.
    public var branchNames: [UUID: String]
    /// The head of the branch made main (Make main, Group 7A); nil keeps the history's own main line (the older
    /// children). Written only when set.
    public var mainHead: UUID?
    /// Saved versions (build step H17), oldest first. Written only when there are some.
    public var versions: [SavedVersion]

    public init(schema: Int = PaletteDocument.currentSchema, id: UUID, name: String, created: Date, modified: Date,
                palette: Palette, roles: RoleMap, tokens: TokenSystem, topic: TopicProvenance?,
                tags: [String] = [], libraryOrigin: String?, historyCursor: UUID? = nil,
                presets: [ExportPreset] = [], lastPresetID: UUID? = nil, branchNames: [UUID: String] = [:],
                mainHead: UUID? = nil, versions: [SavedVersion] = []) {
        self.schema = schema
        self.id = id
        self.name = name
        self.created = created
        self.modified = modified
        self.palette = palette
        self.roles = roles
        self.tokens = tokens
        self.topic = topic
        self.tags = tags
        self.libraryOrigin = libraryOrigin
        self.historyCursor = historyCursor
        self.presets = presets
        self.lastPresetID = lastPresetID
        self.branchNames = branchNames
        self.mainHead = mainHead
        self.versions = versions
    }

    enum CodingKeys: String, CodingKey {
        case schema, id, name, created, modified, palette, roles, tokens, topic, tags, libraryOrigin, historyCursor
        case presets, lastPresetID, branchNames, mainHead, versions
    }

    /// Reads schema 1. A higher schema throws `StoreError.newerSchema` before anything else is read.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let schema = try c.decode(Int.self, forKey: .schema)
        try Self.check(schema: schema)
        self.schema = schema
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        created = try c.decode(Date.self, forKey: .created)
        modified = try c.decode(Date.self, forKey: .modified)
        palette = try c.decode(Palette.self, forKey: .palette)
        roles = try c.decode(RoleMap.self, forKey: .roles)
        tokens = try c.decode(TokenSystem.self, forKey: .tokens)
        topic = try c.decodeIfPresent(TopicProvenance.self, forKey: .topic)
        tags = try c.decode([String].self, forKey: .tags)
        libraryOrigin = try c.decodeIfPresent(String.self, forKey: .libraryOrigin)
        historyCursor = try c.decodeIfPresent(UUID.self, forKey: .historyCursor)
        presets = try c.decodeIfPresent([ExportPreset].self, forKey: .presets) ?? []
        lastPresetID = try c.decodeIfPresent(UUID.self, forKey: .lastPresetID)
        let names = try c.decodeIfPresent([String: String].self, forKey: .branchNames) ?? [:]
        // Keys that differ only in case read as the same UUID: the first one wins instead of trapping.
        branchNames = Dictionary(names.sorted { $0.key < $1.key }.compactMap { k, v in UUID(uuidString: k).map { ($0, v) } },
                                 uniquingKeysWith: { a, _ in a })
        mainHead = try c.decodeIfPresent(UUID.self, forKey: .mainHead)
        versions = try c.decodeIfPresent([SavedVersion].self, forKey: .versions) ?? []
    }

    /// Writes `presets`, `branchNames` and `versions` only when there are some, so documents without them keep their bytes.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schema, forKey: .schema)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(created, forKey: .created)
        try c.encode(modified, forKey: .modified)
        try c.encode(palette, forKey: .palette)
        try c.encode(roles, forKey: .roles)
        try c.encode(tokens, forKey: .tokens)
        try c.encodeIfPresent(topic, forKey: .topic)
        try c.encode(tags, forKey: .tags)
        try c.encodeIfPresent(libraryOrigin, forKey: .libraryOrigin)
        try c.encodeIfPresent(historyCursor, forKey: .historyCursor)
        if !presets.isEmpty { try c.encode(presets, forKey: .presets) }
        try c.encodeIfPresent(lastPresetID, forKey: .lastPresetID)
        if !branchNames.isEmpty {
            // Safe: distinct UUIDs have distinct uuidStrings.
            try c.encode(Dictionary(uniqueKeysWithValues: branchNames.map { ($0.key.uuidString, $0.value) }), forKey: .branchNames)
        }
        try c.encodeIfPresent(mainHead, forKey: .mainHead)
        if !versions.isEmpty { try c.encode(versions, forKey: .versions) }
    }

    static func check(schema: Int) throws {
        if schema > currentSchema { throw StoreError.newerSchema(found: schema) }
        if schema < 1 { throw StoreError.unsupportedSchema(found: schema) }
    }

    /// The JSON of palette.json: pretty-printed, sorted keys, ISO 8601 dates in UTC with whole seconds.
    public func encoded() throws -> Data { try PaletteStore.encoder.encode(self) }

    public static func decode(from data: Data) throws -> PaletteDocument {
        try PaletteStore.decoder.decode(PaletteDocument.self, from: data)
    }

    /// Trimmed, lowercased, duplicates removed, order kept; each tag 1 to 32 characters.
    public static func normalisedTags(_ tags: [String]) throws -> [String] {
        var seen = Set<String>(), out = [String]()
        for raw in tags {
            let tag = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard tagLength.contains(tag.count) else { throw StoreError.invalidTag(raw) }
            if seen.insert(tag).inserted { out.append(tag) }
        }
        return out
    }
}
