# Fuji dawn, end to end (build step I3)

`AppTests/FujiEndToEndTests.swift` runs Fuji dawn through the real sessions and services. It works on a temporary
store and opens no window. It has three tests:

- **topicFlow**: the topic → Iterate → Apply → Systemize → Export → save, close, reopen.
- **imageFlow**: `fuji.jpg` through the Image door, then the same steps.
- **imageAsExtracted**: the photo's palette before any edit. These are the numbers doc 07, 4 quotes.

The exports are compared byte for byte with `AppTests/Golden/FujiE2E/{topic,image}/`. Each file's date is set to
`YYYY-MM-DD` first, so the goldens hold on any day. Every run writes `report.json` to the test host's temporary
folder, at `~/Library/Containers/de.vissor.koppsa/Data/tmp/fuji-e2e/`. This note is taken from that file. It was
recorded on 2026-12-08 with Koppsa 1.0.0 (1).

Result: **all three tests pass**. All 15 steps below pass.

Two things about the rows below:

- Tone names are blank (`-`) in the Iterate and Apply rows. Extracted and generated tones carry no name. The ramps
  get Koppsa's hue names instead (doc 05, 3).
- The fix lists come from the failure inspector opened on `accent`. Its options are the pair suggestions that also
  fix `text.on-accent` (doc 05, 5.2).

## 1. Topic flow: "mount fuji at dawn"

| Step | What it produced | Result |
|---|---|---|
| Topic | Seed 42, mixed lens, gives 8 proposals. The digest is `9e76c1da25fde1978a4985e4e1646f874127fc027ce37e1cefb35fe920a5053c`, the same as KoppsaTopic's recorded `fujiDigest`. The flow picks the first proposal, **classic seafoam** (`#9acdd2 #7e8c8d #d09673 #91f3fd #fef1f6`), because it is the best scored and first shown | pass |
| Iterate | Locks the accent `#91f3fd`. Shuffling the unlocked tones gives `#e0b9ac #ba9ed5 #928b81 #91f3fd #ecf4fc`. Temperature +5 steps moves it from 0.000 to 0.142. Undo returns to the shuffle, redo returns to the dial change, and a new branch is made | pass |
| Apply | **Roles:** background `#ecf4fc`, surface and text synthesised `#1d1217`, accent `#91f3fd`, highlight `#928b81`. **Page pairs:** 16.34, 16.34, 5.38, 14.23, and seafoam on paper 1.15 | pass |
| Systemize | **Ramps:** peach, lilac, seafoam, neutral. 16 tokens; accent pinned at seafoam.600. **Before the fix:** text.on-accent fails in light, 3.79 against 4.5. **Fixes offered:** seafoam.700 5.59, seafoam.800 8.29, Large text only 3.79. Applied seafoam.700. **Dark rule turned on:** pure black ground (the others were already on). No failures after | pass |
| Export | 7 files, all equal to the goldens (section 4) | pass |
| Save, close, reopen | The document is equal after reopening. The history is equal: 8 records, 2 branches. The re-export gives the same 7 files | pass |

Key contrasts after Systemize:

| Token | Light | Dark |
|---|---|---|
| text.primary | neutral.950 11.77 (7.0) | neutral.50 8.71 |
| text.secondary | neutral.700 4.69 (4.5) | neutral.300 5.56 |
| text.accent | seafoam.700 5.11 (4.5) | seafoam.300 8.66 |
| accent | seafoam.700 5.11 (3.0) | seafoam.400 6.56 |
| text.on-accent | neutral.50 5.59 (4.5) | neutral.950 7.99 |

## 2. Image flow: fuji.jpg

