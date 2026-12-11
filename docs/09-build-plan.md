# Koppsa 09: Build Plan

Koppsa, Vissor. Plan v1.0, 6 Dec 2026.
Depends on: 01 to 08.

This document is the order in which Koppsa is built. Every step is one Claude Code prompt with one clear done state. Claude (in chat) writes each prompt only after the report of the previous step is back. No step starts before the one above it is done.

## 1. How every step works

- **Model:** every prompt runs on **Opus 5.5**.
- **Size:** small. One module or one screen group per prompt. If a step grows, it is split, never rushed.
- **Reads:** each prompt names the exact doc sections and the exact screen files in `design/` it builds from. Claude Code builds from those files, never from memory or a description.
- **No open questions:** names, paths, types and file formats are settled in the prompt. Claude Code does not stop to ask.
- **Tests first where there is maths:** engine steps write the tests from the doc's reference values before the code.
- **No screenshots, no browser checks** by Claude Code. Visar checks the result himself.
- **Ends with deploy:** every step ends by running `scripts/install-local.sh`, which builds a Release version and replaces `/Applications/Koppsa.app`, so Visar opens the newest build straight away. Engine-only steps also run it, so the app on his Mac is always current.
- **Report back:** every step ends with a short report: what was built, files changed, tests run and their result, anything that did not match the docs. Visar pastes it into the chat.
- **Git:** Claude Code commits locally at the end of each step. It pushes only when a phase is finished, as a backup. The repository stays private and CI stays off until launch; the tests run on the Mac in every step.

## 2. Repository

- Private repo `vissor-de/koppsa` (public at launch), licence **GPL-3.0-or-later** for the app, **CC BY 4.0** for `library/`.
- `docs/` holds docs 01 to 10 (10 is Wallpapers).
- `design/` holds the exported design in four folders: `design/app/` (the 93 screens `NN-Name.dc.html` and `fuji.jpg`), `design/brand/` (Logo, Colour, Wheels, Icon, Controls), `design/website/` (W01 to W09, long pages split into parts) and `design/website-mobile/` (M01 to M09). Claude (in chat) places new design files and docs directly in the local folder, and Claude Code commits them, so Visar never moves files by hand.
- Layout as doc 08, section 3, plus `design/` and `scripts/install-local.sh`.

## 3. Steps

### Phase A: Setup

| Step | Builds | Done when |
|---|---|---|
| A1 | Create `vissor-de/koppsa` with `gh`, the folder layout from doc 08, section 3, `LICENSE` (GPL-3.0-or-later), `library/LICENSE-LIBRARY.md` (CC BY 4.0), a short README, in the Koppsa folder on Visar's Desktop that Claude Code is opened in | Repo exists on GitHub with the first commit |
| A2 | Claude in chat places docs/ and design/ in the folder. Claude Code commits them and changes every statement about Koppsa's own licence from MIT to GPL-3.0-or-later in docs 01, 02, 04 and 08 | Both folders committed and pushed, no statement left calling Koppsa MIT-licensed |
| A3 | Xcode project (app target only), the six Swift packages from doc 08 as empty modules with one passing test each, `Tools/` package, CI workflow (build, test), `scripts/install-local.sh` | `xcodebuild test` passes, CI green, an empty Koppsa window opens from `/Applications` |

### Phase B: KoppsaColor

| Step | Builds | Done when |
|---|---|---|
| B1 | sRGB, linear, Display P3, OKLab, OKLCH conversions (doc 02, 3) | Reference tables (doc 02, 3.8) and the 10,000-colour round trip pass |
| B2 | Gamut checks, gamut mapping, maxChroma lookup tables (doc 02, 5) | Gamut tests pass; tables built into Caches on first use |
| B3 | Distance (ΔE), hue maths, WCAG 2 contrast, mood signature (doc 02, 6 and 9). No APCA in 1.0 (doc 07, 9) | Contrast reference values pass; Fuji dawn fixture pairs (the designed tones, `Fixtures.fujiDawn`) give (Night on Snow 16.33, Snow on Fuji 7.44) |

