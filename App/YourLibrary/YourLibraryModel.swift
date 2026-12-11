import Foundation
import KoppsaColor
import KoppsaLibrary
import KoppsaEngine
import KoppsaStore
import KoppsaTopic
import KoppsaWallpaper
import Observation

/// How Your library orders its palettes (doc 06 4.10). Screen 23 draws Recent, Name and Project; lightness (mean L,
/// darkest first) is in the model only, because no screen draws a control for it.
enum YourLibrarySort: String, CaseIterable, Hashable, Sendable {
    case recent, name, project, lightness

    /// The segments screen 23 draws.
    static let drawn: [YourLibrarySort] = [.recent, .name, .project]

    var title: String {
        switch self {
        case .recent: "Recent"
        case .name: "Name"
        case .project: "Project"
        case .lightness: "Lightness"
        }
    }
}

/// One card of the grid (screen 23): the strip from the stored hex values, the name, the age line and the
/// Exported badge.
struct YourLibraryCard: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let hex: [String]
    let subline: String
    let exported: Bool
}

/// A project (a user collection) or Unsorted, with its cards.
struct YourLibrarySection: Identifiable, Hashable, Sendable {
    /// Nil for Unsorted.
    let projectID: UUID?
    let title: String
    let countText: String
    let cards: [YourLibraryCard]

    var id: String { projectID?.uuidString ?? "unsorted" }
}

/// The delete dialog (screen 60), and the same dialog for Delete permanently in Recently deleted.
struct YourLibraryDeleteDialog: Hashable, Sendable {
    let id: UUID
    let name: String
    let hex: [String]
    let title: String
    let detail: String
    let body: String
    let confirmTitle: String
    let permanent: Bool
}

/// F36: the standard alert before palettes leave Recently deleted for good (Empty, or Delete now on one).
struct YourLibraryTrashConfirm: Hashable, Sendable {
    let ids: [UUID]
    /// Empty: everything in Recently deleted.
    let emptying: Bool
    let title: String
    let message = "This can\u{2019}t be undone."
    let confirmTitle = "Delete"
}

/// One palette or wallpaper (K5) in Recently deleted: the card with the days it still waits.
struct YourLibraryTrashCard: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let hex: [String]
    let subline: String
    var deletedAt: Date = .distantPast
    /// A wallpaper: what its live thumbnail draws (the recipe, and the palette it follows when that is there).
    var wallpaper: WallpaperTrashThumbnail? = nil
}

/// A deleted wallpaper's thumbnail (K5): its recipe (frozen with its last colours when its palette is gone) and
/// the palette it follows.
struct WallpaperTrashThumbnail: Hashable, Sendable {
    let recipe: WallpaperRecipe
    let palette: Palette?
}

/// Your library (screens 23, 36, 59, 60, 61) and Recently deleted, over the palette store. Every change goes
/// through the store; the model then reads the store again.
@Observable @MainActor final class YourLibraryModel {
    let store: PaletteStore
    let now: () -> Date
    /// Called after the model changed the store, so the sidebars and other windows read it again.
    var onStoreChange: () -> Void = {}
    /// K5: a palette went to Recently deleted (with its tones as they were) or came back: its wallpapers freeze or
    /// lose their note (doc 10 5.3).
    var onPaletteDeleted: (UUID, Palette?) async -> Void = { _, _ in }
    var onPaletteRestored: (UUID) async -> Void = { _ in }

