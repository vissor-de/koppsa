import Foundation
import Testing
@testable import KoppsaStore

@Suite struct AtomicWriteTests {
    typealias F = StoreFixtures

    struct InjectedFailure: Error {}

    // i) A failure after the temporary file is written leaves the original palette.json unchanged.
    @Test func failedReplaceKeepsOriginal() async throws {
        let root = F.root()
        let clock = TestClock()
        let store = F.store(root, clock: clock)
        let doc = try await F.create(store)
        let url = F.paletteJSON(root, doc.id)
        let bytes = try Data(contentsOf: url)

        let seen = SeenTemporary()
        await store.setReplaceHook { temporary, destination in
            #expect(FileManager.default.fileExists(atPath: temporary.path))
            #expect(temporary.deletingLastPathComponent() == destination.deletingLastPathComponent())
            #expect(try Data(contentsOf: temporary) != bytes)       // the new content was written in full
            seen.url = temporary
            throw InjectedFailure()
        }
        var changed = doc
        changed.name = "Changed"
        clock.advance(seconds: 10)
        await #expect(throws: InjectedFailure.self) { try await store.save(changed) }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try await store.load(doc.id).name == "Fuji dawn")
        // The temporary file is cleaned up and never listed.
        let folder = url.deletingLastPathComponent()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["palette.json"])
        #expect(seen.url != nil)

        await store.setReplaceHook(nil)
        try await store.save(changed)
        #expect(try await store.load(doc.id).name == "Changed")
        try? FileManager.default.removeItem(at: root)
    }
}

final class SeenTemporary: @unchecked Sendable {
    var url: URL?
}
