import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// H8b: the four Mood dials on Iterate (measured values, one history change per drag, scroll gesture or key run,
/// reset) and the colour map (positions, cached image), over a temporary store and a hand-moved clock.
@MainActor @Suite(.serialized) struct MoodDialTests {
    typealias F = OpenPaletteTests

    static let measuredDials: [DialState.Dial] = [.temperature, .chroma, .contrast]

    static func signatureValue(_ dial: DialState.Dial, _ palette: Palette) -> Double {
        let s = palette.displayed.signature
        switch dial {
        case .temperature: return s.temperature
        case .chroma: return s.Cmean
        case .contrast: return s.contrast
        case .fade: return palette.dials.fade
        }
    }

    // MARK: a) The numbers are the measured values

    @Test func dialNumbersEqualTheMeasuredValuesAfterEveryChange() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        for dial in DialState.Dial.allCases {
            #expect(session.dialValue(dial) == Self.signatureValue(dial, session.shown))
        }
        for dial in Self.measuredDials {
            session.dialBegin(dial)
            for delta in [0.02, 0.03, -0.01] {
                session.dialMove(dial, by: delta * (dial == .chroma ? 0.1 : 1))
                for d in DialState.Dial.allCases {
                    #expect(session.dialValue(d) == Self.signatureValue(d, session.shown))
                }
            }
            session.dialEnd(dial)
            for d in DialState.Dial.allCases {
                #expect(session.dialValue(d) == Self.signatureValue(d, session.shown))
            }
        }
        session.dialStep(.fade, steps: 20)
        session.dialEnd(.fade)
        #expect(abs(session.shown.dials.fade - 0.2) < 1e-9)
        #expect(session.dialValue(.fade) == session.shown.dials.fade)
        #expect(session.dialValue(.contrast) == Self.signatureValue(.contrast, session.shown))
    }

    @Test func aMoveTowardAReachableValueLandsOnIt() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let start = session.dialValue(.contrast)
        session.dialMove(.contrast, by: -0.1)
        #expect(abs(session.dialValue(.contrast) - (start - 0.1)) < 1e-4)
        session.dialEnd(.contrast)
        #expect(abs(session.dialValue(.contrast) - (start - 0.1)) < 1e-4)
    }

    @Test func fractionsUseEachDialsScale() async throws {
        #expect(PaletteSession.dialScale(.temperature) == -1...1)
        #expect(PaletteSession.dialScale(.chroma) == 0...0.15)
        #expect(PaletteSession.dialScale(.contrast) == 0...1)
        #expect(PaletteSession.dialScale(.fade) == 0...1)
        // Screen 13's arcs: +0.09 at 0.5441 (rounded), 0.122 at 0.8146, 0.77 at 0.77, 0.00 at 0.
        #expect(abs(PaletteSession.fraction(0.0882, dial: .temperature) - 0.5441) < 1e-3)
        #expect(abs(PaletteSession.fraction(0.1222, dial: .chroma) - 0.8146) < 1e-3)
        #expect(PaletteSession.fraction(0.2, dial: .chroma) == 1)
        #expect(PaletteSession.fraction(0, dial: .fade) == 0)
    }

    // MARK: b) One history change per drag, scroll gesture and key run

    @Test func oneHistoryRecordPerDragScrollGestureAndKeyRun() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let plain = try await f.store.loadHistory(for: f.id).plainCount
        let changes = session.changeCount

        // A drag: many moves, a preview each, one change at the end.
        session.dialBegin(.contrast)
        for _ in 0..<8 { session.dialMove(.contrast, by: -0.01) }
        #expect(session.changeCount == changes)
        #expect(session.previewPalette != nil)
        session.dialEnd(.contrast)
        #expect(session.changeCount == changes + 1)
        #expect(session.previewPalette == nil)

        // A scroll gesture: steps, then the end.
        for _ in 0..<6 { session.dialStep(.temperature, steps: 1) }
        #expect(session.changeCount == changes + 1)
        session.dialEnd(.temperature)
        #expect(session.changeCount == changes + 2)

        // A key run: repeats, then the key comes up.
        for _ in 0..<5 { session.dialStep(.fade, steps: 1) }
        session.dialEnd(.fade)
        #expect(session.changeCount == changes + 3)

        // A drag that ends where it began changes nothing.
        session.dialBegin(.chroma)
        session.dialEnd(.chroma)
        #expect(session.changeCount == changes + 3)

        #expect(await F.runSave(session, f))
        let log = try await f.store.loadHistory(for: f.id)
        #expect(log.plainCount == plain + 3)
        let ops = log.records.compactMap { r -> DialState? in
            if case .palette(.setDials(let d)) = r.change { return d } else { return nil }
        }
        #expect(ops.count == 3)
        #expect(ops.last == session.shown.dials)
    }

    // MARK: c) Double-click resets the offset

    @Test func resetSetsTheOffsetToZeroAsOneChange() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.dialMove(.contrast, by: -0.1)
        session.dialEnd(.contrast)
        session.dialStep(.fade, steps: 30)
        session.dialEnd(.fade)
        #expect(session.shown.dials.contrast != 0)
        let changes = session.changeCount
        session.dialReset(.contrast)
        #expect(session.shown.dials.contrast == 0)
        #expect(abs(session.shown.dials.fade - 0.3) < 1e-9)
        #expect(session.changeCount == changes + 1)
        // Already at zero: nothing to record.
        session.dialReset(.contrast)
        #expect(session.changeCount == changes + 1)
        session.dialReset(.fade)
        #expect(session.shown.dials == .neutral)
    }

    // MARK: d) Temperature up never cools, and stops at the limit

    @Test func draggingTemperatureUpNeverLowersItAndStopsAtTheLimit() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.dialBegin(.temperature)
        var last = session.dialValue(.temperature)
        var values: [Double] = []
        for _ in 0..<80 {
            session.dialMove(.temperature, by: 0.05)
            let now = session.dialValue(.temperature)
            #expect(now >= last - 1e-12)
            last = now
            values.append(now)
        }
        // Stopped: the offset is at its end and the value no longer moves.
        #expect(session.shown.dials.temperature <= DialState.Dial.temperature.range.upperBound)
        #expect(values.suffix(10).allSatisfy { $0 == values.last })
        // Pulling back moves it at once (no slack piled up past the limit).
        session.dialMove(.temperature, by: -0.05)
        #expect(session.dialValue(.temperature) < last)
        session.dialEnd(.temperature)
    }

    // MARK: e) Colour map positions

    @Test func mapPositionsAndValuesRoundTrip() {
        let g = ColourMapGeometry(size: 236)
        for h in stride(from: 0.0, to: 360, by: 7.5) {
            for c in [0.0, 0.004, 0.03, 0.061, 0.09, 0.12] {
                let p = g.point(OKLCH(L: 0.6, C: c, h: h))
                let back = g.values(at: p)
                #expect(abs(back.r - c) < 0.0005)
                if c > 0.004 { #expect(abs(Hue.difference(from: h, to: back.h)) < 0.5) }
            }
        }
        // Chroma past the edge sits on the edge.
        let edge = g.point(OKLCH(L: 0.43, C: 0.19, h: 90))
        #expect(abs(hypot(edge.x - g.centre.x, edge.y - g.centre.y) - g.radius) < 1e-9)
    }

    @Test func mapMatchesScreen13() {
        let g = ColourMapGeometry(size: 236)
        // Screen 13's dots: centre and radius of each tone, drawn in its colour.
        let dots: [(String, Double, CGFloat, CGFloat, CGFloat)] = [
            ("#efeeff", 0.02, 124.3, 136.6, 5.4), ("#fdaa24", 0.05, 149.8, 19.1, 6.1),
            ("#c85c2e", 0.09, 195.2, 48.6, 7.0), ("#1f40b6", 0.46, 110.8, 221.6, 15.1),
            ("#050d39", 0.38, 115.0, 191.9, 13.4),
        ]
        for (hex, weight, x, y, r) in dots {
            let p = g.point(OKLCH(hex: hex)!)
            #expect(abs(p.x - x) < 0.15 && abs(p.y - y) < 0.15, "\(hex) at \(p)")
            #expect(abs(ColourMapGeometry.dotRadius(weight: weight) - r) < 0.06)
        }
        #expect(abs(g.radius - 103.8) < 0.05)
        // The warm axis runs through the centre at the engine's warm pole.
        let warm = g.axisEnd(hue: ColourMapGeometry.warmHue)
        #expect(abs(warm.x - 177.6) < 0.1 && abs(warm.y - 32.9) < 0.1)
    }

    @Test func mapDotsFollowTheDisplayedPalette() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.dialStep(.fade, steps: 50)
        let dots = ColourMapDot.dots(session.shown, geometry: ColourMapGeometry(size: 236))
        #expect(dots.map(\.colour) == session.shown.displayed.tones.map(\.color))
        #expect(dots.map(\.colour) != session.document!.palette.tones.map(\.color))
        session.dialEnd(.fade)
    }

    // MARK: f) The map image is cached per size and appearance

    @Test func mapImageIsCachedPerSizeAndAppearance() throws {
        let r = ColourMapRenderer()
        let a = try #require(r.image(size: 236, scale: 2, scheme: .dark))
        #expect(a === r.image(size: 236, scale: 2, scheme: .dark))
        #expect(a !== r.image(size: 236, scale: 2, scheme: .light))
        #expect(a !== r.image(size: 200, scale: 2, scheme: .dark))
        #expect(a.width == 472 && a.height == 472)
        #expect(r.count == 3)
    }

    @Test func mapRingIsTheEnginesHueAtItsAngle() {
        // Hue 0 to the right, growing anticlockwise; L 0.76, C 0.13 (the design's five conic stops).
        let rgb = ColourMapRenderer.ringColour(hue: 270)
        let e = OKLCH(L: 0.76, C: 0.13, h: 270).mapped(to: .sRGB).encoded(in: .sRGB)
        #expect(abs(rgb.r - e.r) < 1e-12 && abs(rgb.g - e.g) < 1e-12 && abs(rgb.b - e.b) < 1e-12)
        let g = ColourMapGeometry(size: 236)
        #expect(abs(g.hue(at: CGPoint(x: 118, y: 10)) - 90) < 1e-9)
        #expect(abs(g.hue(at: CGPoint(x: 10, y: 118)) - 180) < 1e-9)
    }
}
