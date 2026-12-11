# Audit 6: speed

Pass 6. An audit only: no app code was changed. Measurement helpers were added in test targets only. The code at `e24068a` was read for anything that makes Koppsa slower, heavier or less smooth than a native Mac app should be. Nothing was shown on screen: no window was opened, no screenshot taken, nothing rendered for display. Timings come from headless harnesses, offscreen Metal renders and package benchmarks; everything else comes from reading the code.

Severity: Major (a freeze or delay a user will notice in normal use, or memory in the hundreds of MB), Minor (noticeable in heavy use, at large counts or on slower Macs), Polish (waste with no visible effect today).

## Summary

| Severity | Count |
|---|---|
| Major | 4 |
| Minor | 17 |
| Polish | 9 |
| **Total** | **30** |

Fixed so far: S1, S7 (its model) and S30’s `askDelete`, in `cfbd7b9` (batch 1); S3, S5 and S6 (in part), in `0635b85` (batch 2); S4 and S24 (in part), in `c56f6ef` (batch 3).

The most important:

1. S1: after every autosave, the main thread replays the whole history: 1.1 s at 5,000 records.
2. S2: exporting an 8K PNG, or setting it as the desktop, blocks the main thread for about 1.5 s per image.
3. S3: sorting Your library by lightness takes 1.1 s at 2,000 palettes, on the main thread, and again on every search keystroke while that sort is on.
4. S4: every store change and every sidebar move runs about six full scans of the palette folder per window: about 90 ms each at 2,000 palettes.
5. S9: an 8K render adds 250 to 480 MB of resident memory; about 530 MB is live at the peak of one render.

## How it was measured

- Machine: the development Mac (Apple silicon, 12 cores).
- App harnesses: `AppTests/SpeedAuditTests.swift`. Off in the normal suite. They run only when the test runner has `KOPPSA_SPEED` set: `TEST_RUNNER_KOPPSA_SPEED=1 xcodebuild test … -only-testing:KoppsaAppTests/SpeedInteractionTests` (also `SpeedExtractionTests`, `SpeedLaunchTests`). These run in the Debug app test host. Each figure is the median of 9 runs after one warm-up unless it says otherwise; wall time and the thread’s CPU time are both recorded.
- Package harnesses (release, `-c release`):
  - `Packages/KoppsaStore/Tests/KoppsaStoreTests/SpeedAuditHistoryTests.swift`: `KOPPSA_SPEED=1 swift test -c release --filter SpeedAudit`.
  - `Packages/KoppsaLibrary/Tests/KoppsaLibraryTests/SpeedAuditLibraryTests.swift`: the same command.
  - Batch 1: `Packages/KoppsaStore/Tests/KoppsaStoreTests/HistoryStatesBenchmarkTests.swift` (serial, best of 5): `KOPPSA_SPEED=1 swift test -c release --filter HistoryStatesBenchmark`; and `SpeedHistoryTests` in the app harnesses.
  - The existing release benchmarks: `swift test -c release --filter Performance` in KoppsaEngine, KoppsaTokens, KoppsaLibrary and KoppsaStore, and `KOPPSA_PERF=1 swift test -c release --filter RendererPerformanceTests` in KoppsaWallpaper.
- Inputs: 12 chromatic tones (the largest palette, `Palette.toneRange`), 2,000 invented palettes written to a temporary store, 2,000 synthetic library entries (`SyntheticLibrary.bundle(count: 2000)`), histories of 500, 2,000 and 5,000 records (8 tones, one colour change per record), fuji.jpg (1800 × 1125) and 7680 × 4320 renders.
- Not measured, read only: anything that needs a window, such as SwiftUI body counts, layout, panel prewarm and the memory a shown panel holds. Those entries say "read".

## Major

### S1. Every autosave makes the main thread replay the whole history
- Severity: Major. Area: persistence, main thread, memory.
- Where: App/Session/PaletteSession+History.swift:339-347 (`states(of:naming:)`), Packages/KoppsaStore/Sources/KoppsaStore/History.swift:221 (`HistoryLog.states(naming:)`). It is read from body: ToolbarView.swift:70-71 (`session.undoPlace` → `undoTitle` → `stepName`), KoppsaMenus.swift:167-168 and :673-674, `historyPanel` (PaletteSession+History.swift:379) and `compareModel` (:837).
- What happens: the cache is keyed on `lastSeq` and the record count. Each save replaces `session.history` (PaletteSession+Document.swift:219), so the next toolbar or menu read misses. `states(naming:)` then replays every record from its snapshot with `Operations.apply` and `TokenSystem.rebuild`, and keeps one full `HistoryState` per record.
- Measured (release, `SpeedAuditHistoryTests`, 8 tones, slowest of 3):

  | Records | Replay | Cache, encoded |
  |---|---|---|
  | 500 | 120 ms | 8.3 MB |
  | 2,000 | 452 ms | 33 MB |
  | 5,000 | 1,114 ms | 83 MB |

  One state encodes to 17,407 bytes. History is capped at 5,000 to 5,500 records (HistoryStore.swift:27-31), so a long-lived palette reaches the worst row. In the Debug app it is slower.
- Why it matters: about 500 ms after every edit, the app hitches for up to a second, and it keeps tens of MB per open palette.
- Fix: make the cache incremental. On a new record, extend the previous states from their parent instead of replaying. Better still, stop materializing every state. The toolbar and menus need only the cursor’s state and its parent’s: `state(at:)` from the nearest snapshot is at most 49 steps (under 50 ms in `HistoryPerformanceTests.stateWorstCase`, and far less in practice). Keep a small LRU of states for the History panel and Compare.
- Fixed in `cfbd7b9`:
  - `HistoryStates` (KoppsaStore) keeps a checkpoint every 64 changes from a snapshot and the 32 states used last, evicting the oldest. Checkpoints are built when the history loads and are never written. A save appends its records, and each new state is its parent’s with one change applied. Nothing is replayed in full.
  - The session works out states, the facts the panel, undo names, branches and Compare show, the History panel’s rows and the branch list off the main actor. This happens before a new history reaches the main actor. A state the cache doesn’t hold is replayed off the main actor, and the palette and panel keep showing what they showed until it is ready.
  - The rows replay palettes and roles only, which never depend on the tokens.
  - The file format is unchanged. The old full replay is kept as the test reference (`HistoryReferenceReplay.swift`).
  - Tests:
    - For 200 seeded random histories (adds, removes, reorders, tone edits, shifts, restores, branches, snapshots), every state equals the old replay: cold, through the recent states, along a visit, and after the history grew save by save.
    - Edge cases: an empty history, one record, 64 and 65 records, a restore to record 0, undo across checkpoints and a fold (`HistoryStatesTests`).
    - The 200 histories made the KoppsaStore suite take about 80 s: in a debug build, colour conversion on several threads spends its time on shared reference counts. Since batch 2 the default run checks 50 histories and all 200 run when `KOPPSA_SPEED` is set; the suite takes 38 s.
