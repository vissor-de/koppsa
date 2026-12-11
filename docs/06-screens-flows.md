# Koppsa 06: Screens, Flows and Keyboard

Koppsa, Vissor. Spec v0.1.
Depends on: 01 to 05.
Feeds: 07 Screen design, 08 Architecture, 09 Build plan.

This document maps every screen, panel and state of Koppsa, the flows between them, and the full keyboard map. It defines structure and behaviour only. Visual design (layout proportions, type, colour, icons drawn) is done in doc 07 on Visar's brand and tokens.

## 1. App model

- **Windows:** each window works on one palette. `⌘N` opens a new window on the Start screen. Several windows can be open side by side for comparison.
- **No save dialogs:** every palette autosaves to Your library from its first edit. Closing a window never loses work.
- **Stages:** a palette moves through four stages, always reachable from the toolbar: **Iterate, Apply, Systemize, Export**. Stages are views of the same palette, not steps that lock anything.
- **Undo everywhere:** every change to a palette, its roles, ramps or tokens is undoable (`⌘Z`, `⇧⌘Z`) and recorded in history (doc 02, 14).
- **Offline:** nothing in the app needs a network connection.

## 2. Window anatomy

```
+--------------------------------------------------------------+
| Toolbar: sidebar toggle | palette name | stage switcher |    |
|          undo/redo | history | command | inspector toggle   |
+-----------+----------------------------------+---------------+
| Sidebar   | Main area                        | Inspector     |
|           |                                  | (contextual)  |
| Start     |                                  |               |
| Library   |                                  |               |
| Your      |                                  |               |
| library   |                                  |               |
| Recent    |                                  |               |
+-----------+----------------------------------+---------------+
```

| Region | Content | Behaviour |
|---|---|---|
| Toolbar | Sidebar toggle, palette name (click to rename), stage switcher (Iterate, Apply, Systemize, Export), undo and redo, history, command palette, inspector toggle | Always visible. Stage switcher hidden on Start and library screens, where no palette is open |
| Sidebar | Start, Library (with facet groups), Your library, Recent palettes (last 8) | Collapsible. Stays fixed while the main area scrolls |
| Main area | The current screen | The whole main area scrolls as one when content is taller than the window; no inner boxes that clip content |
| Inspector | Details and controls for the current selection (listed per screen in section 4) | Collapsible. Stays fixed while the main area scrolls |

Minimum window size: 1200 x 760 points. The inspector is always a 320 px column (doc 07).

## 3. Navigation

```mermaid
flowchart TB
    Start[Start] --> Topic[Topic door]
    Start --> Lib[Library]
    Start --> Image[Image door]
    Start --> Seed[Seed door]
    Start --> Harmony[Harmony door]
    Start --> Recent[Recent palette]
    Topic --> Iterate
    Lib --> Iterate
    Image --> Iterate
    Seed --> Iterate
    Harmony --> Iterate
    Recent --> Iterate
    YourLib[Your library] --> Iterate
    Iterate <--> Apply
    Apply <--> Systemize
    Systemize <--> Export
    Iterate <--> Systemize
    Iterate <--> Export
```

Any door can also be entered from inside Iterate to pull in one more tone (section 4.6, "Add tone from").

## 4. Screens

Each screen lists its parts, its states, and what the inspector shows.

### 4.1 Start

The answer to "where do I begin with colour?".

**Parts:**
- Five doors as large entries, each with one line saying what it does: Topic, Library, Image, Seed colour, Harmony.
- A topic field directly on Start, so typing a topic needs no extra click. Pressing Return goes to the Topic door with results.
- Drop target: dropping an image anywhere on Start goes to the Image door.
- Starting points: the editorial collection (doc 04, 5.2).
- Recent palettes from Your library.

**States:**

| State | What shows |
|---|---|
| First launch | Doors and Starting points; no Recent row. One short line under the topic field with an example topic |
| Normal | All parts |
| Image dragged over the window | The whole main area shows a drop highlight with "Drop to extract colours" |

