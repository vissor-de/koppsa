import CoreGraphics
import Foundation
import ImageIO
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTopic
import Testing
@testable import Koppsa

/// Counts security-scoped access so every start can be matched with a stop.
final class CountingScope: SecurityScope, @unchecked Sendable {
    private let lock = NSLock()
    private var _starts = 0, _stops = 0
    var starts: Int { lock.withLock { _starts } }
    var stops: Int { lock.withLock { _stops } }
    func start(_ url: URL) -> Bool { lock.withLock { _starts += 1 }; return true }
    func stop(_ url: URL) { lock.withLock { _stops += 1 } }
}

/// Holds every request before clustering until the test opens it, and reports how many arrived.
actor Gate {
    private var open = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private(set) var arrivals = 0

    func pass() async {
        arrivals += 1
        if open { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        open = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}

/// H6: the Image door (screens 09, 10, 27, 34) over the real engine and a temporary store.
@MainActor @Suite(.serialized) struct ImageDoorTests {
    static var fuji: URL {
        get throws {
            try #require(Bundle(for: CountingScope.self).url(forResource: "fuji", withExtension: "jpg"))
        }
    }

    static func temporaryFile(_ name: String, bytes: Data) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-image-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try bytes.write(to: url)
        return url
    }

    static func model(_ service: ExtractionService = ExtractionService()) throws -> ImageDoorModel {
        let data = try AppServices.bundledTopicData()
        let suite = "koppsa-image-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        return ImageDoorModel(service: service, naming: data.naming, defaults: defaults)
    }

    // MARK: a) fuji.jpg

    @Test func fujiGivesFiveTonesWithTheSunriseAsAccent() async throws {
        let url = try Self.fuji
        let result = try await ExtractionService().extract(url: url, toneCount: 5)
        #expect(result.tones.count == 5)

        // The same tones and coverage the engine gives for the file (build plan C2).
        let decoded = try ImageDecoder.decode(Data(contentsOf: url))
        let set = Extraction.clusters(decoded.image, seed: ExtractionService.defaultSeed)
        let engine = Extraction.select(set, count: 5, imageID: result.imageID)
        #expect(result.tones == engine)
        #expect(abs(result.tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
        let top = try #require(result.tones.max { $0.weight < $1.weight })
        #expect(top.color.h >= 240 && top.color.h <= 285)
        let accent = try #require(result.tones.first {
            $0.color.h >= 40 && $0.color.h <= 90 && $0.color.C >= 0.10 && $0.salience >= 0.6 && $0.weight <= 0.10
        })
        // The header reads the file's real size (the design's 2576 × 1610 is a mock-up value).
        let header = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(header, 0, nil) as? [CFString: Any])
        let width = try #require(props[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(props[kCGImagePropertyPixelHeight] as? Int)
        #expect(result.file.pixelSize == CGSize(width: width, height: height))
        #expect(result.file.colourSpace == "sRGB")

        // The door: the pending URL is consumed and cleared; cards lightest first with the coverage drawn.
        let model = try Self.model()
        let session = PaletteSession(destination: .image)
        session.pendingImageURL = url
        await model.consumePending(in: session)
        #expect(session.pendingImageURL == nil)
        let shown = try #require(model.result)
        let cards = model.cards
        #expect(cards.count == 5)
        #expect(cards.map(\.lightness) == cards.map(\.lightness).sorted(by: >))
        for card in cards {
            let tone = try #require(shown.tones.first { $0.id == card.id })
            #expect(card.coverage == "\(Int((tone.weight * 100).rounded()))%")
            #expect(card.hex == tone.hex)
        }
        print("fuji.jpg tones: " + cards.map { "\($0.name) \($0.hex) \($0.coverage)" }.joined(separator: ", "))
        let accentCard = try #require(cards.first { $0.id == accent.id })
        model.select(accentCard.id)
        let detail = try #require(model.detail)
        #expect(detail.heading.hasPrefix("Tone \(cards.firstIndex { $0.id == accent.id }! + 1) of 5"))
        #expect(detail.rank == "\(shown.tones.firstIndex { $0.id == accent.id }! + 1) of 5")
        #expect(model.header == "\(width) × \(height) · sRGB")
        #expect(model.pins.count == 5)
        #expect(model.pins.allSatisfy { (0...1).contains($0.position.x) && (0...1).contains($0.position.y) })
    }

    // MARK: b) A tone count change reruns the selection only

    @Test func toneCountChangeReusesTheClusters() async throws {
        let service = ExtractionService()
        let url = try Self.fuji
        let five = try await service.extract(url: url, toneCount: 5)
        let three = try await service.extract(url: url, toneCount: 3)
        let seven = try await service.extract(url: url, toneCount: 7)
        #expect(await service.decodes == 1)
        #expect(await service.clusterings == 1)
        #expect(three.tones.count == 3 && seven.tones.count == 7)
        #expect(three.imageID == five.imageID && seven.imageID == five.imageID)
        #expect(three.clusters == five.clusters)
        // A cluster keeps its tone ID whatever the count.
        #expect(Set(three.tones.map(\.id)).isSubset(of: Set(seven.tones.map(\.id))))

        // Through the door: Fewer and More step the count and still do not decode again.
        let model = try Self.model(service)
        await model.open(url)
        #expect(model.toneCount == 5)
        await model.setToneCount(4)
        #expect(model.result?.tones.count == 4)
        await model.setToneCount(model.toneCount + 1)
        #expect(model.result?.tones.count == 5)
        #expect(await service.decodes == 1)
        #expect(await service.clusterings == 1)
    }

    // MARK: C2d) The two extraction options rerun the selection only

    @Test func optionChangesReuseTheClusters() async throws {
        let service = ExtractionService()
        let url = try Self.fuji
        let plain = try await service.extract(url: url, toneCount: 5)
        let noAccents = ExtractionOptions(includeSmallAccents: false)
        let off = try await service.extract(url: url, toneCount: 5, options: noAccents)
        _ = try await service.extract(url: url, toneCount: 5, options: ExtractionOptions(ignoreNearWhite: true))
        #expect(await service.decodes == 1)
        #expect(await service.clusterings == 1)
        #expect(off.clusters == plain.clusters)
        #expect(off.tones == Extraction.select(plain.clusters, count: 5, options: noAccents, imageID: plain.imageID))

        // Through the door's toggles.
        let model = try Self.model(service)
        await model.open(url)
        #expect(model.options == ExtractionOptions())
        await model.setIncludeSmallAccents(false)
        #expect(model.options.includeSmallAccents == false)
        await model.setIgnoreNearWhite(true)
        #expect(model.options == ExtractionOptions(includeSmallAccents: false, ignoreNearWhite: true))
        let shown = try #require(model.result)
        #expect(shown.tones.map(\.id) == Extraction.select(shown.clusters, count: 5, options: model.options,
                                                          imageID: shown.imageID).map(\.id))
        #expect(await service.decodes == 1)
        #expect(await service.clusterings == 1)
    }

    // MARK: c) A second request cancels the first

    @Test func secondRequestCancelsTheFirst() async throws {
        let gate = Gate()
        let scope = CountingScope()
        let service = ExtractionService(scope: scope, beforeClustering: { await gate.pass() })
        let url = try Self.fuji
        let first = Task { try await service.extract(url: url, toneCount: 5) }
        while await gate.arrivals < 1 { await Task.yield() }
        let second = Task { try await service.extract(url: url, toneCount: 4) }
        while await gate.arrivals < 2 { await Task.yield() }
        await gate.release()

        await #expect(throws: CancellationError.self) { try await first.value }
        let result = try await second.value
        #expect(result.tones.count == 4)
        #expect(scope.starts == 2 && scope.stops == 2)
    }

    // MARK: d) Unsupported or corrupt files

    @Test func unsupportedOrCorruptFileIsUnreadable() async throws {
        let psd = try Self.temporaryFile("brief-final.psd", bytes: Data("8BPS not really".utf8))
        let corrupt = try Self.temporaryFile("broken.jpg", bytes: Data((0..<4096).map { UInt8(truncatingIfNeeded: $0 &* 31) }))
        let text = try Self.temporaryFile("notes.txt", bytes: Data("colours".utf8))
        defer { for u in [psd, corrupt, text] { try? FileManager.default.removeItem(at: u.deletingLastPathComponent()) } }
        let service = ExtractionService()

        for (url, reason) in [(psd, UnreadableImage.Reason.layered), (text, .unsupported), (corrupt, .corrupt)] {
            await #expect(throws: UnreadableImage.self) { try await service.extract(url: url, toneCount: 5) }
            do {
                _ = try await service.extract(url: url, toneCount: 5)
            } catch let error as UnreadableImage {
                #expect(error.reason == reason)
                #expect(error.file.name == url.lastPathComponent)
            }
        }

        let model = try Self.model(service)
        await model.open(psd)
        let unreadable = try #require(model.unreadable)
        #expect(model.result == nil)
        #expect(unreadable.title == "Koppsa can’t read brief-final.psd")
        #expect(unreadable.explanation == UnreadableImage.Reason.layered.explanation)
        #expect(unreadable.filePill.hasPrefix("brief-final.psd · 15 bytes"))
        await model.open(corrupt)
        #expect(model.unreadable?.explanation == "This file isn’t an image Koppsa can read. Try PNG, JPEG, HEIC, TIFF, WebP or PDF (first page).")
    }

    // MARK: e) fromImage

    @Test func fromImageCreatesTheDocumentAndOrigin() async throws {
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-image-store-\(UUID().uuidString)")
        let suite = "koppsa-image-store-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = PaletteStore(root: root)
        let factory = PaletteFactory(store: store, catalog: catalog, naming: data.naming, defaults: defaults)
        let url = try Self.fuji
        let result = try await ExtractionService().extract(url: url, toneCount: 5)

        let model = try Self.model()
        await model.open(url)
        let session = PaletteSession(destination: .image)
        let id = try await model.openInIterate(factory: factory, session: session)
        #expect(session.destination == .palette(id))
        let doc = try await store.load(id)
        #expect(doc.name == "fuji")
        #expect(doc.palette.tones.map(\.color) == result.tones.map(\.color))
        let imageID = try #require(model.result).imageID
        #expect(doc.palette.source == .image(imageID: imageID, fileName: "fuji.jpg"))
        // H9b: each origin also carries the tone's place in the image.
        #expect(doc.palette.tones.allSatisfy { if case .image(imageID, _?) = $0.origin { true } else { false } })
        #expect(doc.roles == Roles.automatic(for: doc.palette))

        let origin = try #require(await store.originURL(for: id))
        #expect(origin.lastPathComponent == "origin.jpg")
        let source = try #require(CGImageSourceCreateWithURL(origin as CFURL, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let w = try #require(props[kCGImagePropertyPixelWidth] as? Int), h = try #require(props[kCGImagePropertyPixelHeight] as? Int)
        #expect(max(w, h) <= PaletteStore.originMaxPixels && max(w, h) > 0)

        // No copy of the source anywhere in the store.
        let sourceSize = try #require(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey])!
            .compactMap { $0 as? URL }
        #expect(!files.contains { $0.lastPathComponent == "fuji.jpg" })
        #expect(!files.contains { (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) == sourceSize })
    }

    // MARK: f) Security-scoped access is always stopped

    @Test func securityScopeIsStoppedAfterEveryRequest() async throws {
        let scope = CountingScope()
        let service = ExtractionService(scope: scope)
        let url = try Self.fuji
        let missing = url.deletingLastPathComponent().appendingPathComponent("missing-\(UUID().uuidString).jpg")
        let text = try Self.temporaryFile("notes.txt", bytes: Data("colours".utf8))
        defer { try? FileManager.default.removeItem(at: text.deletingLastPathComponent()) }

        _ = try await service.extract(url: url, toneCount: 5)
        _ = try await service.extract(url: url, toneCount: 3)
        _ = try? await service.extract(url: missing, toneCount: 5)
        _ = try? await service.extract(url: text, toneCount: 5)
        let cancelled = Task { try await service.extract(url: url, toneCount: 6, seed: 7) }
        cancelled.cancel()
        _ = try? await cancelled.value
        #expect(scope.starts == 5)
        #expect(scope.stops == scope.starts)
    }

    // MARK: g) Extraction runs whole
    // Audit 6, S17: the 120 ms wall-clock check measured the machine's load, not the code; the speed is guarded in
    // KoppsaEngine's release benchmark (ExtractionBenchmarkTests). What it checked besides stays: fuji.jpg reads,
    // decodes, clusters and gives 5 tones, the same each time from a fresh service.

    @Test func extractionGivesFiveTonesTheSameEachTime() async throws {
        let url = try Self.fuji
        let first = try await ExtractionService().extract(url: url, toneCount: 5)
        #expect(first.tones.count == 5)
        for _ in 0..<3 {
            let again = try await ExtractionService().extract(url: url, toneCount: 5)
            #expect(again.tones.map(\.color) == first.tones.map(\.color))
        }
    }
}
