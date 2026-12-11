import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Screen 12b: the redesigned wheel and the controls card. Offscreen only: views are rendered and measured in
/// windows that are never shown.
@MainActor @Suite(.serialized) struct Harmony12bTests {
    typealias P = PanelFitTests
    typealias S = KMetrics.Shell
    typealias M = KMetrics.Harmony
    typealias W = KMetrics.HarmonyWheel
    typealias G = KHarmonyWheel.Geometry
    typealias Offscreen = HarmonyFixTests.Offscreen
    typealias Shot = HarmonyFixTests.Shot

    /// The wheel alone on black, its slot `geometry.size` square, at `backing` pixels per point.
    static func wheel(_ geometry: G, baseHue: Double, colours: [RGBA] = [], backing: CGFloat) async -> Shot {
        var model = KHarmonyWheelModel(baseHue: baseHue, stretch: 1, structure: .triad)
        let view = KHarmonyWheel(model: Binding(get: { model }, set: { model = $0 }), handleColours: colours,
                                 geometry: geometry)
            .environment(\.displayScale, backing)
            .environment(\.colorScheme, .dark)
            .frame(width: geometry.size, height: geometry.size)
            .background(Color.black)
        let screen = Offscreen(view, size: CGSize(width: geometry.size, height: geometry.size))
        return await screen.shot(scale: backing)
    }

    // MARK: The wheel

    @Test func theDesignsWheelIsD500WithItsLabelsInItsSlot() {
        let g = G.doorDesign
        #expect(g.diameter == 500 && g.handleRadius == 186 && g.baseHandle == 42 && g.handle == 32)
        // The slot holds the outer hairline, the handles with their halos and the labels; the wheel's centre is
        // the slot's.
        let reach = g.doorReach
        #expect(reach.width <= g.size / 2 + 0.001 && reach.height <= g.size / 2 + 0.001)
        #expect(reach.width >= W.labelRadius + G.labelWidth - 0.001, "the 270° label counts")
        // Fitting a slot gives the largest wheel whose drawing fits it.
        for side in [CGFloat(400), 544, 700, 1100] {
            let fitted = G.door(fitting: side)
            #expect(fitted.size <= side + 0.001 && G.door(diameter: fitted.diameter + 1).size > side, "\(side)")
        }
    }

    /// No line crosses a degree label: each label's box lies outside the outer hairline and the ticks, at every
    /// wheel size the row gives.
    @Test(arguments: [CGFloat(400), 478, 500, 760, 1000])
    func noLineCrossesALabel(diameter: CGFloat) {
        let g = G.door(diameter: diameter)
        let outer = g.r(W.outerHairline) + W.hairline / 2
        let h = G.labelHeight
        // 0 and 180, centred on r 248: their near edge; 90 and 270, starting at r 248.
        #expect(g.r(W.labelRadius) - h / 2 > outer, "\(diameter)")
        #expect(g.r(W.labelRadius) > outer, "\(diameter)")
    }

    /// The ring's outer edge goes from its colour to the ground within 2 pixels at 1x and 2x, at the design's D and
    /// at the larger sizes the row gives.
    @Test(arguments: [CGFloat(1), 2])
    func theWheelIsSharpAtItsShownSize(backing: CGFloat) async {
        for d in [CGFloat(500), 760, 1000] {
            let g = G.door(diameter: d)
            let shot = await Self.wheel(g, baseHue: 45, backing: backing)
            let centre = CGPoint(x: g.size / 2, y: g.size / 2)
            let radius = g.r(W.ringOuter)
            // Away from the handles (45, 165, 285) and the labels.
            for angle in [3.0, 93, 213, 333] {
                let w = Self.edgeWidth(shot, centre: centre, radius: radius, angle: angle, reach: 4)
                #expect(w <= 2, "\(backing)x, D \(d): edge \(w) px wide at \(angle) degrees")
            }
        }
    }

    static func edgeWidth(_ shot: Shot, centre: CGPoint, radius: CGFloat, angle: Double, reach: CGFloat) -> Int {
        let a = angle * .pi / 180
        func at(_ r: CGFloat) -> (Double, Double, Double) {
            let c = shot.colour(Int(((centre.x + r * CGFloat(sin(a))) * shot.scale).rounded(.down)),
                                Int(((centre.y - r * CGFloat(cos(a))) * shot.scale).rounded(.down)))
            return (c.r, c.g, c.b)
        }
        func distance(_ p: (Double, Double, Double), _ q: (Double, Double, Double)) -> Double {
            ((p.0 - q.0) * (p.0 - q.0) + (p.1 - q.1) * (p.1 - q.1) + (p.2 - q.2) * (p.2 - q.2)).squareRoot()
        }
        let inside = at(radius - reach - 0.5), outside = at(radius + reach + 0.5)
        let span = distance(inside, outside)
        var between = 0
        var r = radius - reach
        while r <= radius + reach {
            let c = at(r)
            if distance(c, inside) > 0.2 * span && distance(c, outside) > 0.2 * span { between += 1 }
            r += 1 / shot.scale
        }
        return between
    }

