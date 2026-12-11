# Koppsa 04: Library System

Koppsa, Vissor. Spec v0.1.
Depends on: 01 Concept (v0.3), 02 Colour engine (v0.1), 03 Mood and topic engine (v0.1).
Feeds: 06 Flows, 07 Screen design, 08 Architecture, 09 Build plan.

This document defines the built-in library: how a palette is stored, how it is tagged, how collections work, how the app searches and shuffles it, the rules a palette must pass to get in, and the curation workflow and tooling Visar uses to fill it with 250 to 500 palettes.

## 1. Principles

1. **Curated, not scraped.** Every palette is chosen and reviewed by Visar (later also by reviewed community contributors). Quality beats count.
2. **One palette, one file.** Each palette is a small JSON file in the repo, so every addition or change is a readable diff.
3. **Tags are the structure.** Collections, filters, topic matching and calibration all come from the same tags, which use the vocabulary IDs from doc 03. No second taxonomy.
4. **Offline and bundled.** The library ships inside the app. Updates arrive with app updates. The app never downloads palettes.
5. **No third-party images, no brand names.** Palettes may be drawn from reference images, but the images are never stored in the repo or shipped, and palettes never name brands, artworks or people they were inspired by.

## 2. Repository layout

```
library/
  palettes/
    kp-0001.json
    kp-0002.json
    ...
  collections.json        editorial collections (section 5.2)
  vocabulary.json         from doc 03
  industries.json         from doc 03
  naming.json             from doc 03
  LICENSE-LIBRARY.md      licence for the library data (section 12)
tools/
  library-validate        CI validation (section 8)
  library-report          coverage and calibration report (section 9)
```

At build time, a build step reads every palette file, validates it, computes derived data (section 6) and writes one compact `library.bin` into the app bundle. The source JSON files are never read at runtime.

## 3. Palette file schema

```json
{
  "schema": 1,
  "id": "kp-0042",
  "name": "Roasted dusk",
  "tones": [
    { "oklch": [0.9120, 0.0180, 78.40], "weight": 0.40 },
    { "oklch": [0.6050, 0.0920, 52.10], "weight": 0.25 },
    { "oklch": [0.3810, 0.0610, 40.70], "weight": 0.15 },
    { "oklch": [0.5480, 0.1520, 31.20], "weight": 0.10, "accent": true },
    { "oklch": [0.2240, 0.0150, 60.00], "weight": 0.10 }
  ],
  "tags": {
    "mood": ["warm", "earthy", "calm"],
    "light": ["dusk"],
    "season": ["autumn"],
    "material": ["wood", "terracotta"],
    "place": [],
    "era": [],
    "audience": [],
    "industry": ["coffee", "restaurant"]
  },
  "lens": { "coffee": "fit", "restaurant": "fit" },
  "source": { "kind": "reference", "note": "" },
  "curator": "visar",
  "added": "2026-12-20",
  "revision": 1
}
```

