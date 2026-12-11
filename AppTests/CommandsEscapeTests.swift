import Foundation
import SwiftUI
import KoppsaEngine
import Testing
@testable import Koppsa

/// Group 2 of docs/notes/interaction-audit.md: the command palette, History, Branch and Esc. Logic only; nothing
/// is put on screen.
@MainActor @Suite(.serialized) struct CommandsEscapeTests {
    typealias F = OpenPaletteTests

    /// The command palette as the window wires it: a row runs through the router, the palette closed first.
    static func commandPalette(_ session: PaletteSession) -> CommandPaletteModel {
        session.commandPaletteOpen = true
        let model = CommandPaletteModel(sources: CommandPaletteSources(session: session))
        model.perform = { action in
            session.commandPaletteOpen = false
            CommandRouter.perform(action, session: session)
        }
        model.isOpen = true
        return model
    }

    // MARK: A47, A52, A81: ⌘K Return runs the highlighted row; keys never act behind the palette

    @Test func returnRunsTheHighlightedCommand() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let palette = Self.commandPalette(session)
        // The list is built while the palette is open, and still lists what the window can run.
        #expect(palette.items.contains { $0.action == .command(.shuffleUnlocked) })
        // While it is open, single-key commands are disabled, so their keys type into its field and nothing
        // changes behind.
        let open = CommandState(session: session)
        for id in [CommandID.shuffleUnlocked, .shuffleOne, .lockTone, .newBranch, .whatsMissing, .showHistory, .apply] {
            #expect(!open.isEnabled(id), "\(id)")
        }
        #expect(open.isEnabled(.quit) && open.isEnabled(.close))
        let before = session.changeCount
        CommandRouter.perform(.shuffleUnlocked, session: session)
        #expect(session.changeCount == before)