    private(set) var summaries: [PaletteSummary] = []
    private(set) var unreadableCount = 0
    private(set) var collections: [UserCollection] = []
    private(set) var trashEntries: [TrashEntry] = [] { didSet { trash = Self.trashCards(trashEntries, wallpaperTrash) } }
    /// K5: wallpapers in Recently deleted, with their thumbnails.
    private(set) var wallpaperTrash: [(entry: WallpaperTrashEntry, thumbnail: WallpaperTrashThumbnail)] = [] {
        didSet { trash = Self.trashCards(trashEntries, wallpaperTrash) }
    }
    /// Palettes and wallpapers, newest deletion first. Audit 6, S6: built when the trash changes, not per read.
    private(set) var trash: [YourLibraryTrashCard] = []
    /// Audit 6, S3 and S5: the listing's sort keys and orders, built off the main actor on each reload.
    @ObservationIgnored private(set) var index = SummaryIndex.empty
    /// The wallpaper store (K5): its deleted wallpapers are listed with the palettes.
    var wallpapers: WallpaperStore?
    /// A wallpaper was restored or deleted for good: the sidebar and Wallpapers home reload.
    var onWallpapersChange: () -> Void = {}
    /// The desktop picture of every screen, so Delete now keeps the images a display shows.
    var desktopImages: () -> Set<URL> = { [] }
    private(set) var sort: YourLibrarySort = .recent
    private(set) var query = ""
    private(set) var similarTo: UUID?
    /// The palettes shown, in order: the search results, else every palette in the sort order.
    private(set) var palettes: [PaletteSummary] = []
    private(set) var sections: [YourLibrarySection] = []
    private(set) var loaded = false
    /// Audit 2, I30: the size a deleted wallpaper's thumbnail was last drawn at in Recently deleted.
    @ObservationIgnored var trashThumbnailPoints: CGSize?
    /// Before one was drawn: a card's strip in four columns at the minimum window.
    static var defaultTrashThumbnailPoints: CGSize {
        typealias M = KMetrics.YourLibrary
        let content = ShellLayout.mainContentSize(window: CGSize(width: 1200, height: 760)).width
        let card = (content - CGFloat(M.columns - 1) * M.gridGap) / CGFloat(M.columns)
        return CGSize(width: (card - 2 * M.cardPadding).rounded(.down), height: M.stripHeight)
    }
    /// The selected card. Only the cards read it: the menu bar reads `hasSelection` and `canExportAgainSelection`,
    /// which change only when a selection comes or goes (or its export does), so a click from card to card does
    /// not rebuild the menus.
    /// Audit 4, A17: the grids' live column counts (more on a large display), which the arrow keys follow.
    var gridColumns = KMetrics.YourLibrary.columns
    var trashColumns = KMetrics.YourLibrary.columns
    var selection: UUID? {
        didSet {
            selected.move(from: oldValue, to: selection)
            syncSelectionFlags()
        }
    }
    /// Per card: whether it is selected. The cards read these, not `selection`, so a click updates two cards.
    @ObservationIgnored let selected = KSelectionFlags<UUID>()
    /// The same for Recently deleted.
    @ObservationIgnored let trashSelected = KSelectionFlags<UUID>()
    /// Whether a card is selected (Duplicate, Find similar in the menu bar).
    private(set) var hasSelection = false
    /// F12: ⇧⌘E in the grid: the selected palette has a last export.
    private(set) var canExportAgainSelection = false
    /// The palette whose name is being edited (screen 61), its draft and the store's refusal.
    private(set) var renaming: UUID?
    var renameDraft = ""
    private(set) var renameError: String?
    /// A project just created, its title being edited in the same field.
    private(set) var renamingProject: UUID?
    var projectDraft = ""
    private(set) var projectError: String?
    private(set) var deleteDialog: YourLibraryDeleteDialog?
    /// F36: Empty or Delete now waits for this alert's Delete.
    private(set) var trashConfirm: YourLibraryTrashConfirm?
    /// F21, audit 1 (S11, S29): Your library's and Recently deleted's own history, newest last. Kept while the window
    /// lives, so leaving and coming back keeps it.
    private(set) var undoStack: [UndoStep] = []
    private(set) var redoStack: [UndoStep] = []

    enum UndoStep: Hashable, Sendable {
        case deleteProject(UserCollection, index: Int)
        /// F22 and Move to project: the projects' palettes before and after.
        case projectPalettes(name: String, before: [UUID: [UUID]], after: [UUID: [UUID]])
        case createProject(UserCollection)
        case renameProject(UUID, old: String, new: String)
        /// The projects' order before and after a drag.
        case projectOrder(before: [UUID], after: [UUID])
        case renamePalette(UUID, old: String, new: String)
        case duplicatePalette(source: UUID, copy: UUID)
        /// Into Recently deleted.
        case deletePalette(UUID)
        /// Out of Recently deleted (a palette or a wallpaper).
        case restore(UUID, wallpaper: Bool)

        var name: String {
            switch self {
            case .deleteProject: "Delete project"
            case .projectPalettes(let name, _, _): name
            case .createProject: "New project"
            case .renameProject: "Rename project"
            case .projectOrder: "Move project"
            case .renamePalette: "Rename palette"
            case .duplicatePalette: "Duplicate palette"
            case .deletePalette: "Delete palette"
            case .restore(_, let wallpaper): wallpaper ? "Restore wallpaper" : "Restore palette"
            }
        }
    }

    var undoActionName: String? { undoStack.last?.name }
    var redoActionName: String? { redoStack.last?.name }

    /// A new step: redo is gone.
    func record(_ step: UndoStep) {
        undoStack.append(step)
        redoStack = []
        if case .createProject(let c) = step { justCreated = c.id } else { justCreated = nil }
    }

    /// The project just made, while it is named in place: that name is part of the New project step.
    @ObservationIgnored private var justCreated: UUID?

    /// The palettes of every project now.
    var projectPalettes: [UUID: [UUID]] { Dictionary(collections.map { ($0.id, $0.paletteIDs) }, uniquingKeysWith: { a, _ in a }) }
    /// The last store error of an action the design gives no place to.
    private(set) var message: String?
    /// F29: the store's sentence for a failed move, duplicate, delete … goes to the window's info toast (set by the
    /// shell), so it shows wherever the page is scrolled.
    var onError: (String) -> Void = { _ in }
    /// F38: the selected palette in Recently deleted.
    var trashSelection: UUID? { didSet { trashSelected.move(from: oldValue, to: trashSelection) } }

    init(store: PaletteStore, now: @escaping () -> Date = Date.init) {
        self.store = store
        self.now = now
    }

    // MARK: Reading

