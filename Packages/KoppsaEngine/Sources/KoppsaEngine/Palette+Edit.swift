import Foundation
import KoppsaColor

public enum SplitMode: String, Sendable, Hashable, Codable, CaseIterable {
    // Safe: self is one of allCases.
    var hashSalt: Int { SplitMode.allCases.firstIndex(of: self)! + 1 }

    case lightness, hue, chroma
}

public enum EditError: Error, Equatable, Sendable, Hashable, Codable {
    case unknownTone
    case locked
    case toneCount
    case sameTone
}

/// Split, merge and remove (doc 02, 7.5 to 7.7). Each returns a new palette; results are gamut-mapped to sRGB.
extension Palette {
    /// The split's default distance: the lightness gap of the doc 02 7.5 pair (L ± 0.07).
    public static let splitDistance = 0.14
    /// Screen 57's Distance ruler: 0 to 0.40, 41 ticks, so a step of 0.01.
    public static let splitDistanceRange = 0.0...0.40
    public static let splitDistanceStep = 0.01

    /// Replaces the tone with two tones, in place. The first keeps the original ID; the second gets a new one.
    /// `distance` (clamped to `splitDistanceRange`) is the lightness gap between the two in lightness mode; hue and
    /// chroma offsets scale with it, so the default gives exactly the doc 02 7.5 pair (h ± 15°, C × 0.75 and 1.25).
    public func splitting(_ toneID: UUID, mode: SplitMode = .lightness, distance: Double = Palette.splitDistance) throws -> Palette {
        guard let index = tones.firstIndex(where: { $0.id == toneID }) else { throw EditError.unknownTone }
        let tone = tones[index]
        guard !tone.locked else { throw EditError.locked }
        guard tones.count < Palette.toneRange.upperBound else { throw EditError.toneCount }

        let c = tone.color
        // The scale against the default distance: exactly 1 at the default, so the doc 02 offsets are unchanged.
        let d = min(max(distance, Palette.splitDistanceRange.lowerBound), Palette.splitDistanceRange.upperBound)
        let f = d / Palette.splitDistance
        let up = 1 + 0.25 * f
        var first: OKLCH, second: OKLCH
        switch mode {
        case .lightness:
            first = OKLCH(L: c.L - 0.07 * f, C: c.C * 0.95, h: c.h)
            second = OKLCH(L: c.L + 0.07 * f, C: c.C * 0.95, h: c.h)
        case .hue:
            first = OKLCH(L: c.L, C: c.C, h: Hue.normalised(c.h - 15 * f))
            second = OKLCH(L: c.L, C: c.C, h: Hue.normalised(c.h + 15 * f))
        case .chroma:
            first = OKLCH(L: c.L, C: c.C * (1 - 0.25 * f), h: c.h)
            second = OKLCH(L: c.L, C: c.C * up, h: c.h)  // capped below, after any shift
        }
        // If either L leaves 0.02...0.98, both shift together to fit.
        let lo = min(first.L, second.L), hi = max(first.L, second.L)
        var shift = 0.0
        if hi > 0.98 { shift = 0.98 - hi } else if lo < 0.02 { shift = 0.02 - lo }
        first.L += shift
        second.L += shift
        if mode == .chroma {
            second.C = min(c.C * up, 0.95 * MaxChroma.exact(L: second.L, h: second.h, gamut: .sRGB))
        }

        var a = tone, b = tone
        // Derived from the palette's tone IDs, so replaying the split gives the same ID (doc 02, 14).
        b.id = DerivedID.make(tones.map(\.id), salt: [UInt64(mode.hashSalt)])
        a.color = first.mapped(to: .sRGB)
        b.color = second.mapped(to: .sRGB)
        a.weight = tone.weight / 2
        b.weight = tone.weight / 2

        var copy = self
        copy.tones.replaceSubrange(index...index, with: [a, b])
        return copy
    }

    /// Merges `b` into `a` at the weight-weighted mean in OKLab. The result sits where `a` was and keeps its ID,
    /// name, role and origin; the weights add.
    public func merging(_ a: UUID, _ b: UUID) throws -> Palette {
        guard a != b else { throw EditError.sameTone }
        guard let ia = tones.firstIndex(where: { $0.id == a }),
              let ib = tones.firstIndex(where: { $0.id == b })
        else { throw EditError.unknownTone }
        guard !tones[ia].locked, !tones[ib].locked else { throw EditError.locked }

        let ta = tones[ia], tb = tones[ib]
        let wa = ta.weight, wb = tb.weight
        let (fa, fb) = wa + wb > 0 ? (wa / (wa + wb), wb / (wa + wb)) : (0.5, 0.5)
        let la = ta.color.lab, lb = tb.color.lab
        let mean = OKLab(L: la.L * fa + lb.L * fb, a: la.a * fa + lb.a * fb, b: la.b * fa + lb.b * fb)

        var merged = ta
        merged.color = OKLCH(mean).mapped(to: .sRGB)
        merged.weight = wa + wb

        var copy = self
        copy.tones[ia] = merged
        copy.tones.remove(at: ib)
        return copy
    }

    /// Removes the tone and shares its weight among the others in proportion to their weights.
    public func removing(_ toneID: UUID) throws -> Palette {
        guard let index = tones.firstIndex(where: { $0.id == toneID }) else { throw EditError.unknownTone }
        guard !tones[index].locked else { throw EditError.locked }
        guard tones.count > 1 else { throw EditError.toneCount }

        let removed = tones[index].weight
        var copy = self
        copy.tones.remove(at: index)
        let rest = copy.tones.reduce(0) { $0 + $1.weight }
        for i in copy.tones.indices {
            copy.tones[i].weight += rest > 0
                ? removed * copy.tones[i].weight / rest
                : removed / Double(copy.tones.count)
        }
        return copy
    }
}
