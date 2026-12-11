import AppKit
import Foundation
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// The Harmony fixes: the toolbar's layout on every page, the wheel drawn sharp at its final size (and the other
/// visuals that were drawn small and enlarged), and the wheel fitting its row. Offscreen only: views are rendered in
/// windows that are never shown, and nothing is put on screen.
@MainActor @Suite(.serialized) struct HarmonyFixTests {
    typealias P = PanelFitTests
    typealias S = KMetrics.Shell

    // MARK: Offscreen rendering

    /// A rendered view: its pixels at `scale` pixels per point, in the dark appearance.
    struct Shot {
        let rep: NSBitmapImageRep
        let scale: CGFloat

        func colour(_ x: Int, _ y: Int) -> (r: Double, g: Double, b: Double) {
            guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh,
                  let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return (0, 0, 0) }
            return (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
        }

        func luminance(_ x: Int, _ y: Int) -> Double {
            let c = colour(x, y)
            return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
        }

        /// Max minus min of the components: how coloured a pixel is.
        func chroma(_ x: Int, _ y: Int) -> Double {
            let c = colour(x, y)
            return max(c.r, c.g, c.b) - min(c.r, c.g, c.b)
        }

        /// The top `height` points as bytes, to compare two renders exactly.
        func band(height: CGFloat) -> [UInt8] {
            var out: [UInt8] = []
            for y in 0..<Int(height * scale) {
                for x in 0..<rep.pixelsWide {
                    let c = colour(x, y)
                    out.append(UInt8((c.r * 255).rounded()))
                    out.append(UInt8((c.g * 255).rounded()))
                    out.append(UInt8((c.b * 255).rounded()))
                }
            }
            return out
        }
    }

    /// A host in a borderless window that is never ordered on screen.
    @MainActor final class Offscreen {
        let host: NSHostingView<AnyView>
        let window: NSWindow

        init(_ view: some View, size: CGSize) {
            host = NSHostingView(rootView: AnyView(view))
            host.appearance = NSAppearance(named: .darkAqua)
            window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: true)
            window.appearance = NSAppearance(named: .darkAqua)
            window.contentView = host
            window.setContentSize(size)
        }

        func resize(_ size: CGSize) { window.setContentSize(size) }