    func reload() async {
        let listing = await store.list()
        // Audit 6, S3: keys for the palettes that changed and the sorted orders, off the main actor; the grid shows
        // the last listing until they are ready.
        let previous = index, listed = listing.summaries
        index = await Task.detached(priority: .userInitiated) {
            SummaryIndex(summaries: listed, previous: previous)
        }.value
        summaries = listed
        unreadableCount = listing.unreadable.count
        do {
            collections = try await store.collections()
        } catch {
            collections = []
            let text = (error as? StoreError)?.message ?? error.localizedDescription
            message = text
            onError(text)
        }
        trashEntries = await store.trash()
        var deletedWallpapers: [(entry: WallpaperTrashEntry, thumbnail: WallpaperTrashThumbnail)] = []
        for e in await wallpapers?.trash() ?? [] {
            var recipe = e.document.recipe
            var palette: Palette?
            if recipe.frozen == nil {
                palette = try? await store.load(recipe.paletteID).palette
                if palette == nil, let last = e.document.lastResolved, !last.isEmpty { recipe.frozen = last.map(\.frozen) }
            }
            deletedWallpapers.append((e, WallpaperTrashThumbnail(recipe: recipe, palette: palette)))
        }
        // Audit 2, I30: the deleted wallpapers' thumbnails render before the page counts as loaded, at the size the
        // cards were last drawn (else the minimum window's), as Wallpapers home prepares its cards.
        let points = trashThumbnailPoints ?? Self.defaultTrashThumbnailPoints
        await WallpaperThumbnails.shared.prepare(deletedWallpapers.compactMap {
            WallpaperThumbnails.key($0.thumbnail.recipe, palette: $0.thumbnail.palette, points: points)
        })
        wallpaperTrash = deletedWallpapers
        loaded = true
        recompute()
    }

    var isEmpty: Bool { loaded && summaries.isEmpty && unreadableCount == 0 }

    /// "11 palettes in 2 projects" (screen 23); "0 palettes" (36); without projects "5 palettes".
    var subtitle: String {
        let p = Self.count(summaries.count, "palette")
        return collections.isEmpty ? p : "\(p) in \(Self.count(collections.count, "project"))"
    }

    /// The quiet line under the grid for folders that cannot be read (no screen draws them). Store errors go to the
    /// toast instead (F29).
    var quietLine: String? {
        guard unreadableCount > 0 else { return nil }
        return unreadableCount == 1 ? "1 palette couldn’t be read." : "\(unreadableCount) palettes couldn’t be read."
    }

    nonisolated static func count(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }

    func card(_ id: UUID) -> YourLibraryCard? { summaries.first { $0.id == id }.map(card) }

    func card(_ s: PaletteSummary) -> YourLibraryCard {
        YourLibraryCard(id: s.id, name: s.name, hex: s.hex,
                        subline: Self.subline(modified: s.modified, lastExport: s.lastExport, now: now()),
                        exported: s.lastExport != nil)
    }

    /// "Edited 2 h ago", "Edited yesterday", "Edited 3 Dec", "Exported 1 Dec" (screen 23): the export when it was the
    /// last thing that happened to the palette, else the edit. Within the hour "now", as the sidebar writes it.
    nonisolated static func subline(modified: Date, lastExport: Date?, now: Date, calendar: Calendar = .current) -> String {
        func age(_ d: Date) -> String {
            let a = RecentPalette.age(of: d, now: now, calendar: calendar)
            return a.hasSuffix(" h") ? a + " ago" : a
        }
        if let e = lastExport, e >= modified { return "Exported \(age(e))" }
        return "Edited \(age(modified))"
    }

    /// The project a palette is in (the first, when it is in more than one), nil for Unsorted.
    func projectID(of id: UUID) -> UUID? { collections.first { $0.paletteIDs.contains(id) }?.id }

