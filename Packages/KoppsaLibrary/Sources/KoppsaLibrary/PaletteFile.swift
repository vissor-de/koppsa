import Foundation
import KoppsaColor
import KoppsaEngine

/// One library palette file, `library/palettes/kp-NNNN.json` (doc 04, 3). Derived values are never stored.
public struct PaletteFile: Sendable, Hashable, Codable {
    public var schema: Int
    public var id: String
    public var name: String
    public var tones: [FileTone]
    public var tags: FileTags
    public var lens: [String: LensValue]
    public var source: FileSource
    public var curator: String
    public var added: String
    public var revision: Int

    public init(schema: Int = 1, id: String, name: String, tones: [FileTone], tags: FileTags, lens: [String: LensValue],
                source: FileSource, curator: String, added: String, revision: Int) {
        self.schema = schema
        self.id = id
        self.name = name
        self.tones = tones
        self.tags = tags
        self.lens = lens
        self.source = source
        self.curator = curator
        self.added = added
        self.revision = revision
    }
}

public struct FileTone: Sendable, Hashable, Codable {
    /// `[L, C, h]`.
    public var oklch: [Double]
    public var weight: Double
    public var accent: Bool?

    public init(oklch: [Double], weight: Double, accent: Bool? = nil) {
        self.oklch = oklch
        self.weight = weight
        self.accent = accent
    }
}

/// Every facet key must be present (empty arrays allowed); decoding fails when one is missing.
public struct FileTags: Sendable, Hashable, Codable {
    public var mood, light, season, material, place, era, audience, industry: [String]

    public init(mood: [String] = [], light: [String] = [], season: [String] = [], material: [String] = [],
                place: [String] = [], era: [String] = [], audience: [String] = [], industry: [String] = []) {
        self.mood = mood
        self.light = light
        self.season = season
        self.material = material
        self.place = place
        self.era = era
        self.audience = audience
        self.industry = industry
    }

    /// Facets in file order (doc 04, 3), with their values.
    public var facets: [(name: String, values: [String])] {
        [("mood", mood), ("light", light), ("season", season), ("material", material), ("place", place), ("era", era),
         ("audience", audience), ("industry", industry)]
    }
}

public enum LensValue: String, Sendable, Hashable, Codable {
    case fit
    case standOut = "stand-out"
}

public struct FileSource: Sendable, Hashable, Codable {
    public var kind: SourceKind
    public var note: String

    public init(kind: SourceKind, note: String) {
        self.kind = kind
        self.note = note
    }
}

public enum SourceKind: String, Sendable, Hashable, Codable {
    case original, reference, historical
}

// MARK: - Reading and migration

public enum PaletteFileError: Error, Sendable, Hashable, CustomStringConvertible {
    case unsupportedSchema(Int)

    public var description: String {
        switch self {
        case .unsupportedSchema(let n): "schema \(n) is not supported (only schema 1 exists)"
        }
    }
}

extension PaletteFile {
    public static let currentSchema = 1

    /// Reads a palette file of any known schema version. Only schema 1 exists; any other number throws.
    public static func migrate(_ json: Data) throws -> PaletteFile {
        struct Header: Decodable { let schema: Int }
        let header = try JSONDecoder().decode(Header.self, from: json)
        guard header.schema == currentSchema else { throw PaletteFileError.unsupportedSchema(header.schema) }
        return try JSONDecoder().decode(PaletteFile.self, from: json)
    }
}

extension PaletteFile {
    /// Lens entries in industry-tag order, then any other keys sorted: the file layout's order, also used wherever
    /// the lens must be stored without a dictionary.
    public var orderedLens: [(industry: String, value: LensValue)] {
        let keys = tags.industry.filter { lens[$0] != nil } + lens.keys.filter { !tags.industry.contains($0) }.sorted()
        // Safe: keys are lens's own keys.
        return keys.map { ($0, lens[$0]!) }
    }
}

// MARK: - Engine palette

extension PaletteFile {
    /// The engine palette: source `.library`, origin `.library` on every tone, IDs derived from the palette id so
    /// the same file always gives the same palette. Throws when the tone count is outside the engine's range.
    public func palette() throws -> Palette {
        let tones = self.tones.enumerated().map { i, t in
            Tone(id: DerivedUUID.make(id, index: UInt64(i + 1)),
                 color: OKLCH(L: t.oklch.count > 0 ? t.oklch[0] : 0, C: t.oklch.count > 1 ? t.oklch[1] : 0,
                              h: t.oklch.count > 2 ? t.oklch[2] : 0),
                 weight: t.weight, origin: .library(paletteID: id))
        }
        return try Palette(id: DerivedUUID.make(id, index: 0), name: name, tones: tones, source: .library(paletteID: id))
    }
}

