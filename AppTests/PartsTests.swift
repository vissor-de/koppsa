import CoreGraphics
import Foundation
import KoppsaColor
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// H1b: dials, tracks and the harmony wheel.
@Suite struct PartsTests {
    private static func commits(_ events: [KValueModel.Event]) -> [Double] {
        events.compactMap { if case .commit(let v) = $0 { v } else { nil } }
    }

    private static func run(_ model: inout KValueModel, _ inputs: [KValueModel.Input]) -> [KValueModel.Event] {
        inputs.flatMap { model.handle($0) }
    }

    // MARK: a) Dial logic

    @Test func moodDialsTakeRangeAndZeroFromTheEngine() {
        for dial in DialState.Dial.allCases {
            let spec = KDialSpec.mood(dial)
            #expect(spec.range == dial.range)
            #expect(spec.zero == dial.neutral)
            #expect(spec.step == (dial.range.upperBound - dial.range.lowerBound) / 100)
        }
        #expect(KDialSpec.mood(.temperature).format.string(0.24) == "+0.24")
        #expect(KDialSpec.mood(.temperature).format.string(0) == "+0.00")
        #expect(KDialSpec.mood(.temperature).format.string(-0.0001) == "+0.00")
        #expect(KDialSpec.mood(.temperature).format.string(-0.3) == "-0.30")
        #expect(KDialSpec.mood(.chroma).format.string(0.122) == "0.122")
        #expect(KDialSpec.mood(.contrast).format.string(0.71) == "0.71")
        #expect(KDialSpec.mood(.fade).format.string(0) == "0.00")
        #expect(KDialSpec.hue.format.string(266) == "266.0°")
        #expect(KDialSpec.stretch.format.string(1) == "1.00×")
    }

    @Test func keyboardStepsByTheStep() {
        var m = KDialSpec.mood(.temperature).model(0)
        let events = Self.run(&m, [.keyStep(1), .keyStep(1), .keyStep(1), .keyStep(-1)])
        #expect(abs(m.value - 0.04) < 1e-12)
        #expect(events.count == 4)
        #expect(Self.commits(events).isEmpty)
        var fade = KDialSpec.mood(.fade).model(0.5)
        _ = fade.handle(.keyStep(1))
        #expect(abs(fade.value - 0.51) < 1e-12)
    }

    @Test func doubleClickResetsToZero() {
        var m = KDialSpec.mood(.contrast).model(0.71)
        let events = m.handle(.reset)
        #expect(m.value == 0)
        #expect(events == [.change(0), .commit(0)])
        // Already at zero: nothing to report.
        #expect(m.handle(.reset).isEmpty)
    }

    @Test func valuesClampToTheEngineRange() {
        var m = KDialSpec.mood(.temperature).model(0.99)
        _ = Self.run(&m, [.keyStep(1), .keyStep(1), .keyStep(1)])
        #expect(m.value == 1)
        var fade = KDialSpec.mood(.fade).model(0)
        #expect(fade.handle(.keyStep(-1)).isEmpty)
        #expect(fade.value == 0)
        var drag = KDialSpec.mood(.chroma).model(0)
        _ = Self.run(&drag, [.dragBegan, .dragBy(fraction: -5), .dragEnded])
        #expect(drag.value == -1)
        #expect(KDialSpec.mood(.fade).model(3).value == 1)
        var sync = KDialSpec.mood(.contrast).model(0)
        sync.sync(-7)
        #expect(sync.value == -1)
    }

    @Test func oneCommitPerDragKeyOrScrollRun() {
        var m = KDialSpec.mood(.temperature).model(0)
        var events = Self.run(&m, [.dragBegan] + Array(repeating: .dragBy(fraction: 0.01), count: 10) + [.dragEnded])
        #expect(Self.commits(events).count == 1)
        #expect(events.filter { if case .change = $0 { true } else { false } }.count == 10)
        #expect(abs(Self.commits(events)[0] - 0.2) < 1e-9)

        events = Self.run(&m, [.keyStep(1), .keyStep(1), .keyStep(1), .keyRunEnded])
        #expect(Self.commits(events).count == 1)

        events = Self.run(&m, [.scroll(steps: 0.5), .scroll(steps: 0.5), .scroll(steps: 1), .scrollEnded])
        #expect(Self.commits(events).count == 1)

        // A run that ends where it began commits nothing; an end without a run does nothing.
        events = Self.run(&m, [.dragBegan, .dragBy(fraction: 0.1), .dragBy(fraction: -0.1), .dragEnded, .dragEnded])
        #expect(Self.commits(events).isEmpty)
        // A stepper press or VoiceOver step is a run of its own.
        events = Self.run(&m, [.step(1), .step(1)])
        #expect(Self.commits(events).count == 2)
    }