    nonisolated static func trashCards(_ trashEntries: [TrashEntry],
                                       _ wallpaperTrash: [(entry: WallpaperTrashEntry, thumbnail: WallpaperTrashThumbnail)])
        -> [YourLibraryTrashCard] {
        func days(_ n: Int) -> String { n == 1 ? "1 day left" : "\(n) days left" }
        let palettes = trashEntries.map { e in
            YourLibraryTrashCard(id: e.id, name: e.summary?.name ?? "Unreadable palette", hex: e.summary?.hex ?? [],
                                 subline: days(e.daysLeft), deletedAt: e.deletedAt)
        }
        let walls = wallpaperTrash.map { w in
            YourLibraryTrashCard(id: w.entry.id, name: w.entry.document.recipe.name, hex: [], subline: days(w.entry.daysLeft),
                                 deletedAt: w.entry.deletedAt, wallpaper: w.thumbnail)
        }
        return (palettes + walls).sorted {
            $0.deletedAt != $1.deletedAt ? $0.deletedAt > $1.deletedAt : $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Whether a Recently deleted card is a wallpaper.
    func isWallpaper(_ id: UUID) -> Bool { wallpaperTrash.contains { $0.entry.id == id } }

    /// "3 palettes", or "3 palettes, 2 wallpapers" (K5).
    var trashCount: String {
        let walls = wallpaperTrash.count
        let palettes = Self.count(trashEntries.count, "palette")
        return walls == 0 ? palettes : "\(palettes), \(Self.count(walls, "wallpaper"))"
    }

    // MARK: Sort and search

    func setSort(_ s: YourLibrarySort) async {
        sort = s
        recompute()
    }

    /// One field (doc 06 4.10): a colour ("#RRGGBB" or the oklch form, as the library reads it) or words.
    func setQuery(_ text: String) async {
        query = text
        similarTo = nil
        recompute()
    }

    /// The other palettes by paletteDistance, closest first. F5: the menu bar's Find similar (and its key) on the
    /// selected card; Esc or typing in the search field ends it.
    func findSimilar(_ id: UUID) async {
        query = ""
        similarTo = id
        recompute()
    }

    /// F5: "Similar to Fuji dawn" in place of the count while Find similar shows its results.
    var similarTitle: String? {
        guard let id = similarTo, let s = summaries.first(where: { $0.id == id }) else { return nil }
        return "Similar to \(s.name)"
    }

    private func recompute() {
        palettes = ranked() ?? index.ordered(Self.order(sort))
        sections = makeSections()
        if let s = selection, !palettes.contains(where: { $0.id == s }) { selection = nil }
        if let t = trashSelection, !trashEntries.contains(where: { $0.id == t }), !isWallpaper(t) { trashSelection = nil }
        syncSelectionFlags()
    }

    // MARK: Arrow keys (F9, F38)

    enum Arrow: Sendable { case left, right, up, down }

    /// The cards as the grid shows them, section by section.
    var gridIDs: [[UUID]] { sections.map { $0.cards.map(\.id) } }

    /// F9: the card an arrow lands on in a grid of `columns` drawn section by section. Left and right walk the
    /// cards in order across sections; up and down keep the column, moving into the section above or below (its
    /// last or first row) at the ends; a shorter last row takes its last card. Nothing selected: the first card.
    nonisolated static func step(_ grid: [[UUID]], columns: Int, from current: UUID?, _ arrow: Arrow) -> UUID? {
        let flat = grid.flatMap { $0 }
        guard let first = flat.first else { return nil }
        guard let current, let s = grid.firstIndex(where: { $0.contains(current) }),
              let i = grid[s].firstIndex(of: current) else { return first }
        let n = grid[s].count, col = i % columns
        switch arrow {
        case .left:
            let k = flat.firstIndex(of: current)!
            return flat[max(0, k - 1)]
        case .right:
            let k = flat.firstIndex(of: current)!
            return flat[min(flat.count - 1, k + 1)]
        case .down:
            if i + columns < n { return grid[s][i + columns] }
            if i / columns < (n - 1) / columns { return grid[s][n - 1] }
            guard let next = grid[(s + 1)...].firstIndex(where: { !$0.isEmpty }) else { return current }
            return grid[next][min(col, grid[next].count - 1)]
        case .up:
            if i - columns >= 0 { return grid[s][i - columns] }
            guard let prev = grid[..<s].lastIndex(where: { !$0.isEmpty }) else { return current }
            let m = grid[prev].count, lastRow = (m - 1) / columns * columns
            return grid[prev][min(lastRow + col, m - 1)]
        }
    }

    /// F9: an arrow in Your library's grid.
    func moveSelection(_ arrow: Arrow, columns: Int) {
        let next = Self.step(gridIDs, columns: columns, from: selection, arrow)
        // Audit 4, A21: the card an arrow lands on is spoken.
        if next != selection, let name = summaries.first(where: { $0.id == next })?.name { KAnnounce.post(name) }
        selection = next
    }

    /// F38: an arrow in Recently deleted's grid.
    func moveTrashSelection(_ arrow: Arrow, columns: Int) {
        let next = Self.step([trash.map(\.id)], columns: columns, from: trashSelection, arrow)
        if next != trashSelection, let name = trash.first(where: { $0.id == next })?.name { KAnnounce.post(name) }
        trashSelection = next
    }

    /// The search results in order, nil without a search: Find similar, a colour or words, ranked as before.
    private func ranked() -> [PaletteSummary]? {
        if let id = similarTo { return index.similar(to: id) }
        return index.search(query)
    }

    nonisolated static func order(_ sort: YourLibrarySort) -> SummaryIndex.Order {
        switch sort {
        case .recent, .project: .store
        case .name: .name
        case .lightness: .lightness
        }
    }

    var isSearching: Bool { similarTo != nil || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Projects in creation order, then Unsorted. Under Project each project keeps its own order; otherwise every
    /// section follows the list's order. While searching, sections without results are left out; Unsorted only when
    /// it holds palettes.
    private func makeSections() -> [YourLibrarySection] {
        let shown = Set(palettes.map(\.id))
        let byID = Dictionary(palettes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out = [YourLibrarySection]()
        for c in collections {
            let members: [PaletteSummary]
            if sort == .project && !isSearching {
                members = c.paletteIDs.compactMap { byID[$0] }
            } else {
                let set = Set(c.paletteIDs)
                members = palettes.filter { set.contains($0.id) }
            }
            if isSearching && members.isEmpty { continue }
            out.append(YourLibrarySection(projectID: c.id, title: c.name, countText: Self.count(members.count, "palette"),
                                          cards: members.map(card)))
        }
        let grouped = Set(collections.flatMap(\.paletteIDs))
        let unsorted = palettes.filter { !grouped.contains($0.id) && shown.contains($0.id) }
        if !unsorted.isEmpty {
            out.append(YourLibrarySection(projectID: nil, title: "Unsorted", countText: Self.count(unsorted.count, "palette"),
                                          cards: unsorted.map(card)))
        }
        return out
    }

    // MARK: Opening

    /// Double-click, Return or Open: the palette in this window.
    func open(_ id: UUID, in session: PaletteSession) {
        session.destination = .palette(id)
    }

    /// Export again (screen 59): the palette in this window, then its last preset.
    func exportAgain(_ id: UUID, in session: PaletteSession) async {
        session.destination = .palette(id)
        await session.settled()
        await session.exportAgain()
    }

    func canExportAgain(_ id: UUID) -> Bool { summaries.first { $0.id == id }?.lastExport != nil }

    /// Sets the menu bar's flags when they change, so an equal value notifies nobody.
    private func syncSelectionFlags() {
        let has = selection != nil
        if hasSelection != has { hasSelection = has }
        let again = selection.map(canExportAgain) ?? false
        if canExportAgainSelection != again { canExportAgainSelection = again }
    }

    // MARK: Rename (screen 61)

    func beginRename(_ id: UUID) {
        guard let s = summaries.first(where: { $0.id == id }) else { return }
        renaming = id
        renameDraft = s.name
        renameError = nil
    }

    func cancelRename() {
        renaming = nil
        renameError = nil
    }

    /// Return in the field: the store's name rule; nil when saved, else the store's sentence (the field stays).
    @discardableResult func commitRename() async -> String? {
        guard let id = renaming else { return nil }
        let old = summaries.first { $0.id == id }?.name
        // Audit 1, S27: a window editing the palette writes first, so its save cannot bring the old name back.
        await PaletteSession.flushHolders(of: id)
        do {
            let name = try await store.rename(id, to: renameDraft)
            if let old, old != name { record(.renamePalette(id, old: old, new: name)) }
            renaming = nil
            renameError = nil
            for session in OpenSessions.shared.sessions where session.document?.id == id { await session.documentRenamed(name) }
            await changed()
            return nil
        } catch {
            let text = (error as? StoreError)?.message ?? error.localizedDescription
            renameError = text
            return text
        }
    }

    /// F17: focus left the field (a click elsewhere): the name is kept as typed when the store takes it, else the old
    /// name stays. Either way the field closes, so keys reach the grid again.
    func endRename() async {
        guard renaming != nil else { return }
        if await commitRename() != nil { cancelRename() }
    }

    // MARK: Duplicate

    /// "<name> copy", with its history; the copy is selected.
    @discardableResult func duplicate(_ id: UUID) async -> UUID? {
        do {
            let copy = try await store.duplicate(id)
            record(.duplicatePalette(source: id, copy: copy.id))
            await changed()
            selection = copy.id
            return copy.id
        } catch {
            await fail(error)
            return nil
        }
    }

    // MARK: Projects

    /// "New project", "New project 2" …; its title is then edited in place.
    @discardableResult func createProject() async -> UUID? {
        let taken = Set(collections.map { $0.name.lowercased() })
        var name = "New project", n = 2
        while taken.contains(name.lowercased()) {
            name = "New project \(n)"
            n += 1
        }
        do {
            let c = try await store.createCollection(name: name)
            record(.createProject(c))
            await changed()
            renamingProject = c.id
            projectDraft = c.name
            projectError = nil
            return c.id
        } catch {
            await fail(error)
            return nil
        }
    }

    /// F20: a free name for a project: trimmed; when another project has it (any case), " 2", " 3" … is added. Nil
    /// when empty.
    func uniqueProjectName(_ raw: String, except id: UUID? = nil) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let taken = Set(collections.filter { $0.id != id }.map { $0.name.lowercased() })
        guard taken.contains(name.lowercased()) else { return name }
        var n = 2
        while taken.contains("\(name) \(n)".lowercased()) { n += 1 }
        return "\(name) \(n)"
    }

    /// Nil when renamed (a taken name gets " 2"), else the store's sentence (an empty name).
    @discardableResult func renameProject(_ id: UUID, to name: String) async -> String? {
        let old = collections.first { $0.id == id }?.name
        do {
            let new = uniqueProjectName(name, except: id) ?? name
            try await store.renameCollection(id, to: new)
            if let old, old != new {
                // A project just made and named in place is one step: New project.
                if justCreated == id, case .createProject(let c) = undoStack.last, c.id == id {
                    var named = c
                    named.name = new
                    undoStack[undoStack.count - 1] = .createProject(named)
                } else {
                    record(.renameProject(id, old: old, new: new))
                }
            }
            await changed()
            return nil
        } catch {
            return (error as? StoreError)?.message ?? error.localizedDescription
        }
    }

    /// F20: double-click on a project's name or Rename in its menu: the name in the inline field.
    func beginProjectRename(_ id: UUID) {
        guard let c = collections.first(where: { $0.id == id }) else { return }
        renaming = nil
        renamingProject = id
        projectDraft = c.name
        projectError = nil
    }

    func commitProjectRename() async {
        guard let id = renamingProject else { return }
        if let error = await renameProject(id, to: projectDraft) {
            projectError = error
        } else {
            renamingProject = nil
            projectError = nil
        }
    }

    func cancelProjectRename() {
        renamingProject = nil
        projectError = nil
    }

    /// F17: focus left the project field: saved when the name is taken by the store, else the old name stays.
    func endProjectRename() async {
        guard renamingProject != nil else { return }
        await commitProjectRename()
        if renamingProject != nil { cancelProjectRename() }
    }

    /// F21: Delete project in its menu: only the grouping goes; the palettes stay in Your library (Unsorted unless
    /// another project holds them). One change, undone with ⌘Z; nothing asks.
    func deleteProject(_ id: UUID) async {
        guard let index = collections.firstIndex(where: { $0.id == id }) else { return }
        let removed = collections[index]
        do {
            try await store.deleteCollection(id)
            if renamingProject == id { cancelProjectRename() }
            record(.deleteProject(removed, index: index))
            await changed()
        } catch {
            await fail(error)
        }
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// ⌘Z in Your library or Recently deleted. A step whose store call fails goes back on its stack, so nothing is
    /// lost and ⌘Z can try again (audit 1, S8).
    @discardableResult func undo() async -> Bool {
        guard let step = undoStack.popLast() else { return false }
        guard let done = await run(step, undoing: true) else {
            undoStack.append(step)
            return false
        }
        redoStack.append(done)
        return true
    }

    /// ⇧⌘Z in Your library or Recently deleted.
    @discardableResult func redo() async -> Bool {
        guard let step = redoStack.popLast() else { return false }
        guard let done = await run(step, undoing: false) else {
            redoStack.append(step)
            return false
        }
        undoStack.append(done)
        return true
    }

    /// Does or takes back a step; returns the step that reverses it again, nil when the store refused.
    private func run(_ step: UndoStep, undoing: Bool) async -> UndoStep? {
        do {
            switch step {
            case .deleteProject(let c, let index):
                if undoing {
                    // Audit 1, S8: under "<name> 2" if its name was taken since; its first palette is selected.
                    try await store.restoreCollection(c, at: index)
                    await changed()
                    if let first = c.paletteIDs.first(where: { id in palettes.contains { $0.id == id } }) {
                        selection = first
                    }
                    let back = collections.first { $0.id == c.id } ?? c
                    return .deleteProject(back, index: index)
                }
                try await store.deleteCollection(c.id)
                await changed()
                return step
            case .projectPalettes(let name, let before, let after):
                let target = undoing ? before : after
                // A palette that has since joined a project outside the step stays there.
                let elsewhere = Set(collections.filter { target[$0.id] == nil }.flatMap(\.paletteIDs))
                for (id, ids) in target where collections.contains(where: { $0.id == id }) {
                    try await store.setPaletteIDs(id, to: ids.filter { !elsewhere.contains($0) })
                }
                await changed()
                return .projectPalettes(name: name, before: before, after: after)
            case .createProject(let c):
                if undoing {
                    try await store.deleteCollection(c.id)
                } else {
                    try await store.restoreCollection(c, at: collections.count)
                }
                await changed()
                return step
            case .renameProject(let id, let old, let new):
                try await store.renameCollection(id, to: undoing ? old : new)
                await changed()
                return step
            case .projectOrder(let before, let after):
                let want = undoing ? before : after
                let now = collections.map(\.id)
                try await store.reorderCollections(to: want.filter(now.contains) + now.filter { !want.contains($0) })
                await changed()
                return step
            case .renamePalette(let id, let old, let new):
                await PaletteSession.flushHolders(of: id)
                let name = try await store.rename(id, to: undoing ? old : new)
                for session in OpenSessions.shared.sessions where session.document?.id == id { await session.documentRenamed(name) }
                selection = id
                await changed()
                return step
            case .duplicatePalette(let source, let copy):
                if undoing {
                    await leave(copy)
                    try await store.delete(copy)
                    try await store.deletePermanently(copy)
                    if selection == copy { selection = source }
                    await changed()
                    return step
                }
                let again = try await store.duplicate(source)
                selection = again.id
                await changed()
                return .duplicatePalette(source: source, copy: again.id)
            case .deletePalette(let id):
                if undoing {
                    let back = try await store.restore(id)
                    await onPaletteRestored(back)
                    selection = back
                    await changed()
                    return .deletePalette(back)
                }
                await leave(id)
                let palette = try? await store.load(id).palette
                try await store.delete(id)
                await onPaletteDeleted(id, palette)
                if selection == id { selection = nil }
                await changed()
                return step
            case .restore(let id, let wallpaper):
                if wallpaper {
                    guard let wallpapers else { return nil }
                    if undoing {
                        await OpenSessions.shared.closeWallpaper(id)
                        try await wallpapers.delete(id)
                    } else {
                        let back = try await WallpaperRestore.restore(id, wallpapers: wallpapers, palettes: store)
                        onWallpapersChange()
                        await changed()
                        return .restore(back, wallpaper: true)
                    }
                    onWallpapersChange()
                    await changed()
                    return step
                }
                if undoing {
                    await leave(id)
                    let palette = try? await store.load(id).palette
                    try await store.delete(id)
                    await onPaletteDeleted(id, palette)
                    await changed()
                    return step
                }
                let back = try await store.restore(id)
                await onPaletteRestored(back)
                await changed()
                return .restore(back, wallpaper: false)
            }
        } catch {
            await fail(error)
            return nil
        }
    }

    /// A window showing the palette goes to Start first, so its last changes are written before it moves.
    private func leave(_ id: UUID) async {
        for session in OpenSessions.shared.sessions
        where session.destination.paletteID == id || session.document?.id == id {
            session.destination = .start
            await session.settled()
        }
    }

    /// F20: a project dragged to a new place in the list (before the project at `index`, or last).
    func moveProject(_ id: UUID, to index: Int) async {
        guard let from = collections.firstIndex(where: { $0.id == id }) else { return }
        var ids = collections.map(\.id)
        ids.remove(at: from)
        let to = max(0, min(index > from ? index - 1 : index, ids.count))
        ids.insert(id, at: to)
        let before = collections.map(\.id)
        guard ids != before else { return }
        do {
            try await store.reorderCollections(to: ids)
            record(.projectOrder(before: before, after: ids))
            await changed()
        } catch {
            await fail(error)
        }
    }

    /// Move to project (screen 59): out of every other project, into this one; nil is Unsorted.
    func move(_ paletteID: UUID, to projectID: UUID?) async {
        let before = projectPalettes
        do {
            for c in collections where c.id != projectID && c.paletteIDs.contains(paletteID) {
                try await store.remove(paletteID, from: c.id)
            }
            if let projectID, !(before[projectID]?.contains(paletteID) ?? false) {
                try await store.add(paletteID, to: projectID)
            }
            await changed()
            let after = projectPalettes
            if after != before { record(.projectPalettes(name: "Move palette", before: before, after: after)) }
        } catch {
            // Audit 1, S29: a move that failed partway is put back as it was, never left in Unsorted.
            for (id, ids) in before where collections.contains(where: { $0.id == id }) {
                try? await store.setPaletteIDs(id, to: ids)
            }
            await fail(error)
        }
    }

    func reorder(_ projectID: UUID, _ ids: [UUID]) async {
        let before = projectPalettes
        do {
            try await store.reorder(projectID, to: ids)
            record(.projectPalettes(name: "Reorder palettes", before: before, after: [projectID: ids]))
            await changed()
        } catch {
            await fail(error)
        }
    }

    /// F22: the project's order with `id` put where `target` is (before it when it came from further down, after
    /// it when from further up); nil when nothing would change or either is not in the project.
    nonisolated static func reordered(_ ids: [UUID], moving id: UUID, onto target: UUID) -> [UUID]? {
        guard id != target, let from = ids.firstIndex(of: id), let to = ids.firstIndex(of: target) else { return nil }
        var out = ids
        out.remove(at: from)
        out.insert(id, at: to)
        return out == ids ? nil : out
    }

    /// F22: a palette's card dropped on another card of the same project: one change to the project's order, undone
    /// with ⌘Z. The sort turns to Project, the only one that shows a project's own order. A card from another
    /// project or Unsorted does nothing (Move to project moves it).
    @discardableResult func dropPalette(_ id: UUID, onto target: UUID) async -> Bool {
        guard let project = collections.first(where: { $0.paletteIDs.contains(target) }),
              let ids = Self.reordered(project.paletteIDs, moving: id, onto: target) else { return false }
        do {
            try await store.reorder(project.id, to: ids)
            record(.projectPalettes(name: "Reorder palettes", before: [project.id: project.paletteIDs],
                                    after: [project.id: ids]))
            sort = .project
            await changed()
            return true
        } catch {
            await fail(error)
            return false
        }
    }

    /// Audit 4, A27: a palette one place earlier or later in its project, one undoable change, as a drop is.
    func canStepPalette(_ id: UUID, by step: Int) -> Bool {
        guard let project = collections.first(where: { $0.paletteIDs.contains(id) }) else { return false }
        return KReorder.stepped(project.paletteIDs, moving: id, by: step) != nil
    }

    func stepPalette(_ id: UUID, by step: Int) async {
        guard let project = collections.first(where: { $0.paletteIDs.contains(id) }),
              let ids = KReorder.stepped(project.paletteIDs, moving: id, by: step) else { return }
        do {
            try await store.reorder(project.id, to: ids)
            record(.projectPalettes(name: "Reorder palettes", before: [project.id: project.paletteIDs],
                                    after: [project.id: ids]))
            sort = .project
            await changed()
        } catch {
            await fail(error)
        }
    }

    /// Audit 4, A27: a project one place earlier or later in the list.
    func canStepProject(_ id: UUID, by step: Int) -> Bool {
        KReorder.stepped(collections.map(\.id), moving: id, by: step) != nil
    }

    func stepProject(_ id: UUID, by step: Int) async {
        guard let from = collections.firstIndex(where: { $0.id == id }), canStepProject(id, by: step) else { return }
        // moveProject puts it before the project at the index given.
        await moveProject(id, to: step < 0 ? from - 1 : from + 2)
    }

    // MARK: Delete (screen 60) and Recently deleted

    /// "38 changes and 2 branches go with it." (screen 60).
    nonisolated static func goesWith(changes: Int, branches: Int) -> String {
        let c = count(changes, "change"), b = branches == 1 ? "1 branch" : "\(branches) branches"
        switch (changes, branches) {
        case (0, 0): return "Nothing else goes with it."
        case (_, 0): return "\(c) \(changes == 1 ? "goes" : "go") with it."
        case (0, _): return "\(b) \(branches == 1 ? "goes" : "go") with it."
        default: return "\(c) and \(b) go with it."
        }
    }

    static let deleteBody = "Files you exported stay where they are. The palette waits in Recently deleted for 30 days, "
        + "so you can still bring it back."
    static let permanentBody = "It can’t be brought back."
    static let emptyTitle = "Nothing saved yet"
    static let emptyText = "Every palette you open from a door lands here, with its history and branches. Group them into "
        + "projects once you have a few."

    /// ⌘⌫ or Delete: the dialog, with what goes with the palette.
    func askDelete(_ id: UUID) async {
        guard let s = summaries.first(where: { $0.id == id }) else { return }
        // Audit 6, S30: counted without decoding the history's states.
        let counts = (try? await store.historyCounts(for: id)) ?? HistoryCounts(changes: 0, branches: 0)
        let changes = counts.changes, branches = counts.branches
        deleteDialog = YourLibraryDeleteDialog(id: id, name: s.name, hex: s.hex, title: "Delete \(s.name)?",
                                               detail: Self.goesWith(changes: changes, branches: branches),
                                               body: Self.deleteBody, confirmTitle: "Delete palette", permanent: false)
    }

    /// F36: Delete now on one palette in Recently deleted: the alert first.
    func askDeleteNow(_ id: UUID) {
        if let w = wallpaperTrash.first(where: { $0.entry.id == id }) {
            trashConfirm = YourLibraryTrashConfirm(ids: [id], emptying: false,
                                                   title: "Delete \(w.entry.document.recipe.name) permanently?")
            return
        }
        guard let e = trashEntries.first(where: { $0.id == id }) else { return }
        trashConfirm = YourLibraryTrashConfirm(ids: [id], emptying: false,
                                               title: "Delete \(e.summary?.name ?? "this palette") permanently?")
    }

    var canEmptyTrash: Bool { !trashEntries.isEmpty || !wallpaperTrash.isEmpty }

    /// F36: Empty in the Recently deleted header: the alert first, naming how many go.
    func askEmptyTrash() {
        guard canEmptyTrash else { return }
        trashConfirm = YourLibraryTrashConfirm(ids: trash.map(\.id), emptying: true,
                                               title: "Delete \(trashCount) permanently?")
    }

    func cancelTrashConfirm() { trashConfirm = nil }

    /// The alert's Delete: only now does anything leave the trash. The view passes the alert it showed, since the
    /// alert clears itself as it closes.
    func confirmTrashDelete(_ confirm: YourLibraryTrashConfirm? = nil) async {
        guard let c = confirm ?? trashConfirm else { return }
        trashConfirm = nil
        do {
            if c.emptying {
                // Trash/ holds the wallpapers' folder too; their desktop images go at the next launch's purge.
                try await store.emptyTrash()
            } else {
                for id in c.ids {
                    if isWallpaper(id) {
                        try await wallpapers?.deletePermanently(id, desktopInUse: desktopImages())
                    } else {
                        try await store.deletePermanently(id)
                    }
                }
            }
            if c.emptying || c.ids.contains(where: isWallpaper) { onWallpapersChange() }
            await changed()
        } catch {
            await fail(error)
        }
    }

    func cancelDelete() { deleteDialog = nil }

    /// Into Recently deleted (kept 30 days). A window showing the palette goes to Start first, so its last changes
    /// are written before the folder moves.
    func confirmDelete() async {
        guard let d = deleteDialog else { return }
        deleteDialog = nil
        do {
            if d.permanent {
                try await store.deletePermanently(d.id)
            } else {
                for session in OpenSessions.shared.sessions
                where session.destination.paletteID == d.id || session.document?.id == d.id {
                    session.destination = .start
                    await session.settled()
                }
                let palette = try? await store.load(d.id).palette
                try await store.delete(d.id)
                await onPaletteDeleted(d.id, palette)
                record(.deletePalette(d.id))
            }
            if selection == d.id { selection = nil }
            await changed()
        } catch {
            await fail(error)
        }
    }

    func restore(_ id: UUID) async {
        if isWallpaper(id) {
            do {
                if let wallpapers {
                    let back = try await WallpaperRestore.restore(id, wallpapers: wallpapers, palettes: store)
                    record(.restore(back, wallpaper: true))
                }
                if trashSelection == id { trashSelection = nil }
                onWallpapersChange()
                await changed()
            } catch {
                await fail(error)
            }
            return
        }
        do {
            let restored = try await store.restore(id)
            await onPaletteRestored(restored)
            record(.restore(restored, wallpaper: false))
            if trashSelection == id { trashSelection = nil }
            await changed()
        } catch {
            await fail(error)
        }
    }

    func emptyTrash() async {
        do {
            // Trash/ holds the wallpapers' folder too: Wallpapers and the sidebar hear of it.
            let walls = !wallpaperTrash.isEmpty
            try await store.emptyTrash()
            if walls { onWallpapersChange() }
            await changed()
        } catch {
            await fail(error)
        }
    }

    // MARK: -

    private func changed() async {
        message = nil
        await reload()
        onStoreChange()
    }

    private func fail(_ error: any Error) async {
        await reload()
        let text = (error as? StoreError)?.message ?? error.localizedDescription
        message = text
        onError(text)
    }
}
