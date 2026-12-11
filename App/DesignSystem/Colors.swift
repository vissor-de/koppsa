import AppKit
import SwiftUI

/// An sRGB colour with alpha, as the design writes it (#rrggbb or rgba()).
struct RGBA: Hashable, Sendable {
    let r: UInt8, g: UInt8, b: UInt8
    let a: Double

    init(_ hex: UInt32, alpha: Double = 1) {
        r = UInt8((hex >> 16) & 0xff)
        g = UInt8((hex >> 8) & 0xff)
        b = UInt8(hex & 0xff)
        a = alpha
    }

    init(r: UInt8, g: UInt8, b: UInt8, a: Double) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// "#rrggbb", or "rgba(r,g,b,a)" when not opaque.
    /// The same colour at another alpha.
    func with(alpha: Double) -> RGBA { RGBA(r: r, g: g, b: b, a: alpha) }

    var css: String {
        a == 1 ? String(format: "#%02x%02x%02x", r, g, b) : "rgba(\(r),\(g),\(b),\(a))"
    }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: CGFloat(a))
    }

    var color: Color { Color(nsColor: nsColor) }
}

/// Where a colour's light value comes from (build plan H16).
enum LightSource: Hashable, Sendable {
    /// Read off a light design (screens 44 to 48); the design wins over the doc.
    case drawn
    /// Not drawn in light: an alias of the named drawn colour whose dark value equals this one's (or is within
    /// ΔE 0.02), or that has its role (H17), so it follows that colour in both modes; at `opacity` times its alpha.
    case matched(String, opacity: Double = 1)
    /// Black or white (or near-black) with opacity: the drawn opacity rule holds in both modes.
    case overlay
    /// Drawn dark in both modes (the image drop state, H17): the dark value, not following the appearance.
    case fixedDark
    /// Neither drawn nor matched: the dark value in both modes. TODO(design light): on the design list.
    case unmatched
    /// Its own dark value as drawn, and the light value of the named drawn colour (a value that colour already has,
    /// not a new one), where the dark value's opacity rule would vanish in light mode (C56, Group 21).
    case lightOf(String)
}

/// One UI colour with its dark value (doc 07 2.1 and the design files) and its light value (screens 44 to 48).
struct ColorToken: Hashable, Sendable, Identifiable {
    /// The doc 07 name (for example "bg.window"), or a descriptive name for values the doc only gives inline.
    let name: String
    let dark: RGBA
    let light: RGBA
    let source: LightSource

    init(name: String, dark: RGBA, light: RGBA, source: LightSource = .drawn) {
        self.name = name
        self.dark = dark
        self.light = light
        self.source = source
    }

    var id: String { name }

    /// Audit 4, A37: the opaque values a see-through fill takes while Reduce Transparency is on: existing tokens'
    /// values, never new ones. Nil for every other colour.
    var reducedDark: RGBA? = nil
    var reducedLight: RGBA? = nil

    /// This colour, opaque under Reduce Transparency with `dark` and `light` (values another token already has).
    func reducingTransparency(dark: RGBA, light: RGBA) -> ColorToken {
        var t = self
        t.reducedDark = dark
        t.reducedLight = light
        return t
    }

    /// Audit 4, A22 (decided, option a): the values a few roles take while Increase Contrast is on: another
    /// token's values (text.hint and text.faint take text.secondary; line, well.stroke and swatch.stroke take
    /// seed.swatch.ring; control borders take text.hint), never new ones. Nil for every other colour.
    var increasedDark: RGBA? = nil
    var increasedLight: RGBA? = nil

    /// This colour, taking `source`'s values under Increase Contrast.
    func increasingContrast(to source: ColorToken) -> ColorToken {
        var t = self
        t.increasedDark = source.dark
        t.increasedLight = source.light
        return t
    }

    /// Whether an appearance asks for more contrast: its high-contrast variant, or the system setting (an
    /// appearance the app names in Settings has no high-contrast variant of its own).
    /// Tests set this to resolve colours as if Increase Contrast were on (true) or off (false); nil reads the Mac.
    nonisolated(unsafe) static var increasedContrastOverride: Bool?

    static func increasesContrast(_ appearance: NSAppearance) -> Bool {
        if let increasedContrastOverride { return increasedContrastOverride }
        let match = appearance.bestMatch(from: [.accessibilityHighContrastDarkAqua, .accessibilityHighContrastAqua,
                                                .darkAqua, .aqua])
        return match == .accessibilityHighContrastDarkAqua || match == .accessibilityHighContrastAqua
            || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    /// Follows the window's appearance through an NSColor dynamic provider, Increase Contrast where the colour has
    /// values for it, and Reduce Transparency where it has opaque values.
    var nsColor: NSColor {
        let dark = dark.nsColor, light = light.nsColor
        let reduced = reducedDark.map { d in (d.nsColor, (reducedLight ?? d).nsColor) }
        let increased = increasedDark.map { d in (d.nsColor, (increasedLight ?? d).nsColor) }
        return NSColor(name: NSColor.Name(name)) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua, .accessibilityHighContrastDarkAqua,
                                                     .accessibilityHighContrastAqua]).map {
                $0 == .darkAqua || $0 == .accessibilityHighContrastDarkAqua
            } ?? false
            if let increased, ColorToken.increasesContrast(appearance) {
                return isDark ? increased.0 : increased.1
            }
            if let reduced, NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                return isDark ? reduced.0 : reduced.1
            }
            return isDark ? dark : light
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}

/// Every UI colour. Dark values: doc 07 section 2 and design/brand/Controls; light values read from screens 44 to 48
/// by position against their dark screens (02, 13, 17, 19, 21). A colour no light screen draws is an alias of the
/// drawn colour with its dark value, an overlay with the same opacity rule in both, or (unmatched) its dark value in
/// both, marked TODO(design light).
enum KColor {
    /// Drawn in light (the light value is the design's).
    private static func t(_ name: String, _ dark: RGBA, _ light: RGBA) -> ColorToken {
        ColorToken(name: name, dark: dark, light: light, source: .drawn)
    }

    /// Drawn with the same value in both modes.
    private static func same(_ name: String, _ value: RGBA) -> ColorToken {
        ColorToken(name: name, dark: value, light: value, source: .drawn)
    }

    /// Not drawn in light: follows the drawn colour with the same dark value, in both modes.
    /// Follows a drawn colour at an opacity, in both modes.
    private static func alias(_ name: String, _ source: ColorToken, opacity: Double) -> ColorToken {
        var t = ColorToken(name: name, dark: source.dark.with(alpha: source.dark.a * opacity),
                           light: source.light.with(alpha: source.light.a * opacity),
                           source: .matched(source.name, opacity: opacity))
        // Audit 4, A22: an alias follows its source under Increase Contrast too.
        t.increasedDark = source.increasedDark.map { $0.with(alpha: $0.a * opacity) }
        t.increasedLight = source.increasedLight.map { $0.with(alpha: $0.a * opacity) }
        return t
    }

    /// Drawn dark in both modes: the dark value whatever the appearance.
    private static func fixedDark(_ name: String, _ value: RGBA) -> ColorToken {
        ColorToken(name: name, dark: value, light: value, source: .fixedDark)
    }

    private static func alias(_ name: String, _ source: ColorToken) -> ColorToken {
        var t = ColorToken(name: name, dark: source.dark, light: source.light, source: .matched(source.name))
        t.increasedDark = source.increasedDark
        t.increasedLight = source.increasedLight
        return t
    }

    /// Black or white with opacity: the drawn opacity rule in both modes.
    private static func overlay(_ name: String, _ value: RGBA) -> ColorToken {
        ColorToken(name: name, dark: value, light: value, source: .overlay)
    }

    /// TODO(design light): no light value drawn and no drawn colour to match; the dark value in both.
    private static func unmatched(_ name: String, _ value: RGBA) -> ColorToken {
        ColorToken(name: name, dark: value, light: value, source: .unmatched)
    }

