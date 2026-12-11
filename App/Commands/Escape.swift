import AppKit
import SwiftUI

/// Esc, window-wide (doc 07 7.1; Group 2): the topmost thing closes first, one level per press, on every screen.
/// A key monitor on the window runs it, so focus never blocks it: the command palette and the shortcuts sheet,
/// then dialogs, then popovers and fields being edited, then the page's own mode (pick mode, tone by tone, a
/// preview), then the selection. Nothing to close: the key goes on as usual.
@MainActor enum EscapeRouter {
    @discardableResult
    static func escape(_ session: PaletteSession, topic: TopicModel? = nil, library: LibraryModel? = nil) -> Bool {
        // Sheets over the window.
        if session.commandPaletteOpen { session.commandPaletteOpen = false; return true }
        if session.shortcutsSheetOpen { session.shortcutsSheetOpen = false; return true }
        // Dialogs. The update sheet's Esc is Later's close without putting the release off.
        if session.updateSheetOpen { session.updateSheetOpen = false; return true }
        let yours = session.yourLibraryModel
        if let yours, yours.deleteDialog != nil { yours.cancelDelete(); return true }
        if let yours, yours.trashConfirm != nil { yours.cancelTrashConfirm(); return true }
        if session.exportFlow != nil { session.closeExportFlow(); return true }
        if session.newTokenShown != nil { session.newTokenShown = nil; return true }
        // Audit 2, I21: the wallpaper export's folder error (screen 35's pattern) before the editor's selection.
        if let wallpapers = session.wallpapersModel, wallpapers.folderError != nil {
            wallpapers.closeFolderError()
            return true
        }
        // Names being edited (Your library's rename keeps the old name).
        if let yours, yours.renaming != nil { yours.cancelRename(); return true }
        if let yours, yours.renamingProject != nil { yours.cancelProjectRename(); return true }
        // Popovers and fields of the page (registered by their views).
        if session.escapeLayers.run() { return true }
        // The page.
        switch session.destination {
        case .topic:
            guard let topic else { return false }
            if topic.isRunning { topic.stop(); return true }
            if topic.explaining { topic.explaining = false; return true }
            return false
        case .library:
            guard let library, library.similar != nil else { return false }
            library.clearSimilar()
            return true
        case .yourLibrary:
            guard let yours, yours.isSearching else { return false }
            Task { await yours.setQuery("") }
            return true
        case .image:
            // Pick mode first, then the selected tone (Pick spot then adds a tone).
            guard let image = session.imageModel else { return false }
            if image.picking { image.cancelPick(); return true }
            guard image.result != nil, image.selectedID != nil else { return false }
            image.deselect()
            return true
        case .palette:
            return session.escapeStage()
        default:
            return false
        }
    }
}

/// How high a view's Esc layer sits: a popover over a field being edited; the wallpaper editor's selection over
/// its in-window popovers (doc 10 5.5); a wallpaper popover in its floating panel over the selection (Esc closes
/// the popover first, then the selection); a brush stroke being painted over all (Esc cancels it; K4a).
enum EscapeLevel: Int, Comparable {
    case field = 1
    case popover = 2
    case selection = 3
    case panel = 4
    case gesture = 5

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// The Esc layers views register while they are open (a filter popover, a search field with text, a version
/// name being edited). The highest, newest one closes first.
@MainActor final class EscapeLayers {
    private struct Layer {
        let level: EscapeLevel
        let order: Int
        let action: @MainActor () -> Bool
    }

    private var layers: [UUID: Layer] = [:]
    private var counter = 0

    func set(_ id: UUID, level: EscapeLevel, action: @escaping @MainActor () -> Bool) {
        counter += 1
        layers[id] = Layer(level: level, order: counter, action: action)
    }

    func remove(_ id: UUID) { layers[id] = nil }

    var isEmpty: Bool { layers.isEmpty }

    /// Runs the topmost layer that has something to close.
    func run() -> Bool {
        let ordered = layers.values.sorted { ($0.level, $0.order) > ($1.level, $1.order) }
        return ordered.contains { $0.action() }
    }
}

extension EnvironmentValues {
    @Entry var escapeLayers: EscapeLayers?
}

extension View {
    /// Registers an Esc layer while `active`: Esc runs `action` (true when it closed something) before the page.
    func escapeLayer(_ level: EscapeLevel, active: Bool, action: @escaping @MainActor () -> Bool) -> some View {
        modifier(EscapeLayerModifier(level: level, active: active, action: action))
    }
}

private struct EscapeLayerModifier: ViewModifier {
    let level: EscapeLevel
    let active: Bool
    let action: @MainActor () -> Bool
    @Environment(\.escapeLayers) private var layers
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { update() }
            .onChange(of: active) { update() }
            .onDisappear { layers?.remove(id) }
    }

    private func update() {
        if active { layers?.set(id, level: level, action: action) } else { layers?.remove(id) }
    }
}

/// The window's Esc key monitor: Esc with no modifiers, in this window, while no text is being composed, goes to
/// `handler`; when it closes something the key goes no further.
struct EscapeMonitor: NSViewRepresentable {
    let handler: @MainActor () -> Bool
    /// Audit 2, I10: Return with no modifiers, on the same terms; for the window's own default actions.
    var onReturn: (@MainActor () -> Bool)?

    func makeNSView(context: Context) -> MonitorView {
        let view = MonitorView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        view.handler = handler
        view.onReturn = onReturn
        return view
    }

    func updateNSView(_ view: MonitorView, context: Context) {
        view.handler = handler
        view.onReturn = onReturn
    }

    final class MonitorView: NSView {
        var handler: (@MainActor () -> Bool)?
        var onReturn: (@MainActor () -> Bool)?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, event.window === window,
                      !Self.composing(in: window) else { return event }
                if Self.isEscape(event) {
                    return MainActor.assumeIsolated { self.handler?() == true } ? nil : event
                }
                if Self.isReturn(event) {
                    return MainActor.assumeIsolated { self.onReturn?() == true } ? nil : event
                }
                return event
            }
        }

        override func removeFromSuperview() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            super.removeFromSuperview()
        }

        static func isReturn(_ event: NSEvent) -> Bool {
            (event.keyCode == 36 || event.keyCode == 76)
                && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        }

        static func isEscape(_ event: NSEvent) -> Bool {
            event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
        }

        /// An input method is composing text in a field: Esc belongs to it.
        static func composing(in window: NSWindow) -> Bool {
            (window.firstResponder as? NSTextView)?.hasMarkedText() == true
        }
    }
}

/// Audit 2, I10: Return restores the history version being previewed ("Restore this ↵") on every stage, not only on
/// Iterate's page, while nothing sits over the window and no text field is being typed in.
@MainActor enum ReturnRouter {
    static func restoresPreview(_ session: PaletteSession, textHasFocus: Bool) -> Bool {
        guard !textHasFocus, case .palette = session.destination, session.historyPreviewID != nil else { return false }
        return !session.commandPaletteOpen && !session.shortcutsSheetOpen && !session.updateSheetOpen
            && session.exportFlow == nil && session.newTokenShown == nil
            && !WallpaperPopoverCenter.shared.isOpen
    }

    static func handle(_ session: PaletteSession) -> Bool {
        guard restoresPreview(session, textHasFocus: CommandRouter.textHasFocus) else { return false }
        Task { await session.restoreHistoryPreview() }
        return true
    }
}
