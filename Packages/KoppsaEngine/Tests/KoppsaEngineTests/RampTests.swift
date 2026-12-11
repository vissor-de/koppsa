import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct RampTests {
    static let rust = OKLCH(hex: "#B4532A")!

    /// Doc 05, 3.4: step, "L% C h" as printed, hex.
    static let rustTable: [(Int, String, String)] = [
        (50, "97.50 0.0122 41.94", "#fff4f0"), (100, "94.41 0.0281 41.94", "#fee7de"),
        (200, "89.25 0.0564 41.94", "#fdd0bf"), (300, "82.55 0.0859 41.94", "#f7b49a"),
        (400, "74.30 0.1031 41.94", "#e39678"), (500, "65.02 0.1203 41.94", "#cc7452"),
        (600, "55.74 0.1375 41.94", "#b4532a"), (700, "47.08 0.1220 41.94", "#913f1a"),
        (800, "38.42 0.1066 41.94", "#702b0b"), (900, "29.75 0.0854 41.94", "#4f1a03"),
        (950, "23.50 0.0674 41.94", "#371001"),
    ]

    static let neutralTable: [(Int, String, String)] = [
        (50, "97.50 0.0046 50.00", "#f9f6f4"), (100, "94.50 0.0060 50.00", "#f0ece9"),
        (200, "89.50 0.0074 50.00", "#e1dbd8"), (300, "83.00 0.0087 50.00", "#ccc6c2"),
        (400, "75.00 0.0101 50.00", "#b4aca8"), (500, "66.00 0.0115 50.00", "#98908c"),
        (600, "57.00 0.0101 50.00", "#7d7672"), (700, "48.00 0.0087 50.00", "#625c59"),
        (800, "39.00 0.0074 50.00", "#484442"), (900, "30.00 0.0060 50.00", "#302d2b"),
        (950, "23.50 0.0046 50.00", "#201d1c"),
    ]

    static func printed(_ c: OKLCH) -> String {
        String(format: "%.2f %.4f %.2f", c.L * 100, c.C, c.h)
    }

    static func hex(_ s: RampStep) -> String { s.color.hex.lowercased() }

    static func compare(_ ramp: [RampStep], _ table: [(Int, String, String)], label: String) {
        #expect(ramp.map(\.name) == table.map(\.0))
        for (step, row) in zip(ramp, table) {
            let mark = printed(step.color) == row.1 && hex(step) == row.2 ? "" : "  MISMATCH"
            print("\(label) \(step.name): \(printed(step.color)) \(hex(step))  | doc \(row.1) \(row.2)\(mark)")
            #expect(printed(step.color) == row.1, "\(label) \(step.name)")
            #expect(hex(step) == row.2, "\(label) \(step.name)")
        }
    }

    @Test func stepSets() {
        #expect(RampSteps.eleven.names == [50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950])
        #expect(RampSteps.nine.names == [100, 200, 300, 400, 500, 600, 700, 800, 900])
        #expect(RampSteps.thirteen.names == [25, 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950, 975])
        #expect(RampSteps.thirteen.targets.first == 0.990 && RampSteps.thirteen.targets.last == 0.180)
        for s in RampSteps.allCases { #expect(s.names.count == s.rawValue && s.targets.count == s.rawValue) }
    }

    @Test func goldenRustRamp() {
        let ramp = RampBuilder.palette(base: Self.rust)
        #expect(RampBuilder.anchorName(for: Self.rust) == 600)
        #expect(ramp.filter(\.isAnchor).map(\.name) == [600])
        Self.compare(ramp, Self.rustTable, label: "rust")
    }

    @Test func goldenNeutralRamp() {
        Self.compare(RampBuilder.neutral(hue: 50, peakChroma: 0.0115), Self.neutralTable, label: "neutral")
    }

    @Test(arguments: RampSteps.allCases)
    func fujiDawnRampsKeepBaseAndOrder(steps: RampSteps) {
        for tone in Fixtures.fujiDawn.tones {
            let ramp = RampBuilder.palette(base: tone.color, steps: steps)
            #expect(ramp.count == steps.rawValue)
            let anchor = ramp.first { $0.name == RampBuilder.anchorName(for: tone.color, steps: steps) }
            #expect(anchor?.color == tone.color, "\(tone.name!) \(steps)")
            #expect(anchor?.isAnchor == true)
            for (a, b) in zip(ramp, ramp.dropFirst()) {
                #expect(a.color.L > b.color.L, "\(tone.name!) \(steps): \(a.name) \(a.color.L) >= \(b.name) \(b.color.L)")
            }
            for s in ramp { #expect(s.color.isInGamut(.sRGB), "\(tone.name!) \(steps) \(s.name)") }
        }
    }

    @Test func fujiDawnAnchors() {
        for tone in Fixtures.fujiDawn.tones {
            let ramp = RampBuilder.palette(base: tone.color)
            print(String(format: "%@ (L %.4f) anchors at %d: ", tone.name!, tone.color.L, RampBuilder.anchorName(for: tone.color))
                + ramp.map(Self.hex).joined(separator: " "))
        }
        #expect(RampBuilder.anchorName(for: OKLCH(hex: "#1f40b6")!) == 800)
        #expect(RampBuilder.anchorName(for: OKLCH(hex: "#fdaa24")!) == 300)
    }

    /// Angular distance on the hue wheel.
    static func dist(_ a: Double, _ b: Double) -> Double { abs(Hue.difference(from: a, to: b)) }

    @Test(arguments: ["#B4532A", "#1f40b6"])
    func driftCoolsDarkAndWarmsLight(hex: String) {
        let base = OKLCH(hex: hex)!
        let plain = RampBuilder.palette(base: base)
        let drifted = RampBuilder.palette(base: base, drift: 1)
        let anchor = drifted.firstIndex(where: \.isAnchor)!
        print("drift 1 \(hex): " + drifted.map { String(format: "%d %.2f", $0.name, $0.color.h) }.joined(separator: ", "))
        // Warm pole 55°, cool pole 235° (as the temperature dial).
        for i in drifted.indices where i != anchor {
            let h = drifted[i].color.h, h0 = plain[i].color.h
            #expect(abs(Hue.difference(from: h0, to: h) - Double(anchor - i) * 1.5) <= 1e-6, "\(hex) step \(drifted[i].name)")
            if i > anchor {
                #expect(Self.dist(h, 235) < Self.dist(h0, 235), "\(hex) darker step \(drifted[i].name) not cooler")
            } else {
                #expect(Self.dist(h, 55) < Self.dist(h0, 55), "\(hex) lighter step \(drifted[i].name) not warmer")
            }
        }
        #expect(drifted[anchor].color == base)
    }

    @Test func overrideBecomesAnAnchor() {
        let override = OKLCH(L: 0.80, C: 0.09, h: 41.94)
        let ramp = RampBuilder.palette(base: Self.rust, overrides: [300: override])
        print("rust with 300 at L 0.80: " + ramp.map { String(format: "%d %.4f", $0.name, $0.color.L) }.joined(separator: ", "))
        let s300 = ramp.first { $0.name == 300 }!
        #expect(s300.color == override && s300.isAnchor)
        #expect(ramp.first { $0.name == 600 }!.color == Self.rust)
        for (a, b) in zip(ramp, ramp.dropFirst()) { #expect(a.color.L - b.color.L >= 0.015 - 1e-12) }
        for s in ramp { #expect(s.color.isInGamut(.sRGB)) }
    }

    @Test func overrideThatBreaksOrderIsClamped() {
        // 700 above the anchor's L breaks the order; it must end at least 0.015 below 600.
        let bad = OKLCH(L: 0.70, C: 0.10, h: 41.94)
        let ramp = RampBuilder.palette(base: Self.rust, overrides: [700: bad])
        print("rust with 700 at L 0.70: " + ramp.map { String(format: "%d %.4f", $0.name, $0.color.L) }.joined(separator: ", "))
        let s700 = ramp.first { $0.name == 700 }!
        #expect(s700.isAnchor)
        #expect(abs(s700.color.L - (Self.rust.L - 0.015)) <= 1e-9)
        #expect(ramp.first { $0.name == 600 }!.color == Self.rust)
        for (a, b) in zip(ramp, ramp.dropFirst()) { #expect(a.color.L - b.color.L >= 0.015 - 1e-12) }
    }

    @Test func neutralForFujiDawn() {
        let p = Fixtures.fujiDawn
        let sig = p.signature
        let ramp = RampBuilder.neutral(for: p)
        let peak = ramp.map(\.color.C).max()!
        let expected = 0.012 * (0.4 + 0.6 * min(1, abs(sig.temperature)))
        print(String(format: "neutral(for: fujiDawn): temperature %.4f, hueCentre %.2f, peak C %.5f; ", sig.temperature, sig.hueCentre, peak)
            + ramp.map(Self.hex).joined(separator: " "))
        #expect(abs(peak - expected) <= 1e-12)
        #expect(ramp.first { $0.name == 500 }!.color.C == peak)
        #expect(abs(Hue.difference(from: sig.hueCentre, to: ramp[5].color.h)) <= 1e-9)
        let grey = RampBuilder.neutral(for: p, grey: true)
        print("grey: " + grey.map(Self.hex).joined(separator: " "))
        #expect(grey.allSatisfy { $0.color.C == 0 })
        #expect(grey.map(\.color.L) == RampSteps.eleven.targets)
        for s in ramp + grey { #expect(s.color.isInGamut(.sRGB)) }
    }

    @Test(arguments: RampSteps.allCases)
    func neutralPeaksAtTheMiddle(steps: RampSteps) {
        let ramp = RampBuilder.neutral(hue: 50, peakChroma: 0.01, steps: steps)
        #expect(ramp[steps.rawValue / 2].name == 500)
        #expect(abs(ramp[steps.rawValue / 2].color.C - 0.01) <= 1e-12)
        #expect(abs(ramp.first!.color.C - 0.004) <= 1e-12 && abs(ramp.last!.color.C - 0.004) <= 1e-12)
    }
}
