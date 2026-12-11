# Koppsa 10: Wallpapers

Koppsa, Vissor. Spec v0.5. Complete for phase K, with Describe it and the K0 decisions, 9 Dec 2026.
Depends on: 02 Colour engine, 06 Screens, 07 Screen design, 08 Architecture.
Feeds: app screens 73 to 93 on the design canvas, build plan phase K (doc 09).

A palette in Koppsa can become a wallpaper: a generated, colour-driven image made only from the palette's tones, shaped by a few parametric forms (gradients, mesh, soft shapes, bands, rings). The user picks a form, moves a few controls, shuffles, and exports the image at the size of their screens, or sets it as the desktop picture directly.

## 1. Principles

- **Colour first.** Every pixel comes from the palette's tones and blends between them. No photos, no clip art, no text, no logos.
- **Parametric.** Each form is a small set of named parameters plus a seed. The same palette, form, parameters and seed always give the same image, at any size.
- **Few controls, good defaults.** Each form has at most 6 controls. Opening a form with a palette must already look finished.
- **Sharp at any size.** Rendered on the GPU at the exact output size, never scaled up from a preview.
- **Offline and private.** Nothing leaves the Mac.
- **Same design language** as the rest of the app: cards, rulers, dials, segmented controls, handles.

## 2. Where it lives (decided)

**Wallpapers is its own place in the sidebar, directly under Your library.** It is not a stage: the stage switcher keeps its four stages (Iterate, Apply, Systemize, Export).

- **Sidebar row:** "Wallpapers" with a count of saved wallpapers, between Your library and Recently deleted. Shortcut `⌥⌘W`.
- **Wallpapers home:** a grid of the user's saved wallpapers (live thumbnails, name, source palette), sorted by last edited, with "New wallpaper" first. Empty state: three starting cards (Mesh from the open palette, Aurora from a library palette, Pick a palette).
- **Editor:** opens on one wallpaper. The source palette is shown and changeable in the page header ("From Fuji dawn" menu: open palettes, Your library, Recent, Library). Changing the palette keeps the form, the composition and every element's tone slot, and swaps the colours.
- **Shortcuts from elsewhere:** a "Make a wallpaper" button (secondary style, the wallpaper icon) right after every "Open in Iterate": the Library inspector, the Image door, each Seed door proposal, the Harmony door and the Topic door's results; in Iterate, a wallpaper button beside Rename in the palette inspector's header and Palette > Make a wallpaper in the menu bar (no shortcut); File > New wallpaper from this palette and the command palette's row; the palette's context menu in Your library and Library; and the "Make a wallpaper" link on Export done. All of them run one shared action: a new wallpaper on that palette (a library palette is copied first and never changes), opened in the editor. An unsaved palette (an Image door result, a Seed or Harmony proposal, a Topic result) is first saved to Your library exactly as Open in Iterate saves it, once per proposal, so pressing twice makes two wallpapers on one palette; the user lands in Wallpapers and the door keeps its state. The button's VoiceOver label is "Make a wallpaper from <palette name>". Undo in the editor never removes that palette; deleting it later follows 5.3.
- **Saving:** a wallpaper autosaves like a palette. It stores its recipe (form, elements, parameters, seed, tone slots) and a link to its palette, never image data. If the palette changes later, the wallpaper follows it; "Freeze colours" in the wallpaper's menu keeps today's colours instead.

## 3. The editing model (shared by every form)

Every wallpaper is built from **elements**: a gradient stop, a mesh point, a shape, a band, a ring, a stripe, a tile. Each element holds a **tone slot**. A slot points at one of the palette's tones (with an optional mix and adjustments), which keeps the element made from the palette and lets it follow a palette swap; or, when set in the tone picker's Custom tab (3.2), it holds a fixed colour that does not follow the palette.

**Switching form** (the form strip, `⌘]` and `⌘[`, Describe it) never changes the palette. Each form keeps its own state inside the wallpaper (elements, composition, tone slots with Mix, shifts and custom colours, stops, seed); Finish, tone weights and on/off, the output and the palette are shared. Going back to a form brings it back exactly as it was left; the switch is one undo step. A form opened for the first time keeps its own default layout and takes the current form's colours in order: each distinct tone slot in the current form's Tab order (5.5), one stop, band, ring or stripe per slot within the form's count range (Mesh points along its diagonal fill, each slot's count by how much of the current form uses it times its tone's weight; Aurora shapes drawn by the same weights), the darkest slot as a ground. Reset form returns only the current form to its default; each thumbnail in the form strip shows the state that form would open with: a visited form as it was left, one not visited yet with the current colours as above. Thumbnails refresh in the background 400 ms after the last edit, only those whose picture changed, and the old thumbnail stays until its replacement is ready.

### 3.1 Direct editing on the preview

