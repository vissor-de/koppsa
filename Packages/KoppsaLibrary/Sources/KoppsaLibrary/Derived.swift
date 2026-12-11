import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

/// One palette with everything the app derives from it, computed at build time and stored in `library.bin`
/// (doc 04, 6). Nothing here is ever written back to the palette file.
public struct LibraryEntry: Sendable, Hashable, Codable {
    public var file: PaletteFile
    /// `[L, a, b]` per tone, from the file's OKLCH as written.
    public var oklab: [[Double]]
    /// "#RRGGBB" per tone, gamut mapped to sRGB (doc 02, 5).
    public var srgbHex: [String]
    /// "#RRGGBB" per tone in Display P3, gamut mapped to Display P3.
    public var p3Hex: [String]
    public var signature: MoodSignature
    /// Share of tones with C <= 0.03 (doc 03, 2).
    public var neutralShare: Double
    /// The engine's default role mapping (doc 02, 10.1).
    public var roles: RoleMap
    /// Text on background reaches 4.5 and the accent 3.0 without synthesised tones: exactly the w3 rule.
    public var uiReady: Bool
    /// The hue-name part of the doc 03 label; the lightness name when no tone has C >= 0.04.
    public var hueLabel: String
    public var flags: FilterFlags

    public init(file: PaletteFile, oklab: [[Double]], srgbHex: [String], p3Hex: [String], signature: MoodSignature,
                neutralShare: Double, roles: RoleMap, uiReady: Bool, hueLabel: String, flags: FilterFlags) {
        self.file = file
        self.oklab = oklab
        self.srgbHex = srgbHex
        self.p3Hex = p3Hex
        self.signature = signature
        self.neutralShare = neutralShare
        self.roles = roles
        self.uiReady = uiReady
        self.hueLabel = hueLabel
        self.flags = flags
    }

    /// Derives every value from a palette file. Throws when the file does not make an engine palette.
    public init(file: PaletteFile, naming: Naming) throws {
        let palette = try file.palette()
        let colors = palette.tones.map(\.color)
        let roles = Roles.automatic(for: palette)
        let uiReady = LibraryValidator.notUIReady(palette) == nil
        let signature = palette.signature
        self.init(
            file: file,
            oklab: colors.map { let lab = $0.lab; return [lab.L, lab.a, lab.b] },
            srgbHex: palette.tones.map(\.hex),
            p3Hex: colors.map { $0.mapped(to: .displayP3).encoded(in: .displayP3).hex },
            signature: signature,
            neutralShare: PaletteLabel.neutralShare(palette),
            roles: roles,
            uiReady: uiReady,
            hueLabel: PaletteLabel.hueName(palette, naming: naming),
            flags: FilterFlags(toneCount: colors.count,
                               backgroundL: Roles.color(roles.background, in: palette).L,
                               signature: signature, uiReady: uiReady)
        )
    }

    // Stored form. The palette file's lens is a dictionary; it is stored as an ordered list of pairs so the encoded
    // bytes never depend on dictionary order. Numbers (tones, OKLab, synthesised role colours) are packed as
    // big-endian Float64 in data fields: decoding thousands of small keyed containers is what makes a property
    // list slow to read, and the packed form keeps the first load within its budget (doc 04, 6).
    enum CodingKeys: String, CodingKey {
        case file, oklab, srgbHex, p3Hex, signature, neutralShare, roles, uiReady, hueLabel, flags
    }

    struct StoredFile: Codable {
        struct LensPair: Codable {
            var industry: String
            var value: LensValue
        }
        var schema: Int
        var id: String
        var name: String
        /// Per tone: the oklch numbers as written (usually three), then the weight.
        var tones: Data
        /// Per tone: how many oklch numbers it has, then its accent flag (0 absent, 1 false, 2 true).
        var toneShape: Data
        var tags: FileTags
        var lens: [LensPair]
        var source: FileSource
        var curator: String
        var added: String
        var revision: Int

        init(_ f: PaletteFile) {
            schema = f.schema; id = f.id; name = f.name; tags = f.tags
            var numbers = Packed()
            var shape = Data()
            for t in f.tones {
                for v in t.oklch { numbers.append(v) }
                numbers.append(t.weight)
                shape.append(UInt8(clamping: t.oklch.count))
                shape.append(t.accent.map { $0 ? 2 : 1 } ?? 0)
            }
            tones = numbers.data
            toneShape = shape
            lens = f.orderedLens.map { LensPair(industry: $0.industry, value: $0.value) }
            source = f.source; curator = f.curator; added = f.added; revision = f.revision
        }

