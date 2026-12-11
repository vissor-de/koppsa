import Foundation
import KoppsaColor
import KoppsaEngine

/// An element's tone slot (doc 10, 3 and 3.2): a palette tone, or a fixed custom colour.
///
/// A palette slot points at a palette tone by its stable id (`Tone.id`) with an optional mix and adjustments
/// (lightness, chroma, hue, opacity); `lightness` is the tone's OKLab lightness when it was assigned, used only to find
/// a stand-in when the tone has left the palette (doc 10, 5.3). A custom slot (`custom` set) is a fixed OKLCH colour
/// with an opacity that never follows the palette; its tone id is kept only as the slot's last palette tone.
public struct ToneRef: Sendable, Hashable, Codable {
    /// A perceptual mix with a second palette tone.
    public struct Mix: Sendable, Hashable, Codable {
        public var tone: UUID
        public var lightness: Double
        /// 0...1 toward the second tone.
        public var amount: Double

        public init(tone: UUID, lightness: Double, amount: Double) {
            self.tone = tone
            self.lightness = lightness
            self.amount = amount
        }

        public init(_ tone: Tone, amount: Double) {
            self.init(tone: tone.id, lightness: tone.color.L, amount: amount)
        }
    }

    public var tone: UUID
    public var lightness: Double
    public var mix: Mix?
    /// -0.4...0.4 added to OKLab lightness.
    public var lightnessShift: Double
    /// 0...3 of the tone's own chroma.
    public var chromaScale: Double
    /// -180...180 degrees around the tone's own hue (schema 2).
    public var hueShift: Double
    /// 0...1.
    public var opacity: Double
    /// A fixed colour (schema 2): set, the slot is custom and ignores the tone, mix and shifts.
    public var custom: OKLCH?

    public init(tone: UUID, lightness: Double, mix: Mix? = nil, lightnessShift: Double = 0, chromaScale: Double = 1,
                hueShift: Double = 0, opacity: Double = 1, custom: OKLCH? = nil) {
        self.tone = tone
        self.lightness = lightness
        self.mix = mix
        self.lightnessShift = lightnessShift
        self.chromaScale = chromaScale
        self.hueShift = hueShift
        self.opacity = opacity
        self.custom = custom
    }

    enum CodingKeys: String, CodingKey {
        case tone, lightness, mix, lightnessShift, chromaScale, hueShift, opacity, custom
    }

