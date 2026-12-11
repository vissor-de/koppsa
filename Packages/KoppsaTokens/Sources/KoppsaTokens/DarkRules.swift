import Foundation
import KoppsaColor
import KoppsaEngine

/// The four dark mode rules (doc 02 13, doc 05 4.3, screen 38).
public enum DarkRule: String, Sendable, Hashable, Codable, CaseIterable {
    case keepAccentHue, calmLargeFills, pureBlackGround, matchLightContrast
}

/// The dark mode rules of a token system. The defaults are as drawn on screen 38: on, on, off, on.
public struct DarkRules: Sendable, Hashable, Codable {
    /// On: the accent family stays on the accent ramp in dark. Off: it may take a step from any palette ramp.
    public var keepAccentHue: Bool
    /// On: in dark, the large fills point to fill ramps with chroma × 0.85.
    public var calmLargeFills: Bool
    /// On: dark bg is the primitive black.
    public var pureBlackGround: Bool
    /// On: dark tokens with a target aim for their light-mode worst ratio, never below the target.
    public var matchLightContrast: Bool

    public init(keepAccentHue: Bool = true, calmLargeFills: Bool = true, pureBlackGround: Bool = false,
                matchLightContrast: Bool = true) {
        self.keepAccentHue = keepAccentHue
        self.calmLargeFills = calmLargeFills
        self.pureBlackGround = pureBlackGround
        self.matchLightContrast = matchLightContrast
    }

    public static let allOff = DarkRules(keepAccentHue: false, calmLargeFills: false, pureBlackGround: false,
                                         matchLightContrast: false)
    public static let allOn = DarkRules(keepAccentHue: true, calmLargeFills: true, pureBlackGround: true,
                                        matchLightContrast: true)

    public subscript(rule: DarkRule) -> Bool {
        get {
            switch rule {
            case .keepAccentHue: keepAccentHue
            case .calmLargeFills: calmLargeFills
            case .pureBlackGround: pureBlackGround
            case .matchLightContrast: matchLightContrast
            }
        }
        set {
            switch rule {
            case .keepAccentHue: keepAccentHue = newValue
            case .calmLargeFills: calmLargeFills = newValue
            case .pureBlackGround: pureBlackGround = newValue
            case .matchLightContrast: matchLightContrast = newValue
            }
        }
    }

    enum CodingKeys: String, CodingKey { case keepAccentHue, calmLargeFills, pureBlackGround, matchLightContrast }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = DarkRules()
        keepAccentHue = try c.decodeIfPresent(Bool.self, forKey: .keepAccentHue) ?? d.keepAccentHue
        calmLargeFills = try c.decodeIfPresent(Bool.self, forKey: .calmLargeFills) ?? d.calmLargeFills
        pureBlackGround = try c.decodeIfPresent(Bool.self, forKey: .pureBlackGround) ?? d.pureBlackGround
        matchLightContrast = try c.decodeIfPresent(Bool.self, forKey: .matchLightContrast) ?? d.matchLightContrast
    }
}

extension TokenSystem {
    /// The tokens Keep accent hue covers.
    public static let accentFamily: Set<String> = ["accent", "accent.hover", "accent.pressed", "accent.subtle",
                                                   "text.accent", "focus.ring"]
    /// The large fills of Lower chroma on big areas.
    public static let largeFills: Set<String> = ["bg", "surface", "surface.strong", "border", "accent.subtle"]
    /// Chroma of a fill ramp's step against its ramp's.
    public static let fillChroma = 0.85
    static let fillSuffix = "-fill"
    /// The primitive black of Pure black ground: one step, #000000.
    public static let blackRef = StepRef(rampID: "black", step: 0)
    public static let black = OKLCH(L: 0, C: 0, h: 0)

    /// The ID of a ramp's fill ramp, "<ramp ID>-fill".
    public static func fillRampID(_ rampID: String) -> String { rampID + fillSuffix }

    /// The ramp a fill ramp derives from, nil for any other ID.
    func fillBase(_ rampID: String) -> Ramp? {
        guard rampID.hasSuffix(Self.fillSuffix) else { return nil }
        let base = String(rampID.dropLast(Self.fillSuffix.count))
        return ramps.first { $0.id == base }
    }

    /// The colour of a fill ramp's step or of black; nil for a ramp ref or one that does not resolve.
    func derivedColour(_ ref: StepRef) -> OKLCH? {
        if ref == Self.blackRef { return Self.black }
        guard let base = fillBase(ref.rampID), base.stepIndices.contains(ref.step) else { return nil }
        let c = base.color(at: ref.step)
        return OKLCH(L: c.L, C: c.C * Self.fillChroma, h: c.h).mapped(to: .sRGB)
    }

    /// The steps of a ramp's fill ramp that dark tokens use, lightest first; empty without fill ramps.
    public func fillSteps(_ rampID: String) -> [Int] {
        let id = Self.fillRampID(rampID)
        return Set(semantic.compactMap { t in enforced[t.id]?[.dark]?.effective }.filter { $0.rampID == id }.map(\.step))
            .sorted()
    }

    /// Whether any dark token uses black.
    var usesBlack: Bool { semantic.contains { enforced[$0.id]?[.dark]?.effective == Self.blackRef } }