    private static func white(_ a: Double) -> RGBA { RGBA(r: 255, g: 255, b: 255, a: a) }
    private static func black(_ a: Double) -> RGBA { RGBA(r: 0, g: 0, b: 0, a: a) }

    // MARK: Doc 07 2.1

    static let bgWindowToken = t("bg.window", RGBA(0x0b0b0c), RGBA(0xf3f3f4))
    static let bgPanelToken = t("bg.panel", RGBA(0x151618), RGBA(0xfbfbfb))
    static let bgCardToken = t("bg.card", RGBA(0x1f2023), RGBA(0xf6f6f7))
    static let bgControlToken = t("bg.control", RGBA(0x2a2c30), RGBA(0xe4e4e7))
    static let lineToken = t("line", RGBA(0x26272a), RGBA(0xe4e4e7))
        .increasingContrast(to: seedSwatchRingToken) // Audit 4, A22 (a)
    static let textPrimaryToken = t("text.primary", RGBA(0xf4f4f5), RGBA(0x18181b))
    static let textSecondaryToken = t("text.secondary", RGBA(0xa1a3a8), RGBA(0x5b5d63))
    /// text.hint's own values, for the control borders that take them under Increase Contrast (A22), where
    /// text.hint itself takes text.secondary's.
    private static let textHintBaseToken = t("text.hint", RGBA(0x76787e), RGBA(0x86888e))
    static let textHintToken = t("text.hint", RGBA(0x76787e), RGBA(0x86888e))
        .increasingContrast(to: textSecondaryToken) // Audit 4, A22 (a)
    static let statusOkToken = t("status.ok", RGBA(0x7ddc9a), RGBA(0x1f8a4c))
    /// Audit 4, A4 (Visar, option B): status.ok where it is text (grades, passing ratios); dots and checks stay on
    /// status.ok.
    static let statusOkTextToken = t("status.ok.text", RGBA(0x7ddc9a), RGBA(0x007c3f))
    // TODO(design light): no light counterpart is drawn on screens 44 to 48 and none matches: dark in both.
    static let statusWarnToken = unmatched("status.warn", RGBA(0xf0a37f))  // TODO(design light)
    static let dangerTextToken = unmatched("danger.text", RGBA(0xff6369))  // TODO(design light)
    static let dangerFillToken = unmatched("danger.fill", RGBA(0xd92d33))  // TODO(design light)
    static let glowFromToken = t("glow.from", RGBA(0xf9c9a9), RGBA(0xc46a3a))
    static let glowToToken = same("glow.to", RGBA(0xceacf7))

    // MARK: Doc 07 2.2 to 2.5 and design/brand/Controls (values the doc gives inline, named here)

    static let panelTopToken = t("panel.top", RGBA(0x1a1b1e), RGBA(0xffffff))
    static let panelWashPeachToken = same("panel.wash.peach", RGBA(r: 244, g: 174, b: 148, a: 0.07))
    static let panelWashBlueToken = same("panel.wash.blue", RGBA(r: 142, g: 187, b: 206, a: 0.05))
    /// The brand boards (Controls, Wheels) draw softer washes than the screens: 5% and 3.5%.
    static let panelWashPeachBoardToken = unmatched("panel.wash.peach.board", RGBA(r: 244, g: 174, b: 148, a: 0.05))  // TODO(design light)
    static let panelWashBlueBoardToken = unmatched("panel.wash.blue.board", RGBA(r: 142, g: 187, b: 206, a: 0.035))  // TODO(design light)
    /// Screen 28's done dialog draws stronger washes: 10% and 8%.
    static let panelWashPeachDialogToken = unmatched("panel.wash.peach.dialog", RGBA(r: 244, g: 174, b: 148, a: 0.1))  // TODO(design light)
    static let panelWashBlueDialogToken = unmatched("panel.wash.blue.dialog", RGBA(r: 142, g: 187, b: 206, a: 0.08))  // TODO(design light)
    static let panelStrokeStartToken = t("panel.stroke.start", white(0.155), black(0.12))
    static let panelStrokeSide1Token = t("panel.stroke.side1", white(0.075), black(0.08))
    static let panelStrokeSide2Token = t("panel.stroke.side2", white(0.065), black(0.07))
    static let panelStrokeEndToken = t("panel.stroke.end", RGBA(r: 206, g: 172, b: 247, a: 0.175), RGBA(r: 140, g: 100, b: 220, a: 0.22))
    static let cardTopToken = t("card.top", RGBA(0x25262a), RGBA(0xfbfbfc))
    static let cardStrokeTopToken = t("card.stroke.top", white(0.135), black(0.11))
    static let cardStrokeBottomToken = t("card.stroke.bottom", white(0.058), black(0.08))
    static let primaryTopToken = t("button.primary.top", RGBA(0x4a4b51), RGBA(0xffffff))
    static let primaryBottomToken = t("button.primary.bottom", RGBA(0x3a3b40), RGBA(0xe9e9ec))
    static let primaryStrokeTopToken = t("button.primary.stroke.top", white(0.215), black(0.14))
    static let primaryStrokeBottomToken = t("button.primary.stroke.bottom", white(0.095), black(0.10))
    static let primaryShortcutToken = t("button.primary.shortcut", RGBA(0xb9bbc1), RGBA(0x9a9ca1))
    static let ghostTopToken = t("button.ghost.top", RGBA(0x26272b), RGBA(0xebebee))
    static let glowFillTopToken = t("button.glow.top", RGBA(0x232427), RGBA(0xececef))
    static let glowFillBottomToken = t("button.glow.bottom", RGBA(0x1b1c1f), RGBA(0xf4f4f6))
    // White label on danger.fill; not drawn in light: follows the white lock (seed.lock.icon).
    static let dangerLabelToken = alias("danger.label", seedLockIconToken)
    static let wellToken = t("well", RGBA(0x131416), RGBA(0xefeff1))
    static let wellStrokeToken = t("well.stroke", RGBA(0x242528), RGBA(0xe2e2e5))
        .increasingContrast(to: seedSwatchRingToken) // Audit 4, A22 (a)
    static let searchPillToken = t("search.pill", RGBA(0x232427), RGBA(0xececef))
    static let toggleOnToken = t("toggle.on", RGBA(0x6f7177), RGBA(0x18181b))
    static let toggleOnKnobToken = t("toggle.on.knob", RGBA(0xf4f4f5), RGBA(0xfffffe))
    static let toggleOffKnobToken = t("toggle.off.knob", RGBA(0x6e7076), RGBA(0x808287))
    static let keycapStrokeToken = t("keycap.stroke", RGBA(0x2c2d31), RGBA(0xe0e0e4))
    static let swatchStrokeToken = t("swatch.stroke", RGBA(0x2a2b2f), RGBA(0xe4e4e7))
        .increasingContrast(to: seedSwatchRingToken) // Audit 4, A22 (a)

    // MARK: Window shell (screens 02, 13, 44, 45, 49 to 51)

    /// The faint lilac glow over the top of the window; screen 44 draws the same value.
    static let windowGlowToken = same("window.glow", RGBA(r: 206, g: 172, b: 247, a: 0.05))
    /// The selected sidebar and rail item: a vertical fill with the card stroke.
    static let navSelectedTopToken = t("nav.selected.top", RGBA(0x2c2e32), RGBA(0xe7e7ea))
    static let navSelectedBottomToken = t("nav.selected.bottom", RGBA(0x26272b), RGBA(0xebebee))
    /// Shortcut keys in the sidebar, recent ages, and the unselected stage numbers.
    static let textFaintToken = t("text.faint", RGBA(0x55575c), RGBA(0xa1a3a8))
        .increasingContrast(to: textSecondaryToken) // Audit 4, A22 (a)
    /// Audit 4, A3 (Visar, option B): text.faint where it is text (shortcut glyphs, numbers, counts, placeholders);
    /// text.faint itself stays for the Curator mood bars' fill.
    static let textTertiaryToken = t("text.tertiary", RGBA(0x93959a), RGBA(0xa1a3a8))
        .increasingContrast(to: textSecondaryToken)
    /// The selected stage's number.
    static let stageNumberSelectedToken = t("stage.number.selected", RGBA(0x6b6d72), RGBA(0xc9cacd))

