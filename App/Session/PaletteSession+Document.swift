import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic

/// The toolbar's saved state (screen 13 draws "Saved").
enum SaveState: Sendable, Hashable {
    case saved
    /// Changes not yet written.
    case unsaved
    /// The last save failed; its work is kept and the next change or flush retries it.
    case failed(String)
}

/// One palette's autosaver behind a clock-free face, so the session does not depend on the clock type.
struct AutosaveHandle: Sendable {
    let noteChange: @Sendable (PaletteDocument, [HistoryChangeInput]) async -> Void
    /// The error when work is still unsaved after the flush, else nil.
    let flush: @Sendable () async -> String?
    let events: AsyncStream<AutosaveEvent>
    /// The palette was renamed in the store (audit 1, S27).
    var renamed: @Sendable (String) async -> Void = { _ in }

    init<C: Clock>(_ saver: Autosaver<C>) where C.Duration == Duration {
        noteChange = { doc, records in await saver.noteChange(document: doc, records: records) }
        flush = { await saver.flush() }
        events = saver.events
        renamed = { await saver.renamed($0) }
    }

    /// For tests: a saver of the test's own.
    init(noteChange: @escaping @Sendable (PaletteDocument, [HistoryChangeInput]) async -> Void,
         flush: @escaping @Sendable () async -> String?, events: AsyncStream<AutosaveEvent>) {
        self.noteChange = noteChange
        self.flush = flush
        self.events = events
    }
}

extension PaletteSession {
    /// What an open palette needs from the app: the store, the token naming and an autosaver per palette.
    struct Environment: Sendable {
        let store: PaletteStore
        let naming: Naming
        let makeSaver: @Sendable (UUID) -> AutosaveHandle
        /// Export folders: security-scoped bookmarks; tests count the folder accesses.
        var bookmarks: any BookmarkResolver = SecurityScopedBookmarks()

        init(store: PaletteStore, naming: Naming, makeSaver: @escaping @Sendable (UUID) -> AutosaveHandle) {
            self.store = store
            self.naming = naming
            self.makeSaver = makeSaver
        }

        /// The app's: the real clock, 500 ms and 5 s (doc 08 5.2).
        static func live(store: PaletteStore, naming: Naming) -> Environment {
            Environment(store: store, naming: naming) { id in
                AutosaveHandle(Autosaver(store: store, paletteID: id, clock: ContinuousClock(), naming: naming))
            }
        }
    }

    // MARK: Opening and closing

    /// Connects the session to the store; opens the palette the window shows, if any.
    func attach(_ environment: Environment) {
        guard self.environment == nil else { return }
        self.environment = environment
        destinationChanged()
    }

    /// Waits until the destination's palette is open (or closed).
    func settled() async {
        while let t = transition {
            await t.value
            if transition == t { break }
        }
    }

    func destinationChanged() {
        let previous = transition
        transition = Task { [weak self] in
            await previous?.value
            await self?.syncDocument()
        }
    }

    /// Opens the destination's palette, flushing and closing the one before.
    private func syncDocument() async {
        let want = destination.paletteID
        // A16: the message belongs to the palette that failed; another destination clears it.
        if openFailed != want { openFailed = nil }
        guard want != openID else { return }
        if openID != nil { await close() }
        openFailed = nil
        guard let want, let env = environment else { return }
        do {
            let doc = try await env.store.load(want)
            let log = try await env.store.loadHistory(for: want)
            // Audit 2, I32: the origin photo is decoded off the main thread with the document, so the palette
            // inspector draws it on its first frame and on every return to it.
            let photo = await Self.originPhoto(for: doc, store: env.store)
            // The destination may have moved on while loading.
            guard destination.paletteID == want else { return }
            // Audit 6, S1: the history's checkpoints and the cursor's facts, worked out off the main actor.
            let derived = await deriveHistory(log, cursor: Self.cursor(in: log, saved: doc.historyCursor), fresh: true)
            guard destination.paletteID == want else { return }
            originPhoto = photo
            open(doc, history: log, env: env)
            applyHistory(derived)
            // Audit 1, S19: a damaged history was set aside; said once, here.
            if log.damagedSetAside != nil {
                toastCenter.push(.message(Self.damagedHistoryMessage(doc.name)), kind: .error)
            }
        } catch {
            AppServices.log.error("Cannot open palette \(want, privacy: .public): \(String(describing: error), privacy: .public)")
            if await !env.store.contains(want) {
                if destination.paletteID == want { destination = .start }
            } else if destination.paletteID == want {
                // A16: the file is there but cannot be read: the page says so instead of a bare stage name.
                openFailed = want
            }
        }
    }

