import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Observation

/// One wallpaper open in the editor (doc 10 3; screens 73 to 83): its recipe, the palette it follows, its history
/// (K5: one step per finished gesture, a slider drag, a stepper press, a form, a shuffle, a palette, a rename, a
/// freeze; kept in `<id>.history.jsonl`, so undo and redo survive a relaunch), autosave, and the live preview.
@Observable @MainActor final class WallpaperEditorModel {
    private typealias M = KMetrics.Wallpaper

    private(set) var recipe: WallpaperRecipe {
        // K6: any other edit collapses Describe it's applied row.
        didSet { if recipe != oldValue { describe.recipeChanged(recipe) } }
    }
    /// K6: Describe it (doc 10 5.6).
    @ObservationIgnored let describe = WallpaperDescribeModel()
    /// The palette it follows, when it could be read.
    private(set) var document: PaletteDocument?
    /// Every step so far (the newest 500), and the one shown.
    private(set) var history: WallpaperHistory
    private(set) var cursor: UUID?
    /// Why the colours were frozen for it (the palette went or was not found; doc 10 5.3, 5.4).
    /// Screen 95: the deleted palette's name, for "<palette> is in Recently deleted."
    var deletedPaletteName: String?
    var paletteNote: WallpaperPaletteNote? { didSet { if paletteNote != oldValue { noteChange(pictureChanged: false) } } }
    /// The tones the last save drew with, so the colours are known if the palette goes.
    private(set) var lastResolved: [WallpaperResolvedTone]?
    /// Every change so far has been written.
    private(set) var saved = true
    /// The image the preview shows: the latest finished render. It stays until the next one is ready.
    private(set) var preview: CGImage?
    private(set) var previewKey: WallpaperRenderKey?
    /// The main display's size: a new Mesh's frame, and the output's size when there are no displays (a test host).
    let display: WallpaperSize
    /// The output settings (K4b; screens 86 and 91): not part of the picture, so a change is no history step; it
    /// autosaves with the recipe.
    var output: WallpaperOutput { didSet { if output != oldValue { noteChange(pictureChanged: false) } } }
    /// The exports so far and the last Set as desktop, kept with the wallpaper.
    var exportRecord: WallpaperExportRecord { didSet { if exportRecord != oldValue { noteChange(pictureChanged: false) } } }
    var desktopRecord: WallpaperDesktopRecord { didSet { if desktopRecord != oldValue { noteChange(pictureChanged: false) } } }
    /// This Mac's displays, the main one first (the output menu, the crops; K4b).
    var screens: [WallpaperScreen] = []
    /// A toast over the preview (screen 86's place), gone after 4 s.
    var toast: WallpaperShownToast?
    /// Audit 2, I42: the toast's time, paused while it is hovered.
    @ObservationIgnored let toastTimer = PausableToastTimer()
    @ObservationIgnored var toastLifetime: Duration = ToastCenter.lifetime
    /// Settings > Colour > Working gamut: whether an export may be Display P3 (doc 10 5).
    @ObservationIgnored var workingGamut: () -> Gamut = { .sRGB }
    /// The selected elements, the primary one (its chip, its card) last.
    var selection: [WallpaperElement] = []
    /// K5a: which part of the editor the keyboard is in: the elements on the preview, the stops bar, the form strip.
    enum KeyFocus: Hashable, Sendable { case elements, stopsBar, formStrip }

    var keyFocus: KeyFocus = .elements
    /// The form strip's keyboard cursor (← →; Return switches to it).
    var stripCursor: WallpaperForm?
    /// H: handles shown at all.
    var handlesVisible = true
    /// The pointer is over the preview (handles show while it is).
    var pointerOverPreview = false
    /// The tone picker, where it is open.
    var tonePicker: WallpaperPickerAnchor?
    /// The tone picker's tab: view state, never a history step (doc 10 3.2).
    var tonePickerTab: WallpaperToneTab = .palette
    /// The recipe a drag on the preview began from.
    @ObservationIgnored var dragBase: WallpaperRecipe?
    /// The selection when the drag began (a drag of stops re-sorts them; the selection follows).
    @ObservationIgnored var dragSelectionBase: [WallpaperElement] = []
    /// Flow: the stroke being painted, in preview points (its trail); nil when none (K4a).
    var stroke: [CGPoint]?

    @ObservationIgnored let store: WallpaperStore
    @ObservationIgnored let palettes: PaletteStore
    @ObservationIgnored var seedSource: () -> UInt64 = { UInt64.random(in: 0 ... .max) }
    /// Store errors, for the window's toast.
    @ObservationIgnored var onError: (String) -> Void = { _ in }
    /// Audit 2, I88: previews that failed in a row; the problem toast shows once at `previewFailureToastAfter`.
    @ObservationIgnored private(set) var failedPreviews = 0
    static let previewFailureToastAfter = 3
    static let previewFailureMessage = "Couldn’t draw the preview"

    /// A preview rendered or failed: after a few failures in a row, the problem toast, once until one succeeds.
    func notePreview(succeeded: Bool) {
        if succeeded { failedPreviews = 0; return }
        failedPreviews += 1
        if failedPreviews == Self.previewFailureToastAfter { onError(Self.previewFailureMessage) }
    }
    /// Every saved change, so home and the sidebar's count reload.
    @ObservationIgnored var onSaved: () -> Void = {}
    /// Palettes read for this wallpaper, so undo can go back to an earlier palette.
    @ObservationIgnored private var documents: [UUID: PaletteDocument] = [:]
    /// Where the running gesture started; nil between gestures.
    @ObservationIgnored private(set) var gestureStart: WallpaperRecipe?
    @ObservationIgnored private let autosaver: WallpaperAutosaver<ContinuousClock>
    @ObservationIgnored private let changes: AsyncStream<WallpaperSave>.Continuation
    /// History steps not yet handed to autosave.
    @ObservationIgnored private var unsent: [WallpaperHistoryRecord] = []
    @ObservationIgnored var now: () -> Date = Date.init
    @ObservationIgnored private var feeding: Task<Void, Never>?
    @ObservationIgnored private var listening: Task<Void, Never>?
    @ObservationIgnored private var pendingNotes = 0
    @ObservationIgnored private var wantedKey: WallpaperRenderKey?
    /// The preview's size in points, so every change renders again at once.
    @ObservationIgnored private(set) var previewPoints: CGSize?
    @ObservationIgnored private var rendering = false

