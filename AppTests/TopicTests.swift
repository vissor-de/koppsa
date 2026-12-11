import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Testing
@testable import Koppsa

/// Records which forceKeyword value each request asked with, and hands out the keyword interpreter.
final class InterpreterLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Bool] = []
    func record(_ v: Bool) { lock.lock(); values.append(v); lock.unlock() }
    var asked: [Bool] { lock.lock(); defer { lock.unlock() }; return values }
}

/// The keyword interpreter after a fixed wait.
struct SlowInterpreter: TopicInterpreter {
    let delay: Duration
    func interpret(_ text: String, data: TopicData) async -> ParseResult {
        try? await Task.sleep(for: delay)
        return await KeywordInterpreter().interpret(text, data: data)
    }
}

/// H4: the Topic door.
@MainActor @Suite(.serialized) struct TopicTests {
    struct Fixture {
        let data: TopicData
        let catalog: LibraryCatalog
        let defaults: UserDefaults
        let suite: String
        func cleanUp() { defaults.removePersistentDomain(forName: suite) }
    }

    static func fixture() async throws -> Fixture {
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let suite = "koppsa-topic-tests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        // Deterministic by default: the keyword interpreter, whatever this Mac offers.
        defaults.set(true, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        return Fixture(data: data, catalog: catalog, defaults: defaults, suite: suite)
    }

    static func service(_ f: Fixture, log: InterpreterLog? = nil,
                        interpreter: (@Sendable (Bool) -> any TopicInterpreter)? = nil) -> ProposalService {
        ProposalService(data: f.data, library: f.catalog, defaults: f.defaults) { force in
            log?.record(force)
            return interpreter?(force) ?? TopicInterpreters.preferred(forceKeyword: force)
        }
    }

    // MARK: a) Interpreter choice

    @Test func forceKeywordIsReadOnEveryRequest() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let log = InterpreterLog()
        let service = Self.service(f, log: log)

        f.defaults.set(true, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        let first = try await service.make(text: "calm autumn", lens: .mixed)
        #expect(first.usedKeywordInterpreter)
        #expect(TopicInterpreters.preferred(forceKeyword: true) is KeywordInterpreter)

        f.defaults.set(false, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        _ = try await service.make(text: "calm autumn", lens: .mixed)
        f.defaults.set(true, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        _ = try await service.make(text: "calm autumn", lens: .mixed)
        #expect(log.asked == [true, false, true])
    }

    // MARK: b) Cancellation

    @Test func aNewRequestCancelsThePreviousOne() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let service = Self.service(f) { _ in SlowInterpreter(delay: .milliseconds(300)) }
        let slow = Task { try await service.make(text: "calm autumn", lens: .mixed) }
        try await Task.sleep(for: .milliseconds(50))
        let second = try await service.make(text: "loud summer", lens: .mixed)
        #expect(second.set.text == "loud summer")
        await #expect(throws: CancellationError.self) { try await slow.value }
    }

    // MARK: c) Results, New set, More like this

    @Test func calmAutumnNewSetAndMoreLike() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let service = Self.service(f)
        let result = try await service.make(text: "calm autumn", lens: .mixed)
        #expect(result.set.proposals.count == 8)
        #expect(result.set.proposals.allSatisfy { !$0.label.isEmpty })
        #expect(!result.nothingUnderstood)

        let fresh = try await service.newSet(result)
        #expect(fresh.set.proposals.count == 8)
        #expect(fresh.set.targets == result.set.targets)
        #expect(fresh.set.seed != result.set.seed)
        #expect(fresh.set.proposals.map(\.palette) != result.set.proposals.map(\.palette))

        let more = try await service.moreLike(result.set.proposals[2], in: result)
        #expect(more.set.proposals.count == 8)
        #expect(more.parse == result.parse)
    }

    // MARK: d) Nothing understood

    @Test func unknownWordsGiveNothingUnderstood() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let result = try await Self.service(f).make(text: "zorblat quuxen", lens: .mixed)
        #expect(result.nothingUnderstood)
        #expect(result.unresolvedWords == ["zorblat", "quuxen"])

        let model = TopicModel(service: Self.service(f), defaults: f.defaults)
        await model.run("zorblat quuxen")
        #expect(model.state == .nothingUnderstood)
        #expect(TopicModel.exampleWords(in: f.data).count == KMetrics.Topic.exampleWordCount)
    }

    // MARK: e) Thinking

    @Test func thinkingOnlyForSlowRequests() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        #expect(KMetrics.Topic.thinkingDelay == .milliseconds(150))