    private func open(_ doc: PaletteDocument, history log: HistoryLog, env: Environment) {
        let saver = env.makeSaver(doc.id)
        openID = doc.id
        document = doc
        lastNotedPalette = doc.palette
        pendingChangeName = nil
        history = log
        previewPalette = nil
        selection = []
        saveState = .saved
        nextParent = doc.historyCursor.flatMap { log.record($0) != nil ? $0 : nil }
        resetHistoryState()
        self.saver = saver
        let id = doc.id
        listener = Task { [weak self] in
            for await event in saver.events {
                await self?.handle(event, for: id)
            }
        }
    }

    static func paletteGoneMessage(_ name: String) -> String {
        "\u{201C}\(name)\u{201D} was moved or deleted outside Koppsa."
    }

    static func damagedHistoryMessage(_ name: String) -> String {
        "The history of \(name) was damaged, so a new one starts here. The old file was kept."
    }

    /// Flushes the autosaver, then lets the palette go.
    private func close() async {
        await flush()
        listener?.cancel()
        listener = nil
        saver = nil
        openID = nil
        document = nil
        history = nil
        previewPalette = nil
        selection = []
        saveState = .saved
        resetHistoryState()
    }

    /// History, Compare and the cursor's bookkeeping start empty for each palette opened.
    private func resetHistoryState() {
        historyOpen = false
        historyPreviewID = nil
        compareOpen = false
        pendingRecords = false
        pendingShuffle = false
        cursorMovePending = false
        visitedChild = [:]
        historyStates = nil
        historyFacts = [:]
        historyRows = nil
        historyRowsPending = nil
        historyShape = nil
        historyFactsPending = []
        historyPanelMemo = nil
        historyPreviewWanted = nil
        splitState = nil
        exportStored = document.flatMap { exportDrafts[$0.id] }
        // Audit 1, S13: a palette opens with tone by tone closed.
        toneByTone = false
        exportFlow = nil
        exportToast = nil
        exportMessage = nil
        missingTryIndex = nil
        whatsMissingOpen = false
        roleShuffleOpen = false
    }

    /// Writes every pending change now (window close, app quit, leaving the palette). Returns the error when a change
    /// is still unsaved because the save failed (the toolbar then shows it at once), else nil.
    @discardableResult func flush() async -> String? {
        // K3: an open wallpaper writes its changes too.
        let wallpaperFailure = await wallpapersModel?.editor?.flush()
        await noted()
        guard let saver else { return wallpaperFailure }
        let failure = await saver.flush()
        if let failure { saveState = .failed(failure) }
        return failure
    }

    /// Waits until every change made so far has reached the autosaver.
    func noted() async {
        while let n = notes {
            await n.value
            if notes == n { break }
        }
    }

    var hasUnsavedChanges: Bool { saveState != .saved || wallpapersModel?.editor?.saved == false }

    private func handle(_ event: AutosaveEvent, for id: UUID) async {
        guard openID == id else { return }
        switch event {
        case .saved, .savedWithPending:
            if let env = environment, let doc = try? await env.store.load(id), let log = try? await env.store.loadHistory(for: id),
               openID == id,
               // Audit 6, S1: the new records' states and facts are worked out off the main actor, from their parents'.
               case let derived = await deriveHistory(log, cursor: Self.cursor(in: log, saved: cursorMovePending
                                                         ? document?.historyCursor : doc.historyCursor),
                                                      rows: historyOpen),
               openID == id {
                applyHistory(derived)
                history = log
                // K5: wallpapers following this palette draw its new tones.
                WallpaperPaletteEvents.paletteSaved(doc)
                // A moved cursor whose save has not landed yet must not be put back.
                if !cursorMovePending {
                    document?.historyCursor = doc.historyCursor
                } else if doc.historyCursor == document?.historyCursor {
                    cursorMovePending = false
                }
                if !noting {
                    pendingRecords = false
                    pendingShuffle = false
                }
                normaliseBranchNames()
            }
            // Saved only once the write is on disk and nothing waits (audit 1, S6): a change made while this save ran,
            // still being handed over or already with the autosaver, is saved by the next one, which reports again.
            if !noting, case .saved = event { saveState = .saved }
            lastSaved = Date()
            saveCount += 1
        case .failed(let message):
            saveState = .failed(message)
        case .paletteGone:
            // Audit 1, S37: the folder went outside Koppsa (Koppsa's own deletes leave the palette first): said once,
            // naming it, rather than a silent jump to Start.
            if let name = document?.name, destination.paletteID == id {
                toastCenter.push(.message(Self.paletteGoneMessage(name)), kind: .info)
            }
            saver = nil
            listener = nil
            openID = nil
            document = nil
            history = nil
            previewPalette = nil
            selection = []
            saveState = .saved
            if destination.paletteID == id { destination = .start }
        }
    }

