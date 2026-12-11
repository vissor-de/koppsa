# Audit 3: design fidelity

Pass 3 of 6. The audit itself changed no app code; the fixes followed in four parts (see the pass 3 summary). Every canvas screen in design/app (01 to 95, 12b, 71b, 86b) and the Brand files in design/brand (Colour, Controls, Wheels, Logo, Icon) were read as HTML and CSS and compared with the SwiftUI code that draws them. Decisions recorded since the canvas was drawn (docs/audit/01-stability.md, docs/audit/02-interaction.md, docs/notes/interaction-audit.md, docs 06, 07, 08 and 10, and the commits they name) were checked before any difference was called an app bug. Line numbers are those of commit `237f396`.

Classes:
- App wrong: the code differs from the canvas with no decision behind it. The fix is given.
- Canvas outdated: the app follows a later decision; the canvas should be updated as described.
- Unclear: neither side is clearly right. Both values and a recommendation are given; "needs Visar" marks a visible design choice.

Visibility (high, medium, low) is how noticeable the difference is to someone using the app.

## Pass 3 summary

The audit (c00d628) found 116 differences. They were decided and fixed in four parts: 4fb1edf, d5435f7, 812840e and d06fec7, each with a follow-up commit recording it here.

| Class | Findings | Outcome |
|---|---|---|
| App wrong | 55 | 54 fixed, 1 partly fixed, 0 open |
| Canvas outdated | 61 | the app stays; the canvas changes as listed below |
| Unclear | 0 | all decided (16 needs-Visar in part 1, 9 more in part 2) |

- Partly fixed: D8. The stage switcher and keycaps pad by their padding plus the hairline; the segmented well keeps 3 inside its border, because the canvas’s taller well breaks the Harmony card height (I36), the minimum Iterate map card and the tone picker popover height. The New token row is levelled locally (D65).
- Open: none.
- Reclassified against a later decision by Visar: D20 (d48a41f), D27 (9c5ec58), D52 (doc 05 5.1b), D111 (ca67422).

### Final canvas list

Every "Canvas outdated" entry is here, with the screens and what the canvas must show; the finding id has the detail. D8 and D17 are App wrong findings that also change the canvas.

1. 04, 05, 07, 10, 14, 16, 18, 20, 23, 55, 59 to 61, 69: every selection outline (cards, swatches, Compare’s current column, Systemize’s chosen radio) in text.primary: #f4f4f5 dark, #18181b light, not #e4e4e7 (D1).
2. Sidebar and rail on every screen, 02 Start strips, 03 drop frame, 04 and 07 card strips, 23 Your library strips, 10 Image swatches, 11 Seed, 21 Export rows, 19 Systemize samples: nested radii by the rule inner = outer minus inset: sidebar and rail items 8, card and Start strips 8, the drop frame 6, Library and Your library card strips 8, Image tone swatches 8 with 4 under the label, Seed swatch 5 and strip 8, Export format rows 10, Systemize preview samples 6 (D2).
3. 02, 04, 07, 11, the toolbar strip from 13 on, and the Controls and Wheels boards: palette strips with 2 px between swatches and only the end swatches rounded (D3).
4. "Make a wallpaper" wherever doc 10 2 puts it: Topic actions (04, 55), Library inspector (07, 69), Your library card menu (59), Image door result (10), Seed cards (11), Harmony (12b, 39 to 43), and the wallpaper circle button beside Rename in Iterate’s inspector (13) (D4).
5. Curly apostrophes in "What’s missing" (13, 15, 26, 37, 71), "palette’s tones" (85) and "This Mac’s displays" (86) (D5).
6. 05, 12b, 13, 14, 39 to 43 and the Wheels board: no dark outlines on dots and handles: dial value dot, tone track dots, Explain marker and harmony wheel handles with a 1 px white 22% border (handle.border), colour map dots with a 1.5 px text.primary ring at 0.7, the dial knob edge in `line` #26272a (D6).
7. Flat swatches with no sheen on Image tone cards and inspector (10) and What’s missing suggestions (15); suggestion hex and L in the best-contrast palette tone, not white (D7).
8. Every screen with the sidebar, and the rail on 49 to 51: Wallpapers and Recently deleted rows with counts under Your library (D14).
9. Sidebar selection follows the page: the open palette’s Recent row on 13, the Topic row on 04 to 06, 54, 55 (D15).
10. 05 Explain marker: a 1 px handle.border edge (white 22%), no 2 px dark border; the app was fixed to match (D17).
11. 08 Library no results: the inspector column with its empty state (D19).
12. 29 Curator: "Mark ready" with ↵ alone (D25).
13. 10 Image door result: the photo fitted whole, not cropped; "New image" in the header (D30).
14. 11 Seed: "L 43.1 · C 0.190 · H 266" in place of the oklch() text; the field at rest with the card stroke (D33).
15. 39 to 43 Harmony: redraw on 12b’s layout (500 wheel, 536 card, 92 high result with hex labels) and drop the description lines under the picker (D37).
16. 13 Iterate: the dashed Add tone tile after the last card (D38).
17. 13 Iterate: dial names 15/400, 12 under the dial, dials larger than 88 where the card allows (D39).
18. 13 Iterate: colour map "warm" and "cool" outside the hue band (D40).
19. 14 Tone by tone: a ghost "Done esc" button after the hint (D42).
20. 49 Minimum Iterate: map card about 256 wide, dials 16 apart (D47).
21. 58 Copy menu: "Tone by tone" first, with a divider under it (D50).
22. 19, 47, 67 Systemize: the New token button after the tokens note; the Contrast matrix and Notices cards below the tokens (D51).
23. 20 Systemize failures: "Export notes it until you choose." (D57).
24. 67 New token: swatches 8 apart; "Light · fuji.600" and "Dark · fuji.300" with a 13 px chevron (D69).
25. 21, 48 Export: the Later switches at the disabled opacity (D71).
26. 21, 48, 63, 64, 65 Export: tabs and file names as built (koppsa-tokens.css, koppsa-theme.css, primitives.tokens.json, light.tokens.json, dark.tokens.json; one-file formats show up to three tabs) (D72).
27. 22 Overwrite check: one sentence per changed file and the closing question (D74).
28. 30, 31 Settings: Language well dimmed with its chevron; no chevron on the path wells (D79).
29. 25 Settings: Contrast standard with one "WCAG 2" segment and no APCA note (D80).
30. 31 Settings Export: drop Default preset, Token names and Comments in files (D81).
31. 32 Settings Updates: drop the Channel row (D82).
32. 33 Update available: no Skip this version toggle, the browser download sentence, no file size (D84).
33. 71 Menu bar: Palette > New token… and Make a wallpaper; File and View wallpaper items as on 71b (D85).
34. 79, 80 Wallpapers: Ellipse ratio and Angle as Composition rulers (D97); Selection cards with the controls doc 10 lists (D96).
35. 74 to 80 Wallpapers: a 12 px chevron after the Ground, Direction and Repeat values (D98).
36. 81 Tiles: Selection title "6 tiles" (D102).
37. 84 Tone picker: the Palette | Custom segmented control above the header and a Hue ruler between Chroma and Opacity (D113).
38. 85 Wallpapers home: "Last edited" as plain 12 px text.hint, no pill or chevron (D112).
39. 94 Wallpaper menu: "⌘⌫" beside Delete (D115).
40. Wheels board: stage switcher segments 14 at the sides with an 8 number gap, as screen 13 draws them (D116).
41. Controls board and 59: the context menus drawn as system menus (D9).
42. 84, 86, 86b, 91, 95: the 40 × 24 toggle (D13).
43. 01, 02, 04 to 06, 44, 50, 54, 55: Undo, Redo and History at 40% (D16).
44. 29: "Queue" in place of "Batch 07" (D26).
45. 27: the system colour loupe and the in-image Pick spot banner (D31).
46. 56: tags and Branch, Compare, What’s missing as on 13; 57 keeps its tags (D48).
47. 20: Ramps between the failure card and the tokens (D58).
48. 32: "Koppsa is up to date" (D83).
49. 72: window tabs without the palette strip (D87).
50. Logo board: drop "the About screen" from the wordmark’s places (D89).
51. 74 to 83: the handle-set values as rulers, Hide tiles as a toggle (D97).
52. 78 to 83: Bands, Rings and Stripes bars without diamonds or Distribute evenly, no Repeat on those forms (D101).
53. 87: the full inspector, scrolled (D104).
54. Canvas support styles: `box-sizing: border-box`, so a bordered element’s height is its outer size (D8).
55. 73, 88, 91: Export’s "⌘E" in primary.shortcut #8a8c92 (light #9a9ca1) (D12).
56. 12b: 17 px stepper glyphs and Open in Iterate at 16 at the sides (D36).
57. 19: Measured against chips with their ratio, "bg 6.13" (D54).
58. 20: a 14 px lock in text.hint beside the pinned token (D59).
59. 71b: Pick from screen enabled with I; disabled Palette items keep their keys, dimmed (D86).
60. 19: "Pin to neutral.600", the chosen step (D52).
61. Controls board: the segmented well 36 high, 3 between its border and the segments (D8).
62. 85: the inspector’s Open button without ↵, per Visar’s decision ca67422 (D111).
63. 69 and the Controls menus: the menu fill rgba(21,22,24,0.97), bg.panel at 0.97 (D20).
64. 09, 34: the drop zone’s dash in seed.swatch.ring #3a3c41 (D27).
65. 67 New token: the name field 40 high, level with the Kind well (34 high segments, 3 inside its border), both sharing their top and bottom edges (D65).

## Summary

