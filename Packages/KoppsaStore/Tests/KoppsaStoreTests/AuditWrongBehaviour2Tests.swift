import Foundation
import Testing
import KoppsaEngine
@testable import KoppsaStore

/// Audit 1, wrong behaviour part 2, at the store: a damaged history line (S19) and export write failures (S22).
struct AuditWrongBehaviour2Tests {
    typealias F = StoreFixtures
    typealias H = HistoryFixtures

    // MARK: S19

    /// A palette with a few history records, then line 3 of its history.jsonl damaged.
    static func damaged() async throws -> (URL, PaletteStore, PaletteDocument, URL) {
        let root = F.root()
        let store = F.store(root)
        let doc = try await F.create(store)
        for k in 0 ..< 4 {
            _ = try await store.appendHistory(changes: [HistoryChangeInput(change: H.cheap(k), parent: nil)],
                                              for: doc.id, naming: H.naming)
        }
        let url = await store.historyURL(doc.id)
        var lines = try Data(contentsOf: url).split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        #expect(lines.count >= 5)
        lines[2] = Data("{\"change\":".utf8)[...]
        try Data(lines.joined(separator: [UInt8(ascii: "\n")])).write(to: url)
        return (root, store, doc, url)
    }

    @Test func s19ADamagedMiddleLineIsSetAsideAndTheHistoryStartsAgain() async throws {
        let (root, _, doc, url) = try await Self.damaged()
        defer { try? FileManager.default.removeItem(at: root) }
        let damagedBytes = try Data(contentsOf: url)
        // A fresh store, as after a relaunch. Before the fix this threw and the palette could not open.
        let store = F.store(root)
        let log = try await store.loadHistory(for: doc.id)
        #expect(log.records.isEmpty && log.damagedSetAside != nil)
        let aside = url.deletingLastPathComponent().appendingPathComponent("history.damaged.jsonl")
        #expect(try Data(contentsOf: aside) == damagedBytes, "the damaged file is kept")
        // Saving goes on: a new history from palette.json, even from a parent the old history held.
        let written = try await store.appendHistory(changes: [HistoryChangeInput(change: H.cheap(9), parent: F.id(424242))],
                                                    for: doc.id, naming: H.naming)
        #expect(written.count == 1)
        let again = try await F.store(root).loadHistory(for: doc.id)
        #expect(again.damagedSetAside == nil, "said once")
        #expect(again.records.count == 2 && again.records[0].change.isSnapshot)
    }

    @Test func s19AnOpenPaletteKeepsSavingAfterTheDamage() async throws {
        let (root, store, doc, _) = try await Self.damaged()
        defer { try? FileManager.default.removeItem(at: root) }
        // The store had the old history cached; the file changed under it (the damage). Before the fix every save
        // failed from here on.
        let written = try await store.appendHistory(changes: [HistoryChangeInput(change: H.cheap(7), parent: nil)],
                                                    for: doc.id, naming: H.naming)
        #expect(!written.isEmpty)
        #expect(try await F.store(root).loadHistory(for: doc.id).records.count == 2)
    }

    // MARK: S22

    @Test func s22AFolderMacOSRefusesGivesWriteDenied() async throws {
        let s = try await ExportSetup()
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: s.folder.path)
            try? FileManager.default.removeItem(at: s.root)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: s.folder.path)
        do {
            _ = try await s.firstExport()
            Issue.record("the write went through")
        } catch let e as StoreError {
            // Before the fix: writeFailed(String), which the app could not tell from a full disk.
            guard case .writeDenied = e else { Issue.record("not writeDenied: \(e)"); return }
        }
        #expect(StoreError.isDenied(NSError(domain: NSPOSIXErrorDomain, code: Int(EROFS))))
        #expect(!StoreError.isDenied(NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))))
    }

    @Test func s22FilesWrittenBeforeAFailureAreRecordedAsKoppsas() async throws {
        var s = try await ExportSetup()
        defer { try? FileManager.default.removeItem(at: s.root) }
        try await s.firstExport()
        try await s.changePalette()
        let plan = try await s.plan()
        // The disk fills after two files.
        let count = Counter()
        let folder = s.folder.standardizedFileURL.path
        await s.store.setReplaceHook { temporary, destination in
            if destination.deletingLastPathComponent().standardizedFileURL.path == folder, count.next() > 2 {
                throw StoreError.writeFailed("No space left on device")
            }
            try PaletteStore.rename(temporary, destination)
        }
        await #expect(throws: StoreError.self) { try await s.perform(plan) }
        await s.store.setReplaceHook(nil)
        let preset = try await s.store.load(s.doc.id).presets[0]
        // The files now on disk as this export made them.
        let written = plan.items.map(\.file).filter { (try? s.read($0.name)) == $0.contents }
            .filter { file in plan.items.first { $0.file.name == file.name }?.diskHash != ExportWriter.sha256(Data(file.contents.utf8)) }
        #expect(written.count == 2)
        for file in written {
            #expect(preset.lastWritten.first { $0.name == file.name }?.sha256 == ExportSetup.sha(file.contents),
                    "\(file.name) is recorded as Koppsa's")
        }
        // The next export does not call them changed outside.
        let next = try await s.plan()
        for file in written {
            #expect(next.items.first { $0.file.name == file.name }?.isConflict == false, "\(file.name)")
        }
    }

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func next() -> Int { lock.withLock { n += 1; return n } }
    }
}
