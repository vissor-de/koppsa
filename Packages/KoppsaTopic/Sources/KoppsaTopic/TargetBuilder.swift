import Foundation

/// Combines matched words into mood targets (doc 03, 6.3, 7 and 8.3).
public enum TargetBuilder {
    static let minTolerance = 0.02
    static let fitInStrength = 0.7
    static let standOutWidening = 15.0
    static let brandWords: Set<String> = ["brand", "logo", "identity"]
    static let accentChromaLimit = 0.06

    /// One word's contribution after its modifier.
    struct Contribution {
        let id: String
        let axes: [Axis: AxisTarget]
        let preferred: [HueArc]
        let excluded: [HueArc]
        let accent: Bool
    }

    public static func build(_ parse: ParseResult, data: TopicData, lens: LensMode = .mixed) -> TopicTargets {
        let words = parse.matched.compactMap { m -> Contribution? in
            guard m.kind == .vocabulary, let e = data.vocabulary.first(where: { $0.id == m.id }) else { return nil }
            return contribution(e, modifier: m.modifier)
        }
        let brand = hasBrandWord(parse.text)
        let plain = combine(words, sourceWords: parse.matched, brand: brand, lens: .plain)

        // The leading industry: the longest span, ties to the first in the text.
        let industries = parse.matched.filter { $0.kind == .industry }
        guard let lead = industries.enumerated().max(by: { a, b in
            a.element.span.length != b.element.span.length ? a.element.span.length < b.element.span.length : a.offset > b.offset
        })?.element, let entry = data.industries.first(where: { $0.id == lead.id }) else {
            return TopicTargets(industry: nil, otherIndustries: [], lens: lens, fitIn: nil, standOut: nil, plain: plain)
        }
        let others = industries.map(\.id).filter { $0 != lead.id }

        var fitIn: MoodTarget?, standOut: MoodTarget?
        if lens != .standOut {
            let industryWord = Contribution(
                id: entry.id,
                axes: entry.conventionalAxes.mapValues {
                    AxisTarget(ideal: $0.ideal, tolerance: $0.tolerance, strength: $0.strength * fitInStrength)
                },
                preferred: entry.conventionalHues, excluded: [], accent: false
            )
            fitIn = combine(words + [industryWord], sourceWords: parse.matched, brand: brand, lens: .fitIn)
        }
        if lens != .fitIn {
            let widened = entry.conventionalHues.map {
                HueArc(from: normalised($0.from - standOutWidening), to: normalised($0.to + standOutWidening), weight: $0.weight)
            }
            let industryWord = Contribution(id: entry.id, axes: [:], preferred: [], excluded: widened, accent: false)
            standOut = combine(words + [industryWord], sourceWords: parse.matched, brand: brand, lens: .standOut)
        }
        return TopicTargets(industry: entry.id, otherIndustries: others, lens: lens, fitIn: fitIn, standOut: standOut, plain: plain)
    }

    // MARK: - Modifiers (6.3)

    static func contribution(_ e: VocabularyEntry, modifier: Modifier) -> Contribution {
        var axes = e.axes
        var preferred = e.hues, excluded = [HueArc]()
        switch modifier {
        case .none:
            break
        case .very:
            axes = axes.mapValues { AxisTarget(ideal: $0.ideal, tolerance: $0.tolerance * 0.7, strength: min(1, $0.strength * 1.5)) }
        case .slightly:
            axes = axes.mapValues { AxisTarget(ideal: $0.ideal, tolerance: $0.tolerance, strength: $0.strength * 0.5) }
        case .not:
            for (axis, t) in axes {
                let mirrored = 2 * axis.neutralPoint - t.ideal
                let ideal = min(max(mirrored, axis.scale.lowerBound), axis.scale.upperBound)
                axes[axis] = AxisTarget(ideal: ideal, tolerance: t.tolerance, strength: t.strength)
            }
            excluded = preferred
            preferred = []
        }
        // A negated word does not ask for an accent.
        return Contribution(id: e.id, axes: axes, preferred: preferred, excluded: excluded, accent: e.accent && modifier != .not)
    }

    // MARK: - Combining (7)

