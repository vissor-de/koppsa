import CoreGraphics

extension KMetrics {
    /// Wallpapers (doc 10; screens 73 to 90).
    enum Wallpaper {
        // MARK: Home (85) and empty state (89)

        /// The main panel's column: 24 apart on home, 28 on the empty state.
        static let homeGap: CGFloat = 24
        static let emptyGap: CGFloat = 28
        /// Title 28 over the subtitle, 6 apart.
        static let titleGap: CGFloat = 6
        static let headerGap: CGFloat = 16
        /// The Last edited pill: 32 high, 12 at the sides, chevron 14, 8 apart.
        static let sortHeight: CGFloat = 32
        static let sortPaddingX: CGFloat = 12
        static let sortChevron: CGFloat = 14
        static let sortGap: CGFloat = 8
        /// The grid: three columns, 24 between rows and 16 between columns.
        static let columns = 3
        static let rowGap: CGFloat = 24
        static let columnGap: CGFloat = 16
        /// A card: thumbnail 156 high, radius 14, the text 10 below it; the selected one has a 2 px outline.
        static let cardThumbHeight: CGFloat = 156
        static let cardRadius: CGFloat = 14
        static let cardGap: CGFloat = 10
        static let cardTextGap: CGFloat = 4
        static let selectedOutline: CGFloat = 2
        /// Audit 3, D110 (screens 85, 89, 94): the selected card's outline sits 3 outside the picture.
        static let selectedOutlineOffset: CGFloat = 3
        /// Audit 3, D94 (screen 73): the selected form thumbnail's outline sits 2 outside it.
        static let formOutlineOffset: CGFloat = 2
        /// The keyboard ring stays outside the selected outline (K5a), 3 beyond its outer edge as before.
        static let focusRingGap: CGFloat = 3
        /// The outline drawn `offset` outside a shape: its stroke's centre line, inset negatively.
        static func outlineInset(_ offset: CGFloat) -> CGFloat { -(offset + selectedOutline / 2) }
        /// The keyboard ring round a thumbnail whose selected outline sits `offset` outside it.
        static func focusRingOffset(outside offset: CGFloat) -> CGFloat { offset + selectedOutline + focusRingGap }
        static let metaGap: CGFloat = 8
        /// The card's strip: 44 x 8, radius 3, swatches 2 apart.
        static let cardStripWidth: CGFloat = 44
        static let cardStripHeight: CGFloat = 8
        static let stripRadius: CGFloat = 3
        static let stripGap: CGFloat = 2
        /// New wallpaper: 1 px dashed border, plus 20, 8 apart.
        static let newIcon: CGFloat = 20
        static let newGap: CGFloat = 8
        static let dash: [CGFloat] = [4, 3]
        /// The empty state's cards: thumbnail 196 high, radius 16, text 12 below, lines 6 apart, 16 between cards.
        static let startThumbHeight: CGFloat = 196
        static let startRadius: CGFloat = 16
        static let startGap: CGFloat = 12
        static let startTextGap: CGFloat = 6
        static let startColumnGap: CGFloat = 16
        static let startStripHeight: CGFloat = 10
        /// Pick a palette: three 120 x 12 strips 6 apart, the icon 14 below them.
        static let pickStripWidth: CGFloat = 120
        static let pickStripHeight: CGFloat = 12
        static let pickStripGap: CGFloat = 6
        static let pickGap: CGFloat = 14
        /// "Or press ⌘N …": 10 apart.
        static let footerGap: CGFloat = 10

        // MARK: Inspectors (85, 89, 73)

