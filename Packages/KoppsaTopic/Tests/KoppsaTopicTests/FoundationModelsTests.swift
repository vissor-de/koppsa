import Foundation
import Testing
import KoppsaColor
@testable import KoppsaTopic
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Doc 08, 7.3 and 7.4: the Foundation Models interpreter. Stub tests run everywhere the type compiles; device tests
/// need the system language model and are skipped when it is not available.
@Suite struct FoundationModelsTests {
    static let data = InterpreterTests.data

    // MARK: - Stubs

    struct SlowResolver: UnknownWordResolver {
        func resolve(text: String, unknownWords: [String], ids: [String]) async throws -> [(word: String, id: String, modifier: Modifier)] {
            try await Task.sleep(for: .seconds(5))
            return []
        }
    }

    struct ThrowingResolver: UnknownWordResolver {
        struct Failure: Error {}
        func resolve(text: String, unknownWords: [String], ids: [String]) async throws -> [(word: String, id: String, modifier: Modifier)] {
            throw Failure()
        }
    }

    struct FixedResolver: UnknownWordResolver {
        let items: [(word: String, id: String, modifier: Modifier)]
        let calls = Counter()
        func resolve(text: String, unknownWords: [String], ids: [String]) async throws -> [(word: String, id: String, modifier: Modifier)] {
            calls.increment()
            return items
        }
    }

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func increment() { lock.lock(); n += 1; lock.unlock() }
        var value: Int { lock.lock(); defer { lock.unlock() }; return n }
    }

    static func hybrid(_ resolver: any UnknownWordResolver, timeout: Double = HybridInterpreter.defaultTimeout) -> any TopicInterpreter {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return FoundationModelsInterpreter(resolver: resolver, timeout: timeout) }
        #endif
        return HybridInterpreter(resolver: resolver, timeout: timeout)
    }

    // MARK: - Stub tests

    /// a) A slow model loses the race: the keyword and embedding result. The timing check (under 1 s) is the
    /// release-only `TimeoutPerformanceTests.slowModelFallsBackUnderOneSecond`.
    @Test func timeoutFallsBack() async {
        let text = "zen garden"
        let result = await Self.hybrid(SlowResolver(), timeout: 0.2).interpret(text, data: Self.data)
        let expected = await KeywordInterpreter().interpret(text, data: Self.data)
        #expect(result == expected)
    }

    /// b) A throwing model: the keyword and embedding result.
    @Test func errorFallsBack() async {
        let text = "zen garden"
        let result = await Self.hybrid(ThrowingResolver()).interpret(text, data: Self.data)
        #expect(result == (await KeywordInterpreter().interpret(text, data: Self.data)))
    }

    /// c) Unknown ID, a word not in the unresolved list and a duplicate word are dropped; valid items keep their spans.
    @Test func invalidItemsDropped() async throws {
        let resolver = FixedResolver(items: [
            ("zen", "calm", .very),         // valid
            ("garden", "no-such-id", .none),  // unknown ID
            ("cabin", "warm", .none),         // not an unresolved word
            ("zen", "bold", .none),           // duplicate word
        ])
        let r = await Self.hybrid(resolver).interpret("zen garden", data: Self.data)
        #expect(resolver.calls.value == 1)
        #expect(r.matched.count == 1)
        let m = try #require(r.matched.first)
        #expect(m.id == "calm" && m.kind == .vocabulary && m.modifier == .very && m.method == .model)
        #expect(m.span == TextSpan(start: 0, length: 3))
        #expect(r.ignored == [TextSpan(start: 4, length: 6)])
    }

    /// d) Nothing unknown: the model is never asked.
    @Test func noUnknownWordsSkipsModel() async {
        let resolver = FixedResolver(items: [("calm", "bold", .none)])
        let r = await Self.hybrid(resolver).interpret("calm warm", data: Self.data)
        #expect(resolver.calls.value == 0)
        #expect(r == KeywordInterpreter(useEmbedding: false).parse("calm warm", data: Self.data))
    }

    /// e) "fintech for teenagers": fintech and youthful matched, teenagers' span correct.
    @Test func fintechForTeenagers() async throws {
        let resolver = FixedResolver(items: [("teenagers", "youthful", .none)])
        let r = await Self.hybrid(resolver).interpret("fintech for teenagers", data: Self.data)
        print("fintech for teenagers (stub): \(r.matched.map { "\($0.id) \($0.kind.rawValue) \($0.method.rawValue) \($0.span)" }), model called \(resolver.calls.value)×")
        #expect(r.matched.map(\.id) == ["fintech", "youthful"])
        #expect(r.matched.map(\.kind) == [.industry, .vocabulary])
        let youthful = try #require(r.matched.first { $0.id == "youthful" })
        #expect(youthful.span == TextSpan(start: 12, length: 9))
    }

    /// preferred(forceKeyword: true) is the keyword and embedding interpreter.
    @Test func forceKeyword() {
        let i = TopicInterpreters.preferred(forceKeyword: true)
        #expect(i is KeywordInterpreter)
        #expect((i as? KeywordInterpreter)?.useEmbedding == true)
    }

    // MARK: - Device tests (system language model)

    static var modelAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }

    static func make(_ text: String, lens: LensMode = .mixed) async -> ProposalSet {
        await Proposals.make(text: text, data: data, lens: lens, seed: ProposalTests.seed,
                             interpreter: TopicInterpreters.preferred(forceKeyword: false))
    }

    /// f) Doc 03, 14 through the preferred interpreter.
    @Test(.enabled(if: modelAvailable, "System language model not available on this Mac"))
    func docInputsThroughModel() async throws {
        #expect(!(TopicInterpreters.preferred(forceKeyword: false) is KeywordInterpreter))
        let calm = await Self.make("calm")
        ProposalTests.checkSet(calm, "calm")
        #expect(calm.proposals.allSatisfy { $0.palette.signature.Cmean <= 0.08 })

        let warm = await Self.make("warm")
        ProposalTests.checkSet(warm, "warm")
        #expect(warm.proposals.allSatisfy { $0.palette.signature.temperature >= 0.35 })
        let notWarm = await Self.make("not warm")
        ProposalTests.checkSet(notWarm, "not warm")
        #expect(notWarm.proposals.allSatisfy { $0.palette.signature.temperature <= -0.35 })

        let calmLoud = await Self.make("calm loud")
        ProposalTests.checkSet(calmLoud, "calm loud")
        #expect(calmLoud.targets.plain.conflicts.contains { $0.axis == .chroma })
        for p in calmLoud.proposals { #expect(p.readings.first { $0.axis == .chroma }?.setBy == ["calm", "loud"]) }

        let autumn = await Self.make("autumn")
        ProposalTests.checkSet(autumn, "autumn")
        #expect(autumn.proposals.filter { Proposals.dominantHue($0.palette).map { (30...110).contains($0) } ?? false }.count >= 6)

        let coffeeOut = await Self.make("coffee", lens: .standOut)
        ProposalTests.checkSet(coffeeOut, "coffee standOut")
        #expect(coffeeOut.proposals.allSatisfy { ProposalTests.chromaticWeight($0.palette, in: 25...95) == 0 })
        let coffeeMixed = await Self.make("coffee")
        ProposalTests.checkSet(coffeeMixed, "coffee mixed")
        #expect(coffeeMixed.proposals.filter(\.standsOut).count == 4)

        let preferred = TopicInterpreters.preferred(forceKeyword: false)
        let fintech = await preferred.interpret("fintech for teenagers", data: Self.data)
        #expect(fintech.matched.map(\.id) == ["fintech", "youthful"])
        let nordic = await Self.make("nordic dental clinic", lens: .fitIn)
        #expect(nordic.targets.industry == "dental")
        #expect((nordic.targets.fitIn?.axes[.key]?.ideal ?? 0) >= 0.80)

        let swiss = await Self.make("swiss modern")
        ProposalTests.checkSet(swiss, "swiss modern")
        for p in swiss.proposals {
            #expect(p.palette.tones.contains { $0.color.C >= 0.6 * MaxChroma.exact(L: $0.color.L, h: $0.color.h, gamut: .sRGB) })
        }

        let a = await Self.make("mount fuji at dawn"), b = await Self.make("mount fuji at dawn")
        #expect(a == b)
    }

    /// g) Report what the model maps for each unknown word.
    @Test(.enabled(if: modelAvailable, "System language model not available on this Mac"))
    func modelMappings() async {
        let preferred = TopicInterpreters.preferred(forceKeyword: false)
        for text in ["serene spa retreat", "gritty garage gym", "fintech for teenagers", "cosy bookshop", "playful toy brand",
                     "luxurious perfume", "rustic farmhouse bakery", "clinical but friendly", "moody jazz bar", "fresh juice startup"] {
            let keyword = KeywordInterpreter(useEmbedding: false).parse(text, data: Self.data)
            let r = await preferred.interpret(text, data: Self.data)
            let chars = Array(text)
            let word = { (s: TextSpan) in String(chars[s.start..<(s.start + s.length)]) }
            let model = r.matched.filter { $0.method == .model }.map { "\(word($0.span)) → \($0.id)\($0.modifier == .none ? "" : " (\($0.modifier.rawValue))")" }
            print("model mapping \"\(text)\": unknown \(keyword.ignored.map(word)); mapped \(model); still ignored \(r.ignored.map(word))")
        }
    }

    /// h) Report model-path parse latency against the 800 ms budget (doc 03, 15).
    @Test(.enabled(if: modelAvailable, "System language model not available on this Mac"))
    func modelLatency() async {
        let preferred = TopicInterpreters.preferred(forceKeyword: false)
        let clock = ContinuousClock()
        var times = [Double]()
        for _ in 0..<11 {
            let d = await clock.measure { _ = await preferred.interpret("fintech for teenagers", data: Self.data) }
            times.append(Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
        }
        let rest = times.dropFirst().sorted()
        print(String(format: "model latency \"fintech for teenagers\": first %.1f ms, median %.1f ms, slowest %.1f ms (budget 800 ms)",
                     times[0], (rest[4] + rest[5]) / 2, rest.last!))
    }
}
