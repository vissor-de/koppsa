# Koppsa 05: Token System and Export

Koppsa, Vissor. Spec v0.1.
Depends on: 01 Concept (v0.3), 02 Colour engine (v0.1), 04 Library (v0.1).
Feeds: 06 Flows, 07 Screen design, 08 Architecture, 09 Build plan.

This document defines how a palette becomes a token system (ramps, semantic tokens, light and dark modes), how contrast is enforced, and exactly what every export format writes. The examples use real values computed with the doc 02 formulas, so they double as test data.

## 1. Principles

1. **Tokens are references.** Semantic tokens point to ramp steps; they never hold their own colour values. Change a ramp and everything that points to it follows.
2. **One source of truth.** The token system is computed from the palette plus the designer's edits. Exports are views of it; nothing is edited in an exported file and read back.
3. **Contrast is part of the system.** Every semantic token that carries text or UI has a contrast target, and the system moves it along its ramp until it passes or reports why it can't.
4. **Deterministic output.** Same token system, same export settings, byte-identical files. That keeps diffs clean in the designer's repo.

## 2. Layers

| Layer | Example | v1 |
|---|---|---|
| Primitives | `color.rust.600`, `color.neutral.50` | yes |
| Semantic | `color.text.primary`, `color.accent` | yes |
| Status | `color.danger.fg`, `color.success.bg` | later |
| Component | `button.primary.bg` | later |

## 3. Primitives (ramps)

### 3.1 Which ramps are built

From the palette in Iterate:

| Palette tone | Ramp |
|---|---|
| Chromatic tone (C > 0.03) | Its own 11-step ramp (doc 02, 11), the tone as anchor |
| Two chromatic tones with hue within 15° and chroma within 0.04 | One shared ramp with both as anchors (doc 02, 11.5) |
| Near-neutral tones (C <= 0.03) | Fold into the neutral ramp; the first one becomes its anchor |
| Background role tone, when near-neutral | Anchors the neutral ramp, so the page colour stays exactly as chosen |

When the background role tone is near-neutral and light (L 0.85 or more, the roles' light ground), it becomes the neutral ramp's step 50 exactly, with its own L, C and h, whatever lightness it has. The other neutral steps follow from that anchor by the usual ramp rules (doc 02, 11.2 and 11.3), so `bg` in light mode (N 50) is the background tone itself. A dark near-neutral background (L below 0.85) stays at the step its lightness calls for, because at step 50 it would break the order of the ramp. A background that is not near-neutral changes nothing: the neutral ramp is built as before.

There is always exactly one neutral ramp. When the palette has no near-neutral tone, the neutral ramp is built from doc 02, 11.6.

### 3.2 Ramp names

- Default name: the name of the ramp's first anchor tone when that tone has a name someone gave it (the tone's own name, never a name the app derives for display), slugified: lowercase, spaces to hyphens, only letters, digits and single hyphens, 2 to 24 characters, not a reserved name. A Fuji dawn palette with tones named Sunrise and Fuji gets the ramps `sunrise` and `fuji`. Otherwise, or when the slug breaks a rule, the hue name of the anchor tone from `naming.json` (doc 03, 10.1), lowercase, for example `rust`, `sage`, `ink`.
- When two ramps would get the same name, the second gets the variant name (`deep`, `pale` and so on) as a prefix, for example `pale-sage`.
- The designer can rename any ramp. Names are lowercase letters, digits and single hyphens, 2 to 24 characters, starting with a letter.
- Reserved names, never allowed for ramps: `neutral`, `bg`, `page`, `surface`, `border`, `line`, `text`, `fg`, `accent`, `focus`, `ring`, `success`, `warning`, `danger`, `info`, `white`, `black`.

### 3.3 Steps

11 steps by default: 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950 (doc 02, 11.1). A ramp can use 9, 11 or 13 steps and either the 50 to 950 names or 1 to N, set per ramp in the ramp settings (doc 07, screen 66):

| Steps | Names "50 to 950" (hundreds) | Names "1 to N" (ordinal) |
|---|---|---|
| 9 | 100 to 900 (the eleven targets without 50 and 950) | 1 to 9 |
| 11 | 50, 100 … 900, 950 | 1 to 11 |
| 13 | 25 (L 0.990), the eleven, 975 (L 0.180) | 1 to 13 |

