import Foundation
import Testing
import KoppsaEngine
@testable import KoppsaStore

/// A clock the tests move by hand: sleepers wake only in `advance(by:)`, never in real time.
final class ManualClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (a: Instant, b: Instant) -> Bool { a.offset < b.offset }
    }

    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [UUID: (deadline: Instant, continuation: CheckedContinuation<Void, Error>)] = [:]

    var now: Instant { lock.withLock { current } }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                lock.lock()
                if Task.isCancelled {
                    lock.unlock()
                    c.resume(throwing: CancellationError())
                } else if deadline <= current {
                    lock.unlock()
                    c.resume()
                } else {
                    sleepers[id] = (deadline, c)
                    lock.unlock()
                }
            }
        } onCancel: {
            let c = lock.withLock { sleepers.removeValue(forKey: id)?.continuation }
            c?.resume(throwing: CancellationError())
        }
    }

    /// Moves the time on and wakes every sleeper whose deadline has come.
    func advance(by d: Duration) {
        let due: [CheckedContinuation<Void, Error>] = lock.withLock {
            current = current.advanced(by: d)
            let ids = sleepers.filter { $0.value.deadline <= current }.map(\.key)
            return ids.compactMap { sleepers.removeValue(forKey: $0)?.continuation }
        }
        for c in due { c.resume() }
    }
}

/// Holds every save at its write until opened; counts the saves that reached it.
final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var isOpen = false
    private var waiting = [CheckedContinuation<Void, Never>]()
    private var count = 0

    var entries: Int { lock.withLock { count } }

    func enter() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            lock.lock()
            count += 1
            if isOpen {
                lock.unlock()
                c.resume()
            } else {
                waiting.append(c)
                lock.unlock()
            }
        }
    }

    func open() {
        let list: [CheckedContinuation<Void, Never>] = lock.withLock {
            isOpen = true
            defer { waiting = [] }
            return waiting
        }
        for c in list { c.resume() }
    }
}

final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

/// One palette being edited: the reference state, the document the app would hold, and its autosaver.
final class Editor {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    let root: URL
    let store: PaletteStore
    let clock = ManualClock()
    let saver: Autosaver<ManualClock>
    var doc: PaletteDocument
    var state: HistoryState
    var changes = [HistoryChange]()
    let mixed: Bool

    init(content: F.Content = F.small(), mixed: Bool = false) async throws {
        root = F.root()
        store = F.store(root)
        doc = try await F.create(store, content: content)
        state = H.start(content)
        self.mixed = mixed
        saver = Autosaver(store: store, paletteID: doc.id, clock: clock, naming: H.naming)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// Applies the next change to the reference state and the document, and notes it.
    func change() async throws {
        let c = mixed ? H.change(changes.count, for: state) : H.cheap(changes.count)
        state = try H.apply(c, to: state)
        changes.append(c)
        doc.palette = state.palette
        doc.roles = state.roles
        doc.tokens = state.tokens
        await saver.noteChange(document: doc, records: [HistoryChangeInput(change: c, parent: nil)])
    }

    /// Moves the clock on in 100 ms steps, letting every save that comes due finish at its step.
    func advance(ms: Int) async {
        var left = ms
        while left > 0 {
            let step = min(100, left)
            clock.advance(by: .milliseconds(step))
            await saver.settle()
            left -= step
        }
    }

    /// When the saves started, in milliseconds on the manual clock.
    var saveTimes: [Int] {
        get async { await saver.saveInstants.map { Int($0.offset / .milliseconds(1)) } }
    }

    func history() async throws -> HistoryLog { try await F.store(root).loadHistory(for: doc.id) }

    func plainChanges() async throws -> [HistoryChange] {
        try await history().records.filter { !H.isSnapshot($0) }.map(\.change)
    }

    func historyWrites() async -> Int { await store.writeLog.filter { $0 == PaletteStore.historyName }.count }
}

@Suite struct AutosaveTests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    // a) Three changes 100 ms apart: one save 500 ms after the last, all three appended in order in one write.
    @Test func debounce() async throws {
        let e = try await Editor()
        for i in 0..<3 {
            try await e.change()
            if i < 2 { await e.advance(ms: 100) }
        }
        await e.advance(ms: 400)                   // t = 600: nothing yet
        #expect(await e.saveTimes.isEmpty)
        #expect(await e.historyWrites() == 0)
        await e.advance(ms: 100)                   // t = 700
        #expect(await e.saveTimes == [700])
        #expect(await e.historyWrites() == 1)
        #expect(try await e.plainChanges() == e.changes)
        await e.advance(ms: 2000)
        #expect(await e.saveTimes == [700])
    }

    // b) Changes every 200 ms for 12 s: saves at 5 s and 10 s, then one 500 ms after the last change (11.8 s).
    @Test func maxInterval() async throws {
        let e = try await Editor()
        for _ in 0..<60 {
            try await e.change()
            await e.advance(ms: 200)
        }
        await e.advance(ms: 1000)
        #expect(await e.saveTimes == [5000, 10_000, 12_300])
        #expect(await e.historyWrites() == 3)
        #expect(try await e.plainChanges() == e.changes)
    }