    /// Schema 1 slots have no hue shift and no custom colour: they read as 0 and nil, every other value kept.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tone = try c.decode(UUID.self, forKey: .tone)
        lightness = try c.decode(Double.self, forKey: .lightness)
        mix = try c.decodeIfPresent(Mix.self, forKey: .mix)
        lightnessShift = try c.decodeIfPresent(Double.self, forKey: .lightnessShift) ?? 0
        chromaScale = try c.decodeIfPresent(Double.self, forKey: .chromaScale) ?? 1
        hueShift = try c.decodeIfPresent(Double.self, forKey: .hueShift) ?? 0
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        custom = try c.decodeIfPresent(OKLCH.self, forKey: .custom)
    }

    public init(_ tone: Tone) {
        self.init(tone: tone.id, lightness: tone.color.L)
    }

    /// A fixed colour that does not follow the palette (the square mark, doc 10, 3.2).
    public var isCustom: Bool { custom != nil }

    /// A palette slot that is not the pure palette tone (the round "adjusted" dot, doc 10, 3.2). A custom slot is
    /// never "adjusted": it has its own mark.
    public var isAdjusted: Bool {
        !isCustom && (mix.map { $0.amount > 0 } == true || lightnessShift != 0 || chromaScale != 1 || hueShift != 0
            || opacity != 1)
    }

    /// The slot made custom with `colour`, opacity kept.
    public func customised(_ colour: OKLCH) -> ToneRef {
        var r = self
        r.custom = colour
        return r.validated()
    }

    /// Back to palette tone: the usable tone of `table` nearest `colour` by OKLab distance, no mix, no adjustments,
    /// opaque (as Reset to tone). Ties go to the earlier tone.
    public static func nearest(to colour: OKLab, in table: ToneTable) -> ToneRef? {
        func d(_ x: OKLab) -> Double {
            let dl = x.L - colour.L, da = x.a - colour.a, db = x.b - colour.b
            return dl * dl + da * da + db * db
        }
        guard let best = table.usable.min(by: { d($0.lab) < d($1.lab) }) else { return nil }
        return ToneRef(tone: best.id, lightness: best.lab.L)
    }

    public func validated() -> ToneRef {
        var r = self
        r.lightness = WallpaperRange.clamp(lightness, WallpaperRange.unit, or: 0.5)
        r.lightnessShift = WallpaperRange.clamp(lightnessShift, WallpaperRange.lightnessShift, or: 0)
        r.chromaScale = WallpaperRange.clamp(chromaScale, WallpaperRange.chromaScale, or: 1)
        r.hueShift = WallpaperRange.clamp(hueShift, WallpaperRange.hueShift, or: 0)
        r.opacity = WallpaperRange.clamp(opacity, WallpaperRange.unit, or: 1)
        if let c = custom {
            r.custom = OKLCH(L: WallpaperRange.clamp(c.L, WallpaperRange.unit, or: 0.5),
                             C: WallpaperRange.clamp(c.C, WallpaperRange.customChroma, or: 0),
                             h: WallpaperRange.angle(c.h))
        }
        if var m = mix {
            m.lightness = WallpaperRange.clamp(m.lightness, WallpaperRange.unit, or: 0.5)
            m.amount = WallpaperRange.clamp(m.amount, WallpaperRange.unit, or: 0)
            r.mix = m
        }
        return r
    }
}

/// A resolved colour: OKLab inside sRGB, plus opacity.
public struct ResolvedTone: Sendable, Hashable {
    public var lab: OKLab
    public var alpha: Double

    public init(lab: OKLab, alpha: Double = 1) {
        self.lab = lab
        self.alpha = alpha
    }

    /// Linear-light sRGB, clamped to 0...1.
    public var linear: LinearRGB { linear(in: .sRGB) }

    /// Linear light in `gamut`, clamped to 0...1 (K4b: Display P3 exports).
    public func linear(in gamut: Gamut) -> LinearRGB {
        let c = lab.linearRGB(in: gamut)
        return LinearRGB(r: min(max(c.r, 0), 1), g: min(max(c.g, 0), 1), b: min(max(c.b, 0), 1), gamut: gamut)
    }
}

/// The tones a recipe draws from: the frozen colours, or the palette as displayed (dials applied), with the recipe's
/// tone settings applied.
public struct ToneTable: Sendable {
    public struct Entry: Sendable, Hashable {
        public var id: UUID
        public var name: String?
        public var lab: OKLab
        public var enabled: Bool
        public var weight: Double
    }

    /// Every tone, in the recipe's order.
    public let entries: [Entry]
    /// The gamut resolved tones are mapped into: sRGB, or Display P3 for a P3 render (K4b).
    public private(set) var gamut: Gamut = .sRGB

    /// The same tones, resolved into `gamut`.
    public func mapped(to gamut: Gamut) -> ToneTable {
        var t = self
        t.gamut = gamut
        return t
    }

    /// A usable tone lies outside sRGB: only then does a P3 export differ (doc 10 5).
    public var hasWideTones: Bool { usable.contains { !OKLCH($0.lab).isInGamut(.sRGB) } }

    /// Throws `paletteMissing` when the recipe follows a palette and none is given.
    public init(recipe: WallpaperRecipe, palette: Palette?) throws {
        if let frozen = recipe.frozen, !frozen.isEmpty {
            self.init(source: frozen.map { ($0.id, $0.name, $0.color) }, settings: recipe.tones)
        } else if let palette {
            self.init(palette: palette, settings: recipe.tones)
        } else {
            throw WallpaperError.paletteMissing
        }
    }