- After (release, `HistoryStatesBenchmarkTests`, 8 tones, best of 5):

  | Records | After a save, before | After a save, now | Of which the main actor | Load | Cold rebuild, worst | Cache, encoded |
  |---|---|---|---|---|---|---|
  | 500 | 120 to 125 ms | 0.25 ms | 0.0005 ms | 0.08 ms | 12.5 ms (49 changes) | 0.55 MB (was 8.3) |
  | 2,000 | 452 to 463 ms | 0.22 ms | 0.0004 ms | 0.33 ms | 12.3 ms (49 changes) | 0.54 MB (was 33) |
  | 5,000 | 1,092 to 1,114 ms | 0.22 ms | 0.0005 ms | 0.80 ms | 12.7 ms (49 changes) | 0.53 MB (was 83) |

  - **No stored snapshots, 5,000 changes** (the checkpoints’ worst case, such as an old file or one long branch): the load builds 78 checkpoints in 1,078 ms, off the main actor. A save takes 0.22 ms, the worst cold rebuild is 15.3 ms (63 changes) and the cache is 1.81 MB.
  - **The Debug app, 5,000 records and History open** (`SpeedHistoryTests`): the first reads after a save take 0.02 ms for the undo name, 1.47 ms for the History panel and 0.03 ms for the branch list (medians). Opening the palette takes 408 ms. The first History open takes 858 ms, all of it off the main actor.


### S2. 8K export and Set as desktop encode and write on the main thread
- Severity: Major. Area: Wallpapers, main thread.
- Where: App/Wallpapers/WallpaperOutputService.swift:80 (`@MainActor`); `WallpaperImageFile.data(cg, …)` at :198 (export) and :324 (desktop); `data.write` at :222 and :332.
- Measured (`SpeedInteractionTests.eightKRenderAndEncode`, 7680 × 4320, Debug app host):

  | Form | PNG | HEIC | JPEG |
  |---|---|---|---|
  | linear | 1,479 ms, 25.8 MB | 252 ms | 72 ms |
  | mesh | 1,533 ms, 25.7 MB | 134 ms | 71 ms |
  | flow | 1,552 ms, 23.1 MB | 232 ms | 83 ms |

- What happens: the busy indicator (WallpapersModel+Output.swift:66, shown after 300 ms) cannot draw while the main thread encodes. Set as desktop encodes once per display, so with three displays a PNG freezes the app for about 4.5 s.
- Fix: encode and write in `Task.detached(priority: .userInitiated)` and hop back only for state. Keep the per-window `running` guard, and add one app-wide guard (see S9).
- Fixed in `01d2f40`:
  - Render, encode (PNG, HEIC, JPEG) and write run off the main actor (`WallpaperImageJob` in KoppsaStore); the main actor starts the job and gets back the files or the error. The busy state is the one the app already had.
  - Set as desktop renders one image per distinct display size and uses it for every display of that size. A Set as desktop started while one runs cancels it and only the latest is set; the cancelled one shows nothing and leaves no files. An export is never cancelled.
  - At most two 8K jobs run at once, app-wide (`WallpaperJobGate`), in place of one export app-wide.
  - Errors are as before: no folder, folder refused, too large and encode failures show the same toasts.
- After (`SpeedWallpaperMainActorTests`, Debug app, a heartbeat on the main actor):
  - 8K PNG export: the main actor is held at most 6.3 ms (before: the encode alone held it 1,470 ms). The export takes 1,630 ms in all, the encode now off the main actor.
  - Set as desktop on three displays (8K, 6K, 5K): held at most 3.0 ms (before: about 4.5 s with three PNGs). 3,185 ms in all.
  - Tests: `WallpaperOffMainTests` (three quick Set as desktops set only the latest; displays of one size share one image; Set as desktop never cancels an export), with a fake desktop and fake displays.

### S3. Your library’s lightness sort takes a second at 2,000 palettes
- Severity: Major. Area: library and lists, main thread.
- Where: App/YourLibrary/YourLibraryModel.swift:422-427 (`.lightness` comparator calls `meanL`, which parses every hex of both palettes), reached from `recompute()` (:332) on the main actor.
- Measured (`SpeedInteractionTests.yourLibraryAtTwoThousand`, 2,000 palettes of 5 to 8 tones): `setSort(.lightness)` 1,104 to 1,142 ms. For comparison, `setSort(.recent)` takes 2.1 ms.
- What happens: about 2 × n log n × tones hex parses, about 260,000 at 2,000 palettes. The same sort runs again on every `recompute`: each search keystroke, each reload and each store change while lightness is the sort.
- Fix: compute `meanL` (and the parsed Lab tones, see S5) once per summary in `reload()`, then sort on the stored key.
- Fixed in `0635b85`:
  - `SummaryIndex` (KoppsaStore) works out each palette’s keys once: mean lightness, Lab tones and search words. It keeps them by summary (ID, modification date and contents), so an edit works out only that palette’s keys again.
  - The name and lightness orders are sorted when the listing changes, off the main actor in `reload()`, and the grid shows the last listing until they are ready. Choosing a sort picks a list.
  - The orders are identical to before, ties included: name ties break by ID and lightness ties by the store’s order, as before. Both were already deterministic, so no tie rule changed. The old code is kept as the test reference (`SummaryReference` in `SummaryIndexTests`).
- After:
  - **Release, `SummaryIndexBenchmarkTests`, 2,000 palettes, best of 5:**
    - The lightness sort took 183 ms with the old code; picking the order now takes under 0.001 ms. The name sort took 16.7 ms and also takes under 0.001 ms now.
    - Keys and orders for the first listing take 27.5 ms, and 18.3 ms after one edit, both off the main actor.
  - **Debug app, `yourLibraryAtTwoThousand`, the main actor including the sections:** `setSort(.lightness)` went from 1,104 to 1,142 ms to 2.3 to 2.5 ms.

### S4. Every store change and sidebar move rescans the whole store several times per window
- Severity: Major. Area: library and lists, persistence.
- Where: ShellView.swift:399 (`.onChange(of: services.storeRevision) { Task { await reload() } }`) and :392-395 (`session.destination`), `reload()` at :477-489. It calls:
  - `sidebar.reload` (`list()` and `trash()`)
  - `RecentPalette.newest` (`list()`, SidebarModel.swift:38)
  - `CommandPaletteLists.yourPalettes` (`list()`, ShellView.swift:581)
  - `yourLibrary.reload()` (`list()`, `collections()`, `trash()`, then one sequential `store.load` per deleted wallpaper, then trash thumbnails rendered before `loaded`)
  - `start.reload` (`list()`)
  - `reloadWallpapers` (three wallpaper directory decodes)
- What `list()` does: PaletteStore.swift:294 has no cache and decodes every palette.json in full (`SummaryProbe` decodes the whole palette). `static var decoder`/`encoder` (PaletteStore.swift:42-60) build a new JSONDecoder for every file.
- Measured (2,000 palettes):
  - `PaletteStore.list()` 90 ms cold, 86 to 94 ms warm.
  - `YourLibraryModel.reload()` 88 to 101 ms, and 164 to 170 ms with 500 palettes in the trash.
  - `trash()` with 500 entries: 107 ms.
- What happens: about six list passes, so about 0.5 s of store-actor time per change per window. With two windows open, both do it. The work is off the main thread, but every save and load waits behind it on the store actor. Moving to Your library or Recently deleted shows stale cards until it finishes. `onChange(of: session.destination)` repeats it on every sidebar move.
- Fix:
  - Have the store keep a summary cache keyed by folder modification date, and make `list()` return it.
  - Run one `list()` per change and pass it to all six consumers.
  - Coalesce `storeRevision` reloads (latest wins, one in flight).
  - Make the decoder a `static let`.
  - Read trash summaries in parallel, as `list()` does.
