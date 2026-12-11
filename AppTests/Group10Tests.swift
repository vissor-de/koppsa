import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// Group 10 of the interaction audit's remaining groups: Iterate's main job. Logic and source only: nothing here
/// opens a window.
@MainActor @Suite(.serialized) struct Group10Tests {
    typealias F = OpenPaletteTests

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    // MARK: D13: the selected marker on the bar track

    @Test func theBarTrackRingsTheSelectedTone() throws {
        #expect(KToneTrack.ringsSelected("a", selection: "a"))
        #expect(!KToneTrack.ringsSelected("a", selection: "b"))
        #expect(!KToneTrack.ringsSelected("a", selection: nil))
        #expect(KToneTrack.barRing(selected: true) == KColor.handleRing)
        #expect(KToneTrack.barRing(selected: false) == KColor.markerBarRing)
        let track = try Self.source("App/DesignSystem/Controls/KToneTrack.swift")
        #expect(!track.contains("style == .dots && model.selection"), "selection is drawn in both styles")
        #expect(track.contains(".strokeBorder(Self.barRing(selected: selected)"))
    }

    // MARK: D28: Shuffle found nothing

    @Test func aShuffleThatFindsNothingSaysSo() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tones = try #require(session.document?.palette.tones)
        for t in tones where !t.locked { #expect(session.apply(.setLock(toneID: t.id, locked: true))) }
        let before = session.changeCount
        #expect(!session.shuffleUnlocked())
        #expect(session.changeCount == before)
        #expect(Self.messages(session) == [PaletteSession.shuffleFoundNothing])
        #expect(PaletteSession.shuffleFoundNothing == "No tone fits these limits. Unlock a tone or loosen the mood.")
        session.select(tones[0].id)
        #expect(!session.shuffleSelected())
        #expect(Self.messages(session).count == 2)
    }

