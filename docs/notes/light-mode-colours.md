# Light mode colours waiting for design values

Koppsa is fully usable in dark mode; every value below affects light mode only.

Groups 6, 20 and 21 of `docs/notes/interaction-audit.md`. These light-mode colours have no value of their own, are marked
TODO(design light) in `App/DesignSystem/Colors.swift`, or fail contrast. The app keeps its current values; the new
values are for design to choose. Nothing here proposes a value.

- **Contrast** is the WCAG 2 ratio, worked out from the values in `Colors.swift`. Where a colour sits on more than
  one surface, the range covers the surfaces it sits on.
- **Minimum:** 4.5:1 for text under 18 pt, 3:1 for large text, icons and UI borders that carry meaning. "–" means no
  minimum applies (tints, veils).
- **Order:** unreadable text first (lowest ratio first, with ties broken by how many places use the colour), then
  text close to its minimum, then icons and UI marks, then colours that pass or have no minimum but still need a
  light value.

Light surfaces used below: `bg.window` #f3f3f4, `bg.panel` #fbfbfb, `bg.card` #f6f6f7, `code.bg` #f7f7f8, and the
primary button and selected segment gradient `button.primary.top` #ffffff to `button.primary.bottom` #e9e9ec.

| # | Token | Where it is used (screens) | Current light value | Sits on | Contrast now | Minimum | Note |
|---|---|---|---|---|---|---|---|
| 1 | `stage.number.selected` | Selected stage's number in the stage switcher (13, 17, 19, 21, light 45 to 48) | #c9cacd | selected segment #ffffff to #e9e9ec | 1.35 to 1.64:1 | 4.5:1 | Text. Has a light value, but it is too pale. |
| 2 | `compare.delta.down` | Compare, the figure below main's (16) | #a9c7f9 (dark value, TODO(design light)) | `bg.card` #f6f6f7 | 1.59:1 | 4.5:1 | Text. No light value. |
| 3 | `glow.to` | Split bracket label (45, 57); selection rings in Systemize (19, 20, 47); Your library rename ring (61); dial gradient end | #ceacf7 (same in both modes) | `bg.panel` #fbfbfb, `bg.card` #f6f6f7 | 1.79 to 1.87:1 | 4.5:1 (the bracket label); 3:1 (the rings) | Used both as text and as a selection ring (E66, D71). |
| 4 | `library.empty.number` (alias of `code.gutter`) | Your library empty state, the slot numbers 01 to 05 (36) | #b4b6bb | `bg.window` #f3f3f4, `bg.panel` #fbfbfb | 1.83 to 1.96:1 | 4.5:1 | Text. Follows `code.gutter` (row 7). |
| 5 | `track.range.join` | The "to" between the two ends of a track's range on Iterate (13, 45) | #b4b6bb | `bg.card` #f6f6f7, `bg.panel` #fbfbfb | 1.88 to 1.96:1 | 4.5:1 | Text (D37, Group 11). Same value as `code.gutter` (row 7). |
| 6 | `status.warn` | 16 uses: Systemize ratios and warnings (19, 20, 47), Apply contrast list (17, 46), Iterate tone details (14), Image door (10), Export (21, 22, 48), toasts, curator dots, mood bars and checklist (29) | #f0a37f (dark value, TODO(design light)) | `bg.card` #f6f6f7, `bg.panel` #fbfbfb | 1.90 to 1.98:1 | 4.5:1 | Text and status dots (F79, D65, B108). The most widely used failing colour. |
| 7 | `code.gutter` | Export code preview line numbers and the Later rows' icons (21, 48, 63 to 65) | #b4b6bb | `code.bg` #f7f7f8 | 1.90:1 | 4.5:1 | Text. |
| 8 | `button.primary.shortcut` | Shortcut hint inside primary buttons (every screen with a primary button); curator editor | #9a9ca1 | primary gradient #ffffff to #e9e9ec | 2.27 to 2.75:1 | 4.5:1 | Text. |
| 9 | `text.faint` | Sidebar door shortcuts and recent ages, stage numbers, library inspector, curator (02, 07, 13, 29, 44, 45) | #a1a3a8 | `bg.panel` #fbfbfb | 2.44:1 | 4.5:1 | Text, 7 uses (F78, A18). |
| 10 | `danger.text` | Curator editor and collections editor errors (29) | #ff6369 (dark value, TODO(design light)) | `bg.card` #f6f6f7 | 2.69:1 | 4.5:1 | Text (F80, B108). |
| 11 | `text.hint` | 170 uses: group headers, counts, captions, Settings notes and footers (nearly every screen; 44 to 48) | #86888e | `bg.card` #f6f6f7, `bg.panel` #fbfbfb | 3.28 to 3.42:1 | 4.5:1 | Text at 12 px; passes 3:1 only (A18, F78). |
| 12 | handle ring (`text.primary` as dark mode draws it) | Selected dot on the Iterate lightness track (13, 45); ring on colour map dots and the selected dot (13, 45); Systemize lightness chart dots (19, 47); Library temperature range ring (69) | #f4f4f5 | `bg.card` #f6f6f7, `bg.panel` #fbfbfb | 1.02 to 1.06:1 | 3:1 | Set in this group: the 8cfc8a8 rule (no dark outlines) now applies in light mode as well. It removes the dark outlines, but on a light card the selected track dot's ring can barely be seen. Map dots sit on the coloured map, so most of their ring still shows. Light mode needs a design value for selection rings. |
| 13 | `button.primary.top`, `button.primary.bottom` (F84) | Primary buttons and the selected segment (every screen; light 44 to 48) | #ffffff to #e9e9ec, the edge black 14% to 10% (as screen 46 draws them) | `bg.panel` #fbfbfb | fill 1.03 to 1.17:1; edge 1.25 to 1.38:1 | 3:1 (the button's edge) | UI. Doc 07 2.3 says the light primary is never white; the drawn values are white on a near-white panel, so the button barely stands out. The label (#18181b) reads. Group 20. |
| 14 | `systemize.anchor.dot` / `bg.window` | Anchor dots on the ramp swatches (19, 47) | white #ffffff or `bg.window` #f3f3f4, whichever reads better on the swatch | the ramp swatch | Depends on the swatch: under 3:1 on every swatch with relative luminance above 0.30 (about #959595 grey or lighter) | 3:1 | Both choices are light in light mode, so light swatches lose their dot (E66). |
| 15 | `thinking.mid` | Topic thinking dots (54) | #e4b9d6 (dark value, TODO(design light)) | `bg.panel` #fbfbfb | 1.66:1 | 3:1 | Icon. |
| 16 | `temperature.neutral` | Library temperature filter range bar (69) | #b9b2c4 (dark value, TODO(design light)) | `bg.panel` #fbfbfb | 1.98:1 | 3:1 | Part of the filter's gradient bar. |
| 17 | `temperature.warm` | Library temperature filter range bar (69) | #e7a37a (dark value, TODO(design light)) | `bg.panel` #fbfbfb | 2.05:1 | 3:1 | Same bar. |
| 18 | `temperature.cool` | Library temperature filter range bar (69) | #6fa6d9 (dark value, TODO(design light)) | `bg.panel` #fbfbfb | 2.50:1 | 3:1 | Same bar. |
| 19 | `compare.graph.node` (alias of `button.primary.shortcut`) | Compare graph change dots (16) | #9a9ca1 | `bg.card` #f6f6f7 | 2.54:1 | 3:1 | Graphic. Follows row 8. |
| 20 | `danger.fill` | Destructive buttons (22, 60) | #d92d33 (dark value, TODO(design light)) | `bg.panel` #fbfbfb; its label is white | 4.64:1 against the panel; 4.80:1 for the white label | 3:1; 4.5:1 for the label | Passes. Only needs a light value chosen. |
| 21 | `systemize.fail.disc` | Failure count disc (20); Export failing-pairs disc (21) | #3a2419 (dark value, TODO(design light)) | `bg.card` #f6f6f7; `status.warn` text on it | 13.44:1 against the card; 7.09:1 for the text | 3:1; 4.5:1 | Passes, but is a dark brown disc in light UI (E66). |
| 22 | `dialog.scrim` | Veil behind ⌘K (24), ⌘/ (37), the delete dialog (60), new token (67) and the export dialogs (22, 28, 35) | rgba(5, 5, 6, 0.62), the same in both modes | the whole window | – | – | A heavy near-black veil in light mode (A38). |
| 23 | `panel.wash.peach.board` | Board panels' peach tint (13 and the doors) | rgba(244, 174, 148, 0.05) (dark value, TODO(design light)) | panels | – | – | Tint. |
| 24 | `panel.wash.blue.board` | Board panels' blue tint (13 and the doors) | rgba(142, 187, 206, 0.035) (dark value, TODO(design light)) | panels | – | – | Tint. |
| 25 | `panel.wash.peach.dialog` | Dialog peach tint (22, 60, 67) | rgba(244, 174, 148, 0.1) (dark value, TODO(design light)) | dialogs | – | – | Tint. |
| 26 | `panel.wash.blue.dialog` | Dialog blue tint (22, 60, 67) | rgba(142, 187, 206, 0.08) (dark value, TODO(design light)) | dialogs | – | – | Tint. |
| 27 | `panel.wash.peach.sheet` | Keyboard shortcuts sheet tint (37) | rgba(244, 174, 148, 0.06) (dark value, TODO(design light)) | the sheet | – | – | Tint. |

