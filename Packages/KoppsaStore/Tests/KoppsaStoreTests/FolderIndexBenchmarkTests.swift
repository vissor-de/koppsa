#if !DEBUG
import Foundation
import Testing
@testable import KoppsaStore

/// Audit 6, S4 and S24: the store's work per change at 2,000 palettes (500 of them in Recently deleted), before (a
/// full scan per listing) and after (the index). Release only, serial, best of 5, when KOPPSA_SPEED is set.
/// Run with: KOPPSA_SPEED=1 swift test -c release --filter FolderIndexBenchmark
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["KOPPSA_SPEED"] != nil))
struct FolderIndexBenchmarkTests {
    static func ms(_ body: () async throws -> Void) async rethrows -> Double {
        let t0 = DispatchTime.now().uptimeNanoseconds
        try await body()
        return Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
    }

    static func best(_ runs: Int = 5, _ body: () async throws -> Double) async rethrows -> Double {
        var times = [Double]()
        for _ in 0..<runs { times.append(try await body()) }
        return times.min()!
    }

    /// What one store change asks of the store across a window's reload: five listings, two Recently deleted
    /// reads (sidebar, Your library) and the collections.
    static func reloadReads(_ store: PaletteStore) async throws {
        for _ in 0..<5 { _ = await store.list() }
        for _ in 0..<2 { _ = await store.trash() }
        _ = try await store.collections()
    }

    @Test func twoThousandPalettes() async throws {
        let root = StoreFixtures.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = TestClock()
        let store = StoreFixtures.store(root, clock: clock)
        var docs = [PaletteDocument]()
        for k in 0..<2000 {
            docs.append(try await StoreFixtures.create(store, name: "Palette \(k)", content: StoreFixtures.fuji()))
        }
        for d in docs.suffix(500) { try await store.delete(d.id) }
        let live = Array(docs.prefix(1500))
        _ = try await store.createCollection(name: "Work")
        let palettes = root.appendingPathComponent("Palettes"), trash = root.appendingPathComponent("Trash")

        // Before: every listing read the folders.
        let scanList = await Self.best { await Self.ms { _ = PaletteStore.scanPalettes(palettes) } }
        let scanTrash = await Self.best { await Self.ms { _ = PaletteStore.scanTrash(trash) } }
        let before = 5 * scanList + 2 * scanTrash

        // The index, built once.
        let fresh = PaletteStore(root: root, clock: clock, ids: SequentialIDs())
        let build = await Self.ms { _ = await fresh.list() }

        // After: a change (a save), then the reads a window's reload makes.
        var k = 0
        let perChange = try await Self.best {
            var doc = live[k % live.count]
            k += 1
            doc.name = "Edited \(k)"
            try await store.save(doc)
            return try await Self.ms { try await Self.reloadReads(store) }
        }
        let unchanged = try await Self.best { try await Self.ms { try await Self.reloadReads(store) } }

        // A save on its own, then a save while a forced full refresh is reading the folders.
        let save = try await Self.best {
            var doc = live[(k + 7) % live.count]
            k += 1
            doc.tags = ["t\(k)"]
            return try await Self.ms { try await store.save(doc) }
        }
        var during = [Double](), overlapped = 0
        for _ in 0..<5 {
            let refresh = Task { await store.rescan() }
            while await !store.isScanning { await Task.yield() }
            var doc = live[(k + 11) % live.count]
            k += 1
            doc.tags = ["d\(k)"]
            during.append(try await Self.ms { try await store.save(doc) })
            if await store.isScanning { overlapped += 1 }
            await refresh.value
        }
        let refresh = await Self.best(3) { await Self.ms { await store.rescan() } }
        let counts = await store.scanCounts

        for line in [
            String(format: "before: one listing %.1f ms, Recently deleted %.1f ms, a reload's reads %.1f ms", scanList, scanTrash, before),
            String(format: "index built once off the actor %.1f ms", build),
            String(format: "after: a reload's reads after a change %.3f ms, unchanged %.3f ms", perChange, unchanged),
            String(format: "save %.2f ms; save during a full refresh (%.1f ms) %.2f ms, %d of 5 still refreshing after it", save, refresh, during.min()!, overlapped),
            "scans: \(counts.fullScans) full (index build and the forced refreshes)",
        ] { print("SPEED store index 2000: \(line)") }
        #expect(perChange < 5)
        // The save never waits for the refresh: it is done while the refresh still reads.
        #expect(during.min()! < max(5, 3 * save))
        #expect(overlapped >= 3)
    }
}
#endif