### Phase C: KoppsaEngine

| Step | Builds | Done when |
|---|---|---|
| C1 | Palette and Tone models (doc 01, 4; doc 02, 2), Codable, Sendable | Model tests pass |
| C2 | Image extraction with salience (doc 02, 4) and the image decoding pipeline (doc 08, 6.2) | `fuji.jpg` gives five tones: blue dominant, the sunrise kept as an accent (hue 40 to 90, salience at least 0.6, weight at most 0.10). The Fuji dawn hex values in the design were tuned by hand and are not expected from extraction. |
| C3 | Alternatives strip and all shuffle modes, locked tones untouched (doc 02, 7 and 8) | Locked-tone and determinism tests pass |
| C4 | Mood dials (four: Temperature, Chroma, Contrast, Fade), split and merge, what's missing (doc 02, 10 to 12; doc 07, 6.3) | Dial and gap tests pass |
| C5 | Seed colour and harmony generators, six structures (doc 02, 13) | Generator tests pass; seed stays locked |
| C6 | Role assignment (doc 02, 10.1) | Fuji dawn gives Background Snow, Surface Night, Text Night, Accent Fuji, Highlight Sunrise |
| C7 | Ramps, 9, 11 or 13 steps, anchored on the palette tone (doc 02, 11) | Fuji anchors at 800, Sunrise at 300; ramp tests (doc 02, 11.7) pass |
| C8 | Operation history model with seeds, replay and branches (doc 02, 14) | Replay of every operation kind gives identical palettes |

### Phase D: KoppsaTopic

| Step | Builds | Done when |
|---|---|---|
| D1 | Vocabulary, industries and naming loading, keyword and embedding interpreter (doc 03; doc 08, 7.2) | Doc 03, 14 cases pass on the keyword path |
| D2 | Combining, category lens, proposal generation, labels, explain data (doc 03, 7 to 10) | "mount fuji at dawn" returns eight labelled proposals |
| D3 | Foundation Models interpreter on macOS 26, with timeout and fallback (doc 08, 7.3 and 7.4) | Same cases pass where available; fallback runs silently on timeout |

### Phase E: KoppsaLibrary

| Step | Builds | Done when |
|---|---|---|
| E1 | Palette file schema, validation, `library-validate` tool (doc 04, 3 and 8) | Doc 04, 16 validation cases pass |
| E2 | Derived data, `library.bin` build phase, `LibraryService`, filters, search, shuffle bag, similar palettes (doc 04, 6 and 7; doc 08, 9) | Build under 2 s, queries under 5 ms |
| E3 | Twelve fixture palettes for `starting-points` so the app has content before curation, plus `library-report` | Library door shows the twelve; report runs |

### Phase F: KoppsaTokens