    static func combine(_ words: [Contribution], sourceWords: [MatchedTerm], brand: Bool, lens: TargetLens = .plain) -> MoodTarget {
        var axes = [Axis: AxisTarget](), conflicts = [Conflict]()
        for axis in Axis.allCases {
            let parts = words.compactMap { w in w.axes[axis].map { (id: w.id, t: $0) } }
            guard !parts.isEmpty else { continue }
            let lows = parts.map { $0.t.ideal - $0.t.tolerance }, highs = parts.map { $0.t.ideal + $0.t.tolerance }
            // Safe: parts is not empty (guarded above), so lows and highs are not empty.
            let overlap = lows.max()! <= highs.min()!  // every pair overlaps exactly when the intersection is non-empty
            let total = parts.reduce(0) { $0 + $1.t.strength }
            let ideal = total > 0
                ? parts.reduce(0) { $0 + $1.t.strength * $1.t.ideal } / total
                : parts.reduce(0) { $0 + $1.t.ideal } / Double(parts.count)
            let maxStrength = parts.map(\.t.strength).max()!
            if overlap {
                let tolerance = max(minTolerance, (highs.min()! - lows.max()!) / 2)
                axes[axis] = AxisTarget(ideal: ideal, tolerance: tolerance, strength: maxStrength)
            } else {
                axes[axis] = AxisTarget(ideal: ideal, tolerance: parts.map(\.t.tolerance).max()!, strength: maxStrength * 0.8)
                let lower = parts.filter { $0.t.ideal < ideal }, upper = parts.filter { $0.t.ideal >= ideal }
                let lowSum = lower.reduce(0) { $0 + $1.t.strength }, highSum = upper.reduce(0) { $0 + $1.t.strength }
                let lowerIDs = lower.map(\.id), upperIDs = upper.map(\.id)
                conflicts.append(Conflict(axis: axis, lower: lowerIDs, upper: upperIDs, leaning: lowSum >= highSum ? lowerIDs : upperIDs))
            }
        }

        let excluded = mergeArcs(words.flatMap(\.excluded))
        let preferred = subtract(mergeArcs(words.flatMap(\.preferred)), excluded: excluded)
        let lowChroma = (axes[.chroma]?.ideal).map { $0 < accentChromaLimit } ?? false
        let accent = words.contains(where: \.accent) || (lowChroma && brand)
        return MoodTarget(axes: axes, preferredHues: preferred, excludedHues: excluded, wantsAccent: accent,
                          sourceWords: sourceWords, conflicts: conflicts, matchedIDs: words.map(\.id), lens: lens)
    }

    static func hasBrandWord(_ text: String) -> Bool {
        let words = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split { !($0.isLetter || $0.isNumber) }
        return words.contains { brandWords.contains(String($0)) }
    }

    // MARK: - Hue arcs

    static func normalised(_ h: Double) -> Double {
        let r = h.truncatingRemainder(dividingBy: 360)
        return r < 0 ? r + 360 : r
    }

    /// An arc as one or two linear pieces inside 0...360.
    static func pieces(_ a: HueArc) -> [(Double, Double)] {
        a.from <= a.to ? [(a.from, a.to)] : [(a.from, 360), (0, a.to)]
    }

    /// Merges overlapping arcs (touching counts); weights add, capped at 1. Pieces that meet at 0°/360° join into
    /// one wrapping arc. Sorted by start.
    public static func mergeArcs(_ arcs: [HueArc]) -> [HueArc] {
        var segs = arcs.flatMap { a in pieces(a).map { (lo: $0.0, hi: $0.1, w: a.weight) } }.sorted { $0.lo < $1.lo }
        var merged = [(lo: Double, hi: Double, w: Double)]()
        for s in segs {
            if let last = merged.last, s.lo <= last.hi {
                merged[merged.count - 1] = (last.lo, max(last.hi, s.hi), min(1, last.w + s.w))
            } else {
                merged.append(s)
            }
        }
        segs = merged
        // Safe: count > 1 is checked first.
        if segs.count > 1, segs.first!.lo == 0, segs.last!.hi == 360 {
            let first = segs.removeFirst(), last = segs.removeLast()
            segs.append((last.lo, first.hi, max(first.w, last.w)))  // one arc that wraps
        }
        return segs.map { HueArc(from: $0.lo, to: $0.hi, weight: $0.w) }.sorted { $0.from < $1.from }
    }

    /// Cuts every part of `arcs` that falls inside an excluded arc.
    public static func subtract(_ arcs: [HueArc], excluded: [HueArc]) -> [HueArc] {
        let cuts = excluded.flatMap(pieces)
        var out = [HueArc]()
        for a in arcs {
            var parts = pieces(a)
            for (clo, chi) in cuts {
                parts = parts.flatMap { lo, hi -> [(Double, Double)] in
                    guard clo < hi, chi > lo else { return [(lo, hi)] }  // no overlap
                    var keep = [(Double, Double)]()
                    if lo < clo { keep.append((lo, clo)) }
                    if chi < hi { keep.append((chi, hi)) }
                    return keep
                }
            }
            out += parts.map { HueArc(from: $0.0, to: $0.1, weight: a.weight) }
        }
        return out.sorted { $0.from < $1.from }
    }
}
