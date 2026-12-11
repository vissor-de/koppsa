import Foundation
import KoppsaColor

/// The four mood dials of 1.0 (doc 02, 7.4; doc 07, 6.3). Non-destructive: the palette keeps its base tones.
public struct DialState: Sendable, Hashable, Codable {
    /// -1 (cool) ... 1 (warm).
    public var temperature: Double
    /// -1 ... 1.
    public var chroma: Double
    /// -1 ... 1.
    public var contrast: Double
    /// 0 ... 1.
    public var fade: Double

    public init(temperature: Double, chroma: Double, contrast: Double, fade: Double) {
        self.temperature = temperature
        self.chroma = chroma
        self.contrast = contrast
        self.fade = fade
    }

    public static let neutral = DialState(temperature: 0, chroma: 0, contrast: 0, fade: 0)

    public var isNeutral: Bool { self == .neutral }

    /// One dial, with its range and its neutral value, for controls that edit a single dial.
    public enum Dial: String, Sendable, Hashable, Codable, CaseIterable {
        case temperature, chroma, contrast, fade

        /// Temperature, chroma and contrast run -1 ... 1; fade runs 0 ... 1.
        public var range: ClosedRange<Double> { self == .fade ? 0...1 : -1...1 }

        /// The value at which the dial changes nothing (the value in `DialState.neutral`).
        public var neutral: Double { 0 }

        /// A value clamped to the range.
        public func clamp(_ value: Double) -> Double { min(max(value, range.lowerBound), range.upperBound) }
    }

    public subscript(dial: Dial) -> Double {
        get {
            switch dial {
            case .temperature: temperature
            case .chroma: chroma
            case .contrast: contrast
            case .fade: fade
            }
        }
        set {
            switch dial {
            case .temperature: temperature = newValue
            case .chroma: chroma = newValue
            case .contrast: contrast = newValue
            case .fade: fade = newValue
            }
        }
    }

    /// The same state with every value clamped to its range.
    var clamped: DialState {
        DialState(
            temperature: Dial.temperature.clamp(temperature),
            chroma: Dial.chroma.clamp(chroma),
            contrast: Dial.contrast.clamp(contrast),
            fade: Dial.fade.clamp(fade)
        )
    }
}

extension Palette {
    /// A copy with the dials applied to every unlocked tone, in the fixed order temperature, chroma,
    /// contrast, fade, then gamut mapping to sRGB. Locked tones skip every dial. The copy has neutral dials.
    public var displayed: Palette { displayed(mappedTo: .sRGB) }

    /// The same, mapped into `gamut` (K4b: Display P3 for wallpapers, which export in P3 when a tone needs it).
    public func displayed(mappedTo gamut: Gamut) -> Palette {
        let d = dials.clamped
        var copy = self
        copy.dials = .neutral

        // Lmid: weighted mean L of the base tones.
        let total = tones.reduce(0) { $0 + $1.weight }
        let Lmid = total > 0
            ? tones.reduce(0) { $0 + $1.color.L * $1.weight } / total
            : tones.reduce(0) { $0 + $1.color.L } / Double(tones.count)

        for i in copy.tones.indices where !copy.tones[i].locked {
            var c = copy.tones[i].color

            // Temperature, in OKLab: push toward 55° when warming, 235° when cooling.
            if d.temperature != 0 {
                let pole = (d.temperature > 0 ? 55.0 : 235.0) * .pi / 180
                let amount = 0.03 * abs(d.temperature)
                var lab = c.lab
                lab.a += amount * cos(pole)
                lab.b += amount * sin(pole)
                c = OKLCH(lab)
            }
            // Chroma: C' = C · 2^(1.2·d).
            if d.chroma != 0 {
                c.C *= pow(2, 1.2 * d.chroma)
            }
            // Contrast: L' = Lmid + (L - Lmid)·2^(0.8·d), clamped 0.02...0.98.
            if d.contrast != 0 {
                c.L = min(max(Lmid + (c.L - Lmid) * pow(2, 0.8 * d.contrast), 0.02), 0.98)
            }
            // Fade: L' = L + (0.92 - L)·0.35·d; C' = C·(1 - 0.55·d).
            if d.fade != 0 {
                c.L += (0.92 - c.L) * 0.35 * d.fade
                c.C *= 1 - 0.55 * d.fade
            }
            copy.tones[i].color = c.mapped(to: gamut)
        }
        return copy
    }
}

/// What a Mood dial shows on Iterate (build step H8b, screens 13 and 56): the displayed palette's own value, and
/// the dial offset that moves that value toward a wanted one.
public enum DialInverse {
    /// Bisection steps of the offset search.
    public static let steps = 32

    /// Temperature, Cmean and contrast of the displayed palette (doc 02, 6); fade has no measured value and shows
    /// the dial's own amount.
    public static func measured(_ dial: DialState.Dial, of palette: Palette) -> Double {
        switch dial {
        case .fade: return palette.dials.fade
        case .temperature, .chroma, .contrast:
            let s = palette.displayed.signature
            switch dial {
            case .temperature: return s.temperature
            case .chroma: return s.Cmean
            default: return s.contrast
            }
        }
    }