| Class | Count |
|---|---|
| App wrong | 55 (54 fixed, 1 partly, 0 open) |
| Canvas outdated | 61 |
| Unclear | 0 |
| **Total** | **116** |

The colour tokens match the Colour board in dark and light. The type scale, the Tabler icon set and stroke widths, the shared controls (buttons, toggle, segmented, ruler, dial, track, stepper, toast, update pill), the window chrome (toolbar, sidebar 232, rail 64, inspector 320, outer margins 12) and nearly all copy match. Most "App wrong" findings are single sizes, weights or colours on one screen; the most visible are on Systemize dark (38), the new token dialog (67), the wallpaper editor's action row, and the app icon on macOS 14 and 15.

### Canvas updates

The final list is in the pass 3 summary at the top of this file.

### Decisions on the needs-Visar entries

All sixteen were decided as recommended (fixes part 1). D22 (rename field hugs its text), D52 (Pin names the step Koppsa moved to) and D53 (sample text on the Light and Dark cards) became App wrong; the other thirteen became Canvas outdated: D9, D13, D16, D26, D31, D48, D58, D83, D87, D89, D97, D101, D104.

The nine remaining Unclear entries were decided as recommended (fixes part 2): D8, D20 and D88 became App wrong; D12, D36, D54, D59, D86 and D116 became Canvas outdated.

Rule from part 3 on: when a canvas value contradicts a decision Visar made later (in the chat, the audit files or commits), the decision wins and the canvas is outdated.

## Across screens

### D1. Selection outlines are text.primary, the canvas draws #e4e4e7
- Class: Canvas outdated. Visibility: low.
- Where: App/DesignSystem/Colors.swift:217 `proposalSelectedToken = alias("proposal.selected", textPrimaryToken)` and :310 `systemizeRadioOnToken = alias(..., textPrimaryToken)`; used by Topic, Library, Your library, Image, Iterate, Compare, Apply role shuffle, Systemize failures.
- Canvas: `outline: 2px solid #e4e4e7` on screens 04, 05, 07, 10, 14, 16, 18, 23, 55, 59 to 61, 69; 20's chosen radio `border: 5px solid #e4e4e7`.
- App: #f4f4f5 dark, #18181b light.
- Canvas update: selection outlines in text.primary. Decision: Group 6 and E28 (docs/notes/interaction-audit.md:924, "it follows text.primary so it reaches 3:1 on every light ground").

### D2. Nested radii follow the rule, the canvas draws larger inner radii
- Class: Canvas outdated. Visibility: low.
- Where: `KMetrics.innerRadius` (Metrics.swift:141) used at Metrics.swift:370 (sidebar items), StartView.swift:223, TopicView.swift:297 and :516, ImageDrop.swift:182, LibraryView.swift:376, YourLibraryView.swift:353, ImageDoorView.swift:869, Metrics.swift:833 and :846 (Seed), Metrics.swift:1345 (Export rows), the Systemize `previewSampleRadius`.
- Canvas: sidebar items 12 and 10 in a 20 panel with 12 padding; card strips 10 in 18 cards with 10 padding; drop frame 14 inside 20 at 14; Image swatch 10 in a 16 card with 8 padding; Seed swatch 10, strip 12; Export rows 14 in an 18 card with 8 padding; Systemize sample 12 in an 18 card with 12 padding.
- App: 8, 8, 6, 8 (with 4 under the label, F70), 5 and 8, 10, 6.
- Canvas update: redraw with the rule. Decision: docs/06-screens-flows.md:492 and `KMetrics.innerRadius`; each departure is noted beside its metric.

### D3. Palette strips have 2 pt between swatches
- Class: Canvas outdated. Visibility: low.
- Where: App/DesignSystem/Controls/KSwatchStrip.swift:7 `static let gap = KMetrics.Space.x2`.
- Canvas: every strip `gap: 0px` (Start, Topic, Library, Seed, the toolbar strip, the Controls and Wheels boards).
- App: swatches 2 apart, outer corners on the end swatches only.
- Canvas update: 2 px between swatches. Decision: C58 and F68, "filled items never touch" (commit 7ce05ac).

### D4. "Make a wallpaper" entries
- Class: Canvas outdated. Visibility: medium.
- Where: TopicView.swift:380; LibraryInspector.swift:64-83, 142-144; YourLibraryView.swift:17-26 (menu item, and the stale "exactly the items drawn" comment at :6); ImageDoorView.swift:575; SeedDoorView.swift:146-150; HarmonyDoorView.swift:164 onward; ToneSelectedViews.swift:415-424 (the 30 pt wallpaper circle beside Rename).
- Canvas: none of these screens has it.
- App: a ghost "Make a wallpaper" button with the wallpaper icon after the primary action (Topic, Library inspector, Image, Seed, Harmony), a menu item after Export again (Your library), a circle button (Iterate inspector).
- Canvas update: add them as described. Decision: docs/10-wallpapers.md:25 (shortcuts from elsewhere) and K5a.

### D5. Curly apostrophes
- Class: Canvas outdated. Visibility: low.
- Where: IterateView.swift:342, MissingSplitViews.swift:21, Shortcuts.swift:383, KoppsaMenus.swift:56, WallpapersModel.swift:184, WallpaperOutputViews.swift:73.
- Canvas: "What's missing" (13, 15, 26, 37, 71), "its palette's tones" (85), "This Mac's displays" (86), with U+0027.
- App: U+2019 in each.
- Canvas update: use ’. Decision: the copy rule (I66, commit 9d5f524); 71b already uses it.

### D6. No dark outlines on dots and handles
- Class: Canvas outdated. Visibility: medium.
- Where: KDial.swift:269-276, KToneTrack.swift:287-291, KHarmonyWheel.swift:392-393, Metrics.swift:1538-1546 (colour map).
- Canvas: dial value dot `stroke="#0b0b0c" stroke-width="2"`, knob edge `stroke="#3a3c41"`; track dots `border: 2px solid #0b0b0c`; wheel handles `border: 3px solid #f4f4f5`; colour map dots `stroke="#0b0b0c" stroke-width="2"`.
- App: 1 px `handleBorder` (white 22%) on dial dots, track dots and wheel handles; the knob edge in `line` #26272a; colour map dots with a 1.5 px text.primary ring at 0.7.
- Canvas update: as the app. Decisions: F59, F60, F61 and C72 (commits 55702c3, c031979), D16 and commit 8cfc8a8, knob edge commit 876a95c.

### D7. Flat swatches
- Class: Canvas outdated. Visibility: medium.
- Where: ImageDoorView.swift:873, ImageInspector.swift:19, MissingSplitViews.swift:60-65, PaletteSession+Missing.swift:23-28.
- Canvas: `linear-gradient(180deg, rgba(255,255,255,0.1), rgba(255,255,255,0) 50%)` over Image tone cards (0.12 to 45% in the inspector) and the What’s missing swatch; suggestion text `#ffffff`.
- App: flat fills; suggestion hex and L in `model.ink`, the best-contrast palette tone.
- Canvas update: flat swatches, ink as built. Decisions: commit 876a95c ("flat swatches") and D80.

