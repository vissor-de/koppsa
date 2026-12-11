import Foundation
import KoppsaColor
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Iterate editing: the colour map's dots drag (hue by angle; chroma or lightness by radius), the mood dials scale
/// with their card within limits, the map card takes its share of the row, and selecting keeps the default layout
/// (tone by tone opens only on purpose). Logic only: no window.
@MainActor @Suite(.serialized) struct IterateEditingTests {
    typealias F = OpenPaletteTests

    // MARK: Colour map

    @Test func aMapPointGivesItsChromaAndHueAndBack() {
        for size: CGFloat in [236, 268, 400] {
            let g = ColourMapGeometry(size: size)
            for (C, h) in [(0.02, 10.0), (0.06, 95.0), (0.10, 200.0), (0.119, 330.0)] {
                let p = g.point(OKLCH(L: 0.6, C: C, h: h))
                let v = g.values(at: p)
                #expect(abs(v.r - C) < 1e-9, "\(size) \(C)")
                #expect(abs(v.h - h) < 1e-9, "\(size) \(h)")
            }
        }
    }

    @Test func aDragMovesFromWhereTheDotWasGrabbed() throws {
        let g = ColourMapGeometry(size: 268)
        let id = UUID()
        let centre = g.point(OKLCH(L: 0.6, C: 0.08, h: 40))
        let dot = ColourMapDot(id: id, centre: centre, radius: 8, colour: OKLCH(L: 0.6, C: 0.08, h: 40))
        // A press off every dot takes nothing.
        #expect(ColourMapDrag.begin(at: CGPoint(x: 0, y: 0), dots: [dot], locked: []) == nil)
        let press = CGPoint(x: centre.x + 3, y: centre.y - 2)
        var drag = try #require(ColourMapDrag.begin(at: press, dots: [dot], locked: []))
        #expect(drag.id == id)
        // Inside the slop nothing changes: a click only selects.
        let still = drag.move(to: CGPoint(x: press.x + 1, y: press.y), geometry: g)
        #expect(still == nil)
        // Moving by the dot's own offset lands the dot where it was dragged to.
        let target = g.point(OKLCH(L: 0.6, C: 0.05, h: 120))
        let moved = drag.move(to: CGPoint(x: target.x + 3, y: target.y - 2), geometry: g)
        let v = try #require(moved)
        #expect(abs(v.r - 0.05) < 1e-9 && abs(v.h - 120) < 1e-9)
        // Once moved, small moves follow too.
        let small = drag.move(to: CGPoint(x: target.x + 3.5, y: target.y - 2), geometry: g)
        #expect(small != nil)
    }

    @Test func aLockedDotDoesNotMove() throws {
        let g = ColourMapGeometry(size: 236)
        let id = UUID()
        let dot = ColourMapDot(id: id, centre: g.centre, radius: 8, colour: OKLCH(L: 0.5, C: 0, h: 0))
        var drag = try #require(ColourMapDrag.begin(at: g.centre, dots: [dot], locked: [id]))
        let locked = drag.move(to: CGPoint(x: g.centre.x + 40, y: g.centre.y), geometry: g)
        #expect(locked == nil)
    }

    @Test func theWarmAndCoolLabelsSitInsideTheMap() {
        for size: CGFloat in [236, 268, 500] {
            let g = ColourMapGeometry(size: size)
            for hue in [ColourMapGeometry.warmHue, ColourMapGeometry.warmHue + 180] {
                let l = g.labelPoint(hue: hue)
                // The label grows from its anchor corner back towards the centre: the corner is inside the square
                // and the label's box (up to 40 x 14) extends inward.
                let w: CGFloat = 40, h: CGFloat = 14
                let minX = l.point.x - w * l.anchor.x, minY = l.point.y - h * l.anchor.y
                #expect(minX >= 0 && minX + w <= size, "\(size) \(hue)")
                #expect(minY >= 0 && minY + h <= size, "\(size) \(hue)")
                // Off the hue band (0.93 to 0.99 of the half size).
                let d = hypot(l.point.x - g.centre.x, l.point.y - g.centre.y)
                #expect(d > size / 2 * 0.99)
            }
        }
    }