    init(recipe: WallpaperRecipe, document: PaletteDocument?, store: WallpaperStore, palettes: PaletteStore,
         display: WallpaperSize, stored: WallpaperDocument? = nil, history: WallpaperHistory = WallpaperHistory()) {
        self.recipe = recipe
        self.history = history
        cursor = stored?.historyCursor
        paletteNote = stored?.paletteNote
        lastResolved = (try? ToneTable(recipe: recipe, palette: document?.palette))?.entries
            .map { WallpaperResolvedTone(id: $0.id, name: $0.name, lab: $0.lab) } ?? stored?.lastResolved
        output = stored?.output ?? WallpaperOutput()
        exportRecord = stored?.export ?? WallpaperExportRecord()
        desktopRecord = stored?.desktop ?? WallpaperDesktopRecord()
        self.document = document
        self.store = store
        self.palettes = palettes
        self.display = display
        if let document { documents[document.id] = document }
        let saver = WallpaperAutosaver(store: store, clock: ContinuousClock())
        autosaver = saver
        let (stream, continuation) = AsyncStream<WallpaperSave>.makeStream()
        changes = continuation
        // Changes reach the autosaver one at a time, in order.
        feeding = Task { [weak self] in
            for await r in stream {
                await saver.noteChange(r.document, records: r.records)
                self?.pendingNotes -= 1
            }
        }
        describe.editor = self
        // A history that does not hold the cursor's step with this recipe (a wallpaper made in a test, or opened
        // without the store's `open`): it starts here, written with the next save.
        if self.history.record(cursor)?.recipe != recipe {
            let first = self.history.append(recipe, parent: cursor, date: Date())
            cursor = first.id
            unsent.append(first)
        }
        listening = Task { [weak self] in
            for await event in saver.events {
                guard let self else { return }
                switch event {
                case .saved:
                    // Saved only when nothing waits (audit 1, S6): no change on its way to the autosaver either.
                    if self.pendingNotes == 0 { self.saved = true }
                    self.onSaved()
                case .savedWithPending:
                    self.onSaved()
                case .failed(let message): self.onError(message)
                case .paletteGone:
                    // The wallpaper was deleted: the write was dropped and nothing is left to save (S5).
                    self.saved = true
                }
            }
        }
    }

    /// Stops autosave's tasks once the editor is done (after `flush()`).
    func close() {
        closed = true
        changes.finish()
        feeding?.cancel()
        listening?.cancel()
        pendingNotes = 0
    }

    /// Closed (its wallpaper left or was deleted): changes are no longer written, and flush returns at once.
    @ObservationIgnored private(set) var closed = false

    // MARK: The palette

    /// The palette the preview draws from: nil when the colours are frozen (the recipe holds them).
    var palette: Palette? { document?.palette }

    var paletteName: String { document?.name ?? "" }

    /// The palette's tones as shown, for strips.
    var tones: [Tone] { document?.palette.displayed.tones ?? [] }

    // MARK: History

    var canUndo: Bool { history.parent(of: cursor) != nil || (gestureStart.map { $0 != recipe } ?? false) }
    var canRedo: Bool { history.newestChild(of: cursor) != nil }

    /// The recipes undo goes back through, oldest first (the cursor's ancestors).
    var undoStack: [WallpaperRecipe] {
        var out: [WallpaperRecipe] = []
        var seen = Set<UUID>()
        var r = history.parent(of: cursor)
        while let record = r, seen.insert(record.id).inserted {
            out.append(record.recipe)
            r = history.parent(of: record.id)
        }
        return out.reversed()
    }

    /// A drag, scroll or key run: the value changes live and its first change remembers where it started; the run
    /// becomes one step at `commit()`.
    func live(_ change: (inout WallpaperRecipe) -> Void) {
        var r = recipe
        change(&r)
        r = r.validated()
        guard r != recipe else { return }
        if gestureStart == nil { gestureStart = recipe }
        recipe = r
        noteChange()
    }

    /// Ends the running gesture: one step, when it changed anything.
    func commit() {
        guard let start = gestureStart else { return }
        gestureStart = nil
        if start != recipe { step() }
    }

    /// A change that is one step by itself (a button, a stepper, a segment, a form, a shuffle).
    func apply(_ change: (inout WallpaperRecipe) throws -> Void) rethrows {
        commit()
        var r = recipe
        try change(&r)
        r = r.validated()
        guard r != recipe else { return }
        recipe = r
        step()
        noteChange()
    }

    func undo() {
        commit()
        guard let previous = history.parent(of: cursor) else { return }
        move(to: previous)
    }

    func redo() {
        commit()
        guard let next = history.newestChild(of: cursor) else { return }
        move(to: next)
    }

    /// Shows a step of the history. A step that follows a palette that is gone keeps today's frozen colours.
    private func move(to record: WallpaperHistoryRecord) {
        var r = record.recipe
        if r.frozen == nil, documents[r.paletteID] == nil, document?.id != r.paletteID, let frozen = recipe.frozen {
            r.frozen = frozen
        }
        recipe = r
        cursor = record.id
        followPalette()
        noteChange()
    }

    /// The current recipe becomes a step after the cursor (written with the next save); past 550 steps the
    /// history folds back to the newest 500.
    private func step() {
        let record = history.append(recipe, parent: cursor, date: now())
        cursor = record.id
        unsent.append(record)
        if let folded = history.folded(keeping: cursor) { history = folded }
    }

    /// Audit 1, S20: every palette the history follows, read when the editor opens, so undo and redo across a
    /// palette change draw with that palette's own tones (not the current one's, remapped).
    func preloadHistoryPalettes() async {
        var ids = Set(history.records.map(\.recipe.paletteID))
        if let id = document?.id { ids.remove(id) }
        for id in ids where documents[id] == nil {
            if let doc = try? await palettes.load(id) { documents[id] = doc }
        }
    }

    /// After undo or redo across a palette change: the document of the palette the recipe now follows.
    private func followPalette() {
        guard recipe.paletteID != document?.id, let doc = documents[recipe.paletteID] else { return }
        document = doc
    }

    // MARK: Name, freeze and follow (K5)

    /// Rename (doc 10 5.3): trimmed, at most 80 characters; empty keeps the old name. One step.
    func rename(_ raw: String) {
        guard let name = WallpaperRecipe.cleanName(raw), name != recipe.name else { return }
        apply { $0.name = name }
    }

    var isFrozen: Bool { recipe.frozen != nil }

    /// Freeze colours: today's tones are kept in the recipe; later palette edits no longer change it. One step.
    func freezeColours() {
        guard recipe.frozen == nil else { return }
        if let palette {
            apply { $0.frozen = FrozenTone.freeze(palette) }
        } else if let last = lastResolved, !last.isEmpty {
            apply { $0.frozen = last.map(\.frozen) }
        }
    }

    /// Whether Follow palette can be offered: frozen, and the palette is there.
    var canFollowPalette: Bool { recipe.frozen != nil && document?.id == recipe.paletteID }

    /// Follow palette: the colours come from the palette again. One step; the palette note goes.
    func followPaletteColours() {
        guard canFollowPalette else { return }
        apply { $0.frozen = nil }
        paletteNote = nil
    }

