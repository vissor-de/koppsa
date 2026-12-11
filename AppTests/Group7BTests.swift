import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import Testing
@testable import Koppsa

/// Group 7B of the interaction audit: Add tone (⌘=), the seven-tone card layout, and the K controls' hover and
/// pressed states. Logic only: nothing here opens a window.
@MainActor @Suite(.serialized) struct Group7BTests {
    typealias F = OpenPaletteTests
    typealias I = KInteraction

    // MARK: Add tone (A61, A75, D32)

    @Test func addToneAddsTheTopGapFillerNamedUniquelyAndSelected() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let before = try #require(session.document?.palette)
        #expect(before.tones.count < 7)
        let expected = try #require(session.addToneSuggestion)
        let top = WhatsMissing.suggestions(for: before).first
        if let top { #expect(expected == top, "the top What’s missing suggestion") }
        #expect(session.canAddTone && session.addToneUnavailableReason == nil)

        #expect(session.addBestTone())
        let after = try #require(session.document?.palette)
        #expect(after.tones.count == before.tones.count + 1)
        let added = try #require(after.tones.first { t in !before.tones.contains { $0.id == t.id } })
        #expect(added.color == expected.color)
        #expect(!added.locked && added.name == nil)
        #expect(session.selection == [added.id])
        // The namer names it, and no other tone has that name.
        let names = after.tones.map { session.toneName($0) }
        #expect(Set(names).count == names.count)
        #expect(session.changeCount == 1)

        // One undo takes it away.
        await session.flush()
        #expect(await session.undo())
        #expect(session.document?.palette.tones.map(\.id) == before.tones.map(\.id))
    }

    @Test func addToneStopsAtSevenWithItsReason() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        while (session.document?.palette.tones.count ?? 7) < 7 { #expect(session.addBestTone()) }
        #expect(session.document?.palette.tones.count == 7)
        #expect(!session.canAddTone)
        #expect(session.addToneUnavailableReason == "7 tones is the most")
        #expect(session.addToneSuggestion == nil)
        #expect(!session.addBestTone())
        #expect(!CommandState(session: session).isEnabled(.addTone))
        #expect(!IterateCardLayout.showsAddTile(toneCount: 7))
    }

