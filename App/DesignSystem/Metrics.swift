import SwiftUI
import CoreGraphics

/// Sizes from doc 07 section 2 and the design files. Spacing and radii are the values the design uses, named by
/// value; controls get their drawn sizes.
enum KMetrics {
    /// Gaps and paddings used in the design (px = pt).
    enum Space {
        static let x2: CGFloat = 2
        static let x3: CGFloat = 3
        static let x4: CGFloat = 4
        static let x5: CGFloat = 5
        static let x6: CGFloat = 6
        static let x8: CGFloat = 8
        static let x10: CGFloat = 10
        static let x12: CGFloat = 12
        static let x14: CGFloat = 14
        static let x16: CGFloat = 16
        static let x18: CGFloat = 18
        static let x20: CGFloat = 20
        static let x22: CGFloat = 22
        static let x24: CGFloat = 24
        static let x28: CGFloat = 28
        static let x32: CGFloat = 32
        static let x36: CGFloat = 36
        static let x56: CGFloat = 56
        static let x64: CGFloat = 64
    }

    enum Radius {
        /// Panels (doc 07 2.2).
        static let panel: CGFloat = 20
        /// Cards and the stroke specimens.
        static let card: CGFloat = 14
        /// Colour swatches.
        static let swatch: CGFloat = 12
        /// Notice wells (Controls, Feedback).
        static let notice: CGFloat = 12
        /// Keycaps (shortcut hints).
        static let keycap: CGFloat = 6
        /// All buttons, segments, toggles and the search pill are pills.
        static let pill: CGFloat = 999
        /// Other radii the screens use, by value.
        static let r2: CGFloat = 2
        static let r3: CGFloat = 3
        static let r4: CGFloat = 4
        static let r5: CGFloat = 5
        static let r6: CGFloat = 6
        static let r8: CGFloat = 8
        static let r10: CGFloat = 10
        static let r16: CGFloat = 16
        static let r18: CGFloat = 18
        static let r24: CGFloat = 24
    }

    /// Group 7A (A27): a disabled K control (button, icon button, toggle, segmented) is drawn at 40%, the opacity
    /// the design gives an inactive stretch (screens 40, 42).
    enum Control {
        /// Audit 2, I75: a focused glow button's outer ring, this far outside its border.
        static let glowFocusOffset: CGFloat = 2
        /// No system focus ring, keyboard-only outline: 1 pt, just outside the control.
        static let focusRingWidth: CGFloat = 1
        static let disabledOpacity = 0.4
        static func opacity(enabled: Bool) -> Double { enabled ? 1 : disabledOpacity }
    }

    enum Stroke {
        /// Every border is 1 px.
        static let hairline: CGFloat = 1
        /// Tabler outline icons.
        static let icon: CGFloat = 1.75
        /// Modifier key glyphs (arrow-big-up, command, option).
        static let keyGlyph: CGFloat = 2
    }

    enum Button {
        static let height: CGFloat = 40
        /// The Start screen's Generate button.
        static let largeHeight: CGFloat = 44
        /// Screen 06's word pills and screen 55's notice button.
        static let chipHeight: CGFloat = 36
        static let smallHeight: CGFloat = 32
        /// Screen 11's Pick from screen.
        static let tallHeight: CGFloat = 56
        /// Screen 13's palette actions.
        static let actionHeight: CGFloat = 34
        /// Screen 21's Copy.
        static let codeHeight: CGFloat = 28
        static let exportHeight: CGFloat = 48
        static let smallPaddingX: CGFloat = 14
        static let paddingX: CGFloat = 16
        static let gap: CGFloat = 8
        static let iconSize: CGFloat = 16
        /// Icon-only buttons, toolbar and ghost.
        static let iconOnly: CGFloat = 32
        static let iconOnlyGlyph: CGFloat = 17
    }

    enum Segmented {
        /// Audit 3, D8: kept at 3 with the border inside it: the canvas's 2 pt taller well would break the
        /// Harmony card's 12b height (I36), the minimum Iterate map card (D20) and the popovers' one height.
        static let wellPadding: CGFloat = 3
        static let gap: CGFloat = 2
        static let segmentPaddingX: CGFloat = 14
        /// A filling well's segments (screen 12b): 8 each side, the rest of the width shared out.
        static let fillPaddingX: CGFloat = 8
        /// Controls file.
        static let regular: CGFloat = 30
        /// Screens 17 and 68.
        static let compact: CGFloat = 28
        /// Screen 45 (12 px labels).
        static let small: CGFloat = 24
        /// Screen 09's tone count (12 px labels).
        static let tones: CGFloat = 26
        /// Audit 3, D65 (screen 67): 34 high beside the 42 name field.
        static let field: CGFloat = 34
        /// Wallpaper inspector (screens 73 to 83): 24 high, 12 px labels, filling with 6 each side.
        static let tightFillPaddingX: CGFloat = 6
    }

    /// Screen 22's checkbox: an 18 box, radius 6, a 12 px check at stroke 2.5, the label 10 after it.
    enum Checkbox {
        static let box: CGFloat = 18
        static let radius: CGFloat = 6
        static let check: CGFloat = 12
        static let checkStroke: CGFloat = 2.5
        static let gap: CGFloat = 10
    }

    enum Toggle {
        static let width: CGFloat = 40
        static let height: CGFloat = 24
        static let knob: CGFloat = 18
        static let inset: CGFloat = 3
    }

    enum SearchPill {
        /// Toolbar pill: icon plus ⌘K.
        static let height: CGFloat = 32
        static let paddingX: CGFloat = 10
        static let gap: CGFloat = 6
        static let icon: CGFloat = 14
        /// Search field (screen 23).
        static let fieldWidth: CGFloat = 260
        static let fieldHeight: CGFloat = 36
        static let fieldPaddingX: CGFloat = 14
        static let fieldGap: CGFloat = 10
        static let fieldIcon: CGFloat = 15
    }

    enum Keycap {
        static let paddingX: CGFloat = 6
        static let paddingY: CGFloat = 2
        /// Audit 3, D8: the drawn padding sits inside the 1 px keycap stroke, at every scale.
        static func insets(scale: CGFloat = 1, paddingX: CGFloat = paddingX) -> (x: CGFloat, y: CGFloat) {
            (paddingX * scale + Stroke.hairline, paddingY * scale + Stroke.hairline)
        }
    }

    /// The inner-radius rule for nested shapes: the outer radius minus the inset, never below 0.
    static func innerRadius(outer: CGFloat, inset: CGFloat) -> CGFloat { max(0, outer - inset) }

    enum Panel {
        static let radius: CGFloat = 20
        /// The panel fill runs from panel.top to bg.panel over the first 200 px.
        static let fillDepth: CGFloat = 200
        /// Brand boards (Controls, Wheels): 22 top, 24 sides and bottom.
        static let boardPadding = KInsets(top: 22, leading: 24, bottom: 24, trailing: 24)
        /// The Iterate canvas panel (screen 13): 20 all round.
        static let screenPadding = KInsets(all: 20)
        /// The two washes (audit 3, D10): ellipses 1040 wide, peach 440 high at 18% across and 60 above the top,
        /// blue-grey 480 high at 92% across and 80 above.
        static let washWidth: CGFloat = 1040
        static let peachWashHeight: CGFloat = 440
        static let blueWashHeight: CGFloat = 480
        static let peachWashX: CGFloat = 0.18
        static let blueWashX: CGFloat = 0.92
        static let peachWashY: CGFloat = -60
        static let blueWashY: CGFloat = -80
    }

    enum Card {
        /// Iterate (screen 13), Continue cards (screen 02) and the Wheels dial cards.
        static let radius: CGFloat = 18
        /// The card fill runs from card.top to bg.card over the first 56 px.
        static let fillDepth: CGFloat = 56
        /// Iterate cards (Colour map, Mood): 16 all round.
        static let padding = KInsets(all: 16)
        /// Continue cards (screen 02): 10 all round.
        static let compactPadding = KInsets(all: 10)
        /// Wheels board dial cards: 20 top and bottom, 16 at the sides; content gap 14.
        static let dialPadding = KInsets(top: 20, leading: 16, bottom: 20, trailing: 16)
        static let dialGap: CGFloat = 14
        /// The stroke specimens on Controls ("Strokes"): panel 16, the others 14, 72 high.
        static let specimenPanelRadius: CGFloat = 16
        static let specimenHeight: CGFloat = 72
    }

    enum Dial {
        /// Iterate screens (13, 45, 56).
        static let screen: CGFloat = 88
        /// Controls, Mood dials.
        static let controls: CGFloat = 104
        /// Wheels board.
        static let board: CGFloat = 112
        /// 37 ticks, 7.5° apart, over 270° from the lower left; every sixth is long.
        static let tickCount = 37
        static let sweep: Double = 270
        static let startAngle: Double = -135
        static let majorEvery = 6
        /// Radii as fractions of the dial's size (identical in all three files).
        static let tickOuter: CGFloat = 0.49
        static let tickInnerMajor: CGFloat = 0.445
        static let tickInnerMinor: CGFloat = 0.465
        static let trackRadius: CGFloat = 0.36
        static let knobRadius: CGFloat = 0.27
        static let tickMajorWidth: CGFloat = 1.4
        static let tickMinorWidth: CGFloat = 1
        static let arcWidth: CGFloat = 5
        static let dotRadius: CGFloat = 4.5
        /// The handle's border now: 1 px in handle.border, white 22% (F60; no dark outline).
        static let handleBorder: CGFloat = 1
        static let knobStroke: CGFloat = 1
        /// The value's baseline sits 4.5 below the centre.
        static let valueBaseline: CGFloat = 4.5
        /// Knob gradient: centre at (0.5, 0.3) of the knob, radius 0.8 of its diameter.
        static let knobGradientCentreY: CGFloat = 0.3
        static let knobGradientRadius: CGFloat = 0.8
        /// Name under the dial.
        static let labelGap: CGFloat = 8
    }

    enum Ruler {
        static let height: CGFloat = 36
        static let radius: CGFloat = 12
        static let paddingTop: CGFloat = 7
        static let paddingX: CGFloat = 10
        /// 41 ticks: long every 10 (14 high), middle every 5 (9 high), the rest 6 high.
        static let tickCount = 41
        static let tickLong: CGFloat = 14
        static let tickMid: CGFloat = 9
        static let tickShort: CGFloat = 6
        static let needleWidth: CGFloat = 2
        static let needleInset: CGFloat = 4
        static let needleRadius: CGFloat = 2
        static let headWidth: CGFloat = 8
        static let headHeight: CGFloat = 5
        static let headTop: CGFloat = 1
        /// The optional colour track along the bottom.
        static let barHeight: CGFloat = 3
        static let barBottom: CGFloat = 5
        /// Label row above the ruler.
        static let headerGap: CGFloat = 8
        static let stackGap: CGFloat = 16
    }

    enum Stepper {
        /// Ruler steppers: 24 px buttons, value in mono 13 in a 58 px slot.
        static let small: CGFloat = 24
        static let smallValueWidth: CGFloat = 58
        /// The Tones stepper: 28 px buttons, value in mono 15 in a 32 px slot.
        static let regular: CGFloat = 28
        static let regularValueWidth: CGFloat = 32
        /// Wallpaper Composition: value in mono 12 in a 40 px slot, 15 px glyphs.
        static let compactValueWidth: CGFloat = 40
        static let compactIcon: CGFloat = 15
        static let gap: CGFloat = 4
        static let icon: CGFloat = 17
    }

    enum Track {
        /// The sRGB and Display P3 edge lines at 90% of their token (audit 3, D10).
        static let gamutEdgeOpacity = 0.9
        static let height: CGFloat = 32
        static let radius: CGFloat = 10
        static let inset: CGFloat = 10
        static let barHeight: CGFloat = 6
        /// Controls: a 16 px dot with a 1 px handle.border (F59), a 1.5 px ring outside.
        static let dot: CGFloat = 16
        static let dotRing: CGFloat = 1.5
        /// Iterate (screens 13 and 45): a 12 x 20 bar, radius 6, 2 px border, a 1 px ring outside.
        static let barMarkerWidth: CGFloat = 12
        static let barMarkerHeight: CGFloat = 20
        static let barMarkerRadius: CGFloat = 6
        static let barMarkerRing: CGFloat = 1
        /// Iterate's scale: a tick every 0.1, 3 from the bottom; long (7) at 0, 0.5 and 1, short (5) otherwise.
        static let scaleBottom: CGFloat = 3
        static let scaleLong: CGFloat = 7
        static let scaleShort: CGFloat = 5
        /// Iterate row: label 64 wide, 12 gaps; range label gap 10.
        static let labelWidth: CGFloat = 64
        static let rowGap: CGFloat = 12
        static let rangeGap: CGFloat = 10
    }

    enum Wheel {
        /// Wheels board and the harmony screens.
        static let size: CGFloat = 300
        static let ringInner: CGFloat = 108
        /// Handles sit on the middle of the ring.
        static let handleRadius: CGFloat = 129
        static let baseHandle: CGFloat = 34
        static let handle: CGFloat = 26
        /// 36 ticks every 10° from radius 110, 7 long every 30°, 3 long otherwise, 1.2 wide.
        static let tickCount = 36
        static let tickFrom: CGFloat = 110
        static let tickLong: CGFloat = 7
        static let tickShort: CGFloat = 3
        static let tickWidth: CGFloat = 1.2
        /// The inner disk: gradient centre at 50% 30%, out to the farthest corner of its box.
        static let diskGradientCentreY: CGFloat = 0.3
        static let diskGap: CGFloat = 6
        static let keysTop: CGFloat = 4
        /// The ring's colour: OKLCH lightness and chroma the design's 24 stops measure, mapped to sRGB.
        static let ringLightness = 0.75
        static let ringChroma = 0.13
    }
}