    // MARK: Operations

    /// The palette shown: the live preview, else the document's; nil when no palette is open (Start, Library,
    /// the doors). There is no placeholder: a palette with no tones is not a valid Palette.
    var palette: Palette? { previewPalette ?? document?.palette }

    /// Runs an engine operation on the current palette as one change: tokens rebuilt, document updated, history
    /// and autosave handed the change. Returns false when the engine refuses or reports no change.
    @discardableResult func apply(_ op: OperationKind) -> Bool {
        guard var doc = document, let env = environment else { return false }
        if refusesEditWhilePreviewingHistory() { return false }
        endSplitForEdit(op)
        previewPalette = nil
        alternativeIndex = nil
        copied = nil
        exportToast = nil
        missingTryIndex = nil
        splitState = nil
        historyPreviewID = nil
        let next: Palette
        do {
            next = try Operations.apply(op, to: doc.palette)
        } catch {
            return false
        }
        guard next != doc.palette else { return false }
        doc.palette = next
        doc.tokens = TokenSystem.rebuild(from: doc.tokens, palette: next, roles: doc.roles, naming: env.naming)
        document = doc
        selection = selection.filter { id in next.tones.contains { $0.id == id } }
        changeCount += 1
        saveState = .unsaved
        pendingRecords = true
        if Self.isShuffle(op) { pendingShuffle = true }
        cursorMovePending = false
        note(doc, [HistoryChangeInput(change: .palette(op), parent: nextParent)])
        nextParent = nil
        return true
    }

    /// Doc 07 has no drawn state for a change made during a split (D77): the change ends the split by merging
    /// back, as Merge back does, and a toast says so, instead of the split vanishing without a word.
    nonisolated static let splitEndedByEdit = "Split merged back. Keep split first to keep both halves."

    /// Screen 26, "Nothing changes until you restore" (D114): while an earlier state is previewed, a change is not
    /// made; the info toast says how to go on (once while it shows).
    nonisolated static let editWhilePreviewingHistory = "Restore this version to change it, or go back to now."

    func refusesEditWhilePreviewingHistory() -> Bool {
        guard historyPreviewID != nil else { return false }
        let shown = toastCenter.toasts.contains { $0.content == .message(Self.editWhilePreviewingHistory) }
        if !shown { toastCenter.push(.message(Self.editWhilePreviewingHistory), kind: .info) }
        return true
    }

    /// A dial, track, map, shuffle or other change while a split is previewed: the split ends first (once).
    func endSplitForEdit(_ op: OperationKind) {
        guard let state = splitState, op != state.operation else { return }
        cancelSplit()
        toastCenter.push(.message(Self.splitEndedByEdit), kind: .info)
    }

    /// Shows an operation's result without recording it (a drag in progress).
    func preview(_ op: OperationKind) {
        if refusesEditWhilePreviewingHistory() { return }
        endSplitForEdit(op)
        guard let doc = document, let p = try? Operations.apply(op, to: doc.palette) else { return }
        previewPalette = p
        alternativeIndex = nil
        copied = nil
        exportToast = nil
        missingTryIndex = nil
        splitState = nil
        historyPreviewID = nil
    }

    /// The end of a drag: the operation as one change.
    @discardableResult func commit(_ op: OperationKind) -> Bool {
        let done = apply(op)
        // A refused change keeps the previewed earlier state on screen (D114).
        if historyPreviewID == nil { previewPalette = nil }
        return done
    }

