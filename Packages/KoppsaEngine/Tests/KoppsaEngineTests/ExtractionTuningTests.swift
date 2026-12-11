import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

/// Build step C2d: selection keeps the extremes and a small accent, never two near-duplicates, and the two
/// Image door options (doc 02, 4.6).
@Suite struct ExtractionTuningTests {
    static let seed: UInt64 = 42
    static let imageID = UUID(uuidString: "22222222-3333-4444-5555-666666666666")!

    static func lch(_ L: Double, _ C: Double, _ h: Double) -> OKLab { OKLCH(L: L, C: C, h: h).lab }

    static func extract(_ image: LabImage, n: Int = 5, options: ExtractionOptions = .init()) -> [Tone] {
        Extraction.select(Extraction.clusters(image, seed: seed), count: n, options: options, imageID: imageID)
    }

    static func minimumGap(_ tones: [Tone]) -> Double {
        var gap = Double.infinity
        for (i, a) in tones.enumerated() { for b in tones[(i + 1)...] { gap = min(gap, a.color.lab.distance(to: b.color.lab)) } }
        return gap
    }

    // MARK: a) fuji.jpg gives the five tones doc 07, 4 quotes

    /// The tones the engine extracts from fuji.jpg (seed 42, default options), recorded once in build step I3 and
    /// frozen: doc 07, 4 follows the app. The hand-tuned design tones (Snow, Sunrise, Reed, Fuji, Night) live on
    /// as the unit-test fixture `Fixtures.fujiDawn`; the photo holds no near white and no saturated blue.
    static let extracted: [(name: String, hex: String, coverage: Double)] = [
        ("Indigo", "#1b2147", 0.4600), ("Heather", "#5c6493", 0.3069), ("Terracotta", "#b68979", 0.1614),
        ("Ink", "#02041e", 0.0499), ("Amber", "#e6ab5f", 0.0218),
    ]

    /// CI: a hosted runner (a macOS VM with no hardware image scaler) decodes fuji.jpg's thumbnail to other pixels,
    /// so the tones frozen on a Mac cannot match there. Skipped on GitHub Actions only; always run locally.
    static let onHostedRunner = ProcessInfo.processInfo.environment["GITHUB_ACTIONS"] == "true"

    static func fujiTones() throws -> [Tone] {
        let image = try ImageDecoder.labImage(from: TestImages.fujiData())
        return extract(image)
    }

    @Test(.disabled(if: onHostedRunner, "fuji.jpg decodes differently on a hosted runner"))
    func fujiGivesTheFrozenTones() throws {
        let tones = try Self.fujiTones()
        for t in tones {
            print(String(format: "C2d fuji tone %@ L %.3f C %.3f h %.1f weight %.4f salience %.3f",
                         t.hex, t.color.L, t.color.C, t.color.h, t.weight, t.salience))
        }
        #expect(tones.map { $0.hex.lowercased() } == Self.extracted.map(\.hex))
        for (t, e) in zip(tones, Self.extracted) {
            #expect(abs(t.weight - e.coverage) <= 0.0001, "\(e.name) coverage \(t.weight)")
        }
        // The sunrise (Amber) stays the accent.
        let amber = try #require(tones.first { $0.hex.lowercased() == "#e6ab5f" })
        #expect(amber.salience >= 0.6 && amber.color.C >= 0.10 && (40...90).contains(amber.color.h))
    }

    /// What the rules give on fuji.jpg: no two tones within 0.10, the near black kept, the accent kept.
    @Test(.disabled(if: onHostedRunner, "fuji.jpg decodes differently on a hosted runner"))
    func fujiFollowsTheRules() throws {
        let tones = try Self.fujiTones()
        #expect(Self.minimumGap(tones) >= Extraction.Threshold.nearDuplicate)
        #expect(tones.contains { $0.color.L <= Extraction.Threshold.nearBlack })
        #expect(tones.contains { $0.salience >= 0.6 && $0.color.C >= 0.10 && $0.weight <= 0.10 })
    }

    // MARK: b) Synthetic images

    /// A white page with three small vivid dots (each 0.6%, compact).
    static func whitePageWithDots() -> LabImage {
        let white = lch(1.0, 0, 0)
        let dots = [lch(0.63, 0.25, 29), lch(0.55, 0.20, 264), lch(0.80, 0.20, 145)]
        return Synth.image { x, y in
            for (i, dot) in dots.enumerated() {
                let cx = 60 + 100 * i, cy = 100
                if abs(x - cx) < 10, abs(y - cy) < 10 { return dot }  // 20 x 20 = 400 px = 0.625%
            }
            return white
        }
    }

    @Test func whitePageKeepsWhiteAndTheDots() {
        let tones = Self.extract(Self.whitePageWithDots())
        print("C2d white page: " + describe(tones))
        #expect(tones.contains { $0.color.L >= 0.95 && $0.color.C < 0.02 })
        for h in [29.0, 264, 145] {
            #expect(tones.contains { $0.color.C >= 0.15 && abs(Hue.difference(from: h, to: $0.color.h)) < 15 }, "hue \(h)")
        }
    }

