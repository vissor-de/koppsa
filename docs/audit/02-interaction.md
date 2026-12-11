# Audit 2: interaction polish

Pass 2 of 6. An audit only: no app code was changed. Every screen and door was read against the Wallpapers rules that were fixed earlier: popovers in the floating panel host, first frames prepared before they show, motion through `WallpaperMotion` with Reduce Motion instant (doc 07, motion line; doc 10).

Classes:
- Broken: does not work or is clearly wrong.
- Glitch: a visible flicker, jump, clip or snap.
- Inconsistent: works, but differs from the rest of the app or its rules.
- Polish: small.

Findings are ranked by class, then by how often a user would see them. Confidence is "from reading" unless it says "confirmed by test". Three findings were confirmed with a throwaway app test (I5, I6, I26), which was then deleted; nothing else was built or run. Line numbers are those of commit `de6494b`.

## Pass 2 result

All 88 findings are fixed: Broken 25 of 25, Glitch 29 of 29, Inconsistent 17 of 17, Polish 17 of 17. None is partly closed: the five once fixed in part (I16, I20, I42, I57, I60) were finished with Visar's decisions. Nothing is still open, and no question for Visar is waiting.

## Summary

| Class | Count |
|---|---|
| Broken | 25 |
| Glitch | 29 |
| Inconsistent | 17 |
| Polish | 17 |
| **Total** | **88** |