    // MARK: Start (screens 01 to 03, 44)

    /// The topic field's fill, top to bottom.
    static let topicFieldTopToken = t("topic.field.top", RGBA(0x202124), RGBA(0xffffff))
    static let topicFieldBottomToken = t("topic.field.bottom", RGBA(0x1b1c1f), RGBA(0xf4f4f6))
    /// The ring round the Seed door's swatch.
    static let seedSwatchRingToken = t("seed.swatch.ring", RGBA(0x3a3c41), RGBA(0xd4d4d8))
    /// The drop state (screen 03) is drawn dark in both modes (H17): its dark values whatever the appearance.
    static let dropDimToken = fixedDark("drop.dim", RGBA(r: 11, g: 11, b: 12, a: 0.82))
    static let dropDashToken = fixedDark("drop.dash", RGBA(0x6e7076))
    static let dropPhotoBorderToken = fixedDark("drop.photo.border", RGBA(0xf4f4f5))
    static let dropPillToken = fixedDark("drop.pill", RGBA(0xf4f4f5))
    static let dropPillLabelToken = fixedDark("drop.pill.label", RGBA(0x0b0b0c))
    static let dropTitleToken = fixedDark("drop.title", RGBA(0xf4f4f5))
    static let dropDetailToken = fixedDark("drop.detail", RGBA(0xa1a3a8))
    /// The Harmony door's hue ring: conic, in OKLCH, the longer way round between stops (same in light, screen 44).
    static let harmonyRingStops: [RGBA] = [RGBA(0xf48cae), RGBA(0x94adfb), RGBA(0x2bccb4), RGBA(0xa7bd58),
                                           RGBA(0xed9c55), RGBA(0xf48cae)]

    // MARK: Topic door (screens 04 to 06, 54, 55); not drawn in light: matched, overlay or TODO(design light)

    /// The selection ring: text.primary by role (H17), high contrast on the ground in both modes.
    static let proposalSelectedToken = alias("proposal.selected", textPrimaryToken)
    static let tagFillToken = overlay("tag.fill", RGBA(r: 11, g: 11, b: 12, a: 0.72))
    static let tagLabelToken = alias("tag.label", toggleOnKnobToken)
    static let ignoredStrikeToken = alias("ignored.strike", rulerTickMidToken)
    static let skeletonEdgeToken = alias("skeleton.edge", dialKnobEdgeToken)
    static let skeletonMidToken = alias("skeleton.mid", ghostTopToken)
    static let skeletonFitToken = alias("skeleton.fit", bgCardToken)
    /// The middle thinking dot, between glow.from and glow.to.
    static let thinkingMidToken = unmatched("thinking.mid", RGBA(0xe4b9d6))  // TODO(design light)

    // MARK: Library door (screens 07, 08, 68, 69); not drawn in light: matched or TODO(design light)

    /// The selected collection row in the sidebar.
    static let collectionSelectedToken = alias("collection.selected", ghostTopToken)
    /// The filter menu: fill, 1 px border, the chosen row.
    /// bg.panel at the drawn 0.97 in both modes (H17).
    static let menuFillToken = alias("menu.fill", bgPanelToken, opacity: 0.97)
    static let menuStrokeToken = alias("menu.stroke", seedSwatchRingToken)
    /// Menus' rows (every placed menu, `KMenuRowStyle`): the hovered row one grey step past the old bg.card step,
    /// so it reads against the menu's fill, nav.selected.top in dark and bg.control in light; the chosen row one step
    /// stronger again, button.primary.bottom in dark and dial.knob.centre in light (the grey scale ends at bg.control
    /// in light). Existing values only.
    static let menuRowHoverToken = ColorToken(name: "menu.row.hover", dark: navSelectedTopToken.dark,
                                              light: bgControlToken.light, source: .lightOf("bg.control"))
    static let menuSelectedToken = ColorToken(name: "menu.selected", dark: primaryBottomToken.dark,
                                              light: dialKnobCentreToken.light, source: .lightOf("dial.knob.centre"))
    /// The temperature range track: cool, neutral and warm stops.
    static let temperatureCoolToken = unmatched("temperature.cool", RGBA(0x6fa6d9))  // TODO(design light)
    static let temperatureNeutralToken = unmatched("temperature.neutral", RGBA(0xb9b2c4))  // TODO(design light)
    static let temperatureWarmToken = unmatched("temperature.warm", RGBA(0xe7a37a))  // TODO(design light)

    // MARK: Image door (screens 09, 10, 34); not drawn in light: matched or overlay

    /// The drop zone: fill, the 1 px dots every 18 px, the 1.5 px dashed border.
    static let imageZoneToken = alias("image.zone", wellToken)
    static let imageZoneDotToken = alias("image.zone.dot", swatchStrokeToken)
    static let imageZoneDashToken = alias("image.zone.dash", seedSwatchRingToken)
    /// A recent image's inset ring.
    /// Audit 4, A8: white 8% vanishes round a near-white photo on a light card, so light takes card.stroke.top's
    /// light value (black 11%), as seed.field.ring does: an existing value, not a new colour.
    static let imageThumbRingToken = ColorToken(name: "image.thumb.ring", dark: white(0.08),
                                                light: cardStrokeTopToken.light, source: .lightOf("card.stroke.top"))
    /// A pin's 3 px border and the selected pin's label pill.
    static let imagePinBorderToken = alias("image.pin.border", seedLockIconToken)
    /// Dark: the drawn rgba(11, 11, 12, .78). Light (C27, C29, decided in Group 3): panel.top's light value, so
    /// text.primary and text.secondary read on it in both modes. No new colour.
    static let imagePinLabelToken = ColorToken(name: "image.pin.label", dark: RGBA(r: 11, g: 11, b: 12, a: 0.78),
                                               light: panelTopToken.light, source: .drawn)
        // Audit 4, A37: opaque under Reduce Transparency: bg.window's dark value (the same #0b0b0c), panel.top's light.
        .reducingTransparency(dark: bgWindowToken.dark, light: panelTopToken.light)

    // MARK: Seed door (screen 11); not drawn in light: overlays, and the white lock screen 45 draws in both

    /// The seed swatch's 1 px inset ring: white 15% as screen 11 draws it in dark. C56 (Group 21): a white ring
    /// vanishes on a light swatch in light mode, so light takes the card stroke's light value (black 11%), an existing
    /// token's value, not a new colour.
    static let seedFieldRingToken = ColorToken(name: "seed.field.ring", dark: white(0.15),
                                               light: cardStrokeTopToken.light, source: .lightOf("card.stroke.top"))
    /// The lock badge on the seed tone: fill, 1 px border and the white lock.
    static let seedLockFillToken = overlay("seed.lock.fill", black(0.25))
    static let seedLockBorderToken = overlay("seed.lock.border", white(0.25))
    static let seedLockIconToken = same("seed.lock.icon", RGBA(0xffffff))

    // MARK: Iterate (screens 13 and 45, and the screens off Iterate)

