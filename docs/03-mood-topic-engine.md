# Koppsa 03: Mood Vocabulary and Topic Engine

Koppsa, Vissor. Spec v0.1.
Depends on: 01 Concept (v0.3), 02 Colour engine (v0.1).
Feeds: 04 Library, 06 Flows, 08 Architecture.

This document defines how Koppsa turns words ("specialty coffee roaster, calm, autumn") into palette proposals: the vocabulary, how words combine, how the category lens works, how proposals are generated, labelled and explained. Everything runs offline.

## 1. Pipeline

```mermaid
flowchart LR
    A[Topic text] --> B[Parse]
    B --> C[Matched words and industries]
    C --> D[Combine into MoodTarget]
    D --> E[Category lens]
    E --> F[Generate candidates]
    G[Library matches] --> F
    F --> H[Score and pick 8 diverse]
    H --> I[Label and explain]
```

## 2. The axes

Every word, industry and palette is described on the same six axes. Five come straight from the mood signature (doc 02, section 6); one is added here.

| Axis | Signature field | Scale | Neutral point |
|---|---|---|---|
| Key | `Lmean` | 0 (very dark) to 1 (very light) | 0.60 |
| Contrast | `Lmax - Lmin` | 0 to 1 | 0.50 |
| Chroma | `Cmean` | 0 to ~0.25 | 0.08 |
| Temperature | `temperature` | -1 (cool) to 1 (warm) | 0 |
| Spread | `hueSpread` | 0 (one hue) to 1 (all around the wheel) | 0.45 |
| Neutral share | new: share of tones with C <= 0.03 | 0 to 1 | 0.30 |

The neutral point is used for negation (section 6.3).

## 3. MoodTarget

The output of parsing and combining. It is what proposals are scored against.

```swift
struct AxisTarget {
    var ideal: Double       // where the axis should sit
    var tolerance: Double   // no penalty within ideal ± tolerance
    var strength: Double    // 0...1, how much this axis matters
}

struct HueArc {
    var from: Double        // degrees, OKLCH hue
    var to: Double          // degrees, clockwise; may wrap past 360
    var weight: Double      // 0...1
}

struct MoodTarget {
    var axes: [Axis: AxisTarget]   // only the axes some word set
    var preferredHues: [HueArc]
    var excludedHues: [HueArc]     // filled by the category lens "stand out"
    var wantsAccent: Bool          // one vivid tone required
    var sourceWords: [MatchedWord] // for the explain panel
    var conflicts: [Conflict]      // for the explain panel
}
```

Axes no word touched stay out of the target and are free during generation.

## 4. Vocabulary format

The vocabulary ships as `vocabulary.json` in the repo. Visar edits it with the curation tooling (doc 04).

```json
{
  "id": "calm",
  "group": "mood",
  "forms": ["calm", "calming", "tranquil", "peaceful", "still"],
  "axes": {
    "key":      { "ideal": 0.78, "tolerance": 0.12, "strength": 0.6 },
    "contrast": { "ideal": 0.45, "tolerance": 0.15, "strength": 0.5 },
    "chroma":   { "ideal": 0.05, "tolerance": 0.03, "strength": 0.8 },
    "spread":   { "ideal": 0.25, "tolerance": 0.15, "strength": 0.5 }
  },
  "hues": [],
  "accent": false,
  "opposes": ["loud", "energetic"]
}
```

Fields:

- `group`: one of `mood`, `audience`, `light`, `season`, `material`, `place`, `era`. Used for the explain panel and library tags.
- `forms`: every word or phrase that maps to this entry, lowercase. Multi-word phrases allowed ("old money", "mid century").
- `axes`: only the axes the word has an opinion on.
- `hues`: preferred hue arcs, if the word implies hues.
- `accent`: true when the word implies one vivid tone (for example "Swiss modern").
- `opposes`: words that pull against it, used to explain conflicts.

## 5. Starter vocabulary

These are starting values for v1, set by reasoning about colour, not measured. Visar tunes them during curation, and the library (doc 04) is used to check them: every word's values must agree with the palettes tagged with that word.

Format in the tables: `ideal ± tolerance (strength)`. Hue arcs in degrees on the OKLCH wheel (red ~29°, orange ~60°, yellow ~105°, green ~142°, teal ~195°, blue ~264°, violet ~300°, magenta ~335°).

### 5.1 Mood

