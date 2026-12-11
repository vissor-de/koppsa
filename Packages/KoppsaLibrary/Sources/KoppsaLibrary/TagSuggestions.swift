import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

/// One suggested tag (doc 04, 4.2). `score` is the doc 03 9.2 score for words, the hue coverage for fit industries
/// and the score against the conventional axes for stand-out industries. `lens` is set for industries only; `weak`
/// marks words added by the top-up although they do not fit.
public struct TagSuggestion: Sendable, Hashable, Codable {
    public let facet: Facet
    public let id: String
    public let score: Double
    public let lens: LensValue?
    public let weak: Bool

    public init(facet: Facet, id: String, score: Double, lens: LensValue?, weak: Bool = false) {
        self.facet = facet
        self.id = id
        self.score = score
        self.lens = lens
        self.weak = weak
    }
}

/// Tag suggestions for curator mode (doc 04, 4.2). They are only returned, never applied.
public enum TagSuggestions {
    public static let wordLimit = 8
    public static let industryLimit = 3
    /// Words and industries fit when every axis they set has d <= 0.5 (within 1.5 × tolerance).
    public static let maxD = 0.5
    public static let minMoods = 2
    /// An industry is suggested as fit from this share of chromatic weight inside its conventional hues.
    public static let fitCoverage = 0.40
    static let chromaticMin = 0.04

    /// The top 8 fitting words grouped in Facet order, best first inside a facet; then the weak top-up words; then
    /// at most 3 industries.
    public static func suggest(for palette: Palette, data: TopicData) -> [TagSuggestion] {
        let values = Proposals.axisValues(of: palette)
        struct Ranked { let facet: Facet; let id: String; let score: Double; let fits: Bool }
        var ranked = [Ranked]()
        for v in data.vocabulary {
            guard let facet = Facet(rawValue: v.group.rawValue) else { continue }
            let target = LibraryValidator.singleWordTarget(v.id, data: data)
            let s = Proposals.score(palette, target: target, library: false)
            let fits = axesFit(values, target.axes) && breach(palette, target.excludedHues) == 0
            ranked.append(Ranked(facet: facet, id: v.id, score: s, fits: fits))
        }
        ranked.sort { $0.score != $1.score ? $0.score > $1.score : $0.id < $1.id }

        // Safe: allCases has no duplicates.
        let order = Dictionary(uniqueKeysWithValues: Facet.allCases.enumerated().map { ($0.element, $0.offset) })
        let top = ranked.filter(\.fits).prefix(wordLimit).sorted { a, b in
            // Safe: order is built from Facet.allCases.
            if a.facet != b.facet { return order[a.facet]! < order[b.facet]! }
            return a.score != b.score ? a.score > b.score : a.id < b.id
        }
        var result = top.map { TagSuggestion(facet: $0.facet, id: $0.id, score: $0.score, lens: nil) }

        // Top-up (weak): moods to 2, then one non-mood word when there is none.
        var chosen = Set(top.map(\.id))
        var moods = top.filter { $0.facet == .mood }.count
        for r in ranked where moods < minMoods && r.facet == .mood && !chosen.contains(r.id) {
            result.append(TagSuggestion(facet: r.facet, id: r.id, score: r.score, lens: nil, weak: true))
            chosen.insert(r.id)
            moods += 1
        }
        if !top.contains(where: { $0.facet != .mood }),
           let r = ranked.first(where: { $0.facet != .mood && !chosen.contains($0.id) }) {
            result.append(TagSuggestion(facet: r.facet, id: r.id, score: r.score, lens: nil, weak: true))
        }

        // Industries: fit by coverage, then stand-out by score against the conventional axes, then id; at most 3.
        var fit = [TagSuggestion](), out = [TagSuggestion]()
        for industry in data.industries where axesFit(values, industry.conventionalAxes) {
            let c = coverage(palette, arcs: industry.conventionalHues)
            if c >= fitCoverage {
                fit.append(TagSuggestion(facet: .industry, id: industry.id, score: c, lens: .fit))
            } else if c == 0 {
                let target = MoodTarget(axes: industry.conventionalAxes, preferredHues: [], excludedHues: [], wantsAccent: false,
                                        sourceWords: [], conflicts: [])
                out.append(TagSuggestion(facet: .industry, id: industry.id, score: Proposals.score(palette, target: target, library: false),
                                         lens: .standOut))
            }
        }
        let byScore: (TagSuggestion, TagSuggestion) -> Bool = { $0.score != $1.score ? $0.score > $1.score : $0.id < $1.id }
        result += Array((fit.sorted(by: byScore) + out.sorted(by: byScore)).prefix(industryLimit))
        return result
    }

    /// d = max(0, |value - ideal| - tolerance) / tolerance <= 0.5 on every axis.
    static func axesFit(_ values: [Axis: Double], _ axes: [Axis: AxisTarget]) -> Bool {
        axes.allSatisfy { axis, t in
            let tol = max(t.tolerance, 1e-9)
            // Safe: axisValues fills every Axis case.
            return max(0, abs(values[axis]! - t.ideal) - t.tolerance) / tol <= maxD + 1e-12
        }
    }

    /// Share of the chromatic weight inside the arcs (the hueBreach of doc 03, 9.2 when the arcs are excluded hues).
    static func breach(_ palette: Palette, _ excluded: [HueArc]) -> Double { coverage(palette, arcs: excluded) }

    /// Share of the palette's chromatic weight (tones with C >= 0.04) whose hue lies inside any of the arcs;
    /// 0 when the palette has no chromatic tone.
    public static func coverage(_ palette: Palette, arcs: [HueArc]) -> Double {
        let tones = palette.normalisedWeights().tones.filter { $0.color.C >= chromaticMin }
        let total = tones.reduce(0) { $0 + $1.weight }
        guard total > 0 else { return 0 }
        return tones.filter { t in arcs.contains { $0.contains(t.color.h) } }.reduce(0) { $0 + $1.weight } / total
    }
}
