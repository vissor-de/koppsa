import AppKit
import ImageIO
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// F1: the app icon is in the bundle, and fixed-size drawn elements fit their area at every window size from the
/// minimum up. Sizes are measured with NSHostingView.fittingSize; no window is put on screen.
@MainActor @Suite struct FitTests {
    typealias W = KMetrics.Window

    /// The window sizes checked: the minimum, the rail's edge either side, the drawn size and larger.
    static let windows: [CGSize] = [CGSize(width: 1200, height: 760), CGSize(width: 1319, height: 760),
                                    CGSize(width: 1320, height: 760), CGSize(width: 1440, height: 760),
                                    CGSize(width: 1200, height: 900), CGSize(width: 1440, height: 900),
                                    CGSize(width: 1920, height: 1080)]

    // MARK: 1. App icon

    @Test func theAppIconIsInTheBundle() throws {
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleIconName") as? String == "AppIcon")
        let url = try #require(Bundle.main.url(forResource: "AppIcon", withExtension: "icns"))
        #expect(CGImageSourceCreateWithURL(url as CFURL, nil).map(CGImageSourceGetCount) ?? 0 > 0)
        // The catalog's AppIcon, compiled from AppIcon.icon, carries the sizes up to 1024 px.
        let icon = try #require(NSImage(named: "AppIcon"))
        let widths = Set(icon.representations.map(\.pixelsWide))
        #expect(widths.isSuperset(of: [256, 512, 1024]))
    }

    /// The compiled 1024 icon, drawn into a bitmap: no window.
    static func iconPixels() throws -> NSBitmapImageRep {
        let icon = try #require(NSImage(named: "AppIcon"))
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = NSSize(width: 1024, height: 1024)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        icon.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    /// The icon is the layered one, masked by the system's shape: outside the mask is clear, inside it the ink runs
    /// right up to the edge (no white or transparent plate), and the paper square is 210/300 of the tile as on the
    /// board (design/brand/Icon.dc.html, "Paper on ink").
    @Test func theAppIconIsInkUpToTheMask() throws {
        let r = try Self.iconPixels()
        func colour(_ x: Int, _ y: Int) -> (l: CGFloat, a: CGFloat) {
            let c = r.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) ?? .clear
            return ((c.redComponent + c.greenComponent + c.blueComponent) / 3, c.alphaComponent)
        }
        let ink: CGFloat = 0x0d / 255
        #expect(colour(0, 0).a == 0, "the corner is outside the system mask")
        let row = 512
        let tile = try #require((0..<1024).first { colour($0, row).a > 0.5 })
        let tileEnd = try #require((0..<1024).last { colour($0, row).a > 0.5 })
        // Past the system's own edge light (about 16 px of the 824 px tile), the ink is opaque all the way to the
        // paper square on all four sides: no plate.
        let rim = 24
        let paperStart = try #require((tile + rim ..< 512).first { colour($0, row).l > 0.5 })
        for d in rim ..< paperStart - tile - 4 {
            for (x, y) in [(tile + d, row), (tileEnd - d, row), (row, tile + d), (row, tileEnd - d)] {
                let c = colour(x, y)
                #expect(c.a > 0.99 && abs(c.l - ink) < 0.03, "ink at (\(x), \(y)): \(c)")
            }
        }
        let paper = (tile + rim ... tileEnd - rim).filter { colour($0, row).l > 0.5 }
        let share = CGFloat((paper.last ?? 0) - (paper.first ?? 0) + 1) / CGFloat(tileEnd - tile + 1)
        #expect(abs(share - 210.0 / 300) < 0.01, "paper square \(share) of the tile")
    }

    // MARK: 5. Harmony wheel

    /// The structure picker as the door draws it, measured.
    static func pickerWidth() -> CGFloat {
        let picker = KSegmented("Structure", selection: .constant(HarmonyStructure.analogous),
                                options: HarmonyDoorModel.structures.map { ($0, HarmonyDoorModel.label($0)) })
            .fixedSize()
        return NSHostingView(rootView: picker).fittingSize.width
    }

