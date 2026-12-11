import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic

// MARK: - Models (screens 26 and 16)

/// The history panel's filter (screen 26: All, Shuffles, Edits).
enum HistoryFilter: String, CaseIterable, Hashable, Sendable {
    case all, shuffles, edits

    var title: String {
        switch self {
        case .all: "All"
        case .shuffles: "Shuffles"
        case .edits: "Edits"
        }
    }
}

/// One change in the history panel: what it did in plain words, its icon, time and the palette after it.
struct HistoryEntry: Hashable, Sendable, Identifiable {
    let id: UUID
    let title: String
    let icon: TablerIcon
    /// "20:58".
    let time: String
    /// The displayed palette after the change.
    let strip: [OKLCH]
    /// The record the palette shows now ("now").
    let isCurrent: Bool
    /// The record being previewed (highlighted).
    let isPreviewed: Bool
}

struct HistoryPanelModel: Hashable, Sendable {
    /// "38 changes today".
    let subtitle: String
    /// Newest first: the line through the cursor, from the start to its head.
    let entries: [HistoryEntry]
    /// Saved versions (screen 26), newest first.
    var versions: [SavedVersionEntry] = []
}

/// One saved version in the history panel (screen 26): its name and when it was saved; its id is its record's.
struct SavedVersionEntry: Hashable, Sendable, Identifiable {
    let id: UUID
    let name: String
    /// "20:44".
    let time: String
    let isPreviewed: Bool
}

/// One tone of "From 20:47 to now" (screen 26): then and now, and how far apart.
struct HistoryPreviewRow: Hashable, Sendable, Identifiable {
    let id: UUID
    let name: String
    let then: OKLCH
    let now: OKLCH
    /// "ΔE 0.021".
    let deltaE: String
    /// Audit 3, D44 (screen 26): at least just visible (ΔE 0.02); below it the row's ΔE is greyed.
    var visible = true
}

/// Previewing a past state (screen 26).
struct HistoryPreviewModel: Hashable, Sendable {
    /// A row has a hairline under it unless it is the last.
    static func dividesBelow(_ row: HistoryPreviewRow, in rows: [HistoryPreviewRow]) -> Bool { row.id != rows.last?.id }

    /// "Previewing 20:47".
    let title: String
    /// "From 20:47 to now".
    let since: String
    let rows: [HistoryPreviewRow]

    static let note = "Nothing changes until you restore. Later changes stay in history."
    static let deltaNote = "ΔE, 0.02 is just visible"
}

/// One branch: a head of the history tree (screen 16).
struct BranchModel: Hashable, Sendable, Identifiable {
    let head: UUID
    let name: String
    /// "main" for the first branch.
    let label: String
    let changes: Int
    let strip: [OKLCH]
    let isMain: Bool
    let isCurrent: Bool

    var id: UUID { head }
}

/// One figure of a Compare column, with its difference from main (screen 16).
struct CompareMetric: Hashable, Sendable {
    let title: String
    let value: String
    /// "+0.12"; nil on main.
    let delta: String?
    let rising: Bool
}

struct CompareColumn: Hashable, Sendable, Identifiable {
    let branch: BranchModel
    let metrics: [CompareMetric]

    var id: UUID { branch.head }
    var isMain: Bool { branch.isMain }
    var isCurrent: Bool { branch.isCurrent }
}

/// The branch graph over Compare (screen 16): records along x in order, one lane per branch shown.
struct BranchGraph: Hashable, Sendable {
    struct Node: Hashable, Sendable {
        /// 0 ... 1 along the graph.
        let x: Double
        let lane: Int
        let isHead: Bool
    }

    struct Lane: Hashable, Sendable {
        let name: String
        /// Where it leaves its parent lane, nil for main.
        let forkX: Double?
        let forkLane: Int
        let headX: Double
        let isCurrent: Bool
    }

    let nodes: [Node]
    let lanes: [Lane]
    /// "from image", under the start.
    let source: String?
}

struct CompareModel: Hashable, Sendable {
    let columns: [CompareColumn]
    let graph: BranchGraph

    static let note = "Branches keep every change. Nothing is lost when you switch."
}

// MARK: - Session

extension PaletteSession {
    /// Compare shows main and at most two more branches: screen 16 draws three, with a colour for each lane.
    static let compareLimit = 3

    nonisolated static func isAttached(_ r: HistoryRecord) -> Bool { r.change.isSnapshot && r.parent != nil }

