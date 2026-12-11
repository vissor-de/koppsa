import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

struct NamedMode: Sendable, CustomTestStringConvertible {
    let name: String
    let mode: ShuffleMode
    var testDescription: String { name }
}

@Suite struct ShufflePaletteTests {
    /// Fuji dawn with Fuji and Night locked.
    static func lockedFuji() -> Palette {
        var p = Fixtures.fujiDawn
        p.tones[3].locked = true
        p.tones[4].locked = true
        return p
    }

    static let modes: [NamedMode] = [
        .init(name: "keepMood", mode: .keepMood),
        .init(name: "keepFamily", mode: .keepFamily),
        .init(name: "free", mode: .free),
        .init(name: "topic", mode: .topic(target: Fixtures.fujiDawn.signature)),
        .init(name: "library", mode: .library(tones: Fixtures.fujiDawn.tones.map(\.color))),
    ]

    @Test(arguments: modes)
    func modeContract(_ named: NamedMode) {
        let original = Self.lockedFuji()
        let result = Shuffle.palette(original, mode: named.mode, seed: 3)
        guard case .changed(let p) = result else {
            print("Shuffle \(named.name): noCandidate")
            return
        }
        print("Shuffle \(named.name): changed \(p.tones.map(\.hex)) signatureDistance \(p.signature.distance(to: original.signature))")
        #expect(p.tones[3] == original.tones[3])
        #expect(p.tones[4] == original.tones[4])
        #expect(p.tones.map(\.id) == original.tones.map(\.id))
        #expect(p.tones.map(\.weight) == original.tones.map(\.weight))
        #expect(p.tones.map(\.name) == original.tones.map(\.name))
        #expect(p.tones.map(\.role) == original.tones.map(\.role))
        #expect(p.tones.map(\.origin) == original.tones.map(\.origin))
        #expect(p.id == original.id && p.name == original.name && p.source == original.source)
        let labs = p.tones.map { $0.color.mapped(to: .sRGB).lab }
        for i in labs.indices {
            for j in labs.indices where j > i {
                #expect(labs[i].distance(to: labs[j]) >= Threshold.distinct, "pair \(i),\(j)")
            }
        }
        for t in p.tones where !t.locked { #expect(t.color.isInGamut(.sRGB)) }
    }

    @Test(arguments: modes)
    func deterministic(_ named: NamedMode) {
        let a = Shuffle.palette(Self.lockedFuji(), mode: named.mode, seed: 3)
        let b = Shuffle.palette(Self.lockedFuji(), mode: named.mode, seed: 3)
        #expect(a == b)
    }

    @Test func libraryWithOwnColoursIsNoCandidate() {
        let mode = ShuffleMode.library(tones: Fixtures.fujiDawn.tones.map(\.color))
        #expect(Shuffle.palette(Self.lockedFuji(), mode: mode, seed: 3) == .noCandidate)
    }

    @Test func libraryWithoutTonesIsNoCandidate() {
        #expect(Shuffle.palette(Self.lockedFuji(), mode: .library(tones: []), seed: 3) == .noCandidate)
    }

    @Test func keepMoodOverManySeeds() {
        let original = Self.lockedFuji()
        var within = 0, changed = 0
        for seed in 0..<200 {
            guard case .changed(let p) = Shuffle.palette(original, mode: .keepMood, seed: UInt64(seed)) else { continue }
            changed += 1
            if p.signature.distance(to: original.signature) <= MoodSignature.keepsMoodLimit { within += 1 }
        }
        print("keepMood over 200 seeds: \(changed) changed, \(within) within signatureDistance 0.12")
        #expect(changed > 0)
    }
}
