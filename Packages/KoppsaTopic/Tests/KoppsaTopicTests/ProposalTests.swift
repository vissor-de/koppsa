import Foundation
import Testing
import CryptoKit
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTopic

@Suite struct ProposalTests {
    static let data = InterpreterTests.data
    static let seed: UInt64 = 42

    static func make(_ text: String, lens: LensMode = .mixed, seed: UInt64 = seed) async -> ProposalSet {
        await Proposals.make(text: text, data: data, lens: lens, seed: seed, interpreter: KeywordInterpreter(useEmbedding: false))
    }

    static func describe(_ p: Proposal) -> String {
        let s = p.palette.signature
        return String(format: "%@%@ | %@ | score %.3f | L %.2f C %.3f temp %.2f spread %.2f",
                      p.label, p.standsOut ? " [stands out]" : "", p.palette.tones.map(\.hex).joined(separator: " "),
                      p.score, s.Lmean, s.Cmean, s.temperature, s.hueSpread)
    }

    /// Doc 03, 14, last row: 8 proposals, pairwise paletteDistance >= 0.05, labels unique.
    static func checkSet(_ set: ProposalSet, _ label: String) {
        #expect(set.proposals.count == 8, "\(label): \(set.proposals.count) proposals")
        let ps = set.proposals
        for i in ps.indices {
            for j in ps.indices where j > i {
                let d = Proposals.paletteDistance(ps[i].palette, ps[j].palette)
                #expect(d >= 0.05, "\(label): \(ps[i].label) and \(ps[j].label) are \(d) apart")
            }
        }
        #expect(Set(ps.map(\.label)).count == ps.count, "\(label): labels \(ps.map(\.label))")
        for p in ps { for t in p.palette.tones { #expect(t.color.isInGamut(.sRGB)) } }
    }

    @Test func calm() async {
        let set = await Self.make("calm")
        Self.checkSet(set, "calm")
        let cmeans = set.proposals.map(\.palette.signature.Cmean)
        print("calm Cmean: \(cmeans.map { String(format: "%.4f", $0) })")
        #expect(cmeans.allSatisfy { $0 <= 0.08 })
    }

    @Test func warmAndNotWarm() async {
        let warm = await Self.make("warm")
        Self.checkSet(warm, "warm")
        let t = warm.proposals.map(\.palette.signature.temperature)
        print("warm temperatures: \(t.map { String(format: "%.3f", $0) })")
        #expect(t.allSatisfy { $0 >= 0.35 })
        let notWarm = await Self.make("not warm")
        Self.checkSet(notWarm, "not warm")
        let n = notWarm.proposals.map(\.palette.signature.temperature)
        print("not warm temperatures: \(n.map { String(format: "%.3f", $0) })")
        #expect(n.allSatisfy { $0 <= -0.35 })
    }

    @Test func calmLoud() async throws {
        let set = await Self.make("calm loud")
        Self.checkSet(set, "calm loud")
        #expect(set.targets.plain.conflicts.contains { $0.axis == .chroma })
        for p in set.proposals {
            let r = try #require(p.readings.first { $0.axis == .chroma })
            #expect(r.setBy == ["calm", "loud"])
        }
    }

    @Test func autumn() async {
        let set = await Self.make("autumn")
        Self.checkSet(set, "autumn")
        let hues = set.proposals.map { Proposals.dominantHue($0.palette) }
        print("autumn dominant hues: \(hues.map { $0.map { String(format: "%.1f", $0) } ?? "none" })")
        let inside = hues.filter { h in h.map { (30...110).contains($0) } ?? false }.count
        print("autumn: \(inside) of 8 in 30–110")
        #expect(inside >= 6)
    }

    static func chromaticWeight(_ p: Palette, in range: ClosedRange<Double>) -> Double {
        p.normalisedWeights().tones.filter { $0.color.C >= 0.04 && range.contains($0.color.h) }.reduce(0) { $0 + $1.weight }
    }

    @Test func coffeeStandOut() async {
        let set = await Self.make("coffee", lens: .standOut)
        Self.checkSet(set, "coffee standOut")
        for p in set.proposals {
            let w = Self.chromaticWeight(p.palette, in: 25...95)
            #expect(w == 0, "\(p.label): chromatic weight \(w) inside 25–95, hues \(p.palette.tones.map { String(format: "%.1f/%.3f", $0.color.h, $0.color.C) })")
            #expect(p.standsOut)
        }
    }

    @Test func coffeeMixed() async {
        let set = await Self.make("coffee")
        Self.checkSet(set, "coffee mixed")
        #expect(set.proposals.filter(\.standsOut).count == 4)
    }

    @Test func swissModern() async {
        let set = await Self.make("swiss modern")
        Self.checkSet(set, "swiss modern")
        for p in set.proposals {
            let vivid = p.palette.tones.contains { $0.color.C >= 0.6 * MaxChroma.exact(L: $0.color.L, h: $0.color.h, gamut: .sRGB) }
            #expect(vivid, "\(Self.describe(p))")
        }
    }

    @Test func deterministic() async {
        for text in ["calm", "mount fuji at dawn", "coffee"] {
            let a = await Self.make(text), b = await Self.make(text)
            #expect(a == b, "\(text)")
            #expect(a.proposals.map(\.label) == b.proposals.map(\.label))
        }
    }

    @Test func mountFujiAtDawn() async {
        let set = await Self.make("mount fuji at dawn")
        Self.checkSet(set, "mount fuji at dawn")
        for p in set.proposals { print("mount fuji at dawn: " + Self.describe(p)) }
        #expect(set.targets.industry == "mountain-landscape")
        #expect(set.proposals.allSatisfy { $0.palette.source == .topic(text: "mount fuji at dawn") })
        #expect(set.proposals.allSatisfy { $0.palette.name == $0.label })
    }

    @Test func newSetAndMoreLike() async throws {
        let set = await Self.make("mount fuji at dawn")
        let next = Proposals.newSet(set, data: Self.data, seed: 43)
        Self.checkSet(next, "newSet")
        #expect(next.targets == set.targets && next.seed == 43)
        #expect(Set(next.proposals.map { $0.palette.tones.map(\.color) }).isDisjoint(with: set.proposals.map { $0.palette.tones.map(\.color) }))

        let chosen = set.proposals[2]
        let more = Proposals.moreLike(chosen, in: set, data: Self.data, seed: 44)
        Self.checkSet(more, "moreLike")
        let sig = chosen.palette.signature
        let avg = { (ps: [Proposal]) in ps.map { $0.palette.signature.distance(to: sig) }.reduce(0, +) / Double(ps.count) }
        let originalOthers = set.proposals.filter { $0 != chosen }
        print(String(format: "moreLike: mean signature distance %.4f, original set %.4f", avg(more.proposals), avg(originalOthers)))
        #expect(avg(more.proposals) < avg(originalOthers))
        #expect(more.proposals.allSatisfy { !$0.standsOut })
    }

    // MARK: - D2c: in-band picking and set-relative labels

    /// The sets from a to i (doc 03, 14).
    static func allSets() async -> [(String, ProposalSet)] {
        var out = [(String, ProposalSet)]()
        for (name, text, lens) in [("calm", "calm", LensMode.mixed), ("warm", "warm", .mixed), ("not warm", "not warm", .mixed),
                                   ("calm loud", "calm loud", .mixed), ("autumn", "autumn", .mixed),
                                   ("coffee standOut", "coffee", .standOut), ("coffee mixed", "coffee", .mixed),
                                   ("swiss modern", "swiss modern", .mixed), ("mount fuji at dawn", "mount fuji at dawn", .mixed)] {
            out.append((name, await make(text, lens: lens)))
        }
        return out
    }

    /// m) No label uses a modifier word against its set's target direction.
    @Test func labelsFollowTargetDirection() async {
        for (name, set) in await Self.allSets() {
            for p in set.proposals {
                let word = String(p.label.split(separator: " ")[0])
                let target = Proposals.target(for: p, in: set.targets)
                #expect(!Labels.isAgainstTarget(word, target: target, naming: Self.data.naming), "\(name): \(p.label)")
            }
            print("\(name) labels: \(set.proposals.map { $0.label + ($0.standsOut ? " [stands out]" : "") })")
        }
    }

    /// n) bandScale per set; 1.0 for warm, not warm, calm and autumn.
    @Test func bandScales() async {
        for (name, set) in await Self.allSets() {
            print("\(name): bandScale \(set.bandScale)")
            if ["warm", "not warm", "calm", "autumn"].contains(name) { #expect(set.bandScale == 1.0, "\(name)") }
        }
    }

    /// o) How many proposals were replaced to resolve a label clash.
    @Test func labelReplacements() async {
        for (name, set) in await Self.allSets() {
            print("\(name): \(set.replacements) replaced")
            #expect(set.replacements <= Proposals.maxReplacements)
        }
    }

    // MARK: - D2d: cross-process determinism guard

    /// SHA-256 over every proposal's hexes, label and score (rounded to 6 decimals), in order.
    static func digest(_ set: ProposalSet) -> String {
        var text = ""
        for p in set.proposals {
            text += p.palette.tones.map(\.hex).joined(separator: " ")
            text += "|" + p.label + "|" + String(format: "%.6f", p.score) + "\n"
        }
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// p) The same input gives the same proposals in every process.
    /// These digests must be updated intentionally whenever generation, scoring, picking or labels change.
    static let calmDigest = "d65db1814d2afa0e943fa3e56038964bfbe657efb03a8b00bc3bbdbe44ea79cc"
    static let fujiDigest = "9e76c1da25fde1978a4985e4e1646f874127fc027ce37e1cefb35fe920a5053c"
    static let calmMoreLikeDigest = "9637387407881afd7aff53dee5837f0fbdf235122ce6567102f14d90302316c1"

    @Test func crossProcessDeterminism() async {
        let calm = await Self.make("calm")
        let fuji = await Self.make("mount fuji at dawn")
        let more = Proposals.moreLike(calm.proposals[2], in: calm, data: Self.data, seed: 7)
        let digests = [Self.digest(calm), Self.digest(fuji), Self.digest(more)]
        print("determinism digests: \(digests)")
        #expect(digests[0] == Self.calmDigest)
        #expect(digests[1] == Self.fujiDigest)
        #expect(digests[2] == Self.calmMoreLikeDigest)
    }
}