| Field | Rule |
|---|---|
| `schema` | Integer. Current version 1. The build step migrates older versions. |
| `id` | `kp-` plus four digits, assigned in order, never reused, never changed. |
| `name` | Short designer name, unique across the library, 1 to 3 words, sentence case. |
| `tones` | 3 to 8 tones. OKLCH as `[L, C, h]` with 4, 4 and 2 decimals. Weights sum to 1.00 (±0.005). Order matters: it is the display order. |
| `accent` | Optional, at most one tone. Marks the intended accent for role assignment. |
| `tags` | Every facet key present (empty array allowed). Every value must exist as an ID in `vocabulary.json` (or `industries.json` for `industry`) with the matching group. |
| `lens` | For each industry tag: `fit` (reads as the category) or `stand-out` (deliberately leaves the category's usual hues). Used by the category lens (doc 03, 8.3). |
| `source.kind` | `original` (made from scratch), `reference` (drawn from an inspiration image, image not stored), `historical` (from a public-domain colour source, section 11). |
| `source.note` | Free text, kept short. For `historical`, the exact source and plate or entry. Never a brand, artwork title or person for `reference`. |
| `curator` | Who added it. `visar` for now; contributor handle later. |
| `added` | ISO date. |
| `revision` | Starts at 1, increases on every change to tones or tags. |

Derived values (signature, hex, role mapping) are never stored in the file. They are always computed from the tones, so they cannot drift.

## 4. Tags

### 4.1 Facets

| Facet | Values from | Required |
|---|---|---|
| `mood` | vocabulary group `mood` | at least 2 |
| `audience` | vocabulary group `audience` | optional |
| `light` | vocabulary group `light` | optional |
| `season` | vocabulary group `season` | optional |
| `material` | vocabulary group `material` | optional |
| `place` | vocabulary group `place` | optional |
| `era` | vocabulary group `era` | optional |
| `industry` | `industries.json` | optional |

Besides the required moods, every palette has at least one tag in another facet. That keeps every palette reachable from more than one collection.

### 4.2 Tag suggestions

When Visar tags a palette in curator mode (section 7), the app suggests tags so he only confirms or rejects:

1. For each vocabulary word, build a single-word `MoodTarget` (doc 03, section 7) and score the palette against it (doc 03, 9.2).
2. A word fits when, for every axis it sets, `d = max(0, |value - ideal| - tolerance) / tolerance` is at most 0.5 (the value lies within 1.5 × tolerance of the ideal), and its `hueBreach` is 0. A positive score cannot be the test: a word without preferred hues scores exactly 0 for a perfect fit, so it could never be suggested.
3. Fitting words are ranked by score (best first), then id. The top 8 are suggested, grouped by facet in facet order, best first inside a facet.
4. Top-up: when fewer than 2 mood words are suggested, the best-ranked remaining mood words are added (by score, even if they do not fit) until there are 2; when no non-mood word is suggested, the single best-ranked non-mood word is added. Top-up words are marked weak, come after the top 8 and do not count toward it.
5. For industries, suggest `fit` when the conventional hues cover at least 40% of the palette's chromatic weight and every conventional axis has `d <= 0.5`, and `stand-out` when coverage is 0 and every conventional axis has `d <= 0.5`. At most 3 industries: fit ones by coverage (best first), then stand-out ones by score, then id. Industries are never weak and never topped up.

Suggestions are never applied automatically. Industry suggestions are never written automatically, not even for fixtures; only the curator confirms them.

## 5. Collections

### 5.1 Facet collections (automatic)

Every vocabulary word and industry with at least 5 tagged palettes becomes a browsable collection on its own, grouped by facet: Mood, Season, Material, Place, Era, Light, Audience, Industry. Nothing to maintain: tag a palette and it appears in its collections.

Order inside a facet collection: palettes with the word earlier in their tag list first (a curator signal of how strongly the word applies), then by `added`, newest first.

### 5.2 Editorial collections (hand-made)

`collections.json` holds a small number of hand-made collections with their own order and words, for example a "Starting points" set for first launch.

```json
{
  "id": "starting-points",
  "title": "Starting points",
  "description": "Twelve palettes that show the range of the library.",
  "palettes": ["kp-0003", "kp-0017", "kp-0042"],
  "cover": "kp-0042"
}
```

Editorial collections are optional. v1 needs only one: `starting-points`, shown on the start screen.

## 6. Derived data and index

Computed at build time for every palette and stored in `library.bin`:

- OKLab for every tone, and sRGB and Display P3 hex (gamut mapped, doc 02, 5).
- Mood signature (doc 02, 6) and neutral share (doc 03, 2).
- Default role mapping (doc 02, 10.1) and `uiReady`: true when text against background reaches WCAG 4.5 and the accent reaches 3.0 without synthesised tones.
- Generated label (doc 03, 10) for internal use when matching.
- Filter flags (section 6.1).

With at most a few thousand palettes, every search is a linear scan over this in-memory data. No database, no search index needed. Every query stays well under 5 ms.

### 6.1 Filters

| Filter | Options | Definition |
|---|---|---|
| Tones | 3, 4, 5, 6, 7, 8 | tone count |
| Base | light, dark, any | default background L >= 0.85 / <= 0.25 |
| Intensity | muted, balanced, vivid | Cmean < 0.06 / 0.06 to 0.12 / > 0.12 |
| Temperature | cool, neutral, warm | temperature < -0.25 / -0.25 to 0.25 / > 0.25 |
| Contrast | low, medium, high | contrast < 0.40 / 0.40 to 0.65 / > 0.65 |
| UI ready | on, off | `uiReady` |

Filters combine with AND, and also apply inside a collection.

## 7. Using the library in the app

### 7.1 Browse

The library door (doc 01, 5.2) shows facet collections and editorial collections, the filter bar, and a grid of palettes. Opening a palette sends a copy into Iterate; the library original never changes.

### 7.2 Search

One search field, three behaviours detected from the input:

| Input | Behaviour |
|---|---|
| Words (`calm autumn`) | Palettes whose tags or name contain the words (after the doc 03 parsing, so synonyms work), ranked by how many words match, then by topic score |
| A colour (`#B4532A`, `oklch(...)`, or picked with the loupe) | Palettes containing a tone within ΔE_OK 0.08, ranked by the closest tone |
| "Similar" from any palette | Palettes ranked by `paletteDistance` (doc 03, 9.3), excluding near-duplicates |

### 7.3 Shuffle from the library

One key shows the next palette from the current collection plus filters. It uses a seeded shuffle bag: every palette in the current set appears once before any repeats. Changing the collection or a filter starts a new bag.

### 7.4 Engine interfaces

These implement the interfaces named in doc 02 (8.3) and doc 03 (9.1):

```swift
func nearestLibraryPalettes(to signature: MoodSignature, limit: Int) -> [Palette]
// ranked by signatureDistance (doc 02, 6)

func libraryCandidates(for target: MoodTarget, limit: Int = 12) -> [Palette]
// palettes tagged with any matched word or industry (lens mode respected),
// plus palettes scoring in the top 5% against the target, deduplicated, best first

func libraryTones(near signature: MoodSignature, maxDistance: Double = 0.15) -> [Tone]
// tones from palettes within the distance, used by Library shuffle (doc 02, 7.3)
// and "Ask the library" (doc 01, 6)
```

## 8. Quality rules

A palette must pass every hard rule to enter the library. The validation runs in curator mode on every edit (shown as a live checklist) and again in CI on every commit.

### 8.1 Hard rules

1. Schema valid; all fields present; `id` unique and in format.
2. 3 to 8 tones; weights sum to 1.00 (±0.005); every weight >= 0.03.
3. Every tone inside Display P3. (sRGB-only is not required; P3-only tones are marked in the app.)
4. No two tones closer than ΔE_OK 0.06 (`distinct`, doc 02, 3.6).
5. At least 2 mood tags and at least 1 tag in another facet; every tag exists in the vocabulary or industries with the right group.
6. Every industry tag has a `lens` value.
7. `name` unique (case-insensitive) and 1 to 3 words.
8. `source.kind` set; `historical` requires a `source.note`.

### 8.2 Warnings (shown, do not block)

1. **Near-duplicate:** `paletteDistance` to an existing palette below 0.04. The curator sees both side by side.
2. **Tag disagreement:** a mood tag whose single-word score for this palette is strongly negative (the palette contradicts its own tag).
3. **Not UI ready:** shown so the curator knows; many fine palettes are for print or illustration.
4. **Crowded region:** more than 15 palettes already within `signatureDistance` 0.06.

## 9. Coverage and calibration report

`library-report` (also shown inside curator mode as a dashboard) answers two questions: where the library is thin, and whether the vocabulary values from doc 03 agree with the palettes.

### 9.1 Coverage

| Check | Target for 500 palettes (scaled down for smaller counts) |
|---|---|
| Palettes per vocabulary word | at least 5 for every word that should appear as a collection |
| Palettes per industry | at least 6, with at least 2 `fit` and 2 `stand-out` |
| Key bands (dark / mid / light Lmean) | each at least 20% of the library |
| Intensity bands (muted / balanced / vivid) | each at least 20% |
| Temperature bands (cool / neutral / warm) | each at least 20% |
| Tone counts | at least 15% each for 4, 5 and 6 tones |
| UI ready | at least 50% |

The report lists gaps in plain words, for example "dark, vivid and cool: 3 palettes" or "velvet: 1 palette". That list is what the next curation batch fills.

### 9.2 Vocabulary calibration

For every vocabulary word with at least 5 tagged palettes:

1. Compute each axis over those palettes (median and the 15th to 85th percentile range).
2. Flag the axis when the word's `ideal` lies outside that range, or when the word's `ideal ± tolerance` covers fewer than 60% of its palettes.
3. Offer a suggested correction: ideal set to the median, tolerance set to half the 15th to 85th percentile range. Applying it rewrites the value in `vocabulary.json` (a normal reviewed diff).

This closes the loop from doc 03: the starter values get corrected by Visar's real choices, not by guesswork.

## 10. Curation workflow and tooling

### 10.1 Curator mode

Curation happens inside Koppsa itself, so Visar curates with the same extraction, iteration and preview tools users get. Curator mode is a hidden mode:

- Enabled with a launch setting (for example `defaults write <bundle id> curatorMode -bool true`) and a configured path to the local repo checkout.
- Never visible in release builds unless enabled.
- Writes palette files straight into `library/palettes/` in that checkout. Committing and pushing stays with Visar.

### 10.2 Curator screens

| Screen | Purpose |
|---|---|
| Intake queue | Drop a folder of reference images (or paste many). Each image is extracted (doc 02, 4) and lands in a queue as a draft palette. The images stay where they are; only colour values are kept. |
| Palette editor | The normal Iterate and Apply tools, plus a tag panel with suggestions (4.2), name field, source fields, accent marker, and the live quality checklist (8). Buttons: Accept, Reject, Skip. |
| Library dashboard | Coverage and calibration report (9), with each gap clickable to filter the library or start a batch for it. |
| Collections editor | Create and order editorial collections (5.2). |

Drafts can also come from the other doors: a topic proposal, a seed colour or a harmony can be sent to the queue with one action.

### 10.3 Speed target

About 1 minute per palette in the editor: extraction already done, tags suggested, name suggested from the label (doc 03, 10), checklist green. 100 palettes is then roughly two focused sessions.

Keyboard flow: `Return` accept, `Delete` reject, `Tab` through tag suggestions, `Space` toggles the selected suggestion, arrow keys move through the queue.

### 10.4 Batches

| Batch | Size | Focus | Why first |
|---|---|---|---|
| 1 | 100 | Mood words and industries (fit and stand-out) | The topic door depends on them most |
| 2 | 100 | Seasons, light and materials | Rounds out the most-used facets |
| 3 | 100 | Places, eras, audiences | Completes the vocabulary |
| 4 and on | to 500 | Gaps from the coverage report | Fills thin regions instead of adding more of the same |

After each batch: run calibration (9.2), review the suggested vocabulary corrections, and accept the ones that agree with Visar's eye.

## 11. Historical sources

Palettes from historical colour references are allowed only from sources that are clearly in the public domain, checked one by one before use. Candidates to check:

- Werner's Nomenclature of Colours (1814, expanded 1821).
- Ridgway's Color Standards and Color Nomenclature (1912).

Any other source is checked before a single colour from it is used. Colour values are taken from reliable reproductions and adjusted by eye; the palette's `source.note` names the source and plate or entry.

Colour combinations drawn from reference images are recorded only as colour values with `source.kind: reference`. This is general guidance, not legal advice: the safe practice is to keep the images out of the repo and out of the app, and never name the brand, artwork or person behind a reference.

## 12. Library licence

The app code is GPL-3.0-or-later. The library data needs its own licence statement, because it is curated creative work. Two options:

| Option | Effect |
|---|---|
| CC BY 4.0 | Anyone may reuse the palettes, including commercially, with credit to Koppsa |
| CC0 | Public domain dedication, no credit required |

Decision: **CC BY 4.0.** It keeps the library open and carries the Koppsa name with any reuse.

## 13. Community contributions (later)

- Contributors add palette files through pull requests on GitHub, using the same schema.
- CI runs `library-validate`; a pull request with a failing hard rule cannot merge.
- Visar reviews every contribution by eye before merging.
- Contributors are credited in `curator` and on the library page of the website.
- Contribution guidelines (taste rules, naming style, tagging rules) are written when the community phase opens.

## 14. Versioning and updates

- The library has its own version, for example `library 1.3`, shown in the app's About window.
- A palette's `id` never changes. Changing tones or tags increases `revision`.
- Removing a palette: the file moves to `library/retired/`, so its ID is never reused. A user's own palette that was copied from it is unaffected, because copies are independent.
- New library versions ship only with app updates.

## 15. Decisions

| Topic | Decision |
|---|---|
| Library licence | CC BY 4.0 (section 12) |
| Palette names | Auto-suggested from the label (doc 03, 10) by default; Visar renames where he wants |

## 16. Tests

| Test | Expected |
|---|---|
| Valid palette file | Passes validation, appears in `library.bin` |
| Tag not in vocabulary | Validation fails with the tag and file named |
| Two tones at ΔE_OK 0.05 | Validation fails |
| Weights summing to 0.98 | Validation fails |
| Duplicate name in different case | Validation fails |
| Palette tagged `calm` with Cmean 0.20 | Tag disagreement warning |
| Word with 5 tagged palettes, ideal far from their median | Calibration flag with a suggested correction |
| Shuffle bag over a set of 40 | 40 distinct palettes before the first repeat |
| Colour search for `#B4532A` | Every result has a tone within ΔE_OK 0.08, closest first |
| Build with 500 palettes | `library.bin` built in under 2 s; any query under 5 ms at runtime |
