import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic

extension TokenSystem {
    /// Tones with C above this get their own (or a shared) palette ramp; the rest fold into the neutral ramp.
    public static let nearNeutralMax = 0.03
    /// Two tones share a ramp when their hues are within this many degrees …
    public static let shareHue = 15.0
    /// … and their chromas within this.
    public static let shareChroma = 0.04
    /// Minimum L drop per step between anchors (doc 02, 11.5).
    public static let minStepL = 0.015

    public static let accentNotice = "accent sits on the neutral ramp"

    /// A near-neutral background at least this light anchors the neutral ramp at step 50 (the roles' light ground,
    /// doc 02 10.1 rule 1).
    public static let lightBackgroundMin = 0.85

    /// The token system of a palette (doc 05, 3 and 4). Works on the displayed palette (dials applied), as the roles
    /// do.
    public static func build(palette: Palette, roles: RoleMap, naming: Naming) -> TokenSystem {
        let (ramps, accent) = buildRamps(palette: palette, roles: roles, naming: naming)
        let accentRamp = accent.map { ramps[$0].id } ?? "neutral"
        let notices = accentRamp == "neutral" ? [Notice(kind: .accentOnNeutral, message: accentNotice)] : []
        return TokenSystem(ramps: ramps, semantic: defaultTokens(accent: accentRamp), notices: notices)
    }

    /// The ramps of a palette ("ramp-1" … in order, default names, then neutral) and the index of the accent ramp,
    /// nil when the accent sits on the neutral ramp.
    static func buildRamps(palette: Palette, roles: RoleMap, naming: Naming) -> (ramps: [Ramp], accent: Int?) {
        let shown = palette.displayed
        let tones = shown.tones

        // Palette ramps: chromatic tones in tone order, each joining the first ramp that accepts it.
        var groups = [[Int: Tone]]()
        var bases = [Int]()
        for tone in tones where tone.color.C > nearNeutralMax {
            let step = anchorStep(tone.color)
            if let g = groups.indices.first(where: { k in Self.accepts(groups[k], tone: tone, at: step) }) {
                groups[g][step] = tone
            } else {
                groups.append([step: tone])
                bases.append(step)
            }
        }
        var ramps = [Ramp]()
        var taken = Set<String>()
        for (k, group) in groups.enumerated() {
            // Safe: bases are group's own keys.
            let first = group[bases[k]]!
            let name = defaultName(for: first, naming: naming, taken: taken)
            taken.insert(name)
            ramps.append(Ramp(id: "ramp-\(k + 1)", name: name, kind: .palette, anchors: group, base: .anchor(step: bases[k])))
        }

        // Neutral ramp: anchored by the background (if near-neutral) or the first near-neutral tone; other
        // near-neutrals join only when the shared-ramp rule accepts them. Without near-neutrals, doc 02 11.6.
        let near = tones.filter { $0.color.C <= nearNeutralMax }
        var backgroundTone: Tone?
        if case .tone(let id) = roles.background { backgroundTone = near.first { $0.id == id } }
        if let anchor = backgroundTone ?? near.first {
            // A light near-neutral background sits at step 50 exactly, so bg (N 50) is the page colour as chosen
            // (doc 05 3.1). A dark one keeps the step its lightness calls for: at 50 it would break the order.
            let base = anchor.id == backgroundTone?.id && anchor.color.L >= lightBackgroundMin ? 0 : anchorStep(anchor.color)
            var group = [base: anchor]
            for tone in near where tone.id != anchor.id {
                let step = anchorStep(tone.color)
                if Self.accepts(group, tone: tone, at: step) { group[step] = tone }
            }
            ramps.append(Ramp(id: "neutral", name: "neutral", kind: .neutral, anchors: group, base: .anchor(step: base)))
        } else {
            let mid = RampBuilder.neutral(for: shown)[5].color
            ramps.append(Ramp(id: "neutral", name: "neutral", kind: .neutral, anchors: [:],
                              base: .neutral(hue: mid.h, peakChroma: mid.C)))
        }

        // The accent ramp: the palette ramp holding the accent role tone, else the neutral ramp with a notice.
        var accent: Int?
        if case .tone(let id) = roles.accent {
            accent = ramps.firstIndex { $0.kind == .palette && $0.anchors.values.contains { $0.id == id } }
        }
        return (ramps, accent)
    }

    /// Step index (of 11) whose target L is closest to the colour's L (the engine's anchor rule).
    // Safe: anchorName returns one of the eleven step names.
    static func anchorStep(_ c: OKLCH) -> Int { RampSteps.eleven.names.firstIndex(of: RampBuilder.anchorName(for: c))! }

    /// The shared-ramp rule (doc 05, 3.1; doc 02, 11.5): the tone is within 15° hue and 0.04 chroma of every anchor,
    /// its step is free, and its L keeps at least 0.015 per step to every anchor, so no anchor is clamped.
    static func accepts(_ group: [Int: Tone], tone: Tone, at step: Int) -> Bool {
        guard group[step] == nil else { return false }
        let c = tone.color
        return group.allSatisfy { j, a in
            guard abs(Hue.difference(from: a.color.h, to: c.h)) <= shareHue,
                  abs(a.color.C - c.C) <= shareChroma else { return false }
            return j < step ? a.color.L - c.L >= minStepL * Double(step - j) - 1e-12
                            : c.L - a.color.L >= minStepL * Double(j - step) - 1e-12
        }
    }

    // MARK: - Names