    /// The record the palette shows: the saved cursor, else the newest record.
    var cursorID: UUID? {
        guard let log = history else { return nil }
        return Self.cursor(in: log, saved: document?.historyCursor)
    }

    var canUndo: Bool {
        branchEditReady(branchUndo.last) || pendingRecords || (cursorID.flatMap { history?.record($0)?.parent } != nil)
    }

    var canRedo: Bool {
        if branchEditReady(branchRedo.last) { return true }
        guard !pendingRecords, let c = cursorID, let log = history else { return false }
        return !log.children(of: c).isEmpty
    }

    /// Writes every pending change, then reads the history and the saved cursor back.
    func syncHistory() async {
        await flush()
        guard let env = environment, let id = openID,
              let doc = try? await env.store.load(id), let log = try? await env.store.loadHistory(for: id),
              openID == id else { return }
        // Audit 6, S1: the states and facts the new history needs are worked out before it is shown.
        let derived = await deriveHistory(log, cursor: Self.cursor(in: log, saved: doc.historyCursor), rows: historyOpen)
        guard openID == id else { return }
        applyHistory(derived)
        history = log
        document?.historyCursor = doc.historyCursor
        pendingRecords = false
        pendingShuffle = false
        cursorMovePending = false
        if let c = cursorID { remember(log.path(to: c)) }
        normaliseBranchNames()
    }

    private func remember(_ path: [UUID]) {
        // Written only when it changes: the history panel's line follows these.
        for (a, b) in zip(path, path.dropFirst()) where visitedChild[a] != b { visitedChild[a] = b }
    }

    /// The head reached from a record by the children visited last (else the newest).
    func headFollowing(_ id: UUID, in log: HistoryLog) -> UUID {
        Self.headFollowing(id, in: log, visited: visitedChild)
    }

    // MARK: Moving the cursor

    /// Moves the palette to the state at a record: the document, tokens and strip follow, the cursor is saved
    /// through the autosaver and no history record is added.
    @discardableResult func moveCursor(to id: UUID) async -> Bool {
        await syncHistory()
        return await moveLoadedCursor(to: id)
    }

    /// Audit 6, S1: a state the cache does not hold is replayed off the main actor; the palette stays as it is
    /// until it is ready.
    private func moveLoadedCursor(to id: UUID) async -> Bool {
        guard document != nil, let log = history, let r = log.record(id), !Self.isAttached(r), id != cursorID
        else { return false }
        let opened = openID
        var state = historyStates?.cached(id)
        let neighbours = [r.parent].compactMap { $0 } + log.children(of: id).map(\.id)
        if state == nil || neighbours.contains(where: { historyFacts[$0] == nil }) {
            let derived = await deriveHistory(log, cursor: id, stateFor: state == nil ? id : nil, rows: historyOpen)
            guard openID == opened, history?.lastSeq == log.lastSeq, history?.records.count == log.records.count
            else { return false }
            applyHistory(derived)
            state = state ?? derived?.state
        }
        guard var doc = document, let state, id != cursorID else { return false }
        clearPreviews()
        doc.palette = state.palette
        doc.roles = state.roles
        doc.tokens = state.tokens
        doc.historyCursor = id
        document = doc
        nextParent = id
        cursorMovePending = true
        selection = selection.filter { s in state.palette.tones.contains { $0.id == s } }
        remember(log.path(to: id))
        saveState = .unsaved
        note(doc, [])
        return true
    }

    /// Drops every preview: drag, alternative, What's missing try, split and history preview.
    func clearPreviews() {
        previewPalette = nil
        alternativeIndex = nil
        missingTryIndex = nil
        splitState = nil
        historyPreviewID = nil
        copied = nil
        tokenPreview = nil
    }

    // MARK: Undo names (audit 1, S11)

    /// What ⌘Z takes back, in the history panel's words; nil when there is nothing to undo.
    var undoActionName: String? {
        guard canUndo else { return nil }
        if branchEditReady(branchUndo.last) { return Self.branchChangeName }
        if pendingRecords { return pendingChangeName ?? Self.genericChangeName }
        return cursorID.flatMap(stepName) ?? pendingChangeName ?? Self.genericChangeName
    }

    /// What ⇧⌘Z does again; nil when there is nothing to redo.
    var redoActionName: String? {
        guard canRedo else { return nil }
        if branchEditReady(branchRedo.last) { return Self.branchChangeName }
        guard let c = cursorID, let log = history else { return nil }
        let kids = log.children(of: c)
        guard let next = visitedChild[c].flatMap({ v in kids.first { $0.id == v } }) ?? kids.last else { return nil }
        return stepName(next.id) ?? Self.genericChangeName
    }

