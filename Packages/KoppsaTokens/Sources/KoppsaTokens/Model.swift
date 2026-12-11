import Foundation
import KoppsaColor
import KoppsaEngine

/// The token system of one palette (doc 05, 12): primitives (ramps) and semantic tokens that point at ramp steps.
public struct TokenSystem: Sendable, Hashable, Codable {
    /// Palette ramps in the order of their first anchor's tone, then the neutral ramp.
    public var ramps: [Ramp]
    public var semantic: [SemanticToken]
    /// Things the designer should know about the system, for example that the accent sits on the neutral ramp.
    public var notices: [Notice]
    /// Contrast enforcement per token ID and mode (doc 05, 5), rerun by the build and every editing function.
    public private(set) var enforced: [String: [Mode: EnforcedRef]]
    /// Pair suggestions (doc 05, 5.2), by mode then enforcement order. Nothing is applied automatically.
    public private(set) var suggestions: [PairSuggestion]
    /// The N of the next new palette ramp, "ramp-N". Numbers are never reused (doc 05, 4.2).
    public private(set) var nextRampNumber: Int
    /// The dark mode rules (doc 05 4.3); set with `setDarkRule`.
    public internal(set) var darkRules: DarkRules

    /// Assembles a system and runs enforcement. Enforcement notices are rebuilt; the other notices (build and
    /// carry-over) are kept, in their order. `nextRampNumber` defaults to one more than the highest "ramp-N".
    public init(ramps: [Ramp], semantic: [SemanticToken], notices: [Notice] = [], nextRampNumber: Int? = nil,
                darkRules: DarkRules = DarkRules()) {
        self.ramps = ramps
        self.semantic = semantic
        self.notices = notices
        self.darkRules = darkRules
        self.enforced = [:]
        self.suggestions = []
        self.nextRampNumber = nextRampNumber ?? (ramps.compactMap { Self.rampNumber($0.id) }.max() ?? 0) + 1
        enforce()
    }

    /// N of "ramp-N", nil for any other ID.
    static func rampNumber(_ id: String) -> Int? { id.hasPrefix("ramp-") ? Int(id.dropFirst(5)) : nil }

    /// Reruns contrast enforcement (see Enforcement.swift) and stores the result.
    mutating func enforce() {
        let r = enforcement()
        enforced = r.enforced
        notices = r.notices
        suggestions = r.suggestions
    }

    // `enforced` is written as an array sorted by token ID, then mode (light, dark), so encoding is deterministic.
    struct EnforcedEntry: Codable { let token: String; let mode: Mode; let ref: EnforcedRef }
    enum CodingKeys: String, CodingKey { case ramps, semantic, notices, enforced, suggestions, nextRampNumber, darkRules }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ramps = try c.decode([Ramp].self, forKey: .ramps)
        semantic = try c.decode([SemanticToken].self, forKey: .semantic)
        notices = try c.decode([Notice].self, forKey: .notices)
        var e = [String: [Mode: EnforcedRef]]()
        for entry in try c.decode([EnforcedEntry].self, forKey: .enforced) { e[entry.token, default: [:]][entry.mode] = entry.ref }
        enforced = e
        suggestions = try c.decode([PairSuggestion].self, forKey: .suggestions)
        nextRampNumber = try c.decode(Int.self, forKey: .nextRampNumber)
        // Systems saved before the rules read as the defaults.
        darkRules = try c.decodeIfPresent(DarkRules.self, forKey: .darkRules) ?? DarkRules()
        if let problem = consistencyProblem {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: problem))
        }
    }

    /// Why a decoded system cannot be used, or nil: ramp and token IDs unique, every token's and every enforced
    /// ref resolving to a colour. Enforcement, exports and the Systemize screens rely on these.
    var consistencyProblem: String? {
        if Set(ramps.map(\.id)).count != ramps.count { return "two ramps share an ID" }
        if Set(semantic.map(\.id)).count != semantic.count { return "two tokens share an ID" }
        let ids = Set(semantic.map(\.id))
        for t in semantic {
            for m in Mode.allCases where colour(t.ref(m)) == nil { return "token \(t.id) refers to a missing step" }
        }
        for (id, refs) in enforced {
            guard ids.contains(id) else { return "enforced entry for unknown token \(id)" }
            for r in refs.values where colour(r.chosen) == nil || colour(r.effective) == nil {
                return "enforced entry for \(id) refers to a missing step"
            }
        }
        return nil
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ramps, forKey: .ramps)
        try c.encode(semantic, forKey: .semantic)
        try c.encode(notices, forKey: .notices)
        let entries = enforced.keys.sorted().flatMap { id in
            // Safe: id comes from enforced's own keys.
            Mode.allCases.compactMap { m in enforced[id]![m].map { EnforcedEntry(token: id, mode: m, ref: $0) } }
        }
        try c.encode(entries, forKey: .enforced)
        try c.encode(suggestions, forKey: .suggestions)
        try c.encode(nextRampNumber, forKey: .nextRampNumber)
        // Written only when not the defaults, so documents keep their shape.
        if darkRules != DarkRules() { try c.encode(darkRules, forKey: .darkRules) }
    }
}