        static let homeInspectorGap: CGFloat = 16
        static let emptyInspectorGap: CGFloat = 20
        static let editorInspectorGap: CGFloat = 12
        /// "Wallpaper" over the name, 3 apart.
        static let inspectorTitleGap: CGFloat = 3
        /// The menu button: 30 round, dots 15.
        static let menuButton: CGFloat = 30
        static let menuButtonGlyph: CGFloat = 15
        static let inspectorThumbHeight: CGFloat = 180
        static let rowsGap: CGFloat = 10
        static let buttonsGap: CGFloat = 8
        /// The empty state's feature rows: a 32 box, radius 10, icon 16, text 12 beside it, lines 3 apart.
        static let featureBox: CGFloat = 32
        static let featureRadius: CGFloat = 10
        static let featureIcon: CGFloat = 16
        static let featureGap: CGFloat = 12
        static let featureTextGap: CGFloat = 3

        // MARK: Editor (73, 87)

        static let editorGap: CGFloat = 16
        /// Header: title and the From pill 14 apart; Handles and the size 6 apart.
        static let headerLeftGap: CGFloat = 14
        static let headerRightGap: CGFloat = 6
        /// The From pill: 32 high, 8 before the strip, 10 after the chevron; strip 36 x 10.
        static let fromHeight: CGFloat = 32
        static let fromLeading: CGFloat = 8
        static let fromTrailing: CGFloat = 10
        static let fromGap: CGFloat = 8
        static let fromStripWidth: CGFloat = 36
        /// Audit 2, I45: in the compact header (87) the From pill is at most 180 wide, its name cut at the end.
        static let fromCompactMaxWidth: CGFloat = 180
        static let fromStripHeight: CGFloat = 10
        static let fromChevron: CGFloat = 14
        /// Handles: 32 high, 12 at the sides, hand 14, 6 apart.
        static let handlesHeight: CGFloat = 32
        static let handlesPaddingX: CGFloat = 12
        static let handlesIcon: CGFloat = 14
        static let handlesGap: CGFloat = 6
        /// K6 (92, 93): Describe it. The pill in the header as Handles (32 high, 12 at the sides, icon 14, 6 apart).
        /// The field row: 44 high, round, 14 before the sparkle (16) and 8 after the last item, 12 between items, the
        /// text 14 pt; its border the glow at 55%. The line under it 6 into the row gap, 16 in from the sides, 10
        /// between its parts, 12 pt; the check 14. Undo: 30 high, 12 at the sides, icon 14, 6 apart.
        static let describeHeight: CGFloat = 44
        static let describeLeading: CGFloat = 14
        static let describeTrailing: CGFloat = 8
        static let describeGap: CGFloat = 12
        static let describeIcon: CGFloat = 16
        static let describeBorderOpacity: Double = 0.55
        /// The understood words' dotted underline: text.primary at 45%.
        static let describeUnderlineOpacity: CGFloat = 0.45
        static let describeLineOverlap: CGFloat = 6
        static let describeLinePaddingX: CGFloat = 16
        static let describeLineGap: CGFloat = 10
        static let describeCheck: CGFloat = 14
        static let describeUndoHeight: CGFloat = 30
        static let describeUndoPaddingX: CGFloat = 12
        static let describeUndoGap: CGFloat = 6
        static let describeUndoIcon: CGFloat = 14
        /// The words are marked 150 ms after the last key.
        static let describeMarkDelay: Double = 0.15
        /// Describe it: never silent. A request still running at 30 s is cancelled and says so.
        static let describeTimeout: Double = 30
        /// The preview: radius 14.
        static let previewRadius: CGFloat = 14
        /// The form strip: 11 equal buttons 8 apart, thumbnail 42 high radius 9, label 7 below.
        static let formGap: CGFloat = 8
        /// Audit 3, D91 (screen 73): Export's sides, 18 (the other actions keep the button's 16).
        static let exportPaddingX: CGFloat = 18
        static let formThumbHeight: CGFloat = 42
        static let formRadius: CGFloat = 9
        static let formLabelGap: CGFloat = 7
        /// The action row: 12 between the groups, 8 inside them; icons 16.
        static let actionGroupGap: CGFloat = 12
        static let actionGap: CGFloat = 8
        static let actionIcon: CGFloat = 16

