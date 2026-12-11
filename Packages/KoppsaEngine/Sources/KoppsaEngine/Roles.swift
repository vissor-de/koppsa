import Foundation
import KoppsaColor

/// What fills a role: one of the palette's tones, or a colour made for the role (a synthesised text tone).
public enum RoleSource: Sendable, Hashable, Codable {
    case tone(UUID)
    case synthesised(OKLCH)
}

/// The five roles of doc 07: Background, Surface, Text, Accent and Highlight.
public struct RoleMap: Sendable, Hashable, Codable {
    public var background: RoleSource
    public var surface: RoleSource
    public var text: RoleSource
    public var accent: RoleSource
    public var highlight: RoleSource
    /// True when the accent fallback was used (no tone with C >= 0.08 reaches 3.0 against the background).
    public var lowContrastAccent: Bool

    public init(
        background: RoleSource, surface: RoleSource, text: RoleSource,
        accent: RoleSource, highlight: RoleSource, lowContrastAccent: Bool
    ) {
        self.background = background
        self.surface = surface
        self.text = text
        self.accent = accent
        self.highlight = highlight
        self.lowContrastAccent = lowContrastAccent
    }
}

/// Role assignment and role shuffle (doc 02, 10, as replaced by doc 07 and build step C6).
/// Everything works on `palette.displayed`; contrast is WCAG 2 on sRGB-mapped colours.
public enum Roles {
    static let textTarget = 4.5
    static let accentTarget = 3.0
    static let accentMinChroma = 0.08
    static let surfaceDelta = 0.03...0.12
    static let highlightHueGap = 60.0
    static let textChroma = 0.02

    // MARK: - Public API

    public static func automatic(for palette: Palette) -> RoleMap {
        let tones = palette.displayed.tones

        // 1. Background: light first, then dark, then anything.
        let bg = highestWeight(tones.filter { $0.color.L >= 0.85 })
            ?? highestWeight(tones.filter { $0.color.L <= 0.25 })
            // Safe: a Palette always has at least one tone.
            ?? highestWeight(tones)!
        let bgColor = bg.color

        // 2. Text: the strongest contrast against the background, or a synthesised tone.
        let others = tones.filter { $0.id != bg.id }
        let best = others.max { ratio($0.color, bgColor) < ratio($1.color, bgColor) }
        let text: RoleSource
        var textID: UUID?
        if let best, ratio(best.color, bgColor) >= textTarget {
            text = .tone(best.id)
            textID = best.id
        } else {
            text = .synthesised(synthesisedText(against: bgColor))
        }

        // 3. Accent.
        let remaining = others.filter { $0.id != textID }
        let (accentTone, low) = accent(from: remaining, background: bgColor)
        let accent: RoleSource
        if let accentTone {
            accent = .tone(accentTone.id)
        } else {
            accent = text  // a palette of one or two tones: nothing left for the accent
        }

        // 4. Surface, 5. Highlight.
        let afterAccent = remaining.filter { $0.id != accentTone?.id }
        let surfaceTone = surface(from: afterAccent, background: bgColor)
        let surface: RoleSource = surfaceTone.map { .tone($0.id) } ?? text
        let afterSurface = afterAccent.filter { $0.id != surfaceTone?.id }
        let highlight: RoleSource = highlight(from: afterSurface, accent: accentTone).map { .tone($0.id) } ?? accent

        return RoleMap(
            background: .tone(bg.id), surface: surface, text: text,
            accent: accent, highlight: highlight, lowContrastAccent: low
        )
    }

    /// The colour a role shows, taken from the displayed palette. An unknown tone ID falls back to mid grey.
    public static func color(_ source: RoleSource, in palette: Palette) -> OKLCH {
        switch source {
        case .synthesised(let c):
            return c
        case .tone(let id):
            return palette.displayed.tones.first { $0.id == id }?.color.mapped(to: .sRGB) ?? OKLCH(L: 0.5, C: 0, h: 0)
        }
    }

    /// The colour to draw on top of `fill`: background or text, whichever has the higher WCAG ratio against it.
    public static func onColor(for fill: OKLCH, in palette: Palette, map: RoleMap) -> OKLCH {
        let bg = color(map.background, in: palette), text = color(map.text, in: palette)
        return ratio(bg, fill) >= ratio(text, fill) ? bg : text
    }

    /// Alternative role mappings (doc 02, 10.2). The first is always the automatic one; then the best-scoring
    /// mapping with a new background, repeatedly; then, if needed, mappings with a new accent for their background.
    public static func shuffled(for palette: Palette, count: Int = 6) -> [RoleMap] {
        guard count > 0 else { return [] }
        let auto = automatic(for: palette)
        var picked = [auto]
        guard count > 1 else { return picked }

        let candidates = enumerate(palette)
            .filter { $0.map != auto }
            .enumerated()
            .sorted { $0.element.score != $1.element.score ? $0.element.score > $1.element.score : $0.offset < $1.offset }
            .map(\.element.map)

        for m in candidates where picked.count < count {
            if !picked.contains(where: { $0.background == m.background }) { picked.append(m) }
        }
        for m in candidates where picked.count < count {
            if !picked.contains(m),
               !picked.contains(where: { $0.background == m.background && $0.accent == m.accent }) {
                picked.append(m)
            }
        }
        return picked
    }