- **Handles show on the preview** while the pointer is over it, and always while an element is selected. `H` hides and shows them; they are never in an export.
- **Click** an element's handle to select it; `⌘` click adds to the selection; drag on empty space draws a selection box (forms with many elements).
- **Drag** moves; `⇧` drag snaps to 15° angles, the centre lines and the other elements' positions; `⌥` drag duplicates (forms that allow adding).
- **Arrow keys** nudge the selection 1 pt, `⇧` arrows 10 pt.
- **Double-click** empty preview space adds an element where the form allows it; `⌫` removes the selected elements (never below the form's minimum).
- **Scroll** over a selected element changes its main size property (spread, radius, size, width), `⌥` scroll its softness.
- Every gesture is one history step; `⌘Z` works on the wallpaper as on palettes.

### 3.2 The tone picker (one control, used everywhere)

Clicking the tone chip of a selected element (on the preview, on the stops bar or in the Selection card) opens the tone picker. At its top a segmented control switches between **Palette** and **Custom**; it opens on the tab that matches the element's slot (Custom when the slot holds a custom colour). Switching tabs alone changes nothing and is not a history step.

- **Palette tab** (the slot follows the palette):
  - **Palette row:** every tone of the palette as a swatch, with its name and number; the current one ringed. Click assigns.
  - **Mix:** a second tone and a slider (0 to 100%) to make the element a perceptual mix of two palette tones.
  - **Adjust:** Lightness shift (-0.40 to +0.40), Chroma (0 to 300% of the tone's own), Hue shift (-180° to +180° around the tone's own hue) and Opacity (0 to 100%). On a tone (with its mix) of chroma below 0.02 the Hue slider is off, with the hint "This tone has almost no hue; use Custom". The shifted colour is gamut mapped as palette tones are (doc 02, 5); each slider marks where the colour along it leaves sRGB and Display P3.
  - **Reset to tone:** no mix, no shifts, opaque.
- **Custom tab** (a fixed colour that does not follow the palette):
  - A large swatch of the colour, then L, C and H rulers (Iterate's fine-edit ruler) with the sRGB and Display P3 edges drawn on each track.
  - A colour field that takes hex, rgb(), hsl(), oklch() and pasted colours (the Seed door's reader), with the loupe button; text that is not a colour leaves the colour as it was and marks the field.
  - Opacity, then **Back to palette tone**, which puts the slot on the palette tone nearest its colour by OKLab distance, with no adjustments.
  - Custom starts from the element's current colour (tone, mix and adjustments), so switching to it changes nothing.
- `1` to `9` assign that palette tone on either tab and switch to Palette.
- The picker keeps one size while open (the taller of its tabs, with every row's space kept); Mix's second tone and amount are always shown, dimmed and inactive while Mix is off.
- With several elements selected, every change applies to all of them; Custom shows the first selected element's colour.
- Every change shows at once; the gesture is one history step.
- **Marks:** a custom slot shows a 4 pt square at the top right of its stop chip, preview handle, label chip and Selection card swatch; an adjusted palette slot shows a 4 pt round dot there, so the two read apart. The Selection card names a custom slot "Custom colour"; VoiceOver reads "custom colour" with its L, C and H.
- The tone picker and every wallpaper popover open in a floating panel anchored to their control; they may extend past the window edge, flip above or below to fit, and always stay fully on the screen.

### 3.3 The stops bar (forms built on a colour sequence)

Linear, Radial, Conic, Rings, Stripes, Bands and Flow lay their tones along a line. Under the preview they show a **stops bar**: a 1D strip of the resulting colour sequence with:

- **Stop chips:** one per stop, showing its tone; drag along the bar to move, click to select (opens the tone picker), drag off the bar to remove, click empty bar to add.
- **Midpoint diamonds** between two stops: drag to bias where the blend is half way (10% to 90%).
- **Segment easing** (right-click a segment or in the inspector): Smooth (default), Linear, Ease in, Ease out, Hard (no blend, a sharp edge).
- **Distribute evenly** and **Reverse** buttons at the bar's end.
- **Repeat:** None, Repeat, Mirror (forms where the sequence can tile).

### 3.4 Blending

- All blends between tones are perceptual (the same colour space the engine uses), never named in the UI.
- **Blend style** (global, in Finish): Natural (straight perceptual blend), Vivid (keeps chroma up through the middle, no grey dip), Soft (slightly desaturated, calmer midtones).
- **Dither:** always on in export, invisible, to prevent banding on large smooth areas.

### 3.5 Tone weights

In the Tones section every palette tone has: on/off, a **weight** slider (0 to 200%, default 100%) and drag-to-reorder. Weight changes how much area a tone takes in forms that distribute tones automatically (Mesh auto-fill, Aurora, Tiles random, Flow, Stripes varied). Turning a tone off removes it from every element slot (slots fall back to the nearest remaining tone).

### 3.6 Finish (global, every form)

- **Grain:** amount (0 to 1), size (fine, medium, coarse), mono or tinted (tinted uses the palette's lightest and darkest tones).
- **Blur:** 0 to 100 pt equivalent at 1440 wide, scaled to output size.
- **Light falloff:** darkens or lightens toward the edges using the palette's darkest or lightest tone (0 to 1), never black or white.
- **Rotate** (0 to 359°) and **Zoom** (50% to 300%) of the whole composition.
- **Seed:** number field plus the dice button; Space re-rolls.

### 3.7 Inspector layout (same order for every form)

1. **Header:** form name, one-line description, form menu (Duplicate wallpaper, Reset form, Freeze colours).
2. **Selection:** only when an element is selected: its tone chip (opens the tone picker), its own properties (per form below), Remove.
3. **Composition:** the form's own controls (per form below).
4. **Tones:** on/off, weight, order (3.5).
5. **Finish:** 3.6.
6. **Output:** size preset, format, Export and Set as desktop live in the main area's action row.

## 4. Forms (1.0 set: eleven)

Each form lists: what it is, the elements and their handles on the preview, the per-element properties (Selection section), the form controls (Composition section), keyboard extras, and the default when opened on a 5-tone palette.

### 4.1 Linear

- **What:** a straight gradient across the frame.
- **On the preview:** a line through the centre with a start knob and an end knob, each 14 pt past its end of the line; dragging either sets the angle and the length (`⇧` holds the angle to 15°). The stops sit as chips on the line, free to grab even at its ends, and drag along it; a double-click on the line adds a stop there. Label: tone and "28%". Scrolling over a stop changes nothing.
- **Selection (a stop):** tone, position (0 to 100%), easing of the segment after it.
- **Composition:** angle (dial), length (how much of the frame the line spans, 20% to 200%), repeat (None, Repeat, Mirror), stops bar.
- **Default:** along the reference view's diagonal (about 122°, top left to bottom right), 0.9 of its length, so both end stops and the knobs past them sit inside a 16:10 desktop (K4b); all tones in palette order, evenly spaced, Smooth. Shuffle keeps a length fitted this way (whole or 0.9) fitted at the new angle.

### 4.2 Radial

- **What:** colour spreading out from a centre.
- **On the preview:** centre handle; the ellipse as a dashed guide, with a solid knob at the end of its major axis that sets radius and rotation together (`⇧` 15°) and a hollow knob at the end of its minor axis that sets the ratio; a **focal** handle in the first stop's tone, joined to the centre by a dashed line, pulled off-centre for a lit, off-axis glow (distance and angle, at most 0.95 of the radius; its card shows offset and angle). Scroll over the centre or the ellipse changes the radius. Tab: centre, focal, then the stops.
- **Selection (a stop):** tone, position, easing.
- **Composition:** radius, ellipse ratio (0.3 to 3), rotation, focal offset (distance and angle), repeat, stops bar.
- **Default:** centre 30% / 70%, radius 90% of the long side, lightest tone in the centre, darkest outside.

### 4.3 Conic

- **What:** colour sweeping around a centre like a dial.
- **On the preview:** centre handle; a dashed circle guide (0.2 of the preview's long side) with the stops as chips at their angles, dragged round it; a start-angle knob on a line from the centre past the circle (`⇧` 15°). Label: tone and "150°". Tab: the stops in angle order.
- **Selection (a stop):** tone, angle position, easing.
- **Composition:** start angle, sweep (90° to 360°), softness toward the centre (blends the centre into one tone), repeat count (1 to 6), stops bar.
- **Default:** centre at 50% / 55%, full sweep, tones in hue order.

### 4.4 Mesh

- **What:** a grid of colour points whose colours blend smoothly between each other like a fabric; the signature form.
- **On the preview:** the grid's points as round handles filled with their tone, connected by thin grid lines; each point has two **tangent handles** (shown when selected) that bend the grid lines through it; a **spread ring** around the selected point shows its influence. The grid is laid out on the mesh's frame (7.2): corners sit on the frame's corners, edge points slide along its edges.
- **Selection (one or more points):** tone (tone picker), **spread** (0.2 to 3: how far its colour reaches before blending into the neighbours), **pinch** (0 to 1: how sharply its colour holds before blending, low = soft cloud, high = clear patch), tangent length and angle, opacity.
- **Composition:** grid size (2 × 2 up to 6 × 6, columns and rows separately), **warp** (randomly bends the grid by seed, 0 to 1), **smoothness** of the whole mesh, **auto-fill** (assigns tones to points by weight: Even, Diagonal light to dark, Centre light, Random by seed), "Relax grid" (evens out spacing, keeps tones), add row or column by `⌥` clicking a grid line.
- **Keyboard:** Tab moves selection to the next point, `1`–`9` assign tones to selected points.
- **Default:** 4 × 4, auto-fill Diagonal, warp 0.35, smoothness 0.7, spreads 1.0.

### 4.5 Aurora

- **What:** large soft shapes drifting over a ground tone, like light through haze.
- **On the preview:** each shape a centre handle in its tone; the hovered and selected shapes show their outline (dashed). The selected shape has a solid knob at the end of its major axis that sets size and rotation together (`⇧` 15°) and a hollow knob at the end of its minor axis for the stretch. Double-click on empty preview adds a shape, `⌥` drag duplicates (up to 12), `⌫` removes (down to 3). Scroll changes size, `⌥` scroll softness. Label: tone and "Screen · 0.90". Tab: back to front.
- **Selection (a shape):** tone, size, stretch (1 to 4), rotation, softness (edge blur), opacity, **blend with what is under it** (Normal, Screen, Soft light, Multiply), order (bring forward, send back).
- **Composition:** ground tone, shape count (3 to 12, adding uses tone weights), drift (re-scatter by seed), overall softness, **glow** (brightens overlaps, 0 to 1).
- **Default:** 5 shapes, darkest tone as ground, the rest as shapes by weight, Screen blend, softness 0.8.

### 4.6 Bands

- **What:** layered waves of colour stacked across the frame.
- **On the preview:** a click selects the band whose colour shows there; the selected band shows its **wave nodes** (4 to 8) on its top edge in its tone, each dragged across the band only to shape its curve by hand; dragging the band itself moves its offset. The back band fills the frame, so it has no nodes. Scroll changes wave height, `⌥` scroll the edge. Label: "node 4 · +18 pt" or "offset 0.45". Tab: bands bottom to top, each followed by its nodes. No direction knob: the direction stays in Composition.
- **Selection (a band):** tone, thickness, wave height, wave length, phase, edge (hard to soft), its own node positions.
- **Composition:** band count (follows the stops), direction (angle), global wave height, length and **variation** between bands, edge (hard to soft), **depth** (each band slightly lighter or darker than the one in front, 0 to 1), stops bar for the band order.
- **Default:** one band per tone, lightest at the top, soft waves, depth 0.3.

### 4.7 Rings

- **What:** concentric rings from a centre point.
- **On the preview:** centre handle; the rings' boundaries as faint dashed ellipses. A click selects the ring whose colour shows there; the selected ring shows its outer boundary solid (the other boundaries stay faint, white 45%), with one solid knob at the end of its major axis that sets that ring's width (the rings outside keep their widths; the curve becomes Custom) and the shared rotation together (`⇧` 15°). The ellipse ratio is set in Composition only (K4b, screen 79). `⌥` drag on a ring moves its own offset. Double-click splits a ring into two of half its width, the outer taking the next tone in order; `⌫` removes it (never below 2). Scroll changes the width, `⌥` scroll the edge. Label: tone and "width 120 pt". Tab: centre, then the rings inside out.
- **Selection (a ring):** tone, width, edge (hard to soft), its own centre offset (lets rings drift off-centre for a ripple).
- **Composition:** ring count, **width curve** (Even, Growing outward, Shrinking outward, or Custom when any ring is dragged), ellipse ratio, rotation, **wobble** (random centre drift by seed, 0 to 1), repeat sequence, stops bar.
- **Default:** centre 70% / 60%, one ring per tone, Growing outward, soft edges.

### 4.8 Stripes

- **What:** straight or gently curved bands at an angle.
- **On the preview:** no angle line: the angle is set in Composition (K4b, screen 80). Each divider between two stripes is a draggable line that moves width from one neighbour to the other (their sum stays; widths become Custom), shown light with a grip while active; the selected stripe's edges show dashed (white 50%). A click selects a stripe, a double-click splits it into two halves (the second takes the next tone in order), `⌫` removes it (never below 2). Scroll changes the width, `⌥` scroll the softness. Label: tone and "width 14%" (the stripe's share of the extent).
- **Selection (a stripe):** tone, width, edge softness on each side.
- **Composition:** angle, stripe count (sequence repeats when count is higher than the stops), **widths** (Even, Varied by seed, Custom when dragged), **bend** (straight to wave), bend length, edge (hard to soft), stops bar.
- **Default:** 110°, 2 repeats of the palette, Varied, hard edges with 1 pt softness.

### 4.9 Tiles

- **What:** a grid of tiles, each a tone or a blend.
- **Colours:** every pattern colours from the form's own slots, its stops (with Mix, shifts and custom colours), never straight from the palette. Random and Checker's extra tiles draw by each slot's share times its tone's weight (a custom colour weighs 1); a Tiles opened from another form keeps that form's shares. Stops that are exactly the palette's tones, unedited, draw in the palette's order and weights, as before.
- **On the preview:** hovering a tile outlines it; click selects one tile, drag selects a range, `⌘` click adds or removes single tiles; the selection shows a light outline (one round a whole range). Tiles never move: the arrow keys step a single tile's selection by one tile, `⇧` arrows extend the range. `⌫` hides the selected tiles; a hidden tile shows dashed while the handles are on, so it can be selected again. Label: "4 tiles selected" ("1 tile selected"); the Selection card says "4 tiles". Tab: tiles row by row.
- **Selection (tiles):** tone, **inner gradient** (flat, or a soft blend toward the next tone in a direction), corner radius override, hide tile.
- **Composition:** columns and rows (or "fit to aspect" by tile size), gap, corner radius, shape (Square, Rounded, Circle, Pill), **pattern** (Sequence, Checker, Diagonal, Gradient across the grid using the stops, Random by weight), **jitter** (position and size variation, 0 to 1), ground tone behind gaps.
- **Default:** fit to aspect at about 12 columns, gap 6 pt, rounded 6 pt, pattern Gradient across the grid.

### 4.10 Dots

- **What:** a field of dots (halftone feeling) whose size or tone follows a hidden gradient.
- **On the preview:** the hidden gradient's line from start to end, with the start and end handles 14 pt past its ends (as Linear's knobs); dragging either moves it (`⇧` holds the line to 15°); dots react live. The stops sit as chips on the line and drag along it, as on Linear; a double-click on the line adds a stop (K4b, screen 82). The stops bar stays. Label: "start" or "end" and the gradient's length in pt; a stop "70% · dot 8 pt". Tab: start, end, then the stops.
- **Selection:** none per dot; the gradient's stops are selected on the stops bar.
- **Composition:** grid (square or hex), dot spacing, dot size range (min to max), **drive** (Size, Tone, or Both from the gradient), dot shape (Circle, Rounded square, Line), ground tone, stops bar.
- **Default:** hex grid, spacing 24 pt, size from 2 to 18 pt driven by a diagonal gradient, darkest tone as ground.

### 4.11 Flow

- **What:** a marbled field where tones swirl into each other.
- **On the preview:** the pointer is a **push brush**, a circle of the brush size: drag to smear the flow in that direction, a point every 4 pt of movement, drawn live; release makes the stroke one push and one history step, saved in the recipe; `Esc` during a drag cancels the stroke. Scroll over the preview changes the brush size (6 to 240 pt), `⌥` scroll its strength (0.05 to 1); the Brush card in the Selection card's place shows both, kept for the session (each push stores its own). With handles on, the pushes show as faint stroke lines: a click selects one, `⌫` deletes it. "Clear pushes" in the Brush card removes them all (K4b, screen 83).
- **Selection:** none per element; the stops are selected on the stops bar.
- **Composition:** scale, swirl, detail (1 to 6 layers), stretch (direction and amount), contrast between tones (sharp veins to soft clouds), stops bar.
- **Default:** scale 0.5, swirl 0.6, detail 3, tones in lightness order.

### 4.12 Later (after 1.0)

Glass (refraction over another form), Grain-only textures, animated versions of every form (for a live desktop), and combining two forms as layers.


## 5. Output

**Presets:**
- **This Mac's displays:** one entry per connected display at its native pixel size (read from the system), plus "All displays" which exports one image per display.
- **Common sizes:** 8K 7680 x 4320, 6K 6016 x 3384, 5K 5120 x 2880, 4K 3840 x 2160, MacBook Air 13 (2560 x 1664), MacBook Pro 14 (3024 x 1964), MacBook Pro 16 (3456 x 2234), iPhone (1320 x 2868 and 1179 x 2556), iPad (2064 x 2752).
- **Custom:** width and height from 16 to 8192 on either side; Return applies.

**Where (K4b, screens 86 and 91):** the size in the editor header opens the output menu: This Mac's displays (each display's name and the pixel size of its current mode, the main display first, the chosen one checked), All displays, the common sizes, and Custom size. The main display's size shows as plain text (86); any other output as a pill with its name and size (91). Format, Colour and "Show crop of other sizes" are in the inspector's Output card (91), after the form header. A new wallpaper is for the main display. Changing the output is not a history step; it autosaves with the wallpaper.

The composition is defined in relative units, so every size shows the same picture, cropped to its aspect ratio from the centre (centre point and angle controls keep their meaning).

**Formats:** PNG (default), HEIC (quality 0.9), JPEG (quality 0.92). sRGB by default; Display P3 when Settings > Colour > Working gamut is Display P3 and the palette has a tone outside sRGB. The renderer takes the colour space (`render(..., colorSpace: .sRGB | .displayP3)`) and converts OKLab to linear sRGB or linear Display P3 in the kernels.

**Both export and set as desktop picture (decided).** Set as desktop picture: one button that renders at each display's native size, saves into Koppsa's wallpapers folder, and sets it on every display (or only the display the window is on, from the button's menu). Undo is not possible for the system setting, so the button says what it will do; the previous wallpaper is not touched on disk.

**Saving:** see section 2. A wallpaper is its own saved item linked to its palette; reopening gives exactly the same image.


### 5.1 Portrait and other aspect ratios

The composition lives in a square working space of relative units. An output crops that space from the centre to its own aspect ratio, so landscape and portrait sizes show the same picture. The preview always shows the chosen output's shape (All displays: the main display's). When a portrait size is chosen, the preview shows the whole working square dimmed to 32% with the portrait crop bright in it, outlined, with its name and size in a chip at its top left (screen 91); the handles stay where they are on the picture, and those over the dimmed part work like any other (K5). "Show crop of other sizes" (in the Output card) draws this Mac's other displays over the preview as thin dashed frames, with a legend beside it: the output ("exporting"), each display with its dash and pixel size, and the line "Every size is cut from the centre of the same composition, so the phone and the Mac show one picture. Handles outside the crop still shape it." The light falloff is measured on the output's own crop, and grain and dither count from its corner, so the bright part equals the export pixel for pixel (K5; the renderer's `frame`).

### 5.2 Export details

- **Rendering:** at the exact pixel size, off the main thread; Export and Set as desktop show progress once they take longer than 300 ms.
- **File name:** `<Wallpaper name> <width>x<height>.<ext>`, for example `Dawn fabric 3456x2234.png`. With All displays, one file per display: `Dawn fabric, Studio Display 5120x2880.png`. Characters macOS forbids in a name (`/`, `:` and control characters) become a space.
- **Folder:** the first export (`⌘E`) opens a folder panel at `~/Pictures` (new folders allowed) with "Choose where Koppsa saves wallpapers. A folder like Pictures/Koppsa Wallpapers works well." The folder is remembered as a security-scoped bookmark, app-wide (`wallpaperExportFolder`) and in the wallpaper. Later exports and Export again (`⇧⌘E`) write there without asking; Export again is off, with the tooltip "Export once first", until the wallpaper has been exported. After an export, the window's info toast "Saved 1 image to <folder>" (or "Saved 3 images") with Show in Finder.
- **Overwrite:** a file is replaced only when its SHA-256 matches one recorded for this wallpaper; any other file with the same name is kept and the new one gets " 2", " 3" and so on.
- **Set as desktop** (screen 86): the button sets every display; its menu offers All displays and Only this display. Each display is rendered at its own pixel size and aspect as PNG (sRGB or Display P3 as above) into Koppsa's container, `Wallpapers/<wallpaper id>/<display name> <timestamp>.png`, then set with imageScaling proportionally up or down and clipping allowed. The picture is read back every 50 ms for up to 5 s (the read-back lags, docs/notes/wallpaper-k0.md); when it never confirms but nothing threw, it counts as set. Only then are the files beyond the newest three per display removed. The toast over the preview: "Set as desktop on 2 displays", the sizes, Show in Finder. The date and the displays are kept in the wallpaper; home's inspector shows them as Desktop and Last export. All desktop calls go through `DesktopPictureSetter`, faked in tests.
- **The file:** a wallpaper's file holds the recipe, the output (target, format, show crops), the export record (folder bookmark, files with name, SHA-256 and date) and the desktop record (last set, displays). A file holding only a recipe (K3 to K4a) reads with the defaults: the main display, PNG, no crops.
- **Metadata:** exported images carry the colour profile (sRGB or Display P3) and the wallpaper's name as the title: PNG title; TIFF image description and IPTC object name for HEIC and JPEG (a JPEG also carries orientation 1, without which the description is dropped). Nothing else.

### 5.3 Managing wallpapers

- **History (K5):** each wallpaper keeps `Wallpapers/<id>.history.jsonl` by the palette history's file rules (doc 08 5.2: a header line, one record per line, an append is one write and a sync, a cut-off last line is ignored and dropped by the next append, folding rewrites the file atomically). Each record is the whole recipe after one finished gesture (a drag, a stepper press, a form, a shuffle, a palette, a rename, a freeze), with its parent. Undo goes to the parent, redo to the newest child; the file keeps the newest 500 records and folds back to 500 once it passes 550 (a kept record whose parent was dropped starts the history). The document stores the cursor, so undo and redo survive a relaunch. A wallpaper saved before K5 starts its history with its current recipe when first opened, keeping its edited date. A history file with a damaged line before the last is kept as `<id>.history.damaged.jsonl` and a new one starts. Output, export and desktop changes are no history steps. There is no history panel for wallpapers in 1.0.
- **Rename:** click the name in the editor header or the toolbar, double-click a card's name or the name in home's inspector, or Rename in the wallpaper menu; screen 61's field and hint pill. Return saves, Esc cancels, clicking away saves. Spaces at both ends are trimmed, an empty name keeps the old one, at most 40 characters, as every name Koppsa makes (the field stops at 40; a longer name is cut at a word boundary). One history step.
- **Duplicate:** `⌘D` in the editor or on a selected card; the copy is named "<name> copy", then "<name> copy 2" and on, gets a new id, the same recipe and output settings, no export files or desktop record, and a fresh history, and opens.
- **Delete:** `⌘⌫` on a selected card or Delete in the wallpaper menu, no dialog. The document and its history move to `Trash/Wallpapers/<id>/` (the palettes' trash folder) with `deleted.json`. `⌘Z` on home right after brings it back. Recently deleted lists wallpapers with the palettes, newest deletion first, each with its live thumbnail and the mark "Wallpaper"; the header counts "3 palettes, 2 wallpapers". Restore puts it back; Delete now asks first, as for palettes. Kept 30 days and purged at launch. Set-as-desktop images stay in `Wallpapers/<id>/` until the purge, which removes them only when no display shows one of them (the desktop picture of every screen is read); a folder kept that way goes at a later purge.
- **Wallpaper menu (…):** in the editor's inspector header and on home (the inspector's … and a card's context menu), styled as screen 59: Rename, Duplicate, Freeze colours (Follow palette when frozen), Change palette… (opens the palette menu in the editor), Reset form, a divider, Delete in the danger colour.
- **Follow or freeze:** Freeze colours keeps the tones as shown (dials applied, within Display P3) in the recipe (`frozen`); later palette edits no longer change the wallpaper. Follow palette lets go of them and resolves from the palette again; it is offered only while the palette is there. Each is one step. Every save also stores `lastResolved` (tone id, name, OKLab and alpha), and a new wallpaper has it from the start, so its colours are known if the palette goes. A palette saved in any window reaches the thumbnails and the open editor at once (the render key holds the palette's whole state).
- **When the palette changes:** the wallpaper follows it (tone slots point at tones by id). A removed tone falls back to the nearest remaining tone by lightness.
- **Palette deleted:** when a palette moves to Recently deleted, every wallpaper following it is frozen with its colours as one step (keeping its edited date) and marked; its inspector shows "Palette deleted, colours kept" with Change palette. Undo past the freeze keeps the colours while the palette is gone. When the palette is restored, the note goes; the wallpaper stays frozen and Follow palette is offered.
- **Palette missing:** a wallpaper whose palette is gone (deleted for good, or never there) opens frozen from `lastResolved` with the same note; without `lastResolved`, frozen with the first Starting point's tones mapped by lightness, and the note reads "Palette not found, colours replaced".
- **Custom colours** stay as they are on palette change, palette edits, Freeze and Follow palette, a deleted or missing palette, and tone on/off and weights; Shuffle tones and Describe it leave them in place; Reset form and a form switch start the form's default.
- **Change palette:** the "From <palette>" menu in the header lists open palettes, Recent, Your library (searchable) and Library. Tone slots are mapped by role first (ground stays ground), then by lightness order, in every form's saved state, not only the current form's.

### 5.4 Errors

| Case | What the user sees |
|---|---|
| Set as desktop refused by macOS | Info toast "Couldn't set the desktop picture" with "Open Desktop settings"; the image is still saved in the wallpaper's folder |
| Export folder cannot be written | The Export folder error (screen 35 pattern) with "Choose another folder" |
| Render runs out of memory (very large custom size) | Toast "That size is too large for this Mac right now" with the largest size that will work as a button ("Use 4096 × 4096"): both sides halved until a render succeeds, never below 1024 on the long side |
| Palette not found when opening | Wallpaper opens with frozen colours and the inspector note above |

### 5.5 Keyboard and accessibility

- **Elements by keyboard:** Tab and `⇧Tab` move through the elements in a fixed order (mesh points row by row, stops left to right, shapes back to front, bands bottom to top, rings inside out, stripes left to right, tiles row by row). Arrows nudge the selection 1 pt (`⇧` 10 pt). Return opens the tone picker. `⌫` removes. Esc closes an open popover first, then clears the selection (the window's Esc order: the innermost layer first).
- **VoiceOver:** each element is an adjustable element, read as "Mesh point, column 3, row 2, Sunrise, spread 1.35". Increment and decrement change its main size property. Actions: Change tone, Move left, Move right, Move up, Move down, Remove. The preview as a whole reads as "<Form> wallpaper from <palette>, <size>".
- **Reduce motion:** shuffles swap the image without a crossfade; the Aurora and Flow previews never animate.
- **Shortcuts:** `⌥⌘W` Wallpapers, `⌘J` Describe it, `⌘N` on Wallpapers home New wallpaper, Space Shuffle, `⇧Space` Shuffle tones, `H` handles, `1`–`9` assign tones, Tab next element, `⌘]` and `⌘[` next and previous form, `⌘E` Export, `⇧⌘E` Export again, `⌘D` Duplicate.

As built in K5a:

- **Tab order:** Tab goes through the elements on the preview, then the stops bar (where the form has one), then the form strip; `⇧Tab` goes back. In the stops bar ← → move between stops; in the form strip ← → move a cursor and Return switches to that form. The part with the keyboard wears the app's focus ring.
- **VoiceOver steps:** one increment or decrement is one undo step of the element's main size property: mesh point spread 0.05, stop position 0.01, aurora shape size 0.05, band and node width 5 pt, ring width 1 pt, stripe width 0.01, tile 1, focal point 0.05. Start, end, push and centre handles have no size, so they are not adjustable, only movable.
- **VoiceOver labels:** elements read as "<Element>, <where>, <tone>" with the size as the value ("Mesh point, column 3, row 2, Sunrise", "spread 1.35"); the preview reads "<Form> wallpaper from <palette>, <width> by <height>"; a home card reads "<name>, <Form> wallpaper from <palette>, edited <age>"; a tone picker swatch reads "<tone>, tone <n>". Each action appears only where it works.
- **Move actions** are one 10 pt nudge each (the `⇧` arrow step), one undo step, after selecting the element as a click would.
- **The menu key on home:** the menu key (or `⇧F10`) opens the selected card's menu at that card.
- **The Palette menu** is disabled while Wallpapers is showing; each item's tooltip reads "Works on palettes, not wallpapers".


## 5.6 Describe it (Apple Intelligence)

As built in K6 (screens 92 and 93). The user types a few words, for example "calm foggy morning, soft and grainy", and presses Return. Koppsa turns the words into a recipe change: form, composition values and Finish. The palette and its tones never change, and no colour is ever invented: the words only steer form, layout, softness, grain, blend and which of the palette's tones lead.

**The field.** A "Describe it" ghost pill with `⌘J` sits in the editor header after "From <palette>". `⌘J` (View > Describe it, the command palette) or a click opens the field row under the header: a round field 44 pt high with the glow gradient border at 55%, the sparkle, the text, the engine's name on the right ("On-device model" or "Built-in words") and ↵. `⌘J` again or Esc closes it; the text stays for next time.

- **Live marking:** 150 ms after the last key the words are marked with the built-in words: understood words in the primary text with a dotted underline, unknown words greyed, stop words plain.
- **The line under the field:** "5 words understood · lake is not in the vocabulary, ignored" (several unknown words: "lake and pier are not in the vocabulary, ignored"), and on the right "Changes form, layout and finish. The palette stays." With nothing understood yet it reads "Try words about mood, texture or shape, like calm, grainy or waves".
- **Return:** while the model runs the field dims and ↵ becomes a small spinner. The change is applied as one undo step. The row then shows screen 93: the text kept, the border the swatch stroke, an Undo button with `⌘Z`, and under it a ✓ line with the form's name and what changed in mono ("softness 0.85 · contrast 0.30 · grain 0.30 medium · blend Soft · Dawn leads"; blur is not listed when softness is, as softness already says it) and "Palette unchanged: <palette>" on the right. Undo takes the step back and collapses the row. Any other edit of the wallpaper, typing again or Esc leaves the applied state.
- **Nothing understood:** Return changes nothing and the line keeps the hint.
- **Describe it never renames** a wallpaper.

**The intent.** Both engines return a `WallpaperIntent`, never raw settings. Every field is optional:

| Field | Range | Meaning |
|---|---|---|
| form | one of the eleven | switch to that form's default for the palette first (only when it differs) |
| softness | 0...1 | soft edges and smoothness |
| contrast | 0...1 | how strongly the tones separate |
| grain | 0...1 | Finish grain amount |
| grainSize | fine, medium, coarse | Finish grain size |
| blur | 0...1 | Finish blur, times 100 pt |
| complexity | 0...1 | how many elements |
| scale | 0...1 | how large the pattern is (0 fine, 1 big) |
| blend | natural, vivid, soft | Finish blend style |
| angle | 0...359 | direction, CSS degrees (90 left to right, 180 top to bottom) |
| leadTone | lightest, darkest or a tone | the tone at the form's most prominent place |
| groundTone | lightest, darkest or a tone | the tone behind everything |
| usedWords | words of the text | the words that mattered |

A value outside its range is dropped, not clamped. A missing field changes nothing; an empty intent changes nothing.

**The mapping (`IntentMapper`).** One table per form; every result goes through `validated()`.

Finish, every form: grain sets the grain amount, grainSize its size, blend the blend style, blur the blur (times 100 pt). Softness without blur raises the blur to at least softness times 20 pt.

| Form | complexity | softness | contrast | scale | angle |
|---|---|---|---|---|---|
| Linear | | | | | angle |
| Radial | | | | | |
| Conic | | centre softness | | | |
| Mesh | grid 2 x 2 to 6 x 6 | smoothness | every point's pinch | | |
| Aurora | 3 to 12 shapes | softness, every shape's softness | glow | | |
| Bands | 2 to 12 bands | edge, every band's edge | depth | | direction (angle minus 180) |
| Rings | 2 to 16 rings | every ring's edge | | | |
| Stripes | 2 to 30 stripes | edge | | | angle |
| Tiles | | | | 32 columns (fine) to 4 (big), rows in proportion, overrides outside the grid dropped | |
| Dots | | | smallest dot = largest x (1 minus contrast) | spacing 10 to 60 pt, dot sizes in proportion | start and end turned about their centre |
| Flow | detail 1 to 6 | | contrast | flow scale 0.1 to 1 | |

Tones are placed by trading places, so the form keeps the same tones in the same amounts: the tone already at the slot and the chosen tone swap everywhere they appear (a chosen tone the form does not use only takes the slot). groundTone goes first, to the Aurora, Tiles and Dots ground and the outer ring. leadTone then goes to the first stop (Linear, Radial, Conic, Tiles, Dots, Flow), mesh point 1, the largest aurora shape, the first band, the inner ring or the first stripe; it is skipped when it is the ground tone of a form that has a ground.

**Built-in words (macOS 14 and up).** `Packages/KoppsaWallpaper/Sources/KoppsaWallpaper/Resources/wallpaper-words.json`, 122 entries, one per line, each a word or phrase with its category and intent fields. The categories:

- **mood (27):** calm, quiet, still, peaceful, serene, gentle (contrast 0.3, Soft); bold, loud, vibrant, punchy, dramatic, intense (contrast 0.85, Vivid); muted, subdued, washed out, natural, plain, moody, dreamy, ethereal, playful, happy, warm, cozy, cool, crisp, clean.
- **texture (28):** soft, hazy, foggy, misty, fog, haze, mist (softness 0.85, blur 0.3); blurry, blurred, out of focus; silky, smooth, velvet; sharp, hard, crisp edges; grainy, film, paper, film grain, analog (grain 0.3 medium); rough, gritty, sand (grain 0.5 coarse); noisy, dusty, chalky, glossy.
- **shape (30):** waves, sea, shore (Bands); rings, ripple, pond (Rings); light, glow, aurora, northern lights (Aurora); stripes, lines (Stripes); grid, tiles, mosaic (Tiles); dots, halftone, spots (Dots); marble, swirl, smoke (Flow); fabric, silk, cloth, mesh (Mesh); sweep (Linear); sunburst, dial (Conic); spot, halo (Radial).
- **light (13):** night, dark, deep, dusk, evening, shadow (darkest leads and grounds); dawn, morning, bright, airy, sunrise, glowing, luminous (lightest leads).
- **density (9):** simple, minimal, sparse, clean lines (complexity 0.2); busy, rich, dense, layered, chaotic (0.8 and up).
- **size (7):** big, wide, large (scale 0.8); tiny, fine, small, delicate (0.2).
- **direction (8):** vertical, top to bottom (180); horizontal, left to right, horizon (90); diagonal (135); upward, rising (0).

Reading: the text is folded (case and accents) and split into words; phrases are matched first (longest first), then single words, then their NLTagger lemmas ("ripples" finds "ripple"). Stop words (the Topic list plus over, under, by, from, like, is and a few more) are ignored and stay plain. "very", "extremely" and "super" move the next word's numbers 1.5 times further from the middle; "slightly", "a bit" and "a little" half as far; "not", "no" and "without" turn grain and blur to 0, other numbers to 1 minus the value, swap Vivid and Soft and lightest and darkest, and drop a form, an angle and a grain size. Later words win over earlier ones; for the form the most mentioned wins and a tie goes to the first.

**On-device model (macOS 26 and up, Apple Intelligence available).** Hybrid, like Topic (doc 08, 7): the built-in words run first; the model gets the whole text and fills the intent through a `DynamicGenerationSchema` built per request: form by `anyOf` over the eleven forms, every number in 0...1 (angle 0...359), grainSize and blend by their cases, leadTone and groundTone by `anyOf` over this palette's tone names, usedWords by `anyOf` over the words of the text. A new `LanguageModelSession` per request with fixed short instructions ("map the description to these fields only; colours always come from the palette"), 3 s timeout. Every value is checked again: an unknown form, a number out of range, an unknown case or tone name is dropped, and used words not in the text are dropped. The built-in words fill whatever the model left empty. On timeout, error or unavailability the built-in words' intent is used, silently. The hidden setting `KoppsaForceKeywordInterpreter` forces the built-in words (and turns model names off).

**Suggested names.** Every way of making a new wallpaper (home, the start cards, a palette's menu, New wallpaper from this palette) names it "<palette's last word, capitalised> <form noun>": Linear sweep, Radial glow, Conic dial, Mesh fabric, Aurora haze, Bands waves, Rings ripple, Stripes lines, Tiles grid, Dots field, Flow marble. Fuji dawn with Mesh gives "Dawn fabric". A name already in use gets " 2", " 3" and so on. On macOS 26 with the model available, the model proposes a name; it replaces the rule's name if it arrives within 1 s and the wallpaper still has the rule's name (not renamed meanwhile). A model name must be two words of letters only, at most 24 characters, the first capitalised (Koppsa writes it so), with no word from a blocklist of unsafe words; it is numbered like any other. In an open editor the model's name is a history step, so `⌘Z` gives the rule's name back.

**Privacy:** everything runs on the Mac; no text leaves it.

## 6. Screens (to design on the canvas)

```
+----------------------------------------------------------------------+
| Toolbar (no stage switcher: Wallpapers is not a palette stage)       |
+-----------+--------------------------------------------+-------------+
| Sidebar   | Title, "From Fuji dawn" palette menu, size  | Inspector:  |
| ...       | Large live preview with handles             | Header      |
| Your lib. | Stops bar (forms with a colour sequence)    | Selection   |
| Wallpapers| Form strip: eleven live thumbnails          | Composition |
| Recently  | Shuffle, Shuffle order | Set as desktop,    | Tones       |
| deleted   |                          Export             | Finish      |
+-----------+--------------------------------------------+-------------+
```

| # | Screen |
|---|---|
| 73 | Mesh editor, point selected (spread ring, tangents, tone chip) |
| 74 | Linear editor, stop selected on the line |
| 75 | Radial editor, focal point selected |
| 76 | Conic editor, stop selected on the circle |
| 77 | Aurora editor, shape selected |
| 78 | Bands editor, wave node selected |
| 79 | Rings editor, ring selected |
| 80 | Stripes editor, divider dragged |
| 81 | Tiles editor, range of tiles selected |
| 82 | Dots editor, stop selected on the hidden gradient |
| 83 | Flow editor, push brush |
| 84 | Tone picker open on a mesh point (palette row, mix, adjust) |
| 85 | Wallpapers home (saved wallpapers grid) |
| 86 | Output menu open and set as desktop confirmation |
| 87 | Minimum window 1200 x 760 |
| 88 | Light mode |
| 89 | Wallpapers home, empty |
| 90 | Palette menu open in the editor header |
| 91 | Portrait output (iPhone) with crop outlines of the other sizes |
| 92 | Describe it, typing (words marked as understood or greyed) |
| 93 | Describe it, applied (what changed, one undo step) |
| 86b | Set as desktop toast over the preview: check, "Set as desktop on 2 displays", the sizes in mono, Show in Finder |
| 94 | Wallpaper menu, anchored under the home inspector's "…" button: Rename, Duplicate ⌘D, Freeze colours, Change palette…, Reset form, then Delete in the danger text |
| 95 | Palette deleted: one compact card in the inspector, warning icon, "Palette deleted, colours kept", "<palette> is in Recently deleted.", and a small Change button that opens the palette menu |
| 71b | Menu bar while a wallpaper is open: File keeps New wallpaper from this palette, Export wallpaper… and Set as desktop picture and drops Export… and New token…; the Palette menu ends with a disabled row, "Works on palettes, not wallpapers" |

Changed with these: 37 (the Wallpapers column as drawn: Elements shows only Tab, Nudge 10 pt is "⇧ arrows", Delete is not listed, Describe it ⌘J is last; the sheet is 1360 wide) and 28 (Make a wallpaper sits in the title row, right-aligned).

Every editor header has the "Describe it ⌘J" pill after the From button (73 to 91); at the minimum window (87) it is the sparkle alone, with "Describe it" as its label and tooltip. The inspector's Output card shows only with nothing selected (86, 91, 95): an element's card, Flow's brushes or Describe it take its place (73, 83, 92, 93).

Every editor shows Finish open (Grain amount, Grain size, Blend) so grain is always one look away.

Rules: preview never clipped and never in an inner scroll box; handles are drawn in the app's handle style (white ring, tone fill, no dark outlines, no shadows); thumbnails flat with 8 pt gaps; no tracked caps labels.

## 7. Architecture

- New package `KoppsaWallpaper`: form definitions (parameters, ranges, defaults), the recipe model (Codable, versioned), and a renderer.
- Renderer: Metal compute kernels, compiled from the package's `.metal` source when the renderer starts (`makeLibrary(source:)`) and cached for the session (decided after K0, docs/notes/wallpaper-k0.md: 1440 x 900 in 1.7 ms, 6K in 22 ms, 8K in 37 ms on an M3 Pro). Core Image was as fast, but its run-time kernels need macOS 15 and its build-time kernels need the separate Metal Toolchain download; Metal compute runs on macOS 14 and builds with plain Xcode, for anyone who clones the repository. One kernel per form, plus a shared grain pass. Input: tones as linear values, parameters, seed, output size. Output: CGImage at the exact size. Previews render at the preview's pixel size; thumbnails at theirs.
- Determinism: a seeded random generator (the same one the engine uses), no time or device dependence. Golden image tests compare small renders by hash with a tolerance.
- Performance budget: preview update under 16 ms at 1440 x 900 on an M1; 6K export under 1 s, 8K export under 2 s; thumbnails render in the background and never block the main thread.
- Desktop picture: `NSWorkspace.setDesktopImageURL(_:for:options:)` with files in the app's own wallpapers folder inside its container. Verified in K0 (docs/notes/wallpaper-k0.md): it works from the sandboxed, ad-hoc signed app on macOS 27.0.1, on three displays, and the previous pictures were put back; `desktopImageURL(for:)` reports the new picture only a moment later, so the app never trusts an immediate read-back: it confirms by reading again for up to 5 s, and treats a missing confirmation as done when `setDesktopImageURL` itself threw no error.
- Store: wallpapers saved as their own documents next to palettes (`Wallpapers/<id>.json`: recipe, link to palette id, frozen colours when set), with history, Recently deleted and undo; exported files are not tracked. Set-as-desktop files as in 5.2.

### 7.1 Recipe format

Built in K1 (`KoppsaWallpaper/Recipe`). Value types, Codable, Sendable, Equatable. Every value is clamped to its range by one `validated()`, used when decoding and when setting a value.

- **WallpaperRecipe:** schema (1), id, name, paletteID (the palette's id), form, seed, finish, tones, frozen (the frozen colours, or none to follow the palette), formParams. A recipe from a newer schema is refused; a form this build does not render decodes as "form not available", never a crash.
- **WallpaperForm:** the eleven forms in section 4 order. **FormParams:** one case per form with its own values; K1 has Linear and Radial.
- **ToneRef** (a tone slot): the tone's id (tones have stable ids), its lightness when assigned (used only to find a stand-in if the tone leaves the palette), an optional mix (a second tone's id and lightness, amount 0 to 1), lightness shift (-0.15 to 0.15), chroma scale (0 to 1.5), opacity (0 to 1).
- **Resolving a slot:** the tone, or when it is off or gone, the nearest remaining tone by lightness (5.3); then the mix in OKLab, the lightness shift, the chroma scale, and gamut mapping into sRGB. A frozen recipe resolves from its frozen colours and ignores the palette. A following recipe uses the palette as displayed (dials applied).
- **GradientStop:** position (0 to 1), tone slot, midpoint (0.1 to 0.9, where the blend to the next stop is half way), easing (Smooth, Linear, Ease in, Ease out, Hard; Hard puts a sharp edge at the midpoint).
- **ToneSettings:** per tone on or off and weight (0 to 2), in the user's order; a tone not listed is on at weight 1.
- **Finish:** grain amount (0 to 1, up to 0.12 of lightness), grain size (fine, medium, coarse: 1, 2, 3 px at 1440), grain tinted, blur (0 to 100 pt at 1440), falloff (-1 to 1), rotation (0 to 359), zoom (0.5 to 3), blend (Natural, Vivid, Soft). Defaults are neutral: no grain, blur, falloff, rotation or zoom; Natural.
- **LinearParams:** angle (0 runs to the top, 90 to the right, as in CSS), length (0.2 to 2; 1 runs corner to corner of the working square along the angle), repeat (None, Repeat, Mirror), stops.
- **RadialParams:** centre (0 to 1 of the working square, y from the top), radius (fraction of the long side), ellipse ratio (0.3 to 3, width over height), rotation, focal distance (0 to 0.95 of the radius), focal angle, repeat, stops.
- **Working space:** the square 0 to 1 on both axes; `CropMap` maps an output pixel into it, the long side covering the whole square, then the Finish rotation and zoom about the centre (5.1). Blur and grain scale with the long side, so portrait and landscape sizes show the same picture.
- **Reference view:** defaults are laid out for the centred 16:10 crop of the working space (x 0 to 1, y 0.1875 to 0.8125), the view a desktop shows. Stored values stay output-independent; only the defaults are chosen for this view. Every default tone shows at 1440 x 900 (a test renders every form's default and counts the nearest palette tone of sampled pixels).

### 7.2 How Conic and Mesh render

Built in K2 (`KoppsaWallpaper`), with the same conventions as 7.1: CSS angles, y from the top, sizes scaled by the long side, OKLab blends, blend styles, then the shared Finish pass.

**Conic**

- **Parameters:** centre, start angle (0 up, clockwise), sweep (90 to 360), centre softness (0 to 1), repeat count (1 to 6), stops. Mirror is not offered.
- **A ring of stops:** after the last stop comes a blend back to the first, over the segment between them and with the last stop's easing. So a full sweep never shows a seam, nor do the joins between repeats; only a Hard easing makes a sharp edge.
- **Remaining arc:** with a sweep under 360, the last repeat ends on the last stop, and the rest of the circle is a smooth blend from the last stop back to the first.
- **Centre softness:** within centre softness x 0.35 of the output's short side, the colour eases (smoothstep) toward the OKLab mean of the stops, so the centre is calm instead of a pinch.
- **Default:** centre 50 % / 55 %, start 200, full sweep, softness 0.4, one repeat. Tones in hue order: tones with chroma of at least 0.03 by OKLCH hue ascending, then the near-greys from light to dark, spaced evenly around the ring (position i / n).

**Mesh**

- **Frame (K4):** a rectangle of the working square that the grid's outer points sit on. A new mesh (made, switched to, from the empty state's card or with ⌘N) takes the centred crop of the main display's aspect (5.1), so on that display the grid's corners are the picture's corners and every point is in view. Recipes from before K4 have no frame and read as the full square; the schema stays 1.
- **Geometry:** columns x rows points (2 to 6 each), row by row. Corners are fixed at the frame's corners, edge points slide only along the frame's edges (validation projects them there), interior points are free. The grid is a set of bicubic Hermite patches through the points. Auto-fill, Relax grid and a grid size change lay points out on the frame.
- **Tangents:** each point's row and column tangents start as Catmull-Rom tangents from its neighbours (one-sided at the edges). The point's tangent angle (-90 to 90) turns both, and its tangent length (0 to 2, 1 automatic) scales both. A tangent that runs along the frame's edge is never turned, so the frame stays covered.
- **Warp:** at render time each interior point moves by warp x 0.18 of a cell (a cell of the frame) in a direction drawn from the recipe's seed and the point's index; edge points move the same way but only along their edge, and stay inside the frame; corners never move. The stored positions never change.
- **Colour:** every pixel knows where it sits on the grid, in cells (u, v). Each point weighs opacity x (1 + 3 x pinch) x exp(-0.5 x (max(0, d - 0.35 x pinch) / (sigma x spread)) ^ (2 + 6 x pinch)), where d is the distance in cells from (u, v) to the point's own grid place and sigma = 0.25 + 0.6 x smoothness (0.67 cells at the default 0.7). The exponent gives the approved falloff; pinch adds a core of up to 0.35 cells where the point's colour holds, and boosts it against its neighbours (K2c). The weights are normalised in log space. At the default smoothness, among neighbours at pinch 0, pinch 1 makes the fall-off within 0.3 cells of a point 0.29 of the fall-off at pinch 0; among neighbours at the default pinch 0.3 it is 0.73, because the neighbours' own sharp falloff makes most of that drop. The default mesh's mean OKLab chroma is 0.091 (0.099 in K2a). The weights are normalised and the colours blended in OKLab, then the blend style applies. Because colour lives on the grid, moving or bending a point moves and bends its colour.
- **Drawing:** each patch is cut into 32 x 32 quads, drawn with a Metal render pipeline into the working texture (offscreen). Strips past the frame's edges carry the edge colours outward, so rotation, zoom and any other output aspect never show a gap: a portrait or wider output shows the same picture with the edge colours continued.
- **Auto-fill:** tones are assigned from the tones that are on, by weight (3.5). Even cycles in tone order. Diagonal goes by column + row, lightest at the top left. Centre light goes by distance from the grid's centre, lightest in the middle. Random is weighted random by the seed. Auto-fill runs only when the wallpaper is made or the user asks; the recipe stores the result.
- **Relax grid:** points back on the regular grid, tangents automatic; tones, spreads, pinches and opacity kept.
- **Grid size change:** positions move to the new regular grid; points that still exist at the same column and row keep their tone and values; new points take the tone the current auto-fill gives them.
- **Default:** 4 x 4 regular grid, Diagonal, warp 0.35, smoothness 0.7, spread 1, pinch 0.3, tangents automatic, opacity 1.

### 7.3 How Aurora, Bands and Rings render

Built in K2a (`KoppsaWallpaper`), with the conventions of 7.1 and 7.2. Each is one Metal compute kernel into the working texture, then the shared Finish pass. Natural and Vivid apply at every blend between layers; Soft applies once to the finished colour, so stacked layers never compound it.

**Aurora**

- **Parameters:** ground tone; shapes, back to front (3 to 12); drift, overall softness and glow (each 0 to 1). A shape has a centre (up to 0.3 outside the frame), a size (0.05 to 1.2, its radius along the major axis as a fraction of the long side), a stretch (1 to 4, major over minor axis), a rotation, a softness, an opacity, a tone and a blend (Normal, Screen, Soft light, Multiply).
- **A shape's alpha:** opacity x (1 - smoothstep(1 - e, 1, r)), where r is the distance from the centre in the shape's own axes (1 at its outline) and e = clamp(shape softness x (0.4 + 0.6 x overall softness), 0.02, 1).
- **Compositing:** shapes are drawn back to front in linear light. Each blends with what is under it in its own mode (Soft light is the W3C formula), then mixes in by its alpha. Screen never darkens, Multiply never lightens.
- **Glow:** the kernel sums the shapes' alphas (C). Where C is above 1, OKLab lightness rises by glow x 0.15 x (C - 1), but never past the lightest tone's lightness and never down. Where shapes do not overlap, glow changes nothing.
- **Drift:** at render time each centre moves by drift x 0.25 in a direction drawn from the seed and the shape's index. The stored centres never change.
- **Shape count:** adding appends shapes at the front, each with a tone drawn by weight from the tones other than the ground, a centre kept 0.25 from the others where possible, a size from 0.45 to 0.70, a stretch from 1.6 to 2.6, a random rotation and opacity 0.9. Removing drops from the front (the last drawn). Adding and then removing gives the same shapes back.
- **Default:** 5 shapes over the darkest tone, Screen, shape softness 0.8, overall softness 0.8, glow 0.2, drift 0, centres at least 0.25 apart.

**Bands**

- **Parameters:** bands, back to front (band 0 fills the frame); direction (0 stacks from the bottom up with horizontal waves, turning clockwise); height scale (0 to 2), length scale (0.2 to 3), variation, edge and depth (each 0 to 1). A band has a tone, an offset (0 at the top), a wave height (0 to 0.3), a wave length (0.05 to 1), a phase, an edge (0 to 1) and 4 to 8 nodes (-0.2 to 0.2).
- **The edge:** y(x) = offset + height x sin(2 pi x / length + phase) + nodes(x), in the band frame (the working square turned by the direction around its centre). Height is the band's wave height x height scale, length its wave length x length scale. The nodes sit evenly along the edge and are joined with Catmull-Rom.
- **Variation:** per band, a seeded factor of 1 +- 0.5 x variation on the height, 1 +- 0.4 x variation on the length, and +- 90 x variation degrees on the phase.
- **Covering:** a band covers everything below its edge. The edge is antialiased (at least one working pixel) and softened over edge x band edge x 0.08 of the frame, blended in OKLab.
- **Depth:** a band k places behind the front band is lighter by depth x 0.04 x k in OKLab lightness (at most 1), then mapped back into sRGB. The front band never changes.
- **Default:** one band per tone that is on, lightest at the back. Offsets 0, then evenly from 0.26 to 0.82 (0.54 for a second band alone). Wave height 0.05, wave length 0.5, phases 0, 50, 100 and on, edge 0.3, six zero nodes, variation 0.4, depth 0.3, direction 0, scales 1.

**Rings**

- **Parameters:** centre; rings, inside out (2 to 24); width curve (Even, Grow, Shrink, Custom); ellipse ratio (0.3 to 3, width over height); rotation; wobble (0 to 1); repeat count (1 to 4). A ring has a tone, a width (a fraction of the long side), an edge (0 to 1) and its own centre offset (each axis -0.2 to 0.2).
- **Geometry:** concentric ellipses around the centre plus the ring's offset plus a seeded wobble (wobble x 0.05 in a direction drawn per drawn ring). Ring k runs from the sum of the widths inside it to that plus its own width. The last drawn ring has no outer edge, so it reaches every corner.
- **Edges:** neighbouring rings blend in OKLab over edge x min(width, next width) x 0.5, centred on their boundary, and at least one working pixel.
- **Repeat:** the whole sequence of tones and widths repeats outward repeat count times.
- **Width curves:** Even gives every ring the same width, Grow makes each 1.25 times the one inside it, Shrink 0.8 times. Each scales the widths so that every drawn ring before the last (repeats included) fills 0.9 of the distance from the centre to the farthest corner of the centred 16:10 crop of the working space (x 0 to 1, y 0.1875 to 0.8125), so a desktop shows every ring of the default. The last ring still reaches every corner of whatever output is rendered. Setting a width by hand switches the curve to Custom, which keeps every width.
- **Default:** centre 70 % / 60 %, one ring per tone that is on, lightest inside, Grow, edge 0.5, ratio 1, rotation 0, wobble 0, one repeat. A palette with one usable tone repeats it, so there are always two rings.

**Decisions made in K2a**

- The width curves measure to a fixed crop of the working space, never the output frame, so a recipe's widths never depend on the output size. K2a used the square's corner, which pushed the outer rings out of a desktop's view; K2b moved it to the centred 16:10 crop.
- Variation, wobble and drift use their own seeded generators per element, so changing one band, ring or shape never moves the others.
- Mesh softness: sigma = 0.25 + 0.6 x smoothness (7.2). With it the K2 pinch term barely showed; K2b replaced it with the core and boost in 7.2.
- Timings (Release, full Finish, median of 5): Aurora with 12 shapes 2.4 ms at 1440 x 900, 22 ms at 6016 x 3384, 39 ms at 7680 x 4320 (56 ms without blur). Bands with 8 bands 2.9, 23, 37 ms (63 ms without blur). Rings with 24 rings 2.4, 23, 34 ms (74 ms without blur).

### 7.4 How Stripes, Tiles and Dots render

Built in K2b (`KoppsaWallpaper`), with the conventions of 7.1 to 7.3. Sizes in pt are at 1440 wide and scale with the output's long side (a pt is 1/1440 of the working square). Each form is one Metal compute kernel, then the shared Finish pass. Every edge is antialiased over at least one working pixel.

**Stripes**

- **Parameters:** angle (CSS); stripes, first to last along the angle (2 to 40); width mode (Even, Varied, Custom); bend (0 to 1); bend length (0.05 to 1 of the frame); edge (0 to 1). A stripe has a tone, a width (a relative weight above 0) and a softness (0 to 40 pt).
- **Across:** like a Linear gradient at the angle, the coordinate runs 0 to 1 over the full projected extent of the working square (|sin a| + |cos a|). The widths are normalised to sum 1 over it.
- **Bend:** the across coordinate moves by bend x 0.06 x sin(2 pi x along / bend length), where along is the distance along the stripes from the frame's centre.
- **Boundaries:** the boundary after a stripe is softened over max(that stripe's softness, edge x 12 pt), at least one pixel, blended in OKLab.
- **Count:** adding stripes repeats the tones that are on, in tone order; removing drops from the end. Varied draws each width from 0.6 to 1.6 by seed and stripe index; Even sets every width to 1; setting a width by hand switches to Custom.
- **Default:** 110 degrees, two repeats of the tone order (10 stripes for five tones), Varied, softness 1 pt, edge 0, bend 0, bend length 0.3.

**Tiles**

- **Parameters:** columns and rows (2 to 48); square (rows follow columns, so cells are square in the working space and on every output); gap (0 to 40 pt); corner radius (0 to 60 pt); shape (Square, Rounded, Circle, Pill); pattern (Sequence, Checker, Diagonal, Gradient, Random); gradient angle; stops (for Gradient); jitter (0 to 1); ground tone; overrides per tile (tone, fill flat or soft at an angle, corner radius, hidden).
- **Grid:** the cells divide the working square. A tile is its cell less the gap, scaled by its jitter scale and moved by its jitter offset. Rounded uses the corner radius; Circle is a circle of the cell's smaller half; Pill rounds by the smaller half. An override's corner radius replaces the shape's. The ground fills the gaps and hidden tiles.
- **Patterns:** Sequence takes the tones in order, row by row. Checker alternates the first two tones that are on; every third cell, row by row, takes one of the other tones by weight and seed. Diagonal takes tone (column + row) mod the tone count. Gradient samples the stops at the tile's centre along the gradient angle, running across the reference view (its projected extent |sin a| + |cos a| x 0.625, tiles beyond it taking the end tones), then snaps to one of the two stops around it with a 4 x 4 ordered dither shifted by the seed, so tiles stay pure palette tones and the border between two tones mixes them. Random draws by weight and seed.
- **Soft fill:** the tile blends from its tone to the next tone in tone order, across the tile along the angle (smoothstep, in OKLab).
- **Jitter:** each tile moves up to jitter x 0.3 of a cell in a seeded direction and scales by 1 +- jitter x 0.25. Jittered tiles may reach into the next cell; tiles are drawn row by row, later ones on top.
- **Default:** 16 columns, square, gap 6 pt, Rounded 6 pt, Gradient at 135 degrees with stops from the lightest tone to the darkest, jitter 0, the darkest tone as ground. With 16 square cells the reference view (7.1) shows exactly 10 whole rows, its top and bottom edges on cell boundaries (rows 3 and 13).

**Dots**

- **Parameters:** grid (Square, Hex); spacing (6 to 80 pt); smallest and largest size (0.5 to 80 pt, smallest never above largest); drive (Size, Tone, Both); shape (Circle, Rounded square, Line); ground tone; start and end (working space); stops.
- **Lattice:** Square puts centres in the middle of square cells a spacing wide. Hex puts rows spacing x sqrt(3) / 2 apart, every other row shifted by half a spacing, so every neighbour is exactly one spacing away. Each pixel looks at the dots of its own and the neighbouring cells, so large dots may overlap.
- **The hidden gradient:** t is the dot centre projected on the line from start to end, clamped to 0 to 1. With Size or Both, the size runs from smallest to largest by t, else it is the largest. With Tone or Both, the colour is the stops at t, else the last stop's tone.
- **Shapes:** Circle has the size as its diameter. Rounded square has the size as its side and a quarter of it as its corner radius. Line is a bar along the start to end direction, size long and size x 0.3 thick, with round ends.
- **Default:** Hex, spacing 24 pt, sizes 2 to 18 pt, both driven, circles, the darkest tone as ground, start (0.06, 0.78), end (0.94, 0.22) (corner to corner of the reference view), stops from the second darkest tone to the lightest by lightness, evenly spaced.

**Decisions made in K2b**

- Tiles cover the working square; rows never stretch to fit the output, which keeps a recipe the same on every size. K2c's 16-column default puts the reference view's edges on cell boundaries, so a desktop shows whole rows.
- A stripe's softness applies to its boundary with the next stripe; the last stripe's softness has no boundary to soften.
- Checker's "every third cell" counts cells row by row (index mod 3 = 2). Soft fill's next tone follows tone order and wraps to the first.
- Element lists over 4 KB (Tiles) go to the GPU in a buffer; smaller ones as inline bytes.
- Timings (Release, full Finish, median of 5): Stripes with 40 stripes 3.9 ms at 1440 x 900, 21 ms at 6016 x 3384, 36 ms at 7680 x 4320 (83 ms without blur). Tiles 48 x 48 with jitter 3.9, 23, 36 ms (49 ms without blur). Dots at spacing 6 pt 3.7, 22, 39 ms (79 ms without blur).

### 7.5 How Flow renders

Built in K2c (`KoppsaWallpaper`), with the conventions of 7.1 to 7.4: one Metal compute kernel after a push-field pass, then the shared Finish pass.

- **Parameters:** scale (0.1 to 1), swirl (0 to 1), detail (1 to 6 octaves), stretch angle (CSS), stretch amount (0 to 1), contrast (0 to 1), stops, pushes (at most 64). A push has 2 to 256 points in working space (-0.5 to 1.5, so a drag may leave the frame), a radius (6 pt, the push brush's smallest, to 0.5 working units; K4a lowered it from 0.01) and a strength (0 to 1).
- **The field value:** gradient noise with a seeded gradient at every lattice point and a quintic blend, summed over detail octaves (each twice the frequency and half the amplitude, turned slightly so the layers do not line up), normalised by the summed amplitude. 1 / scale noise cycles span the working square. Stretch draws features out along the stretch angle by 1 + 3 x amount (up to 4 times). Swirl warps the domain by two more fractal noise fields, up to 0.6 working units. The value becomes t = 0.5 + 0.5 x tanh(4 x noise), which spreads it over all the stops.
- **Colour:** inside each segment between two stops, contrast moves t toward the nearer stop with a smoothstep whose width shrinks from the whole segment (contrast 0, soft clouds) to 5 % of it (contrast 1, thin sharp veins). Then the stops colour it as in Linear (midpoints, easing), and the blend style applies once at the end.
- **Pushes:** before the noise, each pixel's working point moves by a push field: 512 x 512 rg16Float over the working square, sampled bilinearly (edges clamped). The field is built on the GPU push by push, oldest first. A push's own displacement at a point is strength x 0.15 against the stroke's direction (so the colour travels along the drag), scaled by a Gaussian of the distance to the nearest segment. The radius is the brush's reach, two sigmas, and nothing moves past twice the radius. Its direction is the falloff- and length-weighted mean of the nearby segments' directions. Each later push lands on top of the earlier field: new field = own displacement + earlier field where that displacement lands, so pushes depend on their order.
- **Push list:** "Clear pushes" (`cleared()`) removes them all. Adding a 65th push merges the oldest two (their points in order, the larger radius, the mean strength), so the list never passes 64. More than 256 points are thinned evenly; a push with fewer than 2 points is dropped.
- **Seed:** moves the noise; the stops never change with it.
- **Default:** scale 0.5, swirl 0.6, detail 3, no stretch, contrast 0.45, the tones from the lightest to the darkest evenly spaced, no pushes.

**Decisions made in K2c**

- Mesh pinch: the strict test (pinch 1 drop under half of pinch 0, within 0.3 cells) holds when the neighbouring points are at pinch 0 (0.29). Among neighbours at the default pinch 0.3 it is 0.73 at boost 3 and gets worse with a larger boost (0.80 at 6, 0.94 at 10), because the boost also lifts the neighbours. The test checks the isolated case strictly and the default case as "flatter".
- Push radius is two sigmas (the visible reach), so pixels past twice the radius stay within 2 / 255.
- Push cost: before the field is built each stroke is simplified (Douglas-Peucker) to within a quarter of a field texel, and the kernel skips chunks of 4 segments whose reach box misses the texel. The renderer keeps the last fields built (after all of a recipe's pushes, and after all but the last), stored once the GPU has finished them: an unchanged recipe reuses its field, and a drag rebuilds only the live push. The cached field is the same GPU result, so images do not depend on the cache.
- Stops are from the lightest tone to the darkest, as Tiles.
- Timings (Release, full Finish, median of 5, detail 6 with 64 pushes of 256 points across the frame): 2.7 ms at 1440 x 900 with the field cached, 22 ms at 6016 x 3384, 37 ms at 7680 x 4320 (86 ms without blur). Building all 64 pushes from nothing (opening such a wallpaper) at 1440 x 900: 14 ms. Re-rendering on every drag step with 63 pushes and a live one: 2.9 ms.

## 8. Build plan (phase K, ships in 1.0, before the website and launch)

| Step | Builds | Done when |
|---|---|---|
| K0 (done) | Verify set-desktop from the sandboxed ad-hoc signed app; settle Metal vs Core Image with 6K and 8K render timings | Done: set-desktop works (section 7); renderer Metal compute (section 9, decision 6) |
| K1 | `KoppsaWallpaper` package: recipe model with tone slots, Linear and Radial, grain and dither, golden tests | Goldens match, budgets met |
| K2 | Conic and Mesh | Goldens match, budgets met |
| K2a | Aurora, Bands, Rings | Goldens match, budgets met |
| K2b | Stripes, Tiles, Dots | Goldens match, budgets met |
| K2c | Flow (with push strokes saved in the recipe) | Goldens match, budgets met |
| K3 | Saving (basic), sidebar place, Wallpapers home and empty state, palette menu, editor shell, live preview, form strip, Shuffle and Shuffle tones, Composition, Tones and Finish in the inspector, minimum window | Screens 85, 89, 90, 73 (no handles), 87 |
| K3b | Handles framework on the preview, tone picker, stops bar, Selection card | Screens 73, 84 |
| K4 | Mesh frame; handles for Linear, Radial, Conic, Aurora, Bands | Screens 73 to 78 |
| K4a | Handles for Rings, Stripes, Tiles, Dots, and Flow's push brush | Screens 79 to 83 |
| K4b | Output menu, export (5.2), set as desktop, portrait crop (5.1) | Screens 86, 91 |
| K5 | Rename, duplicate, delete and restore, persistent history, follow or freeze, palette deleted (5.3, 5.4) | Reopen gives the same image, undo included |
| K5a | Keyboard and VoiceOver (5.5), light mode, menus and command palette | Screen 88 |
| K6 | Describe it (5.6): keyword map, on-device model path with guided generation and fallback, suggested names | Screens 92, 93; the same tests pass on both paths |

## 9. Decisions (Visar, 9 Dec 2026)

1. Placement: its own sidebar place, Wallpapers, under Your library (`⌥⌘W`). Not a stage.
2. Forms in 1.0: eleven (Linear, Radial, Conic, Mesh, Aurora, Bands, Rings, Stripes, Tiles, Dots, Flow), each with direct editing on the preview (section 3).
3. Output: both export and set as desktop picture.
4. Release: ships in 1.0. Phase K runs after the current fixes and before the website (phase J) and launch.
5. Describe it (Apple Intelligence) ships in 1.0 as step K6.
6. Renderer: Metal compute (after K0), so wallpapers run on macOS 14 and the project builds without the separate Metal Toolchain.
