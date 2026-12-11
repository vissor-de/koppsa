import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import SwiftUI
import Testing
@testable import Koppsa

/// H9a: the hidden test host, the lightness track on the displayed palette, the tone selected state (screen 14:
/// inspector, alternatives) and the copy menu (screen 58).
@MainActor @Suite(.serialized) struct ToneSelectedTests {
    typealias F = OpenPaletteTests

    static func pasteboard() -> NSPasteboard { NSPasteboard(name: NSPasteboard.Name("koppsa-test-\(UUID().uuidString)")) }

    // MARK: a) The test host shows nothing

    @Test func testHostHasNoWindowsAndNoDockIcon() {
        #expect(AppServices.isTesting)
        #expect(NSApplication.shared.activationPolicy() == .prohibited)
        #expect(NSApplication.shared.windows.filter(\.isVisible).isEmpty)
    }

    // MARK: b) The lightness track shows and edits the displayed palette

    @Test func trackMarkersAreTheDisplayedLightnessAndDragsLandOnTheTarget() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.dialStep(.contrast, steps: 40)
        session.dialEnd(.contrast)
        session.dialStep(.fade, steps: 50)
        session.dialEnd(.fade)
        let shown = session.shown.displayed
        #expect(shown.tones.map(\.color.L) != session.shown.tones.map(\.color.L))
        let markers = IterateTrack.tones(session.shown)
        #expect(markers.map(\.value) == shown.tones.map(\.color.L))
        let cards = IterateCard.cards(shown, naming: f.naming)
        #expect(markers.map(\.value) == cards.map(\.colour.L))