### 4.2 Topic door

**Parts:**
- Topic field with the parsed words shown inline: matched words marked, ignored words greyed (doc 03, 6).
- Proposal grid: 8 proposals, each with its tones, label (doc 03, 10) and a "stands out" tag where it applies.
- Category lens bar, only when an industry matched: the category summary in words, small swatches of the usual hues, and a three-way switch Fit in, Mixed, Stand out (doc 03, 8.3).
- Actions on each proposal: Open (to Iterate), Make a wallpaper, More like this, Explain.
- New set (new seed, same text).

**States:**

| State | What shows |
|---|---|
| Parsing (macOS 26 model path) | Field stays editable; a quiet progress indicator in the field. Grid keeps the previous results until new ones arrive |
| Results | Grid of 8 |
| Partly understood | Results, plus greyed words in the field; hovering a greyed word shows "Not in the vocabulary, ignored" |
| Nothing understood | No grid. Message: "None of these words are in the vocabulary yet. Try a mood, a season, a material or a kind of business." Under it, 6 example words that can be clicked |
| Conflict | Results, plus a one-line notice above the grid, for example "calm and loud pull against each other; leaning calm" |

**Inspector:** Explain panel for the selected proposal (doc 03, 11).

### 4.3 Library

**Parts:**
- Sidebar shows the library's collection groups: Starting points, then Mood, Season, Material, Place, Era, Light, Audience, Industry, each expandable to its collections.
- Filter bar: Tones, Base, Intensity, Temperature, Contrast, UI ready (doc 04, 6.1).
- Search field: words, a colour value, or the loupe (doc 04, 7.2).
- Grid of palettes with name and tones.
- Shuffle from library (`Space` when the grid has focus): highlights and opens the next palette from the shuffle bag (doc 04, 7.3).

**States:**

| State | What shows |
|---|---|
| Collection | Collection title, count, grid |
| Search results | Query, count, grid ranked as in doc 04, 7.2 |
| No results | "No palettes match. Remove a filter or try a nearby colour." with a button that clears filters |

**Inspector:** selected palette: large swatches, tags, name, default role preview (small), "Open in Iterate", "Make a wallpaper", "Similar palettes".

### 4.4 Image door

**Parts:**
- Drop zone (when empty) that also accepts paste and a file picker.
- Image view with the palette pins placed on the image.
- Palette strip under the image with a proportion bar (doc 01, 5.3).
- Tone count slider, 2 to 12.
- "Open in Iterate", then "Make a wallpaper".

**Behaviour:** hover a tone, its regions light up and the rest dims; hover the image, the nearest tone pulses; drag a pin to re-sample (doc 02, 4.8).

**States:**

| State | What shows |
|---|---|
| Empty | Drop zone: "Drop an image, paste one, or choose a file" |
| Extracting | Image shown at once; palette strip shows a quiet loading state (extraction is under 120 ms, so this is rarely seen) |
| Result | Image, pins, palette, slider |
| No colours found | The photo gave no tones: "No colours found" in place of the tone cards, with one line saying why ("The image is fully transparent." or "Everything is near white. Turn off Ignore near white to include it."). Open in Iterate and Make a wallpaper are off. A new tone count, turning off Ignore near white or another image updates it at once. |
| Unsupported file | "This file isn't an image Koppsa can read. Try PNG, JPEG, HEIC, TIFF, WebP or PDF (first page)." |
| Image too small | Below 32 px on the short side: "This image is too small to read colours from reliably." |

**Inspector:** selected tone: values, coverage, salience, lock.

### 4.5 Seed door and Harmony door

**Seed door parts:** colour input that accepts hex, `rgb()`, `hsl()`, `oklch()`, a pasted colour, or the loupe; the four proposals (doc 02, 8.1) side by side; "Open in Iterate" and "Make a wallpaper" on each.

**Harmony door parts:** hue wheel with the structure's handles; structure picker (analogous, complementary, split complementary, triad, square, rectangle); stretch control; one mood word field that sets lightness and chroma (doc 02, 8.2); live palette strip; "Open in Iterate", then "Make a wallpaper".