| Step | Builds | Done when |
|---|---|---|
| F1 | Token system from the palette, semantic mapping, enforcement and contrast fixes, pinned tokens (doc 05) | Fuji dawn accent fails at fuji.600 (3.55, text.on-accent against the pinned accent, on bg Snow #efeeff) and fixes to fuji.700 (5.10) or fuji.800 (7.44) as pair suggestions; the mockup's 3.77 and 7.93 came from a hand-set background |
| F2 | CSS and Tailwind v4 exporters, locale-independent numbers (doc 05; doc 08, 8) | Golden files byte-identical, also under German locale |
| F3 | Design Tokens JSON (three files) and colors.md exporters | Golden files byte-identical |

### Phase G: KoppsaStore

| Step | Builds | Done when |
|---|---|---|
| G1 | Palette storage, autosave, history files, Recently deleted for 30 days, projects (doc 08, 5) | Store tests pass |
| G2 | Export presets with security-scoped bookmarks and overwrite check by hash (doc 08, 8) | Export again works after relaunch; edited file triggers the check |

### Phase H: App

Every H step builds its screens from the listed `design/` files and the design system in doc 07, section 2. Screens match the design files; numbers come from the engines, never typed in.

| Step | Builds | Screens |
|---|---|---|
| H1 | Design system constants (colours, light and dark), type, Tabler icons, buttons, panels and strokes, dials, rulers, tracks, segmented controls, toggles, search pill | Brand: Controls, Wheels |
| H2 | Window shell: toolbar, stage switcher, sidebar, rail under 1320, inspector, minimum size 1200 x 760 | 02, 49 to 51 |
| H3 | Start, first launch, image drag over | 01, 02, 03 |
| H4 | Topic door, explain, nothing understood, thinking, built-in engine notice | 04, 05, 06, 54, 55 |
| H5 | Library door, no results, filter menu, similar | 07, 08, 68, 69 |
| H6 | Image door, result, unreadable file, pick from screen | 09, 10, 27, 34 |
| H7 | Seed door, Harmony door and the five structures | 11, 12, 39 to 43 |
| H8 | Iterate main: tone cards, lightness track, colour map, Mood (four dials), shuffle | 13, 56 |
| H9 | Iterate: tone selected, alternatives, what's missing, split, copy menu | 14, 15, 57, 58 |
| H10 | Branches and History | 16, 26 |
| H11 | Apply: Page and App previews, role bar, role shuffle | 17, 18, 62 |
| H11b | Curator mode: intake queue, palette editor, dashboard, collections editor (doc 04 10) | 29 |
| H12 | Systemize: ramps, tokens, contrast failures, dark mode, ramp settings, new token | 19, 20, 38, 66, 67 |
| H13 | Export: formats, previews, overwrite check, done, folder error | 21, 22, 28, 35, 63 to 65 |
| H14 | Your library: projects, empty, palette menu, delete dialog, rename | 23, 36, 59, 60, 61 |
| H15 | Settings (four tabs), About, menu bar, keyboard shortcuts sheet, command palette | 24, 25, 30 to 32, 37, 70, 71 |
| H16 | Light mode across all screens | 44 to 48 |
| H17 | Windows and tabs, `⌘S` save version | 72 |

### Phase I: Release

| Step | Builds | Done when |
|---|---|---|
| I1 | Update check: `GET https://koppsa.com/releases/latest.json`, a file of the form `{"version":"1.1.0","build":12,"released":"2027-01-15","notes":["…"],"dmg":"https://koppsa.com/releases/Koppsa-1.1.0.dmg","sha256":"<hex>","minimumMacOS":"14.0"}` (fields in doc 08, section 12); newer by semantic version, then build; releases above the running macOS ignored. Plain GET with only `User-Agent: Koppsa/<version>`, 10 s; failures silent. Settings > Updates: Check automatically (on, at most once a day, at launch or on becoming active) and Check now with its result. Sidebar pill, update sheet (screen 33), Later hides the pill until a newer version; Koppsa menu and command palette get Check for updates… and Download update. Download update opens the DMG URL in the browser. No screen names GitHub | Sheet shows for a newer test release |
| I2 | `scripts/release.sh`: clean Release build (version and build from project.yml, dSYM zipped in dist/), ad-hoc signing with the hardened runtime and the app's entitlements, verification (codesign, entitlements, Info.plist, library.bin, AppIcon), `dist/Koppsa-<version>.dmg` (UDZO) with the install window of screen 52 (background from `scripts/render-dmg-background.swift`, .DS_Store by dmgbuild), its `.sha256` and `dist/latest.json` (doc 08, section 12) with the notes of `docs/release-notes/<version>.md`. Uploads nothing; the files are put on koppsa.com by hand. First-open steps in `docs/notes/first-open.md` | A DMG installs on a clean Mac with the first-open steps (screens 52, 53) |
| I3 | End-to-end check with Fuji dawn: the topic and `fuji.jpg` through Iterate, Apply, Systemize and every export format, then save and reopen (`AppTests/FujiEndToEndTests.swift`, golden files in `AppTests/Golden/FujiE2E`) | Decision: the photo stays and the docs follow the app. Doc 07, 4 now quotes the colours Koppsa extracts; the design's hand-tuned tones stay as the unit-test fixture `Fixtures.fujiDawn` (rows B3, C6, C7 and F1 test that fixture). Report: `docs/notes/e2e-fuji.md` |

### Phase K: Wallpapers (in 1.0, after the fixes, before phase J)

Built from doc 10 and screens 73 to 93. Screens match the design files; renders match golden images.

Phase K done (K0 to K6, 9 Dec 2026).

| Step | Builds | Done when |
|---|---|---|
| K0 (done, 8941f63) | Verify set-desktop from the sandboxed ad-hoc signed app (macOS 14 to 27); settle Metal vs Core Image with 6K and 8K render timings; write the decision into doc 10 | Decision written; a test image was set as desktop |
| K1 (done, 40e0e4c) | `KoppsaWallpaper` package: recipe model with tone slots, Linear and Radial, grain and dither, golden tests | Goldens match, budgets met |
| K2 (done, 7a3bc0c) | Conic and Mesh | Goldens match, budgets met |
| K2a (done, 2215588) | Aurora, Bands, Rings | Goldens match, budgets met |
| K2b (done, e997d84) | Stripes, Tiles, Dots | Goldens match, budgets met |
| K2c (done, bec85c8) | Flow (with push strokes saved in the recipe) | Goldens match, budgets met |
| K3 (done, ff5a228) | Saving (basic), sidebar place, Wallpapers home and empty state, palette menu, editor shell, live preview, form strip, Shuffle and Shuffle tones, Composition, Tones and Finish in the inspector, minimum window | Screens 85, 89, 90, 73 (no handles), 87 |
| K3b (done, 4811312) | Handles framework on the preview, tone picker, stops bar, Selection card | Screens 73, 84 |
| K4 (done, 8c2c8ff) | Mesh frame; handles for Linear, Radial, Conic, Aurora, Bands | Screens 73 to 78 |
| K4a (done, c1b1ed5) | Handles for Rings, Stripes, Tiles, Dots, and Flow's push brush | Screens 79 to 83 |
| K4b (done, 986ebd5) | Output menu, export (names, folder, overwrite, metadata), set as desktop, portrait crop | Screens 86, 91 |
| K5 (done, 348a3d3) | Rename, duplicate, delete and restore, persistent history, follow or freeze, palette deleted | Reopen gives the same image, undo included; doc 10, 5.3 and 5.4 pass |
| K5a (done, a0b8d30) | Keyboard and VoiceOver, light mode, menus and command palette | Screen 88; doc 10, 5.5 passes |
| K6 (done, 4d253ec) | Describe it (doc 10, 5.6): keyword map, on-device model path with guided generation and silent fallback, suggested names | Screens 92, 93; the same tests pass on both paths |

### Phase J: Website (after the app)

Built from `design/` W01 to W09 and M01 to M09 and doc 07, section 10. Mockups are live HTML, not screenshots; motion comes later. Stack and hosting are settled in the prompt for J1.

The app's About window (H15a) links to four pages the site must serve: `https://koppsa.com` (home), `https://koppsa.com/source` (the source code page; it may forward to the repository), `https://koppsa.com/releases` (release notes) and `https://koppsa.com/feedback` (send feedback). The menu bar (H15b) adds one more: Help > Koppsa guide opens `https://koppsa.com/guide` (the user guide); Help > Send feedback uses `https://koppsa.com/feedback`.

## 4. Library curation

Runs alongside phases H and I, by Visar in curator mode (doc 04, 10), in the batches from doc 04, 10.4. The number on the website ("412") is replaced with the real count before launch. Extraction (doc 02, 4.5 and 4.6) is tuned during curation on many real photos; on fuji.jpg it keeps the sunrise (Amber) but finds no snow or saturated blue, because the photo has neither; the five tones it gives are frozen in `ExtractionTuningTests` and quoted in doc 07, 4.