    /// The written step of a ref: "950" (also on a fill ramp), "black", nil when it does not resolve.
    public func stepLabel(_ ref: StepRef) -> String? {
        if ref == Self.blackRef { return "black" }
        guard let r = fillBase(ref.rampID) ?? ramps.first(where: { $0.id == ref.rampID }), r.stepIndices.contains(ref.step)
        else { return nil }
        return "\(r.stepNumbers[ref.step])"
    }

    /// The ramp name of a ref as exported: "rust", "neutral-fill", "black".
    func primitiveRampName(_ ref: StepRef) -> String? {
        if ref == Self.blackRef { return "black" }
        if let base = fillBase(ref.rampID) { return base.name + Self.fillSuffix }
        return ramps.first { $0.id == ref.rampID }?.name
    }

    /// The primitive's name in CSS and Tailwind: "rust-600", "neutral-fill-950", "black".
    public func primitiveName(_ ref: StepRef) -> String? {
        if ref == Self.blackRef { return "black" }
        guard let name = primitiveRampName(ref), let step = stepLabel(ref) else { return nil }
        return "\(name)-\(step)"
    }

    /// The primitive as a DTCG path and in colors.md: "rust.600", "neutral-fill.950", "black".
    public func primitiveReference(_ ref: StepRef) -> String? {
        if ref == Self.blackRef { return "black" }
        guard let name = primitiveRampName(ref), let step = stepLabel(ref) else { return nil }
        return "\(name).\(step)"
    }

    /// Turns one rule on or off and reruns enforcement; the same value gives the system unchanged.
    public func setDarkRule(_ rule: DarkRule, _ on: Bool) -> TokenSystem {
        guard darkRules[rule] != on else { return self }
        var copy = self
        copy.darkRules[rule] = on
        copy.enforce()
        return copy
    }

    // MARK: - The rules in enforcement

    /// Rules a, b and c on a dark ref the designer did not set (the caller checks that and the pin): where the
    /// token starts before the usual enforcement.
    func darkStart(_ token: SemanticToken, effective: [String: StepRef]) -> StepRef {
        var start = token.dark
        if !darkRules.keepAccentHue, Self.accentFamily.contains(token.id), let borrowed = borrowedStep(token, effective: effective) {
            start = borrowed
        }
        if darkRules.calmLargeFills, Self.largeFills.contains(token.id), ramps.contains(where: { $0.id == start.rampID }) {
            start = StepRef(rampID: Self.fillRampID(start.rampID), step: start.step)
        }
        if darkRules.pureBlackGround, token.id == "bg" { start = Self.blackRef }
        return start
    }

    /// Keep accent hue off: of the palette ramps' steps that meet the token's target, the one whose lightness is
    /// closest to the default dark step; a tie goes to the smallest hue difference from the accent tone, then to the
    /// earlier ramp and step. Nil when no step meets the target.
    func borrowedStep(_ token: SemanticToken, effective: [String: StepRef]) -> StepRef? {
        guard let defaultColour = colour(token.dark) else { return nil }
        let accentRamp = semantic.first { $0.id == "accent" }.flatMap { a in ramps.first { $0.id == a.dark.rampID } }
        let accentHue = accentRamp.map { $0.color(at: $0.referenceStep).h } ?? defaultColour.h
        var best: (dL: Double, dh: Double, ref: StepRef)?
        for ramp in ramps where ramp.kind == .palette {
            for step in ramp.stepIndices {
                let c = ramp.color(at: step)
                if let target = token.target {
                    guard let w = worst(c, against: token.measuredAgainst, effective: effective), w.ratio >= target else { continue }
                }
                let dL = abs(c.L - defaultColour.L), dh = abs(Hue.difference(from: accentHue, to: c.h))
                // Safe: best! runs only after best == nil is false.
                if best == nil || dL < best!.dL - 1e-12 || (abs(dL - best!.dL) <= 1e-12 && dh < best!.dh - 1e-12) {
                    best = (dL, dh, StepRef(rampID: ramp.id, step: step))
                }
            }
        }
        return best?.ref
    }

    /// Match light contrast (H14a: it only raises). After the usual enforcement, a token whose worst ratio is below its
    /// light-mode worst ratio moves along its own ramp, away from its ground, to the nearest step that reaches the light
    /// ratio; when none does, to the step with the highest ratio (the enforced step on a tie). A token already at or
    /// above the light ratio stays, so a ratio is never lowered.
    func raisedStep(_ token: SemanticToken, light: Double, from enforcedRef: StepRef, effective: [String: StepRef]) -> Int {
        func ref(_ step: Int) -> StepRef { StepRef(rampID: enforcedRef.rampID, step: step) }
        guard let c0 = colour(enforcedRef), let w0 = worst(c0, against: token.measuredAgainst, effective: effective),
              w0.ratio < light else { return enforcedRef.step }
        // Away from the ground: darker (a higher index) when the ground is lighter, as the usual enforcement moves.
        let away = w0.colour.L > c0.L ? 1 : -1
        var best = (ratio: w0.ratio, step: enforcedRef.step)
        var step = enforcedRef.step + away
        while let c = colour(ref(step)), let w = worst(c, against: token.measuredAgainst, effective: effective) {
            if w.ratio >= light { return step }
            if w.ratio > best.ratio { best = (w.ratio, step) }
            step += away
        }
        return best.step
    }
}