27 colours. The 14 TODO(design light) tokens are rows 2, 6, 10, 15 to 18, 20, 21 and 23 to 27. Rows 1, 3 to 5, 7 to 9, 11 to
14, 19 and 22 fail contrast or are the same in both modes.

## Values needed for hover and pressed

Commit 1b3e88c ("Fix Group 7B: Add tone, seven tones, hover states") steps each filled control one surface on
hover and two on press along the existing surface tokens (`KInteraction.surfaces`). Three controls have no step to
take, so they show no change. Each needs a value from you; no colour was invented for them.

| Control | Mode | Token involved | What is missing |
|---|---|---|---|
| Primary button, pressed | Dark | `button.primary.top` #4a4b51 (the lightest surface; hover already steps `button.primary.bottom` to it) | A surface lighter than `button.primary.top`, so pressed differs from hover. Today hover and pressed look the same. |
| Destructive buttons, hover and pressed | Both | `danger.fill` #d92d33 (a colour, not a surface on the ladder; its light value is also still TODO, row 20) | A hover and a pressed value of `danger.fill`, for each mode. |
| Toggle on, hover and pressed | Both | `toggle.on` (#6f7177 dark, #18181b light), off the ladder | A hover and a pressed value of `toggle.on`, for each mode. |
| Toggle off, hover and pressed | Light | `bg.control` #e4e4e7, the darkest surface in light mode | A surface darker than `bg.control` in light mode. (Dark mode steps to `nav.selected.top`.) |

## Dark window background

`bg.window` is #0b0b0c in dark mode, and `code.bg`, `well` and the `dialog.scrim` veil are near-black with it. The
interaction audit (A36, D38, F69) flags them against the rule of no near-black backgrounds. They are kept: #0b0b0c was
decided for Koppsa, and changing a colour value is yours. Group 9 marks those rows "kept". The window background can be
lifted whenever you supply a value; the other near-black tokens would follow from it.
