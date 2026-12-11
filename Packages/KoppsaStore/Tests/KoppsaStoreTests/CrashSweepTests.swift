import Foundation
import Testing
import KoppsaEngine
@testable import KoppsaStore

/// Crash sweep: branch names whose keys differ only in case read as one UUID; the file still opens.
struct StoreCrashSweepTests {
    typealias F = StoreFixtures

    @Test func branchNamesWithCaseTwinKeysDecode() async throws {
        let root = F.root()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = F.store(root, clock: TestClock())
        let doc = try await F.create(store)
        let head = UUID(uuidString: "ABCDEF01-2345-6789-ABCD-EF0123456789")!
        var named = doc
        named.branchNames = [head: "Upper"]
        try await store.save(named)
        let url = F.paletteJSON(root, doc.id)
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        json["branchNames"] = [head.uuidString: "Upper", head.uuidString.lowercased(): "Lower"]
        let data = try JSONSerialization.data(withJSONObject: json)
        let loaded = try PaletteDocument.decode(from: data)
        #expect(loaded.branchNames == [head: "Upper"])
    }
}
