import AppKit
import Foundation
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// The stops bar row on one line: the gradient strip's centre, which the label, both buttons and the Repeat menu
/// share (text by the middle of its x-height). Measured from the views' alignment guides with
/// NSHostingView.fittingSize; no window is put on screen.
@MainActor @Suite struct WallpaperStopsBarAlignmentTests {
    typealias M = KMetrics.Wallpaper

    /// Where `view` puts the row's line, from its own top: beside a reference that hangs `depth` below the line, the
    /// pair is `depth` plus that value tall.
    static func line<V: View>(_ view: V) -> CGFloat {
        let depth: CGFloat = 1000
        let probe = HStack(alignment: .stopsStripCentre, spacing: 0) {
            Color.clear.frame(width: 1, height: depth).alignmentGuide(.stopsStripCentre) { _ in 0 }
            view
        }
        .fixedSize()
        return NSHostingView(rootView: probe).fittingSize.height - depth
    }

    static func height<V: View>(_ view: V) -> CGFloat { NSHostingView(rootView: view.fixedSize()).fittingSize.height }

    /// The optical centre of caption text, from the top of its line box: its first baseline less half the x-height.
    static func textCentre(_ text: String) -> CGFloat {
        let baseline = line(Text(text).textStyle(KType.caption).alignmentGuide(.stopsStripCentre) { $0[.firstTextBaseline] })
        return baseline - KType.caption.nsFont.xHeight / 2
    }

    /// The forms with a stops bar, each in an editor (Tiles with its gradient pattern).
    static func editors(_ env: WallpaperTests.Env) async throws -> [(WallpaperForm, WallpaperEditorModel)] {
        var out: [(WallpaperForm, WallpaperEditorModel)] = []
        for form in WallpaperForm.allCases {
            let (_, _, editor) = try await WallpaperTests.editing(env)
            editor.switchForm(form)
            if form == .tiles {
                editor.apply { r in if case .tiles(var p) = r.formParams { p.pattern = .gradient; r.formParams = .tiles(p) } }
            }
            if editor.recipe.hasStopsBar { out.append((form, editor)) }
        }
        return out
    }

    @Test func theLabelButtonsAndRepeatMenuShareTheStripsCentre() async throws {
        // Each part's line is its own visual centre, so on the row they all sit on the strip's centre.
        for name in ["Stops", "Bands", "Rings", "Stripes"] {
            let label = Self.line(WallpaperStopsBar.label(name))
            #expect(abs(label - Self.textCentre(name)) < 0.5, "\(name): \(label)")
        }
        for (icon, name) in [(TablerIcon.distributeHorizontal, "Distribute evenly"), (.arrowsReverse, "Reverse")] {
            let button = WallpaperStopsBar.button(icon, name) {}
            #expect(abs(Self.line(button) - Self.height(button) / 2) < 0.5, "\(name)")
            #expect(abs(Self.height(button) - M.stopsButton) < 0.5)
        }
        for title in ["Loop", "None", "Mirror", "6×"] {
            let options = [WallpaperStopsBar.RepeatOption(title: title, current: true) { _ in }]
            let menu = WallpaperStopsBar.repeatMenu(options) { _ in }
            let text = "Repeat: " + title
            // The menu is its label's line box, and its line that text's optical centre.
            #expect(abs(Self.height(menu) - Self.height(Text(text).textStyle(KType.caption))) < 0.5, "\(title)")
            #expect(abs(Self.line(menu) - Self.textCentre(text)) < 0.5, "\(title): \(Self.line(menu))")
        }
    }

    @Test func everyStopsBarRowSitsOnItsStripAndKeepsItsHeight() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let editors = try await Self.editors(env)
        #expect(Set(editors.map(\.0)) == [.linear, .radial, .conic, .rings, .stripes, .bands, .flow, .tiles, .dots])
        // The bar's width at the minimum window (the rail) and at the drawn size.
        for width in [CGFloat(712), 1100] {
            for (form, editor) in editors {
                let row = WallpaperStopsBar(editor: editor).frame(width: width)
                // The row's line is the strip's centre (the bar fills the row, top to bottom) ...
                #expect(abs(Self.line(row) - WallpaperStopsBar.stripCentre) < 0.5, "\(form) at \(width)")
                // ... and the row is as tall as before, so nothing below it moves.
                #expect(abs(NSHostingView(rootView: row).fittingSize.height - M.stopsHeight) < 0.5, "\(form) at \(width)")
            }
        }
        #expect(WallpaperStopsBar.stripCentre == M.stopsStripTop + M.stopsStripHeight / 2)
    }
}