Step 1 is always the lightest. Exports write each ramp with its own steps and names (`--color-rust-1` … `--color-rust-11` for ordinal names). The same settings also hold Chroma in the lights and Warm the darks (doc 02, 11.8); every default reproduces the 11-step ramp above exactly.

When a ramp's step count changes, every semantic ref on that ramp, pinned tokens included, moves to the new step whose lightness is closest to the old step's (a tie goes to the darker step), with the notice "text.muted moved from 600 to 500 because rust now has 9 steps" when the step's name changes. Default refs from the table in section 4 are written in 11-step names; on a 9- or 13-step ramp they take the step of the same name, else the step whose target lightness is closest. A rebuild (4.2) keeps each kept ramp's settings.

### 3.4 Example (used throughout this document)

Accent tone `#B4532A` (L 0.5574, C 0.1375, h 41.94), ramp renamed to `rust`. It anchors at step 600.

| Step | OKLCH | Hex |
|---|---|---|
| 50 | oklch(97.50% 0.0122 41.94) | #fff4f0 |
| 100 | oklch(94.41% 0.0281 41.94) | #fee7de |
| 200 | oklch(89.25% 0.0564 41.94) | #fdd0bf |
| 300 | oklch(82.55% 0.0859 41.94) | #f7b49a |
| 400 | oklch(74.30% 0.1031 41.94) | #e39678 |
| 500 | oklch(65.02% 0.1203 41.94) | #cc7452 |
| 600 | oklch(55.74% 0.1375 41.94) | #b4532a |
| 700 | oklch(47.08% 0.1220 41.94) | #913f1a |
| 800 | oklch(38.42% 0.1066 41.94) | #702b0b |
| 900 | oklch(29.75% 0.0854 41.94) | #4f1a03 |
| 950 | oklch(23.50% 0.0674 41.94) | #371001 |

Steps 900 and 950 are limited by the strict max chroma search (doc 02, 5.3).

Neutral ramp for the same palette (hue 50°, warm tint, peak chroma 0.0115 at step 500):

| Step | OKLCH | Hex |
|---|---|---|
| 50 | oklch(97.50% 0.0046 50.00) | #f9f6f4 |
| 100 | oklch(94.50% 0.0060 50.00) | #f0ece9 |
| 200 | oklch(89.50% 0.0074 50.00) | #e1dbd8 |
| 300 | oklch(83.00% 0.0087 50.00) | #ccc6c2 |
| 400 | oklch(75.00% 0.0101 50.00) | #b4aca8 |
| 500 | oklch(66.00% 0.0115 50.00) | #98908c |
| 600 | oklch(57.00% 0.0101 50.00) | #7d7672 |
| 700 | oklch(48.00% 0.0087 50.00) | #625c59 |
| 800 | oklch(39.00% 0.0074 50.00) | #484442 |
| 900 | oklch(30.00% 0.0060 50.00) | #302d2b |
| 950 | oklch(23.50% 0.0046 50.00) | #201d1c |

These two tables are golden test values for the ramp code (section 13).

## 4. Semantic tokens (v1 set)

`N` is the neutral ramp, `A` the accent ramp (the ramp of the tone holding the accent role, doc 02, 10).

| Token | Light | Dark | Contrast target | Measured against |
|---|---|---|---|---|
| `bg` | N 50 | N 950 | none | |
| `surface` | N 100 | N 900 | none | |
| `surface.strong` | N 200 | N 800 | none | |
| `border` | N 200 | N 800 | none (decorative) | |
| `border.strong` | N 500 | N 600 | 3.0 | bg, surface |
| `text.primary` | N 950 | N 50 | 7.0 | bg, surface, surface.strong |
| `text.secondary` | N 700 | N 300 | 4.5 | bg, surface, surface.strong |
| `text.muted` | N 600 | N 400 | 4.5 | bg, surface |
| `text.inverse` | N 50 | N 950 | 4.5 | text.primary |
| `text.accent` | A 700 | A 300 | 4.5 | bg, surface |
| `text.on-accent` | N 50 | N 950 | 4.5 | accent |
| `accent` | A 600 | A 400 | 3.0 | bg, surface |
| `accent.hover` | A 700 | A 300 | 3.0 | bg |
| `accent.pressed` | A 800 | A 200 | 3.0 | bg |
| `accent.subtle` | A 100 | A 900 | none | |
| `focus.ring` | A 500 | A 400 | 3.0 | bg, surface |

`accent` is pinned by default, because it is the designer's chosen colour and enforcement never changes it silently. Every other default token starts unpinned.

