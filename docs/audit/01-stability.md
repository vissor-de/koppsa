# Audit 1 of 6: stability

Scope: the whole app (`App/`) and every package (`Packages/*/Sources`), at commit `ca67422`. This was an audit only: no app code was changed.

Method: the code was read area by area (Wallpapers and KoppsaWallpaper; the palette session, stages, shell and commands; storage, libraries, services and settings; the doors, engines and design system). The strongest suspects were then checked with throwaway tests that were run and deleted, never committed. Each finding says whether a test confirmed it or it comes from reading.

Ranking: by severity (Crash, Data loss, Wrong behaviour, Risk), then by how likely a user is to hit it.

## Summary

Pass 1 is closed: every finding is fixed (status and commit on each entry).

| Severity | Count | Fixed |
|---|---|---|
| Crash | 4 | 4 |
| Data loss | 6 | 6 |
| Wrong behaviour | 22 | 22 |
| Risk | 8 | 8 |
| Found by the crash-fix sweeps (S41 to S45) | 5 | 5 |
| Found by the data-loss fixes (S46, S47) | 2 | 2 |
| Found by the undo fixes (S48, a test flake) | 1 | 1 |
| **Total** | **48** | **48** |

Partly closed: none. Still open: none. Closed with a limit, said on the entry:
- S34: a file at the current schema with a target or format this version does not know still reads as the default; a version that adds one must raise the wallpaper schema.
- S36: a request that ignores cancellation still runs to its end in the background; nothing waits for it.

Confirmed by a throwaway test: S1, S2, S3, S5, S8, S28. Confirmed by reading the exact lines again after the sweep: S11.

## Crash

### S1. A mesh wallpaper saved with no points crashes the app when Wallpapers home is shown
- **Status: fixed** in commit `0b3f1c9`. Validation now rebuilds an empty point list as the regular grid from the wallpaper's colours (`Recipe/Repair.swift`), and the mesh renderer throws `noStops` on a count mismatch instead of trapping. Tests: `AuditRepairTests` (KoppsaWallpaper), `AuditCorruptFileTests` (app).
- Severity: Crash (damaged or hand-edited file only)
- Where:
  - `Packages/KoppsaWallpaper/Sources/KoppsaWallpaper/Recipe/Mesh.swift:200-208`. `validated()` pads a short point list from `pts.last ?? points.last`. With no points at all, nothing is added, so `points` stays empty while `columns * rows` is at least 4.
  - `Render/MeshGeometry.swift:72-75, 97-101`. `surface()` indexes `pos[i00]` on that empty array.
  - Home's card thumbnail renders it in a detached task, so the app traps as soon as Wallpapers home shows the card.
- What the user sees: Koppsa quits when Wallpapers is opened. It quits again on every launch that lands on Wallpapers.
- Reproduce: in `Wallpapers/<id>.json` of a mesh, set `"points": []`, then open Wallpapers.
- Confidence: confirmed by test. `MeshParams(columns: 4, rows: 4, points: []).validated().points.count` is 0. The trap itself follows from reading.
- Fix: when `points` is empty, build the regular grid with a fallback tone (the first frozen or palette tone, or a neutral `ToneRef`). In `encodeMesh`, guard `points.count == columns * rows` and throw `noStops` otherwise.

### S2. A Tiles gradient saved with no stops hits `fatalError` when the editor opens
- **Status: fixed** in commit `0b3f1c9`. The `fatalError` is gone (`snapped` draws the ground). Validation repairs every stop form below 2 stops from the wallpaper's colours. Tests: `AuditRepairTests`.
- Severity: Crash (damaged or hand-edited file only)
- Where:
  - `Packages/KoppsaWallpaper/Sources/KoppsaWallpaper/Recipe/Tiles.swift:316`. `snapped` has `fatalError("Tiles need stops")`, reached from `drawn()` (`:247`).
  - `TilesParams.validated()` (`:135`) keeps an empty stop list (`validatedStops()` in `Gradient.swift:105` never adds a stop).
  - The renderer guards this case (`WallpaperRenderer.swift:602`), but these callers do not:
    - `FormSwitch.colourSequence` (`FormSwitch.swift:94`), called by the strip's `stripRecipe` for every form in `prepareFirstFrame` (`App/Wallpapers/WallpaperEditorModel.swift:478-479`)
    - `WallpaperStripThumbnails.cpuDrawing`
    - `WallpaperEditorModel.tone(of:)` (`:936`), on clicking a tile
- What the user sees: the app quits on opening that wallpaper.
- Reproduce: set a gradient Tiles wallpaper's `"stops": []`, then open it.
- Confidence: confirmed by test. `TilesParams(stops: [], ground: ref).validated().stops.count` is 0. The trap follows from reading.
- Fix: in `snapped`, return `ground` instead of trapping, and have `validated()` refill empty stops from `ground`. Give linear, radial, conic, dots and flow the same minimum-stops rule; today an empty list there only gives a failed render.

### S3. A NaN colour reaching `RGB.hex` traps
- **Status: fixed** in commit `0b3f1c9`. Every conversion in KoppsaColor reads NaN and infinity as 0, and gamut mapping maps the result; the image decoder skips non-finite pixels; token export writes 0 for them. Tests: `AuditNaNTests` (KoppsaColor), `AuditNaNImageTests` (KoppsaEngine, including a float TIFF), `AuditNaNExportTests` (KoppsaTokens).
- Severity: Crash (unlikely trigger)
- Where: `Packages/KoppsaColor/Sources/KoppsaColor/RGB.swift:36`. `Int((min(max(c, 0), 1) * 255).rounded(...))`: Swift's `min` and `max` pass NaN through, and `Int(NaN)` traps.
- Path: the seed parser, the harmony inputs and the 8-bit image sampler already reject NaN. What remains is a float or HDR image (EXR, float TIFF) holding NaN or infinite pixels. `ImageDecoder.linearDisplayP3` keeps extended floats (`App/Image` decoder, lines 92-105), so the NaN can travel through OKLab and a cluster centroid into `card.hex`.
- What the user sees: the app quits after dropping such an image.
- Reproduce: drop a float TIFF or EXR containing NaN pixels on the Image door.
- Confidence: the clamp passing NaN is confirmed by test (`min(max(.nan, 0), 1)` is NaN). The image path comes from reading, with low confidence that real files carry NaN.
- Fix: map non-finite channels to 0 in `RGB.hex`, and drop non-finite pixels in `ImageDecoder.stageTwo` as if they were transparent.

### S4. The harmony wheel reads a handle's offset before checking its index
- **Status: fixed** in commit `0b3f1c9`. The index is checked before the read. A sweep of every `guard` on an index across the app and packages found no other read before its check.
- Severity: Crash (unlikely)
- Where: `App/DesignSystem/Wheels/KHarmonyWheel.swift:42-43`. `structure.offsets[index]` is read before `guard index > 0`. A drag keeps `.handle(i)` for its whole length (`:409, :420`).
- What the user sees: a crash if the structure gained fewer handles during a drag (for example square to triad).
- Reproduce: no keyboard or menu path was found that changes the structure mid-drag, so this is theoretical today.
- Confidence: from reading, low.
- Fix: `guard structure.offsets.indices.contains(index), index > 0`.