    @Test func theCommandRunsAddTone() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let n = try #require(session.document?.palette.tones.count)
        #expect(CommandState(session: session).isEnabled(.addTone))
        CommandRouter.perform(.addTone, session: session, forwardKeys: false)
        #expect(session.document?.palette.tones.count == n + 1)
    }

    @Test func theGapFillerSitsInTheWidestLightnessGap() throws {
        let tones = [0.2, 0.3, 0.9].map { Tone(color: OKLCH(L: $0, C: 0.05, h: 200), weight: 1) }
        let p = try Palette(name: "", tones: tones, source: .manual)
        let s = PaletteSession.gapFiller(for: p)
        #expect(abs(s.color.L - 0.6) < 0.01)
        #expect(s.color.isInGamut(.sRGB))
    }

    // MARK: Six and seven tones (screen 56)

    @Test func sixAndSevenTonesUseTheDrawnSevenToneCards() {
        for n in 1...5 { #expect(IterateCardLayout.forToneCount(n) == .standard) }
        for n in [6, 7] {
            let l = IterateCardLayout.forToneCount(n)
            #expect(l == .seven)
            #expect(l.gap == 8 && l.radius == 18 && l.padding == 12 && l.lockBadge == 26 && l.compact)
            #expect(l.nameStyle.size == 13 && l.hexStyle.size == 11)
        }
        #expect(IterateCardLayout.showsAddTile(toneCount: 6))
    }

    @Test func cardsFitAtTheSmallestAndALargeWindow() {
        let small = CGSize(width: KMetrics.Window.minWidth, height: KMetrics.Window.minHeight)
        let large = CGSize(width: 2500, height: 1480)
        for n in 3...7 {
            #expect(IterateCardLayout.fits(toneCount: n, window: small), "\(n) tones at 1200x760")
            #expect(IterateCardLayout.fits(toneCount: n, window: PanelFitTests.inspectorEdge), "\(n) tones at 1320x760")
            #expect(IterateCardLayout.fits(toneCount: n, window: large), "\(n) tones at 2500x1480")
        }
        // The tile takes its width only while there is room for another tone.
        let row: CGFloat = 700
        let seven = IterateCardLayout.cardWidth(toneCount: 7, row: row)
        #expect(abs(seven - (row - 6 * 8) / 7) < 0.001)
        let six = IterateCardLayout.cardWidth(toneCount: 6, row: row)
        #expect(abs(six - (row - KMetrics.Iterate.addTileWidth - 6 * 8) / 6) < 0.001)
    }

    /// The real Iterate view at six and seven tones, measured offscreen as PanelFitTests does: its least height fits
    /// the main panel at the smallest and a large window.
    @Test func iterateAtSixAndSevenTonesFitsTheMainPanel() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let services = try PanelFitTests.services()
        while (session.document?.palette.tones.count ?? 7) < 6 { #expect(session.addBestTone()) }
        for n in [6, 7] {
            if n == 7 { #expect(session.addBestTone()) }
            #expect(session.document?.palette.tones.count == n)
            for window in [PanelFitTests.minimum, PanelFitTests.inspectorEdge, PanelFitTests.large] {
                let box = ShellLayout.mainContentSize(window: window, inspector: true)
                let least = PanelFitTests.height(IterateView(session: session), width: box.width, services)
                #expect(least <= box.height, "\(n) tones at \(window): \(least) in \(box.height)")
            }
        }
    }

    // MARK: Hover and pressed (F72, F73, F74)

    @Test func filledButtonsStepOneSurfaceOnHoverAndTwoOnPress() {
        // Ghost: button.ghost.top over bg.card.
        let ghost = I.buttonStops(.ghost)
        #expect(I.fill(ghost, .hover, scheme: .dark) == [KColor.bgControlToken, KColor.cardTopToken])
        #expect(I.fill(ghost, .pressed, scheme: .dark) == [KColor.navSelectedTopToken, KColor.ghostTopToken])
        #expect(I.fill(ghost, .hover, scheme: .light) == [KColor.primaryBottomToken, KColor.bgWindowToken])
        #expect(I.fill(ghost, .pressed, scheme: .light) == [KColor.navSelectedTopToken, KColor.wellToken])
        // Primary: the top is already the lightest surface in dark mode and stays.
        let primary = I.buttonStops(.primary)
        #expect(I.fill(primary, .hover, scheme: .dark) == [KColor.primaryTopToken, KColor.primaryTopToken])
        #expect(I.fill(primary, .hover, scheme: .light) == [KColor.cardTopToken, KColor.navSelectedTopToken])
        #expect(I.fill(primary, .pressed, scheme: .light) == [KColor.bgPanelToken, KColor.bgControlToken])
        // Glow: off the ladder, it steps from its own values.
        let glow = I.buttonStops(.glow)
        #expect(I.fill(glow, .hover, scheme: .dark) == [KColor.cardTopToken, KColor.bgCardToken])
        // Destructive keeps danger.fill.
        #expect(I.fill(I.buttonStops(.destructive), .hover, scheme: .dark) == [])
        // Rest and disabled: no change.
        #expect(I.fill(ghost, .rest, scheme: .dark) == nil)
        #expect(I.fill(ghost, .hover, scheme: .dark, enabled: false) == nil)
        #expect(I.fill(ghost, .pressed, scheme: .light, enabled: false) == nil)
    }

    @Test func cardsIconButtonsAndToggles() {
        #expect(I.fill(I.cardStops, .hover, scheme: .dark) == [KColor.ghostTopToken, KColor.cardTopToken])
        #expect(I.fill(I.cardStops, .hover, scheme: .light) == [KColor.bgPanelToken, KColor.bgWindowToken])
        #expect(I.fill(I.iconGhostStops, .hover, scheme: .dark) == I.fill(I.buttonStops(.ghost), .hover, scheme: .dark))
        #expect(I.iconPlainFill(.hover, scheme: .dark) == KColor.wellToken)
        #expect(I.iconPlainFill(.pressed, scheme: .dark) == KColor.bgPanelToken)
        #expect(I.iconPlainFill(.hover, scheme: .light) == KColor.wellToken)
        #expect(I.iconPlainFill(.hover, scheme: .dark, enabled: false) == nil)
        #expect(I.fill(I.toggleOffStops, .hover, scheme: .dark) == [KColor.navSelectedTopToken])
        #expect(I.fill(I.toggleOffStops, .hover, scheme: .light) == [KColor.bgControlToken], "nothing darker in light")
        #expect(I.fill(I.toggleOffStops, .hover, scheme: .dark, enabled: false) == nil)
    }

    @Test func outlineControlsAndRows() {
        #expect(I.outlineRest == KColor.lineToken)
        #expect(I.outlineBorder(.rest) == nil)
        #expect(I.outlineBorder(.hover) == KColor.textSecondaryToken)
        #expect(I.outlineBorder(.pressed) == KColor.textSecondaryToken)
        #expect(I.outlineBorder(.hover, enabled: false) == nil)
        #expect(I.outlineFill(.hover, on: KColor.bgPanelToken, scheme: .dark) == nil)
        #expect(I.outlineFill(.pressed, on: KColor.bgPanelToken, scheme: .dark) == KColor.bgCardToken)
        #expect(I.outlineFill(.pressed, on: KColor.bgPanelToken, scheme: .light) == KColor.bgCardToken)

        #expect(I.rowFill(.hover, scheme: .dark) == KColor.bgCardToken)
        #expect(I.rowFill(.pressed, scheme: .dark) == KColor.cardTopToken)
        #expect(I.rowFill(.hover, scheme: .light) == KColor.bgCardToken)
        #expect(I.rowFill(.pressed, scheme: .light) == KColor.bgWindowToken)
        #expect(I.rowFill(.hover, scheme: .dark, selected: true) == nil, "a selected row keeps its own fill")
        #expect(I.rowFill(.hover, scheme: .dark, enabled: false) == nil)
        #expect(I.segmentFill(.hover, scheme: .dark, selected: false) == KColor.bgPanelToken)
        #expect(I.segmentFill(.hover, scheme: .dark, selected: true) == nil)
        // Hover never lands on a selected row's own fill (button.ghost.top, nav.selected.top).
        for scheme in [I.Scheme.dark, .light] {
            #expect(I.rowFill(.hover, scheme: scheme) != KColor.ghostTopToken)
            #expect(I.rowFill(.hover, scheme: scheme) != KColor.navSelectedTopToken)
        }
    }

    @Test func theMappingUsesExistingTokensAndColourOnlyTiming() {
        #expect(I.duration == 0.12)
        let all = I.surfaces + [I.outlineHover]
        #expect(Set(all.map(\.name)).count == all.count)
        for t in I.surfaces { #expect(KColor.all.contains(t), "\(t.name) is a design token") }
    }
}