    /// A tone card's sheen (0.10 to nothing at 38%) and inset ring.
    static let iterateCardSheenToken = same("iterate.card.sheen", white(0.10))
    static let iterateCardRingToken = same("iterate.card.ring", white(0.10))
    /// The lock badge on a tone card: fill and 1 px border; the lock is white (seed.lock.icon).
    static let iterateLockFillToken = same("iterate.lock.fill", RGBA(r: 10, g: 12, b: 12, a: 0.28))
    static let iterateLockBorderToken = same("iterate.lock.border", white(0.22))
    /// Palette tags: fill and 1 px border.
    static let iterateTagFillToken = t("iterate.tag.fill", RGBA(0x131416), RGBA(0xefeff1))
    static let iterateTagBorderToken = t("iterate.tag.border", RGBA(0x26272a), RGBA(0xe4e4e7))
    /// The colour map's hue ticks, every 10° (screens 13 and 45): every third long, in each appearance. Its rings
    /// are bg.control, its axes line, the warm axis glow.from at 0.35, the dots' rims bg.window, the labels
    /// text.secondary.
    /// Screen 14's "in use" samples: a 1 px inset ring, white at 0.08.
    /// Audit 4, A8: as image.thumb.ring, card.stroke.top's light value in light.
    static let iterateSampleRingToken = ColorToken(name: "iterate.sample.ring", dark: white(0.08),
                                                   light: cardStrokeTopToken.light, source: .lightOf("card.stroke.top"))
    /// Split (screen 57): the label behind "Split from Fuji" (the bracket is glow.to).
    static let splitBracketLabelToken = alias("split.bracket.label", bgPanelToken)
    /// History (screen 26): an entry's icon disc and its border; the previewed entry's fill and 1 px inset ring.
    static let historyIconFillToken = alias("history.icon.fill", panelTopToken)
    static let historyIconBorderToken = alias("history.icon.border", keycapStrokeToken)
    static let historyRowSelectedToken = alias("history.row.selected", ghostTopToken)
    static let historyRowRingToken = alias("history.row.ring", iterateMapTickMinorToken)
    /// Compare (screen 16): a figure below main's (above main's is glow.from); the graph's main line and its
    /// change dots' rims; the second branch's line at 0.8.
    static let compareDeltaDownToken = unmatched("compare.delta.down", RGBA(0xa9c7f9))  // TODO(design light)
    static let compareGraphLineToken = alias("compare.graph.line", rulerTickMidToken)
    /// Audit 4, A3: the graph's nodes keep the shortcut glyph's former value; only the glyph changed.
    static let compareGraphNodeToken = t("compare.graph.node", RGBA(0x8a8c92), RGBA(0x9a9ca1))
    /// Apply (screens 17, 46, 62): the preview's inner ring and the role swatches' (inset 1 px white, both modes).
    static let applyPreviewRingToken = same("apply.preview.ring", white(0.06))
    static let applySwatchRingToken = same("apply.swatch.ring", white(0.12))
    /// Systemize (screens 19, 47 and 66): the 1 px ring on Dark column swatches and the Dark preview card.
    static let systemizeDarkRingToken = t("systemize.dark.ring", RGBA(0x3a3b3f), RGBA(0xd4d4d8))
    /// Screen 20 (not drawn in light; matched or TODO(design light)): the failure count's disc, the
    /// selected fix's 1 px border, and the fix radios on and off. Screen 67: the dialog's dim.
    static let systemizeFailDiscToken = unmatched("systemize.fail.disc", RGBA(0x3a2419))  // TODO(design light)
    static let systemizeFixSelectedToken = alias("systemize.fix.selected", rulerTickMidToken)
    static let systemizeRadioOnToken = alias("systemize.radio.on", textPrimaryToken)
    static let systemizeRadioOffToken = alias("systemize.radio.off", trackScaleMajorToken)
        .increasingContrast(to: textHintBaseToken) // Audit 4, A22 (a): a control border takes text.hint
    /// Export (screens 21 and 48): the previewed format's row, the code panel, its line numbers (and the Later
    /// rows' icons), and the code colours for names and values.
    static let exportRowSelectedToken = t("export.row.selected", RGBA(0x26272b), RGBA(0xebebee))
    static let exportRowSelectedStrokeToken = t("export.row.selected.stroke", RGBA(0x3a3c41), RGBA(0xd4d4d8))
    static let codeBackgroundToken = t("code.bg", RGBA(0x101113), RGBA(0xf7f7f8))
    static let codeStrokeToken = t("code.stroke", RGBA(0x222326), RGBA(0xe2e2e5))
    static let codeGutterToken = t("code.gutter", RGBA(0x7d7f84), RGBA(0xb4b6bb))
    static let codeNameToken = t("code.name", RGBA(0xc9b8f5), RGBA(0x6a4bd1))
    static let codeValueToken = t("code.value", RGBA(0xf9c9a9), RGBA(0xb15928))
    static let dialogScrimToken = overlay("dialog.scrim", RGBA(r: 5, g: 5, b: 6, a: 0.62))

    // MARK: Your library (screens 23, 36, 59, 60, 61); not drawn in light: matched or TODO(design light)

    /// Screen 36: the five dashed slots, 1.5 px, and their numbers.
    static let libraryEmptyDashToken = alias("library.empty.dash", seedSwatchRingToken)
    /// Audit 4, A3: keeps the code gutter's former value; only the gutter changed.
    static let libraryEmptyNumberToken = t("library.empty.number", RGBA(0x45474c), RGBA(0xb4b6bb))
    /// Screen 61: the "↵ save esc cancel" pill's stroke (fill bg.card).
    static let hintPillStrokeToken = alias("hint.pill.stroke", iterateMapTickMinorToken)
    // Settings and About (screens 25, 30 to 32, 70). Not drawn in light: matched.
    /// The selected tab: fill #26272b with a 1 px inset ring #34363b.
    static let settingsTabFillToken = alias("settings.tab.fill", ghostTopToken)
    static let settingsTabRingToken = alias("settings.tab.ring", iterateMapTickMinorToken)
    /// About's app icon: #1c1c1e to #0d0d0d, 1 px #2a2a2c.
    static let aboutIconTopToken = alias("about.icon.top", glowFillBottomToken)
    static let aboutIconBottomToken = alias("about.icon.bottom", bgWindowToken)
    static let aboutIconBorderToken = alias("about.icon.border", swatchStrokeToken)
    // The keyboard shortcuts sheet (screen 37). Not drawn in light: matched, and its wash TODO(design light).
    /// The sheet's peach wash, 6% (its blue-grey wash is panel.wash.blue, 5%).
    static let panelWashPeachSheetToken = unmatched("panel.wash.peach.sheet", RGBA(r: 244, g: 174, b: 148, a: 0.06))  // TODO(design light)
    /// A key cap: #2a2b2f to bg.card, with the card stroke.
    static let shortcutCapTopToken = alias("shortcut.cap.top", swatchStrokeToken)
    static let iterateMapTickMajorToken = t("iterate.map.tick.major", RGBA(0x55575c), RGBA(0xa1a3a8))
    static let iterateMapTickMinorToken = t("iterate.map.tick.minor", RGBA(0x34363b), RGBA(0xdcdce0))

    // MARK: Dials, rulers, tracks and the harmony wheel (Controls, Wheels, screens 13, 14, 45, 56)

    /// Track and ruler wells: well fill with this 1 px border (Controls; screens 13 and 45).
    static let wellLineToken = t("well.line", RGBA(0x222326), RGBA(0xe2e2e5))
    /// Audit 4, A7 (Visar, option B): the unchecked checkbox's outline only. well.stroke's values lightened or
    /// darkened in OKLCH lightness alone to the first step at 3:1 on panel.top and bg.panel (the dialog it sits on).
    static let checkboxStrokeToken = t("checkbox.stroke", RGBA(0x65666a), RGBA(0x929294))
    static let dialTickOnToken = t("dial.tick.on", RGBA(0x6f7177), RGBA(0x18181b))
    static let dialTickOffToken = t("dial.tick.off", RGBA(0x36383c), RGBA(0xdadade))
    /// The knob's radial gradient: centre colour, then edge colour.
    static let dialKnobCentreToken = t("dial.knob.centre", RGBA(0x34363b), RGBA(0xdcdce0))
    static let dialKnobEdgeToken = t("dial.knob.edge", RGBA(0x1c1d20), RGBA(0xf1f1f3))
    // Rulers: screen 45 draws the Shuffle strength ruler's ticks in light.
    static let rulerTickMajorToken = t("ruler.tick.major", RGBA(0x8a8c92), RGBA(0x9a9ca1))
    static let rulerTickMidToken = t("ruler.tick.mid", RGBA(0x4a4c51), RGBA(0xc4c6ca))
    static let rulerTickMinorToken = t("ruler.tick.minor", RGBA(0x34363b), RGBA(0xdcdce0))
    /// The scale under the lightness track on Iterate (screens 13 and 45 draw the same values).
    static let trackScaleMajorToken = same("track.scale.major", RGBA(0x5a5c61))
    static let trackScaleMinorToken = same("track.scale.minor", RGBA(0x3a3c40))
    /// The "to" between the two ends of a track's range (screens 13 and 45).
    static let trackRangeJoinToken = t("track.range.join", RGBA(0x45474c), RGBA(0xb4b6bb))
    /// Ring round an unselected tone dot and round a tone bar (screens 13 and 45 draw the same values).
    static let markerRingToken = same("marker.ring", white(0.22))
    static let markerBarRingToken = same("marker.bar.ring", white(0.35))
    // The harmony wheel is drawn dark only (Wheels, screens 12 and 39 to 43): matched, and its ticks an overlay.
    static let wheelDiskCentreToken = alias("wheel.disk.centre", dialKnobEdgeToken)
    static let wheelDiskEdgeToken = alias("wheel.disk.edge", wellToken)
    static let wheelDiskStrokeToken = alias("wheel.disk.stroke", swatchStrokeToken)
    static let wheelTickToken = overlay("wheel.tick", RGBA(0x0b0b0c, alpha: 0.55))

