import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import Testing
@testable import Koppsa

/// H17: windows (⌘N), tabs (⌘T), one palette one window, and quit with several windows (doc 07 7.1, screen 72).
@MainActor @Suite(.serialized) struct WindowTabTests {
    typealias F = OpenPaletteTests

    // MARK: b) ⌘N and ⌘T

    @Test func newWindowAndNewTabAskForAWindowAtStart() async throws {
        var asked = [NewWindowKind]()
        let env = CommandEnvironment(newWindow: { asked.append($0) })
        let session = PaletteSession()
        #expect(CommandState(session: session).isEnabled(.newWindow) && CommandState(session: session).isEnabled(.newTab))
        CommandRouter.perform(.newWindow, session: session, env: env)
        CommandRouter.perform(.newTab, session: session, env: env)
        #expect(asked == [.window, .tab])
        #expect(Shortcuts.table.contains { $0.command == .newWindow && $0.keys == KeyCombo("n", .command) })
        #expect(Shortcuts.table.contains { $0.command == .newTab && $0.keys == KeyCombo("t", .command) })
    }

    @Test func theOpenerMakesAWindowAndHandsTheRequestToIt() {
        let opener = WindowOpener()
        var opened = 0
        opener.open = { opened += 1 }
        opener.request(.window, from: nil)
        opener.request(.tab, from: nil)
        #expect(opened == 2)
        #expect(opener.takePending()?.kind == .window)
        #expect(opener.takePending()?.kind == .tab)
        #expect(opener.takePending() == nil)
        // A window that was asked for starts at Start, whatever its scene storage held; a restored one restores.
        #expect(WindowOpener.initialDestination(saved: "palette:\(UUID().uuidString)", requested: true) == .start)
        #expect(WindowOpener.initialDestination(saved: "library", requested: false) == .library)
        #expect(WindowOpener.initialDestination(saved: "nonsense", requested: false) == .start)
    }

    @Test func eachWindowHasItsOwnSession() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let registry = OpenSessions()
        let a = await F.open(f)
        registry.register(a)
        let b = PaletteSession()
        b.attach(f.environment)
        registry.register(b)
        b.sidebarVisible = false
        b.stage = .apply
        #expect(registry.sessions.count == 2 && registry.sessions[0] !== registry.sessions[1])
        #expect(b.destination == .start && b.document == nil)
        #expect(a.destination == .palette(f.id) && a.sidebarVisible && a.stage == .iterate)
    }

    @Test func tabTitlesAreThePaletteOrTheDestination() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = PaletteSession()
        #expect(session.windowTitle == "Start")
        session.destination = .yourLibrary
        #expect(session.windowTitle == "Your library")
        let open = await F.open(f)
        #expect(open.windowTitle == "Analogous")
    }

    // MARK: c) One palette, one window

    @Test func openingAPaletteOpenElsewhereFocusesThatWindow() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let registry = OpenSessions()
        let a = await F.open(f)
        registry.register(a)
        var fronted = 0
        a.bringToFront = { fronted += 1 }
        let b = PaletteSession()
        b.attach(f.environment)
        registry.register(b)
        b.destination = .yourLibrary

        // The sidebar, Your library, Open recent and Start all set the destination; the command palette's row too.
        b.destination = .palette(f.id)
        await b.settled()
        #expect(fronted == 1)
        #expect(b.destination == .yourLibrary && b.document == nil)
        CommandRouter.perform(CommandPaletteAction.openPalette(f.id.uuidString), session: b)
        await b.settled()
        #expect(fronted == 2 && b.document == nil)
        #expect(registry.sessions.filter { $0.document?.id == f.id }.count == 1)

        // Once the first window leaves it, the second may open it.
        a.destination = .start
        await a.settled()
        b.destination = .palette(f.id)
        await b.settled()
        #expect(b.document?.id == f.id && fronted == 2)
    }

    // MARK: e) Quit with two windows

    @Test func quitFlushesEveryWindow() async throws {
        let f1 = try await F.fixture()
        let f2 = try await F.fixture()
        defer { f1.cleanUp(); f2.cleanUp() }
        let registry = OpenSessions()
        let a = await F.open(f1), b = await F.open(f2)
        registry.register(a)
        registry.register(b)
        a.apply(.setLock(toneID: a.shown.tones[4].id, locked: true))
        b.apply(.setLock(toneID: b.shown.tones[3].id, locked: true))
        #expect(a.saveState == .unsaved && b.saveState == .unsaved)
        let both: Bool = await withCheckedContinuation { c in
            let reply = registry.terminate { ok in
                Task {
                    let da = try? await f1.store.load(f1.id), db = try? await f2.store.load(f2.id)
                    c.resume(returning: ok && da?.palette.tones[4].locked == true && db?.palette.tones[3].locked == true)
                }
            }
            #expect(reply == .terminateLater)
        }
        #expect(both)
    }
}
