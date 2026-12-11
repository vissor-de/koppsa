# Koppsa 07: Screen Design

Koppsa, Vissor. Spec v1.0, 6 Dec 2026.
Depends on: 01 to 06.
Feeds: 08 Architecture, 09 Build plan.

This document records the finished design of Koppsa: the design system, the window shell, every screen on the canvas, and the decisions taken while designing that change doc 06. Where this document and doc 06 disagree, this document wins.

The design lives in the Koppsa design canvas (artifact "Design"), four pages:

- **Brand:** 01 Logo, 02 Colour, 03 Wheels, 04 App icon, 05 UI foundation.
- **App:** 93 screens at 1440 x 900 (screens 49 to 51 and 87 at the minimum size, 1200 x 760), numbered in build order; 73 to 93 are Wallpapers (doc 10).
- **Website:** koppsa.com, nine pages at 1440 wide (W01 to W09; long pages split into parts).
- **Website mobile:** the same nine pages at 390 wide (M01 to M09).

Every screen file is named `NN-Name.dc.html`. Claude Code reads the screens from the design export in the repo (path set in doc 09), never from a description.

## 1. Changes to doc 06

| Doc 06 said | Doc 07 decides |
|---|---|
| Minimum window 1024 x 680, inspector becomes an overlay below 1280 | Minimum window **1200 x 760**. Below **1320** wide the sidebar folds into a 64 px icon rail. The inspector stays a 320 px column |
| Apply previews: pick three of six | Apply has two previews: **Page** (a neutral studio landing page, "Oriel") and **App** (a dashboard). Both switch Light and Dark |
| Roles: background, surface, text, accent, muted | Roles: **Background, Surface, Text, Accent, Highlight** |
| Settings sections General, Contrast, Export, Library | Settings tabs: **General, Colour, Export, Updates** (section 6.9) |
| `⌘L` Library, `⌥⌘I` inspector | Doors use `⌥⌘`: Topic `⌥⌘T`, Library `⌥⌘L`, Image `⌥⌘I`, Seed `⌥⌘S`, Harmony `⌥⌘R`. Inspector `⌥⌘0` |
| Iterate `S` shuffles the selected tone | `⇧Space` shuffles one tone, `⌥Space` shuffles within the mood |
| Iterate `D` splits a tone | Split has no single key (menu, inspector, right-click). `D` is the light or dark preview everywhere |
| Systemize `T` toggles light and dark | `D`, same as Apply |
| No save command | `⌘S` saves a named version into history. Autosave stays |
| One palette per window | Windows and tabs: `⌘N` new window, `⌘T` new tab, one palette per tab |
| Delete from Your library without a dialog | Screen 60 shows a dialog that names what goes with the palette and says it waits 30 days in Recently deleted (decided, section 9) |

## 2. Design system

All values are the global UI tokens Visar approved on the canvas (Brand page 02 Colour, App surfaces, and 05 UI foundation). Build them as named constants in one file; no screen uses a raw value.

### 2.1 Colour

| Token | Value | Use |
|---|---|---|
| `bg.window` | `#0b0b0c` | Window background |
| `bg.panel` | `#151618` | Sidebar, main panel, inspector |
| `bg.card` | `#1f2023` | Cards inside panels |
| `bg.control` | `#2a2c30` | Fields, wells, off toggles |
| `line` | `#26272a` | Dividers |
| `text.primary` | `#f4f4f5` | |
| `text.secondary` | `#a1a3a8` | |
| `text.hint` | `#76787e` | Labels, hints, shortcut keys |
| `status.ok` | `#7ddc9a` | Saved, passes |
| `status.warn` | `#f0a37f` | Contrast warnings only |
| `danger.text` | `#ff6369` | Destructive menu items |
| `danger.fill` | `#d92d33` | Destructive button, white label (4.8:1) |
| `glow.from` / `glow.to` | `#f9c9a9` / `#ceacf7` | Dial arcs, focus rings, the update pill, toasts. Gradient in OKLCH at 120° |

Light mode (screens 44 to 48) maps every value above to a light counterpart. Read the light values from those five screens and keep them in the same constants file, one light value per token.

### 2.2 Surfaces and strokes