    @Test func aShuffleThatWorksShowsNoNotice() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        #expect(Self.messages(session).isEmpty)
    }

    // MARK: D33: B says why it cannot branch

    @Test func bSaysWhyItCannotBranch() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let reason = try #require(session.branchUnavailableReason)
        #expect(!(await session.branchOrSayWhy()))
        #expect(Self.messages(session) == [reason])
        // After a change it branches, and says so (Audit 2, I66).
        #expect(session.shuffleUnlocked())
        await session.flush()
        #expect(await session.branchOrSayWhy())
        #expect(Self.messages(session) == [reason, "Started Branch 2"])
        let menus = try Self.source("App/Commands/KoppsaMenus.swift")
        #expect(menus.contains("case .newBranch: Task { await session.branchOrSayWhy() }"))
        // K5a: CommandState.reason gives every off item its own reason.
        #expect(menus.contains("case .newBranch: return session.branchUnavailableReason"), "the off items say why")
    }

    // MARK: D34: Rename in the palette inspector

    @Test func thePaletteInspectorRenamesThePalette() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let id = try #require(session.document?.id)
        #expect(await session.renamePalette(to: "  Harbour dawn ") == nil)
        #expect(session.document?.name == "Harbour dawn")
        #expect(session.paletteInspector?.name == "Harbour dawn")
        #expect(try await f.store.load(id).name == "Harbour dawn")
        // The store's rule: an empty name is refused with its sentence, and the name stays.
        let refused = await session.renamePalette(to: "   ")
        #expect(refused != nil && !(refused ?? "").isEmpty)
        #expect(session.document?.name == "Harbour dawn")
        let view = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(!view.contains("TODO(H10): Rename"))
        #expect(view.contains("YourLibraryRenameField(text: $draft, style: KType.heading"))
    }

    // MARK: D46: the gamut flag

    @Test func theGamutBadgeFlagsTheTone() async throws {
        #expect(ToneInspectorModel.gamutFlag(OKLCH(L: 0.6, C: 0.05, h: 200)) == "in sRGB")
        let p3Green = OKLCH(RGB(r: 0, g: 1, b: 0, gamut: .displayP3))
        #expect(p3Green.gamutStatus == .p3Only)
        #expect(ToneInspectorModel.gamutFlag(p3Green) == "P3 only")
        #expect(ToneInspectorModel.gamutFlag(OKLCH(L: 0.6, C: 0.5, h: 150)) == "Out of gamut")

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.document?.palette.tones[1])
        session.select(tone.id)
        #expect(session.toneInspector?.gamut == ToneInspectorModel.gamutFlag(tone.color))
        let view = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(view.contains("Text(model.gamut)"))
        #expect(!view.contains("Text(\"in sRGB\")"))
    }

    // MARK: D49: ⌘C through Edit > Copy uses Settings' format

    @Test func editCopyUsesTheSettingsFormat() async throws {
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        let copy = try #require(iterate.range(of: ".onCopyCommand {"))
        let body = iterate[copy.upperBound...].prefix(400)
        #expect(body.contains("session.copyCommand()"))
        #expect(!body.contains("session.copy(.hex)"))

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let settings = AppSettings(defaults: AppSettings.isolatedDefaults())
        settings.copyFormat = .lch
        session.settings = settings
        let board = NSPasteboard(name: NSPasteboard.Name("koppsa-g10-\(UUID().uuidString)"))
        session.pasteboard = board
        let tone = session.shown.displayed.tones[2]
        session.select(tone.id)
        session.copyCommand()
        #expect(board.string(forType: .string) == ToneCopy.lch(tone.color))
    }

    // MARK: D52: Split into two

    @Test func splitIntoTwoSplitsThatToneAndSaysWhyItCannot() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tones = try #require(session.document?.palette.tones)
        let locked = try #require(tones.first { $0.locked })
        let free = tones.filter { !$0.locked }
        #expect(session.splitUnavailableReason(locked.id) == "Unlock the tone to split it")
        #expect(session.splitUnavailableReason(nil) == "Select one tone to split it")
        #expect(session.splitUnavailableReason(free[0].id) == nil)

        // With two tones selected, the card's menu splits the tone it was opened on.
        session.select(free[0].id)
        session.select(free[1].id, adding: true)
        #expect(!session.canSplit)
        session.perform(.split, on: free[1].id)
        #expect(session.selection == [free[1].id])
        #expect(session.splitState?.toneID == free[1].id)
        session.cancelSplit()

        // The locked tone's menu item is off, with its reason.
        session.perform(.split, on: locked.id)
        #expect(session.splitState == nil)
        let view = try Self.source("App/Iterate/IterateView.swift")
        #expect(view.contains("let reason = session.splitUnavailableReason(c.id)"))
    }

    // MARK: D53: Find similar in library for a tone

    @Test func findSimilarForAToneSearchesTheLibraryByItsColour() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.displayed.tones[3]
        session.perform(.findSimilar, on: tone.id)
        #expect(session.pendingLibraryQuery == tone.hex.lowercased())
        #expect(session.destination == .library)
    }

    // MARK: D62: a locked tone in tone by tone

    @Test func aLockedToneSaysItCannotBeSwapped() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tones = try #require(session.document?.palette.tones)
        let locked = try #require(tones.first { $0.locked })
        session.select(locked.id)
        #expect(session.selectedToneLocked)
        #expect(AlternativesCard.hint(locked: true) == "Locked: unlock the tone to swap it")
        #expect(AlternativesCard.hint(locked: false) == AlternativesCard.hint)
        session.select(try #require(tones.first { !$0.locked }).id)
        #expect(!session.selectedToneLocked)
        let view = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(view.contains(".disabled(locked)"))
        #expect(view.contains(".opacity(KMetrics.Control.opacity(enabled: !locked))"))
    }

    // MARK: D77: a change during a split

    @Test func aChangeDuringASplitMergesBackAndSaysSo() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tones = try #require(session.document?.palette.tones)
        let free = tones.filter { !$0.locked }
        session.select(free[0].id)
        session.beginSplit()
        #expect(session.splitState != nil)
        // The split's own controls keep it.
        session.setSplitMode(.hue)
        session.setSplitDistance(0.2)
        #expect(session.splitState != nil)
        #expect(Self.messages(session).isEmpty)

        // A track drag ends it, once, with the notice; the drag is still shown.
        session.previewLightness(free[1].id, 0.5)
        #expect(session.splitState == nil)
        #expect(session.previewPalette != nil)
        #expect(Self.messages(session) == [PaletteSession.splitEndedByEdit])
        session.previewLightness(free[1].id, 0.52)
        #expect(Self.messages(session).count == 1)

        // Keep split records the split with no notice.
        session.previewPalette = nil
        session.select(free[0].id)
        session.beginSplit()
        #expect(session.keepSplit())
        #expect(Self.messages(session).count == 1)
    }

    // MARK: D81: Try in place

    @Test func tryInPlaceShowsPutBackWhileTrying() throws {
        #expect(SuggestionCard.tryTitle(trying: false) == "Try in place")
        #expect(SuggestionCard.tryTitle(trying: true) == "Put back")
        let view = try Self.source("App/Iterate/MissingSplitViews.swift")
        #expect(view.contains("Text(Self.tryTitle(trying: trying))"))
    }
}