        /// Lets layout and state settle (onGeometryChange, tasks), then renders at `scale` pixels per point.
        func shot(scale: CGFloat? = nil) async -> Shot {
            for _ in 0..<5 {
                host.layoutSubtreeIfNeeded()
                try? await Task.sleep(for: .milliseconds(30))
            }
            host.layoutSubtreeIfNeeded()
            let bounds = host.bounds
            let rep: NSBitmapImageRep
            if let scale, let made = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(bounds.width * scale), pixelsHigh: Int(bounds.height * scale),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0) {
                made.size = bounds.size
                rep = made
            } else {
                rep = host.bitmapImageRepForCachingDisplay(in: bounds)!  // Safe: a laid-out host has bounds.
            }
            host.cacheDisplay(in: bounds, to: rep)
            return Shot(rep: rep, scale: CGFloat(rep.pixelsWide) / max(bounds.width, 1))
        }
    }

    static func shell(_ session: PaletteSession, _ services: AppServices) -> some View {
        let harmony = HarmonyDoorModel(moods: services.topicData.map(HarmonyMood.drawn(from:)) ?? [])
        return ShellView(session: session, sidebar: SidebarModel(), start: StartModel(), topic: nil, library: nil,
                         image: nil, seed: SeedDoorModel(), harmony: harmony, yourLibrary: nil)
            .environment(services)
            .environment(\.colorScheme, .dark)
    }

    static let pages: [Destination] = [.start, .topic, .library, .image, .seed, .harmony, .yourLibrary,
                                       .recentlyDeleted, .curator, .collections]

    // MARK: 1. The toolbar depends only on the window's width and its own content

    /// The columns of the toolbar band that carry its controls (light marks on the dark window), in points.
    static func ink(_ shot: Shot, width: CGFloat) -> [Int] {
        var columns: [Int] = []
        for xp in 0..<Int(width) {
            let x = Int(CGFloat(xp) * shot.scale)
            let lit = (0..<Int(S.toolbarHeight)).contains { yp in shot.luminance(x, Int(CGFloat(yp) * shot.scale)) > 0.35 }
            if lit { columns.append(xp) }
        }
        return columns
    }

    @Test func theToolbarIsTheSameOnEveryPageWithoutAPalette() async throws {
        let services = try P.services()
        let session = PaletteSession()
        let screen = Offscreen(Self.shell(session, services), size: P.minimum)
        for size in P.windows {
            screen.resize(size)
            session.destination = .start
            let before = await screen.shot()
            let band = before.band(height: S.toolbarHeight)
            // In place: the sidebar toggle starts after the traffic lights' room, the inspector toggle ends at the
            // trailing margin, and nothing sits in the middle (no switcher without a palette).
            let ink = Self.ink(before, width: size.width)
            let first = try #require(ink.first), last = try #require(ink.last)
            #expect(CGFloat(first) >= WindowChrome.toolbarButtonsMinX - 1 && CGFloat(first) <= WindowChrome.toolbarButtonsMinX + 16,
                    "\(size): first control at \(first)")
            #expect(CGFloat(last) <= size.width - S.toolbarTrailing && CGFloat(last) >= size.width - S.toolbarTrailing - 16,
                    "\(size): last control at \(last)")
            let middle = ink.filter { CGFloat($0) > size.width * 0.3 && CGFloat($0) < size.width * 0.6 }
            #expect(middle.isEmpty, "\(size): controls in the middle at \(middle.prefix(5))")
            // Before Harmony, on it, after leaving it, and on every other page: the same pixels.
            for page in Self.pages + [.harmony, .start] {
                session.destination = page
                let other = await screen.shot().band(height: S.toolbarHeight)
                #expect(other == band, "\(size): the toolbar differs on \(page)")
            }
        }
    }

    @Test func theToolbarIsTheSameAfterHarmonyWithAPaletteOpen() async throws {
        let services = try P.services()
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let session = await OpenPaletteTests.open(f)
        let screen = Offscreen(Self.shell(session, services), size: P.minimum)
        for size in P.windows {
            screen.resize(size)
            for stage in Stage.allCases {
                session.destination = .palette(f.id)
                await session.settled()
                #expect(session.show(stage))
                let before = await screen.shot()
                let ink = Self.ink(before, width: size.width)
                #expect(CGFloat(try #require(ink.first)) >= WindowChrome.toolbarButtonsMinX - 1, "\(size) \(stage)")
                // The switcher sits in the middle part of the row.
                #expect(ink.contains { CGFloat($0) > size.width * 0.3 && CGFloat($0) < size.width * 0.7 }, "\(size) \(stage)")
                for page in [Destination.harmony, .start, .seed] {
                    session.destination = page
                    _ = await screen.shot()
                }
                session.destination = .palette(f.id)
                await session.settled()
                #expect(session.show(stage))
                let after = await screen.shot()
                #expect(after.band(height: S.toolbarHeight) == before.band(height: S.toolbarHeight),
                        "\(size): the toolbar on \(stage) differs after Harmony")
            }
        }
    }

    @Test func theToolbarPlacesItsPartsWithoutACentre() throws {
        let toolbar = try Group19Tests.source("App/Shell/ToolbarView.swift")
        // The centre is one view on every page, and the layout places parts by role, never only with three.
        #expect(toolbar.contains("Color.clear.frame(width: 0, height: 0)"))
        #expect(!toolbar.contains("guard subviews.count == 3 else { return }"))
    }

    // MARK: 2. Drawn at the final size, sharp at 1x and 2x

    @Test func theRingBitmapIsRoundToItsEdges() throws {
        for scale in [CGFloat(1), 2] {
            let image = try #require(KWheelRenderer.render(diameter: 430, scale: scale, inner: 154.8))
            let rep = NSBitmapImageRep(cgImage: image)
            let px = rep.pixelsWide
            func alpha(_ x: Int, _ y: Int) -> CGFloat { rep.colorAt(x: x, y: y)?.alphaComponent ?? 0 }
            // Just outside the circle on the diagonals, where the wedges' overshoot used to stay (cut square by the
            // bitmap's edges, the ring's corners showed): nothing.
            let r = CGFloat(px) / 2, off = Int((r - (r + 2) / CGFloat(2).squareRoot()).rounded(.down))
            for (x, y) in [(off, off), (px - 1 - off, off), (off, px - 1 - off), (px - 1 - off, px - 1 - off)] {
                #expect(alpha(x, y) == 0, "\(scale)x pixel \(x),\(y) alpha \(alpha(x, y))")
            }
            // The first row with any colour is no wider than the circle's chord there.
            for y in 0..<px {
                let covered = (0..<px).filter { alpha($0, y) > 0.5 }.count
                guard covered > 0 else { continue }
                let r = Double(px) / 2, dy = r - (Double(y) + 0.5)
                let chord = 2 * (max(0, r * r - dy * dy)).squareRoot()
                #expect(Double(covered) <= chord + 2, "\(scale)x row \(y): \(covered) px for a chord of \(chord)")
                break
            }
            // Outside the circle, nothing.
            #expect(alpha(1, 1) == 0 && alpha(px - 2, px - 2) == 0)
        }
    }

    /// The width, in pixels along a ray from the centre, of the ring's outer edge: the pixels between the ring's
    /// colour and the ground behind it.
    static func edgeWidth(_ shot: Shot, centre: CGPoint, radius: CGFloat, angle: Double) -> Int {
        let a = angle * .pi / 180
        func at(_ r: CGFloat) -> (Double, Double, Double) {
            let x = Int(((centre.x + r * CGFloat(sin(a))) * shot.scale).rounded(.down))
            let y = Int(((centre.y - r * CGFloat(cos(a))) * shot.scale).rounded(.down))
            let c = shot.colour(x, y)
            return (c.r, c.g, c.b)
        }
        let inside = at(radius - 6), outside = at(radius + 6)
        func distance(_ p: (Double, Double, Double), _ q: (Double, Double, Double)) -> Double {
            ((p.0 - q.0) * (p.0 - q.0) + (p.1 - q.1) * (p.1 - q.1) + (p.2 - q.2) * (p.2 - q.2)).squareRoot()
        }
        let span = distance(inside, outside)
        var between = 0
        let step = 1 / shot.scale
        var r = radius - 5
        while r <= radius + 5 {
            let c = at(r)
            if distance(c, inside) > 0.2 * span && distance(c, outside) > 0.2 * span { between += 1 }
            r += step
        }
        return between
    }

    /// No visual is drawn small and enlarged with scaleEffect: it draws text (and bitmaps) at the size they were
    /// drawn and enlarges the result, blurred. The one left pulses the Image door's pin, a shape (shapes stay vector
    /// under a scale) with nothing drawn as text or bitmap inside it.
    @Test func noDrawnVisualIsScaledAfterDrawing() throws {
        let root = AppSource.root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(files.count > 50)
        var found: [String] = []
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            for (i, line) in text.components(separatedBy: "\n").enumerated() {
                let code = line.components(separatedBy: "//").first ?? ""
                if code.contains(".scaleEffect(") || code.contains(".drawingGroup(") {
                    found.append("\(url.lastPathComponent):\(i + 1)")
                }
            }
        }
        #expect(found.count == 1 && found.first?.hasPrefix("ImageDoorView.swift") == true, "\(found)")
        let pulse = try Group19Tests.source("App/Image/ImageDoorView.swift")
        #expect(pulse.contains("struct ImagePinPulse: ViewModifier"))
    }

    @Test func thePreviewsAreDrawnAtTheirFinalSize() async throws {
        let services = try P.services()
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let colours = try #require(session.applyColours(dark: false))
        let w = KMetrics.Apply.referenceWidth
        let one = P.height(PagePreview(colours: colours).environment(\.previewScale, 1), width: w, services)
        let half = P.height(PagePreview(colours: colours).environment(\.previewScale, 1.5), width: 1.5 * w, services)
        // Laid out at one and a half times every length and type size: the same page, one and a half times as tall.
        #expect(abs(half / one - 1.5) < 0.03, "\(one) and \(half)")
    }

    @Test func roleThumbnailsAreDrawnForTheCardsSize() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let session = await OpenPaletteTests.open(f)
        #expect(session.show(.apply))
        let map = try #require(session.document?.roles)
        for (size, scale) in [(CGSize(width: 700, height: 262), CGFloat(2)), (CGSize(width: 348, height: 200), 1)] {
            let image = try #require(session.roleThumbnail(map, size: size, scale: scale))
            let rep = try #require(image.representations.first as? NSBitmapImageRep)
            #expect(image.size == size && rep.size == size)
            #expect(rep.pixelsWide == Int(size.width * scale) && rep.pixelsHigh == Int(size.height * scale), "\(size): \(rep.pixelsWide) x \(rep.pixelsHigh)")
        }
    }

    @Test func recentThumbnailsAreReadAsLargeAsTheirBox() {
        // A 4000 x 3000 photo covering a 540 x 168 box at 2x: 1080 px across, never enlarged.
        let long = ImageDropPreview.thumbnailPixels(cover: CGSize(width: 540, height: 168),
                                                    image: CGSize(width: 4000, height: 3000), scale: 2)
        #expect(long * 3000 / 4000 >= 168 * 2 && long >= 1080)
        // Portrait: the width covers, so the long edge is taller.
        let tall = ImageDropPreview.thumbnailPixels(cover: CGSize(width: 540, height: 168),
                                                    image: CGSize(width: 2000, height: 3000), scale: 2)
        #expect(tall * 2000 / 3000 >= 1080)
        // Never more than the photo has, never less than the drop preview's.
        #expect(ImageDropPreview.thumbnailPixels(cover: CGSize(width: 540, height: 168),
                                                 image: CGSize(width: 600, height: 400), scale: 2) == 600)
        #expect(ImageDropPreview.thumbnailPixels(cover: .zero, image: CGSize(width: 600, height: 400), scale: 2)
                == 2 * KMetrics.Drop.previewWidth)
    }
}
