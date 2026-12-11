import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTopic

/// Crash sweep: naming.json without modifier words, and empty colour lists, do not trap.
struct TopicCrashSweepTests {
    static let target = MoodTarget(axes: [:], preferredHues: [], excludedHues: [], wantsAccent: false, sourceWords: [],
                                   conflicts: [])

    @Test func labelsWithNoModifierWords() throws {
        var naming = try RepoFiles.topicData().naming
        naming.modifiers = [:]
        let p = Fixtures.fujiDawn
        let items: [Labels.Item] = [(p, Proposals.axisValues(of: p), Self.target, 0),
                                    (p, Proposals.axisValues(of: p), Self.target, 0)]
        let out = Labels.labels(items, naming: naming)
        #expect(out.labels.count == 2)
        _ = Labels.moreLikeLabel(p, values: Proposals.axisValues(of: p), reference: Proposals.axisValues(of: p),
                                 original: Self.target, naming: naming, used: [])
    }

    @Test func distanceOfEmptyListsIsZero() {
        let one = [OKLab(L: 0.5, a: 0, b: 0)]
        #expect(Proposals.paletteDistance(labs: [], []) == 0)
        #expect(Proposals.paletteDistance(labs: one, []) == 0)
        #expect(Proposals.paletteDistance(labs: one, one) == 0)
    }
}
