import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Group 9 of docs/notes/interaction-audit.md: the rule conflicts. Flat colour everywhere but Iterate's tone cards,
/// swatches 2 apart, and no inner scroll box in the main area. Logic and source only; nothing is put on screen.
@MainActor @Suite(.serialized) struct Group9Tests {
    nonisolated static var root: URL { AppSource.root }

    nonisolated static func source(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Every Swift file under App/.
    nonisolated static func appFiles() -> [String] {
        let app = root.appendingPathComponent("App")
        let e = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)
        var out = [String]()
        while let url = e?.nextObject() as? URL {
            guard url.pathExtension == "swift" else { continue }
            out.append(String(url.standardizedFileURL.path.dropFirst(root.standardizedFileURL.path.count + 1)))
        }
        return out.sorted()
    }

    // MARK: Strips (C58, F68)

    @Test(arguments: [3, 5, 7]) func stripsKeepTwoApartAndTheOuterCorners(count n: Int) {
        let r: CGFloat = 8
        #expect(SwatchStripLayout.gap == 2)
        #expect(SwatchStripLayout.gap == KMetrics.Space.x2, "the existing spacing token")
        for i in 0..<n {
            let c = SwatchStripLayout.corners(index: i, count: n, radius: r)
            let leading: CGFloat = i == 0 ? r : 0, trailing: CGFloat = i == n - 1 ? r : 0
            #expect(c.topLeading == leading && c.bottomLeading == leading, "swatch \(i) of \(n), leading")
            #expect(c.topTrailing == trailing && c.bottomTrailing == trailing, "swatch \(i) of \(n), trailing")
        }
        // The swatches and their gaps fill the strip exactly.
        let width: CGFloat = 300
        let w = SwatchStripLayout.swatchWidth(width: width, count: n)
        #expect(abs(w * CGFloat(n) + CGFloat(n - 1) * SwatchStripLayout.gap - width) < 0.001)
    }

    @Test func aStripOfOneIsRoundedAllRound() {
        let c = SwatchStripLayout.corners(index: 0, count: 1, radius: 6)
        #expect(c == .init(topLeading: 6, bottomLeading: 6, bottomTrailing: 6, topTrailing: 6))
    }

    /// The palette strips draw through KSwatchStrip, not a gapless HStack.
    @Test func thePaletteStripsUseTheSwatchStrip() throws {
        for f in ["App/Shell/SidebarView.swift", "App/Iterate/CompareView.swift", "App/Iterate/HistoryViews.swift",
                  "App/Iterate/MissingSplitViews.swift", "App/Seed/SeedDoorView.swift", "App/Shell/ToolbarView.swift",
                  "App/Harmony/HarmonyDoorView.swift", "App/Commands/CommandPalette.swift"] {
            let text = try Self.source(f)
            #expect(text.contains("KSwatchStrip("), "\(f)")
        }
    }

    // MARK: Gradients (rule corrected): flat for palette colours only

    /// What a palette colour is drawn from: a tone's colour, a palette strip, or a hex the palette holds.
    static let paletteColourSources = ["KTrackGradient.colour(", "PaletteStrip.colour(", "KSwatchStrip(",
                                       "PaletteStrip(", "OKLCH(hex:"]
    static let gradientConstructs = ["LinearGradient(", "RadialGradient(", "AngularGradient(", "EllipticalGradient(",
                                     ".linearGradient(", ".radialGradient(", ".conicGradient(", "CSSLinearGradient(",
                                     ".linear(in:", "KGradient.", ".gradient"]

