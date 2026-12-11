import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
import KoppsaTopic
@testable import KoppsaLibrary

/// Doc 04, 4.2 and 9: tag suggestions, coverage and calibration.
@Suite struct ReportTests {
    static let data = ValidationTests.data

    static func palette(_ tones: [[Double]], weights: [Double]? = nil) throws -> Palette {
        var file = FixtureLibrary.file("kp-0901", "Probe", tones, mood: [])
        if let weights { file.tones = zip(tones, weights).map { FileTone(oklch: $0, weight: $1) } }
        return try file.palette()
    }

    // MARK: - a) Tag suggestions

    @Test func warmLowChroma() throws {
        // Warm, low chroma, light key and moderate contrast: calm by the numbers, warm by temperature.
        let p = try Self.palette([[0.95, 0.04, 100], [0.86, 0.05, 15], [0.78, 0.06, 95], [0.66, 0.05, 20], [0.52, 0.04, 100]])
        let s = TagSuggestions.suggest(for: p, data: Self.data)
        let words = s.filter { $0.facet != .industry }
        let moods = words.filter { $0.facet == .mood }.map(\.id)
        for id in ["calm", "warm"] {
            let score = Proposals.score(p, target: LibraryValidator.singleWordTarget(id, data: Self.data), library: false)
            print("warm low-chroma fixture: \(id) scores \(score)")
        }
        print("warm low-chroma fixture axes: \(Proposals.axisValues(of: p).sorted { $0.key.rawValue < $1.key.rawValue }.map { "\($0.key.rawValue) \($0.value)" })")
        print("warm low-chroma fixture: \(s.map { "\($0.facet.rawValue)/\($0.id) \($0.score)\($0.lens.map { " " + $0.rawValue } ?? "")" })")
        #expect(moods.contains("warm"))
        #expect(moods.contains("calm"))
        #expect(words.count <= 8)
        let order = words.map { Facet.allCases.firstIndex(of: $0.facet)! }
        #expect(order == order.sorted())
        for f in Facet.allCases {
            let scores = words.filter { $0.facet == f }.map(\.score)
            #expect(scores == scores.sorted(by: >))
        }
        #expect(words.allSatisfy { w in let t = LibraryValidator.singleWordTarget(w.id, data: Self.data); return w.lens == nil && (w.weak || (TagSuggestions.axesFit(Proposals.axisValues(of: p), t.axes) && TagSuggestions.breach(p, t.excludedHues) == 0)) })
    }

    @Test func industrySuggestions() throws {
        // 40 % of the chromatic weight inside coffee's 40°–80°: fit.
        let fit = try Self.palette([[0.92, 0.06, 60], [0.70, 0.08, 150], [0.45, 0.07, 160], [0.25, 0.02, 60]],
                                   weights: [0.40, 0.30, 0.30, 0.0])
        let coverage = TagSuggestions.coverage(fit, arcs: Self.data.industries.first { $0.id == "coffee" }!.conventionalHues)
        #expect(abs(coverage - 0.40) < 1e-3, "coverage \(coverage)")
        let fitSuggestions = TagSuggestions.suggest(for: fit, data: Self.data)
        #expect(fitSuggestions.contains { $0.id == "coffee" && $0.lens == .fit })

        // Zero coverage of coffee's hues, every coffee axis within ideal ± tolerance: stand-out.
        let out = try Self.palette([[0.72, 0.06, 120], [0.58, 0.08, 125], [0.46, 0.08, 118], [0.36, 0.07, 122]])
        let values = Proposals.axisValues(of: out)
        let coffee = Self.data.industries.first { $0.id == "coffee" }!
        print("stand-out fixture: coverage \(TagSuggestions.coverage(out, arcs: coffee.conventionalHues)), "
              + "axes \(coffee.conventionalAxes.keys.sorted { $0.rawValue < $1.rawValue }.map { "\($0.rawValue) \(values[$0]!)" })")
        let outSuggestions = TagSuggestions.suggest(for: out, data: Self.data)
        #expect(outSuggestions.contains { $0.id == "coffee" && $0.lens == .standOut })
        // Industries come after the words, best coverage first.
        let industries = outSuggestions.drop { $0.facet != .industry }
        #expect(industries.allSatisfy { $0.facet == .industry })
        #expect(industries.map(\.score) == industries.map(\.score).sorted(by: >))
    }