        func file() throws -> PaletteFile {
            var reader = Packed.Reader(tones)
            let shape = [UInt8](toneShape)
            guard shape.count % 2 == 0 else { throw Packed.Error.malformed("tone shape") }
            var fileTones = [FileTone]()
            for i in stride(from: 0, to: shape.count, by: 2) {
                let oklch = try (0..<Int(shape[i])).map { _ in try reader.next() }
                let accent: Bool? = shape[i + 1] == 0 ? nil : shape[i + 1] == 2
                fileTones.append(FileTone(oklch: oklch, weight: try reader.next(), accent: accent))
            }
            try reader.finish("tones")
            return PaletteFile(schema: schema, id: id, name: name, tones: fileTones, tags: tags,
                               lens: Dictionary(lens.map { ($0.industry, $0.value) }, uniquingKeysWith: { a, _ in a }),
                               source: source, curator: curator, added: added, revision: revision)
        }
    }

    /// The five roles in order (background, surface, text, accent, highlight): a tone index (0-based), or 255 and
    /// the synthesised colour's L, C and h; then the low-contrast-accent flag.
    struct StoredRoles: Codable {
        var kinds: Data
        var colors: Data
        var lowContrastAccent: Bool

        init(_ map: RoleMap, file: PaletteFile) throws {
            var kinds = Data(), colors = Packed()
            for source in [map.background, map.surface, map.text, map.accent, map.highlight] {
                switch source {
                case .tone(let id):
                    guard let i = file.tones.indices.first(where: { DerivedUUID.make(file.id, index: UInt64($0 + 1)) == id }),
                          i < 255 else { throw Packed.Error.malformed("role names a tone the palette does not have") }
                    kinds.append(UInt8(i))
                case .synthesised(let c):
                    kinds.append(255)
                    colors.append(c.L); colors.append(c.C); colors.append(c.h)
                }
            }
            self.kinds = kinds
            self.colors = colors.data
            lowContrastAccent = map.lowContrastAccent
        }

        func map(file: PaletteFile) throws -> RoleMap {
            var reader = Packed.Reader(colors)
            let sources = try [UInt8](kinds).map { k -> RoleSource in
                if k == 255 { return .synthesised(OKLCH(L: try reader.next(), C: try reader.next(), h: try reader.next())) }
                guard Int(k) < file.tones.count else { throw Packed.Error.malformed("role tone index \(k)") }
                return .tone(DerivedUUID.make(file.id, index: UInt64(k) + 1))
            }
            try reader.finish("role colours")
            guard sources.count == 5 else { throw Packed.Error.malformed("\(sources.count) roles") }
            return RoleMap(background: sources[0], surface: sources[1], text: sources[2], accent: sources[3],
                           highlight: sources[4], lowContrastAccent: lowContrastAccent)
        }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        do {
            file = try c.decode(StoredFile.self, forKey: .file).file()
            var lab = Packed.Reader(try c.decode(Data.self, forKey: .oklab))
            oklab = try file.tones.map { _ in [try lab.next(), try lab.next(), try lab.next()] }
            try lab.finish("oklab")
            roles = try c.decode(StoredRoles.self, forKey: .roles).map(file: file)
        } catch let error as Packed.Error {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: error.description))
        }
        srgbHex = try c.decode([String].self, forKey: .srgbHex)
        p3Hex = try c.decode([String].self, forKey: .p3Hex)
        signature = try c.decode(MoodSignature.self, forKey: .signature)
        neutralShare = try c.decode(Double.self, forKey: .neutralShare)
        uiReady = try c.decode(Bool.self, forKey: .uiReady)
        hueLabel = try c.decode(String.self, forKey: .hueLabel)
        flags = try c.decode(FilterFlags.self, forKey: .flags)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(StoredFile(file), forKey: .file)
        var lab = Packed()
        for v in oklab {
            guard v.count == 3 else {
                throw EncodingError.invalidValue(v, .init(codingPath: c.codingPath, debugDescription: "OKLab needs 3 numbers"))
            }
            v.forEach { lab.append($0) }
        }
        try c.encode(lab.data, forKey: .oklab)
        try c.encode(srgbHex, forKey: .srgbHex)
        try c.encode(p3Hex, forKey: .p3Hex)
        try c.encode(signature, forKey: .signature)
        try c.encode(neutralShare, forKey: .neutralShare)
        do {
            try c.encode(StoredRoles(roles, file: file), forKey: .roles)
        } catch let error as Packed.Error {
            throw EncodingError.invalidValue(roles, .init(codingPath: c.codingPath, debugDescription: error.description))
        }
        try c.encode(uiReady, forKey: .uiReady)
        try c.encode(hueLabel, forKey: .hueLabel)
        try c.encode(flags, forKey: .flags)
    }
}