    @Test func theWheelIsDrawnAtTheDesignsSizeWhereItFits() {
        typealias W = KMetrics.HarmonyWheel
        // No height offered (measuring what fits): the design's D 500 at most.
        let measured = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: 2400, height: nil), cardLeast: 0)
        #expect(measured.diameter == W.designDiameter)
        // Screen 12b at 1440 x 900: the card 536, the gap 80 (C75: the wheel grows to twice on a large window).
        let roomy = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: 2400, height: 1400), cardLeast: 0)
        #expect(roomy.diameter == 2 * W.designDiameter && roomy.card == KMetrics.Harmony.cardWidth)
    }

    @Test func theWheelFitsAtEveryWindowSize() {
        let title = NSHostingView(rootView: VStack(alignment: .leading, spacing: KMetrics.Harmony.titleGap) {
            Text("Harmony").textStyle(KType.title1)
            Text("Turn the wheel to move every handle together. Drag one handle to stretch the structure.")
                .textStyle(KType.body)
        }).fittingSize.height
        for window in Self.windows {
            let content = ShellLayout.mainContentSize(window: window)
            let row = CGSize(width: content.width, height: content.height - title - KMetrics.Harmony.gap)
            let p = HarmonyRowLayout.parts(proposal: ProposedViewSize(row), cardLeast: KMetrics.Harmony.cardMinWidth)
            #expect(p.diameter > 0 && p.diameter <= 2 * KMetrics.HarmonyWheel.designDiameter, "\(window)")
            // Whole: the slot inside the row's height, and the card inside its width.
            #expect(p.side <= row.height + 0.5, "\(window)")
            #expect(p.wheelX >= 0 && p.cardX + p.card <= content.width + 0.5, "\(window)")
        }
    }

    @Test func fitKeepsTheDrawnSizeOrScalesDown() {
        #expect(ShellLayout.fit(drawn: CGSize(width: 430, height: 430), in: CGSize(width: 500, height: 900)) == 1)
        #expect(ShellLayout.fit(drawn: CGSize(width: 430, height: 430), in: CGSize(width: 215, height: 900)) == 0.5)
        #expect(ShellLayout.fit(drawn: CGSize(width: 430, height: 430), in: CGSize(width: 900, height: 344)) == 0.8)
        #expect(ShellLayout.fit(drawn: CGSize(width: 430, height: 430), in: CGSize(width: -10, height: 900)) == 0)
    }

    @Test func mainContentMatchesTheDrawnScreens() {
        // Screen 13 at 1440 x 900 with the inspector: 840 main panel less 2 x 28 (Apply's reference width).
        let drawn = ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900), inspector: true)
        #expect(drawn.width == KMetrics.Apply.referenceWidth)
        // The rail below 1320.
        // At the minimum: 1200 less 2 x 12, the 64 rail, 12 and 2 x 28; 760 less 56, 12 and 2 x 28.
        let smallest = ShellLayout.mainContentSize(window: CGSize(width: W.minWidth, height: W.minHeight))
        #expect(smallest == CGSize(width: 1044, height: 636))
    }

    // MARK: 5. Iterate: cards give way so the colour map stays whole (screens 13 and 49)

    @Test func theCardsGiveWayToTheColourMap() {
        typealias I = KMetrics.Iterate
        // The bottom row's own height: the colour map card (title row, 12, the 236 map, 16 padding round).
        let header = NSHostingView(rootView: KSegmented("Colour map view", selection: .constant(0),
                                                        options: [(0, "Chroma"), (1, "Light")], size: .small)
            .fixedSize()).fittingSize.height
        let bottom = header + I.mapGap + I.mapSize + 2 * I.panelPadding
        let track: CGFloat = 40   // screen 49: 636 - 40 - 20 - 196 - 12 - 20 - 308 leaves the track 40
        let topMax = I.cardHeight + I.cardsTrackGap + track
        for window in Self.windows {
            let content = ShellLayout.mainContentSize(window: window, inspector: true)
            let column = content.height - I.headerHeight - I.gap
            let h = FitColumnLayout.split(height: column, spacing: I.gap, topMax: topMax, bottomNatural: bottom)
            #expect(h.bottom >= bottom - 0.5, "\(window)")
            #expect(h.top <= topMax, "\(window)")
            #expect(abs(h.top + I.gap + h.bottom - column) < 0.5, "\(window)")
        }
        // At the drawn size the cards keep 318.
        let drawn = ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900), inspector: true)
        let h = FitColumnLayout.split(height: drawn.height - I.headerHeight - I.gap, spacing: I.gap, topMax: topMax,
                                      bottomNatural: bottom)
        #expect(h.top == topMax)
    }

    @Test func splitNeverGoesNegative() {
        // Too short for both: the first part stays at its least and the second keeps its natural height (the
        // page scrolls as one); nothing is squeezed below what it needs.
        let h = FitColumnLayout.split(height: 100, spacing: 20, topMin: 120, topMax: 318, bottomNatural: 300)
        #expect(h.top == 120 && h.bottom == 300)
        #expect(FitColumnLayout.minimum(spacing: 20, topMin: 120, bottomNatural: 300) == 440)
        let roomy = FitColumnLayout.split(height: 1000, spacing: 20, topMax: 318, bottomNatural: 300)
        #expect(roomy.top == 318 && roomy.bottom == 662)
    }
}