## Data loss

### S5. The same wallpaper open in two windows: each window overwrites the other, and a delete is undone by the other window's autosave
- **Status: fixed** in commit `8b92c19`. A palette or a wallpaper opens in one editor at a time across all windows and tabs: every open path sets the window's destination, and a destination held by another window brings that window and tab forward instead (`OpenSessions.holder(of:except:)`). Deleting a wallpaper writes and closes every window's editor on it first; autosave writes only a wallpaper whose file is there (`WallpaperStore.saveExisting`) and otherwise drops the write, logs it and stops. Restore always succeeds while the item is in Recently deleted: if its id is taken, it comes back as a copy with a new id. Tests: `AuditDataLossTests` (KoppsaStore and app).
- Severity: Data loss
- Where:
  - `App/Session/PaletteSession.swift:123-128`. The one-palette-one-window rule (`holder(of:)`) only checks `destination.paletteID`, so `.wallpaper(id)` can open in any number of windows or tabs.
  - `App/Wallpapers/WallpapersModel.swift:394-431`. Each window builds its own editor and autosaver, and each writes the whole document. `show(id)` returns early for the same id, so the other editor never re-reads the file.
  - Home actions in one window (rename, freeze, follow, Reset form, delete, the export and desktop record in `WallpapersModel+Manage.swift:45-92` and `WallpapersModel+Output.swift:35-48`) only defer to that window's own editor.
  - `Packages/KoppsaStore/Sources/KoppsaStore/WallpaperStore.swift:212-240`. `save` writes even when the wallpaper was deleted.
- What the user sees:
  - Edits in tab A vanish after an edit in tab B.
  - A rename from home in another window reverts at the next autosave.
  - A wallpaper deleted in one window comes back in the list when the other window autosaves. It also sits in Recently deleted, and restoring it fails with "Couldn't restore the wallpaper".
- Reproduce: open wallpaper X, press ⌘T and open X in the new tab. Delete X from Wallpapers home in one tab, then move a slider in the other.
- Confidence: the resurrection is confirmed by test. After `store.delete(id)`, `store.save(document, appending: [])` succeeds, and the id is then both listed and in the trash. The two-window overwrite comes from reading, with high confidence.
- Fix:
  - Apply the H17 rule to `.wallpaper(id)`, bringing the holding window forward.
  - Route home actions through whichever window's editor holds the wallpaper (as `WallpaperPaletteEvents.editors` does).
  - Have `WallpaperStore.save` throw `notFound` for a deleted id, and make the autosaver stop on it.

### S6. "Saved" shows while a change is still waiting, and ⌘Q then quits without flushing it
- **Status: fixed** in commit `8b92c19`. The autosavers report `savedWithPending` when a change made during the write still waits, and only `saved` (nothing waiting) shows Saved. Quit always flushes every window (terminateLater, a 5 s cap); a failed or slow save shows the existing save-failure alert and the app stays open unless the user chooses Quit anyway. Window close flushes a pending change before closing; the Mac going to sleep flushes every window. Tests: `AuditDataLossTests`.
- Severity: Data loss (narrow window)
- Where:
  - Palettes: `App/Session/PaletteSession+Document.swift:203`. `handle(.saved)` sets `saveState = .saved` when `!noting`. But `noting` only means the change was handed to the autosaver, not written. A change handed over during an in-flight save is still pending when that older save reports `.saved`.
  - `terminate` (`:553`) returns `.terminateNow` without flushing when no session reports unsaved changes.
  - Wallpapers: the same pattern in `App/Wallpapers/WallpaperEditorModel.swift:131-133` (`if pendingNotes == 0 { saved = true }`). `WindowCloseGuard.swift:36` also skips the flush when nothing reports unsaved.
- What the user sees: the toolbar says Saved. If ⌘Q lands within the next 500 ms, the last change is gone on relaunch. Closing the window is safe, because `onDisappear` flushes.
- Reproduce: hold Space for shuffles longer than 5 s, so the max-interval save fires mid-stream, release, then quit at once.
- Confidence: from reading, high on the mechanism, low on frequency.
- Fix: have the autosaver's `.saved` event say whether work is still pending (a noted-version and saved-version pair). Make `terminate` always run `saveBeforeLeaving`, which is cheap when nothing is pending.

### S7. `WallpaperAutosaver.save` lets two saves overlap and can drop history records
- **Status: fixed** in commit `8b92c19`. `WallpaperAutosaver` chains its saves as the palette autosaver does (one writer per wallpaper, each save takes what is pending when it starts), so history records are appended in order and none is dropped. After a save with newer changes waiting, the timer re-arms from the first of them, so long drags save on the normal 500 ms / 5 s timing. A window no longer reloads its wallpapers for its own autosave; other windows reload once per burst (300 ms). Tests: `AuditDataLossTests`.
- Severity: Data loss (rare timing; undo steps)
- Where: `Packages/KoppsaStore/Sources/KoppsaStore/WallpaperStore.swift:313-345`.
  - A timer save and a `flush()` can both wait on the same in-flight `saving` and then both write the same `records`. `pendingRecords.removeFirst(records.count)` then runs twice (`:328`), dropping a record noted in between.
  - The first to finish sets `saving = nil` while the second write runs, so a later `flush()` does not wait for it.
  - Separately, `firstChange` is only cleared when `pending == document`. After any overlapping write it keeps the old instant, so every later change misses its 5 s deadline and saves at once. During a long drag, each save then fires `wallpapersChanged()`, which makes every window reload the folder.
- What the user sees: rarely, missing undo steps, or a last write still in flight at quit. More often, jank during drags longer than about 5 s.
- Reproduce: a save slower than 500 ms (slow volume, or a history fold), with an edit and then a window close during it.
- Confidence: from reading, medium. The `firstChange` behaviour is high confidence.
- Fix: chain saves as the palette `Autosaver.startSave` does (`saving = Task { await previous?.value; ... }`). Reset `firstChange` to the newer pending change's instant after a write.

### S8. ⌘Z of "Delete project" is lost for good when another project now has that name
- **Status: fixed** in commit `8b92c19`. Undo of Delete project restores it under its old name if free, else "<name> 2" (then 3 and on), and selects its first palette; a store call that still fails puts the step back on the undo stack. Undo of a palette reorder skips palettes that left the project since. Tests: `AuditDataLossTests`.
- Severity: Data loss (the project and its palette order; the palettes stay)
- Where:
  - `Packages/KoppsaStore/Sources/KoppsaStore/Collections.swift:118-125`. `restoreCollection` runs the name check and throws `duplicateCollectionName`.
  - `App/YourLibrary/YourLibraryModel.swift:606-616`. `undo()` has already popped the step and does not push it back on failure.
  - The same applies to `.reorderPalettes` when a palette has since left the project (`invalidOrder`).
