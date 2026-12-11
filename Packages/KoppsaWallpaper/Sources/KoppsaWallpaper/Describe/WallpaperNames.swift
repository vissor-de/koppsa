import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Suggested names for new wallpapers (doc 10 5.6): "<palette's last word, capitalised> <form noun>" ("Fuji dawn"
/// and Mesh give "Dawn fabric"), numbered " 2", " 3" past a name in use. On macOS 26 with the model available, a
/// model name replaces it when it arrives within 1 s and the wallpaper has not been renamed.
public enum WallpaperNames {
    /// The form nouns.
    public static func noun(_ form: WallpaperForm) -> String {
        switch form {
        case .linear: "sweep"
        case .radial: "glow"
        case .conic: "dial"
        case .mesh: "fabric"
        case .aurora: "haze"
        case .bands: "waves"
        case .rings: "ripple"
        case .stripes: "lines"
        case .tiles: "grid"
        case .dots: "field"
        case .flow: "marble"
        }
    }

    /// "Dawn fabric": the palette name's last word (letters and digits), capitalised; "Wallpaper" when it has none.
    public static func rule(palette: String, form: WallpaperForm) -> String {
        let words = palette.split { !$0.isLetter && !$0.isNumber }
        let last = words.last.map(String.init) ?? "Wallpaper"
        return capitalised(last) + " " + noun(form)
    }

    /// `name`, or "<name> 2", "<name> 3" and on, the first not in `taken` (compared ignoring case).
    public static func numbered(_ name: String, taken: some Sequence<String>) -> String {
        let used = Set(taken.map { $0.lowercased() })
        guard used.contains(name.lowercased()) else { return name }
        var n = 2
        while used.contains("\(name) \(n)".lowercased()) { n += 1 }
        return "\(name) \(n)"
    }

    static func capitalised(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

    // MARK: Model names

    /// How long a model name may take.
    public static let modelDeadline = 1.0
    public static let maxLength = 24

    /// Words a name never holds.
    public static let blocklist: Set<String> = [
        "kill", "killer", "death", "dead", "die", "blood", "bloody", "gun", "guns", "war", "hate", "nazi", "sex",
        "sexy", "porn", "nude", "naked", "drug", "drugs", "suicide", "bomb", "terror", "slave", "rape", "murder",
        "corpse", "weapon", "racist", "gore", "toxic", "poison", "cocaine", "heroin", "whore", "damn", "hell",
    ]

    /// A model name as used, or nil: exactly two words of letters, at most 24 characters with the space, first word
    /// capitalised and the second lowercase, nothing from the blocklist.
    public static func checkedModelName(_ raw: String) -> String? {
        let words = raw.split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count == 2, words.allSatisfy({ w in !w.isEmpty && w.allSatisfy { $0.isLetter && $0.isASCII } }) else {
            return nil
        }
        let lower = words.map { $0.lowercased() }
        guard !lower.contains(where: blocklist.contains) else { return nil }
        let name = capitalised(lower[0]) + " " + lower[1]
        return name.count <= maxLength ? name : nil
    }

    /// The model's name for a new wallpaper, checked, or nil when it is slower than `deadline`, fails or is refused.
    public static func modelName(_ namer: any WallpaperNamer, palette: String, form: WallpaperForm, tones: [String],
                                 deadline: Double = modelDeadline) async -> String? {
        let raw = try? await WallpaperHybridDescriber.withTimeout(deadline) {
            try await namer.name(palette: palette, form: form, tones: tones)
        }
        return raw.flatMap(checkedModelName)
    }

    /// The model namer on macOS 26 with the model available (and the built-in words not forced); nil elsewhere.
    public static func preferredNamer(forceKeyword: Bool) -> (any WallpaperNamer)? {
        #if canImport(FoundationModels)
        if !forceKeyword, #available(macOS 26, *), FoundationModelsWallpaperIntent.isAvailable {
            return FoundationModelsWallpaperNamer()
        }
        #endif
        return nil
    }
}

/// Names a new wallpaper (the on-device model, or a fake in tests).
public protocol WallpaperNamer: Sendable {
    func name(palette: String, form: WallpaperForm, tones: [String]) async throws -> String
}

#if canImport(FoundationModels)

@available(macOS 26, *)
public struct FoundationModelsWallpaperNamer: WallpaperNamer {
    public static let instructions = """
        You name desktop wallpapers. Give exactly two plain English words, letters only, evocative and calm, \
        such as "Dawn fabric" or "Night haze". No colours that are not in the palette's names, no people or places.
        """

    public init() {}

    public func name(palette: String, form: WallpaperForm, tones: [String]) async throws -> String {
        let session = LanguageModelSession(model: .default, instructions: Self.instructions)
        let word = DynamicGenerationSchema(type: String.self)
        let schema = try GenerationSchema(root: DynamicGenerationSchema(name: "Name", properties: [
            .init(name: "first", schema: word), .init(name: "second", schema: word),
        ]), dependencies: [])
        let prompt = "Palette: \(palette). Tones: \(tones.joined(separator: ", ")). Form: \(form.title), like a \(WallpaperNames.noun(form))."
        let c = try await session.respond(to: prompt, schema: schema).content
        return "\(try c.value(String.self, forProperty: "first")) \(try c.value(String.self, forProperty: "second"))"
    }
}

#endif
