# Koppsa 08: Technical Architecture

Koppsa, Vissor. Spec v0.1.
Depends on: 01 to 06.
Feeds: 09 Build plan.

This document defines how Koppsa is built: modules, platform choices, data storage, concurrency, how each engine is implemented on Apple's frameworks, the library build, export writing, sandboxing, signing and updates, and the test setup. Visual design (doc 07) does not change anything here.

## 1. Principles

1. **Engine first, UI thin.** All colour logic lives in Swift packages with no UI code. The app target only wires screens to the engines. This keeps the engines fully testable and reusable by the command-line tools.
2. **Same code everywhere.** The app, the library tools and CI use the same packages. There is never a second implementation of a formula.
3. **Value types and pure functions** for everything in the engines (doc 02, 1). State lives in the app layer.
4. **Apple frameworks over dependencies.** No third-party dependencies in v1.
5. **Offline.** The only network use in the whole app is the update check (section 12).

## 2. Platform and toolchain

| Item | Choice |
|---|---|
| Language | Swift 6, Swift 6 language mode with strict concurrency checking |
| UI | SwiftUI, with AppKit where SwiftUI lacks a feature (screen colour picker, some drag and drop, window handling) |
| State | Observation framework (`@Observable`), available from macOS 14 |
| Minimum macOS | 14.0 |
| Architectures | Universal (Apple Silicon and Intel). Performance budgets are set on an M1 |
| Build | Current stable Xcode, Swift Package Manager for all modules |
| Tests | Swift Testing for unit and golden tests, XCTest for performance measurements |
| Updates | Release check against koppsa.com/releases/latest.json (section 12) |
| Licence | GPL-3.0-or-later for code, CC BY 4.0 for `library/` (doc 04, 12) |

## 3. Repository layout

```
koppsa/
  Koppsa.xcodeproj          app target only
  App/                      SwiftUI app: windows, screens, view models
  Packages/
    KoppsaColor/            conversions, gamut, distance, contrast, signature
    KoppsaEngine/           extraction, iterate operations, dials, roles, ramps
    KoppsaTopic/            vocabulary, parsing, language adapters, proposals
    KoppsaLibrary/          palette schema, validation, library.bin, index, search
    KoppsaTokens/           token system, enforcement, exporters, importers
    KoppsaStore/            user palettes, history, presets, trash on disk
  Tools/                    Swift package with command-line tools
    library-build
    library-validate
    library-report
  library/                  palette data (doc 04, 2)
  docs/                     planning documents 01 to 09
  scripts/
    release.sh              build, sign ad-hoc, package DMG
  LICENSE                   GPL-3.0-or-later
```

### 3.1 Module dependencies

```mermaid
flowchart BT
    Color[KoppsaColor]
    Engine[KoppsaEngine] --> Color
    Topic[KoppsaTopic] --> Engine
    Library[KoppsaLibrary] --> Engine
    Library --> Topic
    Library --> Color
    Tokens[KoppsaTokens] --> Engine
    Tokens --> Topic
    Tokens --> Color
    Store[KoppsaStore] --> Tokens
    Store --> Library
    Store --> Topic
    Store --> Engine
    Tools[Tools] --> Library
    Tools --> Topic
    App[App] --> Topic
    App --> Store
    App --> Library
    App --> Tokens
```

| Module | Contents | Depends on |
|---|---|---|
| KoppsaColor | doc 02 sections 3, 5, 6, 9: conversions, gamut mapping, maxChroma table, ΔE, hue math, WCAG, APCA, mood signature | nothing |
| KoppsaEngine | doc 02 sections 4, 7, 8, 10, 11, 12, 13, 14: extraction, alternatives, shuffles, dials, split and merge, what's missing, seed and harmony generators, roles, ramps, semantic colours, operation history model | KoppsaColor |
| KoppsaTopic | doc 03: vocabulary and industries loading, parsing, modifiers, combining, category lens, proposal generation, labels, explain data. Language adapters behind one protocol (section 7) | KoppsaEngine |
| KoppsaLibrary | doc 04: palette schema and migration, validation, derived data, `library.bin` reading and writing, filters, search, shuffle bag, coverage and calibration | KoppsaColor, KoppsaEngine, KoppsaTopic |
| KoppsaTokens | doc 05: token system model, ramp building from palettes, semantic mapping, enforcement, contrast matrix, all exporters and importers | KoppsaColor, KoppsaEngine, KoppsaTopic |
| KoppsaStore | User palettes, history, presets, trash, origin thumbnails, user collections and tags, autosave, file locations | KoppsaEngine, KoppsaTopic, KoppsaTokens, KoppsaLibrary |

