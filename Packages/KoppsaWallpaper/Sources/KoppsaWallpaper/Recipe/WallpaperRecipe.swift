import Foundation
import KoppsaColor
import KoppsaEngine

/// The eleven forms, in doc 10 order (section 4). All of them render; a form name this build does not know decodes
/// as `WallpaperError.formNotAvailable`.
public enum WallpaperForm: String, Sendable, Hashable, Codable, CaseIterable {
    case linear, radial, conic, mesh, aurora, bands, rings, stripes, tiles, dots, flow

    /// Forms this build can decode and render.
    public static let available: Set<WallpaperForm> = Set(allCases)

    public var isAvailable: Bool { Self.available.contains(self) }

    /// The name shown in the app ("Linear").
    public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    static func order(_ form: WallpaperForm) -> Int { allCases.firstIndex(of: form) ?? 0 }
}

public enum WallpaperError: Error, Sendable, Hashable {
    /// A form this build does not render: a later form (mesh, ...) or one from a newer version (the raw name).
    case formNotAvailable(String)
    /// A recipe written by a newer version of Koppsa.
    case newerSchema(Int)
    /// Width or height outside 16...8192.
    case sizeOutOfRange(width: Int, height: Int)
    /// No Metal device, an allocation that failed, or a command buffer error.
    case renderFailed(String)
    /// The recipe follows a palette and none was given (doc 10, 5.3: open it frozen instead).
    case paletteMissing
    /// The form has no stops to draw.
    case noStops
    /// The GPU had no room for a render this large (K4b: a smaller size may work).
    case outOfMemory(width: Int, height: Int)
}

/// A tone kept in the recipe when its colours are frozen (doc 10, 5.3).
public struct FrozenTone: Sendable, Hashable, Codable {
    public var id: UUID
    public var name: String?
    public var color: OKLCH

    public init(id: UUID, name: String? = nil, color: OKLCH) {
        self.id = id
        self.name = name
        self.color = color
    }

    public init(_ tone: Tone) {
        self.init(id: tone.id, name: tone.name, color: tone.color)
    }

    /// The palette's tones as the user sees them (dials applied).
    public static func freeze(_ palette: Palette) -> [FrozenTone] {
        palette.displayed(mappedTo: .displayP3).tones.map(FrozenTone.init)
    }
}

/// A form's own composition values. Each case is one form.
public enum FormParams: Sendable, Hashable {
    case linear(LinearParams)
    case radial(RadialParams)
    case conic(ConicParams)
    case mesh(MeshParams)
    case aurora(AuroraParams)
    case bands(BandsParams)
    case rings(RingsParams)
    case stripes(StripesParams)
    case tiles(TilesParams)
    case dots(DotsParams)
    case flow(FlowParams)

    public var form: WallpaperForm {
        switch self {
        case .linear: .linear
        case .radial: .radial
        case .conic: .conic
        case .mesh: .mesh
        case .aurora: .aurora
        case .bands: .bands
        case .rings: .rings
        case .stripes: .stripes
        case .tiles: .tiles
        case .dots: .dots
        case .flow: .flow
        }
    }

    /// The colour sequence of the forms built on stops; empty for the others.
    public var stops: [GradientStop] {
        switch self {
        case .linear(let p): p.stops
        case .radial(let p): p.stops
        case .conic(let p): p.stops
        case .tiles(let p): p.stops
        case .dots(let p): p.stops
        case .flow(let p): p.stops
        case .mesh, .aurora, .bands, .rings, .stripes: []
        }
    }

    public func validated() -> FormParams {
        switch self {
        case .linear(let p): .linear(p.validated())
        case .radial(let p): .radial(p.validated())
        case .conic(let p): .conic(p.validated())
        case .mesh(let p): .mesh(p.validated())
        case .aurora(let p): .aurora(p.validated())
        case .bands(let p): .bands(p.validated())
        case .rings(let p): .rings(p.validated())
        case .stripes(let p): .stripes(p.validated())
        case .tiles(let p): .tiles(p.validated())
        case .dots(let p): .dots(p.validated())
        case .flow(let p): .flow(p.validated())
        }
    }
}

