import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H9b: the strip straight from the engine, the chroma and hue rulers under the dials, image pins from the tones,
/// What's missing (screen 15) and Split (screen 57).
@MainActor @Suite(.serialized) struct MissingSplitTests {
    typealias F = OpenPaletteTests

    /// A store holding one palette, as the H8a fixture does, for palettes other than the seed proposal.
    static func fixture(_ palette: Palette, name: String) async throws -> F.Fixture {
        let naming = try AppServices.bundledTopicData().naming
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-h9b-\(UUID().uuidString)")
        let store = PaletteStore(root: root)
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: naming)
        let doc = try await store.create(name: name, palette: palette, roles: roles, tokens: tokens, topic: nil, libraryOrigin: nil)
        return F.Fixture(root: root, store: store, naming: naming, clock: HandClock(), id: doc.id)
    }

    static func records(_ f: F.Fixture, _ match: (OperationKind) -> Bool) async throws -> Int {
        let log = try await f.store.loadHistory(for: f.id)
        return log.records.filter { if case .palette(let c) = $0.change { match(c) } else { false } }.count
    }

    // MARK: Alternatives straight from the engine

    @Test func stripRowsAreTheEngineRowsAroundTheTone() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked }!
        session.select(tone.id)
        let strip = try #require(Alternatives.strip(for: tone.id, in: session.document!.palette))
        let rows = session.alternativeRows
        for (row, engine) in zip(rows, [strip.hue, strip.chroma, strip.lightness, strip.temperature]) {
            #expect(row.left.count == 5 && row.right.count == 5)
            #expect(row.left.map(\.base) + row.right.map(\.base)
                    == engine.enumerated().filter { $0.offset != Alternatives.currentIndex }.map(\.element.color))
        }
    }

    // MARK: b) Chroma and hue rulers under turned-up dials

    @Test func chromaAndHueRulersLandOnTheDisplayedValueWithOneRecordPerDrag() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.dialStep(.chroma, steps: 30)
        session.dialEnd(.chroma)
        session.dialStep(.temperature, steps: 40)
        session.dialEnd(.temperature)
        session.dialStep(.fade, steps: 30)
        session.dialEnd(.fade)
        let tone = session.shown.tones.first { !$0.locked && $0.color.C > 0.05 }!
        session.select(tone.id)
        func shown() -> OKLCH { session.shown.displayed.tones.first { $0.id == tone.id }!.color }
        let before = session.changeCount

        for C in [0.06, 0.07, 0.08] { session.previewToneValue(tone.id, .chroma, C) }
        #expect(session.changeCount == before)
        session.commitToneValue(tone.id, .chroma, 0.08)
        #expect(session.changeCount == before + 1)
        #expect(abs(shown().C - 0.08) <= 0.0005, "C \(shown().C)")

        for h in [200.0, 210, 220] { session.previewToneValue(tone.id, .hue, h) }
        #expect(session.changeCount == before + 1)
        session.commitToneValue(tone.id, .hue, 220)
        #expect(session.changeCount == before + 2)
        #expect(abs(Hue.difference(from: shown().h, to: 220)) <= 0.1, "h \(shown().h)")

        #expect(await F.runSave(session, f))
        #expect(try await Self.records(f) { if case .setColor = $0 { true } else { false } } == 2)
    }

    // MARK: c) Pins from the tones

    @Test func paletteInspectorPinsComeFromTheTonesPositions() async throws {
        var palette = Fixtures.fujiDawn
        palette.tones[0].origin = .image(imageID: Fixtures.fujiDawnImageID, position: ImagePosition(x: 0.2, y: 0.3))
        palette.tones[2].origin = .image(imageID: Fixtures.fujiDawnImageID, position: ImagePosition(x: 0.7, y: 0.9))
        let f = try await Self.fixture(palette, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let model = try #require(session.paletteInspector)
        #expect(model.pins.map(\.id) == [palette.tones[0].id, palette.tones[2].id])
        #expect(model.pins.map(\.position) == [CGPoint(x: 0.2, y: 0.3), CGPoint(x: 0.7, y: 0.9)])
        let shown = session.shown.displayed.tones
        #expect(model.pins.map(\.colour) == [shown[0].color, shown[2].color])
    }

    // MARK: d) What's missing

    @Test func whatsMissingShowsAtMostThreeAndAddsOneToneAsOneChange() async throws {
        let f = try await Self.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let engine = WhatsMissing.suggestions(for: session.document!.palette)
        #expect(!engine.isEmpty)
        #expect(session.canShowWhatsMissing)
        #expect(!session.whatsMissingOpen)
        session.perform(.whatsMissing)
        #expect(session.whatsMissingOpen)
        let panel = try #require(session.whatsMissing)
        #expect(panel.suggestions.count <= 3)
        #expect(panel.suggestions.map(\.suggestion) == engine)
        #expect(panel.subtitle == "\(engine.count) \(engine.count == 1 ? "gap" : "gaps") found in Fuji dawn")
        for s in panel.suggestions {
            #expect(!s.reason.isEmpty && !s.name.isEmpty)
            let added = try session.document!.palette.adding(s.suggestion).displayed
            #expect(s.strip == added.tones.map(\.color))
            #expect(s.hex.hasPrefix("#") && s.lightness.hasPrefix("L "))
        }
        // Try in place: a preview only.
        let count = session.shown.tones.count
        let changes = session.changeCount
        session.tryMissing(0)
        #expect(session.shown.tones.count == count + 1)
        #expect(session.changeCount == changes)
        session.escape()
        #expect(session.shown.tones.count == count)
        #expect(session.whatsMissingOpen)

        // Add: exactly one tone, one change, and the panel closes.
        #expect(session.addMissing(0))
        #expect(session.document!.palette.tones.count == count + 1)
        #expect(session.changeCount == changes + 1)
        #expect(!session.whatsMissingOpen)
        #expect(await F.runSave(session, f))
        #expect(try await Self.records(f) { if case .addSuggestion = $0 { true } else { false } } == 1)

        // Dismiss closes it.
        session.toggleWhatsMissing()
        #expect(session.whatsMissingOpen == session.canShowWhatsMissing)
        session.closeWhatsMissing()
        #expect(!session.whatsMissingOpen)
    }

    @Test func reasonsUseTheRulesInPlainWords() async throws {
        let f = try await Self.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.toggleWhatsMissing()
        let panel = try #require(session.whatsMissing)
        let tones = session.document!.palette.tones
        func name(_ id: UUID) -> String { session.toneName(tones.first { $0.id == id }!) }
        for s in panel.suggestions {
            switch s.suggestion.kind {
            case .lightnessGap(let lighter, let darker):
                #expect(s.reason.hasPrefix("Nothing sits between \(name(lighter)) and \(name(darker)). Lightness jumps from "))
            case .signal(let near):
                #expect(s.name == "Signal")
                #expect(s.reason == "\(name(near)) is close to red, so errors would look like part of the palette. A cleaner red keeps them apart.")
            default:
                #expect(!s.reason.isEmpty)
            }
        }
    }

    @Test func hueLessPaletteGetsSuggestionsWithoutChroma() async throws {
        let greys = [0.3, 0.5, 0.6].map { Tone(color: OKLCH(L: $0, C: 0, h: 0), weight: 1.0 / 3) }
        let palette = try Palette(name: "Greys", tones: greys, source: .manual)
        let f = try await Self.fixture(palette, name: "Greys")
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.toggleWhatsMissing()
        let panel = try #require(session.whatsMissing)
        #expect(!panel.suggestions.isEmpty)
        // The tones placed at the palette's hue centre carry no chroma (C4b); the accent is a colour by its rule.
        let centred = panel.suggestions.filter { s in
            switch s.suggestion.kind { case .accent, .signal: false; default: true }
        }
        #expect(!centred.isEmpty)
        #expect(centred.allSatisfy { $0.suggestion.color.C == 0 })
    }

    @Test func noSuggestionsMeansTheButtonIsOff() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        if WhatsMissing.suggestions(for: session.document!.palette).isEmpty {
            #expect(!session.canShowWhatsMissing)
            session.toggleWhatsMissing()
            #expect(!session.whatsMissingOpen)
        }
        #expect(IterateKey.action(characters: "w", modifiers: []) == .whatsMissing)
    }

    // MARK: e) Split

    @Test(arguments: SplitMode.allCases)
    func splitGivesTwoTonesAsOneChange(_ mode: SplitMode) async throws {
        let f = try await Self.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked && $0.hex == "#1F40B6" }!
        session.select(tone.id)
        #expect(session.canSplit)
        let before = session.document!.palette
        let changes = session.changeCount
        session.beginSplit()
        session.setSplitMode(mode)
        let model = try #require(session.splitModel)
        #expect(model.title == "\(session.toneName(tone)) into two")
        #expect(model.mode == mode)
        let expected = try before.splitting(tone.id, mode: mode)
        #expect(session.shown == expected)
        // H10: the lighter result first, as screen 57 draws them (display order only).
        #expect(model.results == expected.displayed.tones.filter { !before.tones.map(\.id).contains($0.id) || $0.id == tone.id }
            .map(\.color).sorted { $0.L > $1.L })
        #expect(model.before == before.displayed.tones.map(\.color))
        #expect(model.after == expected.displayed.tones.map(\.color))
        #expect(session.changeCount == changes)

        #expect(session.keepSplit())
        let after = session.document!.palette
        #expect(after == expected)
        #expect(session.changeCount == changes + 1)
        let new = after.tones.filter { !before.tones.map(\.id).contains($0.id) || $0.id == tone.id }
        #expect(new.count == 2)
        #expect(abs(new.reduce(0) { $0 + $1.weight } - tone.weight) < 1e-12)
        // Audit 2, I5 (decided): only the first new tone is selected.
        #expect(session.selection == [new[0].id])
        #expect(session.splitState == nil)
        #expect(await F.runSave(session, f))
        #expect(try await Self.records(f) { if case .split = $0 { true } else { false } } == 1)
    }

    @Test func escAndMergeBackRestoreExactly() async throws {
        let f = try await Self.fixture(Fixtures.fujiDawn, name: "Fuji dawn")
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = session.shown.tones.first { !$0.locked }!
        let before = session.shown
        let changes = session.changeCount
        session.perform(.split, on: tone.id)
        #expect(session.splitState?.toneID == tone.id)
        session.setSplitMode(.hue)
        #expect(session.shown != before)
        session.escape()
        #expect(session.shown == before)
        #expect(session.splitState == nil)
        #expect(session.selection == [tone.id])
        session.beginSplit()
        session.cancelSplit()
        #expect(session.shown == before)
        #expect(session.changeCount == changes)
        // A locked tone cannot split.
        let locked = Fixtures.fujiDawn.tones.first { $0.locked }
        if let locked {
            session.select(locked.id)
            #expect(!session.canSplit)
        }
    }
}