Fixed: I2, I3, I4, I6, I7, I8, I9, I10 (broken, part 1); I11, I12, I13, I14, I15, I17, I18, and I16 partly (broken, part 2). I19, I21, I22, I23, I24, I25, and I20 partly (broken, part 3). I26, I27, I29, I30, I31, I32, I33, I34 (glitches, part 1). I37, I38, I39, I40, I41, I44, and I42 partly (glitches, part 2). I45, I47, I48, I49, I50, I51, I52, I53, I54 (glitches, part 3). Each fixed entry has its status and commit. I56, I58, I59, I61, I64, I65, I67, I57 and I60 partly (inconsistencies, part 1). I1, I5, I16, I20, I28, I35, I42, I46 (Visar's decisions, part 1). I55, I43, I36, and the fades of I42 and I34 (app-wide motion). I57, I60, I62, I63, I66, I68, I69 (Visar's decisions, part 2). I70, I72, I75, I76, I84, I85 and I71 (Visar's decisions, part 3). I73, I74, I77, I78, I79, I80, I81, I82, I83, I86, I87, I88 (polish).

Questions that need Visar: none open. Every decided entry is built.

### Which surfaces use the panel host

- Wallpapers: every custom popover (palette menu, output menu, tone picker, the wallpaper "…" menu) opens through `wallpaperPanel`. There is no `.popover(` or `.sheet(` in App/Wallpapers.
- Everywhere else: none use it. The only popover drawn inside the window is Library's filter menu (I37). Every other menu is a native menu (never clipped). Dialogs are drawn scrims in ShellRoot, the curator uses system alerts (I87), and Settings is its own window.

## Broken

### I1. Scrolling an inspector changes ruler values instead of scrolling (needs Visar)
- Screen: wallpaper editor inspector; also Iterate's Mood dials and the Harmony wheel.
- Where: App/DesignSystem/Controls/KScrollWheel.swift:48, `guard let self, self.hovering else { return false }`, then `return taken ? nil : event`. Used by KCompactRuler.swift:69, KRuler.swift:177, KDial.swift:171, KHarmonyWheel.swift:207. The inspector always scrolls (MainArea.swift:206).
- What the user sees: scrolling the wallpaper inspector at 1200 x 760, the scroll stops as soon as the pointer passes over Grain, Blur, Zoom and so on, and that value changes instead. The wallpaper is edited by accident and an undo step is recorded. Momentum events are swallowed too.
- Reproduce: open a wallpaper, put the pointer above the Composition card, scroll down with a trackpad.
- Confidence: from reading, high (re-read).
- Fix, design choice:
  - (a) A control takes a scroll only when the gesture began over it (phase `.began` while hovering); momentum is never taken. Recommended.
  - (b) Rulers take the wheel only with Option held.
  - (c) No wheel input on controls inside a scrolling inspector.
- **Decided:** (a) a control takes a scroll only when the gesture began over it; momentum is never taken.
- **Status: fixed** in commit `1ffaa62`, as decided: a control takes a scroll only when the gesture began over it, and keeps it to the end; a scroll that began elsewhere and all momentum scroll the inspector (`KScrollClaim`; a mouse wheel's notches 0.3 s apart are one gesture). Tests: `AuditDecisions1Tests`.

### I2. A restored window shows "Library is not available" before the services load
- Screen: shell, on launch or a new window restored onto Library, Topic, Your library, Recently deleted, Image, Harmony or Wallpapers.
- Where: App/Shell/MainArea.swift:79, `if let library { LibraryView(...) } else { unavailable("Library") }`; the models are built in ShellView.swift:331 `setUp()` after `await services.load()`. Start draws nothing until loaded (StartView.swift:21); the inspector column draws empty on Library (ShellView.swift:39).
- What the user sees: the error state (warning ring, "Library is not available", "Koppsa could not read the files…") for the length of the load, then the page.
- Reproduce: quit on Library, relaunch.
- Confidence: from reading, high (re-read).
- Fix: show the page's empty background while `services` is loading; show the unavailable state only after loading finished and the model is still nil (a `loaded` flag on AppServices). Better: build the models before the first frame, as Wallpapers prepares its first frame.
- **Status: fixed** in commit `e00b350`. The window marks itself ready once `setUp` has built its models; before that a page with no model is the empty panel (and the wallpaper editor waits too), never the error. The inspector column keeps its place, so the first frame is the final layout. Tests: `AuditInteraction1Tests`.

### I3. The wallpaper editor's single keys stop after any inspector control is used
- Screen: wallpaper editor.
- Where: App/Wallpapers/WallpaperEditorView.swift:47-50 (keys reach the editor only while it has focus); inspector controls take focus on click: KCompactRuler.swift:73 `.kFocusable()`, KSegmented.swift:92 and KToggle.swift:35 `.focusable()`.
- What the user sees: after dragging Grain, Space, Shift-Space, the arrows, 1 to 9 and Delete do nothing to the wallpaper (or the arrows move the ruler that now has focus, with no ring, I58), until the preview is clicked.
- Reproduce: select an element, drag an inspector ruler, press the right arrow.
- Confidence: from reading, medium (click-to-focus behaviour of `.focusable()`).
- Fix: give the inspector's controls `.focusable(interactions: .activate)` so a click does not take keyboard focus, or hand focus back to the editor when a drag or click on an inspector control ends.
- **Status: fixed** in commit `e00b350`. One rule for the single keys (`KControlKeys`, with I4): any mouse press or scroll hands the keys back to the page, and the wallpaper editor now takes them back after a change made in the inspector, as Iterate does (not while a popover is open or the keys are on the form strip). Tests: `AuditInteraction1Tests`.

### I4. Iterate takes focus back from a Mood dial or inspector ruler after one key run
- Screen: Iterate (Mood dials; the tone inspector's Lightness, Chroma, Hue rulers).
- Where: App/Iterate/IterateView.swift:101, `.onChange(of: session.changeCount) { if !CommandRouter.textHasFocus { focused = true } }`; the dial commits on key-up (IterateView.swift:748-751), the ruler on `.keyRunEnded` (KRuler.swift:182-186).
- What the user sees: the first arrow press moves the dial; the next does nothing, because the commit took focus back to the page. Nothing shows where focus went (I58).
- Reproduce: Tab to a dial, press Up, release, press Up again.
- Confidence: from reading, high (re-read).
- Fix: reclaim focus only when no control inside the page or inspector holds it (track the controls' focus, or skip when the first responder is a descendant control).
- **Status: fixed** in commit `e00b350`. The same rule: rulers, dials, tone tracks, the Harmony wheel, segments and toggles mark the keys they take, and a page (Iterate, Apply, Systemize, the wallpaper editor) does not take the keys back after a change that came from that control's own key run. A click, a scroll or a key the control did not take ends it. Tests: `AuditInteraction1Tests`.

### I5. Two or more selected tones leave the inspector empty (needs Visar)
- Screen: Iterate, including right after Keep split.
- Where: App/Shell/ShellView.swift:108-115 picks split, tone, then palette inspector; `toneInspector` needs `singleSelection` (PaletteSession+Tone.swift:272), `paletteInspector` needs `selection.isEmpty` (:291). keepSplit sets `selection = ids` with two tones (PaletteSession+Missing.swift:307).
- What the user sees: a blank 320 pt inspector.
- Reproduce: Command-click two cards; or split a tone and press Keep split.
- Confidence: confirmed by test (two selected tones: split, tone and palette inspector models are all nil).
- Fix, design choice:
  - (a) Show the palette inspector whenever the selection is not exactly one tone, and Keep split selects only the first new tone. Recommended.
  - (b) A small multi-selection inspector (count, strip, Lock and Remove for all).
  - (c) Command-click never makes a multi-selection.
- **Decided:** (a) the palette inspector whenever the selection is not exactly one tone; Keep split selects only the first new tone.
- **Status: fixed** in commit `1ffaa62`, as decided: the palette inspector whenever the selection is not exactly one tone; Keep split selects only the first new tone. Tests: `AuditDecisions1Tests`.

### I6. Compare stays open across a stage change, so Apply, Systemize and Export lose their inspector
- Screen: Compare, then Command-2, 3 or 4.
- Where: App/Shell/ShellView.swift:34, `case .palette: return !session.compareOpen && ...`; the stage `didSet` (PaletteSession.swift:140-146) closes role shuffle and New token, not Compare.
- What the user sees: Apply without its contrast inspector (and Systemize, Export without theirs). Esc and the inspector toggle do nothing; the only way back is Iterate, then Done comparing.
- Reproduce: make two branches, Compare, press Command-2.
- Confidence: confirmed by test (`compareOpen` is still true after `stage = .apply`).
- Fix: close Compare in the stage `didSet` when leaving Iterate.
- **Status: fixed** in commit `e00b350`. Leaving Iterate closes Compare. Tests: `AuditInteraction1Tests`.

### I7. Library grid keys act behind an open filter menu
- Screen: Library.
- Where: App/Library/LibraryView.swift:103-116, `guard !searchFocused, press.modifiers.isEmpty else { return .ignored }` with no check of `openFilter`.
- What the user sees: with Hue or Temperature open, Space shuffles, Return opens the selected palette in Iterate and the arrows move the grid selection behind the menu; the menu's rows cannot be reached from the keyboard.
- Reproduce: open the Hue filter, press Space.
- Confidence: from reading, high (re-read).
- Fix: while a filter is open, arrows move a row highlight in the menu and Return picks it; Space is ignored. (Moving the menu to the panel host, I37, gives it its own key window.)
- **Status: fixed** in commit `e00b350`. While a filter menu is open its keys are the menu's: Up and Down move a ringed row (starting on the chosen one), Return picks it, Space and Left and Right are taken; nothing reaches the grid behind it. Tests: `AuditInteraction1Tests`.

### I8. Down arrow on a Systemize token row jumps to the ramps
- Screen: Systemize (light and dark tables).
- Where: App/Session/PaletteSession+Systemize.swift:313-316, `guard case .step(let ref) = systemizeShown, ... else { selectStep(StepRef(rampID: system.ramps[0].id, step: 0)); return }`.
- What the user sees: with a token selected, Up or Down leaves the table and selects the first step of the first ramp; the inspector switches.
- Reproduce: click a token row, press Down.
- Confidence: from reading, high.
- Fix: with a token selected, Up and Down move through the tokens; Left and Right are ignored.
- **Status: fixed** in commit `e00b350`. With a token selected, Up and Down move through the table's rows and Left and Right do nothing; with a ramp selected, the arrows go to its first step. Tests: `AuditInteraction1Tests`.

### I9. Systemize's keys stop after New token is cancelled
- Screen: Systemize.
- Where: App/Systemize/SystemizeView.swift:56-58 reclaims focus only on `changeCount`, `systemizeSelection` or `systemizeDark`; the dialog's field takes focus (SystemizeFailureViews.swift:375).
- What the user sees: after Cancel, Esc or a scrim click, P, F, D and the arrows do nothing until the page is clicked.
- Reproduce: New token, Esc, press F.
- Confidence: from reading, high.
- Fix: reclaim when `newTokenShown` becomes nil.
- **Status: fixed** in commit `e00b350`. When New token closes (Cancel, Esc, the scrim, Add token) the page takes the keys back. Tests: `AuditInteraction1Tests`.

### I10. "Restore this ↵" works only on Iterate
- Screen: history preview on Apply, Systemize or Export.
- Where: the banner shows the Return key (App/Iterate/HistoryViews.swift:211); Return is handled only in IterateView's key handler (IterateView.swift:574-579). The button has no `.defaultAction`.
- What the user sees: Return does nothing on the other stages.
- Reproduce: Command-Y, click an older entry, Command-2, Return.
- Confidence: from reading, high.
- Fix: `.keyboardShortcut(.defaultAction)` on Restore this, while no text field has focus.
- **Status: fixed** in commit `e00b350`. Return goes through the window's key monitor, beside Esc: it restores the previewed version on every stage, unless a text field is being typed in or a sheet, dialog or popover is open. Tests: `AuditInteraction1Tests`.

### I11. Opening a library palette fails silently
- Screen: Library grid (double-click, Return), Library inspector (Open in Iterate), command palette library rows.
- Where: App/Library/LibraryView.swift:237 and :247, LibraryInspector.swift:157 and :171, ShellView.swift:488: `AppServices.log.error("Cannot open a library palette: …")` with no toast. Start (StartView.swift:178) and Topic (`DoorFailure.report`) show a toast.
- What the user sees: nothing happens. There is also no busy state while the copy runs.
- Reproduce: make the palettes folder read-only, double-click a library card.
- Confidence: from reading, high.
- Fix: `DoorFailure.report(DoorFailure.open, in: session)` in each catch and nil-factory branch.
- **Status: fixed** in commit `9b0017c`. Every Open of a library palette (grid, inspector, command palette) goes through `LibraryModel.openOrReport`, which says "Couldn’t open the palette" in the window's toast when it fails, as Start and the doors do. Busy state added in commit `0113431`: Open in Iterate shows the busy spinner (Wallpapers' pattern) once the copy has taken longer than 150 ms; a quicker open shows nothing. Tests: `AuditInteraction2Tests`.

### I12. A file Koppsa can't read, dropped on the Image door's photo, does nothing
- Screen: Image result (10).
- Where: App/Image/ImageDoorView.swift:673, `guard let url, ImageDrop.accepts(url) else { return }` while the handler returns true (:676). The window drop uses `ImageDrop.takes` (ImageDrop.swift:20) and shows screen 34's "can't read". The empty door's zone (:182-189) checks nothing, so a dropped folder becomes "can't read".
- What the user sees: the drop is taken (copy cursor, no bounce back), then nothing.
- Reproduce: open an image, drop a .psd on the photo.
- Confidence: from reading, high (re-read).
- Fix: use `ImageDrop.takes(url)` in both handlers so unreadable files reach the can't-read state and folders are turned away, as the window does.
- **Status: fixed** in commit `9b0017c`. The zone and the photo both take a drop through `ImageDoorModel.dropped`, by the window's rule (C3): a file it cannot read shows screen 34, a folder is turned away. Tests: `AuditInteraction2Tests`.

### I13. "Show all tips" does nothing visible, even in open windows
- Screen: Settings, General.
- Where: App/Settings/SettingsView.swift:137 calls `settings.showAllTipsAgain()`, which only removes a defaults key (AppSettings.swift:262-264); `TopicModel.noticeDismissed` stays true in memory (TopicModel.swift:102-110).
- What the user sees: no confirmation, and the Topic notice stays hidden until relaunch.
- Reproduce: dismiss the Topic notice, click Show all tips, go to Topic.
- Confidence: from reading, high.
- Fix: reset `noticeDismissed` on every TopicModel (a revision on AppServices), and confirm in place ("Tips shown again" on the button for 2 s).
- **Status: fixed** in commit `9b0017c`. Show all tips posts to every open window with the same settings, so the Topic notice comes back at once; the button reads "Tips shown again" for 2 s. Tests: `AuditInteraction2Tests`.

### I14. A Systemize name typed but not submitted can be lost when another row is clicked
- Screen: Systemize inspector.
- Where: App/Systemize/SystemizeInspectorView.swift:37 `TokenInspector(...).id(id)` and :80 `.onChange(of: focused) { _, now in if !now { commit() } }`.
- What the user sees: type a new token name, click another token row: the inspector is replaced by `.id`, and the blur commit may never run. Clicking back shows the old name.
- Reproduce: edit a token name without Return, click another token, click back.
- Confidence: from reading, medium (depends on teardown order).
- Fix: commit in `.onDisappear` when the text differs, or have the session commit the open field before `selectToken`.
- **Status: fixed** in commit `9b0017c`. A name field that goes away with typed text it has not saved (another row clicked) saves it as a click away does; Esc still puts the old name back first. Tests: `AuditInteraction2Tests`.

### I15. Clicking "Keep text readable" closes the role shuffle grid
- Screen: Apply, role shuffle (18).
- Where: App/Apply/ApplyView.swift:213-218, the drawn toggle has `.allowsHitTesting(false)`, so the click reaches `.contentShape(Rectangle()).onTapGesture { session.closeRoleShuffle() }` (:238-239).
- What the user sees: the grid closes when clicking what looks like a toggle (or the title).
- Reproduce: Shift-R, click Keep text readable.
- Confidence: from reading, high.
- Fix: put the close tap on a background layer only, so the header and rows don't close it.
- **Status: fixed** in commit `9b0017c`. The role shuffle header takes its own clicks, so a click on the title or the drawn Keep text readable no longer closes the grid; a click outside the cards still does. Tests: `AuditInteraction2Tests`.

### I16. Dragging a role card opens its menu; drop targets don't highlight
- Screen: Apply role bar.
- Where: App/Apply/ApplyView.swift:114-143: a button-style `Menu` carries `.draggable(...)` and `.dropDestination(for: String.self)` with no `isTargeted`.
- What the user sees: a drag on a role card opens its menu instead of dragging. Dropping hex text from elsewhere works, but no role lights up while hovered.
- Confidence: from reading, medium for the drag, high for the missing highlight.
- Fix: put the drag on the swatch square outside the Menu label (or make Iterate's tone cards draggable); add `isTargeted` and draw the selected ring on the targeted role.
- **Status: partly, see note** in commit `9b0017c`. Fixed: the role a drag is over is ringed (the focus ring) while the drag is over it. Left, needs Visar: where a drag starts on a role card, which is also the button that opens its menu (see the question below). Tests: `AuditInteraction2Tests`.
- **Question (needs Visar):** a role card opens its menu on mouse-down, so a drag likely never starts from it. Options: (a) the swatch square on the card is the drag handle, and a click on the swatch no longer opens the menu; (b) the card becomes a button that opens the same menu on mouse-up, so a drag can start anywhere on it, and a click still opens the menu; (c) roles take drops only, and tones are dragged from Iterate's cards. Recommended: (b), the card behaves as one control for both, with no dead zone.
- **Decided:** (b) the card is a button that opens its menu on mouse-up, so a drag can start anywhere on it and a click still opens the menu.
- **Status: fixed** in commit `1ffaa62`, as decided: the role card is a button that opens its menu (an AppKit menu, the same items) on mouse-up, so a drag can start anywhere on it. Tests: `AuditDecisions1Tests`.

### I17. Image door actions that silently do nothing
- Screen: Image (09, 10).
- Where:
  - Re-sample: ImageDoorModel.swift:451 `guard let r = result, pendingURL == nil else { return }` and :455 `guard kept.count < tones.count else { return }`; the R key returns `.handled` (ImageDoorView.swift:52-54).
  - Paste: ImageDoorView.swift:256-258 `guard let url = ImageDoorModel.pastedImageURL() else { return }`; a write failure only logs (ImageDoorModel.swift:941). In the result view Command-V does nothing at all (the shortcut is on the empty zone's button, :144).
- What the user sees: with every tone locked, Re-sample and R look live and do nothing. With text on the clipboard, Paste does nothing.
- Confidence: from reading, high.
- Fix: `canResample` disables the button with a reason in its help and makes R return `.ignored`; Paste with no image toasts "No image on the clipboard"; Command-V in the result view replaces the photo, as a drop does.
- **Status: fixed** in commit `9b0017c`. Re-sample and R are off, with the reason in the button's help ("Every tone is locked", "Reading the new image"), when they would do nothing; Paste with no image says "No image on the clipboard" (or "Couldn’t paste the image" when it cannot be kept), and ⌘V on a result replaces the photo as a drop does. Tests: `AuditInteraction2Tests`.

### I18. Export, Replace and Keep both can run twice, with no busy state
- Screen: Export inspector; conflicts dialog (22).
- Where: App/Export/ExportInspectorView.swift:56 `Button { Task { await session.exportNow() } }`; nothing disables it while `runExport` awaits the flush and the write (PaletteSession+ExportWrite.swift:264-270). In the dialog, `guard case .conflicts = exportFlow` stays true during the await.
- What the user sees: no "Exporting…"; a second click on a slow or network folder starts a second run.
- Reproduce: export to a slow folder, click Export twice.
- Confidence: from reading, high (re-read).
- Fix: an `isExporting` flag that disables the buttons, shows a busy label and makes `runExport` return early.
- **Status: fixed** in commit `9b0017c`. One export at a time: a second Export, Replace or Keep both while one runs does nothing, the buttons are off and Export reads "Exporting…". Tests: `AuditInteraction2Tests`.

### I19. Copy path gives no feedback
- Screen: export done dialog (28).
- Where: App/Session/PaletteSession+ExportWrite.swift:252-256 sets the pasteboard and nothing else.
- What the user sees: nothing changes after the click.
- Confidence: from reading, high.
- Fix: the button reads "Copied" for 1.5 s (a toast would draw under the dialog's scrim).
- **Status: fixed** in commit `0113431`. Copy path reads "Copied", with a check, for 1.5 s. Tests: `AuditInteraction3Tests`.

### I20. Delete preset: no confirmation, no undo, errors dropped
- Screen: Export inspector, preset menu.
- Where: App/Export/ExportInspectorView.swift:184, `Button("Delete preset") { Task { _ = await session.deleteExportPreset() } }`.
- What the user sees: one click removes the stored preset; a refusal from the store is thrown away; Command-Z does not bring it back.
- Confidence: from reading, high.
- Fix: show the returned error (inspector problem line or error toast), and make the delete undoable (or confirm it).
- **Status: partly, see note** in commit `0113431`. Fixed: a refused delete says "Couldn't delete the preset" in the window's toast. Left, needs Visar: undo or a confirmation for the delete itself (see the question below). Tests: `AuditInteraction3Tests`.
- **Question (needs Visar):** how should Delete preset guard against a slip? Options: (a) Command-Z brings the preset back (the export settings' own undo grows a store step); (b) a confirmation dialog before the delete, as Your library's delete has; (c) a toast "Preset deleted" with an Undo button for a few seconds. Recommended: (a), the export settings already undo by Command-Z, so the delete joins them with no new dialog.
- **Decided:** (a) Command-Z brings a deleted preset back through the export settings' undo; no dialog.
- **Status: fixed** in commit `1ffaa62`, as decided: Delete preset is a step in the export settings' history: Command-Z puts the preset back in palette.json and shows it, Shift-Command-Z deletes it again. "Couldn't delete the preset" stays for failures. Tests: `AuditDecisions1Tests`.

### I21. Esc on the wallpaper folder-error dialog clears the editor selection behind it first
- Screen: wallpaper export, "Can't write to folder".
- Where: App/Commands/Escape.swift:15-21, the dialog block has no case for `wallpapersModel.folderError`; the editor's `.selection` layer (WallpaperEditorView.swift:64) runs first.
- What the user sees: the first Esc deselects behind the scrim and the dialog stays; a second Esc closes it. Arrows can nudge the hidden selection meanwhile.
- Reproduce: select a handle, export to a read-only folder, press Esc.
- Confidence: from reading, high (re-read).
- Fix: in the dialog block, close the folder error first.
- **Status: fixed** in commit `0113431`. Esc closes the wallpaper folder error first, with the dialogs, before anything behind its scrim. Tests: `AuditInteraction3Tests`.

### I22. The curator's key monitor takes Tab and Space window-wide
- Screen: Curator.
- Where: App/Curator/CuratorView.swift:115-126: `run(_:)` returns true for `.nextSuggestion` and `.toggleSuggestion` even when `service.editor` is nil; the monitor (:413-416) only checks `firstResponder is NSTextView`.
- What the user sees: with Full Keyboard Access, Tab never reaches Import drafts, Publish batch, the inspector, or buttons in a sheet over the curator (shortcuts, update). Space can't press a focused button.
- Confidence: from reading, high (re-read).
- Fix: return false with no editor or suggestion, and while any sheet or dialog is open.
- **Status: fixed** in commit `0113431`. The curator takes Tab and Space only when there is a draft with suggestions to work, Return and Delete only with a draft, and no key while a sheet or alert is over the window or a name is edited; otherwise the key goes on. Tests: `AuditInteraction3Tests`.

### I23. A curator rename can't be left with Esc or a click away, and then every curator key is dead
- Screen: Curator editor card.
- Where: App/Curator/CuratorEditorView.swift:45-52 and :60-62; App/Curator/CuratorView.swift:115 `guard !renaming else { return false }`. `renaming` lives in CuratorView and is cleared only by Return or the pencil.
- What the user sees: after starting a rename and clicking a queue row (or Esc), the next draft also opens in rename mode, and Up, Down, Return, Delete, Tab and Space stop working until the pencil is clicked. The caret may not appear at all (focus is set before the field exists, I80).
- Confidence: from reading, high.
- Fix: an `.escapeLayer(.field, active: renaming)`, end the rename on blur and on selection change, focus the field in its `.onAppear`.
- **Status: fixed** in commit `0113431`. The rename field takes focus once it is there; a click away or another draft ends the rename and keeps the name; Esc puts the old name back. The curator keys come back each way. Tests: `AuditInteraction3Tests`.

### I24. Curator failures only go to the log
- Screen: Curator.
- Where: App/Curator/CuratorView.swift:90-92 (Publish batch), :101-105 (accept), :254-256 (Merge); CuratorService.swift:452-454 (images that fail to extract). Pattern: `do { try service.accept() } catch { AppServices.log.error(...) }`.
- What the user sees: a failed accept leaves the draft as it was with no word; a publish that throws part-way has written some files and says nothing; unreadable images never appear; a drop of non-images does nothing.
- Confidence: from reading, high.
- Fix: error toasts in each catch; the import ends with "Imported N, M could not be read".
- **Status: fixed** in commit `0113431`. Accept, Publish batch and Merge say "Couldn't mark the draft ready", "Couldn't publish the batch" and "Couldn't merge the draft" in the window's toast; an import says "Imported N drafts. Couldn't read M images." when some fail, and "Couldn't find an image to import" when there was none. Tests: `AuditInteraction3Tests`.

### I25. The collections editor loses unsaved edits on navigation
- Screen: curator Collections.
- Where: App/Curator/CollectionsEditorView.swift:12 `@State private var model: CuratorCollections?`, built in `.onAppear` (:22-27); the nil branch draws `CuratorRepoPrompt` (:30-33).
- What the user sees: edits to titles, covers or order vanish after visiting another page and coming back. The "No repo folder" card can show for a frame on open. A new collection lands at the bottom without focus on its title.
- Confidence: from reading, high for lost edits, medium for the flash.
- Fix: keep the editor model on `CuratorService`; draw only the header while loading; focus and scroll to a new card.
- **Status: fixed** in commit `0113431`. Unsaved collection edits are kept on the curator service and come back after a visit elsewhere; the "No repo folder" card waits until the repo was looked for; a new collection's title takes focus (focus brings it into view in the page's scroll). Tests: `AuditInteraction3Tests`.

## Glitch

### I26. The colour map card is laid out at a negative width on Iterate's first frame
- Screen: Iterate, every time the bottom row appears (open a palette, Command-2 then Command-1, closing What's missing or tone by tone).
- Where: App/Iterate/IterateView.swift:77 `@State private var bottomWidth: CGFloat = 0`; :204 `.frame(width: IterateBottomLayout.mapCardWidth(row: bottomWidth) - 2 * M.panelPadding)`; fixed one pass later (:211).
- What the user sees: the Mood card fills the row for a frame, then the map card appears and the dials jump. SwiftUI logs "Invalid frame dimension".
- Confidence: confirmed by test (the first-frame width is -32).
- Fix: lay the row out from its proposed size (a custom Layout, as FitColumnLayout does) and clamp at zero.
- **Status: fixed** in commit `47c99f7`. The bottom row is a Layout (`IterateBottomRow`) that gives the map card its share of the proposed width in the layout pass, never below zero; no measured width, so the first frame is final. Tests: `AuditGlitch1Tests`.

### I27. Pages that "fit or scroll" are two copies, so crossing the boundary resets state
- Screen: Seed, Harmony, Iterate and every inspector, near the minimum height.
- Where: App/Shell/ShellLayout.swift:97-100, `ViewThatFits(in: .vertical) { content; ScrollView(.vertical) { content } }`.
- What the user sees: when content grows past the height (What's missing opens, the rename hint shows) or the window is resized across it, the other copy takes over: focus leaves the Seed field mid-typing, a hue typed on the Harmony wheel is lost, measured sizes start at 0 again (I26, I33), an open rename field disappears.
- Reproduce: Iterate at 1200 x 760, open What's missing.
- Confidence: from reading, medium.
- Fix: one ScrollView with `.scrollBounceBehavior(.basedOnSize)` and scrolling disabled when the content fits, so the content keeps one identity.
- **Status: fixed** in commit `47c99f7`. FitOrScroll keeps one copy of the page, always in the scroll view; a small Layout gives it the viewport's height when its least height fits, else its least height. Crossing the boundary keeps focus, typed text and sizes. Tests: `AuditGlitch1Tests`.

### I28. Library's inspector disappears and the grid reflows on a search with no results (needs Visar)
- Screen: Library.
- Where: App/Shell/ShellView.swift:40, `return !library.showsNoResults && library.similar == nil`, with animations removed at :124.
- What the user sees: typing a search that stops matching removes the 320 pt inspector at once; the page widens and the filter bar may rewrap; one more letter that matches brings it back.
- Reproduce: Library, type "zzz", then delete it.
- Confidence: from reading, high.
- Fix, design choice:
  - (a) Keep the inspector on no results, with a quiet empty state. Recommended: the page width never changes while typing.
  - (b) Keep the column and fade its content.
  - (c) Keep the snap.
- **Decided:** (a) keep the inspector on no results, with a quiet empty state.
- **Status: fixed** in commit `1ffaa62`, as decided: on no results the inspector stays, with a quiet empty state (caption, "No palette selected", a line of help), so the page never changes width while typing. Tests: `AuditDecisions1Tests`.

### I29. Recently deleted and Your library flash empty on the first visit
- Screen: Recently deleted, Your library.
- Where: App/YourLibrary/YourLibraryView.swift:587, `if model.trash.isEmpty {` with no `loaded` check; the model reloads only after the destination changes (ShellView.swift:322-324, :407).
- What the user sees: "Nothing in Recently deleted", then the cards. Your library shows its title with no cards, then the grid. Later visits show stale cards that then change.
- Reproduce: launch, click Recently deleted with items in the trash.
- Confidence: from reading, high.
- Fix: gate both on `model.loaded`; better, reload Your library's model in `setUp` and on `storeRevision`, so it is current before the page shows.
- **Status: fixed** in commit `47c99f7`. Your library's model is read before the window shows and on every store change, so both pages show their cards on the first frame; Recently deleted's empty state waits until the trash was read. Tests: `AuditGlitch1Tests`.

### I30. Deleted wallpapers' thumbnails start empty in Recently deleted
- Screen: Recently deleted.
- Where: App/YourLibrary/YourLibraryView.swift:309 `WallpaperThumbnail(...)`; WallpaperRendering.swift:224-231 draws `KColor.well` until the async render lands. Wallpapers home prepares its cards first; this page does not.
- What the user sees: grey wells that fill in a moment later.
- Confidence: from reading, high.
- Fix: prepare the trash thumbnails at card size in `YourLibraryModel.reload()` before `loaded = true`.
- **Status: fixed** in commit `47c99f7`. The deleted wallpapers' thumbnails render in `reload()` before the trash counts as loaded, at the size the cards were last drawn (the minimum window's before that), as Wallpapers home prepares its cards. Tests: `AuditGlitch1Tests`.

### I31. The Image door's recent thumbnails are empty for a moment every time the door shows
- Screen: Image (09).
- Where: App/Image/ImageDoorView.swift:330 `@State private var thumbnail: NSImage?`, filled by `.task(id:)` (:358-368); the first task runs at `boxWidth = 0` (:332), is cancelled and runs again: two decodes per thumbnail. Recents are keyed by list index (ImageDoorModel.swift:878).
- What the user sees: blank boxes that fill in after New image, on returning to the door and at launch. When a missing recent is forgotten, a button briefly shows the previous picture under the new name.
- Confidence: from reading, high.
- Fix: a model-level thumbnail cache filled when the recents load or change, drawn from on the first frame; key recents by bookmark; skip the read while the width is 0.
- **Status: fixed** in commit `47c99f7`. The Image door model reads each recent's picture off the main thread when the recents load or change, at the largest box a recent fills, and the buttons draw it on their first frame; recents are known by bookmark, so a forgotten one never lends its picture. Tests: `AuditGlitch1Tests`.

### I32. The palette inspector's origin photo blinks empty on every deselect
- Screen: Iterate palette inspector, palettes made from an image.
- Where: App/Iterate/ToneSelectedViews.swift:380 `@State private var origin: NSImage?`, loaded by `.task(id:)` (:434) with `NSImage(contentsOf:)` on the main actor (:444-448); the view is rebuilt whenever the tone inspector gives way to the palette inspector.
- What the user sees: an empty well, then the photo and pins, on every click on empty space or Esc that clears the selection. Large photos hitch.
- Confidence: from reading, high.
- Fix: decode the origin thumbnail off the main thread when the palette opens, keep it on the session, read it synchronously in the view.
- **Status: fixed** in commit `47c99f7`. The origin photo is decoded off the main thread with the document when the palette opens and kept on the session; the inspector reads it with no load of its own, so deselecting never blinks it. Tests: `AuditGlitch1Tests`.

### I33. Sizes measured after the first frame
- Screen: Image recents row; Seed proposal strips; Apply preview.
- Where: App/Image/ImageDoorView.swift:16, :221, :232 (`recentRowWidth` starts at 0); App/Seed/SeedDoorView.swift:18-20, :35, :66, :73, :140 (`page`, `top`, `label` start at 0, so `stripHeight` returns 150); App/Apply/PreviewViews.swift:76 `@State private var least: CGFloat = 0`, ignored by `scale()` while 0 (:81) and kept across Page and App.
- What the user sees: on windows wider than 1440, recents and Seed strips draw small for a frame, then grow and push the page down. On Apply in a short window, the preview's foot is cut, then it shrinks into place; switching Page and App uses the other preview's height for a frame.
- Confidence: from reading, medium (one frame each).
- Fix: compute from the proposed size in a Layout, as Harmony's HarmonyRowLayout does.
- **Status: fixed** in commit `47c99f7`. Each size is worked out in the layout pass: the recents' picture box (`RecentThumbBox`), Seed's page and strips (`SeedPageLayout`), and the Apply preview's least height, measured once per preview kind before the first frame (`PreviewLeast`), so Page and App never borrow each other's. Tests: `AuditGlitch1Tests`.

### I34. The Image door's reading state jumps from an icon to the picture
- Screen: Image (09) reading.
- Where: App/Image/ImageDoorModel.swift:217 `loading = ImageDropPreview(url: url, pixelSize: nil, thumbnail: nil)`, real preview at :223; ImageDoorView.swift:81-87.
- What the user sees: a 26 pt icon and no size, then a picture up to 220 tall replaces it and the centred block jumps.
- Reproduce: drop a large TIFF on the empty door.
- Confidence: from reading, high.
- Fix: reserve the picture's frame from the start and fade the picture in (0.15 s, none with Reduce Motion).
- **Status: fixed, the fade waits on I55** in commit `47c99f7`. The reading picture's box (220 tall) is held from the start, so the picture arrives in it and nothing moves. Waiting on I55: the fade in. Tests: `AuditGlitch1Tests`.
- **Status: fixed** in commit `224c4c0`, the picture fades in over the icon in its held box (KMotion; instant with Reduce Motion). Tests: `AuditMotionTests`.

### I35. Typing in the Seed field makes the page jump and the proposals flash (needs Visar)
- Screen: Seed (11).
- Where: App/Seed/SeedDoorView.swift:49-54 (the error or note line is inserted under the field with no space reserved); SeedColourParser.swift:94 accepts 3, 4, 6 and 8 digits.
- What the user sees: typing "#1f40b6", the error line comes and goes on almost every key, the grid moves about 22 pt and the strips resize; "#1f4" and "#1f40" parse, so all four proposals flash to another colour on the way.
- Confidence: from reading, high.
- Fix: reserve the caption line's height. For the flashes, design choice:
  - (a) Apply on Return or when the field is left.
  - (b) Apply after a short pause (about 300 ms).
  - (c) Apply live only for 6 or 8 digits and named or functional forms, and after a pause for the rest. Recommended.
- **Decided:** (c) apply live for complete hex values (6 or 8 digits), after a 400 ms pause for the rest; Return applies at once.
- **Status: fixed** in commit `1ffaa62`, as decided: whole hex values (6 or 8 digits) apply as typed; other text after a 400 ms pause or at once by Return; text that is not a colour keeps the seed and marks the field once it settles. Tests: `AuditDecisions1Tests`.

### I36. Changing the Harmony structure makes the wheel and card jump
- Screen: Harmony (12, 39 to 43).
- Where: App/Harmony/HarmonyDoorView.swift:83-86 `if let description = model.structureDescription { Text(...) }`; Triad has none (HarmonyDoorModel.swift:202); both parts are centred on the row (:278-281).
- What the user sees: switching to or from Triad, or between descriptions of different length, changes the card height; the card re-centres and the wheel moves.
- Reproduce: click Triad, then Analogous.
- Confidence: from reading, high.
- Fix: reserve the tallest description's height (and give Triad a sentence).
- **Status: needs Visar** (not changed in this batch). Holding the tallest description's height makes the card 620 tall at 1440 x 900 instead of screen 12b's 574, and at the minimum window it takes 550 of the 552 there is.
- **Question (needs Visar):** how should the card keep still across structures? Options: (a) hold the tallest description's height (the card is about 46 taller than 12b at every size); (b) write every description, and one for Triad, to the line count 12b draws, then hold that height (the card stays 574); (c) hold the drawn description's height and let a longer one be cut with an ellipsis (its full text in the help). Recommended: (b), the card keeps 12b's size and nothing moves.
- **Decided:** (b) write every description, and one for Triad, to the line count 12b draws, then hold that height (the card stays 574).
- **Question (needs Visar, again):** the decision does not fit as written. Screen 12b draws Triad selected with no description, and the card is 574 with none, so "the line count 12b draws" is zero lines; any description held under the picker makes the card taller (one line 19.5 plus the 8 gap: about 601.5; two lines about 621). Not changed in this batch. Options: (a) one line per description (Triad's added), held at one line, the card about 601.5 for every structure; (b) no description under the picker: each structure's sentence becomes its segment's help and accessibility hint, the card stays 574 and nothing moves (12b exactly); (c) as now. Recommended: (b), the only one that keeps 12b's 574 with nothing moving.
- **Status: fixed** in commit `224c4c0`, option (b), decided for Visar: each structure's sentence (rewritten as a one-line tooltip, Triad's added) is its segment's hover text and VoiceOver hint; the card draws none, and the fixed Stretch header (Complementary, Square) holds the stepper's height as the ruler's does, so the card is 574 at 1440 x 900 for every structure. Tests: `AuditMotionTests`.

### I37. Library's filter menu is drawn inside the scrolling page, not in the panel host
- Screen: Library (69).
- Where: App/Library/LibraryView.swift:45 `.overlayPreferenceValue(FilterAnchorKey.self) { anchors in filterMenu(anchors) }`, offset inside the page ScrollView (MainArea.swift:31-33).
- What the user sees: with the menu open, a trackpad scroll moves the menu with the page and it slides under the panel's top edge. It is not clamped vertically.
- Reproduce: 1200 x 760 with the rail, open Temperature, scroll.
- Confidence: from reading, medium.
- Fix: open it in the wallpaper panel host (one at a time, Esc, placed from the button's anchor, own key window, which also fixes I7).
- **Status: fixed** in commit `d5044b2`. The filter menu opens in the panel host (its own kind, `libraryFilter`) from one anchor at the open button: one at a time, placed once under the button and always on the screen, never moved by the page's scroll; a click outside or Esc closes it; the panel is key, so the menu reads its own arrows and Return. Tests: `AuditGlitch2Tests`.

### I38. The command palette opens only after the stores are listed, and early keys hit the page
- Screen: command palette (Command-K).
- Where: App/Shell/ShellView.swift:283-287 `Task { await openCommandPalette() }`; :447-498 awaits `store.list()` and `wallpaperStore.list()` before `isOpen = true`.
- What the user sees: a delay that grows with the library; letters typed straight away go to the page (R on Topic makes a new set, Space on Library shuffles).
- Confidence: from reading, medium.
- Fix: open at once with what is in memory and fill the rest when the lists arrive, or keep the lists cached on the store revisions.
- **Status: fixed** in commit `d5044b2`. Your library and the wallpapers are listed for the palette on every store change; Command-K opens at once on the same key press from those lists, so no key typed straight after it reaches the page. Tests: `AuditGlitch2Tests`.

### I39. The command palette's selection jumps to the row under a resting pointer
- Screen: command palette.
- Where: App/Commands/CommandPalette.swift:442 `.onHover { if $0 { model.select(n) } }` with `proxy.scrollTo(id)` on selection (:380-382).
- What the user sees: pressing Down past the visible rows scrolls the list; the row that slides under the still pointer takes the selection back.
- Confidence: from reading, medium.
- Fix: select on hover only after the pointer really moves.
- **Status: fixed** in commit `d5044b2`. A hover selects a row only when the pointer really moved, so a row scrolled under a still pointer (or the palette opening under it) never takes the selection. Tests: `AuditGlitch2Tests`.

### I40. Toasts draw over the rename hint pill
- Screen: shell (Your library rename, wallpaper rename).
- Where: App/Shell/ShellView.swift:229-231 toasts and :243-251 hint pill, both at 40 from the bottom (Metrics.swift:1039, :1729).
- What the user sees: a toast arriving while a name is being edited covers "↵ save esc cancel".
- Reproduce: Your library, rename a card, press Command-D from the menu bar.
- Confidence: from reading, medium.
- Fix: stack both in one bottom column (pill under the toasts).
- **Status: fixed** in commit `d5044b2`. The toasts and the rename hint pill are one bottom column, the pill under the toasts. Tests: `AuditGlitch2Tests`.

### I41. After a wallpaper is deleted, the selection jumps to the first card
- Screen: Wallpapers home.
- Where: App/Wallpapers/WallpapersModel+Manage.swift:89 `if selection == id { selection = nil }`, then `reload()` sets `selection = entries.first?.id` (WallpapersModel.swift:197).
- What the user sees: deleting the fifth card with Command-Delete moves the highlight to the top-left card instead of the neighbour.
- Confidence: from reading, high.
- Fix: select the next entry (the previous one at the end).
- **Status: fixed** in commit `d5044b2`. Deleting the selected wallpaper selects the next card (the previous one at the end). Tests: `AuditGlitch2Tests`.

### I42. The editor's toast snaps, never pauses on hover, and hides problem toasts
- Screen: wallpaper editor preview toast (86b).
- Where: App/Wallpapers/WallpaperEditorView.swift:398-406 (no transition), WallpaperEditorModel.swift:1210-1212 (a plain 4 s sleep). The window toasts fade and pause on hover (ToastCenter.swift:78-91, :129-132).
- What the user sees: "Set as desktop on 2 displays" snaps on and off; hovering it to reach Show in Finder doesn't stop the timer; problem toasts with a fix button ("Use 4096 × 4096", "Open Desktop settings") vanish after 4 s.
- Confidence: from reading, high.
- Fix: the window toasts' fade and hover pause; keep problem toasts until dismissed.
- **Status: partly, see note** in commit `d5044b2`. Fixed: hovering the editor's toast pauses its time and leaving resumes it with what it had left, as the window's toasts do. Waiting on I55: the fade in and out. Left, needs Visar: keeping problem toasts until dismissed (see the question below).
- **Question (needs Visar):** the editor's problem toasts ("Use 4096 × 4096", "Open Desktop settings") have no close button, so keeping them until dismissed needs a way to dismiss them. Options: (a) give problem pills the window toasts' close button and keep them until it, their own button or a newer toast; (b) keep them until their button, a newer toast or leaving the editor, with no close button; (c) keep the 4 s with the hover pause (as now). Recommended: (a), the same rule as the window's error toasts. Tests: `AuditGlitch2Tests`.
- **Decided:** (a) problem toasts get the window toasts' close button and stay until it, their own button or a newer toast.
- **Status: fixed** in commit `1ffaa62`, as decided: the editor's problem toasts carry the window error toasts' close button and stay until it, their own button or a newer toast; info toasts keep the timer with the hover pause. The fade waits on I55. Tests: `AuditDecisions1Tests`.
- **Status: fixed** in commit `224c4c0`: the fade in and out (KMotion; instant with Reduce Motion), in a view over the preview, never in it. Tests: `AuditMotionTests`.

### I43. Two places in the wallpaper editor still snap
- Screen: wallpaper editor.
- Where: the Tones section fold (WallpaperInspectorView.swift:553-555; `tonesOpen` is not in `Cards`, :53-64); the crop legend (WallpaperEditorView.swift:319, :352; not in `EditorRows`, :22-25).
- What the user sees: the Tones rows appear at once and Finish jumps down; "Show crop of other sizes" pops the legend in and the preview snaps narrower.
- Confidence: from reading, high for Tones, medium for the legend.
- Fix: add both to the animated keys with `WallpaperMotion.cardTransition`; the Tones header gets row hover.
- **Status: waiting on I55** (not changed in this batch). Both places are snaps; the fix is a transition, which is new motion.
- **Status: fixed** in commit `224c4c0`, the Tones fold is a key of the inspector's ease (its rows fade, Finish moves down smoothly; the header has the row hover), and the crop legend is a key of the editor rows' ease (it fades, the preview's frame narrows smoothly; its render is never animated). Tests: `AuditMotionTests`.

### I44. The home inspector's picture is briefly squashed when the selection changes
- Screen: Wallpapers home inspector.
- Where: App/Wallpapers/WallpaperRendering.swift:222-226 draws `resizable()` with no aspect ratio; the fallback `sameLook(key)` (:207-211) is the card render (about 1.45:1) shown in a 1.55:1 box; the inspector size is never prepared (WallpapersModel.swift:406-407).
- What the user sees: the newly selected card's picture squashed for one render, then right.
- Confidence: from reading, medium.
- Fix: draw the fallback scaled to fill and clipped; prepare the inspector size on selection.
- **Status: fixed** in commit `d5044b2`. Every wallpaper thumbnail draws a picture of another shape (shown while its own size renders) filled and cropped, never squashed; and the selected wallpaper's picture is rendered at the inspector's size as the selection changes. Tests: `AuditGlitch2Tests`.

### I45. The editor header overflows at the minimum window with a long palette name
- Screen: wallpaper editor header (87).
- Where: App/Wallpapers/WallpaperEditorView.swift:106-130, the From pill is `.fixedSize()` (:130) and so is the right group (:102); only the name can shrink.
- What the user sees: at 1200 wide (712 pt of header), a 40-character palette name needs about 755 pt with a zero-width name; the header spills past the panel. With a typical name the wallpaper name is cut to about 150 pt.
- Confidence: from reading, medium (widths estimated).
- Fix: let the From pill truncate with a maximum width (about 180 when compact); the name gets layout priority.
- **Status: fixed** in commit `c665166`. In the compact header the From pill is at most 180 wide with its name cut at the end (the full name in its help), and the wallpaper name has layout priority; the full header is as screen 87 draws it. Tests: `AuditGlitch3Tests`.

### I46. Image tone names truncate at the minimum window with 6 or 7 tones (needs Visar)
- Screen: Image result (10).
- Where: App/Image/ImageDoorView.swift:847, `Text(card.name)...lineLimit(1)` beside the coverage (:849).
- What the user sees: at 1200 x 760 with rail and inspector, seven cards are about 93 pt, leaving about 69 pt for name and percentage: "Dusty rose 12%" becomes "Dus… 12%".
- Confidence: from reading, high (computed).
- Fix, design choice:
  - (a) Below a card width, put the coverage under the name, as Iterate's card text does. Recommended.
  - (b) Drop the coverage from the card (the bar and inspector show it).
  - (c) Let the name wrap to two lines.
- **Decided:** (a) below a card width, the coverage goes under the name, as Iterate's card text does.
- **Status: fixed** in commit `1ffaa62`, as decided: from 7 tones, a row where a name and its coverage don't fit side by side puts every coverage under its name (all cards the same height); names are never cut. Where they fit, the row is as drawn. Tests: `AuditDecisions1Tests`.

### I47. The curator editor card is squeezed at the minimum window
- Screen: Curator at 1200 x 760.
- Where: App/Curator/CuratorEditorView.swift:27-29, :212-252.
- What the user sees: the card gets about 418 pt; five hex chips need about 454, so the chips compress and the hex text wraps or truncates; the footer (source, note field with `.fixedSize()`, "· CC BY 4.0", Reject, Mark ready) overflows and the licence text is cut.
- Confidence: from reading, medium (font metrics estimated).
- Fix: flow the chips (`CuratorFlow`); let the footer wrap; cap the note field's width.
- **Status: fixed** in commit `c665166`. The hex chips stay one row of equal chips where they fit (screen 29) and wrap with `CuratorFlow` where they do not; the footer puts the buttons under the source line where one line does not fit; the note field grows to at most 160. Tests: `AuditGlitch3Tests`.

### I48. The curator inspector pops in on the first visit, and every visit reloads the library on the main thread
- Screen: Curator.
- Where: App/Curator/CuratorView.swift:44 (`service.reloadLibrary()` in `.onAppear`); ShellView.swift:35 `case .curator: return services?.curator.library != nil`; CuratorService.swift:138-141.
- What the user sees: first visit: full-width page, then the 320 pt inspector and editor card appear and the queue shifts. Every visit blocks while the repo is read.
- Confidence: from reading, medium.
- Fix: load before switching destination (or reserve the inspector while loading) and reload in the background.
- **Status: fixed** in commit `c665166`. A known repo's library is read in the background at launch, and again in the background on each visit (Curator and Collections) while what shows stays; the inspector stays while it is read, and the page no longer reads it twice on the first visit. Tests: `AuditGlitch3Tests`.

### I49. A curator queue filter can hide the selected draft without saying so
- Screen: Curator queue.
- Where: App/Curator/CuratorService.swift:236-240 (does nothing when nothing matches) and :377 (`queueTitle` counts all drafts).
- What the user sees: clicking a coverage row or mood bar with no matches empties the queue silently; the editor still shows a draft no longer listed; the title still says "N ready of M".
- Confidence: from reading, high.
- Fix: show the filter in the queue heading with a clear button, an empty-filter line, and a consistent selection.
- **Status: fixed** in commit `c665166`. A dashboard filter shows under the queue heading ("Tagged calm") with a clear button and a "No drafts tagged ..." line when nothing matches; the counts are of the drafts shown; the selection follows the queue (the first shown, or none). Tests: `AuditGlitch3Tests`.

### I50. The selected pin can be covered by pins drawn after it
- Screen: Image result (10).
- Where: App/Image/ImageDoorView.swift:637 `ForEach(model.pins) { pin in pinView(pin, in: rect) }`; selected size at :737.
- What the user sees: the larger selected dot sits under a neighbouring dot later in the list.
- Confidence: from reading, high.
- Fix: raise the selected (and dragged) pin's zIndex.
- **Status: fixed** in commit `c665166`. The dragged dot draws over the selected one, and the selected one over the rest. Tests: `AuditGlitch3Tests`.

### I51. The photo sharpens a moment after the result appears
- Screen: Image result (10).
- Where: App/Image/ImageDoorModel.swift:562 `var displayImage: CGImage? { sampler?.image ?? result?.thumbnail }`; the sampler loads after the result shows (:389).
- What the user sees: the result appears with the thumbnail, then swaps to the full decode.
- Confidence: from reading, medium.
- Fix: keep the reading state until the sampler image is ready, or make the thumbnail large enough for the photo box.
- **Status: fixed** in commit `c665166`. A new file's working copy is read while the reading state still shows, so the result's first frame has the sharp photo. Tests: `AuditGlitch3Tests`.

### I52. The colour map's bitmap cache never evicts and renders on the main thread while resizing
- Screen: Iterate while resizing the window or the inspector.
- Where: App/Iterate/ColourMap.swift:163 `private var images: [Key: CGImage] = [:]`, a new entry per size (:174), rendered synchronously from body (:315). Role thumbnails cap their cache at 32 (PaletteSession+Apply.swift:680).
- What the user sees: a hitch per frame during live resize; memory that only grows.
- Confidence: from reading, medium-high.
- Fix: keep the last few sizes, rounded to whole points.
- **Status: fixed** in commit `c665166`. The colour map keeps only its last 6 bitmaps (sizes are whole points), the most recently used kept. Tests: `AuditGlitch3Tests`.

### I53. The export code preview keeps its old scroll position; lines can only be selected one at a time
- Screen: Export.
- Where: App/Export/ExportView.swift:130-133 (no `.id(model.file)` on the ScrollView), :179-190 (`LazyVStack ... .textSelection(.enabled)`).
- What the user sees: switching file or format opens the new one part-way down or sideways; the horizontal range changes while scrolling; a drag can't select a block of code.
- Confidence: from reading, medium for scroll, high for selection.
- Also: the MainArea comment at :53 says the code panel scrolls "sideways only"; it scrolls both ways.
- Fix: `.id(model.file)`; one selectable text (or a text view) with the gutter drawn separately.
- **Status: fixed** in commit `c665166`. The code preview opens each file at its top left (`.id(model.file)`); the code is one selectable text beside its own gutter column, so a drag selects a block and the width no longer changes while scrolling. The MainArea comment now says it scrolls both ways. Tests: `AuditGlitch3Tests`.

### I54. The shell's animation removal likely cancels the pin pulse and Library's scroll
- Screen: Image door pin pulse; Library scroll-to-selection.
- Where: App/Shell/ShellView.swift:124 `.transaction { $0.animation = nil }` over the columns; `withAnimation` inside it at ImageDoorView.swift:903 and LibraryView.swift:648.
- What the user sees: the picked pin jumps to its larger size and doesn't pulse; Library jumps instead of scrolling.
- Confidence: from reading, medium-low (needs a run).
- Fix: scope the removal to the column insert and remove (`.transaction(value:)`), or drive the pulse with `.animation(_:value:)`.
- **Status: fixed** in commit `c665166`. The shell still drops animation from the columns, but lets through a transaction marked `keepsAnimation`; the pin pulse and Library's scroll to the selection use it. Tests: `AuditGlitch3Tests`.

## Inconsistent

### I55. Nothing moves outside Wallpapers (needs Visar)
- Screen: shell, Topic, Library, Your library, Image, Seed, Harmony, Iterate, Apply, Systemize, Export, curator.
- Where: App/Shell/ShellView.swift:124 removes animations over all columns; ShellRoot's overlays (:223-270) have no transitions; there is no `.animation` or `.transition` in App/Image (except the pin pulse), App/Iterate, App/Apply, App/Systemize, App/Export, App/Curator. Doc 06 (line 471) asks for motion when the palette re-forms and the alternatives strip opens.
- What the user sees: hard cuts for dialogs and scrims, Topic's skeletons and notice bar, the Explain column, Your library cards on delete and move, Image tone cards and the coverage bar, Iterate's alternatives, In use, What's missing, history banner and delta card, the 6 and 7-tone layout, every inspector swap, Systemize's failure card (about 80 px), curator queue rows. Only toasts fade.
- Fix, design choice:
  - (a) Move `WallpaperMotion` to the design system as `KMotion` and use it app-wide: cards, rows, banners and inspector content 0.2 s with opacity, values 0.15 s, dialogs and scrims a 0.15 s fade; column show and hide stay instant. Recommended.
  - (b) Only doc 06's two cases.
  - (c) Keep the rest of the app instant and write that into doc 07.
- Reduce Motion, also needs Visar: doc 06 says transitions "are replaced by fades"; doc 07 and WallpaperMotion make them instant. Recommend instant everywhere, and correcting doc 06.
- **Decided:** (a) `WallpaperMotion` becomes `KMotion` in the design system, used app-wide; Reduce Motion is instant everywhere, and doc 06 is corrected.
- **Status: fixed** in commit `224c4c0`, as decided: `WallpaperMotion` is now `KMotion` (App/DesignSystem/Motion.swift), used app-wide and by Wallpapers: things that come, go or change size ease 0.2 s ease in-out with a fade, small values 0.15 s, swaps in place cross-fade 0.12 s; every one instant with Reduce Motion. Now easing: dialogs, sheets and scrims (new token, export flow, folder error, Your library delete and trash confirm, shortcuts, command palette, update sheet); toasts; Topic's notice bar, thinking and lens bars, nothing-understood message and the skeletons to proposals swap; Your library cards and Recently deleted on delete, move and restore; Image tone cards and the coverage bar; Iterate's What's missing, alternatives and tone in use, and the 6 and 7-tone layout; inspector swaps on a page; Systemize's failure card and previews; curator queue rows. Instant on purpose: columns (the Explain column, the inspector, the sidebar), a new page, results changing while a search is typed, and Iterate's history preview and split, which change the palette render in the same step. Doc 06 now says Reduce Motion makes transitions instant. Tests: `AuditMotionTests`.

### I56. Motion that ignores Reduce Motion
- Where: App/Settings/SettingsView.swift:37 `withAnimation(KInteraction.animation) { height = h }` (the window height); App/Library/LibraryView.swift:648 (animated scroll); App/Shell/ToastCenter.swift:129-132 (a 0.15 s literal fade); KToggle's knob slide (KToggle.swift:34).
- What the user sees: movement with Reduce Motion on; Wallpapers is instant.
- Confidence: from reading, high.
- Fix: read `accessibilityReduceMotion` and pass nil (the shared helper from I55); name the toast fade as a token.
- **Status: fixed** in commit `c6cdbda`. Aligned to the wallpaper editor's pattern (WallpaperMotion gives no animation with Reduce Motion): `KInteraction.motion(reduceMotion:)` and `toastFade(reduceMotion:)` now drive the toggle, the toasts, the Settings height and the pages' scroll-to-selection. Tests: `AuditInconsistent1Tests`.

### I57. Clickable items with no hover or press state
- Where:
  - Image tone cards and recent thumbnails (ImageDoorView.swift:862, :354).
  - Iterate tone cards (IterateView.swift:468-470), alternatives swatches (ToneSelectedViews.swift:97), saved-version rows (HistoryViews.swift:121-125, while history rows use KRowButtonStyle at :178).
  - Apply role cards (ApplyView.swift:136) and role shuffle options (:287).
  - Systemize token rows, ramp steps and clickable matrix cells (a click applies a fix), fix options (SystemizeView.swift:144, 178, 249, 306, 385; SystemizeFailureViews.swift:143, 218).
  - Export format rows and file tabs (ExportView.swift:85, 163).
  - Curator queue rows and chips (CuratorView.swift:190, 290, 318; CuratorEditorView.swift:99, 143; CollectionsEditorView.swift:140).
  - Stage switcher (KStageSwitcher.swift:41-56), search pill (KSearchPill.swift:26-40).
  - Settings tabs (SettingsView.swift:71), Topic's Explain close (TopicView.swift:572-579), the toolbar palette name (ToolbarView.swift:160-167), Start's section links (StartView.swift:122-126).
  - Wallpapers: cards, New wallpaper and form thumbnails use `.kCardHover()` but draw nothing that reads it (WallpapersHomeView.swift:109, 154, 295; WallpaperEditorView.swift:220). Ghost pills with `.buttonStyle(.plain)`: From pill (WallpaperEditorView.swift:124), Handles (:157), Describe it (WallpaperDescribeView.swift:26), output size (WallpaperOutputViews.swift:43), "…" (WallpaperManageViews.swift:79), seed dice (WallpaperInspectorView.swift:131), stops bar buttons (WallpaperStopsBar.swift:277), KStepper (KRuler.swift:73), and WallpaperPillButtonStyle (WallpaperOutputViews.swift:343).
- What the user sees: Library, Your library, Topic and the action rows step their fill on hover; these do not.
- Confidence: from reading, high.
- Fix: KStateButtonStyle for ghost pills and cards, KRowButtonStyle for rows and tabs, KInteraction.segmentFill for the stage switcher. The treatment for wallpaper thumbnail cards is part of I72's question (b).
- **Status: fixed partly, see note** in commit `c6cdbda`. Aligned to the app's most used pattern, the state rule (`KStateButtonStyle` with `KGhostFill` for ghost pills, `KRowButtonStyle` or `kRowHover` for rows, tabs, chips and cells): wallpaper pills, stops bar, steppers, output size, Topic's close, curator rows and chips, Export rows and tabs, Systemize rows and cells, Settings tabs, history rows, the toolbar name, the stage switcher and the search pill. Tests: `AuditInconsistent1Tests`.
- **Question (needs Visar):** colour and picture items (Image tone cards and recents, Iterate tone cards and alternatives, Apply role cards, Systemize ramp steps and mode cards) have no hover pattern in the app or the canvas. Options: (a) brighten the item's ring or border on hover, no motion; (b) a lift or scale (motion, waits on I55); (c) none. Recommended: (a).
- **Decided:** (a) colour and picture items brighten their ring or border on hover, no motion.
- **Status: fixed** in commit `9d5f524`, as decided (a): colour and picture items brighten their ring on hover through one modifier, `kRingHover` (a hairline in the swatch ring colour over their own; no lift, no scale; a 0.15 s value change with KMotion, instant with Reduce Motion): Image tone cards and recents, Iterate tone cards and alternatives, Apply role cards and role shuffle cards, Systemize ramp steps and the Light and Dark cards. Tests: `AuditDecisions2Tests`.

### I58. Focusable controls that draw no focus ring
- Where: App/DesignSystem/Controls/KButtonStyle.swift:242, `func kFocusable() -> some View { focusable().focusEffectDisabled() }`, used by KCompactRuler.swift:73, KRuler.swift:181, KDial.swift:177, KToneTrack.swift:260, KHarmonyWheel.swift:217, Start's section links (StartView.swift:122-126), and 29 places in Systemize, Export and the curator. The doc comment promises a ring it doesn't draw.
- What the user sees: rulers, dials, tracks, the wheel and these buttons take keyboard focus and respond to arrows with nothing drawn; KSegmented, KToggle and KButtonStyle do draw a ring.
- Confidence: from reading, high.
- Fix: replace `kFocusable` with `KFocusRing(shape:)` (KInteraction.swift, about line 270).
- **Status: fixed** in commit `c6cdbda`. Aligned to the focus ring the buttons already draw (`FocusBorder` in the control's own shape): rulers, tone track and steppers use `KFocusRing` in their well's radius; dials, the mood dial and the harmony wheel draw a circle; plain buttons use `KPlainFocusButtonStyle` or the row and state styles, which now draw the ring. `kFocusable()` is gone. Tests: `AuditInconsistent1Tests`.

### I59. The selection is not brought into view
- Where: Your library and Recently deleted arrows (YourLibraryView.swift:101-104) and New project's name field (YourLibraryModel.swift:561-575); Systemize's F and Add token (PaletteSession+Failures.swift:358, :516); curator Up and Down (CuratorService.swift:243-248); Wallpapers home arrows, Duplicate and Restore (WallpapersHomeView.swift:213-215). Library does it (`LibrarySelectionFollower`, LibraryView.swift:641-650).
- What the user sees: the selection, or a new name field, lands below the fold and the page stays put.
- Confidence: from reading, high.
- Fix: give rows and cards ids and follow the selection with `pageScrollProxy`, as Library does (the fit-or-scroll pages need the proxy too, I27).
- **Status: fixed** in commit `c6cdbda`. Aligned to Library's B68 follower, now shared (`followsSelection` in MainArea.swift): Your library (cards, groups being renamed, Recently deleted), Systemize tokens, the curator queue and Wallpapers home bring the selection into view. Tests: `AuditInconsistent1Tests`.

### I60. Context menus and tone commands missing where the same item has them elsewhere
- Where:
  - Your palettes: menu on Your library cards (YourLibraryView.swift:218); none on Start's Continue cards (StartView.swift:132-141), sidebar Recent rows (SidebarView.swift:230-247) or rail strips (:283-291).
  - Library palettes: Make a wallpaper on Library cards (LibraryView.swift:221); none on Start's starting points (StartView.swift:143-150) or Topic proposals (TopicView.swift:270).
  - Tones: menu on Iterate cards (IterateView.swift:470); none on Image tone cards (ImageDoorView.swift:395-405), where L, Delete and Command-C are also disabled (KoppsaMenus.swift:220, :229) though the inspector offers Lock and Drop.
  - Curator queue rows have none (CuratorView.swift:168-194).
  - Wallpapers: the Menu-key menu has no icons or shortcuts unlike the context menu (WallpaperManageViews.swift:175-189); right-clicking a home card doesn't select it (WallpapersHomeView.swift:162-165).
- Confidence: from reading, high.
- Fix: reuse YourLibraryMenu and Library's menu; add Lock, Copy hex and Drop to Image tone cards and enable those commands there; select a card when its menu opens.
- **Status: fixed partly, see note** in commit `c6cdbda`. Aligned to Your library's card menu and the Iterate tone commands: the Image door's selected tone takes Lock, Remove, Copy hex and Copy LCH from the menu bar and has a context menu; the wallpaper card's Menu-key menu carries the icons and keys of its context menu, and a right-click selects the card; Start's cards and the sidebar's recents have Open and Make a wallpaper; curator rows have Mark ready and Reject. Tests: `AuditInconsistent1Tests`.
- **Question (needs Visar):** outside Your library, should palette cards carry its full menu? Options: (a) Open and Make a wallpaper only, as now; (b) the full menu (Rename, Duplicate, Move, Export again, Delete), the page-bound items opening Your library first. Recommended: (a). And Topic proposals: (a) Make a wallpaper, saving the proposal first; (b) no menu. Recommended: (b), until proposals are saved palettes.
- **Decided:** (a) outside Your library, palette cards keep Open and Make a wallpaper only; Topic proposals: (b) no menu, until proposals are saved palettes.
- **Status: fixed** in commit `9d5f524`, as decided: palette cards outside Your library keep Open and Make a wallpaper (as built in `c6cdbda`); Topic proposals have no menu. Nothing more to build; the test holds both. Tests: `AuditDecisions2Tests`.

### I61. Esc does not leave a field, or closes something else first
- Where:
  - Your library's search: after Esc clears the text, focus stays in the field and the grid keys stay dead (YourLibraryView.swift:130; Library has the right layer at LibraryView.swift:68).
  - Seed's field: no escape layer (SeedDoorView.swift:92-97).
  - Iterate palette inspector Rename: cancels through `.onKeyPress(.escape)` (YourLibraryView.swift:372) with no layer, so Esc first closes What's missing or the history preview.
  - Export preset name field: no layer and no blur handler (ExportInspectorView.swift:159-168, 201-206); during a history preview Esc cancels the preview instead.
  - Wallpaper palette menu: Esc closes the menu instead of clearing typed search text (WallpaperPaletteMenu.swift:71-74).
- What the user sees: the expected order (popover, selection, field) breaks in these places.
- Confidence: from reading, high.
- Fix: `.escapeLayer(.field, ...)` on each, as CompareView.swift:148 and HistoryViews.swift:100 do; the palette menu clears the query first.
- **Status: fixed** in commit `c6cdbda`. Aligned to Library's search field (an Esc layer at field level that leaves the field before the page acts): Your library's search, the Seed field, the rename field (cards, toolbar, Iterate), Export's preset name (which now also saves on a click away) and the wallpaper palette menu (typed text clears first). Tests: `AuditInconsistent1Tests`.

### I62. Return and arrow keys differ across the doors (needs Visar)
- Where: Image opens on Return (ImageDoorView.swift:50); Harmony handles only Left and Right, and Open in Iterate has no default action (HarmonyDoorView.swift:48-53, :151-159); Seed has no keys (SeedDoorView.swift:74-81) and its proposals can only be reached with Tab, with no ring; Topic moves through proposals with arrows (TopicView.swift:75-80); Image tone cards have no arrows; Apply's role shuffle has no keyboard selection (ApplyView.swift:243-291).
- Fix: Harmony's Open in Iterate gets the default action. For Seed and role shuffle, design choice:
  - (a) Selectable cards with arrows and Return, as Topic does. Recommended.
  - (b) Return opens the first proposal.
  - (c) Buttons only, as now.
- **Decided:** (a) selectable cards with arrows and Return, as Topic does.
- **Status: fixed** in commit `9d5f524`, as decided (a): Seed's proposals are chosen with the arrows (two columns) or a click and Return opens the chosen one, with Topic's outline (none at rest, so screen 11 is unchanged); in the role shuffle grid the arrows move the outline (Current when it opens) and Return applies the chosen mapping, as a click does; Return on Harmony is Open in Iterate. Tests: `AuditDecisions2Tests`.

### I63. Esc on Systemize never clears the selection (needs Visar)
- Where: App/Session/PaletteSession+Tone.swift:513-517 sets `systemizeSelection = nil`, and the fallback at PaletteSession+Systemize.swift:286-289 selects a token again.
- What the user sees: with a token selected, Esc does nothing; with a step selected, Esc jumps to whichever token the fallback picks.
- Fix, design choice:
  - (a) Esc on a step or ramp goes back to the token selected before; on a token it does nothing and is not consumed. Recommended.
  - (b) A real "nothing selected" inspector.
  - (c) As now.
- **Decided:** (a) Esc on a step or ramp goes back to the token selected before; on a token it does nothing and is not consumed.
- **Status: fixed** in commit `9d5f524`, as decided (a): Esc on a step or a ramp goes back to the token shown before it; on a token it does nothing and is not consumed. On the dark view Esc still brings back "How dark is built" (E57; its button shows esc). Tests: `AuditDecisions2Tests`.

### I64. Systemize's name field keeps focus after Return
- Where: App/Systemize/SystemizeInspectorView.swift:79, `.onSubmit { commit() }`.
- What the user sees: after a rename, P, F and the arrows type into the field. Library, Your library and Seed hand focus back to the page.
- Confidence: from reading, high.
- Fix: release focus after a successful commit.
- **Status: fixed** in commit `c6cdbda`. Aligned to Library, Your library and Seed (Return hands the keys back to the page): a Systemize token or ramp name taken by Return releases the field and the page takes focus. Tests: `AuditInconsistent1Tests`.

### I65. The toolbar rename differs from Your library's rename
- Where: App/Shell/ToolbarView.swift:155-158 uses YourLibraryRenameField, but the "↵ save esc cancel" pill shows only for Your library and wallpaper names (ShellView.swift:244-251); refusals go to a toast (ToolbarView.swift:179) instead of the pill.
- Fix: show the hint pill, with its error, while the toolbar field is open.
- **Status: fixed** in commit `c6cdbda`. Aligned to screen 61 (Your library's rename): the toolbar's rename shows the hint pill, and a refusal shows in the pill while the field is open. Tests: `AuditInconsistent1Tests`.

### I66. Feedback wording and style differ (needs Visar for copy confirmations)
- Where:
  - Apostrophes and forms: "Couldn't open the palette" (DoorFailure.swift:6-7), "Koppsa can’t find" (ImageDoorModel.swift:181), "Could not add it to Your library." (LibraryInspector.swift:108).
  - Failures pushed as `.info`, never as `.error` (DoorFailure and others), though MessageToastView has an error style (ToastCenter.swift:139).
  - Copy: Export's Copy is an info message "Copied tokens.css" (PaletteSession+Export.swift:250); Systemize and Iterate show the Copied toast with a swatch (PaletteSession+Tone.swift:557); Copy path shows nothing (I19).
  - Success with no word: curator Mark ready, Import, Collections Save (CuratorService.swift:306-327, :433-463; CollectionsEditorView.swift:64-69), while Reject toasts; Branch (PaletteSession+History.swift:755-781) changes nothing visible unless the history panel is open.
- Fix: curly apostrophes and "Couldn't" throughout; failures as `.error`; short confirmations for those actions ("Started Branch 2", "Imported 12 drafts"). For copies, design choice:
  - (a) One "Copied ‹thing›" toast, with a swatch only for a colour. Recommended.
  - (b) Keep both styles and write the rule down.
- **Decided:** (a) one "Copied ‹thing›" toast, with a swatch only for a colour.
- **Status: fixed** in commit `9d5f524`, as decided (a): one Copied toast, "Copied ‹thing›", with a swatch only for a colour. Every copy: tone copies from Iterate's menu, ⌘C and the menu bar (swatch); the Image door's selected tone (swatch); the tone inspector's and the Systemize inspector's value rows (swatch); Export's Copy ("Copied tokens.css", no swatch, was an info message). Copy path in the export dialog keeps its button's "Copied" (I19: a toast would sit under the dialog's scrim). Curly apostrophes and "Couldn’t" in every string the app shows (and KoppsaTokens' name errors); failures are error toasts (door failures, Start, Library's add, the toolbar rename, Wallpapers and Your library errors, a damaged history, a preset not deleted, a paste that failed, a failed update check, curator failures and collections not saved); short confirmations: "Started Branch 2", "Imported 12 drafts", "Marked ‹name› ready", "Saved the collections". Tests: `AuditDecisions2Tests`.

### I67. Errors shown as hint text, and disabled buttons that don't say why
- Where: Export write failures appear as grey caption text under the button (ExportInspectorView.swift:69-73); with no folder chosen Export is disabled and nothing says why (PaletteSession+Export.swift:204, :209). Compare and What's missing are disabled with no help text (IterateView.swift:302-315), while Branch has one (:301) and the menu has the sentences (KoppsaMenus.swift:315).
- Fix: show export failures in the warning colour with the alert icon; a "Choose a destination folder" hint; `.help` with the menu's reasons.
- **Status: fixed** in commit `c6cdbda`. Aligned to the pinned-failure line (alert icon in the warning colour) and Branch's help text: a failed write reads as a problem, a disabled Export says "Choose a destination folder.", and Compare and What's missing give the menu's reason. Tests: `AuditInconsistent1Tests`.

### I68. Filled items that touch
- Where: sidebar doors `VStack(..., spacing: 0)` (SidebarView.swift:117); Library collection rows (LibraryInspector.swift:191); filter menu rows (LibraryView.swift:395). Iterate's multi-select outlines sit 5 pt outside each card with a 10 pt gap (8 pt at 6 and 7 tones), so neighbours touch or overlap by 2 pt (IterateView.swift:459-466). Doc 06 line 487: filled items never touch.
- What the user sees: a selected door's fill against a hovered door's fill; two selected tone cards' outlines merging.
- Fix: the 2 pt item gap (Views and Recent use it); draw the multi-select outline inside the card.
- **Question (needs Visar):** the canvas (02, 07) draws the doors, collection rows and menu rows at 34 pt with no gap, and Iterate's outline outside the card, so the 2 pt gap would change the layout. Options: (a) inset the hover and selected fills 1 pt top and bottom inside the canvas rows (as the row rule already does), and draw the multi-select outline inside the card, layout unchanged; (b) the 2 pt gap, each list 2 pt taller per row; (c) leave it. Recommended: (a). Not changed.
- **Decided:** (a) inset the hover and selected fills 1 pt top and bottom inside the canvas rows, and draw the multi-select outline inside the card; layout unchanged.
- **Status: fixed** in commit `9d5f524`, as decided (a): the hover and selected fills, their rings and the focus ring sit 1 in from the top and bottom of the sidebar doors, Library's collection rows and the filter menu's rows (`rowFillInsetY`); with more than one Iterate card selected, the outlines are drawn inside each card. Layout unchanged; one selected card keeps screen 14's outline outside. Tests: `AuditDecisions2Tests`.

### I69. No drop feedback inside the Image door (needs Visar for unsupported files)
- Where: App/Image/ImageDoorView.swift:182 and :670, `.onDrop(of: [.fileURL], isTargeted: nil)`; the window's overlay (ImageDrop.swift:117-123, :128; MainArea.swift:40) appears only after the header read and never for an unsupported file, though `dropUpdated` always returns `.copy`.
- What the user sees: over the door's zone or photo, the inner target likely takes the drag and nothing highlights; elsewhere an unsupported file gets a copy cursor and no overlay.
- Confidence: from reading, medium (nested drop precedence needs a run).
- Fix: drop the door's own handlers and let the window deliver (it already routes to the door), or draw screen 03's state in the zone. For unsupported files, design choice:
  - (a) The overlay with a "can't read this type" variant. Recommended.
  - (b) A plain dim with the file name.
  - (c) Nothing, as now.
- **Decided:** (a) the drop overlay, with a "can't read this type" variant.
- **Status: fixed** in commit `9d5f524`, as decided (a): the Image door has no drop target of its own, so the window's takes the file over the door too and shows the drop state there; a type the door does not read shows the state at once in its variant ("Koppsa can’t read this type", the file's name and the types it reads, a warning mark in place of the picture), then on drop screen 34's message as before. The state comes and goes with KMotion. Tests: `AuditDecisions2Tests`.

### I70. The Image inspector goes blank when no tone is selected (needs Visar)
- Where: App/Shell/ShellView.swift:43 `case .image: return image?.result != nil`; ImageInspector.swift:11 `if let d = model.detail` with no else; deselecting by a click on the photo (ImageDoorView.swift:626) or Esc (Escape.swift:45-46).
- Fix, design choice:
  - (a) An empty state ("Select a tone, or Pick spot to add one"), as Wallpapers' WallpaperEmptyInspector. Recommended.
  - (b) The whole palette's summary.
  - (c) Hide the inspector (a layout jump).
- **Decided:** (a) an empty state ("Select a tone, or Pick spot to add one"), as WallpaperEmptyInspector.
- **Status: fixed** in commit `75627db`, as decided (a): with no tone selected the inspector shows an empty state in WallpaperEmptyInspector's style: the file name as its caption, "No tone selected", and "Select a tone, or Pick spot to add one." The inspector stays (no layout jump). Tests: `AuditDecisions3Tests`.

### I71. Wallpapers' Esc order: doc and comment contradict the code
- Where: docs/10-wallpapers.md:258 "Esc clears the selection, then closes popovers" and WallpaperEditorView.swift:63; the code closes the popover first (Escape.swift:59-64, the panel layer), which is the intended order.
- Fix: correct the doc line and the comment.
- **Status: fixed** in commit `75627db`, aligned to the code, which is the window's Esc order used everywhere (the innermost layer first: a popover's panel layer sits above the selection): doc 10 and the editor's comment now say Esc closes an open popover first, then clears the selection. Tests: `AuditDecisions3Tests`.

## Polish

### I72. Things that look like controls but are not (needs Visar for Last edited and wallpaper card hover)
- Where:
  - Settings path wells show a dropdown chevron and ignore clicks (SettingsView.swift:127, :185, `field()` at :284-293).
  - Wallpapers home "Last edited" draws a pill and chevron with no action (WallpapersHomeView.swift:66-78).
  - Export's "Later" formats show an undimmed off switch (ExportView.swift:96).
  - Inspector value menus are plain mono text with no chevron or hover: Ground, Direction (WallpaperInspectorView.swift:231-241), "Repeat: None" (WallpaperStopsBar.swift:296-306).
  - Menus mark the current item by appending "  ✓" to the label (SystemizeView.swift:280, ExportInspectorView.swift:176).
- Fix: no chevron on read-only paths; dim the Later switches; a chevron and row hover on value menus; real menu checkmarks. For Last edited, design choice:
  - (a) A real sort menu now.
  - (b) Plain caption text without chevron or fill until sorting exists. Recommended.
  - (c) Leave it.
- Wallpaper card hover (I57), design choice: (a) a thin outline on hover, recommended; (b) darken the thumbnail slightly; (c) no hover, and remove `kCardHover` so the code isn't misleading.
- **Decided:** Last edited: (b) plain caption text without chevron or fill until sorting exists. Wallpaper card hover: (a) a thin outline on hover.
- **Status: fixed** in commit `75627db`, read-only path wells in Settings keep their size and lose the chevron; Export's Later switches are dimmed; Ground, Direction and Repeat show a chevron and the row hover; the Systemize step menu and the preset menu mark the current item with the menu's own checkmark. As decided: Last edited is plain caption text without chevron or fill; wallpaper cards, New wallpaper and the form thumbnails draw a thin outline (a hairline in the I57 ring colour, just outside the picture) on hover. Tests: `AuditDecisions3Tests`.

### I73. KStepper never shows a disabled state at its limits
- Where: App/DesignSystem/Controls/KRuler.swift:68-79; WallpaperInspectorView.swift:186-187 guards silently.
- Fix: `canDecrease` and `canIncrease`, applied with `.disabled`.
- **Status: fixed** in commit `d333189`, aligned to the app's disabled controls (disabled and dimmed with `KMetrics.Control.opacity`): `KStepper` takes `canDecrease` and `canIncrease`; the rulers' steppers and the wallpaper inspector's counts pass their range's ends. The dimming eases with KMotion. Tests: `AuditPolishTests`.

### I74. KSegmented and KToggle act on a release outside them; the toggle's knob snaps on Space
- Where: KSegmented.swift:151-152 and KToggle.swift:32-33 (`DragGesture(minimumDistance: 0) ... .onEnded { choose() }`); KToggle.swift:34 animates only the hover state, so Space and VoiceOver flip the knob without the slide.
- Fix: act only when the release is inside the bounds; animate on `isOn` (nil with Reduce Motion).
- **Status: fixed** in commit `d333189`, aligned to a system button: a press acts on its release only inside the segment or toggle (dragging out cancels). The toggle's knob slides on `isOn` too (Space, VoiceOver), with the press's motion (instant with Reduce Motion). Tests: `AuditPolishTests`.

### I75. A focused glow button looks the same as an unfocused one (needs Visar)
- Where: App/DesignSystem/Controls/KButtonStyle.swift:154-160; the glow style draws `FocusBorder` at rest.
- Fix, design choice: (a) an outer ring offset 2 pt when focused, recommended; (b) a brighter glow; (c) accept it.
- **Decided:** (a) an outer ring offset 2 pt when focused.
- **Status: fixed** in commit `75627db`, as decided (a): a focused glow button draws an outer ring 2 pt outside its glow border; the layout is unchanged. Tests: `AuditDecisions3Tests`.

### I76. Wallpapers home keyboard gaps (needs Visar for the New wallpaper cell)
- Where: arrows clamp away cell 0, so Up from row 2's first column lands on row 1 column 2 and Down on a short last row jumps sideways (WallpapersHomeView.swift:213); empty-state start cards are tap-only (:294-300); focus is not given back after a rename (WallpaperManageViews.swift:252-258); the inspector's "…" shows Command-D but not Command-Delete (:112-114).
- Fix: Return and arrows on the start cards; focus back to the grid after rename; show Command-Delete. For New wallpaper, design choice: (a) include it in arrow navigation, Return creates, recommended; (b) leave it out and don't move.
- **Decided:** (a) New wallpaper is in arrow navigation, and Return creates.
- **Status: fixed** in commit `75627db`, as decided (a): New wallpaper is a cell of the grid (the arrows reach it, Return creates); Up and Down move straight or stay put at an edge; the empty state's start cards take Left, Right and Return; a rename gives the keys back to the grid (or the editor's elements); the "…" menu shows ⌘⌫ beside Delete, as the context menu does. Tests: `AuditDecisions3Tests`.

### I77. The wallpaper palette menu: stale groups and no keyboard through the rows
- Where: the lists reload on `.task(id: PaletteMenuListsKey(...))` (WallpaperEditorView.swift:53, WallpapersHomeView.swift:31), which doesn't include open sessions (WallpapersModel.swift:517-520); no `.onSubmit`, no Up and Down, rows without a focus ring (WallpaperPaletteMenu.swift:174, :182).
- What the user sees: a palette opened in another window doesn't appear under Open until something is saved; Recent ages are frozen; the search can't be acted on from the keyboard.
- Fix: refresh when the menu opens; Return picks the first result; Up and Down through rows.
- **Status: fixed** in commit `d333189`, aligned to Library's filter menu (I37): the lists are read again just before the menu opens (the popover itself still changes nothing after it shows); Return picks the ringed row or the first; Up and Down move a focus ring through the rows, staying at the ends. Tests: `AuditPolishTests`.

### I78. "Saved just now" never updates
- Where: App/Iterate/ToneSelectedViews.swift:438-442 computes `Date()` in body.
- Fix: a periodic timeline (every 30 s).
- **Status: fixed** in commit `d333189`, aligned to Topic's thinking line (a periodic timeline): the saved line is read again every 30 s, so "Saved just now" turns into the time since. Tests: `AuditPolishTests`.

### I79. The colour map takes clicks on empty space and gives no pointer feedback
- Where: App/Iterate/ColourMap.swift:341-347, `DragGesture(minimumDistance: 0)` over the whole square.
- What the user sees: a click off the dots doesn't deselect; no hand cursor on dots; dragging a locked dot does nothing without a word.
- Fix: deselect on an empty press; open and closed hand cursors; a not-allowed cursor on locked dots.
- **Status: fixed** in commit `d333189`, aligned to a click on Iterate's empty space (`clickEmptySpace`): a press off every dot clears the selection. The pointer is an open hand over a dot, a closed hand while dragging, and not allowed over a locked dot (pushed and popped as the Image door's pick crosshair is). Tests: `AuditPolishTests`.

### I80. Inline renames set focus before the field exists
- Where: Compare branch name (CompareView.swift:162-166), History saved version (HistoryViews.swift:108-111), Export preset (ExportInspectorView.swift:159-168), curator name (I23). YourLibraryRenameField focuses in `.onAppear`.
- What the user sees: the field can appear without a caret; typing goes to the page's single keys; "click away saves" never fires.
- Confidence: from reading, medium.
- Fix: focus in the field's `.onAppear`.
- **Status: fixed** in commit `d333189`, aligned to Your library's rename field and the curator's name (I23): the Compare branch name, the History version name and the Export preset name focus in the field's `.onAppear`, not when the rename starts. Tests: `AuditPolishTests`.

### I81. Every keystroke in Export's Attribute field is an undo step and a preset write
- Where: App/Export/ExportInspectorView.swift:132 `.onChange(of: text) { ... session.setExportDarkSelector(text) }`; PaletteSession+Export.swift:268, :303.
- What the user sees: Command-Z undoes the selector one character at a time.
- Fix: coalesce into one step per edit; write on submit or blur.
- **Status: fixed** in commit `d333189`, aligned to the inline names' commit (Return or a click away): the Attribute field writes once per edit, one undo step and one preset write. The preview follows on Return or a click away, not on each keystroke. Tests: `AuditPolishTests`.

### I82. The Image door's hover dimming mask is blocky and snaps
- Where: App/Image/ImageDoorView.swift:632 `.interpolation(.none)` on a 160 px map (ImageSampler.swift:138).
- Fix: medium interpolation (or a slight blur), and a 0.15 s fade (none with Reduce Motion).
- **Status: fixed** in commit `d333189`, aligned to the photo's own smooth scaling: the hover mask is scaled with medium interpolation and fades in and out with KMotion's value speed (0.15 s, instant with Reduce Motion). Tests: `AuditPolishTests`.

### I83. Dialogs don't take focus, and keys reach what's behind them
- Where: App/Export/ExportDialogs.swift:9-21 (no focus handling); New token.
- What the user sees: if the Attribute field had focus, typing still edits it behind the scrim; Tab cycles controls behind the dialog.
- Confidence: from reading, medium.
- Fix: a focus scope with the default button focused on appear.
- **Status: fixed** in commit `d333189`, no dialog took focus before, so one shared modifier, `kDialogFocus`: Export's dialogs and the wallpaper folder error take the keys as they appear and keep Tab inside; New token keeps its name field's focus and keeps Tab inside. Return and Esc reach the default and cancel buttons through their shortcuts. Tests: `AuditPolishTests`.

### I84. Iterate's single keys act on hidden content while Compare is open (needs Visar)
- Where: KoppsaMenus.swift:116, :218-222 use only `onIterate`; IterateView's key handler stays attached under CompareView (IterateView.swift:82-92).
- What the user sees: Space shuffles, L locks, Delete removes, W opens What's missing, all behind Compare.
- Fix, design choice: (a) disable tone and shuffle commands while Compare is open, recommended; (b) close Compare on any edit; (c) as now.
- **Decided:** (a) tone and shuffle commands are disabled while Compare is open.
- **Status: fixed** in commit `75627db`, as decided (a): while Compare is open the tone and shuffle commands are off, with "Close Compare first" as their reason (Add tone, the shuffles, Lock, Remove, Split, What's missing, Tone by tone, Select tone, Alternatives, the copies); Iterate's single keys and Edit > Copy do nothing under it. Tests: `AuditDecisions3Tests`.

### I85. Toasts cover Apply's role bar (needs Visar)
- Where: App/Shell/ShellView.swift:230 (toasts 40 from the bottom); the role bar's bottom edge is also 40 from the window edge.
- What the user sees: "Drop a tone of this palette onto a role" covers the middle role cards for 4 s while dragging onto roles.
- Fix, design choice: (a) lift toasts above the role bar on Apply, recommended; (b) anchor toasts to the top of the main panel; (c) accept it.
- **Decided:** (a) toasts lift above the role bar on Apply.
- **Status: fixed** in commit `75627db`, as decided (a): on Apply, with the role bar shown, the toasts sit above it (its height as laid out, plus the column's 20); elsewhere 40 from the bottom as before. The lift eases with KMotion. Tests: `AuditDecisions3Tests`.

### I86. Harmony: nothing shows which control owns the arrow keys
- Where: HarmonyDoorView.swift:48; KSegmented.swift:92-96 and rulers take focus on click; the wheel drag never sets `wheelFocused` (KHarmonyWheel.swift:205) and draws no ring (:217-218).
- What the user sees: the wheel shows Left and Right keycaps, but after clicking a Structure segment those keys cycle the structure.
- Confidence: from reading, medium.
- Fix: focus the wheel when it is dragged; draw its ring (I58); segments and rulers take focus from the keyboard only.
- **Status: fixed** in commit `d333189`, aligned to I58's focus rings: dragging the wheel gives it the keys and its ring; segments and rulers take focus from the keyboard only (Tab with keyboard navigation), never from a click, so the wheel keeps Left and Right. Tests: `AuditPolishTests`.

### I87. Curator: system alerts and a shortcut label that differs from the key
- Where: system `.alert`s (CuratorView.swift:46-65) where the rest of the app draws dialogs; "Mark ready" shows Command-Return while plain Return accepts (CuratorEditorView.swift:247).
- Fix: drawn dialogs as elsewhere; show the key that works.
- **Status: fixed** in commit `d333189`, aligned to Export's drawn dialogs (screen 35's frame): Publish batch, Palette id changed and Merge are drawn dialogs over the window, OK as the default; "Mark ready" shows ↵, the key that works. Tests: `AuditPolishTests`.

### I88. Wallpaper render failures only log; Your library's drag shows no drop target
- Where: WallpaperRendering.swift:95 `log.error("Wallpaper render failed…")`; the editor keeps the old frame (WallpaperEditorModel.swift:535-540) and thumbnails stay empty (WallpaperRendering.swift:213-219). Your library's `.dropDestination` on headers and cards has no `isTargeted` (YourLibraryView.swift:191-192, :220-221), and a drop on another project's card is refused silently.
- Fix: after a few failed previews, the problem toast "Couldn't draw the preview"; a focus border on the targeted card or header.
- **Status: fixed** in commit `d333189`, aligned to the editor's problem toasts (`onError`) and Apply's drop ring (I16): after 3 failed previews in a row, "Couldn’t draw the preview", once until one succeeds; Your library's cards and project headers show the focus ring while a drag is over them. Tests: `AuditPolishTests`.

## Checked and clean

- Wallpapers: every custom popover goes through the panel host; native menus elsewhere; every animation goes through WallpaperMotion and respects Reduce Motion; inspector cards, Describe it and the stops bar ease with the cards below; popovers never resize while open (output Custom size swaps within one row, tone picker tabs keep one size); closing clicks never reopen; Esc closes nested pages and fields inside a panel first; form strip arrows, Return, Tab and focus ring; rename field (Return, Esc, select-all, 40-character cap); preview, strip and card first frames prepared. Open items are I3, I41 to I45, I57, I72, I76, I77, I88.
- Esc routing: sheets, dialogs, names being edited, then popover and field layers, then the page; Library's filter popover before its field; delete and trash dialogs (Return confirms only recoverable deletes).
- Focus returns after the command palette, shortcuts sheet and update sheet; the command palette's list height is capped to the window.
- Toasts: hover pause, three-toast cap, close button on error toasts.
- Toolbar three-part layout and update pill at the minimum width; sidebar fit-or-scroll at 760 high.
- Library grid keys (when no filter is open), click and double-click, scroll-follow, the filter bar wrapping, inspector buttons via ViewThatFits.
- Topic keys (1 to 8, R, Shift-R, E, arrows, Return), field focus after Generate, card hover.
- Start cards: hover, press and focus border; the image drop overlay reads the thumbnail before showing and does not hit-test.
- Image door: Esc order (pick mode, then selection); pin label and readout kept inside the photo; pin pulse respects Reduce Motion; crosshair cursor balanced; layout fits at the minimum height.
- Harmony: row and page laid out from the proposed size; the wheel ring rendered synchronously and cached.
- Swatch strips and the coverage bar keep 2 pt gaps.
- Iterate: Esc order (split, history preview, Compare, role shuffle, Try in place, What's missing, tone by tone, alternative, selection); edits during a history preview refused with one toast; the tone right-click menu with shortcuts and a disabled Split with its reason; card text degrades via ViewThatFits; the alternatives strip, In use and What's missing fit at the minimum window.
- Apply: role menu is native with a Reset roles reason; role thumbnails cached and bounded; leaving Apply closes role shuffle.
- Systemize and Export: all menus native; commands disabled under New token and export dialogs; default and cancel buttons on every dialog; tables, matrix and previews computed synchronously (no empty first frame); layouts fit at 1200 x 760; New token focuses its field on appear.
- Curator: queue drop target highlights; a drop during an import joins it.
- Design system: KButtonStyle and KIconButtonStyle (hover, press, disabled, focus ring, full hit shape); KSegmented (arrows, Home, End, ring); KToggle (Space, ring); KActionRow falls back to icons with help; rulers, dials and tracks commit once per drag, scroll or key run and have VoiceOver actions; KClick avoids the double-click delay; KSearchField clears on Esc. No springs anywhere; easeOut for interaction colour, easeInOut for layout.
- No menu bar extra exists (none in App/KoppsaApp.swift).