    static let branchChangeName = "Branch change"
    static let genericChangeName = "Change"

    /// A record's line in the history panel.
    /// Audit 6, S1: from the record's facts, worked out off the main actor; until they are ready, nil (the
    /// change's own name or "Change" shows).
    func stepName(_ id: UUID) -> String? {
        guard let log = history, environment != nil, let doc = document, let r = log.record(id),
              !r.change.isSnapshot else { return nil }
        guard let facts = historyFacts[id] else {
            requestHistoryFacts([id])
            return nil
        }
        return renderStep(facts.words, log: log, doc: doc)
    }

    /// The name of the change just noted, while its record is not in the history yet.
    func nameChange(_ change: HistoryChange, before: Palette?, after: PaletteDocument) {
        let r = HistoryRecord(id: UUID(), parent: nil, seq: 0, date: Date(), change: change)
        pendingChangeName = renderStep(Self.words(r, before: before, after: after.palette),
                                       log: history ?? HistoryLog(records: []), doc: after)
    }

    /// Words with the tone names of the palette shown now and the branch names of the document.
    func renderStep(_ words: StepWords, log: HistoryLog, doc: PaletteDocument) -> String {
        var branches: [HistoryBranch]?
        return Self.render(words, stepNaming(log, doc: doc), branches: &branches)
    }

    /// The names the shown palette gives its unnamed tones, kept while the palette is the same.
    var shownToneNames: [UUID: String] {
        guard let naming = environment?.naming else { return [:] }
        if let memo = toneNamesMemo, memo.palette == palette { return memo.names }
        let names = Self.autoToneNames(palette?.displayed.tones ?? [], naming: naming)
        toneNamesMemo = (palette, names)
        return names
    }

    func stepNaming(_ log: HistoryLog, doc: PaletteDocument) -> StepNaming {
        StepNaming(names: shownToneNames, naming: environment?.naming, log: log, doc: doc, visitedChild: visitedChild)
    }

    /// ⌘Z: to the cursor's parent.
    @discardableResult func undo() async -> Bool {
        // Audit 1, S30: a document switched while the history was read is not the one this acts on.
        let opened = openID
        await syncHistory()
        guard openID == opened, opened != nil else { return false }
        if takeBranchEdit(from: \.branchUndo, to: \.branchRedo) { return true }
        guard let c = cursorID, let p = history?.record(c)?.parent else { return false }
        visitedChild[p] = c
        return await moveLoadedCursor(to: p)
    }

    /// ⇧⌘Z: forward along the child visited last.
    @discardableResult func redo() async -> Bool {
        // Audit 1, S30: a document switched while the history was read is not the one this acts on.
        let opened = openID
        await syncHistory()
        guard openID == opened, opened != nil else { return false }
        if takeBranchEdit(from: \.branchRedo, to: \.branchUndo) { return true }
        guard let c = cursorID, let log = history else { return false }
        let kids = log.children(of: c)
        guard let newest = kids.last else { return false }
        let next = visitedChild[c].flatMap { v in kids.first { $0.id == v } } ?? newest
        return await moveLoadedCursor(to: next.id)
    }

    // MARK: Previous shuffle (screen 13)

    private func lastShuffle(to id: UUID, in log: HistoryLog) -> HistoryRecord? {
        for rid in log.path(to: id).reversed() {
            guard let r = log.record(rid) else { continue }
            if case .palette(let k) = r.change, Self.isShuffle(k) { return r }
        }
        return nil
    }

    nonisolated static func isShuffle(_ k: OperationKind) -> Bool {
        switch k {
        case .shuffleTone, .shufflePalette: true
        default: false
        }
    }

    var canPreviousShuffle: Bool {
        if pendingShuffle { return true }
        guard let c = cursorID, let log = history else { return false }
        return lastShuffle(to: c, in: log)?.parent != nil
    }

    /// Back to the state before the last shuffle on the path to the cursor.
    @discardableResult func previousShuffle() async -> Bool {
        let opened = openID
        await syncHistory()
        guard openID == opened, opened != nil else { return false }
        guard let c = cursorID, let log = history, let p = lastShuffle(to: c, in: log)?.parent else { return false }
        return await moveLoadedCursor(to: p)
    }

    static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    // MARK: History panel (screen 26)

