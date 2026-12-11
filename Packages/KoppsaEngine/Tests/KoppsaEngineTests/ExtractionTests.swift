import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Synthetic images built from hex colours.
enum Synth {
    static func lab(_ hex: String) -> OKLab { OKLab(RGB(hex: hex)!.linear) }

    static func image(width: Int = 320, height: Int = 200, _ colour: (Int, Int) -> OKLab?) -> LabImage {
        var pixels = [OKLab?]()
        pixels.reserveCapacity(width * height)
        for y in 0..<height { for x in 0..<width { pixels.append(colour(x, y)) } }
        return LabImage(width: width, height: height, pixels: pixels)
    }

    static let beige = lab("#E9E4DA")
    static let red = lab("#C0392B")

    /// 98% beige, 2% red as one compact block (1,280 px = 40 x 32).
    static func compactRed() -> LabImage {
        image { x, y in (x >= 140 && x < 180 && y >= 84 && y < 116) ? red : beige }
    }

    /// 98% beige, 2% red as single pixels at seeded positions.
    static func scatteredRed(seed: UInt64 = 5) -> LabImage {
        let width = 320, height = 200, count = width * height * 2 / 100
        var rng = SplitMix64(seed: seed)
        var chosen = Set<Int>()
        while chosen.count < count { chosen.insert(Int(rng.next() % UInt64(width * height))) }
        return image { x, y in chosen.contains(y * width + x) ? red : beige }
    }

    static let quadrantHex = ["#E9E4DA", "#1F3A5F", "#B4532A", "#6B8F71"]

    static func quadrants(width: Int = 320, height: Int = 200) -> LabImage {
        let colours = quadrantHex.map(lab)
        return image(width: width, height: height) { x, y in
            colours[(y < height / 2 ? 0 : 2) + (x < width / 2 ? 0 : 1)]
        }
    }

    /// Horizontal gradient from black to white, gamma-encoded grey x / (width - 1).
    static func gradient() -> LabImage {
        image { x, _ in
            let v = Double(x) / 319
            return OKLab(RGB(r: v, g: v, b: v).linear)
        }
    }
}

func describe(_ tones: [Tone]) -> String {
    tones.map { String(format: "%@ w %.4f s %.3f", $0.hex, $0.weight, $0.salience) }.joined(separator: " | ")
}

@Suite struct ExtractionTests {
    static let seed: UInt64 = 42
    static let imageID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    static func extract(_ image: LabImage, n: Int = 5) -> [Tone] {
        Extraction.select(Extraction.clusters(image, seed: seed), count: n, imageID: imageID)
    }

    // MARK: Doc 02, 4.9

    @Test func compactRedAccentIsPresentAndSalient() throws {
        let tones = Self.extract(Synth.compactRed())
        print("4.9 compact red: \(describe(tones))")
        let red = try #require(tones.first { $0.hex == "#C0392B" })
        #expect(tones.contains { $0.hex == "#E9E4DA" })
        #expect(red.salience >= 0.6)
    }

    @Test func scatteredRedRuns() {
        let tones = Self.extract(Synth.scatteredRed())
        let present = tones.contains { $0.hex == "#C0392B" }
        print("4.9 scattered red: \(describe(tones)); red present: \(present)")
        #expect(!tones.isEmpty)
    }