    /// Hands the document and its new records (none for a cursor move or names) to the autosaver, in order.
    func note(_ doc: PaletteDocument, _ records: [HistoryChangeInput]) {
        // The menu's "Undo …" names the change before its record is written (audit 1, S11).
        if let last = records.last { nameChange(last.change, before: lastNotedPalette, after: doc) }
        lastNotedPalette = doc.palette
        guard let saver else { return }
        let previous = notes
        noting = true
        let task = Task {
            await previous?.value
            await saver.noteChange(doc, records)
        }
        notes = task
        Task { [weak self] in
            await task.value
            if self?.notes == task { self?.noting = false }
        }
    }

    // MARK: Lightness track

    /// The track shows the displayed palette, so `L` is a displayed lightness: the base lightness that shows it
    /// under the current dials (KoppsaEngine's DialInverse.baseLightness) is what the operation sets.
    func lightnessOperation(_ id: UUID, _ L: Double) -> OperationKind? {
        guard let base = document?.palette, let t = base.tones.first(where: { $0.id == id }), !t.locked,
              let baseL = DialInverse.baseLightness(for: L, tone: id, in: base) else { return nil }
        return .setColor(toneID: id, color: OKLCH(L: baseL, C: t.color.C, h: t.color.h))
    }

    func previewLightness(_ id: UUID, _ L: Double) {
        if let op = lightnessOperation(id, L) { preview(op) }
    }

    func commitLightness(_ id: UUID, _ L: Double) {
        if let op = lightnessOperation(id, L) { commit(op) } else if historyPreviewID == nil { previewPalette = nil }
    }

    // MARK: Selection and lock

    /// Selecting keeps Iterate's layout; the tone-by-tone layout opens only on purpose (`openToneByTone`).
    func select(_ id: UUID, adding: Bool = false) {
        guard (palette?.tones ?? []).contains(where: { $0.id == id }) else { return }
        var next = selection
        if adding {
            if !next.contains(id) { next.append(id) }
        } else {
            next = [id]
        }
        setSelection(next)
    }

    /// 1 to 9 (doc 07 7.2): the tone at that place, if there is one.
    func selectTone(number: Int) {
        let tones = (palette?.tones ?? [])
        guard number >= 1, number <= tones.count else { return }
        setSelection([tones[number - 1].id])
    }

    func clearSelection() { setSelection([]) }

    /// A new selection drops an alternative being previewed and remembers the single tone's colour as "before".
    private func setSelection(_ next: [UUID]) {
        // Each is set only when it changes: an equal value set still notifies its readers (the menu bar among them).
        if copied != nil { copied = nil }
        if exportToast != nil { exportToast = nil }
        // Tone by tone shows one tone: it closes when that is no longer so.
        if next.count != 1, toneByTone { toneByTone = false }
        guard next != selection else { return }
        if alternativeIndex != nil { cancelAlternative() }
        if splitState != nil { cancelSplit() }
        selection = next
        selectionBefore = next.count == 1 ? (palette?.displayed.tones ?? []).first { $0.id == next[0] }?.color : nil
    }

    /// L: any unlocked selected tone locks them all; otherwise they all unlock.
    func toggleLockOnSelection() {
        let tones = (palette?.tones ?? []).filter { selection.contains($0.id) }
        guard !tones.isEmpty else { return }
        let lock = tones.contains { !$0.locked }
        for t in tones where t.locked != lock { apply(.setLock(toneID: t.id, locked: lock)) }
    }

    /// The lock control on a tone card.
    func toggleLock(_ id: UUID) {
        guard let t = (palette?.tones ?? []).first(where: { $0.id == id }) else { return }
        apply(.setLock(toneID: id, locked: !t.locked))
    }

    // MARK: Shuffles (doc 07 7.2)

    /// Doc 06 4.6, "Shuffle found nothing" (doc 02 7.2 `noCandidate`): the one-line notice.
    nonisolated static let shuffleFoundNothing = "No tone fits these limits. Unlock a tone or loosen the mood."

    /// Space: every unlocked tone, keeping the mood while "Keep mood while shuffling" is on, else free.
    @discardableResult func shuffleUnlocked() -> Bool {
        shuffle(.shufflePalette(mode: keepMoodWhileShuffling ? .keepMood : .free, strength: shuffleStrength,
                                seed: seedSource()))
    }