    /// ⌘Y and the toolbar's History button, on every stage of an open palette: the history panel in the
    /// inspector, which shows if it was hidden; Compare and Role shuffle (which draw none) close.
    func openHistory() async {
        guard document != nil else { return }
        await syncHistory()
        // Audit 6, S7: the line is put in words off the main actor before the panel shows.
        if let log = history, let doc = document, let c = cursorID,
           historyRows?.key != rowsKey(log, cursor: c, doc: doc) {
            let opened = openID
            let derived = await deriveHistory(log, cursor: c, rows: true)
            guard openID == opened else { return }
            applyHistory(derived)
        }
        compareOpen = false
        roleShuffleOpen = false
        inspectorVisible = true
        historyOpen = true
    }

    func closeHistory() {
        cancelHistoryPreview()
        historyOpen = false
    }

    /// ⌘Y and the toolbar's History button.
    func toggleHistory() {
        if historyOpen { closeHistory() } else { Task { await openHistory() } }
    }

    /// The key of the history panel's line: the history, the line's head and how names read.
    func rowsKey(_ log: HistoryLog, cursor c: UUID, doc: PaletteDocument) -> HistoryRows.Key {
        HistoryRows.Key(lastSeq: log.lastSeq, count: log.records.count, first: log.records.first?.id,
                        head: headFollowing(c, in: log), names: shownToneNames, branchNames: doc.branchNames,
                        docName: doc.name, visited: visitedRevision, day: Calendar.current.startOfDay(for: Date()))
    }

    /// Audit 6, S1 and S7: built from the line put in words off the main actor; when the history or the names move
    /// on, the last line shows until the new one is ready. The filter and the now and previewed marks are applied
    /// here, once per change.
    var historyPanel: HistoryPanelModel? {
        guard historyOpen, let log = history, environment != nil, let doc = document else { return nil }
        guard let c = cursorID else { return HistoryPanelModel(subtitle: Self.todaySubtitle(0), entries: []) }
        let key = rowsKey(log, cursor: c, doc: doc)
        if historyRows?.key != key { requestHistoryRows(key) }
        let versions = doc.versions.reversed().map {
            SavedVersionEntry(id: $0.recordID, name: $0.name, time: Self.timeFormat.string(from: $0.date),
                              isPreviewed: $0.recordID == historyPreviewID)
        }
        guard let rows = historyRows else {
            return HistoryPanelModel(subtitle: Self.todaySubtitle(0), entries: [], versions: versions)
        }
        let marks = HistoryPanelMemo(rows: rows.key, filter: historyFilter, cursor: c, previewed: historyPreviewID)
        let entries: [HistoryEntry]
        if let memo = historyPanelMemo, memo.key == marks {
            entries = memo.entries
        } else {
            entries = rows.rows.compactMap { r in
                switch historyFilter {
                case .all: break
                case .shuffles: if !r.shuffle { return nil }
                case .edits: if r.shuffle || r.isSnapshot { return nil }
                }
                return HistoryEntry(id: r.id, title: r.title, icon: r.icon, time: r.time, strip: r.strip,
                                    isCurrent: r.id == c, isPreviewed: r.id == historyPreviewID)
            }
            historyPanelMemo = (marks, entries)
        }
        return HistoryPanelModel(subtitle: Self.todaySubtitle(rows.today), entries: entries, versions: versions)
    }

    static func todaySubtitle(_ today: Int) -> String { "\(today) \(today == 1 ? "change" : "changes") today" }

    // MARK: Saved versions (⌘S, screen 26)

    /// ⌘S: names the current history record "Version N" (doc 07: a named version in history). The document keeps
    /// the marker; no history record is added. A record is marked once.
    @discardableResult func saveVersion() async -> Bool {
        // X2: ⌘S names "now"; while an earlier state is shown it waits, as every edit does (D114).
        if refusesEditWhilePreviewingHistory() { return false }
        await syncHistory()
        guard var doc = document, let c = cursorID, !doc.versions.contains(where: { $0.recordID == c }) else {
            return false
        }
        doc.versions.append(SavedVersion(recordID: c, name: "Version \(doc.versions.count + 1)", date: Date()))
        document = doc
        saveState = .unsaved
        note(doc, [])
        return true
    }

    /// Renames a saved version in place; an empty name keeps the old one.
    @discardableResult func renameVersion(_ recordID: UUID, to name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var doc = document, let i = doc.versions.firstIndex(where: { $0.recordID == recordID })
        else { return false }
        guard doc.versions[i].name != trimmed else { return true }
        doc.versions[i].name = trimmed
        document = doc
        saveState = .unsaved
        note(doc, [])
        return true
    }