        // MARK: Editor inspector (73)

        /// A section: its header and controls 8 apart.
        static let sectionGap: CGFloat = 8
        /// "Form" over the name over the description, 3 apart.
        static let formHeaderGap: CGFloat = 3
        /// A label before an inline control: 72 wide, 12 before the control.
        static let inlineLabelWidth: CGFloat = 72
        static let inlineGap: CGFloat = 12
        /// The compact ruler: 24 high, radius 9, 31 ticks (long 10 every 10, middle 7 every 5, the rest 4) from 4
        /// below the top, 10 at the sides; the needle 2 wide, 3 from the top and bottom; the label 5 above.
        static let rulerHeight: CGFloat = 24
        static let rulerRadius: CGFloat = 9
        static let rulerTicks = 31
        static let rulerTickLong: CGFloat = 10
        static let rulerTickMid: CGFloat = 7
        static let rulerTickShort: CGFloat = 4
        static let rulerPaddingTop: CGFloat = 4
        static let rulerPaddingX: CGFloat = 10
        static let rulerNeedleInset: CGFloat = 3
        static let rulerHeaderGap: CGFloat = 5
        /// The folded Tones row: 30 high, 2 at the sides; minis 12, radius 4, 8 apart; chevron 14.
        static let tonesRowHeight: CGFloat = 30
        static let tonesRowPaddingX: CGFloat = 2
        static let toneMini: CGFloat = 12
        static let toneMiniRadius: CGFloat = 4
        static let toneMiniGap: CGFloat = 8
        static let tonesChevron: CGFloat = 14
        /// Audit 2, I72: a value menu's chevron (Ground, Direction, Repeat) and its row hover's radius.
        static let valueMenuChevron: CGFloat = 12
        static let valueMenuRadius: CGFloat = 6
        /// The unfolded Tones list (doc 10 3.5): a row per tone, its swatch 16 radius 5, 8 apart.
        static let toneRowGap: CGFloat = 10
        static let toneSwatch: CGFloat = 16
        static let toneSwatchRadius: CGFloat = 5
        static let toneRowInnerGap: CGFloat = 8
        /// Seed: the dice button, 24 round with a 15 px glyph (the steppers' buttons).
        static let diceButton: CGFloat = 24

        // MARK: Palette menu (90)

