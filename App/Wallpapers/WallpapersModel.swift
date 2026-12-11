import AppKit
import CoreGraphics
import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaWallpaper
import Observation

/// Where a new wallpaper's or a palette change's palette comes from: Your library, or the Library (made a Your
/// library palette when chosen, reusing a copy already there).
enum WallpaperPaletteSource: Hashable, Sendable {
    case yours(UUID)
    case library(String)
}

/// One palette offered in the palette menu (screen 90) or on the empty state (89).
struct WallpaperPaletteChoice: Identifiable, Hashable, Sendable {
    let source: WallpaperPaletteSource
    let name: String
    let hex: [String]
    /// The right-hand detail: "this window", "tab 2", "2 h", "Unsorted", "kp-0117".
    let detail: String
    var id: WallpaperPaletteSource { source }
}

/// The palette menu's lists (screen 90).
struct WallpaperPaletteMenuLists: Hashable, Sendable {
    var open: [WallpaperPaletteChoice] = []
    var recent: [WallpaperPaletteChoice] = []
    /// The two most recent of Your library not listed above.
    var yourLibrary: [WallpaperPaletteChoice] = []
    /// Every Your library palette (All palettes…), newest first.
    var allYours: [WallpaperPaletteChoice] = []
    /// Every library palette (Browse the library…), in catalog order.
    var library: [WallpaperPaletteChoice] = []

    /// Search: matches in Your library, then the Library (case- and accent-insensitive).
    static func filter(_ choices: [WallpaperPaletteChoice], _ text: String) -> [WallpaperPaletteChoice] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return choices }
        let needle = CommandPaletteModel.fold(q)
        return choices.filter { CommandPaletteModel.fold($0.name).contains(needle) }
    }
}

/// One of the empty state's three cards (screen 89).
struct WallpaperStartCard: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case mesh, aurora, pick }
    let kind: Kind
    let title: String
    let description: String
    let meta: String
    let choice: WallpaperPaletteChoice?
    /// The palette drawn in the thumbnail.
    let palette: Palette?
    var id: Kind { kind }

    var form: WallpaperForm? {
        switch kind {
        case .mesh: .mesh
        case .aurora: .aurora
        case .pick: nil
        }
    }
}

/// Wallpapers in one window (doc 10 2): home's list and selection (screens 85, 89), the empty state's cards, the
/// palette menu's lists (90), and the editor open in this window.
@Observable @MainActor final class WallpapersModel {
    /// The empty state's Aurora card: Alpine dawn (doc 10 6; screen 89).
    static let auroraLibraryID = "kp-0117"

