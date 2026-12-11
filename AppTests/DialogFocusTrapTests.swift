import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 6, S18: one shared focus trap for dialogs over the window. Tab and Shift-Tab move only through a dialog's
/// own controls and wrap at both ends; Shift-Tab no longer leaves a trapped dialog; Esc cancels. Logic and source
/// only, as the KControlKeys tests do: nothing here opens a window.
@MainActor @Suite(.serialized) struct DialogFocusTrapTests {
    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// Presses Tab (true) or Shift-Tab along `keys` from the dialog itself, and returns where focus lands each time.
    static func walk<C: Equatable>(_ ring: [C], _ keys: [Bool]) -> [C?] {
        var focus: C?
        return keys.map { forward in
            focus = KDialogKeys.next(in: ring, from: focus, forward: forward)
            return focus
        }
    }

    @Test func tabAndShiftTabWrapInBothLibraryDialogs() {
        let rings: [[AnyHashable]] = [YourLibraryDeleteDialogView.Control.allCases.map(AnyHashable.init),
                                      YourLibraryTrashConfirmView.Control.allCases.map(AnyHashable.init)]
        for ring in rings {
            #expect(ring.count == 2)
            let (cancel, delete) = (ring[0], ring[1])
            // Tab: Cancel, Delete, then round to Cancel.
            #expect(Self.walk(ring, [true, true, true]) == [cancel, delete, cancel])
            // Shift-Tab: Delete, Cancel, then round to Delete.
            #expect(Self.walk(ring, [false, false, false]) == [delete, cancel, delete])
            // Any mix of the two never lands outside the dialog's controls.
            var seed: UInt64 = 0x5318
            let keys = (0..<200).map { _ -> Bool in
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return seed >> 63 == 0
            }
            #expect(Self.walk(ring, keys).allSatisfy { $0.map(ring.contains) == true })
        }
    }

    @Test func anExistingDialogKeepsTabAndShiftTabInside() throws {
        // Export's dialogs name no controls: both keys are taken and focus stays on the dialog.
        let none: [Int] = []
        #expect(Self.walk(none, [true, false, true, false]) == [nil, nil, nil, nil])
        #expect(KDialogKeys.tabs == [.tab, KeyEquivalent("\u{19}")])
        #expect(KDialogKeys.isBackward(key: KeyEquivalent("\u{19}"), shift: false))
        #expect(KDialogKeys.isBackward(key: .tab, shift: true))
        #expect(!KDialogKeys.isBackward(key: .tab, shift: false))
        let export = try Self.source("App/Export/ExportDialogs.swift")
        #expect(export.components(separatedBy: ".kDialogFocus()").count - 1 == 2)
        // The trap takes both keys, whether it holds focus or a field in the dialog does.
        let trap = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        #expect(trap.components(separatedBy: ".onKeyPress(keys: KDialogKeys.tabs) { press in tab(press) }").count - 1 == 2)
        #expect(!trap.contains(".onKeyPress(.tab)"))
    }

    @Test func bothLibraryDialogsUseTheSharedTrapAndEscCancels() throws {
        let view = try Self.source("App/YourLibrary/YourLibraryView.swift")
        // One trap in the app.
        let app = try FileManager.default.subpathsOfDirectory(atPath: AppSource.root.appendingPathComponent("App").path)
            .filter { $0.hasSuffix(".swift") }
            .map { try Self.source("App/" + $0) }
        #expect(app.map { $0.components(separatedBy: "struct KDialogFocus").count - 1 }.reduce(0, +) == 1)
        #expect(app.map { $0.components(separatedBy: "onKeyPress(keys: KDialogKeys.tabs)").count - 1 }.reduce(0, +) == 2)
        for (cancel, name) in [("model.cancelDelete()", "YourLibraryDeleteDialogView"),
                               ("model.cancelTrashConfirm()", "YourLibraryTrashConfirmView")] {
            let start = try #require(view.range(of: "struct \(name): View {"))
            let rest = view[start.upperBound...]
            let body = String(rest[..<(rest.range(of: "\n}\n")?.lowerBound ?? rest.endIndex)])
            // The trap, then Esc to cancel; Cancel keeps its esc shortcut.
            #expect(body.contains("        .kDialogFocus(cycling: Control.allCases, focus: $focus)\n        .onExitCommand { \(cancel) }"), "\(name)")
            #expect(body.contains(".keyboardShortcut(.cancelAction)\n                    .focusable()\n                    .focusEffectDisabled()\n                    .focused($focus, equals: .cancel)"), "\(name)")
            #expect(body.contains(".focused($focus, equals: .delete)"), "\(name)")
        }
        // Return is as before: the delete dialog's default only when Recently deleted can bring it back.
        #expect(YourLibraryDeleteDialogView.returnConfirms(permanent: false))
        #expect(!YourLibraryDeleteDialogView.returnConfirms(permanent: true))
        // The grids take the keys back when the dialog goes.
        #expect(view.components(separatedBy: ".onChange(of: model.deleteDialog == nil && model.trashConfirm == nil) { _, closed in if closed { gridFocused = true } }").count - 1 == 2)
    }
}
