import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H12a: Systemize part 1 (screens 19 and 66): the ramps and semantic tokens as the token system has them
/// (effective refs), the inspector for a step, a token and a ramp, and the edits (re-point, pin, rename, step
/// overrides), each one history record, over a temporary store.
@MainActor @Suite(.serialized) struct SystemizeTests {
    typealias F = OpenPaletteTests

    static func open(_ palette: Palette = Fixtures.fujiDawn) async throws -> (F.Fixture, PaletteSession) {
        let f = try await MissingSplitTests.fixture(palette, name: "Fuji dawn")
        let session = await F.open(f)
        #expect(session.show(.systemize))
        return (f, session)
    }

    /// The token edits saved in history, in order.
    static func tokenEdits(_ f: F.Fixture) async throws -> [TokenEdit] {
        let log = try await f.store.loadHistory(for: f.id)
        return log.records.compactMap { if case .tokens(let e) = $0.change { e } else { nil } }
    }

    static func tokens(_ session: PaletteSession) throws -> TokenSystem { try #require(session.document?.tokens) }

    // MARK: Stage

    @Test func commandThreeShowsSystemize() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        session.show(.iterate)
        #expect(session.show(.systemize))
        #expect(session.stage == .systemize)
        #expect(Stage.systemize.shortcutNumber == 3)
    }

    // MARK: b) What Systemize shows is the token system

    static func expectShown(_ session: PaletteSession) throws {
        let system = try Self.tokens(session)
        let model = try #require(session.systemize)
        // Ramps in system order (palette ramps, then neutral), 11 steps each, colours as the ramp resolves them.
        #expect(model.ramps.map(\.id) == system.ramps.map(\.id))
        #expect(model.ramps.last?.id == "neutral")
        for (row, ramp) in zip(model.ramps, system.ramps) {
            #expect(row.name == ramp.name)
            #expect(row.steps.map(\.label) == ramp.stepNumbers.map { "\($0)" })
            #expect(row.steps.map(\.colour) == ramp.stepIndices.map { ramp.color(at: $0) })
            #expect(row.steps.map(\.anchor) == ramp.stepIndices.map { ramp.anchors[$0] != nil })
            #expect(row.steps.map(\.ref) == ramp.stepIndices.map { StepRef(rampID: ramp.id, step: $0) })
        }
        // Tokens in system order, each mode showing the effective ref after enforcement.
        #expect(model.tokens.map(\.id) == system.semantic.map(\.id))
        for (row, token) in zip(model.tokens, system.semantic) {
            #expect(row.name == token.name)
            #expect(row.pinned == token.pinned)
            for mode in Mode.allCases {
                let e = try #require(system.enforced[token.id]?[mode])
                let cell = row.cell(mode)
                #expect(cell.ref == e.effective)
                #expect(cell.colour == (try system.resolveEffective(tokenID: token.id, mode: mode)))
                if let ramp = system.ramps.first(where: { $0.id == e.effective.rampID }) {
                    #expect(cell.label == "\(ramp.name).\(ramp.stepNumbers[e.effective.step])")
                } else {
                    // H12e: a dark fill ramp step or black, written as its primitive ("neutral-fill.950").
                    #expect(mode == .dark && cell.label == system.primitiveReference(e.effective))
                }
                #expect(row.ratio(mode) == e.ratio)
                #expect(row.passes(mode) == e.passes)
            }
        }
    }