        let fast = TopicModel(service: Self.service(f), defaults: f.defaults)
        await fast.run("calm autumn")
        #expect(!fast.thinkingWasShown)
        #expect(fast.state == .results)

        let slow = TopicModel(service: Self.service(f) { _ in SlowInterpreter(delay: .milliseconds(450)) },
                              defaults: f.defaults)
        await slow.run("calm autumn")
        #expect(slow.thinkingWasShown)
        #expect(slow.state == .results)
        #expect(!slow.isThinking)
    }

    @Test func stopEndsAThinkingRequest() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let model = TopicModel(service: Self.service(f) { _ in SlowInterpreter(delay: .milliseconds(450)) },
                               defaults: f.defaults)
        let run = Task { await model.run("calm autumn") }
        try await Task.sleep(for: .milliseconds(250))
        #expect(model.isThinking)
        model.stop()
        await run.value
        #expect(!model.isThinking)
        #expect(model.result == nil)
    }

    // MARK: f) Built-in engine notice

    @Test func builtInEngineNotice() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        f.defaults.set(false, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        #expect(BuiltInEngineNotice.shows(preferredIsKeyword: true, defaults: f.defaults))
        #expect(!BuiltInEngineNotice.shows(preferredIsKeyword: false, defaults: f.defaults))
        f.defaults.set(true, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        #expect(!BuiltInEngineNotice.shows(preferredIsKeyword: true, defaults: f.defaults))
        f.defaults.set(false, forKey: TopicInterpreters.forceKeywordDefaultsKey)
        BuiltInEngineNotice.dismiss(defaults: f.defaults)
        #expect(!BuiltInEngineNotice.shows(preferredIsKeyword: true, defaults: f.defaults))
        #expect(f.defaults.bool(forKey: BuiltInEngineNotice.dismissedKey))
    }

    // MARK: g) Opening a proposal

    @Test func fromTopicStoresTheProposalAndItsProvenance() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-topic-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = PaletteStore(root: root)
        let result = try await Self.service(f).make(text: "calm autumn", lens: .standOut)
        let proposal = result.set.proposals[3]

        let factory = PaletteFactory(store: store, catalog: f.catalog, naming: f.data.naming, defaults: f.defaults)
        let id = try await factory.fromTopic(proposal: proposal, set: result.set)
        let doc = try await store.load(id)
        #expect(doc.name == proposal.label)
        #expect(doc.palette == proposal.palette)
        let roles = Roles.automatic(for: proposal.palette)
        #expect(doc.roles == roles)
        #expect(doc.tokens == TokenSystem.build(palette: proposal.palette, roles: roles, naming: f.data.naming))
        #expect(doc.libraryOrigin == nil)
        let topic = try #require(doc.topic)
        #expect(topic.text == "calm autumn")
        #expect(topic.lens == .standOut)
        #expect(topic.seed == result.set.seed)
        #expect(topic.targets == result.set.targets)
        #expect(!topic.matched.isEmpty)
        #expect(topic.matched == ProposalService.matchedIDs(result.set.targets))
        #expect(f.defaults.bool(forKey: PaletteFactory.createdFirstPaletteKey))

        let rebuilt = await Proposals.make(text: topic.text, data: f.data, lens: topic.lens, seed: topic.seed,
                                           interpreter: KeywordInterpreter(), library: f.catalog)
        #expect(rebuilt == result.set)
    }

    // MARK: Explain and the field

    @Test func explainRowsAndFitComeFromTheReadings() async throws {
        let f = try await Self.fixture()
        defer { f.cleanUp() }
        let result = try await Self.service(f).make(text: "calm autumn", lens: .mixed)
        let p = result.set.proposals[0]
        let rows = TopicExplain.rows(p)
        #expect(rows.map(\.axis) == p.readings.map(\.axis))
        for (row, r) in zip(rows, p.readings) {
            let span = r.axis.scale.upperBound - r.axis.scale.lowerBound
            #expect(abs(row.position - (r.value - r.axis.scale.lowerBound) / span) < 1e-9)
        }
        let fit = Proposals.fit(p, target: TopicExplain.target(of: p, in: result.set))
        #expect((0...100).contains(fit))
        #expect(TopicExplain.format(0.6, axis: .key) == "0.60")
        #expect(TopicExplain.format(0.1214, axis: .chroma) == "0.121")
        #expect(TopicExplain.format(0.09, axis: .temperature) == "+0.09")
        #expect(TopicExplain.format(-0.2, axis: .temperature) == "−0.20")

        let tokens = TopicField.tokens(result.parse, data: f.data)
        #expect(tokens.filter(\.matched).map(\.text) == ["calm", "autumn"])
    }
}