    /// ⇧Space: the selected tone.
    @discardableResult func shuffleSelected() -> Bool {
        guard let id = selection.last else { return false }
        return shuffle(.shuffleTone(toneID: id, strength: shuffleStrength, seed: seedSource()))
    }

    /// ⌥Space: every unlocked tone within the mood.
    @discardableResult func shuffleWithinMood() -> Bool {
        shuffle(.shufflePalette(mode: .keepMood, strength: shuffleStrength, seed: seedSource()))
    }

    /// A shuffle as one change; when it finds nothing, the notice says so as an info toast (D28) instead of
    /// nothing happening.
    private func shuffle(_ op: OperationKind) -> Bool {
        guard document != nil, !refusesEditWhilePreviewingHistory() else { return false }
        if apply(op) { return true }
        toastCenter.push(.message(Self.shuffleFoundNothing), kind: .info)
        return false
    }

    func perform(_ action: IterateKey.Action) {
        switch action {
        case .select(let n): selectTone(number: n)
        case .toggleLock: toggleLockOnSelection()
        case .shuffleUnlocked: shuffleUnlocked()
        case .shuffleOne: shuffleSelected()
        case .shuffleWithinMood: shuffleWithinMood()
        case .whatsMissing: toggleWhatsMissing()
        case .newBranch: Task { await branchOrSayWhy() }
        }
    }
}

/// The single keys of Iterate that H8a handles (doc 07 7.2). They work only when no text field has focus.
enum IterateKey {
    enum Action: Sendable, Hashable {
        case select(Int)
        case toggleLock
        case shuffleUnlocked
        case shuffleOne
        case shuffleWithinMood
        /// W: What's missing (doc 07 7.2; screen 15).
        case whatsMissing
        /// B: New branch (doc 07 7.2).
        case newBranch
    }

    /// ⌘C copies the selected tones in Settings' copy format (hex unless changed), ⌥⌘C their LCH (doc 07 7.2 and
    /// 8.1, doc 06 4.11; screen 58).
    static func copyFormat(characters: String, modifiers: NSEvent.ModifierFlags,
                           preferred: AppSettings.CopyFormat = .hex) -> ToneCopy.Format? {
        guard ["c", "C", "ç"].contains(characters) else { return nil }
        switch modifiers.intersection([.shift, .option, .command, .control]) {
        case [.command]: return preferred.toneCopy
        case [.option, .command]: return .lch
        default: return nil
        }
    }

    /// The command each action is, in the shortcut table.
    static func command(_ action: Action) -> CommandID {
        switch action {
        case .select: .selectTone
        case .toggleLock: .lockTone
        case .shuffleUnlocked: .shuffleUnlocked
        case .shuffleOne: .shuffleOne
        case .shuffleWithinMood: .shuffleWithinMood
        case .whatsMissing: .whatsMissing
        case .newBranch: .newBranch
        }
    }

    private static let keyed: [Action] = [.shuffleUnlocked, .shuffleOne, .shuffleWithinMood, .toggleLock, .whatsMissing,
                                          .newBranch]

    /// The table's keys for Iterate. The menu bar carries the menu-bound ones; the view handles the rest.
    static func action(characters: String, modifiers: NSEvent.ModifierFlags) -> Action? {
        if let n = Shortcuts.keys(.selectTone)?.digit(characters: characters, modifiers: modifiers) { return .select(n) }
        return keyed.first { Shortcuts.keys(command($0))?.matches(characters: characters, modifiers: modifiers) == true }
    }
}

extension PaletteSession {
    /// Your library renamed this palette in the store (screen 61): the open document takes the name, so its next save
    /// keeps it. Not a history change.
    /// The store renamed the palette: the document takes the name, and so does any save still to come (audit 1, S27).
    func documentRenamed(_ name: String) async {
        document?.name = name
        await noted()
        await saver?.renamed(name)
    }

    /// Audit 1, S27: before a rename, every window holding the palette writes what it has, so no save of the old
    /// name lands after the new one.
    static func flushHolders(of id: UUID) async {
        for session in OpenSessions.shared.sessions where session.document?.id == id { await session.flush() }
    }