- What the user sees: delete project "Brand", make a new project named "Brand", press ⌘Z. A toast says there is already a collection named Brand, and the deleted project can no longer be brought back.
- Reproduce: as above.
- Confidence: confirmed by test. `restoreCollection` throws "There is already a collection named “Brand”."
- Fix: on restore, take a free name ("Brand 2", as `uniqueProjectName` does). Push the step back onto the undo stack whenever the store call fails.

### S9. A rejected curator draft can only be brought back until the app quits
- **Status: fixed** in commit `8b92c19`. Reject moves the draft to a hidden trash (`Curator/drafts/.rejected`), kept 30 days and purged at launch with Recently deleted. ⌘Z restores it from there in the same session; Recently deleted does not list curator drafts, so after a relaunch the file stays in the hidden trash until the purge. Tests: `AuditDataLossTests`.
- Severity: Data loss (minor; curator mode only)
- Where: `App/Curator/CuratorService.swift:258-265, 338-344`. `reject()` deletes the draft file at once, and `rejected` lives only in memory.
- What the user sees: the toast says "⌘Z brings it back". After a quit, the draft is gone for good.
- Reproduce: reject a draft, quit, relaunch, press ⌘Z.
- Confidence: from reading, high.
- Fix: move rejected drafts to a `rejected/` subfolder and purge it later, instead of deleting them.

### S10. Systemize ramp and token names are lost on click-away
- **Status: fixed** in commit `8b92c19`. The inspector's name field saves what was typed on click-away (D110), and Esc puts the old name back. Tests: `AuditDataLossTests` (source).
- Severity: Data loss (typed text)
- Where: `App/Systemize/SystemizeInspectorView.swift:53-84`. `NameField` commits only in `.onSubmit`. It has no focus-loss commit and no Esc layer. By contrast, the palette name (`ToneSelectedViews.swift:393`), version names (`HistoryViews.swift:99`) and branch names (`CompareView.swift:147`) all save on click-away (D110).
- What the user sees: a renamed ramp or token snaps back to its old name after clicking a cell instead of pressing Return.
- Reproduce: Systemize, select a ramp, type a new name in the inspector, click a cell.
- Confidence: from reading, high.
- Fix: commit on focus loss as `HistoryViews` and `CompareView` do. Add an Esc layer that restores the old name.

## Wrong behaviour

### S11. Edit menu Undo and Redo (⌘Z, ⇧⌘Z) do nothing in the wallpaper editor or on Wallpapers home
- Severity: Wrong behaviour (undo broken from the keyboard)
- Where:
  - `App/Commands/KoppsaMenus.swift:651-675`. The `CommandGroup(replacing: .undoRedo)` buttons try the Image door, Your library, the Curator, then `session.document != nil`. They have no branch for `session.wallpaperEditor` or for undoing a wallpaper delete. On a wallpaper destination there is no palette document, so they fall through to `NSApp.sendAction("undo:")`, which reaches nothing unless a text field has focus.
  - `CommandRouter.perform(.undo)` (`:479-494`) has the wallpaper branches, and the toolbar buttons use it. That is why the tests (`WallpaperTests.swift:300`) pass.
  - Menu key equivalents are handled before the editor's key handler, so nothing else catches ⌘Z.
- What the user sees: Undo is enabled in the Edit menu, but ⌘Z and ⇧⌘Z do nothing in the editor or right after deleting a wallpaper. The toolbar's undo works.
- Reproduce: open a wallpaper, move a handle, press ⌘Z.
- Confidence: confirmed by reading the menu code again after the sweep; high.
- Fix: have both menu buttons call `CommandRouter.perform(.undo / .redo, session:)` when no text field has focus, so the menu, the toolbar and the router share one dispatch.
- **Status: fixed** in commit `4ac556e`. Each place has one history, read through `PaletteSession.undoPlace` (`App/Commands/UndoPlace.swift`): the palette editor (Iterate, Apply and Systemize), Export settings (per palette), the wallpaper editor, Wallpapers home, Your library with Recently deleted, the Library, the Image door and the Curator. The Edit menu's titles ("Undo Delete wallpaper"), its enabled state, ⌘Z and ⇧⌘Z, the command router and the toolbar's buttons all read it. While a wallpaper popover's panel is key, the menu acts on the window behind it; a text field being edited keeps its own text undo. Histories are kept for the session when leaving a place. Tests: `UndoPlaceTests`.

### S12. Export setup resets whenever the palette is left, even briefly
- Severity: Wrong behaviour (state reset)
- Where: `App/Session/PaletteSession+Document.swift:155`. `resetHistoryState`, run on every open and close, sets `exportStored = nil`. Before a folder is chosen there is no preset, so the formats and options live only in `exportStored` (`PaletteSession+Export.swift:288-303`). Any destination change closes the document.
- What the user sees: the formats and colour format chosen on Export are back to the defaults after visiting Library and returning. Even with a preset, the previewed file resets to CSS.
- Reproduce: Export, untick Tailwind, set oklch, click Library, click the palette in Recent.
- Confidence: from reading, high.
- Fix: keep an unsaved export draft per palette id on the session, or save it into the document, instead of clearing it.
- **Status: fixed** in commit `3d3ba24`. The session keeps each palette's export setup (formats, options, the previewed file) for the session; opening the palette again brings it back. Tests: `AuditWrongBehaviourTests`.

### S13. Tone by tone reopens by itself on the next single click
- Severity: Wrong behaviour
- Where: `toneByTone` is turned off only in `setSelection` (`PaletteSession+Document.swift:377`) and `closeToneByTone`. Several paths assign `selection` directly and leave it on:
  - `open()` and `close()` (`:117`, `:140`)
  - `apply()` filtering removed tones (`:255`)
  - undo and redo through `moveLoadedCursor` (`PaletteSession+History.swift:220`)
  - `keepSplit` (`PaletteSession+Missing.swift:307`)
- What the user sees: after switching palettes, removing a tone or undoing an Add tone, the next click on any tone jumps straight into the tone-by-tone layout. Doc 07 says it opens only on purpose.
- Reproduce: select a tone, press Return, click another palette in the sidebar, click any tone.
- Confidence: from reading, high.
- Fix: reset `toneByTone` in `resetHistoryState`, and route direct selection writes through a helper that clears it unless exactly one tone stays selected.
- **Status: fixed** in commit `3d3ba24`. Any change to the selection that leaves other than one tone closes tone by tone, whatever path set it, and every palette opens with it closed. Tests: `AuditWrongBehaviourTests`.

### S14. Describe it stays "running" for good if the user types while the model is reading
- Severity: Wrong behaviour
- Where: `App/Wallpapers/WallpaperDescribeModel.swift:131-136`. When the text changed during the request, `guard let self, !Task.isCancelled, self.text == text else { return }` returns before `running = false`. After that, `submit()` (`:121`, `guard !running`) refuses every Return. `textChanged` does not reset `running`, and the field stays editable during a request.
- What the user sees: the spinner never stops and Return does nothing, until Esc or ⌘J closes the row.
- Reproduce: with Apple Intelligence on, type "calm grainy", press Return, and type one more letter before the answer arrives.
- Confidence: from reading, high.
- Fix: set `running = false` before the text check, or cancel the request and reset `running` in `textChanged`.
- **Status: fixed** in commit `3d3ba24`. The request clears `running` when it ends, before the text check, so the spinner stops and Return works again. Tests: `AuditWrongBehaviourTests`.