/// FNV-1a over the id's UTF-8 bytes and an index, then two SplitMix64 outputs as the UUID's 16 bytes.
enum DerivedUUID {
    static func make(_ id: String, index: UInt64) -> UUID {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        func mix(_ byte: UInt8) {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        for b in id.utf8 { mix(b) }
        for i in 0..<8 { mix(UInt8(truncatingIfNeeded: index >> (8 * UInt64(i)))) }
        var rng = SplitMix64(seed: hash)
        let a = rng.next(), b = rng.next()
        func byte(_ v: UInt64, _ i: Int) -> UInt8 { UInt8(truncatingIfNeeded: v >> (8 * UInt64(i))) }
        return UUID(uuid: (
            byte(a, 0), byte(a, 1), byte(a, 2), byte(a, 3), byte(a, 4), byte(a, 5), byte(a, 6), byte(a, 7),
            byte(b, 0), byte(b, 1), byte(b, 2), byte(b, 3), byte(b, 4), byte(b, 5), byte(b, 6), byte(b, 7)
        ))
    }
}

// MARK: - Writing

/// Writes palette files in the fixed layout of doc 04, 3: key order as in the example, 2-space indent,
/// oklch with 4, 4 and 2 decimals, weights with 2, numbers never localised, LF line endings, trailing newline.
public enum PaletteFileWriter {
    public static func encode(_ file: PaletteFile) -> Data {
        var lines = [String]()
        lines.append("{")
        lines.append("  \"schema\": \(file.schema),")
        lines.append("  \"id\": \(string(file.id)),")
        lines.append("  \"name\": \(string(file.name)),")
        lines.append("  \"tones\": [")
        for (i, t) in file.tones.enumerated() {
            let decimals = [4, 4, 2]
            let values = t.oklch.enumerated().map { number($0.element, decimals: $0.offset < 3 ? decimals[$0.offset] : 4) }
            var line = "    { \"oklch\": [\(values.joined(separator: ", "))], \"weight\": \(number(t.weight, decimals: 2))"
            if let accent = t.accent { line += ", \"accent\": \(accent)" }
            line += " }" + (i < file.tones.count - 1 ? "," : "")
            lines.append(line)
        }
        lines.append("  ],")
        lines.append("  \"tags\": {")
        let facets = file.tags.facets
        for (i, f) in facets.enumerated() {
            lines.append("    \(string(f.name)): [\(f.values.map(string).joined(separator: ", "))]" + (i < facets.count - 1 ? "," : ""))
        }
        lines.append("  },")
        let lens = file.orderedLens.map { "\(string($0.industry)): \(string($0.value.rawValue))" }
        lines.append(lens.isEmpty ? "  \"lens\": {}," : "  \"lens\": { \(lens.joined(separator: ", ")) },")
        lines.append("  \"source\": { \"kind\": \(string(file.source.kind.rawValue)), \"note\": \(string(file.source.note)) },")
        lines.append("  \"curator\": \(string(file.curator)),")
        lines.append("  \"added\": \(string(file.added)),")
        lines.append("  \"revision\": \(file.revision)")
        lines.append("}")
        return Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    /// Fixed-point decimal from integer arithmetic, so no locale or formatter is involved.
    static func number(_ value: Double, decimals: Int) -> String {
        var scale: Int64 = 1
        for _ in 0..<decimals { scale *= 10 }
        let scaled = Int64((abs(value) * Double(scale)).rounded())
        let whole = scaled / scale, fraction = scaled % scale
        var digits = String(fraction)
        while digits.count < decimals { digits = "0" + digits }
        let sign = value < 0 && scaled != 0 ? "-" : ""
        return decimals == 0 ? "\(sign)\(whole)" : "\(sign)\(whole).\(digits)"
    }

    /// A JSON string literal.
    static func string(_ s: String) -> String {
        var out = "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}

/// `library/collections.json` in a stable layout (doc 04 5.2): 2-space indent, keys in the doc's order, each
/// palettes list on one line, LF line ends and a trailing newline.
public enum CollectionsWriter {
    public static func encode(_ collections: [Collection]) -> Data {
        guard !collections.isEmpty else { return Data("[]\n".utf8) }
        typealias W = PaletteFileWriter
        var lines = ["["]
        for (i, c) in collections.enumerated() {
            lines.append("  {")
            lines.append("    \"id\": \(W.string(c.id)),")
            lines.append("    \"title\": \(W.string(c.title)),")
            lines.append("    \"description\": \(W.string(c.description)),")
            lines.append("    \"palettes\": [\(c.palettes.map(W.string).joined(separator: ", "))],")
            lines.append("    \"cover\": \(W.string(c.cover))")
            lines.append("  }" + (i < collections.count - 1 ? "," : ""))
        }
        lines.append("]")
        return Data((lines.joined(separator: "\n") + "\n").utf8)
    }
}