- Fixed in `c56f6ef`:
  - `PaletteStore` keeps an index of the Palettes and Trash folders in memory, built once at launch off its actor. `list()` and `trash()` read it, so every reader in every window shares one index. `Collections.json` is read again only when its stamp changes. The decoder is a `static let`.
  - The store’s own writes update the index directly: a save or a new palette takes its summary from the bytes it wrote; a delete, restore or emptied trash reads only the folders it moved. The listing is patched in place, not sorted again.
  - Changes made outside the app arrive through an FSEvents watch on the store’s folder, with file-level events. Events within 250 ms are taken together and only the named folders are read again, off the actor. A full rescan runs only when the system can’t narrow an event (dropped events, a moved root) and never twice at once. The windows then reload as for the app’s own changes.
  - Each name carries a generation, so a save made during a refresh stands and the refresh merges around it.
  - The reloads per change are not coalesced: after a change they cost 0.09 ms of store work.
- After (release, `FolderIndexBenchmarkTests`, 2,000 palettes, 500 of them deleted, best of 5):
  - Before, a window’s reload read the folders seven times: 253 to 262 ms of store work, one listing 45 ms.
  - Now the index is built once in 110 to 117 ms off the actor, and a reload’s reads after a change take 0.09 ms.
  - A save takes 0.8 ms, and 0.84 to 0.95 ms while a forced full refresh (70 ms) is reading the folders. It finishes while the refresh is still running.
- Debug app (`yourLibraryAtTwoThousand`): a warm `list()` went from 86 to 94 ms to 0.01 ms, Your library’s `reload()` from 88 to 101 ms to about 20 ms (now mostly its sort keys, off the main actor), and `trash()` at 500 entries from 43 ms to 0.2 ms.
- Tests:
  - `FolderIndexTests`: in 300 seeded sequences of store operations and changes on disk, the index always equals a fresh full scan, with one full scan per sequence. The watcher picks up a palette added, edited and removed by another store; a burst of 100 writes causes at most one full rescan.
  - `StoreScanCountTests` (app): a sidebar move and a second window read no folders, and store writes cause no full scan.

## Minor

### S5. Your library search runs on the main thread on every keystroke
- Severity: Minor. Area: library and lists, main thread.
- Where: YourLibraryView.swift:81-84 (`Task { await model.setQuery(text) }` per change, no debounce), YourLibraryModel.swift:332 (`recompute`), :437-466 (`ranked`), :474-499 (`makeSections`); YourLibraryView.swift:165 (`layoutKey` builds a `[[UUID]]` of every card per body).
- What happens:
  - A word search re-folds and re-tokenizes every name and tag.
  - A colour search or Find similar re-parses every hex.
  - `makeSections` rebuilds every card, with a date-formatted subline.
- Measured (2,000 palettes, per call):
  - `setQuery("autumn")` 11 to 13 ms
  - `setQuery("#2048bd")` 30 to 32 ms
  - `findSimilar` 56 ms
  - `setQuery("")` 2.2 ms
  - With the lightness sort on, add S3's 1.1 s to every keystroke.
- Fix: precompute folded words and Lab tones per summary in `reload()` (as LibraryCatalog does), debounce about 150 ms with a cancellable task, and build the cards once per reload.
- Fixed in `0635b85`:
  - A search ranks only the palettes it matches, from the stored keys. As before, results are ranked by relevance with ties in the store’s order, so the sort doesn’t apply while searching and nothing is sorted per keystroke.
  - In `SummaryIndexTests`, every sort option with 30 searches over 2,000 invented palettes, and Find similar, gives exactly the old results. The searches include empty, blank, one letter, no match and a match for every palette.
- After:
  - **Release, best of 5:** a word search went from 5.0 to 5.1 ms to 0.07 to 0.15 ms, a colour search from 4.7 ms to 0.11 ms, and Find similar from 7.0 ms to 1.3 ms.
  - **Debug app, main actor:** `setQuery("autumn")` went from 11 to 13 ms to 1.6 ms, `setQuery("#2048bd")` from 30 to 32 ms to 2.1 to 2.4 ms, and `findSimilar` from 56 ms to 25 ms.
- Not done:
  - The debounce, because a keystroke now costs about 2 ms on the main actor in Debug.
  - Building the cards once per reload, because `makeSections` is about 2 ms at 2,000 cards.

### S6. Recently deleted builds every card and scans the trash sequentially
- Severity: Minor. Area: library and lists.
- Where:
  - MainArea.swift:67 gives `.recentlyDeleted` the `.fitOrScroll` mode. `FitOrScrollLayout.sizeThatFits` (ShellLayout.swift:107-132) measures at `height: nil`, so the `LazyVGrid` (YourLibraryView.swift:676) builds every card, and each wallpaper card starts a thumbnail render.
  - `model.trash` is computed (maps and sorts every entry) and read three times per body (YourLibraryView.swift:665, 678, 715).
  - `PaletteStore.trash()` (PaletteStore.swift:402) reads summaries one by one.
- Measured: `trash()` 107 ms at 500 entries. Card building was read, not measured.
- Fix: use `.scroll` as Your library does, store `trash` in `reload()`, and read trash summaries with `concurrentPerform`.
- Fixed in part in `0635b85`:
  - `trash` is stored and rebuilt when the trash changes, not sorted on every read.
  - `PaletteStore.trash()` reads summaries with `concurrentPerform`: 107 ms went to 43 ms at 500 entries (Debug app harness).
- Still open: `.scroll` for Recently deleted. `FitOrScroll` gives fitting content the viewport’s height and `.scroll` doesn’t, so the page’s layout would change when it fits. That needs an on-screen check.

### S7. The History panel is built three times per window body pass
- Severity: Minor. Area: SwiftUI invalidation, main thread.
- Where:
  - PaletteSession+History.swift:379-406 (`var historyPanel`, computed): it filters all records by `isDateInToday`, walks the path, runs `describe` and formats a time per row, and runs `after.palette.displayed` per entry (:397).
  - ShellView.swift reads it at :45 (inside `inspectorKind`, which is called at :162 and :165) and at :113.
  - HistoryViews.swift:49-50 puts every row in a `VStack` inside `FitOrScroll`, so every row and its swatch strip is built and measured.
- What happens: O(records) work three times on each edit while History is open, plus S1's replay behind it. Read, not measured.
- Fix: cache `HistoryPanelModel` on `(log.lastSeq, cursorID, historyFilter, historyPreviewID)`, have `inspectorKind` test `historyOpen`, and use a `LazyVStack` in a plain `ScrollView`.
- Fixed in `cfbd7b9` (the model): the line is put in words off the main actor, once per history, and shown until the next one is ready. The main actor applies the filter and the now and previewed marks once per change; later reads in the same pass reuse them. The today count moved off the main actor too. After a save at 5,000 records the panel’s first read is 1.47 ms (Debug app), and later reads are a lookup.
- Still open: `HistoryViews` still builds every row in a `VStack` inside `FitOrScroll`. A `LazyVStack` changes how `FitOrScroll` measures the panel, and that can only be checked on screen, so it moves to batch 5.