        static let menuWidth: CGFloat = 340
        static let menuPadding: CGFloat = 6
        static let menuRadius: CGFloat = 16
        /// The search field: 34 high, 4 4 2 margins, 10 at the sides, radius 10, glass 14, 8 apart.
        static let searchHeight: CGFloat = 34
        static let searchMarginX: CGFloat = 4
        static let searchMarginTop: CGFloat = 4
        static let searchMarginBottom: CGFloat = 2
        static let searchPaddingX: CGFloat = 10
        static let searchRadius: CGFloat = 10
        static let searchIcon: CGFloat = 14
        static let searchGap: CGFloat = 8
        /// Group headers: 10 above, 4 below, 34 from the left (past the check column).
        static let groupTop: CGFloat = 10
        static let groupBottom: CGFloat = 4
        static let groupLeading: CGFloat = 34
        static let groupTrailing: CGFloat = 10
        /// Rows: 36 high, radius 9, 10 at the sides; the check 14, the strip 40 x 10, 10 apart.
        static let rowHeight: CGFloat = 36
        static let rowRadius: CGFloat = 9
        static let rowPaddingX: CGFloat = 10
        static let menuRowGap: CGFloat = 10
        static let rowCheck: CGFloat = 14
        static let rowStripWidth: CGFloat = 40
        static let rowStripHeight: CGFloat = 10
        /// Dividers: 6 above and below, 4 in from the sides.
        static let dividerMarginY: CGFloat = 6
        static let dividerMarginX: CGFloat = 4
        /// The note: 8 above, 6 below, 10 right, 34 left.
        static let noteTop: CGFloat = 8
        static let noteBottom: CGFloat = 6
        /// The searchable lists: at most this tall before they scroll.
        static let listMaxHeight: CGFloat = 360
        /// The palette menu between its search field and its note: one height for every page and search. Audit 3,
        /// D114 (screen 90): the whole main page without scrolling, three groups, eight rows and three dividers.
        static let paletteMenuBodyHeight: CGFloat = 3 * (groupTop + KType.footnote.lineHeightPoints + groupBottom)
            + 8 * rowHeight + 3 * (2 * dividerMarginY + KMetrics.Stroke.hairline)
        /// The menu outside its body: the search with its margins, the note and the padding (460 for a 360 body).
        static let paletteMenuChrome: CGFloat = 100
        /// The palette note (95): icon 16, 10 apart, the two lines 3 apart, Change 28 high.
        static let noteCardIcon: CGFloat = 16
        static let noteCardGap: CGFloat = 10
        static let noteCardLineGap: CGFloat = 3
        static let noteCardButtonHeight: CGFloat = 28
        /// The wallpaper menu (94): 248 wide, rows 34 high with a 15 pt icon, the divider 4 in on every side; it opens
        /// under its … button (`WallpaperPopoverPlacement.menu`).
        static let wallpaperMenuWidth: CGFloat = 248
        static let wallpaperMenuRowHeight: CGFloat = 34
        static let wallpaperMenuIcon: CGFloat = 15
        static let wallpaperMenuDividerMargin: CGFloat = 4
        /// Your library shows its two most recent palettes before All palettes….
        static let yourLibraryRows = 2
        /// Recent shows this many.
        static let recentRows = 2

        // MARK: Handles (K3b; screen 73)

        /// The overlay reaches 12 past the preview, so edge points show whole.
        static let handleBleed: CGFloat = 12
        /// A point: radius 7, ring 2; selected radius 10, ring 2.5, halo in its tone at +6 (1 px, 80%).
        static let handleRadius: CGFloat = 7
        static let handleRing: CGFloat = 2
        static let handleSelectedRadius: CGFloat = 10
        static let handleSelectedRing: CGFloat = 2.5
        static let handleHalo: CGFloat = 6
        static let handleHaloWidth: CGFloat = 1
        static let handleHaloOpacity: Double = 0.8
        /// Grid lines 1 px; the spread ring 1 px dashed 3 on 5, its knob radius 5.
        static let guideWidth: CGFloat = 1
        static let guideDash: [CGFloat] = [3, 5]
        static let spreadKnob: CGFloat = 5
        /// The spread ring's radius per unit of spread, as a share of the preview's long side (1.35 draws 118 on 727).
        static let spreadRingPerUnit: CGFloat = 0.12
        /// The tangent line 1.25; its knobs radius 4.5 with a 1.5 ring.
        static let tangentLine: CGFloat = 1.25
        static let tangentKnob: CGFloat = 4.5
        static let tangentKnobRing: CGFloat = 1.5
        /// Clicks land within this many points of a handle; ⌥-click within this of a grid line.
        static let hitSlop: CGFloat = 6
        static let lineHit: CGFloat = 5
        /// ⇧-drag snaps within 8 pt, to 15° steps.
        static let snapDistance: CGFloat = 8
        static let snapAngle: Double = 15
        /// Arrow keys nudge 1 pt, ⇧ 10.
        static let nudge: CGFloat = 1
        static let nudgeLarge: CGFloat = 10
        /// K5a: a handle's VoiceOver frame, the handle's 14 plus its ring and some room.
        static let axElement: CGFloat = 24
        /// K5a: the focus ring round a focused form thumbnail, home card or the stops bar, outside its outline.
        static let focusRingOffset: CGFloat = 4

        // MARK: Form handles (K4; screens 74 to 78)

