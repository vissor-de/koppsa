import Foundation
import KoppsaEngine
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Turns a description into a `WallpaperIntent` (doc 10 5.6).
public protocol WallpaperDescriber: Sendable {
    /// What the field names on its right: "On-device model" or "Built-in words".
    var engine: WallpaperDescribeEngine { get }
    func interpret(_ text: String, tones: [IntentTone]) async -> WallpaperIntent
}

public enum WallpaperDescribeEngine: String, Sendable, Hashable {
    case model = "On-device model"
    case words = "Built-in words"
}

/// The keyword interpreter (macOS 14 and up).
public struct WallpaperWordsDescriber: WallpaperDescriber {
    public let words: WallpaperWords
    public var engine: WallpaperDescribeEngine { .words }

    public init(words: WallpaperWords = .shared) {
        self.words = words
    }

    public func interpret(_ text: String, tones: [IntentTone]) async -> WallpaperIntent {
        words.parse(text).intent
    }
}

/// What the model returns, before any check: strings and numbers as generated.
public struct WallpaperModelFields: Sendable, Hashable {
    public var form: String?
    public var softness, contrast, grain, blur, complexity, scale, angle: Double?
    public var grainSize, blend, leadTone, groundTone: String?
    public var usedWords: [String]
    /// Describe it: colour requests. Colour names from `WallpaperColours.names`, in the order asked.
    public var colours: [String] = []
    /// Relative changes, each one of `WallpaperModelFields.adjustmentNames`.
    public var adjustments: [String] = []

    /// The relative changes the model may name, and their steps.
    public static let adjustmentNames: [String: WallpaperIntent.Adjust] = [
        "warmer": .init(warmth: 1), "cooler": .init(warmth: -1), "more colourful": .init(chroma: 1),
        "muted": .init(chroma: -1), "lighter": .init(lightness: 1), "darker": .init(lightness: -1),
        "more contrast": .init(contrast: 1), "less contrast": .init(contrast: -1), "softer": .init(soften: 1),
    ]

    public init(form: String? = nil, softness: Double? = nil, contrast: Double? = nil, grain: Double? = nil,
                blur: Double? = nil, complexity: Double? = nil, scale: Double? = nil, angle: Double? = nil,
                grainSize: String? = nil, blend: String? = nil, leadTone: String? = nil, groundTone: String? = nil,
                usedWords: [String] = [], colours: [String] = [], adjustments: [String] = []) {
        self.colours = colours
        self.adjustments = adjustments
        self.form = form
        self.softness = softness
        self.contrast = contrast
        self.grain = grain
        self.blur = blur
        self.complexity = complexity
        self.scale = scale
        self.angle = angle
        self.grainSize = grainSize
        self.blend = blend
        self.leadTone = leadTone
        self.groundTone = groundTone
        self.usedWords = usedWords
    }
}

/// Fills the intent fields from the whole text (the on-device model, or a fake in tests).
public protocol WallpaperIntentModel: Sendable {
    /// `toneNames`: the palette's tone names (the only allowed tone values); `words`: the words of the text (the only
    /// allowed used words).
    func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields
}

/// The hybrid interpreter (doc 08 7 and 18): the keyword pass first; the model gets the full text and fills the
/// intent under a 12 s timeout; every value is checked again; keyword fields fill whatever the model left empty. On
/// timeout, error or unavailability: the keyword intent, silently.
public struct WallpaperHybridDescriber: WallpaperDescriber {
    /// Describe it: never silent. The model's first request on a Mac takes over 3 s (3.3 s measured), so the former
    /// 3 s always fell back to the built-in words; the app ends the whole request at 30 s.
    public static let defaultTimeout = 12.0
    static let log = Logger(subsystem: "app.koppsa.wallpaper", category: "describe")

    let model: any WallpaperIntentModel
    let words: WallpaperWords
    let timeout: Double
    public var engine: WallpaperDescribeEngine { .model }

    public init(model: any WallpaperIntentModel, words: WallpaperWords = .shared, timeout: Double = Self.defaultTimeout) {
        self.model = model
        self.words = words
        self.timeout = timeout
    }

    struct Timeout: Error {}

