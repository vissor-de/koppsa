# Koppsa interaction audit

## Remaining groups

Planned on 2026-12-08 from every row still open (partial, unverified, missing), excluding the rows waiting for design values and the phase I1 update rows (Group 8; A106 and A120 also belong to I1). Main jobs first, then polish. 137 rows in 12 groups. Unverified rows say how they will be checked (logic, offscreen measurement or source tests; no window opens).

Open rows are counted with `scripts/audit-open-rows.py`: a row is closed only by its status cell (works, fixed, kept, not a conflict) or a closing note (**Fixed in commit, **Works (verified, **Kept, **Not a conflict), never by the word "works" elsewhere in its text (A16 and A85 were skipped that way until Group 15).

### Final status

Closed out on 2026-12-08 in commit "Fix Group 21 and close out the audit". All 554 rows have a status. After commit "Phase I1: update check" fixed the eight I1 rows and commit "Phase I2: release build and DMG" fixed A119, `scripts/audit-open-rows.py` counts 21 open, all waiting for design values.

| Status | Rows |
|---|---|
| works | 363 |
| fixed | 159 |
| not a conflict | 6 |
| kept | 5 |
| waiting for design values | 21 |
| deferred: not in 1.0 scope | 0 |
| **total** | **554** |

**Deferred:** none. After Group 21, every open row that was neither waiting for design values nor phase I could be closed within the rules (D37 was the only one outside Group 21, and it waits for the same values as B22 and F77).

**Waiting for design values (21):** A18, A38, B22, B82, B108, C16, D37, D65, D71, D94, E27, E66, E92, F77, F78, F79, F80, F81, F82, F83, F84. They are all light-mode colours, listed by severity in docs/notes/light-mode-colours.md (27 colours); dark mode is fully usable without them.

**Phase I rows:** the eight I1 rows (A6, A55, A106, A115, A116, A117, A118, A120) were fixed in commit "Phase I1: update check", and A119 (the DMG's install window) in commit "Phase I2: release build and DMG". None is open.

**Group 10: Iterate, the main job** (11 rows; done in commit "Fix Group 10: Iterate main job"): the track, the tone menus, shuffle, split and What's missing behave as designed.
- D13: Selected marker on track (partial, minor)
- D28: "Shuffle found nothing" notice (missing, minor)
- D33: B key (partial, minor)
- D34: Palette inspector Rename (pencil) (missing, minor)
- D46: Gamut badge (partial, minor)
- D52: Menu "Split into two" (partial, minor)
- D53: Menu "Find similar in library" (partial, minor)
- D62: Locked tone (partial, minor)
- D77: Dials, map, track or shuffle during split (partial, minor)
- D81: Try in place (partial, minor)
- D49: ⌘C (unverified, minor). Verify: test ⌘C routing: Edit > Copy and the key path must both use the Settings copy format.

**Group 11: History, branches and Compare; Iterate polish** (12 rows; done in commit "Fix Group 11: History, branches, Compare"): branching and history never drop work silently; Iterate's tight and wide layouts.
- D87: New branch in the header (partial, minor)
- D98: Gate while saving (partial, minor)
- D100: "Started branch" entry (unverified, –). Verify: unit-test describe() for the branch op: the history entry reads "Started branch …".
- D110: Version rename (double-click) (unverified, –). Verify: test the version row's rename state machine (double-tap, Return saves, esc cancels) on the model.
- D112: Entry list scrolling (partial, minor)
- D114: Editing while previewing (partial, minor)
- D95: Column buttons at 1200 (partial, minor)
- D8: Card text at min window / many tones (partial, minor)
- D20: Dials at 1200x760 (partial, minor)
- D37: Light mode hints (partial, minor)
- D67: Layout at 2500x1480 (partial, minor)
- D83: Suggestion swatch ink (partial, minor)

**Group 12: Apply and Systemize, the main job** (12 rows; done in commit "Fix Group 12: Apply and Systemize main job"): roles, failures and their fixes reach the right token.
- E6: Role bar: five role cards with menu (unverified, major). Verify: unit-test the role menu: setRole runs one history change and rebuilds the tokens.
- E4: `⇧R` key (unverified, minor). Verify: test that ⇧R works after focus moves inside Apply (key handler bound beyond onAppear focus).
- E16: "Open Systemize" / "Fix in Systemize" (partial, minor)
- E17: Density (Comfortable / Compact) (partial, minor)
- E9: "Added for contrast" / "Accent is below 3:1" markers (missing, minor)
- E48: Failure banner (count, title, Fix all) (partial, minor)
- E49: "Fix all to nearest pass" (partial, minor)
- E53: Failure inspector default (partial, minor)
- E38: Light/Dark cell re-point (unverified, minor). Verify: unit-test repoint from the Light and Dark cells for a custom ramp.
- E36: Keys after focus moves (unverified, minor). Verify: test Systemize keys after focus moves to a name field and back (key handler reachability).
- E8: Drop a swatch onto a role (missing, minor)
- E10: Reset roles, proportion bar, font pickers, hover contrast marks (missing, minor)

**Group 13: Systemize rest and Export** (12 rows, plus X1 and X2; done in commit "Fix Group 13: Systemize, Export, menus, preview guard"): the missing Systemize views and the Export dialogs' keys and errors.
- E47: Lightness curve drag (missing, minor)
- E55: Dark view: "Side by side" (missing, minor)
- E61: New token: switch ramp of a step row (partial, minor)
- E62: New token dialog scope (partial, minor)
- E63: Pick outline spacing (partial, minor)
- E64: Contrast matrix, "All contrast targets met" notices (missing, minor)
- E65: Inspectors without scroll (unverified, minor). Verify: measure the token, ramp and failure inspectors offscreen at 760 high; they fit or the inspector scrolls as one.
- E71: File tabs (unverified, minor). Verify: test selectExportFile for each format and that the CSS view shows its three tabs.
- E73: Copy (partial, minor)
- E81: Esc on done dialog (unverified, minor). Verify: test that the done dialog has a cancel action so esc closes it without focus.
- E85: Folder error trigger (partial, minor)
- E88: Dialogs while open (partial, minor)
- X1: Menus that flatten their labels (partial, minor)
- X2: Edits while an earlier state is previewed (partial, minor)

**Group 14: Your library and Recently deleted** (12 rows; done in commit "Fix Group 14: Your library and Recently deleted"): selection, keys, reorder, rename, errors and the trash.
- F5: Find similar inside Your library (missing, minor)
- F8: Single click responds at once (unverified, minor). Verify: test that a single click selects at once (the double-tap gesture moved so it does not delay single clicks).
- F9: Arrow keys move through the grid (missing, minor)
- F12: Shortcuts in the menu: ↵, ⌘D, ⇧⌘E, ⌘⌫ (partial, minor)
- F18: Name selected when rename opens (unverified, minor). Verify: test that the rename field selects its text on open (select-all on focus).
- F22: Reorder palettes in a project (missing, minor)
- F25: Empty state at the minimum window (1200 x 760) (unverified, minor). Verify: measure the Your library empty state offscreen at 1200x760; it fits or the page scrolls as one.
- F29: Store errors (move, duplicate, delete) (partial, minor)
- F33: Restore (partial, minor)
- F35: Safety of the permanent delete (partial, minor)
- F37: Empty state (missing, minor)
- F38: Select / keys (↵, ⌘⌫) (missing, minor)

**Group 15: Library and Curator** (10 rows; done in commit "Fix Group 15: Library and Curator"): browsing keys, the filter menu, the heart, and the curator flows.
- B62: Closing the menu by clicking outside (partial, minor)
- B63: Temperature "Or pick a range" (partial, minor)
- B68: Arrow keys (partial, minor)
- B69: Space shuffle (partial, minor)
- B71: Heart "Add to your library" (partial, minor)
- B85: Curate group on the Library screen (partial, minor)
- B97: Tab next suggestion, Space toggle (unverified, minor). Verify: test CuratorView key handling: Tab and Space reach the editor before focus traversal (key handler unit test).
- B100: Reject button and Delete key (partial, minor)
- B103: Near-duplicate card + "Open kp-0117" (unverified, minor). Verify: decide the target of "Open kp-0117" from doc 06 and test that the action opens it.
- B111: Collections Save failure (partial, minor)

**Group 16: Start and the doors (Topic, Image, Seed, Harmony)** (12 rows; done in commit "Fix Group 16: Start and the doors"): each door's input reads, reports failure and answers its keys.
- B11: Starting points (8 on first launch, 4 after), click copies and opens (partial, minor)
- B16: Quick drop before the file header is read (unverified, minor). Verify: test the drop delegate with a slow URL load: the drop must be accepted once the header is read.
- B24: Field shows the words as read: matched chips with their kind (partial, minor)
- B29: Category line wording (partial, minor)
- B33: 1–8 select a proposal (missing, minor)
- B37: Explain panel content (partial, minor)
- B40: esc while explaining (missing, minor)
- B52: Topic service missing (unverified, minor). Verify: test MainArea with failed proposals: it must show a message, not the bare word "Topic".
- C3: Drop elsewhere in window (partial, minor)
- C14: Extracting state (partial, minor)
- C42: Hover a tone lights its regions; hover the image pulses the nearest tone (missing, minor)
- C64: Wheel: scroll on it / type a value (missing, minor)

**Group 17: Shell: toolbar, menus, command palette, keys, windows** (12 rows; done in commit "Fix Group 17: the shell"): the toolbar, menu bar, ⌘K and tabs do what the menus say.
- A21: Toolbar buttons under the stretched title bar container (unverified, major). Verify: test the title bar container's frame against the toolbar buttons' frames from WindowChrome's layout (logic only, no window); if the container covers them, inset it so the buttons take the clicks.
- A16: A palette that fails to load (partial, minor)
- A24: Palette name: click to rename (missing, minor)
- A29: History button on-state (partial, minor)
- A51: "Every action in the app" (partial, minor)
- A62: View: Iterate to Export ⌘1-4, Light preview D, Show sidebar / inspector / history, Enter full screen ⌃⌘F (partial, minor)
- A63: View > Tone by tone (partial, minor)
- A64: Menu order Koppsa, File, Palette, View, Help (partial, minor)
- A68: No duplicate system items (Close, Show Tab Bar, Enter Full Screen) (unverified, minor). Verify: test the built NSApp.mainMenu (no window) for Close, Show Tab Bar and Enter Full Screen duplicates.
- A74: Single keys only when no text field has focus (partial, minor)
- A85: Tab bar "+" button (unverified, minor). Verify: unit-test that the AppDelegate adaptor answers newWindowForTab(_:) through the responder chain, without opening a window.
- A87: One palette per tab: opening it again brings its tab to the front (unverified, minor). Verify: test with two sessions that opening the same palette calls bringToFront on the holder and reverts the destination.

**Group 18: Shell rest: sidebar, Settings, sheets and dialogs** (9 rows; done in commit "Fix Group 18: the rest of the shell"): the remaining shell controls, Settings rows and overlay stacking.
- A88: Restored separate windows stay separate (unverified, minor). Verify: test WindowOpener's tabbingMode for restored windows against the requested ones.
- A95: General: Language (partial, minor)
- A99: Colour tab (brief): gamut, WCAG 2 only, default target, hex case, LCH, names (partial, minor)
- A13: Sidebar fits at 760 high (width ≥1320) (partial, minor)
- A19: No inner scroll areas that clip (partial, minor)
- A53: List height at 1200x760 (partial, minor)
- F48: Export done (partial, minor)
- F55: Overlays stacking (unverified, minor). Verify: test the overlay state: opening one overlay closes or blocks the others.
- F39: Removal after 30 days (unverified, -). Verify: read and test KoppsaStore's 30-day purge in the package tests.

**Group 19: Layout at 1200x760 and 2500x1480 (polish)** (12 rows; done in commit "Fix Group 19: layout polish"): no clipping at the smallest window, no stretched emptiness at the largest.
- B21: Layout at 2500x1480 (partial, minor)
- B50: Card label width at 1200 with explain (unverified, minor). Verify: measure the proposal card offscreen at 1200 with Explain open; the label must not truncate.
- B106: Editor card at 1200 wide (unverified, minor). Verify: measure the curator editor card offscreen at 1200 with five hex chips; nothing may clip.
- B107: Sidebar at 760 high in curator mode (unverified, minor). Verify: measure the sidebar offscreen at 760 high in curator mode with four recents.
- C12: Recent thumbs at 2500x1480 (partial, minor)
- C45: Fit at 1200x760 (result) (unverified, -). Verify: measure the Image door result offscreen at 1200x760 against the main panel height.
- C57: 2500x1480 (partial, minor)
- C75: 2500x1480 (partial, minor)
- E13: Preview scaling (unverified, minor). Verify: test the preview scale function at 2500x1480: it must be capped.
- E89: Inspector height at 760 (unverified, minor). Verify: measure the Export inspector offscreen at 760 with the attribute error and message lines.
- A33: Toolbar at 1200 wide (partial, minor)
- A80: Sheet at 1200x760 and 2500x1480 (unverified, minor). Verify: measure ShortcutsSheetView offscreen at 1200x760 and 2500x1480 and check no row title truncates.

**Group 20: Hover, focus and visual rules (polish)** (12 rows; done in commit "Fix Group 20: interaction polish"): card hover, focus rings, handle outlines, disabled look and card padding.
- A12: Pressed or hover feedback on sidebar and rail items (partial, minor)
- B18: Hover state on door and palette cards (unverified, minor). Verify: check after 7B (kCardHover on Start cards); a source test that StartCardStyle reads the hover state.
- B53: Hover on proposal cards (unverified, minor). Verify: check after 7B; a source test that the proposal cards use kCardHover.
- B83: Hover on library cards (unverified, minor). Verify: check after 7B (Library grid hover); a source test that Library cards use kCardHover.
- C55: Field focus stroke (unverified, minor). Verify: source and logic test that the Seed field draws the focus stroke only while focused.
- F59: Handles: no dark outline (tone-track dots) (partial, minor)
- F60: Handles: dial dot (partial, minor)
- F62: Selected tone dot ring (unverified, minor). Verify: compare the selected-dot ring with screen 45 and test its token in light mode.
- F70: Text not cramped in cards (12 or more) (partial, minor)
- F75: Disabled look for KButtonStyle (unverified, minor). Verify: test that KButtonStyle draws the disabled look when isEnabled is false.
- B23: Visual rules: shadows, caps, underline (unverified, minor). Verify: source scan of App/Start for shadows, caps and underline (the near-black window is kept, A36).
- F84: Light primary button (unverified, minor). Verify: contrast test of the light primary button against bg.panel; needs a value if it fails.

**Group 21: Light mode contrast (polish; some need your colour values)** (11 rows; done in commit "Fix Group 21 and close out the audit"): hint, faint and warn text, swatch rings and inks on light surfaces.
- B22: Light mode (44) (partial, minor)
- B82: Light mode sidebar counts (partial, minor)
- C13: Drop-zone fill (partial, minor)
- C16: Unreadable alert icon in light mode (partial, minor)
- C56: Light mode (partial, minor)
- E27: Light mode readability (partial, minor)
- E92: Light mode (partial, minor)
- F77: text.hint (sublines, counts, captions) (partial, minor)
- F82: Rename and focus ring glow.to (partial, minor)
- F83: Colours that ignore the colour scheme (partial, minor)
- E28: Rule: outlines (partial, minor)


Date: 2026-12-08. Code at commit 4e585ab. Read-only audit: no app code changed, nothing built or run, no window opened.

**Sources of truth:**
- the numbered screens in design/app;
- the boards in design/brand (Controls, Colour, Wheels, Icon);
- docs/06-screens-flows.md and docs/07-screen-design.md. Doc 07 overrides doc 06, and "Decisions taken after design" (doc 07 §9) overrides both.

**Method.** Every interactive element was traced in the code from the view to the end of its action.
- A row says **works** only when that trace was completed.
- **unverified** means the code cannot settle the question (rendering, focus, AppKit behaviour, sandbox); the row says why.
- Layout rows marked "est." are sums of KMetrics values against ShellLayout.mainContentSize, not rendered checks.
- Paths in the tables are relative to the repo.
- **Classes:** works, broken (does nothing or the wrong thing), partial, missing (designed, not built), dead end (no visible way back), unverified. **conflict** marks something built as the design draws it that breaks a rule the user stated; those need a decision, not a fix. (Corrected rule: only views that show a palette colour must be flat; UI gradients are the design.)
- **Severity:** blocker = the main job of the screen cannot be done; major = a feature is broken; minor = polish.

**Spot-checks.** The major and broken findings below were re-read in the code after the tables were written, and all held:
- A47, A28/D102, D2, D32/A61, E19, E51, F21, F36, F54, F79, B93, C24/C32 and C43.
- D2/D97 is deliberate in the code (a change at the end of a line continues it), but the Branch button is disabled at the tip of history with no reason given, so it stays "partial, major".
- C24/C32 is a gap in the last commit: `ImageDoorModel.deselect()` is never called, so Pick spot's "add a tone when none is selected" branch cannot be reached.

## Totals

Rows by class and severity, across 599 traced elements:

| Class | Blocker | Major | Minor | No issue | Total |
|---|---|---|---|---|---|
| works | 0 | 0 | 11 | 330 | 341 |
| partial | 0 | 13 | 115 | 0 | 128 |
| broken | 0 | 10 | 14 | 0 | 24 |
| missing | 0 | 17 | 31 | 0 | 48 |
| dead end | 0 | 0 | 3 | 0 | 3 |
| unverified | 0 | 4 | 39 | 6 | 49 |
| conflict | 0 | 0 | 6 | 0 | 6 |
| **Total** | 0 | 44 | 219 | 336 | 599 |

There are no blockers. On every screen the main job can be done end to end, with the gaps listed below.

Of the 44 major rows, 8 repeat an issue already counted under another screen:
- A71 and D102 = A28
- A75 and D32 = A61
- A116 = A6
- B55 = A10
- D97 = D2
- E91 = E51

That leaves **36 distinct major issues**. Nine of them are the update and install flow (A6, A55, A107, A115–A119), which the build plan schedules for phase I.

Rows per area: shell and global 121, Start/Topic/Library/Curator 111, Image/Seed/Harmony 76, Iterate 115, Apply/Systemize/Export 92, Your library/dialogs/visual/light mode 84.

## Proposed fix order

There are no blockers, so the order starts with the major issues and groups them by shared cause. Each group is at most 8 items, and the row ids point into the tables below.

**Group 1: Panels that overflow at 1200x760 (shared cause: fixed heights, no scroll).** Fixed in commit "Fix Group 1: panels fit at minimum window".
1. D66: tone by tone needs about 714 pt and gets 636.
2. D85: What's missing overflows by about 130 pt.
3. D113: the History preview overflows by about 95 pt.
4. D45: the tone inspector needs about 760 pt and gets about 640.
5. B41/B74: the inspector does not scroll (Topic Explain, Library details).
6. E58: the Systemize dark table cuts its last rows, and added tokens can never be reached.
7. D26: the shuffle row truncates; screen 49 drops "Shuffle one".
8. B65: the Library filter bar overflows at 1200–1420.

**Group 2: Commands, History and keyboard (shared cause: command routing and focus).** Fixed in commit "Fix Group 2: commands, history, branch, Esc".
1. A47: Return in the command palette types single-key actions into the field instead of running them.
2. A28/A71/D102: History (⌘Y, toolbar) shows nothing outside Iterate or with the inspector hidden.
3. D2/D97: Branch, B and New branch are disabled at the tip of history with no reason.
4. A48: "Settings…" in ⌘K sends an action macOS 14 ignores.
5. B39: hiding the inspector while Explain is open leaves the Topic cards shrunk.
6. A52/A81: the command palette and shortcuts sheet are not modal; ⌘1–4 act on the page behind.
7. D36/B46: single keys and Esc stop working after focus moves (inspector ruler; Topic thinking).
8. A15: Esc does not close Topic Explain. D57: Esc in tone by tone takes two presses.

**Group 3: Image door follow-ups.** Fixed in commit "Fix Group 3: Image door".
1. C43: no way back to the drop zone or to another file once a photo is loaded.
2. C36: Re-sample throws away locks and dragged dots, with no undo.
3. C24/C32/C33: Pick spot can't add a tone (`deselect` is never called), fails silently on a locked tone or before the pixels have loaded, and pressing a dot in pick mode picks for the previous tone.
4. C27/C29: the dot label and pick banner are dark text on a fixed dark capsule in light mode.
5. C11: Recent images may not persist under the sandbox (bookmark made after access is released).
6. C26: dot dragging on PDFs depends on ImageIO reporting a pixel size.
7. C20/C25: the photo is upscaled from a 1280 px thumbnail at large sizes, and the sampler keeps the full image in memory (about 96 MB for 24 MP).
8. C44: screen 27's pick details (who you're picking for, nearest tone with ΔE, 1 px / 5 px) are not built.

**Group 4: Apply, Systemize and Export flow.** Fixed in commit "Fix Group 4: Apply, Systemize, Export".
1. E51/E91: export never waits for failing pinned tokens, although the banner says it does.
2. E19: clicking the "Current" card in Role shuffle does nothing.
3. E5: opening Role shuffle applies a random mapping before you choose.
4. E23: the role grid has no way back and reopens when you return to Apply.
5. E59: New token opens only from a right-click on the tokens card.
6. E57: the "How dark is built" inspector comes back only by switching Light and back to Dark.
7. E80/E83: koppsa-export.json is never written; the "Don't ask again" checkbox is not built.
8. E87/F52/D51: the Export-again, Exported and Copied toasts never time out.

**Group 5: Your library, data safety and curator.** Fixed in commit "Fix Group 5: Your library and data safety".
1. F54: quit goes ahead after a failed save, so the change is lost with no alert.
2. F36: Recently deleted can't be emptied (`emptyTrash` has no caller).
3. F21: a project can't be deleted (`deleteProject` has no caller).
4. F20: an existing project can't be renamed.
5. F17: clicking away while renaming a palette leaves the field stuck open.
6. B93: the curator writes a different kp id from the one it shows.
7. B86/B110: cancelling the curator repo folder panel leaves a blank panel with no way to choose again.
8. B104: the curator "Merge" button is not built, and "Publish batch" writes nothing.

**Group 6: Light mode colours (shared cause: tokens with no light value).** Outlines fixed in commit "Group 6: light mode outlines; colour list for design"; the colour-value rows are waiting for design values, see docs/notes/light-mode-colours.md.
1. F79/D65: status.warn is about 2:1 in light mode (14 uses).
2. F81/D94/D71: compare delta, thinking dot, selected stage number, code gutter and split bracket are 1.6–1.8:1.
3. F78/A18: text.faint is 2.4:1 and text.hint 3.3:1 in light mode.
4. F80/B108: danger.text and the curator warn/error colours have no light value.
5. C72/F61: Harmony handles get a near-black 3 px outline in light mode. Fixed.
6. D16: map dot rings are near-black in light mode. Fixed.
7. E66: glow.to selection rings are faint on light backgrounds.
8. A38: the 62% dialog scrim is near-black in light mode too.

**Group 7: Missing features and inert controls.** Items 2, 3, 4 and 6 fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections"; items 1 and 5 in commit "Fix Group 7B: Add tone, seven tones, hover states".
1. A61/A75/D32: Add tone ⌘= is always disabled, and screen 56 (seven tones) is not built.
2. A10/B55: below 1320 wide the rail has no Library collections list.
3. D91/D93: Make main is disabled on Compare, and branches can't be renamed.
4. A109/A27: six Settings controls look live but ignore clicks; K controls never dim when disabled.
5. F24/F72–F74: no hover or pressed states on buttons; empty-state cards show no focus ring.
6. C47/C48: the Seed field accepts only #RGB, #RRGGBB and oklch() and never shows its error.
7. D49: ⌘C may ignore the copy format set in Settings (the handler hard-codes hex).
8. A21, E6/E38: unverified; check in the running app that the toolbar and the menu labels with swatches respond.

**Group 8: Updates and install (phase I in the build plan).**
1. A115/A55: the update check, and Koppsa > Check for updates.
2. A6/A116: the "1.1 ready" sidebar pill.
3. A117: the update sheet (screen 33).
4. A118: Download update.
5. A119: the DMG install window (screen 52).
6. A107: Settings > Updates > Check now (and the other inert Updates controls).

**Group 9: Rule conflicts. Done in commit "Fix Group 9: rule conflicts", gradient rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups".** The rule: anything that shows a palette colour (tone swatches, palette strips, colour chips, inspector and before swatches, Library and image tone cards, seed swatches) is flat, except the Iterate tone cards' sheen; the app's own UI gradients from the design are kept as drawn.
1. A37/F63–F67: UI gradients (panels, cards, buttons, glow rings, dial, fit bars): not a conflict, kept as the design draws them.
2. A36/D38/F69: bg.window #0b0b0c, the code panel #101113 and the well #131416 are near-black in dark mode: kept, the value is the user's (light-mode-colours.md).
3. C58/F68: swatch strips touched (spacing 0): fixed, 2 pt apart.
4. B49/B81/B105/C54/C74/F30/F71: inner scroll boxes: fixed, each page scrolls as one.

Everything else is minor polish, listed per screen in the tables below.


Read-only code trace, 2026-12-08. Nothing was built or run. "works" means the path was traced from the view to the model/router end. File paths are relative to App/ unless they start with design/ or docs/.

## Sidebar and navigation

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A1 | Views: Start, Library, Your library, with counts | doc 07 §3; screen 02 (412, 11) | Buttons set `session.destination` (Shell/SidebarView.swift:153-173). Counts come from SidebarModel.reload (Shell/SidebarModel.swift:158-165) and services.libraryCount (Shell/ShellView.swift:267) | works | — |
| A2 | Recently deleted item | H14a decision (not drawn) | Fourth view with its count (SidebarModel.swift:46,51; SidebarView.swift:148) → `.recentlyDeleted` → RecentlyDeletedView (Shell/MainArea.swift:46-47) | works | — |
| A3 | Doors with ⌥⌘ glyphs | doc 07 §3; screen 02 | SidebarView.swift:175-199. Glyphs come from SidebarItem.shortcut (SidebarModel.swift:90-99) | works | — |
| A4 | Recent: last four, strip, age | doc 07 §3 (four); screen 02 | `KMetrics.Shell.recentCount = 4` (DesignSystem/Metrics.swift:347). Rows call SidebarModel.open (SidebarModel.swift:167-169). Age format at :22-32 | works | — |
| A5 | Settings footer with ⌘, | doc 07 §3 | `openSettings()` env action (SidebarView.swift:183-186), so it works on macOS 14+ | works | — |
| A6 | "1.1 ready" pill replaces ⌘, when an update is ready | doc 07 §3, §6.8; screen 33 | Not built. No update state anywhere (planned in build plan I1) **Fixed in commit "Phase I1: update check": cause: there was no update state, so the Settings row always showed ⌘,. Fix: UpdateChecker (App/Services/UpdateChecker.swift) knows a newer release; while one is known and Later was not pressed for it, the sidebar's Settings row shows UpdatePill ("1.1 ready", the glow border, the peach dot) in place of ⌘, and clicking it opens the update sheet. With the sidebar hidden or the icon rail shown, the same pill sits at the left of the toolbar's right group (UpdateCheckTests.thePillAndMenuItemsAppearOnlyWhenNewer, laterHidesThePillUntilANewerRelease).** | fixed | major |
| A7 | Filled item follows the route, for every destination | brief; doc 07 §3 | `SidebarItem.selection(for:recent:)` covers all 11 Destination cases (SidebarModel.swift:120-134). It is derived, never stored, and the sidebar (:78) and the rail (:231) both use it. A palette that is not in Recent fills Your library | works | — |
| A8 | Library mode sidebar: views and collections, no doors, recent or Settings | screen 07 (draws no Doors or Settings) | SidebarView.swift:79-90. The Curate group is also dropped there, so curator items are not reachable from the Library sidebar | works | — |
| A9 | Icon rail below 1320 wide | doc 07 §1, §3; screen 50 | ShellLayout.swift:14-16 and ShellView.swift:44-52. 64 wide (Metrics.swift:322) | works | — |
| A10 | Library collections at rail width | screen 07 collections list; min window 1200 is always rail | The rail has no collections list (SidebarView.swift:223-272). Below 1320 the editorial collections (Lakes, Mountains…) can only be reached through ⌘K **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the rail has no collections list; below 1320 wide the Library page now shows the collections as a wrapping row of chips over the filters (LibraryCollectionChips), and a chip selects the collection as its sidebar row does.** | partial | major |
| A11 | Rail tooltips | doc 07 (name as tooltip) | `.help(item.title)` / `.help(p.name)` (SidebarView.swift:261, 289) | works | — |
| A12 | Pressed or hover feedback on sidebar and rail items | none drawn; Controls board | NavItemStyle ignores `configuration.isPressed` and has no hover state (SidebarView.swift:27-51), so a click gives no feedback until the route changes **Works (verified in commit "Fix Group 20: interaction polish"): Group 7B gave NavItemStyle the row rule: it reads configuration.isPressed and hover into KRowBackground (one surface step on hover, two on press, none on the selected item or when disabled), and every sidebar and rail item uses it via navItem (Group20Tests.a12).** | works | minor |
| A13 | Sidebar fits at 760 high (width ≥1320) | doc 06 §9 (nothing clipped) | No ScrollView. Contents are about 665 of 668 pt at 1440x760 (Metrics.swift:325-357). With curator mode on, the Curate group (~110 pt) overflows and Settings is pushed off or compressed **Fixed in commit "Fix Group 18: the rest of the shell": cause: the sidebar had no scroll, so curator mode's Curate group pushed Settings off at 760 high. Fix: the sidebar fits with Settings at its foot, and when it cannot it scrolls as one (FitOrScroll), Settings after the last group.** | partial | minor |
| A14 | Every page has a visible way back | brief; doc 06 §3 | The sidebar or rail is on every destination (ShellView.swift:48-53). With the sidebar hidden, the toolbar toggle stays (ToolbarView.swift:16). Overlays have close paths: the sheet's X (Commands/ShortcutsSheetView.swift:58), scrim taps (CommandPalette.swift:269; ShortcutsSheetView.swift:16), Compare "Done comparing" (Iterate/IterateView.swift:217). No dead end found | works | — |
| A15 | Esc closes sheet or preview, everywhere | doc 07 §7.1 | Handled on Iterate (IterateView.swift:535 → Session/PaletteSession+Tone.swift:466-477), Apply role shuffle, Systemize, Library, Your library, Image pick, Topic while running, the sheet and the palette. Topic explain (screen 05) ignores Esc (Topic/TopicView.swift:75-97); only E or its X close it **Fixed in commit "Fix Group 2: commands, history, branch, Esc": Esc lived in per-view handlers that needed focus; one window-level Esc closes the topmost thing first (palette or sheet, dialog, popover or field, page mode, selection), one level per press, on every screen.**| fixed | minor |
| A16 | A palette that fails to load | — | If the file exists but fails to decode, the session stays on `.palette` and MainArea shows the bare placeholder word "Iterate" (MainArea.swift:55; Session/PaletteSession+Document.swift:91-93). There is no message, though the sidebar still works **Fixed in commit "Fix Group 17: the shell": cause: a palette file that exists but cannot be decoded left the window on the palette with the bare stage name. Fix: the session marks the palette as unreadable and the main panel shows screen 34's pattern: "This palette could not be opened" with what to do; leaving or retrying clears it.** | partial | minor |
| A17 | Image dropped anywhere opens the Image door | doc 06 §7.1; screen 03 | `.onDrop` on the whole shell (ShellView.swift:99) → ImageDropDelegate (Start/ImageDrop.swift:66-91) → ImageDrop.receive | works | — |
| A18 | Light mode readability of sidebar text | brief (light tokens) | text.hint #86888e on panel #fbfbfb is 3.42:1 (group headers, counts, Settings notes and footers, 12 px). text.faint #a1a3a8 is 2.44:1 (door shortcuts, recent ages, stage numbers). Dark text.faint is 2.5:1 (DesignSystem/Colors.swift:134,188) **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| A19 | No inner scroll areas that clip | doc 06 §9 | The Library sidebar's collections list is its own ScrollView that clips at its edge (Library/LibraryInspector.swift:146-156) **Fixed in commit "Fix Group 18: the rest of the shell": cause: the Library sidebar's collections list was its own scroll box that clipped at its edge. Fix: the inner box is gone; the whole Library sidebar scrolls as one past what fits.** | partial | minor |

## Window chrome and toolbar

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A20 | Toolbar row 56 high, traffic lights 20 from the left, centred | doc 07 §3; screens 02, 49 | The title bar container is stretched to 56 and the buttons are placed (Shell/WindowChrome.swift:73-92), re-placed on resize, key and full-screen exit (:54-63) | works | — |
| A21 | Toolbar buttons under the stretched title bar container | — | The container is resized over the whole 56 pt row (WindowChrome.swift:80-84). Whether AppKit's title bar view passes clicks through to the SwiftUI buttons below it cannot be confirmed without running **Fixed in commit "Fix Group 17: the shell": cause: checked per the plan: the title bar container was stretched over the whole 56 pt row at full width, so it lay above every toolbar button (Group17Tests.a21 compares its frame with the buttons' start). Fix: the container keeps the row's height but ends where the toolbar's first button starts (just past the traffic lights); with the tab bar showing it keeps the window's width, since the tab bar lives in it.** | unverified | major |
| A22 | Sidebar toggle | doc 07 §3 | ToolbarView.swift:16 → `toggleSidebar` (Session/PaletteSession.swift:277). Kept in SceneStorage (ShellView.swift:208) | works | — |
| A23 | Symbol, palette name, mini strip, Saved | doc 07 §3; screen 13 | ToolbarView.swift:17-44, `.allowsHitTesting(false)`, so the drag area gets the clicks | works | — |
| A24 | Palette name: click to rename | doc 06 §2 (doc 07 §3 does not repeat it) | Not interactive (ToolbarView.swift:44) **Fixed in commit "Fix Group 17: the shell": cause: the toolbar's name was plain text. Fix: a click opens the rename field in place (the inspector's and Your library's field): Return or a click away saves through the store's name rule, esc cancels, a refused name says why in the info toast.** | missing | minor |
| A25 | Stage switcher, centred, only with a palette open | doc 07 §3 | `showsStageSwitcher` = `canChangeStage` (PaletteSession.swift:267-268). Segments set `session.stage` (DesignSystem/Controls/KStageSwitcher.swift:56), with ← → Home End keys | works | — |
| A26 | Undo / Redo | doc 07 §3, §7.1 | ToolbarView.swift:54-57 → `session.undo()` / `redo()`. They are disabled when nothing can be undone | works | — |
| A27 | Disabled look of icon buttons and inactive controls | Controls board | KIconButtonBody and the other K styles never read `isEnabled` (DesignSystem/Controls/KButtonStyle.swift:179-201; grep finds no isEnabled in DesignSystem). Whether SwiftUI dims custom-styled disabled buttons by itself could not be confirmed **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the K styles never read isEnabled; KButtonBody, KIconButtonBody, KToggle and KSegmented now draw at 40% when disabled (KMetrics.Control) and the toggle ignores clicks.** | unverified | minor |
| A28 | History button / ⌘Y shows the history panel | doc 07 §7.1 (anywhere); screen 26 | `toggleHistory` only sets `historyOpen` (Session/PaletteSession+History.swift:303-317). The panel is drawn only on the Iterate stage (ShellView.swift:78-88), only when the inspector is visible (:25), and opening it does not show the inspector. On Apply, Systemize or Export, or with the inspector hidden, nothing appears, while the menu item shows a check **Fixed in commit "Fix Group 2: commands, history, branch, Esc": the history panel was drawn only in Iterate's inspector; it is now the inspector on every stage, and opening History shows the inspector.**| fixed | major |
| A29 | History button on-state | screen 26 | The on-state is an accessibility trait only (ToolbarView.swift:60). Nothing visible marks it as on **Fixed in commit "Fix Group 17: the shell": cause: History's on-state was an accessibility trait only. Fix: a plain icon button that is on keeps its hover fill at rest (one step further on hover and press) and draws its icon in text.primary; History is on while its panel is open.** | partial | minor |
| A30 | Search pill ⌘K | doc 07 §3 | ToolbarView.swift:62-64 → `commandPaletteOpen` → ShellView.swift:192 → openCommandPalette (:280-323) | works | — |
| A31 | Inspector toggle | doc 07 §3 (⌥⌘0) | ToolbarView.swift:65 → `toggleInspector`. The column shows per showsInspector (ShellView.swift:24-40) | works | — |
| A32 | Drag the window by the empty toolbar; double-click zooms | macOS title bar behaviour | WindowDragArea (WindowChrome.swift:98-118) reads AppleActionOnDoubleClick | works | — |
| A33 | Toolbar at 1200 wide | screen 49 | The switcher is fixedSize (~437 pt) and the left group's fixed parts take ~266 pt, so the palette name gets ~90 pt and truncates for names longer than about 12 characters (ToolbarView.swift:26) **Fixed in commit "Fix Group 19: layout polish": cause: the toolbar's left and right groups each took half the width around the centred switcher, so at 1200 the left group got about 347 and the name about 72 to 90. Fix: ToolbarRowLayout keeps the switcher centred while the left part fits beside it and otherwise moves it right, never past what the right part needs; at 1200 a 27-letter name fits whole (the toolbar's own width is under the row's 1164) (Group19Tests.a33).** | partial | minor |
| A34 | Minimum 1200x760, default 1440x900 | doc 07 §1 | `.frame(minWidth:minHeight:)` (ShellView.swift:194), contentMinSize (WindowChrome.swift:53), defaultSize (KoppsaApp.swift:48-49) | works | — |
| A35 | Shell at 2500x1480 | brief | Sidebar 232 and inspector 320 are fixed, the main panel flexes and the toolbar groups flex equally. Nothing in the shell scales without limit | works | — |
| A36 | No near-black backgrounds in dark mode | user rule | bg.window is #0b0b0c (Colors.swift:127), visible in the 12 pt gutters and behind the toolbar. Panels are #151618 **Kept: window background #0b0b0c was decided for Koppsa; value change is the user's, see light-mode-colours.md.** | partial | minor |
| A37 | Palette colours flat; gradient on a palette colour only on Iterate tone cards (rule corrected) | user rule | The shell uses gradients elsewhere: the selected nav fill (DesignSystem/Gradients.swift:92), the panel washes (DesignSystem/Surfaces/KSurfaces.swift:113-130, also in Settings and the sheet), key caps (ShortcutsSheetView.swift:123-126), the stage switcher primary fill, and the About icon (Settings/AboutView.swift:43). The design draws them, so the rule and the design disagree and need a decision **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | works | minor |
| A38 | Dialog scrim in light mode | light tokens | dialog.scrim is rgba(5,5,6,0.62) in both modes (Colors.swift:312), so there is a heavy near-black veil over light UI behind ⌘K and ⌘/ **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| A39 | No drop shadows, underlines or all-caps tracked labels | doc 06 §9 | None found in Shell, Commands or Settings (grep shadow/underline/textCase) | works | — |

