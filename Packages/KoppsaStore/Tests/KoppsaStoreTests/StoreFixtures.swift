import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
import KoppsaTokens
@testable import KoppsaStore

/// A clock the tests move by hand.
final class TestClock: StoreClock, @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(_ date: Date = StoreFixtures.start) { self.date = date }

    func now() -> Date { lock.withLock { date } }

    func advance(days: Double) { lock.withLock { date += days * 86_400 } }
    func advance(seconds: Double) { lock.withLock { date += seconds } }
}

/// IDs 00000000-0000-0000-0000-00000000xxxx in order, starting at 1001.
final class SequentialIDs: IDSource, @unchecked Sendable {
    private let lock = NSLock()
    private var next = 1000

    func newID() -> UUID {
        lock.withLock {
            next += 1
            return StoreFixtures.id(next)
        }
    }
}

enum StoreFixtures {
    /// 2026-12-07T10:00:00Z.
    static let start = Date(timeIntervalSince1970: 1_796_637_600)

    static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static let topicData: TopicData = {
        let lib = repo.appendingPathComponent("library")
        return try! TopicData(vocabulary: Data(contentsOf: lib.appendingPathComponent("vocabulary.json")),
                              industries: Data(contentsOf: lib.appendingPathComponent("industries.json")),
                              naming: Data(contentsOf: lib.appendingPathComponent("naming.json")))
    }()

    static func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))! }

    /// A fresh temporary root, never the real Application Support folder.
    static func root() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("KoppsaStoreTests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func store(_ root: URL, clock: TestClock = TestClock()) -> PaletteStore {
        PaletteStore(root: root, clock: clock, ids: SequentialIDs())
    }

    /// Fuji dawn with automatic roles, a full token system and some dial movement.
    struct Content {
        var palette: Palette
        var roles: RoleMap
        var tokens: TokenSystem
    }

    static func fuji() -> Content {
        var p = Fixtures.fujiDawn
        let dials = DialState(temperature: 0.25, chroma: -0.1, contrast: 0, fade: 0.05)
        p.dials = dials
        let roles = Roles.automatic(for: p)
        return Content(palette: p, roles: roles,
                       tokens: TokenSystem.build(palette: p, roles: roles, naming: topicData.naming))
    }

    /// White and rust: two ramps, cheap to enforce, for long histories.
    static func small() -> Content {
        let tones = [OKLCH(hex: "#FFFFFF")!, OKLCH(hex: "#B4532A")!].enumerated().map { Tone(id: id($0.offset + 1), color: $0.element, weight: 0.5) }
        let p = try! Palette(id: id(101), name: "Small", tones: tones, source: .manual)
        let roles = Roles.automatic(for: p)
        return Content(palette: p, roles: roles, tokens: TokenSystem.build(palette: p, roles: roles, naming: topicData.naming))
    }

    static func eightTones() -> Content {
        let colours = [
            OKLCH(hex: "#FFFFFF")!, OKLCH(hex: "#B4532A")!, OKLCH(L: 0.45, C: 0.10, h: 250), OKLCH(L: 0.20, C: 0.01, h: 60),
            OKLCH(L: 0.80, C: 0.12, h: 90), OKLCH(L: 0.60, C: 0.14, h: 150), OKLCH(L: 0.70, C: 0.08, h: 320),
            OKLCH(L: 0.90, C: 0.02, h: 70),
        ]
        let tones = colours.enumerated().map { Tone(id: id($0.offset + 1), color: $0.element, weight: 1 / 8) }
        let p = try! Palette(id: id(100), name: "Eight", tones: tones, source: .manual)
        let roles = Roles.automatic(for: p)
        return Content(palette: p, roles: roles,
                       tokens: TokenSystem.build(palette: p, roles: roles, naming: topicData.naming))
    }

    static func topic() async -> TopicProvenance {
        let text = "calm coffee"
        let parse = await KeywordInterpreter(useEmbedding: false).interpret(text, data: topicData)
        let targets = TargetBuilder.build(parse, data: topicData, lens: .mixed)
        return TopicProvenance(text: text, matched: parse.matched.map(\.id), targets: targets, lens: .mixed, seed: 42)
    }

    @discardableResult
    static func create(_ store: PaletteStore, name: String = "Fuji dawn", content: Content = fuji(),
                       topic: TopicProvenance? = nil, libraryOrigin: String? = nil) async throws -> PaletteDocument {
        try await store.create(name: name, palette: content.palette, roles: content.roles,
                               tokens: content.tokens, topic: topic, libraryOrigin: libraryOrigin)
    }

    static func paletteJSON(_ root: URL, _ id: UUID) -> URL {
        root.appendingPathComponent("Palettes/\(id.uuidString)/palette.json")
    }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
}