    // MARK: Harmony door (screen 12b): drawn dark only. Audit 4, A1: light takes the light value of the token each role
    // matches elsewhere (as C56 and K5a do), no new colour: the card as card.top and bg.card, the disc as the wheel
    // disk, the ticks as the ruler's.

    /// A dark value drawn on 12b with the light value of the matching drawn token.
    private static func harmony(_ name: String, _ dark: RGBA, lightOf source: ColorToken) -> ColorToken {
        ColorToken(name: name, dark: dark, light: source.light, source: .lightOf(source.name))
    }

    /// The centre disc's radial fill (centre to edge) and its 1 pt border.
    static let harmonyDiscCentreToken = harmony("harmony.disc.centre", RGBA(0x1e1f22), lightOf: dialKnobEdgeToken)
    static let harmonyDiscEdgeToken = harmony("harmony.disc.edge", RGBA(0x111214), lightOf: wellToken)
    static let harmonyDiscStrokeToken = harmony("harmony.disc.stroke", RGBA(0x2a2b2f), lightOf: swatchStrokeToken)
    /// The dashed guide circle inside the disc.
    static let harmonyGuideToken = harmony("harmony.guide", RGBA(0x24252a), lightOf: wellStrokeToken)
    /// The tick ring: every 5 degrees, and every 30 degrees.
    static let harmonyTickMinorToken = harmony("harmony.tick.minor", RGBA(0x3a3c41), lightOf: rulerTickMidToken)
    static let harmonyTickMajorToken = harmony("harmony.tick.major", RGBA(0x8a8c92), lightOf: rulerTickMajorToken)
    /// The controls card's fill, top to 220 pt down.
    static let harmonyCardTopToken = harmony("harmony.card.top", RGBA(0x1d1e21), lightOf: cardTopToken)
    static let harmonyCardBottomToken = harmony("harmony.card.bottom", RGBA(0x18191c), lightOf: bgCardToken)
    /// The white middles of the wheel's gradient hairlines (inner 12%, outer 8%) and the card's stroke, 160°:
    /// white 13% to 6% at 40% to glow.to at 16%. Light: the card stroke's black 11% and 8%.
    static let harmonyHairlineInnerMidToken = harmony("harmony.hairline.inner.mid", white(0.12), lightOf: cardStrokeTopToken)
    static let harmonyHairlineOuterMidToken = harmony("harmony.hairline.outer.mid", white(0.08),
                                                      lightOf: cardStrokeBottomToken)
    /// Audit 3, D34 (screen 12b): the hairlines' peach end, panel.wash.peach's colour (#f4ae94), not glow.from.
    /// Light keeps glow.from's light value: no light Harmony screen is drawn.
    static let harmonyHairlinePeachToken = t("harmony.hairline.peach", RGBA(0xf4ae94), glowFromToken.light)
    static let harmonyCardStrokeStartToken = harmony("harmony.card.stroke.start", white(0.13), lightOf: cardStrokeTopToken)
    static let harmonyCardStrokeMidToken = harmony("harmony.card.stroke.mid", white(0.06), lightOf: cardStrokeBottomToken)
    static let harmonyCardStrokeEndToken = alias("harmony.card.stroke.end", glowToToken, opacity: 0.16)