| Word | Key | Contrast | Chroma | Temp | Spread | Neutral share | Hues |
|---|---|---|---|---|---|---|---|
| calm | .78 ± .12 (.6) | .45 ± .15 (.5) | .05 ± .03 (.8) | | .25 ± .15 (.5) | | |
| quiet | .75 ± .12 (.5) | .40 ± .15 (.6) | .04 ± .03 (.8) | | .20 ± .15 (.5) | .50 ± .20 (.4) | |
| serene | .80 ± .10 (.6) | .40 ± .15 (.5) | .05 ± .03 (.7) | -.20 ± .30 (.4) | .25 ± .15 (.5) | | |
| loud | | .75 ± .12 (.7) | .17 ± .04 (.9) | | .60 ± .20 (.5) | .10 ± .10 (.5) | |
| bold | | .75 ± .12 (.8) | .15 ± .04 (.8) | | .45 ± .20 (.3) | | |
| energetic | | .70 ± .12 (.6) | .18 ± .04 (.8) | .40 ± .30 (.5) | .55 ± .20 (.4) | | |
| playful | .72 ± .10 (.4) | | .15 ± .04 (.8) | | .70 ± .20 (.7) | | |
| premium | .35 ± .15 (.6) | .65 ± .15 (.5) | .06 ± .04 (.6) | | .20 ± .15 (.6) | .50 ± .20 (.5) | |
| luxury | .30 ± .15 (.6) | .70 ± .15 (.5) | .06 ± .04 (.6) | | .15 ± .15 (.6) | .50 ± .20 (.5) | 80–95 (.4) |
| elegant | | .60 ± .15 (.4) | .05 ± .03 (.7) | | .20 ± .15 (.6) | .40 ± .20 (.4) | |
| minimal | | | .04 ± .03 (.6) | | .15 ± .10 (.7) | .70 ± .15 (.8) | |
| clinical | .85 ± .08 (.7) | | .05 ± .03 (.6) | -.50 ± .25 (.6) | .15 ± .10 (.5) | .60 ± .20 (.6) | |
| warm | | | | .60 ± .25 (.9) | | | |
| cool | | | | -.60 ± .25 (.9) | | | |
| earthy | .55 ± .15 (.4) | | .07 ± .03 (.7) | .40 ± .25 (.6) | | | 40–110 (.8) |
| natural | | | .07 ± .03 (.6) | .20 ± .30 (.4) | | | 60–160 (.7) |
| fresh | .80 ± .10 (.6) | | .10 ± .04 (.6) | -.10 ± .30 (.4) | | | 100–200 (.6) |
| soft | .82 ± .08 (.6) | .30 ± .10 (.8) | .05 ± .03 (.6) | | | | |
| moody | .28 ± .10 (.8) | .50 ± .15 (.5) | .06 ± .03 (.5) | | | | |
| airy | .86 ± .06 (.8) | .35 ± .12 (.5) | .05 ± .03 (.5) | | | | |
| trustworthy | | .65 ± .15 (.5) | .09 ± .04 (.5) | | .25 ± .15 (.4) | | 220–270 (.6) |
| friendly | .75 ± .10 (.5) | | .12 ± .04 (.6) | .30 ± .30 (.5) | .45 ± .20 (.3) | | |
| serious | | .70 ± .12 (.6) | .06 ± .03 (.6) | | .20 ± .15 (.6) | .55 ± .20 (.6) | |
| edgy | .25 ± .12 (.6) | .85 ± .10 (.7) | .15 ± .05 (.5) | | .30 ± .15 (.4) | | |
| romantic | .78 ± .10 (.5) | .40 ± .15 (.4) | .08 ± .04 (.5) | .30 ± .30 (.4) | | | 330–40 (.7) |
| mysterious | .25 ± .10 (.7) | .45 ± .15 (.4) | .07 ± .04 (.4) | | | | 270–330 (.6) |
| nostalgic | .70 ± .10 (.4) | .45 ± .15 (.5) | .07 ± .03 (.7) | .30 ± .25 (.5) | | | |
| futuristic | .25 ± .15 (.4) | .80 ± .12 (.6) | | -.40 ± .30 (.5) | | | 200–300 (.6) |

### 5.2 Audience

| Word | Key | Contrast | Chroma | Temp | Spread | Neutral share | Hues |
|---|---|---|---|---|---|---|---|
| youthful | .72 ± .10 (.4) | | .14 ± .04 (.7) | | .60 ± .20 (.6) | | |
| kids | .75 ± .10 (.5) | .65 ± .15 (.4) | .16 ± .04 (.8) | | .80 ± .15 (.7) | .10 ± .10 (.5) | |
| mature | .45 ± .15 (.4) | | .06 ± .03 (.6) | | .20 ± .15 (.5) | | |
| professional | | .70 ± .12 (.5) | .07 ± .03 (.5) | | .20 ± .15 (.5) | .50 ± .20 (.5) | |

