import AppKit

/// The one wallpaper popover open at a time (doc 08): which one, and the rules that close it. The floating panel
/// (`WallpaperPopoverPanelController`) reports what happens to it and its window here; this model decides. It holds
/// no window, so tests drive it directly.
@MainActor final class WallpaperPopoverCenter {
    static let shared = WallpaperPopoverCenter()

    /// What can close the open popover.
    enum Trigger: Equatable {
        case escape
        /// A mouse-down outside the panel (the main window included); the click still reaches what it was on.
        case clickOutside(eventNumber: Int)
        case windowMoved
        case windowResized
        case windowMiniaturized
        case windowFullScreen
        /// The main window or the panel gave up key; `toPanel` when the panel itself took it (its own open).
        case resignedKey(toPanel: Bool)
        case appDeactivated
        /// The control that opened it left the window (form switch, undo, Describe it, delete).
        case anchorGone
        /// Another wallpaper popover opened.
        case replaced
    }

    struct Open {
        let id: UUID
        let close: @MainActor () -> Void
    }

    private(set) var current: Open?
    /// The mouse-down that closed the last popover: its own control's click (same event number on mouse-up) must
    /// not open it again.
    private(set) var closingClick: Int?

    var isOpen: Bool { current != nil }

    static func closes(_ trigger: Trigger) -> Bool {
        if case .resignedKey(let toPanel) = trigger { return !toPanel }
        return true
    }

    /// Opens `id`; the popover open before it closes first (only one at a time).
    func open(_ id: UUID, close: @escaping @MainActor () -> Void) {
        if let current, current.id != id { dismiss(.replaced) }
        current = Open(id: id, close: close)
        closingClick = nil
    }

    /// The owner closed it (its binding went false): nothing to call back.
    func closed(_ id: UUID) {
        if current?.id == id { current = nil }
    }

    /// Closes the open popover when `trigger` calls for it. True when it closed one.
    @discardableResult func dismiss(_ trigger: Trigger) -> Bool {
        guard let open = current, Self.closes(trigger) else { return false }
        if case .clickOutside(let n) = trigger { closingClick = n }
        current = nil
        open.close()
        return true
    }

    /// For a control that toggles a popover: true when the click now ending is the one that just closed it.
    func isClosingClick(_ event: NSEvent? = NSApp.currentEvent) -> Bool {
        guard let n = closingClick, let event,
              [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp].contains(event.type) else { return false }
        return event.eventNumber == n
    }

    /// Tests: nothing open.
    func reset() {
        current = nil
        closingClick = nil
    }
}
