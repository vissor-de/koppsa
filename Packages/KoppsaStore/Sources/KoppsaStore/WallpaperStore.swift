import Foundation
import KoppsaEngine
import KoppsaWallpaper
import os

/// One saved wallpaper: its document (recipe, output, exports, desktop) and when it was last edited (doc 10, 2 and
/// 5.3).
public struct WallpaperEntry: Sendable, Hashable, Identifiable {
    public var document: WallpaperDocument
    public var edited: Date
    public var id: UUID { recipe.id }

    public var recipe: WallpaperRecipe {
        get { document.recipe }
        set { document.recipe = newValue }
    }

    public init(document: WallpaperDocument, edited: Date) {
        self.document = document
        self.edited = edited
    }

    public init(recipe: WallpaperRecipe, edited: Date) {
        self.init(document: WallpaperDocument(recipe: recipe), edited: edited)
    }
}

/// The saved wallpapers and the files that could not be read.
public struct WallpaperListing: Sendable, Hashable {
    /// Last edited first; ties by name, then id.
    public var entries: [WallpaperEntry]
    /// Files skipped: the file name and why. They are never deleted or overwritten.
    public var skipped: [Skipped]

    public struct Skipped: Sendable, Hashable {
        public var file: String
        public var reason: String
    }
}

/// The user's wallpapers on disk (doc 10, 2; K3): `Wallpapers/<id>.json` next to `Palettes/` under the same root,
/// one document per file (K4b: recipe, output, exports, desktop; a K3 file holds the recipe alone), written
/// atomically. A wallpaper stores no image data. When it was last edited is the file's modification date, which
/// every save sets to the store's time.
public actor WallpaperStore {
    public nonisolated let root: URL
    let clock: any StoreClock
    let ids: any IDSource
    static let log = Logger(subsystem: "de.vissor.koppsa", category: "wallpapers")
    /// The history files read or written, while they keep that size (K5).
    var historyTails: [UUID: WallpaperHistoryTail] = [:]

    public init(root: URL, clock: some StoreClock = SystemClock(), ids: some IDSource = RandomIDs()) {
        self.root = root
        self.clock = clock
        self.ids = ids
    }

    public nonisolated var folder: URL { root.appendingPathComponent("Wallpapers", isDirectory: true) }

    nonisolated func url(_ id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).json") }

    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    func now() -> Date { PaletteStore.wholeSeconds(clock.now()) }

    // MARK: - Reading

    /// Every wallpaper that decodes, last edited first. A file that fails to decode is skipped and logged.
    public func list() -> WallpaperListing {
        let files = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                                   options: [.skipsHiddenFiles])) ?? [])
            .filter { $0.pathExtension == "json" }
        var entries: [WallpaperEntry] = []
        var skipped: [WallpaperListing.Skipped] = []
        for file in files {
            do {
                entries.append(try Self.read(file))
            } catch {
                let reason = Self.reason(error, file: file.lastPathComponent)
                Self.log.error("Skipped wallpaper \(file.lastPathComponent, privacy: .public): \(reason, privacy: .public)")
                skipped.append(.init(file: file.lastPathComponent, reason: reason))
            }
        }
        entries.sort {
            if $0.edited != $1.edited { return $0.edited > $1.edited }
            if $0.recipe.name != $1.recipe.name { return $0.recipe.name < $1.recipe.name }
            return $0.id.uuidString < $1.id.uuidString
        }
        return WallpaperListing(entries: entries, skipped: skipped.sorted { $0.file < $1.file })
    }

    /// How many wallpapers decode (the sidebar's count).
    public func count() -> Int { list().entries.count }

    public func load(_ id: UUID) throws -> WallpaperEntry {
        let file = url(id)
        guard PaletteStore.exists(file) else { throw StoreError.notFound(id) }
        do {
            return try Self.read(file)
        } catch let e as StoreError {
            throw e
        } catch {
            throw StoreError.unreadable(Self.reason(error, file: file.lastPathComponent))
        }
    }

    static func read(_ file: URL) throws -> WallpaperEntry {
        guard let data = FileManager.default.contents(atPath: file.path) else {
            throw StoreError.unreadable("\(file.lastPathComponent) can’t be read.")
        }
        let document = try JSONDecoder().decode(WallpaperDocument.self, from: data)
        let edited = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        return WallpaperEntry(document: document, edited: PaletteStore.wholeSeconds(edited))
    }

    static func reason(_ error: any Error, file: String) -> String {
        switch error {
        case WallpaperError.formNotAvailable(let name): "\(file) uses a form this version can’t draw (\(name))."
        case WallpaperError.newerSchema(let n): "\(file) was saved by a newer version of Koppsa (schema \(n))."
        default: PaletteStore.reason(error, file: file)
        }
    }

    // MARK: - Writing

    /// A new wallpaper with a fresh id, saved at once, its history starting with its recipe.
    public func create(_ recipe: WallpaperRecipe, output: WallpaperOutput = WallpaperOutput(),
                       lastResolved: [WallpaperResolvedTone]? = nil) throws -> WallpaperEntry {
        var r = recipe
        r.id = ids.newID()
        // Audit 1, S28: a new wallpaper's name (Make a wallpaper, the model's name) fits the 40-character rule.
        r.name = NameClip.clip(r.name, limit: WallpaperRecipe.nameLimit)
        if r.name.isEmpty { r.name = recipe.name }
        guard !PaletteStore.exists(url(r.id)) else { throw StoreError.alreadyExists(r.id) }
        return try start(WallpaperDocument(recipe: r.validated(), output: output, lastResolved: lastResolved))
    }

    /// Saves a new document with a fresh history of one step.
    func start(_ document: WallpaperDocument) throws -> WallpaperEntry {
        var d = document
        try? FileManager.default.removeItem(at: historyURL(d.recipe.id))
        historyTails[d.recipe.id] = nil
        var history = WallpaperHistory()
        let first = history.append(d.recipe, parent: nil, id: ids.newID(), date: now())
        d.historyCursor = first.id
        return try put(d, appending: [first], touch: true)
    }

    /// Duplicate (doc 10 5.3; K5): "<name> copy", then "<name> copy 2" and on, a new id, the same recipe and output
    /// settings, the palette note and last colours; no exports, no desktop record, a fresh history.
    public func duplicate(_ id: UUID) throws -> WallpaperEntry {
        let source = try load(id).document
        var d = WallpaperDocument(recipe: source.recipe, output: source.output, lastResolved: source.lastResolved,
                                  paletteNote: source.paletteNote)
        d.recipe.id = ids.newID()
        d.recipe.name = Self.copyName(source.recipe.name, taken: Set(list().entries.map(\.recipe.name)))
        guard !PaletteStore.exists(url(d.recipe.id)) else { throw StoreError.alreadyExists(d.recipe.id) }
        return try start(d)
    }

    /// `CopyName` within the 80 characters of a name.
    public static func copyName(_ name: String, taken: Set<String>) -> String {
        CopyName.make(name, taken: taken, limit: WallpaperRecipe.nameLimit)
    }

    /// One step outside the editor (a rename on home, a freeze when the palette is deleted): the changed recipe
    /// becomes a history step after the cursor, and the document is saved. `touch` false keeps when it was edited.
    @discardableResult
    public func change(_ id: UUID, touch: Bool = true,
                       _ edit: @Sendable (inout WallpaperDocument) throws -> Void) throws -> WallpaperEntry {
        let (entry, history) = try open(id)
        var d = entry.document
        try edit(&d)
        d.recipe = d.recipe.validated()
        guard d != entry.document else { return entry }
        var records: [WallpaperHistoryRecord] = []
        if d.recipe != entry.recipe {
            var h = history
            let r = h.append(d.recipe, parent: d.historyCursor, id: ids.newID(), date: now())
            d.historyCursor = r.id
            records = [r]
        }
        return try save(d, appending: records, touch: touch)
    }

    /// Writes the recipe, keeping the stored output, exports and desktop record, and marks it edited now.
    @discardableResult public func save(_ recipe: WallpaperRecipe) throws -> WallpaperEntry {
        guard PaletteStore.exists(url(recipe.id)) else { throw StoreError.notFound(recipe.id) }
        var document = try Self.read(url(recipe.id)).document
        document.recipe = recipe
        return try save(document)
    }

    /// Appends `records` to the history first (one write and a sync), then writes the document atomically, marked
    /// edited now (or, with `touch` false, keeping the date it had).
    ///
    /// Audit 1, S39: every save is of a wallpaper that is there. One that is gone (in Recently deleted, or deleted
    /// for good) throws `notFound` and nothing is written, so no path can bring a deleted wallpaper back; only
    /// create, duplicate and restore make new files.
    @discardableResult public func save(_ document: WallpaperDocument, appending records: [WallpaperHistoryRecord],
                                        touch: Bool = true) throws -> WallpaperEntry {
        guard PaletteStore.exists(url(document.recipe.id)) else { throw StoreError.notFound(document.recipe.id) }
        return try put(document, appending: records, touch: touch)
    }

    /// The write itself: history first, then the document.
    func put(_ document: WallpaperDocument, appending records: [WallpaperHistoryRecord],
             touch: Bool) throws -> WallpaperEntry {
        if !records.isEmpty { try appendHistory(records, for: document.recipe.id, cursor: document.historyCursor) }
        return try write(document, touch: touch)
    }

    /// Autosave's write (audit 1, S5): as `save(_:appending:)`, but a wallpaper whose file is gone (in Recently
    /// deleted or deleted for good) throws `notFound` and nothing is written. The store is an actor, so a delete
    /// and this check never interleave.
    @discardableResult public func saveExisting(_ document: WallpaperDocument,
                                                appending records: [WallpaperHistoryRecord]) throws -> WallpaperEntry {
        guard PaletteStore.exists(url(document.recipe.id)) else { throw StoreError.notFound(document.recipe.id) }
        return try save(document, appending: records)
    }

    /// Writes the document atomically and marks it edited now; `notFound` when it is gone (S39).
    @discardableResult public func save(_ document: WallpaperDocument) throws -> WallpaperEntry {
        try save(document, appending: [], touch: true)
    }

    func write(_ document: WallpaperDocument, touch: Bool) throws -> WallpaperEntry {
        let recipe = document.recipe
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        let data: Data
        let valid = document.validated()
        do { data = try Self.encoder.encode(valid) } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        let file = url(recipe.id)
        // Audit 1, S34: a file saved by a newer Koppsa is never overwritten, whatever path the write came by.
        if let stored = FileManager.default.contents(atPath: file.path),
           let schema = WallpaperDocument.storedSchema(stored), schema > WallpaperDocument.currentSchema {
            throw StoreError.newerSchema(found: schema)
        }
        let temporary = folder.appendingPathComponent(".\(file.lastPathComponent).\(UUID().uuidString).tmp")
        do {
            try data.write(to: temporary)
            let kept = touch ? nil : (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
            let date = kept.map(PaletteStore.wholeSeconds) ?? now()
            try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: temporary.path)
            try PaletteStore.rename(temporary, file)
            return WallpaperEntry(document: valid, edited: date)
        } catch {
            try? FileManager.default.removeItem(at: temporary)
            throw (error as? StoreError) ?? StoreError.writeFailed(error.localizedDescription)
        }
    }
}