    // c) flush saves at once and cancels the timer; flush with nothing pending writes nothing.
    @Test func flush() async throws {
        let e = try await Editor()
        try await e.change()
        await e.advance(ms: 200)
        #expect(await e.saveTimes.isEmpty)
        await e.saver.flush()
        #expect(await e.saveTimes == [200])
        #expect(try await e.plainChanges() == e.changes)
        await e.advance(ms: 1000)
        #expect(await e.saveTimes == [200])

        let writes = await e.store.writeLog.count
        let json = try Data(contentsOf: F.paletteJSON(e.root, e.doc.id))
        await e.saver.flush()
        #expect(await e.store.writeLog.count == writes)
        #expect(await e.saveTimes == [200])
        #expect(try Data(contentsOf: F.paletteJSON(e.root, e.doc.id)) == json)
    }

    // d) History before palette.json; the cursor is the last appended record; reloading equals state(at: cursor).
    @Test func orderAndCursor() async throws {
        let e = try await Editor(content: F.fuji(), mixed: true)
        let replaced = Replaced()
        await e.store.setReplaceHook { temporary, destination in
            replaced.add(destination.lastPathComponent)
            try PaletteStore.rename(temporary, destination)
        }
        let before = await e.store.writeLog.count
        for _ in 0..<3 { try await e.change() }
        await e.saver.flush()
        #expect(replaced.names == ["history.jsonl", "palette.json"])     // a new history is written atomically
        for _ in 0..<2 { try await e.change() }
        await e.saver.flush()
        #expect(Array(await e.store.writeLog.dropFirst(before))
                == ["history.jsonl", "palette.json", "history.jsonl", "palette.json"])

        let log = try await e.history()
        let plain = log.records.filter { !H.isSnapshot($0) }
        #expect(plain.map(\.change) == e.changes)
        // One chain from the start snapshot.
        #expect(plain[0].parent == log.records[0].id)
        for (a, b) in zip(plain, plain.dropFirst()) { #expect(b.parent == a.id) }

        let loaded = try await F.store(e.root).load(e.doc.id)
        #expect(loaded.historyCursor == plain.last!.id)
        let state = try log.state(at: loaded.historyCursor!, naming: H.naming)
        #expect(state == HistoryState(palette: loaded.palette, roles: loaded.roles, tokens: loaded.tokens))
        #expect(state == e.state)
    }

    // e) A write failure keeps the pending work and emits failed; the next flush saves everything.
    @Test func failure() async throws {
        let e = try await Editor()
        var events = e.saver.events.makeAsyncIterator()
        let failing = Flag()
        failing.isSet = true
        await e.store.setReplaceHook { temporary, destination in
            if failing.isSet && destination.lastPathComponent == PaletteStore.historyName {
                throw StoreError.writeFailed("injected")
            }
            try PaletteStore.rename(temporary, destination)
        }
        try await e.change()
        try await e.change()
        await e.advance(ms: 500)
        guard case .failed(let message) = await events.next() else { Issue.record("expected failed"); return }
        #expect(message.contains("injected"))
        #expect(await e.saver.pendingCount == 2)
        #expect(!F.exists(H.historyURL(e.root, e.doc.id)))
        #expect(try await F.store(e.root).load(e.doc.id).historyCursor == nil)

        failing.isSet = false
        await e.saver.flush()
        guard case .saved = await events.next() else { Issue.record("expected saved"); return }
        #expect(await e.saver.pendingCount == 0)
        let plain = try await e.history().records.filter { !H.isSnapshot($0) }
        #expect(plain.map(\.change) == e.changes)
        #expect(try await F.store(e.root).load(e.doc.id).historyCursor == plain.last!.id)
    }

    // f) After delete, the next save emits paletteGone, nothing is recreated, and later changes do nothing.
    @Test func paletteGone() async throws {
        let e = try await Editor()
        var events = e.saver.events.makeAsyncIterator()
        try await e.change()
        await e.saver.flush()
        #expect(await events.next() == .saved(F.start))
        try await e.store.delete(e.doc.id)
        let writes = await e.store.writeLog
        let folder = e.root.appendingPathComponent("Palettes/\(e.doc.id.uuidString)")

        try await e.change()
        await e.advance(ms: 500)
        #expect(await events.next() == .paletteGone)
        #expect(!F.exists(folder))
        #expect(await e.saver.pendingCount == 0)

        try await e.change()
        await e.advance(ms: 6000)
        await e.saver.flush()
        #expect(!F.exists(folder))
        #expect(await e.store.writeLog == writes)
        #expect(await e.saver.pendingCount == 0)
        #expect(await e.saveTimes == [0, 500])
        #expect(await events.next() == nil)        // the stream ended with paletteGone
    }

    // g) A change during a slow save is saved by a following save, never in parallel.
    @Test func noOverlap() async throws {
        let e = try await Editor()
        let gate = Gate()
        await e.saver.setBeforeWrite { await gate.enter() }
        try await e.change()                        // A at 0
        e.clock.advance(by: .milliseconds(500))    // the timed save starts and waits at its write
        while gate.entries < 1 { await Task.yield() }
        try await e.change()                        // B at 500, during the slow save
        e.clock.advance(by: .milliseconds(500))    // B's save comes due while A's is still writing
        while await e.saver.startedSaves < 2 { await Task.yield() }
        for _ in 0..<50 { await Task.yield() }
        #expect(gate.entries == 1)                  // the second save waits for the first
        #expect(await e.historyWrites() == 0)

        gate.open()
        await e.saver.settle()
        #expect(gate.entries == 2)
        #expect(await e.saver.peakConcurrentSaves == 1)
        #expect(await e.historyWrites() == 2)
        let plain = try await e.history().records.filter { !H.isSnapshot($0) }
        #expect(plain.map(\.change) == e.changes)
        #expect(plain[1].parent == plain[0].id)
        #expect(try await F.store(e.root).load(e.doc.id).historyCursor == plain[1].id)
    }
}