    /// a2) No mood fits: exactly 2 mood suggestions, both weak; one weak non-mood word when none fits.
    @Test(arguments: [
        // One non-mood word (tropical) fits, no mood does.
        [[0.55, 0.20, 10], [0.50, 0.18, 130], [0.45, 0.17, 250], [0.60, 0.15, 300]],
        // Nothing fits at all.
        [[0.60, 0.22, 20], [0.55, 0.20, 140], [0.50, 0.20, 260], [0.65, 0.18, 320], [0.45, 0.20, 200]],
    ])
    func topUp(_ tones: [[Double]]) throws {
        let p = try Self.palette(tones)
        let values = Proposals.axisValues(of: p)
        let fitting = Self.data.vocabulary.filter { v in
            TagSuggestions.axesFit(values, LibraryValidator.singleWordTarget(v.id, data: Self.data).axes)
        }.map(\.id)
        print("top-up fixture: fitting words \(fitting)")
        let s = TagSuggestions.suggest(for: p, data: Self.data)
        print("top-up fixture: \(s.map { "\($0.facet.rawValue)/\($0.id) \($0.score)\($0.weak ? " weak" : "")" })")
        #expect(!fitting.contains { id in Self.data.vocabulary.first { $0.id == id }!.group == .mood })
        let moods = s.filter { $0.facet == .mood }
        #expect(moods.count == 2 && moods.allSatisfy(\.weak))
        let others = s.filter { $0.facet != .mood && $0.facet != .industry }
        if fitting.isEmpty {
            #expect(others.count == 1 && others.allSatisfy(\.weak))
        } else {
            #expect(others.allSatisfy { !$0.weak })
        }
        // The weak moods are the best-ranked moods by score.
        let best = Self.data.vocabulary.filter { $0.group == .mood }.map { v in
            (v.id, Proposals.score(p, target: LibraryValidator.singleWordTarget(v.id, data: Self.data), library: false))
        }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
        #expect(moods.map(\.id) == best.prefix(2).map(\.0))
        #expect(s.filter { $0.facet == .industry }.allSatisfy { !$0.weak })
    }

    /// a3) At most 3 industries; 40 % coverage with a conventional axis far outside tolerance is not suggested.
    @Test func industryLimits() throws {
        // Coffee hues (40°–80°) on 40 % of the chromatic weight, but chroma far above coffee's 0.07 ± 0.03.
        let loud = try Self.palette([[0.70, 0.17, 60], [0.55, 0.20, 150], [0.45, 0.18, 160], [0.35, 0.15, 170]],
                                    weights: [0.40, 0.20, 0.20, 0.20])
        let coffee = Self.data.industries.first { $0.id == "coffee" }!
        #expect(abs(TagSuggestions.coverage(loud, arcs: coffee.conventionalHues) - 0.40) < 1e-9)
        #expect(!TagSuggestions.axesFit(Proposals.axisValues(of: loud), coffee.conventionalAxes))
        #expect(!TagSuggestions.suggest(for: loud, data: Self.data).contains { $0.id == "coffee" })

        // Over many palettes, never more than 3 industries, fit ones before stand-out ones.
        for file in SyntheticLibrary.files(count: 200, seed: 21) {
            let industries = TagSuggestions.suggest(for: try file.palette(), data: Self.data).filter { $0.facet == .industry }
            #expect(industries.count <= 3)
            let lenses = industries.map { $0.lens == .fit ? 0 : 1 }
            #expect(lenses == lenses.sorted())
        }
    }

    // MARK: - d) Calibration

    static func entry(_ n: Int, _ tones: [[Double]], mood: [String], season: [String] = [], added: String = "2026-12-01") throws -> LibraryEntry {
        try LibraryEntry(file: FixtureLibrary.file(String(format: "kp-%04d", n), "Probe \(n)", tones, mood: mood, season: season,
                                                   added: added), naming: Self.data.naming)
    }

    @Test func calibration() throws {
        // Five palettes tagged "calm" with high chroma (Cmean about 0.15): calm's chroma ideal 0.05 is far below.
        var entries = [LibraryEntry]()
        for i in 0..<5 {
            let c = 0.13 + 0.01 * Double(i)
            entries.append(try Self.entry(i + 1, [[0.90, c, 30 + 10 * Double(i)], [0.70, c, 40], [0.50, c, 50], [0.30, c, 60]],
                                          mood: ["calm", "warm"]))
        }
        // Four palettes tagged "winter": not calibrated.
        for i in 0..<4 {
            entries.append(try Self.entry(10 + i, [[0.95, 0.02, 230], [0.60, 0.05, 240], [0.30, 0.03, 250]], mood: ["cool", "quiet"],
                                          season: ["winter"]))
        }
        let report = try LibraryReport.make(entries: entries, data: Self.data)
        print(report.lines.filter { $0.contains("Calibration") || $0.hasPrefix("  calm") }.joined(separator: "\n"))
        let calm = try #require(report.calibration.first { $0.id == "calm" })
        #expect(calm.palettes == 5)
        let chroma = try #require(calm.axes.first { $0.axis == .chroma })
        let values = try entries.prefix(5).map { Proposals.axisValues(of: try $0.file.palette())[.chroma]! }.sorted()
        #expect(chroma.flagged)
        #expect(chroma.ideal == 0.05 && chroma.tolerance == 0.03)
        #expect(abs(chroma.median - values[2]) < 1e-12)
        #expect(abs(chroma.p15 - (values[0] + 0.6 * (values[1] - values[0]))) < 1e-12)   // 0.15 × 4 = 0.6
        #expect(abs(chroma.p85 - (values[3] + 0.4 * (values[4] - values[3]))) < 1e-12)   // 0.85 × 4 = 3.4
        #expect(chroma.covered == 0)
        #expect(chroma.suggestedIdeal == chroma.median)
        #expect(abs(chroma.suggestedTolerance - max(0.02, (chroma.p85 - chroma.p15) / 2)) < 1e-12)
        #expect(chroma.suggestedTolerance == 0.02)  // the range is narrow, so the minimum applies
        #expect(!report.calibration.contains { $0.id == "winter" })
        #expect(report.calibration.contains { $0.id == "warm" })
        #expect(LibraryReport.percentile([1, 2, 3, 4], 0.5) == 2.5)
    }