## Command palette

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A40 | Opens over a scrim 120 from the top, field focused | screen 24; doc 06 §4.13 | Commands/CommandPalette.swift:264-278 (focus on appear), overlay at ShellView.swift:182-184 | works | — |
| A41 | Empty query: runnable actions in menu order with keys and "4 unlocked" | screen 24 | CommandPalette.swift:50-57, 166-168, 217-221 | works | — |
| A42 | Matching, 600-weight highlight, groups Actions / Palettes / Collections / Topic | screen 24 | Ranking at CommandPalette.swift:146-199. Group headings at :339-354, the title bolding at :393-402 | works | — |
| A43 | Colour value offers Use as seed / Find in library / Add as tone | doc 06 §4.13 | CommandPalette.swift:169-178 → router (Commands/KoppsaMenus.swift:270-276) → consumed by SeedDoorView.swift:52, LibraryView.swift:47-66 and `addTone` (KoppsaMenus.swift:296-299) | works | — |
| A44 | Search topic "…" | doc 06 §4.13 | `pendingTopicText` → TopicView.swift:49-59 runs it | works | — |
| A45 | Open a palette (Your library or Library) and open a collection | doc 06 §4.13 | Your library by UUID → destination. Library ids → `library.open(id, factory:)`. Collections → `library.select(ref)` (ShellView.swift:304-319; KoppsaMenus.swift:277-279) | works | — |
| A46 | ↑ ↓ move, hover selects, click runs | screen 24 footer | CommandPalette.swift:326-327, 351-352 | works | — |
| A47 | ↵ / ⌘↵ run a single-key action (the shuffles, Lock, Remove tone, What's missing, New branch, Pick from screen, Light preview, Role shuffle) | screen 24 (shuffles are the headline rows) | `run()` → CommandRouter.perform → `forwardToText(id)` (KoppsaMenus.swift:154-170) runs inside the Return keyDown while the palette's field editor is still first responder. So it types " ", "l", "w", "b", "i", "d" or "R", or deletes a character, into the closing field and returns without running the command. Clicking the row works **Fixed in commit "Fix Group 2: commands, history, branch, Esc": the palette's Return ran the row through the menu path, which types single-key shortcuts into a focused text field; palette rows now run with forwardKeys false, and single-key commands are disabled while the palette is open.**| fixed | major |
| A48 | "Settings…" row | menu parity | `systemAction(.settings)` sends `showSettingsWindow:` (KoppsaMenus.swift:235). With the deployment target at macOS 14 (project.yml:5), SwiftUI no longer answers that selector (it logs "use SettingsLink"), so the row most likely does nothing. The sidebar uses `openSettings` and works. Not run **Fixed in commit "Fix Group 2: commands, history, branch, Esc": showSettingsWindow: is ignored on macOS 14; Settings now goes through SwiftUI's openSettings, from the menu and the ⌘K row.**| fixed | minor |
| A49 | Esc closes and clears; scrim click closes | screen 24 | CommandPalette.swift:331-333 (field focused) and :269 | works | — |
| A50 | Footer and result count | screen 24 | CommandPalette.swift:404-418 | works | — |
| A51 | "Every action in the app" | doc 06 §4.13 | Only the menu commands plus Role shuffle (CommandPalette.swift:217-221). View-only actions (New set, Explain, Pin, Next failing token, Copy hex) are not offered **Fixed in commit "Fix Group 17: the shell": cause: the command palette listed only the menu commands and Role shuffle. Fix: it also offers the screens' own actions when they can run (Open tone by tone, Copy hex, Copy as LCH, New set, More like the selected, Explain, Pin token to its step, Next failing token), and the router runs them as their keys do.** | partial | minor |
| A52 | Palette is modal | — | Menu shortcuts keep working under it: ⌘1-4 and ⌥⌘T change the page behind while the palette stays open (no guard in KoppsaMenus.swift:412-414) **Fixed in commit "Fix Group 2: commands, history, branch, Esc": menu shortcuts stayed enabled under the palette; while the palette or the shortcuts sheet is open only Quit, Hide, Close, Full screen, Undo and Redo reach the window, and focus returns to where it was when it closes.**| fixed | minor |
| A53 | List height at 1200x760 | doc 06 §9 (inner scroll) | The list is an inner ScrollView capped at about 464 pt (~10 rows) (CommandPalette.swift:271-289), so it clips at its edge. This is acceptable for a palette but it is the pattern the rule names **Kept (in commit "Fix Group 18: the rest of the shell"): the command palette's result list is the one list that scrolls inside its panel, as macOS search palettes do (decided); its height is what the window leaves under the field less room for the footer, so the panel stays inside the window at 1200x760 with at least eight rows, and the selection scrolls into view (Group18Tests.a53).** | kept | minor |

## Menu bar

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A54 | Koppsa > About Koppsa | screen 71; doc 07 §8 | Replaces appInfo and opens the "about" Window (KoppsaMenus.swift:318-320; KoppsaApp.swift:62-66) | works | — |
| A55 | Koppsa > Check for updates… | screen 71 | Always disabled (KoppsaMenus.swift:98-99), TODO(I1) **Fixed in commit "Phase I1: update check": cause: the item was disabled until the update check existed. Fix: Koppsa > Check for updates… checks at once: a newer release opens the update sheet, otherwise a toast says "Koppsa is up to date" or "Couldn't check right now". While a newer release is known the Koppsa menu also has Download update, and the command palette offers both (UpdateCheckTests.thePillAndMenuItemsAppearOnlyWhenNewer).** | fixed | major |
| A56 | Koppsa > Settings… ⌘, / Hide / Hide others / Quit | screen 71 | Settings and Quit are the system items (SwiftUI Settings scene). Hide ⌘H and Hide others ⌥⌘H are at KoppsaMenus.swift:323-326. Quit flushes every window first (KoppsaApp.swift:98-100) | works | — |
| A57 | File > New from topic / image / seed colour / harmony | screen 71 | ⌥⌘T/I/S/R → destination (KoppsaMenus.swift:174-177) | works | — |
| A58 | File > Open recent | screen 71 | Submenu of the 10 newest (KoppsaMenus.swift:384-390; ShellView.swift:270) → `.palette(id)` | works | — |
| A59 | File > Save version ⌘S, Duplicate ⌘D, Export again ⇧⌘E, Export…, Close ⌘W | screen 71; doc 07 §7.1 | KoppsaMenus.swift:183-194, 227, 239. Duplicate also works on a Your library selection (:109-111) | works | — |
| A60 | Palette menu: shuffles, Lock, Split, Remove, What's missing, New branch, Compare, Pick from screen, Find similar | screen 71 | Each runs a session action (KoppsaMenus.swift:195-205), enabled only when it can run (:115-124). Single-key items forward the key to a focused text field (:154-166) | works | — |
| A61 | Palette > Add tone ⌘= | screen 71; doc 07 §7.2 | Always disabled (KoppsaMenus.swift:100-101) because the "Add tone from" flows are not built. It is still listed on the shortcuts sheet **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": Add tone was disabled because it had no colour source; it now adds What's missing's top suggestion (else the middle of the widest lightness gap) as one undoable change, unnamed so the namer names it, unlocked and selected. It is disabled at 7 tones ("7 tones is the most").** | missing | major |
| A62 | View: Iterate to Export ⌘1-4, Light preview D, Show sidebar / inspector / history, Enter full screen ⌃⌘F | screen 71 | Toggles show a check (KoppsaMenus.swift:391-394). Show history inherits A28. "Enter full screen" never changes to "Exit full screen" (:54) **Fixed in commit "Fix Group 17: the shell": cause: the full screen item's title was fixed. Fix: the window's chrome follows entering and leaving full screen, and View's item reads "Enter full screen" or "Exit full screen".** | partial | minor |
| A63 | View > Tone by tone | not on screen 71 or doc 07 §8 | Extra item (KoppsaMenus.swift:51) **Fixed in commit "Fix Group 17: the shell": cause: View listed Tone by tone, which screen 71 does not draw. Fix: removed from View; the tone's menu and the command palette ("Open tone by tone") keep it.** | partial | minor |
| A64 | Menu order Koppsa, File, Palette, View, Help | screen 71 | CommandMenu("Palette") lands after View (KoppsaMenus.swift:358-368), and macOS adds Edit and Window **Fixed in commit "Fix Group 17: the shell": cause: SwiftUI puts a CommandMenu after View. Fix: the menu bar is tidied at launch and after every item AppKit or SwiftUI adds: Palette moves right before View. Edit and Window stay (macOS keeps text editing and the window list there).** | partial | minor |
| A65 | Help: Search, Keyboard shortcuts ⌘/, Koppsa guide, Send feedback | screen 71 | Help is replaced at KoppsaMenus.swift:370 and the system adds the search field. The guide and feedback URLs (koppsa.com/guide, /feedback; :21-22) were not checked for being live | works | — |
| A66 | Edit > Undo / Redo | doc 07 §7.1 | They reach the palette history, or a text field when one is focused (KoppsaMenus.swift:337-354) | works | — |
| A67 | Menus with Settings or About in front | — | Only the window-free items are enabled (KoppsaMenus.swift:428-431). ⌘W closes the dialog window | works | — |
| A68 | No duplicate system items (Close, Show Tab Bar, Enter Full Screen) | screen 71 | NSFullScreenMenuItemEverywhere is false (KoppsaApp.swift:79). Whether the system's own Close or the tab items sit beside Koppsa's could not be confirmed without running **Fixed in commit "Fix Group 17: the shell": cause: AppKit adds its own Enter Full Screen, Close and tab items as windows come and go; the test host has no Koppsa menu bar, so the plan's check runs on a menu bar built as SwiftUI and AppKit build it. Fix: the same tidy removes any system item (toggleFullScreen:, performClose:, toggleTabBar:, toggleTabOverview:) whose title Koppsa's own items or an earlier system item already have, and the separators it leaves.** | unverified | minor |

## Keyboard shortcuts

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A69 | One table drives the menus, sheet and palette | doc 07 §7 | Commands/Shortcuts.swift:190-248 matches doc 07 §7.1-7.3 key for key | works | — |
| A70 | Anywhere: ⌘K ⌘/ ⌘, ⌘Z ⇧⌘Z ⌘S ⌘N ⌘T ⌘D ⌘W ⇧⌘E ⌘1-4 ⌃⌘S ⌥⌘0 ⌃⌘F | doc 07 §7.1 | Menu items plus the toolbar pill (⌘K) and the system Settings item (⌘,) | works | — |
| A71 | ⌘Y History | doc 07 §7.1 | Bound, but see A28 **Fixed in commit "Fix Group 2: commands, history, branch, Esc": same cause as A28; ⌘Y, the toolbar, the menu and the ⌘K row open History on all four stages with a palette and are disabled without one.**| fixed | major |
| A72 | ⌥⌘L Library | doc 07 §7.1 (no menu draws it) | A hidden window button (ShellView.swift:186-191) → CommandRouter → `.library`. The same hidden-button trick is used for ⌘F (Library/LibraryView.swift:42-44) | works | — |
| A73 | I Pick from screen, anywhere | doc 07 §7.1 | KoppsaMenus.swift:247-262: Pick spot in the Image door, otherwise the loupe → Seed door | works | — |
| A74 | Single keys only when no text field has focus | doc 07 §7 | Menu-bound keys are forwarded to the field (KoppsaMenus.swift:154-166). Forwarding ignores Caps Lock (inserts the table's lower case) and bypasses input-method composition (:161-162) **Fixed in commit "Fix Group 17: the shell": cause: a single menu key pressed in a text field was re-typed from the shortcut table's character. Fix: the key event itself goes to the field through interpretKeyEvents, so Caps Lock, the layout and input-method composition apply; keys with ⌘ or ⌃ are never typed.** | partial | minor |
| A75 | ⌘= Add tone | doc 07 §7.2 | Dead (A61) **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": ⌘= now runs Add tone (A61).** | missing | major |
| A76 | Shortcuts sheet opens from ⌘/ and Help | screen 37 | `session.shortcutsSheetOpen` → overlay (ShellView.swift:176-180; KoppsaMenus.swift:215) | works | — |
| A77 | Sheet: title, subtitle, four columns of groups and rows | screen 37 | ShortcutsSheetView.swift:27-108 and ShortcutSheet.columns (Shortcuts.swift:296-338) match the screen's labels | works | — |
| A78 | Find a shortcut | screen 37 | Filters on title or keys, accent-folded (Shortcuts.swift:341-354) | works | — |
| A79 | Close: X, scrim, Esc | screen 37 | ShortcutsSheetView.swift:58-67, 16, 24, 81 | works | — |
| A80 | Sheet at 1200x760 and 2500x1480 | screen 37; brief | Width is min(1240, window − 48) (ShortcutsSheetView.swift:18), so about 250 pt per column at 1200. Row titles are fixedSize (:98) with no scroll; the estimated ~620 pt height fits 760. Overflow on long rows could not be measured **Works (verified in commit "Fix Group 19: layout polish"): measured offscreen: the sheet's own width (every column's longest row, titles fixed, key caps) is 936, within its 1152 frame at 1200 and 1240 at 1440 and 2500; its height is 609, within 760 less the margins (Group19Tests.a80).** | works | minor |
| A81 | Sheet is modal | — | Once the find field loses focus, menu single keys (Space, L, D…) act on the page behind the sheet **Fixed in commit "Fix Group 2: commands, history, branch, Esc": same cause as A52; single keys go to the sheet's field and never act on the page behind.**| fixed | minor |

## Windows and tabs

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A82 | ⌘N new window at Start | screen 72; doc 07 §1 | KoppsaMenus.swift:225 → WindowOpener.request (Shell/WindowOpener.swift:29-32) → `openWindow(id:"main")` (ShellView.swift:202-204) → attach (:43-62) → Start (WindowChrome.swift:44-47) | works | — |
| A83 | ⌘T new tab in the front window | screen 72 | `parent.addTabbedWindow(window, ordered: .above)` (WindowOpener.swift:50-55) | works | — |
| A84 | Tab title is the palette or page name | screen 72 | `window.title = session.windowTitle` (WindowChrome.swift:16-20; PaletteSession+Document.swift:433-436) | works | — |
| A85 | Tab bar "+" button | screen 72 (native tabs) | `newWindowForTab(_:)` lives on the adaptor AppDelegate (KoppsaApp.swift:84-86). Whether SwiftUI's wrapper delegate exposes it to the responder chain, and so whether the + shows and works, could not be confirmed **Fixed in commit "Fix Group 17: the shell": cause: checked per the plan: the adaptor answers newWindowForTab(_:), but SwiftUI's wrapper delegate is what sits in the chain, so whether the + finds it is not certain. Fix: each window gets a responder after it in its chain that answers newWindowForTab(_:) with a new tab at Start for that window (as ⌘T); the adaptor's method stays.** | unverified | minor |
| A86 | Each tab has its own session, stage and history | screen 72 caption | `@State session` per ShellRoot plus SceneStorage (ShellView.swift:125-130) | works | — |
| A87 | One palette per tab: opening it again brings its tab to the front | doc 07 §1 | The destination reverts and calls `other.bringToFront` (PaletteSession.swift:103-111). `bringToFront` is only set if `session` is already assigned when `viewDidMoveToWindow` first runs (WindowChrome.swift:35-43); if updateNSView comes later, the call does nothing and the click looks ignored **Fixed in commit "Fix Group 17: the shell": cause: bringToFront was set only if the session was there when the view first joined its window. Fix: the chrome view connects the session whenever it arrives (bring-to-front, close guard, the requested start), and bringToFront looks up the window when it is called; the two-session test checks the holder comes to the front and the destination reverts.** | unverified | minor |
| A88 | Restored separate windows stay separate | — | Every window not explicitly requested gets `tabbingMode = .preferred` (WindowOpener.swift:45-47), so after relaunch they may merge into one tabbed window **Fixed in commit "Fix Group 18: the rest of the shell": cause: checked per the plan: a window nobody asked for (restored at launch) got tabbingMode .preferred, so restored separate windows could join one tab group. Fix: such a window now follows the Mac's own setting (.automatic) and macOS restores the tab groups it saved; ⌘T's windows prefer the group, ⌘N's keep out of it (WindowOpener.tabbingMode).** | unverified | minor |
| A89 | Closing a window or quitting writes pending changes | doc 08 §5.2 | ShellView.swift:207; OpenSessions.terminate (PaletteSession+Document.swift:463-470) | works | — |

## Settings

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A90 | Opens from ⌘, / sidebar / rail | doc 07 §6.9 | Settings scene (KoppsaApp.swift:55-59), `openSettings` (SidebarView.swift:184, 266). The ⌘K row is broken (A48) | works | — |
| A91 | Tabs General / Colour / Export / Updates and the title | doc 07 §6.9; screens 30, 25, 31, 32 | Settings/SettingsView.swift:41-75. Height follows the tab (fixedSize, contentSize resizability) | works | — |
| A92 | Window chrome: traffic lights placed, no title text | screens 30-32 | DialogWindowChrome (WindowChrome.swift:124-195). `isMovableByWindowBackground = true` (:167); drags on segmented controls were not checked | works | — |
| A93 | General: Appearance System / Dark / Light | screen 30 | KSegmented → `appearance` → NSApp.appearance, tracked live (Settings/AppSettings.swift:179-206) | works | — |
| A94 | General: At launch Start / Last palette | screen 30 | ShellView.swift:249-264 and 240-245 (newest palette if none restored) | works | — |
| A95 | General: Language | screen 30 (English with chevron) | Drawn as a dropdown well with a chevron but it is plain text, not a control (SettingsView.swift:92, 279-288). It looks clickable **Fixed in commit "Fix Group 18: the rest of the shell": cause: the row drew screen 30's dropdown but was plain text, so it looked clickable. Fix: it is drawn switched off (the disabled opacity) with its reason as a tooltip: English only for now, it will follow the Mac when more languages come.** | partial | minor |
| A96 | General: Topic engine status | screen 30 | SettingsView.swift:95-105 | works | — |
| A97 | General: Where palettes live + Show | screen 30 | Show reveals the store root in Finder (SettingsView.swift:107-116). The path well also has a chevron that does nothing | works | — |
| A98 | General: Show all tips again | screen 30 | Removes the dismissed key (AppSettings.swift:257-259). Whether the open Topic notice re-reads it live was not checked | works | — |
| A99 | Colour tab (brief): gamut, WCAG 2 only, default target, hex case, LCH, names | screen 25; doc 07 §9.3 | Stored and read. Hex case and LCH reach only the Iterate cards and Copy (Iterate/IterateView.swift:43-44; PaletteSession+Tone.swift:485). Default target is used only for new tokens (PaletteSession+Failures.swift:421) **Fixed in commit "Fix Group 18: the rest of the shell": cause: hex case and Show LCH reached only the Iterate cards and Copy. Fix: the tone inspector (hex row and its copy, the LCH row only with Show LCH), Compare's strips, the history preview's swatches, What's missing, Systemize's step inspector and Apply's made colours show hex in Settings' case. Default target stays for new tokens only, the one place a target is chosen (existing tokens keep their own).** | partial | minor |
| A100 | Export: Default preset | screen 31 | Inactive, TODO(design) (SettingsView.swift:163-164) **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the app has no app-wide default preset (presets live with each palette), so the control was removed from Settings.** | missing | minor |
| A101 | Export: Default folder + Choose | screen 31 | NSOpenPanel → `exportFolder` → the export destination for palettes not yet exported (SettingsView.swift:166-176; PaletteSession+Export.swift:125) | works | — |
| A102 | Export: Colour format / Dark mode switch / Ramps | screen 31 | Feed `exportDraft` for palettes without their own preset (AppSettings.swift:211-224; PaletteSession+Export.swift:117) | works | — |
| A103 | Export: Token names kebab / camel | screen 31 | Inactive, fixed at kebab-case (SettingsView.swift:184-189) **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the exporters write kebab-case only, so Token names was removed from Settings.** | missing | minor |
| A104 | Export: Comments in files | screen 31 | Inactive, shown "on" (SettingsView.swift:196-199) **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the exporters write no contrast comments, so Comments in files was removed from Settings.** | missing | minor |
| A105 | Updates: version line and library line | screen 32 | SettingsView.swift:218, 244-247 | works | — |
| A106 | Updates: "You are up to date. Checked today at…" | screen 32 | Omitted, TODO(I1) (SettingsView.swift:216-217) **Fixed in commit "Phase I1: update check": cause: Settings > Updates had no check to report on. Fix: the version card shows the last result under "Koppsa 1.0 (14)" ("Koppsa is up to date. Checked today at 20:58.", "Koppsa 1.1.0 is available. …", or "Couldn't check right now." after a failed Check now) with a Check now button, and a Check automatically toggle ("Once a day, in the background.", on by default) sits above Library. No channel control (UpdateCheckTests.theTextsReadAsDrawn, settingsHasCheckNowAndCheckAutomaticallyButNoChannel).** | fixed | minor |
| A107 | Updates: Check now | screen 32 | `Button {}`, inactive (SettingsView.swift:221-229) **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": there is no update check yet (Group 8), so Check now was removed from Settings; it returns with the update check.** | missing | major |
| A108 | Updates: Check automatically / Channel | screen 32 | Inactive constants (SettingsView.swift:234-241) **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": there is no update check yet (Group 8), so Check automatically and Channel were removed from Settings.** | missing | minor |
| A109 | Inactive controls look inactive | Controls board | `.inactive()` = disabled + no hit testing (SettingsView.swift:305), and no K control reads `isEnabled`. Six controls (A100, A103, A104, A107, A108) look live and ignore clicks without explanation **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the six dead controls were drawn with .inactive(); the controls for missing features are removed (A100, A103, A104, A107, A108) and every K control dims when disabled (A27).** | partial | minor |

## About

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A110 | Opens from Koppsa > About and from ⌘K | screen 70 | `openWindow(id:"about")` (KoppsaMenus.swift:319; ShellView.swift:303) | works | — |
| A111 | Icon, name, "Version 1.0 (14)" from the bundle | doc 07 §6.10 | AboutView.swift:15-19, 37-47; SettingsCopy.swift:138-147 | works | — |
| A112 | Tagline, Built with credits, "Made by Vissor · © 2026" | doc 07 §6.10 | AboutView.swift:20-26, 72-83. The Fuji photo credit is the website's, not the app's: About shows screen 70's two lines only | works | — |
| A113 | Links: koppsa.com, Source code, Release notes, Send feedback | doc 07 §6.10 | `openURL` (AboutView.swift:53). The targets (koppsa.com/source, /releases, /feedback; SettingsCopy.swift:124-130) were not checked for being live | works | — |
| A114 | Close (traffic lights / ⌘W) | — | DialogWindowChrome (AboutView.swift:33-34). ⌘W is enabled without a session (KoppsaMenus.swift:430) | works | — |

## Updates and install

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| A115 | Update check against the latest release, asked once on second launch | doc 07 §6.8; build plan I1 | Not built (no code; menu item disabled, A55) **Fixed in commit "Phase I1: update check": cause: no update check existed. Fix: a plain HTTPS GET of https://koppsa.com/releases/latest.json (format in doc 08 section 12) with only "User-Agent: Koppsa/<version>", no cookies or cache, 10 s timeout; newer means a higher semantic version (pre-release ignored), then a higher build, and a release whose minimumMacOS is above the running macOS is ignored. Automatic checks run at most once in 24 h, at launch and when the app becomes active, while Check automatically is on (the default; the build plan's second-launch question was replaced by this toggle). Any failure is logged and keeps the last known state (UpdateCheckTests: versionsCompareBySemverThenBuild, aReleaseForANewerMacOSIsIgnored, automaticChecksRunAtMostOnceADay, aFailureKeepsTheLastKnownState, theRequestCarriesNothingButTheUserAgent).** | fixed | major |
| A116 | Sidebar "1.1 ready" glow pill | screen 33 | Not built (A6) **Fixed in commit "Phase I1: update check": cause: as A6. Fix: UpdatePill as screen 33 draws it: 22 high, panel.top fill, the glow gradient border, a 6 px glow.from dot and the 11 px text (UpdateCheckTests.thePillAndMenuItemsAppearOnlyWhenNewer).** | fixed | major |
| A117 | Update sheet: "Koppsa 1.1 is ready", what's new, Download update, Later, Skip this version | screen 33 | Not built (no strings in App/ except the design gallery) **Fixed in commit "Phase I1: update check": cause: no sheet existed. Fix: UpdateSheetView (screen 33): the symbol, "Koppsa 1.1 is ready", "You have 1.0 (14). Released 18 Dec", the notes card (a note "Title: detail" splits into the 84-wide title and its detail), the note well and Later and Download update. Skip this version is left out: Later already hides the pill until a newer release, which is what skipping would do. Esc and the scrim close it without putting the release off (UpdateCheckTests.laterHidesThePillUntilANewerRelease, theSheetBlocksMenuKeysAndEscClosesIt).** | fixed | major |
| A118 | Download update saves the DMG to Downloads | doc 07 §6.8 | Not built **Fixed in commit "Phase I1: update check": cause: no download existed. Fix: as the I1 brief decides, Download update opens the release's https disk image in the default browser (NSWorkspace); the app downloads and installs nothing itself, and the sheet's note well says so (UpdateCheckTests.downloadOpensTheDiskImageInTheBrowser).** | fixed | major |
| A119 | DMG install window "Drag Koppsa into Applications" | screen 52; build plan I2 | No release script or DMG layout in scripts/ (only install-local.sh) **Fixed in commit "Phase I2: release build and DMG": cause: there was no release script or DMG layout. Fix: scripts/release.sh builds dist/Koppsa-1.0.0.dmg (UDZO, volume "Koppsa") with Koppsa.app and an Applications link in the install window as screen 52 draws it: scripts/render-dmg-background.swift renders the 660 x 404 content (the lilac wash, the dashed gradient arrow, "Drag Koppsa into Applications" and the first-open line) at 1x and 2x from the design's numbers, and dmgbuild (pip, in build/release-tools/venv) writes the .DS_Store: window 660 x 404, icons 96 at (158, 135) and (502, 135) with 13 px labels, no toolbar, sidebar, status or path bar. No Finder window is opened. The icons and their labels are Finder's own.** | fixed | major |
| A120 | First-open steps (macOS block, Open Anyway) | screen 53 | Nothing in the app. The screen is macOS UI plus koppsa.com, so there is no in-app part to build; the download page is not in this repo **Fixed in commit "Phase I1: update check": cause: the first-open steps are macOS's own dialogs plus the koppsa.com download page. Fix: nothing in the app can show them before it first opens; the update sheet's note well gives the install step for an update (open the disk image, drag Koppsa into Applications), and the download page's steps belong to the website (phase J).** | fixed | minor |
| A121 | No screen mentions GitHub | doc 07 §6.8 | The About and Settings copy uses koppsa.com only (SettingsCopy.swift:124-130) | works | — |


Read-only code trace. Paths are relative to the repository root. Design text was pulled out of the `.dc.html` mock-ups. Doc 07 overrides doc 06.
Window sizes: at 1200 wide the shell uses the rail (64). With the inspector (320), main content is 1200-24-64-12-12-320-56 = 712 pt wide. At 1320 with the full sidebar it is 664 pt. At 760 high the main panel is 692 pt tall (636 inside the padding) and the inspector is 652 pt tall inside its padding.

## Start

| # | Element | Expected (cite) | Actual (file:line) | Class | Severity |
|---|---|---|---|---|---|
| B1 | Headline and line (first launch or normal) | 01/02: "Where do you begin…" / "Good to see you again, Visar." | App/Start/StartView.swift:52-57, :62-65 | works | – |
| B2 | Example topic on first launch | 01: field holds "mount fuji at dawn" | StartView.swift:34, StartModel.swift:78 | works | – |
| B3 | Typing + Return goes to Topic results | doc 07 6.1; doc 06 4.1 | StartView.swift:80 → StartModel.swift:115-122 → TopicView.swift:48-61 → TopicModel.run | works | – |
| B4 | Generate button (↵) | 01/02 | StartView.swift:82-88. Empty text opens an empty Topic door with the field focused (TopicView.swift:55) | works | – |
| B5 | Click anywhere on the field focuses it | 01 | StartView.swift:97-99 (Generate stays a child Button) | works | – |
| B6 | Five door cards | 01/02; doc 06 4.1 | StartView.swift:104-112 → StartModel.swift:21-29 → session.destination | works | – |
| B7 | Door keycaps ⌥⌘T/L/I/S/R | doc 07 7.1 | Shortcuts.swift:207-211 (menu); ⌥⌘L comes from a hidden window button (ShellView.swift:187) | works | – |
| B8 | Library door line with the count | 01: "412 curated palettes…" | StartModel.swift:62-66 (needs services.libraryCount) | works | – |
| B9 | Continue: 4 recent cards with age, click opens | 02 | StartView.swift:134-143; StartModel.swift:109, :128-142; destination .palette(id) | works | – |
| B10 | "Your library" link | 02 | StartView.swift:135. Plain, not underlined | works | – |
| B11 | Starting points (8 on first launch, 4 after), click copies and opens | 01/02 | StartView.swift:44-46, :145-153, :165-182. On failure it only logs (:179), so the user sees nothing **Fixed in commit "Fix Group 16: Start and the doors": cause: a failed copy only logged, so the click did nothing visible. Fix: StartView.open pushes the info toast "Could not open <name>. Try again, or find it in the library." when the store is missing or the copy fails (still logged).** | partial | minor |
| B12 | "Open library" link | 01/02 | StartView.swift:148 | works | – |
| B13 | Minimum window (rail): Continue only, 56 strips | 50; doc 07 §3 | StartView.swift:38-42, :159; MainArea compact | works | – |
| B14 | Image dragged over: dim, dashed frame, picture, "Drop to extract colours", name · size · stays on your Mac | 03; doc 07 6.1 | ShellView.swift:99 → ImageDrop.swift:66-92; overlay MainArea.swift:24, ImageDrop.swift:96-118 (allowsHitTesting false) | works | – |
| B15 | Drop opens the Image door with the file | doc 07 6.1 | ImageDrop.swift:87-91, :17-22 → ImageDoorModel.swift:128 | works | – |
| B16 | Quick drop before the file header is read | 03 | dropUpdated returns .cancel while preview is nil (ImageDrop.swift:81-82). The URL loads async (:74-78), so a very fast drop can be refused **Fixed in commit "Fix Group 16: Start and the doors": cause: the drop was refused until the dragged file's header had been read. Fix: the delegate proposes a copy from the start, and a drop before the header read loads the file URL from the item provider and then hands it to the Image door (ImageDropDelegate.deliver).** | unverified | minor |
| B17 | Non-image drag | doc 07 6.1 | No overlay, drop cancelled (ImageDrop.swift:75, :82) | works | – |
| B18 | Hover state on door and palette cards | design is static | StartCardStyle has focus only, no hover (StartView.swift:222-241) **Works (verified in commit "Fix Group 20: interaction polish"): StartCardStyle (doors and palette cards) passes its hover and press state to the card fill (kInteractionState), which steps one surface on hover and two on press (Group 7B; Group20Tests.b18).** | works | minor |
| B19 | Keyboard focus ring on cards | Controls board | FocusBorder when focused (StartView.swift:237) | works | – |
| B20 | Layout at 1200x760 | 50 | About 506 pt of content in a 636 pt panel; the whole panel scrolls (StartView.swift:23). No inner scroll | works | – |
| B21 | Layout at 2500x1480 | – | No max width. Doors and cards stretch to about 430/540 wide while heights stay fixed (172 door, 64 strip; Metrics.swift:400-430) **Fixed in commit "Fix Group 19: layout polish": cause: Start had no max width, so at 2500 x 1480 the five doors and four cards stretched to about 430 and 540 wide while their heights stayed as drawn. Fix: the Start column stops at 1440 (Start.maxWidth), centred in the panel; at 2500 a door is about 278 wide (1.3 times the 213 drawn at 1440) and a card about 351. 1200 and 1440 are unchanged (Group19Tests.b21).** | partial | minor |
| B22 | Light mode (44) | 44 | Hint text #86888e on light is 3.2–3.5:1 (Colors.swift:134). This matches the design value but is below 4.5 for small captions **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): text.hint light #86888e is 3.28 to 3.42:1 on the light surfaces, below 4.5:1 for 12 px captions; it is the value screen 44 draws, and only a new value fixes it. Row 11 of light-mode-colours.md (Group21Tests).** | waiting for design values | minor |
| B23 | Visual rules: shadows, caps, underline | doc 06 §9 | None in App/Start (grep). The window background #0b0b0c (Colors.swift:127) is near-black, as drawn, but that conflicts with the stated rule **Works (verified in commit "Fix Group 20: interaction polish"): source scan of every file in App/Start: no shadow, underline, uppercase, tracking or kerning; the near-black window #0b0b0c is kept as decided (A36) (Group20Tests.b23).** | works | minor |

## Topic

| # | Element | Expected (cite) | Actual (file:line) | Class | Severity |
|---|---|---|---|---|---|
| B24 | Field shows the words as read: matched chips with their kind | 04: "mount fuji · place", "dawn · time" | TopicView.swift:113-120, :163-185; TopicModel.swift:177-214. An industry match is labelled "category" (TopicModel.swift:211), so "mount fuji" shows "category" where the design says "place" **Fixed in commit "Fix Group 16: Start and the doors": cause: Words read as labelled every industry match "category". Fix: industries may name their group; mountain-landscape is a place, so mount fuji reads as "place".** | partial | minor |
| B25 | Click the chips to edit the text | doc 06 4.2 | TopicView.swift:117, :150-154 | works | – |
| B26 | Ignored words greyed, struck, with a tooltip | doc 06 4.2; 06 | TopicView.swift:176-181 (.help) | works | – |
| B27 | Generate / Return in the field | doc 06 6.3 | TopicView.swift:129, :132, :156-161 → TopicModel.run | works | – |
| B28 | Lens bar: category line, usual-hue swatches, Fit in / Mixed / Stand out | 04 | TopicView.swift:215-237 → TopicModel.swift:87-91 (re-runs). Shows only when an industry matched (:68-71) | works | – |
| B29 | Category line wording | 04: "Mountains usually look like…" | "Mount fuji usually looks like…" (TopicModel.swift:341-345): the matched word, not a category name **Fixed in commit "Fix Group 16: Start and the doors": cause: the category line was built from the word typed, not the category's name. Fix: industries may carry a plural title; the line reads "Mountains usually look like slate blues, snow whites and pine greens.".** | partial | minor |
| B30 | 8 proposal cards: number, label, fit bar + score, "stands out" tag | 04 | TopicView.swift:264-281, :445-499 | works | – |
| B31 | Click selects, double-click opens | doc 06 4.2 | TopicView.swift:274-275 | works | – |
| B32 | Arrows move, Return opens | doc 06 6.3 | TopicView.swift:79-83. Needs gridFocused (set at :50 when results arrive). After clicking the lens control, ←/→ go to KSegmented (KSegmented.swift:86-87) | works | – |
| B33 | 1–8 select a proposal | doc 06 6.3 (doc 07 7.3 leaves it out) | Not handled in TopicView key() **Fixed in commit "Fix Group 16: Start and the doors": cause: Topic's key handler had no number keys. Fix: 1 to 8 without modifiers select that proposal (TopicKey.number, TopicModel.select(number:)); other numbers pass on.** | missing | minor |
| B34 | New set (R) | 04; doc 07 7.3 | TopicView.swift:321-325, :92 → TopicModel.swift:93-96 | works | – |
| B35 | More like N (⇧R) | 04 | TopicView.swift:326-330, :93 → TopicModel.swift:98-101 | works | – |
| B36 | Explain (E) opens the inspector panel | 05 | TopicView.swift:331-335, :100-104 (forces inspectorVisible); ShellView.swift:34, :55 | works | – |
| B37 | Explain panel content | 05: per-word prose ("dawn adds one bright warm accent…"), "Words read as" with colours | Prose is generic: "dawn sets lightness and chroma." "Words read as" lists axes (TopicModel.swift:284-323). The rows and strip match (TopicView.swift:527-575) **Fixed in commit "Fix Group 16: Start and the doors": cause: Explain listed the axes each word set, not the colours it brought. Fix: each word's sentence names the proposal's tones in its hues ("dawn brings gold accent and ember."), and Words read as lists kind plus those tones; the axes only when no tone shows the word.** | partial | minor |
| B38 | Close explain (X) | 05 | TopicView.swift:517-525 | works | – |
| B39 | Hide the inspector (⌥⌘0) while explaining | – | `explaining` stays true, so cards keep the 112 strip and hide fit scores (TopicView.swift:64, :273) while no panel shows. Only E restores them **Fixed in commit "Fix Group 2: commands, history, branch, Esc": explaining stayed true when the inspector was hidden; hiding the inspector now ends Explain.**| fixed | minor |
| B40 | esc while explaining | doc 07 7.1 "esc close sheet or preview" | esc only stops a running request (TopicView.swift:76) **Works (verified in commit "Fix Group 16: Start and the doors"): EscapeRouter closes Explain when no thinking is running, and a second esc does nothing more; Group16Tests.b40EscClosesExplain sets explaining, escapes and checks it closed.** | works | minor |
| B41 | Explain panel height at 760 | doc 07 §3 inspector | InspectorView does not scroll (MainArea.swift:73-86). Up to 6 axis rows (Proposals.swift:454-467), plus prose and words, is about 650+ pt in 652 pt, so it likely clips **Fixed in commit "Fix Group 1: panels fit at minimum window": measured 1064 in 652 at 1200x760; the inspector scrolls as one, padding inside the scroll.**| fixed | minor |
| B42 | Open in Iterate (button, Return, double-click) | 04 | TopicView.swift:339-367 → factory.fromTopic → .palette(id) | works | – |
| B43 | Nothing understood: message + 8 clickable words | 06 | TopicView.swift:371-399; words filtered by vocabulary (TopicModel.swift:158-163); click runs the word | works | – |
| B44 | Thinking: dots, "Reading 3 words, finding 8 directions", "on this Mac · 0.8 s", skeletons | 54 | TopicView.swift:239-260, :283-303; shows after 150 ms (TopicModel.swift:117-144) | works | – |
| B45 | Stop button | 54 | TopicView.swift:311-316 → TopicModel.stop :104-110 (keeps the old result) | works | – |
| B46 | esc stops | doc 07 6.2 | Handler at TopicView.swift:76 runs only if the focusable VStack holds focus. generate() clears fieldFocused (:159), and nothing sets gridFocused until a result arrives (:50). Coming from Start, nothing focuses it either. esc may therefore do nothing while thinking **Fixed in commit "Fix Group 2: commands, history, branch, Esc": Esc was handled by a focusable view that had lost focus; Esc is now a window-level key monitor, so it stops the thinking whatever has focus.**| fixed | minor |
| B47 | Built-in engine notice: Open System Settings, Dismiss | 55; doc 07 6.2 | TopicView.swift:198-213; TopicModel.swift:8-25, :67-75 (persists) | works | – |
| B48 | Conflict notice above the grid | doc 06 4.2 (not drawn in 04/05) | Conflicts show only in the explain prose (TopicModel.swift:298-303). Doc 07 design wins | works | – |
| B49 | Grid in an inner ScrollView between the bars and the actions | doc 07 §3 "no inner scroll boxes"; doc 06 §9 | TopicView.swift:38. With the notice at 760 high the grid scrolls inside a clipped box above the actions **Fixed in commit "Fix Group 9: rule conflicts": cause: Topic's grid sat in its own ScrollView between the bars and the actions. Fix: the inner ScrollView is gone; the Topic page scrolls as one past what fits (MainArea.pageScroll, FitOrScroll).** | partial | minor |
| B50 | Card label width at 1200 with explain | 05 | Cards are about 169 wide. Number + label + 28 fit bar + score can truncate the label (TopicView.swift:470-486) **Works (verified in commit "Fix Group 19: layout polish"): measured offscreen with Explain open (inspector shown) for the eight proposals of four topics: the widest number and label is within the card (about 169 at 1200, 187 at 1440) at every size; labels are two words (Group19Tests.b50).** | works | minor |
| B51 | Sidebar highlight and a way back | doc 07 §3 | Topic door highlighted (SidebarModel.swift:123). Sidebar and Start are always there | works | – |
| B52 | Topic service missing | – | MainArea.swift:31 shows the plain word "Topic" if services.proposals failed (ShellView.swift:220-222). No message **Fixed in commit "Fix Group 16: Start and the doors": cause: a door whose service failed to load showed only its bare name. Fix: the nine doors show screen 34's pattern: "<door> is not available" with what happened and what to do (quit and reopen, else reinstall).** | unverified | minor |
| B53 | Hover on proposal cards | – | None in code **Fixed in commit "Fix Group 20: interaction polish": cause: the proposal cards drew the card fill but took no hover. Fix: they take kCardHover, so the card fill steps one surface on hover, as Library's cards (Group20Tests.b53).** | unverified | minor |

## Library

| # | Element | Expected (cite) | Actual (file:line) | Class | Severity |
|---|---|---|---|---|---|
| B54 | Sidebar collections: editorial, facets expand, counts, selected fill | 07 | SidebarView.swift:79-90 → LibraryInspector.swift:135-202 → LibraryModel.select :215-220 | works | – |
| B55 | Collections at window widths 1200–1319 (rail) | doc 07 §1 rail | SidebarRail (SidebarView.swift:223+) takes no LibraryModel, so there is no collections list. Collections are reachable only through ⌘K **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": SidebarRail takes no LibraryModel; the Library page shows the collections as chips below 1320 (hidden from 1320 up), so they no longer need ⌘K.** | partial | major |
| B56 | Library item again shows the whole library | – | SidebarView.swift:155-157 | works | – |
| B57 | Header "Place / Lakes 21 palettes" | 07 | LibraryView.swift:108-124; LibraryModel.swift:199-213 | works | – |
| B58 | Search field: words or a colour (swatch), placeholder with ⌘F | 07/08; doc 06 4.3 | LibraryView.swift:126-168, :41-45 (hidden ⌘F button), :49-52 → LibraryModel.setQuery :315-330 | works | – |
| B59 | esc in search goes back to the grid | – | LibraryView.swift:77 | works | – |
| B60 | Filter buttons open their menu | 07/69 | LibraryView.swift:170-184 → :313-324 (anchored overlay) | works | – |
| B61 | Filter menu: Any + options with counts, check, selected fill | 69 | LibraryView.swift:361-411; LibraryModel.swift:237-249 | works | – |
| B62 | Closing the menu by clicking outside | 69 | The tap-catcher covers only LibraryView (LibraryView.swift:318). Clicks in the sidebar or inspector leave it open. esc closes it (:75) **Fixed in commit "Fix Group 15: Library and Curator": cause: the click catcher covered only the Library page. Fix: while a filter menu is open, a window mouse monitor closes it for any click outside the page (sidebar, inspector, toolbar) and lets the click go on; inside, the catcher still closes it.** | partial | minor |
| B63 | Temperature "Or pick a range" | 69: a free range ring, "−1.0 to −0.2" | A tap picks the band under the pointer (cool/neutral/warm). No drag or free range. The label reads "−1.0 to −0.25" (LibraryView.swift:413-456; LibraryModel.swift:290-311) **Fixed in commit "Fix Group 15: Library and Curator": cause: the track only took a click, picking a band. Fix: a drag along the track picks a free range, snapped to 0.1 ("−1.0 to −0.2"), filtered on the palettes' mood temperature (LibraryFilters.temperatureRange); a click still picks the band, and a row replaces the range.** | partial | minor |
| B64 | UI ready toggle | 07 | LibraryView.swift:186-193 → setFilters | works | – |
| B65 | Filter bar width at 1200–about 1420 wide with the inspector | 07 drawn at 1440 | Five fixed-size buttons + toggle come to about 650–750 pt in 664–712 pt (LibraryView.swift:170-195; Metrics.swift:684-689). Likely to compress or truncate **Fixed in commit "Fix Group 1: panels fit at minimum window": one row where it fits (measured 727 against 712 at 1200x760), else the filter buttons wrap onto a second row beside UI ready; none truncated.**| fixed | minor |
| B66 | Grid: 3 columns, card strip/name/"5 tones", selected outline | 07 | LibraryView.swift:199-210, :328-357 | works | – |
| B67 | Click selects, double-click opens, Return opens | doc 06 6.4; doc 07 7.3 | LibraryView.swift:204-205, :86, :212-228 → LibraryModel.open :543-547 | works | – |
| B68 | Arrow keys | doc 06 6.4 | LibraryView.swift:82-85 → LibraryModel.move :517-522. Selection is not scrolled into view (no ScrollViewReader) **Fixed in commit "Fix Group 15: Library and Curator": cause: no scroll proxy reached the grid. Fix: the page's ScrollView gives its proxy to the page; the Library scrolls the least amount that shows the selected card whenever the selection changes.** | partial | minor |
| B69 | Space shuffle | doc 06 4.3 "highlights and opens the next palette" | LibraryView.swift:87 → LibraryModel.shuffle :526-540. Selects only, does not open or scroll to it. After a click on the UI-ready toggle, Space toggles it instead (KToggle.swift:30-33) **Fixed in commit "Fix Group 15: Library and Curator": cause: Space only selected, the card could be off-screen, and a clicked UI-ready toggle kept focus and took Space. Fix: the shuffled palette is selected and scrolled into view (doc 04 7.3 "shows"; doc 06 4.3's "opens" read as shown in the grid and inspector), and the toggle and a closed filter menu give the keys back to the grid.** | partial | minor |
| B70 | Inspector: subtitle "Lakes · kp-0117", name, strip, tone rows, tags, contrast, licence | 07 | LibraryInspector.swift:14-73 | works | – |
| B71 | Heart "Add to your library" | 07 | Copies into the store (LibraryInspector.swift:24-32, :110-130). No feedback or filled state. Each click adds another copy **Fixed in commit "Fix Group 15: Library and Curator": cause: the heart copied every click and said nothing. Fix: one copy only (Your library's libraryOrigin is read after each store change); the info toast says "Added <name> to Your library" or "<name> is already in Your library"; a saved heart is drawn in text.primary with the tooltip "In your library".** | partial | minor |
| B72 | Similar button | 07 | LibraryInspector.swift:75-83 → LibraryModel.findSimilar :465-468 | works | – |
| B73 | Open in Iterate | 07 | LibraryInspector.swift:85-90 → model.open | works | – |
| B74 | Inspector height at 760 | doc 07 §3 | No scroll. 5 tones is about 578 pt (fits). 7–8 tones add about 100 pt, which likely clips the buttons at the foot **Fixed in commit "Fix Group 1: panels fit at minimum window": measured 570 in 652 for the bundled 5-tone palettes; longer ones scroll the inspector as one.**| fixed | minor |
| B75 | No results: icon, "No palettes match", explanation, Clear filters, Search all collections, 3 near palettes | 08 | LibraryView.swift:232-266; LibraryModel.swift:357-461. Buttons are disabled when they would do nothing (:246, :249). The near palettes are not clickable, as drawn | works | – |
| B76 | No results hides the inspector | 08 | ShellView.swift:30-33 | works | – |
| B77 | Similar view: title, "from all 412", reference card, Whole palette / Mood only / Hues only, Clear, ΔE cards | 68 | LibraryView.swift:270-309 → LibraryModel.swift:485-510 | works | – |
| B78 | Leaving Similar (X, esc) | 68 | LibraryView.swift:290, :76 → clearSimilar :491-495 | works | – |
| B79 | Find similar from the Palette menu / ⌘K | doc 07 §8 | LibraryView.swift:48, :58-62 → findSimilar(to:) | works | – |
| B80 | Find in library from ⌘K | doc 06 4.13 | LibraryView.swift:47, :64-69; KoppsaMenus.swift:273-275 | works | – |
| B81 | Grid in an inner ScrollView under a fixed header and filter bar | doc 07 §3 "one scroll for the whole panel" | LibraryView.swift:102, :297 **Fixed in commit "Fix Group 9: rule conflicts": cause: the Library grids (browse and similar) were in inner ScrollViews under the header. Fix: both inner ScrollViews are gone; the whole Library page scrolls as one, padding inside the scroll.** | partial | minor |
| B82 | Light mode sidebar counts | 07 light | textFaint light #a1a3a8 is about 2.3–2.5:1 (LibraryInspector.swift:193; Colors.swift:188) **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): text.faint light #a1a3a8 is 2.44:1 on bg.panel; no existing text token of that weight passes without changing what the counts mean. Row 9 of light-mode-colours.md (Group21Tests).** | waiting for design values | minor |
| B83 | Hover on library cards | – | None in code **Works (verified in commit "Fix Group 20: interaction polish"): Library's cards take kCardHover (Group 7B), which sets the state the card fill steps by, only while enabled (Group20Tests.b83).** | works | minor |

## Curator (screen 29, Collections editor)

| # | Element | Expected (cite) | Actual (file:line) | Class | Severity |
|---|---|---|---|---|---|
| B84 | Hidden mode adds a Curate sidebar group | doc 06 4.12 | CuratorService.swift:16, :55; SidebarView.swift:106-115; SidebarModel.swift:55, :130 | works | – |
| B85 | Curate group on the Library screen | doc 06 4.12 | The Library sidebar replaces the standard one, so the Curate group is missing there (SidebarView.swift:79-90) **Fixed in commit "Fix Group 15: Library and Curator": cause: the Library sidebar replaced the standard one without the Curate group. Fix: the Curate group is one shared view, shown on Library after the views and before the collections when curator mode is on.** | partial | minor |
| B86 | Repo folder chosen on first use | doc 08 9.1 (code comment) | CuratorView.swift:37 → ensureRepo modal panel (CuratorService.swift:99-114). If cancelled, library stays nil, so there is no editor (:281-284) and no inspector (ShellView.swift:30). No message and no button to choose again; you have to leave and come back **Fixed in commit "Fix Group 5: Your library and data safety": a cancelled panel left no library and no way back; the curator shows a "No repo folder" card with Choose folder….** | fixed | major |
| B87 | Header: Curator, "Library 1.5 in progress" pill | 29 | CuratorView.swift:49-61; CuratorService.swift:143 | works | – |
| B88 | Import drafts | 29 | CuratorView.swift:64-69 → chooseAndImport :336-346 → importImages :306-333 | works | – |
| B89 | Drop images or a folder on the queue | doc 06 5.4 | CuratorView.swift:131-142 (focus ring while targeted) | works | – |
| B90 | Publish batch | 29 (behaviour not drawn) | Only validates the repo and shows an alert. Writes nothing (CuratorView.swift:70-76, :39-46; CuratorService.swift:398-408). The label promises more **Fixed in commit "Fix Group 5: Your library and data safety": Publish batch only checked; it now accepts every ready draft under its shown id, then checks the library.** | fixed | minor |
| B91 | Queue heading and rows: name, id, strip, state dot, selection | 29: "Batch 07 · 3 ready of 9" | CuratorView.swift:113-120, :146-172. The heading reads "Queue", not "Batch 07" | works | minor |
| B92 | ↑ / ↓ move through the queue | doc 06 6.6 | CuratorView.swift:97-98 → moveSelection :218-223 | works | – |
| B93 | The id shown vs the id written | 29 | Row and editor show nextNumber + queue index (CuratorService.swift:265-268), but accept always writes library.nextID (CuratorService.swift:243; CuratorEditor.swift fileName). A draft shown as kp-0415 is written as kp-0413 **Fixed in commit "Fix Group 5: Your library and data safety": the queue showed next id + queue place while Accept wrote library.nextID; the draft now gets its id on entering the queue and Accept writes that id, or the next free one with a notice when it was taken.** | fixed | minor |
| B94 | Name + Rename pencil | 29 | CuratorEditorView.swift:45-76 (keys paused while renaming, CuratorView.swift:90) | works | – |
| B95 | Hex chips: a click marks the accent | 29; doc 06 4.12 | CuratorEditorView.swift:80-106 → CuratorEditor.accentToneID :55-58 | works | – |
| B96 | Tag rows: chips toggle, + menu, industry Fit/Stand-out context menu | 29 | CuratorEditorView.swift:112-178 → CuratorEditor.swift:103-137 | works | – |
| B97 | Tab next suggestion, Space toggle | doc 06 6.6 | CuratorView.swift:95-96 → CuratorEditor.swift:140-155. Tab may be taken by focus traversal before onKeyPress **Fixed in commit "Fix Group 15: Library and Curator": cause: Tab and Space relied on the view's onKeyPress, which a focused control or AppKit's key-view loop can take first. Fix: a window key monitor on the curator screen gives Tab and Space (no modifiers, no text field typing) to the suggestions first; tested on the monitor's key mapping and the editor's actions.** | unverified | minor |
| B98 | Live checklist | 29; doc 04 8 | CuratorEditorView.swift:182-211; CuratorEditor.swift:231-242 | works | – |
| B99 | Source menu, note, licence line | 29 | CuratorEditorView.swift:215-239 | works | – |
| B100 | Reject button and Delete key | 29; doc 06 6.6 | CuratorEditorView.swift:242-246; CuratorView.swift:94 → CuratorService.reject :233-237. Removes the draft file at once. No undo, no confirm **Fixed in commit "Fix Group 15: Library and Curator": cause: Reject deleted the draft at once with no way back. Fix: Reject and Delete still act at once without a confirm, the info toast says "Rejected <name>. ⌘Z brings it back.", and ⌘Z on the curator screen puts the draft back where it was and writes its file again.** | partial | minor |
| B101 | Mark ready (⌘↵ / ↵) | 29; doc 07 7.3 | CuratorEditorView.swift:247-253; CuratorView.swift:93 → accept :241-250 (writes JSON, next draft). Disabled while a hard rule fails. A write error is only logged | works | – |
| B102 | Dashboard: coverage after this batch, mood bars, thin-word text, click filters the queue | 29; doc 04 9 | CuratorView.swift:194-291 → CuratorService.toggleFilter :211-215. The active filter shows only as brighter text | works | – |
| B103 | Near-duplicate card + "Open kp-0117" | 29 | CuratorView.swift:293-314, :214-223. Open shows the JSON in Finder; the intended target is unknown **Fixed in commit "Fix Group 15: Library and Curator": cause: Open showed the JSON file in the Finder. Fix: doc 04 9 has the curator see both palettes, so Open shows the library palette in the Library door, selected and scrolled to; filters and search are cleared only when they hide it.** | unverified | minor |
| B104 | Merge button | 29 draws "Open kp-0117 · Merge" | Not built **Fixed in commit "Fix Group 5: Your library and data safety": Merge was not built; Merge beside Open adds the draft’s new tags to the library palette (revision + 1) and drops the draft.** | fixed | minor |
| B105 | Queue and editor each in their own inner ScrollView | doc 06 §9 "no inner scroll containers" | CuratorView.swift:112; CuratorEditorView.swift:18 **Fixed in commit "Fix Group 9: rule conflicts": cause: the Curator queue and editor each had their own ScrollView. Fix: both are gone; Curator (and Collections) scroll as one page past what fits.** | partial | minor |
| B106 | Editor card at 1200 wide | – | Card inner is about 418 pt. 5 hex chips about 500 pt, and the hex Text has no lineLimit (CuratorEditorView.swift:90). The footer (source + Reject + Mark ready) is about 430 pt. Likely cramped or wrapped **Works (verified in commit "Fix Group 19: layout polish"): measured offscreen with five hex chips and a long name: the card's least width is 605, within the 712 column at 1200 (784 at 1440, 1844 at 2500), so chips and footer do not wrap or clip; at 964 high it is taller than the 636 panel at 760, and the Curator page scrolls as one (Group19Tests.b106).** | works | minor |
| B107 | Sidebar at 760 high in curator mode | doc 07 §3 | Standard sidebar does not scroll. With the Curate group + 4 recents it is about 720 pt in 692 (SidebarView.swift:96-135), so the Settings foot likely clips **Works (verified in commit "Fix Group 19: layout polish"): Group 18 made the sidebar FitOrScroll. Measured offscreen with curator mode on and four recents: the column needs 821 in the 692 at 760, and hosted (never shown) at 692 it takes its scrolling form, so Settings is reached after the last group, not clipped (Group19Tests.b107).** | works | minor |
| B108 | Light mode warn/fail colours | – | statusWarn #f0a37f and dangerText #ff6369 have no light value (Colors.swift:137-138). Warn is about 1.9–2.1:1 on light (dots, mood bars, checklist) **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| B109 | Collections editor: New collection, title/description fields, cover chips, context menus, + palette, Save | doc 06 4.12; doc 04 5.2 | CollectionsEditorView.swift:33-153 → CuratorCollections (@Observable, CuratorDashboard.swift:114) | works | – |
| B110 | Collections editor without a repo | – | model nil, so a blank panel with no header or message (CollectionsEditorView.swift:16, :27-30) **Fixed in commit "Fix Group 5: Your library and data safety": the collections editor was blank without a repo; it shows its header and the same Choose folder… card.** | fixed | minor |
| B111 | Collections Save failure | – | Only logged (CollectionsEditorView.swift:58) **Fixed in commit "Fix Group 15: Library and Curator": cause: a failed Save was only logged. Fix: the failure goes to the info toast ("Collections not saved. <reason>") and the edits stay for another Save.** | partial | minor |


Read-only code trace; nothing was built or run. Paths are relative to the repository root. "IDV" = App/Image/ImageDoorView.swift, "IDM" = App/Image/ImageDoorModel.swift, "KM" = App/Commands/KoppsaMenus.swift.
Layout numbers are estimates from KMetrics and the shell (1200x760: rail 64 + inspector 320 gives a main content box about 712x636 on the Image result, about 1044x636 on the doors with no inspector).

## Image door (screens 09, 10, 27, 34)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| C1 | Sidebar "Image" / rail icon / ⌥⌘I | Opens door, item highlighted (07 §3, §7.1) | `selection(for:)` maps .image (App/Shell/SidebarModel.swift:124); menu sets destination (KM:175) | works | - |
| C2 | Drop file on drop zone | 09; 06 §4.4 | zone `.onDrop` takes any file URL → `model.open` (IDV:149-156 → IDM:134-141) | works | - |
| C3 | Drop elsewhere in window | 07 §6.1 "anywhere" | window delegate only takes accepted types (App/Start/ImageDrop.swift:17-21). A PSD dropped outside the zone is refused with no message, so screen 34's PSD case shows only for a drop on the zone or a paste **Fixed in commit "Fix Group 16: Start and the doors": cause: drops of files the door cannot read were refused silently. Fix: any file dropped on the window goes to the Image door, which says why it cannot read it (screen 34); folders and links are still not taken.** | partial | minor |
| C4 | Choose file / Choose another file | 09, 34 | `fileImporter` (IDV:36-38,104) limited to PNG/JPEG/HEIC/TIFF/WebP/PDF (ImageDrop.swift:9) | works | - |
| C5 | Paste ⌘V | 09, 34 | button + `.keyboardShortcut("v",.command)` (IDV:106-111) → `pastedImageURL` (IDM:490-505). Does nothing if the clipboard holds no image. Not present on the result (screen 10) | works | - |
| C6 | Pick from screen button (empty / 34) | 09; 27; doc 08 §6.3 | `pick()` → NSColorSampler → `pendingSeedColor` + destination .seed (IDV:217-227; IDM:510-519) → Seed reads it (App/Seed/SeedDoorView.swift:52) | works | - |
| C7 | `I` key (empty door) | 07 §7.1 | menu item, bare key (App/Commands/Shortcuts.swift:212) → `pickFromScreen` → loupe → Seed (KM:247-264) | works | - |
| C8 | Include small accents / Ignore near white toggles | 09; doc 02 §4.6 | bindings → `setIncludeSmallAccents` / `setIgnoreNearWhite` (IDV:170-177 → IDM:204-214); stored for the next file | works | - |
| C9 | Tones segmented 3-7 | 09 (overrides 06 §4.4 "slider 2 to 12") | `KSegmented` → `setToneCount` (IDV:180-182 → IDM:196-201) | works | - |
| C10 | Recent images (thumbs, click to reopen) | 09, 34 | thumbnail task + `model.open(recent.url)` (IDV:187-196, 249-283) | works | - |
| C11 | Recents persist across launches | 09 | `remember()` makes a security-scoped bookmark after `extract` has already stopped the scope (IDM:180, 476-485; App/Services/ExtractionService.swift:148-149). In the sandbox (App/Koppsa.entitlements) this may fail silently, which would leave no recents. Needs a run to confirm **Fixed in commit "Fix Group 3: Image door": the bookmark was made after extract had stopped the security scope; it is now made while access is held, resolved again when opened from Recent, and a file that is gone shows the missing-file notice ("Koppsa can’t find …") and leaves Recent.**| fixed | major if it fails |
| C12 | Recent thumbs at 2500x1480 | 09 (84 box) | `maxWidth: .infinity` with height fixed at 84 (IDV:259-261): about 500x84 crop strips at wide windows **Fixed in commit "Fix Group 19: layout polish": cause: the recent thumbnails were 84 high at any width, so at 2500 x 1480 they were about 535 x 84 crop strips. Fix: a thumbnail keeps the drawn 270:84 shape as the row widens, from 84 up to 168 high (ImageDoorView.thumbHeight); 1200 and 1440 keep 84, 2500 gives about 535 x 166, and the drop page still fits every panel (Group19Tests.c12).** | partial | minor |
| C13 | Drop-zone fill | 09 well | `KColor.imageZone` = well #131416 (App/DesignSystem/Colors.swift:171,241). Matches the design but is near-black, which the user's rule disallows **Kept (in commit "Fix Group 21 and close out the audit"): the drop zone is the well (#131416), as screen 09 draws it; near-black only in dark mode, the #0b0b0c family decided for Koppsa and kept in Group 9 (A36). Light mode uses the well's light value (Group21Tests.c13).** | kept | minor |
| C14 | Extracting state | 06 §4.4: image shown at once, quiet loading | `.extracting` has no result, so the view shows the empty drop zone with no progress (IDV:20-24; IDM:139). Opening a 2nd file while a result shows flips back to the drop zone briefly **Fixed in commit "Fix Group 16: Start and the doors": cause: opening a file set the state to extracting, which showed the empty drop zone and flipped a shown result back to it. Fix: the file's picture and size are read from its header at once; with no result the zone shows them with "Reading the tones" and a small progress, and a shown result stays (with a small progress by its name) until the new tones arrive.** | partial | minor |
| C15 | Unreadable title, explanation, file pill | 34 | `unreadable` + reasons (IDV:82-95; IDM:119-124; ExtractionService.swift:70-79) | works | - |
| C16 | Unreadable alert icon in light mode | light readability | `statusWarn` has no light value, #f0a37f in both modes (Colors.swift:137) **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): the alert icon is status.warn, which has no light value (#f0a37f in both modes, under 3:1 on light). Row 6 of light-mode-colours.md (Group21Tests).** | waiting for design values | minor |
| C17 | Result header: name, size, colour space | 10 | IDV:315-321; IDM:391-397 | works | - |
| C18 | Tones −/+ stepper | 10 | `setToneCount(±1)`, disabled at 3/7 (IDV:323-336) | works | - |
| C19 | Whole photo aspect-fit (new) | user decision (replaces 10's 392 crop) | `aspectRatio(.fit)` + `ImageFit.rect` (IDV:451-452, 403-409); takes the leftover height (`layoutPriority(-1)`, IDV:302). Estimate at 1200x760: about 384 pt tall | works | - |
| C20 | Photo sharpness at large windows | - | shows the 1280 px stage-1 thumbnail (Packages/KoppsaEngine/Sources/KoppsaEngine/ImageDecoder.swift:14). At 2500x1480 the photo is about 1750 pt wide (about 3500 px on Retina), so it is upscaled and soft **Fixed in commit "Fix Group 3: Image door": the photo was drawn from the 1280 px thumbnail; it is drawn from the working copy (long side up to 4096 px) once read.**| fixed | minor |
| C21 | Click a dot selects its tone | 10 | drag gesture with minimumDistance 0 → `select` (IDV:519-528) | works | - |
| C22 | Drag a dot → live re-sample → keep on release | 06 §4.4, §5.2; doc 02 §4.8 | `previewSample`/`commitSample` (IDV:529-544; IDM:282-299); `tones` applies the samples (IDM:334-344); card, pin and inspector follow | works | - |
| C23 | Locked tone's dot | user decision | `sample()` returns nil when locked (IDM:283), so the dot stays put | works | - |
| C24 | Dots before the sampler loads | - | full-size decode runs async after the result (IDM:181, 273-279). Until it finishes, drags and Pick spot do nothing, with no feedback **Fixed in commit "Fix Group 3: Image door": drags and picks were dropped until the full-size decode finished; a sample asked for before the working copy is read is kept and made once it is.**| fixed | minor |
| C25 | 5x5 sampler | doc 02 §4.8: 5x5 at the 320 px position; doc 08 §6.2: never a full-size buffer | 5x5 of full-resolution pixels (App/Image/ImageSampler.swift:12, 62-81), about 1/8 the area the doc gives. The whole image stays in memory as 8-bit RGBA (24 MP ≈ 96 MB) per window (IDM:103) **Fixed in commit "Fix Group 3: Image door": the sampler held the full-size decode and averaged 5 x 5 full-size pixels; the working copy is capped at 4096 px and drawn from the same bytes, one held at a time and released when the image is replaced, and the 5 px area is 5 x 5 at the 320 px analysis size.**| fixed | minor |
| C26 | Dot drag on PDFs | 09 accepts PDF | `ImageSampler.load` uses CGImageSource on the PDF URL and `kCGImagePropertyPixelWidth/Height` (ImageSampler.swift:41-49). If ImageIO gives no pixel props, MaxPixelSize = 1 and every sample is one colour. If it cannot open the PDF, the sampler is nil and dots never move **Fixed in commit "Fix Group 3: Image door": the sampler read PDFs through ImageIO's pixel size, which a PDF does not give; the first page is rendered with its long side at 3000 px, and the file info reports that size.**| fixed | major if it fails |
| C27 | Selected dot label (name + hex) | 10 | placed inside the photo (IDV:551-570; ImageFit.label 428-434). Capsule is a fixed rgba(11,11,12,.78) in both modes (Colors.swift:248), with text `textPrimary`/`textSecondary`, which are #18181b/#5b5d63 in light mode, so the label is unreadable in light mode **Fixed in commit "Fix Group 3: Image door": the pill was a fixed dark capsule under light-mode dark text; its light value is now panel.top's, so text.primary and text.secondary read on it in both modes (same shape, no new colour).**| fixed | major |
| C28 | Pick spot button (toggle) | 10 | `beginPick`/`cancelPick` (IDV:381-386; IDM:304-309); the button looks the same while active | works | - |
| C29 | Pick mode banner + crosshair | user decision | banner with Cancel (IDV:472, 493-507). Crosshair is pushed from `onContinuousHover` (IDV:473-480), so it appears only after the pointer moves. Same light-mode readability problem as C27 **Fixed in commit "Fix Group 3: Image door": the banner shared the C27 pill and the crosshair waited for pointer movement; the pill follows the surface token, and the crosshair shows as pick mode starts when the pointer is already over the photo.**| fixed | minor |
| C30 | `I` key on the result → Pick spot | user decision; 10 shows "I" | menu → `image.beginPick()` (KM:249-252); menu title still reads "Pick from screen" | works | - |
| C31 | Esc cancels pick | user decision | door key handler (IDV:47) and banner `.cancelAction` (IDV:501) | works | - |
| C32 | Click the photo in pick mode | user decision | `onTapGesture` → `pick(at:)` → `commitSample` for the selected tone (IDV:461-463; IDM:313-318). If the selected tone is locked, or the sampler isn't loaded, pick mode ends and nothing happens, with no message **Fixed in commit "Fix Group 3: Image door": a pick on a locked tone or before the pixels loaded did nothing; a pick now sets a locked tone too (it stays locked), and before the pixels load it waits for them.**| fixed | minor |
| C33 | Pick spot with no tone selected (adds a tone) | IDM doc comment | `deselect()` (IDM:330) is never called and `run` always selects a tone (IDM:176-179), so the add-tone branch (IDM:320-326) cannot be reached. Pressing a dot in pick mode commits the pick to the previously selected tone, then selects the pressed dot (IDV:526-527) **Fixed in commit "Fix Group 3: Image door": nothing called deselect(), and a dot press in pick mode picked for the previous tone; a click on the photo away from the dots or Esc clears the selection so Pick spot adds a tone (max 7), and in pick mode a dot press picks that spot for the tone being picked for without selecting the dot.**| fixed | minor |
| C34 | Coverage bar | 10 | width by weight, 2 apart (IDV:356-371) | works | - |
| C35 | Tone cards (click selects, 2 px outline) | 10 | IDV:304-307, 581-613. At 1200 wide, 7 cards are about 93 pt each and names truncate (`lineLimit(1)`, IDV:596) | works | minor |
| C36 | Re-sample button + `R` | 10 | `resample()` (IDV:375-380, 50-52; IDM:217-223) reclusters but also clears every lock and every hand-dragged sample, with no undo. Lock tone does not survive Re-sample (doc 02 principle 6) **Fixed in commit "Fix Group 3: Image door": resample() cleared every lock and hand sample; a dragged or picked dot now locks its tone, Re-sample keeps locked tones with their sample points and colours and re-reads only the unlocked ones, and ⌘Z takes it back.**| fixed | major |
| C37 | Open in Iterate button + Return | 10 | `openInIterate` → `factory.fromImage` with hand samples → .palette(id) (IDV:229-245, 388-393, 48; IDM:358-367; App/Services/PaletteFactory.swift:83-94). Errors are only logged. Return needs door focus (IDV:27-32) | works | minor |
| C38 | Inspector: heading, swatch, rows, explanation, neighbours | 10 | App/Image/ImageInspector.swift:11-46; IDM:407-462. About 596 of 652 pt used at 760 high with no scroll, so a long explanation could clip | works | minor |
| C39 | Inspector Lock / Unlock tone | 10 | `toggleLock` reruns with locks (ImageInspector.swift:48-50; IDM:227-235) | works | - |
| C40 | Inspector Drop | 10 | `dropSelected` (ImageInspector.swift:51-53; IDM:238-252). Disabled at 3 tones with no reason shown | works | minor |
| C41 | Inspector shown only on the result | 07 / screens 09, 10, 34 | ShellView.swift:37, 63 | works | - |
| C42 | Hover a tone lights its regions; hover the image pulses the nearest tone | 06 §4.4 Behaviour | not built (no hover handlers besides the crosshair) **Fixed in commit "Fix Group 16: Start and the doors": cause: neither the tone cards nor the photo had hover handling. Fix: hovering a card dims the photo outside that tone's regions (a nearest-tone map of the photo); hovering the photo pulses the dot of the tone nearest the colour under the pointer (a steady larger dot under Reduce motion).** | missing | minor |
| C43 | Back to the drop zone / choose another file from a result | 06 §4.4 (drop zone accepts paste and picker); 10 draws none | `clear()` (IDM:143) is never called. The result has no Choose or Paste, and ⌘V is gone. File > New from image only sets .image (KM:175), so the result stays. Dropping a new file on the window is the only way to change images for the life of the window **Fixed in commit "Fix Group 3: Image door": clear() was never reachable from a result; a New image button in the header (left of Tones) goes back to the drop zone, and a file dropped on the photo replaces it; both ask nothing, and over edited or locked tones the replacement is one ⌘Z step.**| fixed | major |
| C44 | Pick from screen overlay (screen 27: "Picking for", nearest tone + ΔE, 1 px/5 px area, esc) | 27 | system NSColorSampler (IDM:510-519), as doc 08 §6.3 allows. None of the 27 extras are built; `nearestTone()` (IDM:347) is unused **Fixed in commit "Fix Group 3: Image door": none of screen 27's extras were built; Pick spot now shows who the pick is for, a 1 px / 5 px area switch, esc, and under the pointer the colour with the nearest tone and its ΔE (Pick from screen keeps the system loupe, as doc 08 6.3 allows).**| fixed | minor |
| C45 | Fit at 1200x760 (result) | 07 §3 min window | estimate: non-photo parts about 252 of 636 pt, photo about 384; no inner scroll **Works (verified in commit "Fix Group 19: layout polish"): measured offscreen with fuji.jpg: the header, coverage bar, tone cards and buttons need about 260 at 1200 x 760, leaving the photo, which flexes, about 375 of the 636 panel; the same holds at 1440 x 900 and 2500 x 1480 (Group19Tests.c45).** | works | - |

## Seed colour (screen 11)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| C46 | Sidebar "Seed colour" / ⌥⌘S | 07 §3, §7.1 | SidebarModel.swift:125; KM:176 | works | - |
| C47 | Seed field: live parse | 06 §4.5: hex, rgb(), hsl(), oklch(), pasted colour | `setText` → `LibraryCatalog.detect` (App/Seed/SeedDoorModel.swift:44-53). Takes only `#RGB`/`#RRGGBB` (with #) and `oklch(...)` (Packages/KoppsaLibrary/Sources/KoppsaLibrary/Catalog.swift:219-223). Not accepted: rgb(), hsl(), hex without #, or the "L · C · H" form the field shows **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the field used LibraryCatalog.detect (#RGB, #RRGGBB, oklch); SeedColourParser now reads hex (3, 4, 6, 8 digits, # optional, alpha ignored), rgb()/rgba(), hsl()/hsla(), oklch(), oklab(), color(display-p3/srgb) and CSS named colours; out-of-gamut input is mapped to sRGB and the field notes "clamped to sRGB".** | partial | minor |
| C48 | Invalid input message | 06 §4.5 "Not a colour Koppsa can read" under the field | not built; invalid text silently keeps the last seed (SeedDoorModel.swift:50-53; SeedDoorView.swift:55-83) **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": the message was not built; unreadable text now shows "Not a colour Koppsa can read" under the field in the error style, and the last valid seed stays.** | missing | minor |
| C49 | Swatch + L/C/H readout | 11; 07 §8.1 (no "oklch") | `lchText` "L 43.1 · C 0.190 · H 266" (SeedDoorView.swift:59-74; SeedDoorModel.swift:103-105) | works | - |
| C50 | Return in field | - | `onSubmit` moves focus back to the door (SeedDoorView.swift:68) | works | - |
| C51 | Pick from screen button + `I` | 11; 07 §7.1 | `CommandRouter.pickFromScreen` → loupe → `pendingSeedColor` → `consumePending` → `setSeed` (SeedDoorView.swift:27-34, 52; KM:253-262; SeedDoorModel.swift:68-72). With the field focused, `I` types "i" (KM:152-165) | works | - |
| C52 | Four proposal cards: strip lightest first, seed lock badge, contrast line | 11 | SeedDoorView.swift:85-124; SeedDoorModel.swift:91-121 | works | - |
| C53 | Open on each card | 11; 06 §4.5 | `factory.fromGenerated` → .palette(id) (SeedDoorView.swift:107, 127-143; PaletteFactory.swift:98-105). Errors are only logged | works | - |
| C54 | Grid inside an inner ScrollView | 07 §3 "No inner scroll boxes" | `ScrollView` with indicators hidden (SeedDoorView.swift:36-42). Estimate at 760 tall: needs about 456 of 474 pt, so it fits, but any overflow scrolls in a hidden inner box **Fixed in commit "Fix Group 9: rule conflicts": cause: the Seed grid was in a hidden-indicator inner ScrollView. Fix: it is gone; the Seed page fits at 1200x760 (620 of 636 pt, measured) and scrolls as one past that.** | partial | minor |
| C55 | Field focus stroke | 11 | `.kGradientStroke(shape, .focus)` is always drawn, focused or not (SeedDoorView.swift:82) **Fixed in commit "Fix Group 20: interaction polish": cause: the Seed field drew the glow focus stroke all the time. Fix: the glow stroke only while the field is focused, the card's calm stroke at rest, over 120 ms (Group20Tests.c55).** | unverified | minor |
| C56 | Light mode | light readability | swatch ring is white 0.15 in both modes (Colors.swift:256), so it disappears on light swatches **Fixed in commit "Fix Group 21 and close out the audit": cause: the seed swatch's 1 px ring was white 15% in both modes, so it vanished on a light swatch in light mode. Fix: seed.field.ring keeps white 15% in dark (screen 11) and takes card.stroke.top's light value (black 11%) in light, an existing token's value, not a new colour (Group21Tests.c56).** | partial | minor |
| C57 | 2500x1480 | - | cards stretch to about 1000 pt wide with fixed 150 strips, leaving the lower half of the panel empty **Fixed in commit "Fix Group 19: layout polish": cause: the Seed strips were 150 high at any width, so at 2500 x 1480 the cards were about 1080 wide and the lower half of the panel was empty. Fix: the strip keeps the drawn 528:150 shape as the cards widen, but only as far as the two rows still fit under the field (measured), up to 300 (SeedDoorView.stripHeight); 1440 keeps 150, 2500 x 1480 gives 300, a wide short window grows only as far as fits (Group19Tests.c57).** | partial | minor |
| C58 | Strip segments touching | 11 draws joined strips | spacing 0 (SeedDoorView.swift:88). Matches the design but conflicts with the "filled items touching" rule **Fixed in commit "Fix Group 9: rule conflicts": cause: the Seed strip used spacing 0. Fix: it is a KSwatchStrip, 2 pt apart, the lock overlay kept (F68).** | partial | minor |

## Harmony (screens 12, 39-43; Wheels board)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| C59 | Sidebar "Harmony" / ⌥⌘R | 07 §3, §7.1 | SidebarModel.swift:126; KM:177 | works | - |
| C60 | Drag the wheel to turn every handle | 12 | `dragGesture` turning (App/DesignSystem/Wheels/KHarmonyWheel.swift:194-218) → binding → `setWheel` (App/Harmony/HarmonyDoorView.swift:43-44; App/Harmony/HarmonyDoorModel.swift:76-80) | works | - |
| C61 | Drag a non-base handle to stretch | 12, 39, 41, 43 | `handleIndex` + `drag(handle:to:)` (KHarmonyWheel.swift:22-40, 185-192) | works | - |
| C62 | Handles on complementary / square | 40, 42 "fixed" | the drag is reset to 1 in `setWheel` (HarmonyDoorModel.swift:78), so the handle doesn't move | works | - |
| C63 | ← → turn the base hue | 12 keycaps | door handler (HarmonyDoorView.swift:59-63) and wheel handler (KHarmonyWheel.swift:117-126) | works | - |
| C64 | Wheel: scroll on it / type a value | Wheels board ("drag around, scroll on it, or type a value") | no scroll-wheel handler on KHarmonyWheel and no hue entry **Fixed in commit "Fix Group 16: Start and the doors": cause: the harmony wheel took drags and arrow keys only. Fix: the scroll wheel turns the base hue one arrow step per wheel step, one history change per scroll run; clicking the hue value types one ("210" or "210°"), Return sets it, esc leaves it, and keys return to the wheel.** | missing | minor |
| C65 | Structure segmented (6) | 12 | `setStructure` (HarmonyDoorView.swift:71-74; HarmonyDoorModel.swift:70-73) | works | - |
| C66 | Structure description | 39-43 (none on triad) | HarmonyDoorModel.swift:175-184 | works | - |
| C67 | Stretch ruler (° or ×), "fixed" at 40% | 12, 39-43 | HarmonyDoorView.swift:110-131; HarmonyDoorModel.swift:134-167 | works | - |
| C68 | Base chroma ruler with grey→hue bar | 12 | HarmonyDoorView.swift:81-83; HarmonyDoorModel.swift:96-99, 207-210 | works | - |
| C69 | Mood words (one selected) | 12; 06 §4.5 | `setMood` sets lightness and chroma (HarmonyDoorView.swift:133-146; HarmonyDoorModel.swift:101-104). Hidden when topic data is missing. Initial base chroma comes from "calm" (HarmonyDoorModel.swift:54); not checked against 12's 0.110 | works | - |
| C70 | Result label + strip | 12, 39-43 | HarmonyDoorView.swift:85-96; HarmonyDoorModel.swift:188-194 | works | - |
| C71 | Open in Iterate | 12 | `factory.fromGenerated` → .palette(id) (HarmonyDoorView.swift:97-105, 148-164; HarmonyDoorModel.swift:108-113). Errors are only logged | works | - |
| C72 | Handle outline colour | 12: `border 3px solid #f4f4f5`; user rule: no dark outlines on handles | `strokeBorder(KColor.textPrimary)` (KHarmonyWheel.swift:178), which is #18181b in light mode, so handles get a dark outline **Fixed in commit "Group 6: light mode outlines; colour list for design": handles were stroked 3 px in text.primary, near-black in light; now 1 px in the subtle border token (line).** | fixed | minor |
| C73 | Wheel scale at 1200x760 | 07 §3 min window | `wheelScale` caps at 1 and leaves room for the measured picker (HarmonyDoorView.swift:24-28; App/Shell/ShellLayout.swift:38-41). Estimate: box about 488 wide, so scale 1 | works | - |
| C74 | Controls in an inner ScrollView | 07 §3 "No inner scroll boxes" | `ScrollView { controls }` with indicators hidden (HarmonyDoorView.swift:48-50) **Fixed in commit "Fix Group 9: rule conflicts": cause: the Harmony controls scrolled in their own box. Fix: it is gone; the wheel still shrinks to fit, and the page fits at 1200x760 (604 of 636 pt, measured) and scrolls as one past that.** | partial | minor |
| C75 | 2500x1480 | - | wheel stays at 430 (cap 1) while the rulers and result strip stretch to about 1700 pt (HarmonyDoorView.swift:107) **Fixed in commit "Fix Group 19: layout polish": cause: the wheel was capped at its drawn 430, so at 2500 x 1480 the rulers and result strip took about 1700. Fix: once the controls have their drawn 650, the room past it goes to the wheel, up to twice its size and never taller than the row (HarmonyDoorView.wheelScale), and the controls stop at twice their drawn width; at 2500 the wheel is 860 and the controls about 1280; 1440 keeps 430 (Group19Tests.c75, FitTests).** | partial | minor |
| C76 | Wheel VoiceOver adjust | 06 §8 | `accessibilityAdjustableAction` (KHarmonyWheel.swift:130-133) | works | - |


Paths are relative to the repository root. "est." = layout arithmetic from KMetrics, not a rendered check.
Main content box: 1200x760 (rail, inspector) = 712 x 636 pt (ShellLayout.swift:26-34); 1440x900 = 784 x 776; 2500x1480 = 1844 x 1356. No ScrollView or clipping round IterateView or the inspector (MainArea.swift:19-24, 73-85).

## Iterate default (screens 13, 45, 49)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D1 | Header name and tags | 13 | IterateView.swift:187-203, display only | works | – |
| D2 | Branch button | 13; doc 06 4.6 "Branch any state", 5.3 | IterateView.swift:252-257 → newBranch History.swift:559. Disabled unless the cursor already has a later change (canBranch History.swift:552-555), so it is disabled at the tip of history, which is the usual state. No reason is shown **Fixed in commit "Fix Group 2: commands, history, branch, Esc": canBranch needed later changes after the cursor; at the latest change Branch now forks the cursor's change again from its parent, names it Branch N and switches to it; when unavailable the tooltip gives the reason.**| fixed | major |
| D3 | Compare button | 13, 16 | IterateView.swift:258-263 → toggleCompare History.swift:609; disabled until there are 2 heads (:614) | works | – |
| D4 | What's missing button, W | 13, 15; doc 07 7.2 | IterateView.swift:264-271; W menu-bound KoppsaMenus.swift:201 → toggleWhatsMissing Missing.swift:143. Disabled with no reason when the engine has no suggestion | works | – |
| D5 | Card click, ⌘-click | doc 06 4.6 | IterateView.swift:400-403 → clickCard Tone.swift:235 → select Document.swift:299 | works | – |
| D6 | Card double-click → tone by tone | decision: on purpose only | Tone.swift:236-238 using NSApp.currentEvent.clickCount (IterateView.swift:402) | works | – |
| D7 | Lock badge on card | 13 | IterateView.swift:350-359 → toggleLock Document.swift:341 | works | – |
| D8 | Card text at min window / many tones | 49 drops the L/C/H line | IterateView.swift:367-375 always shows it. At 1200 five cards are ~134 pt wide (106 pt inside): the values line truncates. With 7-9 tones (~93-70 pt) the name, hex and contrast lines truncate too (est.) **Fixed in commit "Fix Group 11: History, branches, Compare": cause: the values line fell back to L alone instead of leaving, as screen 49 draws it. Fix: where L, C and hue do not fit the card the line goes (an empty fallback); measured offscreen, the line is wider than a card at seven tones at 1200.** | partial | minor |
| D9 | Card sheen | gradient on a palette colour allowed only on Iterate tone cards | IterateView.swift:384-386 | works | – |
| D10 | Lightness track drag | 13; doc 07 2.5 | IterateView.swift:412-419 → KToneTrack.swift:241-252 → previewLightness/commitLightness Document.swift:288-294 | works | – |
| D11 | Track marker click selects | doc 07 2.5 | KToneTrack.swift:243-245 dragBegan → binding → session.select | works | – |
| D12 | Track arrow keys | doc 07 2.5 | KToneTrack.swift:260-268 | works | – |
| D13 | Selected marker on track | doc 07 2.5 "the selected one ringed" | KToneTrack.swift:276: selection is drawn only for .dots. Iterate uses .bars, so the track never shows which tone is selected **Fixed in commit "Fix Group 10: Iterate main job": cause: the selected ring was drawn only for the dots style and Iterate uses bars. Fix: both styles ring the selected marker; a bar marker's ring turns to the handle ring when selected.** | partial | minor |
| D14 | Colour map Chroma / Light | 13, 45 | ColourMap.swift:296-300 → session.colourMapView | works | – |
| D15 | Map dot drag | decision: draggable dots | ColourMap.swift:340-354 → previewMap/commitMap Tone.swift:330-336; a locked tone stays put, a press selects | works | – |
| D16 | Map dot rings in light mode | user rule: no dark outlines on handles | ColourMap.swift:128-133, 319, 332: the ring is textPrimary at 0.7 opacity, which is #18181b in light (Colors.swift:132). That gives a near-black outline on every draggable dot **Fixed in commit "Group 6: light mode outlines; colour list for design": the ring was text.primary at 0.7, near-black in light; it is now the light foreground (text.primary as dark mode draws it) in both modes, with the selected dot’s 2 pt gap and 2 px ring as before. The same goes for the selected tone-track dot, the Systemize chart dots and the Library range ring.** | fixed | minor |
| D17 | Map card width | decision: clamp(300, 28% of row, 520) | IterateView.swift:563-569, 162 | works | – |
| D18 | Mood dials: drag, scroll, arrows, double-click reset | doc 07 2.5, 6.3 | IterateView.swift:608-675 → Dials.swift:43-88 | works | – |
| D19 | Dial size and text | decision: no cap, value max(11.4, 0.09 d), label 15 | IterateView.swift:576-603 | works | – |
| D20 | Dials at 1200x760 | 49 | Mood content ~356 pt wide; four 88 pt dials = 352, Spacer min 0 (IterateView.swift:439), so the dials are ~1 pt apart (est.) **Fixed in commit "Fix Group 11: History, branches, Compare": cause: at 1200 x 760 the map card kept 300 and left Mood 356 pt for four 88 pt dials, about 1 pt apart. Fix: the map card gives way where the row is too narrow (256 at the minimum window) so the dials sit 16 apart at 88; from 1440 up the map keeps 300 or more; the map header still fits (measured).** | partial | minor |
| D21 | Keep mood while shuffling | doc 07 6.3: on by default | IterateView.swift:428-431; PaletteSession.swift:167 | works | – |
| D22 | Shuffle strength ruler | 13: 0.35 | IterateView.swift:447 → KRuler drag/scroll/keys KRuler.swift:141-159 | works | – |
| D23 | Shuffle unlocked, Space | doc 07 7.2 | IterateView.swift:449-454; Space menu-bound KoppsaMenus.swift:195 → Document.swift:349 | works | – |
| D24 | Shuffle one, ⇧Space | doc 07 7.2 | IterateView.swift:455-460 (disabled with no selection) → Document.swift:355 (last selected only) | works | – |
| D25 | ⌥Space within mood | doc 07 7.2 | menu only, KoppsaMenus.swift:197 → Document.swift:361 | works | – |
| D26 | Shuffle row at 1200x760 | 49 drops "Shuffle one" | IterateView.swift:448-471 always shows both. They need ~460 pt and get ~368 pt, so labels truncate and Previous shuffle is squeezed or pushed out (est.) **Fixed in commit "Fix Group 1: panels fit at minimum window": where the row is too narrow, Shuffle one is left out as on screen 49 (⇧Space and the menu keep it); buttons never squeezed.**| fixed | major |
| D27 | Previous shuffle | 13 | IterateView.swift:462-470 → previousShuffle History.swift:275 | works | – |
| D28 | "Shuffle found nothing" notice | doc 06 4.6 states table | apply() returns false silently (Document.swift:223-228). No notice text anywhere in App/ **Fixed in commit "Fix Group 10: Iterate main job": cause: a shuffle with no candidate returned false with no word. Fix: Space, ⇧Space and ⌥Space show the info toast "No tone fits these limits. Unlock a tone or loosen the mood." (doc 06 4.6).** | missing | minor |
| D29 | Click on empty space clears the selection | — | IterateView.swift:148 → clickEmptySpace Tone.swift:247 (default layout only) | works | – |
| D30 | 1 to 9 select | doc 07 7.2 | IterateView.swift:554-556 → selectTone Document.swift:311 | works | – |
| D31 | L lock, ⌫ remove | doc 07 7.2 | menu-bound KoppsaMenus.swift:198, 200 | works | – |
| D32 | ⌘= Add tone | doc 07 7.2, 8 (Palette menu) | KoppsaMenus.swift:100-101 always disabled (TODO design); router no-op :228 **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": the menu item was always disabled and the router did nothing; both now run Add tone, as do the ⌘K row and the + tile after the last card. Six and seven tones use screen 56's cards (8 apart, radius 18, padding 12, name 13, hex 11, L only).** | missing | major |
| D33 | B key | doc 07 7.2 | Menu item enabled whenever on Iterate (KoppsaMenus.swift:120), but newBranch silently no-ops when !canBranch (History.swift:561) **Fixed in commit "Fix Group 10: Iterate main job": cause: B and the menu called newBranch, which returned silently when it could not branch. Fix: they now say why in an info toast (the branch reason), and the New branch menu item shows that reason as its tooltip.** | partial | minor |
| D34 | Palette inspector Rename (pencil) | 13 | ToneSelectedViews.swift:381-390: disabled, TODO(H10) **Fixed in commit "Fix Group 10: Iterate main job": cause: the pencil was a disabled placeholder (TODO H10). Fix: it opens screen 61's inline rename field and pill in the inspector; Return or a click away saves through the store's name rule, esc cancels, a refused name shows its sentence; every window showing the palette takes the name.** | missing | minor |
| D35 | Palette inspector: origin, signature, grid, changes, saved | 13 | ToneSelectedViews.swift:365-507, display only | works | – |
| D36 | Key focus | doc 07 7.2 | IterateView.swift:92-100 sets focus only onAppear. Inspector rulers are focusable (KButtonStyle.swift:206) and live outside IterateView, so after using one, the view-bound keys (1-9, ←→, Return, Esc, ⌥⌘C) may not reach Iterate **Fixed in commit "Fix Group 2: commands, history, branch, Esc": focus was set only on appear, so after a ruler took it Iterate's keys stopped; Iterate takes focus back after each change unless a text field is being edited.**| fixed | – |
| D37 | Light mode hints | 45 | Tags and ticks have light values (Colors.swift:271-272, 334-335). textHint #86888e on bgCard #f6f6f7 is ~3.4:1; trackRangeJoin "to" #b4b6bb is ~1.9:1 (Colors.swift:134, 355) **Waiting for design values, see light-mode-colours.md (rows 11 and 5).** **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): text.hint (row 11) and track.range.join (row 5) of light-mode-colours.md need light values (Group21Tests).** | waiting for design values | minor |
| D38 | Dark-mode window background | user rule: no near-black backgrounds | bgWindow #0b0b0c (Colors.swift:127), shell-wide, not Iterate-only **Kept: window background #0b0b0c was decided for Koppsa; value change is the user's, see light-mode-colours.md.** | broken | minor |
| D39 | Knob and ghost-button gradients | user rule: palette colours are flat (rule corrected: UI gradients are the design) | KDial.swift:259-262 radial knob; KGradient.ghostFill on Previous and Tones buttons (IterateView.swift:241, 465). These are design-system specs, so it is unclear whether the rule covers them **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | works | – |

## Iterate tone selected (screens 14 inspector, 58)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D40 | Selecting keeps the default layout | decision | Document.swift:298-307; Tone.swift:241-243 | works | – |
| D41 | Tone inspector L/C/H rulers | 14 | ToneSelectedViews.swift:269-297 → previewToneValue/commitToneValue Tone.swift:376-382. Disabled when locked, with no hint | works | – |
| D42 | hex / lch / p3 rows copy on click | 14; doc 06 7.2 | ToneSelectedViews.swift:307-326 → copyText Tone.swift:497 | works | – |
| D43 | Before swatch, Against the others | 14 | ToneSelectedViews.swift:251-267, 328-349 | works | – |
| D44 | Lock / Split / Remove | 14 | ToneSelectedViews.swift:351-360 | works | – |
| D45 | Tone inspector height at 1200x760 | 49 | Header, swatch, 3 rulers, 3 value rows, 4+ against rows and actions come to ~760 pt against ~640 pt. There is no ScrollView (MainArea.swift:73-85), so it overflows. It gets worse with more tones (est.) **Fixed in commit "Fix Group 1: panels fit at minimum window": the inspector scrolls as one past its height, padding inside the scroll (measured 794 in 652 at 1200x760; 2 over even at the drawn 1440x900, so it cannot fit as drawn).**| fixed | major |
| D46 | Gamut badge | doc 06 4.6 gamut flag | ToneSelectedViews.swift:236-240 always says "in sRGB" **Fixed in commit "Fix Group 10: Iterate main job": cause: the badge always read "in sRGB". Fix: it shows the doc 02 5.4 flag for the tone as stored: "in sRGB", "P3 only" or "Out of gamut".** | partial | minor |
| D47 | Right-click menu items | 58 | IterateView.swift:481-512; ToneMenu Tone.swift:176-186 (adds "Tone by tone" on top, per decision) | works | – |
| D48 | Copy hex / LCH / CSS variable / SwiftUI | 58 | Tone.swift:482-491, 144-155 | works | – |
| D49 | ⌘C | doc 07 7.2 (Settings format) | onCopyCommand hard-codes .hex (IterateView.swift:96-99). The key path :550 uses Settings. If Edit > Copy wins ⌘C, the Settings copy format is ignored **Fixed in commit "Fix Group 10: Iterate main job": verified broken: Edit > Copy (⌘C) lands in onCopyCommand, which copied hex whatever Settings said. Fix: it runs copyCommand, the Settings format, as the key path does.** | unverified | minor |
| D50 | ⌥⌘C | doc 07 7.2 | IterateView.swift:550 → copy(.lch) | works | – |
| D51 | Copied toast | 58; doc 06 7.2 "brief" | IterateView.swift:89-91. No timeout: it is cleared only by the next action (Document.swift:217, 248, 321) **Fixed in commit "Fix Group 4: Apply, Systemize, Export": same cause as E87; the Copied toast leaves after 4 s (hover pauses it), and it still clears on the next action.**| fixed | minor |
| D52 | Menu "Split into two" | 58 | Disabled only when locked (IterateView.swift:509). beginSplit needs exactly one selected tone and fewer than 9 tones (Missing.swift:180-190), so it silently does nothing with a multi-selection or 9 tones **Fixed in commit "Fix Group 10: Iterate main job": cause: the tone menu called beginSplit, which needs exactly one selected tone and an unlocked one under the most tones. Fix: the item splits the tone it was opened on (selecting it alone), and is off with a tooltip reason when that tone is locked or the palette is full; the Palette menu item shows the same reason.** | partial | minor |
| D53 | Menu "Find similar in library" | 58 | Tone.swift:521 → similarRequest uses the whole palette (KoppsaMenus.swift:289-293), not the tone **Fixed in commit "Fix Group 10: Iterate main job": cause: the tone menu ran the Palette menu's whole-palette similar view. Fix: it opens the Library's colour search for that tone (as ⌘K's Find in library with a hex), so palettes holding a close colour come first.** | partial | minor |
| D54 | Menu Lock / Remove | 58 | Tone.swift:514-519 | works | – |

## Iterate tone by tone (screen 14 layout)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D55 | Opens only on purpose | decision | toneByTone flag PaletteSession.swift:159. Opened by double-click (Tone.swift:236), Return (IterateView.swift:531-534), the card menu (Tone.swift:522), View > Tone by tone (KoppsaMenus.swift:204) and the command palette (CommandPalette.swift:211; "Open tone by tone" toggles, so it also closes) | works | – |
| D56 | Done button | decision | ToneSelectedViews.swift:26-36 → closeToneByTone Tone.swift:222 | works | – |
| D57 | Esc | decision: Esc closes | IterateView.swift:535-538 → escape Tone.swift:474-476. With an alternative previewed, the first Esc only cancels it and a second Esc closes; Done closes in one press. Done's .cancelAction (ToneSelectedViews.swift:32) is probably pre-empted while IterateView has focus **Fixed in commit "Fix Group 2: commands, history, branch, Esc": an alternative preview took its own Esc before tone by tone closed; Esc now closes tone by tone in one press.**| fixed | minor |
| D58 | Click the same card closes | — | Tone.swift:239-240 | works | – |
| D59 | Alternative swatch: click previews, second click takes | 14 | ToneSelectedViews.swift:80-94 → Tone.swift:449-458 | works | – |
| D60 | Current swatch click puts the tone back | 14 | ToneSelectedViews.swift:96-105 → cancelAlternative | works | – |
| D61 | ← → step, Return takes | doc 07 7.2 | IterateView.swift:520-530 → Tone.swift:441-458 | works | – |
| D62 | Locked tone | — | alternativeTone is nil for a locked tone (Tone.swift:427-430): swatches show but clicks and arrows do nothing, with no hint **Fixed in commit "Fix Group 10: Iterate main job": cause: a locked tone's alternatives were clickable but did nothing. Fix: the hint reads "Locked: unlock the tone to swap it" and the swatches are off at the disabled opacity.** | partial | minor |
| D63 | Hint row fallback | 14 | ViewThatFits ToneSelectedViews.swift:47-62 | works | – |
| D64 | "<tone> in use" card | 14 | ToneSelectedViews.swift:121-197 | works | – |
| D65 | Ratio colour in light mode | 45 | statusWarn is unmatched #f0a37f in both modes (Colors.swift:137): ~2:1 on a light card **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| D66 | Layout at 1200x760 | 49 (minimum window) | header 40 + cards 204 + Alternatives ~230 + In use ~180 + gaps 60 = ~714 pt against 636 pt. Plain VStack (IterateView.swift:132-137), cards at a fixed height, so it overflows the panel by ~80 pt (est.) **Fixed in commit "Fix Group 1: panels fit at minimum window": the cards give way (FitColumnLayout, 204 down to their least, compact cards keep name and hex); least height 631 in 636 at 1200x760.**| fixed | major |
| D67 | Layout at 2500x1480 | — | InUseCard has maxHeight ∞ (ToneSelectedViews.swift:164), leaving ~800 pt of empty card; swatches stretch to ~150x30 **Fixed in commit "Fix Group 11: History, branches, Compare": cause: InUseCard took maxHeight infinity and a trailing spacer, stretching into ~800 pt of empty card on a large window. Fix: the card is as tall as its samples, the column aligned to the top; swatches still stretch in width.** | partial | minor |
| D68 | Flat swatches, no dark outlines | decision | Alternatives are flat fills (ToneSelectedViews.swift:84); the outline is textPrimary only on the shown candidate | works | – |

## Iterate split (screen 57)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D69 | Start split | 57; doc 07 §1 (menu, inspector, right-click) | beginSplit Missing.swift:187 from KoppsaMenus.swift:199, ToneSelectedViews.swift:358, Tone.swift:520 | works | – |
| D70 | Split cards and bracket | 57 | IterateView.swift:278-338; splitBracket Missing.swift:214 | works | – |
| D71 | Bracket label in light mode | 45 / 57 | glowTo #ceacf7 on bgPanel #fbfbfb (Colors.swift:141, 281): ~1.8:1 **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| D72 | Split along segmented control | 57 | MissingSplitViews.swift:161-163 → setSplitMode Missing.swift:192 | works | – |
| D73 | Distance ruler | 57 | MissingSplitViews.swift:166-167 → setSplitDistance Missing.swift:199 | works | – |
| D74 | Merge back, close ×, Esc, Fewer tones (−) | 57 | cancelSplit Missing.swift:238 via MissingSplitViews.swift:148, 184; Tone.swift:468; IterateView.swift:229 | works | – |
| D75 | Keep split | 57 | Missing.swift:228-235, both new tones selected | works | – |
| D76 | More tones (+) | 57 draws it inactive | IterateView.swift:232 empty action, canMoreTones false (Missing.swift:223) | works | – |
| D77 | Dials, map, track or shuffle during split | — | preview() and apply() clear splitState (Document.swift:220, 251). Turning a dial or dragging a dot silently drops the split preview **Fixed in commit "Fix Group 10: Iterate main job": cause: preview() and apply() dropped the split silently. Fix: a change during a split first merges it back, once, with the info toast "Split merged back. Keep split first to keep both halves."; the split's own mode and distance controls keep it.** | partial | minor |

## What's missing (screen 15)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D78 | Open / close (button, W, ×) | 15 | Missing.swift:143-151; CloseCircle MissingSplitViews.swift:26 | works | – |
| D79 | Suggestions: swatch, name, reason, strip | 15 | MissingSplitViews.swift:40-105; Missing.swift:92-140 | works | – |
| D80 | Add | 15 | MissingSplitViews.swift:79-83 → addMissing Missing.swift:169 (one change, card closes) | works | – |
| D81 | Try in place | 15 | :84-86 → tryMissing Missing.swift:154 (a second press takes it back). The "trying" state is shown only as an accessibility trait (:86), with no visible change on the button **Fixed in commit "Fix Group 10: Iterate main job": cause: the trying state was only an accessibility trait. Fix: while trying, the button reads "Put back" with the back arrow, and a press puts the palette back.** | partial | minor |
| D82 | Esc | doc 07 7.1 | escape Tone.swift:472-473: the first Esc drops the try, the next closes | works | – |
| D83 | Suggestion swatch ink | 15 | iterateSuggestionInk = white in both modes (Colors.swift:279, 260): low contrast on light suggestions (e.g. L 0.72) **Fixed in commit "Fix Group 11: History, branches, Compare": cause: the hex and lightness on the suggestion swatch were always white. Fix: the ink is the palette tone with the highest WCAG contrast against the suggestion, the tone cards' rule.** | partial | minor |
| D84 | Suggestion card gradient fill | user rule: palette colours are flat (rule corrected: UI gradients are the design) | LinearGradient background MissingSplitViews.swift:92-100 **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | works | minor |
| D85 | Layout at 1200x760 | 49 (minimum window) | cards fixed at 300 (IterateView.swift:128) + track + card ~346 + header and gaps = ~768 pt against 636 pt: ~130 pt overflow. Add and Try in place can fall below the panel (est.) **Fixed in commit "Fix Group 1: panels fit at minimum window": the cards give way (300 down to their least) so the suggestions stay whole; least height 575 in 636.**| fixed | major |

## Compare branches (screen 16)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D86 | Open; Done comparing; Esc | 16 | IterateView.swift:82-83, 217; escape Tone.swift:470 | works | – |
| D87 | New branch in the header | 16 | IterateView.swift:211-216, same canBranch gate as D2 **Fixed in commit "Fix Group 11: History, branches, Compare": cause: the header Branch button and Compare's New branch called newBranch, which returned silently when it could not branch. Fix: both run branchOrSayWhy, so they branch or say why in the info toast; off, they show the reason as a tooltip.** | partial | minor |
| D88 | Branch graph | 16 | CompareView.swift:134-205; History.swift:653 | works | – |
| D89 | Columns: strip, 5 figures, deltas vs main | 16 | CompareView.swift:36-122; History.swift:616-651 | works | – |
| D90 | Continue here | 16 | CompareView.swift:92 → switchBranch History.swift:578 → moveCursor | works | – |
| D91 | Make main | 16 (primary button) | CompareView.swift:95-97, disabled ("Not in this step") **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": which branch was main followed the history file's order only; PaletteDocument.mainHead now chooses main, and Make main (Compare button, branch menu, History panel) swaps it, naming the old main "previous main", as one undoable change.** | missing | major |
| D92 | More (…) | 16 draws no menu | CompareView.swift:100-108, disabled | works | – |
| D93 | Branch names and labels | 16 "Warmer dawn" / "warmer" | Auto "Branch N" with label "branch" (History.swift:526-546); no rename anywhere **Fixed in commit "Fix Group 7A: Settings, Seed parsing, branches, narrow Library collections": names were only "Branch N"; a double-click on the name or Rename in the branch menu edits it in place (return saves, esc cancels, clicking away saves), trimmed, non-empty, made unique with " 2".** | partial | minor |
| D94 | Delta colour in light mode | 45 | compareDeltaDown is unmatched #a9c7f9 (Colors.swift:289): ~1.6:1 on a light card **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| D95 | Column buttons at 1200 | 49 | Three columns ~229 pt; Continue here + Make main + More need ~250 pt, so they squeeze (est.) **Fixed in commit "Fix Group 11: History, branches, Compare": cause: Continue here, Make main and More were one fixed row, wider than a column of three at 1200. Fix: a ViewThatFits drops Make main where the row does not fit (More still holds it), screen 49's rule; measured offscreen against the column.** | partial | minor |
| D96 | No inspector on Compare | 16 | ShellView.swift:28 | works | – |

## Branch (creating / switching)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D97 | Create a branch (button, B, Palette > New branch) | doc 06 4.6 "Branch any state", 5.3; doc 07 7.2 | newBranch History.swift:559-575 writes a marker record and names it "Branch N". It only works when the cursor has a later child (after undo or history restore). At the tip the button is disabled and B does nothing **Fixed in commit "Fix Group 2: commands, history, branch, Esc": same cause as D2; B, the button, Palette > New branch and the ⌘K row all branch at the tip and ask for nothing.**| fixed | major |
| D98 | Gate while saving | — | canBranch is false while pendingRecords (History.swift:553), so Branch is disabled briefly after every change **Fixed in commit "Fix Group 11: History, branches, Compare": cause: branchUnavailableReason returned "Saving the last change" while records were pending, so Branch went off for a moment after every edit. Fix: a pending save no longer turns Branch off; newBranch already waits for the save and branches from it.** | partial | minor |
| D99 | Switch branch | 16 Continue here; 26 Restore | History.swift:578, 397 → moveLoadedCursor :203 | works | – |
| D100 | "Started branch" entry | 26 | describe() History.swift:420+ (rename op) **Works (verified in commit "Fix Group 11: History, branches, Compare"): a test branches after a change, opens History and reads the newest entry: "Started branch Branch 2", marked current.** | unverified | – |

## History (screen 26)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| D101 | Open via toolbar or ⌘Y on Iterate | 26; doc 07 7.1 | ToolbarView.swift:58; KoppsaMenus.swift:213 → toggleHistory History.swift:315 | works | – |
| D102 | ⌘Y or toolbar on Apply/Systemize/Export, or with the inspector hidden | doc 07 7.1 (⌘Y anywhere) | The panel is drawn only in the inspector under stage == .iterate (ShellView.swift:78-80). toggleHistory neither shows the inspector nor switches stage, so the button highlights and nothing appears **Fixed in commit "Fix Group 2: commands, history, branch, Esc": same cause as A28; History now shows the inspector and draws there on Apply, Systemize and Export, with the preview banner above the stage.**| fixed | major |
| D103 | Close × | 26 | HistoryViews.swift:26 → closeHistory History.swift:309 | works | – |
| D104 | Filter All / Shuffles / Edits | 26 | HistoryViews.swift:28-30 → History.swift:336-340 | works | – |
| D105 | Entry click previews | 26 | HistoryViews.swift:94-151 → previewHistory History.swift:380 | works | – |
| D106 | Back to now (esc) | 26 | HistoryViews.swift:171-175; escape Tone.swift:469 | works | – |
| D107 | Restore this (↵) | 26 | HistoryViews.swift:176-181; IterateView.swift:526-529 → moveCursor | works | – |
| D108 | "From … to now" ΔE card | 26 | HistoryViews.swift:190-236; History.swift:402-416 | works | – |
| D109 | Saved versions: click previews | 26 | HistoryViews.swift:88 → previewVersion History.swift:377 | works | – |
| D110 | Version rename (double-click) | — | HistoryViews.swift:61-79: a double-tap on the text nested in a row-level single tap (:88). Return saves, Esc cancels; clicking away leaves the field open **Fixed in commit "Fix Group 11: History, branches, Compare": cause: the version name saved only on Return; a click away left the field open and dropped the typed name. Fix: an InlineRename state saves on Return or when focus leaves (as Compare's branch rename), esc cancels; tested on the state machine.** | unverified | – |
| D111 | Save this version (⌘S) | 26; doc 07 7.1 | HistoryViews.swift:44-51 → saveVersion History.swift:351; silent no-op when this state is already saved | works | – |
| D112 | Entry list scrolling | 26 | ScrollView with indicators hidden (HistoryViews.swift:31-36). The saved-versions list doesn't scroll (:37-43), so many versions squeeze the entries **Fixed in commit "Fix Group 11: History, branches, Compare": cause: the entry list was its own ScrollView inside the inspector, an inner scroll box. Fix: the inner ScrollView is gone and the inspector scrolls the whole history panel as one.** | partial | minor |
| D113 | Preview layout at 1200x760 | 49 (minimum window) | banner ~60 + header 40 + cards 280 (fixed, IterateView.swift:115) + track + delta card (5 rows x 38) + gaps = ~730 pt against 636 pt, more with 7-9 tones (est.) **Fixed in commit "Fix Group 1: panels fit at minimum window": the cards give way (280 down to their least) so what changed stays whole; Iterate scrolls as one page past that (7 to 9 tones).**| fixed | major |
| D114 | Editing while previewing | 26 "Nothing changes until you restore" | Dragging the track or a dial during a preview calls preview(), which clears historyPreviewID (Document.swift:251); the preview vanishes silently **Fixed in commit "Fix Group 11: History, branches, Compare": cause: apply, preview and shuffle ran on the document while an earlier state was on show, and their commits cleared the preview. Fix: while a history state is previewed, edits are refused with the info toast "Restore this version to change it, or go back to now." (once while shown), and the previewed state stays.** | partial | minor |
| D115 | Light / dark row states | 26, 45 | historyRowSelected and ring are aliases with light values (Colors.swift:283-286) | works | – |


Read-only code trace. Paths relative to the repository root. Layout figures use KMetrics.Shell (toolbar 56, gap 12, main padding 28, rail 64 / sidebar 232, inspector 320): main box is 712 x 636 at 1200x760 and 1844 x 1356 at 2500x1480.

## Apply

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| E1 | Light / Dark segmented | 17, 62: switch preview mode (doc 07 1) | Binds `applyDark` (App/Apply/ApplyView.swift:47) → `applyColours` resolves roles or dark tokens (App/Session/PaletteSession+Apply.swift:60-104, 316) | works | – |
| E2 | Page / App segmented | 17 / 62 (doc 07 6.4) | Binds `applyPreview` (ApplyView.swift:50) → switch at :22-25; inspector pairs follow (+Apply.swift:441-457) | works | – |
| E3 | `D` key | doc 07 7.3: light or dark preview | Menu-bound (App/Commands/Shortcuts.swift:238) → `toggleApplyMode` (App/Commands/KoppsaMenus.swift:209-210); enabled on Apply (:122) | works | – |
| E4 | `⇧R` key | doc 07 7.3: role shuffle | View-bound only (Shortcuts.swift:237); ApplyView handles it (ApplyView.swift:59-73). Focus is set only `.onAppear` (:41); once focus leaves the Apply tree (inspector, text field) the key is not seen. Menu/command palette still run it (KoppsaMenus.swift:220) **Fixed in commit "Fix Group 12: Apply and Systemize main job": verified broken: the key handler sat on the page, focused only on appear; once a role menu, the header segments or Density took focus, ⇧R was not seen. Fix: Apply takes focus back after each change (roles, mode, preview, density, role shuffle) unless a text field is being typed in, as Iterate does (D36).** | unverified | minor |
| E5 | "Role shuffle" button | 18; doc 06 4.7: show six mappings, click one to apply | `roleShuffle()` applies a random alternative as a change *before* the grid opens (+Apply.swift:494-501); "Current" is then that random map. A hand-set role map is not among the engine's six (Roles.shuffled, KoppsaEngine Roles.swift:108-130) so it is gone from the grid; only ⌘Z restores it **Fixed in commit "Fix Group 4: Apply, Systemize, Export": roleShuffle() applied a random mapping before the grid opened; opening the grid changes nothing, Shuffle again (⇧R) only reorders the cards, and choosing a card applies it as one undoable change and closes the grid.**| fixed | major |
| E6 | Role bar: five role cards with menu | 17: Background…Highlight, tone name, chevron | Menu → `setRole` → `applyRoles` (one history change, tokens rebuilt) (ApplyView.swift:103-120; +Apply.swift:375-424). Logic traced. The label is a custom HStack (swatch shape + two texts) inside `Menu` with `.menuStyle(.borderlessButton)` (:116); macOS may flatten such labels to text/image **Fixed in commit "Fix Group 12: Apply and Systemize main job": verified broken: the logic held (setRole is one roles record and rebuilds the tokens, tested), but measured offscreen a `.borderlessButton` Menu flattens a custom label to one 16 pt text line, so the five cards were not drawn as on 17. Fix: `.menuStyle(.button)` with the plain button style draws each card whole (measured at the card's height).** | unverified | major |
| E7 | Highlight menu limits (≥60° from accent) | doc 02 10.1 via doc 06 4.7 | Disabled items for close hues (+Apply.swift:356-367) | works | – |
| E8 | Drop a swatch onto a role | doc 06 4.7, 7.1 | No `onDrop`/`dropDestination` in App/Apply **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: no drop target. Fix: each role card takes a dropped swatch: a role card's own drag (it drags its tone) or any text with a #rrggbb of a palette tone (the copy formats); anything else shows the info toast "Drop a tone of this palette onto a role".** | missing | minor |
| E9 | "Added for contrast" / "Accent is below 3:1" markers | doc 06 4.7 States | `lowContrastAccent` computed (+Apply.swift:398) but no UI shows it or synthesised roles **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: lowContrastAccent and synthesised roles had no UI. Fix: the role card shows a small warning mark beside its title with doc 06 4.7's sentence on hover ("Added for contrast", "Accent is below 3:1 on the background"), also read by VoiceOver.** | missing | minor |
| E10 | Reset roles, proportion bar, font pickers, hover contrast marks | doc 06 4.7 (not drawn on 17/62) | None built; design 17/62 omit them, doc 07 does not explicitly drop them **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: none built. Fix: Reset roles sits in each role card's menu (off with its reason when the roles are already the palette's own), and every text in the Page and App previews shows its ratio and pass or fail on hover as a tooltip. Kept: the proportion bar and the font pickers, which 17, 46, 51 and 62 do not draw and doc 07 9.4 ships the previews "as designed".** | missing | minor |
| E11 | Page preview "Oriel" | 17 | PagePreview, every colour from slots (App/Apply/PreviewViews.swift:73-166) | works | – |
| E12 | App preview dashboard | 62 | AppPreview (PreviewViews.swift:217-356) | works | – |
| E13 | Preview scaling | 51 (0.9 at 1200); sane at large sizes | Scale = width/784 with no cap (PreviewViews.swift:32). At 2500x1480 s≈2.35 (headline ~131 pt) and logical height ≈525 vs ≈555 the page needs (Spacers min 0, fixed text) → bottom cards likely cut by `clipShape` (ApplyView.swift:27). At 1200x760 ≈566 logical: fits just **Fixed in commit "Fix Group 19: layout polish": cause: the preview scale was width / 784 with no cap: at 2500 x 1480 it was about 2.35, leaving about 532 logical points of height for a page preview that needs 563, so the clip cut its foot. Fix: ScaledPreview.scale stops at 1.5 and never makes the logical height less than the content's least height (measured from a hidden copy at the reference width); past either limit the preview is laid out wider at the smaller scale. 1200 (0.91) and 1440 (1) are unchanged (Group19Tests.e13).** | unverified | minor |
| E14 | Inspector: pairs with ratio and grade | 17 (5 pairs), 62 (4 pairs) | +Apply.swift:428-458; ApplyView.swift:283-301 | works | – |
| E15 | Hint naming weakest pair / failing pair | doc 07 6.4 | `pageHint` (+Apply.swift:462-470); App hint is static text (:455) | works | – |
| E16 | "Open Systemize" / "Fix in Systemize" | doc 07 6.4: failing pair names fix and links to Systemize | Only `session.show(.systemize)` (ApplyView.swift:320); does not select the failing token **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: the inspector button only showed Systemize. Fix: it opens Systemize in the preview's mode with the weakest failing pair's token selected (else the first failing token of that mode); each pair now carries its token.** | partial | minor |
| E17 | Density (Comfortable / Compact) | 62 | `.constant(0)` + `.allowsHitTesting(false)` (ApplyView.swift:312-315): looks live, does nothing, no reason shown; still keyboard-focusable **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: Density was a constant segmented control with hits switched off and no reason. Fix: it is live: Compact draws the App preview's nav items, rows and block gaps at 0.8 of Comfortable (drawn on 62); measured shorter offscreen.** | partial | minor |
| E18 | Role shuffle card click | 18: apply that mapping | `pickRoleOption` → `applyRoles`, grid closes (+Apply.swift:504-509; ApplyView.swift:210-211) | works | – |
| E19 | Click the "Current" card | 18 | `applyRoles` returns false when map == current (+Apply.swift:411), so `roleShuffleOpen` stays true (:507): nothing happens, grid stays **Fixed in commit "Fix Group 4: Apply, Systemize, Export": applyRoles refused the unchanged map, so the grid stayed open; Current now closes the grid and keeps the roles.**| fixed | major |
| E20 | "Shuffle again" `⇧R` | 18 | Same `roleShuffle()` (ApplyView.swift:188) | works | – |
| E21 | "Keep text readable" | 18 | Drawn on, `allowsHitTesting(false)` (ApplyView.swift:181-187), commented as always on | works | – |
| E22 | Esc closes grid | doc 07 7.1 | ApplyView.swift:60-63 → `escape()` closes grid (App/Session/PaletteSession+Tone.swift:471); needs focus (see E4) | works | – |
| E23 | Way back from grid | visible way back | No close/back control (design draws none). `roleShuffleOpen` is not reset on stage change (only on new document, +Document.swift:148), so leaving and coming back shows the grid again; with E19 a mouse-only user must change roles or use Esc **Fixed in commit "Fix Group 4: Apply, Systemize, Export": roleShuffleOpen survived leaving Apply and the grid had no way out but Esc; leaving the stage closes it, and Esc, a click outside the cards or Current close it with no change.**| fixed | minor |
| E24 | Thumbnails | 18: page preview per mapping | ImageRenderer, cached per palette/tokens/mode (+Apply.swift:539-558); cache is `@ObservationIgnored` (PaletteSession.swift:226) | works | – |
| E25 | Inspector hidden while grid open | 18 draws none | ShellView.swift:28 | works | – |
| E26 | Grid at 1200x760 / 2500x1480 | 18, F1 | Thumbs flex 0…262 (ApplyView.swift:223), spacer priority −1 (:203). At 2500 thumbs stay 262 high, images `.fill`-crop wide cards | works | – |
| E27 | Light mode readability | 46 | `status.warn` has no light value (App/DesignSystem/Colors.swift:137): #f0a37f on light card ≈1.9:1 for low figures (ApplyView.swift:261) and non-AA grades (:296); `text.hint` light #86888e ≈3.3:1 for captions **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): the low figures and non-AA grades are status.warn (row 6) and the captions text.hint (row 11) of light-mode-colours.md; both need light values (Group21Tests).** | waiting for design values | minor |
| E28 | Rule: outlines | no dark outlines | Selected grid card: 2 px `proposal.selected` = text.primary (ApplyView.swift:248) → near-black 2 px ring in light mode **Not a conflict (in commit "Fix Group 21 and close out the audit"): the 2 px ring on the selected card is a selection mark, not a handle or dot outline: it follows text.primary so it reaches 3:1 on every light ground (Group 6, LightRoleTests). The no-dark-outline rule is for handles and dots, which keep the light ring and border (Group21Tests.e28).** | not a conflict | minor |

## Systemize

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| E29 | Ramp step click | doc 06 4.8: edit in inspector | `selectStep` → StepInspector (App/Systemize/SystemizeView.swift:134; PaletteSession+Systemize.swift:284; SystemizeInspectorView.swift:27-28) | works | – |
| E30 | Ramp name click → ramp settings | 66 "Click a ramp to tune" | Name button 82 wide only (SystemizeView.swift:114-124) → `selectRamp` → RampInspector | works | – |
| E31 | Arrow keys through steps | doc 06 6.5 | SystemizeView.swift:59-62 → +Systemize.swift:301-318; focus only `.onAppear` (:42) | works | – |
| E32 | `P` pin | doc 07 7.3; 19 "Pin to neutral.700 P" | Key (+Systemize.swift:293-294) and button (SystemizeInspectorView.swift:205-211) → `togglePin` (:470-473) | works | – |
| E33 | `F` next failing token | doc 07 7.3 | +Failures.swift:300-312, wraps, switches to dark view for dark failures | works | – |
| E34 | `D` light/dark | doc 07 1 (replaces T) | Menu → `setSystemizeDark` (KoppsaMenus.swift:210; +Failures.swift:315-320) | works | – |
| E35 | Esc closes ramp settings; close circle | 66 | SystemizeView.swift:58 → +Systemize.swift:295-296; CloseCircle (SystemizeInspectorView.swift:376). Esc is swallowed in every other state | works | – |
| E36 | Keys after focus moves | doc 07 7.3 | Focus set only on appear (SystemizeView.swift:42). Name fields and inspector KSegmented (focusable, KSegmented.swift:81-83) sit outside SystemizeView, so P/F/arrows may stop until the stage is re-entered **Fixed in commit "Fix Group 12: Apply and Systemize main job": verified broken: P, F, D and the arrows sat on the page, focused only on appear; a name field, an inspector segment or a cell menu kept focus. Fix: Systemize takes focus back after a change, a selection or a mode switch unless a text field is being typed in.** | unverified | minor |
| E37 | Token row click | 19 | `selectToken` (SystemizeView.swift:215) → token inspector | works | – |
| E38 | Light/Dark cell re-point | doc 06 4.8 "click a cell to re-point" | Menu of ramps → steps → `repoint` (SystemizeView.swift:248-262; +Systemize.swift:465-467). Logic traced; custom label (swatch + text) in `.borderlessButton` Menu (:280) may not render as drawn; current step marked with "  ✓" in the title text **Fixed in commit "Fix Group 12: Apply and Systemize main job": verified broken: re-pointing worked (tested from the Light and Dark cells on a ramp set to nine steps, user-set flags kept), but the cell is a custom label in a `.borderlessButton` Menu, which flattens to text (measured with the role cards). Fix: `.menuStyle(.button)` draws the swatch and label whole.** | unverified | minor |
| E39 | Token rename | doc 06 4.8 States: inline message | NameField onSubmit → `renameToken`; refusal shown under field (SystemizeInspectorView.swift:41-73, 175-177) | works | – |
| E40 | Light / Dark mode cards | 19 | Set `systemizeMode` (SystemizeInspectorView.swift:217-238) | works | – |
| E41 | Target 3.0 / 4.5 / 7.0 | 19 | `setTarget` (SystemizeInspectorView.swift:188-192; +Failures.swift:324-326) | works | – |
| E42 | "Moved for contrast" card | 19 | +Systemize.swift:371-385 | works | – |
| E43 | Step inspector rulers L/C/H | doc 06 4.8 (no screen) | Drag previews `tokenPreview`, release commits one change (SystemizeInspectorView.swift:285-310; +Systemize.swift:513-523) | works | – |
| E44 | Copy hex / lch, Clear override | doc 06 7.2 | `copyText` (SystemizeInspectorView.swift:320); `clearOverride` (:263-270) | works | – |
| E45 | Ramp settings: Steps 9/11/13, Names, Chroma in lights, Warm darks | 66 | SystemizeInspectorView.swift:378-411 → +Systemize.swift:532-563 | works | – |
| E46 | Ramp rename | doc 06 4.8 | NameField, neutral not editable (SystemizeInspectorView.swift:372-374; +Systemize.swift:476-480) | works | – |
| E47 | Lightness curve drag | doc 06 4.8 "drag a point" | Canvas, display only (SystemizeInspectorView.swift:428-461); 66 draws no handle **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the chart was a display-only Canvas. Fix: a point drags up and down (doc 06 4.8): x picks the nearest step, y reads 1.0 to 0.2; it previews while dragging and commits one setOverride at the end (one change per drag); the palette tone's own point stays.** | missing | minor |
| E48 | Failure banner (count, title, Fix all) | 20 | Built for light-mode failures only (+Failures.swift:182-203); dark failures get no banner **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: the banner counted light failures only. Fix: the banner follows the mode shown; dark failures get screen 20's card over the dark view, "… in dark mode", with the pinned holder's dark ref.** | partial | minor |
| E49 | "Fix all to nearest pass" | 20 | Re-points unpinned light failures (+Failures.swift:207-223); `.disabled` when only pinned tokens fail (SystemizeFailureViews.swift:32) with no reason; default `accent` is pinned (KoppsaTokens Build.swift:201) **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: Fix all worked on light failures only and was off with no word when only pinned tokens failed. Fix: it fixes the banner's mode, and when off its tooltip says why (only pinned tokens fail, or no step passes). The pinned default accent stays as doc 07 6.5 decides.** | partial | minor |
| E50 | Fix options + "Apply and unpin" | 20 | Radio cards → `applyFix` → applySuggestion repoints and unpins (+Failures.swift:227-280; Enforcement.swift:299-303). "Large text only" goes through the same button but only sets target, does not unpin | works | minor |
| E51 | "Export waits until you choose" | doc 07 6.5; 20 banner text | Nothing gates export on failing pinned tokens: `canExport` (+Export.swift:182), `exportNow` (+ExportWrite.swift:171-176) and store export (KoppsaStore ExportStore.swift:141-171) never check enforcement. Banner text is untrue **Fixed in commit "Fix Group 4: Apply, Systemize, Export": nothing counted failing pinned pairs, and the banner promised a wait that never came; the Export inspector now shows "<n> pinned pairs fail their contrast target" above the Export button with a Review button that leaves Export for Systemize with the first failing token selected, Export is not blocked and asks nothing, and the banner now says "Export notes it until you choose".**| fixed | major |
| E52 | Before / after previews | 20 | +Failures.swift:283-297; SystemizeFailureViews.swift:40-71 | works | – |
| E53 | Failure inspector default | 20 shows failing token | `systemizeShown` falls back to first *moved* token, not first failing (+Systemize.swift:271-282); user must click it or press F **Fixed in commit "Fix Group 12: Apply and Systemize main job": cause: with no selection the inspector fell back to the first moved token. Fix: it falls back to the first failing token, in the mode read first, then the first moved token.** | partial | minor |
| E54 | Dark view: Light / Dark segmented | 38 | SystemizeFailureViews.swift:166 | works | – |
| E55 | Dark view: "Side by side" | 38: Light, Dark, Side by side | Only two options (SystemizeFailureViews.swift:167) **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the mode switch had two options. Fix: Light, Dark and Side by side as on 38; Side by side shows the light and dark pages beside each other with their captions, the dark table kept; D goes back to light.** | missing | minor |
| E56 | Dark rules switches | 38 | `setDarkRule` → one token edit (SystemizeFailureViews.swift:293; +Failures.swift:404-407) | works | – |
| E57 | Dark table row click | 38 | Selects token, inspector swaps to token view (SystemizeFailureViews.swift:193; SystemizeInspectorView.swift:12). Back to "How dark is built" only via Light then Dark (+Failures.swift:319); Esc does nothing here **Fixed in commit "Fix Group 4: Apply, Systemize, Export": Esc on Systemize only closed ramp settings and the inspector had no back control; Esc clears any token selection, and on the dark view the token inspector has a "How dark is built" back button.**| fixed | minor |
| E58 | Dark table height | 38; no clipped inner areas | No ScrollView (SystemizeFailureViews.swift:157-180). 16 default tokens × 34 + header ≈ 610 vs ≈ 576 available at 1200x760 → last rows cut; tokens added via E59 become unreachable at any size **Fixed in commit "Fix Group 1: panels fit at minimum window": the dark page scrolls as one past its height (measured 651 in 636 at 1200x760), padding inside the scroll; added tokens are reachable.**| fixed | major |
| E59 | New token: how to open | 67 (trigger not drawn) | Only a right-click `contextMenu` on the tokens card (SystemizeView.swift:28). No button, menu item or command palette entry **Fixed in commit "Fix Group 4: Apply, Systemize, Export": New token opened only from a right-click; a New token button (plus icon) sits in the token list header, and Palette > New token… and the ⌘K row open the same flow on Systemize (the context menu stays).**| fixed | major |
| E60 | New token dialog: Name, Kind, steps, Add ↵, Cancel esc, scrim | 67 | SystemizeFailureViews.swift:304-431 → `addToken` (+Failures.swift:444-459), error under name | works | – |
| E61 | New token: switch ramp of a step row | 67 | Only right-click context menu on the swatch row (SystemizeFailureViews.swift:420-424) **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the ramp switch was only on right-click. Fix: the "Light · fuji.600" label is a menu (with a chevron and tooltip) listing the ramps; the step keeps its number where the ramp has it; the right-click stays.** | partial | minor |
| E62 | New token dialog scope | modal on Systemize | Overlay on ShellRoot (App/Shell/ShellView.swift:152); ⌘1–⌘4 still work and it stays over other stages **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the dialog sat over the window while ⌘1 to ⌘4 and other menu keys still ran, and it stayed over other stages. Fix: while it is open the menu keys are off (only quit, hide, close, full screen; undo only in the field typed in), and leaving Systemize closes it.** | partial | minor |
| E63 | Pick outline spacing | no filled items touching | Outline 2 px at offset 2, swatches 4 apart (SystemizeFailureViews.swift:406-408; Metrics.swift:1536-1538): selected outline touches neighbours; text.primary outline is dark in light mode **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the 2 px outline at 2 out reached the next swatch 4 away, and it was text.primary (dark in light mode). Fix: the swatches sit 8 apart, so the outline keeps the drawn 4 clear, and the ring is screen 67's #f4f4f5 light foreground (D16) in both modes.** | partial | minor |
| E64 | Contrast matrix, "All contrast targets met" notices | doc 06 4.8 (not drawn on 19/20) | Engine has `matrix(mode:)` (Enforcement.swift:308) with no UI **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the engine's matrix had no UI and no notices list. Fix: under the tokens, a Contrast card shows the light matrix (tokens with a target against the grounds, failing cells in the warning colour, a failing measured cell moving the token to its nearest passing step on click, the reason as its tooltip), then a Notices card: failures first, or "All contrast targets met.", then the enforcement notices.** | missing | minor |
| E65 | Inspectors without scroll | fit at 760 | Token, ramp and failure inspectors are plain VStacks (SystemizeInspectorView.swift:174, 370; SystemizeFailureViews.swift:81) in a non-scrolling InspectorView (App/Shell/MainArea.swift:73-86); two moved cards + notices could push "Pin" off **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": verified broken: measured offscreen, a step inspector is 685 high at 1200 x 760 against 652 of column, and the Systemize inspector did not scroll (the step one kept an inner scroll box). Fix: the inner ScrollView is gone and every Systemize inspector scrolls as one, like the others.** | unverified | minor |
| E66 | Light mode readability | 47 | `glow.to` same in both modes (Colors.swift:141) for selection rings: faint lilac on light; failing ratios in `status.warn` ≈1.9:1 (SystemizeView.swift:310); fail disc dark brown in light (Colors.swift:299); anchor dot #f3f3f4 on light swatches (matches 47, still near invisible) **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| E67 | Main area at 2500x1480 | scales | ScrollView with flexible steps (SystemizeView.swift:20-34) | works | – |

## Export

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| E68 | Format switches | 21; doc 06 4.9 | KToggleStyle → `setExportFormat` → draft + preset write (App/Export/ExportView.swift:44, 92; PaletteSession+Export.swift:202-206, 256-269) | works | – |
| E69 | Format row → preview | 21, 63, 64, 65 | `selectExportFormat` (ExportView.swift:45; +Export.swift:189-194) | works | – |
| E70 | SwiftUI / Figma "Later" | doc 07 6.6 | Disabled rows (ExportView.swift:48-50, 87) | works | – |
| E71 | File tabs | 64: tokens / light / dark | `selectExportFile` (ExportView.swift:143; +Export.swift:196-200). 21 also draws three tabs on the CSS view; code shows only the selected format's files **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": verified partial: every format's files switch and match the exporters (tested), but the CSS view showed one tab where 21 draws three. Fix: a one-file format shows the first file of each checked code format beside its own (at most three, as 21); a tab of another format switches to it; where the row does not fit, only the format's own files show.** | unverified | minor |
| E72 | Code preview, syntax colours | 21, 63, 64, 65 | Real exporter output, line numbers, colouring (ExportView.swift:128-230) | works | – |
| E73 | Copy | doc 06 4.9; 7.2 brief confirmation | Copies file (+Export.swift:209-213); no confirmation shown **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: Copy put the file on the pasteboard with no word. Fix: the info toast "Copied koppsa-tokens.css" (doc 07 7.2's brief confirmation).** | partial | minor |
| E74 | Preset menu: switch, save, rename, delete | 21; doc 06 4.9 | ExportInspectorView.swift:158-196 → +Export.swift:283-340. `focused = true` set in `begin()` before the TextField exists (:183-188) | works | minor |
| E75 | Destination / folder chooser | 21 | NSOpenPanel → bookmark → preset (auto-named after folder if none) (ExportInspectorView.swift:78; +ExportWrite.swift:98-151) | works | – |
| E76 | Dark switch, Attribute, Ramps, Colour format | 21 | ExportInspectorView.swift:16-37 → +Export.swift:218-246; Attribute writes the store on every keystroke (ExportInspectorView.swift:116) | works | minor |
| E77 | Export disabled states | doc 06 4.9 "Choose at least one format." | `canExport` needs formats, bookmark, preset (+Export.swift:182); hint (:177). No folder: only the "Choose a folder" well hints why | works | – |
| E78 | Export → done (28) | 28 | `exportNow` → store export → `.done` (+ExportWrite.swift:171-176, 266-274) | works | – |
| E79 | Done: Show in Finder, Copy path, Done | 28 | ExportDialogs.swift:135-157 → +ExportWrite.swift:226-236; Copy path gives no confirmation | works | – |
| E80 | Done: `koppsa-export.json` row, "7 files" | 28; Settings copy (App/Settings/SettingsCopy.swift:72) | No code writes koppsa-export.json (KoppsaStore has none); counts are one lower than drawn **Fixed in commit "Fix Group 4: Apply, Systemize, Export": no code wrote koppsa-export.json; every export now writes the preset's settings (formats and options, not the folder) as koppsa-export.json beside the files, with Koppsa's header, and the counts include it ("7 files").**| fixed | minor |
| E81 | Esc on done dialog | doc 07 7.1 | Only `.onExitCommand` on the ZStack (ExportDialogs.swift:20); no cancel-action button and no focused control in that dialog **Works (verified in commit "Fix Group 13: Systemize, Export, menus, preview guard"): Esc goes through the window's key monitor (EscapeRouter), which closes any Export dialog whatever has focus; a test sets the done dialog and Esc closes it.** | unverified | minor |
| E82 | Overwrite check: Cancel / Keep both / Replace | 22; doc 06 4.9 | ExportDialogs.swift:76-117 → +ExportWrite.swift:194-211 | works | – |
| E83 | "Don't ask again for files Koppsa wrote" | 22 | Not built **Fixed in commit "Fix Group 4: Apply, Systemize, Export": not built; screen 22 shows "Don’t ask again for files Koppsa wrote" when a listed file has Koppsa's header, and with it ticked Replace stores the choice on the preset so files with Koppsa's header are replaced without asking from then on (files without it are still asked about).**| fixed | minor |
| E84 | Folder error: Cancel / Export somewhere else / Choose folder again | 35 | ExportDialogs.swift:200-231 → +ExportWrite.swift:214-223; dialog stays if the panel is cancelled | works | – |
| E85 | Folder error trigger | 35 "can't write to this folder" | Only `destinationMissing` opens 35 (+ExportWrite.swift:278-280); a permission/write error becomes a caption under the button (:281-284) **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: only a missing folder opened 35; a refused write became a caption. Fix: a permission, read-only or locked write (Cocoa or POSIX, wrapped or not) opens screen 35 as drawn, with a sentence for that case.** | partial | minor |
| E86 | `⇧⌘E` Export again | doc 06 4.9, doc 07 7.1 | +ExportWrite.swift:180-191: toast elsewhere, dialogs on Export | works | – |
| E87 | Export-again toast | quiet, brief | Never times out; cleared only by Iterate edits/selection (+Document.swift:144, 218, 249, 322); stays over Apply/Systemize **Fixed in commit "Fix Group 4: Apply, Systemize, Export": the toast had no timer; toasts now live in one stack at the window's foot: info and success leave after 4 s, hovering pauses the timer and leaving resumes it, errors stay until closed, at most three with newer pushing older out.**| fixed | minor |
| E88 | Dialogs while open | modal | Scrim takes clicks (ExportDialogs.swift:11-13) but menu keys still run (⌘1 leaves Export with the dialog over Iterate; ⇧⌘E re-runs) **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the scrim took clicks but menu keys still ran behind the dialog (⌘1 left Export, ⇧⌘E ran again). Fix: while an Export dialog is open the menu keys are off, as under New token and ⌘K; Esc still closes it.** | partial | minor |
| E89 | Inspector height at 760 | fits | ≈600 of 640 used; with Attribute error + export message lines the Export button can be pushed past the bottom (ExportInspectorView.swift:13-61, no scroll) **Works (verified in commit "Fix Group 19: layout polish"): measured offscreen at 760 with the Attribute error and an export message: the inspector needs 676 in 652, and the inspector scrolls as one (FitOrScroll since Group 9), so hosted at 692 (never shown) it takes its scrolling form and the Export button is reached, never pushed off (Group19Tests.e89).** | works | minor |
| E90 | Rule: gradients | palette colours flat; UI gradients are the design (rule corrected) | Done disc gradient border and dialog wash (ExportDialogs.swift:132, 160), toast glow border (:250); drawn on 28 but breaks the stated rule **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | works | minor |
| E91 | Export gate on pinned failures | doc 07 6.5 | See E51 **Fixed in commit "Fix Group 4: Apply, Systemize, Export": same cause as E51; the pinned failures are named over the Export button with Review, and no line shows when none fail.**| fixed | major |
| E92 | Light mode | 48 | Code tokens have light values (Colors.swift:305-311); folder-error disc uses dark-only `systemize.fail.disc` (ExportDialogs.swift:209; Colors.swift:299) **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): the code tokens have light values; the folder-error disc is systemize.fail.disc, dark brown in light. Row 21 of light-mode-colours.md (Group21Tests).** | waiting for design values | minor |
| X1 | Menus that flatten their labels | E6/E38 (found in 28ff4fc) | Export's preset menu (ExportInspectorView.swift:190) used `.menuStyle(.borderlessButton)`, which draws a custom label as one plain line **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: the borderless menu style flattens a styled label (measured: 16 pt for a 64 pt card). Fix: the button menu style with the plain button style; every Menu in App/ checked: the others were already the button style or native submenus; a test scans App/ for the borderless style and measures the heading label in the button style.** | partial | minor |
| X2 | Edits while an earlier state is previewed | D114 (found in 28ff4fc) | Picking a role in Apply ended the history preview **Fixed in commit "Fix Group 13: Systemize, Export, menus, preview guard": cause: only palette operations checked the D114 rule; roles, token edits, ruler previews, New token, Save version, Branch and the palette name went ahead. Fix: each refuses with the info toast "Restore this version to change it, or go back to now." (shown once) and the preview stays.** | partial | minor |


Read-only trace from code (no build, no run). Paths are relative to the repository root. "YLV" = App/YourLibrary/YourLibraryView.swift, "YLM" = App/YourLibrary/YourLibraryModel.swift.
Precedence used: doc 07 section 9 > doc 07 > doc 06; design screens win over doc 06 where they differ.

## Your library

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| F1 | Sections: one per project, then Unsorted; 4-column grid, 12 gap | 23; doc 07 6.7 | YLV:128-150; YLM:257-280 (empty projects kept when not searching) | works | - |
| F2 | Header: "Your library", "11 palettes in 2 projects", search 260, sort, New project | 23 | YLV:102-124; YLM:124-127 | works | - |
| F3 | Sort Recent / Name / Project | 23 (doc 06 4.10 lists lightness; design wins) | YLV:113-115, YLM:14. `.lightness` sort exists (YLM:202-209) but nothing reaches it | works (lightness = dead code) | minor |
| F4 | Search: words or a colour; ⌘F focuses; esc clears | doc 06 4.10 | YLM:175-250; ⌘F hidden button YLV:65-69; esc YLV:82-84 | works | - |
| F5 | Find similar inside Your library | doc 06 4.10 ("similar") | `YLM.findSimilar` (YLM:182) has no caller anywhere in App/. Not on screen 59, so design does not ask for it **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: nothing called findSimilar. Fix: Edit > Find similar in library (menu, its key, ⌘K) runs on the selected card while on Your library; the header shows "Similar to <name>" in place of the count, and Esc or a search ends it. Screen 59's menu is left as drawn.** | missing | minor |
| F6 | Card: strip 64, name 14/600, age line, Exported badge, 2px outline when selected | 23 | YLV:221-265; Metrics.swift:1557-1573. Outline is text.primary #f4f4f5 vs drawn #e4e4e7 | works | - |
| F7 | Click selects, double-click / Return opens | doc 07 7.3 | YLV:158-159, 89-92 (Return opens only while the grid has focus) | works | - |
| F8 | Single click responds at once | - | `.onTapGesture(count:2)` sits ahead of `count:1` (YLV:158-159), so SwiftUI holds back single clicks until the double-click time runs out **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: a count-2 tap gesture ahead of the count-1 one made SwiftUI wait out the double-click time. Fix: one tap gesture selects at once and opens when the event's clickCount is 2 (Iterate's pattern); the same in Recently deleted.** | unverified (needs a run) | minor |
| F9 | Arrow keys move through the grid | doc 06 6.4 (doc 07 7.3 says nothing) | `key()` handles only esc, Return and ⌘⌫ (YLV:80-98). The Library door does handle arrows (LibraryView.swift:82-85) **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: key() handled no arrows. Fix: arrows move the selection: left/right in order across sections, up/down by column into the neighbouring section; nothing selected picks the first card.** | missing | minor |
| F10 | ⌘⌫ asks to delete (dialog, screen 60) | doc 07 7.3, 9.1 | YLV:93-96 → YLM:446-456 | works | - |
| F11 | Card menu: Open, Rename, Duplicate, Move to project ›, Export again, a divider, Delete | 59 | Native `.contextMenu` with the same items and icons (YLV:160, 167-217). The design shows no ⋯ button, so right-click is the only way in | works | - |
| F12 | Shortcuts in the menu: ↵, ⌘D, ⇧⌘E, ⌘⌫ | 59 | Menu shows the glyphs (YLV:181,188,209,215). ⌘D works from the grid (KoppsaMenus.swift:109-110). ⇧⌘E does not: menu `exportAgain` needs an open palette (KoppsaMenus.swift:112), so it does nothing in the grid **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: the exportAgain command needed an open palette. Fix: on Your library ⇧⌘E is on when the selected card has an export and runs Export again on it (opens it, then its last preset).** | partial | minor |
| F13 | Duplicate makes "<name> copy" and selects it | 59 | YLM:332-342; File > Duplicate KoppsaMenus.swift:183-191 | works | - |
| F14 | Move to project: projects with a check, Unsorted, New project… | 59 | YLV:189-204 (Toggles in a submenu); YLM:404-414 | works | - |
| F15 | Export again | 59 | YLV:205-210, greyed when never exported; YLM:290-294 opens the palette, then exports (you leave the library) | works | - |
| F16 | Inline rename: well, 1.5 glow.to ring, ↵ saves, esc cancels, hint pill | 61 | YLV:269-295, pill YLV:298-320, placed at ShellView.swift:165-171; refusal text shows in the pill | works | - |
| F17 | Leaving the rename field | 61 | When focus leaves the field (click elsewhere), the field stays open, and ↵/esc stop reaching it: the grid ignores keys while `renaming != nil` (YLV:81). The only way out is to click back into the field **Fixed in commit "Fix Group 5: Your library and data safety": nothing closed the field when focus left it; leaving it saves the name, or keeps the old one when refused, and closes the field.** | fixed | minor |
| F18 | Name selected when rename opens | 61 (comment YLV:268) | Code only focuses the field (YLV:292). Whether the text is selected depends on AppKit's default **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: the field was only focused, leaving selection to AppKit. Fix: as the field gains focus its whole text is selected through the field editor (FieldSelection), for palette and project names.** | unverified | minor |
| F19 | New project creates "New project" and opens its title for editing | 23 | YLV:116-123; YLM:347-365, 378-391 | works | - |
| F20 | Rename an existing project | doc 07 6.7 (grouped in projects) | `renamingProject` is set only by `createProject` (YLM:357). Section headers have no menu (YLV:130-142) **Fixed in commit "Fix Group 5: Your library and data safety": renamingProject was set only on create; double-click the project name or Rename in its menu opens the field; a taken name gets " 2"; projects reorder by dragging their headers.** | fixed | major |
| F21 | Delete a project | doc 07 6.7 | `deleteProject` (YLM:394) has no caller in App/. A project made by mistake can never be removed **Fixed in commit "Fix Group 5: Your library and data safety": deleteProject had no caller; Delete project in the project menu removes only the grouping, as one change undone with ⌘Z.** | fixed | major |
| F22 | Reorder palettes in a project | not drawn | `reorder` (YLM:416) has no caller and there is no drag **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: no drag called reorder. Fix: a card dropped on another card of the same project takes its place as one store change, undone with ⌘Z; the sort turns to Project so the order shows.** | missing | minor |
| F23 | Empty state: 5 dashed slots, "Nothing saved yet", text, 3 ways with ⌥⌘ T/I/L | 36 | YLV:375-445; copy YLM:441-443; each way sets `session.destination` (YLV:423) | works | - |
| F24 | Empty-state way cards show keyboard focus | doc 07 2.2 (focus = glow border) | `.buttonStyle(.plain).kFocusable()` (YLV:442-443). `kFocusable` = `focusable().focusEffectDisabled()` (KButtonStyle.swift:206), so a focused card shows nothing **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": `kFocusable` hid the system ring and drew none; the empty-state way cards now draw the glow focus border (KFocusRing) and step their card fill on hover and press.** | broken | minor |
| F25 | Empty state at the minimum window (1200 x 760) | 36 | Fixed VStack, not scrollable (YLV:381-418) **Works (verified in commit "Fix Group 14: Your library and Recently deleted"): measured offscreen at 1200 x 760, 1440 x 900 and 2500 x 1480: the empty state's height and width fit the main panel; the page also scrolls as one (.scroll).** | unverified | minor |
| F26 | Unreadable folders: a quiet line | not drawn | YLM:130-134, YLV:51-53 | works | - |
| F27 | Delete dialog: strip, "Delete Fuji dawn?", what goes with it, the 30-day text, Cancel esc, red Delete palette | 60; doc 07 9.1 | YLV:324-372; text YLM:428-456 | works | - |
| F28 | Delete dialog keys | 60 | esc: `.cancelAction` (YLV:353), `onExitCommand` (YLV:370) and a scrim click (YLV:332). ↵ = `.defaultAction` confirms (YLV:359). The palette can be restored, so this is fine | works | - |
| F29 | Store errors (move, duplicate, delete) | not drawn | Shown only in the quiet line below the last section (YLM:518-521, YLV:51-53), which can be off-screen in a long library **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: store errors only set the quiet line under the last section. Fix: they go to the window's info toast; the quiet line keeps only the unreadable-folder count.** | partial | minor |
| F30 | Scrolling | 23 | ScrollView (YLV:47) sits inside MainArea's 28 px padding (MainArea.swift:20-23), so cards are cut off on a hard edge 28 px inside the panel **Fixed in commit "Fix Group 9: rule conflicts": cause: Your library's ScrollView sat inside the 28 px padding, cutting cards 28 px inside the panel. Fix: the inner ScrollView is gone; the page scrolls as one with the padding inside the scroll.** | partial | minor |

## Recently deleted

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| F31 | Getting there: sidebar item with a count | doc 07 9.1 (waits 30 days) | SidebarModel.swift:51,62,150,162; MainArea.swift:46-47 | works | - |
| F32 | Layout | no screen | Title, count and 4-column grid of library cards with "N days left" (YLV:449-487; YLM:160-165) | works (not designed) | - |
| F33 | Restore | doc 06 4.10 "restorable" | Right-click > Restore → `store.restore` (YLV:469-471; YLM:492-499). No visible button, no key **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: Restore was only in the context menu. Fix: a Restore button in the header beside Empty acts on the selected card (off with the reason as tooltip when nothing is selected); ↵ and a double-click restore too.** | partial (hard to find) | minor |
| F34 | Delete permanently asks first | doc 07 9.1 | YLV:473-475 → YLM:459-465, same dialog with "It can't be brought back." | works | - |
| F35 | Safety of the permanent delete | - | ↵ (`.defaultAction`, YLV:359) confirms a delete that cannot be undone **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: ↵ was the default key of a delete that cannot be undone. Fix: permanent deletes take no ↵: the dialog drops .defaultAction when permanent, and Empty / Delete now use an in-window confirm (screen 60's style) whose Delete has no key; Cancel keeps esc.** | partial | minor |
| F36 | Empty (Recently deleted) | task scope | `YLM.emptyTrash` (YLM:501-508) has no caller. No button, no menu item **Fixed in commit "Fix Group 5: Your library and data safety": emptyTrash had no caller; Recently deleted has an Empty button and a Delete now item, both after a standard alert; Restore stays one click.** | fixed | major |
| F37 | Empty state | - | 0 items shows only "Recently deleted 0 palettes" with no text (YLV:454-486) **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: no empty branch. Fix: "Nothing in Recently deleted" and "Palettes you delete wait here for 30 days, so you can bring them back." in the empty state's text style.** | missing | minor |
| F38 | Select / keys (↵, ⌘⌫) | doc 07 7.3 (libraries) | Cards get `selected: false` (YLV:467). No tap or key handlers **Fixed in commit "Fix Group 14: Your library and Recently deleted": cause: cards were drawn unselected with no handlers. Fix: a click selects (outlined), arrows move, ↵ restores, ⌘⌫ asks Delete now.** | missing | minor |
| F39 | Removal after 30 days | doc 07 9.1 | Done in the KoppsaStore package, which was not traced; the App only reads `daysLeft` (YLM:163) **Works (verified in commit "Fix Group 18: the rest of the shell"): KoppsaStore.purgeExpired removes trash entries deleted 30 or more days ago (TrashTests.permanentRemoval passes in the package tests), and AppServices.load runs it at launch (Group18Tests.f39).** | works | - |
| F40 | Unreadable entry in the trash | - | Named "Unreadable palette" with an empty strip (YLM:162). Restore and delete still work | works | - |

## Sheets and dialogs (app-wide)

Grep over App/: `.sheet(` 0, `.confirmationDialog(` 0, `.popover(` 0, `.alert(` 1 (Curator), `.fileImporter` 1, `NSOpenPanel` 3. Every other modal is a custom overlay in ShellView.swift:150-183.

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| F41 | `.sheet` / `.confirmationDialog` / `.popover` | doc 07 7.1 (esc closes a sheet) | No uses in App/ | works | - |
| F42 | Curator "Library check" alert | hidden curator mode | CuratorView.swift:39-46: OK button; esc is native | works | - |
| F43 | Image door file chooser | 09 | `.fileImporter` ImageDoorView.swift:36: native Cancel and esc | works | - |
| F44 | Folder choosers | 35; curator | NSOpenPanel at CuratorService.swift:104,337 and PaletteSession+ExportWrite.swift:99: native | works | - |
| F45 | Delete / delete permanently dialog | 60 | Opened by ⌘⌫, the Delete menu item, or Delete permanently. Ways out: Cancel, esc, scrim (see F27-F28) | works | - |
| F46 | Keyboard shortcuts sheet | 37; ⌘/ | ShellView.swift:176-180. Ways out: × button (ShortcutsSheetView.swift:57-67), scrim tap, esc via `onKeyPress` on the focused find field (:24, :81). esc after focus leaves the field is unproven | works (esc partly unverified) | minor |
| F47 | Command palette | 24; ⌘K | CommandPalette.swift:258-345. Ways out: esc in the field (:331-333), scrim tap. No × (the design draws only the esc keycap) | works | - |
| F48 | Export done | 28 | ExportDialogs.swift:143-160. Done is ↵ only (`.defaultAction`). esc only via `onExitCommand` (:20), which needs focus inside the dialog; there is no `.cancelAction` **Works (verified in commit "Fix Group 18: the rest of the shell"): the window's Esc monitor runs EscapeRouter, which closes any Export dialog (Done included) without focus inside it; Group18Tests.f48 sets Export done and escapes it.** | works | minor |
| F49 | Export overwrite check | 22 | Cancel `.cancelAction` (ExportDialogs.swift:104-106), scrim, Keep both, Replace | works | - |
| F50 | Export folder error | 35 | Cancel `.cancelAction` (ExportDialogs.swift:216-218), scrim, Choose folder | works | - |
| F51 | New token dialog | 67 | Cancel esc `.cancelAction` (SystemizeFailureViews.swift:342-344), scrim, `onExitCommand` (:356) | works | - |
| F52 | Export toast ("Exported …") | doc 06 7.2 ("brief confirmation") | ShellView.swift:156-160; ExportDialogs.swift:237-253. No timer. It clears only on the next export, operation or palette change (PaletteSession+Document.swift:144,218; ExportWrite.swift:248) **Fixed in commit "Fix Group 4: Apply, Systemize, Export": same cause as E87; the Exported toast leaves after 4 s (hover pauses it).**| fixed | minor |
| F53 | Save version (⌘S) | doc 07 §1 (named version, no dialog) | PaletteSession+History.swift:351-361; button HistoryViews.swift:44-50. No sheet, by design. When the record was already saved it returns false with no feedback | works | minor |
| F54 | Close / unsaved | doc 07 §1 (autosave stays, no prompt) | Window close: `onDisappear { Task { flush } }` (ShellView.swift:206). Quit: `terminate` flushes, then `reply(true)` (PaletteSession+Document.swift:464-471). If the save fails, quit goes ahead with no alert and the change is lost **Fixed in commit "Fix Group 5: Your library and data safety": quit and window close flushed and went ahead whatever the save did; a failed save now cancels the quit or close and shows "Koppsa couldn’t save …" with Try again, Quit (Close) anyway and Cancel.** | fixed | major |
| F55 | Overlays stacking | - | Each overlay is shown on its own (ShellView.swift:150-183); nothing stops, for example, the command palette and the delete dialog showing together **Fixed in commit "Fix Group 18: the rest of the shell": cause: checked per the plan: Your library's delete dialog and permanent-delete confirm did not count as dialogs, and the toolbar's search pill opened the command palette directly, so ⌘K could open over them. Fix: those dialogs hold the menu keys as the others do, and the pill goes through the command router, so the command palette, the shortcuts sheet and the dialogs open one at a time.** | unverified | minor |

## Visual rules and design system (app-wide)

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| F56 | No drop shadows | doc 07 2.2; user rule | `grep .shadow(` in App/: 0 | works | - |
| F57 | No underlined links | user rule | No `underline` in App/. About links are `.plain` buttons on wells (AboutView.swift:52-67); `Link` in SettingsCopy.swift:126-129 is a local struct, not SwiftUI Link | works | - |
| F58 | No ALL-CAPS tracked labels | user rule | No `textCase`, no positive tracking. Letter spacing is negative on titles only (Typography.swift:76-80). `uppercased()` is used only for hex and first letters | works | - |
| F59 | Handles: no dark outline (tone-track dots) | user rule; Controls board draws 2px #0b0b0c | 1px `KColor.line` (#26272a in dark) round each dot (KToneTrack.swift:278-284). Softer than the board, but still a dark hairline in dark mode **Fixed in commit "Fix Group 20: interaction polish": cause: the tone-track dots' 1 px border was `line`, #26272a in dark mode, a dark hairline. Fix: handle borders use the subtle light border `marker.ring` (white at 22%, both modes) through `handle.border` (Group20Tests.f59AndF60, LightModeOutlineTests).** | partial | minor |
| F60 | Handles: dial dot | user rule; Controls board 2px #0b0b0c | 1px `line` (#26272a) stroke (KDial.swift:268-270) **Fixed in commit "Fix Group 20: interaction polish": cause: the dial dot's 1 px border was `line`, dark in dark mode. Fix: it strokes in `handle.border` (marker.ring, white at 22%), never dark (Group20Tests.f59AndF60).** | partial | minor |
| F61 | Handles: harmony wheel | Wheels / 12: 3px #f4f4f5 | 3px `KColor.textPrimary` (KHarmonyWheel.swift:178), which is #18181b in light. That gives a near-black 3px outline on every handle in light mode **Fixed in commit "Group 6: light mode outlines; colour list for design": same cause as C72; the harmony handles now have a 1 px line border.** | fixed | minor |
| F62 | Selected tone dot ring | Controls: 1.5 #f4f4f5 | `textPrimary` ring (KToneTrack.swift:288) becomes near-black in light. Screen 45 was not checked **Works (verified in commit "Fix Group 20: interaction polish"): the selected tone dot's ring is `handle.ring` #f4f4f5 at 1.5 px, as the Controls board draws it, in both modes; screen 45 (light) draws its markers' borders white (#ffffff, #f3f3f4), so the light ring is the design's. Its faintness on light cards is already row 12 of light-mode-colours.md (Group20Tests.f62).** | works | minor |
| F63 | Gradient: panel, card, ghost and primary fills and strokes | doc 07 2.2-2.3; design shows them on every panel, card, button and segment | KSurfaces.swift:113,176; KGradient.cardStroke/ghostFill/primaryFill/primaryStroke (about 35 uses); KSegmented.swift:106-109; KStageSwitcher.swift:24,53-54 **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | not a conflict | minor |
| F64 | Gradient: glow ring (GradientBorder + KGradient.glow) | design shows it at each place: 36, 02, 04-06, 08, 09, 28, 29, 58 (Copied toast), Controls (Focus, Glow button) | YLV:429; StartView.swift:260; TopicView.swift:377; LibraryView.swift:238; ImageDoorView.swift:80; ExportDialogs.swift:132,250; ToneSelectedViews.swift:214; CuratorView.swift:59; KButtonStyle.swift:11 **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | not a conflict | minor |
| F65 | Gradient: glow-filled bars | 04/05 fit bars, 15 What's missing bars, 29 | TopicView.swift:481,561; ToneSelectedViews.swift:455; CuratorView.swift:246 **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | not a conflict | minor |
| F66 | Gradient: dial value arc | Controls: "glow only on a turning dial"; but 13 and the board draw arcs on dials at rest | Arc is drawn whenever value > 0 (KDial.swift:65, 249-254) **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | not a conflict | minor |
| F67 | Other gradients | design shows each one | Window glow ShellView.swift:112 (all screens); panel washes KSurfaces.swift:127-130; topic and seed field fill StartView.swift:94, TopicView.swift:144, SeedDoorView.swift:79, MissingSplitViews.swift:94 (02/04/11/57); tone card sheen IterateView.swift:331,384 (13, allowed); About icon AboutView.swift:43 (70); shortcut cap ShortcutsSheetView.swift:124 (37); skeleton TopicView.swift:286 (54); temperature track LibraryView.swift:423 (69); harmony ring StartView.swift:325-327 (02/12); wheel disk KHarmonyWheel.swift:150 (Wheels); colour tracks KTrackGradient (Controls) **Not a conflict: UI gradients are the user's design; only palette-colour swatches are flat (rule corrected in commit "Restore UI gradients; flat only for palette colours; plan remaining groups"; the UI gradients of 1b3e88c are restored).** | not a conflict | minor |
| F68 | Filled items must not touch | user rule | Swatch strips use `HStack(spacing: 0)`: PaletteStrip SidebarView.swift:9 (sidebar, library cards, delete dialog), HistoryViews.swift:124, CompareView.swift:52, SeedDoorView.swift:88, HarmonyDoorView.swift:87, MissingSplitViews.swift:197. Every screen draws these strips with `gap: 0px` (for example 23). Tone cards and library cards keep 10-12 gaps **Fixed in commit "Fix Group 9: rule conflicts": cause: swatch strips were HStack(spacing: 0). Fix: KSwatchStrip puts the swatches 2 pt apart (Space.x2); the first is rounded on its leading side, the last on its trailing side, the ones between are square. Used by PaletteStrip (sidebar, rail, Library and Your library cards, delete dialog, Start, Library inspector, Curator, Topic), Compare, History, What's missing, Split, Seed, Harmony, the toolbar and ⌘K.** | conflict: matches design, breaks the rule | minor |
| F69 | No near-black large surfaces in dark | user rule (< about #141414) | bg.window #0b0b0c (Colors.swift:124; shows behind and between the panels; doc 07 2.1 sets this value); code.bg #101113 for Export's code panel (Colors.swift:290); well #131416 (search, segmented, tags; small); scrim rgba(5,5,6,.62) Colors.swift:312 **Kept: window background #0b0b0c was decided for Koppsa; value change is the user's, see light-mode-colours.md.** **(code.bg #101113, well #131416 and the dialog.scrim are kept with it; no colour value changed.)** | conflict: bg.window and code.bg break the rule, doc 07 sets them | minor |
| F70 | Text not cramped in cards (12 or more) | user rule | Library, Topic and Your library cards: 10 + 4 = 14 at the sides, 10 + 2 = 12 at the bottom (Metrics.swift:1563-1567). Image tone cards: 8 + 4 = 12 at the sides, but only 8 at the bottom (Metrics.swift:640-643; ImageDoorView.swift:600-602) **Fixed in commit "Fix Group 20: interaction polish": cause: the Image tone cards' label sat 8 from the card's bottom (padding 8, nothing below the label). Fix: 4 under the label (cardLabelPaddingBottom), so the text keeps 12 from the bottom as from the sides; Library, Topic, Start and Seed cards already keep 12 or more (Group20Tests.f70).** | partial | minor |
| F71 | Inner ScrollViews must not clip | user rule | Every main-area ScrollView (YLV:47,454; LibraryView.swift:102; TopicView.swift:38; StartView.swift:23; SystemizeView.swift:20; SeedDoorView.swift:36; HarmonyDoorView.swift:48) sits inside the 28 px padding (MainArea.swift:22). Content cuts off 28 px inside the panel edge; there is no `contentMargins` or `scrollClipDisabled` **Fixed in commit "Fix Group 9: rule conflicts": cause: every main-area page put its ScrollView inside MainArea's 28 px padding. Fix: the inner ScrollViews in Your library, Recently deleted, Library, Topic, Start, Systemize, Seed, Harmony, Curator and Collections are gone; MainArea scrolls each page as one with the padding inside (FitOrScroll, or a plain scroll for the Library grids). Export's code panel keeps its own scroll for long lines.** | partial | minor |
| F72 | Hover state: buttons | Controls board draws no hover for buttons | KButtonStyle has no hover or pressed state (KButtonStyle.swift:101,175 pass only the label; no `isPressed`). Only a focus ring **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": KButtonStyle passed only the label; K buttons, icon buttons, toggles and segments now take hover and pressed fills from one mapping (KInteraction).** | missing (not drawn) | minor |
| F73 | Hover state: menu rows | Controls "Menus" draws a highlighted row (#2f3034) | Native context menus highlight on their own. The Library filter menu (custom) fills only the chosen option, with no hover (LibraryView.swift:387-410) **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": the Library filter menu filled only the chosen row; its rows, the collection rows, history rows and sidebar rows now take the row hover (the next surface step).** | missing | minor |
| F74 | Hover on custom controls | - | 48 `.buttonStyle(.plain)` buttons and 26 `onTapGesture` in App/ (outside Gallery) have no `onHover`. The only one is CommandPalette.swift:352 (row hover selects). Includes the YL cards (YLV:158-159), the empty-state ways (YLV:442), the shortcut sheet × (ShortcutsSheetView.swift:65) and the About links (AboutView.swift:64) **Fixed in commit "Fix Group 7B: Add tone, seven tones, hover states": custom buttons had no hover; the Your library and Library cards, Start cards, empty-state ways, the close and heart circles and the About links now follow KInteraction.** | missing (board draws none) | minor |
| F75 | Disabled look for KButtonStyle | - | Styles never read `isEnabled` (grep: no `isEnabled` in DesignSystem), so `.disabled` buttons may look enabled **Works (verified in commit "Fix Group 20: interaction polish"): KButtonStyle reads isEnabled: a disabled button draws at 40% (KMetrics.Control.opacity) and its fill takes no hover or press step (KInteraction.fill returns nil) (Group20Tests.f75).** | works | minor |

## Light mode (app-wide)

Contrast is WCAG 2.x, computed from the token hex values. The light panel is #fbfbfb, the light card #f6f6f7 and the light well #efeff1 (Colors.swift:124-140).

| # | Element | Expected (cite design screen or doc §) | Actual (from code, file:line) | Class | Severity |
|---|---|---|---|---|---|
| F76 | text.primary and text.secondary | 4.5:1 or more | #18181b on panel 17.1; #5b5d63 on panel 6.4, on card 6.1 (Colors.swift:129-130) | works | - |
| F77 | text.hint (sublines, counts, captions) | 4.5:1 for 12-13 px text | #86888e: 3.4 on panel, 3.3 on card, 3.1 on well (Colors.swift:131). Dark mode is also below 4.5 (3.7-4.1), and the design sets those values **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): text.hint is 3.28 to 3.42:1 in light (and 3.7 to 4.1:1 in dark), the values the design sets. Row 11 of light-mode-colours.md (Group21Tests).** | waiting for design values | minor |
| F78 | text.faint (sidebar keys, recent ages, stage numbers) | readable | #a1a3a8 on #fbfbfb = 2.4:1 (Colors.swift:181); 7 uses (SidebarView, KStageSwitcher, …) **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| F79 | status.warn in light | readable warning text | Same value as dark (#f0a37f): 2.0:1 on the light panel (Colors.swift:134, TODO(design light)). 14 uses (Systemize, Apply, Export, Image, Curator) **Waiting for design values, see light-mode-colours.md.** | waiting for design values | major |
| F80 | danger.text in light | readable | Same as dark (#ff6369): 2.8:1 (Colors.swift:135). Used only in curator views; YL Delete uses the native `role: .destructive` **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| F81 | Other text tokens left as dark values | readable | compare.delta.down #a9c7f9 1.7:1 (CompareView); thinking.mid #e4b9d6 1.7:1 (TopicView); stage.number.selected light #c9cacd 1.6:1; code.gutter light #b4b6bb 1.9:1 on code; library.empty.number 2.0:1 (YLV:396); primary shortcut #9a9ca1 on white 2.75:1 **Waiting for design values, see light-mode-colours.md.** | waiting for design values | minor |
| F82 | Rename and focus ring glow.to | 3:1 for a UI indicator | Same as dark (#ceacf7): 1.7:1 on the light well (Colors.swift:141; YLV:289) **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): glow.to is #ceacf7 in both modes, 1.79 to 1.87:1 on light surfaces, below 3:1 for a ring. Row 3 of light-mode-colours.md (Group21Tests).** | waiting for design values | minor |
| F83 | Colours that ignore the colour scheme | follow appearance | No hard-coded `Color.black/.white/Color(red:)` in UI (the only hit, PaletteSession+Tone.swift:153, is export text). These tokens keep their dark value in light: marker.ring white .22 (invisible on a light well, KToneTrack.swift:288), marker.bar.ring white .35, track.scale.* (Colors.swift:349-350), systemize.fail.disc #3a2419 (a dark brown disc in light: ExportDialogs.swift:210, SystemizeFailureViews), the board, dialog and sheet washes, temperature stops. drop.* are fixedDark on purpose (H17) **Waiting for design values (checked in commit "Fix Group 21 and close out the audit"): of the tokens named here, systemize.fail.disc (row 21), the washes (rows 23 to 27), the temperature stops (rows 16 to 18) and dialog.scrim (row 22) are on light-mode-colours.md; marker.ring, marker.bar.ring and track.scale.* are drawn with these values on light screen 45, so they are the design's; drop.* are dark on purpose (H17) (Group21Tests).** | waiting for design values | minor |
| F84 | Light primary button | doc 07 2.3 "never white" | button.primary light = #ffffff to #e9e9ec (Colors.swift:159-160) on the #fbfbfb panel, which is nearly white on white. The values are said to be read from screens 44-48, which were not re-checked **Waiting for design values (checked in commit "Fix Group 20: interaction polish"): contrast test (Group20Tests.f84): the light primary button is #ffffff to #e9e9ec with a black 14% to 10% edge, exactly as screen 46 draws it, but against bg.panel #fbfbfb the fill is 1.03 to 1.17:1 and the edge 1.25 to 1.38:1, below 3:1; its label reads. Listed as row 13 of light-mode-colours.md.** | waiting for design values | minor |


## Check in the running app

These fixes are closed, but their tests could check them only by logic, offscreen layout or the source: no test opens a window, so AppKit's own part (clicks reaching views, the real menu bar, tabs, gestures, focus, hover) was not seen working. Check each once in the installed app. Each step says what to do, then what should happen; the row it confirms is in brackets.

### Window, toolbar and menus

1. Click the sidebar toggle, the palette name, Undo, Redo, History, the search pill and the inspector toggle along the toolbar, including their top edges. Each responds to the first click, and dragging an empty part of the toolbar still moves the window. (A21, Group 17)
2. Open a palette with a long name, such as "Coastal noon by the harbour", in a window 1200 wide. The name shows whole and the stage switcher sits right of centre; widen the window and the switcher returns to the centre. (A33, Group 19)
3. Click the palette's name in the toolbar, type a new name and press Return. Do it again and click elsewhere, then again and press esc. Return and the click away save the name; esc keeps the old one. (A24, Group 17)
4. Open the menu bar, then open and close a few windows and look again. The menus read Koppsa, File, Edit, Palette, View, Window, Help, in that order, Palette always before View. (A64, Group 17)
5. Open File, View and Window with one window, then again with two tabs. Close, Enter Full Screen and Show Tab Bar each appear once. (A68, Group 17)
6. Press ⌃⌘F, then open View. It reads Exit Full Screen; after leaving full screen it reads Enter Full Screen. (A62, Group 17)
7. With two tabs open, click the + in the tab bar. A new tab opens at Start in that window. (A85, Group 17)
8. Open a palette in one tab, switch to another tab and open the same palette from its sidebar. The first tab comes to the front; the second stays where it was. (A87, Group 17)
9. Open two separate windows with ⌘N, quit and relaunch. They come back as two separate windows; a window with tabs comes back with its tabs. (A88, Group 18)

### Sidebar

10. Turn on curator mode, make the window 1320 x 760 and scroll the sidebar. It scrolls as one and Settings is reached at its foot; nothing is squeezed. (A13, Group 18)
11. On Library at 1200 x 760, expand a long collection group in the sidebar and scroll. The whole sidebar scrolls; no inner box cuts the list. (A19, Group 18)

### Overlays and Settings

12. In Your library, press ⌘⌫ on a palette, then press ⌘K and ⌘/. Neither opens over the delete dialog. (F55, Group 18)
13. In Settings, General, hover the Language row. It is dimmed and its tooltip says why. (A95, Group 18)

### Start

14. Drag a large photo from Finder and drop it on the window straight away. It opens in the Image door. (B16, Group 16)
15. Drop a PSD or a text file on Start. The Image door opens and says why it cannot read it. (C3, Group 16)
16. Make the window 2500 x 1480. Start is a centred column; the doors and cards keep sensible proportions and nothing is cut. (B21, Group 19)

### Topic

17. With Caps Lock on, type L, W and a space in the Topic field. They type as typed (a capital L) and no menu command runs; with a Japanese or Chinese input method, composition works. (A74, Group 17)
18. Generate proposals and hover a proposal card. Its fill lightens one step, as a Library card's does. (B53, Group 20)

### Image door

19. With a result showing, hover a tone card, then move over the photo. The photo dims outside that tone's regions, and the nearest tone's dot pulses (a steady larger dot with Reduce motion on). (C42, Group 16)
20. With recent images, make the window 2500 x 1480. The thumbnails grow taller with the window, keeping their shape, and nothing is cut. (C12, Group 19)

### Seed colour

21. Click into the seed field, then click outside it. The glow border shows only while the field is focused. (C55, Group 20)
22. Switch to light mode and type a light seed such as #f4f4f5. The swatch in the field keeps a faint dark edge instead of vanishing. (C56, Group 21)
23. Make the window 2500 x 1480. The four proposal strips grow taller and the page still fits without scrolling. (C57, Group 19)

### Harmony

24. Scroll over the wheel, then click the hue value, type 210 and press Return; do it again and press esc. Scrolling turns the base hue (one undo step per scroll); Return sets 210, esc leaves the hue as it was. (C64, Group 16)
25. Make the window 2500 x 1480. The wheel grows, the controls beside it stop at a sensible width, and nothing is cut. (C75, Group 19)

### Library and Curator

26. Open a Library filter menu, then click the sidebar. The menu closes and the click goes through. (B62, Group 15)
27. On the curator screen, press Tab and Space. They move through and accept the suggestions, not the focus ring. (B97, Group 15)

### Your library

28. Click a card once, then double-click it. One click selects at once; a double-click opens it. (F8, Group 14)
29. Rename a palette and a project. The whole name is selected as the field opens. (F18, Group 14)
30. Drag a card onto another card of the same project, then press ⌘Z. It takes that place, and ⌘Z puts it back. (F22, Group 14)

### Iterate

31. Look at the tone-track dots and a dial's dot, in dark mode and in light mode. Their border is a faint light edge, never a dark hairline. (F59, F60, Group 20)

### Apply and Systemize

32. Change a role in Apply and a step in Systemize, then press an arrow key or a letter shortcut without clicking. The key acts on the page. (E4, E36, Group 12)
33. Drag a tone onto an Apply role card. The role takes that tone. (E8, Group 12)
34. Make the window 2500 x 1480 and look at Apply's page and app previews. They stop growing at one and a half times, and nothing at their foot is cut. (E13, Group 19)
35. Drag a point on Systemize's curve up and down. It previews while dragging and is one undo step. (E47, Group 13)

### Updates

36. Turn off Wi-Fi, open Settings > Updates and click Check now. The status line reads "Couldn't check right now." and nothing else changes; turn Wi-Fi back on and click it again to see "Koppsa is up to date". (A106, A115, Phase I1)
37. Once koppsa.com serves releases/latest.json with a newer test version, click Check now (or Koppsa > Check for updates…). The sidebar's Settings row shows "<version> ready" in place of ⌘,, and the toolbar shows it with the sidebar hidden; clicking it opens the update sheet with the version, release date and notes; Download update opens the disk image in the browser; Later hides the pill until a newer version is served. This can only be checked once koppsa.com serves the file. (A6, A55, A116, A117, A118, Phase I1)

### Install

38. Run scripts/release.sh, open dist/Koppsa-1.0.0.dmg, and drag Koppsa onto Applications (replace the installed copy, or move it to the Trash first). Then open Koppsa the first time following docs/notes/first-open.md. The install window is 660 x 404 with the arrow between Koppsa and Applications and the two lines under them, and no toolbar or sidebar; after Open Anyway in Privacy & Security, Koppsa opens and later opens normally. Note whether the icon labels read on the dark background with the Mac in light mode (Finder draws them). (A119, Phase I2)