    @Test func rampsAndTokensAreTheSessionsTokenSystem() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        try Self.expectShown(session)
        let model = try #require(session.systemize)
        // Screen 19 for Fuji dawn: Fuji anchored at 800 (doc 07 6.5), Sunrise at 300, neutral last. Ramps take their
        // first anchor tone's name (doc 05 3.2), as screen 19 draws them.
        #expect(model.ramps.last?.name == "neutral")
        let fuji = try #require(model.ramps.first { $0.steps[8].anchor && NumberFormat.hex($0.steps[8].colour) == "#1f40b6" })
        let sunrise = try #require(model.ramps.first { $0.steps[3].anchor && NumberFormat.hex($0.steps[3].colour) == "#fdaa24" })
        #expect(model.ramps.map(\.name) == ["sunrise", "reed", "fuji", "night", "neutral"])
        #expect(fuji.name == "fuji" && sunrise.name == "sunrise")
        // A token with no target reads "ground" when others measure against it.
        let bg = try #require(model.tokens.first { $0.id == "bg" })
        #expect(bg.status == .ground)
        let primary = try #require(model.tokens.first { $0.id == "text.primary" })
        #expect(primary.status == .measured)
    }

    @Test func aPaletteEditInIterateRebuildsWhatSystemizeShows() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let before = try Self.tokens(session)
        session.show(.iterate)
        #expect(session.shuffleUnlocked())
        session.show(.systemize)
        let after = try Self.tokens(session)
        #expect(after != before)
        #expect(after == TokenSystem.rebuild(from: before, palette: session.document!.palette,
                                             roles: session.document!.roles, naming: f.naming))
        try Self.expectShown(session)
    }

    // MARK: c) Each edit is one history record, undone exactly

    /// Runs an edit, checks the one record it adds, then undo restores the previous token system exactly.
    static func expectOneRecord(_ f: F.Fixture, _ session: PaletteSession, _ expected: TokenEdit,
                                _ edit: () -> Bool) async throws {
        await session.flush()
        let before = try Self.tokens(session)
        let count = try await Self.tokenEdits(f).count
        #expect(edit())
        await session.flush()
        let edits = try await Self.tokenEdits(f)
        #expect(edits.count == count + 1)
        #expect(edits.last == expected)
        #expect(try Self.tokens(session) == (try before.applying(expected)))
        #expect(await session.undo())
        #expect(try Self.tokens(session) == before)
    }

    @Test func repointIsOneRecordAndUndoes() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let ref = StepRef(rampID: "neutral", step: 8)
        try await Self.expectOneRecord(f, session, .repoint(tokenID: "text.muted", mode: .dark, to: ref)) {
            session.repoint("text.muted", mode: .dark, to: ref)
        }
        // The same ref again, already user-set, changes nothing and records nothing.
        #expect(session.repoint("text.muted", mode: .dark, to: ref))
        #expect(!session.repoint("text.muted", mode: .dark, to: ref))
    }

    @Test func pinIsOneRecordAndUndoes() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        session.selectToken("text.muted")
        let pinned = try Self.tokens(session).semantic.first { $0.id == "text.muted" }!.pinned
        try await Self.expectOneRecord(f, session, .setPinned(tokenID: "text.muted", !pinned)) {
            session.perform(.pin)
            return true
        }
        // The inspector's control does the same.
        #expect(session.togglePin("text.muted"))
        #expect(try Self.tokens(session).semantic.first { $0.id == "text.muted" }!.pinned == !pinned)
        #expect(SystemizeKey.action(characters: "p", modifiers: []) == .pin)
        #expect(SystemizeKey.action(characters: "p", modifiers: [.command]) == nil)
    }

    @Test func renamesAreOneRecordAndUndo() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let ramp = try #require(try Self.tokens(session).ramps.first { $0.kind == .palette })
        try await Self.expectOneRecord(f, session, .renameRamp(rampID: ramp.id, to: "indigo")) {
            session.renameRamp(ramp.id, to: "indigo") == nil
        }
        try await Self.expectOneRecord(f, session, .renameToken(tokenID: "text.muted", to: "text.quiet")) {
            session.renameToken("text.muted", to: "text.quiet") == nil
        }
        // The same name again is no change.
        let count = try await Self.tokenEdits(f).count
        #expect(session.renameToken("text.muted", to: "text.muted") == nil)
        await session.flush()
        #expect(try await Self.tokenEdits(f).count == count)
    }

    @Test func anOverridePreviewsAndCommitsOnceThenClears() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let ref = StepRef(rampID: "neutral", step: 4)
        session.selectStep(ref)
        let before = try Self.tokens(session)
        let start = before.ramps.first { $0.id == "neutral" }!.color(at: 4)
        // A drag previews without recording.
        session.previewOverride(ref, .lightness, start.L + 0.02)
        session.previewOverride(ref, .lightness, start.L + 0.03)
        #expect(session.document!.tokens == before)
        let shown = try #require(session.systemize)
        #expect(shown.ramps.last!.steps[4].colour.L > start.L)
        let colour = OKLCH(L: start.L + 0.03, C: start.C, h: start.h)
        try await Self.expectOneRecord(f, session, .setOverride(rampID: "neutral", step: 4, colour)) {
            session.commitOverride(ref, .lightness, start.L + 0.03)
        }
        #expect(session.systemize!.ramps.last!.steps[4].colour == start)
        // Set again, then Clear override is its own record.
        #expect(session.commitOverride(ref, .lightness, start.L + 0.03))
        #expect(session.stepInspector(ref)?.overridden == true)
        try await Self.expectOneRecord(f, session, .clearOverride(rampID: "neutral", step: 4)) {
            session.clearOverride(ref)
        }
    }

    // MARK: d) Invalid and reserved names are refused

    @Test func invalidAndReservedNamesAreRefusedWithTheMessage() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        await session.flush()
        let before = try Self.tokens(session)
        let count = try await Self.tokenEdits(f).count
        let ramp = try #require(before.ramps.first { $0.kind == .palette })
        #expect(session.renameRamp(ramp.id, to: "accent") == TokenError.reservedName("accent").message)
        #expect(session.renameRamp(ramp.id, to: "Fuji Blue")
                == TokenError.invalidName("Fuji Blue", reason: "use only lowercase letters, digits and hyphens").message)
        #expect(session.renameRamp(ramp.id, to: "x") == TokenError.invalidName("x", reason: "use 2 to 24 characters").message)
        #expect(session.renameRamp("neutral", to: "grey") == TokenError.neutralRename.message)
        let other = try #require(before.ramps.first { $0.kind == .palette && $0.id != ramp.id })
        #expect(session.renameRamp(ramp.id, to: other.name) == TokenError.duplicateName(other.name).message)
        #expect(session.renameToken("text.muted", to: "text..muted")
                == TokenError.invalidName("text..muted", reason: "a dot needs a name part on both sides").message)
        #expect(session.renameToken("text.muted", to: "text.primary") == TokenError.duplicateName("text.primary").message)
        await session.flush()
        #expect(try Self.tokens(session) == before)
        #expect(try await Self.tokenEdits(f).count == count)
    }

    // MARK: e) The step inspector lists the tokens pointing to it

    @Test func stepInspectorListsExactlyTheTokensPointingToIt() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let system = try Self.tokens(session)
        for ramp in system.ramps {
            for step in ramp.stepIndices {
                let ref = StepRef(rampID: ramp.id, step: step)
                let inspector = try #require(session.stepInspector(ref))
                var expected = [SystemizeUse]()
                for t in system.semantic {
                    let modes = Mode.allCases.filter { system.enforced[t.id]?[$0]?.effective == ref }
                    if !modes.isEmpty { expected.append(SystemizeUse(tokenID: t.id, name: t.name, modes: modes)) }
                }
                #expect(inspector.usedBy == expected, "\(ramp.name) \(step)")
                #expect(inspector.title == "\(ramp.name).\(ramp.stepNumbers[step])")
                #expect(inspector.hex == NumberFormat.hex(ramp.color(at: step)))
                #expect(inspector.against.map(\.name) == ["bg", "surface"])
            }
        }
        // Selecting a step fills the inspector with it.
        let ref = StepRef(rampID: "neutral", step: 0)
        session.selectStep(ref)
        #expect(session.systemizeSelection == .step(ref))
        #expect(session.stepInspector(ref)!.usedBy.contains { $0.tokenID == "bg" && $0.modes == [.light] })
    }

    @Test func tokenInspectorShowsRefsTargetAndRatios() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let system = try Self.tokens(session)
        session.selectToken("text.secondary")
        let model = try #require(session.tokenInspector("text.secondary"))
        let token = system.semantic.first { $0.id == "text.secondary" }!
        #expect(model.target == token.target)
        #expect(model.against.map(\.id) == token.measuredAgainst)
        for mode in Mode.allCases {
            let e = system.enforced["text.secondary"]![mode]!
            #expect(model.chosen(mode) == e.chosen)
            #expect(model.effective(mode) == e.effective)
        }
        let light = try system.resolveEffective(tokenID: "text.secondary", mode: .light)
        for row in model.against {
            let ground = try system.resolveEffective(tokenID: row.id, mode: .light)
            #expect(row.ratio == WCAG.ratio(light.mapped(to: .sRGB), ground.mapped(to: .sRGB)))
        }
        #expect(model.pinLabel == "Pin to \(model.chosenLabel(.light))")
    }

    // MARK: f) Pin survives a rebuild and a relaunch

    @Test func pinSurvivesAPaletteChangeAndARelaunch() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let pinned = try Self.tokens(session).semantic.first { $0.id == "text.muted" }!.pinned
        #expect(session.togglePin("text.muted"))
        session.show(.iterate)
        #expect(session.shuffleUnlocked())
        #expect(try Self.tokens(session).semantic.first { $0.id == "text.muted" }!.pinned == !pinned)
        let again = await HistoryBranchTests.reopen(session, f)
        #expect(again.document?.tokens.semantic.first { $0.id == "text.muted" }?.pinned == !pinned)
        again.show(.systemize)
        #expect(again.systemize?.tokens.first { $0.id == "text.muted" }?.pinned == !pinned)
    }

    // MARK: Arrow keys

    @Test func arrowKeysMoveThroughTheSteps() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let system = try Self.tokens(session)
        let first = system.ramps[0].id, second = system.ramps[1].id
        session.selectStep(StepRef(rampID: first, step: 10))
        session.perform(.move(.right))
        #expect(session.systemizeSelection == .step(StepRef(rampID: first, step: 10)))
        session.perform(.move(.left))
        #expect(session.systemizeSelection == .step(StepRef(rampID: first, step: 9)))
        session.perform(.move(.down))
        #expect(session.systemizeSelection == .step(StepRef(rampID: second, step: 9)))
        session.perform(.move(.up))
        session.perform(.move(.up))
        #expect(session.systemizeSelection == .step(StepRef(rampID: first, step: 9)))
    }

    // MARK: H12b: ramp settings (screen 66)

    static func fujiRamp(_ session: PaletteSession) throws -> Ramp {
        try #require(try Self.tokens(session).ramps.first { $0.name == "fuji" })
    }

    @Test func rampSettingsStartAtTheDefaults() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let id = try Self.fujiRamp(session).id
        let inspector = try #require(session.rampInspector(id))
        #expect(inspector.steps == .eleven && inspector.names == .hundreds)
        #expect(inspector.chromaInLights == 0 && !inspector.warmDarks)
        #expect(inspector.nameOptions.map(\.title) == ["50 to 950", "1 to 11"])
        #expect(inspector.warmCaption == "Hue drifts 6° in 800 to 950")
        #expect(inspector.anchorCaption == "palette tone at 800")
        #expect(inspector.points.count == 11)
    }

    @Test func eachRampSettingIsOneRecordAndUndoes() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let id = try Self.fujiRamp(session).id
        try await Self.expectOneRecord(f, session, .setRampSteps(rampID: id, .nine)) { session.setRampSteps(id, .nine) }
        try await Self.expectOneRecord(f, session, .setRampSteps(rampID: id, .thirteen)) { session.setRampSteps(id, .thirteen) }
        try await Self.expectOneRecord(f, session, .setRampStepNames(rampID: id, .ordinal)) {
            session.setRampStepNames(id, .ordinal)
        }
        try await Self.expectOneRecord(f, session, .setRampChromaInLights(rampID: id, 0.75)) { session.commitRampChroma(id, 0.75) }
        try await Self.expectOneRecord(f, session, .setRampWarmDarks(rampID: id, RampSettings.warmOn)) {
            session.setRampWarm(id, true)
        }
        // The value already set changes nothing and records nothing.
        #expect(!session.setRampSteps(id, .eleven))
        #expect(!session.setRampWarm(id, false))
    }

    @Test func chromaRulerPreviewsWhileDraggingAndCommitsOnce() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        await session.flush()
        let id = try Self.fujiRamp(session).id
        let before = try Self.tokens(session)
        let count = try await Self.tokenEdits(f).count
        session.previewRampChroma(id, 0.4)
        session.previewRampChroma(id, 0.6)
        #expect(try Self.tokens(session) == before)
        #expect(session.rampInspector(id)?.chromaInLights == 0.6)
        let shown = try #require(session.systemize?.ramps.first { $0.id == id })
        let previewRamp = try #require(session.tokenPreview?.ramps.first { $0.id == id })
        #expect(shown.steps.map(\.colour) == previewRamp.stepIndices.map { previewRamp.color(at: $0) })
        #expect(session.commitRampChroma(id, 0.6))
        await session.flush()
        #expect(session.tokenPreview == nil)
        let edits = try await Self.tokenEdits(f)
        #expect(edits.count == count + 1 && edits.last == .setRampChromaInLights(rampID: id, 0.6))
    }

    @Test func theChartAndLabelsFollowStepsAndNames() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let id = try Self.fujiRamp(session).id
        #expect(session.setRampSteps(id, .thirteen))
        var inspector = try #require(session.rampInspector(id))
        #expect(inspector.points.count == 13)
        #expect(inspector.nameOptions.map(\.title) == ["25 to 975", "1 to 13"])
        #expect(inspector.anchorCaption == "palette tone at 800")
        #expect(inspector.warmCaption == "Hue drifts 6° in 800 to 975")
        #expect(session.setRampStepNames(id, .ordinal))
        inspector = try #require(session.rampInspector(id))
        #expect(inspector.anchorCaption == "palette tone at 10")
        #expect(inspector.warmCaption == "Hue drifts 6° in 10 to 13")
        let row = try #require(session.systemize?.ramps.first { $0.id == id })
        #expect(row.steps.map(\.label) == (1...13).map { "\($0)" })
        #expect(session.setRampSteps(id, .nine))
        inspector = try #require(session.rampInspector(id))
        #expect(inspector.points.count == 9 && inspector.nameOptions.map(\.title) == ["100 to 900", "1 to 9"])
        try Self.expectShown(session)
    }

    @Test func aStepCountChangeMovesRefsWithANotice() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        // A user-set ref moves by lightness with a notice; defaults follow the table (H12c).
        #expect(session.repoint("bg", mode: .light, to: StepRef(rampID: "neutral", step: 0)))
        #expect(session.setRampSteps("neutral", .nine))
        let system = try Self.tokens(session)
        let bg = try #require(system.semantic.first { $0.id == "bg" })
        #expect(bg.light == StepRef(rampID: "neutral", step: 0))
        let inspector = try #require(session.rampInspector("neutral"))
        #expect(inspector.notices.contains("bg moved from 50 to 100 because neutral now has 9 steps"))
    }

    @Test func aSelectedStepPastTheEndFollowsToTheLastStep() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let id = try Self.fujiRamp(session).id
        session.selectStep(StepRef(rampID: id, step: 10))
        #expect(session.setRampSteps(id, .nine))
        #expect(session.systemizeSelection == .step(StepRef(rampID: id, step: 8)))
        #expect(session.stepInspector(StepRef(rampID: id, step: 8)) != nil)
        #expect(session.stepInspector(StepRef(rampID: id, step: 9)) == nil)
    }
}
