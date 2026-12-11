import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
@testable import Koppsa

/// A clock the test moves by hand (the store tests' manual clock).
final class HandClock: Clock, @unchecked Sendable {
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
    var sleeping: Int { lock.withLock { sleepers.count } }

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

    func advance(by d: Duration) {
        let due: [CheckedContinuation<Void, Error>] = lock.withLock {
            current = current.advanced(by: d)
            let ids = sleepers.filter { $0.value.deadline <= current }.map(\.key)
            return ids.compactMap { sleepers.removeValue(forKey: $0)?.continuation }
        }
        for c in due { c.resume() }
    }
}

/// H8a: an open palette in its window (document, operations, history, autosave, tokens), selection, lock and
/// shuffles, over a temporary store and a hand-moved clock.
@MainActor @Suite(.serialized) struct OpenPaletteTests {
    struct Fixture {
        let root: URL
        let store: PaletteStore
        let naming: Naming
        let clock: HandClock
        let id: UUID

        var environment: PaletteSession.Environment {
            let store = store, naming = naming, clock = clock
            return PaletteSession.Environment(store: store, naming: naming) { id in
                AutosaveHandle(Autosaver(store: store, paletteID: id, clock: clock, naming: naming))
            }
        }

        func cleanUp() { try? FileManager.default.removeItem(at: root) }
    }

    /// The seed door's analogous proposal for Fuji: five tones, the first (the seed) locked.
    static func fixture(renameRamp: String? = nil) async throws -> Fixture {
        let naming = try AppServices.bundledTopicData().naming
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-h8a-\(UUID().uuidString)")
        let store = PaletteStore(root: root)
        let palette = SeedGenerator.proposals(seed: OKLCH(hex: "#1f40b6")!)[0].palette
        let roles = Roles.automatic(for: palette)
        var tokens = TokenSystem.build(palette: palette, roles: roles, naming: naming)
        if let renameRamp, let ramp = tokens.ramps.first(where: { $0.kind != .neutral }) {
            tokens = try tokens.rename(rampID: ramp.id, to: renameRamp)
        }
        let doc = try await store.create(name: "Analogous", palette: palette, roles: roles, tokens: tokens,
                                         topic: nil, libraryOrigin: nil)
        return Fixture(root: root, store: store, naming: naming, clock: HandClock(), id: doc.id)
    }

    static func open(_ f: Fixture, seeds: [UInt64] = [11, 12, 13, 14, 15, 16, 17, 18, 19, 20]) async -> PaletteSession {
        let session = PaletteSession()
        var queue = seeds
        session.seedSource = { queue.isEmpty ? 99 : queue.removeFirst() }
        session.attach(f.environment)
        session.destination = .palette(f.id)
        await session.settled()
        return session
    }

    /// Waits (in real time, up to 3 s) for a condition the background saver brings about.
    static func eventually(_ condition: @MainActor () async -> Bool) async -> Bool {
        for _ in 0..<600 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }

    /// Lets the autosaver take the pending change and start its timer, then moves the clock past the delay.
    static func runSave(_ session: PaletteSession, _ f: Fixture) async -> Bool {
        await session.noted()
        let before = session.saveCount
        return await eventually {
            if f.clock.sleeping > 0 { f.clock.advance(by: .milliseconds(500)) }
            return session.saveCount > before
        }
    }

    // MARK: a) Open, apply, autosave

    @Test func openingLoadsAndApplySavesOneRecordAfterTheDelay() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let doc = try await f.store.load(f.id)
        #expect(session.document == doc)
        #expect(session.history == (try await f.store.loadHistory(for: f.id)))
        #expect(session.shown == doc.palette)
        #expect(session.saveState == .saved)
        let plainBefore = try await f.store.loadHistory(for: f.id).plainCount

        let tone = doc.palette.tones[2]
        #expect(session.apply(.setLock(toneID: tone.id, locked: true)))
        #expect(session.shown.tones[2].locked)
        #expect(session.saveState == .unsaved)
        await session.noted()
        // Not saved before the delay has passed.
        _ = await Self.eventually { f.clock.sleeping > 0 }
        f.clock.advance(by: .milliseconds(499))
        try await Task.sleep(for: .milliseconds(30))
        #expect(session.saveCount == 0)
        #expect(try await f.store.load(f.id).palette.tones[2].locked == false)
        f.clock.advance(by: .milliseconds(1))
        #expect(await Self.eventually { session.saveCount == 1 })
        #expect(session.saveState == .saved)

