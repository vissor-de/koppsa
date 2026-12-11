import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Doc 02, 4.10, scaled to this step: clustering a 320 x 213 image of random colours under 60 ms (release).
/// Run with: swift test -c release --filter Performance
@Suite struct PerformanceTests {
    #if !DEBUG
    @Test func clustersOnRandomImage() {
        var rng = SplitMix64(seed: 99)
        let width = 320, height = 213
        let pixels: [OKLab?] = (0..<(width * height)).map { _ in
            OKLab(RGB(r: rng.nextUnit(), g: rng.nextUnit(), b: rng.nextUnit()).linear)
        }
        let image = LabImage(width: width, height: height, pixels: pixels)
        _ = Extraction.clusters(image, seed: 1)  // warm up
        let clock = ContinuousClock()
        var times = [Double]()
        for run in 0..<5 {
            let elapsed = clock.measure { _ = Extraction.clusters(image, seed: UInt64(run)) }
            times.append(Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15)
        }
        print("Extraction.clusters 320 x 213 random, 5 runs (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 60)
    }

    @Test func fujiDecodeAndClustering() throws {
        let data = try TestImages.fujiData()
        _ = try ImageDecoder.labImage(from: data)  // warm up
        let clock = ContinuousClock()
        var image: LabImage?
        let decode = try clock.measure { image = try ImageDecoder.labImage(from: data) }
        let cluster = clock.measure { _ = Extraction.clusters(image!, seed: 42) }
        print("fuji.jpg decode: \(ms(decode)) ms, clustering: \(ms(cluster)) ms")
        #expect(ms(cluster) < 120)
    }

    @Test func twentyFourMegapixelDecodeAndClustering() throws {
        // 6000 x 4000 PNG of seeded random blocks (built before timing).
        var rng = SplitMix64(seed: 24)
        let block = 200
        let colours = (0..<((6000 / block) * (4000 / block))).map { _ in
            (UInt8(truncatingIfNeeded: rng.next()), UInt8(truncatingIfNeeded: rng.next()), UInt8(truncatingIfNeeded: rng.next()), UInt8(255))
        }
        let data = TestImages.png(width: 6000, height: 4000) { x, y in colours[(y / block) * (6000 / block) + x / block] }
        let clock = ContinuousClock()
        var image: LabImage?
        let decode = try clock.measure { image = try ImageDecoder.labImage(from: data) }
        let cluster = clock.measure { _ = Extraction.clusters(image!, seed: 42) }
        print("24 MP: decoded to \(image!.width) x \(image!.height), decode \(ms(decode)) ms (recorded only), clustering \(ms(cluster)) ms")
        #expect(ms(cluster) < 120)
    }

    @Test func alternativesStrip() {
        let palette = Fixtures.fujiDawn
        let id = palette.tones[3].id
        _ = Alternatives.strip(for: id, in: palette)
        let clock = ContinuousClock()
        let times = (0..<5).map { _ in ms(clock.measure { _ = Alternatives.strip(for: id, in: palette) }) }
        print("Alternatives.strip (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 4)
    }

    @Test func shufflePaletteKeepMood() {
        var palette = Fixtures.fujiDawn
        palette.tones[3].locked = true
        _ = Shuffle.palette(palette, mode: .keepMood, seed: 0)
        let clock = ContinuousClock()
        let times = (0..<5).map { i in ms(clock.measure { _ = Shuffle.palette(palette, mode: .keepMood, seed: UInt64(i)) }) }
        print("Shuffle.palette keepMood (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 12)
    }

    @Test func dialsOnTwelveTones() throws {
        let tones = (0..<12).map { Tone(color: OKLCH(L: 0.1 + Double($0) * 0.07, C: 0.12, h: Double($0) * 30), weight: 1) }
        var palette = try Palette(name: "twelve", tones: tones, source: .manual)
        palette.dials = DialState(temperature: 0.6, chroma: -0.4, contrast: 0.5, fade: 0.3)
        _ = palette.displayed
        let clock = ContinuousClock()
        let times = (0..<5).map { _ in ms(clock.measure { _ = palette.displayed }) }
        print("Dials on 12 tones (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 1)
    }

    @Test func whatsMissingOnTwelveTones() throws {
        let tones = (0..<12).map { Tone(color: OKLCH(L: 0.3 + Double($0) * 0.03, C: 0.12, h: 200 + Double($0) * 6), weight: 1) }
        let palette = try Palette(name: "twelve", tones: tones, source: .manual)
        _ = WhatsMissing.suggestions(for: palette)
        let clock = ContinuousClock()
        let times = (0..<5).map { _ in ms(clock.measure { _ = WhatsMissing.suggestions(for: palette) }) }
        print("WhatsMissing on 12 tones (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 4)
    }

    func ms(_ d: Duration) -> Double {
        Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
    }

    @Test func seedProposalsUnderFourMs() {
        let seed = OKLCH(hex: "#1f40b6")!
        _ = SeedGenerator.proposals(seed: seed)  // warm up
        let clock = ContinuousClock()
        let times = (0..<5).map { _ in ms(clock.measure { _ = SeedGenerator.proposals(seed: seed) }) }
        print("SeedGenerator.proposals #1f40b6, all four, 5 runs (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 4)
    }

    @Test func harmonyPaletteUnderFourMs() {
        let settings = HarmonySettings(baseHue: 266, structure: .square)
        _ = HarmonyGenerator.palette(settings)  // warm up
        let clock = ContinuousClock()
        let times = (0..<5).map { _ in ms(clock.measure { _ = HarmonyGenerator.palette(settings) }) }
        print("HarmonyGenerator.palette square 266, 5 runs (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 4)
    }

    @Test func twelveRampsAndNeutralUnderFiveMs() {
        var rng = SplitMix64(seed: 5)
        let bases = (0..<12).map { _ in
            OKLCH(L: 0.2 + 0.7 * rng.nextUnit(), C: 0.05 + 0.15 * rng.nextUnit(), h: 360 * rng.nextUnit()).mapped(to: .sRGB)
        }
        func run() {
            for b in bases { _ = RampBuilder.palette(base: b) }
            _ = RampBuilder.neutral(hue: 50, peakChroma: 0.0115)
        }
        run()  // warm up
        let clock = ContinuousClock()
        let times = (0..<5).map { _ in ms(clock.measure { run() }) }
        print("12 palette ramps + 1 neutral, 11 steps, 5 runs (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 5)
    }

    @Test func thousandShuffleToneRecordsUnderFiftyMs() {
        let ids = Fixtures.fujiDawn.tones.map(\.id)
        let clock = ContinuousClock()
        var h = History(start: Fixtures.fujiDawn)
        var recorded = 0, skipped = 0
        let elapsed = clock.measure {
            for i in 0..<1000 {
                do {
                    try h.record(.shuffleTone(toneID: ids[i % ids.count], strength: 0.35, seed: UInt64(i)))
                    recorded += 1
                } catch {
                    skipped += 1
                }
            }
        }
        print("1,000 shuffleTone records: \(ms(elapsed)) ms (\(recorded) recorded, \(skipped) noChange)")
        #expect(ms(elapsed) < 50)
    }
    #endif
}
