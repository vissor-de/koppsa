# Koppsa 01: Product Concept

Concept v0.3, Vissor, free and open source, native macOS.

## 1. The idea in one line

The place a designer opens first whenever they think about colour: start from a topic, a library, a reference image or a single colour, iterate tone by tone with real perceptual control, see it applied to type and layouts right away, and leave with a production token system.

## 2. Who it's for

- Brand, identity and product designers who already have an eye and need a tool that keeps up with it.
- Design engineers who need the tokens to be correct, not just pretty.

Not for: someone who wants a random "pretty palette" button. Coolors already serves that.

## 3. Why it should exist

The pieces are all out there, but scattered:

- Web generators (Coolors, Khroma, Huemint): extraction plus lock and shuffle, but random rolls, sRGB thinking, no system output.
- Native token tools (Pinwheel, Palette: Color & Brand Studio, Dabbit): strong on ramps, contrast and export, weak on the creative iteration part.
- Figma plugins: tied to Figma, cramped UI.

Nobody joins **catching a mood**, **iterating like a designer thinks** and **shipping a token system** in one calm, colour-accurate instrument. That join is the product.

## 4. Core principle: a palette is relationships, not swatches

Every operation works in OKLCH (perceptual lightness, chroma, hue), so "same brightness, different hue" really looks equally bright.

Each tone carries:

| Field | Meaning |
|---|---|
| `L`, `C`, `H` | Perceptual lightness, chroma, hue |
| `weight` | How much of the source it covers (proportion) |
| `salience` | How much it draws the eye (small but vivid accents score high) |
| `role` | Background, surface, text, accent, muted, or unassigned |
| `locked` | Protected from shuffles and dials |
| `origin` | The image regions it came from |

The palette as a whole carries its **mood signature**: lightness range, average chroma, temperature, hue spread. That signature is what "keep the mood" protects.

```mermaid
flowchart LR
    S1[Topic] --> B[Iterate]
    S2[Library] --> B
    S3[Image] --> B
    S4[Seed colour] --> B
    S5[Harmony from scratch] --> B
    B --> C[Apply]
    C --> B
    C --> D[Systemize]
    D --> E[Export]
    B --> F[Your library]
    D --> F
```

## 5. Start (five doors, one palette)

The start screen answers "where do I begin with colour?". Every door produces the same thing: a palette with full tone data, ready for Iterate. You can also mix doors, for example start from a topic, then pull one tone from an image.

### 5.1 From a topic

Type what the work is about: `specialty coffee roaster, calm, autumn`, `fintech for teenagers`, `Nordic dental clinic`.

The app returns a set of palette proposals (say 8), not one, laid out as a grid you can scan in a second. Each proposal is labelled with the direction it takes, for example "earthy and quiet", "roasted contrast", "unexpected sage".

**How it works offline:**

- A **mood vocabulary**: a few hundred words (calm, loud, premium, playful, clinical, warm, nostalgic, Nordic, roasted, botanical...) each mapped to ranges of lightness, chroma, temperature and hue spread. Words combine, so `calm + autumn + premium` narrows to a clear target.
- The **built-in library** (5.2) is tagged with the same vocabulary, so a topic also pulls matching curated palettes.
- Free text is parsed into vocabulary words by Apple's on-device model where available (macOS 26 and later), and by keyword matching on macOS 14 and 15. No cloud, no account.

**Category lens:** for industry topics, the app shows what the category usually looks like (finance leans blue, organic leans green) and lets you choose:

- *Fit in:* proposals that read as the category
- *Stand out:* proposals that keep the mood but leave the category's usual hues

This is the question a senior designer asks anyway; the app makes it a switch.

### 5.2 From the library

A built-in, curated library you can browse, filter and shuffle from.

- **Collections:** by mood, by season, by material (stone, linen, oxidised metal, paper), by era and movement (Bauhaus, Swiss modern, 70s print, Memphis), by place (Mediterranean light, Nordic winter, desert dusk).
- **Filters:** number of tones, light or dark base, muted or vivid, warm or cool, contrast level.
- **Shuffle from library:** one key gives a new proposal from the current filter or collection, not from random noise.
- Any library palette opens straight into Iterate; the original stays untouched.

**Where the library comes from:**

- Curated by Visar. This is the real moat: a library with a senior eye behind it, not scraped community palettes.
- Historical sources only where the licence is clearly free (each source checked before it goes in).
- Community contributions later, through the GitHub repo, reviewed before merging.

### 5.3 From an image

**Inputs:** drag an image, paste from clipboard, pick from screen (loupe sampler), or type values.

**Extraction that sees like a designer:**