    /// The palette was saved (another window edited it): the preview draws the new tones.
    func paletteSaved(_ doc: PaletteDocument) {
        guard documents[doc.id] != nil || document?.id == doc.id else { return }
        documents[doc.id] = doc
        if document?.id == doc.id, document != doc {
            document = doc
            if let previewPoints { requestPreview(points: previewPoints) }
        }
    }

    /// The palette went to Recently deleted: a following wallpaper is frozen with its colours (one step) and noted.
    func paletteDeleted(_ id: UUID) {
        guard recipe.paletteID == id else { return }
        if let name = document?.name, document?.id == id { deletedPaletteName = name }
        if recipe.frozen == nil {
            freezeColours()
            if recipe.frozen != nil { paletteNote = .deleted }
        }
        documents[id] = nil
        if document?.id == id { document = nil }
    }

    /// The palette is back: the note goes; the colours stay frozen, and Follow palette is offered.
    func paletteRestored(_ doc: PaletteDocument) {
        guard recipe.paletteID == doc.id else { return }
        documents[doc.id] = doc
        document = doc
        if paletteNote == .deleted { paletteNote = nil }
    }

    // MARK: Actions

    /// Space: a new layout from a new seed (doc 10 5.5).
    func shuffle() { apply { $0 = $0.shuffled(seed: seedSource()) } }

    /// ⇧Space: the tones moved between the elements.
    func shuffleTones() { apply { $0 = $0.shuffledTones(seed: seedSource()) } }

    /// The form strip and ⌘] / ⌘[ (doc 10 3): that form as it was left, or on its first visit its default with the
    /// current colours in order. One step; the palette link never changes. The current form changes nothing.
    func switchForm(_ form: WallpaperForm) {
        guard form != recipe.form else { return }
        guard let palette = palette ?? frozenPalette else { return }
        do {
            let aspect = WallpaperDisplay.aspect(display)
            try apply { $0 = try $0.switchingForm(to: form, palette: palette, aspect: aspect) }
        } catch {
            onError("Couldn’t switch to \(form.title)")
        }
    }

    /// The "…" menu's Reset form: this form's default again; the other forms' saved states stay. One step.
    func resetForm() {
        guard let palette = palette ?? frozenPalette else { return }
        do {
            let aspect = WallpaperDisplay.aspect(display)
            try apply { $0 = try $0.resettingForm(palette: palette, aspect: aspect) }
        } catch {
            onError("Couldn’t reset the form")
        }
    }

    /// ⌘] and ⌘[: the next or previous form in the strip, round the ends.
    func stepForm(_ by: Int) {
        let all = WallpaperForm.allCases
        let i = all.firstIndex(of: recipe.form) ?? 0
        switchForm(all[(i + by + all.count) % all.count])
    }

    /// Another palette (doc 10 2, 5.3): tone slots by role, then by lightness order; form and composition kept.
    /// One step.
    func changePalette(to doc: PaletteDocument) {
        guard doc.id != recipe.paletteID || recipe.frozen != nil else { return }
        let old = document
        documents[doc.id] = doc
        commit()
        let next = recipe.onPalette(doc.palette, id: doc.id, roles: doc.roles, from: old?.palette, roles: old?.roles)
        guard next != recipe else { return }
        recipe = next
        document = doc
        step()
        paletteNote = nil
        noteChange()
    }

    /// Frozen colours as a palette (when the palette is gone), for the form defaults.
    private var frozenPalette: Palette? {
        guard let frozen = recipe.frozen, !frozen.isEmpty else { return nil }
        let tones = frozen.map { Tone(id: $0.id, color: $0.color, name: $0.name, weight: 1, salience: 0, role: nil,
                                      locked: false, origin: .manual) }
        return try? Palette(id: recipe.paletteID, name: recipe.name, tones: tones, source: .manual)
    }

    /// The palette the form strip and defaults draw from.
    var formPalette: Palette? { palette ?? frozenPalette }

    // MARK: The form strip

    /// What the form strip's thumbnail of `form` shows: what a click on it gives (doc 10 5.4). The current form as it
    /// is; a visited form as it was left; a form not visited yet as it would open, its default layout with the current
    /// colours (`switchingForm`). Cached per form on what it depends on.
    func stripRecipe(_ form: WallpaperForm) -> WallpaperRecipe? {
        guard let palette = formPalette else { return nil }
        var base = recipe
        base.name = ""
        let key = StripKey(form: form, palette: palette, recipe: base)
        if let r = stripRecipes[key] { return r }
        let r: WallpaperRecipe?
        if form == recipe.form {
            r = recipe
        } else if let saved = recipe.state(of: form) {
            var s = recipe
            s.formParams = saved.formParams
            s.seed = saved.seed
            r = s.validated()
        } else {
            r = try? recipe.switchingForm(to: form, palette: palette, aspect: WallpaperDisplay.aspect(display))
        }
        guard var out = r else { return nil }
        out.savedForms = []
        if stripRecipes.count > 64 { stripRecipes.removeAll() }
        stripRecipes[key] = out
        return out
    }

    private struct StripKey: Hashable {
        let form: WallpaperForm
        let palette: Palette
        let recipe: WallpaperRecipe
    }

    @ObservationIgnored private var stripRecipes: [StripKey: WallpaperRecipe] = [:]
    /// The strip's images: debounced, low priority, the old image kept until its replacement is ready.
    @ObservationIgnored let strip = WallpaperStripThumbnails()

    // MARK: Saving

    /// The whole file: the recipe with the output, the exports, the desktop record, the history's cursor, the
    /// tones drawn and the palette note.
    var wallpaperDocument: WallpaperDocument {
        WallpaperDocument(recipe: recipe, output: output, export: exportRecord, desktop: desktopRecord,
                          historyCursor: cursor, lastResolved: resolvedTones ?? lastResolved, paletteNote: paletteNote)
    }

    /// The tones this recipe draws with now (nil when it follows a palette that is not there).
    var resolvedTones: [WallpaperResolvedTone]? {
        guard let table = try? ToneTable(recipe: recipe, palette: palette) else { return nil }
        return table.entries.map { WallpaperResolvedTone(id: $0.id, name: $0.name, lab: $0.lab) }
    }

    private func noteChange(pictureChanged: Bool = true) {
        if pictureChanged { pruneSelection() }
        // A closed editor writes nothing (audit 1, S5): its wallpaper may be in Recently deleted.
        guard !closed else { return }
        saved = false
        pendingNotes += 1
        let document = wallpaperDocument
        lastResolved = document.lastResolved
        changes.yield(WallpaperSave(document: document, records: unsent))
        unsent = []
        if let previewPoints { requestPreview(points: previewPoints) }
    }

    /// Writes what is pending now (leaving the editor, closing the window, quitting).
    @discardableResult func flush() async -> String? {
        commit()
        while pendingNotes > 0 { await Task.yield() }
        let failure = await autosaver.flush()
        if failure == nil { saved = true }
        return failure
    }

