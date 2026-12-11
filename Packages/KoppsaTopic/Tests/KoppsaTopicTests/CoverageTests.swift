import Foundation
import Testing
@testable import KoppsaTopic

/// Doc 03, 9.4: "more like this" always returns 8. Release only; run with: swift test -c release --filter "Performance|Coverage"
@Suite struct CoverageTests {
    #if !DEBUG
    static let specs: [(String, String, LensMode)] = [
        ("calm", "calm", .mixed), ("warm", "warm", .mixed), ("not warm", "not warm", .mixed),
        ("calm loud", "calm loud", .mixed), ("autumn", "autumn", .mixed), ("coffee standOut", "coffee", .standOut),
        ("coffee mixed", "coffee", .mixed), ("swiss modern", "swiss modern", .mixed),
        ("mount fuji at dawn", "mount fuji at dawn", .mixed),
    ]

    static func ms(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }

    /// q) Every proposal of every set from tests a to j, moreLike with seed 7.
    @Test func moreLikeAlwaysReturnsEight() async {
        let specs: [(String, String, LensMode)] = [
            ("calm", "calm", .mixed), ("warm", "warm", .mixed), ("not warm", "not warm", .mixed),
            ("calm loud", "calm loud", .mixed), ("autumn", "autumn", .mixed), ("coffee standOut", "coffee", .standOut),
            ("coffee mixed", "coffee", .mixed), ("swiss modern", "swiss modern", .mixed),
            ("mount fuji at dawn", "mount fuji at dawn", .mixed),
        ]
        let clock = ContinuousClock()
        var inBand = 0, widened = [Double: Int](), wide = 0, fill = 0, runs = 0
        var slowest = 0.0, slowestFallback = 0.0
        for (name, text, lens) in specs {
            let set = await ProposalTests.make(text, lens: lens)
            for (i, chosen) in set.proposals.enumerated() {
                var more: ProposalSet!
                let t = Self.ms(clock.measure { more = Proposals.moreLike(chosen, in: set, data: ProposalTests.data, seed: 7) })
                runs += 1
                let ps = more.proposals
                #expect(ps.count == 8, "\(name) #\(i): \(ps.count) proposals")
                for a in ps.indices {
                    #expect(Proposals.paletteDistance(ps[a].palette, chosen.palette) >= 0.05, "\(name) #\(i): \(ps[a].label) too close to the chosen one")
                    for b in ps.indices where b > a {
                        #expect(Proposals.paletteDistance(ps[a].palette, ps[b].palette) >= 0.05, "\(name) #\(i): \(ps[a].label), \(ps[b].label)")
                    }
                }
                #expect(Set(ps.map(\.label)).count == ps.count, "\(name) #\(i): labels \(ps.map(\.label))")

                let usedWide = more.pickSources.contains(.wideVariation), usedFill = more.pickSources.contains(.topicFill)
                if more.bandScale == 1.0 { inBand += 1 } else if more.bandScale > 1 { widened[more.bandScale, default: 0] += 1 }
                if usedWide { wide += 1 }
                if usedFill { fill += 1 }
                slowest = max(slowest, t)
                if usedWide || usedFill || more.batches > 3 { slowestFallback = max(slowestFallback, t) }
                if more.bandScale != 1.0 || usedWide || usedFill {
                    let sources = Dictionary(grouping: more.pickSources, by: { $0 }).mapValues(\.count)
                        .sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue) \($0.value)" }
                    print(String(format: "coverage %@ #%d %@: picks %d, bandScale %.2f, batches %d, sources [%@], %.1f ms",
                                 name, i, chosen.label, ps.count, more.bandScale, more.batches, sources.joined(separator: ", "), t))
                }
            }
        }
        let w = widened.keys.sorted().map { "\($0)×\(widened[$0]!)" }.joined(separator: ", ")
        print(String(format: "coverage: %d runs, bandScale 1.0: %d, widened: %d [%@], wide variations: %d, topic fill: %d, slowest %.1f ms, slowest fallback %.1f ms",
                     runs, inBand, widened.values.reduce(0, +), w, wide, fill, slowest, slowestFallback))
    }

    /// r) Label skips over all 72 runs; no moreLike label equals the chosen proposal's.
    @Test func moreLikeLabelSkips() async {
        var total = 0, highest = 0, highestRun = ""
        for (name, text, lens) in Self.specs {
            let set = await ProposalTests.make(text, lens: lens)
            for (i, chosen) in set.proposals.enumerated() {
                let more = Proposals.moreLike(chosen, in: set, data: ProposalTests.data, seed: 7)
                total += more.labelSkips
                if more.labelSkips > highest { highest = more.labelSkips; highestRun = "\(name) #\(i)" }
                #expect(!more.proposals.contains { $0.label == chosen.label }, "\(name) #\(i): reuses \(chosen.label)")
            }
        }
        print("label skips: total \(total), highest \(highest) (\(highestRun))")
    }

    /// Doc 03, 15: a run that needs wide variations or topic fill (calm #0) under 80 ms, slowest of 5.
    @Test func fallbackUnderEightyMs() async {
        let set = await ProposalTests.make("calm")
        let chosen = set.proposals[0]
        let clock = ContinuousClock()
        var times = [Double]()
        var more: ProposalSet!
        for _ in 0..<5 { times.append(Self.ms(clock.measure { more = Proposals.moreLike(chosen, in: set, data: ProposalTests.data, seed: 7) })) }
        print("fallback moreLike calm #0 (ms): \(times), slowest \(times.max()!), sources \(more.pickSources.map(\.rawValue))")
        #expect(more.pickSources.contains(.wideVariation) || more.pickSources.contains(.topicFill))
        #expect(times.max()! < 80)
    }
    #endif
}
