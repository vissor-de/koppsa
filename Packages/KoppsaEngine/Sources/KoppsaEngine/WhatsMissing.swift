import Foundation
import KoppsaColor

public enum MissingKind: Sendable, Hashable, Codable {
    /// Doc 02, 7.8.
    case darkAnchor, lightGround, neutral, accent, narrowRange
    /// Rule A: an L gap above 0.20 between two adjacent tones of one hue family.
    case lightnessGap(lighter: UUID, darker: UUID)
    /// Rule B: a tone sits near the danger hue, so a separate signal red is suggested.
    case signal(near: UUID)
    /// Not a suggestion: a colour added by hand (the command palette's Add as tone).
    case manual
}

public struct Suggestion: Sendable, Hashable, Codable {
    public let kind: MissingKind
    public let color: OKLCH

    public init(kind: MissingKind, color: OKLCH) {
        self.kind = kind
        self.color = color
    }
}

/// Suggestions for tones a palette lacks (doc 02, 7.8). Offered, never added automatically.
public enum WhatsMissing: Sendable, Hashable {
    public static let maxSuggestions = 3

    static let familyMinChroma = 0.015
    static let familyHueGap = 40.0
    static let gapThreshold = 0.20
    static let dangerHue = 27.0
    static let signalNear = 20.0
    static let signalMinChroma = 0.08

    public static func suggestions(for palette: Palette) -> [Suggestion] {
        var candidates = [Suggestion]()
        candidates += docRules(palette)
        candidates += lightnessGaps(palette)
        if let s = signal(palette) { candidates.append(s) }

        // Drop anything within `distinct` of a tone or of an earlier suggestion, then keep three.
        let toneLabs = palette.tones.map { $0.color.mapped(to: .sRGB).lab }
        var kept = [Suggestion]()
        for c in candidates {
            let lab = c.color.lab
            guard toneLabs.allSatisfy({ lab.distance(to: $0) >= Threshold.distinct }),
                  kept.allSatisfy({ lab.distance(to: $0.color.lab) >= Threshold.distinct })
            else { continue }
            kept.append(c)
            if kept.count == maxSuggestions { break }
        }
        return kept
    }

    /// Gamut-safe colour: chroma capped at 0.95 · maxChroma, then mapped to sRGB.
    static func capped(L: Double, C: Double, h: Double) -> OKLCH {
        let hue = Hue.normalised(h)
        let cap = 0.95 * MaxChroma.exact(L: L, h: hue, gamut: .sRGB)
        return OKLCH(L: L, C: min(C, cap), h: hue).mapped(to: .sRGB)
    }

    // MARK: - Doc 02, 7.8

    /// The background used by the accent check: the highest-weight tone with L >= 0.85 or L <= 0.25,
    /// otherwise the highest-weight tone overall.
    static func background(_ palette: Palette) -> Tone {
        let extremes = palette.tones.filter { $0.color.L >= 0.85 || $0.color.L <= 0.25 }
        let pool = extremes.isEmpty ? palette.tones : extremes
        // Safe: a Palette always has at least one tone, so pool is not empty.
        return pool.max { $0.weight < $1.weight }!
    }

    static func docRules(_ palette: Palette) -> [Suggestion] {
        let colours = palette.tones.map(\.color)
        let sig = palette.signature
        let centre = sig.hueCentre
        // A palette with no hue at all gets neutral suggestions with no tint (C 0).
        let hasHue = colours.contains { $0.hasHue }
        func tint(_ C: Double) -> Double { hasHue ? C : 0 }
        var out = [Suggestion]()

        if !colours.contains(where: { $0.L <= 0.30 }) {
            out.append(.init(kind: .darkAnchor, color: OKLCH(L: 0.22, C: tint(0.02), h: centre).mapped(to: .sRGB)))
        }
        if !colours.contains(where: { $0.L >= 0.90 }) {
            out.append(.init(kind: .lightGround, color: OKLCH(L: 0.96, C: tint(0.008), h: centre).mapped(to: .sRGB)))
        }
        if !colours.contains(where: { $0.C <= 0.03 }) {
            out.append(.init(kind: .neutral, color: OKLCH(L: sig.Lmean, C: tint(0.015), h: centre).mapped(to: .sRGB)))
        }

        let bg = background(palette).color
        if !palette.tones.contains(where: { $0.color.C >= 0.10 && WCAG.ratio($0.color, bg) >= 3 }) {
            let h = Hue.normalised(centre + 180)
            let start = OKLCH(L: sig.Lmean, C: 0.75 * MaxChroma.exact(L: sig.Lmean, h: h, gamut: .sRGB), h: h)
            if case .pass(let c) = NearestPass.find(foreground: start, background: bg, target: 3) {
                out.append(.init(kind: .accent, color: c.mapped(to: .sRGB)))
            }
        }

        if sig.contrast < 0.40 {
            // Extend toward whichever end has more room, so the range reaches 0.40.
            let roomDark = sig.Lmin - 0.02, roomLight = 0.98 - sig.Lmax
            let L = roomDark > roomLight ? max(0.02, sig.Lmax - 0.40) : min(0.98, sig.Lmin + 0.40)
            out.append(.init(kind: .narrowRange, color: capped(L: L, C: tint(sig.Cmean), h: centre)))
        }
        return out
    }