    /// Wallpapers (screens 73 to 90).
    /// New wallpaper's dashed card border (#3a3c41, screen 85).
    static let wallpaperNewCardDashToken = alias("wallpaper.new.card.dash", seedSwatchRingToken)
    /// The Tones row's tone minis: the 1 px white ring at 12% (screen 73), as Apply's swatches.
    /// Audit 3, D105 (screens 73, 88): white 12% dark, black 10% light.
    static let wallpaperMiniRingToken = t("wallpaper.mini.ring", white(0.12), black(0.10))
    /// The empty state's Pick a palette box (#17181a, screen 89). K5a: no light screen draws it; light takes the
    /// well's light value, the box it stands for in light chrome (screen 45), not a new colour.
    static let wallpaperPickFillToken = ColorToken(name: "wallpaper.pick.fill", dark: RGBA(0x17181a),
                                                   light: wellToken.light, source: .lightOf("well"))
    /// The empty state's feature icon boxes: bg.card with the swatch stroke (#1f2023, #2a2b2f; screen 89).
    static let wallpaperFeatureFillToken = alias("wallpaper.feature.fill", bgCardToken)
    static let wallpaperFeatureStrokeToken = alias("wallpaper.feature.stroke", swatchStrokeToken)
    /// The palette menu (screen 90): fill #232427 to #1c1d20, dividers and the search field's border #2a2b2f.
    static let wallpaperMenuTopToken = alias("wallpaper.menu.top", glowFillTopToken)
    static let wallpaperMenuBottomToken = alias("wallpaper.menu.bottom", dialKnobEdgeToken)
    static let wallpaperMenuLineToken = alias("wallpaper.menu.line", swatchStrokeToken)
    /// Its stroke, 160°: white 18% to 7% at 40% to glow.to at 22%. K5a: white vanishes on the light menu, so light
    /// takes the card stroke's light values (black 11% and 8%), as screen 88's buttons draw their border.
    static let wallpaperMenuStrokeStartToken = ColorToken(name: "wallpaper.menu.stroke.start", dark: white(0.18),
                                                          light: cardStrokeTopToken.light, source: .lightOf("card.stroke.top"))
    static let wallpaperMenuStrokeMidToken = ColorToken(name: "wallpaper.menu.stroke.mid", dark: white(0.07),
                                                        light: cardStrokeBottomToken.light,
                                                        source: .lightOf("card.stroke.bottom"))
    static let wallpaperMenuStrokeEndToken = alias("wallpaper.menu.stroke.end", glowToToken, opacity: 0.22)
    /// K3b: handles and the label chip sit on the image, so they keep their drawn values in both modes (screen 73;
    /// K5a: screen 88 draws them so in light). A handle's ring and the knobs: #f4f4f5.
    static let wallpaperHandleRingToken = same("wallpaper.handle.ring", RGBA(0xf4f4f5))
    /// The tangent knobs' centre: #151618.
    static let wallpaperHandleKnobToken = same("wallpaper.handle.knob", RGBA(0x151618))
    /// Grid lines: white at 42%; the spread ring (dashed): white at 70% (88 draws both in light).
    static let wallpaperHandleGuideToken = same("wallpaper.handle.guide", white(0.42))
    static let wallpaperHandleSpreadToken = same("wallpaper.handle.spread", white(0.7))
    /// K4 (screens 74 to 77): Linear's line and Conic's start line, white at 90%; Aurora's outline and Radial's
    /// focal line, white at 80%; Conic's circle guide, white at 65%. Radial's ellipse is the spread ring's 70%.
    static let wallpaperHandleAxisToken = overlay("wallpaper.handle.axis", white(0.9))
    static let wallpaperHandleOutlineToken = overlay("wallpaper.handle.outline", white(0.8))
    static let wallpaperHandleCircleToken = overlay("wallpaper.handle.circle", white(0.65))
    /// K4a (screens 79, 80, 83): Rings' other boundaries, a stripe's edges, hidden tiles and Flow's pushes, white at
    /// 45%; the stroke being painted, white at 75%.
    static let wallpaperHandleFaintToken = overlay("wallpaper.handle.faint", white(0.45))
    static let wallpaperHandleTrailToken = overlay("wallpaper.handle.trail", white(0.75))
    /// K4b: the selected ring's boundary (screen 79) and a selected stripe's other edge (screen 80).
    static let wallpaperHandleBoundaryToken = overlay("wallpaper.handle.boundary", white(0.85))
    static let wallpaperHandleDividerToken = overlay("wallpaper.handle.divider", white(0.5))
    /// The label chip: #151618 at 92% with a white 14% border, its value #a1a3a8 (88 draws it so in light).
    static let wallpaperChipFillToken = same("wallpaper.chip.fill", RGBA(r: 21, g: 22, b: 24, a: 0.92))
        // Audit 4, A37: opaque under Reduce Transparency: wallpaper.handle.knob's #151618, in both modes as drawn.
        .reducingTransparency(dark: wallpaperHandleKnobToken.dark, light: wallpaperHandleKnobToken.light)
    static let wallpaperChipStrokeToken = same("wallpaper.chip.stroke", white(0.14))
    /// Audit 3, D106 (screen 88): the Selection card's tone chip swatch, white 14% dark, black 10% light (the label
    /// chips on the preview keep wallpaper.chip.stroke).
    static let wallpaperToneChipStrokeToken = t("wallpaper.tone.chip.stroke", white(0.14), black(0.10))
    static let wallpaperChipValueToken = same("wallpaper.chip.value", RGBA(0xa1a3a8))
    /// The Selection card (screen 73): #1d1e21 with a #26272b border.
    /// K4b (86, 91): the toast over the preview, and the other sizes' crop frames.
    /// K5a: the toast's text follows the appearance, so in light it sits on the panel's light value with the card
    /// stroke's (as the app's toasts in light chrome), not on the dark chip.
    static let wallpaperToastFillToken = ColorToken(name: "wallpaper.toast.fill", dark: RGBA(r: 21, g: 22, b: 24, a: 0.94),
                                                    light: bgPanelToken.light, source: .lightOf("bg.panel"))
        // Audit 4, A37: opaque under Reduce Transparency: bg.panel in both modes (the same #151618 in dark).
        .reducingTransparency(dark: bgPanelToken.dark, light: bgPanelToken.light)
    static let wallpaperToastStrokeToken = ColorToken(name: "wallpaper.toast.stroke", dark: white(0.14),
                                                      light: cardStrokeTopToken.light, source: .lightOf("card.stroke.top"))
    static let wallpaperCropFrameToken = overlay("wallpaper.crop.frame", white(0.75))
    /// K6 (92, 93): Describe it's field, #1c1d20 to #18191b (the applied state #18191b with the swatch stroke); the
    /// dot between the line's parts #3a3c41. No screen draws them in light: they take the light values of the Topic
    /// field and the seed swatch ring. Audit 4, A6: an unknown word is text.secondary, no token of its own.
    static let wallpaperDescribeTopToken = ColorToken(name: "wallpaper.describe.top", dark: RGBA(0x1c1d20),
                                                      light: topicFieldTopToken.light, source: .lightOf("topic.field.top"))
    static let wallpaperDescribeBottomToken = ColorToken(name: "wallpaper.describe.bottom", dark: RGBA(0x18191b),
                                                         light: topicFieldBottomToken.light,
                                                         source: .lightOf("topic.field.bottom"))
    /// The Describe it sparkle: glow.to in dark, text.secondary in light (screens 73 and 88).
    static let wallpaperDescribeSparkleToken = ColorToken(name: "wallpaper.describe.sparkle", dark: glowToToken.dark,
                                                          light: textSecondaryToken.light,
                                                          source: .lightOf("text.secondary"))
    static let wallpaperDescribeDotToken = ColorToken(name: "wallpaper.describe.dot", dark: RGBA(0x3a3c41),
                                                      light: seedSwatchRingToken.light, source: .lightOf("seed.swatch.ring"))
    /// K5a: screen 88 draws the Selection card #f6f6f7 with a #ebebee border (the ghost top's light value).
    static let wallpaperSelectionFillToken = t("wallpaper.selection.fill", RGBA(0x1d1e21), RGBA(0xf6f6f7))
    static let wallpaperSelectionStrokeToken = alias("wallpaper.selection.stroke", ghostTopToken)

    // MARK: Moved here from the screens (H16), values unchanged

    /// Systemize's anchor dot on a dark swatch (screens 19 and 47 draw it white in both modes); on a light swatch the
    /// dot is bg.window.
    static let systemizeAnchorDotToken = same("systemize.anchor.dot", RGBA(0xffffff))
    /// The Harmony door card's ring mask on Start (only its opacity counts: opaque keeps the ring).
    static let startRingMaskToken = overlay("start.ring.mask", RGBA(0x000000))
    /// Fuji from the example content (doc 07 section 4), as screen 11 draws it: the Seed door's first seed.
    static let exampleSeedHex = "#1f40b6"

    /// Every token, doc 07 2.1 first, in table order.
    static let all: [ColorToken] = [
        bgWindowToken, bgPanelToken, bgCardToken, bgControlToken, lineToken, textPrimaryToken, textSecondaryToken,
        textHintToken, statusOkToken, statusWarnToken, dangerTextToken, dangerFillToken, glowFromToken, glowToToken,
        panelTopToken, panelWashPeachToken, panelWashBlueToken, panelWashPeachBoardToken, panelWashBlueBoardToken,
        panelWashPeachDialogToken, panelWashBlueDialogToken,
        panelStrokeStartToken, panelStrokeSide1Token,
        panelStrokeSide2Token, panelStrokeEndToken, cardTopToken, cardStrokeTopToken, cardStrokeBottomToken,
        primaryTopToken, primaryBottomToken, primaryStrokeTopToken, primaryStrokeBottomToken, primaryShortcutToken,
        ghostTopToken, glowFillTopToken, glowFillBottomToken, dangerLabelToken, wellToken, wellStrokeToken,
        searchPillToken, toggleOnToken, toggleOnKnobToken, toggleOffKnobToken, keycapStrokeToken, swatchStrokeToken,
        wellLineToken, dialTickOnToken, dialTickOffToken, dialKnobCentreToken, dialKnobEdgeToken,
        rulerTickMajorToken, rulerTickMidToken, rulerTickMinorToken, trackScaleMajorToken, trackScaleMinorToken,
        trackRangeJoinToken, markerRingToken, markerBarRingToken, wheelDiskCentreToken, wheelDiskEdgeToken,
        wheelDiskStrokeToken, wheelTickToken, windowGlowToken, navSelectedTopToken, navSelectedBottomToken,
        textFaintToken, stageNumberSelectedToken, topicFieldTopToken, topicFieldBottomToken, seedSwatchRingToken,
        dropDimToken, dropDashToken, dropPhotoBorderToken, dropPillToken, dropPillLabelToken, dropTitleToken,
        dropDetailToken, proposalSelectedToken, tagFillToken, tagLabelToken, ignoredStrikeToken, skeletonEdgeToken,
        skeletonMidToken, skeletonFitToken, thinkingMidToken, collectionSelectedToken, menuFillToken, menuStrokeToken,
        menuSelectedToken, menuRowHoverToken, temperatureCoolToken, temperatureNeutralToken, temperatureWarmToken, imageZoneToken,
        imageZoneDotToken, imageZoneDashToken, imageThumbRingToken, imagePinBorderToken, imagePinLabelToken,
        seedFieldRingToken, seedLockFillToken, seedLockBorderToken,
        seedLockIconToken, iterateCardSheenToken, iterateCardRingToken, iterateLockFillToken, iterateLockBorderToken,
        iterateTagFillToken, iterateTagBorderToken, iterateMapTickMajorToken, iterateMapTickMinorToken, iterateSampleRingToken,
        splitBracketLabelToken, historyIconFillToken, historyIconBorderToken,
        historyRowSelectedToken, historyRowRingToken, compareDeltaDownToken, compareGraphLineToken,
        compareGraphNodeToken, applyPreviewRingToken, applySwatchRingToken, systemizeDarkRingToken,
        systemizeFailDiscToken, systemizeFixSelectedToken, systemizeRadioOnToken, systemizeRadioOffToken, dialogScrimToken,
        exportRowSelectedToken, exportRowSelectedStrokeToken, codeBackgroundToken, codeStrokeToken, codeGutterToken,
        codeNameToken, codeValueToken, libraryEmptyDashToken, libraryEmptyNumberToken, textTertiaryToken,
        statusOkTextToken, checkboxStrokeToken,
        hintPillStrokeToken, settingsTabFillToken, settingsTabRingToken, aboutIconTopToken, aboutIconBottomToken,
        aboutIconBorderToken, panelWashPeachSheetToken, shortcutCapTopToken, systemizeAnchorDotToken,
        startRingMaskToken, harmonyDiscCentreToken, harmonyDiscEdgeToken, harmonyDiscStrokeToken, harmonyGuideToken,
        harmonyTickMinorToken, harmonyTickMajorToken, harmonyCardTopToken, harmonyCardBottomToken,
        harmonyHairlineInnerMidToken, harmonyHairlineOuterMidToken, harmonyHairlinePeachToken, harmonyCardStrokeStartToken,
        harmonyCardStrokeMidToken, harmonyCardStrokeEndToken, wallpaperNewCardDashToken, wallpaperMiniRingToken,
        wallpaperPickFillToken, wallpaperFeatureFillToken, wallpaperFeatureStrokeToken, wallpaperMenuTopToken,
        wallpaperMenuBottomToken, wallpaperMenuLineToken, wallpaperMenuStrokeStartToken, wallpaperMenuStrokeMidToken,
        wallpaperMenuStrokeEndToken, wallpaperHandleRingToken, wallpaperHandleKnobToken, wallpaperHandleGuideToken,
        wallpaperHandleSpreadToken, wallpaperHandleAxisToken, wallpaperHandleOutlineToken, wallpaperHandleCircleToken,
        wallpaperHandleFaintToken, wallpaperHandleTrailToken,
        wallpaperHandleBoundaryToken, wallpaperHandleDividerToken, wallpaperChipFillToken, wallpaperChipStrokeToken, wallpaperToneChipStrokeToken, wallpaperChipValueToken,
        wallpaperSelectionFillToken, wallpaperSelectionStrokeToken, wallpaperToastFillToken, wallpaperToastStrokeToken, wallpaperCropFrameToken,
        wallpaperDescribeTopToken, wallpaperDescribeBottomToken, wallpaperDescribeDotToken,
        wallpaperDescribeSparkleToken,
    ]

