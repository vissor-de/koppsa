import Foundation
import Testing
import KoppsaEngine
@testable import KoppsaTopic

/// Proposals.fit (doc 03, 11): how well a proposal sits inside the topic's ranges, weighted by axis strength.
@Suite struct FitTests {
    static let palette = Fixtures.fujiDawn
    static let values = Proposals.axisValues(of: palette)

    static func proposal() -> Proposal {
        Proposal(palette: palette, label: "fuji", standsOut: false, score: 0, collection: nil, readings: [])
    }

    static func target(_ axes: [Axis: AxisTarget]) -> MoodTarget {
        MoodTarget(axes: axes, preferredHues: [], excludedHues: [], wantsAccent: false, sourceWords: [], conflicts: [])
    }

    /// A target on `axis` whose range sits `outside` tolerances beyond the palette's value.
    static func axisTarget(_ axis: Axis, outside: Double, tolerance: Double = 0.05, strength: Double = 1) -> AxisTarget {
        AxisTarget(ideal: values[axis]! + tolerance * (1 + outside), tolerance: tolerance, strength: strength)
    }

    @Test func insideEveryRangeGives100() {
        var axes = [Axis: AxisTarget]()
        for axis in Axis.allCases { axes[axis] = AxisTarget(ideal: Self.values[axis]!, tolerance: 0.05, strength: 0.7) }
        #expect(Proposals.fit(Self.proposal(), target: Self.target(axes)) == 100)
        #expect(Proposals.fit(Self.proposal(), target: Self.target([:])) == 100)
    }

    @Test func farOutsideGivesALowScore() {
        var axes = [Axis: AxisTarget]()
        for axis in [Axis.key, .chroma, .temperature] { axes[axis] = Self.axisTarget(axis, outside: 3) }
        #expect(Proposals.fit(Self.proposal(), target: Self.target(axes)) == 0)
    }

    @Test func scoreFallsAsTheProposalMovesOutside() {
        let scores = [0, 0.25, 0.5, 0.75, 1].map { outside in
            Proposals.fit(Self.proposal(), target: Self.target([.key: Self.axisTarget(.key, outside: outside)]))
        }
        #expect(scores == [100, 75, 50, 25, 0])
    }

    @Test func weightsFollowAxisStrength() {
        let inside = AxisTarget(ideal: Self.values[.chroma]!, tolerance: 0.05, strength: 0.25)
        let outside = Self.axisTarget(.key, outside: 2, strength: 0.75)
        #expect(Proposals.fit(Self.proposal(), target: Self.target([.chroma: inside, .key: outside])) == 25)
        let swapped = Self.target([.chroma: AxisTarget(ideal: inside.ideal, tolerance: 0.05, strength: 0.75),
                                   .key: Self.axisTarget(.key, outside: 2, strength: 0.25)])
        #expect(Proposals.fit(Self.proposal(), target: swapped) == 75)
    }

    /// Same result as the proposal's own readings (the H4 formula).
    @Test func matchesTheReadingsOfItsOwnTarget() async {
        let set = await ProposalTests.make("calm autumn")
        for p in set.proposals {
            let target = p.standsOut ? (set.targets.standOut ?? set.targets.plain) : (set.targets.fitIn ?? set.targets.plain)
            var total = 0.0, got = 0.0
            for r in p.readings {
                let d = max(0, abs(r.value - r.target.ideal) - r.target.tolerance) / max(r.target.tolerance, 1e-9)
                total += r.target.strength
                got += r.target.strength * max(0, 1 - d)
            }
            let expected = total > 0 ? Int((100 * got / total).rounded()) : 100
            #expect(Proposals.fit(p, target: target) == expected)
        }
    }
}