### S8. The Export screen re-runs the exporters twice per render
- Severity: Minor. Area: main thread, SwiftUI.
- Where:
  - PaletteSession+Export.swift:184 (`exportScreen`, computed) runs `exportError` (:171, all four formats), then the shown format (:189), then up to two more for the tabs (:201). `exportContext` (:152) builds a new `DateFormatter` per exporter call.
  - It is read at ExportView.swift:13 and ShellView.swift:145, and `updateExport` (:288) runs `exportError` again.
  - `CodeSyntax.joined` (ExportView.swift:231) concatenates the whole file as `Text + Text` per line.
- Measured: `session.exportScreen` 13.7 ms median, 18 ms p90 (12 tones). So about 27 ms per toggle, segment or tab click, before layout of the code text.
- Fix: memoize on `(shownTokens, exportState)`, use one static `DateFormatter`, and build the code view from one `AttributedString`.

### S9. One 8K render holds about 530 MB at its peak
- Severity: Minor. Area: Wallpapers, memory.
- Where: Packages/KoppsaWallpaper/Sources/KoppsaWallpaper/Render/WallpaperRenderer.swift:270-271 (`work` rgba16Float, 8 bytes per pixel; `output` rgba8Unorm), :215-221 (`Job.image()` allocates a zero-filled `Data(count:)` of 133 MB and copies into it), :341 (blur temp).
- Measured (`eightKRenderAndEncode`): resident memory rose from 153 MB to 400, 589 and 631 MB over three no-blur 8K renders (linear, mesh, flow).
- Arithmetic: 265 MB (work) + 133 MB (output) + 133 MB (CPU copy). The 133 MB copy stays alive until the encode ends.
- What happens:
  - Two windows can export at once (`running` is per window, WallpapersModel+Output.swift:57).
  - The half-size retry in `largestThatRenders` (WallpaperOutputService.swift:273) rarely fires on Apple silicon, because `makeTexture` seldom returns nil.
- Fix: wrap a shared `MTLBuffer` in a `CGDataProvider` without the copy (or at least skip the zero-fill), release `work` before the copy, and allow one export app-wide.
- Checked, no issue: the GPU render itself is fast. Release, per form at 7680 × 4320: 33 to 38 ms with blur, 53 to 83 ms without (`RendererPerformanceTests`). The 123 to 150 ms in the app harness includes the CPU copy.
- Fixed in `01d2f40`, the Mesh peak still over the target:
  - The output is a linear texture over a shared `MTLBuffer`, and the image reads that buffer through a `CGDataProvider`: no 133 MB copy. When the image goes the buffer is emptied at once (`setPurgeableState(.empty)`), so its memory does not wait for Metal.
  - At full size (no blur) the working texture shares that buffer: the output’s rows start in a margin before the working rows, and the finish pass runs in bands, each writing only over working rows no later band reads. One 8K render needs 269 MB in place of 253 MB plus 127 MB.
  - Each job’s encode runs in an autorelease pool; no 8K bitmap is cached.
  - The pixels are unchanged: `WallpaperImageJobTests` decodes the new path’s 8K PNG for every form and finds it identical to the old path’s (kept as `renderCopying`), file bytes included; HEIC, JPEG and Display P3 too.
- After (`WallpaperImageJobBenchmarkTests`, release, KOPPSA_SPEED, five 8K PNG renders in a row: linear, mesh, flow, linear, mesh):

  | | Peak above baseline | After the jobs |
  |---|---|---|
  | Before (old path) | +858 MB (one render: +579) | +288 MB |
  | After | +468 MB (linear +282 to +296, flow +271, mesh +387 and +468) | −11 MB |

  - The target of 350 MB above the baseline is met by Linear and Flow, not by Mesh: its render pass needs about 100 to 180 MB more on the GPU at 8K. Drawing it in strips changed its pixels, so it stays one pass.
  - Resident memory after the jobs is back to the baseline (target: within 50 MB).
  - Accepted as partly met (batch 8): Mesh peaks at +468 MB at 8K, over the 350 MB target, and memory returns to the baseline after the jobs. Strip rendering was tried and rejected because it changed Mesh’s pixels.

### S10. Wallpaper thumbnails render from body, keyed by exact pixel size
- Severity: Minor. Area: Wallpapers, SwiftUI.
- Where: App/Wallpapers/WallpaperRendering.swift:106-213 (`WallpaperThumbnails`); :196 (`WallpaperThumbnail.body` calls `image(key)`, which starts a render); capacity 240 images, FIFO (:109, :160-173).
- What happens:
  - The key holds the exact pixel size, so a live window resize gives every card a new key at every width step: one render per card per step, which also evicts good entries.
  - `images` is one observable dictionary, so each insert invalidates every visible thumbnail.
  - The key hashes the full recipe (Flow pushes can be hundreds of points) and palette on every body pass.
  - Bounded by count, not bytes: about 150 to 300 MB at the cap with large cards.
- Read, not measured (it needs a live window).
- Fix:
  - Quantize sizes to buckets (or render once at the largest size and downsample).
  - Start renders in `.task(id:)`, not in body.
  - Cap by bytes with LRU.
  - Keep a precomputed content hash in the key.

### S11. The wallpaper editor does document work on the main thread on every drag tick
- Severity: Minor. Area: Wallpapers, main thread, persistence.
- Where:
  - WallpaperEditorModel.swift:205-213 (`live()` → `validated()`, a full recipe `!=`, `noteChange()`); :455-475 (`wallpaperDocument` builds `ToneTable` twice and yields to the autosaver each tick); :434 (strip recipe cache wiped past 64 entries).
  - WallpaperStripThumbnails.swift:181 (each of 11 strip views calls `editor.stripRecipe(form)` in body, keyed on the full recipe, so every tick misses).
  - :478 (`flush()` spins on `Task.yield()`).
- What happens: per tick, two tone tables, a document copy, an autosave hop and eleven strip recipe derivations. The autosave cap (5 s) writes the whole document in the middle of a long drag. The preview render itself is coalesced (latest wins), so that part is fine. Read, not measured.
- Fix: note the change at drag end (preview only while dragging, as palettes do), key strip recipes on the parts each form uses, and replace the yield loop with an awaited flush.

### S12. Wallpapers home does quadratic work while scrolling
- Severity: Minor. Area: Wallpapers, lists.
- Where:
  - WallpapersModel.swift:424-430 (`cardAppeared`) calls `cardKeys(entries, through:)` (:405), which builds keys for every entry from 0 to `through`, each hashing recipe and palette. Over a scroll of n cards that is about n²/2 key builds.
  - WallpapersHomeView.swift:162: `onGeometryChange` writes an `@State` dictionary for every card on every scroll frame. Line 54 already moved the same kind of data into the unobserved `CardFrames`.
- Read, not measured.
- Fix: build keys only for the next two rows, and keep the frames out of observed state as line 54 does.

### S13. The window recomputes the inspector models three times per drag tick
- Severity: Minor. Area: SwiftUI invalidation.
- Where: ShellView.swift:43-49 (`inspectorKind(session)` evaluates `toneInspector`), called at :162 and :165, then :151-153 evaluates `toneInspector` or `paletteInspector` again. Both read `session.palette`, which follows `previewPalette`, so every drag tick re-runs them. The tone inspector’s names re-run `autoToneNames` for every tone (PaletteSession+Tone.swift:216). `paletteInspector` adds an N × N WCAG grid (:315-321).
- Measured (12 tones): `toneInspector` 0.97 ms and `paletteInspector` 1.36 ms per evaluation, so about 3 to 4 ms per tick for the window shell alone.
- Fix: compute the kind once, cache the inspector model on `(palette, selection, hexCase)`, and move the inspector into a child view that reads only what it shows.