Contrast is WCAG 2 (doc 02, 9.1). APCA is shown alongside when its licence check clears (doc 02, 9.2).

### 4.1 Editing

- **Re-point:** any semantic token can point to another ramp and step, per mode.
- **Pin:** a pinned token is never moved by enforcement; failures are only reported. Unpinning is the designer's choice, for example by applying a pair suggestion (5.2).
- **Rename:** semantic names can be changed (same character rules as ramps, dots allowed for grouping). References are by internal ID, so renaming never breaks anything.
- **Add:** custom semantic tokens can be added with their own target and "measured against" list.

Re-pointing a token, or applying a pair suggestion to it, marks that mode of the token as user-set. Custom tokens are user-set in both modes.

### 4.2 When the palette changes

Every palette change (shuffle, dials, split, merge, remove, add, a new accent role) rebuilds the token system from the new palette, keeping the designer's edits:

- **Ramps** are built exactly as for a new system (3.1). A new ramp is the same ramp as an old one when they share at least one anchor tone (tones keep their ID through shuffles, dials and colour edits). When several old ramps share a tone, the one holding the new ramp's first anchor wins.
- **A kept ramp** keeps its ID. A ramp the designer renamed keeps that name, even when its tone changed; only if the name is no longer valid or unique does it get a default name, with a notice ("ramp clay renamed to rust-2"). A ramp that still has its default name takes the default name of its current first anchor, so a rust ramp whose tone turns blue is called by the blue hue name (with the usual clash rules, 3.2). Its hand-edited steps are kept, except on steps that are now anchors: those edits are dropped with a notice. The neutral ramp is always kept, by the same step rule.
- **A new ramp** gets the next free number, `ramp-N`. Numbers are never reused, also not after a ramp is removed.
- **Semantic tokens** are all kept, with their names, pins, targets, "measured against" lists and custom tokens. A mode that is not user-set takes its default ref from the table in section 4 again, so it follows the current accent ramp and neutral. A user-set ref stays as long as its ramp exists. When its ramp is gone, the token goes back to its default for that mode (a custom token goes to the neutral ramp at the same step), the mode is no longer user-set, and a notice says "text.muted reset to default because its ramp was removed".
- **Enforcement, pair suggestions and build notices** are computed again. Notices from carrying edits over come first, then build notices, then enforcement notices. Carry-over notices stay until the next palette change.

A palette change that changes nothing gives exactly the same token system.

### 4.3 Dark mode rules

Four switches (screen 38) change how the dark refs are chosen. They are stored with the token system (`darkRules`); a system saved before them reads as the defaults below. They apply only to the dark ref of a token whose dark mode is not user-set, and never to a pinned token. A rebuild (4.2) keeps them; turning one on or off is one change in history and reruns enforcement.