    /// The hue name of a tone (doc 03, 10.1), lowercased with hyphens for spaces.
    public static func hueName(of color: OKLCH, naming: Naming) -> String {
        // Safe: one tone with weight 1 always makes a valid palette.
        let one = try! Palette(name: "", tones: [Tone(color: color, weight: 1)], source: .manual)
        return PaletteLabel.hueName(one, naming: naming).lowercased().replacingOccurrences(of: " ", with: "-")
    }

    /// The variant word (deep, vivid, muted, pale) of the hue name, nil for a lightness name.
    static func variant(of color: OKLCH, name: String, naming: Naming) -> String? {
        let h = Hue.normalised(color.h)
        guard let s = naming.hueSectors.first(where: { h >= $0.from && h < $0.to }) ?? naming.hueSectors.last else { return nil }
        let slug: (String) -> String = { $0.lowercased().replacingOccurrences(of: " ", with: "-") }
        if slug(s.deep) == name { return "deep" }
        if slug(s.pale) == name { return "pale" }
        if slug(s.vivid) == name { return "vivid" }
        if slug(s.muted) == name { return "muted" }
        return nil
    }

    /// A tone name as a ramp name: lowercase ASCII letters and digits, every other run of characters one hyphen,
    /// none at the ends ("Crème Brûlée!" gives "creme-brulee").
    public static func slug(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        var out = "", gap = false
        for ch in folded.unicodeScalars {
            if ("a"..."z").contains(ch) || ("0"..."9").contains(ch) {
                if gap && !out.isEmpty { out += "-" }
                out.unicodeScalars.append(ch)
                gap = false
            } else {
                gap = true
            }
        }
        return out
    }

    /// The default ramp name of a first anchor tone (doc 05, 3.2): the tone's own name as a slug when the designer
    /// named it and the slug keeps the naming rules (2 to 24 characters, starting with a letter, not reserved), else
    /// the hue name. Clashes as below. Engine tones never carry generated names, so a name is always the designer's.
    static func defaultName(for tone: Tone, naming: Naming, taken: Set<String>) -> String {
        // A slug ending in -fill (kept for the dark fill ramps) goes straight to its clash variants.
        if let given = tone.name.map(slug), rampNameProblem(given) == nil || rampNameProblem(given) == .fillName(given) {
            if !taken.contains(given) && rampNameProblem(given) == nil { return given }
            var n = 2
            while true {
                let c = "\(given)-\(n)"
                if rampNameProblem(c) == nil && !taken.contains(c) { return c }
                if c.count > rampNameLength.upperBound { break }
                n += 1
            }
        }
        return defaultName(for: tone.color, naming: naming, taken: taken)
    }

    /// The hue name; on a clash the variant prefix, then "-2", "-3" and so on. Candidates that break the naming
    /// rules are skipped.
    static func defaultName(for color: OKLCH, naming: Naming, taken: Set<String>) -> String {
        let name = hueName(of: color, naming: naming)
        var candidates = [name]
        if let v = variant(of: color, name: name, naming: naming) { candidates.append("\(v)-\(name)") }
        for c in candidates where rampNameProblem(c) == nil && !taken.contains(c) { return c }
        var n = 2
        while true {
            let c = "\(name)-\(n)"
            if rampNameProblem(c) == nil && !taken.contains(c) { return c }
            n += 1
        }
    }

    // MARK: - Semantic tokens

    /// The v1 set (doc 05, 4). N is the neutral ramp, A the accent ramp.
    public static func defaultTokens(accent a: String) -> [SemanticToken] {
        let n = "neutral"
        func t(_ name: String, _ lr: String, _ ls: Int, _ dr: String, _ ds: Int, _ target: Double?, _ against: [String]) -> SemanticToken {
            SemanticToken(id: name, name: name, light: StepRef(rampID: lr, step: index(ls)),
                          dark: StepRef(rampID: dr, step: index(ds)), target: target, measuredAgainst: against)
        }
        // The accent is the designer's chosen colour: pinned, so enforcement never changes it silently.
        func pinned(_ token: SemanticToken) -> SemanticToken { var t = token; t.pinned = true; return t }
        return [
            t("bg", n, 50, n, 950, nil, []),
            t("surface", n, 100, n, 900, nil, []),
            t("surface.strong", n, 200, n, 800, nil, []),
            t("border", n, 200, n, 800, nil, []),
            t("border.strong", n, 500, n, 600, 3.0, ["bg", "surface"]),
            t("text.primary", n, 950, n, 50, 7.0, ["bg", "surface", "surface.strong"]),
            t("text.secondary", n, 700, n, 300, 4.5, ["bg", "surface", "surface.strong"]),
            t("text.muted", n, 600, n, 400, 4.5, ["bg", "surface"]),
            t("text.inverse", n, 50, n, 950, 4.5, ["text.primary"]),
            t("text.accent", a, 700, a, 300, 4.5, ["bg", "surface"]),
            t("text.on-accent", n, 50, n, 950, 4.5, ["accent"]),
            pinned(t("accent", a, 600, a, 400, 3.0, ["bg", "surface"])),
            t("accent.hover", a, 700, a, 300, 3.0, ["bg"]),
            t("accent.pressed", a, 800, a, 200, 3.0, ["bg"]),
            t("accent.subtle", a, 100, a, 900, nil, []),
            t("focus.ring", a, 500, a, 400, 3.0, ["bg", "surface"]),
        ]
    }

    /// Step index of an 11-step name (50 → 0, 950 → 10).
    // Safe: callers pass one of the eleven step names.
    public static func index(_ stepName: Int) -> Int { RampSteps.eleven.names.firstIndex(of: stepName)! }
}