/// Doubles as big-endian Float64 bit patterns, exact in both directions.
struct Packed {
    enum Error: Swift.Error, CustomStringConvertible {
        case malformed(String)
        var description: String {
            switch self { case .malformed(let what): "malformed packed data: \(what)" }
        }
    }

    private(set) var data = Data()

    mutating func append(_ v: Double) {
        let bits = v.bitPattern
        for i in (0..<8).reversed() { data.append(UInt8(truncatingIfNeeded: bits >> (8 * UInt64(i)))) }
    }

    struct Reader {
        let bytes: [UInt8]
        var offset = 0

        init(_ data: Data) { bytes = [UInt8](data) }

        mutating func next() throws -> Double {
            guard offset + 8 <= bytes.count else { throw Error.malformed("too few numbers") }
            var bits: UInt64 = 0
            for i in 0..<8 { bits = bits << 8 | UInt64(bytes[offset + i]) }
            offset += 8
            return Double(bitPattern: bits)
        }

        func finish(_ what: String) throws {
            guard offset == bytes.count else { throw Error.malformed("extra bytes in \(what)") }
        }
    }
}

/// The browse filters (doc 04, 6.1). Outer bands are strict; the middle band includes both bounds.
public struct FilterFlags: Sendable, Hashable, Codable {
    public enum Base: String, Sendable, Hashable, Codable, CaseIterable { case light, dark, mid }
    public enum Intensity: String, Sendable, Hashable, Codable, CaseIterable { case muted, balanced, vivid }
    public enum TemperatureBand: String, Sendable, Hashable, Codable, CaseIterable { case cool, neutral, warm }
    public enum ContrastBand: String, Sendable, Hashable, Codable, CaseIterable { case low, medium, high }

    public var toneCount: Int
    public var base: Base
    public var intensity: Intensity
    public var temperature: TemperatureBand
    public var contrast: ContrastBand
    public var uiReady: Bool

    public init(toneCount: Int, base: Base, intensity: Intensity, temperature: TemperatureBand, contrast: ContrastBand,
                uiReady: Bool) {
        self.toneCount = toneCount
        self.base = base
        self.intensity = intensity
        self.temperature = temperature
        self.contrast = contrast
        self.uiReady = uiReady
    }

    /// Flags from the default background's L and the mood signature.
    public init(toneCount: Int, backgroundL: Double, signature: MoodSignature, uiReady: Bool) {
        self.init(toneCount: toneCount, base: Self.base(backgroundL: backgroundL),
                  intensity: Self.intensity(Cmean: signature.Cmean),
                  temperature: Self.temperature(signature.temperature),
                  contrast: Self.contrast(signature.contrast), uiReady: uiReady)
    }

    /// Light at L >= 0.85, dark at L <= 0.25.
    public static func base(backgroundL L: Double) -> Base {
        L >= 0.85 ? .light : L <= 0.25 ? .dark : .mid
    }

    /// Muted below 0.06, vivid above 0.12.
    public static func intensity(Cmean: Double) -> Intensity {
        Cmean < 0.06 ? .muted : Cmean > 0.12 ? .vivid : .balanced
    }

    /// Cool below -0.25, warm above 0.25.
    public static func temperature(_ t: Double) -> TemperatureBand {
        t < -0.25 ? .cool : t > 0.25 ? .warm : .neutral
    }

    /// Low below 0.40, high above 0.65.
    public static func contrast(_ c: Double) -> ContrastBand {
        c < 0.40 ? .low : c > 0.65 ? .high : .medium
    }
}