### S14. The menu bar rebuilds on every drag tick
- Severity: Minor. Area: SwiftUI invalidation.
- Where: App/Commands/KoppsaMenus.swift:221-222: `.shuffleUnlocked` reads `session.palette`, so it follows `previewPalette`. That undoes the `ToneMenuState` work. Every rebuild evaluates `isEnabled` and `reason` for every item (:719-758). `.whatsMissing` (:232) calls `canShowWhatsMissing` about three times per rebuild. That call is cheap (0.05 ms); the rebuild as a whole is the cost.
- Read, not measured.
- Fix: read `document?.palette` (locks do not change during a drag), or add `hasUnlocked` to `ToneMenuState`.

### S15. The Chroma ruler is destroyed and rebuilt on every tick
- Severity: Minor. Area: SwiftUI identity.
- Where: ToneSelectedViews.swift:308 `.id("\(id)-\(maxC)")` and SystemizeInspectorView.swift:347 `.id("\(ref.rampID)-\(ref.step)-\(maxC)")`. `maxC` depends on lightness and hue, so during a lightness, hue, dial or map drag the ruler gets a new identity every tick. It loses its state and its measured width.
- Read, not measured.
- Fix: key the id on the tone or step only, and pass `maxC` in as the range.

### S16. Systemize recomputes failures per row and runs enforcement per option
- Severity: Minor. Area: SwiftUI, main thread.
- Where:
  - SystemizeView.swift:17-56 evaluates per render:
    - `systemize`
    - `failureBanner` twice
    - `failurePreviews` twice. With a pinned failure, each call runs `applySuggestion`, which is two full `enforce()` runs (PaletteSession+Failures.swift:339).
    - `systemizeMatrix(.light)`
    - the notices
  - `systemizeShown` is called per ramp, per step and per token row (:137, :174, :256). With no selection, each call recomputes `systemizeFailures` for both modes.
  - SystemizeInspectorView.swift:34 (`failureInspector`) runs `applySuggestion` per option (PaletteSession+Failures.swift:295).
  - Each Systemize ruler tick (`previewOverride`, PaletteSession+Systemize.swift:549) triggers all of it.
- Measured (12 tones), per call:

  | Call | Time |
  |---|---|
  | `setOverride` (one ruler tick) | 0.81 ms |
  | `systemizeMatrix(.light)` | 0.58 ms |
  | `systemize` | 0.23 ms |
  | `TokenSystem.matrix` | 0.32 ms |

  The per-render total was not measured, because it needs the view. By count, it is about 100 `systemizeShown` calls plus up to four enforcements per render.
- Fix: build one `SystemizeSnapshot` per `shownTokens` revision, compute `systemizeShown` once and pass it down, and cache `failurePreviews` and `failureInspector` on `(system, selection)`.

### S17. The 120 ms photo-extraction test measures machine load, not the code
- Severity: Minor. Area: tests.
- Where: AppTests/ImageDoorTests.swift:291-303 (`extractionIsUnder120Milliseconds`): it asserts the slowest of three wall-clock runs of `ExtractionService.extract` in the Debug app test host.
- Measured (`SpeedExtractionTests`, fuji.jpg 1800 × 1125, Debug app host):
  - Stages:
    - decode to a 320 × 200 Lab image: 38.8 ms (CPU 36.8)
    - clustering: 28.2 ms
    - select 5 tones: 0.25 ms
  - The whole service, cold:
    - alone: median 70 ms, max 78 ms
    - with all 12 cores busy (one spinning thread per core, as the parallel full suite does): median 95 ms, max 149 ms
  - Clustering under load: wall 36 to 56 ms, CPU 29 to 46 ms. So the thread is descheduled, and also runs slower on contended caches or efficiency cores.
  - The full-suite run that passed logged 67 to 69 ms. It failed again in this pass’s closing full run (1,008 tests, 111 suites in parallel), at 94, 153 and 163 ms. No app code had changed; only test-target helpers had been added, and they are off without `KOPPSA_SPEED`.
  - Release (KoppsaEngine benchmarks): decode 22.8 ms, clustering 30 ms, the whole pipeline 52 ms.
- Cause: the work is about 70 ms, a margin of only 1.7× under the 120 ms limit. Swift Testing runs suites in parallel, so in the full suite this test shares the cores with everything else, and wall time can double. The limit is not wrong for the algorithm (release is 52 ms); it is wrong for this environment. The test also duplicates the release engine benchmarks (`fujiDecodeAndClustering`, the C2d pipeline test), which already guard the algorithm.
- Fix:
  1. Remove the wall-clock assertion from the app suite. Keep the extraction behaviour tests there.
  2. Guard speed in the release package target, run serially: `swift test -c release --no-parallel --filter Performance` (already the documented command). Assert on the best of N runs or on thread CPU time (`CLOCK_THREAD_CPUTIME_ID`), not the worst wall time. Record the baseline (52 ms) in the test, so a regression of more than 1.5× fails while load does not.
  3. Optional algorithm gain: decode stage one straight to the 320 px clustering size, and make the 1280 px display thumbnail lazily. Decode is the larger half (39 ms Debug, 23 ms release).
- Fixed in `57ed180`:
  - The app suite no longer checks wall-clock time. `extractionGivesFiveTonesTheSameEachTime` (ImageDoorTests) keeps what the old test checked besides the time: fuji.jpg reads, decodes, clusters and gives 5 tones, the same each time from a fresh service.
  - `ExtractionBenchmarkTests` (KoppsaEngine, release, serial, KOPPSA_SPEED) times what the service does for fuji.jpg: read, decode (the Lab image and the thumbnail), cluster and select 5 tones. It fails above 80 ms on the best of 7 runs (baseline 52 ms). Measured: best 50.5 ms; the 7 runs ranged from 50.5 to 76.3 ms.
  - The algorithm and the decode size are unchanged; the optional gain (point 3) is not done.

### S18. Your library’s delete dialogs have no focus trap
- Severity: Minor. Area: accessibility, carried over from pass 2.
- Where: `YourLibraryDeleteDialogView` (App/YourLibrary/YourLibraryView.swift:499-551, shown from ShellView.swift:322-326) and Recently deleted’s `YourLibraryTrashConfirmView` (:758-797, shown at ShellView.swift:327-330).
- What happens:
  - Neither applies `.kDialogFocus()`, so focus stays on the grid behind the scrim (`gridFocused`, YourLibraryView.swift:46, :70).
  - Tab moves to the search field and the cards behind; the page’s key handler only returns `.ignored` while the dialog is up (:106-108).
  - Because focus is outside the dialog, its `.onExitCommand` (:550, :796) never fires. Esc works only through Cancel’s `.keyboardShortcut(.cancelAction)`.
  - Dialogs that do trap focus: `ExportFlowDialog` (ExportDialogs.swift:20), `WallpaperFolderErrorDialog` (:333), `CuratorNoticeDialog` (CuratorView.swift:527).
