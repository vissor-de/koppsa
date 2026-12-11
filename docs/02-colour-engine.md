# Koppsa 02: Colour Engine Spec

Koppsa, Vissor. Spec v0.1.
Depends on: 01 Concept (v0.3).
Feeds: 03 Mood vocabulary, 04 Library, 05 Tokens and export, 06 Flows, 08 Architecture.

This document defines every calculation the app makes with colour. It is the contract for the engine module: inputs, outputs, formulas, default parameters and reference test values. The UI never does colour math itself; it calls the engine.

## 1. Ground rules

1. **One working space.** Every tone is stored and edited as OKLCH (and its OKLab form). Hex, RGB and P3 values are derived on output only.
2. **Doubles everywhere.** All colour math uses 64-bit floats. Rounding happens only at display and export.
3. **Deterministic.** Every random operation (extraction seeding, shuffles, proposals) takes an explicit seed. The seed is stored in history, so any past result can be reproduced exactly.
4. **Pure functions.** The engine has no UI, no file access and no global state. Same input, same output. This makes it fully unit-testable.
5. **Gamut-safe output.** Nothing leaves the engine as a displayable or exportable colour without passing gamut mapping (section 5).
6. **Locked tones are untouchable.** Every operation that changes a palette skips locked tones and must not change them by even one unit of the last decimal.

## 2. Data model

```swift
struct Tone {
    var id: UUID
    var L: Double        // 0...1, perceptual lightness
    var C: Double        // 0...~0.37, chroma
    var h: Double        // 0..<360 degrees; meaningless when C < 0.0001
    var weight: Double   // 0...1, share of source coverage (sums to 1 per palette)
    var salience: Double // 0...1, see 4.5
    var role: Role?      // .background, .surface, .text, .accent, .muted
    var locked: Bool
    var origin: Origin   // .image(regionMask), .topic, .library(paletteID), .seed, .harmony, .manual
}

struct Palette {
    var id: UUID
    var tones: [Tone]       // ordered, 1...12
    var signature: MoodSignature  // derived, never edited directly (section 6)
    var source: Source      // topic text, image ref, library ID, seed, harmony
}
```

Limits: a palette holds 1 to 12 tones. Default after any start door: 5 tones.

## 3. Colour conversions

### 3.1 sRGB transfer (gamma)

To linear, per channel `c` in 0...1:

```
c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ^ 2.4
```

From linear:

```
c <= 0.0031308 ? c * 12.92 : 1.055 * c ^ (1/2.4) - 0.055
```

Display P3 uses the same transfer curve with its own primaries.

Implementation note (build step B1b): the linear-side threshold is computed as 0.04045 / 12.92, so both directions switch at exactly the same point and every value round-trips.

### 3.2 Linear sRGB to OKLab (Ottosson)

```
l = 0.4122214708 r + 0.5363325363 g + 0.0514459929 b
m = 0.2119034982 r + 0.6806995451 g + 0.1073969566 b
s = 0.0883024619 r + 0.2817188376 g + 0.6299787005 b

l_ = cbrt(l); m_ = cbrt(m); s_ = cbrt(s)

L = 0.2104542553 l_ + 0.7936177850 m_ - 0.0040720468 s_
a = 1.9779984951 l_ - 2.4285922050 m_ + 0.4505937099 s_
b = 0.0259040371 l_ + 0.7827717662 m_ - 0.8086757660 s_
```

Use a sign-preserving cube root so out-of-gamut negative values survive the round trip.

### 3.3 OKLab to linear sRGB

```
l_ = L + 0.3963377774 a + 0.2158037573 b
m_ = L - 0.1055613458 a - 0.0638541728 b
s_ = L - 0.0894841775 a - 1.2914855480 b

l = l_^3; m = m_^3; s = s_^3

r =  4.0767416621 l - 3.3077115913 m + 0.2309699292 s
g = -1.2684380046 l + 2.6097574011 m - 0.3413193965 s
b = -0.0041960863 l - 0.7034186147 m + 1.7076147010 s
```

Implementation note (build step B1b): the coefficients above are rounded to 10 decimals. The engine computes both matrices as exact inverses of the 3.2 matrices, so the OKLab round trip stays within 1e-9. The numbers above are checked against the computed inverses to 1e-7.

### 3.4 Linear Display P3 to linear sRGB

```
| 1.2249401763  -0.2249401763   0.0000000000 |
| -0.0420569547  1.0420569547   0.0000000000 |
| -0.0196375546 -0.0786360456   1.0982736001 |
```

P3 to OKLab = this matrix, then 3.2. The inverse for output is computed once at startup with a 3x3 inverse and cached. Both are derived from the CIE primaries with a D65 white point; the unit tests recompute them from primaries and compare to 1e-9.

### 3.5 OKLab and OKLCH

```
C = sqrt(a² + b²)
h = atan2(b, a) in degrees, normalised to 0..<360
a = C cos(h), b = C sin(h)
```

When `C < 0.0001`, hue is undefined. The engine keeps the last meaningful hue on the tone (so a grey that is later saturated returns to its old hue) but excludes it from every hue statistic.

### 3.6 Distance

Colour difference is ΔE_OK, the Euclidean distance in OKLab:

```
ΔE_OK = sqrt(ΔL² + Δa² + Δb²)
```