public enum RampKind: String, Sendable, Hashable, Codable {
    case palette, neutral
}

public enum Mode: String, Sendable, Hashable, Codable, CaseIterable {
    case light, dark
}

/// How a ramp's steps are computed when nothing is hand-edited.
public enum RampBase: Sendable, Hashable, Codable {
    /// From the anchor tone at this step index (doc 02, 11.2 to 11.5); the other anchors are extra knots.
    case anchor(step: Int)
    /// The palette's neutral ramp when it has no near-neutral tone (doc 02, 11.6).
    case neutral(hue: Double, peakChroma: Double)
}

/// How a ramp's steps are named (doc 05, 3.3): the engine's 50 to 950 names, or 1 to N, lightest first.
public enum StepNames: String, Sendable, Hashable, Codable, CaseIterable {
    case hundreds, ordinal
}

/// A ramp's settings (doc 05 3.3, doc 02 11.8, doc 07 screen 66). The defaults give the plain 11-step ramp.
public struct RampSettings: Sendable, Hashable, Codable {
    public var steps: RampSteps
    public var names: StepNames
    /// Chroma in the lights, 0...1 (the ruler's 0% to 100%).
    public var chromaInLights: Double
    /// Warm the darks, 0...1; the switch sets 0 or `warmOn`.
    public var warmDarks: Double

    /// The amount the Warm the darks switch sets: the darkest step's hue moves 6° (doc 02, 11.8).
    public static let warmOn = 0.3
    /// Degrees of hue drift at amount 1 on the darkest step, and the hue the darks warm towards.
    public static let warmDegrees = 20.0
    public static let warmHue = 55.0

    public init(steps: RampSteps = .eleven, names: StepNames = .hundreds, chromaInLights: Double = 0, warmDarks: Double = 0) {
        self.steps = steps
        self.names = names
        self.chromaInLights = chromaInLights
        self.warmDarks = warmDarks
    }

    /// The step names as written in exports and the app: the engine's names, or 1 to N.
    public var stepNumbers: [Int] { names == .ordinal ? Array(1...steps.rawValue) : steps.names }

    enum CodingKeys: String, CodingKey { case steps, names, chromaInLights, warmDarks }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        steps = try c.decodeIfPresent(RampSteps.self, forKey: .steps) ?? .eleven
        names = try c.decodeIfPresent(StepNames.self, forKey: .names) ?? .hundreds
        chromaInLights = try c.decodeIfPresent(Double.self, forKey: .chromaInLights) ?? 0
        warmDarks = try c.decodeIfPresent(Double.self, forKey: .warmDarks) ?? 0
    }
}

/// One primitive ramp (doc 05, 3): 11 steps by default, 9 or 13 by its settings. Steps are indexed from 0, the
/// lightest.
public struct Ramp: Sendable, Hashable, Codable {
    /// "ramp-1", "ramp-2", … in creation order, or "neutral". Never changes, also not on rename.
    public let id: String
    public var name: String
    /// The designer renamed the ramp; only then does a rebuild keep the name (doc 05, 4.2).
    public var userNamed: Bool
    public let kind: RampKind
    /// Step index to the exact palette tone placed there.
    public var anchors: [Int: Tone]
    /// Hand-edited steps (doc 02, 11.5), by step index. An override wins over the computed step.
    public var overrides: [Int: OKLCH]
    /// The computed steps, lightest first.
    public var steps: [OKLCH]
    public let base: RampBase
    /// Steps, names, Chroma in the lights and Warm the darks (doc 05, 3.3).
    public var settings: RampSettings