extension KMetrics {
    /// The window (doc 07 sections 1 and 3; screens 02 and 49 to 51).
    /// Audit 4, A23: the mark beside a failing contrast figure, the size of the 12 pt figures it sits by.
    enum Contrast {
        static let failMark: CGFloat = 12
        static let failGap: CGFloat = 3
    }

    enum Window {
        static let minWidth: CGFloat = 1200
        static let minHeight: CGFloat = 760
        /// Screens are drawn at 1440 x 900.
        static let defaultWidth: CGFloat = 1440
        static let defaultHeight: CGFloat = 900
        /// Below this width the sidebar folds into the icon rail.
        static let railBelow: CGFloat = 1320
        /// The glow over bg.window: `radial-gradient(900px 260px at 50% -140px, …, transparent 70%)`.
        static let glowWidth: CGFloat = 900
        static let glowHeight: CGFloat = 260
        static let glowTop: CGFloat = -140
    }

    /// The window shell (doc 07 section 3; screens 02, 13, 49 to 51).
    enum Shell {
        /// Toolbar row: 56 high, 20 from the left edge, 16 from the right.
        static let toolbarHeight: CGFloat = 56
        static let toolbarLeading: CGFloat = 20
        static let toolbarTrailing: CGFloat = 16
        /// Left group: traffic lights, sidebar toggle, symbol and name, 16 apart.
        static let toolbarLeftGap: CGFloat = 16
        /// Not drawn (Group 17, decided): the toolbar's rename field for the palette's name (A24), 200 wide.
        static let nameFieldWidth: CGFloat = 200
        /// Audit 2, I57: the toolbar name's hover fill reaches 4 past its text, taken back outside.
        static let nameHoverPadding: CGFloat = 4
        /// Right group: undo, redo, history, search pill (6 extra each side), inspector toggle, 4 apart.
        static let toolbarRightGap: CGFloat = 4
        static let searchPillMargin: CGFloat = 6
        /// The stage switcher sits with 16 on each side.
        static let switcherPadding: CGFloat = 16
        /// Traffic lights: 12 px, 8 apart.
        static let trafficLight: CGFloat = 12
        static let trafficLightGap: CGFloat = 8
        /// The symbol (20) and the name, 10 apart.
        static let symbol: CGFloat = 20
        static let symbolGap: CGFloat = 10
        /// An open palette's strip beside its name (screen 13): 44 by 10, radius 4; "Saved" 6 from its 6 px dot.
        static let paletteStripWidth: CGFloat = 44
        static let paletteStripHeight: CGFloat = 10
        static let paletteStripRadius: CGFloat = 4
        static let savedDot: CGFloat = 6
        static let savedGap: CGFloat = 6
        /// Columns: 12 apart, 12 from the window's sides and bottom.
        static let gap: CGFloat = 12
        static let sidebarWidth: CGFloat = 232
        static let railWidth: CGFloat = 64
        static let inspectorWidth: CGFloat = 320
        static let inspectorPadding: CGFloat = 20
        static let mainPadding: CGFloat = 28
        /// Sidebar: padding 12, 20 between groups.
        static let sidebarPadding: CGFloat = 12
        static let sidebarGroupGap: CGFloat = 20
        /// Views (Start, Library, Your library): 40 high, 2 apart, 18 px icons.
        static let viewItemHeight: CGFloat = 40
        static let viewItemGap: CGFloat = 2
        /// Audit 2, I68 (decided): a row's hover and selected fills (and their rings) sit 1 in from its top and
        /// bottom, so rows drawn touching (doors, collections, menu rows) never show touching fills.
        static let rowFillInsetY: CGFloat = viewItemGap / 2
        static let viewIcon: CGFloat = 18
        static let itemPaddingX: CGFloat = 12
        static let itemIconGap: CGFloat = 12
        /// Doors: 34 high, no gap, 16 px icons; header 6 above the items.
        static let doorItemHeight: CGFloat = 34
        static let doorIcon: CGFloat = 16
        static let doorsHeaderBottom: CGFloat = 6
        /// Recent: padding 10 x 12, 2 apart, strip 8 high (radius 4) 8 above the name; header 4 above.
        static let recentPaddingY: CGFloat = 10
        static let recentGap: CGFloat = 2
        static let recentStripHeight: CGFloat = 8
        static let recentStripRadius: CGFloat = 4
        static let recentStripGap: CGFloat = 8
        static let recentHeaderBottom: CGFloat = 4
        /// Every sidebar and rail item's corner: the panel's 20 minus the 12 padding. Screen 02 draws 12 (views,
        /// recent) and 10 (doors, settings); the inner radius rule gives 8.
        static let itemRadius: CGFloat = KMetrics.innerRadius(outer: KMetrics.Panel.radius, inset: sidebarPadding)
        /// Doc 07: the last four palettes.
        static let recentCount = 4
        /// Footer: a divider (12 in from each side, 8 above Settings), Settings 36 high.
        static let settingsHeight: CGFloat = 36
        static let dividerBottom: CGFloat = 8
        /// Rail: 64 wide, padding 12, 18 between groups; views 40 x 40 (4 apart), doors 40 x 36 (2 apart), recent
        /// 40 x 28 with a 26 x 10 strip (radius 3), dividers 24 wide.
        static let railGroupGap: CGFloat = 18
        static let railItem: CGFloat = 40
        static let railViewGap: CGFloat = 4
        static let railDoorHeight: CGFloat = 36
        static let railRecentHeight: CGFloat = 28
        static let railStripWidth: CGFloat = 26
        static let railStripHeight: CGFloat = 10
        static let railStripRadius: CGFloat = 3
        static let railDivider: CGFloat = 24
        /// The toolbar's palette strip (screens 13, 49): 44 x 10, radius 4; the Saved dot is 6.
        static let toolbarStripWidth: CGFloat = 44
        static let toolbarStripHeight: CGFloat = 10
        static let toolbarStripRadius: CGFloat = 4
    }

    /// The stage switcher (screens 13, 49 to 51; Wheels "Stage switcher"): a pill well with card stroke, padding 3,
    /// segments 32 high, 14 at the sides, number and name 8 apart.
    enum StageSwitcher {
        static let wellPadding: CGFloat = 3
        /// Audit 3, D8: the drawn padding sits inside the well's 1 px border.
        static let wellInset: CGFloat = wellPadding + Stroke.hairline
        static let gap: CGFloat = 2
        static let height: CGFloat = 32
        static let paddingX: CGFloat = 14
        static let numberGap: CGFloat = 8
    }
}

extension KMetrics {
    /// Start (screens 01, 02, 44, 50).
    enum Start {
        /// The main panel's column: 24 apart on first launch (01), 22 otherwise (02).
        static let firstLaunchGap: CGFloat = 24
        static let gap: CGFloat = 22
        /// Headline and line under it.
        static let headerGap: CGFloat = 8
        /// The topic field: 64 high, 20 in on the left, 10 on the right, 14 between parts, radius 20, 20 px icon.
        static let fieldHeight: CGFloat = 64
        static let fieldLeading: CGFloat = 20
        static let fieldTrailing: CGFloat = 10
        static let fieldGap: CGFloat = 14
        static let fieldRadius: CGFloat = 20
        static let fieldIcon: CGFloat = 20
        /// Door cards: five columns 12 apart, 172 high, padding 16, radius 20; the icon in a 38 circle (18 px).
        static let doorColumns = 5
        static let gridGap: CGFloat = 12
        static let doorHeight: CGFloat = 172
        static let doorPadding: CGFloat = 16
        static let doorRadius: CGFloat = 20
        static let doorIconCircle: CGFloat = 38
        static let doorIcon: CGFloat = 18
        static let doorPreviewHeight: CGFloat = 26
        static let doorTextGap: CGFloat = 4
        /// Topic door chips: 20 high, 8 at the sides, 4 apart.
        static let chipHeight: CGFloat = 20
        static let chipPaddingX: CGFloat = 8
        static let chipGap: CGFloat = 4
        /// Library door: three strips, 6 high, radius 3, 4 apart.
        static let libraryDoorStrips = 3
        static let libraryStripHeight: CGFloat = 6
        static let libraryStripRadius: CGFloat = 3
        static let libraryStripGap: CGFloat = 4
        /// Image door: the photo 22 high, radius 6, centred at 55% down.
        static let imageHeight: CGFloat = 22
        static let imageRadius: CGFloat = 6
        static let imageFocusY: CGFloat = 0.55
        /// Seed door: a 22 swatch with a 1 px ring, the hex 8 to its right.
        static let seedSwatch: CGFloat = 22
        static let seedGap: CGFloat = 8
        /// Harmony door: a 26 hue ring, transparent to 55% of the radius, solid from 58%.
        static let harmonyRing: CGFloat = 26
        static let harmonyRingInner: CGFloat = 0.55
        static let harmonyRingOuter: CGFloat = 0.58
        /// Sections (Continue, Starting points): header 12 above a four-column grid, 12 apart.
        static let sectionGap: CGFloat = 12
        static let paletteColumns = 4
        /// Palette cards: radius 18, padding 10, 10 between strip and label; strip 64 high (56 at the minimum
        /// window, screen 50); label 4 in at the sides, 2 above the bottom, 8 between name and detail.
        static let paletteRadius: CGFloat = 18
        static let palettePadding: CGFloat = 10
        static let paletteGap: CGFloat = 10
        static let paletteStripHeight: CGFloat = 64
        static let compactStripHeight: CGFloat = 56
        static let labelPaddingX: CGFloat = 4
        static let labelPaddingBottom: CGFloat = 2
        static let labelGap: CGFloat = 8
        /// Counts as drawn: eight starting points on first launch (01), four on Start (02), four to continue.
        static let firstLaunchStartingPoints = 8
        static let startingPoints = 4
        static let continueCount = 4
        /// B21: the column's widest, centred past it (Group 19, decided: 1440, about 1.3 times the 1116 the
        /// design draws at 1440 x 900), so doors and cards keep sensible proportions on large windows.
        static let maxWidth: CGFloat = 1440
    }

    /// The image drop state (screen 03).
    enum Drop {
        /// The dashed frame: 14 in from the panel's edge, 1.5 wide.
        static let frameInset: CGFloat = 14
        static let dashWidth: CGFloat = 1.5
        /// CSS draws a 1.5 px dashed border with dashes and gaps three times its width.
        static let dash: CGFloat = 4.5
        /// The picture: in a 220 x 150 box, 180 x 124 at 30, 6, radius 12, a 3 px border, turned -4 degrees.
        static let previewWidth: CGFloat = 220
        static let previewHeight: CGFloat = 150
        static let photoX: CGFloat = 30
        static let photoY: CGFloat = 6
        static let photoWidth: CGFloat = 180
        static let photoHeight: CGFloat = 124
        static let photoRadius: CGFloat = 12
        static let photoBorder: CGFloat = 3
        static let photoRotation: Double = -4
        /// The Copy pill: 26 high, 10 at the sides, 6 past the box's right edge, a 14 px plus 6 from the word.
        static let pillHeight: CGFloat = 26
        static let pillPaddingX: CGFloat = 10
        static let pillOverhang: CGFloat = 6
        static let pillGap: CGFloat = 6
        static let pillIcon: CGFloat = 14
        static let pillIconStroke: CGFloat = 2.2
        /// Picture, title and detail, 18 apart.
        static let stackGap: CGFloat = 18
    }
}