**States:** invalid colour input shows "Not a colour Koppsa can read" under the field and keeps the last valid proposals.

### 4.6 Iterate

The heart of the app.

**Parts:**
- **Palette strip:** large swatches in order, each showing its name or value on hover and a lock state. Click selects; `⌘` click adds to the selection (for merge).
- **Alternatives strip:** opens under the selected tone with four rows: Hue, Temperature, Chroma, Lightness (doc 02, 7.1). Each candidate is shown next to the tone's real neighbours, so the swap is judged in context.
- **Palette actions:** Shuffle (with mode menu: Keep mood, Keep family, Topic, Library, Free), What's missing, Sort (lightness, hue, weight), Add tone from (Topic, Library, Image, Seed, Picker).
- **Mood dials:** Hue rotate, Temperature, Chroma, Contrast, Fade (doc 02, 7.4), with a reset per dial and one reset for all.
- **History:** a timeline of states, opened from the toolbar (`⌘Y`). Branch any state. Compare up to four branches side by side.

**States:**

| State | What shows |
|---|---|
| No selection | Palette strip, palette actions, dials |
| One tone selected | Alternatives strip open; tone in the inspector |
| Two tones selected | Merge available; alternatives strip closed |
| Shuffle found nothing | One-line notice: "No tone fits these limits. Unlock a tone or loosen the mood." (doc 02, 7.2 `noCandidate`) |
| What's missing open | Suggested tones in a row with the reason for each; click adds |
| Compare | Up to four palettes stacked, each with its own name and a "Continue with this" action |

**Inspector (tone selected):** OKLCH sliders with the gamut edge drawn on each track; values in OKLCH, hex, P3; gamut flag (doc 02, 5.4); lock; split (by lightness, by hue); remove; copy in any format.

**Inspector (no selection):** palette name with Rename and "Make a wallpaper" beside it (also Palette > Make a wallpaper in the menu bar), origin (topic text, image, library palette, seed), mood signature in words and numbers, tags (for Your library).

### 4.7 Apply

**Parts:**
- **Preview canvas:** one preview at a time, picked from a row of preview thumbnails. Candidate previews: editorial poster, landing page hero, app screen, business card and letterhead, packaging front, data chart. Which three ship in v1 is settled in doc 07.
- **Role bar:** the five roles (background, surface, text, accent, muted) with the tone assigned to each. Drag a swatch onto a role to change it. Reset roles.
- **Role shuffle:** shows six alternative role mappings as small previews in a grid (doc 02, 10.2); click one to apply.
- **Proportion control:** a single bar that sets the balance between background, surface and accent area in the preview.
- **Type:** heading font and body font pickers using the fonts installed on the Mac. The previews use them immediately.
- **Contrast marks:** every text element in the preview shows its pass or fail on hover.

**States:**

| State | What shows |
|---|---|
| Synthesised role | A role filled by a synthesised tone (doc 02, 10.1) shows a small marker: "Added for contrast" |
| Low-contrast accent | Marker on the accent role: "Accent is below 3:1 on the background" |

**Inspector:** type specimen (doc 01, 7): every text and background pair at display, body and caption sizes with its contrast.

### 4.8 Systemize

**Parts:**
- **Ramps table:** one row per ramp, 11 steps each. Anchors marked. Click a step to edit it in the inspector. Rename a ramp inline.
- **Ramp curve:** for the selected ramp, lightness and chroma curves across the steps; drag a point to edit (doc 02, 11.5).
- **Semantic tokens:** a table with Light and Dark columns, each cell showing the ramp step it points to. Click a cell to re-point; pin toggle per token.
- **Contrast matrix:** per mode (doc 05, 6), failing cells offer the nearest passing step.
- **Notices:** list of enforcement notices (doc 05, 5).
- **Mode preview:** a switch that shows the app screen preview from Apply in light or dark, using the semantic tokens.

**States:**