    public init(id: String, name: String, kind: RampKind, anchors: [Int: Tone], overrides: [Int: OKLCH] = [:],
                base: RampBase, userNamed: Bool = false, settings: RampSettings = RampSettings()) {
        self.id = id
        self.name = name
        self.userNamed = userNamed
        self.kind = kind
        self.anchors = anchors
        self.overrides = overrides
        self.base = base
        self.settings = settings
        self.steps = []
        self.steps = computedSteps()
    }

    /// The step names as written in exports and the app: the engine's names, or 1 to N.
    public var stepNumbers: [Int] { settings.stepNumbers }

    /// The valid step indices, 0 (the lightest) up to the step count.
    public var stepIndices: Range<Int> { 0..<settings.steps.rawValue }

    /// The step index the ramp is built around: the base anchor, or the middle step of a neutral ramp without a tone.
    public var referenceStep: Int {
        switch base {
        case .anchor(let step): step
        case .neutral: settings.steps.rawValue / 2
        }
    }

    /// The steps from the base, the anchors and the overrides, using the engine's ramp builder. Overrides become
    /// extra anchors (doc 02, 11.5) and win over an anchor tone at the same step. Chroma in the lights and Warm the
    /// darks follow (doc 02, 11.8).
    public func computedSteps() -> [OKLCH] {
        let set = settings.steps
        let names = set.names
        let plain: [OKLCH]
        switch base {
        case .anchor(let step):
            var extra = [Int: OKLCH]()
            for (i, t) in anchors where i != step { extra[names[i]] = t.color }
            for (i, c) in overrides { extra[names[i]] = c }
            // Safe: an .anchor(step) base is checked to exist in anchors on decode.
            plain = RampBuilder.palette(base: anchors[step]!.color, steps: set, overrides: extra, anchorStep: names[step])
                .map(\.color)
        case .neutral(let hue, let peak):
            let neutral = RampBuilder.neutral(hue: hue, peakChroma: peak, steps: set)
            if overrides.isEmpty {
                plain = neutral.map(\.color)
            } else {
                // With edits, the untouched peak step (500, exactly on its target L) is the base for 11.2.
                // Safe: distinct step indices have distinct step names.
                let extra = Dictionary(uniqueKeysWithValues: overrides.map { (names[$0.key], $0.value) })
                plain = RampBuilder.palette(base: neutral[set.rawValue / 2].color, steps: set, overrides: extra).map(\.color)
            }
        }
        return adjusted(plain)
    }

    /// Chroma in the lights and Warm the darks (doc 02, 11.8) on every step but the reference, anchors and overrides.
    func adjusted(_ steps: [OKLCH]) -> [OKLCH] {
        let lights = min(max(settings.chromaInLights, 0), 1), darks = min(max(settings.warmDarks, 0), 1)
        guard lights > 0 || darks > 0 else { return steps }
        let a = referenceStep, last = steps.count - 1
        var out = steps
        for i in steps.indices where i != a && anchors[i] == nil && overrides[i] == nil {
            let c = steps[i]
            if i < a, lights > 0 {
                let factor = 1 + lights * Double(a - i) / Double(a)
                let cap = 0.95 * MaxChroma.exact(L: c.L, h: c.h, gamut: .sRGB)
                out[i] = OKLCH(L: c.L, C: min(c.C * factor, cap), h: c.h).mapped(to: .sRGB)
            } else if i > a, darks > 0 {
                let shift = darks * RampSettings.warmDegrees * Double(i - a) / Double(last - a)
                let d = Hue.difference(from: c.h, to: RampSettings.warmHue)
                let h = Hue.normalised(c.h + (d < 0 ? -1 : 1) * min(shift, abs(d)))
                let cap = 0.95 * MaxChroma.exact(L: c.L, h: h, gamut: .sRGB)
                out[i] = OKLCH(L: c.L, C: min(c.C, cap), h: h).mapped(to: .sRGB)
            }
        }
        return out
    }

