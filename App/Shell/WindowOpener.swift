import AppKit
import SwiftUI

/// How a new Koppsa window opens (doc 07 7.1, screen 72): its own window (⌘N) or a tab of the front window (⌘T).
enum NewWindowKind: Hashable, Sendable {
    case window, tab
}

/// Opens Koppsa windows and tabs. SwiftUI makes the window (`open`, the main WindowGroup's openWindow); the new
/// window's chrome then takes the request and joins its tab group or stays a window of its own. Native macOS tabs:
/// the tab bar is the system's, titled with each window's title.
@MainActor final class WindowOpener {
    static let shared = WindowOpener()

    /// The main window group's id, for openWindow.
    static let windowGroupID = "main"
    /// Koppsa's windows tab together, and prefer tabs (screen 72).
    static let tabbingIdentifier = "koppsa.main"

    struct Request {
        let kind: NewWindowKind
        weak var parent: NSWindow?
    }

    /// Makes a new main window (set by the first window from SwiftUI's openWindow).
    var open: (() -> Void)?
    private var pending: [Request] = []

    func request(_ kind: NewWindowKind, from parent: NSWindow?) {
        pending.append(Request(kind: kind, parent: parent))
        open?()
    }

    func takePending() -> Request? { pending.isEmpty ? nil : pending.removeFirst() }

    /// A window that was asked for (⌘N, ⌘T) starts at Start; one SwiftUI restores keeps its last destination.
    static func initialDestination(saved: String, requested: Bool) -> Destination {
        requested ? .start : Destination(storageValue: saved) ?? .start
    }

    /// A88: how a window joins tabs as it opens. One nobody asked for (restored at launch, or the first) follows the
    /// Mac's own setting, so windows that were separate stay separate while macOS restores the tab groups it saved;
    /// ⌘T's prefers the group, ⌘N's keeps out of it.
    static func tabbingMode(for kind: NewWindowKind?) -> NSWindow.TabbingMode {
        switch kind {
        case nil: .automatic
        case .tab: .preferred
        case .window: .disallowed
        }
    }

    /// A new window's chrome: tabs prefer to join, and a pending request decides where this one goes.
    /// Returns whether the window was asked for.
    @discardableResult func attach(_ window: NSWindow) -> Bool {
        window.tabbingIdentifier = Self.tabbingIdentifier
        guard let request = takePending() else {
            window.tabbingMode = Self.tabbingMode(for: nil)
            return false
        }
        window.tabbingMode = Self.tabbingMode(for: request.kind)
        switch request.kind {
        case .tab:
            if let parent = request.parent, parent !== window, parent.tabbingIdentifier == Self.tabbingIdentifier {
                parent.addTabbedWindow(window, ordered: .above)
                window.makeKeyAndOrderFront(nil)
            }
        case .window:
            // Its own window: kept out of the front window's tab group while it opens, tabbable afterwards.
            DispatchQueue.main.async { window.tabbingMode = .preferred }
        }
        return true
    }
}