    // MARK: - Rules

    static func ratio(_ a: OKLCH, _ b: OKLCH) -> Double {
        WCAG.ratio(a.mapped(to: .sRGB), b.mapped(to: .sRGB))
    }

    /// Highest weight; on a tie, the earlier tone.
    static func highestWeight(_ tones: [Tone]) -> Tone? {
        tones.enumerated().max { a, b in
            a.element.weight != b.element.weight ? a.element.weight < b.element.weight : a.offset > b.offset
        }?.element
    }

    /// Background hue, C 0.02 (C 0 when the background has no hue), L by NearestPass to 4.5 from 0.2 on a light
    /// background or 0.9 on a dark one. If that start cannot pass, the other start is tried, then black or white.
    static func synthesisedText(against bg: OKLCH) -> OKLCH {
        let C = bg.hasHue ? textChroma : 0
        let light = bg.L >= 0.5
        for L in light ? [0.2, 0.9] : [0.9, 0.2] {
            let start = OKLCH(L: L, C: C, h: bg.h)
            if case .pass(let c) = NearestPass.find(foreground: start, background: bg, target: textTarget) {
                return c.mapped(to: .sRGB)
            }
        }
        let black = OKLCH(L: 0, C: 0, h: 0), white = OKLCH(L: 1, C: 0, h: 0)
        return ratio(black, bg) >= ratio(white, bg) ? black : white
    }

    /// Highest salience among tones with C >= 0.08 and 3.0 against the background (ties: higher chroma).
    /// Otherwise the highest-chroma tone, flagged low contrast.
    static func accent(from tones: [Tone], background bg: OKLCH) -> (Tone?, lowContrast: Bool) {
        let passing = tones.filter { $0.color.C >= accentMinChroma && ratio($0.color, bg) >= accentTarget }
        if let a = passing.max(by: { ($0.salience, $0.color.C) < ($1.salience, $1.color.C) }) {
            return (a, false)
        }
        return (tones.max { $0.color.C < $1.color.C }, true)
    }

    /// The tone closest to the background in L with 0.03 <= ΔL <= 0.12, or nil.
    static func surface(from tones: [Tone], background bg: OKLCH) -> Tone? {
        tones.filter { surfaceDelta.contains(abs($0.color.L - bg.L)) }
            .min { abs($0.color.L - bg.L) < abs($1.color.L - bg.L) }
    }

    /// The highest-chroma tone at least 60° from the accent in hue; otherwise the highest-chroma tone; nil if none.
    static func highlight(from tones: [Tone], accent: Tone?) -> Tone? {
        let far = tones.filter { t in
            guard let a = accent else { return true }
            return abs(Hue.difference(from: a.color.h, to: t.color.h)) >= highlightHueGap
        }
        return far.max { $0.color.C < $1.color.C } ?? tones.max { $0.color.C < $1.color.C }
    }

    // MARK: - Shuffle enumeration

    /// Every assignment of tones to background, text, accent and highlight (surface by rule 4) with text
    /// against background >= 4.5, and its score: text contrast (max 12) + accent contrast (max 6) + accent C × 10.
    static func enumerate(_ palette: Palette) -> [(map: RoleMap, score: Double)] {
        let tones = palette.displayed.tones
        var out = [(map: RoleMap, score: Double)]()
        for bg in tones {
            for text in tones where text.id != bg.id {
                let textRatio = ratio(text.color, bg.color)
                guard textRatio >= textTarget else { continue }
                for accent in tones where accent.id != bg.id && accent.id != text.id {
                    let accentRatio = ratio(accent.color, bg.color)
                    let score = min(textRatio, 12) + min(accentRatio, 6) + accent.color.C * 10
                    let low = !(accent.color.C >= accentMinChroma && accentRatio >= accentTarget)
                    let rest = tones.filter { $0.id != bg.id && $0.id != text.id && $0.id != accent.id }
                    let surfaceTone = surface(from: rest, background: bg.color)
                    let surface: RoleSource = surfaceTone.map { .tone($0.id) } ?? .tone(text.id)
                    // Highlight: any tone not holding background, text or surface; it may share the accent.
                    // The score does not depend on it, so rule 5's choice comes first and wins ties.
                    let free = tones.filter { $0.id != bg.id && $0.id != text.id && $0.id != surfaceTone?.id }
                    let preferred = highlight(from: free.filter { $0.id != accent.id }, accent: accent)?.id ?? accent.id
                    let ordered = free.filter { $0.id == preferred } + free.filter { $0.id != preferred }
                    for hl in ordered {
                        let map = RoleMap(
                            background: .tone(bg.id), surface: surface, text: .tone(text.id),
                            accent: .tone(accent.id), highlight: .tone(hl.id), lowContrastAccent: low
                        )
                        out.append((map, score))
                    }
                }
            }
        }
        return out
    }
}