    let store: WallpaperStore
    let palettes: PaletteStore
    @ObservationIgnored let catalog: LibraryCatalog?
    /// Makes a Your library palette from a library one (the factory).
    @ObservationIgnored var fromLibrary: (String) async throws -> UUID = { id in
        throw StoreError.notFound(UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))
    }
    @ObservationIgnored var seedSource: () -> UInt64 = { UInt64.random(in: 0 ... .max) }
    /// K6: the model that names new wallpapers (nil without it, or with the built-in words forced), its 1 s, and
    /// the running request (tests wait on it).
    /// Never the real model in a test host: tests that want one give a fake.
    @ObservationIgnored var namer: (any WallpaperNamer)? = AppServices.isTesting ? nil : WallpaperNames.preferredNamer(
        forceKeyword: UserDefaults.standard.bool(forKey: WallpaperDescribers.forceKeywordDefaultsKey))
    @ObservationIgnored var nameDeadline = WallpaperNames.modelDeadline
    @ObservationIgnored private(set) var naming: Task<Void, Never>?
    /// The main display: a new Mesh's frame (doc 10 7.2).
    @ObservationIgnored var displaySize: () -> WallpaperSize = { WallpaperDisplay.mainPixelSize() }
    @ObservationIgnored var now: () -> Date = Date.init
    /// A wallpaper or palette was written: the sidebar's count and the lists reload.
    @ObservationIgnored var onChange: () -> Void = {}
    /// An open editor's autosave landed (audit 1, S7): other windows reload, this one does not. Nil: `onChange`.
    @ObservationIgnored var onAutosaved: (() -> Void)?
    @ObservationIgnored var onError: (String) -> Void = { _ in }

    private(set) var entries: [WallpaperEntry] = []
    /// The palettes the wallpapers follow, by id (nil entries could not be read).
    private(set) var documents: [UUID: PaletteDocument] = [:]
    private(set) var loaded = false
    var selection: UUID? { didSet { if selection != oldValue { prepareInspector() } } }
    /// Audit 4, A17: the home grid's live column count (more on a large display), which the arrow keys follow.
    var gridColumns = KMetrics.Wallpaper.columns
    /// The open editor; K5's delete closes it.
    var editor: WallpaperEditorModel?
    /// Wallpapers home's own history (audit 1, S11): delete, duplicate, and rename, freeze, follow and Reset form on a
    /// card. Kept while the window lives, so leaving home and coming back keeps it.
    var homeUndo: [WallpaperHomeStep] = []
    /// Audit 1, S21 and S24: the wallpaper `show` is opening, and who waits for it.
    @ObservationIgnored private(set) var openingID: UUID?
    @ObservationIgnored private var showWaiters: [CheckedContinuation<Void, Never>] = []
    var homeRedo: [WallpaperHomeStep] = []
    /// Rename in a wallpaper menu: the name field that opens (K5).
    var renameRequest: WallpaperRenameRequest?
    /// A name field is open: screen 61's hint pill shows.
    var renamingField = false
    /// Audit 2, I76: counts the renames that ended, so the page that had the keys takes them back.
    var renameEnded = 0
    /// Change palette… in a menu: the editor of this wallpaper opens its palette menu.
    var paletteMenuRequest: UUID?
    /// The wallpaper this window was asked to open and could not read.
    private(set) var openFailed: UUID?
    /// The empty state's cards, in order: Mesh, Aurora, Pick a palette.
    private(set) var startCards: [WallpaperStartCard] = []
    /// The three strips in Pick a palette's box.
    private(set) var pickStrips: [[String]] = []

    /// K4b: Export, Export again and Set as desktop (doc 10 5.2).
    @ObservationIgnored var outputs: WallpaperOutputService
    /// The window's toasts (Saved, and Set as desktop from home).
    @ObservationIgnored var windowToast: (WallpaperToast, (() -> Void)?) -> Void = { _, _ in }
    /// What is running and has taken longer than 300 ms: its button shows progress.
    var busy: WallpaperBusy?
    /// Something is running (the buttons wait).
    private(set) var running: WallpaperBusy?
    /// Screen 35's pattern: the export folder can't be written.
    var folderError: WallpaperFolderError?
    @ObservationIgnored var folderErrorRetry: (() -> Void)?

    init(store: WallpaperStore, palettes: PaletteStore, catalog: LibraryCatalog?) {
        self.store = store
        self.palettes = palettes
        self.catalog = catalog
        outputs = WallpaperOutputService(desktopRoot: store.folder)
        // Audit 1, S25: a display plugged in or out reaches the open editor (output menu, preview shape, crops).
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: nil
        ) { [weak self] _ in
            Task { @MainActor in self?.screensChanged() }
        }
    }

    deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    @ObservationIgnored private nonisolated(unsafe) var screenObserver: NSObjectProtocol?

    /// The displays changed: the open editor reads them again.
    func screensChanged() {
        editor?.screens = outputs.screens()
    }

    func setRunning(_ b: WallpaperBusy?) { running = b }
    /// The latest export or Set as desktop started in this window (audit 6, S2).
    @ObservationIgnored var runToken = 0

    var isEmpty: Bool { loaded && entries.isEmpty }

    var selected: WallpaperEntry? { entries.first { $0.id == selection } }

    func palette(for recipe: WallpaperRecipe) -> Palette? { documents[recipe.paletteID]?.palette }

    /// A palette read again (it was saved elsewhere): thumbnails draw its new tones.
    func setDocument(_ doc: PaletteDocument) { documents[doc.id] = doc }

    func paletteName(for recipe: WallpaperRecipe) -> String? { documents[recipe.paletteID]?.name }

    /// "Mesh · Fuji dawn".
    func formLine(for recipe: WallpaperRecipe) -> String {
        paletteName(for: recipe).map { "\(recipe.form.title) · \($0)" } ?? recipe.form.title
    }

    /// "7 wallpapers, each made only from its palette's tones."
    var subtitle: String {
        let n = entries.count
        return "\(n) \(n == 1 ? "wallpaper" : "wallpapers"), each made only from its palette’s tones."
    }

    // MARK: Loading

    func reload(session: PaletteSession? = nil) async {
        let listing = await store.list()
        var docs: [UUID: PaletteDocument] = [:]
        for id in Set(listing.entries.map(\.recipe.paletteID)) {
            if let doc = try? await palettes.load(id) { docs[id] = doc }
        }
        // The rows home shows first are drawn before it does.
        await prepareCards(listing.entries, documents: docs, through: Self.firstRows * KMetrics.Wallpaper.columns)
        entries = listing.entries
        documents = docs
        if selection == nil || !entries.contains(where: { $0.id == selection }) { selection = entries.first?.id }
        loaded = true
        if entries.isEmpty { await loadStartCards(session: session) }
    }

    // MARK: Sources

    /// The open palette (doc 10 6, K3): this window's tab's palette; if none, the most recently edited in Your
    /// library; if none, the first Starting point.
    func openPalette(session: PaletteSession?) async -> WallpaperPaletteSource? {
        if let id = session?.lastPaletteID, await palettes.contains(id) { return .yours(id) }
        if let newest = await palettes.list().summaries.max(by: { $0.modified < $1.modified }) { return .yours(newest.id) }
        return startingPoints.first.map { .library($0) }
    }

    /// The library's Starting points, in collection order.
    var startingPoints: [String] {
        guard let catalog else { return [] }
        return StartModel.startingPoints(in: catalog, count: Int.max).map(\.libraryID)
    }

    /// A choice for a source: its name, strip and detail.
    func choice(_ source: WallpaperPaletteSource, detail: String? = nil) async -> WallpaperPaletteChoice? {
        switch source {
        case .yours(let id):
            guard let doc = try? await palettes.load(id) else { return nil }
            return WallpaperPaletteChoice(source: source, name: doc.name, hex: Self.hex(doc.palette),
                                          detail: detail ?? "Your library")
        case .library(let id):
            guard let entry = catalog?.entry(id: id) else { return nil }
            return WallpaperPaletteChoice(source: source, name: entry.file.name, hex: entry.srgbHex,
                                          detail: detail ?? "Library, \(id)")
        }
    }

    /// The palette itself, for thumbnails before anything is created.
    func palette(_ source: WallpaperPaletteSource) async -> Palette? {
        switch source {
        case .yours(let id): try? await palettes.load(id).palette
        case .library(let id): catalog?.palette(id: id)
        }
    }

    /// "#RRGGBB" per displayed tone.
    static func hex(_ palette: Palette) -> [String] { palette.displayed.tones.map(\.hex) }

    /// The Your library palette for a source: itself, or a library palette's copy (one already in Your library, or
    /// a new one).
    func resolve(_ source: WallpaperPaletteSource) async -> UUID? {
        switch source {
        case .yours(let id): return id
        case .library(let libraryID):
            let summaries = await palettes.list().summaries
            if let copy = summaries.filter({ $0.libraryOrigin == libraryID }).max(by: { $0.modified < $1.modified }) {
                return copy.id
            }
            do {
                let id = try await fromLibrary(libraryID)
                onChange()
                return id
            } catch {
                onError(LibraryInspector.addFailed)
                return nil
            }
        }
    }

    // MARK: Empty state (89)

    func loadStartCards(session: PaletteSession?) async {
        var cards: [WallpaperStartCard] = []
        let open = await openPalette(session: session)
        let openIsTab = open.map { $0 == .yours(session?.lastPaletteID ?? UUID()) } ?? false
        var meshChoice: WallpaperPaletteChoice?
        if let open {
            meshChoice = await choice(open)
            if let c = meshChoice {
                let where_ = openIsTab ? "open now" : (open.isLibrary ? "Library" : "Your library")
                meshChoice = WallpaperPaletteChoice(source: c.source, name: c.name, hex: c.hex,
                                                    detail: "\(c.name) · \(where_)")
            }
        }
        cards.append(WallpaperStartCard(
            kind: .mesh, title: "Mesh from \(meshChoice?.name ?? "the open palette")",
            description: "The open palette as a soft fabric of colour. Ready in one click.",
            meta: meshChoice?.detail ?? "", choice: meshChoice, palette: await open.asyncMap(palette)))

        let aurora: WallpaperPaletteSource? = catalog?.entry(id: Self.auroraLibraryID) != nil
            ? .library(Self.auroraLibraryID) : startingPoints.dropFirst().first.map { .library($0) }
        var auroraChoice: WallpaperPaletteChoice?
        if let aurora, let c = await choice(aurora), case .library(let id) = aurora {
            auroraChoice = WallpaperPaletteChoice(source: c.source, name: c.name, hex: c.hex,
                                                  detail: "\(c.name) · Library, \(id)")
        }
        cards.append(WallpaperStartCard(
            kind: .aurora, title: "Aurora from \(auroraChoice?.name ?? "a library palette")",
            description: "A library palette as soft light over a dark ground.",
            meta: auroraChoice?.detail ?? "", choice: auroraChoice, palette: await aurora.asyncMap(palette)))

        cards.append(WallpaperStartCard(
            kind: .pick, title: "Pick a palette",
            description: "Any palette from Your library or the Library, then any of the eleven forms.",
            meta: "Your library · Library", choice: nil, palette: nil))
        startCards = cards

        // Pick a palette's box: the two palettes above and a third Starting point.
        var strips = [meshChoice?.hex, auroraChoice?.hex].compactMap { $0 }
        for id in startingPoints where strips.count < 3 {
            guard let hex = catalog?.entry(id: id)?.srgbHex, !strips.contains(hex) else { continue }
            strips.append(hex)
        }
        pickStrips = strips
    }

    // MARK: Creating

    /// A new wallpaper of `form` from a palette (K6, doc 10 5.6): named "<palette's last word> <form noun>" ("Dawn
    /// fabric"), " 2" and on past a name in use; on macOS 26 with the model, a model name replaces it if it comes
    /// within 1 s and the wallpaper has not been renamed by then.
    func create(form: WallpaperForm, from source: WallpaperPaletteSource) async -> UUID? {
        guard let id = await resolve(source) else { return nil }
        do {
            let doc = try await palettes.load(id)
            var recipe = try WallpaperRecipe.makeDefault(form: form, palette: doc.palette, seed: seedSource(),
                                                         aspect: WallpaperDisplay.aspect(displaySize()))
            recipe.paletteID = doc.id
            let taken = await store.list().entries.map(\.recipe.name)
            recipe.name = WallpaperNames.numbered(WallpaperNames.rule(palette: doc.name, form: form), taken: taken)
            // A new wallpaper is for the main display (doc 10 5).
            // K5: its colours are known from the start, in case the palette goes before it is edited.
            let resolved = (try? ToneTable(recipe: recipe, palette: doc.palette))?.entries
                .map { WallpaperResolvedTone(id: $0.id, name: $0.name, lab: $0.lab) }
            let entry = try await store.create(recipe, output: WallpaperOutput(target: outputs.mainTarget()),
                                               lastResolved: resolved)
            onChange()
            selection = entry.id
            suggestName(entry.id, ruleName: recipe.name, palette: doc.name, form: form,
                        tones: (resolved ?? []).compactMap(\.name), taken: taken)
            return entry.id
        } catch {
            onError("Couldn’t make the wallpaper")
            return nil
        }
    }

    /// The model's name for a new wallpaper, when it comes within 1 s: it replaces the rule's name if the
    /// wallpaper still has it (not renamed meanwhile). In the open editor it is a step, so ⌘Z gives the rule's name
    /// back.
    private func suggestName(_ id: UUID, ruleName: String, palette: String, form: WallpaperForm, tones: [String],
                             taken: [String]) {
        guard let namer else { return }
        let deadline = nameDeadline
        naming = Task { [weak self] in
            guard let raw = await WallpaperNames.modelName(namer, palette: palette, form: form, tones: tones,
                                                           deadline: deadline),
                  let self else { return }
            let name = WallpaperNames.numbered(raw, taken: taken)
            // Audit 1, S24: an editor opening on it takes the name as a step, once it is open; a write to the store
            // now would be overwritten by its first save.
            await self.waitWhileOpening(id)
            if let editor = self.editor, editor.recipe.id == id {
                if editor.recipe.name == ruleName { editor.rename(name) }
                return
            }
            do {
                let entry = try await self.store.change(id) { doc in
                    if doc.recipe.name == ruleName { doc.recipe.name = name }
                }
                if entry.recipe.name == name { await self.changed() }
            } catch {
                // The wallpaper went meanwhile: nothing to name.
            }
        }
    }

    /// ⌘N on home and the empty state's first card: a Mesh from the open palette, opened in the editor.
    func newFromOpenPalette(in session: PaletteSession) async {
        guard let source = await openPalette(session: session),
              let id = await create(form: .mesh, from: source) else { return }
        session.destination = .wallpaper(id)
    }

    // MARK: Thumbnails ready on the first frame

    /// The thumbnail cache (tests give their own).
    @ObservationIgnored var thumbnails: WallpaperThumbnails = .shared
    /// The strip's render for editors opened here (tests count it and make it fail).
    @ObservationIgnored var stripRender: ((WallpaperRenderKey, TaskPriority) async -> CGImage?)?
    /// The preview's render for editors opened here (tests make it fail).
    @ObservationIgnored var previewRender: ((WallpaperRenderKey) async -> CGImage?)?
    /// The launch's GPU warm-up an opening waits for (tests give their own).
    @ObservationIgnored var warmUp: WallpaperWarmUp = .shared
    /// The sizes kept across launches (tests give one on their own defaults).
    @ObservationIgnored var layout: WallpaperLayoutMemory = .shared
    /// How long the last opening spent drawing its first frame (waiting for the warm-up, the strip and the preview).
    @ObservationIgnored private(set) var lastOpenCost: Duration = .zero

    /// Rows of home's grid drawn before it shows: what a window of the usual height shows, and one more.
    static let firstRows = 4

    /// The card keys of home's grid positions up to `through` (the New wallpaper card is position 0), at the size the
    /// cards were last drawn at.
    func cardKeys(_ entries: [WallpaperEntry], documents docs: [UUID: PaletteDocument], through: Int) -> [WallpaperRenderKey] {
        let points = thumbnails.cardSize
        return entries.prefix(max(through - 1, 0)).compactMap { e in
            WallpaperThumbnails.key(e.recipe, palette: docs[e.recipe.paletteID]?.palette, points: points)
        }
    }

    /// Audit 2, I44: the selected wallpaper's picture at the inspector's size, rendered as the selection changes.
    @discardableResult func prepareInspector() -> Task<Void, Never>? {
        guard let id = selection, let points = thumbnails.inspectorPoints,
              let entry = entries.first(where: { $0.id == id }),
              let key = WallpaperThumbnails.key(entry.recipe, palette: documents[entry.recipe.paletteID]?.palette,
                                                points: points) else { return nil }
        return Task { [thumbnails] in await thumbnails.prepare([key]) }
    }

    private func prepareCards(_ entries: [WallpaperEntry], documents docs: [UUID: PaletteDocument], through: Int) async {
        await thumbnails.prepare(cardKeys(entries, documents: docs, through: through))
    }

    /// A card came into view at grid position `position`: the next two rows render now, before they appear.
    @discardableResult func cardAppeared(at position: Int) -> Task<Void, Never> {
        let columns = KMetrics.Wallpaper.columns
        let row = position / columns
        let through = (row + 3) * columns
        let keys = cardKeys(entries, documents: documents, through: through)
        return Task { [thumbnails] in await thumbnails.prepare(keys, priority: .utility) }
    }

    // MARK: The editor

    /// Opens the destination's wallpaper in this window's editor, writing and closing the one before.
    func show(_ id: UUID?, display: WallpaperSize) async {
        if let editor, editor.recipe.id == id { return }
        if let editor {
            await editor.flush()
            editor.close()
            self.editor = nil
        }
        openFailed = nil
        // Audit 1, S21: the wallpaper wanted now; a show overtaken by a later one drops what it opened.
        openingID = id
        defer { finishShow(id) }
        guard let id else { return }
        do {
            let (entry, history, doc) = try await openWithPalette(id)
            guard openingID == id else { return }
            let model = WallpaperEditorModel(recipe: entry.recipe, document: doc, store: store, palettes: palettes,
                                             display: display, stored: entry.document, history: history)
            model.screens = outputs.screens()
            model.workingGamut = { [outputs] in outputs.workingGamut() }
            model.seedSource = seedSource
            model.onError = { [weak self] in self?.onError($0) }
            model.onSaved = { [weak self] in
                guard let self else { return }
                if let onAutosaved = self.onAutosaved { onAutosaved() } else { self.onChange() }
            }
            // Screen 95 names the deleted palette, which is in Recently deleted.
            if model.paletteNote == .deleted {
                model.deletedPaletteName = await palettes.trash().first { $0.id == entry.recipe.paletteID }?.summary?.name
            }
            guard openingID == id else { model.close(); return }
            // The first frame is complete: the strip and the preview are drawn before the editor shows.
            if let stripRender { model.strip.render = stripRender }
            model.strip.cache = thumbnails
            model.warmUp = warmUp
            if let previewRender { model.previewRender = previewRender }
            model.layout = layout
            await model.preloadHistoryPalettes()
            let start = ContinuousClock.now
            await model.prepareFirstFrame()
            lastOpenCost = ContinuousClock.now - start
            guard openingID == id else { model.close(); return }
            // An editor another show put in meanwhile is written and closed, never orphaned.
            if let old = editor, old !== model {
                await old.flush()
                old.close()
                editor = nil
                guard openingID == id else { model.close(); return }
            }
            editor = model
            selection = id
        } catch {
            if openingID == id { openFailed = id }
        }
    }

    /// The end of a show: its id is no longer being opened, and whoever waits for it goes on.
    private func finishShow(_ id: UUID?) {
        if openingID == id { openingID = nil }
        let waiting = showWaiters
        showWaiters = []
        waiting.forEach { $0.resume() }
    }

    /// Audit 1, S24: waits while `id` is being opened.
    func waitWhileOpening(_ id: UUID) async {
        while openingID == id {
            await withCheckedContinuation { showWaiters.append($0) }
        }
    }

    // MARK: Palette menu (90)

    /// The palette menu's lists for this window.
    /// The palette menus' lists, loaded with the editor and with home (and again when the store or the wallpapers
    /// change): the menu reads them as they are, so it never fills in after it is shown.
    private(set) var paletteMenuLists = WallpaperPaletteMenuLists()

    func refreshPaletteMenuLists(session: PaletteSession) async {
        let lists = await menuLists(session: session, current: nil)
        if lists != paletteMenuLists { paletteMenuLists = lists }
    }

    /// Audit 2, I77: the palette menu's lists read again just before it opens (palettes opened in other windows,
    /// Recent's ages), so the menu shows them as they are now and still changes nothing after it shows.
    func openPaletteMenu(session: PaletteSession, open: @escaping @MainActor () -> Void) {
        Task {
            await refreshPaletteMenuLists(session: session)
            open()
        }
    }

    func menuLists(session: PaletteSession, current: UUID?) async -> WallpaperPaletteMenuLists {
        var lists = WallpaperPaletteMenuLists()
        let summaries = await palettes.list().summaries.sorted { $0.modified > $1.modified }
        let byID = Dictionary(summaries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func make(_ s: PaletteSummary, _ detail: String) -> WallpaperPaletteChoice {
            WallpaperPaletteChoice(source: .yours(s.id), name: s.name, hex: s.hex, detail: detail)
        }
        // Open: this window's palette, then the palettes open in other windows and tabs.
        var listed = Set<UUID>()
        if let id = session.lastPaletteID, let s = byID[id] {
            lists.open.append(make(s, "this window"))
            listed.insert(id)
        }
        for other in OpenSessions.shared.sessions where other !== session {
            guard let id = other.document?.id, !listed.contains(id), let s = byID[id] else { continue }
            lists.open.append(make(s, session.tabLabel(of: other)))
            listed.insert(id)
        }
        // Recent: the palettes wallpapers were last made from, newest first.
        let now = now()
        for entry in entries {
            let id = entry.recipe.paletteID
            guard lists.recent.count < KMetrics.Wallpaper.recentRows, !listed.contains(id), let s = byID[id] else { continue }
            lists.recent.append(make(s, RecentPalette.age(of: entry.edited, now: now)))
            listed.insert(id)
        }
        // Your library: the two most recently edited not listed above, with their project.
        let projects = (try? await palettes.collections()) ?? []
        func project(_ id: UUID) -> String {
            projects.first { $0.paletteIDs.contains(id) }?.name ?? YourLibraryMenu.unsorted
        }
        lists.yourLibrary = summaries.filter { !listed.contains($0.id) }.prefix(KMetrics.Wallpaper.yourLibraryRows)
            .map { make($0, project($0.id)) }
        lists.allYours = summaries.map { make($0, project($0.id)) }
        if let catalog {
            lists.library = catalog.ids(in: .all).compactMap { id in
                catalog.entry(id: id).map {
                    WallpaperPaletteChoice(source: .library(id), name: $0.file.name, hex: $0.srgbHex, detail: id)
                }
            }
        }
        _ = current
        return lists
    }

    /// Chooses a palette for the open wallpaper: one step in its history.
    func choosePalette(_ source: WallpaperPaletteSource) async {
        guard let editor, let id = await resolve(source) else { return }
        do {
            editor.changePalette(to: try await palettes.load(id))
        } catch {
            onError("Couldn’t read that palette")
        }
    }
}

private extension WallpaperPaletteSource {
    var isLibrary: Bool { if case .library = self { true } else { false } }
}

private extension Optional {
    func asyncMap<T>(_ f: (Wrapped) async -> T?) async -> T? {
        guard let value = self else { return nil }
        return await f(value)
    }
}