    // MARK: - Rule A: lightness gap inside a hue family

    /// Tones with C >= 0.015, grouped by hue: neighbours on the wheel within 40° join one family.
    static func hueFamilies(_ palette: Palette) -> [[Tone]] {
        let hued = palette.tones.filter { $0.color.C >= familyMinChroma }.sorted { $0.color.h < $1.color.h }
        guard hued.count > 1 else { return hued.isEmpty ? [] : [hued] }
        let n = hued.count
        // Gap after each tone, going round the wheel.
        let gaps = (0..<n).map { i -> Double in
            let next = hued[(i + 1) % n].color.h
            return Hue.normalised(next - hued[i].color.h)
        }
        guard let breakAt = gaps.indices.filter({ gaps[$0] > familyHueGap }).max(by: { gaps[$0] < gaps[$1] }) else {
            return [hued]  // every neighbour within 40°: one family around the whole wheel
        }
        var families = [[Tone]](), current = [Tone]()
        for step in 1...n {
            let i = (breakAt + step) % n
            current.append(hued[i])
            if gaps[i] > familyHueGap {
                families.append(current)
                current = []
            }
        }
        if !current.isEmpty { families.append(current) }
        return families
    }

    static func lightnessGaps(_ palette: Palette) -> [Suggestion] {
        var gaps = [(size: Double, suggestion: Suggestion)]()
        for family in hueFamilies(palette) where family.count >= 2 {
            let byL = family.sorted { $0.color.L < $1.color.L }
            for (darker, lighter) in zip(byL, byL.dropFirst()) {
                let size = lighter.color.L - darker.color.L
                guard size > gapThreshold else { continue }
                let L = (lighter.color.L + darker.color.L) / 2
                let h = Hue.circularMean([lighter.color.h, darker.color.h], weights: [1, 1]) ?? lighter.color.h
                let C = (lighter.color.C + darker.color.C) / 2
                let s = Suggestion(kind: .lightnessGap(lighter: lighter.id, darker: darker.id), color: capped(L: L, C: C, h: h))
                gaps.append((size, s))
            }
        }
        return gaps.sorted { $0.size > $1.size }.map(\.suggestion)
    }

    // MARK: - Rule B: signal red

    static func signal(_ palette: Palette) -> Suggestion? {
        let near = palette.tones.filter {
            $0.color.C >= signalMinChroma && abs(Hue.difference(from: dangerHue, to: $0.color.h)) <= signalNear
        }
        guard let nearest = near.min(by: {
            abs(Hue.difference(from: dangerHue, to: $0.color.h)) < abs(Hue.difference(from: dangerHue, to: $1.color.h))
        }) else { return nil }
        // Move the red away from that tone until the two are 20° apart.
        let offset = Hue.difference(from: dangerHue, to: nearest.color.h)  // where the tone sits relative to 27°
        let h = nearest.color.h + (offset > 0 ? -signalNear : signalNear)
        return Suggestion(kind: .signal(near: nearest.id), color: capped(L: 0.58, C: 0.18, h: h))
    }
}

extension Palette {
    /// Adds the suggestion as a new tone, right after the existing tone closest in L. Its weight is the smallest
    /// existing weight (at least 0.02); then all weights are renormalised.
    public func adding(_ suggestion: Suggestion) throws -> Palette {
        guard tones.count < Palette.toneRange.upperBound else { throw EditError.toneCount }
        // Safe: a Palette always has at least one tone.
        let closest = tones.indices.min { abs(tones[$0].color.L - suggestion.color.L) < abs(tones[$1].color.L - suggestion.color.L) }!
        let weight = max(tones.map(\.weight).min()!, 0.02)
        var copy = self
        // Derived from the palette's tone IDs and the colour, so replaying the addition gives the same ID (doc 02, 14).
        let id = DerivedID.make(tones.map(\.id), salt: [
            suggestion.color.L.bitPattern, suggestion.color.C.bitPattern, suggestion.color.h.bitPattern,
        ])
        copy.tones.insert(Tone(id: id, color: suggestion.color, weight: weight, origin: .manual), at: closest + 1)
        return copy.normalisedWeights()
    }
}