    @Test func nearIdenticalBluesGiveOneBlue() {
        // Two blues 0.06 apart (above the 0.03 merge, below the 0.10 near-duplicate) and a red.
        let blueA = Self.lch(0.50, 0.15, 260), blueB = Self.lch(0.56, 0.15, 260), red = Self.lch(0.60, 0.20, 25)
        #expect(blueA.distance(to: blueB) > Extraction.Threshold.duplicate)
        #expect(blueA.distance(to: blueB) < Extraction.Threshold.nearDuplicate)
        let image = Synth.image { x, _ in x < 144 ? blueA : (x < 288 ? blueB : red) }
        let tones = Self.extract(image)
        print("C2d blues and red: " + describe(tones))
        #expect(tones.count == 2)
        #expect(tones.filter { abs(Hue.difference(from: 260, to: $0.color.h)) < 10 }.count == 1)
        #expect(tones.contains { abs(Hue.difference(from: 25, to: $0.color.h)) < 10 })
    }

    /// A seeded, noisy, muted landscape gradient with a 1.5% near-white patch.
    static func gradientWithNearWhite() -> LabImage {
        var rng = SplitMix64(seed: 11)
        let width = 320, height = 200
        var pixels = [OKLab?]()
        for y in 0..<height {
            for x in 0..<width {
                if x >= 20, x < 52, y >= 20, y < 50 {  // 32 x 30 = 960 px = 1.5%
                    pixels.append(lch(0.95, 0.01, 90))
                    continue
                }
                let t = Double(y) / Double(height - 1), u = Double(x) / Double(width - 1)
                let noise = (rng.nextUnit() - 0.5) * 0.02
                pixels.append(lch(0.30 + 0.40 * t + noise, 0.04 + 0.04 * u, 200 + 60 * u))
            }
        }
        return LabImage(width: width, height: height, pixels: pixels)
    }

    @Test func nearWhiteIsKeptUnlessIgnored() {
        let image = Self.gradientWithNearWhite()
        let kept = Self.extract(image)
        print("C2d gradient: " + describe(kept))
        #expect(kept.contains { $0.color.L >= Extraction.Threshold.nearWhite })
        let ignored = Self.extract(image, options: ExtractionOptions(ignoreNearWhite: true))
        print("C2d gradient, ignore near white: " + describe(ignored))
        #expect(!ignored.contains { $0.color.L >= Extraction.Threshold.nearWhite })
        #expect(abs(ignored.map(\.weight).reduce(0, +) - 1) <= 1e-12)
    }

    @Test func smallAccentOnlyWhenIncluded() {
        // A muted image with a 0.6% vivid orange: kept by default; off, it competes on the score.
        let ground = [Self.lch(0.45, 0.03, 250), Self.lch(0.60, 0.03, 220), Self.lch(0.30, 0.02, 260),
                      Self.lch(0.75, 0.02, 200), Self.lch(0.52, 0.05, 160), Self.lch(0.38, 0.04, 300)]
        let orange = Self.lch(0.72, 0.17, 55)
        let image = Synth.image { x, y in
            if abs(x - 300) < 10, abs(y - 180) < 10 { return orange }
            return ground[(x / 54) % ground.count]
        }
        let on = Self.extract(image)
        print("C2d accent on: " + describe(on))
        #expect(on.contains { abs(Hue.difference(from: 55, to: $0.color.h)) < 10 && $0.color.C >= 0.15 })
        let off = Self.extract(image, options: ExtractionOptions(includeSmallAccents: false))
        print("C2d accent off: " + describe(off))
        let set = Extraction.clusters(image, seed: Self.seed)
        let expected = Extraction.select(set, count: 5, options: ExtractionOptions(includeSmallAccents: false),
                                         imageID: Self.imageID)
        #expect(off == expected)
    }

    // MARK: c) Options rerun only the selection

    @Test func optionsReuseTheClusters() throws {
        let image = try ImageDecoder.labImage(from: TestImages.fujiData())
        let set = Extraction.clusters(image, seed: Self.seed)
        let combos = [ExtractionOptions(), ExtractionOptions(includeSmallAccents: false),
                      ExtractionOptions(ignoreNearWhite: true), ExtractionOptions(includeSmallAccents: false, ignoreNearWhite: true)]
        for options in combos {
            let a = Extraction.select(set, count: 5, options: options, imageID: Self.imageID)
            let b = Extraction.select(set, count: 5, options: options, imageID: Self.imageID)
            #expect(a == b && !a.isEmpty)
            #expect(Self.minimumGap(a) >= Extraction.Threshold.nearDuplicate)
        }
        #expect(ExtractionOptions() == ExtractionOptions(includeSmallAccents: true, ignoreNearWhite: false))
    }

    // MARK: e) Performance (release)

    #if !DEBUG
    @Test func fujiExtractionPerformance() throws {
        let data = try TestImages.fujiData()
        _ = Extraction.select(Extraction.clusters(try ImageDecoder.labImage(from: data), seed: Self.seed), count: 5,
                              imageID: Self.imageID)  // warm up
        let clock = ContinuousClock()
        var times = [Double]()
        for _ in 0..<3 {
            let elapsed = try clock.measure {
                let image = try ImageDecoder.labImage(from: data)
                _ = Extraction.select(Extraction.clusters(image, seed: Self.seed), count: 5, imageID: Self.imageID)
            }
            times.append(Double(elapsed.components.seconds) * 1000 + Double(elapsed.components.attoseconds) / 1e15)
        }
        print("C2d fuji.jpg decode, cluster and select (ms): \(times), slowest \(times.max()!)")
        #expect(times.max()! < 120)
    }
    #endif
}