- Fix: add `.kDialogFocus()` to the outer `ZStack` of both views. Also: `KDialogFocus` (KInteraction.swift:451-467) swallows Tab but not Shift-Tab, which arrives as `"\u{19}"` (Shortcuts.swift:117). Handle both, and cycle between Cancel and Delete with a `@FocusState`.
- Fixed in `57ed180`:
  - The shared trap, `KDialogFocus`, takes Shift-Tab (`"\u{19}"`) as well as Tab, so neither leaves a trapped dialog. A dialog that names its controls (`kDialogFocus(cycling:focus:)`) has Tab and Shift-Tab move through them, wrapping at both ends (`KDialogKeys.next`). There is still one trap in the app.
  - The delete dialog and Recently deleted’s confirm use it, cycling Cancel and Delete. The dialog holds the keys as it appears, as the other trapped dialogs do, with no button focused; Tab goes to Cancel first, Shift-Tab to Delete. Esc reaches `.onExitCommand` and cancels; Return is as before (the delete dialog’s default only when Recently deleted can bring the palette back). The grid takes the keys back when the dialog goes.
  - The other dialogs on the trap keep their behaviour, apart from Shift-Tab: Export’s two dialogs, Wallpapers’ folder error, the Curator notice, and Systemize’s failure dialog (`takesFocus: false`).
  - Tests: `DialogFocusTrapTests` (logic and source, no windows). Tab and Shift-Tab wrap in both library dialogs, 200 mixed presses never leave their controls, Export’s dialog keeps both keys inside, there is one trap, and both dialogs pair the trap with Esc to cancel.

### S19. The renderer compiles Metal while holding an unfair lock
- Severity: Minor. Area: launch, threads.
- Where: WallpaperRenderer.swift:46-55 (`shared()` builds the renderer inside `OSAllocatedUnfairLock.withLock`): a runtime `makeLibrary(source:)` compile, 13 compute pipelines and 1 render pipeline (:80-118).
- Measured: setup 523 ms cold (release, `RendererPerformanceTests`). In the app host the warm-up had already built it: 14 ms on the first call in the test.
- What happens: any caller during the compile blocks a cooperative thread on an unfair lock. For example, the trash thumbnails in `YourLibraryModel.reload`, through `WallpaperRender.image` (WallpaperRendering.swift:89-93).
- Fix: build once behind an async gate (a `Task` the callers await), not inside the lock. Precompile the Metal library at build time (a `.metallib`), so there is no runtime source compile.
- Fixed in part in `01d2f40`: `WallpaperRenderer.ready()` builds the renderer once behind an async gate, a detached `Task` the callers await, and the lock only guards the cache. No caller blocks a thread during the compile. The `.metallib` is not done: the package builds with the SwiftPM command line, and the Display P3 variant is chosen at run time.
  - Also fixed: the warm-up drew each form at 8 × 8, which is below the smallest size a render takes, so it threw and drew nothing. It now draws at 16 × 16.

### S20. Nothing pauses when the window is hidden, and the GPU warm-up runs at every launch
- Severity: Minor. Area: energy.
- Where:
  - There is no `occlusionState`, `didResignActive` or `didMiniaturize` handling anywhere except the popover dismiss.
  - KoppsaApp.swift:100 → WallpaperWarmUp.swift:21-41 runs at every launch, even if Wallpapers is never opened: the Metal compile (S19), all pipelines, and one 8 × 8 render per form.
- What happens: work keeps running with the window hidden or minimized:
  - wallpaper preview and strip renders, and thumbnail prepares, as they are requested
  - autosave
  - the 30 s "Saved …" `TimelineView` (ToneSelectedViews.swift:440)
  The warm-up costs about 0.5 s of CPU and a resident Metal device on every launch. Read, not measured, except the 523 ms setup.
- Fix: start the warm-up when the Wallpapers destination is first shown, or when the app goes idle after launch. Skip preview and strip renders while the window is occluded.

### S21. Library search runs per keystroke with no cancel, and the filter menus rescan from body
- Severity: Minor. Area: library and lists.
- Where:
  - LibraryView.swift:66-69 (`Task { await model.setQuery(text) }` per keystroke). `refresh()` (LibraryModel.swift:446) drops stale results but does not cancel them.
  - `options(for:)` (LibraryModel.swift:302-309) scans the catalog once per choice, and is called from body at LibraryView.swift:63, :113, :426 and :460.
  - The no-results path `nearestItems()` (LibraryModel.swift:479) ranks every palette on the main actor and recomputes `distanceLabs` per palette (:497).
- Measured (release, 2,000 synthetic entries, `SpeedAuditLibraryTests`), slowest of 5:

  | Operation | Time |
  |---|---|
  | catalog build | 11.9 ms |
  | words "calm autumn" | 1.3 ms |
  | colour #B4532A | 0.17 ms |
  | the first keystroke, "c" | 34.5 ms |

  The bundled library has 11 palettes today, so this matters only as it grows.
- Fix: debounce about 150 ms with a cancellable task, compute option counts once per filter change, and run `nearestItems` off the main actor with precomputed Lab tones.
- Fixed in part in `57ed180` (the first keystroke):
  - The 34.5 ms was the first word parse loading the English lemma model and the word embedding; later parses take about 0.5 ms. `LibraryCatalog.prepareSearch()` loads both on a background thread once the library catalog is ready at launch (`AppServices.load`). Neither depends on the vocabulary or on any palette, so there is nothing to keep in step with the store’s index.
  - After: the first keystroke, "c", takes 3.2 ms at 2,000 palettes, both of `refresh`’s searches awaited whole from the main actor (`SpeedAuditLibraryTests.aFirstKeystrokeAfterLaunch`, release, KOPPSA_SPEED; target under 8 ms). Before: 34.5 ms.
  - Results and ranking are unchanged: `SearchEquivalenceTests` checks 30 searches (words, modifiers, colours, no-result words) against the rankings taken before the change, each as the count, a digest of every id in order, and the first three ids.
  - Not done: the debounce and cancel, the option counts from body, and `nearestItems` off the main actor.

## Polish

### S22. Shuffle on key repeat costs about 8 ms per repeat
- Severity: Polish. Area: main thread.
- Where: IterateView.swift:96 (`onKeyPress(phases: [.down, .repeat])`); `Shuffle.palette` (Packages/KoppsaEngine/Sources/KoppsaEngine/Shuffle.swift:84, 256 candidates); then `TokenSystem.rebuild` in `apply` (PaletteSession+Document.swift:267-297).
- Measured (12 tones): `Shuffle.palette(.keepMood)` 5.5 ms and `TokenSystem.rebuild` 2.5 ms, so about 8 ms per repeat. At key repeat (about 30 a second) that is a quarter of the main thread, plus one history record and one autosave per repeat.
- Fix: coalesce repeats (shuffle on repeat, record once when the key goes up), or rebuild tokens after the repeat stops.

### S23. Launch does small synchronous work that could wait
- Severity: Polish. Area: launch.
- Where:
  - `AppServices.live()` runs in `@State` (KoppsaApp.swift:41):
    - `bundledTopicData()` (AppServices.swift:76, 86-94) decodes three JSON files (62.5 KB)
    - `CuratorService` loads every draft (CuratorService.swift:64) and resolves its bookmark (:96-109) even when curator mode is off
    - `CuratorService` builds a second `ExtractionService` with its own cache (CuratorService.swift:61)
  - `services.load()` awaits `purgeTrash()` (AppServices.swift:97-116) before the library catalog, so the purge sits on the path to the first Library, Topic and Start models.
  - Each `PaletteSession()` makes a throwaway `UserDefaults` suite (AppSettings.swift:128-130), replaced in `onAppear`.