### S15. Opening an image in a second window leaves the first window's Image door spinning for good
- Severity: Wrong behaviour
- Where:
  - `App/Services/AppServices.swift:28`. One `ExtractionService` is shared by every window.
  - `App/Services/ExtractionService.swift:164-166, 194`. Each `extract` cancels the previous call.
  - `App/Image/ImageDoorModel.swift:211, 313-314`. On `CancellationError`, `run()` returns without clearing `loading` or `.extracting`.
- What the user sees: window 1 shows its progress indefinitely.
- Reproduce: two windows. Drop a large photo in window 1, and within a second drop another in window 2.
- Confidence: from reading, high.
- Fix: one `ExtractionService` per Image door model, or cancellation keyed by caller. On a cancellation of the current request, return to the earlier state.
- **Status: fixed** in commit `3d3ba24`. The service cancels by caller: each Image door, and the curator import, cancels only its own earlier request. A door whose own request is stopped from outside goes back to what showed before it. Tests: `AuditWrongBehaviourTests`.

### S16. Changing a control while a dropped image is still loading throws the new image away
- Severity: Wrong behaviour
- Where: `App/Image/ImageDoorModel.swift:209-213, 339-357, 392-404`. While image B loads with A's result showing, the tone count, the options and the locks rerun extraction on A's URL. That cancels B, and A's result comes back.
- What the user sees: the door quietly returns to photo A. B never appears and never joins Recent.
- Reproduce: with a result showing, drop a large image and click "Tones 6" at once.
- Confidence: from reading, high.
- Fix: disable those controls while `loading != nil`, or apply them to the pending URL.
- **Status: fixed** in commit `3d3ba24`. The tone count and the options apply to the image being loaded; locks, remove, pick and Re-sample do nothing while it loads (they belong to the photo on its way out). Tests: `AuditWrongBehaviourTests`.

### S17. Dropping on the curator queue twice in a row loses drafts without a message
- Severity: Wrong behaviour
- Where: `App/Curator/CuratorView.swift:153-162`. The drop starts `importImages` with no `importing` guard; only the button is disabled. `CuratorService.swift:393-419`: the two loops share one `ExtractionService`, so each cancels the other's image. The cancellation is logged and the image skipped. The first loop to finish also clears `importing`.
- What the user sees: two folders of 10 images give far fewer than 20 drafts.
- Reproduce: curator mode, drop a folder, then immediately drop another.
- Confidence: from reading, high.
- Fix: queue dropped URLs onto the running import, and retry an image that was cancelled instead of skipping it.
- **Status: fixed** in commit `3d3ba24`. A drop during an import joins its queue; an image whose extraction is stopped from outside is tried again (up to 3 times). Tests: `AuditWrongBehaviourTests`.

### S18. The doors fail silently when a palette cannot be made or saved
- Severity: Wrong behaviour
- Where:
  - `Packages/KoppsaEngine/Sources/KoppsaEngine/Extraction.swift:99-100, 325`. An all-transparent image, or an all-white one with "Ignore near white" on, gives no tones. `PaletteFactory.swift:85` then throws `toneCount(0)`.
  - `ImageDoorView.swift:275-306` only logs that error. The same log-only handling of any factory or store error (disk full, read-only) is in Seed (`SeedDoorView.swift:166-194`), Harmony (`HarmonyDoorView.swift:166-194`) and Topic (`TopicView.swift:377-410`). Start does show a toast (`StartView.swift:171-186`).
- What the user sees: a result with no tone cards. Return or Open does nothing, with no message. A disk-full save in any door looks the same.
- Reproduce: drop a PNG whose alpha is below 50% everywhere, then press Return.
- Confidence: from reading, high.
- Fix: show the "no colours found" state when the extraction is empty. Send door open failures to the toast centre as Start does.
- **Status: fixed** in commit `3d3ba24` and `f2799e0`. Open and Make a wallpaper in the Image, Seed, Harmony and Topic doors say "Couldn't open the palette" or "Couldn't make the wallpaper" in the info toast when they fail, as Start does (`3d3ba24`). When a photo gives no colours, the Image door shows "No colours found" in place of the tone cards, in Your library's empty state style, with one line saying why (fully transparent, or everything near white with Ignore near white on); Open in Iterate, Make a wallpaper and Return are off. A new tone count, the setting or another image updates it at once (decided by Visar, option A; doc 06 Image door states). Tests: `AuditWrongBehaviourTests`, `AuditWrongBehaviourPart2Tests`.

### S19. One damaged line in the middle of a palette's history makes the palette unopenable and unsaveable
- Severity: Wrong behaviour (palette.json is intact)
- Where: `Packages/KoppsaStore/Sources/KoppsaStore/HistoryStore.swift:146` throws `unreadable`. `PaletteSession+Document.swift:99` then lands on `openFailed`. `Autosaver.save` → `appendHistory(changes:)` (`HistoryStore.swift:400`) fails on every save.
- Wallpapers handle the same case: `WallpaperHistory.open()` sets the damaged file aside and starts a new history.
- What the user sees: "cannot be read" on open. If the palette was already open, every save fails and quitting raises the save-failure alert each time.
- Reproduce: overwrite a few bytes on line 3 of a 5-line `history.jsonl`, then open the palette.
- Confidence: from reading, high. The existing `HistoryTests.crashSafety` pins the store's throw; the lock-out follows from the callers.
- Fix: do what wallpapers do: move the file aside as `history.damaged.jsonl`, start a new history from palette.json's state, and say so once.
- **Status: fixed** in commit `f2799e0`. A damaged line before the last no longer makes the history unreadable: the store keeps the file as `history.damaged.jsonl` beside palette.json and starts a new history from palette.json's state, both when the palette opens and when an open palette next saves. Changes whose parent was in the old history follow the newest record. The palette says so once in the info toast when it opens. Tests: `AuditWrongBehaviour2Tests` (KoppsaStore), `HistoryTests.crashSafety` updated.

### S20. Undo past a palette change, after reopening the editor, draws with the wrong palette
- Severity: Wrong behaviour (undo)
- Where: `App/Wallpapers/WallpaperEditorModel.swift:224-248`. The editor's `documents` holds only palettes read by this editor instance (`:114`). After a reopen, undo back across a palette change sets `recipe.paletteID` to P1 while `document` and `palette` stay P2. Tones then resolve against P2 by nearest lightness (`ToneRef.swift:206-212`).
- What the user sees: after ⌘Z the colours are P2's tones remapped, and the header still says P2. Reopening shows P1's real colours.
- Reproduce: wallpaper on P1, choose P2, go home, reopen, press ⌘Z (from the toolbar, given S11).
- Confidence: from reading, medium-high.
- Fix: in `move(to:)`, load a missing palette from the store before drawing, or preload the palettes the undo stack refers to when the editor opens.
- **Status: fixed** in commit `4ac556e`. When the editor opens it reads every palette its history follows (`preloadHistoryPalettes`), so undo and redo across a palette change draw with that palette. Tests: `UndoPlaceTests`.