### D8. The canvas's borders sit outside its CSS sizes
- Class: App wrong (was Unclear). Visibility: low.
- Where: KSegmented.swift:89-97 (well), KStageSwitcher.swift:21-26, Icon.swift:117-120 (keycaps), ImageDrop.swift:207-210 (03 photo), Metrics.swift:349, :379, :425, :430, :509, :556, :573-574.
- Canvas: these are `div`, `span` or `a` elements with a 1 px border (2 px on the Explain marker, 3 px on 03's photo) and no `box-sizing`, so in a browser they render 2 to 6 px larger than their `height`: segmented well 38 (app 36), stage switcher 40 (38), keycap 2 px larger each way, sidebar views 42 (40), door ring 40 (38), door chips 22 (20), Topic chips 36 (34), empty ring 58 (56), Explain track 10 (8), marker 18 (14), 03 photo 186 × 130 (180 × 124 with the border inside). Buttons and fields use border-box and match.
- App: each metric is the outer size, and strokes are drawn inside it.
- Recommendation: treat the canvas heights as outer sizes and keep the app, except for the three wells where the border eats the drawn padding (segmented well, stage switcher, keycaps): there pad by the padding plus `KMetrics.Stroke.hairline`, so the segment sits 3 pt from the stroke as drawn. Add `box-sizing: border-box` to the canvas's support styles so later boards are unambiguous.
- Decided: treat the canvas heights as outer sizes and keep the app, except for the three wells where the border eats the drawn padding (segmented well, stage switcher, keycaps): pad those by the padding plus `KMetrics.Stroke.hairline`. Canvas: add `box-sizing: border-box` to the support styles.
- Partly fixed in d5435f7: the stage switcher and keycaps pad by their padding plus the hairline. The segmented well keeps 3: the canvas’s 2 pt taller well breaks the Harmony card’s 12b height (I36), the minimum Iterate map card header (D20, Group 11) and the tone picker popover’s one height, so those decisions stand. Canvas update: the segmented well 36 high, 3 between the border and the segments.

### D9. Context and overflow menus are native, the Controls board draws a custom menu
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: IterateView.swift:508, YourLibraryView.swift:247, CompareView.swift:91, SidebarView.swift:253 (all `.contextMenu`).
- Canvas: Controls "Menus": `padding: 6px; border-radius: 14px; background: rgba(28,29,32,0.96); border: 1px solid #3a3c41`, rows 30 high radius 8, highlight #2f3034, 15 px icons, "Remove tone" in #ff6369; screen 59 draws the same surface 240 wide.
- App: system NSMenu everywhere except Library's filter and the Wallpapers popovers.
- Recommendation: keep native menus (never clipped, system keyboard and VoiceOver behaviour; 02-interaction's surfaces note) and mark the Controls menu and 59 as "drawn by the system".
- Decided: keep native menus (never clipped, system keyboard and VoiceOver behaviour) and mark the Controls menu and screen 59 as drawn by the system.

### D10. Literal values in views that should be metrics
- Class: App wrong. Visibility: low.
- Where and fix: KGamutEdges.swift:45 `.opacity(0.9)` on a colour (the only colour opacity literal in App), to a named metric; KSurfaces.swift:131 and :134 `.frame(width: 1040, height: 440)` and `(1040, 480)` (the panel washes), into KMetrics.Panel; KHarmonyWheel.swift:298 the unnamed `0.9` factor, into KMetrics.HarmonyWheel; ImageDoorView.swift:777 `.padding(1)` on the lock badge, to `KMetrics.Stroke.hairline`.
- Fixed in d5435f7: KMetrics.Track.gamutEdgeOpacity, KMetrics.Panel wash sizes and positions, KMetrics.HarmonyWheel.centreWidthFraction, and the lock badge padded by the hairline.

### D11. Unused metrics and tokens still hold the canvas's old values
- Class: App wrong. Visibility: low (code only).
- Where: Metrics.swift:193 `Dial.dotStroke = 2` and the :194-195 comment ("1 px in the line colour"), :251 `Track.dotBorder = 2`, :276 `Wheel.handleBorder = 3`, Colors.swift:355 `dialKnobStrokeToken`; the Image sheen tokens and `Image.cardSheenEnd`, `largeSheenEnd`, `imageHeight`, `imageFocusY`; `KMetrics.Iterate.suggestionSheenEnd` (Metrics.swift:1075, comment at :1059) and `iterateSuggestionInkToken` (Colors.swift:288); `Topic.explainMarkerBorder` (Metrics.swift:576).
- App: none is read anywhere.
- Fix: delete them, so no one takes the old numbers for current ones.
- Fixed in d5435f7: also removed `Inspector.swatchSheenEnd` and the three colour accessors; comments corrected.

### D12. A primary button's shortcut colour
- Class: Canvas outdated (was Unclear). Visibility: low.
- Where: KButtonStyle.swift:128, 178-188 (`KColor.primaryShortcut` #8a8c92 dark, #9a9ca1 light).
- Canvas: the Controls board and screen 09 draw #8a8c92; the wallpaper editor (73, 88, 91) draws Export's "⌘E" in text.hint #76787e and #86888e.
- Recommendation: keep the Controls value (the brand board is the source for controls) and correct the wallpaper screens.
- Decided: keep the Controls value (#8a8c92 dark, #9a9ca1 light) and correct the wallpaper screens.

### D13. The wallpaper screens draw a smaller toggle
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: KToggle.swift:3-4, Metrics.swift:115-119; used at WallpaperTonePicker.swift:166-168 and WallpaperOutputViews.swift:227-228.
- Canvas: 84, 86, 86b, 91, 95: `width: 30px; height: 18px`, knob 14 at 2, on track #f4f4f5 with a #151618 knob; off track #2a2c30, knob #a1a3a8. Other screens and the Controls board: 40 × 24, on #6f7177.
- App: one toggle, 40 × 24, everywhere.
- Recommendation: keep one toggle (the Controls board) and redraw the wallpaper screens at 40 × 24; a second size for popovers is the alternative.
- Decided: keep the one app toggle (40 × 24, the Controls board) and redraw the wallpaper screens with it.

## Window chrome, Start and Topic (01 to 06, 44, 50, 54, 55)

### D14. The sidebar has Wallpapers and Recently deleted
- Class: Canvas outdated. Visibility: medium.
- Where: App/Shell/SidebarModel.swift:53 `[.start, .library, .yourLibrary, .wallpapers, .recentlyDeleted]`.
- Canvas: Start, Library (412), Your library (11).
- Canvas update: add "Wallpapers" (wallpaper icon, count) and "Recently deleted" (trash icon, count) under Your library, in the sidebar and the rail. Decisions: doc 10 2 and H14a.

### D15. The sidebar selection follows the page
- Class: Canvas outdated. Visibility: medium.
- Where: SidebarModel.swift:128 and :137.
- Canvas: 13 fills "Your library"; 04 to 06, 54, 55 fill "Start".
- App: the open palette's Recent row on 13; the Topic door row on Topic.
- Canvas update: move the nav fill and stroke as the app does. Decision: commit 4e585ab (interaction-audit A7).

### D16. Undo, Redo and History are dimmed where there is nothing to undo
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: ToolbarView.swift:74, :78, :80 (40% from KButtonStyle.swift:243).
- Canvas: drawn at full strength (`stroke: #a1a3a8`) on 01, 02, 04 to 06, 44, 50, 54, 55.
- App: disabled at 40% on Start and Topic.
- Recommendation: keep the app (S11, one undo place per page, and the disabled look) and redraw these screens with the three icons at 40%.
- Decided: keep the app (S11 and the disabled look) and redraw these screens with Undo, Redo and History at 40%.

### D17. 05 Explain marker has a dark hairline
- Class: App wrong. Visibility: low.
- Where: App/Topic/TopicView.swift:629-631.
- Canvas: `background: #f4f4f5; border: 2px solid #0b0b0c`.
- App: `strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline)`, a 1 pt #26272a dark edge: the one dot F59 and F60 did not convert.
- Fix: `strokeBorder(KColor.handleBorder, lineWidth: KMetrics.Stroke.hairline)`, as the track, dial and wheel dots. Canvas update: drop the dark border (in the canvas list).
- Fixed in 812840e.

## Library, Your library and Curator (07, 08, 23, 29, 36, 59 to 61, 68, 69)

### D18. 08 near palettes: names sit left
- Class: App wrong. Visibility: low.
- Where: App/Library/LibraryView.swift:285-289.
- Canvas: the column is `text-align: center`; each near palette 120 wide with its name centred under the strip.
- App: `VStack(alignment: .leading, spacing: L.nearNameGap)`.
- Fix: `VStack(alignment: .center, spacing: L.nearNameGap)`.
- Fixed in 812840e.

### D19. 08 keeps the inspector with an empty state
- Class: Canvas outdated. Visibility: medium.
- Where: LibraryInspector.swift:88-89, 257-276.
- Canvas: no inspector; the main column runs full width.
- App: the 320 inspector with the collection caption, "No palette selected" and "Nothing matches the search or filters. Change them, and the palette you select shows here."
- Canvas update: draw that inspector. Decision: I28 (a), commit 1ffaa62.

### D20. 69 menu fill is a shade darker than drawn
- Class: Canvas outdated (was Unclear, then App wrong). Visibility: low.
- Where: Colors.swift:233 `menuFillToken = alias("menu.fill", bgPanelToken, opacity: 0.97)`.
- Canvas: `background: rgba(28,29,32,0.97)` (#1c1d20).
- App: #151618 at 0.97; commit d48a41f (light mode fixes) made it an alias, which moved the dark value by ΔE 0.031, past the token file's 0.02 alias limit.
- Recommendation: restore the drawn dark value `RGBA(r: 28, g: 29, b: 32, a: 0.97)` and keep bg.panel's light value at 0.97, so the light fix stays.
- Decided: restore the drawn dark value `RGBA(r: 28, g: 29, b: 32, a: 0.97)` and keep bg.panel’s light value at 0.97.
- Not changed (part 3): Visar’s light mode commit d48a41f made menu.fill follow bg.panel at 0.97 in both modes, and LightRoleTests.filterMenuTextReadsOnTheMenuInLight pins the dark value to it. The later decision wins. Canvas update: the menu fill rgba(21,22,24,0.97), bg.panel at 0.97.

### D21. 23 New project is 40 high beside a 36 search field
- Class: App wrong. Visibility: medium.
- Where: App/YourLibrary/YourLibraryView.swift:153 (also Recently deleted's Restore and Empty at :618, :626).
- Canvas: `height: 36px; padding: 0 14px; font-weight: 500; font-size: 13px; gap: 8px`, 16 px plus icon.
- App: `KButtonStyle(kind: .ghost, size: .compact)`, 40 high, 16 at the sides.
- Fix: `size: .medium` (36, 14 at the sides, 13/500), here and on Restore and Empty.
- Fixed in 4fb1edf.

### D22. 61 rename field runs wider than the name
- Class: App wrong (was Unclear, needs Visar). Visibility: low.
- Where: YourLibraryView.swift:357-367, 402-420.
- Canvas: the field hugs "Fuji dawn" and the caret (`height: 26px; padding: 0 8px; margin: -3px 0 -3px -8px; box-shadow: inset 0 0 0 1.5px #ceacf7`).
- App: the TextField fills the label column, so the ring runs to the Exported badge or the card edge.
- Recommendation: size the field to its text with a minimum width, as drawn.
- Decided: size the field to its text with a minimum width, as drawn.
- Fixed in 812840e. The field hugs the name plus the caret (`YourLibraryRenameField(hugs:)`) on the palette card only; the toolbar, Iterate, project and wallpaper renames keep their width.

### D23. 29 passing checklist icons are grey
- Class: App wrong. Visibility: medium.
- Where: App/Curator/CuratorEditorView.swift:208-209.
- Canvas: passing icons `stroke: #7ddc9a`, values #a1a3a8.
- App: `colour(item.state, pass: KColor.textSecondary)` for the icon.
- Fix: the icon in `colour(item.state, pass: KColor.statusOk)`; the value stays textSecondary.
- Fixed in d5435f7.

### D24. 29 icon sizes
- Class: App wrong. Visibility: low.
- Where: Metrics.swift:1206, 1226, 1233, 1283; CuratorView.swift:374, :383.
- Canvas: rename pencil 17, add-tag plus 13, checklist icons 15, near-duplicate warning 15 and arrow 13.
- App: `renameIcon` 14, `plusIcon` 12, `checkIcon` 16, `nearIcon` 16 for both.
- Fix: 17 (or `KMetrics.Button.iconOnlyGlyph`), 13, 15, and split `nearIcon` into 15 and 13.
- Fixed in 812840e. The accent star keeps 12 (`Curator.starIcon`); the Collections editor’s plus follows the 13.

### D25. 29 Mark ready shows ↵
- Class: Canvas outdated. Visibility: low.
- Where: CuratorEditorView.swift:290-292.
- Canvas: "⌘↵". App: "↵".
- Canvas update: ↵ alone. Decision: I87 (commit d333189), plain Return accepts.

### D26. 29 queue heading
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: low.
- Where: App/Curator/CuratorView.swift:138.
- Canvas: "Batch 07" with "3 ready of 9". App: "Queue" with the count; nothing numbers batches.
- Recommendation: keep "Queue" and update the canvas; numbering batches adds state for no use.
- Decided: keep "Queue" and update the canvas.

## Image, Seed and Harmony doors (09 to 12b, 27, 34, 39 to 43)

### D27. 09 and 34 drop zone dash colour
- Class: Canvas outdated (was App wrong). Visibility: low.
- Where: ImageDoorView.swift:190; Colors.swift:246 `imageZoneDashToken = alias("image.zone.dash", seedSwatchRingToken)` (#3a3c41).
- Canvas: `border: 1.5px dashed #3e4045`.
- Fix: give image.zone.dash its own dark value `RGBA(0x3e4045)`; keep the light value.
- Not changed (part 3): Visar’s light mode commit 9c5ec58 made image.zone.dash an alias of seed.swatch.ring (#3a3c41 dark, #d4d4d8 light), as image.zone and image.zone.dot follow well and swatch.stroke. The later decision wins. Canvas update: the dash #3a3c41.

### D28. 09 Paste shortcut is a text ⌘
- Class: App wrong. Visibility: low.
- Where: ImageDoorView.swift:154 `ButtonShortcut(text: "⌘V")`.
- Canvas: the Tabler `command` glyph then "V", mono 11 #76787e (as every other shortcut, `ShortcutGlyphs`).
- Fix: let ButtonShortcut take modifiers and draw through `ShortcutGlyphs(modifiers: [.command], key: "V", style: KType.monoKey)`.
- Fixed in 812840e. `ButtonShortcut(modifiers:key:)` draws through ShortcutGlyphs.

### D29. 10 and 27 Pick spot readout wording
- Class: App wrong. Visibility: medium.
- Where: ImageDoorModel.swift:677; ImageDoorView.swift:746.
- Canvas: "near Sunrise, ΔE 0.016".
- App: "nearest Sunrise · ΔE 1.6" (ΔE × 100, one decimal).
- Fix: `"ΔE " + String(format: "%.3f", distance)` as History and Library write it, and `Text("near \(near), \(de)")`.
- Fixed in d5435f7.

### D30. 10 photo and header
- Class: Canvas outdated. Visibility: high.
- Where: ImageDoorView.swift:639, 391 (fitted photo), 468-474 (New image).
- Canvas: the photo cropped to 392 high (`center 20% / cover`); the header has only "Tones − 5 +".
- App: the whole photo fitted in the height left; a ghost "New image" button with the photo icon before Tones.
- Canvas update: as the app. Decisions: C19 and C43 (docs/notes/interaction-audit.md:662, :686).

### D31. 27 Pick from screen uses the system loupe
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: high.
- Where: ImageDoorModel.swift:1035-1045 (`NSColorSampler`); ImageDoorView.swift:277-287, 720-737 (the in-image Pick spot banner).
- Canvas: a drawn 184 px magnifier with a 13 × 13 pixel grid, a readout card, and a HUD pill ("Picking for Seed colour", click take, ⇧ 5 px average, esc cancel, 1 px | 5 px | Area).
- App: the system colour sampler (doc 08 6.3); in the Image door, a caption banner with 1 px | 5 px and "Cancel esc", no Area.
- Recommendation: keep the system sampler (it works across every display and app) and redraw 27 as the system loupe plus the in-image banner.
- Decided: keep the system sampler and redraw 27 as the system loupe plus the in-image banner.

### D32. 11 Seed card buttons sit 2 apart
- Class: App wrong. Visibility: medium.
- Where: App/Seed/SeedDoorView.swift:148-149; Metrics.swift:853 `Seed.labelGap = 2`.
- Canvas: paired pill buttons 8 apart (09 `gap: 8px`; Image and Harmony use 8).
- Fix: `KMetrics.Button.gap` (8) in both stacks.
- Fixed in d5435f7.

### D33. 11 Seed text and field
- Class: Canvas outdated. Visibility: medium.
- Where: SeedDoorModel.swift:190-191; SeedDoorView.swift:105, 180.
- Canvas: "oklch(43.1% 0.190 266)"; the field's glow border always on.
- App: "L 43.1 · C 0.190 · H 266"; the card stroke at rest, the glow only while focused.
- Canvas update: as the app. Decisions: docs/07-screen-design.md:340 (never name OKLCH in the UI), C55.

### D34. 12b wheel hairlines start in the wrong peach
- Class: App wrong. Visibility: low.
- Where: KHarmonyWheel.swift:461, 470; comment at Metrics.swift:942.
- Canvas: `stop-color="#f4ae94"` at 0.75 and 0.55.
- App: `KColor.glowFrom` (#f9c9a9) at those opacities.
- Fix: a `harmony.hairline.peach` token `RGBA(0xf4ae94)` (panel.wash.peach's colour) for both gradients; correct the comment.
- Fixed in 812840e. A new `harmony.hairline.peach` token; light keeps glow.from’s light value.

### D35. 12b wheel centre keycaps
- Class: App wrong. Visibility: low.
- Where: KHarmonyWheel.swift:292-293; Icon.swift:116-117.
- Canvas: `font-size: 11px; color: #a1a3a8; padding: 2px 7px`.
- App: `Keycap` in text.hint #76787e with 6 at the sides.
- Fix: a colour and padding parameter on Keycap; the door passes text.secondary and 7.
- Fixed in 812840e. Keycap takes a colour and side padding; with D8 the 7 sits inside the hairline.

### D36. 12b stepper glyphs and button padding
- Class: Canvas outdated (was Unclear). Visibility: low.
- Where: KRuler.swift:48 (`KMetrics.Stepper.icon` 17); HarmonyDoorView.swift:164 (`.large`, 16 at the sides).
- Canvas: 12b draws 15 px stepper glyphs and Open in Iterate at `padding: 0 18px`; 12, 14, 39 to 43, 57, 66 draw 17 and 16.
- Recommendation: keep the shared 17 and 16 and correct 12b.
- Decided: keep the shared 17 px stepper glyphs and 16 at the sides, and correct 12b.

### D37. 39 to 43 Harmony structures
- Class: Canvas outdated. Visibility: medium.
- Where: HarmonyDoorModel.swift:196-205; HarmonyDoorView.swift:89-114.
- Canvas: the old 12 layout (430 wheel, controls column, 84 high strip) and a 13/1.5 description under the picker ("Neighbours on the wheel. Calm and close, …" and the others).
- App: 12b's layout; the structure sentences live in the segments' help and hints.
- Canvas update: redraw on 12b's layout and drop the description lines. Decision: I36 (b), commit 224c4c0.

## Iterate (13 to 16, 26, 45, 49, 56 to 58)

### D38. 13 Add tone tile
- Class: Canvas outdated. Visibility: high.
- Where: IterateView.swift:202, 206-229.
- Canvas: five tone cards only.
- App: an 88 wide dashed tile (1 px, 4.5 on, 4.5 off) with an 18 plus, "Add tone" 13/400 text.secondary and ⌘= in text.hint.
- Canvas update: draw it after the last card. Decision: Group 7B, D30 (commit 1b3e88c).

### D39. 13 dial labels and size
- Class: Canvas outdated. Visibility: medium.
- Where: IterateView.swift:762; Metrics.swift:1022.
- Canvas: names 12 px #a1a3a8, 8 under the 88 dial.
- App: `KType.bodyLarge` (15/400), 12 under, dials larger when the card allows.
- Canvas update: as the app. Decision: commit 8cfc8a8 ("big dials with smaller text").

### D40. 13 colour map labels
- Class: Canvas outdated. Visibility: low.
- Where: Metrics.swift:1538-1540 (`labelRadius = 1.04`).
- Canvas: "warm" and "cool" inside the hue band. App: just outside it.
- Canvas update: labels outside the band. Decision: commit 8cfc8a8 (dot rings in D6).

### D41. 13 contrast grid: dimmed cells keep a full fill
- Class: App wrong. Visibility: medium.
- Where: App/Iterate/ToneSelectedViews.swift:560-563.
- Canvas: the whole cell at `opacity: 0.35` (fill and number).
- App: the fill at full strength, only the number at `M.gridDimmed`.
- Fix: move `.opacity(cell.dimmed ? M.gridDimmed : 1)` from the Text to the cell's ZStack; correct the Metrics.swift:1498 comment.
- Fixed in 4fb1edf.

### D42. 14 Tone by tone has a Done button
- Class: Canvas outdated. Visibility: medium.
- Where: ToneSelectedViews.swift:30-40, 54-60.
- Canvas: the title and "Click to swap, arrows to step" only.
- App: a ghost medium "Done esc" button after the hint.
- Canvas update: add it. Decision: commit 8cfc8a8.

### D43. 15 Add is 12/500, drawn 12/600
- Class: App wrong. Visibility: low.
- Where: KButtonStyle.swift:89 (used by MissingSplitViews.swift:87).
- Canvas: primary small button `font-weight: 600; font-size: 12px`.
- App: `.small` takes `KType.captionMedium` for every kind.
- Fix: `.small` uses `KType.captionStrong` when the kind is primary.
- Fixed in 812840e.

### D44. 26 a change below ΔE 0.02 is not greyed
- Class: App wrong. Visibility: medium.
- Where: HistoryViews.swift:248; PaletteSession+History.swift:56-63.
- Canvas: "ΔE 0.015" in #76787e; rows at 0.02 and above in #f4f4f5.
- App: every row in text.primary.
- Fix: a `visible` flag on HistoryPreviewRow (ΔE ≥ 0.02, "just visible") and `.foregroundStyle(r.visible ? KColor.textPrimary : KColor.textHint)`.
- Fixed in d5435f7: `HistoryPreviewRow.visible` is ΔE ≥ `Threshold.jnd` (0.02).

### D45. 26 a divider under the last row
- Class: App wrong. Visibility: low.
- Where: HistoryViews.swift:251-254.
- Canvas: `border-bottom` on every row but the last. App: a hairline under every row.
- Fix: draw it only when the row is not the last.
- Fixed in 812840e.

### D46. 26 Save this version is not at the panel's bottom
- Class: App wrong. Visibility: low.
- Where: HistoryViews.swift:52-59.
- Canvas: `margin-top: auto` on the Save this version block. App: it follows the versions directly, about 80 pt higher at 1440 × 900.
- Fix: `Spacer(minLength: 0)` before it, as the tone inspector pins its actions.
- Fixed in 812840e.

### D47. 49 minimum Iterate map card
- Class: Canvas outdated. Visibility: medium.
- Where: IterateView.swift:706-718.
- Canvas: map card 300 wide, which leaves four 88 dials about 1 apart.
- App: the map card narrows (about 256 at 1200 × 760) so the dials keep 16 between them.
- Canvas update: as the app. Decision: D19 (Group 11).

### D48. 56 and 57 Iterate header
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: IterateView.swift:246-275.
- Canvas: 56 (seven tones) and 57 (split) show the title without tags and a "Tones − 7 +" stepper; no Branch, Compare or What’s missing.
- App: outside a split the tags and the three actions show at any count; during a split the tags stay and the stepper shows.
- Recommendation: redraw 56 like 13 (tags and actions; tones are added with the tile and ⌘=, Group 7B) and keep the tags on 57.
- Decided: redraw 56 like 13 (tags and actions; tones are added with the tile and ⌘=) and keep the tags on 57.

### D49. 56 lock glyph at seven tones
- Class: App wrong. Visibility: low.
- Where: IterateView.swift:462.
- Canvas: a 12 px glyph in the 26 badge. App: 14 at every layout.
- Fix: `lockIcon` on IterateCardLayout (14 standard, `M.splitLockIcon` 12 at seven tones).
- Fixed in 812840e.

### D50. 58 Copy menu starts with Tone by tone
- Class: Canvas outdated. Visibility: medium.
- Where: PaletteSession+Tone.swift:189-190.
- Canvas: Copy hex first. App: "Tone by tone", a divider, then Copy hex.
- Canvas update: add it first. Decisions: commit 876a95c, A63 (Group 17).

## Apply and Systemize (17 to 20, 38, 46, 47, 51, 62, 66, 67)

17, 18, 46, 51 and 62 match apart from D1.

### D51. 19 Systemize has more on the page
- Class: Canvas outdated. Visibility: medium.
- Where: SystemizeView.swift:29-37, 44-49.
- Canvas: the tokens note alone; nothing below the tokens card.
- App: a ghost "New token" button with a plus after the note; a "Contrast" heading ("Failing cells move to the nearest passing step"), the matrix card and a "Notices" card below.
- Canvas update: add them on 19, 47 and 67. Decisions: E59 and E64.

### D52. 19 the Pin button names the chosen step
- Class: Canvas outdated (was Unclear, needs Visar; decided App wrong in part 1). Visibility: medium.
- Where: PaletteSession+Systemize.swift:154.
- Canvas: "Pin to neutral.700" (the step Koppsa moved to). App: "Pin to neutral.600" (the chosen step).
- Recommendation: pin the step Koppsa moved to, as drawn: it is the one that passes and the one shown.
- Decided: pin the step Koppsa moved to, as drawn.
- Not changed (part 2): pinning keeps the chosen ref by doc 05 5.1 b ("the chosen refs are never overwritten", KoppsaTokens EnforcementTests.pinned), which screen 20’s pinned-and-failing state rests on. Pinning the moved step broke that decision, so the earlier decision stands. Canvas update: "Pin to neutral.600", the chosen step.

### D53. 19 Light and Dark cards show the ref, not a sample
- Class: App wrong (was Unclear, needs Visar). Visibility: medium.
- Where: SystemizeInspectorView.swift:268.
- Canvas: "Saved 2 min ago" in the token's colour. App: "neutral.700" / "neutral.400".
- Recommendation: the sample text, as drawn; the ref is already in the table and on the Pin button.
- Decided: show the sample text, as drawn.
- Fixed in d5435f7.

### D54. 19 Measured against chips carry the ratio
- Class: Canvas outdated (was Unclear). Visibility: low.
- Where: SystemizeInspectorView.swift:241.
- Canvas: "bg", "surface". App: "bg 6.13", "surface …".
- Recommendation: keep the ratio (it is what the chip measures) and update the canvas.
- Decided: keep the ratio on the chips and update the canvas.

### D55. 20 the failing pair is drawn the wrong way round
- Class: App wrong. Visibility: medium.
- Where: SystemizeFailureViews.swift:90-91, :117.
- Canvas: left the failing colour (#547adb) with no text; right the ground (#f5f7fa) with "3.77:1" in mono 13/400 in the failing colour.
- App: left the ground, right the failing colour with the ratio in `KType.mono14Strong` in the ground colour.
- Fix: `pair(failing, text: nil)` then `pair(ground, text: ratio)`, the text in the failing colour and `KType.mono13`.
- Fixed in 4fb1edf.

### D56. 20 fix option fills
- Class: App wrong. Visibility: low.
- Where: SystemizeFailureViews.swift:141.
- Canvas: chosen `#26272b`, others `#1a1b1e`. App: `KColor.bgControl` #2a2c30 and `KColor.bgCard` #1f2023.
- Fix: button.ghost.top for the chosen option and panel.top for the others (or `systemize.fix.fill` aliases of them).
- Fixed in 812840e.

### D57. 20 the follows note
- Class: Canvas outdated. Visibility: medium.
- Where: PaletteSession+Failures.swift:204-205.
- Canvas: "Export waits until you choose." App: "Export notes it until you choose."
- Canvas update: the app's sentence. Decisions: E51 and E91.

### D58. 20 Ramps sit above the tokens during failures
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: SystemizeView.swift:23-28.
- Canvas: the failure card, then Semantic tokens and the previews; no Ramps.
- App: the card, Ramps, the tokens, then the previews.
- Recommendation: keep Ramps (the page should not change shape when a failure appears) and redraw 20.
- Decided: keep Ramps and redraw 20.

### D59. 20 a lock beside a pinned token
- Class: Canvas outdated (was Unclear). Visibility: low.
- Where: SystemizeView.swift:261-264.
- Canvas: "accent" without a lock. App: a 14 px lock in text.hint.
- Recommendation: keep it and add it to the canvas.
- Decided: keep the lock and add it to the canvas.

### D60. 38 Dark mode heading
- Class: App wrong. Visibility: high.
- Where: SystemizeFailureViews.swift:164-169.
- Canvas: one baseline row, gap 12: "Dark mode" 24/600, then "Built from the same ramps…" 13 #a1a3a8.
- App: a column: "Dark mode" in `KType.subheading` (18/600) over the note in `KType.caption` (12).
- Fix: `HStack(alignment: .firstTextBaseline, spacing: M.darkHeadingGap)` with `KType.title3` and `KType.callout`, as Role shuffle's title row.
- Fixed in 4fb1edf.

### D61. 38 measured cells have no status icon
- Class: App wrong. Visibility: medium.
- Where: SystemizeFailureViews.swift:229-231.
- Canvas: a 14 px check in #7ddc9a 8 before the ratio ("✓ 15.54").
- App: the ratio only.
- Fix: `Icon(row.passes ? .check : .alertTriangle, size: M.statusIcon)` in statusOk or statusWarn before it, as the tokens card does.
- Fixed in d5435f7.

### D62. 38 table padding
- Class: App wrong. Visibility: low.
- Where: SystemizeFailureViews.swift:249.
- Canvas: `padding: 6px`. App: `M.tokensPadding` 8.
- Fix: `darkTablePadding = 6`.
- Fixed in 812840e.

### D63. 67 the dialog uses the card surface
- Class: App wrong. Visibility: medium.
- Where: SystemizeFailureViews.swift:377.
- Canvas: the panel surface (`#1a1b1e` to `#151618` over 200, the 160° panel stroke).
- App: `.kCard(radius: M.dialogRadius)`.
- Fix: `.kPanel(radius: M.dialogRadius, wash: .none)`, as the Your library dialogs.
- Fixed in 4fb1edf.

### D64. 67 Add token has no plus, buttons 10 apart
- Class: App wrong. Visibility: medium.
- Where: SystemizeFailureViews.swift:365, :370.
- Canvas: a 16 px plus before "Add token"; buttons `gap: 8px`.
- App: no icon; `M.nameKindGap` (10).
- Fix: `Icon(.plus, size: KMetrics.Button.iconSize)` first; `KMetrics.Button.gap` between the buttons.
- Fixed in 4fb1edf.

### D65. 67 Kind segments are 28 high
- Class: App wrong. Visibility: low.
- Where: SystemizeFailureViews.swift:348.
- Canvas: segments 34 high (42 with the well, level with the 42 name field). App: `.compact`, 28.
- Fix: a 34 KSegmented size for Kind.
- Fixed in 812840e. A `.field` KSegmented size. The well is 40 high, not 42: the segmented well keeps 3 with its border inside (D8, I36).
- Row aligned in d06fec7: the name field matches the Kind well, `Systemize.nameHeight` = `Segmented.field` + 2 × `Segmented.wellPadding` = 40, so in the top-aligned row both share their top and bottom edges. Local to the dialog: the shared segmented padding is unchanged (D8, I36). Canvas update: the name field 40 high (canvas list).

### D66. 67 name field type
- Class: App wrong. Visibility: low.
- Where: SystemizeFailureViews.swift:392.
- Canvas: Geist Mono 14. App: `KType.mono13`.
- Fix: `KType.mono14`.
- Fixed in 812840e.

### D67. 67 note type and alignment
- Class: App wrong. Visibility: low.
- Where: SystemizeFailureViews.swift:355-357.
- Canvas: 12 px, line height 1.5, `align-items: center`. App: `KType.callout` (13) in `HStack(alignment: .top)`.
- Fix: `KType.captionReason` and centre alignment.
- Fixed in d06fec7. The note is `KType.captionReason` in a centred row.

### D68. 67 a passing ratio is not green
- Class: App wrong. Visibility: low.
- Where: SystemizeFailureViews.swift:437.
- Canvas: "3.77 on bg" in #7ddc9a. App: text.primary when passing.
- Fix: statusOk when passing, statusWarn when failing, text.primary when unknown.
- Fixed in d06fec7. `SystemizeNewTokenDialog.ratioColour`: statusOk, statusWarn, or text.primary when unmeasured.

### D69. 67 pick swatches and refs
- Class: Canvas outdated. Visibility: low.
- Where: Metrics.swift (`pickGap`); SystemizeFailureViews.swift:409-423.
- Canvas: swatches 4 apart; "Light · fuji.600" as text.
- App: 8 apart; the label is a menu with a 13 px chevron.
- Canvas update: as the app. Decisions: E63 and E61.

## Export (21, 22, 28, 35, 48, 63 to 65)

### D70. Figma variables icon
- Class: App wrong. Visibility: low.
- Where: App/Export/ExportView.swift:53 `icon: .layoutDashboard`.
- Canvas: Tabler `layout` (three rounded rects). App: `layout-dashboard` (four).
- Fix: `.layout` (the asset exists).
- Fixed in d06fec7.

### D71. Later switches are dimmed
- Class: Canvas outdated. Visibility: low.
- Where: ExportView.swift:96-97.
- Canvas: undimmed off switches. App: at the disabled opacity.
- Canvas update: dim them. Decision: I72 (commit 75627db).

### D72. Export tabs and file names
- Class: Canvas outdated. Visibility: medium.
- Where: PaletteSession+Export.swift:199-205; ExportView.swift:122-125; Packages/KoppsaTokens/Sources/KoppsaTokens/DTCGExporter.swift:26.
- Canvas: 21 and 48 tabs `koppsa-tokens.css`, `theme.css`, `tokens.json`; 63 one tab `koppsa-theme.css`; 64 `tokens.json`, `light.json`, `dark.json`; 65 one tab `colors.md`; 22 and 28 rows `koppsa.tokens.json`, `koppsa.light.tokens.json`, `koppsa.dark.tokens.json`.
- App: real file names (`koppsa-theme.css`, `primitives.tokens.json`, `light.tokens.json`, `dark.tokens.json`); a one-file format shows its file plus the first file of each other checked format, up to three tabs.
- Canvas update: as the app. Decisions: E71 and doc 05 (docs/05-tokens-export.md:386-388).

### D73. 22 the checkbox shares the button row
- Class: App wrong. Visibility: medium.
- Where: App/Export/ExportDialogs.swift:105-112.
- Canvas: its own row between the files and the buttons, `gap: 10px; font-size: 13px; color: #a1a3a8`; the box 18 × 18 radius 6 with the primary fill and a 12 px check at stroke 2.5; the buttons in their own right-aligned row.
- App: the native `.toggleStyle(.checkbox)` with a 12 px label inside the button row.
- Fix: move the toggle into its own row (dialogGap above and below), `KType.callout` in text.secondary, and draw the box as the canvas does (`Icon(.check, size: 12, stroke: 2.5)` exists).
- Fixed in d5435f7: a shared `KCheckbox` (KToggle.swift, `KMetrics.Checkbox`). The canvas draws only the checked box; unchecked is a well.

### D74. 22 the subtitle
- Class: Canvas outdated. Visibility: medium.
- Where: PaletteSession+ExportWrite.swift:390-393.
- Canvas: "In ~/Sites/lake-hours/src/styles. Koppsa wrote them on 2 Dec and nobody has edited them since."
- App: "In ~/Sites/lake-hours/src/styles." then one sentence per changed file, then "Overwrite, or save the new versions next to them?"
- Canvas update: as the app (files Koppsa wrote and nobody edited are not asked about). Decisions: doc 06 4.9 and E83.

### D75. 28 and 35 disc icons are 20
- Class: App wrong. Visibility: low.
- Where: Metrics.swift:1385 `discIcon = 20`; ExportDialogs.swift:153, :244, and WallpaperFolderErrorDialog (:301 onward).
- Canvas: 22 px; the 28 check at stroke 2, the 35 folder at 1.75.
- Fix: `discIcon = 22`, and `Icon(.check, size: M.discIcon, stroke: 2)` on 28.
- Fixed in d06fec7. 28’s check at stroke 2; the 35 folder and the wallpaper folder error share the 22.

### D76. 28 koppsa-export.json kind
- Class: App wrong. Visibility: low.
- Where: PaletteSession+ExportWrite.swift:335.
- Canvas: "Settings for re-export". App: "Koppsa preset" (no decision; E80 only added the file).
- Fix: "Settings for re-export", and the test that checks the kind.
- Fixed in d06fec7. The two tests that read the kind follow.

### D77. 28 done rows' file icons
- Class: App wrong. Visibility: low.
- Where: ExportDialogs.swift:216 (`M.fileIcon` 16).
- Canvas: 15 px on 28 (16 on 22 and in the path wells).
- Fix: `doneFileIcon = 15` for the done rows.
- Fixed in d06fec7. `Export.doneFileIcon`; the path wells and 22 keep 16.

### D78. 28 Make a wallpaper link is 40 high
- Class: App wrong. Visibility: low.
- Where: ExportDialogs.swift:164 (`KLinkButtonStyle()` frames at `KMetrics.Button.height`, KButtonStyle.swift:294).
- Canvas: `height: 32px; padding: 0 4px`, top-aligned in the title row.
- App: 40 high, so the label sits 4 pt lower.
- Fix: a height parameter on KLinkButtonStyle, 32 here.
- Fixed in d06fec7. `KLinkButtonStyle(height:)`, 32 here; every other link keeps the button’s 40.

## Settings, command palette, sheets, menus and install (24, 25, 30 to 33, 37, 52, 53, 70 to 72)

24, 37 (apart from D5) and 70 match. 53 is system dialogs and the website's instructions, outside the app.

### D79. 30 and 31 the wells
- Class: Canvas outdated. Visibility: medium.
- Where: SettingsView.swift:107-113, :130, :196.
- Canvas: the English well at full opacity; chevrons on the "Where palettes live" and "~/Sites" path wells.
- App: English dimmed (disabled, tooltip "Koppsa is in English only for now. It will follow your Mac when more languages come."), keeping its chevron; no chevron on the path wells, same width.
- Canvas update: as the app. Decisions: A95, I72 (commit 75627db).

### D80. 25 Contrast standard
- Class: Canvas outdated. Visibility: medium.
- Where: SettingsView.swift:165-167; SettingsCopy.swift:57-58.
- Canvas: "WCAG 2" and "WCAG 2 and APCA" with "APCA shows as advice only, never enforced."
- App: one "WCAG 2" segment, no note.
- Canvas update: as the app. Decision: doc 07 9.3 (APCA hidden in 1.0).

### D81. 31 rows left out
- Class: Canvas outdated. Visibility: high.
- Where: SettingsView.swift:192-213.
- Canvas: Default preset, Token names (kebab-case / camelCase), Comments in files.
- App: card 1 Default folder and Colour format; card 2 Dark mode switch and Ramps.
- Canvas update: as the app. Decisions: A100, A103, A104.

### D82. 32 Channel row
- Class: Canvas outdated. Visibility: medium.
- Where: SettingsView.swift:257.
- Canvas: Channel, Stable | Beta. App: none in 1.0.
- Canvas update: remove it. Decision: A106.

### D83. 32 up-to-date line
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: App/Services/UpdateChecker.swift:131, used at :313-317 and by the menu check's toast.
- Canvas: "You are up to date. Checked today at 20:58." App: "Koppsa is up to date. Checked today at 20:58."
- Recommendation: keep the app's wording (A106 records it, and it reads well as a toast) and update the canvas.
- Decided: keep "Koppsa is up to date" and update the canvas.

### D84. 33 Update available
- Class: Canvas outdated. Visibility: medium.
- Where: App/Shell/UpdateViews.swift:131-149; UpdateChecker.swift:343-352.
- Canvas: a "Skip this version" toggle; "Koppsa downloads 1.1 to your Downloads folder. …"; "Released 18 Dec · 21.6 MB".
- App: no toggle (Later hides the pill until a newer release); "Download update opens the disk image in your browser. Open it and drag Koppsa into Applications. Your palettes stay where they are."; no size (the feed has none).
- Canvas update: as the app. Decisions: A117, A118, doc 08 12.

### D85. 71 menu items
- Class: Canvas outdated. Visibility: low.
- Where: App/Commands/KoppsaMenus.swift:38, 42, 58, 60, 66-67.
- Canvas: Palette ends with Pick from screen and Find similar in library; File has no wallpaper items; View has no wallpaper group.
- App: Palette adds New token… and Make a wallpaper (separators above); File adds New wallpaper from this palette, Export wallpaper…, Set as desktop picture; View adds Wallpapers ⌥⌘W, Show handles H, Next form ⌘], Previous form ⌘[, Describe it ⌘J.
- Canvas update: as the app (71b already shows File and View). Decisions: E59, doc 10 1, K5a.

### D86. 71b disabled Palette items
- Class: Canvas outdated (was Unclear). Visibility: low.
- Where: KoppsaMenus.swift:127 (`.subtracting([.pickFromScreen])`), :741-745.
- Canvas: Pick from screen disabled without its key; every disabled Palette item without a shortcut.
- App: Pick from screen stays enabled with I in Wallpapers (a door, K5a); a disabled item hides its key only when another command shares it.
- Recommendation: update 71b: Pick from screen enabled with I, disabled keys shown dimmed as View's are.
- Decided: update 71b: Pick from screen enabled with I, disabled keys shown dimmed as View’s are.

### D87. 72 window tabs
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: low.
- Where: App/Shell/WindowChrome.swift:16-20.
- Canvas: each tab with a 22 × 8 palette strip (radius 2) 8 before the title.
- App: native tabs, title only.
- Recommendation: drop the strip from 72; native tabs have no accessory without a custom tab bar.
- Decided: drop the strip from 72.

### D88. 52 DMG window title
- Class: App wrong (was Unclear). Visibility: low.
- Where: scripts/release.sh:133 (`dmgbuild ... "Koppsa" "$DMG"`).
- Canvas: "Koppsa 1.0". App: "Koppsa".
- Recommendation: pass "Koppsa" plus the short version as the volume name, so the window says which release it is.
- Decided: pass "Koppsa" plus the short version as the DMG volume name.
- Fixed in d06fec7. The volume is "Koppsa" and the version without a trailing ".0" ("Koppsa 1.0"); doc 08 says so.

### D89. About shows the name in type, the Logo board says the wordmark
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: low.
- Where: App/Settings/AboutView.swift:16, 37-45.
- Canvas: Logo board: "The full logo with the wordmark appears only where the name has to be read, such as the website header, the DMG window and the About screen." Screen 70: the symbol and "Koppsa" in Geist 22/600.
- App: as screen 70; no wordmark asset.
- Recommendation: keep screen 70 and remove "the About screen" from the Logo board.
- Decided: keep screen 70 and remove "the About screen" from the Logo board.

### D90. The macOS 14 and 15 app icon is a square
- Class: App wrong. Visibility: high (on macOS 14 and 15).
- Where: App/Resources/Assets.xcassets/AppIcon.appiconset/*.png, written by scripts/render-app-icon.swift:6-10 and :105; deployment target macOS 14.
- Canvas: Icon board: a 300 tile with `border-radius: 67.5px` on #0d0d0d.
- App: the fallback set is full-bleed square art (corner pixel opaque #0d0d0d), on the assumption that "the system draws the rounded shape". macOS 14 and 15 do not mask `.appiconset` icons, so the Dock and Finder show a hard-cornered square. AppIcon.icon (macOS 26) is right.
- Fix: render only the appiconset as pre-shaped art: an 824/1024 tile centred with 100 px transparent margins, corner radius about 185 px, fill #0d0d0d, the symbol at 210/300 of the tile.
- Fixed in 4fb1edf.

## Wallpaper editor (73 to 83, 87, 88, 91)

### D91. Action buttons are 13 px
- Class: App wrong. Visibility: medium.
- Where: WallpaperEditorView.swift:258-296 (`size: .largeCompact`); KButtonStyle.swift:47, 76, 88.
- Canvas: Shuffle, Shuffle tones, Set as desktop 44 high, 16 at the sides, 14/500; Export 44, 18 at the sides, 14/600.
- App: `.largeCompact`, 13/500 and 13/600, 16 at the sides.
- Fix: `size: .large` for all four, and 18 at the sides for Export (`KMetrics.Wallpaper.exportPaddingX`).
- Fixed in 4fb1edf. Export’s 18 sides come from a `paddingX` on KButtonStyle and `KMetrics.Wallpaper.exportPaddingX`.

### D92. From pill weight
- Class: App wrong. Visibility: low.
- Where: WallpaperEditorView.swift:131.
- Canvas: 13 px, weight 400 (as Describe it beside it). App: `KType.segment` (13/500).
- Fix: `KType.callout`.
- Fixed in d06fec7.

### D93. Handles pill turns primary when on
- Class: App wrong. Visibility: medium.
- Where: WallpaperEditorView.swift:170.
- Canvas: #a1a3a8 (light #5b5d63) in every state. App: text.primary while handles show.
- Fix: text.secondary always; the state is in the accessibility value and help.
- Fixed in 4fb1edf.

### D94. Selected form thumbnail ring touches the picture
- Class: App wrong. Visibility: medium.
- Where: WallpaperEditorView.swift:222-224.
- Canvas: `outline: 2px solid #f4f4f5; outline-offset: 2px`.
- App: the ring straddles the edge, no gap.
- Fix: `shape.inset(by: -(M.formOutlineOffset + M.selectedOutline / 2))` with `formOutlineOffset = 2`, as the stops bar chips (WallpaperStopsBar.swift:163).
- Fixed in 4fb1edf. The keyboard ring sits 3 beyond the outline, 7 from the thumbnail.

### D95. Folded Tones chevron points down
- Class: App wrong. Visibility: medium.
- Where: WallpaperInspectorView.swift:551-552.
- Canvas: chevron-right (`M9 6l6 6l-6 6`), 14 px #76787e, while folded.
- App: chevron-down rotated 180° when open, so it points down when folded.
- Fix: `.rotationEffect(.degrees(open ? 0 : -90))`.
- Fixed in 4fb1edf.

### D96. Selection cards and Finish carry more controls than drawn
- Class: Canvas outdated. Visibility: medium.
- Where: WallpaperSelectionCard.swift:124, 218-229, 252, 325, 361-369; WallpaperInspectorView.swift:117-122.
- Canvas: 73 ends at Tangent, 77 at Blend, 78 at Edge, 81 at Hide tiles; Finish shows Grain, Grain size, Blend.
- App: Opacity, Stretch, Rotation, Bring forward, Send back, Phase, Reset tiles, Remove; Finish adds Blur, Light falloff, Rotate, Zoom and Seed below the fold.
- Canvas update: draw the controls doc 10 3.6, 3.7 and 4 list (they are the spec), with Finish scrolled past its first three.

### D97. Values the handles set are rulers, the canvas draws value rows
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: WallpaperInspectorView.swift:338, 354, 356, 364, 366, 458, 467, 487; WallpaperSelectionCard.swift:181-184, 279, 315, 321, 440.
- Canvas: read-only rows ("Angle 135°", "Ellipse ratio 0.70", "Rotation -8°", "Start angle 200°", "Sweep 360°", "Gap 6 pt", "Edge softness 1 pt", "Corner radius 6 pt", "Hide tiles off", "Brush size 92 pt").
- App: compact rulers (and a toggle for Hide tiles).
- Canvas update for 79 Ellipse ratio and 80 Angle: rulers (K4b, commit 986ebd5). Recommendation for the rest: keep the rulers (keyboard and VoiceOver can set the value without the handles) and redraw.
- Decided: keep the rulers and redraw.

### D98. Value menus show a chevron
- Class: Canvas outdated. Visibility: low.
- Where: WallpaperInspectorView.swift:240-252; WallpaperStopsBar.swift:163-170.
- Canvas: "Night", "bottom to top", "Repeat: None" as plain text.
- App: a 12 px chevron in text.hint and the row hover.
- Canvas update: as the app. Decision: I72.

### D99. 75 Focal point rows
- Class: App wrong. Visibility: medium.
- Where: WallpaperSelectionCard.swift:181-184.
- Canvas: "Focal offset 45 pt" and "Focal angle 207°".
- App: a "Focal offset" ruler with a unitless two-decimal value, an extra "Offset … pt" row, and "Focal angle" from -180° to 180° (207° reads -153°).
- Fix: delete the "Offset" row; show the offset in pt under "Focal offset"; show the angle from 0° to 359°.
- Fixed in d5435f7.

### D100. 77 Aurora Blend label sits beside the control
- Class: App wrong. Visibility: medium.
- Where: WallpaperSelectionCard.swift:218.
- Canvas: "Blend" above its four segments. App: `c.inline("Blend", …)` with the 72 label beside them.
- Fix: `c.above("Blend", options: …)`.
- Fixed in d5435f7.

### D101. 78 to 83 stops bar and Repeat
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: WallpaperStopsBar.swift:38-46, 60-67, 185-347; WallpaperElements.swift:122.
- Canvas: 78, 79, 80 draw 74's "Stops" bar (diamonds, Distribute evenly, Reverse) and every bar ends with "Repeat: …" (None, Mirror on 80, Loop on 83).
- App: the bar is labelled Bands, Rings or Stripes with no diamonds and no Distribute evenly; Bands, Stripes, Tiles, Dots and Flow show no Repeat.
- Recommendation: keep the app (those forms have no midpoints or repeat parameter) and redraw 78 to 83.
- Decided: keep the app and redraw 78 to 83.

### D102. 81 Selection title
- Class: Canvas outdated. Visibility: low.
- Where: WallpaperSelectionCard.swift:63.
- Canvas: "Selection, 6 tiles". App: "6 tiles".
- Canvas update: "6 tiles". Decision: doc 10 4.9 (commit 986ebd5).

### D103. 83 Clear pushes
- Class: App wrong. Visibility: low.
- Where: WallpaperSelectionCard.swift:450-455.
- Canvas: 30 high full-width capsule, fill #131416, 1 px #2a2b2f, 12/400 #a1a3a8.
- App: `KButtonStyle(kind: .ghost, size: .small)` (32, ghost fill, 12/500 primary).
- Fix: a 30 high capsule with `KColor.well`, a `KColor.swatchStroke` hairline and `KType.caption` in text.secondary, with the row hover (I57).
- Fixed in d06fec7. A `KRowButtonStyle` capsule drawing the well as its surface, so the row hover (I57) and focus ring are the shared ones; dimmed by `Control.opacity` while there are no strokes.

### D104. 87 the minimum window inspector is condensed
- Class: Canvas outdated (was Unclear, needs Visar). Visibility: medium.
- Where: WallpaperInspectorView.swift:68-80, 376-398; WallpaperSelectionCard.swift:120-125.
- Canvas: no form description; "Pinch · tangent 0.30 · 24°" and "Grid 4 × 4" as single value rows; Finish with Grain and Blend only.
- App: the full inspector, scrolling.
- Recommendation: keep the full inspector and redraw 87 scrolled; a second layout for one window size is a lot to keep in step.
- Decided: keep the full inspector and redraw 87 scrolled.

### D105. 88 light: Tones minis lose their ring
- Class: App wrong. Visibility: low.
- Where: WallpaperInspectorView.swift:547; Colors.swift:400 (`alias("wallpaper.mini.ring", applySwatchRingToken)`, white 12% in both modes).
- Canvas: light `rgba(0,0,0,0.10)`, dark `rgba(255,255,255,0.12)`.
- Fix: a `t(...)` token with those two values.
- Fixed in d06fec7.

### D106. 88 light: the tone chip swatch stroke
- Class: App wrong. Visibility: low.
- Where: WallpaperSelectionCard.swift:393; Colors.swift:442 (`same("wallpaper.chip.stroke", white(0.14))`).
- Canvas: light `rgba(0,0,0,0.10)`, dark white 14%.
- Fix: its own token with those values; the on-image chips keep `wallpaperChipStroke`.
- Fixed in d06fec7. New token `wallpaper.tone.chip.stroke`; the preview’s label chips keep `wallpaper.chip.stroke`.

### D107. 86, 86b, 91 "Show crop of other sizes" row
- Class: App wrong. Visibility: medium.
- Where: WallpaperOutputViews.swift:227-228; KToggle.swift:94-99.
- Canvas: 13 px #a1a3a8 label, the switch at the card's right edge (`justify-content: space-between`).
- App: `KToggle`'s 12 px text.hint label with the switch 8 after it.
- Fix: lay it out as the Hide tiles row: `KType.callout` in text.secondary, a Spacer, the switch with its label hidden. Switch size: D13.
- Fixed in d5435f7.

### D108. 91 output pill chevron
- Class: App wrong. Visibility: low.
- Where: MetricsWallpaper.swift:428 `outputChevron = 12`, used at WallpaperOutputViews.swift:38.
- Canvas: 14 px. Fix: 14.
- Fixed in d06fec7.

### D109. 91 legend divider colour
- Class: App wrong. Visibility: low.
- Where: WallpaperOutputViews.swift:317.
- Canvas: `#26272a` (line). App: `KColor.wallpaperMenuLine` (#2a2b2f).
- Fix: `KColor.line` (or `WallpaperDivider()`).
- Fixed in d06fec7.

## Wallpapers home, popovers and menus (84 to 86b, 89, 90, 92 to 95)

92, 93 and 95 match.

### D110. 85, 89, 94 selected card ring has no gap
- Class: App wrong. Visibility: medium.
- Where: WallpapersHomeView.swift:144-146 and :338-342; MetricsWallpaper.swift:28.
- Canvas: `outline: 2px solid #f4f4f5; outline-offset: 3px` on the selected card and the highlighted start card.
- App: the ring straddles the edge with no gap.
- Fix: `selectedOutlineOffset = 3`, inset by `-(3 + selectedOutline / 2)`; move the keyboard ring (`focusRingOffset` 4) outside it.
- Fixed in 4fb1edf. The keyboard ring moved out with the outline: 3 beyond its outer edge as before (K5a), now 8 from the picture; New wallpaper’s ring matches the cards.

### D111. 85 Open has no key hint
- Class: Canvas outdated: remove ↵ from Open, per Visar’s decision ca67422 (was App wrong). Visibility: medium.
- Where: WallpapersHomeView.swift:459-462.
- Canvas: "Open" then "↵" in mono 11 #76787e. App: "Open" only (Return does open it).
- Fix: `HStack(spacing: 4) { Text("Open"); Text("↵").textStyle(KType.monoKey).foregroundStyle(KColor.textHint) }`, centred, or `ButtonShortcut(text: "↵")`.
- Reverted in part 3: d5435f7 had put ↵ back, against Visar’s decision ca67422 ("Open button without the return-key glyph"). The button reads "Open"; Return still opens.

### D112. 85 Last edited is plain text
- Class: Canvas outdated. Visibility: medium.
- Where: WallpapersHomeView.swift:87-93.
- Canvas: a 32 high ghost pill with a 14 chevron. App: 12 px text.hint text.
- Canvas update: as the app. Decision: I72 (commit 75627db).

### D113. 84 the tone picker has Palette | Custom and Hue
- Class: Canvas outdated. Visibility: high.
- Where: WallpaperTonePicker.swift:26-27, 225-238.
- Canvas: the card starts with "Tone" / "Reset to tone"; Adjust has Lightness, Chroma, Opacity.
- App: a tight filling "Palette | Custom" segmented control on top, a Custom pane, and a Hue ruler (±180°) between Chroma and Opacity, with "This tone has almost no hue; use Custom".
- Canvas update: as the app, and a Custom frame. Decision: doc 10 3.2 (commit b51349a).

### D114. 90 the palette menu scrolls with the canvas's rows
- Class: App wrong. Visibility: medium.
- Where: MetricsWallpaper.swift:204 `paletteMenuBodyHeight = 360` (used at WallpaperPaletteMenu.swift:58), :358.
- Canvas: the whole main page without scrolling: three groups, eight 36 rows and three dividers, about 408 between the search and the note.
- App: a fixed 360 body (fixed height decided in commit 50c36d3), so "Browse the library…" falls below the fold.
- Fix: `paletteMenuBodyHeight` about 408 and `paletteMenuDesignHeight` up by the same 48.
- Fixed in d5435f7: the body is three group headers, eight 36 rows and three dividers (about 417 with the footnote line), the design height the body plus 100.

### D115. 94 Delete shows ⌘⌫
- Class: Canvas outdated. Visibility: low.
- Where: WallpaperManageViews.swift:129-135.
- Canvas: an empty key span. App: "⌘⌫".
- Canvas update: "⌘⌫" in mono 11 #76787e. Decision: I76.

## Brand boards

The Colour board matches every token. The Controls board matches buttons, icon buttons, search pill, toggle, segments, dials, ruler, tracks, stepper, toast and update pill, apart from D6, D8 and D9. The Logo geometry and the app icon geometry match (apart from D89 and D90).

### D116. Wheels board stage switcher segments
- Class: Canvas outdated (was Unclear). Visibility: low.
- Where: Metrics.swift:398-399 (`paddingX = 14`, `numberGap = 8`).
- Canvas: the Wheels board `padding: 0 12px; gap: 7px`; screen 13 draws 14 and 8.
- App: 14 and 8.
- Recommendation: keep the app (it matches the screens) and correct the Wheels board.
- Decided: keep the app and correct the Wheels board.

## Checked and clean

- Every colour token, dark and light, against the Colour board; the glow, panel and card gradients and washes.
- Type scale (Geist and Geist Mono, sizes, weights, line heights, tracking) and Tabler icons (names, sizes, stroke 1.75, modifier glyphs 2).
- Window chrome: toolbar 56, sidebar 232, rail 64, inspector 320 with 20 padding, outer margins 12, stage switcher segments, search pill.
- Start (01, 02, 44, 50), Topic (04 to 06, 54, 55), Library (07, 68), Your library (23, 36, 60), command palette (24), Settings shell (25, 30 to 32), Update sheet and pill (33), shortcuts (37), About (70), menu order (71, 71b), the DMG background (52): sizes and copy beyond the findings above.
- Image (09, 34), Seed (11), Harmony 12b card, wheel and result; Iterate cards, track, mood, shuffle row, map card, inspector; Compare (16); History banner and delta card (26); Apply (17, 18, 46, 51, 62); Systemize ramps, tokens and inspector (19, 47, 66); Export main panel, code panel and inspector (21, 48, 63 to 65), dialogs 22, 28, 35 apart from the findings.
- Wallpaper editor header, preview, form strip, inspector shell, Selection card, rulers and steppers, segmented controls, value rows, every form's copy; home, empty state, tone picker card, output menu, desktop set toast, palette menu rows, Describe it, wallpaper menu, palette deleted note.