- Clustering in OKLab, not RGB k-means, so perceptually close pixels group correctly.
- Two rankings combined: coverage (how much of the image) and salience (how much it pops). This keeps the 2% rust accent a senior eye catches immediately, which naive extractors drop.
- Default 5 to 7 tones; a slider adds or removes tones live and the palette re-forms without jumping.

**Image and palette are linked:**

- Hover a tone: its regions light up on the image, the rest dims.
- Hover the image: the nearest tone pulses.
- Drag a tone's pin across the image to re-sample it from another spot.
- Proportion bar under the palette shows each tone's real weight in the source.

### 5.4 From a seed colour

You already have one colour (a client's existing brand colour, a material sample). Enter or pick it, and the app builds proposals around it: analogous, complementary, a muted companion set, a high-contrast set. The seed stays locked.

### 5.5 Harmony from scratch

For when there is nothing yet. A hue wheel with harmony structures (analogous, complementary, split, triad, tetrad) that you rotate and stretch directly, with lightness and chroma set by a chosen mood word. Good for exploring structure before taste.

## 6. Iterate (the heart of the app)

### Per tone

- **Lock / unlock.**
- **Alternatives strip** instead of a blind dice roll. Select a tone and a row of candidates opens under it, each varying along one axis:
  - same lightness and chroma, other hues
  - warmer / cooler
  - more muted / more vivid
  - lighter / darker
  Scroll the strip to explore, click to swap, Esc to return. Each candidate shows how it sits next to its neighbours, not alone.
- **Shuffle this tone** (one key) for when you want luck instead of control, still constrained to the palette's mood signature.
- **Split:** one tone becomes two siblings (lighter and darker, or a hue step apart).
- **Merge:** two close tones become one.
- **Fine edit:** OKLCH sliders with the sRGB and Display P3 gamut edge drawn on each slider track, so you see where the colour clips before it does.

### Whole palette

- **Shuffle unlocked tones** with a mode:
  - *Keep mood:* same lightness and chroma distribution, new hues
  - *Keep family:* same hues, new lightness and chroma
  - *Topic:* new tones that still fit the topic you started from (or one you type now)
  - *Library:* replace unlocked tones with tones from close library palettes
  - *Free*
- **Ask the library** for one tone: select a tone and see how curated palettes with a similar mood solve that slot.
- **Mood dials,** non-destructive and stackable: temperature, chroma (muted to vivid), contrast (compress or expand the lightness range), hue rotate, fade (sun-bleached, printed-on-paper feel). Locked tones ignore dials.
- **Remove a tone:** proportions rebalance.
- **"What's missing":** suggests the gap in the set, for example a dark anchor, a usable neutral, or an accent that holds contrast against the main background.
- **Reorder** by drag; sort by lightness, hue or weight.

### History

- Unlimited undo.
- Visual timeline of palette states, click to jump back.
- **Branch** any state into a variant; compare up to four variants side by side.

## 7. Apply (see it before you trust it)

The palette drives live previews. Roles are assigned automatically (lightest large tone to background, strongest contrast to text, most salient to accent) and you override by dragging a swatch onto a role.

**Preview canvases:**

- Editorial poster
- Landing page hero
- App screen (sidebar, cards, table, buttons)
- Business card and letterhead
- Packaging front
- Data chart (categorical and sequential)

**Type in the preview:** you choose the heading and body fonts from fonts installed on your Mac. The type specimen shows each text and background pair at display, body and caption sizes, with a contrast pass mark on every pair.

**Role shuffle:** same palette, six different role mappings in a grid. Often the palette is right and the distribution is wrong; this shows it in one glance.

**Proportion control:** set the 60 / 30 / 10 style balance per preview, because the same tones read completely differently at different weights.

## 8. Systemize (from palette to tokens)

**Ramps:**

- 11 steps (50 to 950) per tone, generated in OKLCH.
- Chroma tapers at the very light and very dark ends so steps don't clip or turn muddy.
- Each step is editable; the ramp curve is shown and can be bent.

**Neutrals:** a grey ramp tinted slightly toward the palette's temperature, so neutrals belong to the brand instead of being dead grey.

**Semantic colours:** success, warning, danger and info, shifted toward the palette's hue and chroma so they feel like part of the family, not stock traffic lights.

**Modes:** light and dark generated together; dark mode is rebuilt from the ramps, not inverted.

**Contrast matrix:** every foreground against every background, scored in WCAG 2 and APCA, with failures marked and a one-click "nearest passing step" fix.

**Token layers:**

1. Primitives: `color.rust.500`
2. Semantic: `color.text.primary`, `color.surface.raised`
3. Component (optional): `button.primary.bg`

Rename any layer; references stay intact.

## 9. Export

- CSS custom properties (OKLCH with hex fallback)
- Tailwind v4 `@theme`
- W3C Design Tokens (DTCG) JSON
- Style Dictionary
- SwiftUI and asset catalog
- Figma variables (JSON import)
- Adobe ASE swatches
- **Markdown spec for AI tools:** a `colors.md` describing the system in plain words plus exact values and usage rules ("accent only for primary actions, never body text"). Drop it into a repo and Claude Code or any other tool uses the system correctly instead of guessing hex codes.

Exports can be set up once and rerun with one shortcut.

## 10. Your library

Separate from the built-in library (5.2): this is the designer's own work.

- All palettes saved locally, each with its origin (topic text, library palette, image thumbnail or seed).
- Search by colour (pick a colour, see every palette that contains something close).
- Tags and collections.
- Import from ASE, DTCG JSON, CSS.

## 11. What makes it feel like a professional instrument

- **Colour-accurate:** colour-managed swatches, Display P3 aware, gamut warnings.
- **Scopes panel:** a hue wheel plotting every tone as a point (chroma as distance from centre) and a lightness strip showing the palette's value structure, the way grading software shows image scopes. You read the palette's structure at a glance.
- **Keyboard first:** every action has a shortcut; one-key shuffle, lock, split, compare.
- **Big swatches, little chrome:** the colour is the interface.
- **Fully offline,** no account, no telemetry.

## 12. Scope

### v1

- Start: all five doors (topic, library, image, seed colour, harmony)
- Topic: mood vocabulary with keyword matching; category lens (fit in / stand out)
- Built-in library: first curated set, tagged with the mood vocabulary
- Iterate: lock, alternatives strip, constrained shuffle (including topic and library modes), mood dials, history and branches
- Apply: 3 previews (poster, landing hero, app screen) plus type specimen with your fonts
- Systemize: ramps, tinted neutrals, light and dark, contrast matrix
- Export: CSS, Tailwind v4, DTCG JSON, Markdown spec
- Library (local, basic search)

### Later

- More preview canvases, including your own uploaded layouts
- Semantic colours and component token layer
- Figma, SwiftUI, ASE exports and rerunnable export presets
- Scopes panel
- On-device natural-language topics and adjustments ("warmer, less candy") using Apple's local models
- Community library contributions through GitHub

## 13. Tech notes

- SwiftUI app; image analysis on the CPU with Accelerate (doc 08, 6.2).
- Own small colour-math module in Swift (OKLab and OKLCH conversion, gamut mapping, WCAG and APCA), unit-tested against reference values.
- Palettes stored as JSON files in a local library folder, so they are readable and portable.
- Built-in library and mood vocabulary ship as versioned JSON inside the repo, so updates are plain pull requests and reviewable.
- GPL-3.0-or-later licence for the app, CC BY 4.0 for the library, Vissor.
- The app's own brand, name and UI tokens come from Visar.

## 14. Decisions

| Topic | Decision |
|---|---|
| Minimum macOS | macOS 14 Sonoma or later. The on-device language model is used only where the system has it (macOS 26); everything else works the same on 14 and up. |
| Distribution | Direct download (signed and notarized). No App Store for now. |
| Built-in library size | System first, then fill. Target 250 to 500 palettes. |
| Collections | Not picked by hand. Collections are facets of one tag system (section 15), so any palette lives in several at once. Curation order follows what the topic door needs first: mood and industry, then season, material, era and place. |
| Planning depth | Full planning and complete screen design before any code. No improvising during the build. |
| Previews for v1 | Open, settled during the screen design phase. |

## 15. Planning sequence

Each document is finished and reviewed before the next starts. Design comes after the engine and library documents, because the screens depend on what the system can do.

1. **Product concept** (this document)
2. **Colour engine spec:** colour spaces, extraction algorithm, salience scoring, alternatives strip, shuffle modes, mood dials, ramp generation, gamut mapping, contrast (WCAG 2 and APCA), with formulas and reference test values
3. **Mood vocabulary and topic engine:** the word list, each word's ranges, how words combine, category lens data (what each industry usually looks like), how proposals are generated and labelled
4. **Library system:** palette file schema, tag facets, collection logic, curation workflow and tooling for Visar, quality rules for what gets in
5. **Token system and export spec:** token layers, naming, light and dark generation, every export format with exact output examples, the Markdown spec for AI tools
6. **Information architecture and flows:** every screen, panel and state, keyboard map, Mermaid flows for each door and for Iterate, Apply, Systemize
7. **Screen design (canvas):** complete UI design of every screen and state, on Visar's brand and tokens
8. **Technical architecture:** module structure, data model, persistence, performance budget, test strategy, signing and notarization, update mechanism
9. **Build plan:** ordered, small Claude Code prompts, each with a clear done state