`forms` for youthful include "teen", "teenagers", "young", "gen z".

### 5.3 Light and time

| Word | Key | Contrast | Chroma | Temp | Spread | Hues |
|---|---|---|---|---|---|---|
| dawn | .78 ± .10 (.6) | .40 ± .15 (.4) | .07 ± .03 (.5) | .40 ± .25 (.6) | | 20–80 (.6) |
| noon | .75 ± .10 (.4) | .80 ± .10 (.6) | | .20 ± .30 (.3) | | |
| dusk | .45 ± .12 (.6) | | .09 ± .04 (.5) | .10 ± .30 (.3) | | 280–40 (.7) |
| night | .20 ± .08 (.8) | .55 ± .15 (.4) | | -.40 ± .30 (.5) | | |

### 5.4 Seasons

| Word | Key | Contrast | Chroma | Temp | Spread | Neutral share | Hues |
|---|---|---|---|---|---|---|---|
| spring | .80 ± .10 (.6) | | .10 ± .04 (.6) | .10 ± .30 (.3) | .50 ± .20 (.4) | | 90–170 (.6), 330–30 (.4) |
| summer | .70 ± .12 (.4) | .70 ± .15 (.5) | .15 ± .04 (.7) | .30 ± .30 (.4) | .60 ± .20 (.5) | | |
| autumn | .50 ± .15 (.5) | | .10 ± .04 (.6) | .60 ± .25 (.8) | | | 30–110 (.8) |
| winter | .75 ± .15 (.4) | .70 ± .15 (.4) | .04 ± .03 (.7) | -.50 ± .25 (.7) | | .50 ± .20 (.5) | |

### 5.5 Materials

| Word | Key | Contrast | Chroma | Temp | Neutral share | Hues |
|---|---|---|---|---|---|---|
| linen | .88 ± .06 (.7) | .30 ± .12 (.5) | .02 ± .02 (.7) | .30 ± .25 (.6) | .70 ± .20 (.6) | |
| paper | .93 ± .04 (.8) | | .02 ± .02 (.7) | .20 ± .25 (.4) | .80 ± .15 (.6) | |
| stone | .60 ± .15 (.5) | .40 ± .15 (.4) | .02 ± .02 (.8) | | .80 ± .15 (.7) | |
| concrete | .60 ± .12 (.5) | .35 ± .15 (.4) | .01 ± .01 (.8) | -.10 ± .25 (.4) | .90 ± .10 (.7) | |
| marble | .90 ± .06 (.7) | .40 ± .15 (.4) | .02 ± .02 (.7) | | .80 ± .15 (.7) | |
| wood | .50 ± .15 (.5) | | .08 ± .03 (.6) | .60 ± .25 (.7) | | 50–80 (.8) |
| terracotta | .60 ± .12 (.4) | | .11 ± .03 (.7) | .70 ± .20 (.6) | | 35–55 (.9) |
| brass | | | .10 ± .03 (.5) | .50 ± .25 (.5) | | 80–100 (.8), accent |
| copper | | | .11 ± .03 (.5) | .60 ± .25 (.5) | | 45–60 (.8), accent |
| velvet | .30 ± .10 (.7) | | .12 ± .04 (.6) | | | |
| denim | .45 ± .15 (.4) | | .08 ± .03 (.6) | -.40 ± .25 (.5) | | 245–265 (.9) |
| patina | .55 ± .15 (.4) | | .07 ± .03 (.6) | | | 170–200 (.9) |

### 5.6 Places

| Word | Key | Contrast | Chroma | Temp | Spread | Neutral share | Hues |
|---|---|---|---|---|---|---|---|
| mediterranean | .80 ± .10 (.5) | .60 ± .15 (.4) | .12 ± .04 (.6) | .30 ± .30 (.4) | | | 230–260 (.7), 40–100 (.6) |
| nordic | .82 ± .08 (.6) | | .03 ± .02 (.7) | -.30 ± .25 (.5) | .20 ± .15 (.5) | .60 ± .20 (.6) | |
| desert | .75 ± .10 (.5) | .40 ± .15 (.4) | .07 ± .03 (.6) | .70 ± .20 (.7) | | | 50–90 (.8) |
| tropical | .70 ± .12 (.3) | | .17 ± .04 (.8) | .30 ± .30 (.4) | .70 ± .20 (.6) | | 100–200 (.6), 330–60 (.5) |
| alpine | .85 ± .08 (.6) | | .05 ± .03 (.5) | -.40 ± .25 (.6) | | | 140–260 (.6) |
| coastal | .82 ± .08 (.5) | | .07 ± .03 (.5) | -.20 ± .30 (.4) | | | 190–250 (.7), 70–95 (.4) |
| urban | .45 ± .15 (.4) | .70 ± .15 (.5) | .05 ± .03 (.5) | | | .60 ± .20 (.6) | |

