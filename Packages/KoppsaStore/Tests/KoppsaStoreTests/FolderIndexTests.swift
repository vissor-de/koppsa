import Foundation
import Testing
@testable import KoppsaStore

/// Audit 6, S4: the store's in-memory index of the Palettes and Trash folders always lists what a fresh full scan
/// of the folders lists; the store's own writes never rescan; changes made outside the app are picked up.
@Suite struct FolderIndexTests {
    /// What a listing shows, read fresh from disk by a new store (its first listing is a full scan).
    static func fresh(_ root: URL, _ clock: TestClock) async -> (StoreListing, [TrashEntry]) {
        let s = PaletteStore(root: root, clock: clock, ids: SequentialIDs())
        return (await s.list(), await s.trash())
    }

    static func indexed(_ store: PaletteStore) async -> (StoreListing, [TrashEntry]) {
        (await store.list(), await store.trash())
    }

    /// One seeded sequence of store operations, with changes made directly on disk (told to the store as the
    /// watcher would) mixed in.
    static func run(seed: Int) async throws {
        var rng = HistoryStatesTests.Rng(state: UInt64(seed) &* 2_654_435_761 &+ 1)
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = StoreFixtures.store(root, clock: clock)
        let fm = FileManager.default
        let palettes = root.appendingPathComponent("Palettes"), trash = root.appendingPathComponent("Trash")
        // A few palettes before the first listing, some after.
        for k in 0..<rng.int(4) { try await StoreFixtures.create(store, name: "Start \(k)", content: StoreFixtures.small()) }
        _ = await store.list()
        var external = 0
        for _ in 0..<(8 + rng.int(18)) {
            let live = await store.list().summaries.map(\.id), gone = await store.trash().map(\.id)
            clock.advance(seconds: Double(1 + rng.int(4000)))
            switch rng.int(16) {
            case 0, 1:
                try await StoreFixtures.create(store, name: ["Fuji", "Reed", "Moss", "Ember"][rng.int(4)],
                                               content: rng.int(2) == 0 ? StoreFixtures.small() : StoreFixtures.fuji())
            case 2 where !live.isEmpty:
                var doc = try await store.load(live[rng.int(live.count)])
                doc.tags = rng.int(2) == 0 ? ["warm"] : []
                try await store.save(doc)
            case 3 where !live.isEmpty:
                try await store.rename(live[rng.int(live.count)], to: "Renamed \(rng.int(50))")
            case 4 where !live.isEmpty:
                try await store.setTags(["tag\(rng.int(3))"], for: live[rng.int(live.count)])
            case 5 where !live.isEmpty:
                _ = try await store.duplicate(live[rng.int(live.count)])
            case 6 where !live.isEmpty, 7 where !live.isEmpty:
                try await store.delete(live[rng.int(live.count)])
            case 8 where !gone.isEmpty:
                try await store.restore(gone[rng.int(gone.count)])
            case 9 where !gone.isEmpty:
                // Restoring while a folder with its ID is back in Palettes (a copy outside the app): a new copy.
                let id = gone[rng.int(gone.count)]
                try fm.copyItem(at: trash.appendingPathComponent(id.uuidString),
                                to: palettes.appendingPathComponent(id.uuidString))
                try fm.removeItem(at: palettes.appendingPathComponent(id.uuidString).appendingPathComponent("deleted.json"))
                await store.noteExternal(paths: [palettes.appendingPathComponent(id.uuidString).path], unnarrowable: false)
                await store.drainExternal()
                try await store.restore(id)
                external += 1
            case 10 where !gone.isEmpty:
                try await store.deletePermanently(gone[rng.int(gone.count)])
            case 11 where rng.int(3) == 0:
                try await store.emptyTrash()
            case 12:
                clock.advance(days: Double(rng.int(40)))
                _ = try await store.purgeExpired()
            case 13 where !live.isEmpty:
                // Outside the app: a damaged palette.json, a folder that isn't a palette, or a palette removed.
                let id = live[rng.int(live.count)]
                var changed = [String]()
                switch rng.int(3) {
                case 0:
                    let url = StoreFixtures.paletteJSON(root, id)
                    try Data("{ not json".utf8).write(to: url)
                    changed.append(url.path)
                case 1:
                    let url = palettes.appendingPathComponent("Not a palette \(rng.int(5))")
                    try? fm.createDirectory(at: url, withIntermediateDirectories: true)
                    changed.append(url.path)
                default:
                    let url = palettes.appendingPathComponent(id.uuidString)
                    try fm.removeItem(at: url)
                    changed.append(url.path)
                }
                await store.noteExternal(paths: changed, unnarrowable: false)
                await store.drainExternal()
                external += 1
            case 14 where !live.isEmpty:
                // Outside the app: a folder copied under another palette's ID (palette.json belongs to another ID).
                let id = live[rng.int(live.count)]
                let to = palettes.appendingPathComponent(UUID().uuidString)
                try fm.copyItem(at: palettes.appendingPathComponent(id.uuidString), to: to)
                await store.noteExternal(paths: [to.appendingPathComponent("palette.json").path], unnarrowable: false)
                await store.drainExternal()
                external += 1
            default:
                break
            }
        }
        let index = await indexed(store), disk = await fresh(root, clock)
        #expect(index.0 == disk.0, "seed \(seed): listing")
        #expect(index.1 == disk.1, "seed \(seed): Recently deleted")
        let counts = await store.scanCounts
        // The first listing was the only full scan: the store's writes and the narrowed refreshes never rescan.
        #expect(counts.fullScans == 1, "seed \(seed)")
        #expect(counts.narrowedRefreshes == external, "seed \(seed)")
    }

