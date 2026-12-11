# Audit 4: modes, window, accessibility, copy

Pass 4 of 5 (merged). An audit only: no app code was changed. The code at `c2428c3` was read for light and dark mode, window sizes from 1200 × 760 to 3008 × 1692, accessibility, and the copy and house rules. Contrast ratios were computed from the token values in Colors.swift for both modes (alias chains followed, alpha composited over the surface underneath), with WCAG 2 thresholds: 4.5:1 for text under 18 pt (14 pt bold), 3:1 for large text and for UI parts that carry meaning. Window arithmetic uses `ShellLayout` and the metrics. Nothing was built, run or rendered.

Pass 4 closed: 52 of 52. Every entry is fixed or decided; the last four (A3, A4, A5 and A7) took Visar’s approved colour values in 7bdecbc.

Decisions in docs/audit/01-stability.md, 02-interaction.md and 03-design.md stand, and a later decision by Visar beats the canvas. Items already waiting on design values in docs/notes/light-mode-colours.md (rows 1 to 27) are not repeated as findings; see "Known and waiting" below.

Areas: Mode (light and dark, contrast), Window (sizes), Access (VoiceOver, keyboard, system settings), Copy (strings and house rules). Severity: Broken (unreadable, clipped or unusable), Visible (clearly noticeable or clearly worse), Minor. "Needs Visar" marks a visible design choice, with options and a recommendation.

## Summary

| Area | Broken | Visible | Minor | Total | Needs Visar |
|---|---|---|---|---|---|
| Mode | 1 | 1 | 7 | 9 | 6 |
| Window | 2 | 4 | 3 | 9 | 4 |
| Access | 0 | 9 | 11 | 20 | 1 |
| Copy | 0 | 3 | 11 | 14 | 3 |
| **Total** | **3** | **17** | **32** | **52** | **14** |

## Fixes, part 1 (f3cf470)

Fixed: A1, A10, A11 (all three Broken); A12, A14, A17, A19, A20, A21, A23, A24, A25, A26, A27, A39, A41 (Visible); A6, A18, A49 (decided). Partly fixed: A13. Decided with no change: A52. Waiting on Visar: A2, A3, A4, A5, A7, A22 (colour values) and A42 (spelling).

Still open: 32 of 52. Broken 0; Visible 4 (A13 partly, A2, A22, A42, all but A13 waiting on Visar); Minor 28 (A3, A4, A5, A7 waiting on Visar; A8, A9, A15, A16, A28 to A38, A40, A43 to A48, A50, A51 open).

Found while adding 1320 x 760 to the layout tests: at that size the Seed cards are 24 pt narrower than at 1200 (the full sidebar replaces the rail), so their Open and Make a wallpaper buttons stacked and two rows of cards outgrew the panel (696 in 636). Fixed in the same commit: the buttons take their row first and the card’s name and contrast line truncate if they must.

Waiting on Visar’s colour values, by role, mode and current contrast:

| Entry | Role | Mode | Current contrast |
|---|---|---|---|
| A2 | text.hint | dark | 4.10 on bg.panel, 3.69 on bg.card, 3.42 on card.top, 3.38 on ghost fills, 3.08 on a chosen menu row |
| A2 | text.hint | light | 3.42 on bg.panel, 3.28 on bg.card |
| A3 | text.faint | dark | 2.06 to 2.72 |
| A3 | code.gutter, library.empty.number, track.range.join (#45474c) | dark | 1.75 to 2.12 |
| A3 | stage.number.selected | dark | 1.68 to 2.16 on the chosen segment |
| A3 | button.primary.shortcut | dark | 2.59 to 3.32 on the primary fill |
| A4 | status.ok as text | light | 4.05 on bg.card, 4.23 on bg.panel, 3.81 on the well |
| A5 | code.value | light | 3.59 on code.bg |
| A5 | glow.from as a rising delta | light | 3.55 on bg.card |
| A7 | toggle off knob on its track | dark, light | 2.83, 1.85 |
| A7 | checkbox unchecked (well.stroke on panel) | dark, light | 1.18, 1.25 |
| A7 | Systemize radio off (track.scale.major on card) | dark | 2.43 |
| A7 | field borders (line on well) | dark, light | 1.23, 1.10 |
| A22 | Increase Contrast values (text.hint, text.faint, line, well.stroke, swatch.stroke, control borders) | both | line on bg.panel 1.21 dark, 1.23 light; as A2 and A7 |

## Fixes, part 2 (59a78b0): status

Fixed in part 2: A8, A9, A15, A16, A28, A29, A30, A31, A32, A33, A34, A35, A36, A37, A38, A40, A43, A44, A45, A46, A47, A48, A50, A51 (the 24 Minor entries not waiting). Fixed in part 1 (f3cf470): A1, A6, A10, A11, A12, A14, A17, A18, A19, A20, A21, A23, A24, A25, A26, A27, A39, A41, A49. Decided with no change: A52.

Partly fixed: A13. The hex line (part 1) and now the number give way on narrow cards. Left open: the compact L line needs a card of about 62 pt and runs past the padding at 11 and 12 tones at 1200 x 760 and at 10 to 12 at 1320 x 760; at 12 tones at 1320 x 760 the card is 48 pt, under the lock badge and padding’s 50. The decision keeps the name and L C H, so closing it needs smaller type or padding on those cards, a layout change no canvas covers.

Still open: 8 of 52. Broken 0. Visible 4: A13 (partly fixed), A2, A22 and A42 (waiting on Visar). Minor 4: A3, A4, A5 and A7 (waiting on Visar).

Follow-up for the canvas: screen 37 (Keyboard shortcuts) still shows “Save this version”, “Duplicate palette” and “Shuffle within the mood” (A45).

Waiting on Visar’s colour values, by role, mode and current contrast (unchanged by part 2; A8 and A37 needed none):

| Entry | Role | Mode | Current contrast |
|---|---|---|---|
| A2 | text.hint | dark | 4.10 on bg.panel, 3.69 on bg.card, 3.42 on card.top, 3.38 on ghost fills, 3.08 on a chosen menu row |
| A2 | text.hint | light | 3.42 on bg.panel, 3.28 on bg.card |
| A3 | text.faint | dark | 2.06 to 2.72 |
| A3 | code.gutter, library.empty.number, track.range.join (#45474c) | dark | 1.75 to 2.12 |
| A3 | stage.number.selected | dark | 1.68 to 2.16 on the chosen segment |
| A3 | button.primary.shortcut | dark | 2.59 to 3.32 on the primary fill |
| A4 | status.ok as text | light | 4.05 on bg.card, 4.23 on bg.panel, 3.81 on the well |
| A5 | code.value | light | 3.59 on code.bg |
| A5 | glow.from as a rising delta | light | 3.55 on bg.card |
| A7 | toggle off knob on its track | dark, light | 2.83, 1.85 |
| A7 | checkbox unchecked (well.stroke on panel) | dark, light | 1.18, 1.25 |
| A7 | Systemize radio off (track.scale.major on card) | dark | 2.43 |
| A7 | field borders (line on well) | dark, light | 1.23, 1.10 |
| A22 | Increase Contrast values (text.hint, text.faint, line, well.stroke, swatch.stroke, control borders) | both | line on bg.panel 1.21 dark, 1.23 light; as A2 and A7 |

Waiting on Visar’s spelling decision: A42 (British or US spelling, dates and clock; about 100 strings plus exports, library data and golden files).

## Visar’s decisions on A22 and A42 (c547b5d)

A42: British spelling with -ize stays; written down as the house style in doc 06. A22: option (a), built from existing values. Still open: 6 of 52. Visible 2: A13 (partly fixed) and A2 (waiting on colour values). Minor 4: A3, A4, A5 and A7 (waiting on colour values). The rows for A22 and A42 in the waiting tables above are closed.

A13 fixed in edb364f. Still open: 5 of 52, all waiting on colour values: A2 (Visible), A3, A4, A5 and A7 (Minor). Proposals in the next section.

A2: option (b), the split alone (Visar). Fixed in e952d70: 150 uses that inform take text.secondary; text.hint keeps its value for the 74 decoration uses and two state cues where its dimness is the point (a suggested tag chip at CuratorEditorView.swift:153, the Describe scope line before anything is applied at WallpaperDescribeView.swift:142). Still open: 4 of 52, all Minor and waiting on colour values: A3, A4, A5 and A7.

A3, A4, A5 and A7: Visar’s approved values (option B), fixed in 7bdecbc. Still open: 0 of 52. Pass 4 is closed.

The most important:

1. A1 (Mode, Broken): the Harmony door stays dark in light mode; its text reads at about 1.1:1.
2. A10 (Window, Broken): empty Your library cuts its three ways cards at 1200 and 1320.
3. A11 (Window, Broken): the icon rail runs past the window at 760 high in curator mode.
4. A19 (Access): toasts, undo and results are never announced to VoiceOver.
5. A20 (Access): problem toasts on Wallpapers home vanish after 4 s with no close button.
6. A2 (Mode, needs Visar): text.hint is under 4.5:1 in both modes and carries real information.
7. A22 (Access, needs Visar): Increase Contrast does nothing, though doc 06 promises it.
8. A23 (Access): pass and fail contrast figures are shown by colour alone.
9. A39 (Copy): token name errors quote names with straight double quotes.
10. A41 (Copy): "Saved … ago" follows the Mac’s language ("Saved vor 2 Minuten").

## Colour proposals for Visar

Resolved. Visar chose option B and it was applied in 7bdecbc, as the final values under A3, A4, A5 and A7 record. The text.hint rows were dropped: the A2 split (e952d70) already fixed every text.hint use that informs, so text.hint keeps its value. The field border rows were dropped too: line and well.stroke keep their values, and the unchecked checkbox took a role of its own (checkbox.stroke). Rows not in the approved list keep their values. The table below is the proposal as it stood.

Proposals only: no colour value in the app or tokens has changed. Visar chose option A: change lightness only. Each value is the smallest OKLCH lightness change that reaches the target on every background the role is drawn on. Hue and chroma are kept; after rounding to a hex they move by at most 0.001 C and 3° h, which is invisible at these chromas (under 0.014). No proposal needs chroma to drop to stay in gamut. Targets: 4.5:1 for text, 3:1 for parts of a control that carry meaning. Contrast is WCAG 2 relative luminance. These are the base values; Increase Contrast (A22) already gives text.hint and text.faint the text.secondary value.

### A2, the split first

A sweep of the 226 uses of text.hint outside the galleries found 152 that carry information and 74 that decorate.

- Move to text.secondary (dark #a1a3a8, light #5b5d63; 5.39 to 7.30 dark, 5.33 to 6.36 light on every hint background), all 152:
  - labels and units that name a value (role titles, value row labels, axis titles and ranges, table and matrix headers, step labels);
  - counts and figures (palette, item and change counts, coverage, fit, contrast figures, times, sizes);
  - detail lines in lists and menus;
  - notes and explanations (Settings notes, the shortcuts subtitle, tone hints, status and update lines, attribution);
  - validation and problem messages (name problems, attribute errors, unreadable counts, the valid size range, unmeasured cells);
  - contrast captions;
  - empty states and instruction lines, including shortcuts written into a sentence ("Export again anytime with ⇧⌘E");
  - placeholders;
  - icon-only controls and state marks (plus menus, the search clear, the not-ready dot, the pinned lock).
- Keep text.hint, all 74:
  - section captions above a heading or an obvious control ("Palette", "Density", "Form", "Output");
  - chevrons, arrows, copy and search icons beside labelled items;
  - shortcut glyphs inside labelled buttons and menu rows, which repeat the menu bar;
  - separators and ornaments ("/", "×", "–", the wheel’s degree labels).
- The nudge is still needed. The section captions and shortcut glyphs are still text, on the same backgrounds, so text.hint needs the values in the table: dark #93959b, light #66686e. The icons alone would need only 3:1, which text.hint already meets in dark; in light it misses on the ghost fill (2.98) and the chosen menu row (2.87). With the split and the nudge, text.hint sits close to text.secondary: dark 0.670 against 0.715 L, light 0.518 against 0.479 L. If that is too close, the split alone with no nudge fixes every use that informs. The captions and glyphs would then stay at 2.87 to 4.10, which the decoration reading tolerates.

### The table

| Entry | Role | Mode | Target | Current | Proposed | OKLCH before (L C h) | OKLCH after (L C h) | ΔL | Contrast before | Contrast after | Where it appears |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A2 | text.hint | dark | 4.5:1 | #76787e | #93959b | 0.573 0.009 271.2 | 0.670 0.009 271.3 | +0.097 | bg.panel 4.10; bg.card 3.69; card.top 3.42; button.ghost.top 3.38; nav.selected.top (chosen menu row) 3.08 | bg.panel 6.05; bg.card 5.44; card.top 5.05; button.ghost.top 4.98; nav.selected.top (chosen menu row) 4.54 | see the split below; after the split: placeholders, captions over controls, glyph hints |
| A2 | text.hint | light | 4.5:1 | #86888e | #66686e | 0.627 0.009 271.3 | 0.518 0.010 271.2 | -0.109 | bg.panel 3.42; bg.card 3.28; card.top 3.43; button.ghost.top 2.98; nav.selected.top (chosen menu row) 2.87 | bg.panel 5.38; bg.card 5.16; card.top 5.39; button.ghost.top 4.68; nav.selected.top (chosen menu row) 4.51 | as dark |
| A3 | text.faint | dark | 4.5:1 | #55575c | #93959a | 0.457 0.008 268.5 | 0.670 0.008 268.5 | +0.213 | well (stage switcher) 2.55; bg.panel 2.50; bg.card 2.25; card.top 2.09; nav.selected.top 1.88 | well (stage switcher) 6.15; bg.panel 6.04; bg.card 5.43; card.top 5.04; nav.selected.top 4.54 | sidebar shortcut glyphs (SidebarView.swift:228, :245), Library inspector counts (LibraryInspector.swift:247), tone picker numbers (WallpaperTonePicker.swift:138), Wallpapers home (WallpapersHomeView.swift:173), stage switcher numbers (KStageSwitcher.swift:49), Curator placeholders |
| A3 | code.gutter | dark | 4.5:1 | #45474c | #7d7f84 | 0.398 0.009 268.4 | 0.596 0.008 268.5 | +0.199 | code.bg 2.03; bg.panel 1.95 | code.bg 4.71; bg.panel 4.52 | Export code line numbers (ExportView.swift:190), unavailable format names (ExportView.swift:75) |
| A3 | library.empty.number (alias of code.gutter) | dark | 4.5:1 | #45474c | #8d8f95 | 0.398 0.009 268.4 | 0.650 0.009 271.3 | +0.252 | bg.panel 1.95; bg.card 1.75; card.top 1.63 | bg.panel 5.60; bg.card 5.04; card.top 4.68 | Your library empty state numbers (YourLibraryView.swift:575) |
| A3 | track.range.join | dark | 3.0:1 | #45474c | #6d6f74 | 0.398 0.009 268.4 | 0.542 0.008 268.5 | +0.144 | bg.panel 1.95; bg.card 1.75; card.top 1.63 | bg.panel 3.60; bg.card 3.24; card.top 3.01 | the "to" between two range values (KToneTrack.swift:225) |
| A3 | stage.number.selected | dark | 4.5:1 | #6b6d72 | #b9bbc0 | 0.535 0.008 268.5 | 0.792 0.007 268.5 | +0.257 | button.primary.top 1.68; button.primary.bottom 2.16 | button.primary.top 4.52; button.primary.bottom 5.82 | the chosen stage’s number on the primary fill (KStageSwitcher.swift:49) |
| A3 | button.primary.shortcut | dark | 4.5:1 | #8a8c92 | #b9bbc1 | 0.640 0.009 271.3 | 0.792 0.009 271.3 | +0.152 | button.primary.top 2.59; button.primary.bottom 3.32 | button.primary.top 4.53; button.primary.bottom 5.82 | shortcut glyphs on primary buttons (KButtonStyle.swift:135) |
| A4 | status.ok (as text) | light | 4.5:1 | #1f8a4c | #007c3f | 0.560 0.134 152.5 | 0.514 0.134 152.6 | -0.046 | bg.panel 4.23; bg.card 4.05; well 3.81 | bg.panel 5.13; bg.card 4.92; well 4.62 | Apply grade "AA" (ApplyView.swift:362), Iterate in use (ToneSelectedViews.swift:200, :356), Systemize (SystemizeView.swift:342, SystemizeFailureViews.swift:236) |
| A5 | code.value | light | 4.5:1 | #c46a3a | #b15928 | 0.619 0.130 47.0 | 0.562 0.130 47.0 | -0.057 | code.bg 3.59 | code.bg 4.53 | Export code panel values (ExportView.swift:248) |
| A5 | rising delta (now glow.from as text) | light | 4.5:1 | #c46a3a | #ae5624 | 0.619 0.130 47.0 | 0.553 0.131 47.0 | -0.066 | bg.card 3.55; card.top 3.71 | bg.card 4.68; card.top 4.89 | Compare’s rising delta (CompareView.swift:108); glow.from itself stays (focus ring, glow) |
| A7 | toggle.off.knob | dark | 3.0:1 | #6e7076 | #73757b | 0.545 0.010 271.2 | 0.563 0.010 271.2 | +0.017 | bg.control (off track) 2.83 | bg.control (off track) 3.04 | every toggle, off (KToggle.swift:76) |
| A7 | toggle.off.knob | light | 3.0:1 | #a7a9ae | #808287 | 0.735 0.008 268.5 | 0.607 0.008 268.5 | -0.128 | bg.control (off track) 1.85 | bg.control (off track) 3.03 | every toggle, off |
| A7 | well.stroke (unchecked checkbox) | dark | 3.0:1 | #242528 | #696a6d | 0.265 0.006 271.2 | 0.524 0.005 271.3 | +0.260 | bg.panel 1.18; bg.card 1.06 | bg.panel 3.35; bg.card 3.01 | unchecked checkbox edge (KToggle.swift:119); well.stroke also edges every well |
| A7 | well.stroke (unchecked checkbox) | light | 3.0:1 | #e2e2e5 | #8e8e91 | 0.914 0.004 286.3 | 0.648 0.004 286.3 | -0.266 | bg.panel 1.25; bg.card 1.20 | bg.panel 3.16; bg.card 3.02 | as dark |
| A7 | systemize.radio.off (track.scale.major) | dark | 3.0:1 | #5a5c61 | #6d6f74 | 0.475 0.008 268.5 | 0.542 0.008 268.5 | +0.067 | bg.card 2.43; card.top 2.26 | bg.card 3.24; card.top 3.01 | Systemize fix radios, off (SystemizeFailureViews.swift:129); light already 6.20 |
| A7 | line (field borders) | dark | 3.0:1 | #26272a | #626366 | 0.273 0.006 271.2 | 0.500 0.005 271.3 | +0.227 | well 1.23; bg.panel 1.21 | well 3.07; bg.panel 3.01 | text field borders on wells; line is also every divider |
| A7 | line (field borders) | light | 3.0:1 | #e4e4e7 | #89898c | 0.920 0.004 286.3 | 0.631 0.004 286.3 | -0.289 | well 1.10; bg.panel 1.23 | well 3.04; bg.panel 3.37 | as dark |

Notes:

- text.faint, dark: the proposal (#93959a) lands on the text.hint proposal (#93959b), so in dark the two tiers would merge. That is the cost of 4.5:1 on the chosen menu row and on card.top. Light text.faint is covered by rows 1, 4, 5 and 7 to 9 of the light list.
- code.gutter and library.empty.number share one value today. The empty state sits on cards, so it needs #8d8f95; the code gutter needs #7d7f84. One value for both means #8d8f95, or the alias splits.
- line and well.stroke are also every divider and every well edge. At 3:1 they would turn every hairline into a strong rule. The quieter route is two new roles, field.border and checkbox.stroke, with these values, so the dividers stay as they are.
- track.range.join takes 3:1 as the brief says: the "to" between two values is ornamental. As text, it would need 4.5:1, which means text.hint’s value.
- toggle.off.knob, dark, moves 0.017 L: the only change below the glance threshold.
- status.ok, light, keeps its dot and icon uses: #007c3f still passes 3:1 everywhere. The value is also drawn on screens 46 and 47.
- The rising delta should point at code.value rather than change glow.from, which also starts the focus ring and the glow. The two proposals differ by one step (#b15928 against #ae5624); #ae5624 for both meets every background.

### Visible at a glance (ΔL above 0.04)

- A2 text.hint, dark: #76787e to #93959b (L +0.097)
- A2 text.hint, light: #86888e to #66686e (L -0.109)
- A3 text.faint, dark: #55575c to #93959a (L +0.213)
- A3 code.gutter, dark: #45474c to #7d7f84 (L +0.199)
- A3 library.empty.number (alias of code.gutter), dark: #45474c to #8d8f95 (L +0.252)
- A3 track.range.join, dark: #45474c to #6d6f74 (L +0.144)
- A3 stage.number.selected, dark: #6b6d72 to #b9bbc0 (L +0.257)
- A3 button.primary.shortcut, dark: #8a8c92 to #b9bbc1 (L +0.152)
- A4 status.ok (as text), light: #1f8a4c to #007c3f (L -0.046)
- A5 code.value, light: #c46a3a to #b15928 (L -0.057)
- A5 rising delta (now glow.from as text), light: #c46a3a to #ae5624 (L -0.066)
- A7 toggle.off.knob, light: #a7a9ae to #808287 (L -0.128)
- A7 well.stroke (unchecked checkbox), dark: #242528 to #696a6d (L +0.260)
- A7 well.stroke (unchecked checkbox), light: #e2e2e5 to #8e8e91 (L -0.266)
- A7 systemize.radio.off (track.scale.major), dark: #5a5c61 to #6d6f74 (L +0.067)
- A7 line (field borders), dark: #26272a to #626366 (L +0.227)
- A7 line (field borders), light: #e4e4e7 to #89898c (L -0.289)

Below the threshold: toggle.off.knob dark (+0.017).

## Mode

### A1. The Harmony door stays dark in light mode
- Area: Mode. Severity: Broken (light). Screen: Harmony door (12b, 39 to 43).
- Where: Colors.swift:371-381 (harmony.disc.centre, .edge, .stroke, harmony.guide, harmony.tick.minor, .major, harmony.card.top, .bottom are `unmatched`, the dark value in both modes); the white overlays at :384-385 and :389-390. Card fill HarmonyDoorView.swift:71; disc, ticks and hairlines in KHarmonyWheel.swift:461-508.
- What the user sees: in light mode the controls card (#1d1e21 to #18191c) and the wheel’s centre disc stay near-black while everything on them takes light values. Ruler values and the base hue (text.primary) read 1.06 to 1.08:1 (dark 15.0); "Stretch", ruler labels, the "base hue" line and the ← → keycaps (text.secondary) 2.50 to 2.53:1. The segmented well, ruler wells and the primary button appear as light islands on a black card. Minor ticks (#3a3c41) become heavier than major ticks (#8a8c92) on the light panel.
- Prior coverage: none. The tokens came after the light-mode list and were never added to it; no light Harmony screen is drawn.
- Fix: light values taken from the matching drawn tokens, as K5a and C56 did: harmony.card.top #fbfbfc (card.top), harmony.card.bottom #f6f6f7 (bg.card), card stroke start black 11% and mid black 8% (card.stroke.top, .bottom), disc centre #f1f1f3 and edge #efeff1 (wheel.disk), disc stroke #e4e4e7 (swatch.stroke), guide #e2e2e5 (well.stroke), tick minor #c4c6ca (ruler.tick.mid) and major #9a9ca1 (ruler.tick.major), hairline middles black 8%. Text on the card then reads as on every other card (16.4, 6.09). Add the Harmony door to light-mode-colours.md.
- Fixed in f3cf470: every Harmony colour takes an existing light value (dial knob edge, well, swatch stroke, well stroke, ruler ticks, card top and bottom, card strokes). No new values.

### A2. text.hint is under 4.5:1 in both modes (needs Visar)
- Area: Mode. Severity: Visible. Screens: all.
- Where: Colors.swift:137 (`text.hint`, dark #76787e, light #86888e), about 236 uses, including information: coverage, captions under ratios, Settings notes, validation problems, ghost button shortcuts, placeholders.
- Ratios: dark 4.10 on bg.panel, 3.69 on bg.card, 3.42 on card.top, 3.38 on ghost fills, 3.08 on a chosen menu row; light 3.42 on bg.panel, 3.28 on bg.card. Light is row 11 of the light list; dark is not covered (the list calls dark "fully usable").
- Decided: option (b), keep text.hint for decoration and move informative text to text.secondary, with no nudge. (Visar.) Fixed in e952d70: 150 uses move (5.33 to 7.30:1 on every surface text.hint is drawn on); 74 decoration uses and two state cues keep text.hint at its current value. AuditModes4dTests checks the ratios and four uses by source.
- Options: (a) raise it: dark #85878d (4.54 on card, 5.04 on panel), light #6c6e72 (about 4.6); (b) keep text.hint for decoration and move informative text (validation problems, Settings notes, counts) to text.secondary; (c) raise it only under Increase Contrast (A22).
- Recommendation: (b) now, with (c). Decide light row 11 in the same pass.
- Waiting on Visar’s colour values.

### A3. The faintest text tiers fail in dark mode too (needs Visar)
- Area: Mode. Severity: Minor (Visible for the three content items). Screens: Iterate, Export, Library, sidebar, Wallpapers.
- Where and dark ratios: text.faint #55575c at 2.06 to 2.72 (sidebar shortcut glyphs SidebarView.swift:228, :245; LibraryInspector.swift:243 counts; WallpaperTonePicker.swift:138 numbers; WallpapersHomeView.swift:166); the #45474c family at 1.75 to 2.12 (code.gutter line numbers, library.empty.number, track.range.join: the "to" at KToneTrack.swift:225, 1.75 on the card); stage.number.selected #6b6d72 at 1.68 to 2.16 on the chosen segment (KStageSwitcher.swift:49); button.primary.shortcut #8a8c92 at 2.59 to 3.32 on the primary fill (KButtonStyle.swift:135).
- Prior coverage: light rows 1, 4, 5, 7, 8, 9 cover light only; A18 of audit 1 noted dark text.faint at 2.5.
- Options: (a) lift the dark values (the #45474c family and text.faint to text.hint’s dark value, stage.number.selected to text.secondary); (b) record the tiers as decoration.
- Recommendation: (a) for what reads as content: the "to", Export line numbers and the chosen stage number; (b) for shortcut glyphs, which repeat the menu.
- Waiting on Visar’s colour values.
- Decided: option B, Visar’s approved values. Fixed in 7bdecbc:
  - text.tertiary, a new role, dark #93959a (light #a1a3a8, text.faint’s), for every text use of text.faint: sidebar shortcut glyphs and recent ages, Library inspector counts, tone picker numbers, Wallpapers home ages, unselected stage numbers, two Curator placeholders. 4.54 to 6.15:1 on well, bg.panel, bg.card, card.top, nav.selected.top and panel.top. text.faint keeps #55575c for the Curator mood bars’ fill, its one decoration use. Under Increase Contrast text.tertiary takes text.secondary, as text.faint does.
  - code.gutter dark #45474c to #7d7f84: 4.71 on code.bg, 4.52 on bg.panel. library.empty.number, which followed it, keeps #45474c as a token of its own.
  - button.primary.shortcut dark #8a8c92 to #b9bbc1: 4.53 on the primary fill’s top, 5.82 on its bottom. compare.graph.node, which followed it and is a fill, keeps #8a8c92 as a token of its own.
  - Not in the approved list, so unchanged: library.empty.number (1.63 to 1.95), track.range.join (1.63 to 1.95), stage.number.selected (1.68 to 2.16).

### A4. status.ok as text is under 4.5:1 in light (needs Visar)
- Area: Mode. Severity: Minor. Screens: Apply (17, 46), Iterate tone inspector (14), Systemize (19, 47).
- Where: Colors.swift:138 (light #1f8a4c, the drawn value), used as text at ApplyView.swift:362 (grade "AA"), ToneSelectedViews.swift:200 and :356, SystemizeView.swift:342, SystemizeFailureViews.swift:236.
- Ratios: light 4.05 on bg.card, 4.23 on bg.panel, 3.81 on the well; dark 9.8 to 11.0.
- Fix: light #187a41 (4.99 on card, 5.20 on panel, 4.69 on the well); dots and icons keep passing. Needs Visar because #1f8a4c is drawn on 46 and 47.
- Waiting on Visar’s colour values.
- Decided: option B. Fixed in 7bdecbc: status.ok.text, a new role, light #007c3f (dark #7ddc9a, status.ok’s), for the text uses: the Apply grade, the tone inspector’s passing ratios and grades, and the Systemize dialog’s passing ratio. 4.62 on the well, 4.92 on bg.card, 5.13 on bg.panel and card.top, 5.31 on panel.top. status.ok keeps #1f8a4c for its dots and checks.

### A5. Peach text is under 4.5:1 in light (needs Visar)
- Area: Mode. Severity: Minor. Screens: Export code panel (21, 48); Compare (16).
- Where: code.value light #c46a3a (Colors.swift:315) at ExportView.swift:248: 3.59 on code.bg (dark 12.55). glow.from used as text for a rising delta at CompareView.swift:108: 3.55 on bg.card (dark 10.83).
- Fix: code.value light #a95729 (4.80 on code.bg, 4.76 on bg.card), and point CompareView.swift:108 at `KColor.codeValue`. Leave glow.from, which also starts the focus ring and glow gradient.
- Waiting on Visar’s colour values.
- Decided: option B. Fixed in 7bdecbc: code.value light #c46a3a to #b15928, 4.53 on code.bg. Not in the approved list, so unchanged: Compare’s rising delta stays on glow.from (3.55 on bg.card). #b15928 would read 4.49 there, under 4.5, so the delta was not pointed at code.value.

### A6. Describe it’s unknown words fail in both modes (needs Visar)
- Area: Mode. Severity: Minor. Screens: Wallpapers, Describe it (92, 93).
- Where: Colors.swift:462-463 (dark #5d5f65, light text.faint), used at WallpaperDescribeView.swift:223.
- Ratios: 2.64 dark, 2.52 light on the field. Not colour-only: the unknown words are also listed below in text.secondary (:130).
- Options: (a) text.hint (3.82, 3.54); (b) text.secondary with a dotted underline (6.68, 6.58). Recommendation: (b).
- Decided: Unknown words in Describe it use the secondary text colour only, with no underline of any kind. (Claude decided for Visar, fixes part 1.)
- Fixed in f3cf470: unknown words use text.secondary only, with no underline; the wallpaper.describe.unknown token is gone.

### A7. Off and empty control states are under 3:1 (needs Visar)
- Area: Mode. Severity: Minor. Screens: Settings, Export, Systemize, wallpaper inspector.
- Ratios (WCAG 1.4.11): toggle off, knob on track (KToggle.swift:76) 2.83 dark, 1.85 light; checkbox unchecked, well stroke on panel (KToggle.swift:119) 1.18, 1.25; Systemize radio off, track.scale.major on card (SystemizeFailureViews.swift:129) 2.43 dark (light 6.20); field borders (line on well) 1.23, 1.10.
- Prior coverage: F83 covers track.scale’s light value, not the dark radio.
- Recommendation: a 1 px text.hint border on the unchecked checkbox and the off radio (4.10 and 3.69 dark, 3.42 and 3.28 light); light toggle.off.knob #76787e (3.48 on the track); accept field borders, which fill and placeholder identify.
- Waiting on Visar’s colour values.
- Decided: option B. Fixed in 7bdecbc:
  - toggle.off.knob light #a7a9ae to #808287: 3.03 on the off track (bg.control), from 1.85.
  - checkbox.stroke, a new role, the unchecked checkbox’s outline only (KToggle.swift), drawn over the well fill. It starts from well.stroke (dark #242528, light #e2e2e5). Only OKLCH lightness changes, to the first step that reaches 3.00:1 on both surfaces of the one dialog it sits on (panel.top and bg.panel; screen 22):
    - dark #65666a: L 0.265 to 0.511, C 0.006, h 271.2 to 274.9 (hex rounding at C 0.006); 3.00 on panel.top, 3.16 on bg.panel (from 1.12 and 1.18).
    - light #929294: L 0.914 to 0.661, C 0.004 to 0.003 (hex rounding), h 286.3; 3.11 on panel.top, 3.00 on bg.panel (from 1.29 and 1.25).
  - Field borders unchanged: line and well.stroke keep their values in both modes (Visar). The dark toggle knob and the dark Systemize off radio were not in the approved list and keep their values (2.83 and 2.43).

### A8. White rings stay white in light where C56 and D106 fixed others
- Area: Mode. Severity: Minor (light). Screens: Iterate (14), Systemize failures (20), Image door (10), tone picker (84).
- Where: iterate.sample.ring, white 8% (Colors.swift:283), at ToneSelectedViews.swift:195 and SystemizeFailureViews.swift:289; image.thumb.ring (Colors.swift:248) at ImageDoorView.swift:348; wallpaper.chip.stroke on the tone picker’s chrome swatches (WallpaperTonePicker.swift:124, :329); the tone mark on the Selection card chip (WallpaperSelectionCard.swift:406), about 1.02:1 where it overhangs the light card.
- What the user sees: near-white samples, photos and swatches lose their edge on light cards.
- Fix: the first two take card.stroke.top’s light value (black 11%), as seed.field.ring does; the tone picker’s swatches use `wallpaperToneChipStroke` (D106). Chips over the preview keep their values (K3b).
- Fixed in 59a78b0: image.thumb.ring and iterate.sample.ring take card.stroke.top’s light value (black 11%); the tone picker’s swatches use wallpaper.tone.chip.stroke. No new values.

### A9. A wallpaper popover keeps the appearance it opened with
- Area: Mode. Severity: Minor. Screens: wallpaper popovers (84, 90).
- Where: WallpaperPopoverPanel.swift:104 sets `panel.appearance` from the parent’s at open (:288) and prewarm (:238); nothing updates it.
- What the user sees: a popover open while the appearance switches (Settings or the system’s auto mode) keeps the old mode until reopened. Medium confidence.
- Fix: `panel.appearance = nil`, so the child panel inherits from its parent window.
- Fixed in 59a78b0: the panel’s appearance is nil, so it follows the app’s (Settings sets NSApp.appearance) while open.

## Window

The tightest layout is 1320 × 760 (full sidebar and inspector: content 664 × 636), not 1200 (rail: 712 × 636). Most width tests measure 1200, 1440 and 2500 only; A12 and A13 come from that gap. Add 1320 to PanelFitTests.windows and the Group 7B, 11, 14 and 19 sizes.

### A10. Empty Your library cuts its ways cards
- Area: Window. Severity: Broken. Screen: Your library empty (36) at 1200 and 1320.
- Where: YourLibraryView.swift:565-571, a row of three cards at a fixed `.frame(width: M.emptyWaysWidth)` (820, Metrics.swift:1817); ShellView.swift:74 shows the inspector on Your library whenever its model exists, empty or not.
- Arithmetic: content 712 at 1200, so the row overhangs 54 a side, about 26 past the page scroll’s edge, which clips it; 664 at 1320, about 50 cut a side. Fine from 1440 (784).
- Prior coverage: F25’s test measured with `inspector: false`.
- Fix: no inspector on the empty Your library, as canvas 36 draws; and `.frame(maxWidth: M.emptyWaysWidth)` so the row can never exceed its column.
- Fixed in f3cf470: empty Your library shows no inspector, and the ways row keeps its 820 width.

### A11. The icon rail runs off the window in curator mode
- Area: Window. Severity: Broken (curator mode only). Screen: any page below 1320 wide and about 849 high.
- Where: SidebarView.swift:266-311, the rail’s column is a plain VStack; the full sidebar is wrapped in FitOrScroll (:88, :111, B107), the rail is not.
- Arithmetic: room 760 − 56 − 12 − 24 = 668; the rail needs 630 without curator mode, 757 with its divider and two items, 89 over. Start rides up under the toolbar row and Settings falls below the window.
- Fix: wrap the rail’s column in FitOrScroll, as the sidebar is.
- Fixed in f3cf470: the rail sits in FitOrScroll and scrolls when the window is too short.

### A12. Iterate’s colour map header does not fit from 1320 to about 1363 (needs Visar)
- Area: Window. Severity: Visible. Screen: Iterate (13) with the full sidebar.
- Where: IterateView.swift:710-722 (moodMinimum, mapCardWidth), ColourMap.swift:305-313 (header).
- Arithmetic: Mood keeps 444 (4 dials at 88, 16 apart, padding), so the map card gets 664 − 12 − 444 = 208 (176 inside); the header needs about 220 ("Colour map" 78, gap 8, the fixed "Chroma | Light" segmented 134), so the title is squeezed to about 34 pt. At 1200 the card is 256 and fits, the only size Group11Tests measures.
- Options: (a) below the header’s width, the segmented control moves under the title (ViewThatFits); (b) dial gap 8 when narrow (gains 24, not enough alone); (c) "C | L" with tooltips.
- Recommendation: (a), which keeps D20’s dials; add 1320 × 760 to the test.
- Decided: The colour map header’s segmented control moves under the title when it does not fit. (Claude decided for Visar, fixes part 1.)
- Fixed in f3cf470: the segmented control moves under the title when the row does not fit.

### A13. Iterate cards overflow at 9 to 12 tones (needs Visar)
- Area: Window. Severity: Visible (rare: split tones, Library palettes; Palette.toneRange is 1...12). Screen: Iterate (13, 56).
- Where: IterateView.swift:680-700.
- Arithmetic: the seven-tone card needs 71.2 (hex at mono 11 is 46.2 plus 12 a side). At 1320, 9 tones give 66.7; at 1200, 10 give 64 and 12 give 52; at 1440, 12 give 58. The fixed-size hex runs past the padding, and at 12 past the card; number and lock badge (39) overlap. Group7BTests checks 3 to 7 tones only.
- Options: (a) below the minimum, drop the hex as the values line already drops (ViewThatFits), and show the lock badge only on hover or when locked; (b) two rows above 9 tones.
- Recommendation: (a).
- Decided: Iterate tone cards drop the hex line when the card is too narrow (9 to 12 tones), keeping name and L C H. (Claude decided for Visar, fixes part 1.)
- Partly fixed in f3cf470: the hex line drops when it does not fit, keeping name and L C H. The number and lock badge row still needs a card of about 71 pt, so at 10 to 12 tones that row can still crowd.
- Still partly fixed after 59a78b0: on a card too narrow for the number and the lock badge, the number gives way, so the top row no longer overlaps from 9 to 11 tones. Left open: the compact L line (about 38 pt, a 62 pt card) runs past the padding at 11 and 12 tones at 1200 and 10 to 12 at 1320, and at 12 tones at 1320 the card (48 pt) is under the badge and padding (50). The decision keeps name and L C H, so closing it needs a smaller type or padding there, a layout change no canvas covers.
- Fixed in edb364f (decided by Claude for Visar): on a card too narrow for the L line (11 and 12 tones at 1200 x 760, 10 to 12 at 1320 x 760), that line goes on those cards only; the name and lock badge stay. Each card’s tooltip and VoiceOver label carry the name, hex, L, C and hue, and the inspector shows them as before. The badge keeps its full 26 pt; at 12 tones at 1320 x 760 (48 pt card) it uses a point of the padding a side and stays inside the card. AuditModes4dTests checks 6 to 12 tones at 1200 x 760, 1320 x 760 and 2500 x 1480 by measure; the ViewThatFits lines and the tooltip are checked by source.

### A14. Apply role cards cut their labels with no tooltip
- Area: Window. Severity: Visible. Screen: Apply (17, 51) at 1200 and 1320.
- Where: ApplyView.swift:170-195 (`.lineLimit(1)` at :191).
- Arithmetic: a card is (712 − 32) / 5 = 136 at 1200, leaving 51 for text (41 at 1320); "Background" at 11 pt needs about 58 ("Backgro…"), and tone names over about 7 letters at 13/600 are cut. Canvas 51 shows them whole.
- Fix: `.help("\(item.title): \(item.toneName)")` on the card. For Visar, optional: drop the chevron under about 150 wide (the whole card is the menu). Recommendation: both.
- Fixed in f3cf470: each role card has its whole text as a tooltip ("Background: Midnight harbour").

### A15. Names cut without a tooltip at the small sizes
- Area: Window. Severity: Minor. Screens: Iterate (13), toolbar, Your library (23), Start (02), Library (07, 68).
- Where: Iterate title IterateView.swift:261 (about 178 pt at 1200, 130 at 1320 with two tags); toolbar name ToolbarView.swift:172-182 (about 127 pt when the update pill shows; the tooltip says only "Rename"); Your library card name YourLibraryView.swift:363-364 (about 72 pt with "Exported" at 1200); Start Continue card StartView.swift:226-227; Library card LibraryView.swift:380-381; near-match names in a fixed 120 column LibraryView.swift:288.
- Fix: `.help(name)` on each, and "Rename \(name)" on the toolbar name, as I45 did for the From pill.
- Fixed in 59a78b0: the Iterate title, Your library, Start and Library card names, and the near-match names have their whole name as a tooltip; the toolbar name’s tooltip reads “Rename ‹name›”.

### A16. "New wallpaper" caption is cut up to about 1440
- Area: Window. Severity: Minor. Screen: Wallpapers home (85).
- Where: WallpapersHomeView.swift:123-127, "From the open palette or any in Your library" at 12 pt with `.lineLimit(1)`: needs about 255, the card is 227 at 1200, 211 at 1320, 251 at 1440.
- Fix: drop the line limit so it takes two lines (canvas 85 does not hold it to one).
- Fixed in 59a78b0: the caption takes up to two lines.

### A17. Grids keep fixed columns and strip heights on large displays (needs Visar)
- Area: Window. Severity: Visible. Screens: Library (07), Your library (23), Recently deleted, Topic (04), Wallpapers home (85).
- Where: LibraryView.swift:224 with Metrics.swift:756, :761 (3 columns, strip 58); YourLibraryView.swift:173, :652 with Metrics.swift:1761, :1766 (4 columns, 64); TopicView.swift:269 with Metrics.swift:553, :558 (4 columns, 150); WallpapersHomeView.swift:46-47 with MetricsWallpaper.swift:20, :24 (3 columns, thumbnail 156).
- Arithmetic at 2560 × 1440 (content 1904): Library cards 627 wide with a 58 strip (drawn 253); Your library 467 × 64; Topic 550 × 150; Wallpapers thumbnails 624 × 156, a 4:1 crop (drawn 251 × 156). At 3008 × 1692 Topic is 662 × 150 and Wallpapers 768 × 156. Group 19 fixed Start, Seed, Harmony, Image and Apply only.
- Options: (a) adaptive columns from the drawn card width (Library and Wallpapers about 250, Your library and Recently deleted about 187), with arrow keys reading the live column count; (b) cap the column at 1440 as Start does; (c) grow strip heights with width, as Seed does (C57).
- Recommendation: (a) for Library, Your library, Recently deleted and Wallpapers; (c), capped at 2×, for Topic, whose 4 × 2 grid and 1 to 8 keys stay.
- Decided: Library, Your library, Recently deleted and Wallpapers home grids use adaptive columns on large displays, keeping the drawn card size and gaps. (Claude decided for Visar, fixes part 1.)
- Fixed in f3cf470: Library, Your library, Recently deleted and Wallpapers home add columns at the drawn card width; never fewer than drawn, and the arrow keys follow the live count.

### A18. Mood dials grow without limit (needs Visar)
- Area: Window. Severity: Minor. Screen: Iterate (13) on large displays.
- Where: IterateView.swift:781-785. D39 decided "larger where the card allows" with no cap.
- Arithmetic: about 320 across at 2560 × 1440 (3.6× the drawn 88), about 432 at 3008 × 1692 with the value near 39 pt.
- Options: (a) cap at 2× (176), as Harmony and Seed; (b) 1.5×, as Apply; (c) keep. Recommendation: (a).
- Decided: Mood dials cap at twice their drawn size. (Claude decided for Visar, fixes part 1.)
- Fixed in f3cf470: the dials stop at twice the drawn 88 (176).
- Undone: the cap reverted Visar’s own decision (commit 8cfc8a8, big dials, no maximum), which beats the canvas and Claude’s call. The dials grow with the card again; `VisarDecisionsTests` keeps it so.

## Access

### A19. Toasts, undo and results are never announced
- Area: Access. Severity: Visible (near Broken for error toasts, the only sign a step failed). Screens: all.
- Where: ToastCenter.swift:54 (`push` posts nothing); the toast views only add `.updatesFrequently` (ToneSelectedViews.swift:229, ExportDialogs.swift:290, WallpaperOutputViews.swift:401); UndoPlace.swift:132 (undo, redo). The one announcement in the app is ImageDrop.swift:200.
- What the user hears: nothing for "Copied #3a5f9c", "Couldn’t open the palette", "Exported 4 files", a shuffle with nothing new, what an undo reverted, or an inline name error.
- Fix: in `ToastCenter.push`, post `AccessibilityNotification.Announcement` with the toast’s text (high priority for `.error`); announce "Undo <title>" and "Redo <title>" in UndoPlace; announce when Topic, Image and Library results arrive, and inline errors when they appear.
- Fixed in f3cf470: toasts are announced (errors at high priority), undo and redo say the action, and Topic and Image results say what came back.

### A20. Problem toasts on Wallpapers home vanish after 4 s with no close button
- Area: Access. Severity: Visible. Screen: Wallpapers home (85), Set as desktop.
- Where: ShellView.swift:498-500 pushes every `.wallpaper(toast)` as `kind: .info`; the `.problem` toasts come from WallpapersModel+Output.swift:160, :164, :166.
- What the user can’t do: reach "Open Desktop settings" or "Use 4096 × 4096" by Tab or VoiceOver in 4 s; only mouse hover pauses the timer. I42 (problem toasts stay until closed) was built only for the editor.
- Fix: `kind: toast.kind == .problem ? .error : .info`, and the close button on `WallpaperToastView` in the stack, as the editor’s toast has.
- Fixed in f3cf470: a problem toast on Wallpapers home is an error toast, with a close button, and stays until closed, as in the editor.

### A21. Selection moved by arrow keys is silent
- Area: Access. Severity: Visible (field-driven lists), Minor (grids). Screens: command palette (24), wallpaper palette menu (90), Library filter (69), the card grids.
- Where: CommandPalette.swift:431-434, WallpaperPaletteMenu.swift:98-99, LibraryView.swift:633 (the arrows move a selection while the search field keeps focus); grids LibraryView.swift:126, TopicView.swift:85, SeedDoorView.swift:117, YourLibraryView.swift:111.
- What the user hears: the search field, never the row Return will run.
- Fix: on a selection change, announce the row’s title and shortcut; in the grids, the selected card’s label.
- Fixed in f3cf470: the command palette, the wallpaper palette menu, Library filter menus, the grids, Seed and Topic say the newly selected item.

### A22. Increase Contrast does nothing (needs Visar)
- Area: Access. Severity: Visible. Screens: all.
- Where: nothing in App reads `colorSchemeContrast` or `accessibilityDisplayShouldIncreaseContrast`; ColorToken.nsColor (Colors.swift:74-79) matches only darkAqua and aqua. docs/06-screens-flows.md:478 says the app respects Increase Contrast.
- What the user sees: hairlines stay at about 1.2:1 (line on bg.panel 1.21 dark, 1.23 light), hint text below 4.5:1 (A2), off states below 3:1 (A7).
- Options: (a) high-contrast values in the same dynamic provider for a few roles: text.hint and text.faint take text.secondary; line, well.stroke and swatch.stroke take seed.swatch.ring; control borders take text.hint; (b) a full increased-contrast value on every token; (c) drop the claim from doc 06.
- Recommendation: (a).
- Waiting on Visar’s colour values.
- Decided: option (a). (Visar.) Fixed in c547b5d: under Increase Contrast, text.hint and text.faint take text.secondary (7.17 on bg.panel dark, 6.36 light), line, well.stroke and swatch.stroke take seed.swatch.ring (lines on bg.panel 1.64 dark, 1.43 light, from 1.21 and 1.23), and the Systemize off radio takes text.hint. Aliases follow. Existing values only.

### A23. Pass and fail shown by colour alone
- Area: Access. Severity: Visible. Screens: Iterate (14), Systemize (19, 20), Apply (18). Breaks docs/06-screens-flows.md:477.
- Where: the "in use" ratio ToneSelectedViews.swift:199-200 (green at 4.5 or more, warn below, no word; VoiceOver reads "label 3.21"); Systemize token rows SystemizeView.swift:357 (the row’s icon says "not all pass" without saying which mode); the contrast matrix SystemizeView.swift:404, :414 (a failing cell without a fix button is colour only, and its `help` is not its label); Apply role shuffle figures ApplyView.swift:320, :327.
- Fix: a second cue on failure (the alert icon, as on token rows, or "fails"), and "passes AA" or "fails AA" in each accessibility label; in the matrix, the cell’s help text as its label.
- Fixed in f3cf470: a failing figure carries a warning mark beside its colour (Iterate in use, Systemize ratios and matrix, Apply shuffle), and VoiceOver hears "passes" or "fails".

### A24. Iterate’s contrast grid reads as bare numbers
- Area: Access. Severity: Visible. Screen: Iterate palette inspector (13).
- Where: ToneSelectedViews.swift:529 (grid), :560-576 (cell): no labels; header dots are unlabelled shapes; under 3:1 is shown by opacity alone.
- What the user hears: "4.5, 2.1, 7.0 …" with no tones.
- Fix: label each cell "<row tone> on <column tone>, 4.5 to 1" (plus "below 3 to 1" when dimmed); hide or name the header dots; each row an element with `children: .contain`.
- Fixed in f3cf470: each cell reads "Sand on Dusk, 8.2 to 1", with "below 3 to 1" when faded; the header dots are hidden.

### A25. Image door pins and Pick spot need the mouse
- Area: Access. Severity: Visible. Screen: Image door result (10, 27).
- Where: ImageDoorView.swift:649-654 (a tap on the image picks a spot), 785-820 (pin drag), 821-824 (the pin’s only action selects it, labelled with the name). Page keys at 54-64 are Return and R only.
- What the user can’t do: re-sample a tone elsewhere or add one from a chosen spot by keyboard or VoiceOver.
- Fix: arrow keys nudge the selected pin (Shift ×10), committing as the rulers do; "Move left, right, up, down" accessibility actions on pins, as wallpaper elements have; the pin’s value its hex and position.
- Fixed in f3cf470: the arrow keys move the selected pin by 1% of the photo (Shift 10%), VoiceOver has Move left, right, up and down, and each pin speaks its colour and place.

### A26. The Harmony wheel’s exact hue is mouse-only
- Area: Access. Severity: Visible. Screen: Harmony (12b).
- Where: KHarmonyWheel.swift:233 (`children: .ignore` over the drawing hides the value field) and 352-358 (the field opens only on a click on the digits). Keyboard and VoiceOver steps are 3.6° (:14).
- Fix: Return or a digit on the focused wheel opens the field; `.accessibilityAction(named: "Type a base hue")`. Drop the value repeated in the label ("Triad on 120 degrees" plus value "120°").
- Fixed in f3cf470: Return or a digit on the focused wheel opens the hue field; VoiceOver has "Type a base hue"; the hue is said once, as the value.

### A27. Reordering is drag-only
- Area: Access. Severity: Visible. Screens: Your library (23) palettes in a project and projects; wallpaper inspector tone order (73).
- Where: YourLibraryView.swift:212, :250; WallpaperInspectorView.swift:606. The Curator already has "Move up" and "Move left" (CollectionsEditorView.swift:134, :161).
- Fix: "Move earlier" and "Move later" in the context menu and as `accessibilityAction(named:)`; optionally Option-Command-arrow.
- Fixed in f3cf470: "Move earlier" and "Move later" in the context menu and as VoiceOver actions, for palettes in a project, projects, and wallpaper tones.

### A28. The Systemize lightness chart gives VoiceOver no values
- Area: Access. Severity: Minor (a per-step ruler exists in the token inspector, SystemizeInspectorView.swift:343). Screen: Systemize (19, 66).
- Where: SystemizeInspectorView.swift:504-516 (drag), 545-546 (label only: "Lightness per step").
- Fix: one adjustable child per step ("fuji.300, lightness 0.82") calling `onCommit`, or at least a value listing the steps.
- Fixed in 59a78b0: one adjustable element per step (“fuji.300”, “lightness 0.82”), 0.01 a step; the palette’s own tone says so and stays put.

### A29. The colour map has no values
- Area: Access. Severity: Minor (the H, C, L rulers are the alternative). Screen: Iterate (13).
- Where: ColourMap.swift:364-386 ("Colour map of the 6 tones by hue and chroma").
- Fix: one child per dot ("Sunrise, hue 42, chroma 0.14") with a select action.
- Fixed in 59a78b0: one element per dot (“Sunrise, hue 42, chroma 0.140”, or lightness on the lightness view) that selects its tone.

### A30. Library’s temperature range is drag-only
- Area: Access. Severity: Minor (band rows remain). Screen: Library filter (69).
- Where: LibraryView.swift:505-527 (the track is `accessibilityHidden`).
- Fix: two adjustable ends, or "Widen" and "Narrow" actions.
- Fixed in 59a78b0: “Cool end” and “Warm end”, each adjustable 0.1 a step; the ends never cross.

### A31. Mood dial reset is double-click only
- Area: Access. Severity: Minor. Screen: Iterate (13).
- Where: IterateView.swift:817; the accessibility block at 836-845 has no reset.
- Fix: `.accessibilityAction(named: "Reset")`, and Delete on the focused dial.
- Fixed in 59a78b0: a VoiceOver Reset action, and Delete or forward delete on the focused dial.

### A32. A "mixed" ruler speaks a number
- Area: Access. Severity: Minor. Screens: tone picker (84), Selection card (73).
- Where: KCompactRuler.swift:87 speaks `spec.format.string(model.value)` while the visible value is `valueText` (:49), set to "mixed" at WallpaperTonePicker.swift:292 and WallpaperSelectionCard.swift:152.
- Fix: `.accessibilityValue(valueText ?? spec.format.string(model.value))`.
- Fixed in 59a78b0: VoiceOver says the shown value, “mixed” included.

### A33. Rulers read their name and value twice
- Area: Access. Severity: Minor. Screens: every ruler.
- Where: KRuler.swift:155, :158; KCompactRuler.swift:47, :49.
- What the user hears: "Grain", "12", then "Grain, 12, adjustable".
- Fix: hide the header’s name and value texts; the well carries both.
- Fixed in 59a78b0: the header’s name and value are hidden from VoiceOver; the well says both once. The stepper’s buttons stay.

### A34. "Keep text readable" is a button that does nothing
- Area: Access. Severity: Minor. Screen: Apply (17).
- Where: ApplyView.swift:236-242, `Button {}` with `allowsHitTesting(false)` and `.isSelected`.
- What the user hears: "Keep text readable, selected, button"; pressing does nothing, and it is a Tab stop under Full Keyboard Access.
- Fix: draw it as a label with the same style ("Keep text readable, always on"), no button trait.
- Fixed in 59a78b0: drawn as before, but no Tab stop and no button trait; VoiceOver reads “Keep text readable, always on”.

### A35. Swatch labels leave out the colour
- Area: Access. Severity: Minor. Screens: Seed (11), Image door (10). Doc 06 8: a swatch speaks its name, then L, C, H, role and lock.
- Where: SeedDoorView.swift:138 ("5 tones, the seed locked", unlike Harmony’s hex list, HarmonyDoorView.swift:343-344); ImageDoorView.swift:906 (name and coverage); ImageDoorView.swift:823 (pin, name only).
- Fix: hex (or L, C, H) as the accessibility value, as Harmony does.
- Fixed in 59a78b0: Seed strips and Image door cards say their hex values, as Harmony does; Image door pins already did (A25).

### A36. Card labels and traits sit on containers
- Area: Access. Severity: Minor (medium confidence; confirm with Accessibility Inspector). Screens: Image door (10), Seed (11), Iterate (13).
- Where: ImageDoorView.swift:906-907 puts the card’s label after an overlay holding the Unlock button, so it may override "Unlock <name>"; SeedDoorView.swift:162-163 card tap with no button trait or action, and `.isSelected` spreading to children; IterateView.swift:508-510 the tone card has `.isButton` with no `accessibilityAction`.
- Fix: label the card inside its main button, before the overlay; give the Seed and Iterate cards `.accessibilityAction { select }`.
- Fixed in 59a78b0: the Image door card’s label sits on its own button, before the Unlock overlay; Seed cards are one container with a select action and their selected state; Iterate cards have the action their button trait promises.

### A37. Reduce Transparency is not read
- Area: Access. Severity: Minor. Screens: Image door (10), wallpaper editor (73).
- Where: image.pin.label at 0.78 (Colors.swift:253), the wallpaper chip at 0.92 (:439), the wallpaper toast at 0.94 (:449).
- Fix: opaque fills when `accessibilityReduceTransparency` is on.
- Fixed in 59a78b0: under Reduce Transparency, image.pin.label, wallpaper.chip.fill and wallpaper.toast.fill are opaque, taking existing values (bg.window and panel.top; wallpaper.handle.knob; bg.panel). No new values.

### A38. Shortcut hints are single letters
- Area: Access. Severity: Minor. Screens: Seed (11), Image door (09), Start (02), Library (07).
- Where: `.accessibilityHint("I")` at SeedDoorView.swift:59 and ImageDoorView.swift:164; "Return" at StartView.swift:86, LibraryInspector.swift:138 and others.
- What the user hears: the hint "I", like the pronoun.
- Fix: "Shortcut: I", or `.keyboardShortcut`, which VoiceOver speaks.
- Fixed in 59a78b0: key hints read “Shortcut: I”, “Shortcut: Return”, “Shortcut: Command K”.

## Copy

### A39. Token name errors use straight double quotes
- Area: Copy. Severity: Visible. Screens: Systemize rename and New token (67), Export prefix and selector fields (21).
- Where: Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift:416, 417, 419, 422, 423, 424, shown via PaletteSession+Systemize.swift:529, +Export.swift:176 and +Failures.swift:520. Example: `"\"\(name)\" is already in use."`.
- Fix: `\u{201C}…\u{201D}` around names, as StoreError does (StoreTypes.swift:66): "“\(name)” is already in use." Keep `[data-theme="dark"]` in :423 straight; it is code.
- Fixed in f3cf470: names are quoted “like this”; the selector example stays code.

### A40. Store errors open "could not" and "cannot", and show decoder text
- Area: Copy. Severity: Minor. Screens: Your library toasts and message line (23), Export (21).
- Where: Packages/KoppsaStore/Sources/KoppsaStore/StoreTypes.swift:62, 63, 71; PaletteStore.swift:149, 152 (shown via YourLibraryModel.swift:230, 544, 628, 1065 and PaletteSession+ExportWrite.swift:310). PaletteStore.swift:144, 148 put `debugDescription` into the toast.
- Fix: "The file couldn’t be saved: …", "The file couldn’t be saved here: …", "The thumbnail couldn’t be written.", "\(file) can’t be read."; for damage, "\(file) is damaged." with the detail kept in the log.
- Fixed in 59a78b0: “couldn’t” and “can’t” throughout the store’s messages; damaged files read “palette.json is damaged.” with the decoder’s detail in the log.

### A41. "Saved … ago" follows the Mac’s language
- Area: Copy. Severity: Visible (on non-English Macs). Screen: Iterate tone inspector (14).
- Where: ToneSelectedViews.swift:453, `"Saved " + RelativeDateTimeFormatter().localizedString(…)` with no locale; every other date fixes it (UpdateChecker.swift:321, :332; SidebarModel.swift:28; StartModel.swift:143; WallpaperAccessibility.swift:196-198).
- What the user sees: "Saved vor 2 Minuten" on a German Mac.
- Fix: a formatter with the app’s fixed locale, as WallpaperAccessibility.swift:196-198 builds it.
- Fixed in f3cf470: every date, relative time and file size uses the app’s language (English), whatever the Mac’s.

### A42. British spelling and dates against the US rule (needs Visar)
- Area: Copy. Severity: Visible. Screens: all, exports, library data, release notes.
- Where: 92 string literals with "colour" (Settings "Colour" and "Colour format", SettingsCopy.swift:13, 68; About tagline :118; menu "New from seed colour", KoppsaMenus.swift:35; colors.md "# Colour system", MarkdownExporter.swift:50-62; CSS header "Some colours are outside sRGB", Formatting.swift:97), "Centre" (WallpaperInspectorView.swift:375, 398; WallpaperAccessibility.swift:77; WallpaperSelectionCard.swift:75), "Neighbours" (ImageInspector.swift:34), "licence" (SettingsCopy.swift:128), "Help centre" (PaletteSession+Apply.swift:273), the library palette "Harbour fog", release notes 1.0.0.md:1, 5. Verbs use -ize (Systemize): Oxford spelling. Dates are fixed en_GB ("18 Dec", 24-hour "today at 20:58").
- The app is consistent; it does not mix.
- Options: (a) keep British/Oxford and record it as the house style; (b) switch to US everywhere: color, center, neighbor, license, Help center, "Harbor fog" (a library rename), "Dec 18", possibly a 12-hour clock: about 100 strings plus exports, release notes, library data and golden test files.
- Recommendation: (a), since a partial switch is worse than either; if the US rule binds, do (b) in one pass.
- Waiting on Visar’s spelling decision.
- Decided: (a), British with -ize (Oxford) is the house style. (Visar.) Recorded in docs/06-screens-flows.md section 9 in c547b5d; no strings change.

### A43. "your library" in lowercase, and "the library"
- Area: Copy. Severity: Minor. Screens: Library inspector (07), Start (02).
- Where: LibraryInspector.swift:34, 36 "Add to your library", :93 "In your library", against "Added \(name) to Your library" (LibraryModel.swift:723) and the sidebar; StartView.swift:200 "…or find it in the library." against WallpapersModel.swift:300 "…Your library or the Library…".
- Fix: "Add to Your library", "In Your library"; "Couldn’t open \(name). Try again, or find it in Library."
- Fixed in 59a78b0: “Add to Your library”, “In Your library”, and “…or find it in Library.”

### A44. One failure, two wordings
- Area: Copy. Severity: Minor. Screens: Library (07), Wallpapers (85).
- Where: LibraryInspector.swift:110, :178 "Couldn’t add it to Your library." against WallpapersModel.swift:260 "Couldn’t add the palette to Your library".
- Fix: "Couldn’t add the palette to Your library" at all three, no period, as the other one-clause failure toasts.
- Fixed in 59a78b0: “Couldn’t add the palette to Your library” at all three, one shared string.

### A45. The shortcuts sheet names actions differently from the menu
- Area: Copy. Severity: Minor. Screen: Keyboard shortcuts (37).
- Where: Shortcuts.swift:360 "Save this version", :361 "Duplicate palette", :380 "Shuffle within the mood", against KoppsaMenus.swift:40 "Save version", "Duplicate", :54 "Shuffle within mood". The History button keeps "Save this version" (26, D46).
- Fix: the sheet uses the menu titles exactly; screen 37 is updated to match.
- Fixed in 59a78b0: the sheet reads “Save version”, “Duplicate” and “Shuffle within mood”, as the menu. Screen 37 still shows the old titles; the canvas needs the same change.

### A46. "New project…" opens no dialog
- Area: Copy. Severity: Minor. Screen: Your library card menu, Move to project (59).
- Where: YourLibraryView.swift:29; it creates the project with an inline rename (YourLibraryModel.swift:576-590), as the toolbar’s "New project" (:151) does.
- Fix: "New project".
- Fixed in 59a78b0: “New project”.

### A47. One button has an ellipsis
- Area: Copy. Severity: Minor. Screen: Curator (29).
- Where: CuratorView.swift:412 "Choose folder…"; every other button that opens a panel has none ("Choose", SettingsCopy.swift:67; "Choose file", ImageDoorView.swift:150; "Choose folder again", ExportDialogs.swift:261; "New token", SystemizeView.swift:33, whose menu item is "New token…").
- Fix: "Choose folder". The rule: menu items that open a dialog take the ellipsis, buttons never do.
- Fixed in 59a78b0: “Choose folder”.

### A48. Tooltip key hints mix glyphs and words
- Area: Copy. Severity: Minor. Screens: wallpaper editor (73), Iterate (13).
- Where: words at WallpaperHandlesOverlay.swift:457 and WallpaperSelectionCard.swift:435 "Change tone (Return)"; glyphs elsewhere: IterateView.swift:227 "Add tone (⌘=)", WallpaperSelectionCard.swift:377 "Remove (⌫)".
- Fix: "Change tone (↵)" at both. Keep "New seed (Space)", which has no standard glyph.
- Fixed in 59a78b0: “Change tone (↵)” at both.

### A49. The Language note contradicts its tooltip (needs Visar)
- Area: Copy. Severity: Minor. Screen: Settings General (30).
- Where: SettingsCopy.swift:38 note "Follows your Mac for now. More languages later." against :40 tooltip "Koppsa is in English only for now. It will follow your Mac when more languages come."
- Options: (a) note "English only for now. More languages later."; (b) keep screen 30’s text and change the tooltip. Recommendation: (a); the note says what the app does.
- Decided: The Settings Language note reads “English only for now. More languages later.” (Claude decided for Visar, fixes part 1.)
- Fixed in f3cf470: the note reads “English only for now. More languages later.”

### A50. Curator messages use straight single quotes, and "can not"
- Area: Copy. Severity: Minor (curator mode only). Screen: Curator (29).
- Where: Validation.swift:89, 92, 104, 148, 152, 154, 158, 199, 202, 207, 247, 249, 250, 309, 310, 315, 317, 322, 335; LibrarySource.swift:61, 63, 65. Example: `"id '\(f.id)' was retired and cannot be reused"`. CuratorView.swift:514 has an "OK" button.
- Fix: curly double quotes and "can’t"; change CollectionsEditorView.swift:126, which matches on the quoted id, in the same edit; "Done" for "OK".
- Fixed in 59a78b0: curly double quotes and “can’t” in every Curator message; the Collections editor matches the new quotes; “Done” for “OK”.

### A51. Release notes leave out Wallpapers
- Area: Copy. Severity: Minor. Place: docs/release-notes/1.0.0.md.
- What the reader sees: 1.0’s notes say nothing of Wallpapers, which ships in 1.0 (K5a).
- Fix: a line for Wallpapers: making one from any palette, the forms, and setting it as the desktop.
- Fixed in 59a78b0: a Wallpapers line in docs/release-notes/1.0.0.md.

### A52. The first-launch topic names a real place (needs Visar)
- Area: Copy. Severity: Minor. Screens: Start first launch (01), Seed (11).
- Where: StartModel.swift:78 "mount fuji at dawn"; the Seed door’s Fuji tone (Fixtures.fujiDawn). The rule names people, brands and companies; places are not listed, but ApplyCopy’s comment (PaletteSession+Apply.swift:211) says that content avoids places.
- Options: (a) keep it: doc 07 4 gives it, and "mount fuji" is in the vocabulary; (b) an invented scene, such as "a mountain at dawn".
- Recommendation: (a).
- Decided: Keep “mount fuji at dawn” on first launch. (Claude decided for Visar, fixes part 1.)
- Decided: no change; the text stays.

## Known and waiting (light-mode-colours.md, rows 1 to 27)

Still open, values unchanged, ratios confirmed: status.warn 1.61 to 2.05, danger.text 2.29 to 2.90, glow.to 1.52 to 1.93, text.hint 2.79 to 3.54 (see A2), text.faint 1.99 to 2.52, primary shortcut 2.27 to 2.75, stage number selected 1.35 to 1.64, code.gutter 1.90, the "to" 1.88, library numbers 1.83, compare.delta.down 1.59, handle ring 1.02 to 1.06, primary button and selected segment fills 1.03 to 1.17 on light grounds, the anchor dot, thinking.mid, temperature stops, danger.fill, the fail disc, the scrim and the washes. The focus ring’s lilac end is 1.87:1 in light (F82).

New uses under those rows since the list was written: status.warn at WallpaperOutputViews.swift:141, :376; danger.text at SeedDoorView.swift:46, WallpaperManageViews.swift:163, :169, and as the invalid-field border at WallpaperTonePicker.swift:371 (2.69, under the 3:1 a border needs). For row 3, the D1/E28 rule (selection rings in text.primary, 16.4 to 17.1:1) would also settle the glow.to rings at SystemizeView.swift:143, :188, SystemizeFailureViews.swift:430 and YourLibraryView.swift:429, with no new colour.

## Checked and clean

Mode
- No hardcoded colours in the UI: no `.white`, `.black`, `Color.gray`, `Color(red:)` or `.shadow(`; every `RGBA(`, `CGColor(` and `NSColor(` outside Colors.swift builds a palette or tone colour.
- `fixedDark` drop state (ImageDrop.swift:181-220) is fixed throughout: title 10.98, detail 4.78 over light chrome.
- On-image elements keep their values in both modes, as decided (K3b, K5a): wallpaper chips (title 13.42, value 5.85 or more on a light ground), handles, guides, crop frames, the "stands out" tag (8.31 or more), lock badges; apply.*.ring, marker.*, track.scale.* are drawn on 45 and 46 (F83).
- `same` and `overlay` tokens match their use: panel washes, window.glow, seed.lock.icon, danger.label (white on danger.fill, 4.80 both modes), wheel.tick, start.ring.mask, harmony.hairline.peach.
- Text pairs passing in both modes: selection outline 14.8 to 17.1; menu text 16.5 and 17.1; chosen menu row 12.4 and 14.4; toast text 14.8 and 16.4; primary label 7.9 to 17.7; ghost label 13.6 and 14.9; segmented unselected 7.30 and 5.73, selected 7.91 and 17.7; text.secondary 5.19 to 7.79 on every surface; code names 10.5 and 5.54; code text 7.48 and 6.15; image pin label 15.67 and 17.72.
- Canvas and bitmap drawing resolves colours by scheme (colour map, dial, rulers, tone track, harmony ring). The Apply preview forcing dark (PaletteSession+Apply.swift:679) is deliberate.
- The appearance setting (AppSettings.swift:186) sets NSApp.appearance and every token follows it.
- App icon: one ink fill with a dark specialization of the same value, as the Icon board draws ("paper on ink"); tinted and clear are system-derived; the fallback tile was fixed (D90); About’s tile follows the appearance.
- Tooltips are system tooltips and adapt.

Window
- Minimum 1200 × 760, set three ways: ShellView.swift:367, KoppsaApp.swift:50 (`.contentMinSize`), WindowChrome.swift:83. Default 1440 × 900.
- Rail below 1320, full sidebar from 1320 inclusive (ShellLayout.swift:14-16, ShellTests.swift:47-50).
- Toolbar fits at 1200 (ToolbarRowLayout); the name is cut only with the update pill (A15).
- Inspectors are 320 and FitOrScroll at every size (MainArea.swift:204-226).
- Every page fits or scrolls as a whole (MainArea.pageScroll); the only inner scroll is Export’s code panel, as decided.
- Dialogs and sheets fit: Export 520 to 560, New token 560, Update 540, Command palette 640 with its list capped to the window, Shortcuts min(1360, window − 48) (A80); the wallpaper popovers and the Library filter use the panel host, which keeps them on screen and scrolls tall ones.
- At 1320: Iterate cards for 3 to 8 tones, the Mood card’s Shuffle row, Start doors (190) and Continue cards (240), Apply’s header, Systemize ramps, Export’s tabs (ViewThatFits), Topic’s lens bar, Library’s filter bar, proposal labels.
- Earlier adaptive fixes hold: Image tone names (I46), the Curator card (I47, B106), the wallpaper editor header (I45), form strip labels.
- Large displays: Start (1440), Seed, Harmony (2×), Apply (1.5×), Image thumbnails and the colour map card (520) are capped; no button stretches across a wide area; sidebar and inspector are fixed widths.
- The rail at 760 without curator mode uses 630 of 668.

Access
- No icon-only button without a label; `Icon` is always hidden; every `TextField("")` has a label.
- Adjustable controls have label, value and adjustable action: KRuler, KCompactRuler, KToneTrack markers (with select and isSelected), Mood dials, the harmony wheel, wallpaper elements (WallpaperAccessibility.swift:251-278). KToggle has the toggle trait and On/Off; KSegmented and KStageSwitcher have button, selected and action, with a group label.
- Clickable cards in Library, Topic, Your library, Wallpapers home, History and the command palette have the button trait and an action (except A36).
- Headers marked (125 uses); decorative images hidden.
- Dialogs are modal with labels; default and cancel actions, dialog focus and Esc order as in audit 2 (I61, I83).
- Reduce Motion honoured app-wide (KMotion, KInteraction.motion), the pin pulse and toggle knob included (I55, I56).
- No materials or blur; the dialog scrim is a scrim.
- Selection is never colour only: outlines, the selected trait, bolder segment text.
- Text: every style is `Font.custom(…, fixedSize:)` (Typography.swift:53), so system text and sidebar sizes change nothing and nothing clips; the sidebar is custom, so "Sidebar icon size" does not apply.
- Reading order needs no sort priorities: overlays follow the page, inspectors follow the main area.
- Not deeply audited: the Curator, Visar’s internal tool, which labels its rows, chips and states.

Copy
- No em dashes in the app, packages (exporters included), release notes, the DMG scripts, library JSON or LICENSE-LIBRARY.md. En dashes appear only as an empty-cell mark (MarkdownExporter.swift:75, :91; SystemizeView.swift:417) and in ranges.
- No tracked uppercase: no `.textCase(.uppercase)`, no small caps; tracking is the type scale’s negative tracking; the one caps string is the hex-case option "UPPERCASE" (AppSettings.swift:71), which shows what it picks.
- No straight apostrophes in app strings; "Couldn’t", "can’t", "What’s" are curly (I66, D5); app quotation marks are curly.
- OKLab and its author appear only in code identifiers; the UI shows "oklch" only as the CSS format option and "OKLCH" only in exported files.
- No GitHub in update copy; the button and command read "Download update" (UpdateViews.swift:144, CommandPalette.swift:271); downloads come from koppsa.com (release.sh:18). The only GitHub line is the Geist font licence’s copyright (OFL.txt:1).
- No shadows (the wallpaper popover sets `hasShadow` false), no leading accent stripes, no accent lines under tiles; the one `.underline()` (ExportInspectorView.swift:50) is the inline "Review" link in Export’s warning line, not a menu or navigation (doc 06:491).
- Action wording: "Make a wallpaper" everywhere ("New wallpaper from this palette" in File is decided, D85); Delete for whole items and Remove for parts; Restore, "Delete now" and "Delete … permanently?" in Recently deleted (F36); failures open "Couldn’t" in the app (the "Cannot" strings are log-only; A40 covers the store’s); "Copied ‹thing›" throughout (I66); "Open" and "Open in Iterate" follow the canvases (D111).
- Menu ellipses: "Check for updates…", "Settings…", "New from image…", "Export…", "Export wallpaper…", "New token…", "Change palette…", "Custom size…", "Save as preset…", "Rename preset…" each open a panel or dialog.
- Info.plist, About and the DMG (window "Koppsa 1.0", D88; "Drag Koppsa into Applications") are clean.
- Invented data: library palette names, vocabulary, industries, collections and wallpaper words name no brands; Apply’s sample app and initials are invented; the Start greeting uses the Mac account’s first name at run time, nothing hard-coded. Exported dates are ISO.