extension FormParams: Codable {
    /// Encoded as one key named after the form: `{"linear": {...}}`.
    struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Key.self)
        guard let key = c.allKeys.first else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "no form parameters"))
        }
        switch WallpaperForm(rawValue: key.stringValue) {
        case .linear: self = .linear(try c.decode(LinearParams.self, forKey: key))
        case .radial: self = .radial(try c.decode(RadialParams.self, forKey: key))
        case .conic: self = .conic(try c.decode(ConicParams.self, forKey: key))
        case .mesh: self = .mesh(try c.decode(MeshParams.self, forKey: key))
        case .aurora: self = .aurora(try c.decode(AuroraParams.self, forKey: key))
        case .bands: self = .bands(try c.decode(BandsParams.self, forKey: key))
        case .rings: self = .rings(try c.decode(RingsParams.self, forKey: key))
        case .stripes: self = .stripes(try c.decode(StripesParams.self, forKey: key))
        case .tiles: self = .tiles(try c.decode(TilesParams.self, forKey: key))
        case .dots: self = .dots(try c.decode(DotsParams.self, forKey: key))
        case .flow: self = .flow(try c.decode(FlowParams.self, forKey: key))
        default: throw WallpaperError.formNotAvailable(key.stringValue)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Key.self)
        switch self {
        case .linear(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.linear.rawValue))
        case .radial(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.radial.rawValue))
        case .conic(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.conic.rawValue))
        case .mesh(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.mesh.rawValue))
        case .aurora(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.aurora.rawValue))
        case .bands(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.bands.rawValue))
        case .rings(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.rings.rawValue))
        case .stripes(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.stripes.rawValue))
        case .tiles(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.tiles.rawValue))
        case .dots(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.dots.rawValue))
        case .flow(let p): try c.encode(p, forKey: Key(stringValue: WallpaperForm.flow.rawValue))
        }
    }
}

/// Everything needed to draw one wallpaper, at any size (doc 10, 1 and 7.1). Values are clamped to their ranges by
/// `validated()`, which decoding and `set(_:_:)` both use.
public struct WallpaperRecipe: Sendable, Hashable, Codable, Identifiable {
    /// 2: tone slots gained a hue shift and custom colours, and wider lightness and chroma ranges. Schema 1 files
    /// read as they were (hue shift 0, no custom colour).
    /// 3: every form visited keeps its own state (`savedForms`). Schema 1 and 2 files read with none: the recipe's
    /// own form is its only state.
    public static let currentSchema = 3

    public var schema: Int = WallpaperRecipe.currentSchema
    public var id: UUID
    public var name: String
    /// The palette the tones come from (KoppsaStore's palette id).
    public var paletteID: UUID
    /// Always `formParams.form`.
    public var form: WallpaperForm
    public var seed: UInt64
    public var finish: Finish
    public var tones: ToneSettings
    /// The colours kept when frozen; nil follows the palette.
    public var frozen: [FrozenTone]?
    public var formParams: FormParams
    /// The other forms this wallpaper has visited, each as it was left (schema 3), in form order. The current form's
    /// state is `formParams` and `seed`; switching to a form listed here brings it back exactly.
    public var savedForms: [FormState] = []

    public init(id: UUID = UUID(), name: String, paletteID: UUID, seed: UInt64, finish: Finish = Finish(),
                tones: ToneSettings, frozen: [FrozenTone]? = nil, formParams: FormParams, savedForms: [FormState] = []) {
        self.id = id
        self.name = name
        self.paletteID = paletteID
        self.form = formParams.form
        self.seed = seed
        self.finish = finish
        self.tones = tones
        self.frozen = frozen
        self.formParams = formParams
        self.savedForms = savedForms
        self = validated()
    }

    enum CodingKeys: String, CodingKey {
        case schema, id, name, paletteID, form, seed, finish, tones, frozen, formParams, savedForms
    }

