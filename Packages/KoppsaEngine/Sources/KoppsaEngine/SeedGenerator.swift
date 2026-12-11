import Foundation
import KoppsaColor

public enum SeedProposalKind: String, Sendable, Hashable, Codable, CaseIterable {
    case analogous, complementary, mutedCompanion, highContrast

    var title: String {
        switch self {
        case .analogous: "Analogous"
        case .complementary: "Complementary"
        case .mutedCompanion: "Muted companion"
        case .highContrast: "High contrast"
        }
    }
}

public struct SeedProposal: Sendable, Hashable, Codable {
    public let kind: SeedProposalKind
    public let palette: Palette
}

/// The seed colour door (doc 02, 8.1): four proposals built around one locked tone.
public enum SeedGenerator {
    /// Four proposals, in `SeedProposalKind` order. The seed comes first in each, locked, with its exact colour
    /// (gamut-mapped only when it is outside sRGB).
    public static func proposals(seed: OKLCH) -> [SeedProposal] {
        let s = seed.isInGamut(.sRGB) ? seed : seed.mapped(to: .sRGB)
        return SeedProposalKind.allCases.map { kind in
            let distinct = Generators.makeDistinct(colours(kind, seed: s), fixed: [0])
            var built = distinct.colours
            if kind == .highContrast { built = recheckAccent(built, kept: distinct.kept) }
            // Safe: kind is one of allCases.
            let opSeed = Generators.seed([seed.L, seed.C, seed.h], [0, SeedProposalKind.allCases.firstIndex(of: kind)!])
            let tones = Generators.tones(built, origin: .seed, locked: [0], seed: opSeed)
            // 3 to 5 tones, always within Palette.toneRange.
            // Safe: the seed tone is always kept, so there are 1 to 12 tones with positive weights.
            let palette = try! Palette(id: Generators.paletteID(seed: opSeed), name: kind.title, tones: tones,
                                       source: .seed(seed))
            return SeedProposal(kind: kind, palette: palette)
        }
    }

    /// Indices of the light ground and the accent in the high-contrast construction, before makeDistinct.
    static let highContrastLight = 2
    static let highContrastAccent = 3

    /// After makeDistinct: if the accent falls below 3.0 against the final light ground, NearestPass runs again
    /// against that ground.
    static func recheckAccent(_ colours: [OKLCH], kept: [Int]) -> [OKLCH] {
        guard let li = kept.firstIndex(of: highContrastLight), let ai = kept.firstIndex(of: highContrastAccent) else {
            return colours
        }
        let light = colours[li]
        guard WCAG.ratio(colours[ai], light) < 3.0 else { return colours }
        var out = colours
        if case .pass(let c) = NearestPass.find(foreground: colours[ai], background: light, target: 3.0) {
            out[ai] = c.mapped(to: .sRGB)
        }
        return out
    }

    static func colours(_ kind: SeedProposalKind, seed s: OKLCH) -> [OKLCH] {
        let h = s.h
        let hueless = !s.hasHue
        switch kind {
        case .analogous:
            let levels = Generators.spacedL
            // Safe: spacedL is a constant, non-empty list.
            let nearest = levels.indices.min { abs(levels[$0] - s.L) < abs(levels[$1] - s.L) }!
            let others = levels.indices.filter { $0 != nearest }.map { levels[$0] }  // ascending L
            let offsets = [-50.0, -25, 25, 50]
            return [s] + zip(others, offsets).map { L, offset in
                Generators.capped(L: L, C: 0.85 * s.C, h: h + offset)
            }

        case .complementary:
            let L = abs(s.L - 0.585) <= 0.1 ? 0.4175 : 0.585
            return [
                s,
                Generators.capped(L: L, C: 0.7 * s.C, h: h + 180),
                Generators.lightGround(h: h, hueless: hueless),
                Generators.darkAnchor(h: h, hueless: hueless),
                Generators.neutral(h: h, hueless: hueless),
            ]

        case .mutedCompanion:
            return [
                s,
                Generators.capped(L: 0.35, C: 0.3 * s.C, h: h - 20),
                Generators.capped(L: 0.55, C: 0.3 * s.C, h: h),
                Generators.capped(L: 0.75, C: 0.3 * s.C, h: h + 20),
                Generators.lightGround(h: h, hueless: hueless),
            ]

        case .highContrast:
            let light = Generators.lightGround(h: h, hueless: hueless)
            let ah = Hue.normalised(h + 150)
            let start = OKLCH(L: 0.55, C: 0.75 * MaxChroma.exact(L: 0.55, h: ah, gamut: .sRGB), h: ah)
            let accent: OKLCH
            switch NearestPass.find(foreground: start, background: light, target: 3.0) {
            case .pass(let c): accent = c.mapped(to: .sRGB)
            case .noPass: accent = start.mapped(to: .sRGB)
            }
            return [s, Generators.darkAnchor(h: h, hueless: hueless), light, accent, Generators.neutral(h: h, hueless: hueless)]
        }
    }
}