Thresholds used across the app:

| Name | Value | Meaning |
|---|---|---|
| `jnd` | 0.02 | Just noticeable difference; used by gamut mapping |
| `duplicate` | 0.03 | Two tones closer than this count as the same tone |
| `distinct` | 0.06 | Minimum distance between tones in any generated palette |

### 3.7 Hue arithmetic

All hue math is circular. Shortest signed difference:

```
dh(h1, h2) = ((h2 - h1 + 540) mod 360) - 180
```

Circular mean of hues weighted by `w`: average the unit vectors `(cos h, sin h) * w`, then `atan2`. Circular spread: `1 - |mean vector| / Σw`, which gives 0 for one hue and 1 for hues spread evenly around the wheel.

### 3.8 Reference values (unit tests)

| Input | L | C | h |
|---|---|---|---|
| `#FFFFFF` | 1.0000 | 0.0000 | undefined |
| `#000000` | 0.0000 | 0.0000 | undefined |
| `#808080` | 0.5999 | 0.0000 | undefined |
| `#FF0000` | 0.6280 | 0.2577 | 29.23 |
| `#00FF00` | 0.8664 | 0.2948 | 142.50 |
| `#0000FF` | 0.4520 | 0.3132 | 264.05 |
| `#B4532A` | 0.5574 | 0.1375 | 41.94 |
| `#1F3A5F` | 0.3467 | 0.0731 | 256.69 |
| `#E9E4DA` | 0.9200 | 0.0145 | 84.58 |
| P3 `color(display-p3 1 0 0)` | 0.6486 | 0.2995 | 28.96 |

Tolerance: 0.0005 on L and C, 0.05 degrees on h. Every value must also round-trip (hex to OKLCH to hex) to the same hex.

## 4. Extraction (from an image)

### 4.1 Input preparation

1. Decode the image with ImageIO and convert it to linear Display P3, 32-bit float per channel, using the image's embedded profile (untagged images are treated as sRGB).
2. Downsample so the long edge is 320 px (area averaging, in linear light; done in two stages to save memory, doc 08, 6.2). Keep the original aspect ratio.
3. Pixels with alpha < 0.5 are ignored. The rest are converted to OKLab.

### 4.2 Clustering

1. **Over-segment.** K-means in OKLab with `k = 16`, k-means++ initialisation, seeded, max 30 iterations, stop when no centroid moves more than 0.001. Lightness is weighted by 1.0, a and b by 1.0 (OKLab is already perceptual, so no rescaling).
2. **Merge.** Repeatedly merge the two closest clusters while their centroid distance is below `duplicate` (0.03). The merged centroid is the pixel-count-weighted mean.
3. **Record per cluster:** centroid (OKLab), pixel count, and the pixel mask (used to highlight regions in the UI).

### 4.3 Coverage

```
coverage_i = pixelCount_i / totalCountedPixels
```

### 4.4 Spatial compactness

How tightly a cluster sits together on the image (a logo-coloured accent is compact; noise is scattered). Computed on the 320 px mask:

```
compactness_i = largestConnectedComponent_i / pixelCount_i     (8-connectivity)
```

### 4.5 Salience

Salience captures what a trained eye notices even when it covers little area.

```
chromaPop_i     = clamp( (C_i - meanC_image) / 0.15, 0, 1 )
lightPop_i      = clamp( |L_i - meanL_image| / 0.5, 0, 1 )
imageHueCentre  = circular mean of pixel hues, weighted by pixel chroma (pixels with C < 0.0001 excluded)
huePop_i        = clamp( |dh(h_i, imageHueCentre)| / 90, 0, 1 ) * clamp( C_i / 0.08, 0, 1 )
salience_i      = 0.40 * chromaPop_i + 0.20 * lightPop_i + 0.15 * compactness_i + 0.25 * huePop_i
```

When the image has no hue (every pixel under C 0.0001), `huePop` is 0. The hue term catches a warm accent in a cool image (or the reverse), as a designer would. Salience v2, build step C2c.

`meanC_image` and `meanL_image` are pixel-weighted over the whole image.

### 4.6 Selection

Target count `n` (default 5, user slider 2 to 12).

```
novelty_i = clamp( min ΔE_OK(cluster i, any picked cluster) / 0.25, 0, 1 )
score_i   = 0.45 * normalisedCoverage_i + 0.35 * salience_i + 0.20 * novelty_i
normalisedCoverage_i = coverage_i / max(coverage)
```

The greedy loop recomputes `score` every round for the clusters not yet picked, because novelty depends on what has been picked. Selection v2, build step C2c.

Selection, in this order, while fewer than `n` tones are picked (selection v3, build step C2d):

1. **Locked tones** stay picked.
2. **Base:** the cluster with the highest coverage is always picked (the base of the image).
3. **No near-duplicates:** from here on, a cluster closer than ΔE_OK 0.10 to a picked tone is never picked; when the next best candidate is that close, it is skipped.
4. **Extremes:** the largest near-black cluster (L at most 0.20) and the largest near-white cluster (L at least 0.90) are kept when they cover at least 1% of the image.
5. **Small accent** (option "Include small accents", on by default): the most salient cluster with C at least 0.10 and coverage at least 0.5% is kept. If no picked tone has salience 0.6 or more yet, the best-scoring cluster with salience at least 0.6 and coverage at least 0.3% is kept too. With the option off there is no guarantee: accents compete on the score like any other cluster.
6. **Greedy:** the rest are picked by the highest `score`, recomputed every round.
7. If fewer than `n` clusters qualify, return fewer. Never invent tones during extraction.