        /// Linear's and Conic's stop chips: radius 7, selected 9 (ring 2.5, halo at +6).
        static let stopHandleRadius: CGFloat = 7
        static let stopHandleSelectedRadius: CGFloat = 9
        /// Radial's and Conic's centre: a light dot, radius 6 with a 2 ring.
        static let centreHandleRadius: CGFloat = 6
        /// Radial's focal point: radius 7, in the first stop's tone; selected, a 2.5 ring and a light halo at 13.
        static let focalHandleRadius: CGFloat = 7
        static let focalHalo: CGFloat = 13
        /// Aurora's shape centres: radius 6, selected 9.
        static let shapeHandleRadius: CGFloat = 6
        static let shapeHandleSelectedRadius: CGFloat = 9
        /// Bands' wave nodes: radius 6, the active one 8.
        static let nodeHandleRadius: CGFloat = 6
        static let nodeHandleSelectedRadius: CGFloat = 8
        /// Linear's line and Conic's start line: 1.25.
        static let axisLine: CGFloat = 1.25
        /// Conic's circle guide: 0.2 of the preview's long side (visual only); its start line reaches 40 past it.
        static let conicGuidePerLong: CGFloat = 0.2
        static let conicStartReach: CGFloat = 40
        /// Scroll steps: Radial's radius, Aurora's size and softness, Bands' wave height and edge.
        static let radiusScrollStep = 0.01
        static let shapeSizeScrollStep = 0.01
        static let softnessScrollStep = 0.02
        static let waveHeightScrollStep = 0.005
        /// Audit 3, D103 (screen 83): Clear pushes, 30 high.
        static let clearPushesHeight: CGFloat = 30
        /// Values in "pt" are reference points: working units at 1440 wide, as Composition's Radius and Finish's
        /// blur measure them.
        static let referencePoints = 1440.0

        // MARK: Form handles (K4a; screens 74, 79 to 83)

        /// Linear's and Stripes' end knobs sit this far past the line's ends.
        static let lineKnobReach: CGFloat = 14
        /// Rings: width per scroll step (working units, 7.2 pt); Stripes: width per step (a share), softness (pt).
        static let ringWidthScrollStep = 0.005
        static let stripeWidthScrollStep = 0.05
        static let stripeSoftnessScrollStep = 0.5
        /// Tiles: the selection's outline outside the tiles, a range's corner radius (81), the chip above it.
        static let tileOutlineOutset: CGFloat = 3
        static let tileRangeRadius: CGFloat = 9
        static let tileChipAbove: CGFloat = 40
        /// Flow's push brush (83): size 6 to 240 pt (at 1440), strength 0.05 to 1; a stroke point every 4 preview
        /// points; the circle 1 pt, its centre ring 3; pushes and the trail 1.5.
        static let brushSizeRange = 6.0...240.0
        static let brushStrengthRange = 0.05...1.0
        static let brushSizeDefault = 92.0
        static let brushStrengthDefault = 0.55
        static let brushSizeScrollStep = 2.0
        static let brushStrengthScrollStep = 0.02
        static let brushPointSpacing: CGFloat = 4
        static let brushLine: CGFloat = 1
        static let brushCentre: CGFloat = 3
        static let pushLine: CGFloat = 1.5
        /// The brush chip's distance past the circle (83: 10 after an 8 inset).
        static let brushChipGap: CGFloat = 2
        /// The Selection card's Width rulers: a ring 7 to 1440 pt, a stripe's share 1% to 90%.
        static let ringWidthRange = 0.005...1.0
        static let stripeShareRange = 0.01...0.9

        // MARK: Label chip (73)

        static let chipHeight: CGFloat = 28
        static let chipLeading: CGFloat = 6
        static let chipTrailing: CGFloat = 10
        static let chipGap: CGFloat = 8
        static let chipDot: CGFloat = 16
        static let chipDotRing: CGFloat = 1.5
        /// Placed 22 right of and 43 above the element (73 draws it at +22, -43.5), kept inside the preview.
        static let chipOffsetX: CGFloat = 22
        static let chipOffsetY: CGFloat = -43.5
        static let chipInset: CGFloat = 8