### 5.7 Eras and movements

| Word | Key | Contrast | Chroma | Temp | Spread | Neutral share | Hues |
|---|---|---|---|---|---|---|---|
| bauhaus | | .80 ± .10 (.7) | .15 ± .04 (.7) | | .80 ± .15 (.7) | | 20–35 (.8), 95–110 (.8), 255–270 (.8) |
| swiss modern | | .85 ± .10 (.7) | | | .10 ± .10 (.6) | .70 ± .15 (.7) | 20–35 (.9), accent |
| art deco | .30 ± .12 (.6) | .70 ± .12 (.5) | | | | .40 ± .20 (.4) | 80–95 (.8), accent |
| mid century | .60 ± .15 (.3) | | .10 ± .04 (.6) | .40 ± .25 (.5) | .55 ± .20 (.5) | | 40–110 (.7), 180–210 (.6) |
| seventies | .55 ± .15 (.4) | | .10 ± .04 (.6) | .60 ± .25 (.7) | | | 40–110 (.9) |
| memphis | .75 ± .10 (.5) | .70 ± .15 (.4) | .17 ± .04 (.8) | | .90 ± .10 (.8) | | |
| retro | | | .12 ± .04 (.5) | .40 ± .25 (.5) | .50 ± .20 (.4) | | 40–110 (.6), 180–210 (.5) |

### 5.8 Size target for v1

Around 300 entries: the ~85 above plus their siblings (for example "tranquil" as a form of calm, "brutalist", "botanical", "industrial", "coffee shop" as a phrase). The full list is built during curation (doc 04), each entry checked against tagged library palettes.

## 6. Parsing

### 6.1 Steps

1. **Normalise:** lowercase, fold accents, replace punctuation with spaces, keep the original text for display.
2. **Phrases first:** longest-match against every multi-word form (vocabulary and industries), so "mid century" and "coffee roaster" win over single words.
3. **Lemmatise** the remaining words with Apple's NaturalLanguage framework (`NLTagger`, lemma scheme), so "calming" and "autumnal" find "calm" and "autumn" through their forms.
4. **Modifiers:** detect `very`, `extremely`, `slightly`, `a bit`, `not`, `no`, `without`, `less`, `more` attached to the next matched word (6.3).
5. **Known words:** exact match against `forms`.
6. **Unknown words:** resolved by 6.2.
7. **Stop words** ("for", "a", "the", "with", "and") are ignored.

### 6.2 Unknown words

Two methods, chosen at runtime:

- **macOS 26 and later:** Apple's on-device Foundation Models, with guided generation constrained to the list of vocabulary and industry IDs. The model returns, for the whole text, a list of IDs with modifiers. It cannot return anything outside the list.
  The macOS 26 path resolves only the unknown words left by the keyword pass, in the context of the whole text.
- **macOS 14 and 15:** `NLEmbedding.wordEmbedding(for: .english)`. For each unknown word, find the nearest vocabulary form by cosine distance. Accept only below a threshold (starting value 0.8, tuned on a test set of 200 real topic phrases before release).

Words that resolve to nothing are shown greyed out, so the designer sees what was ignored.

The exact Foundation Models API for constrained generation is confirmed in doc 08 (architecture).

### 6.3 Modifiers

| Modifier | Effect on the next word |
|---|---|
| very, extremely | strength × 1.5 (max 1), tolerance × 0.7 |
| slightly, a bit, a little | strength × 0.5 |
| not, no, without | each axis ideal mirrored around the axis neutral point (section 2), clamped to the axis scale; hue arcs move from `preferredHues` to `excludedHues` |
| more, less | only inside Iterate's topic shuffle: shift the current palette's value on the word's strongest axis by one tolerance in that direction |

Example: "not warm" turns temperature 0.60 into -0.60.

### 6.4 Language