    /// Clicking a saved version previews its state like any history entry (Restore this moves there).
    func previewVersion(_ recordID: UUID) { previewHistory(recordID) }

    /// Clicking an entry: its state shows until Restore this or Back to now. The current entry ends a preview.
    /// Audit 6, S1: a state the cache does not hold is replayed off the main actor; the palette shows what it
    /// showed until it is ready.
    func previewHistory(_ id: UUID) {
        guard historyOpen, let log = history, environment != nil else { return }
        if id == cursorID { cancelHistoryPreview(); return }
        guard let r = log.record(id), !Self.isAttached(r) else { return }
        historyPreviewWanted = id
        if let state = historyStates?.cached(id) {
            showHistoryPreview(id, state.palette)
            return
        }
        let opened = openID
        let previous = historyRefresh
        historyRefresh = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            let derived = await self.deriveHistory(log, cursor: self.cursorID, stateFor: id)
            guard self.openID == opened else { return }
            self.applyHistory(derived)
            guard self.historyOpen, self.historyPreviewWanted == id, let state = derived?.state else { return }
            self.showHistoryPreview(id, state.palette)
        }
    }

    private func showHistoryPreview(_ id: UUID, _ palette: Palette) {
        clearPreviews()
        previewPalette = palette
        historyPreviewID = id
    }

    /// Back to now and esc.
    func cancelHistoryPreview() {
        historyPreviewWanted = nil
        guard historyPreviewID != nil else { return }
        historyPreviewID = nil
        previewPalette = nil
    }

    /// Restore this and ↵: the cursor moves to the previewed record.
    @discardableResult func restoreHistoryPreview() async -> Bool {
        guard let id = historyPreviewID else { return false }
        return await moveCursor(to: id)
    }

    var historyPreview: HistoryPreviewModel? {
        guard let id = historyPreviewID, let r = history?.record(id), let doc = document, let then = previewPalette else {
            return nil
        }
        let time = Self.timeFormat.string(from: r.date)
        let now = doc.palette.displayed.tones
        let rows = then.displayed.tones.compactMap { t -> HistoryPreviewRow? in
            guard let n = now.first(where: { $0.id == t.id }),
                  let base = doc.palette.tones.first(where: { $0.id == t.id }) else { return nil }
            let d = t.color.mapped(to: .sRGB).lab.distance(to: n.color.mapped(to: .sRGB).lab)
            return HistoryPreviewRow(id: t.id, name: toneName(base), then: t.color, now: n.color,
                                     deltaE: "ΔE " + String(format: "%.3f", d), visible: d >= Threshold.jnd)
        }
        return HistoryPreviewModel(title: "Previewing \(time)", since: "From \(time) to now", rows: rows)
    }

    /// The first entry: where the palette came from (screen 26: "Opened from fuji-dawn.jpg").
    nonisolated static func opened(_ source: Source) -> (title: String, icon: TablerIcon, shuffle: Bool) {
        switch source {
        case .image(_, let fileName): ("Opened from \(fileName)", .photo, false)
        case .topic(let text): ("Opened from \u{201C}\(text)\u{201D}", .sparkles, false)
        case .library: ("Opened from the library", .books, false)
        case .seed: ("Opened from a seed colour", .droplet, false)
        case .harmony: ("Opened from Harmony", .circles, false)
        case .manual: ("Started", .palette, false)
        }
    }

    /// Screen 16's line under the start of the graph.
    static func graphSource(_ source: Source) -> String? {
        switch source {
        case .image: "from image"
        case .topic: "from topic"
        case .library: "from library"
        case .seed: "from seed colour"
        case .harmony: "from harmony"
        case .manual: nil
        }
    }

    // MARK: Branches (screen 16)

    private func branchName(_ head: UUID, index: Int, doc: PaletteDocument) -> String {
        Self.branchName(head, index: index, doc: doc)
    }

    /// The newest record on the line from `id` (the head its later changes reached).
    static func newestHead(from id: UUID, in log: HistoryLog) -> UUID {
        var head = id
        while let next = log.children(of: head).last { head = next.id }
        return head
    }

    /// The head of the main line: the branch Make main chose, else the history's own (the older children).
    static func mainHead(_ log: HistoryLog, doc: PaletteDocument, branches: [HistoryBranch]? = nil) -> UUID? {
        let branches = branches ?? log.branches
        let heads = Set(branches.map(\.head))
        if let m = doc.mainHead, log.record(m) != nil {
            let head = newestHead(from: m, in: log)
            if heads.contains(head) { return head }
        }
        return branches.first?.head
    }

    /// Every head, main first, the one the cursor is on marked. Main is the history's own line (the older children)
    /// unless Make main chose another; the rest keep the history's order.
    var branchList: [BranchModel] {
        guard let log = history, let doc = document, environment != nil else { return [] }
        // Audit 6, S1: strips from the heads' facts, worked out off the main actor.
        let shape = shape(of: log)
        let missing = shape.heads.filter { historyFacts[$0] == nil }
        if !missing.isEmpty { requestHistoryFacts(missing) }
        let current = cursorID.map { headFollowing($0, in: log) }
        let main = Self.mainHead(log, doc: doc, branches: shape.branches)
        let indexed = Array(shape.branches.enumerated())
        let ordered = indexed.filter { $0.element.head == main } + indexed.filter { $0.element.head != main }
        return ordered.map { i, b in
            let name = branchName(b.head, index: i, doc: doc)
            let isMain = b.head == main
            let label = isMain ? "main" : (name.split(separator: " ").first.map { $0.lowercased() } ?? "")
            return BranchModel(head: b.head, name: name, label: label, changes: b.changes,
                               strip: historyFacts[b.head]?.strip ?? [],
                               isMain: isMain, isCurrent: b.head == current)
        }
    }

    // MARK: Rename and Make main (Group 7A)

    /// The name made unique against `taken`, case ignored: a clash adds " 2" (then " 3" and on).
    static func uniqueBranchName(_ name: String, taken: [String]) -> String {
        let used = Set(taken.map { $0.lowercased() })
        guard used.contains(name.lowercased()) else { return name }
        var n = 2
        while used.contains("\(name) \(n)".lowercased()) { n += 1 }
        return "\(name) \(n)"
    }

    /// Renames a branch (double-click its name, or Rename in its menu). The name is trimmed; an empty one keeps the
    /// old name and returns nil. A name another branch has (case ignored) gets " 2". One undoable change.
    @discardableResult func renameBranch(_ head: UUID, to proposed: String) -> String? {
        let trimmed = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = branchList
        guard !trimmed.isEmpty, var doc = document, let branch = all.first(where: { $0.head == head }) else { return nil }
        let name = Self.uniqueBranchName(trimmed, taken: all.filter { $0.head != head }.map(\.name))
        guard name != branch.name else { return name }
        recordBranchEdit(doc)
        doc.branchNames[head] = name
        commitBranchEdit(doc)
        return name
    }

    static let previousMainName = "previous main"

    /// Make main: that branch becomes the main line and the old main a branch named "previous main" (made unique).
    /// No history record is written and nothing is asked; ⌘Z puts both back.
    @discardableResult func makeMain(_ head: UUID) -> Bool {
        let all = branchList
        guard var doc = document, let old = all.first, old.head != head, all.contains(where: { $0.head == head }) else {
            return false
        }
        recordBranchEdit(doc)
        let others = all.filter { $0.head != old.head }.map(\.name)
        doc.branchNames[old.head] = Self.uniqueBranchName(Self.previousMainName, taken: others)
        doc.branchNames[head] = all.first { $0.head == head }?.name
        doc.mainHead = head
        commitBranchEdit(doc)
        return true
    }

    /// The branch names and main before (or after) a rename or Make main, and the history it applies to.
    struct BranchEdit: Sendable {
        let names: [UUID: String]
        let mainHead: UUID?
        let cursor: UUID?
        let records: Int
    }

    private func branchEdit(_ doc: PaletteDocument) -> BranchEdit {
        BranchEdit(names: doc.branchNames, mainHead: doc.mainHead, cursor: cursorID, records: history?.records.count ?? 0)
    }

    private func recordBranchEdit(_ doc: PaletteDocument) {
        branchUndo.append(branchEdit(doc))
        branchRedo.removeAll()
    }

    private func commitBranchEdit(_ doc: PaletteDocument) {
        document = doc
        saveState = .unsaved
        note(doc, [])
    }

    /// An edit can be undone or redone while the history has not moved since it was made.
    func branchEditReady(_ edit: BranchEdit?) -> Bool {
        guard let edit, !pendingRecords else { return false }
        return edit.cursor == cursorID && edit.records == (history?.records.count ?? 0)
    }

    /// Puts back the newest edit of one stack and keeps the state it replaced on the other. A stale stack (the
    /// history moved since) is dropped.
    private func takeBranchEdit(from: ReferenceWritableKeyPath<PaletteSession, [BranchEdit]>,
                                to: ReferenceWritableKeyPath<PaletteSession, [BranchEdit]>) -> Bool {
        guard let edit = self[keyPath: from].last, var doc = document else { return false }
        guard branchEditReady(edit) else {
            branchUndo.removeAll()
            branchRedo.removeAll()
            return false
        }
        self[keyPath: from].removeLast()
        self[keyPath: to].append(branchEdit(doc))
        doc.branchNames = edit.names
        doc.mainHead = edit.mainHead
        commitBranchEdit(doc)
        return true
    }

    /// B and the Branch buttons: a branch can start from any change. Only a palette with no change yet (its
    /// starting state alone) has nothing to branch from; `branchUnavailableReason` says so.
    var canBranch: Bool { branchUnavailableReason == nil }

    /// Why Branch is unavailable now, for its tooltip; nil when it can run.
    var branchUnavailableReason: String? {
        guard document != nil else { return "Open a palette to branch it" }
        // A change still being saved is a change to branch from: newBranch waits for it (D98).
        if pendingRecords { return nil }
        guard let c = cursorID, let log = history else { return "Make a change first: a branch starts from a change" }
        if !log.children(of: c).isEmpty { return nil }
        return Self.forkPoint(of: c, in: log) == nil ? "Make a change first: a branch starts from a change" : nil
    }

    /// The record a branch from `c` at the end of its line forks from: its parent (past an attached snapshot).
    static func forkPoint(of c: UUID, in log: HistoryLog) -> UUID? {
        var p = log.record(c)?.parent
        while let id = p, let r = log.record(id), isAttached(r) { p = r.parent }
        return p
    }

    /// B and New branch (D33): branches, or, when it cannot, says why in an info toast (the reason the menu
    /// item's tooltip gives) instead of doing nothing.
    @discardableResult func branchOrSayWhy() async -> Bool {
        if await newBranch() { return true }
        if historyPreviewID != nil { return false }
        if let reason = branchUnavailableReason { toastCenter.push(.message(reason), kind: .info) }
        return false
    }

    /// Starts a branch from the current state, named with the next default name ("Branch N"), and switches to it:
    /// - with later changes after the cursor, a record that keeps the state ("Started branch", screen 26) as a
    ///   new child of the cursor;
    /// - at the end of the line (the latest change), the cursor's change again beside it, from the same parent,
    ///   so a second line with the same state exists, then the "Started branch" record on it.
    /// Asks for nothing. The palette shown does not change.
    @discardableResult func newBranch() async -> Bool {
        // X2: a branch starts from "now"; while an earlier state is shown it waits, as every edit does (D114).
        if refusesEditWhilePreviewingHistory() { return false }
        let opened = openID
        await syncHistory()
        guard openID == opened, opened != nil, canBranch, let c = cursorID, let log = history, let doc = document, let cursor = log.record(c) else {
            return false
        }
        let name = "Branch \(log.branches.count + 1)"
        clearPreviews()
        saveState = .unsaved
        let marker = HistoryChangeInput(change: .palette(.rename(doc.palette.name)), parent: nil)
        if !log.children(of: c).isEmpty {
            note(doc, [HistoryChangeInput(change: .palette(.rename(doc.palette.name)), parent: c)])
        } else {
            // Safe: canBranch found the fork point.
            guard let fork = Self.forkPoint(of: c, in: log) else { return false }
            note(doc, [HistoryChangeInput(change: cursor.change, parent: fork), marker])
        }
        nextParent = nil
        await syncHistory()
        guard openID == opened, let newCursor = document?.historyCursor, newCursor != c, var named = document else { return false }
        named.branchNames[newCursor] = name
        document = named
        saveState = .unsaved
        note(named, [])
        // Audit 2, I66 (decided): a branch says it started (nothing else shows it with the history panel closed).
        toastCenter.push(.message(Self.startedBranchText(name)), kind: .info)
        return true
    }

    nonisolated static func startedBranchText(_ name: String) -> String { "Started \(name)" }

    /// Continue here: the cursor to that branch's head.
    @discardableResult func switchBranch(to head: UUID) async -> Bool {
        await moveCursor(to: head)
    }

    /// A name stays with its branch: when its head gets a later change, it moves to the new head.
    func normaliseBranchNames() {
        guard var doc = document, let log = history, !doc.branchNames.isEmpty || doc.mainHead != nil else { return }
        var names = [UUID: String]()
        let order = doc.branchNames.sorted { (log.record($0.key)?.seq ?? 0) < (log.record($1.key)?.seq ?? 0) }
        for (id, name) in order where log.record(id) != nil {
            let head = Self.newestHead(from: id, in: log)
            if names[head] == nil { names[head] = name }
        }
        // Main follows its branch too.
        let main = doc.mainHead.flatMap { log.record($0) != nil ? Self.newestHead(from: $0, in: log) : nil }
        guard names != doc.branchNames || main != doc.mainHead else { return }
        doc.branchNames = names
        doc.mainHead = main
        document = doc
        note(doc, [])
    }

    // MARK: Compare (screen 16)

    func openCompare() async {
        await syncHistory()
        clearPreviews()
        historyOpen = false
        compareOpen = true
    }

    func closeCompare() { compareOpen = false }

    /// Audit 2, I84: why a tone or shuffle command is off while Compare is open.
    nonisolated static let closeCompareFirst = "Close Compare first"

    func toggleCompare() {
        if compareOpen { closeCompare() } else { Task { await openCompare() } }
    }

    /// There is something to compare when there are two branches.
    var canCompare: Bool { history.map { shape(of: $0).heads.count > 1 } ?? false }

    var compareModel: CompareModel? {
        guard compareOpen, let log = history, environment != nil, let doc = document else { return nil }
        let all = branchList
        guard let main = all.first else { return nil }
        var shown = [main]
        if let current = all.first(where: \.isCurrent), !current.isMain { shown.append(current) }
        let newest = all.dropFirst().sorted { (log.record($0.head)?.seq ?? 0) > (log.record($1.head)?.seq ?? 0) }
        for b in newest where shown.count < Self.compareLimit && !shown.contains(b) { shown.append(b) }
        // Safe: shown is a subset of all.
        shown.sort { a, b in all.firstIndex(of: a)! < all.firstIndex(of: b)! }

        // Audit 6, S1: from the heads' facts, worked out off the main actor (branchList asks for missing ones).
        func figures(_ head: UUID) -> [Double] { historyFacts[head]?.figures ?? [0, 0, 0, 0, 0] }
        let titles = ["Temperature", "Lightness", "Chroma", "Text on ground", "Accent on ground"]
        let formats = [KValueFormat(decimals: 2, signed: true), KValueFormat(decimals: 2), KValueFormat(decimals: 3),
                       KValueFormat(decimals: 2), KValueFormat(decimals: 2)]
        let base = figures(main.head)
        let columns = shown.map { b in
            let v = figures(b.head)
            let metrics = titles.indices.map { i in
                let d = v[i] - base[i]
                return CompareMetric(title: titles[i], value: formats[i].string(v[i]),
                                     delta: b.isMain ? nil : KValueFormat(decimals: 2, signed: true).string(d),
                                     rising: d >= 0)
            }
            return CompareColumn(branch: b, metrics: metrics)
        }
        return CompareModel(columns: columns, graph: graph(shown, log: log, source: doc.palette.source))
    }

    private func graph(_ shown: [BranchModel], log: HistoryLog, source: Source) -> BranchGraph {
        let lines = shown.map { log.path(to: $0.head) }
        var lane = [UUID: Int]()
        for (i, line) in lines.enumerated() { for id in line where lane[id] == nil { lane[id] = i } }
        let ids = lane.keys.sorted { (log.record($0)?.seq ?? 0) < (log.record($1)?.seq ?? 0) }
        let span = Double(max(ids.count - 1, 1))
        var x = [UUID: Double]()
        for (i, id) in ids.enumerated() { x[id] = Double(i) / span }
        let heads = Set(shown.map(\.head))
        // Safe: x and lane are filled for every id in ids above.
        let nodes = ids.map { BranchGraph.Node(x: x[$0]!, lane: lane[$0]!, isHead: heads.contains($0)) }
        let lanes = shown.enumerated().map { i, b in
            let fork = i == 0 ? nil : lines[i].last { lane[$0]! < i }
            return BranchGraph.Lane(name: b.name, forkX: fork.flatMap { x[$0] }, forkLane: fork.flatMap { lane[$0] } ?? 0,
                                    headX: x[b.head] ?? 1, isCurrent: b.isCurrent)
        }
        return BranchGraph(nodes: nodes, lanes: lanes, source: Self.graphSource(source))
    }
}