    public func interpret(_ text: String, tones: [IntentTone]) async -> WallpaperIntent {
        let parsed = words.parse(text)
        let keyword = parsed.intent
        // Describe it: colour requests. The word list first: a request it reads in full applies at once, without
        // the model.
        if Self.fullyRead(parsed) { return keyword }
        let textWords = Self.words(of: text)
        guard !textWords.isEmpty else { return keyword }
        let fields: WallpaperModelFields
        do {
            fields = try await Self.withTimeout(timeout) { [model] in
                try await model.fill(text: text, toneNames: tones.map(\.name), words: textWords)
            }
        } catch {
            Self.log.debug("Describe it fell back to the built-in words: \(String(describing: error), privacy: .public)")
            return keyword
        }
        return Self.checked(fields, tones: tones, textWords: textWords).filled(from: keyword)
    }

    /// Every word the word list met is understood (none unknown) and it asks for something.
    public static func fullyRead(_ r: WallpaperWordsResult) -> Bool { r.unknown.isEmpty && !r.intent.isEmpty }

    /// The model's fields as an intent: a form not among the eleven, a number out of its range, a case not in its
    /// list, a tone name not in the palette and a used word not in the text are each dropped.
    public static func checked(_ f: WallpaperModelFields, tones: [IntentTone], textWords: [String]) -> WallpaperIntent {
        func unit(_ v: Double?) -> Double? { v.flatMap { $0.isFinite && WallpaperIntent.unitRange.contains($0) ? $0 : nil } }
        func tone(_ name: String?) -> WallpaperIntent.ToneChoice? {
            name.flatMap { n in tones.first { $0.name == n } }.map { .tone($0.id) }
        }
        let allowed = Set(textWords)
        return WallpaperIntent(
            form: f.form.flatMap(WallpaperForm.init(rawValue:)),
            softness: unit(f.softness), contrast: unit(f.contrast), grain: unit(f.grain), blur: unit(f.blur),
            complexity: unit(f.complexity), scale: unit(f.scale),
            grainSize: f.grainSize.flatMap(Finish.GrainSize.init(rawValue:)),
            blend: f.blend.flatMap(Finish.Blend.init(rawValue:)),
            angle: f.angle.flatMap { $0.isFinite && WallpaperIntent.angleRange.contains($0) ? $0 : nil },
            leadTone: tone(f.leadTone), groundTone: tone(f.groundTone),
            usedWords: f.usedWords.map { $0.lowercased() }.filter(allowed.contains),
            colours: f.colours.compactMap { WallpaperColours.colour($0.lowercased()) },
            adjust: f.adjustments.compactMap { WallpaperModelFields.adjustmentNames[$0.lowercased()] }
                .reduce(WallpaperIntent.Adjust(), +)
        ).validated()
    }

    /// The text's words, lowercased, each once, in order (the only words the model may report as used).
    public static func words(of text: String) -> [String] {
        var seen = Set<String>()
        return WallpaperWords.tokenise(WallpaperWords.normalise(text).0).map(\.word).filter { seen.insert($0).inserted }
    }

    static func withTimeout<T: Sendable>(_ seconds: Double, _ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        // Audit 1, S36: returns at the deadline even when the operation is slow to stop.
        try await Deadline.race(seconds, timeout: { Timeout() }, operation)
    }
}

#if canImport(FoundationModels)

/// The on-device system language model with guided generation: a schema built at run time per request.
@available(macOS 26, *)
public struct FoundationModelsWallpaperIntent: WallpaperIntentModel {
    struct Unavailable: Error {}

    public static let instructions = """
        You turn a short description of a desktop wallpaper into settings. Map the description to these fields \
        only, and leave out any field the description does not speak to. When the description asks for colours, \
        list them in colours, in the order asked, choosing only among the given colour names; for warmer, cooler, \
        lighter, darker, softer, muted, more colourful or more or less contrast, list them in adjustments. The lead \
        and ground tones choose only among the given tone names. Numbers are 0 to 1 (angle 0 to 359 degrees). \
        usedWords lists the words of the description that set a field.
        """

    public static var isAvailable: Bool { SystemLanguageModel.default.availability == .available }
    /// The settings and their words fit well within this; it ends a reply that runs on.
    public static let maximumTokens = 512