v1 accepts English. German input is planned later (NaturalLanguage has German embeddings and lemmas); the vocabulary format already allows forms in more than one language.

## 7. Combining words into one target

For each axis touched by at least one matched word:

**Ranges overlap** (every pair of `ideal ± tolerance` intervals overlaps):

```
ideal     = Σ(strength_i · ideal_i) / Σ strength_i
tolerance = half the width of the intersection of all intervals (minimum 0.02)
strength  = max(strength_i)
```

**Ranges conflict** (some pair does not overlap):

```
ideal     = Σ(strength_i · ideal_i) / Σ strength_i
tolerance = max(tolerance_i)
strength  = max(strength_i) · 0.8
```

A conflict is recorded with the words involved and the winning side (the side with the larger summed strength), for example: "calm and loud pull against each other on chroma; leaning loud".

**Hues:** all `preferredHues` arcs are collected. Overlapping arcs merge; weights add, capped at 1. `excludedHues` always win over preferred.

**Accent:** `wantsAccent` is true when any matched entry has `accent: true`, or when the combined chroma ideal is below 0.06 and the text contains a brand-type word ("brand", "logo", "identity").

## 8. Category lens

### 8.1 Industry entries

`industries.json`, same tooling as the vocabulary:

```json
{
  "id": "coffee",
  "forms": ["coffee", "coffee roaster", "coffee shop", "cafe", "espresso"],
  "conventionalHues": [ { "from": 40, "to": 80, "weight": 0.9 } ],
  "conventionalAxes": {
    "key":  { "ideal": 0.40, "tolerance": 0.15, "strength": 0.5 },
    "temperature": { "ideal": 0.60, "tolerance": 0.25, "strength": 0.6 }
  },
  "summary": "browns, cream, deep roasted reds"
}
```

### 8.2 Starter industries

These describe category conventions as commonly seen. They are starting points for Visar to validate, not measured data.

| Industry | Conventional hues | Usual character |
|---|---|---|
| Banking, finance | 230–270, 150–170 | dark blues, greens, serious |
| Fintech | 250–300 | blue to violet, vivid accent, dark |
| Health, medical | 180–250 | teal and blue, clinical, light |
| Dental | 190–240 | teal, white, clinical |
| Wellness, spa | 120–200 | sage, teal, soft, light |
| Restaurant, food | 20–70 | warm reds and oranges |
| Coffee | 40–80 | browns, cream, roasted |
| Bakery | 60–95 | cream, ochre, warm light |
| Organic, grocery | 110–150 | greens, natural |
| Tech, SaaS | 250–290 | blue to violet, light |
| AI | 270–320 | violet, dark, vivid accents |
| Energy | 90–150 | green and yellow |
| Real estate | 220–260 | navy plus neutrals |
| Legal | 240–270, 80–95 | navy and gold, dark, serious |
| Education | wide | vivid, many hues |
| Fashion, luxury | none | black, white, neutrals, gold accent |
| Beauty | 330–40 | pinks and nudes, pale |
| Sports | 20–40, 250–270 | red and blue, high contrast |
| Automotive | 20–35 | dark neutrals, red accent |
| Travel, hospitality | 200–240, 50–80 | sea blue and sand |
| Construction, industrial | 75–100 | yellow and charcoal |
| Pets | 40–80 | warm, friendly |
| Gaming | 290–330, 140–160 | neon on dark |
| Environment, nonprofit | 130–160 | greens |
| Logistics | 250–270, 40–60 | blue and orange |

### 8.3 Lens modes

When the text matches an industry, the lens appears with three modes:

| Mode | Effect on the target |
|---|---|
| Fit in | industry `conventionalHues` added to `preferredHues`; `conventionalAxes` added like a vocabulary word at strength × 0.7 |
| Stand out | `conventionalHues` widened by 15° on each side and added to `excludedHues`; mood axes from the user's own words unchanged |
| Mixed (default) | 4 proposals generated as Fit in, 4 as Stand out |

The lens panel shows the category summary in words and as small swatches built from the conventional hues, so the designer sees what "the usual" looks like before choosing.

When more than one industry matches, the one with the longest matched phrase leads; the others are listed and can be switched to.

## 9. Generating proposals

### 9.1 Candidates

For one target, the engine builds 400 generated candidates plus up to 12 library candidates.

**Generated candidate** (seeded):