    /// The palette inspector's Rename (D34): the store's name rule (1 to 40 characters), as Your library's rename
    /// (screen 61). Every window showing the palette takes the new name. Nil when saved, else the store's sentence.
    @discardableResult func renamePalette(to raw: String) async -> String? {
        guard let id = document?.id, let store = environment?.store else { return nil }
        // X2: the name waits too while an earlier state is previewed (D114); the field keeps the old name.
        if refusesEditWhilePreviewingHistory() { return Self.editWhilePreviewingHistory }
        await flush()
        await Self.flushHolders(of: id)
        do {
            let name = try await store.rename(id, to: raw)
            await documentRenamed(name)
            for session in OpenSessions.shared.sessions where session !== self && session.document?.id == id {
                await session.documentRenamed(name)
            }
            return nil
        } catch {
            return (error as? StoreError)?.message ?? error.localizedDescription
        }
    }

    /// The window's title, shown on its tab (screen 72): the palette's name, else the destination's.
    var windowTitle: String {
        if let id = destination.paletteID, let doc = document, doc.id == id { return doc.name }
        return destination.title
    }
}

/// Every window's session, so quit can flush them all (doc 08 5.2: nothing is lost on quit).
@MainActor final class OpenSessions {
    static let shared = OpenSessions()

    private final class Box { weak var session: PaletteSession?; init(_ s: PaletteSession) { session = s } }
    private var boxes: [Box] = []

    func register(_ session: PaletteSession) {
        boxes.removeAll { $0.session == nil || $0.session === session }
        boxes.append(Box(session))
        session.openSessions = self
    }

    var sessions: [PaletteSession] { boxes.compactMap(\.session) }

    /// The other session that shows or is opening a palette.
    func holder(of id: UUID, except session: PaletteSession) -> PaletteSession? {
        sessions.first { $0 !== session && ($0.destination.paletteID == id || $0.document?.id == id) }
    }

    /// The other session that shows or is opening a wallpaper (audit 1, S5).
    func holder(ofWallpaper id: UUID, except session: PaletteSession?) -> PaletteSession? {
        sessions.first {
            $0 !== session && ($0.destination.wallpaperID == id || $0.wallpapersModel?.editor?.recipe.id == id)
        }
    }

    /// The other session holding the palette or wallpaper a destination opens.
    func holder(of destination: Destination, except session: PaletteSession) -> PaletteSession? {
        if let id = destination.paletteID { return holder(of: id, except: session) }
        if let id = destination.wallpaperID { return holder(ofWallpaper: id, except: session) }
        return nil
    }

    /// Before a wallpaper is deleted (audit 1, S5): every window's editor on it writes its last changes and closes,
    /// and a window showing it goes to Wallpapers home, so no autosave can bring it back.
    func closeWallpaper(_ id: UUID) async {
        for s in sessions {
            if let model = s.wallpapersModel { await model.closeEditor(of: id) }
            if s.destination.wallpaperID == id { s.destination = .wallpapers }
        }
    }

    func flushAll() async {
        for s in sessions { await s.flush() }
    }

    /// Shows the save-failure alert and returns the choice (NSAlert in the app; tests answer for it).
    var presentSaveFailure: @MainActor (SaveFailureAlert) async -> SaveFailureAlert.Choice = { SaveFailureAlert.run($0) }

    /// How long quit waits for the saves before it says so (audit 1, S6).
    var quitCap: Duration = .seconds(5)

    /// applicationShouldTerminate (⌘Q, the menu, logout, restart): always flushes every session, then replies
    /// (audit 1, S6: a change still waiting is written even when the toolbar said Saved). Quit goes ahead when
    /// everything is written, or when the save-failure alert's Quit anyway says so (F54); a failed or slow save
    /// (past `quitCap`) shows that alert and the app stays open unless the user chooses Quit anyway.
    func terminate(reply: @escaping @MainActor (Bool) -> Void) -> NSApplication.TerminateReply {
        let all = sessions
        Task {
            reply(await Self.saveBeforeLeaving(all, closing: false, cap: quitCap, present: presentSaveFailure))
        }
        return .terminateLater
    }

