import Foundation
import KoppsaTopic

public enum AutosaveEvent: Sendable, Hashable {
    /// A save finished, at the store's time, and nothing else is waiting: the document on disk is the latest.
    case saved(Date)
    /// A save finished, but changes made while it ran still wait for the next one (audit 1, S6): not yet "Saved".
    case savedWithPending(Date)
    /// A save failed; its work is kept and the next change or flush retries it.
    case failed(String)
    /// The palette's folder (or the wallpaper's file) is gone, deleted or moved away: autosave stopped and dropped its
    /// work.
    case paletteGone
}

/// Saves one palette in the background (doc 08, 5.2): 500 ms after the last change and at most 5 s after the first
/// unsaved one. A save appends every pending change to history.jsonl in one write, then writes palette.json with
/// `historyCursor` on the last appended record. Saves never overlap.
public actor Autosaver<C: Clock> where C.Duration == Duration {
    public let store: PaletteStore
    public let paletteID: UUID
    let clock: C
    let naming: Naming
    let delay: Duration
    let maxInterval: Duration

    /// Changes not yet in history.jsonl, in order.
    private var pending = [HistoryChangeInput]()
    /// The latest document, until palette.json holds it.
    private var pendingDoc: PaletteDocument?
    /// Audit 1, S27: the palette's name since a rename elsewhere (Your library, another window); every save keeps it.
    private var renamedTo: String?
    private var version = 0
    /// When each noteChange not yet fully saved arrived.
    private var notes = [(version: Int, at: C.Instant)]()
    /// The last record appended while palette.json does not point at it yet.
    private var appendedCursor: UUID?
    private var stopped = false
    /// The last save's error while its work is still pending; nil after a save succeeds.
    private var lastFailure: String?

    private var timer: Task<Void, Never>?
    private var timerDeadline: C.Instant?
    private var timerToken = 0
    private var saveTask: Task<Void, Never>?
    private var inFlight = 0
    private var running = 0

    private nonisolated let stream: AsyncStream<AutosaveEvent>
    private let continuation: AsyncStream<AutosaveEvent>.Continuation

    // Test hooks and counters.
    var beforeWrite: (@Sendable () async -> Void)?
    private(set) var saveInstants = [C.Instant]()
    private(set) var startedSaves = 0
    private(set) var peakConcurrentSaves = 0
    var pendingCount: Int { pending.count }
    var isStopped: Bool { stopped }

    public init(store: PaletteStore, paletteID: UUID, clock: C, naming: Naming,
                delay: Duration = .milliseconds(500), maxInterval: Duration = .seconds(5)) {
        self.store = store
        self.paletteID = paletteID
        self.clock = clock
        self.naming = naming
        self.delay = delay
        self.maxInterval = maxInterval
        (stream, continuation) = AsyncStream.makeStream(of: AutosaveEvent.self)
    }

    deinit {
        timer?.cancel()
        continuation.finish()
    }

    /// Every save result, in order. The stream ends after `paletteGone`. One consumer.
    public nonisolated var events: AsyncStream<AutosaveEvent> { stream }

    /// The document now and the changes that led to it since the last call. Only the latest document is kept.
    public func noteChange(document: PaletteDocument, records: [HistoryChangeInput]) {
        guard !stopped else { return }
        version += 1
        pendingDoc = document
        pending += records
        notes.append((version, clock.now))
        schedule()
    }

    /// The palette was renamed in the store: a save pending or running keeps the new name, never the old one.
    public func renamed(_ name: String) {
        renamedTo = name
        pendingDoc?.name = name
    }

    /// Saves now if anything is pending, cancelling the timer, and waits for every save in flight. Returns the error
    /// when work is still unsaved because the last save failed (F54: quit and close ask before losing it), else nil.
    @discardableResult public func flush() async -> String? {
        guard !stopped else { return nil }
        cancelTimer()
        if pendingDoc != nil || !pending.isEmpty {
            await startSave().value
        } else if inFlight > 0, let saveTask {
            await saveTask.value
        }
        guard !stopped, pendingDoc != nil || !pending.isEmpty else { return nil }
        return lastFailure
    }

    // MARK: - Timer

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
        timerDeadline = nil
        timerToken += 1
    }

    /// 500 ms after the last change, at most 5 s after the first unsaved one.
    private func schedule() {
        cancelTimer()
        guard let first = notes.first?.at, let last = notes.last?.at else { return }
        let deadline = min(last.advanced(by: delay), first.advanced(by: maxInterval))
        let token = timerToken
        timerDeadline = deadline
        timer = Task { [clock] in
            do { try await clock.sleep(until: deadline, tolerance: nil) } catch { return }
            await self.timerFired(token)
        }
    }

    private func timerFired(_ token: Int) async {
        guard token == timerToken, !stopped else { return }
        timer = nil
        timerDeadline = nil
        await startSave().value
    }

    // MARK: - Saving

    /// Queues a save behind the one in flight, so saves never overlap.
    private func startSave() -> Task<Void, Never> {
        startedSaves += 1
        inFlight += 1
        let previous = saveTask
        let task = Task {
            await previous?.value
            await self.runSave()
        }
        saveTask = task
        return task
    }

    private func runSave() async {
        running += 1
        peakConcurrentSaves = max(peakConcurrentSaves, running)
        let succeeded = await save()
        running -= 1
        inFlight -= 1
        // Changes that came in during this save: time them again unless a later save is already queued.
        if succeeded, inFlight == 0, !stopped, !notes.isEmpty { schedule() }
    }

    /// One save of everything pending at its start. Returns whether it succeeded.
    private func save() async -> Bool {
        guard !stopped, let doc = pendingDoc else { return true }
        saveInstants.append(clock.now)
        let taken = pending.count, savedVersion = version
        var inputs = Array(pending)
        if let cursor = appendedCursor, let first = inputs.first, first.parent == nil {
            inputs[0] = HistoryChangeInput(change: first.change, parent: cursor)
        }
        do {
            if let beforeWrite { await beforeWrite() }
            guard !stopped else { return true }
            if !inputs.isEmpty {
                let written = try await store.appendHistory(changes: inputs, for: paletteID, naming: naming)
                pending.removeFirst(taken)
                appendedCursor = written.last?.id ?? appendedCursor
            }
            var saved = doc
            if let cursor = appendedCursor { saved.historyCursor = cursor }
            if let renamedTo { saved.name = renamedTo }
            try await store.save(saved)
            // Renamed while this save ran: written again with the new name.
            if let renamedTo, renamedTo != saved.name {
                saved.name = renamedTo
                try await store.save(saved)
            }
            appendedCursor = nil
            if version == savedVersion { pendingDoc = nil }
            notes.removeAll { $0.version <= savedVersion }
            lastFailure = nil
            let date = await store.now()
            continuation.yield(pendingDoc == nil && pending.isEmpty ? .saved(date) : .savedWithPending(date))
            return true
        } catch {
            if await !store.contains(paletteID) {
                stop()
            } else {
                let message = (error as? StoreError)?.message ?? error.localizedDescription
                lastFailure = message
                continuation.yield(.failed(message))
            }
            return false
        }
    }

    /// The folder is gone: drop everything, never write again.
    private func stop() {
        stopped = true
        cancelTimer()
        pending = []
        pendingDoc = nil
        notes = []
        appendedCursor = nil
        continuation.yield(.paletteGone)
        continuation.finish()
    }

    /// For tests: waits until every timer that has come due and every save in flight has finished.
    func settle() async {
        while true {
            if let timer, let deadline = timerDeadline, deadline <= clock.now {
                await timer.value
                continue
            }
            if inFlight > 0, let saveTask {
                await saveTask.value
                continue
            }
            return
        }
    }

    func setBeforeWrite(_ hook: (@Sendable () async -> Void)?) { beforeWrite = hook }
}
