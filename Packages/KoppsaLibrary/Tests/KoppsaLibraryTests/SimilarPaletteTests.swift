import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaLibrary

/// Find similar in library for a palette that is not in the library (build plan H16, step 0): the H6 modes, whole,
/// mood and hues, over every library palette, closest first.
@Suite struct SimilarPaletteTests {
    /// An open palette: not a library palette, near Rust ember (kp-0103).
    static func outside() throws -> Palette {
        try HueSimilarityTests.palette([[0.93, 0.02, 72], [0.56, 0.13, 43], [0.69, 0.12, 61], [0.23, 0.03, 41]])
    }

    @Test func resultsAreOrderedByTheModesDistance() throws {
        let c = try FixtureLibrary.catalog()
        let p = try Self.outside()
        for mode in SimilarityMode.allCases {
            let hits = c.similar(to: p, mode: mode)
            #expect(hits.count == FixtureLibrary.files.count, "\(mode): every library palette, none left out")
            for h in hits {
                let other = try #require(c.palette(id: h.id))
                let expected: Double = switch mode {
                case .whole: Proposals.paletteDistance(p, other)
                case .mood: other.signature.distance(to: p.signature)
                case .hues: LibraryCatalog.hueDistance(p, other)
                }
                #expect(abs(h.detail - expected) < 1e-9, "\(mode) \(h.id)")
            }
            for (a, b) in zip(hits, hits.dropFirst()) {
                #expect(a.detail < b.detail || (a.detail == b.detail && a.id < b.id), "\(mode)")
            }
            #expect(hits.map(\.rank) == (1...hits.count).map(Double.init))
        }
        #expect(c.similar(to: p, mode: .whole).first?.id == "kp-0103")
        #expect(c.similar(to: p, mode: .whole, limit: 3).count == 3)
    }

    @Test func aPaletteIdenticalToALibraryPaletteFindsItFirst() throws {
        let c = try FixtureLibrary.catalog()
        for id in ["kp-0102", "kp-0105", "kp-0106"] {
            let same = try #require(c.palette(id: id))
            for mode in SimilarityMode.allCases {
                let first = try #require(c.similar(to: same, mode: mode).first)
                #expect(first.detail < 1e-9, "\(id) \(mode)")
                if mode != .hues { #expect(first.id == id, "\(id) \(mode)") }
            }
        }
    }
}