| Step | What it produced | Result |
|---|---|---|
| Image door | 5 tones, listed in section 3. They equal the values frozen in `ExtractionTuningTests.extracted` | pass |
| Iterate | Locks the accent Heather `#5c6493`. Shuffling the unlocked tones gives `#2a1d42 #5c6493 #6ca2ad #080200 #a8bc69`. Temperature +5 steps moves it from 0.000 to 0.418. Undo, redo and a new branch work as in the topic flow | pass |
| Apply | **Roles:** background `#080200`, surface and text `#a8bc69`, accent `#5c6493`, highlight `#6ca2ad`. **Pairs:** lemon on charcoal 9.83 (both ways), charcoal on verdigris 7.22, charcoal on heather 3.62 (both ways) | pass |
| Systemize | **Ramps:** aubergine, heather, verdigris, charcoal, lemon, neutral. 16 tokens; accent pinned at heather.600. **Before the fix:** text.on-accent fails in light, 3.72 against 4.5. **Fixes offered:** heather.700 5.29, heather.800 8.22, Large text only 3.72. Applied heather.700. Pure black ground turned on. No failures after | pass |
| Export | 7 files, all equal to the goldens (section 4) | pass |
| Save, close, reopen | Document and history equal: 8 records, 2 branches. The re-export is identical | pass |

Key contrasts after Systemize:

| Token | Light | Dark |
|---|---|---|
| text.primary | neutral.950 12.17 (7.0) | neutral.50 8.94 |
| text.secondary | neutral.700 4.78 (4.5) | neutral.300 5.69 |
| text.accent | heather.700 4.84 (4.5) | heather.300 8.33 |
| accent | heather.700 4.84 (3.0) | heather.400 6.45 |
| text.on-accent | neutral.50 5.29 (4.5) | neutral.950 7.89 |

## 3. fuji.jpg as extracted (doc 07, 4)

The engine uses seed 42, five tones and the default options. The names are Koppsa's hue names.

| Name | Hex | L | C | h | Coverage | Salience |
|---|---|---|---|---|---|---|
| Indigo | `#1b2147` | 0.263 | 0.071 | 274.2 | 46.00% | 0.178 |
| Heather | `#5c6493` | 0.516 | 0.076 | 276.5 | 30.69% | 0.200 |
| Terracotta | `#b68979` | 0.669 | 0.059 | 40.5 | 16.14% | 0.371 |
| Ink | `#02041e` | 0.128 | 0.060 | 269.2 | 4.99% | 0.275 |
| Amber | `#e6ab5f` | 0.781 | 0.116 | 71.2 | 2.18% | 0.628 |

Default roles:

| Role | Tone | Note |
|---|---|---|
| Background | Ink | |
| Surface | Amber | No tone sits 0.03 to 0.12 in lightness from Ink, so the surface takes the text tone |
| Text | Amber | |
| Accent | Heather | |
| Highlight | Terracotta | |

**Apply pairs:**

| Pair | Ratio |
|---|---|
| Amber on Ink | 9.96 (both ways) |
| Ink on Terracotta | 6.60 |
| Ink on Heather | 3.56 (both ways) |

The hint reads: "Two pairs are below 4.5:1 for small text. The weakest is ink on heather at 3.56:1; Systemize can
move it to a passing step."

**Ramps** (16 tokens; light bg is neutral.50 `#f6f6f9`, neutral.950 is `#1e1e20`):

| Ramp | Anchors |
|---|---|
| indigo | Heather at 700 and Indigo at 950 |
| terracotta | 500 |
| ink | 950 |
| amber | 400 |
| neutral | — |

**Systemize, before any fix:**

- The accent is pinned at indigo.600 `#767e9e` and passes its own 3.0 at 3.39:1.
- text.on-accent fails in light: 3.71 against 4.5.
- The pair suggestions are indigo.700 (5.29) and indigo.800 (7.85). Large text only would give 3.71.

| Token | Light | Dark |
|---|---|---|
| text.primary | neutral.950 12.17 | neutral.50 8.94 |
| text.secondary | neutral.700 4.78 | neutral.300 5.69 |
| text.accent | indigo.700 4.84 | indigo.300 8.34 |
| accent | indigo.600 3.39 | indigo.400 6.47 |
| text.on-accent | neutral.50 3.71 (fails) | neutral.950 7.91 |

### New values against the old doc 07, 4

