import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaLibrary

/// Hue-only similarity (build plan H6, 0a): the weighted circular distance between the palettes' chromatic hues.
@Suite struct HueSimilarityTests {
    static func palette(_ tones: [[Double]], weights: [Double]? = nil) throws -> Palette {
        let w = weights ?? Array(repeating: 1.0 / Double(tones.count), count: tones.count)
        let file = PaletteFile(id: "kp-9000", name: "Test", tones: zip(tones, w).map { FileTone(oklch: $0, weight: $1) },
                               tags: FileTags(mood: ["calm"]), lens: [:],
                               source: FileSource(kind: .original, note: ""), curator: "test", added: "2026-12-01",
                               revision: 1)
        return try file.palette()
    }

    @Test func identicalHuesGiveZero() throws {
        let a = try Self.palette([[0.9, 0.05, 80], [0.6, 0.12, 40], [0.4, 0.10, 250]])
        let b = try Self.palette([[0.3, 0.20, 40], [0.8, 0.05, 250], [0.5, 0.09, 80]])
        #expect(LibraryCatalog.hueDistance(a, b) < 1e-9)
        #expect(LibraryCatalog.hueDistance(a, a) < 1e-9)
    }

    @Test func oppositeHuesGiveOne() throws {
        let a = try Self.palette([[0.6, 0.12, 30], [0.4, 0.10, 30]])
        let b = try Self.palette([[0.6, 0.12, 210], [0.7, 0.08, 210]])
        #expect(abs(LibraryCatalog.hueDistance(a, b) - 1) < 1e-9)
    }

    @Test func circularAndWeighted() throws {
        // 350 and 10 are 20 degrees apart, not 340.
        let a = try Self.palette([[0.6, 0.12, 350]])
        let b = try Self.palette([[0.6, 0.12, 10]])
        #expect(abs(LibraryCatalog.hueDistance(a, b) - 20.0 / 180) < 1e-9)
        // A: 0 (weight 0.75, distance 0 to B) and 90 (weight 0.25, distance 90 to B's 0). B: 0 only.
        let c = try Self.palette([[0.6, 0.12, 0], [0.6, 0.12, 90]], weights: [0.75, 0.25])
        let d = try Self.palette([[0.6, 0.12, 0]])
        // Typed and in steps: one literal expression is too slow to type-check on a hosted runner's compiler.
        let fromC: Double = 0.75 * 0 + 0.25 * 90
        let fromD: Double = 0
        let expected: Double = (fromC + fromD) / 2 / 180
        #expect(abs(LibraryCatalog.hueDistance(c, d) - expected) < 1e-9)
    }

    @Test func orderIsSymmetric() throws {
        let a = try Self.palette([[0.9, 0.05, 80], [0.6, 0.15, 20], [0.3, 0.06, 300]], weights: [0.5, 0.3, 0.2])
        let b = try Self.palette([[0.7, 0.10, 140], [0.5, 0.12, 200]], weights: [0.6, 0.4])
        #expect(abs(LibraryCatalog.hueDistance(a, b) - LibraryCatalog.hueDistance(b, a)) < 1e-12)
    }

    @Test func achromaticRules() throws {
        // Tones under C 0.04 carry no hue: only the chromatic ones count.
        let greyA = try Self.palette([[0.95, 0.01, 80], [0.5, 0.0, 0], [0.2, 0.039, 250]])
        let greyB = try Self.palette([[0.9, 0.02, 200], [0.3, 0.01, 30]])
        let chromatic = try Self.palette([[0.6, 0.12, 40], [0.9, 0.01, 200]])
        #expect(LibraryCatalog.hueDistance(greyA, greyB) == 0)
        #expect(LibraryCatalog.hueDistance(greyA, chromatic) == 1)
        #expect(LibraryCatalog.hueDistance(chromatic, greyA) == 1)
        // The near-grey tone of `chromatic` is ignored: only its 40 counts.
        let same = try Self.palette([[0.4, 0.2, 40]])
        #expect(LibraryCatalog.hueDistance(chromatic, same) < 1e-9)
    }

    @Test func catalogModes() async throws {
        let c = try FixtureLibrary.catalog()
        let source = try #require(c.palette(id: "kp-0101"))
        let hues = await c.search(.similar(id: "kp-0101", mode: .hues))
        #expect(!hues.contains { $0.id == "kp-0101" })
        #expect(hues.count == FixtureLibrary.files.count - 1)
        for h in hues {
            #expect(abs(h.detail - LibraryCatalog.hueDistance(source, c.palette(id: h.id)!)) < 1e-12)
        }
        for (a, b) in zip(hues, hues.dropFirst()) { #expect(a.detail < b.detail || (a.detail == b.detail && a.id < b.id)) }

        let mood = await c.search(.similar(id: "kp-0101", mode: .mood))
        let signature = try #require(c.entry(id: "kp-0101")).signature
        #expect(mood.count == FixtureLibrary.files.count - 1)
        for h in mood { #expect(abs(h.detail - c.entry(id: h.id)!.signature.distance(to: signature)) < 1e-12) }
        for (a, b) in zip(mood, mood.dropFirst()) { #expect(a.detail < b.detail || (a.detail == b.detail && a.id < b.id)) }

        // The default is the whole palette, as before.
        #expect(await c.search(.similar(id: "kp-0101")) == c.search(.similar(id: "kp-0101", mode: .whole)))
        #expect(await c.search(.similar(id: "kp-9999", mode: .hues)).isEmpty)
    }
}
