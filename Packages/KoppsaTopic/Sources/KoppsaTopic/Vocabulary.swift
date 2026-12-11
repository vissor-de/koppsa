import Foundation

public enum VocabularyGroup: String, Sendable, Hashable, Codable, CaseIterable {
    case mood, audience, light, season, material, place, era
}

/// One word entry of vocabulary.json (doc 03, section 4).
public struct VocabularyEntry: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var group: VocabularyGroup
    public var forms: [String]
    public var axes: [Axis: AxisTarget]
    public var hues: [HueArc]
    public var accent: Bool
    public var opposes: [String]

    public init(
        id: String, group: VocabularyGroup, forms: [String], axes: [Axis: AxisTarget],
        hues: [HueArc], accent: Bool, opposes: [String]
    ) {
        self.id = id
        self.group = group
        self.forms = forms
        self.axes = axes
        self.hues = hues
        self.accent = accent
        self.opposes = opposes
    }
}

/// One entry of industries.json (doc 03, section 8.1).
public struct IndustryEntry: Sendable, Hashable, Codable, Identifiable {
    public var id: String
    public var forms: [String]
    public var conventionalHues: [HueArc]
    public var conventionalAxes: [Axis: AxisTarget]
    public var summary: String
    /// What the field calls a match (screen 04 "mount fuji · place"); absent for a business category.
    public var group: VocabularyGroup?
    /// The category's name in the lens bar ("Mountains usually look like …", screen 04); absent: the word typed.
    public var title: String?

    public init(id: String, forms: [String], conventionalHues: [HueArc], conventionalAxes: [Axis: AxisTarget], summary: String,
                group: VocabularyGroup? = nil, title: String? = nil) {
        self.id = id
        self.forms = forms
        self.conventionalHues = conventionalHues
        self.conventionalAxes = conventionalAxes
        self.summary = summary
        self.group = group
        self.title = title
    }
}

/// naming.json (doc 03, section 10).
public struct Naming: Sendable, Hashable, Codable {
    /// Twelve 30° sectors, each with a name per variant.
    public var hueSectors: [HueSector]
    /// Names by Lmean when no tone has C >= 0.04.
    public var lightnessNames: [LightnessName]
    /// The word for a proposal that sits higher or lower than the target on an axis.
    public var modifiers: [Axis: ModifierWords]
    /// The modifier when no axis differs by more than half a tolerance (doc 03, 10.2).
    public var fallbackModifier: String

    public init(
        hueSectors: [HueSector], lightnessNames: [LightnessName], modifiers: [Axis: ModifierWords], fallbackModifier: String
    ) {
        self.hueSectors = hueSectors
        self.lightnessNames = lightnessNames
        self.modifiers = modifiers
        self.fallbackModifier = fallbackModifier
    }
}

public struct HueSector: Sendable, Hashable, Codable {
    public var from: Double
    public var to: Double
    public var deep: String
    public var vivid: String
    public var muted: String
    public var pale: String

    public init(from: Double, to: Double, deep: String, vivid: String, muted: String, pale: String) {
        self.from = from
        self.to = to
        self.deep = deep
        self.vivid = vivid
        self.muted = muted
        self.pale = pale
    }
}

/// A lightness name for Lmean in from..<to (the last one includes 1).
public struct LightnessName: Sendable, Hashable, Codable {
    public var name: String
    public var from: Double
    public var to: Double

    public init(name: String, from: Double, to: Double) {
        self.name = name
        self.from = from
        self.to = to
    }
}

public struct ModifierWords: Sendable, Hashable, Codable {
    public var higher: String
    public var lower: String

    public init(higher: String, lower: String) {
        self.higher = higher
        self.lower = lower
    }
}