    /// Colours the light screens draw with the same value as the dark ones.
    static let drawnSameInBoth: Set<String> = [
        "glow.to", "panel.wash.peach", "panel.wash.blue", "window.glow", "seed.lock.icon", "iterate.card.sheen",
        "iterate.card.ring", "iterate.lock.fill", "iterate.lock.border", "apply.preview.ring", "apply.swatch.ring",
        "track.scale.major", "track.scale.minor", "marker.ring", "marker.bar.ring", "systemize.anchor.dot",
        // K5a: on the wallpaper image, drawn the same in light (screen 88).
        "wallpaper.handle.ring", "wallpaper.handle.knob", "wallpaper.handle.guide", "wallpaper.handle.spread",
        "wallpaper.chip.fill", "wallpaper.chip.stroke", "wallpaper.chip.value",
    ]

    /// Colours that are the same in light and dark on purpose: drawn so, overlays, the unmatched TODO(design light)
    /// list, and aliases of any of those.
    static let intentionallySame: Set<String> = {
        var out = drawnSameInBoth
        for token in all {
            switch token.source {
            case .overlay, .unmatched, .fixedDark: out.insert(token.name)
            case .drawn, .lightOf: break
            case .matched(let name, _):
                let source = all.first { $0.name == name }
                if let source, source.dark == source.light { out.insert(token.name) }
            }
        }
        return out
    }()

    static func token(named name: String) -> ColorToken? { all.first { $0.name == name } }

    // MARK: SwiftUI colours

    static let systemizeAnchorDot = systemizeAnchorDotToken.color
    static let startRingMask = startRingMaskToken.color

    // The Harmony door (screen 12b), by role.
    static let harmonyDiscCentre = harmonyDiscCentreToken.color
    static let harmonyDiscEdge = harmonyDiscEdgeToken.color
    static let harmonyDiscStroke = harmonyDiscStrokeToken.color
    static let harmonyGuide = harmonyGuideToken.color
    static let harmonyTickMinor = harmonyTickMinorToken.color
    static let harmonyTickMajor = harmonyTickMajorToken.color
    static let harmonyCardTop = harmonyCardTopToken.color
    static let harmonyCardBottom = harmonyCardBottomToken.color
    static let harmonyHairlineInnerMid = harmonyHairlineInnerMidToken.color
    static let harmonyHairlineOuterMid = harmonyHairlineOuterMidToken.color
    static let harmonyHairlinePeach = harmonyHairlinePeachToken.color

    static let bgWindow = bgWindowToken.color
    static let bgPanel = bgPanelToken.color
    static let bgCard = bgCardToken.color
    static let bgControl = bgControlToken.color
    static let line = lineToken.color
    static let textPrimary = textPrimaryToken.color
    static let textSecondary = textSecondaryToken.color
    static let textHint = textHintToken.color
    static let statusOk = statusOkToken.color
    static let statusOkText = statusOkTextToken.color
    static let statusWarn = statusWarnToken.color
    static let dangerText = dangerTextToken.color
    static let dangerFill = dangerFillToken.color
    static let glowFrom = glowFromToken.color
    static let glowTo = glowToToken.color