    /// The handles show their tone's colour (never grey), and nothing joins them: the middle of each chord between
    /// two handles is the disc, not a line in a handle's colour.
    @Test func handlesShowTheirTonesAndNothingJoinsThem() async throws {
        let colours = [RGBA(0x7290d6), RGBA(0xcd766e), RGBA(0x63a469)]
        let g = G.doorDesign
        for backing in [CGFloat(1), 2] {
            let shot = await Self.wheel(g, baseHue: 266, colours: colours, backing: backing)
            let c = CGPoint(x: g.size / 2, y: g.size / 2)
            let hues = KHarmonyWheelModel(baseHue: 266, stretch: 1, structure: .triad).handleHues
            func at(_ hue: Double, _ r: CGFloat) -> CGPoint {
                let a = hue * .pi / 180
                return CGPoint(x: c.x + r * CGFloat(sin(a)), y: c.y - r * CGFloat(cos(a)))
            }
            for i in 1..<hues.count {
                // A non-base handle's centre is its tone.
                let p = at(hues[i], g.handleRadius)
                let px = shot.colour(Int(p.x * shot.scale), Int(p.y * shot.scale))
                let want = colours[i]
                #expect(abs(px.r * 255 - Double(want.r)) <= 6 && abs(px.g * 255 - Double(want.g)) <= 6
                        && abs(px.b * 255 - Double(want.b)) <= 6, "\(backing)x handle \(i): \(px)")
                #expect(shot.chroma(Int(p.x * shot.scale), Int(p.y * shot.scale)) > 0.15, "never grey")
            }
            for i in hues.indices {
                let a = at(hues[i], g.handleRadius), b = at(hues[(i + 1) % hues.count], g.handleRadius)
                let mid = CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                for dx in -2...2 {
                    let x = Int((mid.x + CGFloat(dx)) * shot.scale), y = Int(mid.y * shot.scale)
                    #expect(shot.chroma(x, y) < 0.08, "\(backing)x: colour on the chord \(i) at \(mid)")
                }
            }
        }
        // Source: the drawing strokes spokes from the disc out, never a path from handle to handle.
        let source = try Group19Tests.source("App/DesignSystem/Wheels/KHarmonyWheel.swift")
        let drawing = try #require(source.components(separatedBy: "struct KHarmonyDoorWheelDrawing").last)
        #expect(drawing.contains("spoke.move(to: point(hue, disc))"))
        #expect(!drawing.contains("closeSubpath") && !drawing.contains("addLines("))
        #expect(!drawing.contains(".shadow("))
    }

    // MARK: The card

    @Test func theCardsSwatchesShowTheirHexInReadableInk() {
        let tones = [OKLCH(L: 0.96, C: 0.01, h: 266), OKLCH(L: 0.66, C: 0.11, h: 266), OKLCH(L: 0.7, C: 0.1, h: 26),
                     OKLCH(L: 0.75, C: 0.1, h: 146), OKLCH(L: 0.2, C: 0.03, h: 266)]
        for i in tones.indices {
            let ink = HarmonyResultSwatches.ink(i, tones)
            let best = tones.map { WCAG.ratio($0, tones[i]) }.max() ?? 0
            #expect(WCAG.ratio(ink, tones[i]) == best)
        }
        #expect(HarmonyResultSwatches.hex(OKLCH(L: 1, C: 0, h: 0)) == "#ffffff")
    }

    @Test func theRowFollowsTheDesignAt1440AndShrinksInStep() {
        // Screen 12b's 1440 x 900: the card 536 and the gap 80; the minimum window: 440 and 48.
        let design = HarmonyRowLayout.designWidth, narrow = HarmonyRowLayout.narrowWidth
        let at1440 = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: design, height: 692), cardLeast: 0)
        #expect(at1440.card == M.cardWidth && at1440.gap == M.wheelGap)
        let atMin = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: narrow, height: 552), cardLeast: 0)
        #expect(atMin.card == M.cardMinWidth && atMin.gap == M.wheelGapMin)
        // Never under what the card's content needs.
        let tight = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: narrow, height: 552), cardLeast: 470)
        #expect(tight.card == 470)
        // Wider: the card stays 536, the gap 80, the wheel up to twice its drawn D.
        let wide = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: 2200, height: 1300), cardLeast: 0)
        #expect(wide.card == M.cardWidth && wide.gap == M.wheelGap && wide.diameter == 2 * W.designDiameter)
    }

    // MARK: Fit at every size (offscreen, the whole page)

    struct Measured {
        let wheel: CGRect, card: CGRect, panel: CGRect, header: CGRect, shot: Shot
        let parts: HarmonyRowLayout.Parts
        /// The row is taller than the height under the header: the page scrolls as one.
        var scrolls: Bool { header.height + M.gap + max(wheel.height, card.height) > panel.height + 0.5 }
    }

    static func measure(size: CGSize, baseHue: Double, structure: HarmonyStructure = .triad) async throws -> Measured {
        let services = try P.services()
        let session = PaletteSession()
        session.destination = .harmony
        let harmony = HarmonyDoorModel(moods: services.topicData.map(HarmonyMood.drawn(from:)) ?? [])
        harmony.setWheel(KHarmonyWheelModel(baseHue: baseHue, stretch: 1, structure: structure))
        let frames = HarmonyCentreTests.Frames()
        let view = ShellView(session: session, sidebar: SidebarModel(), start: StartModel(), topic: nil, library: nil,
                             image: nil, seed: SeedDoorModel(), harmony: harmony, yourLibrary: nil)
            .environment(services)
            .environment(\.colorScheme, .dark)
            .environment(\.harmonyFrames, { part, frame in frames.record(part, frame) })
        let screen = Offscreen(view, size: size)
        let shot = await screen.shot()
        let wheel = try #require(frames.parts["wheel"]), card = try #require(frames.parts["controls"])
        let content = ShellLayout.mainContentSize(window: size)
        let panel = CGRect(x: size.width - S.gap - S.mainPadding - content.width, y: S.toolbarHeight + S.mainPadding,
                           width: content.width, height: content.height)
        let header = try #require(frames.parts["header"])
        let parts = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: content.width,
                                                                      height: content.height - header.height - M.gap),
                                           cardLeast: 0)
        return Measured(wheel: wheel, card: card, panel: panel, header: header, shot: shot, parts: parts)
    }

    /// At each window size, with handles at their extremes (pointing up, right toward the card, and down), the
    /// wheel's whole drawing (ring, hairlines, labels, handles, halos) stays inside its slot, and the card's
    /// content fits it.
    @Test func theWheelsWholeDrawingStaysInItsSlot() async throws {
        for size in P.windows {
            for baseHue in [0.0, 90, 180] {
                let m = try await Self.measure(size: size, baseHue: baseHue)
                print("12B \(size) hue \(baseHue): slot \(m.wheel), card \(m.card)")
                // The slot inside the panel, the card right of it.
                #expect(m.wheel.minX >= m.panel.minX - 0.5 && m.wheel.minY >= m.panel.minY - 0.5, "\(size)")
                #expect(m.card.maxX <= m.panel.maxX + 0.5, "\(size)")
                if m.scrolls {
                    // Taller than the room under the header: the row starts under it and the page scrolls as one.
                    #expect(abs(min(m.wheel.minY, m.card.minY) - (m.header.maxY + M.gap)) <= 0.5, "\(size)")
                } else {
                    #expect(m.card.maxY <= m.panel.maxY + 0.5 && m.wheel.maxY <= m.panel.maxY + 0.5, "\(size)")
                }
                // Ink (anything light or coloured) in the slot's band: none left of the slot, none between the
                // slot and the card, none above or below the slot.
                let shot = m.shot
                func ink(_ x: Int, _ y: Int) -> Bool { shot.luminance(x, y) > 0.3 || shot.chroma(x, y) > 0.2 }
                let y0 = Int(m.wheel.minY * shot.scale), y1 = Int(m.wheel.maxY * shot.scale)
                var stray: [String] = []
                for y in stride(from: y0, to: y1, by: 1) {
                    for x in Int(m.panel.minX * shot.scale)..<Int((m.wheel.minX - 0.5) * shot.scale) where ink(x, y) {
                        stray.append("left \(x),\(y)")
                    }
                    for x in Int((m.wheel.maxX + 0.5) * shot.scale)..<Int((m.card.minX - 0.5) * shot.scale) where ink(x, y) {
                        stray.append("gap \(x),\(y)")
                    }
                }
                for y in [Int((m.wheel.minY - 1) * shot.scale), Int((m.wheel.maxY + 1) * shot.scale)] {
                    for x in Int(m.wheel.minX * shot.scale)..<Int(m.wheel.maxX * shot.scale) where ink(x, y) {
                        stray.append("edge \(x),\(y)")
                    }
                }
                #expect(stray.isEmpty, "\(size) hue \(baseHue): \(stray.count) pixels outside the slot, \(stray.prefix(4))")
                // The ring itself whole and centred in the slot.
                var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
                for y in y0..<y1 {
                    for x in Int(m.wheel.minX * shot.scale)..<Int(m.wheel.maxX * shot.scale)
                    where shot.chroma(x, y) > 0.2 && shot.luminance(x, y) > 0.45 {
                        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                    }
                }
                let ring = CGRect(x: CGFloat(minX) / shot.scale, y: CGFloat(minY) / shot.scale,
                                  width: CGFloat(maxX - minX + 1) / shot.scale, height: CGFloat(maxY - minY + 1) / shot.scale)
                #expect(abs(ring.midX - m.wheel.midX) <= 1.5 && abs(ring.midY - m.wheel.midY) <= 1.5, "\(size): ring \(ring)")
            }
        }
    }

    /// The card's content fits it without truncating: the segmented control's labels and each hex.
    @Test func theCardsContentFitsWithoutTruncation() async throws {
        let segmented = NSHostingView(rootView: KSegmented("Structure", selection: .constant(HarmonyStructure.triad),
                                                           options: HarmonyDoorModel.structures.map { ($0, HarmonyDoorModel.label($0)) },
                                                           fills: true))
            .fittingSize.width
        for size in P.windows {
            let m = try await Self.measure(size: size, baseHue: 266)
            let inner = m.card.width - 2 * HarmonyCardMetrics.forWindow(height: size.height).padding
            #expect(segmented <= inner + 0.5, "\(size): the labels need \(segmented), the card gives \(inner)")
            let swatch = (inner - 4 * SwatchStripLayout.gap) / 5
            #expect(KType.monoKey.width("#eff2f9") + M.resultHexInset <= swatch, "\(size): swatch \(swatch)")
            print("12B card \(size): \(m.card.width) x \(m.card.height), wheel slot \(m.wheel.width), D \(G.door(fitting: m.wheel.width).diameter), gap \(m.card.minX - (m.wheel.midX + G.door(fitting: m.wheel.width).diameter / 2))")
        }
    }

    // MARK: Compact card below 900 pt

    @Test func theCardIsCompactBelow900AndAsDrawnFrom900Up() {
        #expect(HarmonyCardMetrics.forWindow(height: 760) == .compact)
        #expect(HarmonyCardMetrics.forWindow(height: 899.5) == .compact)
        #expect(HarmonyCardMetrics.forWindow(height: 900) == .regular)
        #expect(HarmonyCardMetrics.forWindow(height: nil) == .regular)
        #expect(HarmonyCardMetrics.compact == HarmonyCardMetrics(padding: 22, gap: 14, resultHeight: 64))
        #expect(HarmonyCardMetrics.regular == HarmonyCardMetrics(padding: 28, gap: 20, resultHeight: 92))
    }

    /// At the minimum window the row fits under the header without scrolling, centred; from 900 up the sizes are
    /// screen 12b's as committed in 75e7d3c.
    @Test func theRowFitsTheMinimumWindowAndLargerSizesAreUnchanged() async throws {
        for size in P.windows {
            let m = try await Self.measure(size: size, baseHue: 266)
            let room = m.panel.maxY - (m.header.maxY + M.gap)
            let row = m.wheel.union(m.card)
            let above = row.minY - (m.header.maxY + M.gap), below = m.panel.maxY - row.maxY
            print("COMPACT \(size): card \(m.card.width) x \(m.card.height), wheel slot \(m.wheel.width), room \(room), above \(above) below \(below)")
            #expect(!m.scrolls, "\(size): the row (\(row.height)) is taller than the room (\(room))")
            #expect(abs(above - below) <= 1 && above >= 0, "\(size): above \(above), below \(below)")
            #expect(abs(m.wheel.midY - m.card.midY) <= 1, "\(size)")
            switch size.height {
            case 760:
                #expect(m.card.height < 574 && m.card.height <= room, "\(size): card \(m.card.height)")
            default:
                // 75e7d3c: the card 536 x 574; the wheel's slot 518.208 at 1440, 1040 at 2500.
                #expect(abs(m.card.width - 536) < 0.01 && abs(m.card.height - 574) < 0.01, "\(size): card \(m.card)")
                let slot: CGFloat = size.width == 1440 ? 518.208 : 1040
                #expect(abs(m.wheel.width - slot) < 0.01, "\(size): slot \(m.wheel.width)")
            }
        }
    }
}
