import Foundation
import KoppsaColor
import KoppsaEngine

/// Proposal labels (doc 03, 10): modifier + hue name, the modifier relative to the other proposals in the group.
enum Labels {
    /// Each axis's spread is at least this share of its scale width.
    static let minSpreadShare = 0.08
    static let minZ = 0.5

    typealias Item = (palette: Palette, values: [Axis: Double], target: MoodTarget, group: Int)

    /// Labels in order; `failed` is the first item for which no free label was found (it got a duplicate).
    static func labels(_ items: [Item], naming: Naming) -> (labels: [String], failed: Int?) {
        let axes = Axis.allCases.filter { naming.modifiers[$0] != nil }

        // Set statistics per group: mean and spread per axis.
        var stats = [Int: [Axis: (mean: Double, spread: Double)]]()
        for g in Set(items.map(\.group)) {
            let members = items.filter { $0.group == g }
            var s = [Axis: (Double, Double)]()
            for axis in axes {
                // Safe: axisValues fills every Axis case.
                let v = members.map { $0.values[axis]! }
                let mean = v.reduce(0, +) / Double(v.count)
                let sd = (v.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(v.count)).squareRoot()
                let width = axis.scale.upperBound - axis.scale.lowerBound
                s[axis] = (mean, max(sd, minSpreadShare * width))
            }
            stats[g] = s
        }

        var used = Set<String>()
        var labels = [String]()
        var failed: Int?
        for (i, item) in items.enumerated() {
            // Safe: stats is built for every group of items.
            let words = modifiers(item, axes: axes, stats: stats[item.group]!, naming: naming)
            let names = toneNames(item.palette, naming: naming)
            var options = [String]()
            for name in names.prefix(2) {
                options += (words + [naming.fallbackModifier]).map { "\($0) \(name)" }
            }
            if let free = options.first(where: { !used.contains($0) }) {
                labels.append(free)
                used.insert(free)
            } else {
                labels.append(options[0])
                if failed == nil { failed = i }
            }
        }
        return (labels, failed)
    }

    /// Allowed modifier words with |z| >= 0.5, by |z| descending (ties in axis order).
    static func modifiers(_ item: Item, axes: [Axis], stats: [Axis: (mean: Double, spread: Double)], naming: Naming) -> [String] {
        var found = [(z: Double, order: Int, word: String)]()
        for (k, axis) in axes.enumerated() {
            // Safe: stats is built for every Axis case.
            let s = stats[axis]!
            let z = (item.values[axis]! - s.mean) / s.spread
            guard abs(z) >= minZ else { continue }
            let higher = z > 0
            if let ideal = item.target.axes[axis]?.ideal {
                // Direction rule: only the word pointing the same way as the target ideal from the scale midpoint.
                let mid = (axis.scale.lowerBound + axis.scale.upperBound) / 2
                if ideal > mid && !higher { continue }
                if ideal < mid && higher { continue }
            }
            // naming.json may leave an axis without words: no modifier from it.
            guard let w = naming.modifiers[axis] else { continue }
            found.append((abs(z), k, higher ? w.higher : w.lower))
        }
        return found.sorted { $0.z != $1.z ? $0.z > $1.z : $0.order < $1.order }.map(\.word)
    }