        let log = try await f.store.loadHistory(for: f.id)
        #expect(log.plainCount == plainBefore + 1)
        let saved = try await f.store.load(f.id)
        #expect(saved.palette.tones[2].locked)
        let last = try #require(log.records.last)
        #expect(last.change == .palette(.setLock(toneID: tone.id, locked: true)))
        #expect(saved.historyCursor == last.id)
        // The session follows the saved cursor and history.
        #expect(session.history == log)
        #expect(session.document?.historyCursor == last.id)
    }

    // MARK: b) A drag

    @Test func dragPreviewsManyTimesAndCommitsOnce() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let plainBefore = try await f.store.loadHistory(for: f.id).plainCount
        let tone = session.shown.tones[1]
        var last = tone.color
        for i in 1...20 {
            last = OKLCH(L: tone.color.L + 0.01 * Double(i), C: tone.color.C, h: tone.color.h)
            session.preview(.setColor(toneID: tone.id, color: last))
            #expect(session.shown.tones[1].color == last)
            #expect(session.document?.palette.tones[1].color == tone.color)
        }
        let previewed = session.shown
        #expect(session.saveState == .saved)
        session.commit(.setColor(toneID: tone.id, color: last))
        #expect(session.shown == previewed)
        #expect(session.document?.palette == previewed)
        #expect(await Self.runSave(session, f))
        let log = try await f.store.loadHistory(for: f.id)
        #expect(log.plainCount == plainBefore + 1)
        #expect(try await f.store.load(f.id).palette == previewed)
    }

    @Test func lightnessDragUsesTheTrackValues() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let tone = session.shown.tones[3]
        // The track sets the displayed lightness through the engine's 32-step search (H9a): within 0.001.
        session.previewLightness(tone.id, 0.70)
        #expect(abs(session.shown.displayed.tones[3].color.L - 0.70) < 0.001)
        session.commitLightness(tone.id, 0.71)
        #expect(abs(try #require(session.document).palette.displayed.tones[3].color.L - 0.71) < 0.001)
        #expect(session.shown.tones[3].color.C == tone.color.C && session.shown.tones[3].color.h == tone.color.h)
        // A locked tone does not move.
        let seed = session.shown.tones[0]
        session.previewLightness(seed.id, 0.9)
        session.commitLightness(seed.id, 0.9)
        #expect(session.shown.tones[0] == seed)
    }

    // MARK: c) Tokens rebuilt

    @Test func tokensAreRebuiltAndARenamedRampKeepsItsName() async throws {
        let f = try await Self.fixture(renameRamp: "brand")
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let before = try #require(session.document)
        #expect(before.tokens.ramps.contains { $0.name == "brand" && $0.userNamed })
        #expect(session.shuffleUnlocked())
        let after = try #require(session.document)
        #expect(after.palette != before.palette)
        #expect(after.tokens == TokenSystem.rebuild(from: before.tokens, palette: after.palette, roles: after.roles,
                                                    naming: f.naming))
        #expect(after.tokens.ramps.contains { $0.name == "brand" && $0.userNamed })
        session.selectTone(number: 2)
        #expect(session.shuffleSelected())
        #expect(session.document!.tokens.ramps.contains { $0.name == "brand" })
    }

    // MARK: d) Lock and shuffles

    @Test func lockedTonesAreUntouchedByTheShuffles() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f, seeds: [101, 102, 103, 104])
        session.selectTone(number: 3)
        session.toggleLockOnSelection()
        let start = session.shown
        #expect(start.tones[0].locked && start.tones[2].locked)

        // Space: keep mood, seed recorded.
        #expect(session.shuffleUnlocked())
        let shuffled = session.shown
        #expect(shuffled.tones[0] == start.tones[0] && shuffled.tones[2] == start.tones[2])
        #expect(shuffled != start)
        #expect(shuffled == (try Operations.apply(.shufflePalette(mode: .keepMood, strength: 0.35, seed: 101), to: start)))

        // ⇧Space: only the selected tone.
        session.selectTone(number: 4)
        #expect(session.shuffleSelected())
        let one = session.shown
        for i in one.tones.indices where i != 3 { #expect(one.tones[i] == shuffled.tones[i]) }
        #expect(one.tones[3] != shuffled.tones[3])
        #expect(one == (try Operations.apply(.shuffleTone(toneID: one.tones[3].id, strength: 0.35, seed: 102), to: shuffled)))

        // ⌥Space: within the mood, also with keep mood off for Space.
        session.keepMoodWhileShuffling = false
        #expect(session.shuffleWithinMood())
        #expect(session.shown == (try Operations.apply(.shufflePalette(mode: .keepMood, strength: 0.35, seed: 103), to: one)))
        let beforeFree = session.shown
        #expect(session.shuffleUnlocked())
        #expect(session.shown == (try Operations.apply(.shufflePalette(mode: .free, strength: 0.35, seed: 104), to: beforeFree)))

        #expect(await Self.runSave(session, f))
        let log = try await f.store.loadHistory(for: f.id)
        let kinds = log.records.compactMap { r -> OperationKind? in if case .palette(let k) = r.change { k } else { nil } }
        #expect(kinds.suffix(4) == [.shufflePalette(mode: .keepMood, strength: 0.35, seed: 101),
                                    .shuffleTone(toneID: one.tones[3].id, strength: 0.35, seed: 102),
                                    .shufflePalette(mode: .keepMood, strength: 0.35, seed: 103),
                                    .shufflePalette(mode: .free, strength: 0.35, seed: 104)])
    }

    @Test func noCandidateChangesNothingAndAddsNoHistory() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let plainBefore = try await f.store.loadHistory(for: f.id).plainCount
        // ⇧Space on the locked seed: the engine reports no candidate.
        session.selectTone(number: 1)
        let start = session.shown
        #expect(!session.shuffleSelected())
        // Every tone locked: Space finds nothing.
        for n in 1...start.tones.count {
            session.selectTone(number: n)
            if !session.shown.tones[n - 1].locked { session.toggleLockOnSelection() }
        }
        let locked = session.shown
        let saves = session.changeCount
        #expect(!session.shuffleUnlocked())
        #expect(!session.shuffleWithinMood())
        #expect(session.shown == locked)
        #expect(session.changeCount == saves)
        #expect(await Self.runSave(session, f))
        let log = try await f.store.loadHistory(for: f.id)
        // Only the four lock changes were recorded.
        #expect(log.plainCount == plainBefore + start.tones.count - 1)
    }

    // MARK: e) Quit

    @Test func terminateFlushesBeforeReplying() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let registry = OpenSessions()
        registry.register(session)
        let tone = session.shown.tones[4]
        session.apply(.setLock(toneID: tone.id, locked: true))
        #expect(session.saveState == .unsaved)
        let store = f.store, id = f.id
        let lockedAtReply: Bool = await withCheckedContinuation { c in
            let reply = registry.terminate { ok in
                Task {
                    let doc = try? await store.load(id)
                    c.resume(returning: ok && doc?.palette.tones[4].locked == true)
                }
            }
            #expect(reply == .terminateLater)
        }
        #expect(lockedAtReply)
        // No clock moved: the save came from the flush.
        #expect(try await f.store.loadHistory(for: f.id).records.last?.change == .palette(.setLock(toneID: tone.id, locked: true)))
        // Nothing unsaved: terminate still flushes (audit 1, S6), finds nothing to write and says yes.
        let quitAgain: Bool = await withCheckedContinuation { c in
            #expect(registry.terminate { c.resume(returning: $0) } == .terminateLater)
        }
        #expect(quitAgain)
    }

    @Test func leavingThePaletteFlushes() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        session.apply(.setLock(toneID: session.shown.tones[1].id, locked: true))
        session.destination = .start
        await session.settled()
        #expect(session.document == nil)
        #expect(try await f.store.load(f.id).palette.tones[1].locked)
    }

    // MARK: f) Deleted while open

    @Test func deletedPaletteSendsTheWindowToStart() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        try await f.store.delete(f.id)
        session.apply(.setLock(toneID: session.shown.tones[1].id, locked: true))
        await session.noted()
        #expect(await Self.eventually {
            if f.clock.sleeping > 0 { f.clock.advance(by: .milliseconds(500)) }
            return session.destination == .start
        })
        await session.settled()
        #expect(session.document == nil)
        #expect(await f.store.contains(f.id) == false)

        // Opening a palette whose folder is gone goes to Start too.
        let gone = PaletteSession()
        gone.attach(f.environment)
        gone.destination = .palette(UUID())
        await gone.settled()
        #expect(gone.destination == .start)
        #expect(gone.document == nil)
    }

    // MARK: g) Keys

    @Test func numberKeysSelectAndLTogglesTheLock() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let session = await Self.open(f)
        let tones = session.shown.tones
        #expect(IterateKey.action(characters: "3", modifiers: []) == .select(3))
        #expect(IterateKey.action(characters: "9", modifiers: []) == .select(9))
        #expect(IterateKey.action(characters: "0", modifiers: []) == nil)
        #expect(IterateKey.action(characters: "l", modifiers: []) == .toggleLock)
        #expect(IterateKey.action(characters: "L", modifiers: [.shift]) == nil)
        #expect(IterateKey.action(characters: " ", modifiers: []) == .shuffleUnlocked)
        #expect(IterateKey.action(characters: " ", modifiers: [.shift]) == .shuffleOne)
        #expect(IterateKey.action(characters: " ", modifiers: [.option]) == .shuffleWithinMood)
        #expect(IterateKey.action(characters: " ", modifiers: [.command]) == nil)

        session.perform(.select(3))
        #expect(session.selection == [tones[2].id])
        session.perform(.select(9))  // no ninth tone: unchanged
        #expect(session.selection == [tones[2].id])
        session.perform(.toggleLock)
        #expect(session.shown.tones[2].locked)
        session.perform(.toggleLock)
        #expect(!session.shown.tones[2].locked)
        // Several selected: any unlocked locks them all.
        session.select(tones[0].id)
        session.select(tones[1].id, adding: true)
        session.perform(.toggleLock)
        #expect(session.shown.tones[0].locked && session.shown.tones[1].locked)
        session.perform(.toggleLock)
        #expect(!session.shown.tones[0].locked && !session.shown.tones[1].locked)
        // The card's lock control does the same for its own tone.
        session.toggleLock(tones[4].id)
        #expect(session.shown.tones[4].locked)
    }
}

extension PaletteSession {
    /// Tests that read the palette have opened one first; a missing one stops the test here.
    var shown: Palette {
        guard let palette else { preconditionFailure("the test opened no palette") }
        return palette
    }
}