- **Panel:** fill from `#1a1b1e` at the top to `#151618` at 200 px, radius 20, plus a soft top glow (two very faint radial washes, peach left and blue-grey right).
- **Stroke:** every panel, card, button and segmented control has a 1 px gradient border, **visible on all four sides**: white at 15.5% top left, about 7% along the sides, lilac at 17.5% bottom right. Cards use a calmer vertical version (13.5% to 5.8%).
- **No drop shadows anywhere.**

### 2.3 Buttons

| Kind | Look | Use |
|---|---|---|
| Primary | Dark grey fill `#4a4b51` to `#3a3b40`, 1 px light stroke all round, white label 600 | The main action on a screen. **Never white** |
| Ghost | `#26272b` to `#1f2023`, card stroke | Secondary actions |
| Glow | Dark fill with the glow gradient as its border | Update available, Shuffle unlocked |
| Destructive | `#d92d33` fill, white label and icon | Delete palette, only inside its dialog |

All buttons are pills. A shortcut can sit inside the button at 11 px mono.

### 2.4 Type and icons

- **Geist** for all text, **Geist Mono** for every value (hex, OKLCH, ratios, shortcut keys, counts).
- Modifier keys are drawn with the Tabler glyphs (arrow-big-up, command, option), never as font characters.
- Icons: official **Tabler** outline set, 1.75 stroke. Start uses `smart-home`.

### 2.5 Controls

Specimens for every control are on Brand page 05 UI foundation and 03 Wheels.

- **Mood dial:** 36 ticks over 270°, a track, the value arc in the glow gradient, a knob dot, the value in mono at the centre, the name under it.
- **Ruler:** ticks every step, long tick every 10, a white needle with a small head, optional colour track along the bottom, steppers with the value between them.
- **Lightness and hue tracks:** a well with the gradient line; each tone is a 16 px dot centred on the line (`translate(-50%, -50%)`), the selected one ringed white.
- **Segmented control:** pill well `#131416`, the active segment uses the primary style.
- **Toggle:** 40 x 24, on track `#6f7177` with a white knob, off track `bg.control`.
- **Search pill (toolbar):** compact, `#232427`, search icon plus `⌘K`. Not a wide field, not white.

## 3. Window shell

```
+----------------------------------------------------------------------+
| ● ● ●  [sidebar]  ◎ Fuji dawn ▬ Saved  [1 Iterate|2 Apply|3|4]  ↶ ↷ ⏱ [⌕ ⌘K] [inspector] |
+------------+------------------------------------------+---------------+
| Sidebar    | Main panel                               | Inspector     |
| 232        | flexible, padding 28                     | 320           |
+------------+------------------------------------------+---------------+
```

| Part | Spec |
|---|---|
| Toolbar | 56 high. Left: traffic lights, sidebar toggle, symbol, palette name, mini strip, Saved status. Centre: stage switcher (hidden when no palette is open). Right: undo, redo, history, search pill, inspector toggle. Left and right groups flex equally so the switcher stays centred |
| Gaps | 12 between the three columns and from the window edges |
| Sidebar | Start, Library (412), Your library (11). Doors: Topic, Image, Seed colour, Harmony, each with its `⌥⌘` key. Recent: last four palettes with a strip and age. Footer: a divider, then Settings with `⌘,`. When an update is ready the `⌘,` is replaced by the "1.1 ready" glow pill |
| Rail (under 1320 wide) | 64 wide: the three views, the four doors as icons, recent palettes as mini strips, Settings |
| Main | One scroll for the whole panel when content is taller. No inner scroll boxes |
| Inspector | 320, padding 20, contextual. Collapsible with `⌥⌘0` |

Minimum window rules (canvas note "minsize", screens 49 to 51): the window cannot be smaller than 1200 x 760. In that size tone cards drop the L C H line, Mood drops "Shuffle one", the palette photo gets shorter, and Start shows Continue only.

## 4. Example content

Every screen uses one consistent story so the build has real data to test against:

- Palette **Fuji dawn**, from `fuji.jpg` (Mount Fuji at dawn over a lake, photo by Takashi Miyazaki on Unsplash), topic "mount fuji at dawn".
- Tones, as Koppsa extracts them from `fuji.jpg` (seed 42, five tones, default options; build step I3): Indigo `#1b2147`, Heather `#5c6493`, Terracotta `#b68979`, Ink `#02041e`, Amber `#e6ab5f`. Image coverage 46.0, 30.7, 16.1, 5.0, 2.2%. The names are Koppsa's hue names for each colour (doc 03, 10.1). Amber is the small accent the selection keeps (salience 0.63): 2% of the frame, the sunrise on the horizon. The photo has no near white (lightest pixel L 0.83) and no blue above C 0.16, so there is no snow tone and no saturated Fuji blue.
- Default roles: Background Ink, Text Amber, Surface Amber (no tone sits 0.03 to 0.12 in lightness from Ink, so the surface takes the text tone, doc 02, 10.1), Accent Heather, Highlight Terracotta.
- Ramps: indigo (Heather at 700 and Indigo at 950 share one ramp), terracotta (palette tone at 500), ink (at 950), amber (at 400), neutral. In light, bg is neutral.50 `#f6f6f9`; neutral.950 is `#1e1e20`. The pinned accent sits at indigo.600 `#767e9e` and passes its own 3.0 (3.39:1). Screen 20 fails at `text.on-accent` (neutral.50 on indigo.600): 3.71:1 against 4.5; the two fixes are the pair suggestions on accent, indigo.700 (5.29:1) and indigo.800 (7.85:1) (doc 05, 5.2). In dark, `text.on-accent` is 7.91:1 on neutral.950. Other light and dark figures: text.primary 12.17 and 8.94, text.secondary 4.78 and 5.69, text.accent 4.84 and 8.34.
- Apply shows the palette as chosen: Light paints with the role tones (screen 17: Amber on Ink 9.96, Ink on Terracotta 6.60, Ink on Heather 3.56, the weakest, so the hint offers Systemize's fix), Dark with the token system's dark refs; Systemize shows the token system.
- The design's hand-tuned tones (Snow `#efeeff`, Sunrise `#fdaa24`, Reed `#c85c2e`, Fuji `#1f40b6`, Night `#050d39`, with 3.55, 5.10, 7.44 and dark 7.87) stay in the code as the unit-test fixture `Fixtures.fujiDawn`, a fixed input for the engine, token and screen tests; they are not what the photo gives. The end-to-end check, its exports and hashes are in `docs/notes/e2e-fuji.md`.
- Project **Lake Hours** in Your library, plus Halden clinic and Unsorted.
- Library at version 1.4 with 412 palettes; collection Place / Lakes (21), with Alpine dawn as kp-0117.
- App version 1.0 (14); update 1.1 released 18 Dec, 21.6 MB.

Every number on the screens (contrast, ΔE, OKLCH, coverage) was computed, not typed. The build must produce the same numbers from the same input, which makes these screens a test fixture. The final showcase colours may still change once Visar picks them after the app is built.

## 5. Screen index

| # | Screen | What it proves |
|---|---|---|
| 01 | Start, first launch | Doors, topic field with an example, Starting points, no Recent |
| 02 | Start | Greeting, Continue from Your library, Starting points |
| 03 | Start, image dragged over | Whole-window drop state with file name, size, "stays on your Mac" |
| 04 | Topic, results | Parsed words with their kind, category line, Fit in / Mixed / Stand out, 8 proposals with score, "stands out" tags |
| 05 | Topic, explain open | Inspector explains proposal 1: mood signature and what each word did |
| 06 | Topic, nothing understood | Message plus eight clickable example words |
| 07 | Library | Collections in the sidebar, filter bar, grid, selected palette in the inspector with licence |
| 08 | Library, no results | Explains why, offers Clear filters and Search all collections, shows three near palettes |
| 09 | Image door | Drop zone, paste, choose, pick from screen, recent images, accent and near-white options, tone count |
| 10 | Image door, result | Pins on the image, coverage bar, selected tone with rank and the reason it was kept |
| 11 | Seed door | Seed field with OKLCH, four proposals with text and seed contrast |
| 12 | Harmony door | Wheel without dashed lines, six structures, stretch, base chroma, mood words, result strip |
| 12b | Harmony door, redesign (`12b-Harmony-door-redesign-M.dc.html`) | Supersedes 12's layout and wheel look: wheel with gradient hairlines, 5° tick ring, degree labels outside the ring, dark centre disc with dashed guide, spokes to handles filled in their tones (no lines between handles); the controls in a card (536 at 1440 x 900) 80 from the wheel, result as flat swatches with their hex. Screens 12 and 39 to 43 stay valid for behaviour |
| 13 | Iterate | Tone cards, lightness track, colour map, Mood (four dials), shuffle, palette inspector with signature and contrast grid |
| 14 | Iterate, tone selected | Alternatives (hue, chroma, lightness, warmer/cooler), "Fuji in use" previews, tone inspector with OKLCH rulers and contrast against the others |
| 15 | Iterate, what's missing | Three gaps with the reason for each, Add and Try in place |
| 16 | Iterate, compare branches | Main plus two branches with deltas, Continue here, Make main |
| 17 | Apply | Page preview, role bar, contrast on this page, fix hint pointing to Systemize |
| 18 | Apply, role shuffle | Six role mappings, Keep text readable, Shuffle again |
| 19 | Systemize | Ramps with anchor dots, semantic tokens light and dark, token inspector with "Moved for contrast" |
| 20 | Systemize, contrast failures | Count, pinned token not moved, before and after previews, fix options with ratios |
| 21 | Export | Formats with file names, code preview, destination, presets |
| 22 | Export, overwrite check | Hand-edited file dialog |
| 23 | Your library | Projects with palettes, search, sort, New project |
| 24 | Command palette | Search across actions with shortcuts |
| 25 | Settings, Colour | Gamut, contrast standard, default target, hex case, OKLCH, tone names |
| 26 | History | Previewing a past state, ΔE per tone, filtered timeline, Restore |
| 27 | Pick from screen | Loupe over another app, nearest tone, 1 px or 5 px area |
| 28 | Export done | Confirmation with Show in Finder; Make a wallpaper in the title row, right-aligned (changed after phase K) |
| 29 | Library, curator mode | Batch queue, tag editor, quality checklist, coverage, near-duplicate warning |
| 30 | Settings, General | Appearance, launch, language, topic engine, data folder, tips, version and licence |
| 31 | Settings, Export | Default preset and folder, colour format, token names, dark switch, comments |
| 32 | Settings, Updates | Up to date, daily check, channel, library version, privacy line |
| 33 | Update available | Release notes; downloads to Downloads, then drag into Applications |
| 34 | Image door, file can't be read | Names the file and type, says what to do instead |
| 35 | Export, folder can't be written | Permission error with a way out |
| 36 | Your library, empty | Three ways to start |
| 37 | Keyboard shortcuts | The full sheet, searchable (section 7); the Wallpapers column as drawn after phase K, sheet 1360 wide |
| 38 | Systemize, dark mode | Dark built from the same ramps, rules for how dark is built |
| 39 to 43 | Harmony structures | Analogous, complementary, split, square, rectangle, each with its own description and stretch |
| 44 to 48 | Light mode | Start, Iterate, Apply, Systemize, Export |
| 49 to 51 | Minimum window | Iterate, Start, Apply at 1200 x 760 with the rail |
| 52 | Install window | The DMG window: drag Koppsa into Applications, one line about the first open |
| 53 | First open on a new Mac | The macOS block and the four steps to Open Anyway |
| 54 | Topic, thinking | On-device progress, time, Stop |
| 55 | Topic, built-in engine | Fallback notice when Apple Intelligence is off |
| 56 | Iterate, seven tones | More tones, role per tone, rule for adding a tone |
| 57 | Iterate, split tone | Split along lightness, hue or chroma, before and after, Merge back |
| 58 | Iterate, right-click and copy | Context menu and the Copied toast |
| 59 | Your library, palette menu | Open, Rename, Duplicate, Move to project, Export again, Delete |
| 60 | Your library, delete | Delete dialog (see section 9) |
| 61 | Your library, rename | Inline rename |
| 62 | Apply, App view | Dashboard preview with its own contrast list |
| 63 to 65 | Export previews | Tailwind v4, Design Tokens JSON (3 files), colors.md |
| 66 | Systemize, ramp settings | Steps 9, 11 or 13, naming, lightness per step, chroma in the lights, warm the darks |
| 67 | Systemize, new token | Creating a semantic token |
| 68 | Library, similar palettes | Closest first by ΔE, whole palette / mood / hues |
| 69 | Library, filter menu | Temperature filter with counts and a range |
| 70 | About Koppsa | Version, licence GPL-3.0-or-later, links, credits |
| 71 | Menu bar | Koppsa, File, Palette, View, Help |
| 71b | Menu bar, wallpapers | File and View while a wallpaper is open; palette-only items off; the Palette menu ends with "Works on palettes, not wallpapers" |
| 72 | Tabs and windows | Two palettes in tabs, a second window |
| 73 | Wallpapers, Mesh editor | Mesh points with tangents and spread ring, Selection card, Finish with Grain |
| 74 | Wallpapers, Linear editor | Angle line with stops, stops bar |
| 75 | Wallpapers, Radial editor | Ellipse, radius and rotate knobs, off-centre focal point |
| 76 | Wallpapers, Conic editor | Stops on the circle, start-angle knob |
| 77 | Wallpapers, Aurora editor | Shape outline with size, stretch and rotate handles, blend mode |
| 78 | Wallpapers, Bands editor | Wave nodes dragged by hand |
| 79 | Wallpapers, Rings editor | Ring selected, width curve, wobble |
| 80 | Wallpapers, Stripes editor | Divider dragged, custom widths |
| 81 | Wallpapers, Tiles editor | Range of tiles selected, pattern as gradient |
| 82 | Wallpapers, Dots editor | Hex dot field driven by a hidden gradient |
| 83 | Wallpapers, Flow editor | Push brush with a stroke |
| 84 | Wallpapers, tone picker | Palette tones, mix of two tones, lightness, chroma, opacity |
| 85 | Wallpapers home | Saved wallpapers grid, New wallpaper, selected wallpaper in the inspector |
| 86 | Wallpapers, output | Displays, sizes from 8K to iPhone, custom, set as desktop toast |
| 86b | Wallpapers, desktop set | The Set as desktop toast over the preview, sizes in mono, Show in Finder |
| 87 | Wallpapers, minimum window | Icon rail, scaled preview, nothing clipped |
| 88 | Wallpapers, light mode | Screen 45 chrome, handles keep their light ring |
| 89 | Wallpapers home, empty | Three starting cards |
| 90 | Wallpapers, palette menu | "From Fuji dawn" menu: open palettes, Recent, Your library, Library |
| 91 | Wallpapers, portrait output | iPhone preview with crop outlines of the other sizes |
| 92 | Wallpapers, Describe it typing | Field open in the header, understood words marked, unknown words greyed, engine named |
| 93 | Wallpapers, Describe it applied | New form and Finish applied, one line saying what changed, Undo |
| 94 | Wallpapers, wallpaper menu | Under the inspector's "…" button: Rename, Duplicate ⌘D, Freeze colours, Change palette…, Reset form, Delete in the danger text |
| 95 | Wallpapers, palette deleted | One compact note card: "Palette deleted, colours kept", the palette in Recently deleted, Change |

## 6. Rules per area

### 6.1 Start and doors
- Typing on Start and pressing Return goes straight to Topic results.
- Dropping an image anywhere in any window opens the Image door with that image.

### 6.2 Topic
- Topic runs on the on-device model on macOS 26 when Apple Intelligence is on; otherwise the built-in word engine runs and says so once (screen 55).
- Thinking state shows on-device time and can be stopped with `esc`.

### 6.3 Iterate
- Mood on screen 13 shows four dials: Temperature, Chroma, Contrast, Fade. Hue rotate (doc 06) appears on Brand page 03 Wheels but not on screen 13 (section 9).
- "Keep mood while shuffling" is on by default; shuffle strength 0.35.
- Tone order decides default roles in Apply and the order ramps are built in Systemize.

### 6.4 Apply
- Two previews, Page and App, each in Light and Dark. Default roles for Fuji dawn from the photo: Background Ink, Surface and Text Amber, Accent Heather, Highlight Terracotta (section 4). Cards on the Page preview carry Tabler icons in the surface text colour, never accent dots. When every page pair passes 4.5:1 the hint names the weakest pair; when one fails (Fuji dawn: ink on heather, 3.56:1) it names that pair and says Systemize can move it to a passing step. The page content is neutral studio copy (Oriel) so any palette, from a photo, a render or a logo colour, reads fairly.
- Every text pair on the preview is listed with its ratio and grade. A failing pair names the fix and links to Systemize.

### 6.5 Systemize
- Default ramp: 11 steps, 50 to 950, the palette tone placed at the step its lightness calls for (Fuji dawn: heather at 700 and indigo at 950 in one ramp, amber at 400).
- A pinned token is never moved by "Fix all"; export waits until the designer chooses.

### 6.6 Export
- Formats in 1.0: CSS custom properties, Tailwind v4, Design Tokens JSON (DTCG 2025.10, three files), colors.md. SwiftUI and Figma variables are shown as "Later".
- `oklch()` inside `@supports` with hex fallback by default.

### 6.7 Your library
- Palettes are grouped in projects. Unsorted holds the rest.

### 6.8 Updates and install
- The app is distributed as an ad-hoc signed DMG from koppsa.com. **No screen mentions GitHub.**
- Update flow: the sidebar shows "1.1 ready"; the sheet lists what is new; "Download update" opens the DMG in the browser (Phase I1: the app downloads nothing itself); the user drags Koppsa into Applications. Palettes are untouched. Details in doc 08, section 12.
- First open: screens 52 and 53 are the onboarding for the macOS block. The koppsa.com download page shows the same four steps.

### 6.9 Settings
| Tab | Contents |
|---|---|
| General | Appearance (System, Dark, Light), At launch (Start, Last palette), Language, Topic engine, where palettes live, tips, footer "Koppsa 1.0 (14) · GPL-3.0-or-later" |
| Colour | Working gamut (sRGB, Display P3), contrast standard (WCAG 2; the APCA option is hidden in 1.0), default target, hex case, OKLCH next to hex, names on tones |
| Export | Default preset, default folder, colour format, token names, dark mode switch, comments in files |
| Updates | Version and status, Check now, check automatically, channel (Stable, Beta), library version, privacy line |

### 6.10 About
Version 1.0 (14), "Colour and design tokens for the Mac. Free software under GPL-3.0-or-later.", links (koppsa.com, Source code, Release notes, Send feedback), credits (Tabler Icons MIT, Geist and Geist Mono SIL OFL, Fuji photo by Takashi Miyazaki on Unsplash), "Made by Vissor · © 2026".

### 6.11 Wallpapers
- Wallpapers sits in the sidebar under Your library and is never a stage (doc 10, 2).
- The tone picker has a Palette tab (tones, Mix, Lightness, Chroma, Hue, Opacity) and a Custom tab (any colour, fixed, marked with a small square).
- Handles use the app's handle style: tone fill, light ring, halo for the selected one, no dark outlines, no shadows. They never appear in an export.
- The preview is never clipped and never in an inner scroll box; it takes the chosen output's shape.
- Finish is always open in the inspector, so Grain is one look away.
- Motion: wallpaper popovers never resize while open; inspector cards (and Describe it, the stops bar) ease in and out over 0.2 s, popover values over 0.15 s, tabs cross-fade over 0.12 s; with Reduce Motion all of them are instant.

## 7. Keyboard map (final)

Single keys work only when no text field has focus.

### 7.1 Anywhere
| Keys | Action |
|---|---|
| `⌘K` | Search or run a command |
| `⌘/` | Keyboard shortcuts |
| `⌘,` | Settings |
| `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `⌘Y` | History |
| `⌘S` | Save this version |
| `⌘N` / `⌘T` | New window / New tab |
| `⌘D` | Duplicate palette |
| `⌘W` | Close |
| `⌥⌘T` `⌥⌘L` `⌥⌘I` `⌥⌘S` `⌥⌘R` | Topic, Library, Image, Seed colour, Harmony |
| `I` | Pick from screen |
| `⌘1` to `⌘4` | Iterate, Apply, Systemize, Export |
| `⇧⌘E` | Export again |
| `⌃⌘S` | Sidebar |
| `⌥⌘0` | Inspector |
| `⌃⌘F` | Full screen |
| `esc` | Close sheet or preview |

### 7.2 Iterate
| Keys | Action |
|---|---|
| `Space` | Shuffle unlocked tones |
| `⇧Space` | Shuffle one tone |
| `⌥Space` | Shuffle within the mood |
| `1` to `9` | Select tone |
| `←` `→` | Step through alternatives |
| `L` | Lock or unlock tone |
| `W` | What's missing |
| `B` | New branch |
| `⌘=` | Add tone |
| `⌫` | Remove tone |
| `⌘C` / `⌥⌘C` | Copy hex / Copy as OKLCH |

### 7.3 Topic, Apply, Systemize, libraries
| Keys | Action |
|---|---|
| `R` / `⇧R` / `E` (Topic) | New set / More like the selected / Explain |
| `⇧R` (Apply) | Role shuffle |
| `D` (Apply, Systemize) | Light or dark preview |
| `P` (Systemize) | Pin token to its step |
| `F` (Systemize) | Next failing token |
| `Return` (libraries) | Open |
| `⌘⌫` (Your library) | Delete |
| `⌘↵` (curator) | Mark ready |

macOS reserves `⌘H` (Hide) and `⌥⌘H` (Hide others); Koppsa never uses them.

## 8. Menu bar
Screen 71 is the source. Every command in the app is in a menu, with the same shortcut as section 7:

- **Koppsa:** About, Check for updates, Settings, Hide, Hide others, Quit.
- **File:** New from topic, image, seed colour, harmony; New window; New tab; Open recent; Save version; Duplicate; Export again; Export; Close.
- **Palette:** shuffles, Lock, Split, Add, Remove, What's missing, New branch, Compare, Pick from screen, Find similar in library.
- **View:** the four stages, Light preview, Show sidebar, Show inspector, Show history, Enter full screen.
- **Help:** Search, Keyboard shortcuts, Koppsa guide, Send feedback.

## 8.1 Naming the colour maths

The app and the website never name OKLab, OKLCH or their author. Values show as hex and as L, C, H (for example "L 43.1 · C 0.190 · H 266"); menus say "Copy as LCH". Only exported code keeps the CSS `oklch()` function, because browsers need it. The engine still uses OKLab internally (doc 02).

## 9. Decisions taken after design

1. **Delete in Your library (screen 60):** keep the confirmation dialog. The palette still waits 30 days in Recently deleted.
2. **Hue rotate dial:** open, see Visar's answer in the build plan.
3. **APCA:** not in 1.0. Contrast is WCAG 2 only, and the APCA option in Settings, Colour is hidden until its licence is cleared.
4. **Apply:** Page and App previews ship in 1.0 as designed.

## 10. Website (koppsa.com)

Pages: 01 Home, 02 How it works, 03 Library, 04 Tokens, 05 Download, 06 Open source, 07 Release notes, 08 Licence, 09 Credits. Desktop at 1440 (W01 to W09), mobile at 390 (M01 to M09). Contact, Imprint and Privacy link to vissor.de; Source code and Report an issue link to GitHub.

Rules:
- Site branding uses the brand foundation only: ink, paper, neutrals, black, and the brand glow `#f9c9a9` to `#ceacf7` for headline gradients and the hero glow. Palette colours appear only inside app mockups and the Fuji photo, never as section colours, rules, numbers or icons.
- Sections are centred, Apple-style reveals that alternate black and white. No left-aligned hero with title, text and button. No dividing lines between sections or under the header.
- Header: symbol only (no wordmark), page links, GitHub icon, Download pill without an icon. Download buttons in the page use the Apple logo.
- Footer: symbol, "Colour and design tokens for the Mac." / "Free software, made by Vissor." on two lines, link columns Koppsa, Project (Open source, Release notes, Source code, Licence, Credits, Report an issue), Vissor (vissor.de, Contact, Imprint, Privacy). Bottom row: "© 2026 Vissor. All rights reserved." left, "Made in Germany with" and a heart right. 80 px padding top and bottom.
- Library claim: "Endless palettes. 412 to start from." Generated palettes are checked for contrast; only the library is curated by hand.
- App mockups show either the whole window or the inside of one panel or card, never the app's own panel edge at a crop edge. In the build, mockups are live HTML, not screenshots; motion comes later. Example names on the site are generic (Emma), never Visar.