    @Test func circularDragFollowsTheAngle() {
        let c = CGPoint(x: 44, y: 44)
        // From the top to the right is a quarter turn: 90 of the 270 degrees.
        let f = KDialGeometry.dragFraction(from: CGPoint(x: 44, y: 4), to: CGPoint(x: 84, y: 44), centre: c)
        #expect(abs(f - 1.0 / 3) < 1e-12)
        // Across the bottom gap the shorter way round.
        let back = KDialGeometry.dragFraction(from: CGPoint(x: 10, y: 80), to: CGPoint(x: 78, y: 80), centre: c)
        #expect(back < 0)
        // Next to the centre: no movement.
        #expect(KDialGeometry.dragFraction(from: CGPoint(x: 45, y: 44), to: CGPoint(x: 43, y: 44), centre: c) == 0)
    }

    @Test func dialGeometryMatchesTheDesign() {
        // Controls, Temperature +0.24 on a 104 px dial: 23 ticks lit, the dot at (72.06, 20.39).
        let t = KDialGeometry(size: 104, fraction: (0.24 + 1) / 2)
        #expect(t.litTicks == 23)
        #expect(abs(t.dot.x - 72.06) < 0.01 && abs(t.dot.y - 20.39) < 0.01)
        // Fade 0.00 on an 88 px dial: one tick lit, no arc, the dot at the start (21.60, 66.40).
        let f = KDialGeometry(size: 88, fraction: 0)
        #expect(f.litTicks == 1 && !f.showsArc)
        #expect(abs(f.dot.x - 21.60) < 0.01 && abs(f.dot.y - 66.40) < 0.01)
        // A long tick on a 104 px dial: 46.28 to 50.96 from the centre.
        let tick = KDialGeometry(size: 104, fraction: 0).tick(0)
        #expect(tick.major)
        #expect(abs(hypot(tick.from.x - 52, tick.from.y - 52) - 46.28) < 0.01)
        #expect(abs(hypot(tick.to.x - 52, tick.to.y - 52) - 50.96) < 0.01)
    }

    // MARK: b) Lightness track

    @Test func trackPositionAndLightnessAreExactAtEndsAndMiddle() {
        let g = KTrackGeometry(width: 300, range: 0...1)
        #expect(g.x(0) == 10)
        #expect(g.x(1) == 290)
        #expect(g.x(0.5) == 150)
        #expect(g.value(at: 10) == 0)
        #expect(g.value(at: 290) == 1)
        #expect(g.value(at: 150) == 0.5)
        for v in [0.0, 0.5, 1.0] { #expect(g.value(at: g.x(v)) == v) }
        let hue = KTrackGeometry(width: 300, range: 0...360)
        #expect(hue.x(180) == 150)
        #expect(hue.value(at: 150) == 180)
        #expect(hue.value(at: 10) == 0 && hue.value(at: 290) == 360)
    }

    @Test func arrowKeysMoveOnlyTheSelectedMarker() throws {
        let tones = GalleryTones.track(.lightness)
        #expect(tones.count == 5)
        var m = KTrackModel(spec: KTrackAxis.lightness.spec, tones: tones, selection: "fuji")
        let before = m.values
        let events = [KTrackModel.Input.keyStep(1), .keyStep(1), .keyRunEnded].flatMap { m.handle($0) }
        for t in tones where t.id != "fuji" { #expect(m.values[t.id] == before[t.id]) }
        let fuji = try #require(before["fuji"])
        #expect(abs((m.values["fuji"] ?? 0) - (fuji + 0.02)) < 1e-12)
        #expect(events.filter { if case .commit = $0 { true } else { false } }.count == 1)
        #expect(events.allSatisfy {
            switch $0 {
            case .change(let id, _), .commit(let id, _): id == "fuji"
            }
        })

        // Selecting another tone moves that one only.
        _ = m.handle(.select("night"))
        let afterFuji = m.values
        _ = [KTrackModel.Input.keyStep(-1), .keyRunEnded].flatMap { m.handle($0) }
        for t in tones where t.id != "night" { #expect(m.values[t.id] == afterFuji[t.id]) }
        #expect(m.values["night"] != afterFuji["night"])

        // No selection: arrows do nothing.
        var none = KTrackModel(spec: KTrackAxis.lightness.spec, tones: tones, selection: nil)
        #expect(none.handle(.keyStep(1)).isEmpty)
    }

    @Test func draggingAMarkerSelectsItAndCommitsOnce() {
        var m = KTrackModel(spec: KTrackAxis.lightness.spec, tones: GalleryTones.track(.lightness), selection: "fuji")
        let events = [KTrackModel.Input.dragBegan("reed"), .dragTo(fraction: 0.5), .dragTo(fraction: 0.55), .dragEnded]
            .flatMap { m.handle($0) }
        #expect(m.selection == "reed")
        #expect(m.values["reed"] == 0.55)
        #expect(events == [.change("reed", 0.5), .change("reed", 0.55), .commit("reed", 0.55)])
    }

    // MARK: c) Wheel

    private static func pixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> (r: Int, g: Int, b: Int, a: Int) {
        let data = try #require(image.dataProvider?.data)
        let bytes = try #require(CFDataGetBytePtr(data))
        let o = y * image.bytesPerRow + x * 4
        return (Int(bytes[o]), Int(bytes[o + 1]), Int(bytes[o + 2]), Int(bytes[o + 3]))
    }

    @Test(arguments: [0.0, 45.3, 90.0, 137.5, 180.0, 212.25, 266.0, 300.0, 359.6])
    func wheelPixelsMatchTheEngine(hue: Double) throws {
        let scale: CGFloat = 2
        let image = try #require(KWheelRenderer.shared.ring(diameter: KMetrics.Wheel.size, scale: scale, scheme: .dark))
        #expect(image.width == 600 && image.height == 600)
        #expect(image.bitsPerPixel == 32 && image.alphaInfo == .premultipliedLast)
        // A pixel on the middle of the ring at this hue.
        let a = hue * .pi / 180
        let r = KMetrics.Wheel.handleRadius * scale
        let x = Int((300 + r * sin(a)).rounded(.down)), y = Int((300 - r * cos(a)).rounded(.down))
        let p = try Self.pixel(image, x, y)
        #expect(p.a == 255)
        let atPixel = KWheelRenderer.hue(at: CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5), centre: CGPoint(x: 300, y: 300))
        let e = KWheelRenderer.colour(hue: atPixel)
        let expected = [e.r, e.g, e.b].map { Int(($0 * 255).rounded()) }
        #expect(abs(p.r - expected[0]) <= 1, "r \(p.r) vs \(expected[0]) at \(atPixel)°")
        #expect(abs(p.g - expected[1]) <= 1, "g \(p.g) vs \(expected[1]) at \(atPixel)°")
        #expect(abs(p.b - expected[2]) <= 1, "b \(p.b) vs \(expected[2]) at \(atPixel)°")
    }