    // MARK: Preview

    /// The preview's render (tests make it fail).
    @ObservationIgnored var previewRender: (WallpaperRenderKey) async -> CGImage? = { await WallpaperRender.image($0) }
    /// The launch's GPU warm-up, waited for before the first frame renders.
    @ObservationIgnored var warmUp: WallpaperWarmUp = .shared
    /// The sizes laid out last, kept across launches.
    @ObservationIgnored var layout: WallpaperLayoutMemory = .shared
    /// The window's content size when the editor opens, for a first launch with no remembered preview room.
    @ObservationIgnored var windowContent: () -> CGSize? = { WallpaperEditorLayout.keyWindowContent() }

    /// The preview's size in points inside `room` (what the preview view does): the canvas's aspect fitted, less the
    /// crop legend's column when it shows.
    func previewSize(room: CGSize) -> CGSize {
        let legend = output.showCrops && !canvas.others.isEmpty
        let fit = CGSize(width: max(1, room.width - (legend ? M.legendWidth + M.legendGap : 0)), height: room.height)
        return WallpaperDisplay.fit(aspect: canvasPixels, in: fit)
    }

    /// The preview view's room, remembered for the next launch's first frame.
    func notePreviewRoom(_ room: CGSize) { layout.notePreviewRoom(room) }

    /// Before the editor's first frame (opening from home, Make a wallpaper, a new wallpaper, a restore, a launch that
    /// restores the editor): the launch's GPU warm-up finished (waited for, never started twice), then all eleven
    /// strip thumbnails and the preview rendered together. The preview renders at the room remembered from the last
    /// layout; on a very first launch, at the room the window's content size leaves (`WallpaperEditorLayout`).
    func prepareFirstFrame() async {
        await warmUp.wait()
        strip.wallpaper = recipe.id
        var recipes: [WallpaperForm: WallpaperRecipe] = [:]
        for form in WallpaperForm.allCases { recipes[form] = stripRecipe(form) }
        let points = strip.cache.stripSize
        let room = layout.previewRoom ?? WallpaperEditorLayout.previewRoom(
            content: windowContent() ?? CGSize(width: KMetrics.Window.defaultWidth, height: KMetrics.Window.defaultHeight),
            stopsBar: recipe.hasStopsBar)
        requestPreview(points: previewSize(room: room))
        await strip.prepare(recipes, palette: palette, points: points)
        await previewSettled()
    }

    /// Asks for the preview at a size in points. The latest request wins: one render runs at a time, and when it
    /// lands the newest request starts; the image shown stays until its replacement is ready (no flicker).
    func requestPreview(points: CGSize) {
        previewPoints = points
        guard let size = WallpaperDisplay.pixels(points) else { return }
        let key = WallpaperRenderKey(recipe: recipe, palette: palette, size: size, frame: canvas.frame(in: size))
        guard key != wantedKey else { return }
        wantedKey = key
        guard !rendering else { return }
        renderNext()
    }

    private func renderNext() {
        guard let key = wantedKey, key != previewKey else {
            rendering = false
            return
        }
        rendering = true
        Task {
            if let image = await previewRender(key) {
                preview = image
                previewKey = key
                notePreview(succeeded: true)
            } else {
                notePreview(succeeded: false)
                // A failed render is not retried until something changes; with nothing shown yet, a CPU drawing of
                // the colours shows instead of an empty well.
                if preview == nil {
                    preview = WallpaperStripThumbnails.cpuDrawing(key.recipe, palette: key.palette, size: key.size)
                }
                previewKey = key
            }
            renderNext()
        }
    }

    /// Waits until the preview shows the latest request (tests).
    func previewSettled() async {
        while rendering { await Task.yield() }
    }
}

// MARK: Selection, handles, tone picker, stops bar (K3b; doc 10 3.1 to 3.3, 5.5)

/// Where the tone picker opens: next to the element on the preview (screen 84), or over the stops bar's chip. The
/// Selection card's chip and Return open it at the element, so it is never clipped by the inspector.
enum WallpaperPickerAnchor: Equatable {
    case preview, bar
}

extension WallpaperEditorModel {
    var handles: FormHandles? { WallpaperHandleSet.handles(for: recipe.form) }

    /// The tones the recipe draws from, for colours and the picker.
    var toneTable: ToneTable? { try? ToneTable(recipe: recipe, palette: palette) }

    var primary: WallpaperElement? { selection.last }

    /// Handles show while the pointer is over the preview and always while something is selected; H hides them.
    var showsHandles: Bool { handles != nil && handlesVisible && (pointerOverPreview || !selection.isEmpty) }

    /// The map for the preview's canvas (K4b: the output's shape, or the part of the working square a portrait output
    /// or the crops need).
    func viewMap(_ size: CGSize? = nil) -> WallpaperViewMap? {
        guard let size = size ?? previewPoints, size.width > 0, size.height > 0 else { return nil }
        return WallpaperViewMap(display: canvasPixels, view: size, finish: recipe.finish)
    }

    func handleContext(_ size: CGSize? = nil) -> HandleContext? {
        guard let map = viewMap(size) else { return nil }
        return HandleContext(recipe: recipe, table: toneTable, map: map, selection: selection)
    }

    // MARK: Selecting

    func select(_ e: WallpaperElement, extending: Bool = false) {
        if extending {
            if let i = selection.firstIndex(of: e) { selection.remove(at: i) } else { selection.append(e) }
        } else {
            selection = [e]
        }
        if selection.isEmpty { closeTonePicker() }
    }

    func setSelection(_ elements: [WallpaperElement]) {
        var seen = Set<WallpaperElement>()
        selection = elements.filter { recipe.contains($0) && seen.insert($0).inserted }
        if selection.isEmpty { closeTonePicker() }
    }

    /// Esc's first press: the selection (and the tone picker that belongs to it). True when something was selected.
    @discardableResult func clearSelection() -> Bool {
        guard !selection.isEmpty else { return false }
        closeTonePicker()
        selection = []
        return true
    }

    /// After undo, redo or a form switch: elements that are gone leave the selection.
    func pruneSelection() {
        let kept = selection.filter { recipe.contains($0) }
        if kept != selection { selection = kept }
        if selection.isEmpty, tonePicker != nil { tonePicker = nil }
    }

    /// Tab and ⇧Tab: the next or previous element in the form's order, round the ends.
    func selectNext(_ by: Int) { step(through: recipe.tabOrder, by) }

    // MARK: Keyboard focus (K5a, doc 10 5.5)