    /// No view that shows a palette colour (tone swatches, strips, chips, inspector and before swatches, Library and
    /// image tone cards, seed swatches) carries a gradient: no gradient within three lines of a palette colour.
    /// The Iterate tone cards (normal and split) keep their sheen. The app's own UI gradients are allowed.
    @Test func noGradientOnAPaletteColourButTheIterateToneCards() throws {
        var checked = 0
        for f in Self.appFiles() where !f.hasPrefix("App/DesignSystem/Controls/KTrackGradient")
            && !f.hasPrefix("App/DesignSystem/Colors") {
            let lines = try Self.source(f).components(separatedBy: "\n").map {
                $0.trimmingCharacters(in: .whitespaces).hasPrefix("//") ? "" : $0
            }
            for (n, line) in lines.enumerated() where Self.paletteColourSources.contains(where: { line.contains($0) }) {
                checked += 1
                let near = lines[max(0, n - 3)...min(lines.count - 1, n + 3)]
                for other in near where Self.gradientConstructs.contains(where: { other.contains($0) }) {
                    // KTrackGradient.colour is the name of the flat colour helper, not a gradient.
                    let stripped = other.replacingOccurrences(of: "KTrackGradient.", with: "")
                    guard Self.gradientConstructs.contains(where: { stripped.contains($0) }) else { continue }
                    let sheen = f == "App/Iterate/IterateView.swift" && other.contains("iterateCardSheen")
                    #expect(sheen, "gradient by a palette colour in \(f):\(n + 1): \(other.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        #expect(checked > 30, "palette colours found to check")
    }

    /// The tone cards' sheen is the one gradient on a palette colour, on the normal and the split card; the other
    /// swatch sheens the design draws (image cards, inspector swatch, What's missing) are not drawn.
    @Test func onlyTheIterateToneCardsHaveASheen() throws {
        var sheens = [String: Int]()
        for f in Self.appFiles() where f != "App/DesignSystem/Colors.swift" && f != "App/DesignSystem/Metrics.swift" {
            let n = try Self.source(f).components(separatedBy: "Sheen").count - 1
            if n > 0 { sheens[f] = n }
        }
        #expect(Set(sheens.keys) == ["App/Iterate/IterateView.swift"])
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(iterate.components(separatedBy: "KColor.iterateCardSheen").count - 1 == 2, "normal and split")
    }

    /// The swatch strip fills each swatch with its own flat colour.
    @Test func theSwatchStripIsFlat() throws {
        let strip = try Self.source("App/DesignSystem/Controls/KSwatchStrip.swift")
        #expect(strip.contains(".fill(c)"))
        #expect(!Self.gradientConstructs.contains { strip.contains($0) })
    }

    /// The app's own UI gradients from the design are drawn (restored from 1b3e88c).
    @Test func theUIGradientsAreTheDesigns() throws {
        #expect(type(of: KGradient.cardFill) == LinearGradient.self)
        #expect(type(of: KGradient.glow) == CSSLinearGradient.self)
        #expect(KInteraction.buttonStops(.primary).count == 2)
        #expect(KInteraction.cardStops.count == 2)
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("KColor.windowGlow"), "the window glow")
        let surfaces = try Self.source("App/DesignSystem/Surfaces/KSurfaces.swift")
        #expect(surfaces.contains("EllipticalGradient("), "the panel washes")
    }

    // MARK: Inner scroll boxes (B49, B81, B105, C54, C74, F30, F71)

    static let pages = ["App/YourLibrary/YourLibraryView.swift", "App/Library/LibraryView.swift",
                        "App/Topic/TopicView.swift", "App/Start/StartView.swift", "App/Systemize/SystemizeView.swift",
                        "App/Seed/SeedDoorView.swift", "App/Harmony/HarmonyDoorView.swift",
                        "App/Curator/CuratorView.swift", "App/Curator/CuratorEditorView.swift",
                        "App/Curator/CollectionsEditorView.swift"]

    @Test func noMainAreaPageKeepsAnInnerScrollBox() throws {
        for f in Self.pages {
            let code = try Self.source(f).split(separator: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            // A ScrollViewProxy (the page's own scroll view, passed down) is not a scroll box of the page.
            #expect(!code.contains { $0.replacingOccurrences(of: "ScrollViewProxy", with: "").contains("ScrollView") },
                    "\(f) has an inner ScrollView")
        }
    }

    @Test func everyPageThatScrolledInsideNowScrollsAsOne() {
        let session = PaletteSession()
        let pages: [Destination] = [.start, .topic, .library, .seed, .harmony, .yourLibrary, .recentlyDeleted,
                                    .curator, .collections]
        for d in pages {
            session.destination = d
            #expect(session.destination == d)
            #expect(MainArea.pageScroll(session) != .none, "\(d.title) scrolls as one")
            #expect(MainArea.scrollsAsOne(session))
        }
        // The long grids always scroll as a page; the others fit first.
        session.destination = .library
        #expect(MainArea.pageScroll(session) == .scroll)
        session.destination = .yourLibrary
        #expect(MainArea.pageScroll(session) == .scroll)
        session.destination = .harmony
        #expect(MainArea.pageScroll(session) == .fitOrScroll)
    }

    @Test func systemizeScrollsAsOne() async throws {
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let session = await OpenPaletteTests.open(f)
        session.stage = .systemize
        #expect(MainArea.pageScroll(session) == .fitOrScroll)
        session.stage = .iterate
        #expect(MainArea.pageScroll(session) == .fitOrScroll)
    }

    /// At 1200 x 760 the Harmony and Seed doors either fit the main panel or, past it, the page scrolls as one:
    /// measured offscreen, their least height is whole (nothing hidden in a box of its own).
    @Test func theDoorsFitOrScrollAsAWholeAtTheSmallestWindow() throws {
        let services = try PanelFitTests.services()
        let session = PaletteSession()
        let box = ShellLayout.mainContentSize(window: PanelFitTests.minimum, inspector: false)
        let harmony = PanelFitTests.height(HarmonyDoorView(session: session, model: try SeedHarmonyTests.harmony()),
                                           width: box.width, services)
        let seed = PanelFitTests.height(SeedDoorView(session: session, model: SeedDoorModel()), width: box.width, services)
        for (name, h) in [("Harmony", harmony), ("Seed", seed)] {
            #expect(h > 0, "\(name) measures")
            print("\(name) least height at 1200x760: \(h) in \(box.height)")
        }
        session.destination = .harmony
        #expect(harmony <= box.height || MainArea.pageScroll(session) != .none)
        session.destination = .seed
        #expect(seed <= box.height || MainArea.pageScroll(session) != .none)
    }
}
