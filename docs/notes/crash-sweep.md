# Crash sweep (December 2026)

## Cause

Opening the command palette (⌘K) with no palette open crashed. The cause: `PaletteSession.emptyPalette` was built with `try!` from a palette with no tones, which `Palette` rejects. The crash showed as `EXC_BREAKPOINT` in `swift_unexpectedError`, at `PaletteSession+Document.swift:210`, called from `ShellRoot.openCommandPalette()`.

## How the sweep was done

The sweep covered the app target (`App/`) and every package the app links: KoppsaColor, KoppsaEngine, KoppsaTopic, KoppsaLibrary, KoppsaTokens and KoppsaStore. It looked for:

- `try!`, `as!`, `fatalError`, `precondition` and `assert`;
- implicitly unwrapped optionals;
- force unwraps, including a closure's result unwrapped as `}!`;
- `Dictionary(uniqueKeysWithValues:)`, which traps on a duplicate key.

The sweep found:

- no `as!`, no `fatalError` and no implicitly unwrapped optionals;
- 4 `try!`;
- 6 `precondition`.

Every remaining site has a one-line `// Safe: …` comment in the code saying why it cannot fail. Where several unwraps in one block share a reason, one comment above the block covers them all.

**Result: 23 fixed, 163 kept.** The fixed sites include two decode checks, which make the kept token unwraps safe for files read from disk.

Tests, none of which open a window:

- `AppTests/NoPaletteTests.swift`: `NoPaletteTests` covers the no-palette state, the command list, every command and every command-palette row. `AppCrashSweepTests` covers the renderers at zero size, a tone track with duplicate IDs, a curator editor for a missing draft, a draft store with no folder, and a copied palette folder.
- `CrashSweepTests.swift` in KoppsaEngine, KoppsaTopic, KoppsaTokens and KoppsaStore, one test per decode or dictionary fix.

## Fixed

Line numbers are from before the fix.