    /// The palette tone IDs of the anchors: the base anchor first, then the others by step.
    public var anchorToneIDs: [UUID] {
        var first: Int?
        if case .anchor(let step) = base { first = step }
        let rest = anchors.keys.filter { $0 != first }.sorted()
        return ((first.map { [$0] } ?? []) + rest).compactMap { anchors[$0]?.id }
    }

    /// The colour of a step: the override if there is one, else the computed step.
    public func color(at step: Int) -> OKLCH { overrides[step] ?? steps[step] }

    // Dictionaries are written as arrays sorted by step, so equal ramps always encode to equal bytes.
    struct AnchorEntry: Codable { let step: Int; let tone: Tone }
    struct OverrideEntry: Codable { let step: Int; let color: OKLCH }
    enum CodingKeys: String, CodingKey { case id, name, userNamed, kind, anchors, overrides, steps, base, settings }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        userNamed = try c.decode(Bool.self, forKey: .userNamed)
        kind = try c.decode(RampKind.self, forKey: .kind)
        let a = try c.decode([AnchorEntry].self, forKey: .anchors)
        anchors = Dictionary(a.map { ($0.step, $0.tone) }, uniquingKeysWith: { $1 })
        let o = try c.decode([OverrideEntry].self, forKey: .overrides)
        overrides = Dictionary(o.map { ($0.step, $0.color) }, uniquingKeysWith: { $1 })
        steps = try c.decode([OKLCH].self, forKey: .steps)
        base = try c.decode(RampBase.self, forKey: .base)
        settings = try c.decodeIfPresent(RampSettings.self, forKey: .settings) ?? RampSettings()
        // A file's ramp must be whole: one colour per step, anchors and overrides on its steps, the base anchor
        // present. Everything that reads a ramp (color(at:), computedSteps) relies on it.
        let range = 0..<settings.steps.rawValue
        var whole = steps.count == settings.steps.rawValue && anchors.keys.allSatisfy(range.contains)
            && overrides.keys.allSatisfy(range.contains)
        if case .anchor(let step) = base { whole = whole && anchors[step] != nil }
        guard whole else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath,
                                                    debugDescription: "ramp \(id) does not match its \(settings.steps.rawValue) steps"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(userNamed, forKey: .userNamed)
        try c.encode(kind, forKey: .kind)
        // Safe: keys come from the same dictionaries.
        try c.encode(anchors.keys.sorted().map { AnchorEntry(step: $0, tone: anchors[$0]!) }, forKey: .anchors)
        try c.encode(overrides.keys.sorted().map { OverrideEntry(step: $0, color: overrides[$0]!) }, forKey: .overrides)
        try c.encode(steps, forKey: .steps)
        try c.encode(base, forKey: .base)
        // Written only when not the defaults, so documents without settings keep their bytes.
        if settings != RampSettings() { try c.encode(settings, forKey: .settings) }
    }
}

/// A ramp and a step index from 0 (the lightest) to the ramp's step count (doc 05, 3.3).
public struct StepRef: Sendable, Hashable, Codable {
    public var rampID: String
    public var step: Int

    public init(rampID: String, step: Int) {
        self.rampID = rampID
        self.step = step
    }
}

/// A semantic token (doc 05, 4). It never holds a colour, only references.
public struct SemanticToken: Sendable, Hashable, Codable {
    /// The default name for the default tokens, "custom-N" for added ones. Never changes, also not on rename.
    public let id: String
    public var name: String
    public var light: StepRef
    public var dark: StepRef
    /// WCAG 2 ratio, nil when the token has no contrast target.
    public var target: Double?
    /// Token IDs this token is measured against.
    public var measuredAgainst: [String]
    public var pinned: Bool
    /// The designer chose the light ref (repoint, applied suggestion, custom token); a rebuild keeps it (doc 05, 4.2).
    public var userSetLight: Bool
    /// The same for the dark ref.
    public var userSetDark: Bool

