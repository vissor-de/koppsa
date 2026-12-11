import Foundation
import Testing
@testable import KoppsaTopic

@Suite struct TargetTests {
    static let data = InterpreterTests.data

    static func targets(_ text: String, lens: LensMode = .mixed) async -> TopicTargets {
        let parse = await KeywordInterpreter(useEmbedding: false).interpret(text, data: data)
        return TargetBuilder.build(parse, data: data, lens: lens)
    }

    static func describe(_ t: MoodTarget) -> String {
        let axes = Axis.allCases.compactMap { a in
            t.axes[a].map { String(format: "%@ %.4f ± %.4f (%.3f)", a.rawValue, $0.ideal, $0.tolerance, $0.strength) }
        }
        let pref = t.preferredHues.map { String(format: "%.0f–%.0f (%.2f)", $0.from, $0.to, $0.weight) }
        let excl = t.excludedHues.map { String(format: "%.0f–%.0f (%.2f)", $0.from, $0.to, $0.weight) }
        return "axes [\(axes.joined(separator: ", "))] preferred [\(pref.joined(separator: ", "))] excluded [\(excl.joined(separator: ", "))] accent \(t.wantsAccent)"
    }

    static func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) <= 1e-9 } ?? false }

    @Test func calm() async {
        let t = await Self.targets("calm")
        #expect(t.industry == nil && t.fitIn == nil && t.standOut == nil)
        #expect(Self.near(t.plain.axes[.chroma]?.ideal, 0.05))
    }

    @Test func warmAndNotWarm() async {
        #expect(Self.near(await Self.targets("warm").plain.axes[.temperature]?.ideal, 0.60))
        let not = await Self.targets("not warm").plain
        #expect(Self.near(not.axes[.temperature]?.ideal, -0.60))
        #expect(not.axes[.temperature]?.tolerance == 0.25)
    }

    @Test func calmLoudConflict() async throws {
        let t = await Self.targets("calm loud").plain
        let c = try #require(t.conflicts.first { $0.axis == .chroma })
        let chroma = try #require(t.axes[.chroma])
        print("calm loud: conflicts \(t.conflicts.map { "\($0.axis.rawValue): lower \($0.lower) upper \($0.upper) leaning \($0.leaning)" })")
        print("calm loud: " + Self.describe(t))
        #expect(c.lower == ["calm"] && c.upper == ["loud"])
        // Doc 03, 7: ideal = (0.8·0.05 + 0.9·0.17) / 1.7, tolerance = max, strength = 0.9 · 0.8.
        #expect(Self.near(chroma.ideal, (0.8 * 0.05 + 0.9 * 0.17) / 1.7))
        #expect(chroma.tolerance == 0.04 && Self.near(chroma.strength, 0.72))
    }

    @Test func nordicDentalClinic() async throws {
        let t = await Self.targets("nordic dental clinic", lens: .fitIn)
        #expect(t.industry == "dental" && t.lens == .fitIn && t.standOut == nil)
        let fit = try #require(t.fitIn)
        print("nordic dental clinic fitIn: " + Self.describe(fit))
        #expect((fit.axes[.key]?.ideal ?? 0) >= 0.80)
    }

    @Test func swissModern() async {
        let t = await Self.targets("swiss modern").plain
        #expect(t.wantsAccent)
        #expect(t.preferredHues.contains { $0.from == 20 && $0.to == 35 })
    }

    @Test func coffeeStandOut() async throws {
        let t = await Self.targets("coffee", lens: .standOut)
        let s = try #require(t.standOut)
        print("coffee standOut: " + Self.describe(s))
        #expect(t.fitIn == nil)
        #expect(s.excludedHues.contains { $0.from == 25 && $0.to == 95 })
        #expect(!s.preferredHues.contains { arc in stride(from: 25.0, through: 95, by: 1).contains { arc.contains($0) } })
        #expect(s.axes.isEmpty)  // the industry's axes are not added
    }

    @Test func coffeeMixed() async {
        let t = await Self.targets("coffee")
        #expect(t.industry == "coffee" && t.lens == .mixed)
        #expect(t.fitIn != nil && t.standOut != nil)
        #expect(t.fitIn?.preferredHues.contains { $0.from == 40 && $0.to == 80 } == true)
    }

    @Test func modifierStrengths() async throws {
        let very = try #require(await Self.targets("very calm").plain.axes[.chroma])
        #expect(Self.near(very.tolerance, 0.021) && Self.near(very.strength, 1.0))
        let slightly = try #require(await Self.targets("slightly calm").plain.axes[.chroma])
        #expect(Self.near(slightly.strength, 0.4) && Self.near(slightly.tolerance, 0.03))
    }

    @Test func mountFujiAtDawn() async throws {
        let t = await Self.targets("mount fuji at dawn")
        #expect(t.industry == "mountain-landscape")
        let fit = try #require(t.fitIn), out = try #require(t.standOut)
        print("mount fuji at dawn fitIn: " + Self.describe(fit) + " conflicts \(fit.conflicts.map { "\($0.axis.rawValue) leaning \($0.leaning)" })")
        print("mount fuji at dawn standOut: " + Self.describe(out))
        print("mount fuji at dawn plain: " + Self.describe(t.plain))
    }

    @Test func minimalBrand() async {
        let t = await Self.targets("minimal brand").plain
        #expect(Self.near(t.axes[.chroma]?.ideal, 0.04))
        #expect(t.wantsAccent)
        #expect(await !Self.targets("minimal").plain.wantsAccent)
    }

    @Test func deterministicAndCodable() async throws {
        for text in ["mount fuji at dawn", "calm loud coffee", "not warm nordic dental clinic, very bold"] {
            let a = await Self.targets(text), b = await Self.targets(text)
            #expect(a == b)
            let back = try JSONDecoder().decode(TopicTargets.self, from: JSONEncoder().encode(a))
            #expect(back == a)
        }
    }

    @Test func hueMergingAndExclusion() {
        let merged = TargetBuilder.mergeArcs([HueArc(from: 20, to: 60, weight: 0.6), HueArc(from: 50, to: 80, weight: 0.6),
                                              HueArc(from: 350, to: 10, weight: 0.3)])
        #expect(merged == [HueArc(from: 20, to: 80, weight: 1), HueArc(from: 350, to: 10, weight: 0.3)])
        let cut = TargetBuilder.subtract([HueArc(from: 10, to: 100, weight: 0.5)], excluded: [HueArc(from: 40, to: 60, weight: 1)])
        #expect(cut == [HueArc(from: 10, to: 40, weight: 0.5), HueArc(from: 60, to: 100, weight: 0.5)])
        let wrapCut = TargetBuilder.subtract([HueArc(from: 300, to: 60, weight: 0.5)], excluded: [HueArc(from: 350, to: 20, weight: 1)])
        #expect(wrapCut == [HueArc(from: 20, to: 60, weight: 0.5), HueArc(from: 300, to: 350, weight: 0.5)])
    }
}