    /// "More like this" (doc 03, 10.2): modifiers relative to the chosen proposal; nil when no label is free.
    static func moreLikeLabel(_ p: Palette, values: [Axis: Double], reference: [Axis: Double], original: MoodTarget,
                              naming: Naming, used: Set<String>) -> String? {
        var found = [(z: Double, order: Int, word: String)]()
        for (k, axis) in Axis.allCases.filter({ naming.modifiers[$0] != nil }).enumerated() {
            let width = axis.scale.upperBound - axis.scale.lowerBound
            // Safe: axisValues fills every Axis case.
            let z = (values[axis]! - reference[axis]!) / (minSpreadShare * width)
            guard abs(z) >= minZ else { continue }
            let higher = z > 0
            if let ideal = original.axes[axis]?.ideal {
                let mid = (axis.scale.lowerBound + axis.scale.upperBound) / 2
                if ideal > mid && !higher { continue }
                if ideal < mid && higher { continue }
            }
            // naming.json may leave an axis without words: no modifier from it.
            guard let w = naming.modifiers[axis] else { continue }
            found.append((abs(z), k, higher ? w.higher : w.lower))
        }
        let words = found.sorted { $0.z != $1.z ? $0.z > $1.z : $0.order < $1.order }.map(\.word) + [naming.fallbackModifier]
        for name in toneNames(p, naming: naming).prefix(2) {
            for word in words where !used.contains("\(word) \(name)") { return "\(word) \(name)" }
        }
        return nil
    }

    /// Whether a modifier word goes against the target direction on its axis (used by tests).
    static func isAgainstTarget(_ word: String, target: MoodTarget, naming: Naming) -> Bool {
        for (axis, w) in naming.modifiers {
            guard let ideal = target.axes[axis]?.ideal else { continue }
            let mid = (axis.scale.lowerBound + axis.scale.upperBound) / 2
            if word == w.higher && ideal < mid { return true }
            if word == w.lower && ideal > mid { return true }
        }
        return false
    }

    /// Names of the chromatic tones (C >= 0.04) by weight, largest first; the lightness name when there are none.
    static func toneNames(_ p: Palette, naming: Naming) -> [String] {
        let chromatic = p.tones.enumerated().filter { $0.element.color.C >= Proposals.chromaticMin }
            .sorted { $0.element.weight != $1.element.weight ? $0.element.weight > $1.element.weight : $0.offset < $1.offset }
        guard !chromatic.isEmpty else {
            let L = p.signature.Lmean
            let names = naming.lightnessNames
            // Safe: naming.json is bundled and tests check its name lists are not empty.
            return [(names.first { L >= $0.from && L < $0.to } ?? names.last!).name]
        }
        return chromatic.map { toneName($0.element.color, naming: naming) }
    }

    static func hueName(_ p: Palette, naming: Naming) -> String { toneNames(p, naming: naming)[0] }

    /// A tone's name from its colour alone (doc 03 10.1, revised). Below the chromatic threshold a colour is a
    /// neutral and takes a lightness name (charcoal, stone, fog, paper), never a hue word. Otherwise its hue sector
    /// gives the word: deep when dark (yellows, olives and greens read dark up to L 0.62, oranges up to 0.50, the
    /// rest below 0.40), pale when light and soft (L 0.68 and up below C 0.10), vivid when near the most chroma sRGB
    /// holds there, else muted.
    static func toneName(_ c: OKLCH, naming: Naming) -> String {
        if c.C < Proposals.chromaticMin { return lightnessName(c.L, naming: naming) }
        let h = Hue.normalised(c.h)
        // Safe: naming.json is bundled and tests check its hue sectors are not empty.
        let sector = naming.hueSectors.first { h >= $0.from && h < $0.to } ?? naming.hueSectors.last!
        if c.L < deepBelow(hue: h) { return sector.deep }
        if c.L >= 0.68 && c.C < 0.10 { return sector.pale }
        if c.C >= 0.06 && c.C >= 0.6 * MaxChroma.exact(L: c.L, h: c.h, gamut: .sRGB) { return sector.vivid }
        return sector.muted
    }

    /// The lightness below which a hue reads as its deep name: yellows and greens turn olive and moss well before
    /// other hues look dark.
    static func deepBelow(hue h: Double) -> Double {
        switch h {
        case 60..<150: 0.62
        case 30..<60: 0.50
        default: 0.40
        }
    }

    static func lightnessName(_ L: Double, naming: Naming) -> String {
        let names = naming.lightnessNames
        // Safe: naming.json is bundled and tests check its name lists are not empty.
        return (names.first { L >= $0.from && L < $0.to } ?? (L < 0.5 ? names.first! : names.last!)).name
    }