    @Test func theMapFillsItsCard() {
        #expect(ColourMapGeometry.fitting(CGSize(width: 268, height: 600)) == 268)
        #expect(ColourMapGeometry.fitting(CGSize(width: 268, height: 200.6)) == 200)
        #expect(ColourMapGeometry.fitting(CGSize(width: -1, height: 10)) == 0)
    }

    @Test func draggingADotIsOneHistoryChange() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.shown.tones.first { !$0.locked })
        let destination = session.destination, stage = session.stage
        session.select(tone.id)
        let changes = session.changeCount
        for (C, h) in [(0.02, 100.0), (0.03, 110.0), (0.04, 120.0)] { session.previewMapValue(tone.id, chroma: C, hue: h) }
        #expect(session.changeCount == changes)
        session.commitMapValue(tone.id, chroma: 0.04, hue: 120)
        #expect(session.changeCount == changes + 1)
        let shown = try #require(session.shown.displayed.tones.first { $0.id == tone.id })
        #expect(abs(shown.color.h - 120) < 0.5)
        #expect(abs(shown.color.C - 0.04) < 0.002, "C \(shown.color.C) at L \(shown.color.L)")
        #expect(session.destination == destination && session.stage == stage)
        #expect(!session.showsToneAlternatives)
    }

    @Test func aLockedToneStaysPutOnTheMap() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.shown.tones.first { !$0.locked })
        session.toggleLock(tone.id)
        let before = try #require(session.shown.tones.first { $0.id == tone.id }).color
        let changes = session.changeCount
        session.previewMapValue(tone.id, chroma: 0.02, hue: 300)
        session.commitMapValue(tone.id, chroma: 0.02, hue: 300)
        #expect(session.changeCount == changes)
        #expect(session.shown.tones.first { $0.id == tone.id }?.color == before)
    }

    // MARK: Colour map, Light view

    @Test func aLightPointGivesItsLightnessAndHueAndBack() {
        for size: CGFloat in [236, 400] {
            let g = ColourMapGeometry(size: size, view: .light)
            for (L, h) in [(0.0, 0.0), (0.25, 40.0), (0.5, 180.0), (0.97, 300.0)] {
                let p = g.point(OKLCH(L: L, C: 0.08, h: h))
                let v = g.values(at: p)
                #expect(abs(v.r - L) < 1e-9, "\(size) \(L)")
                if L > 0 { #expect(abs(v.h - h) < 1e-9) }
            }
            // The solid ring is L 1; past it stays 1.
            #expect(abs(g.values(at: CGPoint(x: g.centre.x + g.radius, y: g.centre.y)).r - 1) < 1e-9)
            #expect(g.values(at: CGPoint(x: g.size, y: g.centre.y)).r == 1)
        }
    }

    @Test func lightViewLabelsAndNoWarmCool() {
        for size: CGFloat in [236, 268, 500] {
            let light = ColourMapLabels.labels(ColourMapGeometry(size: size, view: .light))
            #expect(light.map(\.text) == ["dark", "light"])
            let chroma = ColourMapLabels.labels(ColourMapGeometry(size: size))
            #expect(chroma.map(\.text) == ["warm", "cool"])
            for l in light + chroma {
                // A label up to 40 x 14 from its anchor corner stays inside the map.
                let w: CGFloat = 40, h: CGFloat = 14
                let minX = l.point.x - w * l.anchor.x, minY = l.point.y - h * l.anchor.y
                #expect(minX >= 0 && minX + w <= size && minY >= 0 && minY + h <= size, "\(l.text) \(size)")
            }
        }
    }

    @Test func draggingInLightViewMovesHueAndLightnessKeepingChroma() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.shown.tones.first { !$0.locked })
        let before = try #require(session.shown.displayed.tones.first { $0.id == tone.id }).color
        let changes = session.changeCount
        for (L, h) in [(0.5, 100.0), (0.55, 110.0), (0.6, 120.0)] { session.previewMap(tone.id, (L, h), view: .light) }
        #expect(session.changeCount == changes)
        session.commitMap(tone.id, (0.6, 120), view: .light)
        #expect(session.changeCount == changes + 1)
        let now = try #require(session.shown.displayed.tones.first { $0.id == tone.id }).color
        #expect(abs(now.L - 0.6) < 0.002)
        #expect(abs(now.h - 120) < 0.5)
        let room = MaxChroma.exact(L: now.L, h: now.h, gamut: .sRGB)
        #expect(now.C <= room + 0.002)
        #expect(abs(now.C - min(before.C, room)) < 0.01)
    }

    @Test func lightViewClampsChromaToTheGamut() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.shown.tones.filter { !$0.locked }.max { $0.color.C < $1.color.C })
        let op = try #require(session.mapLightOperation(tone.id, lightness: 0.95, hue: 260))
        guard case .setColor(_, let c) = op else { Issue.record("not a colour"); return }
        #expect(c.C <= MaxChroma.exact(L: c.L, h: c.h, gamut: .sRGB) + 1e-9)
        #expect(c.C < tone.color.C)
    }

    @Test func aLockedToneStaysPutInLightView() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.shown.tones.first { !$0.locked })
        session.toggleLock(tone.id)
        let before = session.shown.tones.first { $0.id == tone.id }?.color
        let changes = session.changeCount
        session.previewMap(tone.id, (0.9, 10), view: .light)
        session.commitMap(tone.id, (0.9, 10), view: .light)
        #expect(session.changeCount == changes)
        #expect(session.shown.tones.first { $0.id == tone.id }?.color == before)
        // A press without moving does not change anything either (ColourMapDrag's slop, in either view).
        let g = ColourMapGeometry(size: 236, view: .light)
        let dot = ColourMapDot(id: tone.id, centre: g.centre, radius: 8, colour: OKLCH(L: 0.5, C: 0, h: 0))
        var drag = try #require(ColourMapDrag.begin(at: g.centre, dots: [dot], locked: []))
        let still = drag.move(to: CGPoint(x: g.centre.x + 1, y: g.centre.y), geometry: g)
        #expect(still == nil)
    }

    @Test func theMapViewIsTheWindows() {
        let a = PaletteSession(), b = PaletteSession()
        #expect(a.colourMapView == .chroma)
        a.colourMapView = .light
        #expect(a.colourMapView == .light && b.colourMapView == .chroma)
        #expect(ColourMapRenderer.render(size: 100, scale: 1, scheme: .dark, view: .light) != nil)
    }

    // MARK: Mood dials

    /// The dials' region in the mood card at a window size: four across the card's inner width, and the height the
    /// bottom row leaves less the card's header, Shuffle strength and the buttons (generous, so this is a floor).
    static func dialRegion(window: CGSize) -> CGSize {
        typealias I = KMetrics.Iterate
        let content = ShellLayout.mainContentSize(window: window, inspector: true)
        let width = content.width - IterateBottomLayout.mapCardWidth(row: content.width) - I.bottomGap
            - 2 * I.panelPadding - 2 * I.dialsPaddingX
        let column = content.height - I.headerHeight - I.gap
        let top = I.cardHeight + I.cardsTrackGap + 40
        let bottom = column - top - I.gap
        let height = bottom - 2 * I.panelPadding - 220
        return CGSize(width: width, height: max(height, MoodDialLayout.height(of: MoodDialLayout.minimum)))
    }

    @Test func dialsAre88AtTheMinimumWindow() {
        let r = Self.dialRegion(window: CGSize(width: KMetrics.Window.minWidth, height: KMetrics.Window.minHeight))
        #expect(MoodDialLayout.size(width: r.width, height: MoodDialLayout.height(of: 88)) == 88)
        // Never below 88, however small.
        #expect(MoodDialLayout.size(width: 100, height: 50) == 88)
    }

    @Test func dialsGrowOnALargeWindowWithNoCap() {
        let r = Self.dialRegion(window: CGSize(width: 2500, height: 1480))
        let size = MoodDialLayout.size(width: r.width, height: r.height)
        #expect(size > 88)
        #expect(4 * size + 3 * KMetrics.Iterate.dialMinGap <= r.width + 0.5)
        #expect(MoodDialLayout.height(of: size) <= r.height + 0.5)
        // No maximum: as large as the room allows (Visar, commit 8cfc8a8).
        let roomy = MoodDialLayout.size(width: 5000, height: 5000)
        #expect(roomy > 300)
        #expect(MoodDialLayout.height(of: roomy) <= 5000 && 4 * roomy + 3 * KMetrics.Iterate.dialMinGap <= 5000)
    }

    @Test func dialSizeIsTheLargestThatFits() {
        let gaps = 3 * KMetrics.Iterate.dialMinGap
        // Width-bound: a short, wide region.
        #expect(MoodDialLayout.size(width: 4 * 150 + gaps, height: 2000) == 150)
        // Height-bound: a tall region.
        #expect(MoodDialLayout.size(width: 3000, height: MoodDialLayout.height(of: 120)) == 120)
        var last: CGFloat = 0
        for w in stride(from: 300.0, through: 1400.0, by: 100.0) {
            let s = MoodDialLayout.size(width: w, height: 1000)
            #expect(s >= last)
            last = s
        }
    }

    /// At 88, 128, 168 and 240: the arc, track and handle scale with the dial; the value text is 0.09 of the
    /// diameter, never below the drawn 11.4; the label is a fixed 15 pt regular line 12 under the dial.
    @Test func dialMetricsScaleWithControl() {
        let label = MoodDialLayout.labelStyle
        #expect(label.size == 15 && label.weight == 400)
        #expect(MoodDialLayout.labelGap == 12)
        let drawn = KDial.valueStyle(88).size
        #expect(abs(drawn - 11.4) < 1e-9)
        for size: CGFloat in [88, 128, 168, 240] {
            #expect(MoodDialLayout.labelStyle == label)
            #expect(MoodDialLayout.height(of: size) - size == 12 + label.lineHeightPoints)
            let value = MoodDialLayout.valueStyle(size).size
            #expect(abs(value - max(drawn, 0.09 * size)) < 1e-9, "\(size)")
            #expect(MoodDialLayout.valueStyle(size).size <= max(11.4, 0.09 * size) + 1e-9)
            #expect(MoodDialLayout.scale(size) == size / 88)
        }
    }

    @Test func handlesAndDotsHaveNoDarkOutline() {
        #expect(KMetrics.Dial.handleBorder == 1)
        let plain = ColourMapDot.rings(selected: false)
        #expect(plain.width == 1.5 && abs(plain.opacity - 0.7) < 1e-9 && plain.gap == nil)
        let selected = ColourMapDot.rings(selected: true)
        #expect(selected.width == 2 && selected.opacity == 1 && selected.gap == 2)
    }

    // MARK: Map card width

    @Test func theMapCardTakesItsShareOfTheBottomRow() {
        typealias I = KMetrics.Iterate
        func width(_ w: CGFloat, _ h: CGFloat) -> (row: CGFloat, card: CGFloat) {
            let row = ShellLayout.mainContentSize(window: CGSize(width: w, height: h), inspector: true).width
            return (row, IterateBottomLayout.mapCardWidth(row: row))
        }
        // At the minimum window the map gives way so Mood's dials sit 16 apart at 88 (D20, Group 11).
        let small = width(1200, 760)
        #expect(small.card == small.row - I.bottomGap - IterateBottomLayout.moodMinimum)
        #expect(small.card == 256)
        for (w, h) in [(CGFloat(1920), CGFloat(1080)), (2500, 1480)] {
            let r = width(w, h)
            #expect(r.card == min(max(300, (r.row * 0.28).rounded(.down)), 520), "\(w)")
            #expect(r.card > 300 && r.card <= 520, "\(w)")
        }
        #expect(IterateBottomLayout.mapCardWidth(row: 4000) == 520)
        #expect(IterateBottomLayout.mapCardWidth(row: 1400) == 392)
    }

    // MARK: Lightness ruler

    @Test func selectingKeepsTheDefaultLayout() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let destination = session.destination, stage = session.stage
        let tones = session.shown.tones
        // Ruler and map: select only.
        session.select(tones[2].id)
        #expect(session.selection == [tones[2].id] && !session.showsToneAlternatives)
        #expect(session.toneInspector != nil)
        // A single click on a card: the same.
        session.clickCard(tones[1].id)
        #expect(session.selection == [tones[1].id] && !session.showsToneAlternatives)
        #expect(session.toneInspector != nil)
        #expect(session.destination == destination && session.stage == stage)
    }

    @Test func toneByToneOpensOnlyOnPurposeAndEscReturns() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let destination = session.destination, stage = session.stage
        let tones = session.shown.tones
        // Double-click a card.
        session.clickCard(tones[0].id, clickCount: 2)
        #expect(session.showsToneAlternatives && session.singleSelection == tones[0].id)
        // Esc returns to the default layout and keeps the selection; again clears it.
        session.escape()
        #expect(!session.showsToneAlternatives && session.selection == [tones[0].id])
        session.escape()
        #expect(session.selection.isEmpty)
        // Return (the view calls openToneByTone with a tone selected); clicking that card again returns.
        session.openToneByTone()
        #expect(!session.showsToneAlternatives)
        session.clickCard(tones[3].id)
        session.openToneByTone()
        #expect(session.showsToneAlternatives)
        session.clickCard(tones[3].id)
        #expect(!session.showsToneAlternatives && session.selection == [tones[3].id])
        // The card's menu and View > Tone by tone.
        session.perform(.toneByTone, on: tones[1].id)
        #expect(session.showsToneAlternatives && session.singleSelection == tones[1].id)
        CommandRouter.perform(.toneByTone, session: session)
        #expect(!session.showsToneAlternatives)
        CommandRouter.perform(.toneByTone, session: session)
        #expect(session.showsToneAlternatives)
        // ⌘-click adds a second tone: tone by tone closes.
        session.clickCard(tones[2].id, adding: true)
        #expect(!session.showsToneAlternatives && session.selection.count == 2)
        // Empty space clears the selection: the inspector shows the palette.
        session.clickEmptySpace()
        #expect(session.selection.isEmpty && session.toneInspector == nil && session.paletteInspector != nil)
        #expect(session.destination == destination && session.stage == stage)
    }

    @Test func doneAndEscReturnFromToneByTone() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let destination = session.destination, stage = session.stage
        let tone = session.shown.tones[2]
        // Done.
        session.clickCard(tone.id, clickCount: 2)
        #expect(session.showsToneAlternatives)
        AlternativesCard.done(session)
        #expect(!session.showsToneAlternatives && session.selection == [tone.id])
        // Done with an alternative being previewed puts the tone back too.
        session.openToneByTone()
        if !session.alternativeRows.isEmpty { session.stepAlternative(1) }
        AlternativesCard.done(session)
        #expect(!session.showsToneAlternatives && session.previewPalette == nil && session.selection == [tone.id])
        // Esc (the window's cancel action runs Done; the view's own key runs escape()): the same.
        session.openToneByTone()
        session.escape()
        #expect(!session.showsToneAlternatives && session.selection == [tone.id])
        #expect(session.destination == destination && session.stage == stage)
    }

    @Test func theCommandPaletteOffersToneByToneWithAToneSelected() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(!CommandState(session: session).isEnabled(.toneByTone))
        #expect(!CommandPaletteSources(session: session).actions.contains { $0.command == .toneByTone })
        session.select(session.shown.tones[0].id)
        #expect(CommandPaletteSources(session: session).actions.contains { $0.command == .toneByTone })
        #expect(CommandPaletteModel.title(of: .toneByTone) == "Open tone by tone")
        // A63 (Group 17): screen 71's View has no Tone by tone; the tone's menu and the command palette keep it.
        #expect(!KoppsaMenus.view.items.contains { $0.command == .toneByTone })
        #expect(ToneMenu.items.contains { $0.action == .toneByTone })
    }

    @Test func aRulerDragIsOneHistoryChangeAndLockedTonesStay() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.shown.tones.first { !$0.locked })
        let changes = session.changeCount
        for L in [0.40, 0.42, 0.44] { session.previewLightness(tone.id, L) }
        session.commitLightness(tone.id, 0.45)
        #expect(session.changeCount == changes + 1)

        session.toggleLock(tone.id)
        let locked = session.changeCount
        let before = session.shown.tones.first { $0.id == tone.id }?.color
        session.previewLightness(tone.id, 0.9)
        session.commitLightness(tone.id, 0.9)
        #expect(session.changeCount == locked)
        #expect(session.shown.tones.first { $0.id == tone.id }?.color == before)
    }

    static func tone(_ id: String, _ v: Double, locked: Bool = false) -> KTrackTone {
        KTrackTone(id: id, value: v, colour: RGBA(r: 0, g: 0, b: 0, a: 1), name: id, locked: locked)
    }

    @Test func pressingAMarkerSelectsAndChangesNothing() {
        var m = KTrackModel(spec: .lightness, tones: [Self.tone("a", 0.3), Self.tone("b", 0.7)], selection: nil)
        var events = m.handle(.dragBegan("b"))
        events += m.handle(.dragBy(fraction: 0))
        events += m.handle(.dragEnded)
        #expect(m.selection == "b")
        #expect(events.allSatisfy { if case .commit = $0 { false } else { true } })
        #expect(abs((m.values["b"] ?? 0) - 0.7) < 1e-9)
    }

    @Test func draggingAMarkerMovesItByThePointerAndCommitsOnce() {
        var m = KTrackModel(spec: .lightness, tones: [Self.tone("a", 0.3)], selection: nil)
        var events = m.handle(.dragBegan("a"))
        for f in [0.05, 0.1, 0.2] { events += m.handle(.dragBy(fraction: f)) }
        events += m.handle(.dragEnded)
        let commits = events.compactMap { if case .commit(let id, let v) = $0 { (id, v) } else { nil } }
        #expect(commits.count == 1)
        #expect(commits.first?.0 == "a")
        let span = KDialSpec.lightness.range.upperBound - KDialSpec.lightness.range.lowerBound
        #expect(abs((commits.first?.1 ?? 0) - (0.3 + 0.2 * span)) < 0.011)
    }

    @Test func aLockedMarkerSelectsButDoesNotMove() {
        var m = KTrackModel(spec: .lightness, tones: [Self.tone("a", 0.3, locked: true)], selection: nil)
        var events = m.handle(.dragBegan("a"))
        events += m.handle(.dragBy(fraction: 0.3))
        events += m.handle(.dragEnded)
        events += m.handle(.keyStep(1))
        events += m.handle(.keyRunEnded)
        #expect(m.selection == "a")
        #expect(events.isEmpty)
        #expect(abs((m.values["a"] ?? 0) - 0.3) < 1e-9)
    }
}
