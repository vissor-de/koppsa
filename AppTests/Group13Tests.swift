import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import SwiftUI
import Testing
@testable import Koppsa

/// Group 13 of the interaction audit's remaining groups (Systemize rest, Export) and the extras X1 (menus that
/// flatten their labels) and X2 (the history preview guard everywhere). Logic, offscreen measurement
/// (NSHostingView.fittingSize) and source only: nothing here opens a window.
@MainActor @Suite(.serialized) struct Group13Tests {
    typealias F = OpenPaletteTests
    typealias S = SystemizeTests

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    static func tokenRecords(_ f: F.Fixture) async throws -> Int {
        try await S.tokenEdits(f).count
    }

    static func doneModel() -> ExportDoneModel {
        ExportDoneModel(title: "7 files exported", subtitle: "Fuji dawn", rows: [], path: "~/tokens",
                        folder: URL(fileURLWithPath: "/tmp"), written: [], skipped: [])
    }

    // MARK: E47: drag a point on the lightness chart

    @Test func theLightnessChartDragsAStepInOneChange() async throws {
        typealias M = KMetrics.Systemize
        // The chart's mapping: x picks the nearest point, y reads 1.0 at the top line and 0.2 at the axis.
        #expect(LightnessChart.index(x: M.chartLeft, width: M.chartWidth, count: 11) == 0)
        #expect(LightnessChart.index(x: M.chartRight, width: M.chartWidth, count: 11) == 10)
        #expect(LightnessChart.index(x: (M.chartLeft + M.chartRight) / 2, width: M.chartWidth, count: 11) == 5)
        #expect(LightnessChart.lightness(y: M.chartTop, height: M.chartHeight) == 1)
        #expect(LightnessChart.lightness(y: M.chartAxis, height: M.chartHeight) == M.chartFloor)
        #expect(LightnessChart.lightness(y: 9999, height: M.chartHeight) == M.chartFloor)
        #expect(abs(LightnessChart.lightness(y: (M.chartTop + M.chartAxis) / 2, height: M.chartHeight) - 0.6) < 1e-9)

        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let fuji = try SystemizeFailureTests.fuji(session)
        session.selectRamp(fuji.id)
        let inspector = try #require(session.rampInspector(fuji.id))
        let point = try #require(inspector.points.first { !$0.anchor && $0.step == 2 })
        let ref = StepRef(rampID: fuji.id, step: point.step)
        let before = try await Self.tokenRecords(f)
        session.previewOverride(ref, .lightness, 0.7)
        session.previewOverride(ref, .lightness, 0.72)
        #expect(session.tokenPreview != nil)
        #expect(session.commitOverride(ref, .lightness, 0.72))
        await session.flush()
        #expect(try await Self.tokenRecords(f) == before + 1, "one change per drag")
        #expect(abs(try S.tokens(session).ramps.first { $0.id == fuji.id }!.color(at: 2).L - 0.72) < 0.02)
        let view = try Self.source("App/Systemize/SystemizeInspectorView.swift")
        #expect(view.contains("guard points.indices.contains(i), !points[i].anchor else { return }"))
    }

    // MARK: E55: Side by side

