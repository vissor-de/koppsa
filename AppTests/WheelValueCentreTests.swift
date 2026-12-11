import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// The wheel's value is centred on its digits (screen 12b follow-up): the digits' ink centre is the wheel's
/// centre, and the degree sign hangs 1 right of them, its top at the digits' cap height. Offscreen only.
@MainActor @Suite(.serialized) struct WheelValueCentreTests {
    typealias Shot = HarmonyFixTests.Shot
    typealias G = KHarmonyWheel.Geometry

    struct Ink { var digits: CGRect; var degree: CGRect }

    /// The bright ink (text.primary) within `radius` of `centre`, split into the digits and the degree sign: the
    /// last run of lit columns, a short one, is the sign.
    static func ink(_ shot: Shot, centre: CGPoint, radius: CGFloat) throws -> Ink {
        let s = shot.scale
        var columns: [Int: (Int, Int)] = [:]
        for y in Int((centre.y - radius) * s)..<Int((centre.y + radius) * s) {
            for x in Int((centre.x - radius) * s)..<Int((centre.x + radius) * s) {
                let dx = CGFloat(x) / s - centre.x, dy = CGFloat(y) / s - centre.y
                guard dx * dx + dy * dy < radius * radius, shot.luminance(x, y) > 0.85, shot.chroma(x, y) < 0.06 else { continue }
                let c = columns[x] ?? (y, y)
                columns[x] = (min(c.0, y), max(c.1, y))
            }
        }
        let xs = columns.keys.sorted()
        var runs: [[Int]] = []
        for x in xs {
            if let last = runs.last?.last, x == last + 1 { runs[runs.count - 1].append(x) } else { runs.append([x]) }
        }
        let sign = try #require(runs.last)
        func box(_ cols: [Int]) -> CGRect {
            let top = cols.map { columns[$0]!.0 }.min()!, bottom = cols.map { columns[$0]!.1 }.max()!
            return CGRect(x: CGFloat(cols.first!) / s, y: CGFloat(top) / s, width: CGFloat(cols.last! - cols.first! + 1) / s,
                          height: CGFloat(bottom - top + 1) / s)
        }
        let digits = box(runs.dropLast().flatMap { $0 })
        let degree = box(sign)
        #expect(degree.height < digits.height * 0.6, "the last run is the sign: \(degree) against \(digits)")
        return Ink(digits: digits, degree: degree)
    }

    /// Whether the field's digits are drawn: lit pixels at least 20 pt tall in the middle of the strip.
    static func digitsDrawn(_ shot: Shot, width: CGFloat) -> Bool {
        let s = shot.scale
        var top = Int.max, bottom = Int.min
        for y in Int(10 * s)..<Int(110 * s) {
            for x in Int((width / 2 - 80) * s)..<Int((width / 2 + 80) * s) where shot.luminance(x, y) > 0.85 {
                top = min(top, y); bottom = max(bottom, y)
            }
        }
        return bottom > top && CGFloat(bottom - top) / s >= 20
    }

    static func check(_ ink: Ink, centre: CGFloat, style: TextStyle, label: String) {
        // The digits' ink centred on the wheel.
        #expect(abs(ink.digits.midX - centre) <= 0.5, "\(label): digits centre \(ink.digits.midX), wheel \(centre)")
        // The sign right of the digits, not overlapping, about 1 apart.
        #expect(ink.degree.minX > ink.digits.maxX, "\(label): sign \(ink.degree) overlaps digits \(ink.digits)")
        #expect(ink.degree.minX - ink.digits.maxX <= 2.5, "\(label): sign \(ink.degree.minX - ink.digits.maxX) from the digits")
        // Its top at the digits' cap height.
        #expect(abs(ink.degree.minY - ink.digits.minY) <= 1.5, "\(label): sign top \(ink.degree.minY), digits \(ink.digits.minY)")
    }

    @Test(arguments: [8.0, 45, 266])
    func theDigitsAreCentredOnTheWheel(hue: Double) async throws {
        for (d, backing) in [(CGFloat(500), CGFloat(2)), (1000, 2), (500, 1)] {
            let g = G.door(diameter: d)
            let shot = await Harmony12bTests.wheel(g, baseHue: hue, backing: backing)
            let c = CGPoint(x: g.size / 2, y: g.size / 2)
            // Above the caption: the value sits in the disc's upper half.
            let ink = try Self.ink(shot, centre: c, radius: g.r(KMetrics.HarmonyWheel.disc) - 8)
            print("VALUE \(hue) D \(d) \(backing)x: digits \(ink.digits) sign \(ink.degree) centre \(c.x)")
            Self.check(ink, centre: c.x, style: g.value, label: "\(Int(hue))°, D \(d), \(backing)x")
        }
    }

    /// While typing, the field keeps the rule: its digits centred by their ink and the sign after them.
    @Test(arguments: ["8", "45", "266"])
    func theFieldKeepsTheRule(text: String) async throws {
        let style = KType.wheelValueDoor
        let width: CGFloat = 400
        let view = KWheelValueLayout(digits: text, style: style, field: true) {
            TextField("", text: .constant(text))
                .textFieldStyle(.plain)
                .textStyle(style)
                .multilineTextAlignment(.center)
                .foregroundStyle(KColor.textPrimary)
                .frame(width: 236)
            Text("°").textStyle(style).foregroundStyle(KColor.textPrimary).fixedSize()
        }
        .frame(width: width, height: 120)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
        let screen = HarmonyFixTests.Offscreen(view, size: CGSize(width: width, height: 120))
        // The text field draws its text a little after it is laid out (later still under load): shoot until the
        // digits are there, at most two seconds.
        var shot = await screen.shot(scale: 2)
        for _ in 0..<20 where Self.digitsDrawn(shot, width: width) == false {
            try? await Task.sleep(for: .milliseconds(100))
            shot = await screen.shot(scale: 2)
        }
        let ink = try Self.ink(shot, centre: CGPoint(x: width / 2, y: 60), radius: 58)
        Self.check(ink, centre: width / 2, style: style, label: "typing \(text)")
    }

    @Test func theSignIsPlacedFromTheDigitsInk() {
        let style = KType.wheelValueDoor
        for digits in ["8", "45", "266"] {
            let ink = KWheelValueMetrics.ink(digits, style)
            let sign = KWheelValueMetrics.degree(digits: digits, style: style)
            // The sign's ink starts 1 past the digits' ink, measured from their centre.
            #expect(abs(sign.x + sign.inkLeft - (ink.width / 2 + KMetrics.HarmonyWheel.degreeGap)) < 0.001)
        }
    }
}