    /// Tab and ⇧Tab: through the elements in the form's order, then the stops bar (where the form has one), then the
    /// form strip, and round again.
    func tab(_ by: Int) {
        let order = recipe.tabOrder
        let forward = by >= 0
        switch keyFocus {
        case .elements:
            if let current = primary, let i = order.firstIndex(of: current) {
                let next = i + (forward ? 1 : -1)
                if order.indices.contains(next) {
                    selection = [order[next]]
                    return
                }
                forward ? leaveElementsForward() : focusStrip()
            } else if order.isEmpty {
                forward ? leaveElementsForward() : focusStrip()
            } else {
                selection = [forward ? order[0] : order[order.count - 1]]
            }
        case .stopsBar:
            forward ? focusStrip() : focusElements(last: true)
        case .formStrip:
            if forward {
                focusElements(last: false)
            } else if recipe.hasStopsBar {
                focusStopsBar()
            } else {
                focusElements(last: true)
            }
        }
    }

    private func leaveElementsForward() {
        if recipe.hasStopsBar { focusStopsBar() } else { focusStrip() }
    }

    private func focusStopsBar() {
        keyFocus = .stopsBar
        if !(primary?.isSequence ?? false), let first = recipe.elements.first { selection = [first] }
    }

    private func focusStrip() {
        selection = []
        stripCursor = recipe.form
        keyFocus = .formStrip
    }

    private func focusElements(last: Bool) {
        keyFocus = .elements
        let order = recipe.tabOrder
        selection = order.isEmpty ? [] : [last ? order[order.count - 1] : order[0]]
    }

    /// The form strip: ← → move its cursor (no wrap), Return switches to the form under it (one step).
    func moveStripCursor(_ by: Int) {
        let all = WallpaperForm.allCases
        let i = all.firstIndex(of: stripCursor ?? recipe.form) ?? 0
        stripCursor = all[min(max(i + by, 0), all.count - 1)]
    }

    func switchToStripCursor() {
        guard let form = stripCursor, form != recipe.form else { return }
        switchForm(form)
    }

    private func step(through all: [WallpaperElement], _ by: Int) {
        guard !all.isEmpty else { return }
        guard let current = primary, let i = all.firstIndex(of: current) else {
            selection = [by >= 0 ? all[0] : all[all.count - 1]]
            return
        }
        selection = [all[(i + by + all.count) % all.count]]
    }

    // MARK: Gestures on the preview

    /// A drag starts: everything it does is computed from the recipe as it is now.
    func beginDrag() {
        commit()
        dragBase = recipe
        dragSelectionBase = selection
    }

    /// ⌥-drag on a form that adds: the selection copied, the copies selected and dragged.
    func duplicateForDrag() {
        guard let handles, handles.allowsAdding, let base = dragBase else { return }
        var r = base
        let copies = handles.duplicate(selection, into: &r)
        guard !copies.isEmpty else { return }
        live { $0 = r }
        dragBase = recipe
        setSelection(copies)
        dragSelectionBase = selection
    }

    /// The selected elements moved `delta` view points from where the drag began; ⇧ snaps the primary element. A
    /// drag that starts on a handle shown on the preview's edge (its element is off the preview) moves it from the
    /// edge, so it follows the pointer inside (K4).
    /// ⌥ (`alternate`) on a form that does not add moves something else (Rings: a ring's own offset).
    func dragSelection(by delta: CGVector, snap: Bool, alternate: Bool = false, size: CGSize? = nil) {
        guard let handles, let base = dragBase, let ctx = handleContext(size) else { return }
        var startCtx = HandleContext(recipe: base, table: ctx.table, map: ctx.map, selection: dragSelectionBase)
        startCtx.snap = snap
        startCtx.alternate = alternate
        var d = delta
        if let primary = dragSelectionBase.last, let from = handles.position(of: primary, startCtx) {
            let shown = CGPoint(x: min(max(from.x, 0), ctx.map.size.width), y: min(max(from.y, 0), ctx.map.size.height))
            var to = CGPoint(x: shown.x + delta.dx, y: shown.y + delta.dy)
            if snap, !handles.snapsItself {
                let others = base.tabOrder.filter { !dragSelectionBase.contains($0) }
                    .compactMap { handles.position(of: $0, startCtx) }
                to = HandleSnap.snap(start: shown, target: to, centre: ctx.map.centre, others: others)
            }
            d = CGVector(dx: to.x - from.x, dy: to.y - from.y)
        }
        let elements = dragSelectionBase
        var moved = elements
        live { r in
            r = base
            moved = handles.move(elements, by: d, start: base, ctx: startCtx, into: &r)
        }
        if moved != selection { selection = moved }
    }

    func dragKnob(_ knob: HandleKnob, to p: CGPoint, snap: Bool = false, from grab: CGPoint? = nil, size: CGSize? = nil) {
        guard let handles, let base = dragBase, let ctx = handleContext(size) else { return }
        var startCtx = HandleContext(recipe: base, table: ctx.table, map: ctx.map, selection: selection)
        startCtx.grab = grab
        live { r in
            r = base
            handles.dragKnob(knob, to: p, snap: snap, start: base, ctx: startCtx, into: &r)
        }
    }

    /// Double-click on an element: split it (Rings, Stripes); the new half selected. One step.
    func splitElement(_ e: WallpaperElement, size: CGSize? = nil) {
        guard let handles, let ctx = handleContext(size) else { return }
        var added: WallpaperElement?
        apply { added = handles.split(e, ctx, into: &$0) }
        if let added { selection = [added] }
    }

    /// A press on `e` dragged to `p` on a form that selects ranges (Tiles); false when the form moves instead.
    @discardableResult func selectRange(from e: WallpaperElement, to p: CGPoint, size: CGSize? = nil) -> Bool {
        guard let handles, let ctx = handleContext(size), let range = handles.range(from: e, to: p, ctx) else { return false }
        if range != selection { selection = range }
        return true
    }

    /// Tiles' arrows: a single tile moves by one; ⇧ extends the range from its first tile (K4a).
    func stepTiles(dx: Int, dy: Int, extend: Bool) {
        guard let p = recipe.tiles, case .tile(let anchor)? = selection.first, case .tile(let cursor)? = selection.last
        else { return }
        let c = min(max(cursor % p.columns + dx, 0), p.columns - 1), r = min(max(cursor / p.columns + dy, 0), p.rows - 1)
        let next = r * p.columns + c
        selection = extend ? TilesHandles.range(anchor, next, columns: p.columns) : [.tile(next)]
    }

    /// The tiles' overrides cleared ("Reset tiles"), one step.
    func resetTiles() {
        let tiles = selection.compactMap { e -> Int? in if case .tile(let k) = e { k } else { nil } }
        apply { r in r.editTiles { p in for k in tiles { p.overrides[p.tileIndex(k)] = nil } } }
    }

    // MARK: Flow's push brush (K4a; doc 10 4.11, screen 83)

    var brush: WallpaperBrush { WallpaperBrush.session }