KoppsaTopic needs library candidates (doc 03, 9.1), but never depends on KoppsaLibrary. It defines a `LibraryCandidateSource` protocol; KoppsaLibrary depends on KoppsaTopic and implements it (it also uses the vocabulary and scoring for validation), and the app passes the library's implementation in. This keeps the dependency graph one-directional.

## 4. Concurrency

- Engine types are value types and `Sendable`. Engine functions are synchronous and pure.
- **Fast operations** (dials, alternatives, single conversions, enforcement): called directly on the main actor during live dragging. Their budgets (doc 02, 15) are far below one frame.
- **Heavier operations** run off the main actor via `async` wrappers:
  - `ExtractionService` (actor): decodes and clusters images, caches the clusters per image so the tone count slider (doc 02, 4.7) only reruns selection.
  - `ProposalService` (actor): generates and scores topic proposals.
  - `LibraryService` (actor): loads `library.bin` once, answers queries.
- **Cancellation:** a new request for the same service cancels the previous one (for example typing a new topic while proposals are being generated).
- **UI state:** one `@Observable @MainActor` model per window (`PaletteSession`) holding the current palette, selection, stage, token system and history cursor.

## 5. Storage

### 5.1 Locations

All user data lives in the app's sandbox container under `Application Support/Koppsa/`:

```
Application Support/Koppsa/
  Palettes/
    <palette-uuid>/
      palette.json        current state (palette, roles, dials, token system, topic, tags, presets)
      history.jsonl       history: JSON Lines, a header line, then one record per line (5.2)
      origin.jpg          small thumbnail of the source image, if any (max 512 px)
  Trash/
    <palette-uuid>/       deleted palettes, kept 30 days (doc 06, 4.10)
  Collections.json        user collections
Caches/Koppsa/
  maxchroma-srgb.bin      lookup table (doc 02, 5.3)
  maxchroma-p3.bin
```

Settings use `UserDefaults`.

### 5.2 File rules

- JSON via `Codable`, every file with a `schema` integer for migrations.
- Written atomically (temporary file, then replace).
- **Autosave:** 500 ms after the last change, at most 5 s after the first unsaved change, and on window close and app quit. One save appends every pending change to the history in one write, then writes `palette.json` with `historyCursor` on the last appended record; history is always written first. Saves never overlap; a failed save keeps its work and is retried by the next change or flush; if the palette folder is gone, autosave stops and never recreates it. A live drag (dial, slider, fine edit) is one history change, recorded when it ends.
- **History** (`history.jsonl`, JSON Lines, so a change is an append, not a rewrite): line 1 is a header `{"kind":"header","paletteID":…,"schema":1}`; every further line is one record with `id`, `parent`, `seq` (one more per line across the file), `date` and `change`. A change is a palette operation with its seed and parameters (doc 02, 14), an operation's result (extract, restore), a roles change, a token edit (doc 05, 4.1), or a snapshot of the whole state (palette, roles, token system). Branches are records with the same parent. The file starts with a snapshot of the starting state, and a snapshot is written after every 50th non-snapshot record, with that record as its parent. Any state is rebuilt from the nearest snapshot of an ancestor by replaying forward; palette, result and roles changes rebuild the tokens (doc 05, 4.2). `palette.json` keeps `historyCursor`, the record the palette shows.
- **Appending** is one write and a sync. A cut-off last line (a crash mid-append) is ignored and reported, and dropped by the next append; a damaged line before the last makes the file unreadable, and it is never rewritten.
- **Folding:** History keeps at least the newest 5,000 operations; it folds back to 5,000 once it passes 5,500, so the file is rewritten once per 500 operations, not on every change. The newest 5,000 non-snapshot records (by seq) are kept. A kept record whose parent is dropped gets a snapshot of that parent's state in its place, under the same ID, so references stay valid. The file is then replaced atomically.
- **Source images are never copied.** Only the 512 px thumbnail is stored, for display of the palette's origin.

### 5.3 Library data

The built-in library is read-only and lives inside the app bundle as `library.bin` (section 9). User palettes never write to it.

## 6. Colour, images and rendering

### 6.1 Swatches

Swatches are drawn with SwiftUI `Color` created in the Display P3 colour space from the engine's OKLCH values (converted by KoppsaColor). macOS colour-manages them for the actual display. On sRGB displays, P3-only colours are shown gamut-mapped and carry the P3 flag (doc 02, 5.4).