    public init(id: String, name: String, light: StepRef, dark: StepRef, target: Double?, measuredAgainst: [String],
                pinned: Bool = false, userSetLight: Bool = false, userSetDark: Bool = false) {
        self.id = id
        self.name = name
        self.light = light
        self.dark = dark
        self.target = target
        self.measuredAgainst = measuredAgainst
        self.pinned = pinned
        self.userSetLight = userSetLight
        self.userSetDark = userSetDark
    }

    public func userSet(_ mode: Mode) -> Bool { mode == .light ? userSetLight : userSetDark }

    public func ref(_ mode: Mode) -> StepRef { mode == .light ? light : dark }
}

public struct Notice: Sendable, Hashable, Codable {
    public enum Kind: String, Sendable, Hashable, Codable {
        /// The accent role tone is near-neutral, synthesised or not on a palette ramp, so A is the neutral ramp.
        case accentOnNeutral
        /// A moved token landed on a step another token uses.
        case sharedStep = "shared-step"
        /// A token does not reach its target (ramp end or pinned).
        case fails
        /// Enforcement moved a token along its ramp.
        case moved
        /// Carried across a palette change (doc 05, 4.2): a kept ramp needed a new name.
        case rampRenamed = "ramp-renamed"
        /// Carried across a palette change: a hand-edited step became an anchor, so the edit was dropped.
        case overrideDropped = "override-dropped"
        /// Carried across a palette change: a user-set ref lost its ramp and went back to the default.
        case tokenReset = "token-reset"
        /// A ramp's step count changed, so a ref on it moved to the step of nearest lightness (doc 05, 3.3).
        case stepsChanged = "steps-changed"

        /// Rebuilt by every enforcement run; the other kinds are kept until the next build or rebuild.
        var isEnforcement: Bool { self == .sharedStep || self == .fails || self == .moved }
    }

    public let kind: Kind
    public let message: String

    public init(kind: Kind, message: String) {
        self.kind = kind
        self.message = message
    }
}

/// Why an edit was refused. `message` is a plain sentence for the designer.
public enum TokenError: Error, Sendable, Hashable, Codable {
    case unknownRamp(String)
    case unknownToken(String)
    case stepOutOfRange(Int)
    case neutralRename
    case invalidName(String, reason: String)
    case reservedName(String)
    /// A ramp name ending in "-fill", kept for the dark fill ramps (doc 05 4.3).
    case fillName(String)
    case duplicateName(String)
    case unknownMeasuredAgainst(String)
    case noOverride(rampID: String, step: Int)
    case invalidPrefix(String)
    case invalidSelector(String)
    case tailwindNameCollision(String)

    /// Audit 4, A39: names are quoted with curly quotes (“…”), as StoreError does; the selector example stays code.
    public var message: String {
        switch self {
        case .unknownRamp(let id): "There is no ramp with the ID \(id)."
        case .unknownToken(let id): "There is no token with the ID \(id)."
        case .stepOutOfRange(let s): "Step \(s) does not exist on this ramp."
        case .neutralRename: "The neutral ramp is always called neutral."
        case .invalidName(let name, let reason): "\u{201C}\(name)\u{201D} can’t be used: \(reason)."
        case .reservedName(let name): "\u{201C}\(name)\u{201D} is reserved for semantic tokens."
        case .fillName: "Names ending in -fill are kept for dark fill colours."
        case .duplicateName(let name): "\u{201C}\(name)\u{201D} is already in use."
        case .unknownMeasuredAgainst(let id): "There is no token with the ID \(id) to measure against."
        case .noOverride(let id, let step): "Step \(step) of \(id) is not hand-edited."
        case .invalidPrefix(let p): "\u{201C}\(p)\u{201D} can’t be a prefix: use lowercase letters, digits and hyphens, starting with a letter."
        case .invalidSelector(let s): "\u{201C}\(s)\u{201D} is not an attribute selector such as [data-theme=\"dark\"]."
        case .tailwindNameCollision(let n): "The Tailwind name \u{201C}\(n)\u{201D} is already used by another token or a ramp step."
        }
    }
}
