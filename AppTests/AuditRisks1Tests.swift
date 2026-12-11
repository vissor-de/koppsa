import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// Audit 1, risks part 1, in the app: the Image door's preview read (S33) and Recently deleted purged while the
/// app runs (S35). S34 and S36 are in the store's and KoppsaTopic's tests. Offscreen; no window is shown.
@MainActor @Suite(.serialized) struct AuditRisks1Tests {
    /// Blocks the thread it runs on until released, and says which thread that was.
    final class SlowRead: @unchecked Sendable {
        private let lock = NSLock()
        private let gate = DispatchSemaphore(value: 0)
        private var ranOnMain: Bool?
        var onMain: Bool? { lock.withLock { ranOnMain } }

        func read(_ url: URL) -> ImageDropPreview {
            lock.withLock { ranOnMain = Thread.isMainThread }
            gate.wait()
            return ImageDropPreview(url: url, pixelSize: CGSize(width: 9000, height: 6000), thumbnail: nil)
        }

        func release() { gate.signal() }
    }

    // MARK: S33

    @Test func s33AHugeImagesPreviewIsReadOffTheMainThread() async throws {
        let model = try ImageDoorTests.model()
        let slow = SlowRead()
        model.readPreview = { slow.read($0) }
        let url = try ImageDoorFollowUpTests.bandsFile()
        // The read takes "seconds"; the door opens the image all the same, the main thread free throughout.
        await model.open(url)
        #expect(slow.onMain == false)
        #expect(model.result?.url == url && model.loading == nil)
        slow.release()
        // The late picture does not bring the progress back.
        for _ in 0 ..< 200 { await Task.yield() }
        #expect(model.loading == nil)
    }

    @Test func s33ThePictureShowsWhileTheImageIsRead() async throws {
        let (service, gate) = AuditWrongBehaviourTests.gatedService()
        let model = try ImageDoorTests.model(service)
        let url = try ImageDoorFollowUpTests.bandsFile()
        let opening = Task { await model.open(url) }
        await AuditWrongBehaviourTests.waitFor(gate, calls: 1)
        #expect(model.loading?.url == url, "the name shows at once")
        for _ in 0 ..< 10_000 where model.loading?.pixelSize == nil { await Task.yield() }
        #expect(model.loading?.pixelSize == CGSize(width: 240, height: 160))
        await gate.release()
        await opening.value
        #expect(model.loading == nil)
    }

    // MARK: S35

    @Test func s35RecentlyDeletedIsPurgedWhenTheAppComesBackAfterAnHour() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-s35-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let clock = LibraryClock(YourLibraryTests.start)
        let store = PaletteStore(root: root, clock: clock)
        let data = try AppServices.bundledTopicData()
        let suite = "koppsa-s35-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let services = AppServices(store: store, library: .bundled(data: data), topicData: data, defaults: defaults)
        var now = Date(timeIntervalSince1970: 1_900_000_000)
        services.now = { now }
        await services.load()
        // Deleted after launch; the app stays open for a month.
        let p = YourLibraryTests.palette("Harbour", ["#1f40b6", "#e8a33d"])
        let roles = Roles.automatic(for: p)
        let doc = try await store.create(name: "Harbour", palette: p, roles: roles,
                                         tokens: TokenSystem.build(palette: p, roles: roles, naming: data.naming),
                                         topic: nil, libraryOrigin: nil)
        try await store.delete(doc.id)
        clock.advance(seconds: 31 * 86_400)
        let revision = services.storeRevision
        // Back to the front within the hour: no new purge yet.
        now += 600
        await services.purgeTrashIfDue()
        #expect(await store.trash().count == 1)
        // Before the fix nothing purged until the next launch, the card sitting at "0 days left".
        now += 3600
        NotificationCenter.default.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        for _ in 0 ..< 10_000 { if await store.trash().isEmpty { break }; await Task.yield() }
        #expect(await store.trash().isEmpty)
        #expect(services.storeRevision > revision, "the lists reload")
    }
}
