import Foundation

/// Two sides of matched words pulling against each other on one axis (doc 03, 7).
public struct Conflict: Sendable, Hashable, Codable {
    public let axis: Axis
    /// Word IDs whose ideal is below the combined ideal.
    public let lower: [String]
    public let upper: [String]
    /// The side with the larger summed strength (a tie goes to lower).
    public let leaning: [String]

    public init(axis: Axis, lower: [String], upper: [String], leaning: [String]) {
        self.axis = axis
        self.lower = lower
        self.upper = upper
        self.leaning = leaning
    }
}

/// Which lens a target was built for (doc 03, 8.3): no industry, or the fit-in or stand-out side of one.
public enum TargetLens: String, Sendable, Hashable, Codable, CaseIterable {
    case plain, fitIn, standOut
}

/// What proposals are scored against (doc 03, 3). Axes no word touched are left out.
public struct MoodTarget: Sendable, Hashable, Codable {
    public var axes: [Axis: AxisTarget]
    public var preferredHues: [HueArc]
    public var excludedHues: [HueArc]
    public var wantsAccent: Bool
    public var sourceWords: [MatchedTerm]
    public var conflicts: [Conflict]
    /// The vocabulary and industry IDs that set this target, in text order (the industry last).
    public var matchedIDs: [String]
    public var lens: TargetLens

    public init(
        axes: [Axis: AxisTarget], preferredHues: [HueArc], excludedHues: [HueArc],
        wantsAccent: Bool, sourceWords: [MatchedTerm], conflicts: [Conflict],
        matchedIDs: [String] = [], lens: TargetLens = .plain
    ) {
        self.axes = axes
        self.preferredHues = preferredHues
        self.excludedHues = excludedHues
        self.wantsAccent = wantsAccent
        self.sourceWords = sourceWords
        self.conflicts = conflicts
        self.matchedIDs = matchedIDs
        self.lens = lens
    }
}

public enum LensMode: String, Sendable, Hashable, Codable, CaseIterable {
    case fitIn, mixed, standOut
}

/// The targets for one topic text (doc 03, 8.3).
public struct TopicTargets: Sendable, Hashable, Codable {
    /// The leading industry, if any.
    public let industry: String?
    public let otherIndustries: [String]
    public let lens: LensMode
    /// Set when the lens mode is fitIn or mixed and an industry matched.
    public let fitIn: MoodTarget?
    /// Set when the lens mode is standOut or mixed and an industry matched.
    public let standOut: MoodTarget?
    /// The target from the words alone (used when no industry matched).
    public let plain: MoodTarget

    public init(industry: String?, otherIndustries: [String], lens: LensMode, fitIn: MoodTarget?, standOut: MoodTarget?, plain: MoodTarget) {
        self.industry = industry
        self.otherIndustries = otherIndustries
        self.lens = lens
        self.fitIn = fitIn
        self.standOut = standOut
        self.plain = plain
    }
}
