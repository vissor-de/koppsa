import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// The Harmony page's row centred in the height under its header, and the wheel and the controls on one centre line.
/// Offscreen only: the page is laid out in a window that is never shown, and measured through its accessibility
/// frames (the layout's own frames) and its rendered pixels.
@MainActor @Suite(.serialized) struct HarmonyCentreTests {
    typealias P = PanelFitTests
    typealias S = KMetrics.Shell
    typealias M = KMetrics.Harmony

    /// The frames the page reports for its parts (HarmonyPart), in the window's points, top-down.
    @MainActor final class Frames {
        var parts: [String: CGRect] = [:]
        func record(_ part: HarmonyPart, _ frame: CGRect) { parts["\(part)"] = frame }
    }

    struct Measure {
        let header: CGRect, wheel: CGRect, controls: CGRect, panel: CGRect
        var row: CGRect { wheel.union(controls) }
        var above: CGFloat { row.minY - (header.maxY + M.gap) }
        var below: CGFloat { panel.maxY - row.maxY }
    }

    static func measure(_ screen: HarmonyFixTests.Offscreen, _ frames: Frames, size: CGSize) async throws
        -> (Measure, HarmonyFixTests.Shot) {
        screen.resize(size)
        let shot = await screen.shot()
        let header = try #require(frames.parts["header"]), wheel = try #require(frames.parts["wheel"])
        let controls = try #require(frames.parts["controls"])
        let content = ShellLayout.mainContentSize(window: size)
        let panel = CGRect(x: size.width - S.gap - S.mainPadding - content.width, y: S.toolbarHeight + S.mainPadding,
                           width: content.width, height: content.height)
        return (Measure(header: header, wheel: wheel, controls: controls, panel: panel), shot)
    }

    @Test func theRowIsCentredUnderTheHeaderAtEverySize() async throws {
        let services = try P.services()
        let session = PaletteSession()
        session.destination = .harmony
        let frames = Frames()
        let view = HarmonyFixTests.shell(session, services)
            .environment(\.harmonyFrames, { part, frame in frames.record(part, frame) })
        let screen = HarmonyFixTests.Offscreen(view, size: P.minimum)
        for size in P.windows {
            let (m, shot) = try await Self.measure(screen, frames, size: size)
            print("CENTRE \(size): above \(m.above) below \(m.below) wheel \(m.wheel) controls \(m.controls) header \(m.header)")
            // The header stays at the top of the panel.
            #expect(abs(m.header.minY - m.panel.minY) <= 1, "\(size): header at \(m.header.minY)")
            if m.row.height > m.panel.maxY - (m.header.maxY + M.gap) + 0.5 {
                // Taller than the room under the header (screen 12b's card at the minimum window): nothing centres,
                // the row starts under the header and the page scrolls as one.
                #expect(abs(m.above) <= 0.5, "\(size): above \(m.above)")
            } else {
                // Equal space above and below the row.
                #expect(m.above >= 0 && m.below >= 0, "\(size): above \(m.above), below \(m.below)")
                #expect(abs(m.above - m.below) <= 1, "\(size): above \(m.above), below \(m.below)")
                #expect(m.row.maxY <= m.panel.maxY + 0.5, "\(size): row \(m.row)")
            }
            // The wheel and the controls on one centre line.
            #expect(abs(m.wheel.midY - m.controls.midY) <= 1, "\(size): wheel \(m.wheel.midY), controls \(m.controls.midY)")
            // Nothing past the panel.
            #expect(m.row.minX >= m.panel.minX - 0.5 && m.row.maxX <= m.panel.maxX + 0.5, "\(size): row \(m.row)")
            #expect(m.header.maxY + M.gap <= m.row.minY + 0.5, "\(size): row \(m.row)")
            // The drawn ring is the wheel's frame: square, whole, where the layout put it.
            var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
            for y in 0..<shot.rep.pixelsHigh {
                for x in Int(m.wheel.minX * shot.scale) - 8..<Int((m.wheel.maxX + M.rowGap / 2) * shot.scale)
                where shot.chroma(x, y) > 0.2 {
                    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                }
            }
            let ring = CGRect(x: CGFloat(minX) / shot.scale, y: CGFloat(minY) / shot.scale,
                              width: CGFloat(maxX - minX + 1) / shot.scale, height: CGFloat(maxY - minY + 1) / shot.scale)
            #expect(abs(ring.width - ring.height) <= 2 && abs(ring.midY - m.wheel.midY) <= 1.5
                    && ring.minY >= m.panel.minY, "\(size): ring \(ring), wheel \(m.wheel)")
            // The wheel sizing rule (d5aca9b) holds: never more than twice its drawn size.
            #expect(m.wheel.width <= KHarmonyWheel.Geometry.door(diameter: 2 * KMetrics.HarmonyWheel.designDiameter).size + 0.5)
        }
    }

    @Test func pastWhatFitsTheRowStaysUnderTheHeader() {
        // No height (the page scrolling as one) or less than the row needs: the row starts under the header.
        #expect(HarmonyPageLayout.rowY(height: nil, header: 60, row: 500) == 60 + M.gap)
        #expect(HarmonyPageLayout.rowY(height: 400, header: 60, row: 500) == 60 + M.gap)
        // With room: equal space above and below.
        let y = HarmonyPageLayout.rowY(height: 900, header: 60, row: 500)
        #expect(y - (60 + M.gap) == 900 - (y + 500))
    }
}
