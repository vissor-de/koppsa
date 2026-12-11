import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import Testing
@testable import Koppsa

/// The crash fix: with no palette open the session has no palette (there is no placeholder), the command palette
/// opens without palette commands, and every command and session action runs without trapping. Nothing here
/// opens a window: AppKit's own actions go to a stub environment.
@MainActor struct NoPaletteTests {
    /// Records what the environment was asked to do instead of doing it.
    final class Calls {
        var system: [CommandID] = []
        var urls: [URL] = []
        var windows: [NewWindowKind] = []
        var picks = 0
        var about = 0
    }

    static func env(_ calls: Calls) -> CommandEnvironment {
        CommandEnvironment(openURL: { calls.urls.append($0) }, openAbout: { calls.about += 1 },
                           newWindow: { calls.windows.append($0) }, system: { calls.system.append($0) },
                           openSettings: { calls.system.append(.settings) }, pickColour: { _ in calls.picks += 1 })
    }

    @Test func theSessionReadsWithNoPalette() {
        let session = PaletteSession()
        #expect(session.document == nil)
        #expect(session.palette == nil)
        #expect(session.paletteInspector == nil)
        #expect(session.similarRequest == nil)
        #expect(!session.canExportAgain)
        for dial in DialState.Dial.allCases { _ = session.dialValue(dial) }
        #expect(!session.addTone(OKLCH(L: 0.5, C: 0.1, h: 30)))
    }

    @Test func theCommandListHasNoPaletteCommands() {
        let session = PaletteSession()
        let sources = CommandPaletteSources(session: session)
        #expect(!sources.hasPalette)
        let ids = Set(sources.actions.map(\.command))
        #expect(ids.isDisjoint(with: CommandState.paletteCommands))
        for id: CommandID in [.topic, .image, .seed, .harmony, .newWindow, .settings, .shortcuts, .koppsaGuide] {
            #expect(ids.contains(id), "\(id) is missing")
        }

        // The palette model opens over it and is usable: rows, a query, a colour, moving and running.
        let model = CommandPaletteModel(sources: sources)
        var ran: [CommandPaletteAction] = []
        model.perform = { ran.append($0) }
        #expect(!model.items.isEmpty)
        #expect(model.items.allSatisfy {
            if case .command(let id) = $0.action { !CommandState.paletteCommands.contains(id) } else { true }
        })
        model.query = "top"
        #expect(model.items.contains { $0.action == .command(.topic) })
        model.query = "#c85c2e"
        #expect(!model.items.contains { if case .addAsTone = $0.action { true } else { false } })
        model.move(1)
        model.run()
        #expect(ran.count == 1)
    }

    @Test func everyCommandRunsWithNoPalette() async {
        let calls = Calls()
        let env = Self.env(calls)
        for id in CommandID.allCases {
            let session = PaletteSession()
            CommandRouter.perform(id, session: session, env: env)
            #expect(session.document == nil, "\(id)")
        }
        // Non-palette commands do their job.
        let session = PaletteSession()
        for (id, destination) in [(CommandID.topic, Destination.topic), (.image, .image), (.seed, .seed),
                                  (.harmony, .harmony), (.library, .library)] {
            CommandRouter.perform(id, session: session, env: env)
            #expect(session.destination == destination)
        }
        #expect(calls.system.contains(.settings))
        #expect(calls.urls.contains(KoppsaMenus.guideURL))
        #expect(calls.windows == [.window, .tab])
        #expect(calls.picks == 1 && calls.about == 1)
        // Palette commands were not run.
        #expect(!calls.system.isEmpty && calls.system.allSatisfy { !CommandState.paletteCommands.contains($0) })
    }

    @Test func everyCommandPaletteRowRunsWithNoPalette() {
        let calls = Calls()
        let session = PaletteSession()
        let colour = OKLCH(L: 0.6, C: 0.12, h: 40)
        for action: CommandPaletteAction in [.useAsSeed(colour), .findInLibrary("dawn"), .addAsTone(colour),
                                              .openPalette("kp-0005"), .openCollection("x"), .searchTopic("tea")] {
            CommandRouter.perform(action, session: session, env: Self.env(calls))
        }
        #expect(session.document == nil && session.palette == nil)
        #expect(session.destination == .topic)
    }

    /// The palette's own actions, called directly (as a stale key handler could), change nothing and do not trap.
    @Test func paletteActionsDoNothingWithNoPalette() async {
        let session = PaletteSession()
        #expect(!session.shuffleUnlocked())
        session.shuffleSelected()
        session.shuffleWithinMood()
        session.toggleLockOnSelection()
        session.beginSplit()
        #expect(!session.removeSelected())
        session.toggleWhatsMissing()
        session.toggleCompare()
        session.roleShuffle()
        for dial in DialState.Dial.allCases { session.dialMove(dial, by: 0.1) }
        await session.undo()
        await session.redo()
        await session.newBranch()
        await session.saveVersion()
        await session.exportAgain()
        await session.flush()
        #expect(session.document == nil && session.palette == nil)
    }
}

/// Crash sweep: one test per fix whose failure input can be built without UI.
@MainActor struct AppCrashSweepTests {
    @Test func renderersDrawNothingAtZeroSize() {
        #expect(KWheelRenderer.render(diameter: 0, scale: 2, inner: 0) == nil)
        #expect(KWheelRenderer().ring(diameter: 0, scale: 2, scheme: .dark) == nil)
        #expect(ColourMapRenderer.render(size: 0, scale: 2, scheme: .dark) == nil)
        #expect(ColourMapRenderer().image(size: 0, scale: 0, scheme: .light) == nil)
    }

    @Test func toneTrackWithTwoTonesOfOneID() {
        let a = KTrackTone(id: "t", value: 0.3, colour: RGBA(r: 0, g: 0, b: 0, a: 1), name: "A")
        let b = KTrackTone(id: "t", value: 0.7, colour: RGBA(r: 0, g: 0, b: 0, a: 1), name: "B")
        let model = KTrackModel(spec: .lightness, tones: [a, b], selection: nil)
        #expect(model.values.count == 1)
        #expect(abs((model.values["t"] ?? 0) - 0.3) < 1e-9)
    }

    @Test func curatorEditorForAMissingDraftIsNil() {
        let world = CuratorTests.World()
        defer { world.cleanUp() }
        let service = world.service()
        #expect(CuratorEditor(service: service, draftID: UUID()) == nil)
        #expect(service.editor(for: UUID()) == nil)
    }

    @Test func draftStoreWithNoFolder() {
        let store = CuratorDraftStore(folder: nil)
        store.remove(UUID())
        #expect(store.load().isEmpty)
    }

    /// A copied palette folder: two folders hold one palette ID. Sorting by lightness and the sections still work.
    @Test func yourLibraryWithTwoFoldersOfOnePalette() async throws {
        let s = try await YourLibraryTests.setup()
        defer { s.cleanUp() }
        let id = try #require(s.ids["Fuji dawn"])
        let folders = s.root.appendingPathComponent("Palettes")
        try FileManager.default.copyItem(at: folders.appendingPathComponent(id.uuidString),
                                         to: folders.appendingPathComponent(UUID().uuidString))
        await s.model.reload()
        await s.model.setSort(.lightness)
        await s.model.setSort(.project)
        #expect(s.model.palettes.contains { $0.id == id })
        _ = s.model.sections
    }
}