    public init() {}

    public func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields {
        let model = SystemLanguageModel.default
        guard model.availability == .available else { throw Unavailable() }
        let session = LanguageModelSession(model: model, instructions: Self.instructions)

        func unit(_ name: String) -> DynamicGenerationSchema.Property {
            .init(name: name, schema: DynamicGenerationSchema(type: Double.self, guides: [.range(0...1)]), isOptional: true)
        }
        func choice(_ name: String, _ values: [String]) -> DynamicGenerationSchema.Property {
            .init(name: name, schema: DynamicGenerationSchema(name: name.capitalized, anyOf: values), isOptional: true)
        }
        var properties: [DynamicGenerationSchema.Property] = [
            choice("form", WallpaperForm.allCases.map(\.rawValue)),
            unit("softness"), unit("contrast"), unit("grain"), unit("blur"), unit("complexity"), unit("scale"),
            choice("grainSize", Finish.GrainSize.allCases.map(\.rawValue)),
            choice("blend", Finish.Blend.allCases.map(\.rawValue)),
            .init(name: "angle", schema: DynamicGenerationSchema(type: Double.self, guides: [.range(0...359)]), isOptional: true),
        ]
        if !toneNames.isEmpty {
            properties.append(choice("leadTone", toneNames))
            properties.append(choice("groundTone", toneNames))
        }
        properties.append(.init(name: "colours", schema: DynamicGenerationSchema(
            arrayOf: DynamicGenerationSchema(name: "Colour", anyOf: WallpaperColours.names.keys.sorted()),
            maximumElements: WallpaperIntent.maximumColours)))
        properties.append(.init(name: "adjustments", schema: DynamicGenerationSchema(
            arrayOf: DynamicGenerationSchema(name: "Adjustment", anyOf: WallpaperModelFields.adjustmentNames.keys.sorted()),
            maximumElements: WallpaperModelFields.adjustmentNames.count)))
        properties.append(.init(name: "usedWords",
                                // Describe it: never silent. Bounded by the text's words: unbounded, the model could
                                // repeat words until the context ran out (seen at 248 s).
                                schema: DynamicGenerationSchema(arrayOf: DynamicGenerationSchema(name: "Word", anyOf: words),
                                                                maximumElements: words.count)))
        let schema = try GenerationSchema(root: DynamicGenerationSchema(name: "Wallpaper", properties: properties),
                                          dependencies: [])
        let response = try await session.respond(to: "Description: \(text)", schema: schema,
                                                 options: GenerationOptions(maximumResponseTokens: Self.maximumTokens))
        let c = response.content
        func number(_ k: String) -> Double? { try? c.value(Double.self, forProperty: k) }
        func string(_ k: String) -> String? { try? c.value(String.self, forProperty: k) }
        return WallpaperModelFields(
            form: string("form"), softness: number("softness"), contrast: number("contrast"), grain: number("grain"),
            blur: number("blur"), complexity: number("complexity"), scale: number("scale"), angle: number("angle"),
            grainSize: string("grainSize"), blend: string("blend"), leadTone: string("leadTone"),
            groundTone: string("groundTone"), usedWords: (try? c.value([String].self, forProperty: "usedWords")) ?? [],
            colours: (try? c.value([String].self, forProperty: "colours")) ?? [],
            adjustments: (try? c.value([String].self, forProperty: "adjustments")) ?? [])
    }
}

#endif

/// The runtime choice (doc 08 7.4): the model path on macOS 26 with Apple Intelligence available, unless the hidden
/// `KoppsaForceKeywordInterpreter` setting forces the built-in words.
public enum WallpaperDescribers {
    public static let forceKeywordDefaultsKey = "KoppsaForceKeywordInterpreter"

    public static var modelAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return FoundationModelsWallpaperIntent.isAvailable }
        #endif
        return false
    }

    public static func preferred(forceKeyword: Bool) -> any WallpaperDescriber {
        #if canImport(FoundationModels)
        if !forceKeyword, #available(macOS 26, *), FoundationModelsWallpaperIntent.isAvailable {
            return WallpaperHybridDescriber(model: FoundationModelsWallpaperIntent())
        }
        #endif
        return WallpaperWordsDescriber()
    }
}