        // Typing filters, the arrows move, Return runs the highlighted row.
        palette.query = "shuffle"
        let row = try #require(palette.items.firstIndex { $0.action == .command(.shuffleUnlocked) })
        palette.select(row)
        palette.run()
        #expect(!palette.isOpen && !session.commandPaletteOpen)
        #expect(palette.query.isEmpty)
        #expect(session.changeCount == before + 1)
    }

    @Test func theShortcutsSheetKeepsKeysFromTheWindowToo() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.shortcutsSheetOpen = true
        #expect(!CommandState(session: session).isEnabled(.shuffleUnlocked))
        session.shortcutsSheetOpen = false
        #expect(CommandState(session: session).isEnabled(.shuffleUnlocked))
    }

    /// A48: the Settings row opens Settings.
    @Test func theSettingsRowOpensSettings() {
        let session = PaletteSession()
        var opened = 0
        var env = CommandEnvironment()
        env.system = { _ in }
        env.openSettings = { opened += 1 }
        CommandRouter.perform(.command(.settings), session: session, env: env)
        #expect(opened == 1)
    }

    // MARK: A28, A71, D102: History on every stage

    @Test func historyOpensOnEveryStageWithAPalette() async throws {
        let empty = PaletteSession()
        #expect(!CommandState(session: empty).isEnabled(.showHistory))
        #expect(!CommandPaletteSources(session: empty).actions.contains { $0.command == .showHistory })
        await empty.openHistory()
        #expect(!empty.historyOpen)

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        await session.flush()
        for stage in [Stage.iterate, .apply, .systemize, .export] {
            #expect(session.show(stage))
            session.inspectorVisible = false
            #expect(CommandState(session: session).isEnabled(.showHistory), "\(stage)")
            #expect(CommandPaletteSources(session: session).actions.contains { $0.command == .showHistory })
            await session.openHistory()
            #expect(session.historyOpen && session.inspectorVisible, "\(stage)")
            #expect(session.historyPanel != nil, "\(stage)")
            // The history panel is the inspector there, scrolling as one with no inner scroll box (D112).
            #expect(InspectorView<EmptyView>.scrolls(for: session))
            session.closeHistory()
        }
    }

    // MARK: D2, D97: Branch at the latest change

    @Test func branchAtTheLatestChangeCreatesAndSwitches() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        // Nothing to branch from yet: disabled, with the reason as its tooltip.
        await session.syncHistory()
        #expect(!session.canBranch && session.branchUnavailableReason != nil)
        #expect(PaletteSession().branchUnavailableReason == "Open a palette to branch it")

        #expect(session.shuffleUnlocked())
        await session.syncHistory()
        let palette = session.document!.palette
        let before = try #require(session.document!.historyCursor)
        #expect(session.canBranch && session.branchUnavailableReason == nil)
        #expect(CommandState(session: session).isEnabled(.newBranch))
        #expect(await session.newBranch())
        await session.syncHistory()
        let branches = session.branchList
        #expect(branches.count == 2)
        let current = try #require(branches.first { $0.isCurrent })
        #expect(!current.isMain && current.name == "Branch 2")
        #expect(session.document!.historyCursor == current.head && current.head != before)
        // The state is the one branched from.
        #expect(session.document!.palette == palette)
        // A change continues the new branch; the main line keeps its own.
        #expect(session.shuffleUnlocked())
        await session.syncHistory()
        #expect(session.branchList.count == 2)
    }

    // MARK: Esc: one level per press, on every screen

    @Test func escClosesTheCommandPaletteAndTheSheetFirst() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.select(session.document!.palette.tones[0].id)
        session.commandPaletteOpen = true
        #expect(EscapeRouter.escape(session))
        #expect(!session.commandPaletteOpen && !session.selection.isEmpty)
        session.shortcutsSheetOpen = true
        #expect(EscapeRouter.escape(session))
        #expect(!session.shortcutsSheetOpen && !session.selection.isEmpty)
    }

    /// D57: tone by tone closes in one press, then the selection, then nothing is left.
    @Test func escOnIterate() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.select(session.document!.palette.tones[0].id)
        session.openToneByTone()
        #expect(session.toneByTone)
        #expect(EscapeRouter.escape(session))
        #expect(!session.toneByTone && !session.selection.isEmpty)
        #expect(EscapeRouter.escape(session))
        #expect(session.selection.isEmpty)
        #expect(!EscapeRouter.escape(session))

        // What's missing, then nothing.
        session.toggleWhatsMissing()
        #expect(session.whatsMissingOpen)
        #expect(EscapeRouter.escape(session))
        #expect(!session.whatsMissingOpen)
    }

    @Test func escOnApplyAndExport() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.show(.apply))
        session.openRoleShuffle()
        #expect(session.roleShuffleOpen)
        #expect(EscapeRouter.escape(session))
        #expect(!session.roleShuffleOpen)
        #expect(!EscapeRouter.escape(session))
        #expect(session.show(.export))
        #expect(!EscapeRouter.escape(session))
    }

    /// A15, B46: Topic's Esc stops the thinking, then closes Explain.
    @Test func escOnTopic() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let model = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        await model.run("calm warm bold playful mount fuji at dawn")
        let session = PaletteSession(destination: .topic)
        model.explaining = true
        #expect(EscapeRouter.escape(session, topic: model))
        #expect(!model.explaining)
        #expect(!EscapeRouter.escape(session, topic: model))
    }

    @Test func escOnTheLibrary() async throws {
        let m = try await LibraryTests.model()
        let id = try #require(m.items.first?.id)
        await m.findSimilar(id)
        #expect(m.similar != nil)
        let session = PaletteSession(destination: .library)
        #expect(EscapeRouter.escape(session, library: m))
        #expect(m.similar == nil)
        #expect(!EscapeRouter.escape(session, library: m))
    }

    /// A popover closes before the field under it, the newest first within a level; a layer with nothing to
    /// close lets Esc go on.
    @Test func escLayersCloseTopmostFirst() {
        let layers = EscapeLayers()
        var closed: [String] = []
        layers.set(UUID(), level: .field, action: { closed.append("field"); return true })
        let popover = UUID()
        layers.set(popover, level: .popover, action: { closed.append("popover"); return true })
        #expect(layers.run())
        #expect(closed == ["popover"])
        layers.remove(popover)
        #expect(layers.run())
        #expect(closed == ["popover", "field"])

        let idle = EscapeLayers()
        idle.set(UUID(), level: .popover, action: { false })
        #expect(!idle.run())
    }

    /// A layer with nothing to close leaves Esc to the page.
    @Test func escStaysOnThePageWhenALayerHasNothing() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.escapeLayers.set(UUID(), level: .field, action: { false })
        session.select(session.document!.palette.tones[0].id)
        #expect(EscapeRouter.escape(session))
        #expect(session.selection.isEmpty)
    }
}