| State | What shows |
|---|---|
| All passing | Notices list says "All contrast targets met." |
| Failures | Count in the stage switcher badge; failures listed first in notices |
| Reserved or invalid name | Inline message under the name field (doc 05, 3.2) |

**Inspector:** selected step or token: values, contrast against its "measured against" list, which tokens point to it.

### 4.9 Export

**Parts:**
- **Formats:** CSS, Tailwind v4, Design Tokens JSON, colors.md (v1), each with a checkbox.
- **Options** for each checked format (doc 05, 8).
- **Code preview:** the exact file content for the selected format, read-only, with copy.
- **Destination:** folder chooser. Files are named as in doc 05.
- **Export** button; after the first export, **Export again** (`⇧⌘E`) from anywhere.
- **Presets:** save the current setup under a name; presets are stored with the palette.

**States:**

| State | What shows |
|---|---|
| Nothing selected | Export disabled: "Choose at least one format." |
| Hand-edited file found | Dialog: "koppsa-tokens.css was changed since Koppsa last wrote it. Overwrite, or save the new version next to it?" |
| Done | Quiet confirmation with "Show in Finder" |

### 4.10 Your library

**Parts:** grid of the designer's palettes, newest first; search (words, colour, similar); tags and user collections; sort (recent, name, lightness); import (CSS, Design Tokens JSON) (doc 05, 10).

**Inspector:** selected palette: name, palette strip, tags, then "Open in Iterate" (as a double-click) and "Make a wallpaper", in the same row and layout as the Library inspector's actions. Shown for one selected palette only.

**Delete:** moves the palette to Recently deleted (kept 30 days, restorable). No confirmation dialog, because it is recoverable.

**States:** empty: "Palettes you make are saved here automatically."

### 4.11 Settings

| Section | Settings |
|---|---|
| General | Default tone count, copy format (hex, OKLCH, P3), show P3 colours on P3 displays |
| Contrast | APCA alongside WCAG (only shown if APCA ships, doc 02, 9.2) |
| Export | Default formats, default dark mode switch |
| Library | Library version (read-only) |

Curator mode has no visible setting (doc 04, 10.1).

### 4.12 Curator mode (hidden)

Only when enabled. Adds a "Curate" group to the sidebar with:

- **Intake queue:** drafts from dropped image folders or sent from any door.
- **Palette editor:** Iterate and Apply tools plus the tag panel with suggestions, name, source fields, accent marker and the live quality checklist (doc 04, 8).
- **Dashboard:** coverage and calibration (doc 04, 9).
- **Collections editor:** editorial collections (doc 04, 5.2).

### 4.13 Command palette

`⌘K` opens a search over every action in the app, every library collection and the palettes in Your library. Typing a colour value offers "Use as seed", "Find in library", "Add as tone". Typing a topic offers "Search topic".

### 4.14 Wallpapers

A place of its own in the sidebar, under Your library (`⌥⌘W`). Not a stage: the stage switcher keeps Iterate, Apply, Systemize and Export. Full specification in doc 10.

**Parts:** Wallpapers home (saved wallpapers grid, New wallpaper, empty state), the editor (header with name and "From <palette>" menu, live preview with handles, stops bar for sequence forms, form strip with eleven forms, Shuffle, Shuffle tones, Set as desktop, Export), inspector (Selection, Composition, Tones, Finish with Grain, Output).

**States:**

| State | What shows |
|---|---|
| No wallpapers | Three starting cards (doc 10, 2) |
| Editing, nothing selected | Handles on hover, inspector without the Selection card |
| Element selected | Handles, label chip on the preview, Selection card |
| Tone picker open | Popover with palette tones, mix, adjust (doc 10, 3.2) |
| Output menu open | Displays, common sizes from 8K to iPhone, custom |
| Set as desktop done | Toast with the displays and sizes, Show in Finder |
| Describe it | Field in the header; words marked or greyed; after Return, one line saying what changed (doc 10, 5.6) |

## 5. Main flows

### 5.1 From a topic to tokens