    /// A press on the preview with Flow: a stroke starts there.
    func beginStroke(at p: CGPoint) {
        guard recipe.flow != nil else { return }
        commit()
        dragBase = recipe
        stroke = [p]
    }

    /// The pointer moved: a point every 4 pt, and the push drawn live.
    func extendStroke(to p: CGPoint, size: CGSize? = nil) {
        guard var points = stroke, let last = points.last, let base = dragBase, let map = viewMap(size),
              hypot(p.x - last.x, p.y - last.y) >= M.brushPointSpacing else { return }
        points.append(p)
        stroke = points
        let push = strokePush(points, map, simplified: false)
        live { r in
            r = base
            if let push { r.editFlow { $0 = $0.adding(push) } }
        }
    }

    /// Release: the stroke becomes one push (simplified as the engine draws it), one step. False when it was too
    /// short to push (a click).
    @discardableResult func endStroke(size: CGSize? = nil) -> Bool {
        defer {
            stroke = nil
            dragBase = nil
        }
        guard let points = stroke, let base = dragBase, let map = viewMap(size) else { return false }
        let push = strokePush(points, map, simplified: true)
        live { r in
            r = base
            if let push { r.editFlow { $0 = $0.adding(push) } }
        }
        commit()
        return push != nil
    }

    /// Esc during a stroke: the stroke is dropped, nothing changes.
    @discardableResult func cancelStroke() -> Bool {
        guard stroke != nil, let base = dragBase else { return false }
        live { $0 = base }
        commit()
        stroke = nil
        dragBase = nil
        return true
    }

    /// The stroke's points as a push with the brush's size and strength; nil under two points.
    func strokePush(_ points: [CGPoint], _ map: WallpaperViewMap, simplified: Bool) -> FlowPush? {
        let w = points.map(map.working)
        let kept = simplified ? FlowPush.stroke(w) : w
        guard kept.count >= FlowPush.pointRange.lowerBound else { return nil }
        return FlowPush(points: kept, radius: brush.size / M.referencePoints, strength: brush.strength)
    }

    /// Scroll over the preview with Flow: the brush size, or (⌥) its strength.
    func scrollBrush(steps: Double, strength: Bool) {
        if strength {
            brush.strength = min(max(brush.strength + steps * M.brushStrengthScrollStep, M.brushStrengthRange.lowerBound),
                                 M.brushStrengthRange.upperBound)
        } else {
            brush.size = min(max(brush.size + steps * M.brushSizeScrollStep, M.brushSizeRange.lowerBound),
                             M.brushSizeRange.upperBound)
        }
    }

    /// "Clear pushes": every push gone, one step.
    func clearPushes() { apply { $0.editFlow { $0 = $0.cleared() } } }

    /// The drag ends: one step.
    func endDrag() {
        dragBase = nil
        commit()
    }

    /// Arrow keys: 1 pt, ⇧ 10 pt, in view points. A run of presses is one step (committed on key up).
    func nudge(dx: CGFloat, dy: CGFloat) {
        guard let handles, !selection.isEmpty, let ctx = handleContext() else { return }
        let elements = selection
        var moved = elements
        live { r in
            let now = HandleContext(recipe: r, table: ctx.table, map: ctx.map, selection: elements)
            moved = handles.move(elements, by: CGVector(dx: dx, dy: dy), start: r, ctx: now, into: &r)
        }
        if moved != selection { selection = moved }
    }

    /// Scroll over a selected element: its main size, or (⌥) its softness. The run is one step when it ends.
    func scrollSelection(steps: Double, softness: Bool, ended: Bool) {
        scroll(selection, steps: steps, softness: softness, ended: ended)
    }

    /// Scroll on what the form says it changes there (Radial: the radius over the centre or the ellipse).
    func scroll(_ targets: [WallpaperElement], steps: Double, softness: Bool, ended: Bool) {
        guard let handles, !targets.isEmpty else { return }
        if steps != 0 { live { handles.scroll(targets, steps: steps, softness: softness, into: &$0) } }
        if ended { commit() }
    }

    /// Double-click on empty preview: an element there, where the form adds them.
    func addElement(at p: CGPoint, size: CGSize? = nil) {
        guard let handles, handles.allowsAdding, let ctx = handleContext(size) else { return }
        var added: WallpaperElement?
        apply { added = handles.add(at: p, ctx, into: &$0) }
        if let added { selection = [added] }
    }

    /// ⌥-click on a grid line: a row or column there. The selection clears (points renumber).
    func insertLine(_ hit: HandleLineHit) {
        guard let handles else { return }
        var done = false
        apply { done = handles.insert(at: hit, into: &$0) }
        if done { selection = [] }
    }

    /// Elements inside a selection box (view points).
    func elements(in rect: CGRect, size: CGSize? = nil) -> [WallpaperElement] {
        guard let handles, handles.allowsMany, let ctx = handleContext(size) else { return [] }
        return recipe.tabOrder.filter { e in handles.position(of: e, ctx).map(rect.contains) ?? false }
    }

    /// Aurora's Bring forward (+1) and Send back (-1): the shape swaps with its neighbour; the selection follows.
    func moveShape(_ i: Int, by: Int) {
        guard let a = recipe.aurora, a.shapes.indices.contains(i), a.shapes.indices.contains(i + by) else { return }
        apply { $0.editAurora { $0.shapes.swapAt(i, i + by) } }
        selection = [.shape(i + by)]
    }

    // MARK: Removing

    /// What ⌫ would take: a node stands for its band.
    private var removable: [WallpaperElement] {
        var seen = Set<WallpaperElement>()
        return selection.map(\.owner).filter { seen.insert($0).inserted }
    }

    var canRemoveSelection: Bool { canRemove(removable) }

    /// K5a: whether ⌫ would remove these elements (VoiceOver's Remove asks for one element).
    func canRemove(_ elements: [WallpaperElement]) -> Bool {
        guard !elements.isEmpty else { return false }
        if elements.allSatisfy(\.isSequence) {
            return recipe.elements.count - elements.count >= recipe.minimumElements
        }
        return handles?.canRemove(elements, recipe) ?? false
    }

    /// ⌫ and the card's Remove: never below the form's minimum.
    func removeSelection() {
        guard canRemoveSelection else { return }
        let elements = removable
        closeTonePicker()
        if elements.allSatisfy(\.isSequence) {
            apply { WallpaperSequence.remove(elements, in: &$0) }
        } else if let handles {
            apply { _ = handles.remove(elements, into: &$0) }
        }
        selection = []
    }

    // MARK: Tones (doc 10 3.2)

    /// The tone slots of the selection.
    var selectedTones: [ToneRef] { selection.compactMap(tone(of:)) }

    /// An element's tone; a tile without its own falls back to the pattern's.
    func tone(of e: WallpaperElement) -> ToneRef? {
        if let t = recipe.tone(of: e) { return t }
        guard case .tile(let k) = e, let p = recipe.tiles, let table = toneTable else { return nil }
        return p.tone(of: p.tileIndex(k), tones: table, seed: recipe.seed)
    }

