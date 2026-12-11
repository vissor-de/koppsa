import Foundation
import KoppsaEngine
import KoppsaTopic

/// The coverage and calibration report (doc 04, 9). Report only: it never changes a file and never blocks.
public struct LibraryReport: Sendable, Hashable, Codable {
    /// One place where the library is thin. `text` is the plain-words line, e.g. "velvet: 1 palette (want 5)".
    public struct Gap: Sendable, Hashable, Codable {
        /// word, industry, industryFit, industryStandOut, key, intensity, temperature, tones, uiReady or cell.
        public let check: String
        public let subject: String
        public let count: Int
        public let want: Int
        public let text: String
        public var shortfall: Int { want - count }
    }

    public struct Band: Sendable, Hashable, Codable {
        public let name: String
        public let count: Int
    }

    public struct Distribution: Sendable, Hashable, Codable {
        public let key: [Band]
        public let intensity: [Band]
        public let temperature: [Band]
        public let toneCounts: [Band]
        public let uiReady: Int
    }

    public struct AxisCalibration: Sendable, Hashable, Codable {
        public let axis: Axis
        public let ideal: Double
        public let tolerance: Double
        public let median: Double
        public let p15: Double
        public let p85: Double
        /// Share of the word's palettes within ideal ± tolerance.
        public let covered: Double
        public let flagged: Bool
        public let suggestedIdeal: Double
        public let suggestedTolerance: Double
    }

    public struct WordCalibration: Sendable, Hashable, Codable {
        public let id: String
        public let palettes: Int
        public let axes: [AxisCalibration]
    }

    public let palettes: Int
    /// Sorted by shortfall, largest first, then text.
    public let gaps: [Gap]
    public let distribution: Distribution
    /// Words with at least 5 tagged palettes, in vocabulary order.
    public let calibration: [WordCalibration]

    // MARK: - Rules

    public static let reference = 500.0
    public static let wordMinimum = 5
    public static let industryMinimum = 6
    public static let lensMinimum = 2
    public static let bandShare = 0.20
    public static let toneShare = 0.15
    public static let uiReadyShare = 0.50
    public static let calibrationMinimum = 5
    public static let coverageMinimum = 0.60
    public static let minTolerance = 0.02

    /// A count minimum for 500 palettes, scaled to `n`: max(1, round(min × n / 500)).
    public static func scaled(_ minimum: Int, n: Int) -> Int {
        max(1, Int((Double(minimum) * Double(n) / reference).rounded()))
    }

    /// The smallest count that is at least `share` of `n`.
    static func want(_ share: Double, n: Int) -> Int { Int((share * Double(n) - 1e-9).rounded(.up)) }

    /// Key band by Lmean: dark below 0.40, light above 0.70, mid between (both bounds included).
    public static func keyBand(Lmean: Double) -> String { Lmean < 0.40 ? "dark" : Lmean > 0.70 ? "light" : "mid" }

    static func palettesText(_ n: Int) -> String { "\(n) palette\(n == 1 ? "" : "s")" }

    // MARK: - Building

    public static func make(entries: [LibraryEntry], data: TopicData) throws -> LibraryReport {
        let entries = entries.sorted { $0.file.id < $1.file.id }
        let palettes = try entries.map { try $0.file.palette() }
        let n = entries.count
        var gaps = [Gap]()
        func gap(_ check: String, _ subject: String, _ label: String, _ count: Int, _ want: Int) {
            guard count < want else { return }
            gaps.append(Gap(check: check, subject: subject, count: count, want: want,
                            text: "\(label): \(palettesText(count)) (want \(want))"))
        }

        // Words and industries.
        let wordWant = scaled(wordMinimum, n: n)
        for v in data.vocabulary {
            let count = entries.filter { e in Facet(rawValue: v.group.rawValue).map { $0.tags(e.file.tags).contains(v.id) } ?? false }.count
            gap("word", v.id, v.id, count, wordWant)
        }
        let industryWant = scaled(industryMinimum, n: n), lensWant = scaled(lensMinimum, n: n)
        for i in data.industries {
            let tagged = entries.filter { $0.file.tags.industry.contains(i.id) }
            gap("industry", i.id, i.id, tagged.count, industryWant)
            gap("industryFit", i.id, "\(i.id) fit", tagged.filter { $0.file.lens[i.id] == .fit }.count, lensWant)
            gap("industryStandOut", i.id, "\(i.id) stand-out", tagged.filter { $0.file.lens[i.id] == .standOut }.count, lensWant)
        }

        // Bands.
        let keys = entries.map { keyBand(Lmean: $0.signature.Lmean) }
        let bandWant = want(bandShare, n: n)
        let key = ["dark", "mid", "light"].map { k in Band(name: k, count: keys.filter { $0 == k }.count) }
        let intensity = FilterFlags.Intensity.allCases.map { b in Band(name: b.rawValue, count: entries.filter { $0.flags.intensity == b }.count) }
        let temperature = FilterFlags.TemperatureBand.allCases.map { b in
            Band(name: b.rawValue, count: entries.filter { $0.flags.temperature == b }.count)
        }
        for b in key { gap("key", b.name, "\(b.name) key", b.count, bandWant) }
        for b in intensity { gap("intensity", b.name, "\(b.name) intensity", b.count, bandWant) }
        for b in temperature { gap("temperature", b.name, "\(b.name) temperature", b.count, bandWant) }

        let toneCounts = (3...8).map { t in Band(name: "\(t)", count: entries.filter { $0.flags.toneCount == t }.count) }
        let toneWant = want(toneShare, n: n)
        for t in toneCounts where ["4", "5", "6"].contains(t.name) { gap("tones", t.name, "\(t.name) tones", t.count, toneWant) }
        let uiReady = entries.filter(\.uiReady).count
        gap("uiReady", "uiReady", "UI ready", uiReady, want(uiReadyShare, n: n))

        // Combined cells: key × intensity × temperature.
        let cellWant = max(1, Int((Double(n) / 27 * 0.5).rounded()))
        for k in ["dark", "mid", "light"] {
            for i in FilterFlags.Intensity.allCases {
                for t in FilterFlags.TemperatureBand.allCases {
                    let count = entries.indices.filter {
                        keys[$0] == k && entries[$0].flags.intensity == i && entries[$0].flags.temperature == t
                    }.count
                    let label = "\(k), \(i.rawValue) and \(t.rawValue)"
                    gap("cell", "\(k)/\(i.rawValue)/\(t.rawValue)", label, count, cellWant)
                }
            }
        }
        gaps.sort { $0.shortfall != $1.shortfall ? $0.shortfall > $1.shortfall : $0.text < $1.text }

        // Calibration.
        let values = palettes.map { Proposals.axisValues(of: $0) }
        var calibration = [WordCalibration]()
        for v in data.vocabulary {
            guard let facet = Facet(rawValue: v.group.rawValue) else { continue }
            let members = entries.indices.filter { facet.tags(entries[$0].file.tags).contains(v.id) }
            guard members.count >= calibrationMinimum else { continue }
            let axes = Axis.allCases.compactMap { axis -> AxisCalibration? in
                guard let t = v.axes[axis] else { return nil }
                // Safe: axisValues fills every Axis case.
                return calibrate(members.map { values[$0][axis]! }, axis: axis, ideal: t.ideal, tolerance: t.tolerance)
            }
            calibration.append(WordCalibration(id: v.id, palettes: members.count, axes: axes))
        }

        return LibraryReport(palettes: n, gaps: gaps,
                             distribution: Distribution(key: key, intensity: intensity, temperature: temperature,
                                                        toneCounts: toneCounts, uiReady: uiReady),
                             calibration: calibration)
    }