    static let panelTop = panelTopToken.color
    static let panelWashPeach = panelWashPeachToken.color
    static let panelWashBlue = panelWashBlueToken.color
    static let panelWashPeachBoard = panelWashPeachBoardToken.color
    static let panelWashBlueBoard = panelWashBlueBoardToken.color
    static let panelWashPeachDialog = panelWashPeachDialogToken.color
    static let panelWashBlueDialog = panelWashBlueDialogToken.color
    static let cardTop = cardTopToken.color
    static let primaryTop = primaryTopToken.color
    static let primaryBottom = primaryBottomToken.color
    static let primaryShortcut = primaryShortcutToken.color
    static let ghostTop = ghostTopToken.color
    static let glowFillTop = glowFillTopToken.color
    static let glowFillBottom = glowFillBottomToken.color
    static let dangerLabel = dangerLabelToken.color
    static let well = wellToken.color
    static let wellStroke = wellStrokeToken.color
    static let searchPill = searchPillToken.color
    static let toggleOn = toggleOnToken.color
    static let toggleOnKnob = toggleOnKnobToken.color
    static let toggleOffKnob = toggleOffKnobToken.color
    static let keycapStroke = keycapStrokeToken.color
    static let swatchStroke = swatchStrokeToken.color
    static let wellLine = wellLineToken.color
    static let checkboxStroke = checkboxStrokeToken.color
    static let rulerTickMajor = rulerTickMajorToken.color
    static let rulerTickMid = rulerTickMidToken.color
    static let rulerTickMinor = rulerTickMinorToken.color
    static let trackScaleMajor = trackScaleMajorToken.color
    static let trackScaleMinor = trackScaleMinorToken.color
    static let trackRangeJoin = trackRangeJoinToken.color
    static let markerRing = markerRingToken.color
    static let markerBarRing = markerBarRingToken.color
    static let wheelDiskStroke = wheelDiskStrokeToken.color
    static let windowGlow = windowGlowToken.color
    static let navSelectedTop = navSelectedTopToken.color
    static let navSelectedBottom = navSelectedBottomToken.color
    static let textFaint = textFaintToken.color
    static let textTertiary = textTertiaryToken.color
    static let stageNumberSelected = stageNumberSelectedToken.color
    static let collectionSelected = collectionSelectedToken.color
    static let menuFill = menuFillToken.color
    static let menuStroke = menuStrokeToken.color
    static let menuSelected = menuSelectedToken.color
    static let menuRowHover = menuRowHoverToken.color
    static let temperatureCool = temperatureCoolToken.color
    static let temperatureNeutral = temperatureNeutralToken.color
    static let temperatureWarm = temperatureWarmToken.color
    static let imageZone = imageZoneToken.color
    static let imageZoneDot = imageZoneDotToken.color
    static let imageZoneDash = imageZoneDashToken.color
    static let imageThumbRing = imageThumbRingToken.color
    static let imagePinBorder = imagePinBorderToken.color
    static let imagePinLabel = imagePinLabelToken.color
    static let seedFieldRing = seedFieldRingToken.color
    static let seedLockFill = seedLockFillToken.color
    static let seedLockBorder = seedLockBorderToken.color
    static let seedLockIcon = seedLockIconToken.color
    static let iterateCardSheen = iterateCardSheenToken.color
    static let iterateCardRing = iterateCardRingToken.color
    static let iterateLockFill = iterateLockFillToken.color
    static let iterateLockBorder = iterateLockBorderToken.color
    static let iterateTagFill = iterateTagFillToken.color
    static let iterateTagBorder = iterateTagBorderToken.color
    static let iterateSampleRing = iterateSampleRingToken.color
    static let splitBracketLabel = splitBracketLabelToken.color
    static let historyIconFill = historyIconFillToken.color
    static let historyIconBorder = historyIconBorderToken.color
    static let historyRowSelected = historyRowSelectedToken.color
    static let historyRowRing = historyRowRingToken.color
    static let compareDeltaDown = compareDeltaDownToken.color
    static let compareGraphLine = compareGraphLineToken.color
    static let compareGraphNode = compareGraphNodeToken.color
    static let applyPreviewRing = applyPreviewRingToken.color
    static let applySwatchRing = applySwatchRingToken.color
    static let systemizeDarkRing = systemizeDarkRingToken.color
    static let systemizeFailDisc = systemizeFailDiscToken.color
    static let systemizeFixSelected = systemizeFixSelectedToken.color
    static let systemizeRadioOn = systemizeRadioOnToken.color
    static let systemizeRadioOff = systemizeRadioOffToken.color
    static let dialogScrim = dialogScrimToken.color
    static let libraryEmptyDash = libraryEmptyDashToken.color
    static let libraryEmptyNumber = libraryEmptyNumberToken.color
    static let hintPillStroke = hintPillStrokeToken.color
    static let settingsTabFill = settingsTabFillToken.color
    static let settingsTabRing = settingsTabRingToken.color
    static let aboutIconTop = aboutIconTopToken.color
    static let aboutIconBottom = aboutIconBottomToken.color
    static let aboutIconBorder = aboutIconBorderToken.color
    static let panelWashPeachSheet = panelWashPeachSheetToken.color
    static let shortcutCapTop = shortcutCapTopToken.color
    static let exportRowSelected = exportRowSelectedToken.color
    static let exportRowSelectedStroke = exportRowSelectedStrokeToken.color
    static let codeBackground = codeBackgroundToken.color
    static let codeStroke = codeStrokeToken.color
    static let codeGutter = codeGutterToken.color
    static let codeName = codeNameToken.color
    static let codeValue = codeValueToken.color
    static let topicFieldTop = topicFieldTopToken.color
    static let topicFieldBottom = topicFieldBottomToken.color
    static let seedSwatchRing = seedSwatchRingToken.color
    /// Audit 2, I57: a colour or picture item's ring on hover (the swatch ring, brighter than the items' own).
    static let itemRingHover = seedSwatchRingToken.color
    static let dropDim = dropDimToken.color
    static let dropDash = dropDashToken.color
    static let dropPhotoBorder = dropPhotoBorderToken.color
    static let dropPill = dropPillToken.color
    static let dropPillLabel = dropPillLabelToken.color
    static let dropTitle = dropTitleToken.color
    static let dropDetail = dropDetailToken.color
    static let proposalSelected = proposalSelectedToken.color
    static let tagFill = tagFillToken.color
    static let tagLabel = tagLabelToken.color
    static let ignoredStrike = ignoredStrikeToken.color
    static let skeletonEdge = skeletonEdgeToken.color
    static let skeletonMid = skeletonMidToken.color
    static let skeletonFit = skeletonFitToken.color
    static let thinkingMid = thinkingMidToken.color
    static let wallpaperNewCardDash = wallpaperNewCardDashToken.color
    static let wallpaperMiniRing = wallpaperMiniRingToken.color
    static let wallpaperPickFill = wallpaperPickFillToken.color
    static let wallpaperFeatureFill = wallpaperFeatureFillToken.color
    static let wallpaperFeatureStroke = wallpaperFeatureStrokeToken.color
    static let wallpaperMenuLine = wallpaperMenuLineToken.color
    static let wallpaperHandleRing = wallpaperHandleRingToken.color
    static let wallpaperHandleKnob = wallpaperHandleKnobToken.color
    static let wallpaperHandleGuide = wallpaperHandleGuideToken.color
    static let wallpaperHandleSpread = wallpaperHandleSpreadToken.color
    static let wallpaperHandleAxis = wallpaperHandleAxisToken.color
    static let wallpaperHandleOutline = wallpaperHandleOutlineToken.color
    static let wallpaperHandleCircle = wallpaperHandleCircleToken.color
    static let wallpaperHandleFaint = wallpaperHandleFaintToken.color
    static let wallpaperHandleTrail = wallpaperHandleTrailToken.color
    static let wallpaperHandleBoundary = wallpaperHandleBoundaryToken.color
    static let wallpaperHandleDivider = wallpaperHandleDividerToken.color
    static let wallpaperChipFill = wallpaperChipFillToken.color
    static let wallpaperChipStroke = wallpaperChipStrokeToken.color
    static let wallpaperToneChipStroke = wallpaperToneChipStrokeToken.color
    static let wallpaperChipValue = wallpaperChipValueToken.color
    static let wallpaperSelectionFill = wallpaperSelectionFillToken.color
    static let wallpaperSelectionStroke = wallpaperSelectionStrokeToken.color
    static let wallpaperToastFill = wallpaperToastFillToken.color
    static let wallpaperToastStroke = wallpaperToastStrokeToken.color
    static let wallpaperDescribeTop = wallpaperDescribeTopToken.color
    static let wallpaperDescribeBottom = wallpaperDescribeBottomToken.color
    static let wallpaperDescribeDot = wallpaperDescribeDotToken.color
    static let wallpaperDescribeSparkle = wallpaperDescribeSparkleToken.color
    static let wallpaperCropFrame = wallpaperCropFrameToken.color
}

extension ColorToken {
    /// The value for one appearance, for drawing that resolves colours itself (Canvas, bitmaps).
    func rgba(_ scheme: ColorScheme) -> RGBA { scheme == .dark ? dark : light }

    func color(_ scheme: ColorScheme) -> Color { rgba(scheme).color }
}

/// Group 6 (C72, F61, D16): rings on handles, dots and knobs.
extension KColor {
    /// The ring on dots and knobs (commit 8cfc8a8's rule): the light foreground, text.primary as dark mode draws it
    /// (#f4f4f5, the handle border on screen 12), in both modes, so nothing draggable gets a dark outline in light
    /// mode. Not a new colour: an existing token's value.
    static let handleRingValue = textPrimaryToken.dark
    static let handleRing = Color(nsColor: handleRingValue.nsColor)
    /// Handle borders: 1 px in the subtle light border round an unselected tone dot (marker.ring, white at 22% in
    /// both modes). F59, F60 (Group 20): `line` was a dark hairline (#26272a) in dark mode; this one is never dark.
    static let handleBorderToken = markerRingToken
    static let handleBorder = handleBorderToken.color
}