### 6.2 Image decoding (Image door)

1. Read with ImageIO (`CGImageSource`): PNG, JPEG, HEIC, TIFF, WebP. PDFs: first page rendered with Core Graphics.
2. **Two-stage downsample** to keep memory small: ImageIO creates a thumbnail with a long edge of 1280 px, then that thumbnail is converted to linear Display P3 float and area-averaged to the 320 px long edge in linear light with Accelerate (vImage). A 24 MP image therefore never exists as a full-size float buffer (which would need about 380 MB).
3. Clustering (doc 02, 4.2) on the 320 px image runs on the CPU with SIMD types. At about 80,000 pixels, k-means with k = 16 stays well under the 120 ms budget, so no GPU work is needed in v1.

### 6.3 Screen colour picker

The loupe uses AppKit's `NSColorSampler`. The returned colour is converted to Display P3, then to OKLCH.

### 6.4 Previews

Apply previews (doc 06, 4.7) are SwiftUI views driven by the role mapping, the semantic tokens and the chosen fonts. Thumbnails of previews (role shuffle grid, library inspector) are rendered with `ImageRenderer`.

Fonts come from the fonts installed on the Mac (Core Text font collection). Koppsa never embeds or copies font files.

## 7. Topic engine on Apple frameworks

### 7.1 Language adapter protocol

```swift
protocol TopicInterpreter: Sendable {
    func interpret(_ text: String, vocabulary: Vocabulary) async -> [MatchedTerm]
}
```

`MatchedTerm` carries a vocabulary or industry ID, a modifier (`none`, `very`, `slightly`, `not`) and the span of text it came from.

### 7.2 Keyword and embedding interpreter (macOS 14 and up)

- Normalisation and phrase matching as in doc 03, 6.1.
- Lemmas from `NLTagger` with the lemma scheme.
- Unknown words: `NLEmbedding.wordEmbedding(for: .english)`. If the system returns no embedding (it can be unavailable), unknown words are simply ignored and shown greyed.

### 7.3 Foundation Models interpreter (macOS 26 and up)

- Used only when `#available(macOS 26, *)` and the system language model reports it is available on this Mac.
- **Hybrid.** The keyword pass (phrases, known forms, lemmas, modifiers, stop words, without embedding) runs first and keeps its spans. Only the words it left unresolved go to the model, with the full text as context. The model maps each unresolved word to one ID or to nothing.
- Output is constrained with guided generation: a `DynamicGenerationSchema` built at runtime, an array of items, each with a `word` restricted by `anyOf` to the unresolved words, an `id` restricted by `anyOf` to the vocabulary and industry IDs, and a `modifier` restricted to the four modifiers. It is converted with `GenerationSchema(root:dependencies:)` and sent with `respond(to:schema:)` on a new `LanguageModelSession` per call.
- Every returned item is still checked before use: the word must be one of the unresolved words and the ID must exist; an ID the keyword pass already matched is skipped; a word returned twice keeps its first item.
- Timeout: 3 seconds. On timeout, any error or an unavailable model, the keyword and embedding interpreter (7.2) runs instead, without any message to the user.
- Instructions to the model are fixed in code, short, and describe only the mapping task.
- Words the model leaves unmapped stay greyed out.

### 7.4 Choice at runtime

The app picks the Foundation Models interpreter when available, otherwise the keyword and embedding interpreter. A hidden setting forces the keyword path, for testing both on one Mac: the user defaults key `KoppsaForceKeywordInterpreter` (Bool, default false), read through `TopicInterpreters.forceKeywordDefaultsKey` and passed to `TopicInterpreters.preferred(forceKeyword:)`.

## 8. Token system and export

- The token system is rebuilt from the palette on every change (budget under 10 ms, doc 02, 15) and stored with the palette.
- **Exporters are pure functions:** token system plus options in, file contents out. Writing to disk is a separate step in KoppsaStore.
- **Number formatting is locale-independent.** All numbers in exports are formatted with a fixed POSIX format (decimal point, fixed decimals), never with the user's locale. On a German system, the default formatting would write decimal commas and break CSS and JSON.
- **Deterministic output:** fixed key order in JSON (as specified in doc 05, not alphabetical by accident), fixed line endings (LF), a trailing newline.
- **Destination folders** are chosen with an open panel and stored as security-scoped bookmarks in the preset, so "Export again" works after relaunch.
- **Overwrite safety:** the SHA-256 of every written file is stored in the preset; on export again, a file whose current hash differs triggers the dialog from doc 06, 4.9.