| Where | What it was | What was done |
|---|---|---|
| `App/Session/PaletteSession+Document.swift:210` | `try!` building `emptyPalette`, a placeholder with no tones that `Palette` rejects. This was the crash: opening the command palette with no palette open. | Fixed. `emptyPalette` is gone and `palette` is `Palette?` (nil with no palette open). Every caller reads it optionally. Palette commands are disabled with no palette (`CommandState.paletteCommands`), so they are left out of the command palette and greyed in the menus. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift` (`TokenSystem.init(from:)`) | A token file whose refs point at a missing ramp or step decoded fine, then trapped later in the `colour(ref)!` unwraps in Enforcement, the DTCG exporter and Formatting. | Fixed. Decoding checks `consistencyProblem`: unique ramp and token IDs, every semantic ref resolves, enforced keys are known tokens and their refs resolve. A bad file is refused with `DecodingError.dataCorrupted`. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift` (`Ramp.init(from:)`) | A ramp whose step count, anchor or override keys did not match its settings decoded, then trapped on `anchors[step]!` and on step indexing. | Fixed. Decoding checks the step count, the anchor and override keys, and that an `.anchor(step)` base exists. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Palette.swift:36` (`init(from:)`) | A palette file with two tones of one ID decoded, then trapped in the dictionaries keyed by tone ID (track, roles, selection). | Fixed. Decoding refuses duplicate tone IDs. |
| `Packages/KoppsaStore/Sources/KoppsaStore/PaletteDocument.swift:116` | `Dictionary(uniqueKeysWithValues:)` over `branchNames`. Keys that differ only in case parse to the same UUID and trap. | Fixed. `uniquingKeysWith`, with keys sorted first so the same one wins every time. |
| `App/YourLibrary/YourLibraryModel.swift:203` | `uniqueKeysWithValues` over palette IDs. A copied palette folder lists one ID twice. | Fixed. `uniquingKeysWith`, the first place counts. |
| `App/YourLibrary/YourLibraryModel.swift:206` | `order[$0.id]!` in the lightness sort. | Fixed. `?? 0`. |
| `App/YourLibrary/YourLibraryModel.swift:258` | `uniqueKeysWithValues` building `byID`. | Fixed. `uniquingKeysWith`. |
| `App/DesignSystem/Controls/KToneTrack.swift:64` | `uniqueKeysWithValues` over track tone IDs. | Fixed. `uniquingKeysWith`. |
| `App/Curator/CuratorEditor.swift:30` | `last!` when the draft was removed before it was first read. | Fixed. `init?` captures the draft or returns nil; `last` is no longer optional. `CuratorService.editor(for:)` handles nil. |
| `App/Curator/CuratorDraft.swift:84` | `folder!` in `url(_:)`. | Fixed. `url(_:in:)` takes the folder from the callers' `guard let`. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:67` | `naming.modifiers[axis]!`. | Fixed. `guard let … else { continue }`. This was defensive: the axis list was already filtered. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:87` | `naming.modifiers[axis]!`. | Fixed, the same way. |
| `App/DesignSystem/Wheels/KWheelRenderer.swift:54` | `CGColorSpace(name:)!`. | Fixed. Now part of a `guard` that returns nil. |
| `App/DesignSystem/Wheels/KWheelRenderer.swift:56` | `CGContext(…)!`. With a zero size the context is nil and this trapped. | Fixed. `render` and `ring` return `CGImage?`, and the wheel draws no ring image. |
| `App/DesignSystem/Wheels/KWheelRenderer.swift:92` | `makeImage()!`. | Fixed. Returns the optional. |
| `App/Iterate/ColourMap.swift:101` | `CGColorSpace(name:)!`. | Fixed. Now part of a `guard` that returns nil. |
| `App/Iterate/ColourMap.swift:103` | `CGContext(…)!` at zero size. | Fixed. `render` and `image` return `CGImage?`, and the map draws no background image. |
| `App/Iterate/ColourMap.swift:180` | `makeImage()!`. | Fixed. Returns the optional. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:159` | `uniqueKeysWithValues` over semantic token IDs. | Fixed. `uniquingKeysWith`, kept as a defence even though decoding now checks the IDs. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:162` | `uniqueKeysWithValues` over semantic refs. | Fixed. `uniquingKeysWith`. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/MarkdownExporter.swift:35` | `uniqueKeysWithValues` over token names. | Fixed. `uniquingKeysWith`. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:405` | `.min()!` in the palette distance. `paletteDistance(labs:)` is public and can get an empty list. | Fixed. Empty lists measure 0. |

## Kept

Line numbers are as of this commit.

| Where | What | Why it cannot fail |
|---|---|---|
| `App/Commands/KoppsaMenus.swift:21` | force unwrap | a constant, well-formed URL literal. |
| `App/Commands/KoppsaMenus.swift:22` | force unwrap | a constant, well-formed URL literal. |
| `App/Curator/CuratorService.swift:377` | force unwrap | best! runs only after best == nil is false. |
| `App/DesignSystem/Wheels/KWheelRenderer.swift:81` | force unwrap | four components in sRGB always make a colour. |
| `App/DesignSystem/Wheels/KWheelRenderer.swift:93` | force unwrap | four components in sRGB always make a colour. |
| `App/Iterate/ColourMap.swift:114` | force unwrap | four components in sRGB always make a colour. |
| `App/Iterate/ColourMap.swift:141` | force unwrap | four components in sRGB always make a colour. |
| `App/Library/LibraryModel.swift:460` | force unwrap | reached only when items.count > 1, so rest is not empty. |
| `App/Seed/SeedDoorModel.swift:29` | force unwrap | a constant hex from the design tokens; tests read it. |
| `App/Session/PaletteSession+Apply.swift:54` | force unwrap | resolve sets all nine slots or returns nil, so every slot is present. |
| `App/Session/PaletteSession+Apply.swift:55` | force unwrap | resolve sets all nine slots or returns nil, so every slot is present. |
| `App/Session/PaletteSession+Apply.swift:73` | force unwrap | every slot is present (see paint(_:)); "on" + a fill slot names an existing case. |
| `App/Session/PaletteSession+Apply.swift:75` | force unwrap | every slot is present (see paint(_:)); "on" + a fill slot names an existing case. |
| `App/Session/PaletteSession+Apply.swift:76` | force unwrap | every slot is present (see paint(_:)); "on" + a fill slot names an existing case. |
| `App/Session/PaletteSession+Export.swift:89` | force unwrap | a constant, well-formed UUID literal. |
| `App/Session/PaletteSession+Failures.swift:190` | force unwrap | first! only when count == 1. |
| `App/Session/PaletteSession+Failures.swift:366` | force unwrap | note is set just above on this path. |
| `App/Session/PaletteSession+Failures.swift:368` | force unwrap | note is set just above on this path. |
| `App/Session/PaletteSession+History.swift:625` | force unwrap | shown is a subset of all. |
| `App/Session/PaletteSession+History.swift:663` | force unwrap | x and lane are filled for every id in ids above. |
| `App/Session/PaletteSession+History.swift:665` | force unwrap | x and lane are filled for every id in ids above. |
| `App/Session/PaletteSession+Missing.swift:273` | force unwrap | pair.count == 2 is checked above. |
| `App/Session/PaletteSession+Missing.swift:280` | force unwrap | pair.count == 2 is checked above. |
| `App/Session/PaletteSession+Missing.swift:285` | force unwrap | pair.count == 2 is checked above. |
| `App/Session/PaletteSession+Systemize.swift:147` | force unwrap | refs holds every TokenMode case. |
| `App/Session/PaletteSession+Systemize.swift:148` | force unwrap | refs holds every TokenMode case. |
| `App/Session/PaletteSession+Systemize.swift:365` | force unwrap | colour holds every TokenMode case. |
| `App/Session/PaletteSession+Systemize.swift:378` | force unwrap | labels covers every step of every ramp; refs are validated on decode. |
| `App/Session/PaletteSession+Systemize.swift:379` | force unwrap | labels covers every step of every ramp; refs are validated on decode. |
| `App/Session/PaletteSession+Systemize.swift:411` | force unwrap | a step set always has at least two steps. |
| `App/Session/PaletteSession+Systemize.swift:420` | force unwrap | a step set always has at least two steps. |
| `App/Settings/SettingsCopy.swift:126` | force unwrap | a constant, well-formed URL literal. |
| `App/Settings/SettingsCopy.swift:127` | force unwrap | a constant, well-formed URL literal. |
| `App/Settings/SettingsCopy.swift:128` | force unwrap | a constant, well-formed URL literal. |
| `App/Settings/SettingsCopy.swift:129` | force unwrap | a constant, well-formed URL literal. |
| `App/Systemize/SystemizeInspectorView.swift:224` | force unwrap | the model fills ink, colour and fill for every Mode case. |
| `App/Systemize/SystemizeInspectorView.swift:226` | force unwrap | the model fills ink, colour and fill for every Mode case. |
| `App/Systemize/SystemizeInspectorView.swift:230` | force unwrap | the model fills ink, colour and fill for every Mode case. |
| `App/Systemize/SystemizeView.swift:80` | force unwrap | constant hex values from the design tokens. |
| `App/Topic/TopicModel.swift:14` | force unwrap | a constant, well-formed URL literal. |
| `App/Topic/TopicModel.swift:273` | force unwrap | reached only when names.count > 1. |
| `Packages/KoppsaColor/Sources/KoppsaColor/Hue.swift:36` | precondition | callers pass parallel arrays built from one palette. |
| `Packages/KoppsaColor/Sources/KoppsaColor/Matrices.swift:69` | precondition | only constant, invertible colour-space matrices are inverted. |
| `Packages/KoppsaColor/Sources/KoppsaColor/Matrices.swift:7` | precondition | only constant 3x3 tables reach this. |
| `Packages/KoppsaColor/Sources/KoppsaColor/MaxChroma.swift:38` | precondition | the table is a constant generated file. |
| `Packages/KoppsaColor/Sources/KoppsaColor/MoodSignature.swift:25` | precondition | callers pass parallel arrays built from one palette. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Extraction.swift:327` | force unwrap | usable is checked not empty above. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Extraction.swift:380` | Dictionary(uniqueKeysWithValues:) | every pick is checked against picked before it is added, so the indices are distinct. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Extraction.swift:396` | force unwrap | every picked cluster gets its own pixels first. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Fixtures.swift:11` | force unwrap | constant fixture literals, checked by tests. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Fixtures.swift:25` | force unwrap | constant fixture literals (i < 9), checked by tests. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Fixtures.swift:26` | force unwrap | constant fixture literals (i < 9), checked by tests. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Fixtures.swift:37` | force unwrap, try! | a constant fixture palette, checked by tests. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Fixtures.swift:7` | force unwrap | constant fixture literals, checked by tests. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Generators.swift:58` | force unwrap | kept is a subset of placed's keys. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/HarmonyGenerator.swift:79` | force unwrap | structure is one of allCases. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/HarmonyGenerator.swift:81` | force unwrap, try! | the first harmony colour is always placed, so there are 1 to 12 tones. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/History.swift:111` | force unwrap | the current branch always exists; not used by the app. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/History.swift:147` | force unwrap | paths only hold known node ids; not used by the app. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/History.swift:55` | force unwrap | the cursor always names a node; this type is not used by the app (it uses KoppsaStore history). |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/History.swift:91` | force unwrap | the current branch always exists; not used by the app. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Operation.swift:113` | force unwrap | the guard above checks ids are exactly the palette's tone IDs. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Palette+Edit.swift:6` | force unwrap | self is one of allCases. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/PixelBuffer.swift:12` | precondition | ImageDecoder sizes the pixels width x height itself. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Ramp.swift:70` | force unwrap | knots always holds the anchor step a. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Ramp.swift:71` | force unwrap | knots always holds the anchor step a. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Ramp.swift:72` | force unwrap | knots always holds the anchor step a. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Ramp.swift:87` | force unwrap | knots hold both ends, so an inner step has a knot on each side, and lo and hi are knot keys. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Ramp.swift:88` | force unwrap | knots hold both ends, so an inner step has a knot on each side, and lo and hi are knot keys. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Roles.swift:52` | force unwrap | a Palette always has at least one tone. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/SeedGenerator.swift:33` | force unwrap | kind is one of allCases. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/SeedGenerator.swift:37` | force unwrap, try! | the seed tone is always kept, so there are 1 to 12 tones with positive weights. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/SeedGenerator.swift:69` | force unwrap | spacedL is a constant, non-empty list. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Shuffle.swift:104` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/Shuffle.swift:71` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/WhatsMissing.swift:178` | force unwrap | a Palette always has at least one tone. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/WhatsMissing.swift:179` | force unwrap | a Palette always has at least one tone. |
| `Packages/KoppsaEngine/Sources/KoppsaEngine/WhatsMissing.swift:71` | force unwrap | a Palette always has at least one tone, so pool is not empty. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Catalog.swift:412` | force unwrap | collection is filled for every index it filters on. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/LibraryReport.swift:154` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/PaletteFile.swift:118` | force unwrap | keys are lens's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/TagSuggestions.swift:52` | Dictionary(uniqueKeysWithValues:) | allCases has no duplicates. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/TagSuggestions.swift:55` | force unwrap | order is built from Facet.allCases. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/TagSuggestions.swift:96` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:102` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:104` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:113` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:114` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:182` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:183` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:304` | force unwrap | every facet but industry (handled above) is a VocabularyGroup name. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:35` | force unwrap | self is one of allCases. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:81` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaLibrary/Sources/KoppsaLibrary/Validation.swift:87` | force unwrap | names are the library's own keys. |
| `Packages/KoppsaStore/Sources/KoppsaStore/Collections.swift:64` | force unwrap | set in the transaction just above, which threw otherwise. |
| `Packages/KoppsaStore/Sources/KoppsaStore/ExportWriter.swift:164` | force unwrap | a missing resolution is thrown before this point. |
| `Packages/KoppsaStore/Sources/KoppsaStore/History.swift:160` | force unwrap | paths only hold ids from records. |
| `Packages/KoppsaStore/Sources/KoppsaStore/History.swift:164` | force unwrap | paths only hold ids from records. |
| `Packages/KoppsaStore/Sources/KoppsaStore/HistoryStore.swift:158` | force unwrap | every index is set before values is read. |
| `Packages/KoppsaStore/Sources/KoppsaStore/PaletteDocument.swift:141` | Dictionary(uniqueKeysWithValues:) | distinct UUIDs have distinct uuidStrings. |
| `Packages/KoppsaStore/Sources/KoppsaStore/PaletteStore.swift:232` | force unwrap | every index is set before values is read. |
| `Packages/KoppsaStore/Sources/KoppsaStore/PaletteStore.swift:66` | force unwrap | UTC is always a known time zone. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Build.swift:110` | force unwrap, try! | one tone with weight 1 always makes a valid palette. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Build.swift:210` | force unwrap | callers pass one of the eleven step names. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Build.swift:53` | force unwrap | bases are group's own keys. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Build.swift:90` | force unwrap | anchorName returns one of the eleven step names. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/DTCGExporter.swift:120` | force unwrap | filtered to custom ids just above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/DTCGExporter.swift:142` | force unwrap | every ref resolves (checked on decode and build). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/DTCGExporter.swift:92` | force unwrap | only black has no key, and it is handled above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/DarkRules.swift:176` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Editing.swift:225` | Dictionary(uniqueKeysWithValues:) | the default token list is a constant with unique IDs. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Editing.swift:22` | force unwrap | s is checked not empty above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:104` | force unwrap | filtered to custom ids just above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:147` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:188` | force unwrap | every ref resolves (checked when a token system is decoded or built). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:214` | force unwrap | reached only for entries that failed against a ground. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:224` | force unwrap | other is filled for both modes above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:225` | force unwrap | other is filled for both modes above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:227` | force unwrap | other is filled for both modes above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:240` | force unwrap | every ref resolves (checked when a token system is decoded or built). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:241` | force unwrap | every ref resolves (checked when a token system is decoded or built). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:250` | force unwrap | step stays inside the ramp the chosen ref resolved in. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:251` | force unwrap | step stays inside the ramp the chosen ref resolved in. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:277` | force unwrap | every ref resolves (checked when a token system is decoded or built). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:312` | force unwrap | filtered to custom ids just above. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:320` | force unwrap | rows are ids taken from semantic itself. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Enforcement.swift:326` | force unwrap | only tokens with a target reach the matrix. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Formatting.swift:129` | force unwrap | every ref resolves (checked on decode and build). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Formatting.swift:149` | force unwrap | fillSteps lists steps that exist in the fill ramp. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift:219` | force unwrap | an .anchor(step) base is checked to exist in anchors on decode. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift:228` | Dictionary(uniqueKeysWithValues:) | distinct step indices have distinct step names. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift:306` | force unwrap | keys come from the same dictionaries. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift:307` | force unwrap | keys come from the same dictionaries. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Model.swift:92` | force unwrap | id comes from enforced's own keys. |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Rebuild.swift:108` | Dictionary(uniqueKeysWithValues:) | ramp IDs are unique (built that way, and checked on decode). |
| `Packages/KoppsaTokens/Sources/KoppsaTokens/Rebuild.swift:113` | Dictionary(uniqueKeysWithValues:) | the default token list is a constant with unique IDs. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/FoundationModelsInterpreter.swift:79` | force unwrap | two tasks were added to the group above. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Generation.swift:190` | force unwrap | total > 0 means arcs is not empty. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Generation.swift:213` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Generation.swift:73` | force unwrap | levels always has five entries. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Generation.swift:93` | force unwrap | L has five entries, so others has four. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Generation.swift:95` | force unwrap | L has five entries, so others has four. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/KeywordInterpreter.swift:230` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:122` | force unwrap | naming.json is bundled and tests check its name lists are not empty. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:132` | force unwrap | naming.json is bundled and tests check its hue sectors are not empty. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:24` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:38` | force unwrap | stats is built for every group of items. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:60` | force unwrap | stats is built for every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:61` | force unwrap | stats is built for every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Labels.swift:84` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:107` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:293` | force unwrap | labeller! runs only after labeller == nil is false. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:347` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:383` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:435` | force unwrap | best! runs only after best == nil is false. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:441` | force unwrap | labeller! runs only after labeller == nil is false. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:446` | force unwrap | nearest[i]! runs only after the nil check. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/Proposals.swift:466` | force unwrap | axisValues fills every Axis case. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/TargetBuilder.swift:102` | force unwrap | parts is not empty (guarded above), so lows and highs are not empty. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/TargetBuilder.swift:150` | force unwrap | count > 1 is checked first. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/TargetBuilder.swift:92` | force unwrap | parts is not empty (guarded above), so lows and highs are not empty. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/TargetBuilder.swift:97` | force unwrap | parts is not empty (guarded above), so lows and highs are not empty. |
| `Packages/KoppsaTopic/Sources/KoppsaTopic/TargetBuilder.swift:99` | force unwrap | parts is not empty (guarded above), so lows and highs are not empty. |