extension KMetrics {
    /// The Topic door (screens 04 to 06, 54, 55).
    enum Topic {
        /// The panel's column: 22 apart, 20 when the built-in engine notice shows (55).
        static let gap: CGFloat = 22
        static let noticeGap: CGFloat = 20
        /// The field: parts 12 apart (Start's are 14); matched words as 34 high chips, 12 at the sides, 8 apart;
        /// ignored words 32 high.
        static let fieldGap: CGFloat = 12
        static let chipHeight: CGFloat = 34
        static let chipPaddingX: CGFloat = 12
        static let chipGap: CGFloat = 8
        static let ignoredHeight: CGFloat = 32
        /// The lens bar and the thinking bar: radius 18, padding 8, 8, 8 and 16 on the left, 16 between the halves,
        /// 12 inside the left half; usual hues as 22 swatches overlapping 5, with a 2 px ring, at most 4.
        static let barRadius: CGFloat = 18
        static let barPadding: CGFloat = 8
        static let barLeading: CGFloat = 16
        static let barGap: CGFloat = 16
        static let barInnerGap: CGFloat = 12
        static let swatch: CGFloat = 22
        static let swatchOverlap: CGFloat = 5
        static let swatchRing: CGFloat = 2
        static let maxSwatches = 4
        /// Proposal cards: 4 columns 12 apart, radius 18, padding 10, 10 between strip and label; the strip 150 high,
        /// 112 with explain open (05), 118 with the notice (55); the selected card has a 2 px outline inside.
        static let columns = 4
        static let gridGap: CGFloat = 12
        static let cardRadius: CGFloat = 18
        static let cardPadding: CGFloat = 10
        static let cardGap: CGFloat = 10
        static let stripHeight: CGFloat = 150
        static let explainStripHeight: CGFloat = 112
        static let noticeStripHeight: CGFloat = 118
        static let selectedOutline: CGFloat = 2
        static let labelPaddingX: CGFloat = 4
        static let labelPaddingBottom: CGFloat = 2
        static let numberGap: CGFloat = 6
        /// The fit bar: 28 x 4, 6 before the number.
        static let fitBarWidth: CGFloat = 28
        static let fitBarHeight: CGFloat = 4
        static let fitGap: CGFloat = 6
        /// "stands out": 8 from the strip's top right, padding 3 x 8.
        static let tagInset: CGFloat = 8
        static let tagPaddingX: CGFloat = 8
        static let tagPaddingY: CGFloat = 3
        /// Actions under the grid, 8 apart.
        static let actionsGap: CGFloat = 8
        /// Thinking (54): three 6 px dots 4 apart; the time 8 from the bar's right; skeleton label bars 12 high
        /// (radius 6) at the drawn widths, the fit bar 30 wide.
        static let thinkingDelay: Duration = .milliseconds(150)
        static let dot: CGFloat = 6
        static let dotGap: CGFloat = 4
        static let timeTrailing: CGFloat = 8
        static let skeletonBar: CGFloat = 12
        static let skeletonWidths: [CGFloat] = [90, 127, 114, 101, 138, 125, 112, 99]
        static let skeletonFitWidth: CGFloat = 30
        /// Nothing understood (06): the icon in a 56 ring (24 px), 18 apart, text up to 520 wide, eight words up to
        /// 560 wide as 36 high ghost pills, 8 apart.
        static let emptyRing: CGFloat = 56
        static let emptyIcon: CGFloat = 24
        static let emptyGap: CGFloat = 18
        static let emptyTextWidth: CGFloat = 520
        static let emptyWordsWidth: CGFloat = 560
        static let exampleWordCount = 8
        /// The built-in engine notice (55): radius 16, padding 8, 8, 8 and 14 on the left, 12 between parts, 16 px
        /// icon.
        static let noticeRadius: CGFloat = 16
        static let noticeLeading: CGFloat = 14
        static let noticeIcon: CGFloat = 16
        /// Explain (05): title block 4 apart, close 30, strip 44 (radius 10), rows 18 apart (8 inside), tracks 8 high
        /// with a 14 px marker (2 px border) and the band at 45%; the card radius 14, padding 14; words 10 apart.
        static let explainTitleGap: CGFloat = 4
        static let explainClose: CGFloat = 30
        static let explainStrip: CGFloat = 44
        static let explainStripRadius: CGFloat = 10
        static let explainRowsGap: CGFloat = 18
        static let explainRowGap: CGFloat = 8
        static let explainTrack: CGFloat = 8
        static let explainMarker: CGFloat = 14
        static let explainBandOpacity: Double = 0.45
        static let explainCardRadius: CGFloat = 14
        static let explainCardPadding: CGFloat = 14
        static let explainCardLineHeight: CGFloat = 1.55
        static let explainWordsGap: CGFloat = 10
    }
}

/// Edge insets that stay Sendable and Hashable (EdgeInsets is neither on macOS 14).
struct KInsets: Hashable, Sendable {
    var top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat

    init(top: CGFloat, leading: CGFloat, bottom: CGFloat, trailing: CGFloat) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }

    init(all v: CGFloat) { self.init(top: v, leading: v, bottom: v, trailing: v) }

    /// The smallest inset, used for the inner-radius rule.
    var minimum: CGFloat { min(top, leading, bottom, trailing) }
}

extension KMetrics {
    /// The Library door (screens 07, 08, 68, 69).
    /// The Image door (screens 09, 10, 27, 34).
    enum Image {
        /// Audit 4, A25: an arrow moves the selected dot by 1% of the photo, Shift-arrow by 10%.
        static let pinNudge: CGFloat = 0.01
        static let pinNudgeLarge: CGFloat = 0.1
        /// The door's column (09, 34): 22 apart; the title and its line 6 apart.
        static let gap: CGFloat = 22
        static let titleGap: CGFloat = 6
        /// The drop zone: radius 20, a 1 px dot every 18 px, a 1.5 px dashed border (dashes as in Drop), parts 18
        /// apart; the 64 px icon ring with a 26 px icon; the explanation (34) at most 520 wide.
        static let zoneRadius: CGFloat = 20
        static let dotSpacing: CGFloat = 18
        static let dotRadius: CGFloat = 1
        static let zoneGap: CGFloat = 18
        static let iconRing: CGFloat = 64
        static let icon: CGFloat = 26
        static let explanationWidth: CGFloat = 520
        static let buttonGap: CGFloat = 8
        /// The file pill (34): 40 high, 14 at the sides, radius 12, a 15 px icon 10 from the text.
        static let pillHeight: CGFloat = 40
        static let pillPaddingX: CGFloat = 14
        static let pillRadius: CGFloat = 12
        static let pillIcon: CGFloat = 15
        static let pillGap: CGFloat = 10
        /// Recent images: 12 under the label and apart; thumbnails 84 high, radius 12, the name 8 below.
        /// The tone count control 10 from its label.
        static let recentGap: CGFloat = 12
        static let thumbHeight: CGFloat = 84
        /// C12: screen 09 draws the thumbnails 270 wide (four in 1116) by 84; wider ones keep that shape, up to
        /// twice the drawn height (Group 19, decided).
        static let thumbDrawnWidth: CGFloat = 270
        static let thumbMaxHeight: CGFloat = 2 * thumbHeight
        static let thumbRadius: CGFloat = 12
        static let thumbNameGap: CGFloat = 8
        static let optionGap: CGFloat = 10
        /// The options row: the two toggles and the tone count, 24 apart.
        static let optionsGap: CGFloat = 24
        /// The result (10): 18 apart; the name and size 12 apart on one baseline; the tone count's 30 px buttons
        /// and its value (22 wide) 6 apart.
        static let resultGap: CGFloat = 18
        static let headerGap: CGFloat = 12
        static let stepButton: CGFloat = 30
        static let stepValueWidth: CGFloat = 22
        static let stepGap: CGFloat = 6
        /// The image: radius 16, fitted whole (C19).
        static let imageRadius: CGFloat = 16
        /// Pins: 24 across with a 3 px border, the selected one 34; its label 24 to the right, 30 high, 12 at the
        /// sides, name and hex 8 apart.
        static let pin: CGFloat = 24
        static let pinSelected: CGFloat = 34
        static let pinBorder: CGFloat = 3
        static let labelOffset: CGFloat = 24
        static let labelHeight: CGFloat = 30
        static let labelPaddingX: CGFloat = 12
        static let labelGap: CGFloat = 8
        /// The coverage bar: 8 high, a pill, segments 2 apart.
        static let barHeight: CGFloat = 8
        static let barGap: CGFloat = 2
        /// Tone cards: 10 apart, radius 16, padding 8, parts 8 apart; the swatch 56 high (drawn radius 10; the
        /// inner radius rule gives 8); the label 4 in at the sides; the selected card's 2 px outline inside; flat
        /// swatches (876a95c).
        static let cardGap: CGFloat = 10
        static let cardRadius: CGFloat = 16
        static let cardPadding: CGFloat = 8
        static let cardInnerGap: CGFloat = 8
        static let swatchHeight: CGFloat = 56
        static let cardLabelPaddingX: CGFloat = 4
        /// F70 (Group 20): 4 under the label, so its text sits 12 from the card's bottom edge as from its sides
        /// (the Library and Topic cards keep 12 too).
        static let cardLabelPaddingBottom: CGFloat = 4
        static let selectedOutline: CGFloat = 2
        /// Inspector: 20 apart; heading and name 4 apart; the swatch 120 high, radius 16, flat; rows 32
        /// high, 12 at the sides, radius 10, 4 apart; the explain card radius 14, padding 14; neighbours 8 under
        /// their label, 28 high, radius 8, 6 apart; Lock and Drop 8 apart.
        static let inspectorGap: CGFloat = 20
        static let inspectorTitleGap: CGFloat = 4
        static let largeSwatch: CGFloat = 120
        static let largeSwatchRadius: CGFloat = 16
        static let rowHeight: CGFloat = 32
        static let rowPaddingX: CGFloat = 12
        static let rowRadius: CGFloat = 10
        static let rowGap: CGFloat = 4
        static let explainRadius: CGFloat = 14
        static let explainPadding: CGFloat = 14
        static let neighbourLabelGap: CGFloat = 8
        static let neighbourHeight: CGFloat = 28
        static let neighbourRadius: CGFloat = 8
        static let neighbourGap: CGFloat = 6
        static let actionsGap: CGFloat = 8
        /// Not drawn (Group 16, decided): the file's picture while its tones are read (C14) at most 220 high in the
        /// zone; the pin nearest the pointer (C42) grows to 1.25 and back over 0.6 s.
        static let readingPictureHeight: CGFloat = 220
        static let pinPulseScale: CGFloat = 1.25
        static let pinPulseDuration: Double = 0.6
    }

    enum Library {
        /// Audit 2, I11: an Open in Iterate that takes longer than this shows the busy spinner; a quick one shows
        /// nothing.
        static let openingDelay: Duration = .milliseconds(150)
        /// The main column: 18 apart.
        static let gap: CGFloat = 18
        /// Header: "Place /", the title and the count on one baseline, 12 apart.
        static let headerGap: CGFloat = 12
        /// Search field: 280 x 40, 14 at the sides, 10 between parts, 16 px icon; a colour shows as a 14 px swatch
        /// (radius 4), 8 before the hex.
        static let searchWidth: CGFloat = 280
        static let searchHeight: CGFloat = 40
        static let searchPaddingX: CGFloat = 14
        static let searchGap: CGFloat = 10
        static let searchIcon: CGFloat = 16
        static let searchSwatch: CGFloat = 14
        static let searchSwatchRadius: CGFloat = 4
        static let searchInnerGap: CGFloat = 8
        /// Filter buttons: 34 high, 12 at the sides, parts 6 apart, 12 px chevron, buttons 6 apart; "UI ready" 8 from
        /// its toggle.
        static let filterHeight: CGFloat = 34
        static let filterPaddingX: CGFloat = 12
        static let filterInnerGap: CGFloat = 6
        static let filterChevron: CGFloat = 12
        static let filterGap: CGFloat = 6
        static let toggleGap: CGFloat = 8
        /// Grid: three columns 12 apart; cards radius 18, padding 10, 10 between strip and label; the strip 58 high
        /// (drawn radius 10; the inner radius rule gives 8); label 4 in at the sides, 2 above the bottom, 8 between
        /// name and detail; the selected card has a 2 px outline inside.
        static let columns = 3
        static let gridGap: CGFloat = 12
        static let cardRadius: CGFloat = 18
        static let cardPadding: CGFloat = 10
        static let cardGap: CGFloat = 10
        static let stripHeight: CGFloat = 58
        static let labelPaddingX: CGFloat = 4
        static let labelPaddingBottom: CGFloat = 2
        static let labelGap: CGFloat = 8
        static let selectedOutline: CGFloat = 2
        /// Sidebar collections: "Collections" 6 above the rows; groups 32 high, collections 30 high and 24 in; 18
        /// between the sidebar's groups.
        static let sidebarGroupGap: CGFloat = 18
        static let collectionsHeaderBottom: CGFloat = 6
        static let groupRowHeight: CGFloat = 32
        static let collectionRowHeight: CGFloat = 30
        static let collectionIndent: CGFloat = 24
        /// Inspector: 20 between parts, 4 between the subtitle and name, a 30 px heart button; the strip 150 high,
        /// radius 16; tone rows 30 high, 4 apart, 10 at the sides and between parts, radius 10, a 14 px swatch
        /// (radius 4); tags 28 high, 10 at the sides, 6 apart; the buttons 44 high, 8 apart, Similar 110 wide.
        static let inspectorGap: CGFloat = 20
        static let titleGap: CGFloat = 4
        static let heartButton: CGFloat = 30
        static let inspectorStrip: CGFloat = 150
        static let inspectorStripRadius: CGFloat = 16
        static let toneRowHeight: CGFloat = 30
        static let toneRowGap: CGFloat = 4
        static let toneRowPadding: CGFloat = 10
        static let toneRowRadius: CGFloat = 10
        static let toneSwatch: CGFloat = 14
        static let toneSwatchRadius: CGFloat = 4
        static let tagHeight: CGFloat = 28
        static let tagPaddingX: CGFloat = 10
        static let tagGap: CGFloat = 6
        static let actionsGap: CGFloat = 8
        static let similarButtonWidth: CGFloat = 110
        /// No results (08): the icon in a 56 ring (24 px), 16 apart, text up to 460 wide; three near palettes 120
        /// wide, 10 apart, 8 further down, with a 28 high strip (radius 8) 6 above the name.
        static let emptyRing: CGFloat = 56
        static let emptyIcon: CGFloat = 24
        static let emptyGap: CGFloat = 16
        static let emptyTextWidth: CGFloat = 460
        static let nearCount = 3
        static let nearWidth: CGFloat = 120
        static let nearGap: CGFloat = 10
        static let nearTop: CGFloat = 8
        static let nearStrip: CGFloat = 28
        static let nearStripRadius: CGFloat = 8
        static let nearNameGap: CGFloat = 6
        /// Similar (68): the reference card, radius 18, padding 10 (14 on the left), parts 14 apart; its strip 90 x
        /// 28 (radius 8); "Similar to" 2 above the name.
        static let referencePadding: CGFloat = 10
        static let referenceLeading: CGFloat = 14
        static let referenceGap: CGFloat = 14
        static let referenceStripWidth: CGFloat = 90
        static let referenceStripHeight: CGFloat = 28
        static let referenceStripRadius: CGFloat = 8
        static let referenceTitleGap: CGFloat = 2
        /// Filter menu (69): 250 wide, padding 6, radius 14, 1 px border; rows 32 high, 10 at the sides and between
        /// parts, radius 8, 14 px check; the divider 6 in; the range part padded 6, 10, 8 with 8 between lines, a 10
        /// high track and a 2 px ring standing 3 over it. The menu opens 6 under its button (not drawn).
        static let menuWidth: CGFloat = 250
        static let menuPadding: CGFloat = 6
        static let menuRadius: CGFloat = 14
        static let menuRowHeight: CGFloat = 32
        static let menuRowPadding: CGFloat = 10
        static let menuRowRadius: CGFloat = 8
        static let menuCheck: CGFloat = 14
        static let menuDividerInset: CGFloat = 6
        static let rangeTop: CGFloat = 6
        static let rangeBottom: CGFloat = 8
        static let rangeGap: CGFloat = 8
        static let rangeTrack: CGFloat = 10
        static let rangeRing: CGFloat = 2
        static let rangeOverhang: CGFloat = 3
        /// B63: past this many points along the track a press is a drag (a free range), not a click (a band).
        static let rangeDragMinimum: CGFloat = 3
        static let menuOffset: CGFloat = 6
    }
}