    // MARK: - e) Coverage

    @Test func coverageGaps() throws {
        // 10 light, balanced, warm 5-tone palettes, all tagged calm and warm; no dark key at all.
        var entries = [LibraryEntry]()
        for i in 0..<10 {
            let h = 40 + 3 * Double(i)
            entries.append(try Self.entry(i + 1, [[0.97, 0.03, h], [0.88, 0.10, h], [0.80, 0.12, h], [0.72, 0.10, h], [0.62, 0.06, h]],
                                          mood: ["calm", "warm"], season: ["autumn"]))
        }
        let report = try LibraryReport.make(entries: entries, data: Self.data)
        print("coverage, 10 palettes:\n" + report.lines.prefix(14).joined(separator: "\n"))
        #expect(report.palettes == 10)
        #expect(LibraryReport.scaled(5, n: 10) == 1 && LibraryReport.scaled(5, n: 500) == 5 && LibraryReport.scaled(5, n: 250) == 3)
        #expect(LibraryReport.scaled(6, n: 300) == 4 && LibraryReport.scaled(2, n: 100) == 1)
        let texts = report.gaps.map(\.text)
        // Shortfall order: bands want 2 (20 % of 10), tone counts want 2 (15 %), words want 1.
        #expect(texts.contains("dark key: 0 palettes (want 2)"))
        #expect(texts.contains("4 tones: 0 palettes (want 2)"))
        #expect(texts.contains("velvet: 0 palettes (want 1)"))
        #expect(texts.contains("dark, vivid and cool: 0 palettes (want 1)"))
        #expect(!texts.contains { $0.hasPrefix("calm:") || $0.hasPrefix("warm:") || $0.hasPrefix("autumn:") })
        #expect(!texts.contains { $0.hasPrefix("5 tones") || $0.hasPrefix("light key") })
        let shortfalls = report.gaps.map(\.shortfall)
        #expect(shortfalls == shortfalls.sorted(by: >))
        #expect(texts.firstIndex(of: "dark key: 0 palettes (want 2)")! < texts.firstIndex(of: "velvet: 0 palettes (want 1)")!)
        for (a, b) in zip(report.gaps, report.gaps.dropFirst()) where a.shortfall == b.shortfall { #expect(a.text < b.text) }

        // The same library at 500 palettes wants 5 per word: scaling with N.
        let big = try LibraryReport.make(entries: (0..<50).flatMap { k in
            try entries.map { e -> LibraryEntry in
                var f = e.file
                f.id = String(format: "kp-%04d", 1 + k * 10 + Int(e.file.id.dropFirst(3))! - 1)
                return try LibraryEntry(file: f, naming: Self.data.naming)
            }
        }, data: Self.data)
        #expect(big.palettes == 500)
        #expect(big.gaps.map(\.text).contains("velvet: 0 palettes (want 5)"))
        #expect(big.gaps.map(\.text).contains("dark key: 0 palettes (want 100)"))
        #expect(big.gaps.map(\.text).contains("dark, vivid and cool: 0 palettes (want 9)"))   // round(500 / 27 × 0.5) = 9
        #expect(!big.gaps.map(\.text).contains { $0.hasPrefix("calm:") })

        // JSON: decodes back to the same report, keys sorted.
        let json = try report.json()
        #expect(try JSONDecoder().decode(LibraryReport.self, from: json) == report)
        let text = String(decoding: json, as: UTF8.self)
        #expect(text.range(of: "\"calibration\"")!.lowerBound < text.range(of: "\"distribution\"")!.lowerBound)
    }
}