    // 300 seeded sequences (four cases of 75, run side by side).
    @Test(arguments: 0..<4)
    func matchesAFreshScan(chunk: Int) async throws {
        for seed in stride(from: chunk, to: 300, by: 4) { try await Self.run(seed: seed) }
    }

    @Test func readersAndWritesDoNotScan() async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = StoreFixtures.store(root)
        var docs = [PaletteDocument]()
        for k in 0..<12 { docs.append(try await StoreFixtures.create(store, name: "P\(k)", content: StoreFixtures.small())) }
        try await store.delete(docs[0].id)
        _ = try await store.createCollection(name: "Work")
        _ = await store.list()
        let built = await store.scanCounts
        #expect(built.fullScans == 1)
        // What a window reads on a sidebar move or when it opens.
        for _ in 0..<5 {
            _ = await store.list()
            _ = await store.trash()
            _ = try await store.collections()
        }
        #expect(await store.scanCounts == built)
        // Writes: no full scan; a save reads no folder.
        try await store.save(docs[1])
        try await store.rename(docs[2].id, to: "Other")
        _ = try await store.duplicate(docs[3].id)
        #expect(await store.scanCounts == built)
        try await store.delete(docs[4].id)
        try await store.restore(docs[4].id)
        try await store.emptyTrash()
        #expect(await store.scanCounts.fullScans == 1)
        #expect(await Self.indexed(store).0 == Self.fresh(root, TestClock()).0)
    }

    // A save made while a full refresh reads the folders stands; the refresh merges around it.
    @Test func aSaveDuringARefreshStands() async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = StoreFixtures.store(root, clock: clock)
        var docs = [PaletteDocument]()
        for k in 0..<40 { docs.append(try await StoreFixtures.create(store, name: "P\(k)", content: StoreFixtures.fuji())) }
        _ = await store.list()
        let refresh = Task { await store.rescan() }
        while await !store.isScanning { await Task.yield() }
        clock.advance(seconds: 60)
        try await store.rename(docs[5].id, to: "During")
        let saved = await store.list().summaries.first
        #expect(saved?.name == "During")
        await refresh.value
        #expect(await store.list().summaries.first?.name == "During")
        #expect(await Self.indexed(store).0 == Self.fresh(root, clock).0)
    }

    /// Polls until `done` (wall-clock waits are fine in the package suite; the app suite has none).
    static func waitUntil(_ seconds: Double = 10, _ done: () async -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if await done() { return true }
            try? await Task.sleep(for: .milliseconds(25))
        }
        return await done()
    }

    // The watcher: another copy of the app (a second store on the same folder) adds, edits and removes palettes;
    // the index follows after the 250 ms window. A burst of 100 writes causes at most one full rescan.
    @Test func changesOutsideTheAppArePickedUp() async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = StoreFixtures.store(root, clock: clock)
        let other = PaletteStore(root: root, clock: clock, ids: RandomIDs())
        try await StoreFixtures.create(store, name: "Mine", content: StoreFixtures.small())
        _ = await store.list()
        let heard = Heard()
        await store.startWatching { heard.add() }
        defer { Task { await store.stopWatching() } }
        // Added.
        let added = try await StoreFixtures.create(other, name: "Theirs", content: StoreFixtures.small())
        #expect(await Self.waitUntil { await store.list().summaries.contains { $0.id == added.id } })
        #expect(heard.count >= 1)
        // Edited.
        try await other.rename(added.id, to: "Theirs, renamed")
        #expect(await Self.waitUntil { await store.list().summaries.contains { $0.name == "Theirs, renamed" } })
        // Removed in Finder.
        try FileManager.default.removeItem(at: root.appendingPathComponent("Palettes/\(added.id.uuidString)"))
        #expect(await Self.waitUntil { await !store.list().summaries.contains { $0.id == added.id } })
        // A burst of 100 writes.
        let before = await store.scanCounts.fullScans
        for k in 0..<100 { try await StoreFixtures.create(other, name: "Burst \(k)", content: StoreFixtures.small()) }
        #expect(await Self.waitUntil { await store.list().summaries.count == 101 })
        try? await Task.sleep(for: .milliseconds(600))
        await store.settle()
        #expect(await store.scanCounts.fullScans - before <= 1)
        #expect(await Self.indexed(store).0 == Self.fresh(root, clock).0)
        #expect(await Self.indexed(store).1 == Self.fresh(root, clock).1)
    }
}

final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.withLock { n += 1 } }
    var count: Int { lock.withLock { n } }
}