    /// One name per colour, none twice: a name several colours share gets a qualifier by lightness, lightest
    /// first ("pale", "light", the plain name, "dark", "deep"); anything still shared gets a number.
    static func uniqueToneNames(_ colours: [OKLCH], naming: Naming, taken: Set<String> = []) -> [String] {
        var names = colours.map { toneName($0, naming: naming) }
        let groups = Dictionary(grouping: names.indices, by: { names[$0] })
        for (name, members) in groups where members.count > 1 || taken.contains(name) {
            let order = members.sorted { colours[$0].L != colours[$1].L ? colours[$0].L > colours[$1].L : $0 < $1 }
            let words: [String] = switch order.count {
            case 1: ["deep"]
            case 2: ["pale", "deep"]
            case 3: ["pale", "", "deep"]
            case 4: ["pale", "light", "dark", "deep"]
            default: ["pale", "light", ""] + Array(repeating: "dark", count: order.count - 4) + ["deep"]
            }
            for (k, i) in order.enumerated() {
                let w = words[min(k, words.count - 1)]
                names[i] = w.isEmpty || name.hasPrefix(w + " ") ? name : "\(w) \(name)"
            }
        }
        // Anything still shared (or taken by a name the user gave): a number.
        var seen = taken
        for i in names.indices {
            if seen.contains(names[i]) {
                var n = 2
                while seen.contains("\(names[i]) \(n)") { n += 1 }
                names[i] = "\(names[i]) \(n)"
            }
            seen.insert(names[i])
        }
        return names
    }

    /// The colour's broad family, for checks: neutral, or the hue family its name belongs to.
    static func family(_ c: OKLCH) -> ColourFamily {
        if c.C < Proposals.chromaticMin { return .neutral }
        switch Hue.normalised(c.h) {
        case ..<30: return .red
        case ..<60: return .orange
        case ..<90: return .yellow
        case ..<120: return c.L < deepBelow(hue: 100) ? .olive : .yellow
        case ..<180: return .green
        case ..<210: return .teal
        case ..<270: return .blue
        case ..<330: return .violet
        default: return .pink
        }
    }
}

/// The broad family of a colour (PaletteLabel.family).
public enum ColourFamily: String, Sendable, Hashable, CaseIterable {
    case neutral, red, orange, yellow, olive, green, teal, blue, violet, pink
}

/// Public view of the label parts other packages need (the library build, doc 04, 6). Same functions as the
/// proposal labels, so the two can never disagree.
public enum PaletteLabel {
    /// The hue-name part of a doc 03 label: the name of the heaviest chromatic tone (C >= 0.04), or the lightness
    /// name when there is none.
    public static func hueName(_ p: Palette, naming: Naming) -> String { Labels.hueName(p, naming: naming) }

    /// The doc 03 10.1 name of one tone: its hue sector's deep, pale, vivid or muted name.
    public static func toneName(_ c: OKLCH, naming: Naming) -> String { Labels.toneName(c, naming: naming) }

    /// Names for the tones of one palette, from their colours, none twice ("pale", "deep" and so on tell apart
    /// tones that would share one). `taken`: names the user gave other tones, which these avoid.
    public static func toneNames(_ colours: [OKLCH], naming: Naming, taken: Set<String> = []) -> [String] {
        Labels.uniqueToneNames(colours, naming: naming, taken: taken)
    }

    /// The colour's broad family: neutral below the chromatic threshold, else its hue family.
    public static func family(_ c: OKLCH) -> ColourFamily { Labels.family(c) }

    /// Share of tones with C <= 0.03 (doc 03, 2), as the neutral axis uses it.
    public static func neutralShare(_ p: Palette) -> Double {
        Double(p.tones.filter { $0.color.C <= Proposals.neutralMax }.count) / Double(p.tones.count)
    }
}
