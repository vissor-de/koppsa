import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// Group 4 of docs/notes/interaction-audit.md: Apply, Systemize and Export. Logic only; nothing is put on screen.
@MainActor @Suite(.serialized) struct ApplySystemizeExportFlowTests {
    typealias S = SystemizeTests

    // MARK: E51, E91: the pinned failures line and Review

    @Test func exportNamesFailingPinnedPairsAndReviewOpensSystemize() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        // Fuji dawn: text.on-accent fails against accent, which is pinned.
        #expect(session.pinnedFailures == [SystemizeFailureRef(tokenID: "text.on-accent", mode: .light)])
        #expect(session.show(.export))
        #expect(session.exportPinnedFailureLine == "1 pinned pair fails its contrast target")

        // Review: Systemize, the first failing token selected, in its mode.
        #expect(session.reviewPinnedFailures())
        #expect(session.stage == .systemize)
        #expect(session.systemizeSelection == .token("text.on-accent"))
        #expect(session.systemizeMode == .light && !session.systemizeDark)

        // Fixed: no line.
        let fix = try #require(session.failureInspector("text.on-accent")?.options.first)
        #expect(session.applyFix(fix))
        #expect(session.pinnedFailures.isEmpty && session.exportPinnedFailureLine == nil)
        #expect(!session.reviewPinnedFailures())
    }

    // MARK: E5, E19, E23: Role shuffle

    @Test func roleShuffleChangesNothingUntilACardIsChosen() async throws {
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let before = try #require(session.document?.roles)
        let changes = session.changeCount
        #expect(session.show(.apply))

        // Opening: no change.
        #expect(session.roleShuffle())
        #expect(session.roleShuffleOpen && session.document?.roles == before && session.changeCount == changes)

        // Esc: closes, no change.
        #expect(EscapeRouter.escape(session))
        #expect(!session.roleShuffleOpen && session.document?.roles == before)

        // A click outside the cards: closes, no change.
        session.openRoleShuffle()
        session.closeRoleShuffle()
        #expect(!session.roleShuffleOpen && session.changeCount == changes)

        // Current: closes and keeps the roles.
        session.openRoleShuffle()
        #expect(session.pickRoleOption(0))
        #expect(!session.roleShuffleOpen && session.document?.roles == before && session.changeCount == changes)

        // Another card: applied as one change, one ⌘Z away; the grid closes.
        session.openRoleShuffle()
        let chosen = try #require(session.roleShuffleModel?.options[1].map)
        #expect(session.pickRoleOption(1))
        #expect(!session.roleShuffleOpen && session.document?.roles == chosen && session.changeCount == changes + 1)
        await session.flush()
        #expect(await session.undo())
        #expect(session.document?.roles == before)

        // Leaving Apply closes the grid; coming back shows Apply, not the grid.
        session.openRoleShuffle()
        #expect(session.show(.iterate))
        #expect(session.show(.apply))
        #expect(!session.roleShuffleOpen)
    }

    // MARK: E59: New token from the button, the menu and ⌘K

    @Test func newTokenOpensFromTheButtonTheMenuAndThePalette() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        // Not on Systemize: not offered.
        #expect(session.show(.iterate))
        #expect(!CommandState(session: session).isEnabled(.newToken))
        #expect(session.show(.systemize))
        #expect(CommandState(session: session).isEnabled(.newToken))
        #expect(KoppsaMenus.palette.items.contains { $0.command == .newToken && $0.title == "New token…" })
        // The command palette lists it on Systemize.
        #expect(CommandPaletteSources(session: session).actions.contains { $0.command == .newToken })

        // The menu item.
        CommandRouter.perform(.newToken, session: session)
        #expect(session.newTokenShown != nil)
        #expect(!CommandState(session: session).isEnabled(.newToken))
        session.newTokenShown = nil

        // The command palette row.
        let palette = CommandPaletteModel(sources: CommandPaletteSources(session: session))
        palette.perform = { CommandRouter.perform($0, session: session) }
        palette.query = "new token"
        let row = try #require(palette.items.firstIndex { $0.action == .command(.newToken) })
        palette.select(row)
        palette.run()
        #expect(session.newTokenShown != nil)
        session.newTokenShown = nil

        // The header button and the context menu call the same flow.
        session.openNewToken()
        #expect(session.newTokenShown == session.newTokenDraft())
    }

    // MARK: E57: back to "How dark is built"

    @Test func escOrBackShowsHowDarkIsBuiltAgain() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(session.show(.systemize))
        session.setSystemizeDark(true)
        let row = try #require(session.systemizeDarkView?.rows.first)
        session.selectToken(row.id, mode: .dark)
        #expect(session.systemizeSelection != nil)
        #expect(EscapeRouter.escape(session))
        #expect(session.systemizeSelection == nil && session.systemizeDark)
        session.selectToken(row.id, mode: .dark)
        session.showHowDarkIsBuilt()
        #expect(session.systemizeSelection == nil && session.systemizeDark)
    }

    // MARK: E80, E83: koppsa-export.json and "Don't ask again"

    @Test func thePresetIsWrittenBesideTheFiles() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let preset = ExportPreset(id: UUID(), name: "Web", formats: ExportFormat.allCases)
        let system = try S.tokens(session)
        let context = ExportContext(appVersion: "1.0", paletteName: "Fuji dawn", date: "2026-12-08")
        let files = try ExportWriter.files(for: preset, tokens: system, context: context)
        #expect(files.count == 7 && files.last?.name == "koppsa-export.json")
        #expect(PaletteSession.kind("koppsa-export.json") == "Settings for re-export")
        let json = try #require(files.last?.contents)
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect((object["$description"] as? String)?.hasPrefix("Generated by Koppsa 1.0") == true)
        #expect(object["name"] as? String == "Web" && object["destinationBookmark"] == nil)
    }

    @Test func dontAskAgainReplacesKoppsaFilesWithoutAsking() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-g4-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        var preset = ExportPreset(id: UUID(), name: "Web", formats: [.css])
        let system = try S.tokens(session)
        let context = ExportContext(appVersion: "1.0", paletteName: "Fuji dawn", date: "2026-12-08")
        let files = try ExportWriter.files(for: preset, tokens: system, context: context)
        let css = try #require(files.first)
        // A Koppsa file this preset never wrote, and a file without the header.
        try Data((css.contents + "\n/* edited */").utf8).write(to: folder.appendingPathComponent(css.name))
        try Data("{}".utf8).write(to: folder.appendingPathComponent("koppsa-export.json"))
        let asked = ExportWriter.plan(files: files, in: folder, preset: preset)
        #expect(asked.items.first { $0.file.name == css.name }?.action == .conflict(.notTracked))
        preset.replacesKoppsaFiles = true
        let quiet = ExportWriter.plan(files: files, in: folder, preset: preset)
        #expect(quiet.items.first { $0.file.name == css.name }?.action == .overwrite)
        // Files without Koppsa's header are still asked about.
        #expect(quiet.items.first { $0.file.name == "koppsa-export.json" }?.action == .conflict(.notKoppsaFile))
        // The flag is kept with the preset (and left out when off).
        let decoded = try JSONDecoder().decode(ExportPreset.self, from: try JSONEncoder().encode(preset))
        #expect(decoded.replacesKoppsaFiles)
        var off = preset
        off.replacesKoppsaFiles = false
        #expect(!String(decoding: try JSONEncoder().encode(off), as: UTF8.self).contains("replacesKoppsaFiles"))
    }

    // MARK: E87, F52, D51: toasts

    @Test func toastsLeaveAfterFourSecondsPauseOnHoverAndErrorsStay() async throws {
        let clock = HandClock()
        let center = ToastCenter(clock: clock)
        let id = center.push(.message("Copied"), kind: .success)
        let error = center.push(.message("Koppsa can’t write there"), kind: .error)
        #expect(center.toasts.count == 2)

        clock.advance(by: .seconds(3))
        await Self.settle()
        #expect(center.toasts.contains { $0.id == id })

        // Hovering at 3 s pauses with 1 s left; time passing does nothing.
        center.setHovering(id, true)
        #expect(center.isPaused(id))
        clock.advance(by: .seconds(10))
        await Self.settle()
        #expect(center.toasts.contains { $0.id == id })

        // Leaving resumes: gone 1 s later, not before.
        center.setHovering(id, false)
        await Self.settle()
        clock.advance(by: .milliseconds(900))
        await Self.settle()
        #expect(center.toasts.contains { $0.id == id })
        clock.advance(by: .milliseconds(100))
        #expect(await Self.eventually { !center.toasts.contains { $0.id == id } })

        // The error stays until closed.
        clock.advance(by: .seconds(60))
        await Self.settle()
        #expect(center.toasts.map(\.id) == [error])
        center.dismiss(error)
        #expect(center.toasts.isEmpty)
    }

    @Test func atMostThreeToastsNewerPushOlderOut() {
        let center = ToastCenter(clock: HandClock())
        let ids = (1...4).map { center.push(.message("\($0)"), kind: .info) }
        #expect(center.toasts.map(\.id) == Array(ids.dropFirst()))
    }

    @Test func theSessionsCopiedAndExportedToastsUseTheCenter() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        session.select(session.document!.palette.tones[0].id)
        session.copy(.hex)
        #expect(session.copied != nil && session.toastCenter.toasts.count == 1)
        session.exportToast = ExportToast(written: [], text: "Nothing changed")
        #expect(session.toastCenter.toasts.count == 2)
        session.copied = nil
        #expect(session.copied == nil && session.exportToast != nil)
    }

    /// Lets the toast timers' tasks run.
    static func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    static func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<200 {
            if condition() { return true }
            await Task.yield()
        }
        return condition()
    }
}
