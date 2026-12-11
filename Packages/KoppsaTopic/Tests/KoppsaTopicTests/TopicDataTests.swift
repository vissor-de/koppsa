import Foundation
import Testing
@testable import KoppsaTopic

/// Reads the data files from the repo's library/ folder.
enum RepoFiles {
    static var library: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // KoppsaTopicTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // KoppsaTopic
            .deletingLastPathComponent()  // Packages
            .deletingLastPathComponent()  // repo root
            .appendingPathComponent("library")
    }

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: library.appendingPathComponent(name))
    }

    static func topicData() throws -> TopicData {
        try TopicData(vocabulary: data("vocabulary.json"), industries: data("industries.json"), naming: data("naming.json"))
    }
}

@Suite struct TopicDataTests {
    @Test func filesLoadAndValidate() throws {
        let t = try RepoFiles.topicData()
        let issues = TopicData.validate(vocabulary: t.vocabulary, industries: t.industries, naming: t.naming)
        for i in issues { print("issue: \(i)") }
        #expect(issues.isEmpty)
        for g in VocabularyGroup.allCases {
            print("vocabulary \(g.rawValue): \(t.vocabulary.filter { $0.group == g }.count)")
        }
        print("vocabulary total: \(t.vocabulary.count), industries: \(t.industries.count)")
        for id in ["coffee", "fintech", "mountain-landscape", "energy", "real-estate", "fashion", "travel", "construction", "environment"] {
            let e = t.industries.first { $0.id == id }!
            for axis in Axis.allCases {
                if let a = e.conventionalAxes[axis] {
                    print("\(id) \(axis.rawValue): \(a.ideal) ± \(a.tolerance) (\(a.strength))")
                }
            }
        }
    }

    func entry(_ id: String) throws -> VocabularyEntry {
        try #require(try RepoFiles.topicData().vocabulary.first { $0.id == id }, "\(id)")
    }

    @Test func vocabularySpotChecks() throws {
        #expect(try entry("calm").axes[.chroma] == AxisTarget(ideal: 0.05, tolerance: 0.03, strength: 0.8))
        let luxury = try entry("luxury")
        #expect(luxury.hues == [HueArc(from: 80, to: 95, weight: 0.4)])
        let swiss = try entry("swiss-modern")
        #expect(swiss.accent)
        #expect(swiss.hues == [HueArc(from: 20, to: 35, weight: 0.9)])
        let dusk = try entry("dusk")
        let arc = try #require(dusk.hues.first)
        #expect(arc.from == 280 && arc.to == 40)
        #expect(arc.contains(300) && arc.contains(10) && !arc.contains(100))
        #expect(try entry("youthful").forms.contains("teenagers"))
        #expect(try entry("clinical").forms.contains("clinic"))
        let mountain = try entry("mountain")
        #expect(mountain.group == .place)
        #expect(mountain.axes[.temperature] == AxisTarget(ideal: -0.30, tolerance: 0.30, strength: 0.5))
        #expect(try entry("calm").opposes == ["loud", "energetic"])
    }

    @Test func industries() throws {
        let t = try RepoFiles.topicData()
        #expect(t.industries.count == 26)
        let coffee = try #require(t.industries.first { $0.id == "coffee" })
        #expect(coffee.forms == ["coffee", "coffee roaster", "coffee shop", "cafe", "espresso"])
        let fintech = try #require(t.industries.first { $0.id == "fintech" })
        #expect(fintech.conventionalHues.map { [$0.from, $0.to] } == [[250, 300]])
        let fashion = try #require(t.industries.first { $0.id == "fashion" })
        #expect(fashion.conventionalHues.isEmpty)
        let dental = try #require(t.industries.first { $0.id == "dental" })
        #expect(!dental.forms.contains("dental clinic"))
        #expect(t.industries.contains { $0.id == "mountain-landscape" })
    }

    @Test func naming() throws {
        let n = try RepoFiles.topicData().naming
        let sector = try #require(n.hueSectors.first { $0.from == 240 && $0.to == 270 })
        #expect([sector.deep, sector.vivid, sector.muted, sector.pale] == ["ink", "cobalt", "denim", "powder"])
        #expect(n.modifiers[.chroma] == ModifierWords(higher: "vivid", lower: "hushed"))
        #expect(n.hueSectors.count == 12)
        #expect(n.lightnessNames.map(\.name) == ["charcoal", "stone", "fog", "paper"])
        #expect(n.fallbackModifier == "classic")
    }

    @Test func axesScaleAndNeutralPoint() {
        #expect(Axis.chroma.scale == 0...0.25)
        #expect(Axis.temperature.scale == -1...1)
        #expect(Axis.allCases.map(\.neutralPoint) == [0.60, 0.50, 0.08, 0, 0.45, 0.30])
    }

    @Test func validationFindsProblems() throws {
        let t = try RepoFiles.topicData()
        var vocab = t.vocabulary
        vocab[1] = VocabularyEntry(
            id: vocab[0].id, group: .mood, forms: ["the", vocab[0].forms[0]],
            axes: [.chroma: AxisTarget(ideal: 0.4, tolerance: 0.03, strength: 1.2)],
            hues: [HueArc(from: -10, to: 400, weight: 0.5)], accent: false, opposes: ["nowhere"]
        )
        let issues = TopicData.validate(vocabulary: vocab, industries: t.industries, naming: t.naming)
        for i in issues { print("expected issue: \(i)") }
        let rules = Set(issues.map(\.rule))
        #expect(rules == [.duplicateID, .duplicateForm, .stopWordForm, .outsideScale, .strengthRange, .hueArcRange, .unknownOpposes])
        #expect(issues.allSatisfy { $0.file == .vocabulary })
    }
}

/// Group 16 (B24, B29): an industry may name its group and a plural title; both are optional.
@Suite struct IndustryGroupTitleTests {
    @Test func mountainLandscapeIsAPlaceCalledMountains() throws {
        let t = try RepoFiles.topicData()
        let e = try #require(t.industries.first { $0.id == "mountain-landscape" })
        #expect(e.group == .place)
        #expect(e.title == "Mountains")
        let coffee = try #require(t.industries.first { $0.id == "coffee" })
        #expect(coffee.group == nil && coffee.title == nil)
    }
}