/// Saves one wallpaper in the background with the palette timing (doc 08, 5.2): 500 ms after the last change and at
/// most 5 s after the first unsaved one; `flush()` on window close and quit. Only the latest document is written.
public actor WallpaperAutosaver<C: Clock> where C.Duration == Duration {
    public let store: WallpaperStore
    let clock: C
    let delay: Duration
    let maxInterval: Duration

    private var pending: WallpaperDocument?
    /// History steps not yet written (K5), oldest first; they are appended before the document is written.
    private var pendingRecords: [WallpaperHistoryRecord] = []
    /// The first and last change not yet written (audit 1, S7: after a save, the changes noted during it).
    private var firstChange: C.Instant?
    private var lastChange: C.Instant?
    /// Bumped by every change: a save that took version v leaves later ones pending.
    private var version = 0
    /// When the first change after the last save's snapshot came in.
    private var firstChangeSinceSnapshot: C.Instant?
    private var timer: Task<Void, Never>?
    private var timerDeadline: C.Instant?
    private var timerToken = 0
    /// The last save queued; each save waits for the one before (audit 1, S7: one writer per wallpaper).
    private var saving: Task<Void, Never>?
    private var inFlight = 0
    private var running = 0
    private var lastFailure: String?
    /// The wallpaper was deleted: nothing is written again.
    private var stopped = false
    private(set) var saveInstants: [C.Instant] = []
    private(set) var peakConcurrentSaves = 0
    var beforeWrite: (@Sendable () async -> Void)?

    private nonisolated let stream: AsyncStream<AutosaveEvent>
    private let continuation: AsyncStream<AutosaveEvent>.Continuation

    public init(store: WallpaperStore, clock: C, delay: Duration = .milliseconds(500),
                maxInterval: Duration = .seconds(5)) {
        self.store = store
        self.clock = clock
        self.delay = delay
        self.maxInterval = maxInterval
        (stream, continuation) = AsyncStream.makeStream(of: AutosaveEvent.self)
    }

    deinit {
        timer?.cancel()
        continuation.finish()
    }

    /// Every save result, in order. One consumer.
    public nonisolated var events: AsyncStream<AutosaveEvent> { stream }

    /// Whether a change is waiting or being written.
    public var hasPending: Bool { pending != nil || !pendingRecords.isEmpty || inFlight > 0 }

    public func noteChange(_ document: WallpaperDocument, records: [WallpaperHistoryRecord] = []) {
        guard !stopped else { return }
        pending = document
        pendingRecords += records
        version += 1
        let now = clock.now
        if firstChange == nil { firstChange = now }
        if firstChangeSinceSnapshot == nil { firstChangeSinceSnapshot = now }
        lastChange = now
        schedule()
    }

    /// Saves now if anything is pending and waits for every save in flight. Returns the error when the recipe is
    /// still unsaved.
    @discardableResult public func flush() async -> String? {
        cancelTimer()
        if pending != nil || !pendingRecords.isEmpty {
            await startSave().value
        } else if inFlight > 0, let saving {
            await saving.value
        }
        return pending == nil && pendingRecords.isEmpty ? nil : lastFailure
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
        timerDeadline = nil
        timerToken += 1
    }

    /// 500 ms after the last change, at most 5 s after the first one not yet written.
    private func schedule() {
        cancelTimer()
        guard !stopped, let first = firstChange, let last = lastChange else { return }
        let deadline = min(last.advanced(by: delay), first.advanced(by: maxInterval))
        let token = timerToken
        timerDeadline = deadline
        timer = Task { [clock] in
            do { try await clock.sleep(until: deadline, tolerance: nil) } catch { return }
            await self.fired(token)
        }
    }

    private func fired(_ token: Int) async {
        guard token == timerToken else { return }
        timer = nil
        timerDeadline = nil
        await startSave().value
    }

    /// Queues a save behind the one in flight, so saves never overlap; each takes what is pending when it starts.
    private func startSave() -> Task<Void, Never> {
        inFlight += 1
        let previous = saving
        let task = Task {
            await previous?.value
            await self.runSave()
        }
        saving = task
        return task
    }

    private func runSave() async {
        running += 1
        peakConcurrentSaves = max(peakConcurrentSaves, running)
        await save()
        running -= 1
        inFlight -= 1
        // Changes noted during this save: their own timer, from their own first change (S7), unless a save is queued.
        if inFlight == 0, !stopped, pending != nil, timer == nil { schedule() }
    }

    private func save() async {
        guard !stopped, let document = pending else { return }
        let records = pendingRecords
        let taken = version
        firstChangeSinceSnapshot = nil
        saveInstants.append(clock.now)
        do {
            if let beforeWrite { await beforeWrite() }
            let entry = try await store.saveExisting(document, appending: records)
            pendingRecords.removeFirst(min(records.count, pendingRecords.count))
            lastFailure = nil
            if version == taken {
                pending = nil
                firstChange = nil
                lastChange = nil
                continuation.yield(.saved(entry.edited))
            } else {
                // Newer changes wait: their deadline runs from the first of them, not from the change just saved.
                firstChange = firstChangeSinceSnapshot ?? clock.now
                schedule()
                continuation.yield(.savedWithPending(entry.edited))
            }
        } catch StoreError.notFound {
            // Deleted (in Recently deleted or for good): the write is dropped, never brought back (S5).
            WallpaperStore.log.notice("Autosave dropped for deleted wallpaper \(document.recipe.id.uuidString, privacy: .public)")
            stopped = true
            cancelTimer()
            pending = nil
            pendingRecords = []
            firstChange = nil
            lastChange = nil
            lastFailure = nil
            continuation.yield(.paletteGone)
        } catch {
            let message = (error as? StoreError)?.message ?? error.localizedDescription
            lastFailure = message
            continuation.yield(.failed(message))
        }
    }

    func setBeforeWrite(_ hook: (@Sendable () async -> Void)?) { beforeWrite = hook }
    var isStopped: Bool { stopped }
    var isWriting: Bool { inFlight > 0 }

    /// For tests: waits for a timer that has come due and the save in flight.
    func settle() async {
        while true {
            if let timer, let deadline = timerDeadline, deadline <= clock.now {
                await timer.value
                continue
            }
            if inFlight > 0, let saving {
                await saving.value
                continue
            }
            return
        }
    }
}