1. **Tone count:** 5.
2. **Structure:** picked from the harmony structures in doc 02 (8.2), weighted by the target spread: spread below 0.25 favours analogous and single-hue; 0.25 to 0.6 favours complementary and split; above 0.6 favours triad, square, rectangle.
3. **Base hue:** sampled from `preferredHues` in proportion to weight; uniform if empty. Never inside `excludedHues`. Any structure slot that lands in an excluded arc is rotated to the nearest allowed hue.
4. **Lightness:** five levels spread across `[key - contrast/2, key + contrast/2]` (using target ideals; random within tolerance when set, free otherwise), clamped to 0.08...0.97, assigned to slots so the base hue gets the level closest to the key.
5. **Neutrals:** `round(neutralShare × 5)` tones get C between 0.005 and 0.025 and the base hue.
6. **Chroma:** remaining tones get C sampled around the chroma ideal, then scaled together so the weighted mean meets the target.
7. **Accent:** when `wantsAccent`, the tone with the highest C is raised to 0.85 × maxChroma.
8. **Weights:** in order of the role they will likely take: 0.40 (ground), 0.25, 0.15, 0.10, 0.10, with the accent always 0.10.
9. Gamut map (doc 02, 5) and reject if any pair is closer than `distinct`.

**Library candidates:** palettes from the built-in library whose tags include a matched word or industry, or whose signature fits the target closely (doc 04 defines the index). They take part in scoring like generated ones and are labelled with their collection.

### 9.2 Scoring

For each axis in the target:

```
d       = max(0, |value - ideal| - tolerance) / tolerance
penalty = strength · d²
```

Hues, counted over tones with C >= 0.04, weighted by tone weight:

```
hueFit     = share of chromatic weight inside preferredHues, each arc's weight applied
hueBreach  = share of chromatic weight inside excludedHues
```

```
score = - Σ penalties + 1.0 · hueFit - 5.0 · hueBreach + 0.3 · (library candidate ? 1 : 0)
```

Library candidates get a small bonus because they are curated.

### 9.3 Picking 8 different directions

Greedy selection with diversity:

```
pick the best score first
then repeatedly pick the candidate maximising  score + 0.6 · minDistance(candidate, picked)
```

`paletteDistance(A, B)` = average over A's tones of the minimum ΔE_OK to B's tones, averaged with the same from B to A.

A candidate is never picked if its distance to a picked one is below 0.05. In Mixed lens mode, the selection runs separately for the 4 fit-in and 4 stand-out slots.

**In-band gate.** A candidate is eligible when, for every axis in the (sub)target it is picked for, `|value - ideal| <= tolerance × bandScale`, and `hueBreach == 0`. `bandScale` starts at 1.0. The picking rule above (best score first, then `score + 0.6 · minDistance`, never closer than 0.05) runs only over eligible candidates.

**Widening.** If fewer than the needed count can be picked (8 plain, or 4 per lens in Mixed mode):

1. Generate up to 2 more seeded batches of 400 (the seed continues from the same SplitMix64 stream) and add them to the pool.
2. If there are still too few, raise `bandScale` to 1.25, then 1.5, then 2.0.
3. If 2.0 is still too few, drop the gate and use all candidates.

The proposal set records `bandScale`: the largest scale used by any lens, 1.0 when nothing widened (0 when the gate was dropped). New set and More like this use the same gate.

### 9.4 Reroll

"More like this" on any proposal: new seed, target replaced by that proposal's own signature, 8 new proposals close to it. Tolerances: f × the original target's tolerance for axes the original target sets (f = 1.0), and u × the axis scale width for axes it does not set (u = 0.16); strength stays the same (0.5 where not set), hues and accent stay the same.

f and u were calibrated against the section 14 sets (every proposal of each set, seed 7), on the grid f ∈ {0.5, 0.75, 1.0}, u ∈ {0.04, 0.08, 0.12, 0.16}.

Its candidates are not generated from scratch: they are 400 seeded variations of the chosen proposal's palette (up to 2 more batches of 400 from the same SplitMix64 stream if fewer than 8 can be picked):

- **Hue:** one shared shift for the whole palette, uniform ±20°, plus a per-tone shift, uniform ±8°. Tones with C < 0.04 keep their hue.
- **Lightness:** per-tone shift, uniform ±0.08, clamped to 0.08...0.97.
- **Chroma:** per-tone factor, uniform 0.7 to 1.3, capped at 0.95 × maxChroma. A tone at 0.85 × maxChroma or more in the original (an accent) keeps its original fraction of maxChroma at its new hue and lightness.
- Weights, tone order and tone count stay the same. Hues never move into an excluded arc (moved to the nearest allowed hue, 2° past the edge, as in 9.1).
- Gamut map to sRGB; reject a variation with any pair closer than `distinct`, or within paletteDistance 0.05 of the chosen proposal itself.