    /// 1 to 9: the palette's tone at that position for every selected element (one step); mixes and adjustments
    /// stay, a custom colour goes, and the picker shows its Palette tab.
    func assignTone(position: Int) {
        guard let table = toneTable, let entry = table.entries[safe: position - 1], !selection.isEmpty else { return }
        let elements = selection
        let fallback = Dictionary(elements.map { ($0, tone(of: $0)) }, uniquingKeysWith: { a, _ in a })
        let live = tonePicker != nil
        let change: (inout WallpaperRecipe) -> Void = { r in
            for e in elements {
                r.editTone(of: e, fallback: fallback[e] ?? nil) {
                    $0.tone = entry.id
                    $0.lightness = entry.lab.L
                    $0.custom = nil
                }
            }
        }
        tonePickerTab = .palette
        // In the picker every change is live and closing it is the step; otherwise the key is the step.
        if live { self.live(change) } else { apply(change) }
    }

    /// A change in the tone picker to every selected element, live; closing the picker makes it one step.
    func editTones(_ change: @escaping (inout ToneRef) -> Void) {
        let elements = selection
        let fallback = Dictionary(elements.map { ($0, tone(of: $0)) }, uniquingKeysWith: { a, _ in a })
        live { r in for e in elements { r.editTone(of: e, fallback: fallback[e] ?? nil, change) } }
    }

    /// A Palette tab change: a custom slot first goes back to its nearest palette tone, then takes the change.
    func editPaletteTones(_ change: @escaping (inout ToneRef) -> Void) {
        let back = Dictionary(selection.compactMap { e in backToPalette(e).map { (e, $0) } }, uniquingKeysWith: { a, _ in a })
        let elements = selection
        let fallback = Dictionary(elements.map { ($0, tone(of: $0)) }, uniquingKeysWith: { a, _ in a })
        live { r in
            for e in elements {
                r.editTone(of: e, fallback: fallback[e] ?? nil) { ref in
                    if ref.isCustom, let b = back[e] { ref = b }
                    change(&ref)
                }
            }
        }
    }

    func openTonePicker(_ anchor: WallpaperPickerAnchor) {
        // Radial's centre and focal point have no tone slot.
        guard !selection.isEmpty, !selectedTones.isEmpty else { return }
        commit()
        tonePickerTab = selectedTones.first?.isCustom == true ? .custom : .palette
        tonePicker = anchor
    }

    // MARK: Custom colours (doc 10 3.2)

    /// The colour an element draws with now (palette tone, mix and adjustments, or its custom colour), as OKLCH.
    func resolvedColour(of e: WallpaperElement) -> OKLCH? {
        guard let ref = tone(of: e), let table = toneTable else { return nil }
        return OKLCH(table.resolve(ref).lab)
    }

    /// The Custom tab's colour: the first selected element's, so switching to Custom changes nothing. A custom
    /// slot shows its colour as set (a value past the gamut stays where it was put; only the render maps it).
    var customColour: OKLCH? {
        guard let first = selection.first else { return nil }
        return tone(of: first)?.custom ?? resolvedColour(of: first)
    }

    /// The first selected element's opacity, as the Custom tab shows it.
    var customOpacity: Double { selectedTones.first?.opacity ?? 1 }

    /// A Custom tab change: every selected element takes the shown colour with `change` applied, live.
    func editCustom(_ change: (inout OKLCH) -> Void) {
        guard var c = customColour else { return }
        change(&c)
        let colour = c
        editTones { $0 = $0.customised(colour) }
    }

    /// The Custom tab's Opacity: the shown colour, at this opacity, for every selected element.
    func setCustomOpacity(_ opacity: Double) {
        guard let c = customColour else { return }
        editTones { r in
            r = r.customised(c)
            r.opacity = min(max(opacity, 0), 1)
        }
    }

    /// The Custom tab's colour field: hex, rgb(), hsl(), oklch() or a pasted colour (the Seed door's parser). False,
    /// and nothing changes, when the text is not a colour.
    @discardableResult
    func setCustom(text: String) -> Bool {
        guard let c = SeedColourParser.parse(text)?.colour else { return false }
        editCustom { $0 = c }
        return true
    }

    /// Back to palette tone: each selected element on the palette tone nearest its colour by OKLab distance, with
    /// no mix or adjustments; the picker shows its Palette tab.
    func backToPaletteTone() {
        let back = Dictionary(selection.compactMap { e in backToPalette(e).map { (e, $0) } }, uniquingKeysWith: { a, _ in a })
        let elements = selection
        let fallback = Dictionary(elements.map { ($0, tone(of: $0)) }, uniquingKeysWith: { a, _ in a })
        live { r in
            for e in elements { r.editTone(of: e, fallback: fallback[e] ?? nil) { ref in if let b = back[e] { ref = b } } }
        }
        tonePickerTab = .palette
    }

    /// The palette slot nearest an element's custom colour; nil for a palette slot.
    private func backToPalette(_ e: WallpaperElement) -> ToneRef? {
        guard let ref = tone(of: e), ref.isCustom, let table = toneTable else { return nil }
        return ToneRef.nearest(to: table.resolve(ref).lab, in: table)
    }

    /// Return and the Selection card's chip: next to the element on the preview when it has a handle there, else
    /// over its chip on the stops bar, else at the preview's top right.
    func openTonePickerFromKeyboard() {
        guard let primary else { return }
        if let handles, let ctx = handleContext(), handles.position(of: primary, ctx) != nil {
            openTonePicker(.preview)
        } else if recipe.hasStopsBar {
            openTonePicker(.bar)
        } else {
            openTonePicker(.preview)
        }
    }

    func closeTonePicker() {
        guard tonePicker != nil else { return }
        tonePicker = nil
        commit()
    }

    // MARK: The stops bar (doc 10 3.3)

    /// Dragging a stop along the bar (live; the selection follows it as the stops reorder).
    func dragStop(_ i: Int, to position: Double) {
        var landed = i
        live { landed = WallpaperSequence.moveStop(i, to: position, in: &$0) }
        selection = [.stop(landed)]
    }

    /// Dragging a midpoint diamond (live).
    func dragMidpoint(_ i: Int, to m: Double) {
        live { WallpaperSequence.setMidpoint(i, m, in: &$0) }
    }

    /// Dragging a chip of an element sequence to another slot (live; the selection follows it).
    func dragElement(_ e: WallpaperElement, toSlot slot: Int) {
        var landed = e.index
        live { landed = WallpaperSequence.reorder(e.index, to: slot, in: &$0) }
        selection = [e.with(index: landed)]
    }

    /// The end of a bar drag: one step.
    func endBarDrag() { commit() }