    /// Throws `WallpaperError.formNotAvailable` for a form this build does not render (never crashes), and
    /// `newerSchema` for a recipe from a newer Koppsa. Every value is clamped.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let schema = try c.decode(Int.self, forKey: .schema)
        guard schema <= Self.currentSchema else { throw WallpaperError.newerSchema(schema) }
        let formName = try c.decode(String.self, forKey: .form)
        guard let form = WallpaperForm(rawValue: formName), form.isAvailable else {
            throw WallpaperError.formNotAvailable(formName)
        }
        let params = try c.decode(FormParams.self, forKey: .formParams)
        guard params.form == form else {
            throw DecodingError.dataCorruptedError(forKey: .formParams, in: c,
                                                   debugDescription: "parameters for \(params.form), form \(form)")
        }
        self.schema = schema
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        paletteID = try c.decode(UUID.self, forKey: .paletteID)
        self.form = form
        seed = try c.decode(UInt64.self, forKey: .seed)
        finish = try c.decode(Finish.self, forKey: .finish)
        tones = try c.decode(ToneSettings.self, forKey: .tones)
        frozen = try c.decodeIfPresent([FrozenTone].self, forKey: .frozen)
        formParams = params
        savedForms = try c.decodeIfPresent([FormState].self, forKey: .savedForms) ?? []
        self = validated()
    }

    /// Every value in its range: the one place ranges are applied.
    public func validated() -> WallpaperRecipe {
        var r = self
        r.schema = Self.currentSchema
        r.formParams = formParams.validated()
        r.form = r.formParams.form
        r.finish = finish.validated()
        r.tones = tones.validated()
        // One state per other form, in form order; never the current form's.
        var seen: Set<WallpaperForm> = [r.form]
        r.savedForms = savedForms.filter { seen.insert($0.form).inserted }
            .map { FormState(formParams: $0.formParams.validated(), seed: $0.seed) }
            .sorted { WallpaperForm.order($0.form) < WallpaperForm.order($1.form) }
        // No form below its fewest elements (audit 1, S1 and S2): repaired from the wallpaper's own colours.
        // Only a short collection reads the colours (validation runs on every edit).
        let needs = r.formParams.needsRepair || r.savedForms.contains { $0.formParams.needsRepair }
        let colours = needs ? r.repairColours : []
        if r.formParams.needsRepair, let fixed = r.formParams.repaired(colours, seed: r.seed) {
            Self.repairLog.notice("Repaired a \(r.form.rawValue, privacy: .public) wallpaper below its fewest elements")
            r.formParams = fixed
        }
        for i in r.savedForms.indices {
            if r.savedForms[i].formParams.needsRepair,
               let fixed = r.savedForms[i].formParams.repaired(colours, seed: r.savedForms[i].seed) {
                Self.repairLog.notice("Repaired a saved \(fixed.form.rawValue, privacy: .public) state")
                r.savedForms[i].formParams = fixed
            }
        }
        return r
    }

    /// Sets one value and clamps the result.
    public mutating func set<T>(_ keyPath: WritableKeyPath<WallpaperRecipe, T>, _ value: T) {
        self[keyPath: keyPath] = value
        self = validated()
    }
}

// MARK: Ranges

/// The ranges of every value (doc 10, 3 and 4.1 to 4.2); the editor's controls use the same.
public enum WallpaperRange {
    public static let unit = 0.0...1.0
    public static let weight = 0.0...2.0
    public static let lightnessShift = -0.4...0.4
    public static let chromaScale = 0.0...3.0
    public static let hueShift = -180.0...180.0
    /// A custom colour's OKLCH chroma (past Display P3's widest).
    public static let customChroma = 0.0...0.4
    public static let midpoint = 0.1...0.9
    public static let blur = 0.0...100.0
    public static let falloff = -1.0...1.0
    public static let zoom = 0.5...3.0
    public static let linearLength = 0.2...2.0
    public static let radius = 0.05...3.0
    public static let ellipseRatio = 0.3...3.0
    public static let focalDistance = 0.0...0.95
    /// Most stops a gradient holds.
    public static let maxStops = 16

    static func clamp(_ v: Double, _ r: ClosedRange<Double>, or fallback: Double) -> Double {
        v.isFinite ? min(max(v, r.lowerBound), r.upperBound) : fallback
    }

    /// Degrees in 0..<360.
    static func angle(_ v: Double) -> Double {
        guard v.isFinite else { return 0 }
        let a = v.truncatingRemainder(dividingBy: 360)
        return a < 0 ? a + 360 : a
    }
}

// MARK: - Names (K5)

extension WallpaperRecipe {
    /// A wallpaper's name has at most 40 characters, as every name Koppsa makes (audit 1, S28; doc 10 5.3 said 80).
    public static let nameLimit = NameClip.limit

    /// A typed name as saved: spaces and line breaks trimmed at both ends, at most 40 characters (cut as every
    /// name is); nil when nothing is left (the old name stays).
    public static func cleanName(_ raw: String) -> String? {
        let name = NameClip.clip(raw, limit: nameLimit)
        return name.isEmpty ? nil : name
    }
}