        // MARK: Selection card (73, 74)

        static let selectionPadding: CGFloat = 12
        static let selectionRadius: CGFloat = 16
        static let selectionGap: CGFloat = 8
        /// The tone chip: 38 high, 8 left, 12 right, radius 12, swatch 22 radius 7, 10 apart, chevron 14.
        static let toneChipHeight: CGFloat = 38
        static let toneChipLeading: CGFloat = 8
        static let toneChipTrailing: CGFloat = 12
        static let toneChipRadius: CGFloat = 12
        static let toneChipSwatch: CGFloat = 22
        static let toneChipSwatchRadius: CGFloat = 7
        static let toneChipGap: CGFloat = 10
        static let toneChipChevron: CGFloat = 14

        // MARK: Tone picker (84)

        static let pickerWidth: CGFloat = 300
        /// The popovers' natural heights, as measured from their content (screen 84's Palette tab, 86, the … menu,
        /// 90): only a fallback when a measurement comes back empty.
        static let pickerDesignHeight: CGFloat = 586
        static let outputMenuDesignHeight: CGFloat = 506
        static let wallpaperMenuDesignHeight: CGFloat = 225
        static let paletteMenuDesignHeight: CGFloat = paletteMenuBodyHeight + paletteMenuChrome
        /// The Custom tab: the swatch 56 high, the field radius 9 and 10 in, the loupe icon 14.
        static let customSwatchHeight: CGFloat = 56
        static let customFieldRadius: CGFloat = 9
        static let customFieldPaddingX: CGFloat = 10
        static let customLoupeIcon: CGFloat = 14
        /// A tone slot's mark at a chip's or handle's top right: a 4 pt square for a custom colour, a 4 pt dot for an
        /// adjusted palette tone, ringed 1 pt.
        static let toneMark: CGFloat = 4
        static let toneMarkRing: CGFloat = 1
        static let pickerPadding: CGFloat = 16
        static let pickerRadius: CGFloat = 18
        static let pickerGap: CGFloat = 14
        /// Swatches 40 radius 12, 4 apart, the name and number 6 below; the current one ringed 2 at 2 out.
        static let pickerSwatch: CGFloat = 40
        static let pickerSwatchRadius: CGFloat = 12
        static let pickerSwatchGap: CGFloat = 4
        static let pickerSwatchLabelGap: CGFloat = 6
        static let pickerRing: CGFloat = 2
        static let pickerRingOffset: CGFloat = 2
        /// Mix with: the toggle 10 from the label; the tone menu pill 28 high, 6 left, 10 right, swatch 16 radius 5.
        static let pickerMixGap: CGFloat = 10
        static let pickerMenuHeight: CGFloat = 28
        static let pickerMenuLeading: CGFloat = 6
        static let pickerMenuTrailing: CGFloat = 10
        static let pickerMenuGap: CGFloat = 6
        static let pickerMenuSwatch: CGFloat = 16
        static let pickerMenuSwatchRadius: CGFloat = 5
        static let pickerMenuChevron: CGFloat = 12
        /// It opens to the left of the element, 40 above it (84), and stays inside the window.
        static let pickerOffsetY: CGFloat = -40
        static let pickerGapToElement: CGFloat = 24

        // MARK: Stops bar (74 to 83)