### S21. Two quick wallpaper navigations can leave the editor area blank and orphan an editor
- Severity: Wrong behaviour (timing)
- Where: `App/Shell/ShellView.swift:257, 299-301` start an unstructured reload on each destination change. `WallpapersModel.show` (`WallpapersModel.swift:394-431`) awaits the file read, the warm-up and the first frame, then assigns `editor = model` without checking the wallpaper is still wanted. The editor it replaces is never flushed or closed.
- What the user sees: an empty main area after clicking wallpaper A and then quickly B, most likely on the first open after launch.
- Reproduce: from home, click two cards in quick succession, or use Back and Forward quickly.
- Confidence: from reading, medium.
- Fix: keep the wanted id in `WallpapersModel`. After each await in `show`, close and drop a stale model, and flush and close any editor being replaced.
- **Status: fixed** in commit `f2799e0`. `show` keeps the id it is opening; after each await a show overtaken by a later one closes what it made, and an editor another show put in meanwhile is flushed and closed before the new one takes its place. The last wallpaper chosen is the one open. Tests: `AuditWrongBehaviourPart2Tests`.

### S22. Exporting to a folder macOS refuses to write never shows the "can't write here" screen
- Severity: Wrong behaviour
- Where:
  - `App/Session/PaletteSession+ExportWrite.swift:301-304` relies on `isWriteDenied(error)` (`:403-411`).
  - Every write error is rewrapped as `StoreError.writeFailed(String)` in `PaletteStore.writeAtomically` (`Packages/KoppsaStore/.../PaletteStore.swift:116-119, 132`) and in `ExportWriter.atomicWrite` (`:228`). That bridges to an NSError with no POSIX or Cocoa domain, so `isWriteDenied` is always false.
  - A failure partway through a batch also leaves the earlier files replaced, but `lastWritten` is not saved. The next export then flags Koppsa's own files as changed outside.
- What the user sees: only a hint line under the button, never screen 35 with "Choose folder again". After a disk-full export, false "changed since Koppsa last wrote it" warnings.
- Reproduce: export to a folder with permissions 555.
- Confidence: from reading, high. Tests only feed raw NSErrors to `isWriteDenied`.
- Fix: keep the underlying error (a `writeDenied` case, or `CustomNSError` carrying it). Record the files already written when a batch fails.
- **Status: fixed** in commit `f2799e0`. The store reports a write macOS refused (no permission, read-only volume, locked file) as `StoreError.writeDenied`, so the export shows screen 35. When a batch fails partway, the files already written are recorded in the preset's lastWritten, so the next export does not call them changed outside. Tests: `AuditWrongBehaviour2Tests` (KoppsaStore).

### S23. The drop overlay can stay on screen after dragging out or dropping
- Severity: Wrong behaviour
- Where: `App/Start/ImageDrop.swift:91-110`. `dropEntered` reads the file header in the background and sets `preview` later on the main queue. If `dropExited` or `performDrop` has already cleared it, the late callback sets it again (shown by `ShellView.swift:68, 128`).
- What the user sees: the dimmed "Drop to extract colours" overlay stays over the main panel until the next drag.
- Reproduce: drag a large PNG or HEIC quickly across the window and out.
- Confidence: from reading, medium-high.
- Fix: tag each `dropEntered` with a token and ignore a late result once exit or drop has run.
- **Status: fixed** in commit `f2799e0`. Each drag over a window gets a token (`DropPreviewGate`, one per window); a header read that finishes after the drag left or dropped, or after a newer drag entered, is ignored. Tests: `AuditWrongBehaviourPart2Tests`.

### S24. The model's name for a new wallpaper is lost if it arrives while the editor is opening
- Severity: Wrong behaviour
- Where: `App/Wallpapers/WallpapersModel.swift:316-336`. `suggestName` uses the editor only when `editor` is already set. During `show()` it writes the name to the store, but the opening editor holds the old recipe and its first autosave writes the rule name back. The history also forks, with two records on the same parent.
- What the user sees: ⌘N, and the header keeps the rule name. The model's better name flashes in the list, then disappears.
- Reproduce: Apple Intelligence on, ⌘N on home, with the model answering within the first-frame preparation.
- Confidence: from reading, medium.
- Fix: track the id being opened. Have `suggestName` wait for `show` and then use `editor.rename`.
- **Status: fixed** in commit `f2799e0`. `suggestName` waits while that wallpaper's editor is opening, then gives the name to the editor as a step (so the editor's first save keeps it). Tests: `AuditWrongBehaviourPart2Tests`.

### S25. The editor's display list is read once at open
- Severity: Wrong behaviour
- Where: `App/Wallpapers/WallpapersModel.swift:408` sets `model.screens` once. Nothing in `App/` observes `NSApplication.didChangeScreenParametersNotification` for the editor.
- What the user sees: after plugging or unplugging a display, the output menu, the preview's shape and the crop legend show the old displays. Export and Set as desktop read fresh screens, so they can differ from the preview.
- Reproduce: open a wallpaper, connect or disconnect a display.
- Confidence: from reading, medium-high.
- Fix: observe the screen-change notification and update `editor.screens` and `display`.
- **Status: fixed** in commit `8947ab2`. `WallpapersModel` watches the screen-change notification and gives the open editor the displays again, so the output menu, the preview's shape and the crops follow a display plugged in or out. `display` stays as it is: it is only the fallback size when there are no displays. Tests: `AuditWrongBehaviourPart3Tests`.

### S26. Set as desktop with a display unplugged mid-run reports the wrong cause and partly applies
- Severity: Wrong behaviour
- Where: `App/Wallpapers/WallpaperOutputService.swift:338-345`. A display that disappears after rendering makes the setter throw `noScreen`. The loop returns `.refused` ("Couldn't set the desktop picture", "Open Desktop settings"). Displays already set keep the new picture, but nothing is recorded and the new files are not pruned.
- What the user sees: an error saying macOS refused, while some screens did change. The desktop record and file cleanup are skipped.
- Reproduce: Set as desktop on two displays and unplug one during the render.
- Confidence: from reading, medium.
- Fix: treat a vanished display as skipped. Record and prune the displays that were set, and keep `.refused` for real refusals.
- **Status: fixed** in commit `8947ab2`. A display that is gone when its picture is set is skipped and its new file removed; the displays that were set are confirmed, recorded and pruned, and the toast counts them. A refusal on a display that is still there is still `.refused`; when every display went, it says "No display to set". Tests: `AuditWrongBehaviourPart3Tests`.

### S27. Your library's Rename does not flush another window's pending autosave first
- Severity: Wrong behaviour (rename reverted)
- Where: `App/YourLibrary/YourLibraryModel.swift:473-480` renames in the store and then tells the sessions, but a window editing that palette still holds the old name in its autosaver (`Autosaver.swift:174`). By contrast, `PaletteSession.renamePalette` flushes first (`PaletteSession+Document.swift:503`).
  - The session's own rename has a smaller version of the same gap. An edit noted between its flush and `store.rename` is saved later with the old name (`:465-481`).