    public static func calibrate(_ values: [Double], axis: Axis, ideal: Double, tolerance: Double) -> AxisCalibration {
        let sorted = values.sorted()
        let median = percentile(sorted, 0.5), p15 = percentile(sorted, 0.15), p85 = percentile(sorted, 0.85)
        let covered = Double(values.filter { abs($0 - ideal) <= tolerance + 1e-12 }.count) / Double(values.count)
        let flagged = ideal < p15 || ideal > p85 || covered < coverageMinimum
        return AxisCalibration(axis: axis, ideal: ideal, tolerance: tolerance, median: median, p15: p15, p85: p85,
                               covered: covered, flagged: flagged, suggestedIdeal: median,
                               suggestedTolerance: max(minTolerance, (p85 - p15) / 2))
    }

    /// Linear interpolation between closest ranks: position p × (n - 1) in the sorted values.
    public static func percentile(_ sorted: [Double], _ p: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let x = p * Double(sorted.count - 1)
        let lo = Int(x.rounded(.down)), hi = min(lo + 1, sorted.count - 1)
        return sorted[lo] + (x - Double(lo)) * (sorted[hi] - sorted[lo])
    }

    // MARK: - Plain words

    static func number(_ x: Double) -> String { PaletteFileWriter.number(x, decimals: 3) }

    public var lines: [String] {
        var out = ["library report: \(Self.palettesText(palettes))", ""]
        out.append(gaps.isEmpty ? "Coverage: no gaps" : "Coverage gaps (\(gaps.count)), largest shortfall first:")
        out += gaps.map { "  " + $0.text }
        out.append("")
        func bands(_ b: [Band]) -> String { b.map { "\($0.name) \($0.count)" }.joined(separator: ", ") }
        out.append("Distribution:")
        out.append("  key: " + bands(distribution.key))
        out.append("  intensity: " + bands(distribution.intensity))
        out.append("  temperature: " + bands(distribution.temperature))
        out.append("  tones: " + distribution.toneCounts.map { "\($0.name) tones \($0.count)" }.joined(separator: ", "))
        out.append("  UI ready: \(distribution.uiReady) of \(palettes)")
        out.append("")
        if calibration.isEmpty {
            out.append("Calibration: no word has \(Self.calibrationMinimum) tagged palettes yet")
        } else {
            let flagged = calibration.flatMap { w in w.axes.filter(\.flagged).map { (w, $0) } }
            out.append("Calibration: \(calibration.count) word\(calibration.count == 1 ? "" : "s") checked, "
                       + "\(flagged.count) ax\(flagged.count == 1 ? "is" : "es") flagged")
            for (w, a) in flagged {
                out.append("  \(w.id) \(a.axis.rawValue) (\(Self.palettesText(w.palettes))): ideal \(Self.number(a.ideal)) "
                           + "± \(Self.number(a.tolerance)), median \(Self.number(a.median)), 15–85% \(Self.number(a.p15))"
                           + " to \(Self.number(a.p85)), covers \(Int((a.covered * 100).rounded()))%; suggest ideal "
                           + "\(Self.number(a.suggestedIdeal)), tolerance \(Self.number(a.suggestedTolerance))")
            }
        }
        return out
    }

    /// One JSON object with sorted keys, so the key order is fixed.
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }
}