| Rule | Default | On | Off |
|---|---|---|---|
| Keep accent hue | on | The accent family stays on the accent ramp in dark (the table in section 4). | accent, accent.hover, accent.pressed, accent.subtle, text.accent and focus.ring may move to any palette ramp (not neutral): of the steps that meet the token's target against its "measured against" list, the one whose lightness is closest to its default dark step, a tie going to the smallest hue difference from the accent tone. If no step meets the target, the token stays on its own ramp. |
| Lower chroma on big areas | on | In dark, bg, surface, surface.strong, border and accent.subtle point to the fill ramp of their ramp, `<ramp>-fill` (for example `neutral-fill`): the same steps with chroma × 0.85, L and h unchanged, gamut-mapped to sRGB, holding only the steps dark tokens use. | No fill ramps. |
| Pure black ground | off | Dark bg points to the primitive `black` (#000000, L 0). | Dark bg stays on neutral 950. |
| Match light contrast | on | Only raises. After the usual enforcement, a dark token with a target whose worst ratio is below its light-mode worst ratio moves along its own ramp, away from its ground, to the nearest step whose worst ratio reaches the light ratio; if no step reaches it, to the step with the highest ratio. A token already at or above its light ratio stays where enforcement put it. It never lowers a ratio, and not reaching the light ratio is not reported as a failure. | Only the usual enforcement. |

They run in the order of the table, then the usual enforcement checks and notices (section 5). When Match light contrast finds no step that reaches the light ratio and several share the highest ratio, the one nearest the enforced step wins.

Every exporter writes the fill ramps and `black` as ordinary primitives (CSS variables, Tailwind `@theme`, DTCG, colors.md), a fill ramp right after its ramp and `black` last, and the dark semantic aliases point to them. `black` is the one system primitive allowed to use a reserved name (3.2). With every rule off, the output is exactly what it was before the rules.

## 5. Contrast enforcement

Runs after every change to the palette, the ramps or the semantic mapping.

1. Order: backgrounds and surfaces first (they have no target and never move), then borders, then text and accent tokens, then tokens measured against accent (`text.on-accent`).
2. For each token with a target, in each mode: measure against every token in its "measured against" list. The worst result counts.
3. If it fails and the token is not pinned: move one step along its ramp in the direction away from the background's lightness. Repeat until it passes or the ramp ends.
4. If two semantic tokens end up on the same step, both stay there and a notice says so (for example "text.muted now shares N 700 with text.secondary").
5. If the ramp ends without passing, the token stays on the last step and is reported as failing, with the best ratio reached.

### 5.1 Example (light mode, the palette from 3.4)

Ratios are the worst over the token's measured-against list, so text that passes on `bg` but fails on a surface still counts as failing.

| Token | Chosen | Effective | Worst ratio | Against | Outcome |
|---|---|---|---|---|---|
| `border.strong` | N 500 | N 600 | 3.81 | surface | moved (N 500 reaches 2.90 on bg) |
| `text.primary` | N 950 | N 950 | 12.17 | surface.strong | pass |
| `text.secondary` | N 700 | N 700 | 4.78 | surface.strong | pass |
| `text.muted` | N 600 | N 700 | 5.57 | surface | moved (N 600 reaches 3.81 on surface); notice: shares N 700 with text.secondary |
| `text.inverse` | N 50 | N 50 | 15.51 | text.primary | pass |
| `text.accent` | A 700 | A 700 | 6.10 | surface | pass |
| `text.on-accent` | N 50 | N 50 | 4.63 | accent | pass |
| `accent` | A 600 | A 600 | 4.24 | surface | pass (pinned) |
| `accent.hover` | A 700 | A 700 | 6.67 | bg | pass |
| `accent.pressed` | A 800 | A 800 | 9.57 | bg | pass |
| `focus.ring` | A 500 | A 600 | 4.24 | surface | moved (A 500 reaches 2.88 on surface); notice: shares A 600 with accent |

Dark mode, same palette, with the dark mode rules off (4.3): all pass without moving. Worst ratios: `text.primary` N 50 8.95 against surface.strong (15.51 on bg), `text.muted` N 400 6.12 against surface (7.48 on bg), `border.strong` N 600 3.05 against surface (3.73 on bg), `accent` A 400 5.78 against surface (7.06 on bg), `text.on-accent` N 950 on A 400 7.06.

### 5.2 Pair suggestions

When a token whose measured-against list includes another token with a contrast target (`text.on-accent` against `accent`) still fails after enforcement, the system records a suggestion on the token it is measured against. The options are steps along that token's own ramp, moving away from the failing token's lightness:

- **AA:** the nearest step where the failing token, rerun through enforcement on its own ramp, reaches its target.
- **AAA:** the nearest step where it reaches 7.0, if that is a different step.

A step only counts if the measured-against token still meets its own target there. Each option carries the failing token's ratio and the moved token's own worst ratio. Nothing is applied automatically: "Apply and unpin" (doc 07, screen 20) repoints the token to the option's step, unpins it and reruns enforcement. The failing token keeps its "fails" notice until then.

## 6. Contrast matrix

The Systemize screen shows one matrix per mode:

- Rows: every token with a contrast target.
- Columns: `bg`, `surface`, `surface.strong`, `accent`, `accent.subtle`, plus any custom background tokens.
- Cell: WCAG ratio (and APCA Lc when enabled), coloured by pass or fail against that row's target. Cells outside a token's "measured against" list are shown dimmed, as information only.
- Clicking a failing cell offers "nearest passing step" (doc 02, 9.4) restricted to real ramp steps.

## 7. Value formatting

| Form | Format | Example |
|---|---|---|
| OKLCH | `oklch(L% C h)`, L with 2 decimals, C with 4, h with 2 | `oklch(55.74% 0.1375 41.94)` |
| Hex | lowercase, 6 digits, sRGB gamut-mapped (doc 02, 5) | `#b4532a` |
| Display P3 | `color(display-p3 r g b)`, 4 decimals | `color(display-p3 0.6582 0.3471 0.2064)` |

When a tone is inside P3 but outside sRGB, the OKLCH and P3 values carry the real colour and the hex is the gamut-mapped sRGB fallback. Exports state this in their header.

Rounding rule: values are rounded once, at output. The engine keeps full precision.

## 8. Export formats (v1)

Every exported file starts with a header line naming Koppsa, the version, the palette name and the date. That header is also how Koppsa recognises its own files when exporting again (section 9).

**Colour format** (one option for every format, saved in the preset; Export screens 21 and 63 to 65): `both` (default), `hex` or `oklch`. `both` is exactly the output described below.

| Format | `hex` | `oklch` |
|---|---|---|
| CSS | Only the hex `:root` primitives block; no `@supports` block | The OKLCH values in a plain `:root` block where the hex block sits (comment `/* Primitives, OKLCH */`), no `@supports` wrapper |
| Tailwind v4 | Hex values in `@theme` | As `both` (OKLCH in `@theme`) |
| Design Tokens JSON | The legacy hex string form (as the legacy hex option) | The colour object without `"hex"` |
| colors.md | Primitives tables with a Hex column only (`\| Step \| Hex \|`) | An OKLCH column only (`\| Step \| OKLCH \|`) |

Semantic values (references) never change with the colour format.

### 8.1 CSS custom properties

File: `koppsa-tokens.css`.

```css
/* Generated by Koppsa 1.0. Palette: Roasted dusk. 2026-12-20. Do not edit by hand. */

/* Primitives, hex for every browser */
:root {
  --color-rust-50: #fff4f0;
  --color-rust-600: #b4532a;
  --color-neutral-50: #f9f6f4;
  --color-neutral-950: #201d1c;
  /* every step of every ramp */
}

/* Primitives, OKLCH where supported */
@supports (color: oklch(0% 0 0)) {
  :root {
    --color-rust-50: oklch(97.50% 0.0122 41.94);
    --color-rust-600: oklch(55.74% 0.1375 41.94);
    --color-neutral-50: oklch(97.50% 0.0046 50.00);
    --color-neutral-950: oklch(23.50% 0.0046 50.00);
  }
}

/* Semantic, light */
:root {
  --color-bg: var(--color-neutral-50);
  --color-text-primary: var(--color-neutral-950);
  --color-text-muted: var(--color-neutral-700);
  --color-text-on-accent: var(--color-neutral-50);
  --color-accent: var(--color-rust-600);
}

/* Semantic, dark (system setting) */
@media (prefers-color-scheme: dark) {
  :root:not([data-theme="light"]) {
    --color-bg: var(--color-neutral-fill-950);
    --color-text-primary: var(--color-neutral-50);
    --color-text-muted: var(--color-neutral-400);
    --color-text-on-accent: var(--color-neutral-950);
    --color-accent: var(--color-rust-400);
  }
}

/* Semantic, dark (explicit) */
[data-theme="dark"] {
  --color-bg: var(--color-neutral-fill-950);
  --color-text-primary: var(--color-neutral-50);
  --color-text-muted: var(--color-neutral-400);
  --color-text-on-accent: var(--color-neutral-950);
  --color-accent: var(--color-rust-400);
}
```

Why `@supports` instead of two declarations in a row: custom properties accept any value, so a second, unsupported declaration would still win and break the colour. The `@supports` block applies OKLCH only where the browser understands it.

Options:

| Option | Values | Default |
|---|---|---|
| Dark mode switch | system, attribute, both | both |
| Attribute | any attribute selector | `[data-theme="dark"]` |
| Prefix | text before `color-` | none |
| Ramps | all steps, only steps in use | all steps |
| P3 | add `@media (color-gamut: p3)` block with P3 values | off |

Semantic dotted names become hyphens: `text.on-accent` is `--color-text-on-accent`.

### 8.2 Tailwind v4

File: `koppsa-theme.css`, imported after `@import "tailwindcss";`.

Pattern: primitives go into `@theme` (so Tailwind generates utilities and variables for them), semantic values live in plain variables that switch with dark mode, and `@theme inline` maps Tailwind colour names onto those variables. The utilities then follow the switching variables at runtime.

```css
/* Generated by Koppsa 1.0. Palette: Roasted dusk. 2026-12-20. Do not edit by hand. */

@custom-variant dark (&:where([data-theme="dark"], [data-theme="dark"] *));

@theme {
  --color-rust-50: oklch(97.50% 0.0122 41.94);
  --color-rust-600: oklch(55.74% 0.1375 41.94);
  --color-neutral-50: oklch(97.50% 0.0046 50.00);
  --color-neutral-950: oklch(23.50% 0.0046 50.00);
  /* every step of every ramp */
}

:root {
  --kp-page: var(--color-neutral-50);
  --kp-fg: var(--color-neutral-950);
  --kp-fg-muted: var(--color-neutral-700);
  --kp-fg-on-accent: var(--color-neutral-50);
  --kp-accent: var(--color-rust-600);
}

[data-theme="dark"] {
  --kp-page: var(--color-neutral-fill-950);
  --kp-fg: var(--color-neutral-50);
  --kp-fg-muted: var(--color-neutral-400);
  --kp-fg-on-accent: var(--color-neutral-950);
  --kp-accent: var(--color-rust-400);
}

@theme inline {
  --color-page: var(--kp-page);
  --color-fg: var(--kp-fg);
  --color-fg-muted: var(--kp-fg-muted);
  --color-fg-on-accent: var(--kp-fg-on-accent);
  --color-accent: var(--kp-accent);
}
```

Tailwind names for semantic tokens, chosen so utilities read naturally (`bg-page text-fg border-line`):

| Semantic token | Tailwind name |
|---|---|
| bg | page |
| surface | surface |
| surface.strong | surface-strong |
| border | line |
| border.strong | line-strong |
| text.primary | fg |
| text.secondary | fg-secondary |
| text.muted | fg-muted |
| text.inverse | fg-inverse |
| text.accent | fg-accent |
| text.on-accent | fg-on-accent |
| accent | accent |
| accent.hover | accent-hover |
| accent.pressed | accent-pressed |
| accent.subtle | accent-subtle |
| focus.ring | ring-focus |

Options: dark mode switch (attribute, system, both, same as CSS), and "replace Tailwind's default colours" (adds `--color-*: initial;` at the top of `@theme`, default off).

The exact Tailwind behaviour of `@theme` and `@theme inline` is checked against the current Tailwind documentation when this exporter is built, and the golden file updated if anything changed.

### 8.3 Design Tokens (DTCG 2025.10)

Follows the Design Tokens Format Module and Color Module, version 2025.10. Colours use the object form with `colorSpace`, `components` and a `hex` fallback.

Files:

| File | Content |
|---|---|
| `primitives.tokens.json` | All ramps |
| `light.tokens.json` | Semantic tokens for light mode, as aliases to primitives |
| `dark.tokens.json` | Semantic tokens for dark mode, as aliases to primitives |

`primitives.tokens.json`:

```json
{
  "$schema": "https://www.designtokens.org/schemas/2025.10/format.json",
  "$description": "Generated by Koppsa 1.0. Palette: Roasted dusk. 2026-12-20.",
  "color": {
    "$type": "color",
    "rust": {
      "50": {
        "$value": { "colorSpace": "oklch", "components": [0.9750, 0.0122, 41.94], "hex": "#fff4f0" }
      },
      "600": {
        "$value": { "colorSpace": "oklch", "components": [0.5574, 0.1375, 41.94], "hex": "#b4532a" }
      }
    },
    "neutral": {
      "50": {
        "$value": { "colorSpace": "oklch", "components": [0.9750, 0.0046, 50.00], "hex": "#f9f6f4" }
      }
    }
  }
}
```

`light.tokens.json` (shortened; the real file lists every token):

```json
{
  "$schema": "https://www.designtokens.org/schemas/2025.10/format.json",
  "$description": "Generated by Koppsa 1.0. Palette: Roasted dusk. 2026-12-20.",
  "color": {
    "$type": "color",
    "bg": { "$value": "{color.neutral.50}" },
    "text": {
      "primary": {
        "$value": "{color.neutral.950}",
        "$extensions": { "app.koppsa": { "contrastTarget": 7.0 } }
      },
      "muted": {
        "$value": "{color.neutral.700}",
        "$extensions": { "app.koppsa": { "contrastTarget": 4.5, "moved": "from neutral.600" } }
      }
    },
    "accent": {
      "$root": {
        "$value": "{color.rust.600}",
        "$extensions": { "app.koppsa": { "contrastTarget": 3.0, "pinned": true } }
      },
      "hover": {
        "$value": "{color.rust.700}",
        "$extensions": { "app.koppsa": { "contrastTarget": 3.0 } }
      }
    }
  }
}
```

A name that is both a token and a group (`accent` with `accent.hover`, `surface` with `surface.strong`, `border` with `border.strong`) is written as a `$root` token inside the group, beside its children (format module, 6.2). A reference to it is `{color.accent.$root}`; `{color.accent}` would point at the group and is invalid. Groups appear in token-table order (first appearance of each group), then custom tokens.

`$extensions` appears only when it has content, after `$value`, with the keys `contrastTarget` (one decimal), `pinned` (only when true) and `moved` (only when enforcement moved the token in that mode), in that order.

OKLCH components are written as `[L, C, h]` with L from 0 to 1 (not a percentage).

Koppsa-specific data (contrast targets, pins, notices) goes under `$extensions` with the key `app.koppsa`, so other tools ignore it safely.

Option: "Legacy hex values" writes `"$value": "#b4532a"` instead of the object, for older tools.

The 2025.10 spec also defines a resolver format for modes. Koppsa writes separate light and dark files in v1; a resolver file is added once the resolver format has been tested against at least one real consuming tool.

### 8.4 Markdown spec for AI tools

File: `colors.md`. Written for coding agents and people alike: plain rules first, then exact values. Generated from the token system, including contrast results.

```markdown
# Colour system: Roasted dusk

Generated by Koppsa 1.0 on 2026-12-20. Do not edit by hand; regenerate in Koppsa.

## Rules

1. Use semantic tokens in all components. Use primitives only to define new semantic tokens.
2. Text on page and surfaces: fg, fg-secondary or fg-muted only.
3. Text on accent fills: fg-on-accent only.
4. Accent is for primary actions, links (fg-accent) and the focus ring. Never use it for large backgrounds.
5. Never invent new colour values. If a needed colour is missing, use the nearest ramp step and say so in a code comment.
6. Dark mode switches with the data-theme="dark" attribute or the system setting. Never hard-code dark colours.

## Semantic tokens

| Token | CSS variable | Light | Dark | Contrast (light / dark) |
|---|---|---|---|---|
| bg | --color-bg | neutral.50 | neutral.950 | |
| text.primary | --color-text-primary | neutral.950 | neutral.50 | 12.17 on surface.strong / 8.95 on surface.strong |
| text.muted | --color-text-muted | neutral.700 | neutral.400 | 5.57 on surface / 6.12 on surface |
| accent | --color-accent | rust.600 | rust.400 | 4.24 on surface / 5.78 on surface |

## Primitives

### rust

| Step | OKLCH | Hex |
|---|---|---|
| 50 | oklch(97.50% 0.0122 41.94) | #fff4f0 |
| 600 | oklch(55.74% 0.1375 41.94) | #b4532a |

## Notices

- border.strong moved from N 500 to N 600 in light to reach 3.0:1
- text.muted moved from N 600 to N 700 in light to reach 4.5:1
- text.muted now shares N 700 with text.secondary
- focus.ring moved from A 500 to A 600 in light to reach 3.0:1
- focus.ring now shares A 600 with accent
```

The real file lists every token and every step; the example is shortened. The contrast column gives each mode's worst ratio and the token it is measured against (5.1). The notices are the system's notices, verbatim and in order; the section is left out when there are none.

Rule 4 changes automatically when accent fails 4.5 against bg in either mode: it then adds "Never use accent as a text colour on bg; use fg-accent." Rule 6 follows the CSS dark-mode switch: both as above, attribute "Dark mode switches with the data-theme="dark" attribute. Never hard-code dark colours.", system "Dark mode follows the system setting. Never hard-code dark colours."

## 9. Export presets and exporting again

- A **preset** stores: formats, destination folder, options per format.
- Presets are saved with the palette, so each project remembers where its tokens go.
- **Export again** (`⌘⇧E`) reruns the last preset.
- **Overwrite safety:** Koppsa only overwrites a file whose first line is its own header and whose content still matches what Koppsa last wrote (stored hash). If the file was edited by hand since, Koppsa asks before overwriting. Files without the header are never overwritten without asking.
- Files are written atomically (temporary file, then rename), so a project never sees a half-written token file.

## 10. Import

Into Your library (doc 01, 10):

| Source | What is read |
|---|---|
| CSS | Every custom property whose value is a colour (hex, rgb, hsl, oklch, color()) |
| DTCG JSON | Every token of `$type` color, aliases resolved |
| ASE | Later |

Imported colours become a palette. When names follow `<name>-<step>` with the 11 standard steps, they are recognised as a ramp, and the step closest in lightness to that ramp's midpoint becomes the palette tone.

## 11. Later formats (outline only)

| Format | Shape |
|---|---|
| SwiftUI | `extension Color` with static members per semantic token, using asset catalog colours for light and dark |
| Asset catalog | One `.colorset` per semantic token with light and dark appearances, P3 where needed |
| Figma variables | JSON for Figma's variable import: one collection for primitives, one for semantic with Light and Dark modes |
| Adobe ASE | Swatches grouped by ramp |
| Status tokens | success, warning, danger, info, each with fg, bg, border and solid, built from doc 02, 12 |
| Component tokens | User-defined layer pointing to semantic tokens |

Each gets its own spec section before it is built.

## 12. Data model

IDs are stable strings, not UUIDs: palette ramps are `ramp-1`, `ramp-2` and so on in creation order, the neutral ramp is `neutral`, default semantic tokens use their default name as ID (`text.primary`) and added tokens are `custom-1`, `custom-2` and so on. IDs never change on rename. Step indexes run 0...10 (50 to 950).

```swift
struct TokenSystem {
    var ramps: [Ramp]                // palette ramps in tone order, then neutral
    var semantic: [SemanticToken]
    var notices: [Notice]            // e.g. "accent sits on the neutral ramp"
    private(set) var nextRampNumber: Int  // N of the next new "ramp-N"; never reused (4.2)
}

struct Ramp {
    let id: String                   // "ramp-1", "neutral"
    var name: String                 // "rust"
    var userNamed: Bool              // renamed by the designer; kept by rebuilds (4.2)
    let kind: RampKind               // .palette, .neutral
    var anchors: [Int: Tone]         // step index to exact tone
    var overrides: [Int: OKLCH]      // hand-edited steps (doc 02, 11.5); win over computed steps
    var steps: [OKLCH]               // 11, computed
    let base: RampBase               // .anchor(step:) or .neutral(hue:peakChroma:) (doc 02, 11.6)
    var settings: RampSettings       // steps, names, chroma in the lights, warm the darks (3.3, screen 66)
    var anchorToneIDs: [UUID]        // palette tone IDs of the anchors, base anchor first (from anchors)
}

struct RampSettings {
    var steps: RampSteps             // .nine, .eleven (default), .thirteen
    var names: StepNames             // .hundreds (default, the engine's names for the count) or .ordinal (1 to N)
    var chromaInLights: Double       // 0...1, default 0 (doc 02, 11.8)
    var warmDarks: Double            // 0 or 0.3, default 0 (doc 02, 11.8)
}

struct StepRef {
    var rampID: String
    var step: Int                    // 0..<the ramp's step count, lightest first
}

enum Mode { case light, dark }

struct SemanticToken {
    let id: String                   // "text.primary", "custom-1"
    var name: String                 // "text.primary"
    var light: StepRef
    var dark: StepRef
    var target: Double?              // WCAG ratio
    var measuredAgainst: [String]    // token IDs
    var pinned: Bool
    var userSetLight: Bool           // the designer chose the light ref; kept by rebuilds (4.2)
    var userSetDark: Bool
}

struct Notice {
    let kind: Kind                   // .accentOnNeutral, .sharedStep, .fails, .moved,
                                     // .rampRenamed, .overrideDropped, .tokenReset, .stepsChanged
    let message: String
}
```

Export presets (section 9) are saved with the palette, next to the token system, not inside it.

The token system belongs to a palette version in history (doc 02, 14), so going back in history also restores its tokens.

## 13. Tests

| Test | Expected |
|---|---|
| Ramp for `#B4532A` | Exactly the 11 values in 3.4 (hex exact, OKLCH within display precision) |
| Neutral ramp, hue 50°, peak 0.0115 | Exactly the 11 values in 3.4 |
| Enforcement on the example palette | Exactly the outcomes in 5.1, light and dark |
| Rename a ramp | All semantic tokens still resolve; exports use the new name |
| Reserved ramp name | Rejected with a message |
| CSS export | Byte-identical to the golden file for the example palette |
| Tailwind export | Byte-identical to its golden file |
| DTCG export | Valid against the 2025.10 schema; aliases resolve; byte-identical to golden |
| Markdown export | Byte-identical to golden; notices section lists the text.muted move |
| Export again after a hand edit | Asks before overwriting |
| Import of the CSS export | Recovers the same ramps (hex exact) |
| Full token build | Under 10 ms (doc 02, 15) |