**Option "Ignore near white"** (off by default): clusters with L at least 0.90 take no part in the selection or in the weights, so a white page or a blown-out sky does not become a tone. Changing either option reruns only the selection on the cached clusters, as the count slider does (4.7).

Output weights: each picked tone's weight is its own coverage plus the coverage of every unpicked cluster closest to it (ignored near-white clusters excluded), so weights sum to 1.

### 4.7 Live count slider

Changing `n` reruns only 4.6 on the cached clusters. Tones that stay picked keep their IDs, so the UI animates instead of jumping. Locked tones stay picked whatever `n` is (`n` cannot go below the locked count).

### 4.8 Re-sampling a pin

When the user drags a tone's pin on the image: sample a 5 x 5 px average (linear light) at the 320 px position, convert to OKLCH, update that tone. Its region mask is recomputed as pixels within `distinct` of the new value.

### 4.9 Required behaviour tests

| Synthetic image | Expected (n = 5) |
|---|---|
| 98% `#E9E4DA`, 2% compact block of `#C0392B` | Both present; red marked salience >= 0.6 |
| 98% `#E9E4DA`, 2% red as scattered single pixels | Red may be absent (low compactness) |
| Four flat equal quadrants | Exactly four tones, weights 0.25 each, ±0.01 |
| Smooth gradient black to white | 5 tones, L values strictly increasing when sorted, min gap >= 0.06 |
| Same image twice, same seed | Bit-identical output |
| White page with three small vivid dots | White and the three dots |
| Two blues ΔE 0.06 apart and a red | One blue and the red (two tones) |
| Muted gradient with a 1.5% near-white patch | The near white kept; dropped with "Ignore near white" |

### 4.10 Performance

Whole extraction (decode excluded) under 120 ms for a 24 MP image on an M1. Count slider updates under 8 ms.

## 5. Gamut mapping

Used before any colour is displayed, exported or measured for contrast.

### 5.1 Target gamuts

- `sRGB`: default for export and for contrast checks.
- `displayP3`: for on-screen swatches on P3 displays and for P3 exports.

### 5.2 Algorithm (CSS Color 4 method)

Input: OKLCH colour, target gamut. Output: in-gamut colour with the same L and h, chroma reduced as little as possible.

```
if L >= 1: return white
if L <= 0: return black
if inGamut(color): return color

lo = 0, hi = C
clipped = clip(color)                 // clamp channels to 0...1
if ΔE_OK(clipped, color) < jnd: return clipped

while hi - lo > 0.0001:
    mid = (lo + hi) / 2
    candidate = (L, mid, h)
    if inGamut(candidate):
        lo = mid
    else:
        clipped = clip(candidate)
        if ΔE_OK(clipped, candidate) < jnd: return clipped
        hi = mid
return (L, lo, h)
```

`inGamut` allows an epsilon of 0.000075 per channel.

### 5.3 Maximum chroma

`maxChroma(L, h, gamut)`: binary search on C (tolerance 0.0001) for the largest in-gamut chroma at that L and h. Used by sliders (to draw the gamut edge on the track) and by ramps. Cached in a 101 x 360 lookup table per gamut (L step 0.01, h step 1 degree), bilinear interpolation between cells. The table is built once at first launch and stored in the app's caches folder.

Implementation note (build step B2b): the binary search for maximum chroma uses a strict gamut test without the 0.000075 tolerance, so values near black are not inflated. maxChroma computed by search is the only value used for colour decisions (ramps, alternatives, contrast fixes). The 101 x 360 table is an approximation for drawing slider gamut edges in the UI only. Its interpolation error averages under 0.001 and stays under 0.04, the largest being at the sharp corner of the sRGB blue primary.

### 5.4 UI flags

A tone is flagged:

- **P3 only** when it fits Display P3 but not sRGB.
- **Out of gamut** when it fits neither (possible after manual slider edits); the swatch shows the mapped colour and a marker.

## 6. Mood signature

Derived from a palette, used by shuffles, proposals and topic matching. Weighted by tone `weight` unless noted.

| Field | Definition |
|---|---|
| `Lmin`, `Lmax` | Minimum and maximum L over tones |
| `Lmean` | Weighted mean L |
| `Cmean` | Weighted mean C |
| `temperature` | Σ(w · C · cos(dh(h, 55°))) / Σ(w · C); range -1 (cool) to 1 (warm); 0 when all tones are neutral |
| `hueCentre` | Circular mean of h weighted by w · C |
| `hueSpread` | Circular spread weighted by w · C (3.7) |
| `contrast` | Lmax - Lmin |

The warm pole is 55° (orange) and the cool pole is 235° (cyan blue).

`signatureDistance(A, B)` is a weighted sum of absolute differences:

```
2.0·|ΔLmean| + 1.0·|Δcontrast| + 3.0·|ΔCmean| + 0.5·|Δtemperature| + 0.5·|ΔhueSpread|
```