    @Test func wheelLeavesTheMiddleAndCornersEmpty() throws {
        let image = try #require(KWheelRenderer.shared.ring(diameter: KMetrics.Wheel.size, scale: 2, scheme: .dark))
        #expect(try Self.pixel(image, 300, 300).a == 0)
        #expect(try Self.pixel(image, 2, 2).a == 0)
    }

    @Test func wheelCacheReturnsTheSameImage() throws {
        let r = KWheelRenderer()
        let a = try #require(r.ring(diameter: 300, scale: 2, scheme: .dark))
        let b = r.ring(diameter: 300, scale: 2, scheme: .dark)
        #expect(a === b)
        let light = r.ring(diameter: 300, scale: 2, scheme: .light)
        #expect(light !== a)
        #expect(r.ring(diameter: 300, scale: 2, scheme: .light) === light)
        #expect(r.ring(diameter: 300, scale: 1, scheme: .dark) !== a)
    }

    @Test func harmonyHandlesFollowTheEngine() {
        var m = KHarmonyWheelModel(baseHue: 266, stretch: 1, structure: .triad)
        #expect(m.handleHues == [266, 26, 146])
        m.drag(handle: 1, to: 266 + 132)
        #expect(abs(m.stretch - 1.1) < 1e-9)
        m.drag(handle: 1, to: 0)
        #expect(HarmonySettings.stretchRange.contains(m.stretch))
        m.turn(by: 100)
        #expect(m.baseHue == 6)
    }

    // MARK: d) Performance

    @Test func wheelRendersUnder30ms() {
        _ = KWheelRenderer.render(diameter: KMetrics.Wheel.size, scale: 2, inner: KMetrics.Wheel.ringInner)
        var times: [Double] = []
        for _ in 0..<5 {
            let t0 = DispatchTime.now().uptimeNanoseconds
            _ = KWheelRenderer.render(diameter: KMetrics.Wheel.size, scale: 2, inner: KMetrics.Wheel.ringInner)
            times.append(Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6)
        }
        print("wheel render 300 pt at 2x (ms): \(times.map { String(format: "%.2f", $0) }.joined(separator: ", "))")
        #expect(times.allSatisfy { $0 < 30 }, "\(times)")
    }

    @Test func dialChangeAndRedrawUnder1ms() {
        var m = KDialSpec.mood(.temperature).model(-1)
        let n = 1000
        var sink = 0.0
        let t0 = DispatchTime.now().uptimeNanoseconds
        for i in 0..<n {
            _ = m.handle(.keyStep(i % 200 < 100 ? 1 : -1))
            let g = KDialGeometry(size: KMetrics.Dial.board, fraction: m.fraction)
            for t in 0..<KMetrics.Dial.tickCount { sink += g.tick(t).to.x }
            let track = g.arc(from: KMetrics.Dial.startAngle, to: KMetrics.Dial.startAngle + KMetrics.Dial.sweep,
                              radius: g.trackRadius)
            let arc = g.arc(from: KMetrics.Dial.startAngle, to: g.valueAngle, radius: g.trackRadius)
            sink += KDialGeometry.boxGradient(arc).end.x + Double(track.count + g.litTicks) + g.dot.y
            sink += Double(KDialSpec.mood(.temperature).format.string(m.value).count)
        }
        let perChange = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6 / Double(n)
        print("dial value change and model redraw (ms each): \(String(format: "%.4f", perChange)) (\(sink > 0))")
        #expect(perChange < 1, "\(perChange) ms")
    }
}