        /// "Stops" 38 wide, 12 to the bar, the bar 40 high: the strip 14 (radius 7) 4 down, chips 16 (20 selected,
        /// ringed 2 at 2 out) centred 28 down, midpoint diamonds 8 (1.5 ring), the buttons 28.
        static let stopsLabelWidth: CGFloat = 38
        static let stopsGap: CGFloat = 12
        static let stopsHeight: CGFloat = 40
        static let stopsStripTop: CGFloat = 4
        static let stopsStripHeight: CGFloat = 14
        static let stopsChip: CGFloat = 16
        static let stopsChipSelected: CGFloat = 20
        static let stopsChipRing: CGFloat = 2
        static let stopsChipCentre: CGFloat = 28
        static let stopsDiamond: CGFloat = 8
        static let stopsDiamondRing: CGFloat = 1.5
        static let stopsButton: CGFloat = 28
        static let stopsButtonGap: CGFloat = 8
        /// A chip dragged this far above or below the bar is removed.
        static let stopsTearOff: CGFloat = 36
        /// ⌥← ⌥→ move a stop 1%.
        static let stopsNudge: Double = 0.01

        // MARK: Output (K4b; screens 86 and 91)

        /// The output menu (86): 320 wide, under its size pill (`WallpaperPopoverPlacement.menu`); rows 32 high
        /// (radius 8), the check 14, the group titles 8 10 4 34.
        static let outputMenuWidth: CGFloat = 320
        static let outputRowHeight: CGFloat = 32
        static let outputRowRadius: CGFloat = 8
        static let outputRowCheck: CGFloat = 14
        static let outputFieldWidth: CGFloat = 64
        /// The size button (91): 32 high, 12 before and 10 after, 8 between.
        static let outputButtonHeight: CGFloat = 32
        static let outputButtonLeading: CGFloat = 12
        static let outputButtonTrailing: CGFloat = 10
        static let outputButtonGap: CGFloat = 8
        /// Audit 3, D108 (screen 91): 14.
        static let outputChevron: CGFloat = 14
        /// Portrait (91): the working square at 32% around the output's crop; the crop outlined 2 (radius 13); the
        /// other sizes' frames 1 at 75%, radius 10, dashed 4 4 and 1.5 4 by turns; the chip 24 high, 9 and 10 in.
        static let cropDimOpacity: Double = 0.32
        static let cropOutline: CGFloat = 2
        static let cropOutlineRadius: CGFloat = 13
        static let cropFrameRadius: CGFloat = 10
        static let cropFrameWidth: CGFloat = 1
        static let cropDashes: [[CGFloat]] = [[4, 4], [1.5, 4]]
        static let cropChipHeight: CGFloat = 24
        static let cropChipPaddingX: CGFloat = 9
        static let cropChipGap: CGFloat = 6
        static let cropChipInsetX: CGFloat = 9
        static let cropChipInsetY: CGFloat = 9
        /// The legend (91): 236 wide, 32 from the preview, rows 12 apart; the sample 18 by 12 (radius 3, 2 ring) or
        /// a dashed line 1.5.
        static let legendWidth: CGFloat = 236
        static let legendGap: CGFloat = 32
        static let legendRowGap: CGFloat = 12
        static let legendSampleWidth: CGFloat = 18
        static let legendSampleHeight: CGFloat = 12
        static let legendSampleRadius: CGFloat = 3
        static let legendSampleRing: CGFloat = 2
        static let legendLine: CGFloat = 1.5
        static let legendItemGap: CGFloat = 10
        /// The Output card (91): padding 12, rows 10 apart.
        static let outputCardGap: CGFloat = 10
        /// The toast over the preview (86): 44 high, 18 above the bottom, 14 before and 8 after, 12 between; the
        /// button 30 high.
        static let toastHeight: CGFloat = 44
        static let toastBottom: CGFloat = 18
        static let toastLeading: CGFloat = 14
        static let toastTrailing: CGFloat = 8
        static let toastGap: CGFloat = 12
        static let toastIcon: CGFloat = 16
        /// Export and Set as desktop show their progress after this long (doc 10 5.2).
        static let progressDelay: Duration = .milliseconds(300)

        // MARK: Thumbnails

        /// Rendered at this many pixels per point (the screens are drawn @2x).
        static let renderScale: CGFloat = 2
    }
}