A palette "keeps the mood" when `signatureDistance <= 0.12`.

## 7. Iterate operations

### 7.1 Alternatives strip

For a selected tone `t`, the engine returns four rows in the order Hue, Chroma, Lightness, Warmer/cooler (screen 14, build step H9b). Every row has 11 candidates, left to right, for k = −5 … 5; the middle one (index 5, k = 0) is the tone itself. Every candidate is gamut-mapped to sRGB with the usual mapping (5.2). Candidates that map to the same colour are all kept, so each row stays 11 wide.

| Row | Candidate k (k = −5 … 5) |
|---|---|
| Hue | Same L and C; h + 15°·k |
| Chroma | Same L and h; C × (1 − 0.15·|k|) for k < 0, C × (1 + 0.2·k) for k > 0 |
| Lightness | Same C and h; L + 0.05·k, clamped to 0.02...0.98 |
| Warmer/cooler | Same L and C; the hue moves 8°·|k| toward the warm hue (55°, along the shorter arc) for k < 0 and away from it for k > 0 |

For a neutral tone (C < 0.02), the hue and warmer/cooler rows use C = 0.04 so hue changes are visible, and those candidates (not the tone itself) are labelled "tinted".

Each candidate carries a `neighbourScore`: the minimum ΔE_OK to the other palette tones. The UI can use it to show crowding.

### 7.2 Shuffle one tone

Constrained random pick for tone `t`:

1. Sample 64 candidates: h uniform on 0..<360, L = `t.L` ± uniform 0.12, C = `t.C` × uniform 0.6...1.4 (all seeded).
2. Gamut map each.
3. Reject candidates closer than `distinct` to any other tone.
4. Reject candidates that push the palette's `signatureDistance` from the current palette above 0.12.
5. Return the remaining candidate with the highest minimum distance to the other tones (spreads the palette). If none remain, retry once with the limits doubled, then return the tone unchanged and report `noCandidate`.

### 7.3 Shuffle palette

All unlocked tones are regenerated together. Each mode defines how candidates are sampled; selection then runs:

1. Sample 256 candidate palettes (seeded).
2. Discard palettes with any pair closer than `distinct`.
3. Score and return the best.

| Mode | Sampling | Score |
|---|---|---|
| Keep mood | Hues free (uniform); L and C drawn from the current tones' L and C values, reassigned at random among unlocked slots, each jittered by ±0.03 L, ×0.9...1.1 C | −signatureDistance to current, + 0.2 × hue diversity |
| Keep family | Hue of each tone kept ± 10°; L uniform 0.15...0.95; C uniform 0.3...1.2 × original | −0.5 × signatureDistance, + 0.3 × L range |
| Topic | Target signature from the topic engine (doc 03) | −signatureDistance to the topic target |
| Library | Tones drawn from library palettes with signatureDistance <= 0.15 (doc 04) | −signatureDistance to current |
| Free | L uniform 0.1...0.97, C uniform 0...0.25, h uniform | Hue diversity + L range |

Hue diversity = circular spread of the palette's hues (3.7).

### 7.3.1 Shuffle strength

Strength `s` runs from 0 to 1 and scales the sampling ranges:

```
lightness jitter  = 0.12 · (s / 0.35)          tone shuffle; at 0.35: ± 0.12
chroma factor     = 1 ± 0.4 · (s / 0.35)       tone shuffle; at 0.35: 0.6 ... 1.4; never below 0.05
hue span          = 180° · min(1, s / 0.35)    ± around the current hue; at 0.35 and above: the full wheel
keep-mood jitter  = ±0.03 L and C × (1 ± 0.1), both scaled by (s / 0.35)
```

The default strength is 0.35 (doc 07, 6.3); at 0.35 the ranges are exactly those in 7.2 and 7.3.

### 7.4 Mood dials

Dials are non-destructive. The palette stores its base tones plus a dial state; the displayed palette is computed every time. Order of application is fixed:

1. Hue rotate
2. Temperature
3. Chroma
4. Contrast
5. Fade

Then gamut map. Locked tones skip all dials.

| Dial | Range | Formula |
|---|---|---|
| Hue rotate | -180° ... 180° | h' = h + d |
| Temperature | -1 ... 1 | In OKLab: a' = a + 0.03·d·cos 55°, b' = b + 0.03·d·sin 55° when d > 0; use 235° when d < 0 with |d| |
| Chroma | -1 ... 1 | C' = C · 2^(1.2·d) |
| Contrast | -1 ... 1 | L' = Lmid + (L - Lmid)·2^(0.8·d), where Lmid = weighted mean L; clamped 0.02...0.98 |
| Fade | 0 ... 1 | L' = L + (0.92 - L)·0.35·d; C' = C·(1 - 0.55·d) |

1.0 ships four dials: Temperature, Chroma, Contrast and Fade (doc 07, 6.3). Hue rotate is not built in 1.0; the order of the other four stays the same.

The temperature dial works in OKLab instead of rotating hue, so neutrals gain a slight warm or cool tint (as a designer expects) while saturated tones barely move their hue.

### 7.5 Split

Tone `t` becomes two tones, replacing it in place. Mode chosen by the user, default by lightness:

- **By lightness:** (L - 0.07, C·0.95, h) and (L + 0.07, C·0.95, h)
- **By hue:** (L, C, h - 15°) and (L, C, h + 15°)
- **By chroma:** (L, C·0.75, h) and (L, min(C·1.25, 0.95·maxChroma), h).

Weights split 50/50. If either result is out of 0.02...0.98 in L, both shift together to fit.

**Distance** (build step H10, screen 57's Distance ruler): a parameter `d` in 0...0.40, step 0.01, default 0.14. In lightness it is the gap between the two tones' L, so each moves `d / 2` from the original; hue and chroma scale with it by `f = d / 0.14`: hue `h ∓ 15°·f`, chroma `C·(1 − 0.25·f)` and `min(C·(1 + 0.25·f), 0.95·maxChroma)`. At the default `f = 1`, which gives exactly the three pairs above. The recorded operation stores `d` only when it differs from the default.

### 7.6 Merge

Two tones become one at the weight-weighted mean in OKLab (not OKLCH, which avoids hue averaging artefacts). Weights add.

### 7.7 Remove

The tone is removed; its weight is shared among the remaining tones in proportion to their weights.

### 7.8 What's missing

Rules are checked in order; each that fires produces one suggestion tone. Suggestions are offered, never added automatically.

| Check | Fires when | Suggested tone |
|---|---|---|
| Dark anchor | No tone with L <= 0.30 | L 0.22, C 0.02, h = hueCentre |
| Light ground | No tone with L >= 0.90 | L 0.96, C 0.008, h = hueCentre |
| Neutral | No tone with C <= 0.03 | L = Lmean, C 0.015, h = hueCentre |
| Accent | No tone with C >= 0.10 that has WCAG >= 3 against the background role | h = hueCentre + 180°, C = 0.75 × maxChroma, L chosen by 9.4 to reach 3:1 |
| Narrow range | contrast < 0.40 | Whichever end (light or dark) is further from the existing range |

Rule A, lightness gap in a hue family (from the screen design): tones with C >= 0.015 are grouped into families by hue (neighbours within 40°). Inside a family, an L gap above 0.20 between adjacent tones suggests a tone at the midpoint L, the circular mean hue and the mean chroma.

Rule B, signal: when a tone with C >= 0.08 lies within 20° of the danger hue (27°), a signal red is suggested at L 0.58, C 0.18, 20° away from that tone, so errors never read as part of the palette.

The list keeps the order above, drops suggestions within distinct of a tone or of each other, and shows at most three.

## 8. Generators for the other start doors

### 8.1 Seed colour

Input: one tone, locked. Output: four proposals of 5 tones each.

| Proposal | Construction |
|---|---|
| Analogous | Seed, h ± 25°, h ± 50°; L spread 0.25...0.92 around the seed's L |
| Complementary | Seed, its 180° partner at 0.7 × chroma, plus light, dark and neutral from 7.8 |
| Muted companion | Seed, three tones at C × 0.3 with h ± 20°, one light ground |
| High contrast | Seed, dark anchor, light ground, one accent at h + 150°, one neutral |

Every proposal runs through the `distinct` check and gamut mapping.

Exact construction (build step C5):

- Shared: five spaced lightness levels 0.25, 0.4175, 0.585, 0.7525, 0.92. Light ground L 0.96, C 0.008; dark anchor L 0.22, C 0.02; neutral L 0.55, C 0.015; all three at the seed's hue. Generated chroma is capped at 0.95 × maxChroma (5.3, exact search) and every generated tone is gamut-mapped to sRGB. Every tone gets an equal weight; no names or roles. When the seed has no hue (C < 0.0001), light ground, dark anchor and neutral use C 0.
- The seed comes first, locked, origin `seed`, with its exact colour (gamut-mapped only if it is outside sRGB). Each palette's source is `seed(seed)`.
- Analogous: the five spaced levels; the level nearest the seed's L is the seed. The other four, in ascending L, get hues h − 50°, h − 25°, h + 25°, h + 50° and C = 0.85 × seed C, capped.
- Complementary: the seed; the partner at h + 180°, C = 0.7 × seed C (capped), L 0.585 (or 0.4175 if the seed's L is within 0.1 of 0.585); then light ground, dark anchor and neutral.
- Muted companion: the seed; three tones at C = 0.3 × seed C with hues h − 20°, h and h + 20° at L 0.35, 0.55 and 0.75; plus a light ground.
- High contrast: the seed; dark anchor; light ground; an accent at h + 150° with C = 0.75 × maxChroma at L 0.55, moved by 9.4 to reach 3.0 against the light ground; a neutral. After makeDistinct the accent is checked against the final light ground again; below 3.0, 9.4 runs again against that ground.
- makeDistinct: for any pair closer than `distinct`, the non-fixed tone moves its L away from the other in steps of 0.06, at most 5 tries, clamped to 0.02...0.98; if it is still too close it is dropped. The seed is fixed and never moves.

### 8.2 Harmony from scratch

Structures as hue offsets from a base hue `h0`:

| Structure | Offsets |
|---|---|
| Analogous | 0, ±30° |
| Complementary | 0, 180° |
| Split complementary | 0, 150°, 210° |
| Triad | 0, 120°, 240° |
| Square | 0, 90°, 180°, 270° |
| Rectangle | 0, 60°, 180°, 240° |

The user rotates `h0` and stretches offsets (a multiplier 0.5...1.5 on each offset). L and C per slot come from the selected mood word's target ranges (doc 03). The palette adds a light ground and a dark anchor when the structure has fewer than 5 tones.

Exact construction (build step C5):

- Hue slots take L from the spaced levels in this order: 0.585, 0.4175, 0.7525, 0.25, 0.92. Offsets are multiplied by the stretch (0.5...1.5, default 1).
- Every slot has C = baseChroma, capped at 0.95 × maxChroma (5.3, exact search). baseChroma defaults to 0.12, with a range of 0.02 to 0.30.
- With fewer than 5 hue slots, a light ground (L 0.96, C 0.008), then a dark anchor (L 0.22, C 0.02), then a neutral (L 0.55, C 0.015), all at the base hue, are added in that order until there are 5 tones.
- Tones have origin `harmony` and equal weights; the source is `harmony(structure, baseHue)`. The result runs through makeDistinct (8.1) with no tone fixed.
- Mood words set L and C later, through the topic engine (build step D2).

### 8.3 Topic and library

Interfaces only here; algorithms are in docs 03 and 04.

```swift
func proposals(for target: MoodTarget, count: Int, seed: UInt64) -> [Palette]
func nearestLibraryPalettes(to signature: MoodSignature, limit: Int) -> [Palette]
```

`MoodTarget` is defined in doc 03: ranges for each signature field plus optional hue preferences and hue exclusions (used by the category lens).

## 9. Contrast

Always measured on sRGB gamut-mapped values.

### 9.1 WCAG 2

```
Y = 0.2126·R + 0.7152·G + 0.0722·B          (linear sRGB, 3.1)
ratio = (Ylight + 0.05) / (Ydark + 0.05)
```

| Level | Normal text | Large text and UI |
|---|---|---|
| AA | 4.5 | 3.0 |
| AAA | 7.0 | 4.5 |

### 9.2 APCA (advisory)

APCA-W3 0.0.98G-4g, shown as Lc (lightness contrast) and labelled advisory, because WCAG 3 is not final.

```
Y = 0.2126729·R^2.4 + 0.7151522·G^2.4 + 0.0721750·B^2.4   (R, G, B gamma-encoded 0...1)
if Y < 0.022: Y = Y + (0.022 - Y)^1.414

if |Ybg - Ytxt| < 0.0005: Lc = 0
if Ybg > Ytxt:   S = (Ybg^0.56 - Ytxt^0.57) · 1.14;  Lc = S < 0.1 ? 0 : (S - 0.027)·100
else:            S = (Ybg^0.65 - Ytxt^0.62) · 1.14;  Lc = S > -0.1 ? 0 : (S + 0.027)·100
```

Display guidance: |Lc| >= 75 body text, >= 60 large text, >= 45 headlines, >= 30 non-text UI.

**Licence check required before build:** APCA is published under its own licence, separate from WCAG. Its terms must be confirmed as compatible with shipping inside a GPL-3.0-or-later app. If they are not, APCA is left out of v1 and WCAG 2 stays the only measure. Decided in doc 07, section 9: APCA is not in 1.0.

### 9.3 Reference values

| Text | Background | WCAG 2 | APCA Lc |
|---|---|---|---|
| `#000000` | `#FFFFFF` | 21.00 | 106.0 |
| `#FFFFFF` | `#000000` | 21.00 | -107.9 |
| `#777777` | `#FFFFFF` | 4.48 | 71.1 |
| `#1F3A5F` | `#E9E4DA` | 9.06 | 80.6 |
| `#B4532A` | `#FFFFFF` | 4.99 | 73.9 |

Tolerance: 0.01 on WCAG, 0.1 on Lc.

### 9.4 Nearest passing step

Given a foreground tone, a background and a target (for example WCAG 4.5), find the closest tone that passes, keeping hue and as much chroma as possible:

1. Search L upward and downward from the current L in steps of 0.005 (C held, then gamut mapped at each step).
2. Return the passing candidate with the smallest |ΔL|. On a tie, prefer the direction that moves away from the background's L.
3. If neither direction passes before L reaches 0 or 1, return `noPass`.

## 10. Roles

### 10.1 Automatic assignment

Doc 07 replaces this section: the roles are Background, Surface, Text, Accent and Highlight, light backgrounds are preferred, Surface may share the Text tone (contrasting cards), and Highlight is the strongest remaining tone at least 60° from the accent in hue. The exact rules are in the build step C6 notes below.

Run when a palette enters Apply, and whenever the user asks for a reset.

1. **Background:** the tone with the highest weight among tones with L >= 0.85 or L <= 0.25. If none, the tone with the highest weight overall.
2. **Text:** the tone with the highest WCAG ratio against the background. If that ratio is below 4.5, a text tone is synthesised: background hue, C 0.02, L found by 9.4, and marked as synthesised.
3. **Accent:** the highest-salience remaining tone with C >= 0.08 and WCAG >= 3.0 against the background. If none, the highest-chroma remaining tone (flagged as low contrast).
4. **Surface:** the remaining tone closest to the background in L with 0.03 <= ΔL <= 0.12. If none, synthesised from the background with L moved 0.05 toward the middle.
5. **Muted:** the lowest-chroma remaining tone. If none remain, synthesised between background and text (L midpoint, background hue, C 0.015).

User overrides (drag a swatch onto a role) always win and are kept until reset.

Build step C6 rules (they work on the displayed palette, so dials are applied first; contrast is WCAG 2 on sRGB-mapped colours):

1. **Background:** the highest-weight tone with L >= 0.85. If there is none, the highest-weight tone with L <= 0.25. If there is none, the highest-weight tone overall.
2. **Text:** the tone with the highest WCAG ratio against the background. If that is below 4.5, a text tone is synthesised: the background's hue, C 0.02, L found by 9.4 to reach 4.5 (starting from L 0.2 when the background is light, 0.9 when it is dark).
3. **Accent:** among the remaining tones (not background, not text) with C >= 0.08 and WCAG >= 3.0 against the background, the highest salience; ties go to the higher chroma. If there is none, the highest-chroma remaining tone, flagged as low contrast.
4. **Surface:** the remaining tone closest to the background in L with 0.03 <= ΔL <= 0.12. If there is none, the surface is the text tone (contrasting cards, as in the doc 07 Apply design).
5. **Highlight:** among the remaining tones (not background, text, accent or surface), the highest-chroma tone whose hue is at least 60° from the accent's hue. If there is none, the highest-chroma remaining tone. If no tones remain, the accent.

Each role holds one tone, except that Surface may share with Text, and Highlight may share with Accent.

A synthesised text tone uses C 0 when the background has no hue.

### 10.2 Role shuffle

Generates 6 alternative role mappings for the same tones:

1. Enumerate all assignments of tones to Background, Text, Accent and Highlight, with the sharing rules of 10.1 (Highlight may share with Accent), and Surface decided by rule 4 of 10.1.
2. Discard mappings where text against background is below WCAG 4.5.
3. Score: text contrast (capped at 12) + accent contrast against background (capped at 6) + accent chroma × 10.
4. The first mapping is always the automatic one (10.1). Then pick the best, then repeatedly the best mapping whose background differs from all picked, until 6 exist or none remain. If fewer than 6 differ by background, fill with mappings that differ by accent.

## 11. Ramps

### 11.1 Steps and target lightness

| Step | 50 | 100 | 200 | 300 | 400 | 500 | 600 | 700 | 800 | 900 | 950 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Target L | 0.975 | 0.945 | 0.895 | 0.830 | 0.750 | 0.660 | 0.570 | 0.480 | 0.390 | 0.300 | 0.235 |

The ramp settings (doc 07, screen 66) also offer 9 steps (100 to 900, the same targets without 50 and 950) and 13 steps (25 at L 0.990, then the eleven, then 975 at L 0.180).

### 11.2 Anchoring the base tone

The base tone keeps its exact value. It is placed at the step whose target L is closest to its own L. The other target values are adjusted so the curve passes through the base without kinks:

- Steps lighter than the anchor: interpolate between the anchor's L and 0.975, keeping the relative spacing of the default targets.
- Steps darker than the anchor: interpolate between the anchor's L and 0.235, same rule.

### 11.3 Chroma per step

```
C_step = min( C_base · taper(step), 0.95 · maxChroma(L_step, h_step, sRGB) )
taper = 1.0 at the anchor, falling linearly to 0.25 at step 50 and to 0.55 at step 950
```

maxChroma here is always computed by search (5.3), never read from the table.

Very light steps get the strongest reduction, because high chroma at high lightness reads as candy.

### 11.4 Hue drift (optional, default off)

Darker steps may drift toward a cooler hue and lighter steps toward a warmer one, as in natural shading:

```
h_step = h_base + drift · (anchorIndex - stepIndex) · 1.5°
```

`drift` ranges from -1 to 1. Default 0.

### 11.5 Curve editing

The UI may move any step's L, C or h by hand. Edited steps become additional anchors for 11.2. Order is enforced: L must strictly decrease from 50 to 950 by at least 0.015 per step; an edit that breaks this is clamped.

### 11.6 Neutral ramp

Same 11 steps and L targets. Hue = palette `hueCentre`. Chroma = 0.012 × (palette `temperature` magnitude mapped to 0.4...1.0), tapering to 0.4× at both ends. A strictly neutral grey ramp (C = 0) is available as an option.

### 11.7 Ramp tests

- The base tone is unchanged in the output (exact equality).
- L strictly decreasing across steps.
- All steps in sRGB gamut.
- `#B4532A` as base: anchors at step 600 (L 0.5574 is closest to 0.570).

### 11.8 Chroma in the lights and Warm the darks

Two ramp settings (doc 07, screen 66), applied to the computed steps after 11.2 to 11.4. Neither touches the anchor, another palette tone placed on the ramp, or a hand-edited step. The reference step is the base anchor; a neutral ramp built without a tone (11.6) uses its middle step.

```
Chroma in the lights (amount 0...1, default 0):
  for a step lighter than the anchor:
    factor = 1 + amount · (anchorIndex - stepIndex) / anchorIndex      // 1 at the anchor, 1 + amount at the lightest step
    C_step = min( C_step · factor, 0.95 · maxChroma(L_step, h_step, sRGB) )

Warm the darks (amount 0 or 0.3, default 0):
  for a step darker than the anchor:
    shift = amount · 20° · (stepIndex - anchorIndex) / (lastIndex - anchorIndex)
    h_step moves toward 55° the shorter way round by shift, never past 55°
    C_step = min( C_step, 0.95 · maxChroma(L_step, h_step, sRGB) )
```

maxChroma is the strict search (5.3). Each changed step is mapped to sRGB. With both amounts 0 the ramp is exactly the 11.2 to 11.4 ramp.

Screen 66 draws Chroma in the lights as a ruler from 0% to 100% (amount 0 to 1), with steps of 1%. It draws Warm the darks as a switch, off, with "Hue drifts 6° in 800 to 950"; on is amount 0.3, so the darkest step moves 6°.

## 12. Semantic colours

Success, warning, danger and info are built from fixed hue targets, pulled toward the palette.

| Role | Base hue | Base L | Base C |
|---|---|---|---|
| Success | 150° | 0.60 | 0.13 |
| Warning | 75° | 0.75 | 0.14 |
| Danger | 27° | 0.58 | 0.18 |
| Info | 245° | 0.58 | 0.12 |

Harmonisation:

```
h' = h_base + 0.25 · dh(h_base, hueCentre), limited to ±15°
C' = C_base · (0.7 + 0.6 · Cmean / 0.12), limited to 0.08...0.20
```

Then each gets a full ramp (11). A semantic hue is never moved within 20° of another semantic hue.

## 13. Dark mode

Dark mode is rebuilt from ramps, never inverted.

| Role | Light mode | Dark mode |
|---|---|---|
| Background | Neutral 50 | Neutral 950 |
| Surface | Neutral 100 | Neutral 900 |
| Text | Neutral 950 | Neutral 50 |
| Muted text | Neutral 600 | Neutral 400 |
| Accent | Accent 600 | Accent 400 |

After mapping, every text and accent pair runs through 9.4 for its contrast target, and adjusts by moving along its own ramp only (one step at a time), so dark mode tokens always point to real ramp steps.

These defaults are the starting point; doc 05 defines the full token map.

Four dark mode rules adjust the dark refs (doc 07 screen 38; doc 05 4.3). Each is a switch stored with the token system; the defaults are on, on, off, on. They touch only dark refs that the designer did not set, and never a pinned token. They run in this order, then the usual enforcement checks and notices:

1. **Keep accent hue** (on). On, the accent family stays on the accent's own ramp in dark. Off, each accent-family token (accent, accent.hover, accent.pressed, accent.subtle, text.accent, focus.ring) may take a step from any palette ramp (never the neutral ramp): of the steps that meet the token's target against its "measured against" list, the one whose lightness is closest to the token's default dark step; a tie goes to the smallest hue difference from the accent tone. When no step meets the target, the token stays on its own ramp and is enforced as usual.
2. **Lower chroma on big areas** (on). On, bg, surface, surface.strong, border and accent.subtle point in dark to a fill ramp derived from their ramp: the same steps with chroma × 0.85, lightness and hue unchanged, gamut-mapped. Off, there are no fill ramps.
3. **Pure black ground** (off). On, dark bg is pure black (L 0, #000000). Off, it stays on neutral 950.
4. **Match light contrast** (on). It only raises. On, a dark token with a target whose worst ratio, after the usual enforcement, is below its light-mode worst ratio moves along its own ramp, away from its ground, to the nearest step that reaches the light ratio, or to the step with the highest ratio when none does. A token at or above its light ratio stays where enforcement put it; a ratio is never lowered. Not reaching the light ratio is not a failure.

## 14. History and reproducibility

Every operation is recorded as:

```swift
struct Operation {
    var kind: OperationKind      // extract, shuffleTone, shufflePalette, dial, split, merge, ...
    var parameters: [String: Double]
    var seed: UInt64?
    var before: Palette
    var after: Palette
}
```

Branches are trees of operations. Replaying an operation with its seed and the `before` state must produce the identical `after` state (tested for every kind).

## 15. Performance budget (M1, release build)

| Operation | Budget |
|---|---|
| Single conversion (hex to OKLCH and back) | < 1 µs |
| Extraction, 24 MP image | < 120 ms |
| Alternatives strip | < 4 ms |
| Shuffle palette | < 12 ms |
| Dial change (any) | < 1 ms |
| Full token build (all ramps, semantic, light and dark) | < 10 ms |
| maxChroma lookup table build (first launch) | < 2 s |

## 16. Test plan summary

1. Conversion tables (3.8, 9.3), with tolerances.
2. Round-trip: 10,000 random sRGB colours to OKLCH and back, maximum error 1e-9 in linear RGB.
3. Gamut mapping: output always in gamut; L and h unchanged within 1e-6 unless clipped under jnd.
4. Extraction behaviour (4.9).
5. Locked tones: every operation, randomised palettes, locked tones bit-identical.
6. Determinism: every seeded operation run twice, identical.
7. Ramps (11.7).
8. Contrast fixes: nearest passing step always passes and has minimal |ΔL| within the 0.005 search step.

## 17. Open points for later documents

- Mood word target ranges and category hue data: doc 03.
- Library palette signatures and nearest-neighbour index: doc 04.
- Full token naming and export formatting: doc 05.
- Which parameters the UI exposes and how: doc 06.
- APCA licence check: before build (9.2).