    /// Flushes the sessions; while any save fails, asks once per round: Try again retries the failed ones, Quit (or
    /// Close) anyway goes ahead, Cancel stays. Returns whether to go ahead.
    static func saveBeforeLeaving(_ sessions: [PaletteSession], closing: Bool, cap: Duration? = nil,
                                  present: @MainActor (SaveFailureAlert) async -> SaveFailureAlert.Choice) async -> Bool {
        var round = sessions
        while true {
            var failed = [(name: String, error: String, session: PaletteSession)]()
            for s in round {
                let error = if let cap { await flush(s, within: cap) } else { await s.flush() }
                if let error { failed.append((s.document?.name ?? s.windowTitle, error, s)) }
            }
            guard !failed.isEmpty else { return true }
            let alert = SaveFailureAlert(failures: failed.map { ($0.name, $0.error) }, closing: closing)
            switch await present(alert) {
            case .tryAgain: round = failed.map(\.session)
            case .goAnyway: return true
            case .cancel: return false
            }
        }
    }
}

extension OpenSessions {
    static let slowSaveMessage = "Saving is taking longer than expected."

    /// The session's flush, or `slowSaveMessage` when it has not finished within `cap` (the save goes on).
    static func flush(_ session: PaletteSession, within cap: Duration) async -> String? {
        final class Once { var done = false }
        let once = Once()
        return await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
            Task { @MainActor in
                let failure = await session.flush()
                guard !once.done else { return }
                once.done = true
                c.resume(returning: failure)
            }
            Task { @MainActor in
                try? await Task.sleep(for: cap)
                guard !once.done else { return }
                once.done = true
                c.resume(returning: slowSaveMessage)
            }
        }
    }

    /// Before the Mac sleeps (audit 1, S6): every pending save is written.
    func flushBeforeSleep() async { await flushAll() }
}

/// F54: the alert when a palette could not be saved on quit or window close: never quit or close silently.
struct SaveFailureAlert: Hashable, Sendable {
    enum Choice: Hashable, Sendable { case tryAgain, goAnyway, cancel }

    let failures: [Failure]
    let closing: Bool

    struct Failure: Hashable, Sendable {
        let name: String
        let error: String
    }

    init(failures: [(name: String, error: String)], closing: Bool) {
        self.failures = failures.map { Failure(name: $0.name, error: $0.error) }
        self.closing = closing
    }

    /// "Koppsa couldn't save Fuji dawn", or "Koppsa couldn't save 2 palettes".
    var title: String {
        failures.count == 1 ? "Koppsa couldn\u{2019}t save \(failures[0].name)"
            : "Koppsa couldn\u{2019}t save \(failures.count) palettes"
    }

    /// The error in plain words, then what going ahead means.
    var message: String {
        let errors = failures.count == 1 ? failures[0].error
            : failures.map { "\($0.name): \($0.error)" }.joined(separator: "\n")
        let loss = closing ? "Closing the window now loses the unsaved changes."
            : "Quitting now loses the unsaved changes."
        return errors + "\n\n" + loss
    }

    /// Try again (default), Quit anyway or Close anyway (destructive), Cancel.
    var buttons: [String] { ["Try again", closing ? "Close anyway" : "Quit anyway", "Cancel"] }

    @MainActor static func run(_ alert: SaveFailureAlert) -> Choice {
        let panel = NSAlert()
        panel.alertStyle = .warning
        panel.messageText = alert.title
        panel.informativeText = alert.message
        for title in alert.buttons { panel.addButton(withTitle: title) }
        panel.buttons[1].hasDestructiveAction = true
        panel.buttons[2].keyEquivalent = "\u{1b}"
        switch panel.runModal() {
        case .alertFirstButtonReturn: return .tryAgain
        case .alertSecondButtonReturn: return .goAnyway
        default: return .cancel
        }
    }
}

// MARK: The origin photo (audit 2, I32)

/// A palette made from an image: its origin photo, decoded once when the palette opens.
struct OriginPhoto {
    let paletteID: UUID
    let image: NSImage
}

extension PaletteSession {
    /// The open palette's origin photo, if it has one.
    var openOriginPhoto: NSImage? {
        guard let photo = originPhoto, photo.paletteID == document?.id else { return nil }
        return photo.image
    }

    static func originPhoto(for doc: PaletteDocument, store: PaletteStore) async -> OriginPhoto? {
        guard case .image = doc.palette.source, let url = await store.originURL(for: doc.id) else { return nil }
        let decoded = await Task.detached(priority: .userInitiated) { () -> CGImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        }.value
        return decoded.map { OriginPhoto(paletteID: doc.id, image: NSImage(cgImage: $0, size: .zero)) }
    }
}