extension KMetrics {
    /// The Seed colour door (screen 11).
    enum Seed {
        /// Audit 2, I62: the chosen proposal's outline, as Topic's.
        static let selectedOutline: CGFloat = 2
        /// The column: 22 apart; the title and its line 6 apart.
        static let gap: CGFloat = 22
        static let titleGap: CGFloat = 6
        /// The input row: the field and Pick from screen 12 apart.
        static let rowGap: CGFloat = 12
        /// The field: 64 high, 18 at the sides, parts 14 apart, radius 20.
        static let fieldHeight: CGFloat = 64
        static let fieldPaddingX: CGFloat = 18
        static let fieldGap: CGFloat = 14
        static let fieldRadius: CGFloat = 20
        /// The swatch: 34 across. Drawn at radius 10; the inner radius rule gives 20 - 15 (its inset from the
        /// field's top and bottom) = 5.
        static let swatch: CGFloat = 34
        static let swatchRadius: CGFloat = fieldRadius - (fieldHeight - swatch) / 2
        static let pickIcon: CGFloat = 16
        /// The proposals: two columns 12 apart; cards radius 20, padding 12, parts 12 apart.
        static let gridGap: CGFloat = 12
        static let cardRadius: CGFloat = 20
        static let cardPadding: CGFloat = 12
        static let cardGap: CGFloat = 12
        /// The strip: 150 high. Drawn at radius 12; the inner radius rule gives 20 - 12 = 8.
        static let stripHeight: CGFloat = 150
        /// C57: screen 11 draws the strip 528 wide (a 552 card less its padding) by 150; wider cards keep that
        /// shape while the page still fits, up to twice the drawn height (Group 19, decided).
        static let stripDrawnWidth: CGFloat = 528
        static let stripMaxHeight: CGFloat = 2 * stripHeight
        static let stripRadius: CGFloat = cardRadius - cardPadding
        /// The seed's lock badge: 26 across, 8 in from the tone's top and right, a 13 px lock.
        static let lockBadge: CGFloat = 26
        static let lockInset: CGFloat = 8
        static let lockIcon: CGFloat = 13
        /// The label row: 4 in at the sides; name and contrast line 2 apart.
        static let labelPaddingX: CGFloat = 4
        static let labelGap: CGFloat = 2
    }

    /// The Harmony door (screens 12 and 39 to 43).
    enum Harmony {
        /// The column: 24 apart; the title and its line 6 apart; wheel and controls 36 apart; controls 22 apart.
        static let gap: CGFloat = 24
        static let titleGap: CGFloat = 6
        static let rowGap: CGFloat = 36
        static let controlsGap: CGFloat = 22
        /// C75: screen 12 gives the controls 650 (1116 less the 430 wheel and the 36 gap). Past that the wheel
        /// grows, up to twice its drawn size, and the controls up to twice their drawn width (Group 19, decided).
        static let controlsDrawnWidth: CGFloat = 650
        static let wheelMaxScale: CGFloat = 2
        static let controlsMaxWidth: CGFloat = 2 * controlsDrawnWidth
        /// A label and its control 10 apart; the structure's description under the picker.
        static let labelGap: CGFloat = 10
        /// Mood words 6 apart.
        static let moodGap: CGFloat = 6
        /// The result strip: 84 high, radius 12.
        static let stripHeight: CGFloat = 84
        static let stripRadius: CGFloat = 12
        /// A fixed stretch (40, 42) is drawn at 40% opacity.
        static let fixedOpacity = 0.4
        /// The handle colours and the base chroma bar sit at L 0.66; the bar ends at C 0.13 (screen 12 measures
        /// #7290d6, #cd766e and #63a469 on the handles and #929292 to #6d8fe2 on the bar).
        static let handleLightness = 0.66
        static let chromaBarEnd = 0.13

        /// Screen 12b: the controls card, 536 wide at 1440 x 900 and never under 440; padding 28, radius 20, its
        /// content 20 apart, the fill over its first 220. The wheel and the card 80 apart at 1440 wide and above,
        /// down to 48 at the minimum window.
        static let cardWidth: CGFloat = 536
        static let cardMinWidth: CGFloat = 440
        static let cardPadding: CGFloat = 28
        static let cardRadius: CGFloat = 20
        static let cardGap: CGFloat = 20
        static let cardFillDepth: CGFloat = 220
        static let wheelGap: CGFloat = 80
        static let wheelGapMin: CGFloat = 48
        /// The window widths the gap runs between: 48 at the minimum, 80 from the design's 1440.
        static let wheelGapFromWidth: CGFloat = 1200
        static let wheelGapToWidth: CGFloat = 1440
        /// The result: five flat swatches 92 high, 2 apart, the strip's ends rounded 12; each hex in mono 11 at the
        /// bottom left, 12 in.
        static let resultHeight: CGFloat = 92
        static let resultHexInset: CGFloat = 12
        /// Below a 900 pt window the card is compact, so the row fits the minimum window without scrolling:
        /// padding 22, sections 14 apart, the result 64 high (the hex keeps its inset).
        static let compactBelowHeight: CGFloat = 900
        static let compactCardPadding: CGFloat = 22
        static let compactCardGap: CGFloat = 14
        static let compactResultHeight: CGFloat = 64
        static let resultHexBottom: CGFloat = 10
    }

    /// The Harmony door's wheel (screen 12b), drawn at D = 500: every radius is a fraction of D; stroke widths and
    /// type stay these points at every size.
    enum HarmonyWheel {
        static let designDiameter: CGFloat = 500
        /// Audit 3, D35 (screen 12b): the centre's ← → keycaps, 7 at the sides, in text.secondary.
        static let keyPaddingX: CGFloat = 7
        /// The door's centre text block: 90% of the disc's width (audit 3, D10).
        static let centreWidthFraction: CGFloat = 0.9
        static let ringOuter: CGFloat = 206
        static let ringInner: CGFloat = 166
        static let innerHairline: CGFloat = 213
        static let outerHairline: CGFloat = 236
        static let tickFrom: CGFloat = 219
        static let tickShortTo: CGFloat = 224
        static let tickLongTo: CGFloat = 229
        /// Ticks every 5 degrees, the long ones every 30.
        static let tickStep = 5
        static let tickLongEvery = 30
        static let labelRadius: CGFloat = 248
        static let disc: CGFloat = 159
        static let discHairline: CGFloat = 165.5
        static let guide: CGFloat = 118
        static let guideDash: [CGFloat] = [2, 5]
        static let handleRadius: CGFloat = 186
        static let baseHandle: CGFloat = 21
        static let handle: CGFloat = 16
        static let haloGap: CGFloat = 6
        /// Fixed points.
        static let hairline: CGFloat = 1
        static let tickWidth: CGFloat = 1
        static let spokeWidth: CGFloat = 1.5
        static let spokeOpacity = 0.7
        static let spokeEndGap: CGFloat = 4
        static let handleRing: CGFloat = 2.5
        static let haloWidth: CGFloat = 1
        static let haloOpacity = 0.55
        static let baseDot: CGFloat = 3
        /// The hairlines' gradients: the inner harmony.hairline.peach 75% to white 12% to glow.to 80%; the outer the
        /// opposite diagonal, glow.to 55% to white 8% to harmony.hairline.peach 55%.
        static let innerFromOpacity = 0.75
        static let innerToOpacity = 0.8
        static let outerOpacity = 0.55
        /// The disc's radial fill: centre at 50% 30%, radius 75% of the disc's box.
        static let discGradientCentreY: CGFloat = 0.3
        static let discGradientRadius: CGFloat = 0.75
        /// The centre stack: the value, 4 to the caption, 10 more to the keycaps (6 apart).
        static let centreGap: CGFloat = 4
        static let keysTop: CGFloat = 10
        static let keysGap: CGFloat = 6
        /// The value's degree sign: 1 right of the last digit's ink.
        static let degreeGap: CGFloat = 1
        static let labels: [(degrees: Int, text: String)] = [(0, "0°"), (90, "90°"), (180, "180°"), (270, "270°")]
    }
}

