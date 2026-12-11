import Foundation
import Testing
@testable import KoppsaTopic

/// Doc 03, 15: parse under 20 ms on the macOS 14/15 path. Run with: swift test -c release --filter Performance
@Suite struct PerformanceTests {
    #if !DEBUG
    func averageMs(embedding: Bool) async -> Double {
        let data = try! RepoFiles.topicData()
        let interpreter = KeywordInterpreter(useEmbedding: embedding)
        let text = "specialty coffee roaster, calm, autumn"
        _ = await interpreter.interpret(text, data: data)  // warm up (loads NaturalLanguage resources)
        let clock = ContinuousClock()
        let start = clock.now
        for _ in 0..<100 { _ = await interpreter.interpret(text, data: data) }
        let d = clock.now - start
        return (Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15) / 100
    }

    @Test func keywordParseUnderTwentyMs() async {
        let plain = await averageMs(embedding: false)
        let embedded = await averageMs(embedding: true)
        print("parse average over 100 (ms): keyword \(plain), with embedding \(embedded)")
        #expect(plain < 20)
    }
    #endif
}

@Suite struct ProposalPerformanceTests {
    #if !DEBUG
    static func ms(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }

    @Test func proposalsUnderSixtyMs() async {
        let data = try! RepoFiles.topicData()
        let text = "specialty coffee roaster, calm, autumn"
        let interpreter = KeywordInterpreter(useEmbedding: false)
        _ = await Proposals.make(text: text, data: data, seed: 1, interpreter: interpreter)  // warm up
        let clock = ContinuousClock()
        var make = [Double](), more = [Double]()
        for run in 0..<5 {
            var set: ProposalSet?
            let start = clock.now
            set = await Proposals.make(text: text, data: data, seed: UInt64(run), interpreter: interpreter)
            make.append(Self.ms(clock.now - start))
            let p = set!.proposals[0]
            more.append(Self.ms(clock.measure { _ = Proposals.moreLike(p, in: set!, data: data, seed: 7) }))
        }
        print("Performance make mixed (ms): \(make), slowest \(make.max()!); moreLike (ms): \(more), slowest \(more.max()!)")
        #expect(make.max()! < 60)
        #expect(more.max()! < 60)
    }
    #endif
}

/// Doc 08, 7.3: with a model that never answers, the 3 s race falls back quickly. Release only, run serially.
@Suite struct TimeoutPerformanceTests {
    #if !DEBUG
    @Test func slowModelFallsBackUnderOneSecond() async {
        let data = try! RepoFiles.topicData()
        let text = "zen garden"
        let clock = ContinuousClock()
        var result: ParseResult!
        let elapsed = await clock.measure {
            result = await FoundationModelsTests.hybrid(FoundationModelsTests.SlowResolver(), timeout: 0.2).interpret(text, data: data)
        }
        print("Performance timeout fallback: \(elapsed)")
        #expect(result == (await KeywordInterpreter().interpret(text, data: data)))
        #expect(elapsed < .seconds(1))
    }
    #endif
}