```mermaid
flowchart LR
    A[Type topic on Start] --> B[Topic door: 8 proposals]
    B --> C{Category matched?}
    C -- yes --> D[Choose Fit in, Mixed, Stand out]
    C -- no --> E[Pick a proposal]
    D --> E
    E --> F[Iterate: lock, alternatives, dials]
    F --> G[Apply: roles, type, previews]
    G --> F
    G --> H[Systemize: ramps, tokens, contrast]
    H --> I[Export]
```

### 5.2 From an image

```mermaid
flowchart LR
    A[Drop image anywhere] --> B[Image door: extracted tones]
    B --> C[Adjust count, drag pins]
    C --> D[Open in Iterate]
    D --> E[Iterate loop]
```

### 5.3 The Iterate loop

```mermaid
flowchart TB
    S[Select tone] --> A[Alternatives strip]
    A --> P[Pick candidate]
    P --> S
    S --> L[Lock]
    L --> SH[Shuffle unlocked]
    SH --> S
    D[Mood dials] --> S
    W[What's missing] --> AD[Add suggested tone]
    AD --> S
    S --> B[Branch]
    B --> C[Compare up to 4]
    C --> K[Continue with one]
```

### 5.4 Curation

```mermaid
flowchart LR
    A[Drop folder of references] --> B[Intake queue]
    B --> C[Editor: tags suggested]
    C --> D{Checklist green?}
    D -- yes --> E[Accept: file written to repo]
    D -- no --> C
    E --> F[Next in queue]
    F --> C
    E --> G[Dashboard: gaps and calibration]
```

## 6. Keyboard map

Single-key shortcuts work only when no text field has focus. Everything else follows macOS conventions.

### 6.1 Global

| Keys | Action |
|---|---|
| `⌘N` | New window (Start) |
| `⌘K` | Command palette |
| `⌘1` `⌘2` `⌘3` `⌘4` | Iterate, Apply, Systemize, Export |
| `⌘0` | Start |
| `⌘L` | Library |
| `⌘O` | Your library |
| `⌘F` | Search in the current library view |
| `⌘Z` / `⇧⌘Z` | Undo / Redo |
| `⌘Y` | History |
| `⇧⌘E` | Export again |
| `⌃⌘S` | Toggle sidebar |
| `⌥⌘0` | Toggle inspector |
| `⌘,` | Settings |

### 6.2 Iterate

| Keys | Action |
|---|---|
| `1` to `9` | Select tone 1 to 9 |
| `←` `→` | Select previous / next tone |
| `↑` `↓` | Move between alternatives rows |
| `⌥←` `⌥→` | Move along the current alternatives row |
| `Return` | Use the highlighted alternative |
| `Esc` | Close alternatives strip / clear selection |
| `Space` | Shuffle unlocked tones (current mode) |
| `S` | Shuffle the selected tone |
| `L` | Lock / unlock selected tone |
| `⇧L` | Unlock all |
| `D` | Split selected tone |
| `M` | Merge the two selected tones |
| `Delete` | Remove selected tone |
| `W` | What's missing |
| `I` | Pick a colour from the screen (loupe) into the selected tone |
| `B` | Branch from the current state |
| `C` | Compare branches |
| `⌘C` | Copy selected tone (format from Settings) |
| `⇧⌘C` | Copy the whole palette |
| `⌘V` | Paste a colour as a new tone |
| `R` | Reset the dial under the pointer |

### 6.3 Topic door

| Keys | Action |
|---|---|
| `Return` (in field) | Generate proposals |
| `1` to `8` | Select proposal |
| `Return` (proposal selected) | Open in Iterate |
| `R` | New set |
| `⇧R` | More like the selected proposal |
| `E` | Explain selected proposal |

### 6.4 Library and Your library

| Keys | Action |
|---|---|
| Arrow keys | Move through the grid |
| `Return` | Open in Iterate |
| `Space` | Shuffle from library |
| `⌘Delete` | Delete (Your library only, recoverable) |

### 6.5 Systemize