- What the user sees: the new name reverts to the old one a moment later.
- Reproduce: edit palette P in window B, and within half a second rename P from Your library in window A.
- Confidence: from reading, medium-low (narrow window, wider after a failed save).
- Fix: await the flush of any session holding the palette before `store.rename`. After `documentRenamed`, re-note the document if a save is pending.
- **Status: fixed** in commit `8947ab2`. Your library's Rename (and its undo and redo) and the palette inspector's Rename first flush every window holding the palette. After the rename each window's autosaver takes the new name, so a save still pending or running when the rename lands keeps it. Tests: `AuditWrongBehaviourPart3Tests`.

### S28. Palette names longer than 40 characters get into the store
- Duplicate was clipped to 40 characters in commit `8b92c19` (`CopyName`).
- Severity: Wrong behaviour (minor)
- Where:
  - `Packages/KoppsaStore/Sources/KoppsaStore/PaletteStore.swift:281-285`. `duplicate` appends " copy" with no cap.
  - `App/Services/PaletteFactory.swift:84` uses the image file name as is.
  - `PaletteStore.create` does not check the length. Wallpapers already clip in `WallpaperStore.copyName`.
- What the user sees: a 45-character name after Duplicate, or a long name from an image's file name. Renaming it then fails until the name is shortened.
- Reproduce: duplicate a palette named with 40 characters.
- Confidence: confirmed by test (the copy's name is 45 characters).
- Fix: clip to `paletteNameLength` in `create` and `duplicate`, as wallpapers do.
- **Status: fixed** in commit `3d3ba24`. One rule (`NameClip`, KoppsaEngine) for every name Koppsa makes: new palettes from any door or the library, palettes and curator drafts from image files, duplicates, projects and wallpapers (new, Make a wallpaper, the model's name, duplicate). At most 40 characters, cut at a word boundary where that keeps at least half, never inside an emoji, no trailing space or punctuation. Image file names lose their extension and read `_` and `-` as spaces. Wallpaper names are now 40 too (doc 10 5.3 said 80). The rename fields for palettes, projects and wallpapers stop at 40 as they are typed. Tests: `AuditNameClipTests` (KoppsaEngine), `AuditNameTests` (KoppsaStore), `AuditWrongBehaviourTests`.

### S29. Several user-data actions have no undo
- Severity: Wrong behaviour
- Where:
  - Your library: `move(_:to:)` (`YourLibraryModel.swift:646`), rename (`:473`), `moveProject` (`:630`) and `duplicate` (`:499`) push no undo step. `move` is several store calls in a row, so a failure partway leaves the palette in Unsorted.
  - Image door: `dropSelected` (`ImageDoorModel.swift:408-414`) removes a hand-picked tone and its sample. `commitSample` (`:486-496`), the locks, the tone count and the options push nothing. `resample` (`:367`) pushes undo only when there are edits, and its seed is random.
- What the user sees: ⌘Z does nothing after these actions. A liked extraction cannot be had back after Resample.
- Reproduce: in the Image door, pick a spot, select it, remove it, press ⌘Z.
- Confidence: from reading, high.
- Fix: add undo steps for move and rename in Your library, and push undo before each of the Image door actions above.
- **Status: fixed** in commit `4ac556e`. Your library and Recently deleted undo and redo rename, duplicate, delete and restore of a palette, and new, rename, move and delete of a project, and moving or reordering palettes; a move that fails partway is put back as it was. Wallpapers home undoes delete, duplicate, rename, freeze, follow and Reset form; the Library undoes adding a palette to Your library. The Image door pushes a named step before every change to its tones (tone count, options, locks, remove, pick, move sample, add tone, Re-sample whether edited or not) and has redo. Not undoable, on purpose: export (files written to disk), Export again, Set as desktop, Delete permanently, Empty and the 30-day purge. Tests: `UndoPlaceTests`.

### S30. Undo of the active palette and other history actions can resume after a palette switch
- Severity: Wrong behaviour (no realistic interleaving found)
- Where: `undo()`, `redo()`, `newBranch()` and `previousShuffle()` in `App/Session/PaletteSession+History.swift` await `syncHistory()`, then act on whatever `document` is open. `syncHistory` returns early when `openID` changed, but the callers carry on.
- What the user sees: in theory, an undo applied to the palette just switched to. The store actor's ordering makes `document` nil at that point in every interleaving traced, so the step does nothing instead.
- Confidence: from reading, low.
- Fix: capture `openID` on entry and return if it changed after each await.
- **Status: fixed** in commit `4ac556e`. `undo`, `redo`, `previousShuffle` and `newBranch` capture `openID` on entry and stop if it changed after each await. Tests: `UndoPlaceTests`.

### S31. Text typed but not submitted is lost when switching doors
- Severity: Wrong behaviour (state reset)
- Where: `App/Topic/TopicView.swift:16` (`@State draft`) and `App/Start/StartView.swift:17` (`@State topic`). `MainArea.swift:75-85` rebuilds the view on every destination change. The results survive, because the models are window-scoped.
- What the user sees: the half-typed topic is empty after visiting another door.
- Reproduce: type in Topic, click Library, come back.
- Confidence: from reading, high.
- Fix: keep the draft on `TopicModel` and `StartModel`.
- **Status: fixed** in commit `8947ab2`. The Topic field's text and editing state live on `TopicModel`, Start's on `StartModel`, both kept with the window. Generate from Start still empties its field. Tests: `AuditWrongBehaviourPart3Tests`.

### S32. The stage is not restored on relaunch
- Severity: Wrong behaviour (low)
- Where: `App/Shell/ShellView.swift:170-172` keeps the sidebar, the inspector and `destination` in scene storage, but not `stage`. Apply's Page/App, Dark and Compact and Systemize's dark view are window-only too.
- What the user sees: a window restored onto a palette always opens on Iterate.
- Reproduce: quit on Export, relaunch.
- Confidence: from reading, high.
- Fix: `@SceneStorage("stage")`, synced as `destination` is.
- **Status: fixed** in commit `8947ab2`. The window keeps its stage in scene storage beside the destination and restores it on relaunch. Apply's Page/App, Dark and Compact and Systemize's dark view stay window-only, as the fix proposed. Tests: `AuditWrongBehaviourPart3Tests` (the stored value; the restore itself is in the window's view and runs only in the app).

## Risk

### S33. A huge image is decoded on the main thread when it is opened
- Where: `App/Image/ImageDoorModel.swift:206` calls `ImageDropPreview.read` (`App/Start/ImageDrop.swift:56-79`) on the main actor. For a PNG with no embedded thumbnail that decodes the whole image; for a PDF it is `NSImage(contentsOf:)`. The Recent thumbnails already read off the main thread (`ImageDoorView.swift:355`).
- What the user would see: a beachball for seconds on a very large PNG, TIFF or PDF.
- Confidence: from reading, medium.
- Fix: read the preview in a detached task, as the Recent thumbnails do.
- **Status: fixed** in commit `5b1be8f`. The Image door shows the file's name at once and reads its picture and size in a detached task, alongside the extraction; a late read is dropped once the image is open or another one was chosen. Every caller of `ImageDropPreview.read` now runs off the main thread. `read` stays synchronous (the drop target's callback needs it so); in commit `cc153a6` it checks at its top that it is off the main thread (`ImagePreviewReader.requireOffMain`, KoppsaEngine, which now does the ImageIO read), so a main-thread call traps in debug builds and tests; release builds are unchanged. Tests: `AuditRisks1Tests` (app), `AuditRisks2Tests` (KoppsaEngine, the trap in a child process).

### S34. Wallpaper documents decode their sub-fields with `try?` and write the defaults back
- Where: `Packages/KoppsaStore/Sources/KoppsaStore/WallpaperDocument.swift`. `WallpaperOutput`, the export and desktop records and the document itself (about `:66-70, 115-120, 135-139, 201-209`) decode each field with `try?`. There is no document-level schema.
- What the user would see: a newer version's target or format, or one bad date in `export.files`, turns into the default (main display, PNG, no files) and is saved back. Losing `export.files` makes the next export treat Koppsa's own files as conflicts. Palette.json and Collections.json refuse to overwrite newer files instead.
- Confidence: from reading, high that it happens; the impact depends on future versions.
- Fix: add a document schema and refuse to overwrite newer files. Decode `files` element by element.
- **Status: fixed** in commit `5b1be8f`. Wallpaper files carry `schema` (1; a file without one is read as 1). A file with a newer schema is not read (`newerSchema`, as palette.json) and `write` refuses to overwrite it, whatever path the save came by. `export.files` is read entry by entry, so a damaged entry loses only itself. Left: within schema 1 an unknown target or format still reads as the default; a version that adds one must raise the schema (said in the code). Tests: `AuditRisks1Tests` (KoppsaStore).

### S35. Unreadable Recently deleted entries are never purged, and purge runs only at launch
- Where: `PaletteStore.trash()` (about `:331`) skips folders without a readable `deleted.json`. `WallpaperStore.trash()` (`WallpaperTrash.swift:63-70`) skips unreadable entries, and both purges go through those lists. Purging runs once, in `AppServices.load()` (`AppServices.swift:97-111`).
- What the user would see: damaged trash entries stay on disk until Empty. In a session left running for days, cards sit at "0 days left".
- Confidence: from reading, high.
- Fix: purge by folder age when the marker cannot be read. Also purge on becoming active, or daily.
- **Status: fixed** in commit `5b1be8f`. Both purges go through every folder in Recently deleted: one whose deleted.json cannot be read is dated by its folder, and a wallpaper whose document cannot be read is dated by its marker. The app purges at launch and again when it becomes active, at most hourly; the lists reload when anything went. Tests: `AuditRisks1Tests` (KoppsaStore and the app).

### S36. The Apple Intelligence timeout may not shorten the wait
- Where: `Packages/KoppsaTopic/Sources/KoppsaTopic/FoundationModelsInterpreter.swift:70-80` (and Describe's task group). `withThrowingTaskGroup` waits for every child before returning, so a request slow to honour cancellation outlasts the 3 s timeout.
- What the user would see: the thinking bar running longer than 3 s. Errors do fall back to keywords and Stop clears it, so there is no endless hang.
- Confidence: from reading, low.
- Fix: race the request in an unstructured task with a continuation, and return on whichever finishes first.
- **Status: fixed** in commit `5b1be8f`. `Deadline.race` (KoppsaEngine) runs the request and the timer as tasks of their own and returns on whichever ends first, cancelling the other without waiting for it; the topic interpreter and Describe both use it. Left: a request that ignores cancellation still runs to its end in the background, but nothing waits for it. Tests: `AuditRisks1Tests` (KoppsaTopic).

### S37. Deleting an open palette's folder in Finder drops pending work without a word
- Where: `App/Session/PaletteSession+Document.swift:212-222`. `.paletteGone` drops pending changes and sends the window to Start with no message. This is by design, but unexplained.
- What the user would see: the window jumps to Start with no explanation.
- Confidence: from reading, high.
- Fix: a one-line info toast naming the palette.
- **Status: fixed** in commit `cc153a6`. When the folder of an open palette goes outside Koppsa, the window says so in the info toast (“Dawn” was moved or deleted outside Koppsa.) as it goes to Start. Koppsa's own deletes leave the palette first, so they never show it. Tests: `AuditRisks2Tests`.

### S38. Wallpaper home cards can save a stale document over newer editor edits
- Where: `App/Wallpapers/WallpapersModel+Output.swift:43-46`. The export and desktop record is saved with `store.save(d)` from the cached `entries` document, not from the open editor when another window holds it.
- What the user would see: recipe edits made in another window's editor revert after an export or Set as desktop from home. Part of S5's cause, listed so its fix is not missed.
- Confidence: from reading, medium.
- Fix: route the record through the holding editor, or change only the record fields in the store.
- **Status: fixed** in commit `cc153a6`. An export or Set as desktop from home gives its record to the editor open on that wallpaper in any window (its autosave writes it with its edits); with no editor open, only the export and desktop fields change in the stored file, read fresh, never the recipe from the window's list. Tests: `AuditRisks2Tests`.

### S39. `WallpaperAutosaver` has no "gone" state
- Where: `Packages/KoppsaStore/Sources/KoppsaStore/WallpaperStore.swift:212-237`. Unlike the palette `Autosaver.stop()`, it keeps writing for a wallpaper deleted elsewhere (see S5). Listed so the store-side fix is tracked apart from the window rule.
- Confidence: confirmed with S5's test.
- Fix: `save` throws `notFound` for a deleted id, and the autosaver stops and tells the editor.
- **Status: fixed** in commit `8b92c19` (with S5) and in commit `cc153a6`. The autosaver's save throws `notFound` for a deleted wallpaper, stops and tells the editor (`8b92c19`). Now every public save of the store refuses a wallpaper whose file is not there, so no path can bring a deleted one back; only create, duplicate and restore make new files. Tests: `AuditDataLossTests`, `AuditRisks2Tests` (KoppsaStore).

### S40. A cancelled image in curator import is skipped, not retried
- Where: `App/Curator/CuratorService.swift:414`. Any `CancellationError` from the shared extraction service is logged and the image is dropped from the import. Even with S17's queue in place, a cancellation from another window's Image door (S15) still drops it.
- Confidence: from reading, medium.
- Fix: retry the image once on cancellation, unless the import itself was cancelled.
- **Status: fixed** in commit `3d3ba24` (with S15 and S17), test in commit `cc153a6`. The extraction service cancels only its own caller's earlier request, and the curator import is the only caller of its kind and reads one image at a time, so another window's Image door cannot cancel it; an image cancelled anyway is retried (up to three times) unless the import itself was cancelled. Tests: `AuditRisks2Tests`.

## Found by the crash-fix sweeps (batch 1)

The fixes for S1 to S4 swept for the same classes of bug. All of these are fixed in commit `0b3f1c9`.

### S41. Colour bytes for the app's swatches trapped on NaN
- Severity: Crash (fixed)
- Where: `App/DesignSystem/Gradients.swift:87`, `App/DesignSystem/Controls/KToneTrack.swift:16`, `App/Iterate/IterateView.swift:59`, `App/Harmony/HarmonyDoorModel.swift:221`: `UInt8((min(max(v, 0), 1) * 255).rounded())` traps on NaN, which `min` and `max` let through. `App/DesignSystem/Wheels/KHarmonyWheel.swift:274` converted without any clamp.
- Fix: every one reads NaN and infinity as 0 and clamps before converting.

### S42. The maximum chroma lookup trapped on a NaN lightness or hue
- Severity: Crash (fixed)
- Where: `Packages/KoppsaColor/Sources/KoppsaColor/MaxChroma.swift:58, 65`: `Int(NaN.rounded(.down))`.
- Fix: L and h are read as 0 when not finite. Test: `AuditNaNTests`.

### S43. Token export wrote "nan" or "inf" into CSS, JSON and Markdown
- Severity: Wrong behaviour (fixed)
- Where: `Packages/KoppsaTokens/Sources/KoppsaTokens/Formatting.swift`: `NumberFormat.fixed` fell back to `String(format:)`, which writes "nan".
- Fix: non-finite numbers are written as 0. Test: `AuditNaNExportTests`.

### S44. Aurora, Rings, Bands and Stripes files below their fewest elements were kept as they were
- Severity: Risk (fixed)
- Where: `AuroraParams.validated()` kept fewer than 3 shapes; `BandsParams`, `RingsParams` and `StripesParams` kept empty lists, which the renderer refused (`noStops`) and the editor's minimums assumed away.
- Fix: the repair rule fills each to its fewest (Aurora 3 shapes, Bands 1, Rings 2, Stripes 2) from the wallpaper's colours. Every per-form collection with a minimum is covered: the stops of Linear, Radial, Conic, Flow, Dots and Tiles (2), Mesh points (columns x rows), Aurora shapes, Bands, Rings, Stripes, and the same for each saved form state (schema 3). Flow pushes have no minimum (a push under 2 points is dropped, as before).

### S45. The mesh renderer trusted the point count
- Severity: Risk (fixed)
- Where: `Packages/KoppsaWallpaper/Sources/KoppsaWallpaper/Render/WallpaperRenderer.swift`, `encodeMesh`.
- Fix: a point count that does not match the grid throws `noStops`. The renderer also validates every recipe it is given, so a repaired mesh draws.

## Found by the data-loss fixes (batch 2)

Fixed in commit `8b92c19`.

### S46. Duplicate stacked " copy" on copies
- Severity: Wrong behaviour (fixed)
- Where: `WallpaperStore.copyName` and `PaletteStore.duplicate` appended " copy" to any name, so a copy of "Dawn copy" was "Dawn copy copy"; palette copies were not clipped to 40 characters.
- Fix: one rule for both (`Packages/KoppsaStore/Sources/KoppsaStore/CopyName.swift`): "Name copy", then "Name copy 2", "Name copy 3"; a source named "X copy" or "X copy N" gives "X copy N+1"; the base is clipped to the name limit. Tests: `AuditDataLossTests` (KoppsaStore).

### S47. A closed wallpaper editor's flush could wait forever
- Severity: Risk (fixed)
- Where: `App/Wallpapers/WallpaperEditorModel.swift`. After `close()` the change stream was finished, but a later change still counted as pending, so `flush()` spun on it.
- Fix: a closed editor notes no change and flushes at once.

## Found by the undo fixes (batch 3)

Fixed in commit `4ac556e`.

### S48. A store test depended on the wall clock
- Severity: Test flake (fixed)
- Where: `oldDocumentsGetAStartingSnapshotKeepingTheirDate` (`Packages/KoppsaStore/Tests/KoppsaStoreTests/WallpaperManageTests.swift`). It wrote two files with the real clock, read the first file's date, and compared both files with it. When a second boundary fell between the two writes, the second file's date was one second later.
- Fix: both files get a fixed modification date, and each is compared with its own. 50 runs in a row passed.

## Checked and found clean

Crashes
- Wallpaper element selection (`.stop`, `.ring`, `.push`, `.tile`, `.point`) is pruned on every picture change, and every editing path guards its index. The stops bar draws from a snapshot keyed by element.
- Recipe decoding clamps NaN and infinity, and clamps counts (mesh 2 to 6, tiles 2 to 48, rings, bands, stripes, flow pushes). Unknown forms and newer schemas are skipped, not crashed. Grid, ring, stop and node maths guard division by zero.
- Palette session: tone and alternative indices are clamped or guarded. `Alternatives.strip` rows are always 11 wide. Systemize and Apply dictionaries are filled for every mode before use. There is no `try!`, `fatalError`, `precondition` or `unowned` in Session, Iterate, Apply, Systemize, Export, Shell or Commands.
- Store, library and services: every force unwrap is backed by a nearby invariant. `library.bin` damage gives typed errors.
- Engines: the seed parser rejects junk, NaN and huge values. Harmony clamps its inputs. Extraction handles 0 opaque pixels, one colour, and k larger than the distinct colours. Images that are 0×0, empty PDFs or under 32 px are refused. `MaxChroma` and gamut mapping terminate even with NaN. KoppsaTokens checks ramp anchors and overrides against the step range.
- The design system's segmented control, dials and wheel renderer guard empty lists, zero spans and absurd sizes. The command palette clamps its selection and highlight ranges.

Data and files
- Palette, collection, export and wallpaper writes are atomic (temp file and rename in the same folder). History appends truncate a cut-off last line and are idempotent by record id.
- palette.json, Collections.json and the history header are never overwritten when damaged or from a newer schema. `list()` reports unreadable folders and goes on.
- The palette `Autosaver` chains saves, handles re-entrancy, stops cleanly when the folder is gone, and quit and close ask before losing a failed save (F54).
- Palette delete, restore, delete now and empty: windows showing the palette move to Start first. Collection membership is kept. Purged ids leave Collections.json. A wallpaper restored after its palette was purged comes back frozen.
- Curator drafts are written atomically, and unreadable drafts are skipped.

State and undo
- Window-scoped models (Your library, Library, every door) keep their state across sidebar switches.
- Settings persist on change with distinct keys. Out-of-range stored values fall back to defaults.
- The form switch keeps colours and each form's state (fixed in `a5805c9`).
- Branch-edit undo stacks are invalidated by cursor and record count. Edits during a history preview are refused. With several windows, the menu targets the key window's session.

Concurrency
- Palette open and close are chained, and stale loads are discarded. Topic, Proposal and Image door requests use generation tokens within one window.
- Wallpaper preview and strip renders keep the latest key and drop stale results.
- The renderer's caches are behind locks. Editors, models and the output service are main-actor; the store and the autosavers are actors. No cross-actor mutation was found.

External
- A revoked or stale export bookmark, or a missing export folder, opens screen 35.
- Apple Intelligence errors in Topic and Describe fall back to the built-in words.
- The screen colour picker handles cancel.
- Wallpaper export checks the folder inside bookmark access and renders everything before writing anything.