| | Before (hand-tuned design) | Now (what Koppsa extracts) |
|---|---|---|
| Tones | Snow `#efeeff`, Sunrise `#fdaa24`, Reed `#c85c2e`, Fuji `#1f40b6`, Night `#050d39` | Indigo `#1b2147`, Heather `#5c6493`, Terracotta `#b68979`, Ink `#02041e`, Amber `#e6ab5f` |
| Coverage | 2, 5, 9, 46, 38% | 46.0, 30.7, 16.1, 5.0, 2.2% |
| Roles | Background Snow, Surface/Text Night, Accent Fuji, Highlight Sunrise | Background Ink, Surface/Text Amber, Accent Heather, Highlight Terracotta |
| text.on-accent, light | 3.55 at fuji.600 | 3.71 at indigo.600 |
| Pair suggestions | fuji.700 5.10, fuji.800 7.44 | indigo.700 5.29, indigo.800 7.85 |
| text.on-accent, dark | 7.87 on neutral.950 `#1e1d24` | 7.91 on neutral.950 `#1e1e20` |
| Apply pairs | 16.33, 9.75, 7.44 (weakest) | 9.96, 6.60, 3.56 (weakest, below 4.5) |

The photo has no near white: its lightest pixel is L 0.83. It has no blue above C 0.16. Snow and the saturated Fuji
blue therefore cannot come from it. The designed tones stay in the code as the unit-test fixture `Fixtures.fujiDawn`.

## 4. Exported files

The dates are normalised. The hashes are SHA-256 of the files as compared, so they match the goldens. The same
files are written again after reopening.

**Topic** (classic seafoam):

| File | Bytes | SHA-256 |
|---|---|---|
| koppsa-tokens.css | 6869 | `eb2477a14003c0d8ac330fd7997fe875a5374648b8f1291c1338f895603b37b5` |
| koppsa-theme.css (Tailwind v4) | 5784 | `fe56c61606e78ba2130bc791b3d1f5248d1fdd85436af2e614360bc20739c27f` |
| primitives.tokens.json | 6362 | `c47e1af38aa3b47208b1b0dac5955594b4e81727fe96194bafeefea864536f91` |
| light.tokens.json | 2139 | `4f7a720fa65d6611caef02b1dea76e3d43a71e26aefd62975c6b68af67614d39` |
| dark.tokens.json | 2097 | `8bd7f4386da40789e13e45679d1ecb9f3c2924e1df6c0f43fbe4fc9b8aa24ac7` |
| colors.md | 5245 | `e26132a30902eb528056d401067ee82f7a706d8e22b84466853999fa94de94e0` |
| koppsa-export.json | 939 | `65d603b2a91ae038c1f6a4d5d6945d78c6b7d1b4b07791060d9128b1fbbb4bf0` |

**Image** (fuji):

| File | Bytes | SHA-256 |
|---|---|---|
| koppsa-tokens.css | 8900 | `6f615afc9c4f9ae5a5c5c90764a3a088ba8c5c182f40da05399095f35401220b` |
| koppsa-theme.css (Tailwind v4) | 6992 | `199df49d0b05eceb01a6feda0794024745eea11ae9a28876bad21ab7214534d0` |
| primitives.tokens.json | 9174 | `7db92cce77bfb243a37ec253faf818d52c356e94d2f469545a3c0a6b0912633f` |
| light.tokens.json | 2128 | `9ef4650e496ee1bb0fc71af5d1ee23977cff2034b9a681a1fb3e796c3b0b35c8` |
| dark.tokens.json | 2057 | `8e07aed8a5fb78a2feb5b7b994a2985fe0ccf5c4650dd4a022e497d7ffa4cc34` |
| colors.md | 6332 | `63d1ac0394d7f0f77156ef1e6a32a0e8b3882582751c33ef67c5d9c8b134575e` |
| koppsa-export.json | 928 | `9327d507e5e130812dd24013857e670f2cbc1a12e422efb7416f8f1751e70a9f` |

## 5. Re-recording

The goldens freeze today's engine. Any change that moves extraction, proposals, ramps or exporters breaks them on
purpose. To record them again:

1. Delete the folder that changed under `AppTests/Golden/FujiE2E/`.
2. Run the suite once. It fails and writes the new files to the fuji-e2e temporary folder above.
3. Copy the new files back into the repo.
4. Run `xcodegen generate`, then run the suite again.
5. Update this note and doc 07, 4 if the numbers moved.