| Keys | Action |
|---|---|
| Arrow keys | Move through ramp steps |
| `P` | Pin / unpin selected token |
| `F` | Fix: nearest passing step for the selected failing cell |
| `T` | Toggle light / dark preview |

### 6.6 Curator mode

| Keys | Action |
|---|---|
| `Return` | Accept palette |
| `Delete` | Reject draft |
| `Tab` | Next tag suggestion |
| `Space` | Toggle selected tag suggestion |
| `↑` `↓` | Previous / next draft in the queue |

### 6.7 Wallpapers

| Keys | Action |
|---|---|
| `⌥⌘W` | Open Wallpapers |
| `⌘J` | Describe it |
| `⌘N` (on Wallpapers home) | New wallpaper |
| Space / `⇧Space` | Shuffle / Shuffle tones |
| `H` | Show or hide handles |
| Tab / `⇧Tab` | Next / previous element |
| Arrows (`⇧` for 10 pt) | Nudge the selection |
| Return | Open the tone picker |
| `1` to `9` | Assign a palette tone to the selection |
| `⌘]` / `⌘[` | Next / previous form |
| `⌘E` / `⇧⌘E` | Export / Export again |
| `⌘D` | Duplicate wallpaper |
| `⌫` | Remove the selected elements |

## 7. Interaction rules

1. **Drag and drop:** drag a swatch out of Koppsa and it drops as its colour value (format from Settings) into any text field or app. Drop an image anywhere to open the Image door. Drop a swatch onto a role in Apply to assign it.
2. **Copy:** any value shown anywhere can be copied with a click on it; a brief confirmation shows what was copied.
3. **No confirmation dialogs** for actions that can be undone or recovered. Dialogs only for overwriting a hand-edited export file.
4. **Live everything:** dials, sliders and alternatives update the palette, previews and tokens while dragging, within the performance budgets of doc 02, 15.
5. **Selection is kept** when switching stages, so the tone selected in Iterate is still selected in Apply and Systemize.
6. **Motion:** short, functional transitions only (palette re-forming when the tone count changes, alternatives strip opening). With Reduce Motion on, they are instant: no movement and no fade (as doc 07 says).

## 8. Accessibility

- Every swatch has a spoken label: its name if it has one, then "lightness 56, chroma 0.14, hue 42", then its role and lock state.
- Full keyboard operation of every screen (section 6).
- Contrast and pass or fail are always shown as text and symbol, never by colour alone.
- Respects Reduce Motion, Increase Contrast and the system text size where the platform allows.

## 9. Design constraints for doc 07

These come from Visar's standing design rules and apply to every screen designed in doc 07:

- Sidebar and inspector stay fixed while the main area scrolls.
- No inner scroll containers that clip content at their edge; content fits the screen or the whole main area scrolls.
- Equal outer margins on every side; nothing sits tight against a window edge.
- Filled items (cards, list items, sidebar items, selected and hovered states) never touch; there is always a gap between them.
- Side-by-side columns: cards or tables in neighbouring columns start at the same top edge.
- No drop shadows. No coloured accent stripes on the edge of cards, toasts or banners, and no accent lines under tiles or number slots.
- No all-caps labels with wide letter-spacing.
- No underlined links in navigation, sidebars, headers or menus.
- Nested boxes keep the same distance to the edges they hug, and their corner radius is the outer radius minus that distance.
- No divider line under the last row of a bordered table or list.
- Icons from the Tabler icon set first.
- Every mockup uses realistic example content (palette names, topics, values), never placeholder brackets.
- Brand, type and global UI tokens come from Visar.
- Spelling is British with -ize (Oxford): colour, centre, neighbour, licence, Help centre, Systemize. Dates follow it: "18 Dec", a 24-hour clock. The app, exports, library data and release notes all use it (decided by Visar, audit 4, A42).

## 10. Open points for doc 07

1. Which three previews ship in Apply for v1.
2. Exact proportions of sidebar, main area and inspector.
3. How the alternatives strip and the mood dials look and sit relative to the palette strip.
4. App icon and the Start screen's visual identity.