    @Test func sideBySideIsTheDarkViewsThirdOption() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(session.systemizeView == .light)
        session.systemizeView = .sideBySide
        #expect(session.systemizeDark && session.systemizeSideBySide)
        session.systemizeView = .dark
        #expect(session.systemizeDark && !session.systemizeSideBySide)
        session.systemizeView = .sideBySide
        // D (light or dark) goes back to light from either dark view.
        session.perform(SystemizeKey.Action.toggleMode)
        #expect(session.systemizeView == .light && !session.systemizeSideBySide)
        let view = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(view.contains("(.sideBySide, \"Side by side\")"))
        #expect(view.contains("captioned(\"Light\") { preview(light) }"))
    }

    // MARK: E61: switch the ramp of a step row

    @Test func aStepRowSwitchesRampFromItsLabel() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let ramps = try #require(session.systemize?.ramps)
        let fuji = try #require(ramps.first { $0.name == "fuji" })
        let neutral = try #require(ramps.first { $0.name == "neutral" })
        let ref = fuji.steps[6].ref
        #expect(SystemizeNewTokenDialog.rampSwitch(ref, to: neutral) == neutral.steps[6].ref)
        let view = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(view.contains("Menu { rampMenu(mode, ref, ramps) } label: {"))
        #expect(view.contains(".contextMenu { rampMenu(mode, ref, ramps) }"))
    }

    // MARK: E62, E88: dialogs hold the menu keys

    @Test func newTokenHoldsTheMenuKeysAndClosesOffSystemize() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(CommandState(session: session).isEnabled(.iterate))
        session.openNewToken()
        #expect(session.newTokenShown != nil)
        let state = CommandState(session: session)
        for id: CommandID in [.iterate, .apply, .exportStage, .exportAgain, .export, .newBranch, .shuffleUnlocked] {
            #expect(!state.isEnabled(id), "\(id)")
        }
        #expect(state.isEnabled(.quit) && state.isEnabled(.close))
        // Leaving Systemize any other way closes it.
        #expect(session.show(.iterate))
        #expect(session.newTokenShown == nil)
    }

    @Test func exportDialogsHoldTheMenuKeys() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        session.exportFlow = .done(Self.doneModel())
        let state = CommandState(session: session)
        for id: CommandID in [.iterate, .apply, .systemize, .exportAgain, .export, .undo] {
            #expect(!state.isEnabled(id), "\(id)")
        }
        #expect(state.isEnabled(.quit))
    }

    // MARK: E63: the chosen step's outline

    @Test func theChosenStepsOutlineKeepsClearOfItsNeighbours() throws {
        typealias M = KMetrics.Systemize
        // The outline reaches 4 out (2 at 2); the gap leaves the drawn 4 between it and the next swatch.
        #expect(M.pickGap - (M.pickOutlineOffset + M.pickOutline) == M.pickClear)
        #expect(M.pickClear == 4)
        let view = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(view.contains(".stroke(KColor.handleRing, lineWidth: M.pickOutline)"))
        #expect(!view.contains(".stroke(KColor.textPrimary, lineWidth: M.pickOutline)"))
    }

    // MARK: E64: contrast matrix and notices

    @Test func theMatrixAndNoticesShowEveryPair() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let system = try S.tokens(session)
        let matrix = try #require(session.systemizeMatrix(.light))
        let engine = system.matrix(mode: .light)
        #expect(matrix.rows == engine.rows && matrix.columns == engine.columns)
        #expect(matrix.cells.count == engine.cells.count)
        // Fuji dawn: text.on-accent on accent fails (screen 20); the notices name it first.
        let failing = try #require(matrix.cell("text.on-accent", "accent"))
        #expect(!failing.passes && failing.measured)
        #expect(session.systemizeNotices.first == "text.on-accent is 3.55:1 on accent in light, below 4.5")
        #expect(!session.systemizeNotices.contains(PaletteSession.allTargetsMet))

        // A cell's fix re-points the token and selects it.
        let step = try #require(system.ramps.first { $0.name == "neutral" }).id
        let cell = SystemizeMatrix.Cell(row: "text.muted", column: "bg", ratio: "", passes: false, measured: true,
                                        fix: StepRef(rampID: step, step: 7), help: "")
        #expect(session.applyMatrixFix(cell, mode: .light))
        #expect(session.systemizeSelection == .token("text.muted"))

        // Fixed (Apply and unpin, as screen 20): all targets met.
        let aa = try #require(session.failureInspector("accent")?.options.first)
        #expect(session.applyFix(aa))
        if session.systemizeFailures.isEmpty {
            #expect(session.systemizeNotices.first == PaletteSession.allTargetsMet)
        }
        let view = try Self.source("App/Systemize/SystemizeView.swift")
        #expect(view.contains("ContrastMatrixCard(session: session, matrix: matrix)"))
        #expect(view.contains("NoticesCard(notices: session.systemizeNotices)"))
    }

    // MARK: E65: Systemize's inspectors scroll as one

    @Test func systemizeInspectorsFitOrScrollAsOne() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let room = PanelFitTests.inspectorContent(PanelFitTests.minimum)
        let services = try PanelFitTests.services()
        let neutral = try #require(try S.tokens(session).ramps.first { $0.name == "neutral" })
        session.selectStep(StepRef(rampID: neutral.id, step: 5))
        let step = PanelFitTests.height(SystemizeInspectorView(session: session), width: room.width, services)
        // Measured taller than the column at 1200 x 760, so the inspector must scroll as one.
        #expect(step > room.height, "\(step) in \(room.height)")
        #expect(InspectorView<EmptyView>.scrolls(for: session))
        let view = try Self.source("App/Systemize/SystemizeInspectorView.swift")
        #expect(!view.contains("ScrollView"), "no inner scroll box")
    }

    // MARK: E71: file tabs

    @Test func theCSSViewShowsThreeTabsAndEachFormatItsFiles() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        let css = try #require(session.exportScreen)
        #expect(css.format == .css)
        #expect(css.tabs.map(\.file) == [CSSExporter.fileName, TailwindExporter.fileName, DTCGExporter.fileNames[0]])
        // A tab of another format switches to it.
        session.selectExportTab(css.tabs[1])
        #expect(session.exportScreen?.format == .tailwind && session.exportScreen?.file == TailwindExporter.fileName)
        for format in ExportFormat.allCases {
            session.selectExportFormat(format)
            let model = try #require(session.exportScreen)
            for name in model.files {
                session.selectExportFile(name)
                #expect(session.exportScreen?.file == name)
                #expect(session.exportScreen?.contents == (try ExportTests.expected(session, format)).first { $0.name == name }?.contents)
            }
        }
        session.selectExportFormat(.dtcg)
        #expect(session.exportScreen?.tabs.map(\.file) == DTCGExporter.fileNames)
        let view = try Self.source("App/Export/ExportView.swift")
        #expect(view.contains("tabRow(model.tabs.filter { $0.format == model.format })"))
    }

    // MARK: E73: Copy confirms

    @Test func copyConfirmsWithTheInfoToast() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        let board = NSPasteboard(name: NSPasteboard.Name("koppsa-g13-\(UUID().uuidString)"))
        session.pasteboard = board
        let model = try #require(session.exportScreen)
        session.copyExportFile()
        #expect(board.string(forType: .string) == model.contents)
        // Audit 2, I66 (decided): the one Copied toast, without a swatch (no colour was copied).
        #expect(Self.messages(session).isEmpty)
        #expect(session.copied == CopiedNote(text: model.file))
    }

    // MARK: E81: Esc on the done dialog

    @Test func escClosesTheDoneDialogWithoutFocus() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        session.exportFlow = .done(Self.doneModel())
        // The window's Esc monitor runs EscapeRouter whatever has focus.
        #expect(EscapeRouter.escape(session))
        #expect(session.exportFlow == nil)
        let escape = try Self.source("App/Commands/Escape.swift")
        #expect(escape.contains("NSEvent.addLocalMonitorForEvents(matching: .keyDown)"))
    }

    // MARK: E85: a refused write opens screen 35

    @Test func aRefusedWriteIsAFolderError() {
        #expect(PaletteSession.isWriteDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError)))
        #expect(PaletteSession.isWriteDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteVolumeReadOnlyError)))
        #expect(PaletteSession.isWriteDenied(NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))))
        let wrapped = NSError(domain: "x", code: 1, userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EROFS))])
        #expect(PaletteSession.isWriteDenied(wrapped))
        #expect(!PaletteSession.isWriteDenied(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)))
        #expect(!PaletteSession.isWriteDenied(ExportError.changedSincePlan))
        #expect(PaletteSession.folderWriteDenied != PaletteSession.folderAccessRanOut)
    }

    // MARK: X1: no menu flattens its label

    @Test func noMenuFlattensItsLabel() throws {
        // Every Swift file in App/: the borderless menu style is gone.
        let root = AppSource.root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        #expect(!files.isEmpty)
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.contains(".menuStyle(.borderlessButton)"), "\(url.lastPathComponent)")
        }
        // Measured: Export's preset menu label (a heading) keeps its height in the button style.
        let services = try PanelFitTests.services()
        let label = Text("Website tokens").textStyle(KType.heading)
        let bare = PanelFitTests.height(label, width: 280, services)
        let menu = PanelFitTests.height(Menu { Button("a") {} } label: { label }
            .menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain), width: 280, services)
        #expect(abs(menu - bare) < 1, "\(menu) vs \(bare)")
    }

    // MARK: X2: every edit waits while an earlier state is previewed

    @Test func everyEditWaitsWhileHistoryIsPreviewed() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(session.shuffleUnlocked())
        await session.flush()
        await session.openHistory()
        let earlier = try #require(session.historyPanel?.entries.first { !$0.isCurrent })
        session.previewHistory(earlier.id)
        let shown = try #require(session.previewPalette)
        let roles = session.document?.roles, tokens = session.document?.tokens, count = session.changeCount

        // Apply: a role pick, Reset roles, a drop.
        let choice = try #require(session.roleChoices(for: .surface).first { !$0.selected && $0.enabled })
        #expect(!session.setRole(.surface, to: choice.toneID))
        #expect(!session.resetRoles() || session.document?.roles == roles)
        // Systemize: a re-point, a pin, a step ruler, a ramp ruler, New token.
        let neutral = try #require(try S.tokens(session).ramps.first { $0.name == "neutral" })
        #expect(!session.repoint("text.muted", mode: .light, to: StepRef(rampID: neutral.id, step: 8)))
        #expect(!session.togglePin("accent"))
        session.previewOverride(StepRef(rampID: neutral.id, step: 3), .lightness, 0.5)
        session.previewRampChroma(neutral.id, 0.5)
        #expect(session.tokenPreview == nil)
        session.openNewToken()
        #expect(session.newTokenShown == nil)
        // History: Save version and Branch.
        #expect(!(await session.saveVersion()))
        #expect(!(await session.branchOrSayWhy()))
        // The palette name.
        #expect(await session.renamePalette(to: "Elsewhere") == PaletteSession.editWhilePreviewingHistory)

        #expect(Self.messages(session) == [PaletteSession.editWhilePreviewingHistory], "one notice")
        #expect(session.changeCount == count)
        #expect(session.document?.roles == roles && session.document?.tokens == tokens)
        #expect(session.previewPalette == shown && session.historyPreviewID == earlier.id)

        // Back to now: edits work again.
        session.cancelHistoryPreview()
        #expect(session.setRole(.surface, to: choice.toneID))
    }
}