extension KMetrics {
    /// Iterate (screen 13).
    enum Iterate {
        /// The column: 20 apart; cards and track 12 apart; the bottom cards 12 apart.
        static let gap: CGFloat = 20
        static let cardsTrackGap: CGFloat = 12
        static let bottomGap: CGFloat = 12
        /// The header: 40 high; title and tags 14 apart, tags 6 apart, actions 6 apart.
        static let headerHeight: CGFloat = 40
        static let titleGap: CGFloat = 14
        static let tagGap: CGFloat = 6
        static let actionGap: CGFloat = 6
        /// Tags: 26 high, 10 at the sides.
        static let tagHeight: CGFloat = 26
        static let tagPaddingX: CGFloat = 10
        /// Tone cards: 10 apart, 318 high, radius 20, padding 14; the sheen fades out at 38%; parts at the bottom
        /// 6 apart; the divider 4 above and below.
        static let cardGap: CGFloat = 10
        static let cardHeight: CGFloat = 318
        static let cardRadius: CGFloat = 20
        static let cardPadding: CGFloat = 14
        static let cardSheenEnd: CGFloat = 0.38
        static let cardTextGap: CGFloat = 6
        static let dividerMargin: CGFloat = 4
        static let selectedOutline: CGFloat = 2
        /// Opacities of the card's text, drawn in the partner tone's colour.
        static let numberOpacity = 0.7
        static let hexOpacity = 0.85
        static let valueOpacity = 0.72
        static let dividerOpacity = 0.16
        /// The lock badge: 30 across, a 14 px lock.
        static let lockBadge: CGFloat = 30
        static let lockIcon: CGFloat = 14
        /// Six and seven tones (screen 56): cards 8 apart, radius 18, padding 12; parts 4 apart; a 26 px lock badge;
        /// name 13 semibold, hex mono 11, then only the L value in mono 10.5.
        static let compactCardGap: CGFloat = 8
        static let compactCardRadius: CGFloat = 18
        static let compactCardPadding: CGFloat = 12
        static let compactCardTextGap: CGFloat = 4
        static let compactLockBadge: CGFloat = 26
        /// The Add tone tile after the last card: 88 wide, a 1 px dash (4.5 on, 4.5 off), the plus 18, parts 6 apart.
        static let addTileWidth: CGFloat = 88
        static let addTileDash: CGFloat = 4.5
        static let addTileIcon: CGFloat = 18
        static let addTileGap: CGFloat = 6
        /// The bottom cards: radius 18, padding 16; the colour map card 300 wide; the Mood card's parts 14 apart.
        static let panelRadius: CGFloat = 18
        static let panelPadding: CGFloat = 16
        static let mapWidth: CGFloat = 300
        static let moodGap: CGFloat = 14
        /// The shuffle row: 8 apart; Previous shuffle is a 44 px circle with a 17 px icon.
        static let shuffleGap: CGFloat = 8
        static let previousSize: CGFloat = 44
        static let previousIcon: CGFloat = 17
        /// Shuffle strength: 0 ... 1, written "0.35".
        static let strengthSpec = KDialSpec(name: "Shuffle strength", range: 0...1, zero: 0, step: KDialSpec.defaultStep(0...1),
                                            format: KValueFormat(decimals: 2))
        /// The Mood dials: four 88 px dials spread across the card, 6 in from its sides.
        static let dialsPaddingX: CGFloat = 6
        /// The dials sit space-between (the design); when they grow with the card they keep at least this apart.
        static let dialMinGap: CGFloat = 16
        /// The Mood dials' names: 12 under the dial at every size.
        static let dialLabelGap: CGFloat = 12
        /// The colour map card: title and switch, then the map, 12 apart; the map is 236 across.
        static let mapGap: CGFloat = 12
        static let mapSize: CGFloat = 236
        /// One tone selected (screen 14): cards 204 high, outlined 2 px, 3 outside.
        static let cardHeightSelected: CGFloat = 204
        static let selectedOffset: CGFloat = 3
        /// The alternatives card: parts 12 apart; rows label 86 wide, 14 from the swatches; swatches 30 high,
        /// radius 9, 6 apart; the current tone outlined 2 px, 2 outside.
        static let stripGap: CGFloat = 12
        static let stripLabelWidth: CGFloat = 86
        static let stripLabelGap: CGFloat = 14
        static let swatchHeight: CGFloat = 30
        static let swatchRadius: CGFloat = 9
        static let swatchGap: CGFloat = 6
        static let swatchOutlineOffset: CGFloat = 2
        /// "In use": parts 14 apart; four samples 10 apart, each 92 high, radius 12, 12 inside at the sides, its
        /// label 8 below, 2 in; the button 9 by 16; the accent dot 10, 8 from its text.
        static let inUseGap: CGFloat = 14
        static let inUseSampleGap: CGFloat = 10
        static let inUseSampleHeight: CGFloat = 92
        static let inUseSampleRadius: CGFloat = 12
        static let inUseSamplePaddingX: CGFloat = 12
        static let inUseLabelGap: CGFloat = 8
        static let inUseLabelInset: CGFloat = 2
        static let inUseButtonPadding = EdgeInsets(top: 9, leading: 16, bottom: 9, trailing: 16)
        static let inUseDot: CGFloat = 10
        static let inUseDotGap: CGFloat = 8
        /// The Copied toast: 40 above the bottom, a 24 px swatch, 10 apart, 8 / 14 inside.
        static let toastBottom: CGFloat = 40
        static let toastSwatch: CGFloat = 24
        static let toastGap: CGFloat = 10
        static let toastPadding = EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 14)
        /// The right-click menu's icons: 15.
        static let menuIcon: CGFloat = 15
        /// What's missing (screen 15): cards 300 high; the card radius 18, 14 inside, parts 12 apart; its header 4 in,
        /// the 16 px icon 10 from the title; Close 28 across. Suggestions 10 apart: radius 16, 10 inside, parts 10
        /// apart; the swatch 96 high, radius 10, flat (876a95c), 10 inside; text 4 in; the reason at least 54 high;
        /// the strip 10 high, radius 4, 2 between tones; the buttons 6 apart.
        static let cardHeightMissing: CGFloat = 300
        static let missingRadius: CGFloat = 18
        static let missingPadding: CGFloat = 14
        static let missingGap: CGFloat = 12
        static let missingInset: CGFloat = 4
        static let missingIcon: CGFloat = 16
        static let missingTitleGap: CGFloat = 10
        static let missingClose: CGFloat = 28
        static let suggestionGap: CGFloat = 10
        static let suggestionRadius: CGFloat = 16
        static let suggestionPadding: CGFloat = 10
        static let suggestionFillDepth: CGFloat = 56
        static let suggestionSwatchHeight: CGFloat = 96
        static let suggestionSwatchRadius: CGFloat = 10
        static let suggestionSwatchPadding: CGFloat = 10
        static let suggestionValueOpacity = 0.8
        static let reasonMinHeight: CGFloat = 54
        static let suggestionStripHeight: CGFloat = 10
        static let suggestionStripRadius: CGFloat = 4
        static let suggestionStripGap: CGFloat = 2
        static let suggestionButtonGap: CGFloat = 6
        /// Split (screen 57): the Tones stepper, its label 6 from 30 px buttons with 17 px icons and the count in
        /// a 22 px slot; the bracket row 22 high, 8 above the cards; the bracket 12 in from the first new card and
        /// 32 short of the pair's width, 10 down, 10 high, 1.5 px, radius 8; its label 2 above the row, 8 at the
        /// sides. Cards 290 high, 8 apart, radius 18, 12 inside; the lock badge 26 with a 12 px lock; text 4 apart.
        static let tonesGap: CGFloat = 6
        static let tonesButton: CGFloat = 30
        static let tonesIcon: CGFloat = 17
        static let tonesValueWidth: CGFloat = 22
        static let bracketRow: CGFloat = 22
        static let bracketGap: CGFloat = 8
        static let bracketInset: CGFloat = 12
        static let bracketShort: CGFloat = 32
        static let bracketTop: CGFloat = 10
        static let bracketHeight: CGFloat = 10
        static let bracketLine: CGFloat = 1.5
        static let bracketRadius: CGFloat = 8
        static let bracketLabelTop: CGFloat = -2
        static let bracketLabelPaddingX: CGFloat = 8
        static let splitCardHeight: CGFloat = 290
        static let splitCardGap: CGFloat = 8
        static let splitCardRadius: CGFloat = 18
        static let splitCardPadding: CGFloat = 12
        static let splitLockBadge: CGFloat = 26
        static let splitLockIcon: CGFloat = 12
        static let splitCardTextGap: CGFloat = 4
        /// History preview (screen 26): the banner radius 16, 10 inside (16 on the left), parts 14 apart, its
        /// 18 px icon, title and line 2 apart; cards 280 high. "From … to now": radius 18, 14 inside, 8 apart, the
        /// header 4 in; rows 38 high, 12 at the sides and apart, the name 90 wide, swatches 22 with radius 7, hex
        /// 70 wide, a 14 px arrow.
        static let bannerRadius: CGFloat = 16
        static let bannerPadding = EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 10)
        static let bannerGap: CGFloat = 14
        static let bannerIcon: CGFloat = 18
        static let bannerTextGap: CGFloat = 2
        static let cardHeightHistory: CGFloat = 280
        static let deltaRadius: CGFloat = 18
        static let deltaPadding: CGFloat = 14
        static let deltaGap: CGFloat = 8
        static let deltaHeaderInset: CGFloat = 4
        static let deltaRowHeight: CGFloat = 38
        static let deltaRowPaddingX: CGFloat = 12
        static let deltaRowGap: CGFloat = 12
        static let deltaNameWidth: CGFloat = 90
        static let deltaSwatch: CGFloat = 22
        static let deltaSwatchRadius: CGFloat = 7
        static let deltaHexWidth: CGFloat = 70
        static let deltaArrow: CGFloat = 14
    }

    /// Compare (screen 16): the History card radius 18, 14 / 18 inside, 8 apart, its graph 70 high on a 1040
    /// wide drawing; columns 12 apart, radius 20, 12 inside, parts 14 apart, the current one outlined 2 px inside;
    /// the header 2 / 4 in, its 16 px icon 8 from the name; the strip 230 high, radius 14, hex 10 / 8 inside;
    /// figures 4 in, rows 30 high, the difference 50 wide; buttons 6 apart, More 36 across with a 17 px icon.
    /// Apply (screens 17, 18, 62).
    enum Apply {
        /// The main column: header, preview, role bar, 20 apart.
        static let gap: CGFloat = 20
        /// Light/Dark and Page/App, 8 apart; the Role shuffle button, 34 high.
        static let headerGap: CGFloat = 8
        static let shuffleIcon: CGFloat = 16
        /// The preview: radius 16 with a 1 px inner ring.
        static let previewRadius: CGFloat = 16
        /// The previews are drawn at the width they have on screen 17 at 1440 x 900 (840 main panel minus 2 x 28)
        /// and scaled to the width they get (screen 51 at 1200 draws them at 0.9).
        static let referenceWidth: CGFloat = 784
        /// E13: the preview grows with the panel up to one and a half times its reference size (Group 19, decided),
        /// and never past the height its content needs, so nothing at its foot is cut.
        static let previewMaxScale: CGFloat = 1.5
        /// Role bar: five cards 8 apart, radius 14, padding 8 by 10; swatch 32, radius 8; label 2 above the name.
        static let roleGap: CGFloat = 8
        static let roleRadius: CGFloat = 14
        static let rolePadding = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        static let roleInner: CGFloat = 10
        static let roleSwatch: CGFloat = 32
        static let roleSwatchRadius: CGFloat = 8
        static let roleTextGap: CGFloat = 2
        static let roleChevron: CGFloat = 13
        static let menuSwatch: CGFloat = 12
        /// Inspector: rows 34 high, the "Aa" chip 30 by 22, radius 6; grade 38 wide; hint card radius 14,
        /// padding 14; the button 280 wide.
        static let pairRow: CGFloat = 34
        static let pairGap: CGFloat = 10
        static let chipWidth: CGFloat = 30
        static let chipHeight: CGFloat = 22
        static let chipRadius: CGFloat = 6
        static let gradeWidth: CGFloat = 38
        static let hintRadius: CGFloat = 14
        static let hintPadding: CGFloat = 14
        static let densityGap: CGFloat = 8
        static let actionWidth: CGFloat = 280
        /// Screen 18: title and subtitle 12 apart; three columns 12 apart; cards radius 18, padding 8, 8 inside;
        /// the preview 262 high, radius 10; label row 4 at the sides, 2 below; swatches 10, 3 apart.
        static let shuffleTitleGap: CGFloat = 12
        static let gridGap: CGFloat = 12
        static let gridColumns = 3
        static let optionRadius: CGFloat = 18
        static let optionPadding: CGFloat = 8
        static let optionInner: CGFloat = 8
        static let optionOutline: CGFloat = 2
        static let thumbnailHeight: CGFloat = 262
        static let thumbnailRadius: CGFloat = 10
        /// Screen 18 draws the page at 0.445 of screen 17 (headline 24.9 for 56).
        static let thumbnailScale: CGFloat = 24.9 / 56
        static var thumbnailReferenceHeight: CGFloat { thumbnailHeight / thumbnailScale }
        static let optionLabelPadding = EdgeInsets(top: 0, leading: 4, bottom: 2, trailing: 4)
        static let optionLabelGap: CGFloat = 4
        static let optionFigureGap: CGFloat = 10
        static let optionSwatch: CGFloat = 10
        static let optionSwatchGap: CGFloat = 3
    }

    /// Curator mode's palette editor (screen 29).
    enum Curator {
        /// The main column: the header, then the editor, 20 apart; the title row's parts 12 apart.
        static let gap: CGFloat = 20
        static let headerGap: CGFloat = 12
        /// The editor card: radius 18, padding 16, parts 14 apart.
        static let cardRadius: CGFloat = 18
        static let cardPadding: CGFloat = 16
        static let cardGap: CGFloat = 14
        /// Name and id 10 apart; the Rename button 30 round.
        static let nameGap: CGFloat = 10
        static let renameSize: CGFloat = 30
        /// Audit 3, D24 (screen 29): the pencil 17, the add-tag plus 13, the checklist icons 15, the near-duplicate
        /// warning 15 and its arrow 13.
        static let renameIcon: CGFloat = Button.iconOnlyGlyph
        /// The strip: 96 high, radius 12.
        static let stripHeight: CGFloat = 96
        static let stripRadius: CGFloat = 12
        /// Hex chips: 6 apart, 34 high, radius 9, padding 0 8, swatch 16 at radius 5, 8 from the hex.
        static let hexGap: CGFloat = 6
        static let hexHeight: CGFloat = 34
        static let hexRadius: CGFloat = 9
        static let hexPaddingX: CGFloat = 8
        static let hexSwatch: CGFloat = 16
        static let hexSwatchRadius: CGFloat = 5
        static let hexInner: CGFloat = 8
        /// Tag rows 8 apart; label 56 wide, 10 from the chips; chips 6 apart, 28 high, padding 0 10, inner gap 6.
        static let rowGap: CGFloat = 8
        static let labelWidth: CGFloat = 56
        static let labelGap: CGFloat = 10
        static let chipGap: CGFloat = 6
        static let chipHeight: CGFloat = 28
        static let chipPaddingX: CGFloat = 10
        static let chipInner: CGFloat = 6
        static let plusIcon: CGFloat = 13
        /// The accent tag's star, kept at 12.
        static let starIcon: CGFloat = 12
        /// The add chip's 1 px dashed border (CSS dashes three times the width).
        static let dash: CGFloat = 3
        /// Checklist: 4 below its top line, rows 32 high, icon 10 from the text.
        static let checkTop: CGFloat = 4
        static let checkRow: CGFloat = 32
        static let checkGap: CGFloat = 10
        static let checkIcon: CGFloat = 15
        /// Footer: Reject and Mark ready 6 apart, 34 high.
        static let footerGap: CGFloat = 6
        /// Audit 2, I47: the source note field grows with its text up to 160, then scrolls inside.
        static let noteMaxWidth: CGFloat = 160
        static let buttonIcon: CGFloat = 14

        /// Header: Import drafts and Publish batch 8 apart; the pill 24 high, 10 at the sides.
        static let headerButtonGap: CGFloat = 8
        static let pillHeight: CGFloat = 24
        static let pillPaddingX: CGFloat = 10
        /// Queue and editor 12 apart.
        static let columnGap: CGFloat = 12
        /// The queue column: 250 wide, radius 18, padding 8, rows 2 apart; its heading padded 6 10 8.
        static let queueWidth: CGFloat = 250
        static let queueRadius: CGFloat = 18
        static let queuePadding: CGFloat = 8
        static let queueRowGap: CGFloat = 2
        static let queueHeading = EdgeInsets(top: 6, leading: 10, bottom: 8, trailing: 10)
        /// A queue row: padding 8 by 10, radius 12, parts 10 apart, name over strip 6 apart; strip 8 high at radius
        /// 3; the state dot 8.
        static let rowPadding = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        static let rowRadius: CGFloat = 12
        static let rowInner: CGFloat = 10
        static let rowStack: CGFloat = 6
        static let rowStripHeight: CGFloat = 8
        static let rowStripRadius: CGFloat = 3
        static let dot: CGFloat = 8

        /// Inspector: blocks 20 apart; the heading's label 4 above the title; coverage rows 12 apart, label 5 above a
        /// 6 px bar.
        static let inspectorGap: CGFloat = 20
        static let inspectorHeadingGap: CGFloat = 4
        static let coverageGap: CGFloat = 12
        static let coverageRowGap: CGFloat = 5
        static let coverageBar: CGFloat = 6
        /// Mood bars: the block 10 apart, bars 8 apart, 70 high, radius 6 at the top and 2 below, label 6 under.
        static let moodGap: CGFloat = 10
        static let moodBarGap: CGFloat = 8
        static let moodBarHeight: CGFloat = 70
        static let moodBarTop: CGFloat = 6
        static let moodBarBottom: CGFloat = 2
        static let moodLabelGap: CGFloat = 6
        /// Near-duplicate card: radius 14, padding 14, parts 8 apart; strips 60 by 14 at radius 4.
        static let nearRadius: CGFloat = 14
        static let nearPadding: CGFloat = 14
        static let nearGap: CGFloat = 8
        static let nearStripWidth: CGFloat = 60
        static let nearStripHeight: CGFloat = 14
        static let nearStripRadius: CGFloat = 4
        static let nearIcon: CGFloat = 15
        static let nearArrowIcon: CGFloat = 13
        static let nearButtonGap: CGFloat = 8
    }

    enum Compare {
        static let historyRadius: CGFloat = 18
        static let historyPadding = EdgeInsets(top: 14, leading: 18, bottom: 14, trailing: 18)
        static let historyGap: CGFloat = 8
        static let graphHeight: CGFloat = 70
        static let graphWidth: CGFloat = 1040
        /// The drawing: main at y 20, the other lanes at 50 and 62; changes from x 30 to 1010; the main line from
        /// 10 to 1030; a fork curves over 100 with its control points 50 in; dots r 5 with a 2 px rim, branch heads
        /// r 6, the current head r 7; names 12 right of a head and 4 below it; "from image" at 10, 44.
        static let laneY: [CGFloat] = [20, 50, 62]
        static let nodeStart: CGFloat = 30
        static let nodeEnd: CGFloat = 1010
        static let lineStart: CGFloat = 10
        static let lineEnd: CGFloat = 1030
        static let forkRun: CGFloat = 100
        static let forkControl: CGFloat = 50
        static let lineWidth: CGFloat = 2
        static let dot: CGFloat = 5
        static let dotRim: CGFloat = 2
        static let headDot: CGFloat = 6
        static let currentDot: CGFloat = 7
        static let nameOffset = CGPoint(x: 12, y: 4)
        static let sourcePoint = CGPoint(x: 10, y: 44)
        static let secondLaneOpacity = 0.8
        static let graphName: CGFloat = 11
        static let graphSource: CGFloat = 10
        static let columnGap: CGFloat = 12
        static let columnRadius: CGFloat = 20
        static let columnPadding: CGFloat = 12
        static let columnInner: CGFloat = 14
        static let currentOutline: CGFloat = 2
        static let headerPadding = EdgeInsets(top: 2, leading: 4, bottom: 0, trailing: 4)
        static let headerIcon: CGFloat = 16
        static let headerGap: CGFloat = 8
        static let stripHeight: CGFloat = 230
        static let stripRadius: CGFloat = 14
        static let stripHexPadding = EdgeInsets(top: 10, leading: 8, bottom: 10, trailing: 8)
        static let figuresInset: CGFloat = 4
        static let figureRow: CGFloat = 30
        static let deltaWidth: CGFloat = 50
        static let buttonGap: CGFloat = 6
        static let more: CGFloat = 36
        static let moreIcon: CGFloat = 17
    }

    /// The palette and tone inspectors (screens 13 and 14), 20 between sections.
    /// Export (screens 21, 63 to 65): heading and body 20 apart, the format list and preview 12 apart; the list 300
    /// wide, radius 18, 8 inside, rows 4 apart, each 12 / 14 inside, parts 12 apart, its two lines 3 apart; the
    /// preview radius 18, 14 / 16 inside, bar and code 12 apart, file tabs 28 high, 10 at the sides, radius 8, 4
    /// apart; line numbers 28 wide. Inspector: the Attribute field 40 high, 12 at the sides, radius 12.
    enum Export {
        static let gap: CGFloat = 20
        static let bodyGap: CGFloat = 12
        static let listWidth: CGFloat = 300
        static let cardRadius: CGFloat = 18
        static let listPadding: CGFloat = 8
        static let rowGap: CGFloat = 4
        static let rowPadding = EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        /// The rule (outer minus inset) gives 10; the design draws 14.
        static let rowRadius: CGFloat = KMetrics.innerRadius(outer: cardRadius, inset: listPadding)
        static let rowPartGap: CGFloat = 12
        static let rowLineGap: CGFloat = 3
        static let previewPadding = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        static let previewGap: CGFloat = 12
        static let tabHeight: CGFloat = 28
        static let tabPaddingX: CGFloat = 10
        static let tabRadius: CGFloat = 8
        static let tabGap: CGFloat = 4
        static let gutter: CGFloat = 28
        static let fieldHeight: CGFloat = 40
        static let fieldPaddingX: CGFloat = 12
        static let fieldRadius: CGFloat = 12
        static let labelGap: CGFloat = 8
        static let hintGap: CGFloat = 10
        /// Destination (screen 21): a well 44 high, 12 at the sides, radius 12, folder icon 10 from the path.
        static let destinationHeight: CGFloat = 44
        static let destinationPaddingX: CGFloat = 12
        static let destinationRadius: CGFloat = 12
        static let destinationGap: CGFloat = 10
        /// Export: 280 wide, the line under it 10 below.
        static let exportWidth: CGFloat = 280
        static let exportGap: CGFloat = 10
        /// Dialogs 22, 28 and 35: 520, 560 and 540 wide, radius 24, 24 inside, parts 18 apart.
        static let conflictWidth: CGFloat = 520
        static let doneWidth: CGFloat = 560
        /// Screen 28: "Make a wallpaper" in the title row, its icon 16, 7 before the text.
        static let makeWallpaperIcon: CGFloat = 16
        static let makeWallpaperGap: CGFloat = 7
        static let folderErrorWidth: CGFloat = 540
        static let dialogRadius: CGFloat = 24
        static let dialogPadding: CGFloat = 24
        static let dialogGap: CGFloat = 18
        /// Screen 22's title over its sentence, 6 apart; screens 28 and 35: a 48 disc 14 from the title, title and
        /// subtitle 4 apart.
        static let titleGap: CGFloat = 6
        static let disc: CGFloat = 48
        static let discGap: CGFloat = 14
        static let headerLineGap: CGFloat = 4
        /// Audit 3, D75 (screens 28 and 35): the disc's glyph 22, the check at stroke 2.
        static let discIcon: CGFloat = 22
        static let discCheckStroke: CGFloat = 2
        /// Audit 3, D78 (screen 28): Make a wallpaper, 32 high in the title row.
        static let makeWallpaperHeight: CGFloat = 32
        /// Screen 22's files: rows 46 high, 14 at the sides, radius 12, parts 12 apart, rows 6 apart. Inside a
        /// dialog with 24 padding the rule (outer minus inset) gives 0; the design draws 12.
        static let conflictRowHeight: CGFloat = 46
        static let conflictRowPaddingX: CGFloat = 14
        static let conflictRowRadius: CGFloat = 12
        static let conflictRowGap: CGFloat = 6
        static let rowParts: CGFloat = 12
        /// Screen 28's files: a card of radius 16 with 4 inside; rows 40 high, 12 at the sides, kind 150 wide, size
        /// 56 wide, a hairline between rows.
        static let doneCardRadius: CGFloat = 16
        static let doneCardPadding: CGFloat = 4
        static let doneRowHeight: CGFloat = 40
        static let doneRowPaddingX: CGFloat = 12
        static let kindWidth: CGFloat = 150
        static let sizeWidth: CGFloat = 56
        /// The folder's path: a well 40 high, 12 at the sides, radius 12, parts 10 apart.
        static let pathHeight: CGFloat = 40
        static let pathPaddingX: CGFloat = 12
        static let pathRadius: CGFloat = 12
        static let pathGap: CGFloat = 10
        static let buttonGap: CGFloat = 8
        static let fileIcon: CGFloat = 16
        /// Audit 3, D77 (screen 28): the done rows' file icons are 15.
        static let doneFileIcon: CGFloat = 15
    }

    enum Inspector {
        static let sectionGap: CGFloat = 20
        static let titleGap: CGFloat = 4
        /// The badge ("in sRGB"): 4 by 10.
        static let badgePadding = EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
        /// The swatch: 96 high, radius 16, flat; "before" 56 wide, radius 10, label 6 below.
        static let swatchHeight: CGFloat = 96
        static let swatchRadius: CGFloat = 16
        static let swatchGap: CGFloat = 8
        static let beforeWidth: CGFloat = 56
        static let beforeRadius: CGFloat = 10
        static let beforeGap: CGFloat = 6
        /// Value rows: 32 high, radius 10, 12 inside, 6 apart; the copy icon 13, 8 from the value.
        static let valueHeight: CGFloat = 32
        static let valueRadius: CGFloat = 10
        static let valuePaddingX: CGFloat = 12
        static let valueGap: CGFloat = 6
        static let copyIcon: CGFloat = 13
        static let copyGap: CGFloat = 8
        /// Against the others: rows 30 high, 2 apart, parts 10 apart; swatch 18, radius 6; grade 30 wide.
        static let againstRow: CGFloat = 30
        static let againstGap: CGFloat = 2
        static let againstPartGap: CGFloat = 10
        static let againstSwatch: CGFloat = 18
        static let againstSwatchRadius: CGFloat = 6
        static let gradeWidth: CGFloat = 30
        /// Actions: three columns 6 apart.
        static let actionGap: CGFloat = 6
        /// The palette inspector: Rename 30 across with a 17 px pencil; the origin card radius 16, 8 inside, parts
        /// 10 apart, the image 112 high, radius 10, its line 4 in and 2 up.
        static let renameSize: CGFloat = 30
        static let renameIcon: CGFloat = 17
        static let originRadius: CGFloat = 16
        static let originPadding: CGFloat = 8
        static let originGap: CGFloat = 10
        static let originImageHeight: CGFloat = 112
        static let originImageRadius: CGFloat = 10
        static let originLinePadding = EdgeInsets(top: 0, leading: 4, bottom: 2, trailing: 4)
        /// Pins on the origin image (H9b, screen 13): 12 across with a 2 px border.
        static let originPin: CGFloat = 12
        static let originPinBorder: CGFloat = 2
        /// Split (screen 57): Close 30 across; the two results 72 high, radius 14, 8 apart; "Split along" and the
        /// before and after strips 8 below their labels; strips 90 by 14, radius 4, 8 from the 14 px arrow; the
        /// actions 8 apart.
        static let splitClose: CGFloat = 30
        static let splitResultHeight: CGFloat = 72
        static let splitResultRadius: CGFloat = 14
        static let splitGap: CGFloat = 8
        static let splitStripWidth: CGFloat = 90
        static let splitStripHeight: CGFloat = 14
        static let splitStripRadius: CGFloat = 4
        static let splitArrow: CGFloat = 14
        /// Split's explanation card (H10): radius 14, 14 inside.
        static let explainRadius: CGFloat = 14
        static let explainPadding: CGFloat = 14
        /// The history panel (screen 26): entries 2 apart, radius 12, 10 inside, 12 between the icon column and
        /// the text; the icon disc 28 with a 14 px icon; title and strip line 6 apart, strip and time 10 apart;
        /// the strip 96 by 10, radius 3; the "now" badge 2 / 8 inside. Close 30 across.
        static let historyRowGap: CGFloat = 2
        static let historyRowRadius: CGFloat = 12
        static let historyRowPadding: CGFloat = 10
        static let historyRowInner: CGFloat = 12
        static let historyIcon: CGFloat = 28
        static let historyGlyph: CGFloat = 14
        static let historyTextGap: CGFloat = 6
        static let historyStripGap: CGFloat = 10
        static let historyStripWidth: CGFloat = 96
        static let historyStripHeight: CGFloat = 10
        static let historyStripRadius: CGFloat = 3
        static let historyBadgePadding = EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8)
        static let historyClose: CGFloat = 30
        /// Saved versions (screen 26): the label 6 above rows 6 apart; a row 40 high, 12 at the sides, radius 12,
        /// parts 10 apart, the star 14. Save this version: 280 wide, the star 16.
        static let versionGroupGap: CGFloat = 6
        static let versionRowHeight: CGFloat = 40
        static let versionRowPaddingX: CGFloat = 12
        static let versionRowRadius: CGFloat = 12
        static let versionRowInner: CGFloat = 10
        static let versionStar: CGFloat = 14
        static let saveVersionWidth: CGFloat = 280
        static let saveVersionIcon: CGFloat = 16
        /// Mood signature: 12 between bars, 6 from name to bar; bars 6 high. Chroma's bar ends at 0.2 (0.122 at 61%),
        /// temperature's runs -1 ... 1.
        static let signatureGap: CGFloat = 12
        static let barGap: CGFloat = 6
        static let barHeight: CGFloat = 6
        static let signatureChromaMax = 0.2
        /// Contrast grid: 18 px row heads, 4 apart; dots 14; cells 26 high, radius 6; numbers below 3:1 at 0.35.
        static let gridGap: CGFloat = 4
        static let gridSectionGap: CGFloat = 10
        static let gridHead: CGFloat = 18
        static let gridDot: CGFloat = 14
        static let gridCell: CGFloat = 26
        static let gridCellRadius: CGFloat = 6
        static let gridDimmed = 0.35
    }

    /// The colour map on Iterate (screens 13, 45, 56): hue is the angle (0 to the right, growing anticlockwise),
    /// chroma the distance from the centre, 0 ... 0.12 out to the solid ring. Radii are fractions of the map's size.
    enum ColourMap {
        /// The solid ring: 103.8 of 236.
        static let chartRadius: CGFloat = 0.44
        /// Chroma at the solid ring; dots past it sit on it.
        static let maxChroma = 0.12
        /// Four rings at quarters of the chart, the inner three dashed 2 on 4.
        static let rings = 4
        static let ringDash: [CGFloat] = [2, 4]
        /// The hue band: 93% to 99% of the map's half size, at 0.9, L 0.76 and C 0.13 (the design's five conic stops).
        static let bandInner: CGFloat = 0.93
        static let bandOuter: CGFloat = 0.99
        static let bandOpacity: CGFloat = 0.9
        static let bandLightness = 0.76
        static let bandChroma = 0.13
        /// Hue ticks every 10° inside the solid ring; every third from 0.9 of it, the rest from 0.96.
        static let tickStep = 10
        static let majorEvery = 3
        static let tickInnerMajor: CGFloat = 0.9
        static let tickInnerMinor: CGFloat = 0.96
        static let line: CGFloat = 1
        /// The warm axis, through the centre at the engine's warm pole (55°, cool at 235°): dashed 3 on 3, at 0.35.
        static let warmHue = 55.0
        static let warmDash: [CGFloat] = [3, 3]
        static let warmOpacity = 0.35
        /// "warm" starts 2 right of the axis' end with its baseline 4 above; "cool" starts 26 left of the other end,
        /// its baseline 12 below.
        static let warmLabel = CGSize(width: 2, height: -4)
        static let coolLabel = CGSize(width: -26, height: 12)
        /// Where the labels sit now: just outside the hue band (99% of the half size), in the map's corners along
        /// the warm axis, so the text never lies on the band.
        static let labelRadius: CGFloat = 1.04
        /// Dots: a 1.5 px light ring (the foreground at 0.7); the selected dot a 2 px ring at full opacity, 2 out
        /// past a gap in the card's colour. No dark outline.
        static let dotRing: CGFloat = 1.5
        static let dotRingOpacity = 0.7
        static let selectedRing: CGFloat = 2
        static let selectedGap: CGFloat = 2
        /// Light view: the guides at L 0.25, 0.5 and 0.75 at this share of the chroma rings' colour.
        static let lightGuideOpacity = 0.55
        /// Light view: "dark" sits this far below the centre (its top edge), centred.
        static let darkLabelOffset: CGFloat = 6
        /// A dot: radius 5 + 22 x the tone's weight, a 2 px rim.
        static let dotBase: CGFloat = 5
        static let dotPerWeight: CGFloat = 22
        static let dotRim: CGFloat = 2
    }

    /// Systemize (screens 19, 47 and 66).
    enum Systemize {
        /// The main column: headings and cards 20 apart; each heading's note 12 px secondary.
        static let gap: CGFloat = 20
        /// Ramps card: radius 18, 16 inside, rows 12 apart; the name column 82 wide, 11 down, 12 from the steps.
        static let cardRadius: CGFloat = 18
        static let rampsPadding: CGFloat = 16
        static let rampGap: CGFloat = 12
        static let rampName: CGFloat = 82
        static let rampNameTop: CGFloat = 11
        /// Steps: 11 columns 5 apart; a swatch 40 high, radius 9, its label 6 below; the anchor dot 6 across, 6 down.
        static let stepGap: CGFloat = 5
        static let stepHeight: CGFloat = 40
        static let stepRadius: CGFloat = 9
        static let stepLabelGap: CGFloat = 6
        static let anchorDot: CGFloat = 6
        static let anchorTop: CGFloat = 6
        /// Screen 66's selected ramp: a 1.5 px glow.to ring, radius 12, 8 out from the row.
        static let selectedRing: CGFloat = 1.5
        static let selectedRadius: CGFloat = 12
        static let selectedInset: CGFloat = 8
        /// Tokens card: radius 18, 8 inside. Columns 1.3 : 1 : 1 : 1; the header 6 / 12 / 8; rows 40 high, 12 at
        /// the sides, radius 10, a 1 px line between.
        static let tokensPadding: CGFloat = 8
        static let columns: [CGFloat] = [1.3, 1, 1, 1]
        static let headerPadding = EdgeInsets(top: 6, leading: 12, bottom: 8, trailing: 12)
        static let rowHeight: CGFloat = 40
        static let rowPaddingX: CGFloat = 12
        static let rowRadius: CGFloat = 10
        /// A ref cell: swatch 16, radius 5, 8 from the label; the WCAG cell's parts 8 apart, its icon 14.
        static let refSwatch: CGFloat = 16
        static let refSwatchRadius: CGFloat = 5
        static let cellGap: CGFloat = 8
        static let statusIcon: CGFloat = 14
        /// The inspector: header lines 4 apart; the Light and Dark cards 8 apart, radius 14, 14 inside, lines 4
        /// apart; notice cards radius 14, 14 inside, 6 apart, a 15 px icon 8 from its title; labels 8 above their
        /// control; measured-against chips 6 apart, 6 / 10 inside.
        static let titleGap: CGFloat = 4
        static let modeGap: CGFloat = 8
        static let modeRadius: CGFloat = 14
        static let modePadding: CGFloat = 14
        static let modeLineGap: CGFloat = 4
        static let noticeRadius: CGFloat = 14
        static let noticePadding: CGFloat = 14
        static let noticeGap: CGFloat = 6
        static let noticeIcon: CGFloat = 15
        static let noticeIconGap: CGFloat = 8
        static let labelGap: CGFloat = 8
        static let chipGap: CGFloat = 6
        static let chipPadding = EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        /// Ramp settings (screen 66): Close 30 across (CloseCircle, 17 px x); the lightness chart in a well, radius 12, 6
        /// inside, 110 high over a 280 wide view: points from x 10 to 270, lightness 1.0 at y 10 down to 0.2 at the
        /// axis (y 100); the line 1.5, dots r 3 (the anchor r 5) with a 1.5 stroke.
        static let close: CGFloat = 30
        static let chartRadius: CGFloat = 12
        static let chartPadding: CGFloat = 6
        static let chartHeight: CGFloat = 110
        static let chartWidth: CGFloat = 280
        static let chartLeft: CGFloat = 10
        static let chartRight: CGFloat = 270
        static let chartTop: CGFloat = 10
        static let chartAxis: CGFloat = 100
        static let chartFloor: Double = 0.2
        static let chartLine: CGFloat = 1.5
        static let chartDot: CGFloat = 3
        static let chartAnchorDot: CGFloat = 5
        static let chartDotStroke: CGFloat = 1.5
        /// Warm the darks: its title and the drift line 2 apart, the switch 12 from them.
        static let settingLineGap: CGFloat = 2
        static let settingRowGap: CGFloat = 12
        /// Contrast failures (screen 20): the card radius 16, 12 / 14 inside, parts 14 apart, its count disc 36
        /// across, its lines 2 apart; the previews 12 apart, cards radius 18, 12 inside, label 10 above a radius 12
        /// sample, 14 / 16 inside, the pill 9 / 16. Inspector: the pair swatches 56 high, radius 12, 8 apart; fix
        /// options radius 14, 12 / 14 inside, parts 12 apart, the radio 18 (5 on, 1.5 off), 8 apart; the follows
        /// card radius 14, 14 inside; Apply and unpin 44 high, 280 wide.
        static let failRadius: CGFloat = 16
        static let failPadding = EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        static let failGap: CGFloat = 14
        static let failDisc: CGFloat = 36
        static let failLineGap: CGFloat = 2
        static let previewGap: CGFloat = 12
        static let previewPadding: CGFloat = 12
        static let previewLabelGap: CGFloat = 10
        static let previewRadius: CGFloat = 18
        /// The rule (outer minus inset) gives 6; the design draws 12.
        static let previewSampleRadius: CGFloat = KMetrics.innerRadius(outer: previewRadius, inset: previewPadding)
        static let previewSamplePadding = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
        static let previewPillPadding = EdgeInsets(top: 9, leading: 16, bottom: 9, trailing: 16)
        static let pairHeight: CGFloat = 56
        static let pairRadius: CGFloat = 12
        static let fixRadius: CGFloat = 14
        static let fixPadding = EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        static let fixGap: CGFloat = 12
        static let fixRadio: CGFloat = 18
        static let fixRadioOn: CGFloat = 5
        static let fixRadioOff: CGFloat = 1.5
        static let fixListGap: CGFloat = 8
        static let applyWidth: CGFloat = 280
        /// Dark mode (screen 38): heading and note 12 apart; the preview and the table 12 apart, the preview radius
        /// 16 with a 1 px inset ring; the table 330 wide, columns 1.3 : 1 : 0.8, rows 34 high. Inspector: surface
        /// swatches 56 high, radius 10, 8 apart, their lines 6 apart; the rules card radius 16.
        static let darkHeadingGap: CGFloat = 12
        static let darkPreviewRadius: CGFloat = 16
        static let darkTableWidth: CGFloat = 330
        static let darkTablePadding: CGFloat = 6
        static let darkColumns: [CGFloat] = [1.3, 1, 0.8]
        static let darkRowHeight: CGFloat = 34
        /// The contrast matrix and notices (E64, not drawn): the token rows as the dark table's (34), the name column
        /// 1.6 of a ratio column, notices 8 apart.
        static let matrixRowHeight: CGFloat = 34
        static let matrixNameShare: CGFloat = 1.6
        static let noticesGap: CGFloat = 8
        static let surfaceHeight: CGFloat = 56
        static let surfaceRadius: CGFloat = 10
        static let surfaceLineGap: CGFloat = 6
        /// Screen 38's rules card: radius 16, rows 12 / 14 inside with a hairline between, label and switch 16
        /// apart, the two lines 2 apart.
        static let rulesRadius: CGFloat = 16
        static let rulePadding = EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        static let ruleGap: CGFloat = 16
        static let ruleLineGap: CGFloat = 2
        /// New token (screen 67): the dialog 560 wide, radius 24, 24 inside, parts 18 apart; name and kind 10 apart;
        /// the name field 42 high, radius 12, 12 inside, its focus ring 1.5; step pickers 11 swatches 28 high, radius
        /// 6, 4 apart, the chosen one outlined 2 at 2 out; the note radius 12, 12 / 14 inside, icon 15, 10 apart.
        static let dialogWidth: CGFloat = 560
        static let dialogRadius: CGFloat = 24
        static let dialogPadding: CGFloat = 24
        static let dialogGap: CGFloat = 18
        static let nameKindGap: CGFloat = 10
        /// Audit 3, D65: the name field matches the Kind well beside it (34 segments, 3 above and below), so both share
        /// their top and bottom edges; the canvas's 42 counted the well's border outside its padding (D8).
        static let nameHeight: CGFloat = KMetrics.Segmented.field + 2 * KMetrics.Segmented.wellPadding
        static let nameRadius: CGFloat = 12
        static let namePaddingX: CGFloat = 12
        static let focusRing: CGFloat = 1.5
        static let pickHeight: CGFloat = 28
        static let pickRadius: CGFloat = 6
        /// The ramp switch's chevron by "Light · fuji.600" (E61), the role cards' 13.
        static let pickChevron: CGFloat = 13
        static let pickOutline: CGFloat = 2
        static let pickOutlineOffset: CGFloat = 2
        /// The drawn 4 of clear space between the chosen swatch's outline (2 at 2 out) and its neighbours (E63):
        /// 4 plus the outline's reach on one side.
        static let pickClear: CGFloat = 4
        static let pickGap: CGFloat = pickClear + pickOutlineOffset + pickOutline
        static let noteRadius: CGFloat = 12
        static let notePadding = EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)
        static let noteIcon: CGFloat = 15
        static let noteGap: CGFloat = 10
    }

    /// Your library (screens 23, 36, 59, 60, 61) and Recently deleted (no screen; built like 23).
    enum YourLibrary {
        /// Audit 2, I88: the ring round a project header a drag is over: radius 8, 4 outside the row.
        static let sectionDropRadius: CGFloat = 8
        static let sectionDropOutset: CGFloat = 4
        /// 22 between the header and the sections and between sections; the title (28/600) and the count (14) 12
        /// apart on the baseline; the search field, sort and New project 8 apart.
        static let mainGap: CGFloat = 22
        static let titleGap: CGFloat = 12
        static let toolsGap: CGFloat = 8
        /// A section: the 16 px folder icon, the name (16/600) and the count (13) 10 apart; 12 down to the grid.
        static let sectionGap: CGFloat = 12
        static let sectionHeaderGap: CGFloat = 10
        static let sectionIcon: CGFloat = 16
        static let newProjectIcon: CGFloat = 16
        /// Grid: four columns 12 apart. Cards radius 18, padding 10, 10 between strip and label; the strip 64 high
        /// (drawn radius 10; the inner radius rule gives 8); the label 4 in at the sides, 2 above the bottom, the name
        /// and the age 2 apart, 8 to the badge; a 2 px outline inside the selected card.
        static let columns = 4
        static let gridGap: CGFloat = 12
        static let cardRadius: CGFloat = 18
        static let cardPadding: CGFloat = 10
        static let cardGap: CGFloat = 10
        static let stripHeight: CGFloat = 64
        static let labelPaddingX: CGFloat = 4
        static let labelPaddingBottom: CGFloat = 2
        static let labelLineGap: CGFloat = 2
        static let labelGap: CGFloat = 8
        static let selectedOutline: CGFloat = 2
        /// The Exported badge: 11 px, 3 x 8, a pill in the well with a line stroke.
        static let badgePaddingX: CGFloat = 8
        static let badgePaddingY: CGFloat = 3
        /// Screen 61: the rename field over the name, 26 high, 8 in, radius 8, a 1.5 ring in glow.to, pulled out by
        /// 3 above and below and 8 on the left so the name does not move; the caret 1.5 x 16.
        static let renameHeight: CGFloat = 26
        static let renamePaddingX: CGFloat = 8
        static let renameRadius: CGFloat = 8
        static let renameRing: CGFloat = 1.5
        static let renameOutsetY: CGFloat = 3
        static let renameOutsetX: CGFloat = 8
        /// Audit 3, D22: the caret's width, the room a hugging field keeps after the name.
        static let renameCaret: CGFloat = 1.5
        /// The hint pill: 40 above the bottom, 8 x 14, 10 between parts, keycaps 2 x 6 radius 6.
        static let hintPaddingX: CGFloat = 14
        static let hintPaddingY: CGFloat = 8
        static let hintGap: CGFloat = 10
        /// Screen 60: 460 wide, radius 24, padding 24, 16 between parts; the strip 64 x 40 radius 10, 14 from the
        /// title; title and line 4 apart; buttons 40 high, 16 in, 8 apart.
        static let dialogWidth: CGFloat = 460
        static let dialogRadius: CGFloat = 24
        static let dialogPadding: CGFloat = 24
        static let dialogGap: CGFloat = 16
        static let dialogStripWidth: CGFloat = 64
        static let dialogStripHeight: CGFloat = 40
        static let dialogStripRadius: CGFloat = 10
        static let dialogStripGap: CGFloat = 14
        static let dialogTitleGap: CGFloat = 4
        static let dialogButtonGap: CGFloat = 8
        static let dialogIcon: CGFloat = 16
        /// Screen 36: five dashed slots 92 x 150, radius 18, 10 apart, a 1.5 dash, the number 12 above the bottom;
        /// 28 between the blocks; the title (22/600) and text (14, line 1.5, at most 460 wide) 8 apart; the three
        /// ways 820 wide in all, 12 apart, each a card (radius 18, padding 16, 14 between parts) with a 40 disc in
        /// the glow ring, an 18 px icon, the name and line 3 apart, and the keycap.
        static let emptySlotWidth: CGFloat = 92
        static let emptySlotHeight: CGFloat = 150
        static let emptySlotRadius: CGFloat = 18
        static let emptySlotGap: CGFloat = 10
        static let emptySlotDash: CGFloat = 1.5
        /// CSS draws a 1.5 px dashed border with dashes and gaps three times its width.
        static let emptySlotDashLength: CGFloat = 4.5
        static let emptySlotNumberBottom: CGFloat = 12
        static let emptyGap: CGFloat = 28
        static let emptyTextGap: CGFloat = 8
        static let emptyTextWidth: CGFloat = 460
        static let emptyWaysWidth: CGFloat = 820
        static let emptyWayGap: CGFloat = 12
        static let emptyWayRadius: CGFloat = 18
        static let emptyWayPadding: CGFloat = 16
        static let emptyWayInnerGap: CGFloat = 14
        static let emptyWayDisc: CGFloat = 40
        static let emptyWayIcon: CGFloat = 18
        static let emptyWayLineGap: CGFloat = 3
        static let emptySlotCount = 5
    }

    /// Settings (screens 25, 30, 31, 32): 680 wide, padding 16 top, 20 at the sides and bottom, 16 between parts.
    /// Traffic lights 20 from the left, centred on the 13 px title (16 + 8 from the top).
    enum Settings {
        static let width: CGFloat = 680
        static let paddingTop: CGFloat = 16
        static let paddingX: CGFloat = 20
        static let paddingBottom: CGFloat = 20
        /// Settings: tips reset feedback. How long "Tips will show again." stands in for the button.
        static let tipsShownSeconds: Double = 3
        static let gap: CGFloat = 16
        static let titleRowHeight: CGFloat = 16
        static let lightsLeading: CGFloat = 20
        /// Tabs: 78 wide, 8 above and below, radius 12, 4 apart; icon 20, 4 above the label.
        static let tabWidth: CGFloat = 78
        static let tabPaddingY: CGFloat = 8
        static let tabRadius: CGFloat = 12
        static let tabGap: CGFloat = 4
        static let tabIcon: CGFloat = 20
        static let tabLabelGap: CGFloat = 4
        /// Cards radius 16; rows 14 x 16, 24 between text and control, title and note 3 apart.
        static let cardRadius: CGFloat = 16
        static let rowPaddingY: CGFloat = 14
        static let rowPaddingX: CGFloat = 16
        static let rowGap: CGFloat = 24
        static let rowTextGap: CGFloat = 3
        /// Value fields: 32 high, 12 left and 10 right, radius 10, 8 to the chevron (13); path field and button 6 apart.
        static let fieldHeight: CGFloat = 32
        static let fieldLeading: CGFloat = 12
        static let fieldTrailing: CGFloat = 10
        static let fieldRadius: CGFloat = 10
        static let fieldGap: CGFloat = 8
        static let fieldChevron: CGFloat = 13
        static let fieldButtonGap: CGFloat = 6
        /// The topic engine's dot: 6, 8 from its label.
        static let statusDot: CGFloat = 6
        static let statusGap: CGFloat = 8
        /// Updates: the version card padding 16, 14 between symbol (36), text and button; lines 4 apart.
        static let versionPadding: CGFloat = 16
        static let versionGap: CGFloat = 14
        static let versionSymbol: CGFloat = 36
        static let versionLineGap: CGFloat = 4
    }

    /// The update pill and sheet (screen 33; build plan I1).
    enum Update {
        /// The pill: 22 high, 7 left and 8 right, the glow border; a 6 px dot 6 from the text.
        static let pillHeight: CGFloat = 22
        static let pillLeading: CGFloat = 7
        static let pillTrailing: CGFloat = 8
        static let pillDot: CGFloat = 6
        static let pillGap: CGFloat = 6
        /// The sheet: 540 wide, radius 24, padding 24, parts 18 apart; 24 from the window's edges at least.
        static let width: CGFloat = 540
        static let radius: CGFloat = 24
        static let padding: CGFloat = 24
        static let gap: CGFloat = 18
        static let margin: CGFloat = 24
        /// The header: the symbol 40, 14 to the text; title and subline 4 apart.
        static let symbol: CGFloat = 40
        static let headerGap: CGFloat = 14
        static let headerLineGap: CGFloat = 4
        /// The notes card: radius 16, padding 4 x 16; rows 10 high padding, title 84 wide and 12 from its detail.
        static let notesRadius: CGFloat = 16
        static let notesPaddingY: CGFloat = 4
        static let notesPaddingX: CGFloat = 16
        static let noteRowPaddingY: CGFloat = 10
        static let noteTitleWidth: CGFloat = 84
        static let noteGap: CGFloat = 12
        /// The note well: 12 x 14, radius 12, icon 16 and 10 to the text.
        static let wellPaddingY: CGFloat = 12
        static let wellPaddingX: CGFloat = 14
        static let wellRadius: CGFloat = 12
        static let wellIcon: CGFloat = 16
        static let wellGap: CGFloat = 10
        /// The buttons, 8 apart.
        static let buttonGap: CGFloat = 8
    }

    /// About (screen 70): 380 wide, padding 16 top and 24 elsewhere, 14 between parts, centred; traffic lights 24
    /// from the left, centred on their 12 px row.
    enum About {
        static let width: CGFloat = 380
        static let paddingTop: CGFloat = 16
        static let padding: CGFloat = 24
        static let gap: CGFloat = 14
        static let lightsRowHeight: CGFloat = 12
        /// The icon: 96 square, radius 22, the symbol 67 inside.
        static let icon: CGFloat = 96
        static let iconRadius: CGFloat = 22
        static let symbol: CGFloat = 67
        static let nameGap: CGFloat = 4
        static let taglineWidth: CGFloat = 280
        /// Links: two columns 6 apart, 34 high, 12 at the sides, radius 10, icon 15 and 8 to the label.
        static let linkGap: CGFloat = 6
        static let linkHeight: CGFloat = 34
        static let linkPaddingX: CGFloat = 12
        static let linkRadius: CGFloat = 10
        static let linkIcon: CGFloat = 15
        static let linkIconGap: CGFloat = 8
        /// Built with: radius 14, 12 x 14, lines 6 apart.
        static let creditsRadius: CGFloat = 14
        static let creditsPaddingY: CGFloat = 12
        static let creditsPaddingX: CGFloat = 14
        static let creditsGap: CGFloat = 6
    }

    /// The command palette (screen 24): over the dialog scrim, 120 from the top; 640 wide, radius 24, padding 10,
    /// rows 2 apart.
    enum CommandPalette {
        static let top: CGFloat = 120
        static let width: CGFloat = 640
        static let radius: CGFloat = 24
        static let padding: CGFloat = 10
        static let gap: CGFloat = 2
        /// The field: 52 high, 14 at the sides, radius 16, 4 above the list, icon 18, 12 between.
        static let fieldHeight: CGFloat = 52
        static let fieldPaddingX: CGFloat = 14
        static let fieldRadius: CGFloat = 16
        static let fieldBottom: CGFloat = 4
        static let fieldGap: CGFloat = 12
        static let icon: CGFloat = 18
        /// A group heading: 10 above, 12 at the sides, 4 below.
        static let headingTop: CGFloat = 10
        static let headingX: CGFloat = 12
        static let headingBottom: CGFloat = 4
        /// A row: 44 high, 12 at the sides, radius 12, 12 between; the detail 10 after the title.
        static let rowHeight: CGFloat = 44
        static let rowPaddingX: CGFloat = 12
        static let rowRadius: CGFloat = 12
        static let rowGap: CGFloat = 12
        static let detailGap: CGFloat = 10
        /// A palette's strip: 28 x 16, radius 4.
        static let stripWidth: CGFloat = 28
        static let stripHeight: CGFloat = 16
        static let stripRadius: CGFloat = 4
        /// The footer: 16 between, padded as a heading.
        static let footerGap: CGFloat = 16
    }

    /// The keyboard shortcuts sheet (screen 37): centred on the scrim, 1240 wide (or the window less a margin),
    /// radius 24, padding 24 28 26, 22 between header and columns.
    enum ShortcutSheet {
        /// Screen 37 after phase K: 1360 wide with the Wallpapers column.
        static let width: CGFloat = 1360
        static let margin: CGFloat = 24
        static let radius: CGFloat = 24
        static let paddingTop: CGFloat = 24
        static let paddingX: CGFloat = 28
        static let paddingBottom: CGFloat = 26
        static let gap: CGFloat = 22
        /// Header: the subtitle 12 after the title; the find field 220 x 34, 12 at the sides, icon 14, 8 between;
        /// the close button 34 round with a 17 icon, 10 after the field.
        static let titleGap: CGFloat = 12
        static let findWidth: CGFloat = 220
        static let findHeight: CGFloat = 34
        static let findPaddingX: CGFloat = 12
        static let findIcon: CGFloat = 14
        static let findGap: CGFloat = 8
        static let close: CGFloat = 34
        static let closeIcon: CGFloat = 17
        static let headerGap: CGFloat = 10
        /// Five columns 24 apart (screen 37 after phase K); groups 22 apart; the group title 4 above its rows; rows 32 high, 4 apart, 12
        /// between label and keys.
        static let columnGap: CGFloat = 24
        static let groupGap: CGFloat = 22
        static let groupTitleBottom: CGFloat = 4
        static let rowGap: CGFloat = 4
        static let rowHeight: CGFloat = 32
        static let rowInnerGap: CGFloat = 12
        /// Key caps: 4 apart, at least 22 wide, 24 high, 7 at the sides, radius 7.
        static let capGap: CGFloat = 4
        static let capMinWidth: CGFloat = 22
        static let capHeight: CGFloat = 24
        static let capPaddingX: CGFloat = 7
        static let capRadius: CGFloat = 7
    }
}