    /// The offset, between the current one and the end of the dial's range in the wanted direction, whose measured
    /// value comes closest to `wanted` without passing it. A fixed number of bisection steps, so it is
    /// deterministic. Returns the current offset when no offset in that direction moves the value toward `wanted`.
    public static func offset(for wanted: Double, dial: DialState.Dial, palette: Palette) -> Double {
        if dial == .fade { return dial.clamp(wanted) }
        let current = dial.clamp(palette.dials[dial])
        func value(_ o: Double) -> Double {
            var p = palette
            p.dials[dial] = o
            return measured(dial, of: p)
        }
        let start = value(current)
        guard wanted != start else { return current }
        let up = wanted > start
        let end = up ? dial.range.upperBound : dial.range.lowerBound
        // Inside: the measured value has not passed `wanted`.
        func inside(_ m: Double) -> Bool { up ? m <= wanted : m >= wanted }
        var good = current, bad = end
        if inside(value(end)) { good = end } else {
            for _ in 0..<steps {
                let mid = (good + bad) / 2
                if inside(value(mid)) { good = mid } else { bad = mid }
            }
        }
        // Never back past the start.
        let reached = value(good)
        return (up ? reached >= start : reached <= start) ? good : current
    }
}

extension DialInverse {
    /// The base lightness (0 ... 1) of the tone with `id` whose displayed lightness, under the palette's dials,
    /// comes closest to `wanted` (build step H9a: the lightness track edits the displayed palette). A fixed number
    /// of bisection steps, so it is deterministic; displayed lightness rises with base lightness. Past what the
    /// dials can show it stops at the nearest end (0 or 1). A locked tone skips the dials, so it gets `wanted`,
    /// clamped. Nil when the palette has no such tone.
    public static func baseLightness(for wanted: Double, tone id: UUID, in palette: Palette) -> Double? {
        guard let i = palette.tones.firstIndex(where: { $0.id == id }) else { return nil }
        if palette.tones[i].locked { return min(max(wanted, 0), 1) }
        func shown(_ L: Double) -> Double {
            var p = palette
            p.tones[i].color.L = L
            return p.displayed.tones[i].color.L
        }
        var lo = 0.0, hi = 1.0
        if shown(hi) <= wanted { return hi }
        if shown(lo) >= wanted { return lo }
        for _ in 0..<steps {
            let mid = (lo + hi) / 2
            if shown(mid) <= wanted { lo = mid } else { hi = mid }
        }
        return abs(shown(lo) - wanted) <= abs(shown(hi) - wanted) ? lo : hi
    }
}

extension DialInverse {
    /// The base chroma of the tone with `id` whose displayed chroma, under the palette's dials, comes closest to
    /// `wanted` (build step H9b: the chroma ruler edits the displayed palette). Searched between 0 and the most
    /// chroma the base tone's lightness and hue hold in sRGB, with `steps` bisection steps; past what the dials can
    /// show it stops at the nearer end. A locked tone gets `wanted` (not below 0). Nil when there is no such tone.
    public static func baseChroma(for wanted: Double, tone id: UUID, in palette: Palette) -> Double? {
        guard let i = palette.tones.firstIndex(where: { $0.id == id }) else { return nil }
        if palette.tones[i].locked { return max(wanted, 0) }
        func shown(_ C: Double) -> Double {
            var p = palette
            p.tones[i].color.C = C
            return p.displayed.tones[i].color.C
        }
        let base = palette.tones[i].color
        var lo = 0.0, hi = MaxChroma.exact(L: base.L, h: base.h, gamut: .sRGB)
        if shown(hi) <= wanted { return hi }
        if shown(lo) >= wanted { return lo }
        for _ in 0..<steps {
            let mid = (lo + hi) / 2
            if shown(mid) <= wanted { lo = mid } else { hi = mid }
        }
        return abs(shown(lo) - wanted) <= abs(shown(hi) - wanted) ? lo : hi
    }

    /// The base hue (0 ..< 360) of the tone with `id` whose displayed hue, under the palette's dials, comes closest
    /// to `wanted`. The search brackets `wanted` by a quarter turn each way and halves the bracket `steps` times on
    /// the sign of the hue difference; when the dials turn the hue further than that, it keeps the nearer end. A
    /// locked tone gets `wanted`, normalised. Nil when there is no such tone.
    public static func baseHue(for wanted: Double, tone id: UUID, in palette: Palette) -> Double? {
        guard let i = palette.tones.firstIndex(where: { $0.id == id }) else { return nil }
        let target = Hue.normalised(wanted)
        if palette.tones[i].locked { return target }
        func miss(_ h: Double) -> Double {
            var p = palette
            p.tones[i].color.h = Hue.normalised(h)
            return Hue.difference(from: target, to: p.displayed.tones[i].color.h)
        }
        var lo = target - 90, hi = target + 90
        let mLo = miss(lo), mHi = miss(hi)
        guard mLo <= 0, mHi >= 0 else { return Hue.normalised(abs(mLo) <= abs(mHi) ? lo : hi) }
        for _ in 0..<steps {
            let mid = (lo + hi) / 2
            if miss(mid) <= 0 { lo = mid } else { hi = mid }
        }
        return Hue.normalised(abs(miss(lo)) <= abs(miss(hi)) ? lo : hi)
    }
}