- Measured, on the main thread:
  - `bundledTopicData()` 1.24 ms
  - `SeedDoorModel()` 0.08 ms
  - `PaletteSession()` 0.61 ms wall (0.11 ms CPU)
  - The library.bin load is 24 ms in the `LibraryService` actor (release), off main.
  Launch is not slow today; these are ordering fixes.
- Fix: load topic data in the `LibraryService` actor, gate the curator store on `isOn`, share one `ExtractionService`, run the purge after the catalog, and make the placeholder settings lazy.

### S24. Each save decodes the palette three times and fsyncs
- Severity: Polish. Area: persistence.
- Where: per autosave, all in the `PaletteStore` actor:
  - `appendHistory` loads palette.json in full (HistoryStore.swift:409) and fsyncs (:276-282).
  - `save` decodes it again only to check it reads (PaletteStore.swift:276-278), then encodes the whole document pretty-printed (about 37 KB, :43-51).
  - `handle(.saved)` loads it a third time (PaletteSession+Document.swift:217-219).
  - Export setting changes write per click, outside the debounce (PaletteSession+Export.swift:344-353; ExportStore.swift:54-60).
- What happens: off the main thread and debounced to 500 ms, so not visible. But it adds to the store-actor queue that S4 already fills.
- Fix: skip the readability decode, keep the saved document instead of reloading it, and send export preset writes through the autosaver.
- Fixed in part in `c56f6ef`:
  - `save` reads the file back only when its stamp (inode, size, date) isn't the one the store last read or wrote, so a file changed outside the app is still checked before it is overwritten.
  - The index takes the new summary from the bytes written.
- Still open:
  - `appendHistory` and the session’s `handle(.saved)` still load the document.
  - Export preset writes don’t go through the autosaver: that would delay them, and each now costs well under a millisecond.

### S25. A few undo stacks grow without a cap
- Severity: Polish. Area: memory.
- Where:
  - `exportUndo` (PaletteSession.swift:368, appended at PaletteSession+Export.swift:307) keeps a full `ExportState` (two presets) per step, per palette, for the window’s life.
  - These are unbounded but small (ids and names):
    - `branchUndo` and `branchRedo` (PaletteSession.swift:319)
    - Your library `undoStack` and `redoStack` (YourLibraryModel.swift:162-201)
    - `LibraryModel.heartUndo` (:693)
    - `WallpapersModel.homeUndo` and `homeRedo` (:109-114)
  - The palette history (5,000 to 5,500) and wallpaper history (500 to 550) are capped; the image door keeps 10.
- Fix: cap each at 100 steps, as the image door caps its own.

### S26. Popover panels are built non-deferred and keep their last content
- Severity: Polish. Area: popovers and panels, memory.
- Where: App/Wallpapers/WallpaperPopoverPanel.swift:
  - :16-17: `defer: AppServices.isTesting`, so in the app every panel gets a backing store at once.
  - :141-174: one slot per kind, five kinds per window, kept for the window’s life.
  - :232-250, :130-138: the prewarm builds, lays out and draws once offscreen on the main thread, per kind per window.
  - :217-221: each anchor rebuilds its `AnyView` content on every `updateNSView`, even when closed; Wallpapers home has one anchor per card.
  - :385-406: after close, the slot keeps the last content with the editor, session models and a full `EnvironmentValues` copy (:250).
- What happens: memory held by up to five panels per window, plus their last view trees. Not measured: it needs a window.
- Fix: release the root view on close (set an empty view), build the content closure only when opening, and let panels defer their backing store.

### S27. Small things that grow or are never removed
- Severity: Polish. Area: memory and energy.
- Where:
  - `TopicModel.tipsObserver` (TopicModel.swift:65): a block observer that is never removed. One leaks per window; it captures `[weak self]`.
  - `WallpaperStripThumbnails.memory` (WallpaperStripThumbnails.swift:27): a static dictionary that is never pruned, about 0.5 MB per wallpaper opened (11 × 144 × 84 × 4 bytes).
  - `CardFrames` (WallpapersHomeView.swift:54): never pruned, so it keeps frames of deleted and scrolled-out cards.
  - `MenuBarTidy.install()` (MenuBarTidy.swift:82-89): observes `NSMenu.didAddItemNotification` for every menu, context menus included, for the app’s life. It is coalesced, so cheap.
- Fix: remove the observer in `deinit`, keep an LRU of about 20 wallpapers for the strips, prune frames on reload, and limit the tidy observer to the main menu.

### S28. Equal-value writes on every preview tick
- Severity: Polish. Area: SwiftUI invalidation.
- Where:
  - `preview(_:)` (PaletteSession+Document.swift:322-333) and `apply` set these to nil unconditionally on every tick: `alternativeIndex`, `missingTryIndex`, `splitState`, `historyPreviewID`, `copied` and `exportToast`.
  - `.onGeometryChange { session.roleBarHeight = $0 }` (ApplyView.swift:33) writes into the session on every resize frame, and `ShellRoot`'s toast overlay reads it (ShellView.swift:301, 303).
- What happens: where the observation setter notifies on equal values, every reader of those properties invalidates on every tick. Read, not measured.
- Fix: `if x != nil { x = nil }`, as `syncToneMenu` already does, and keep the role bar height in local state.

### S29. Lists keyed by position where items move
- Severity: Polish. Area: SwiftUI identity.
- Where:
  - TopicView.swift:276: `ForEach(Array(…enumerated()), id: \.offset)` with a `.transition`. New sets reuse offsets, so cards update in place instead of transitioning, and `Proposals.fit` is recomputed per card per render (:279).
  - SystemizeView.swift:448: `ForEach(notices, id: \.self)` over strings, so duplicate notices get duplicate ids.
  - ToneSelectedViews.swift:546-552: the contrast grid uses `\.offset` in both dimensions, so cells shift identity when a tone is added, removed or split.
  - Smaller, same kind: KSwatchStrip.swift:47, MissingSplitViews.swift:73 and :159, TopicView.swift:599, LibraryInspector.swift:40 and :43, ImageInspector.swift:36, YourLibraryInspector.swift:22.
- Fix: key by tone id or proposal id.

### S30. Smaller repeated work in the doors and dialogs
- Severity: Polish. Area: main thread.
- Where:
  - `askDelete` (YourLibraryModel.swift:968) loads the whole history.jsonl only to count changes before the dialog shows. At 5,000 records that delays the dialog. The release benchmark puts loading 5,000 records at up to 150 ms.
  - `ImageDoorModel.cards` (ImageDoorModel.swift:821) recomputes `autoToneNames` on every call, and it is called per pin (ImageDoorView.swift:783, 851). `regionMap` (:743) samples about 160 × 100 pixels × tones on the main thread when tones change under a hovered card.
  - `HarmonyDoorModel.palette` (HarmonyDoorModel.swift:66) is computed and run twice per wheel tick (`resultLabel` :211, `strip` :218).
  - Each is small: `autoToneNames` is 0.06 ms for 12 tones; the Harmony palette is 0.02 ms (release).