    @Test func fourQuadrantsGiveFourEqualTones() {
        let tones = Self.extract(Synth.quadrants())
        print("4.9 quadrants: \(describe(tones))")
        #expect(tones.count == 4)
        for t in tones { #expect(abs(t.weight - 0.25) <= 0.01) }
        #expect(Set(tones.map(\.hex)) == Set(Synth.quadrantHex))
    }

    @Test func gradientGivesFiveSpacedTones() {
        let tones = Self.extract(Synth.gradient())
        print("4.9 gradient: \(describe(tones))")
        #expect(tones.count == 5)
        let L = tones.map(\.color.L).sorted()
        for i in 1..<L.count {
            #expect(L[i] > L[i - 1])
            #expect(L[i] - L[i - 1] >= 0.06, "gap \(L[i] - L[i - 1])")
        }
    }

    @Test func sameSeedIsBitIdentical() {
        let image = Synth.scatteredRed()
        let a = Extraction.clusters(image, seed: Self.seed)
        let b = Extraction.clusters(image, seed: Self.seed)
        #expect(a == b)
        #expect(Extraction.select(a, count: 5, imageID: Self.imageID) == Extraction.select(b, count: 5, imageID: Self.imageID))
        print("4.9 same seed: \(describe(Extraction.select(a, count: 5, imageID: Self.imageID)))")
    }

    // MARK: Live count (4.7)

    @Test func liveCountKeepsIDs() {
        let set = Extraction.clusters(Synth.quadrants(), seed: Self.seed)
        let four = Extraction.select(set, count: 4, imageID: Self.imageID)
        let two = Extraction.select(set, count: 2, imageID: Self.imageID)
        let fourAgain = Extraction.select(set, count: 4, imageID: Self.imageID)
        #expect(four.count == 4 && two.count == 2)
        #expect(Set(two.map(\.id)).isSubset(of: Set(four.map(\.id))))
        #expect(four == fourAgain)
        for t in two {
            let match = four.first(where: { $0.id == t.id })
            #expect(match?.color == t.color)
        }
    }

    @Test func lockedClustersStayPicked() {
        let set = Extraction.clusters(Synth.quadrants(), seed: Self.seed)
        let last = set.clusters.count - 1
        let one = Extraction.select(set, count: 1, locked: [last], imageID: Self.imageID)
        #expect(one.count == 1)
        #expect(one.first?.id == Extraction.toneID(seed: Self.seed, clusterIndex: last))
        #expect(one.first?.locked == true)

        let two = Extraction.select(set, count: 1, locked: [1, last], imageID: Self.imageID)
        #expect(two.count == 2)
        #expect(Set(two.map(\.id)) == [Extraction.toneID(seed: Self.seed, clusterIndex: 1), Extraction.toneID(seed: Self.seed, clusterIndex: last)])
        #expect(two.allSatisfy { $0.locked })
    }

    @Test func toneIDIsDeterministic() {
        #expect(Extraction.toneID(seed: 9, clusterIndex: 2) == Extraction.toneID(seed: 9, clusterIndex: 2))
        #expect(Extraction.toneID(seed: 9, clusterIndex: 2) != Extraction.toneID(seed: 9, clusterIndex: 3))
        #expect(Extraction.toneID(seed: 9, clusterIndex: 2) != Extraction.toneID(seed: 10, clusterIndex: 2))
    }

    // MARK: Transparency

    @Test func transparentPixelsAreIgnored() {
        let opaqueHalf = Synth.quadrants(width: 160, height: 200)
        let half = Synth.image { x, y in x < 160 ? opaqueHalf.pixels[y * 160 + x] : nil }
        let a = Self.extract(half)
        let b = Self.extract(opaqueHalf)
        print("transparency: \(describe(a))")
        // H9b: positions are in 0...1 of each image, and the transparent one is twice as wide: x halves.
        func position(_ t: Tone) -> ImagePosition? { if case let .image(_, p) = t.origin { p } else { nil } }
        func unplaced(_ t: Tone) -> Tone { var t = t; t.origin = .image(imageID: Self.imageID); return t }
        #expect(a.map(unplaced) == b.map(unplaced))
        for (ta, tb) in zip(a, b) {
            let pa = position(ta), pb = position(tb)
            #expect(pa != nil && pb != nil && abs(pa!.x * 2 - pb!.x) < 1e-12 && pa!.y == pb!.y)
        }
    }

    // MARK: Weights

    @Test(arguments: [2, 3, 5, 8, 12])
    func weightsSumToOne(_ n: Int) {
        for image in [Synth.compactRed(), Synth.scatteredRed(), Synth.quadrants(), Synth.gradient()] {
            let tones = Self.extract(image, n: n)
            #expect(abs(tones.map(\.weight).reduce(0, +) - 1) <= 1e-12)
            #expect(zip(tones, tones.dropFirst()).allSatisfy { $0.weight >= $1.weight })
        }
    }
}