The variations are scored with the usual score (9.2) against the "more like this" target; the in-band gate with its widening steps, the picking rule with the 0.05 spacing (9.3) apply unchanged. Labels follow the "More like this" rule in 10.2.

If fewer than 8 can be picked after the 3 batches and widening to bandScale 2.0, instead of dropping the gate:

1. **Wide variations:** up to 2 more batches of 400 from the same SplitMix64 stream, with double reach: shared hue shift ±40°, per-tone hue ±16°, lightness ±0.16 (clamped 0.08...0.97), chroma factor 0.5 to 1.5 (same caps and accent rule). They join the pool and the gate runs again from bandScale 1.0 up to 2.0.
2. **Topic fill:** if still short, candidates for the original set's target are generated exactly as for the original set (same seed derivation). Those within 0.05 of any pick or of the chosen proposal are left out; the rest fill the remaining slots in order of signature distance to the chosen proposal. They are scored against the "more like this" target, count as out of band, and set bandScale to 0.

The 0.05 spacing between picks is never dropped. More like this always returns 8 proposals.

**Label-aware picking.** For "more like this" only, labels are assigned at pick time, in pick order. A candidate that would otherwise be picked but has no free label (10.2) is skipped, stays out for the rest of that pick, and the picking rule continues with the next best. This applies in every step: normal variations, widening, wide variations and topic fill. The label replacement loop (10.2, step 5) is not used for "more like this".

"New set": new seed, same target.

## 10. Labels

Every proposal gets a short label naming its direction, for example "hushed sage", "sunlit rust", "sharp ink".

### 10.1 Hue names

Name of the dominant chromatic tone (largest weight with C >= 0.04). Sector by hue, variant by lightness and chroma:

- **deep:** L < 0.40
- **pale:** L > 0.82 and C < 0.10
- **vivid:** C >= 0.6 × maxChroma(L, h)
- **muted:** everything else

| Hue sector | Deep | Vivid | Muted | Pale |
|---|---|---|---|---|
| 0–30 | oxblood | crimson | rosewood | blush |
| 30–60 | rust | vermilion | terracotta | peach |
| 60–90 | umber | amber | ochre | sand |
| 90–120 | olive | lemon | mustard | cream |
| 120–150 | moss | lime | sage | pistachio |
| 150–180 | forest | emerald | eucalyptus | mint |
| 180–210 | petrol | teal | verdigris | seafoam |
| 210–240 | marine | azure | slate | ice |
| 240–270 | ink | cobalt | denim | powder |
| 270–300 | indigo | violet | heather | lavender |
| 300–330 | aubergine | orchid | mauve | lilac |
| 330–360 | plum | fuchsia | dusty rose | petal |

When no tone has C >= 0.04, the palette is named by its lightness: charcoal (Lmean < 0.30), stone (0.30–0.60), fog (0.60–0.85), paper (> 0.85).

### 10.2 Modifier

Modifier words per axis:

| Axis | Higher | Lower |
|---|---|---|
| Key | airy | deep |
| Contrast | sharp | soft |
| Chroma | vivid | hushed |
| Temperature | sunlit | cool |
| Spread | eclectic | tonal |

The modifier says how a proposal differs from the other proposals in its group, not from the target. A group is the whole set when plain, and the fit-in four and the stand-out four separately in Mixed mode.

1. **Set statistics.** For each axis that has modifier words, over the proposals in the group: mean `μ` and spread `σ = max(standard deviation, 0.08 × that axis's scale width)`. Each proposal gets `z = (value - μ) / σ` per axis; the word is "higher" for `z > 0`, "lower" for `z < 0`.
2. **Direction rule.** If the axis is in the group's target, only the word pointing the same way as the target ideal, relative to the midpoint of that axis's scale (section 2), may be used; the opposite word is never used in that set. On "warm" the cool word is never used; on "calm" the vivid word is never used. An ideal exactly at the midpoint allows both words.
3. **Candidates.** The allowed words, ordered by `|z|` descending, using only `|z| >= 0.5`.
4. **Clash order.** Proposals are labelled in pick order. The label is the first "modifier + hue name" not already used in the whole set (all 8 together). If none is free: "classic" + hue name. If that clashes too: the modifier candidates again (then "classic") with the hue name of the second-largest chromatic tone (C >= 0.04).
5. **Replacement.** If still no label is free, that proposal is replaced by the next candidate the picking rule would choose (same eligibility, same 0.05 rule), the group statistics are recomputed and the whole set is relabelled. This repeats at most 3 times; a clash that survives is kept.