## 9. Library build

- `library-build` (in `Tools/`) reads `library/palettes/*.json`, `vocabulary.json`, `industries.json`, `naming.json` and `collections.json`, validates everything with the same code as `library-validate`, computes derived data (doc 04, 6) and writes `library.bin`.
- `library.bin` is the encoded library data compressed with LZFSE (Apple's Compression framework). It also carries the library version and a content hash.
- The Xcode project runs `library-build` as a build phase before compiling the app. A validation failure fails the build with the file and rule named.
- At launch, `LibraryService` loads `library.bin` lazily on first use. Budget: under 50 ms for 500 palettes.

### 9.1 Curator mode

- Enabled by a launch setting (doc 04, 10.1).
- The repo folder is chosen once with an open panel and stored as a security-scoped bookmark.
- Accepting a palette writes `library/palettes/kp-NNNN.json` into that folder. The new ID is the highest existing ID plus one, counting `library/retired/` too.
- The dashboard runs the same coverage and calibration code as `library-report`.

## 10. Sandbox and entitlements

| Item | Setting |
|---|---|
| App Sandbox | On |
| User-selected files | Read and write (open and save panels, drag and drop) |
| App-scoped bookmarks | On (export destinations, curator repo folder) |
| Network | Outgoing connections only, used solely for the release check (section 12) |
| Hardened runtime | On |
| Camera, microphone, contacts, location | Off |

## 11. Build, signing and release

1. **CI** (GitHub Actions, macOS runner), on every push and pull request: build, all unit and golden tests, `library-validate`. No signing in CI.
2. **Release** (run locally by `scripts/release.sh`, build plan I2; it uploads and pushes nothing, starts from a clean `build/release` every time and stops at the first error):
   1. Check that project.yml's `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` are the release's (1.0.0 and 1).
   2. Build the Release configuration into `build/release/DerivedData`; the dSYM goes to `dist/Koppsa-<version>.dSYM.zip`, never into the app.
   3. Sign ad-hoc with the hardened runtime and `App/Koppsa.entitlements` (`codesign --force --deep --options runtime --sign -`); no paid Apple Developer Program and no notarization (section 17).
   4. Verify: `codesign --verify --deep --strict`, the signed entitlements equal the project's, Info.plist's version and build, `library.bin` equals a fresh `library-build` of `library/`, AppIcon in `Assets.car`.
   5. Package `dist/Koppsa-<version>.dmg`: UDZO, volume "Koppsa" and the version without a trailing ".0" ("Koppsa 1.0"), Koppsa.app and an Applications link, the install window of screen 52 (background rendered by `scripts/render-dmg-background.swift`, `.DS_Store` written by dmgbuild from pip in `build/release-tools/venv`; no Finder window). The app inside is verified again.
   6. Write `dist/Koppsa-<version>.dmg.sha256` and `dist/latest.json` (section 12) with the lines of `docs/release-notes/<version>.md`.
   7. By hand, outside the script: put the DMG and `latest.json` on koppsa.com under `/releases/`.
   8. The website's guide page has the first-open steps for an app from outside the App Store (`docs/notes/first-open.md`).

## 12. Updates

- **Source.** `GET https://koppsa.com/releases/latest.json`. The file describes the newest release:

  ```json
  {"version":"1.1.0","build":12,"released":"2027-01-15","notes":["Harmony: Square and rectangle structures","Small fixes"],"dmg":"https://koppsa.com/releases/Koppsa-1.1.0.dmg","sha256":"<hex>","minimumMacOS":"14.0"}
  ```

  | Field | Type | Meaning |
  |---|---|---|
  | `version` | string | Semantic version, `MAJOR.MINOR[.PATCH]`; a pre-release or build suffix after `-` or `+` is ignored when comparing |
  | `build` | integer, above 0 | `CFBundleVersion`; orders two releases of the same version |
  | `released` | string, `yyyy-MM-dd` | Shown in the update sheet ("Released 15 Jan") |
  | `notes` | array of strings | One line each; `"Title: detail"` shows as a titled row, any other line as its detail |
  | `dmg` | string, https URL | The disk image; Download update opens it in the default browser |
  | `sha256` | string, hex | The disk image's SHA-256, for the download page and the release script (the app does not download it) |
  | `minimumMacOS` | string | The oldest macOS the release runs on; a release above the running macOS is ignored |

  A missing field, a value of the wrong type, a `dmg` that is not https or a version with no number makes the whole file unusable.
- **Newer** means a higher version, compared number by number (missing numbers are 0), then a higher build.
- **Request.** A plain HTTPS GET: no cookies, no cache, no credentials, no query, no identifiers; the only header the app sets is `User-Agent: Koppsa/<version>` (and a constant `Accept-Language: en`, so the system does not send the Mac's languages). 10 s timeout; only an HTTP 200 counts.
- **When.** Settings > Updates > Check automatically (on by default): at most once in 24 hours, counted from the last attempt, at launch and whenever the app becomes active. Check now and Koppsa > Check for updates… always ask. There is no channel.
- **Failures** (offline, 404, bad JSON, wrong types) are silent: they are logged (category `updates`) and keep the last known state. Only Check now and the menu item say "Couldn't check right now".
- **When a newer release is known** the sidebar's Settings row shows "1.1 ready" in place of ⌘, (the toolbar shows it while the full sidebar is not shown); it opens the update sheet (screen 33): version, release date, notes, Download update and Later. Later hides the pill until a newer release is known. The Koppsa menu and the command palette get Download update.
- **Download update** opens the `dmg` URL in the default browser (NSWorkspace). The app downloads and installs nothing itself; Sparkle is not used in v1, because its automatic install relies on a stable code-signing identity, which an ad-hoc signed app does not have.
- This is the only network access in the app (the `com.apple.security.network.client` entitlement). No analytics, no telemetry, no account. No text in the app names where releases are hosted.

## 13. Logging and errors

- `os.Logger` with one subsystem and a category per module. Logs stay on the Mac.
- Crashes are reported only through macOS's own crash reporting, which the user controls.
- User-facing error messages are the ones written in doc 06; internal errors map to them, never to raw error text.

## 14. Localisation

v1 ships in English. All user-facing text goes through a String Catalog from day one, so German or another language can be added later without touching code.

## 15. Tests

| Layer | What | How |
|---|---|---|
| KoppsaColor | Reference tables (doc 02, 3.8 and 9.3), 10,000-colour round trip, gamut mapping properties | Swift Testing |
| KoppsaEngine | Extraction behaviour (doc 02, 4.9), locked tones untouched, determinism, ramps (doc 02, 11.7), replay of every operation kind | Swift Testing with synthetic images generated in the test |
| KoppsaTopic | All cases in doc 03, 14, for both interpreters (Foundation Models tests run only where available) | Swift Testing |
| KoppsaLibrary | All cases in doc 04, 16 | Swift Testing with fixture palettes |
| KoppsaTokens | Golden ramps, enforcement outcomes, byte-identical golden export files (doc 05, 13), export under German locale | Swift Testing, golden files in `Tests/Golden/` |
| KoppsaStore | Atomic writes, autosave, history replay from snapshots, trash expiry, schema migration | Swift Testing with a temporary folder |
| Performance | Every budget in doc 02, 15 and section 16 below | XCTest `measure`, on an M1 |
| App | Smoke tests: launch, open each door, export | XCUITest, few and stable |

Golden files are updated only on purpose, with a script that rewrites them and shows the diff.

## 16. App-level performance budgets (M1, release build)

| Measure | Budget |
|---|---|
| Cold launch to Start screen | under 600 ms |
| Library first load | under 50 ms |
| Topic proposals (keyword path) | under 80 ms from Return |
| Memory, typical session | under 250 MB |
| Memory, image extraction peak | under 120 MB above baseline |

## 17. Decisions

| Topic | Decision |
|---|---|
| Apple Developer Program | Not used. Koppsa is released as a free, ad-hoc signed DMG from koppsa.com (Phase I2; it was GitHub Releases before). |
| Update check | Settings > Updates > Check automatically, on by default, at most once a day (Phase I1 replaced the second-launch question with this setting). Source and format in section 12. |
| Repository | Private during the build. Made public at launch, with the history squashed into one commit, and CI switched back on. |


## 18. Wallpapers (`KoppsaWallpaper`)

Specified in doc 10, sections 6 and 7. Summary for the architecture:

- **Package:** `KoppsaWallpaper`, depends on `KoppsaColor` and `KoppsaEngine` only. Holds the eleven form definitions (parameters, ranges, defaults, element types), the recipe model (Codable, versioned, tone slots by tone id) and the renderer. Recipe schema 3: besides the current form (`formParams`, `seed`) the recipe keeps `savedForms`, one `FormState` (form parameters and seed) per other form visited, so a switch back restores that form exactly; Finish, tone settings, frozen colours and the palette link are shared. Schema 1 and 2 files read with no saved forms (their form is the only state) and are written back as 3. Renders and thumbnails never see `savedForms` (the render key leaves them out); the history records the whole recipe, so undo and redo keep every form's state.
- **Tone slots (recipe schema 2):** `ToneRef` is a palette slot (tone id, the tone's lightness when assigned, an optional mix, `lightnessShift` -0.4 to 0.4, `chromaScale` 0 to 3, `hueShift` -180 to 180, `opacity`) or, with `custom` set, a custom slot (an OKLCH colour, C up to 0.4, plus `opacity`) that never follows the palette. `ToneTable.resolve` gamut maps either into the render's gamut. Schema 1 files read as they were (hue shift 0, no custom colour) and save as schema 2; `validated()` clamps every value. Palette swap, Shuffle tones and Describe it's tone placement map palette slots only.
- **Renderer:** Metal compute kernels compiled at run time from the package's `.metal` source (`makeLibrary(source:)`, cached per session), one per form; chosen after K0 (docs/notes/wallpaper-k0.md) because it runs on macOS 14 and builds without the separate Metal Toolchain, at the same speed as Core Image, plus shared grain and dither passes. Input: tones in linear light, parameters, seed, output size. Output: a CGImage at the exact size. Preview, thumbnails and export use the same path at different sizes, never an upscaled image.
- **Determinism:** the engine's seeded generator; no time or device input. Golden tests compare small renders by hash with a tolerance.
- **Budgets (M1, release):** preview update under 16 ms at 1440 x 900; thumbnails off the main thread; 6K export under 1 s; 8K under 2 s.
- **Store:** wallpapers are documents next to palettes in Your library's folder (`Wallpapers/<id>.json`), autosaved like palettes, with history, Recently deleted and undo. Set-as-desktop images in the container (doc 10, 5.2).
- **Desktop picture:** `NSWorkspace.setDesktopImageURL(_:for:options:)` per screen; works from the sandboxed ad-hoc signed app (verified in K0 on macOS 27.0.1, docs/notes/wallpaper-k0.md). The read-back lags; the app confirms by re-reading for up to 5 s.
- **Popover panel:** the wallpaper popovers (tone picker, output menu, palette menus, the … menu) open in `WallpaperPopoverPanel`, a borderless, non-activating `NSPanel` without shadow, added as a child window of the main window and hosting the SwiftUI card unchanged. A view opens one with `wallpaperPanel(isPresented:spec:onClose:content:)`, anchored to its own frame in screen coordinates. Placement is a pure function (`WallpaperPopoverPlacement.place`): the preferred side with the design's gap; above or below flips to the other side when it does not fit the visibleFrame of the anchor's screen, and goes beside the anchor (the side with more room) when neither fits; left or right flips, then goes below or above; then the panel is shifted into the visibleFrame, 8 pt in from its edges. `WallpaperPopoverCenter` keeps one open and closes it on Esc (the panel's own layers first), a click outside, the main window moving, resizing, miniaturising or changing full screen, key leaving the panel and the window, the app deactivating, or its anchor leaving the window.
- **Describe it** (doc 10, 5.6), in `KoppsaWallpaper/Describe`. The intent: `WallpaperIntent`, every field optional (form, softness, contrast, grain, grainSize, blur, complexity, scale, blend, angle, leadTone, groundTone, usedWords); `validated()` drops values outside their ranges. Two engines behind `WallpaperDescriber`, like the topic engine (section 7): `WallpaperWordsDescriber` (the built-in words, `WallpaperWords` reading `wallpaper-words.json`, macOS 14 and up) and `WallpaperHybridDescriber` (built-in words first, then a `WallpaperIntentModel` fills the intent: `FoundationModelsWallpaperIntent` with a run-time `DynamicGenerationSchema`, macOS 26 and up, 3 s timeout, every value checked again, silent fallback). `WallpaperDescribers.preferred(forceKeyword:)` chooses; `KoppsaForceKeywordInterpreter` forces the words. The mapper: `IntentMapper.apply(_:to:palette:aspect:)` switches the form first when the intent names another, then applies Finish and one table per form, places groundTone and leadTone by swapping tones, and validates; the palette and its tones never change. `IntentMapper.changes` writes the applied line. Names: `WallpaperNames` (the rule, numbering, model names checked and limited to 1 s through a `WallpaperNamer`). The app's `WallpaperDescribeModel` (one per editor) marks the words 150 ms after the last key and applies through the editor's `apply`, one undo step.