    /// The palette as displayed (dials applied) with `settings`, kept within Display P3: a render maps the tones into
    /// its own gamut (K4b).
    public init(palette: Palette, settings: ToneSettings = ToneSettings()) {
        self.init(source: palette.displayed(mappedTo: .displayP3).tones.map { ($0.id, $0.name, $0.color) }, settings: settings)
    }

    init(source: [(UUID, String?, OKLCH)], settings: ToneSettings) {
        let byID = Dictionary(source.map { ($0.0, $0) }, uniquingKeysWith: { a, _ in a })
        entries = settings.ordered(source.map(\.0)).compactMap { id in
            guard let t = byID[id] else { return nil }
            let e = settings.entry(for: id)
            return Entry(id: id, name: t.1, lab: t.2.lab, enabled: e.enabled, weight: e.weight)
        }
    }

    /// The tones elements may use: the enabled ones, or all when every tone is off.
    public var usable: [Entry] {
        let on = entries.filter(\.enabled)
        return on.isEmpty ? entries : on
    }

    /// The tone itself when usable; otherwise the usable tone nearest in lightness to it (or to `lightness`, the
    /// tone's lightness when assigned, if it has left the palette). Ties go to the earlier tone.
    public func lab(for id: UUID, lightness: Double) -> OKLab {
        let usable = usable
        if let hit = usable.first(where: { $0.id == id }) { return hit.lab }
        let target = entries.first { $0.id == id }?.lab.L ?? lightness
        // `usable` is never empty: a palette has 1 to 12 tones, a frozen recipe at least one.
        let best = usable.min { abs($0.lab.L - target) < abs($1.lab.L - target) }
        return best?.lab ?? OKLab(L: target, a: 0, b: 0)
    }

    /// A custom slot: its colour, gamut mapped. A palette slot: mix in OKLab, then the lightness shift, the chroma
    /// scale and the hue shift, then gamut mapped into sRGB (or the table's gamut) the way palette tones are (doc 02,
    /// 5).
    public func resolve(_ ref: ToneRef) -> ResolvedTone {
        ResolvedTone(lab: unmapped(ref).mapped(to: gamut).lab, alpha: ref.opacity)
    }

    /// The slot's colour before gamut mapping (the picker draws its gamut edges from it).
    public func unmapped(_ ref: ToneRef) -> OKLCH {
        if let c = ref.custom { return c }
        var lch = OKLCH(base(ref))
        lch.L = min(max(lch.L + ref.lightnessShift, 0), 1)
        lch.C *= ref.chromaScale
        if ref.hueShift != 0, lch.hasHue { lch.h = WallpaperRange.angle(lch.h + ref.hueShift) }
        return lch
    }

    /// The palette tone with its mix, before any adjustment.
    public func base(_ ref: ToneRef) -> OKLab {
        var lab = self.lab(for: ref.tone, lightness: ref.lightness)
        if let m = ref.mix, m.amount > 0 {
            let other = self.lab(for: m.tone, lightness: m.lightness)
            lab = OKLab(L: lab.L + (other.L - lab.L) * m.amount, a: lab.a + (other.a - lab.a) * m.amount,
                        b: lab.b + (other.b - lab.b) * m.amount)
        }
        return lab
    }

    /// Below this chroma a tone has almost no hue: the picker's Hue shift is off for it (doc 10, 3.2).
    public static let hueShiftMinChroma = 0.02

    /// The slot's tone (with its mix) has enough chroma for a hue shift.
    public func canShiftHue(_ ref: ToneRef) -> Bool { OKLCH(base(ref)).C >= Self.hueShiftMinChroma }

    /// The darkest and lightest usable tones (light falloff and tinted grain).
    public var darkest: ResolvedTone { extreme(by: <) }
    public var lightest: ResolvedTone { extreme(by: >) }

    private func extreme(by better: (Double, Double) -> Bool) -> ResolvedTone {
        var best = usable.first?.lab ?? OKLab(L: 0.5, a: 0, b: 0)
        for e in usable where better(e.lab.L, best.L) { best = e.lab }
        return ResolvedTone(lab: OKLCH(best).mapped(to: gamut).lab)
    }
}