Label = modifier + hue name. Stand-out proposals carry a small "stands out" tag next to the label.

**More like this.** Its labels say how each proposal differs from the chosen one:

1. **Reference:** `μ` is the chosen proposal's own value per axis; `σ = 0.08 ×` that axis's scale width; `z = (value - μ) / σ`.
2. **Direction rule:** applies only to axes the original set's target sets, with the same midpoint rule against that target's ideal. Axes the original target did not set allow both words.
3. **Candidates:** modifiers by `|z|` descending, using only `|z| >= 0.5`, then "classic". Hue names in order: the dominant chromatic tone's, then the second-largest chromatic tone's (C >= 0.04).
4. **Label:** the first free "modifier + hue name", trying all modifiers with the first hue name, then all with the second. The chosen proposal's own label counts as already used.

Hue names and modifiers live in `naming.json` so Visar can change any word.

## 11. Explain panel

Every topic proposal can show why it looks the way it does:

- The parsed text with matched words highlighted, ignored words greyed out.
- Per axis: which words set it, the resulting target range, and where this proposal sits on it.
- Conflicts in plain words ("calm and loud pull against each other on chroma; leaning loud").
- The category lens mode and the conventional hues it used or avoided.
- **fit:** how well the proposal sits inside the topic's ranges, weighted by each axis's strength, shown as a score from 0 to 100 (`Proposals.fit(_:target:)`). For every axis the target sets, with the proposal's axis value v and the axis target (ideal, tolerance, strength): d = max(0, |v − ideal| − tolerance) / tolerance, and the axis counts strength × max(0, 1 − d). fit = round(100 × Σ counted / Σ strength). Inside every range it is 100; a target that sets no axis also gives 100.

This keeps the topic door honest: a designer can see the reasoning and override it instead of guessing what the tool did.

## 12. Topic in other places

- **Iterate, Topic shuffle (doc 02, 7.3):** uses the palette's stored target, or a new text typed in the shuffle field.
- **Harmony door (doc 02, 8.2):** a single mood word sets lightness and chroma per slot from its axes.
- **Saved palettes:** store the original text, matched words, target, lens mode and seed, so the proposal set can be rebuilt exactly.

## 13. Data files

| File | Content | Edited by |
|---|---|---|
| `vocabulary.json` | All word entries (section 4) | Visar, curation tooling |
| `industries.json` | All industry entries (section 8.1) | Visar, curation tooling |
| `naming.json` | Hue names, lightness names, modifiers (section 10) | Visar |

A validation script runs in CI: every entry has a unique ID, forms are unique across all files, every range sits inside its axis scale, hue arcs are 0..360, and no form is also a stop word.

## 14. Tests

| Input | Expected |
|---|---|
| `calm` | chroma ideal 0.05; all 8 proposals Cmean <= 0.08 |
| `warm` | all proposals temperature >= 0.35 |
| `not warm` | all proposals temperature <= -0.35 |
| `calm loud` | conflict recorded on chroma; explain panel names both words |
| `autumn` | at least 6 of 8 proposals with dominant hue in 30–110 |
| `coffee`, Stand out | no proposal with chromatic weight inside 25–95 |
| `coffee`, Mixed | exactly 4 proposals tagged "stands out" |
| `fintech for teenagers` | industry fintech matched; "teenagers" resolves to youthful |
| `nordic dental clinic` | nordic, dental and clinical all matched; key ideal >= 0.80 |
| `swiss modern` | every proposal has a tone with C >= 0.6 × maxChroma |
| same text, same seed | identical 8 proposals, identical labels |
| any set of 8 | pairwise paletteDistance >= 0.05; labels unique |

## 15. Performance (M1)

| Step | Budget |
|---|---|
| Parse, macOS 14/15 path | < 20 ms |
| Parse, Foundation Models path | < 800 ms (shown with a subtle progress state) |
| Generate, score and pick 8 | < 60 ms |
| Reroll: New set, More like this | < 60 ms |
| More like this that needs wide variations or topic fill | < 80 ms |

## 16. Open points

- Final vocabulary and industry values: tuned during curation (doc 04).
- Embedding distance threshold: tuned on the 200-phrase test set before release.
- Foundation Models constrained-generation API details: doc 08.
- How the proposal grid, lens and explain panel look and behave: docs 06 and 07.