    /// A click on empty bar: a stop (or an element) there, selected.
    func addOnBar(at x: Double) {
        var added: Int?
        if recipe.sequenceKind == .stops {
            apply { added = WallpaperSequence.addStop(at: x, in: &$0) }
            if let added { selection = [.stop(added)] }
        } else if let kind = recipe.elements.first {
            apply { added = WallpaperSequence.addElement(at: x, in: &$0) }
            if let added { selection = [kind.with(index: added)] }
        }
    }

    /// A chip dragged off the bar: that element goes (not below the minimum), as one step with the drag.
    func tearOff(_ e: WallpaperElement) {
        guard recipe.elements.count > recipe.minimumElements else { return }
        live { WallpaperSequence.remove([e], in: &$0) }
        selection = []
        commit()
    }

    func distributeStops() { apply { WallpaperSequence.distribute(&$0) } }

    func reverseSequence() {
        apply { WallpaperSequence.reverse(&$0) }
        let n = recipe.elements.count
        // A selection left from before (an index past the end) is dropped, never mirrored to a negative index.
        selection = selection.compactMap { e in
            guard e.isSequence else { return e }
            return (0..<n).contains(e.index) ? e.with(index: n - 1 - e.index) : nil
        }
    }

    func setEasing(_ i: Int, _ e: Easing) { apply { WallpaperSequence.setEasing(i, e, in: &$0) } }

    /// ← → on the bar: the previous or next element of the sequence.
    func selectAdjacent(_ by: Int) {
        let all = recipe.elements
        if let p = primary?.owner, !p.isSequence || !all.contains(p) {
            if let first = by >= 0 ? all.first : all.last { selection = [first] }
            return
        }
        if let p = primary?.owner, p != primary { selection = [p] }
        step(through: all, by)
    }

    /// ⌥← ⌥→ on the bar: the selected stop 1% along (one step per press).
    func nudgeStop(_ by: Double) {
        guard case .stop(let i)? = primary, let stop = recipe.stops[safe: i] else { return }
        var landed = i
        apply { landed = WallpaperSequence.moveStop(i, to: stop.position + by, in: &$0) }
        selection = [.stop(landed)]
    }
}

/// Flow's push brush (K4a): its size (pt at 1440) and strength, kept for the session; each push stores its own.
@MainActor @Observable final class WallpaperBrush {
    static let session = WallpaperBrush()

    var size = KMetrics.Wallpaper.brushSizeDefault
    var strength = KMetrics.Wallpaper.brushStrengthDefault
}

// MARK: Output (K4b; doc 10 5 and 5.1, screens 86 and 91)

/// A toast shown over the preview, with its action.
struct WallpaperShownToast: Identifiable {
    let id = UUID()
    let toast: WallpaperToast
    let action: (() -> Void)?
}

extension WallpaperEditorModel {
    /// The chosen output's size (All displays: the main display's).
    var outputSize: WallpaperSize { WallpaperOutputs.previewSize(output.target, screens, fallback: display) }

    /// What the preview shows: the output's shape, widened by a portrait output and the crops of other sizes.
    var canvas: WallpaperCanvas { WallpaperCanvas.make(output: output, screens: screens, fallback: display) }

    /// The canvas in output pixels (its long side the output's): the map's frame.
    var canvasPixels: WallpaperSize { canvas.renderAspect(long: max(outputSize.width, outputSize.height)) }

    /// The export's colour: Display P3 only when the working gamut is P3 and the palette has a tone outside sRGB.
    var exportColorSpace: WallpaperColorSpace {
        WallpaperExportColour.space(workingGamut: workingGamut(), table: try? ToneTable(recipe: recipe, palette: palette))
    }

    /// The header button's label (screens 86, 91).
    var outputLabel: (name: String, detail: String) { WallpaperOutputs.label(output.target, screens, fallback: display) }

    /// Shows a toast over the preview for 4 s. Audit 2, I42: as the window's toasts, hovering it pauses its time
    /// and leaving resumes it with the time it had left, so its button can be reached. Decided: a problem toast, as
    /// the window's error toasts, stays until its close button, its own button or a newer toast.
    func show(_ toast: WallpaperToast, action: (() -> Void)? = nil) {
        let shown = WallpaperShownToast(toast: toast, action: action)
        // Audit 4, A19: spoken as the window's toasts are, a problem at high priority.
        KAnnounce.post(ToastCenter.Content.wallpaper(toast).spoken, high: toast.kind == .problem)
        self.toast = shown
        guard toast.kind != .problem else {
            toastTimer.stop()
            return
        }
        toastTimer.start(shown.id, for: toastLifetime) { [weak self] in
            if self?.toast?.id == shown.id { self?.toast = nil }
        }
    }

    /// The toast's close button.
    func closeToast() {
        toastTimer.stop()
        toast = nil
    }

    /// The pointer came over the toast (true) or left it (false).
    func hoverToast(_ over: Bool) {
        guard let id = toast?.id else { return }
        if over { toastTimer.pause(id) } else { toastTimer.resume(id) }
    }
}

/// One change for autosave: the document and the history steps made since the last.
struct WallpaperSave: Sendable {
    let document: WallpaperDocument
    let records: [WallpaperHistoryRecord]
}

/// The tone picker's two tabs (doc 10 3.2).
enum WallpaperToneTab: String, Hashable, Sendable, CaseIterable {
    case palette, custom

    var title: String { self == .palette ? "Palette" : "Custom" }
}

/// Audit 2, I42: one toast's time, paused while hovered and resumed with what it had left (ToastCenter's rule).
@MainActor final class PausableToastTimer {
    private var id: UUID?
    private var remaining: Duration = .zero
    private var startedAt: ContinuousClock.Instant?
    private var task: Task<Void, Never>?
    private var done: (() -> Void)?

    func start(_ id: UUID, for lifetime: Duration, done: @escaping () -> Void) {
        task?.cancel()
        self.id = id
        self.done = done
        remaining = lifetime
        run()
    }

    func pause(_ id: UUID) {
        guard id == self.id, let startedAt else { return }
        task?.cancel()
        task = nil
        remaining = max(.zero, remaining - startedAt.duration(to: .now))
        self.startedAt = nil
    }

    func resume(_ id: UUID) {
        guard id == self.id, startedAt == nil else { return }
        run()
    }

    var isPaused: Bool { id != nil && startedAt == nil }
    /// A toast's time is running (or paused).
    var isRunning: Bool { id != nil }

    /// Audit 2, I42 (decided): a toast that stays until closed has no time.
    func stop() {
        task?.cancel()
        task = nil
        id = nil
        startedAt = nil
        done = nil
    }

    private func run() {
        startedAt = .now
        let wait = remaining
        task = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self else { return }
            self.startedAt = nil
            self.id = nil
            self.done?()
        }
    }
}