- Fix: keep the change count in the palette summary, and compute the image cards and the Harmony palette once per change.
- Fixed in `cfbd7b9` (`askDelete` only): the dialog counts changes and branches with `PaletteStore.historyCounts(for:)`. It uses the history the store already holds, or else reads each line’s kind, ID and parent from its bytes, decoding only a line in another layout. The file format is unchanged. At 5,000 changes it takes 4.6 ms instead of 23.8 ms for `loadHistory` (release, best of 5). `HistoryCountsTests` checks it against the loaded history, branches and a cut-off last line included. The image cards and the Harmony palette are still open.


## Checked, no issue

- **Engine work per drag tick** (12 tones, Debug app host):

  | Call | Time |
  |---|---|
  | `displayed`, neutral dials | 0.02 ms |
  | `displayed`, extreme dials | 0.04 ms |
  | `DialInverse.offset` | 0.12 ms |
  | `dialMove`, the whole session tick | 0.77 ms median, 1.03 ms max |
  | `IterateCard.cards` | 0.46 ms |
  | `autoToneNames` | 0.06 ms |
  | `canShowWhatsMissing` | 0.05 ms |

  The inverse searches are cheap enough. The cost on a tick is in how often the views evaluate their models (S13, S14), not in the engine.
- **Engine benchmarks** (release):

  | Benchmark | Time |
  |---|---|
  | dials, 12 tones | 0.005 ms |
  | Harmony palette | 0.03 ms |
  | Seed proposals | 0.04 ms |
  | alternatives strip | 0.05 ms |
  | What’s missing | 0.05 ms |
  | 12 ramps + neutral | 0.13 ms |
  | shuffle keepMood | 0.7 ms |
  | 1,000 shuffle records | 33 ms |
  | 24 MP decode | 73 ms |
  | 24 MP clustering | 15 ms |

- **Tokens** (release, 8 tones):

  | Operation | Time |
  |---|---|
  | build with enforcement | 0.72 ms |
  | rebuild | 0.30 ms |
  | all exports (35 KB) | 2.5 ms |
  | dial preview step | 0.39 ms |

- **Wallpaper preview renders:** 1.8 to 3.8 ms per form at 1440 × 900 (release), well inside a frame. Renders are coalesced, latest wins, one in flight. Strip renders are debounced (400 ms) at `.utility`. The Flow push-field cache is capped (4 × 512² rg16Float).
- **Library catalog at 2,000:** build 11.9 ms; queries 0.03 to 1.3 ms, apart from S21's first keystroke. library.bin first load 24 ms, inside the `LibraryService` actor. Topic parsing and scoring run in `ProposalService`, on submit only.
- **Launch:** fonts come from `ATSApplicationFontsPath` with no code registration. The update check is async, daily, and skipped under tests. No panel or popover is built at launch. The Seed door model costs 0.08 ms.
- **Persistence:** palette autosave is debounced (500 ms, 5 s cap) and serialized. Dial and track drags preview without saving. Writes are atomic. Encoding is in actors. Saves are flushed before sleep and quit (5 s cap). History is capped (5,000 to 5,500 palette, 500 to 550 wallpaper), and loading 5,000 records takes under 150 ms (release budget).
- **Lists:** Library, Your library and Wallpapers home use `LazyVGrid` in a real `ScrollView`, keyed by stable ids. `PaletteStrip` and `KSwatchStrip` are drawn shapes, not images.
- **Monitors and observers:** every `NSEvent` local monitor is removed. `WindowChrome` observers are removed on window change. Popover observers use `[weak self]`. Session back-references are `weak`, so there is no session and model cycle.
- **Timers:** the Topic `TimelineView` runs only while thinking. The image pin pulse runs only on hover. Toast timers pause and cancel. The update check and trash purge run on `didBecomeActive`, throttled.
- **Caches:** `ColourMapRenderer` and `KWheelRenderer` cache bitmaps by size, scale and scheme. Alternatives are cached per palette and tone. The Seed text field is debounced (400 ms).

## Proposed fix plan

Each batch is small enough for one careful prompt. Major batches come first.

1. **History without the replay** (Major): S1, S7, S30’s `askDelete`. Done in `cfbd7b9`, except S7’s lazy rows, which move to batch 5. Make the state cache incremental (or cursor and parent only, plus a small LRU), build the History panel once per change and lazily, and keep the change count in the summary. Test: a 5,000-record log, one appended record, no full replay; toolbar title unchanged.
2. **Your library at scale** (Major): S3, S5, S6. Done in `0635b85`, except S6’s `.scroll` (needs an on-screen check) and S5’s debounce (not needed). Precompute `meanL`, folded words and Lab tones per summary in `reload()`; debounce search; build cards once; give Recently deleted `.scroll` and stored `trash`. Test with the 2,000-palette harness: lightness sort and colour search under 20 ms.
3. **One store scan per change** (Major): S4, S24. Done in `c56f6ef` (S24 in part). Add a summary cache in `PaletteStore` keyed by modification date, make one `list()` per change shared by the six consumers, coalesce `storeRevision` reloads, use a static decoder, parallelize `trash()`, and drop the redundant save-path decodes. Test: the listing count per change, and `list()` at 2,000 under 10 ms warm.
   - Full app suite rerun with Desktop access (2026-12-11): the 44 suites that read files under ~/Desktop no longer stall. 1,011 tests in 113 suites ran and 1 failed: `Group18Tests.f39` reads `AppServices.load()` and expects the purge right after `loaded = true`, which batch 3’s watcher start split. The watcher now starts after the purge (in batch 4’s code commit), and the suite passes.
4. **Wallpaper output off the main thread** (Major): S2, S9, S19. Done in `01d2f40`, except S19’s `.metallib`; Mesh’s 8K peak stays above 350 MB (see S9). Detach encode and write; allow one export app-wide; remove the 133 MB copy; build the renderer behind an async gate. Test: the main actor is free during an 8K PNG export; peak resident memory per render.
5. **Drag ticks** (Minor): S13, S14, S15, S28, and S7’s lazy rows. Compute the inspector kind and model once per change, have the menus read the document palette, give the Chroma ruler a stable id, and guard equal-value writes.
6. **Export and Systemize memos** (Minor): S8, S16. Memoize `exportScreen` and a `SystemizeSnapshot`; use a static date formatter; build code text from one `AttributedString`.
7. **Wallpapers home and editor** (Minor): S10, S11, S12, plus S27's strip memory. Use size buckets, start renders in `.task`, cap the cache by bytes with LRU, note changes at drag end, key strip recipes by form, and build keys only for the next rows.
8. **Library search, dialogs, timing test** (Minor): S21, S18, S17. Done in `57ed180`, except S21’s debounce, option counts and `nearestItems`, and S17’s optional decode gain. Debounce and cancel the Library search, cache option counts, add the two focus traps with Tab and Shift-Tab cycling, and move the extraction timing to the release package target with a recorded baseline.
9. **Launch, energy and memory** (Minor and Polish): S20, S23, S25, S26, S27. Start the warm-up lazily, pause when occluded, reorder launch loads, cap undo stacks, release panel content on close, and remove the stray observers.
10. **Identity and small recomputes** (Polish): S22, S29, S30. Coalesce shuffle repeats, key lists by id, and compute the image cards and Harmony palette once.