        let tone = session.shown.tones.first { !$0.locked }!
        let changes = session.changeCount
        for L in [0.50, 0.55, 0.60] { session.previewLightness(tone.id, L) }
        #expect(session.changeCount == changes)
        session.commitLightness(tone.id, 0.62)
        #expect(session.changeCount == changes + 1)
        let now = session.shown.displayed.tones.first { $0.id == tone.id }!.color.L
        #expect(abs(now - 0.62) < 0.001)
        #expect(await F.runSave(session, f))
        let log = try await f.store.loadHistory(for: f.id)
        let setColors = log.records.filter { if case .palette(.setColor) = $0.change { true } else { false } }
        #expect(setColors.count == 1)
    }

    // MARK: c) The inspector

    @Test func selectingFillsTheToneInspectorAndDeselectingShowsThePalette() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.toneInspector == nil)
        #expect(session.paletteInspector?.name == "Analogous")
        let tones = session.shown.displayed.tones
        session.select(tones[3].id)
        let i = try #require(session.toneInspector)
        let c = tones[3].color
        #expect(i.position == "Tone 4 of \(tones.count)")
        #expect(i.hex == tones[3].hex.lowercased())
        #expect(i.lightness == NumberFormat.fixed(c.L, 3))
        #expect(i.chroma == NumberFormat.fixed(c.C, 4))
        #expect(i.hue == NumberFormat.fixed(c.h, 1) + "°")
        #expect(i.lch == "\(NumberFormat.fixed(c.L * 100, 1))% \(NumberFormat.fixed(c.C, 3)) \(NumberFormat.fixed(c.h, 1))")
        #expect(i.against.count == tones.count - 1)
        for row in i.against {
            let other = tones.first { $0.id == row.id }!
            #expect(row.ratio == NumberFormat.fixed(WCAG.ratio(other.color, c), 2))
            let r = WCAG.ratio(other.color, c)
            #expect(row.grade == (r >= 4.5 ? .aa : r >= 3 ? .aaLarge : .no))
        }
        #expect(i.locked == tones[3].locked)
        session.clearSelection()
        #expect(session.toneInspector == nil)
        #expect(session.paletteInspector != nil)
        // Two tones: no tone inspector, no strip (doc 06: alternatives closed).
        session.select(tones[1].id)
        session.select(tones[2].id, adding: true)
        #expect(session.toneInspector == nil)
        #expect(session.alternativeRows.isEmpty)
    }

    @Test func paletteInspectorShowsTheSignatureAndContrastGrid() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let p = try #require(session.paletteInspector)
        let s = session.shown.displayed.signature
        #expect(p.signature.map(\.name) == ["Lightness", "Contrast", "Chroma", "Temperature", "Hue spread"])
        #expect(p.signature.map(\.value) == [NumberFormat.fixed(s.Lmean, 2), NumberFormat.fixed(s.contrast, 2),
                                             NumberFormat.fixed(s.Cmean, 3), KValueFormat(decimals: 2, signed: true).string(s.temperature),
                                             NumberFormat.fixed(s.hueSpread, 2)])
        let n = session.shown.tones.count
        #expect(p.grid.count == n && p.grid.allSatisfy { $0.count == n })
        let t = session.shown.displayed.tones
        #expect(p.grid[0][1].ratio == NumberFormat.fixed(WCAG.ratio(t[0].color, t[1].color), 1))
        #expect(p.grid[1][1].ratio == nil)
        #expect(p.grid[0][1].dimmed == (WCAG.ratio(t[0].color, t[1].color) < 3))
    }

    // MARK: d) Alternatives

    @Test func alternativesPreviewAcceptCancelAndStep() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked }!
        session.select(tone.id)
        let rows = session.alternativeRows
        #expect(rows.map(\.title) == ["Hue", "Chroma", "Lightness", "Warmer, cooler"])
        let strip = try #require(Alternatives.strip(for: tone.id, in: session.document!.palette))
        // H9b: the engine's rows hold the tone itself in the middle; the strip shows it as the current swatch.
        #expect(rows.map { $0.left.count + $0.right.count }
                == [strip.hue.count - 1, strip.chroma.count - 1, strip.lightness.count - 1, strip.temperature.count - 1])
        let list = session.alternativeList
        #expect(!list.isEmpty)
        let before = session.shown
        let plain = session.changeCount

        // Click: a preview, no history.
        session.clickAlternative(2)
        #expect(session.changeCount == plain)
        #expect(session.shown.tones.first { $0.id == tone.id }!.color == list[2])
        #expect(session.document!.palette == before)

        // esc: the palette exactly as it was.
        session.escape()
        #expect(session.shown == before)
        #expect(session.previewPalette == nil)
        #expect(session.selection == [tone.id])

        // ← →: previews in order.
        session.stepAlternative(1)
        #expect(session.shown.tones.first { $0.id == tone.id }!.color == list[0])
        session.stepAlternative(1)
        session.stepAlternative(1)
        #expect(session.shown.tones.first { $0.id == tone.id }!.color == list[2])
        session.stepAlternative(-1)
        #expect(session.shown.tones.first { $0.id == tone.id }!.color == list[1])
        #expect(session.changeCount == plain)

        // Return accepts: one change.
        #expect(session.acceptAlternative())
        #expect(session.changeCount == plain + 1)
        #expect(session.document!.palette.tones.first { $0.id == tone.id }!.color == list[1])
        #expect(session.previewPalette == nil)
        // Clicking the previewed candidate again accepts it.
        session.clickAlternative(0)
        session.clickAlternative(0)
        #expect(session.changeCount == plain + 2)
        #expect(await F.runSave(session, f))
        let log = try await f.store.loadHistory(for: f.id)
        #expect(log.records.filter { if case .palette(.setColor) = $0.change { true } else { false } }.count == 2)
        // esc with nothing previewed clears the selection.
        session.escape()
        #expect(session.selection.isEmpty)
    }

    @Test func alternativeRowsAreOrderedAroundTheCurrentTone() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked }!
        session.select(tone.id)
        let c = tone.color
        let rows = Dictionary(uniqueKeysWithValues: session.alternativeRows.map { ($0.title, $0) })
        let light = try #require(rows["Lightness"])
        #expect(light.left.allSatisfy { $0.base.L < c.L } && light.right.allSatisfy { $0.base.L > c.L })
        #expect(light.left.map(\.base.L) == light.left.map(\.base.L).sorted())
        let chroma = try #require(rows["Chroma"])
        #expect(chroma.left.allSatisfy { $0.base.C < c.C } && chroma.right.allSatisfy { $0.base.C >= c.C })
        let hue = try #require(rows["Hue"])
        let d = hue.left.map { Hue.difference(from: c.h, to: $0.base.h) } + hue.right.map { Hue.difference(from: c.h, to: $0.base.h) }
        #expect(d == d.sorted())
        let warm = try #require(rows["Warmer, cooler"])
        let toWarm = Hue.difference(from: c.h, to: 55)
        #expect(warm.left.allSatisfy { Hue.difference(from: c.h, to: $0.base.h).sign == toWarm.sign })
        // The flat list for ← → runs row by row, left to right.
        #expect(session.alternativeList == session.alternativeRows.flatMap { ($0.left + $0.right).map(\.base) })
    }

    @Test func lockedToneOffersNoAlternativePreview() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let found = session.shown.tones.first { $0.locked }
        let locked = try #require(found)
        session.select(locked.id)
        let before = session.shown
        session.stepAlternative(1)
        session.clickAlternative(0)
        #expect(session.shown == before)
        #expect(!session.acceptAlternative())
    }

    // MARK: e) Copy

    @Test func copyFormats() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let board = Self.pasteboard()
        session.pasteboard = board
        let tones = session.shown.displayed.tones
        session.select(tones[3].id)
        let c = tones[3].color

        session.copy(.hex)
        #expect(board.string(forType: .string) == tones[3].hex.lowercased())
        #expect(session.copied?.text == tones[3].hex.lowercased())
        session.copy(.lch)
        #expect(board.string(forType: .string)
                == "\(NumberFormat.fixed(c.L * 100, 1))% \(NumberFormat.fixed(c.C, 3)) \(NumberFormat.fixed(c.h, 1))")
        session.copy(.p3)
        #expect(board.string(forType: .string) == NumberFormat.displayP3(c))
        session.copy(.cssVariable)
        let css = try #require(board.string(forType: .string))
        #expect(css.hasPrefix("--color-") && css.hasSuffix(": \(tones[3].hex.lowercased());"))
        session.copy(.swiftUI)
        let swift = try #require(board.string(forType: .string))
        #expect(swift.hasPrefix("Color(red: ") && swift.hasSuffix(")"))

        // Several tones: one line each, in palette order, whatever the selection order.
        session.select(tones[4].id)
        session.select(tones[0].id, adding: true)
        session.select(tones[2].id, adding: true)
        session.copy(.hex)
        #expect(board.string(forType: .string) == [0, 2, 4].map { tones[$0].hex.lowercased() }.joined(separator: "\n"))

        for format in ToneCopy.Format.allCases {
            session.copy(format)
            let text = board.string(forType: .string)!.lowercased()
            #expect(!text.contains("oklab") && !text.contains("oklch"))
        }
        // Nothing selected: nothing copied.
        session.clearSelection()
        board.clearContents()
        session.copy(.hex)
        #expect(board.string(forType: .string) == nil)
    }

    @Test func copyKeysAndMenuItems() {
        #expect(IterateKey.copyFormat(characters: "c", modifiers: [.command]) == .hex)
        #expect(IterateKey.copyFormat(characters: "c", modifiers: [.option, .command]) == .lch)
        #expect(IterateKey.copyFormat(characters: "ç", modifiers: [.option, .command]) == .lch)
        #expect(IterateKey.copyFormat(characters: "c", modifiers: []) == nil)
        #expect(ToneMenu.items.map(\.title) == ["Tone by tone", "Copy hex", "Copy as LCH", "Copy as CSS variable", "Copy as SwiftUI Color",
                                                "Lock tone", "Split into two", "Find similar in library", "Remove tone"])
        #expect(ToneMenu.items.allSatisfy { !$0.title.lowercased().contains("oklch") && !$0.title.lowercased().contains("oklab") })
    }

    @Test func removeTakesTheSelectedToneOut() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked }!
        let count = session.shown.tones.count
        session.select(tone.id)
        #expect(session.removeSelected())
        #expect(session.shown.tones.count == count - 1)
        #expect(session.selection.isEmpty)
    }
}
