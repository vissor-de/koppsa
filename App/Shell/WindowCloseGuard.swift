import AppKit

/// F54: closing a window whose palette failed to save asks first, as quit does (OpenSessions.saveBeforeLeaving).
/// Sits in front of SwiftUI's window delegate and passes every other message on to it.
@MainActor final class WindowCloseGuard: NSObject, NSWindowDelegate {
    weak var session: PaletteSession?
    private weak var original: NSWindowDelegate?
    private weak var window: NSWindow?
    /// Set while the guard closes the window itself, after the saves or the alert said so.
    private var allowed = false
    /// A check is running: further close clicks wait for it.
    private(set) var checking = false
    /// The alert (NSAlert in the app; tests answer for it).
    var present: @MainActor (SaveFailureAlert) async -> SaveFailureAlert.Choice = { SaveFailureAlert.run($0) }
    /// Closes the window (tests count it).
    var close: @MainActor () -> Void = {}

    init(session: PaletteSession?) {
        self.session = session
        super.init()
    }

    /// Puts the guard in front of the window's delegate.
    func install(on window: NSWindow) {
        guard window.delegate !== self else { return }
        original = window.delegate
        self.window = window
        close = { [weak window] in window?.performClose(nil) }
        window.delegate = self
    }

    /// Nothing unsaved: the window closes as usual. Otherwise it stays while the save is tried; it closes when the
    /// save lands or Close anyway is chosen.
    func shouldClose() -> Bool {
        if allowed { return true }
        guard let session, session.hasUnsavedChanges else { return true }
        guard !checking else { return false }
        checking = true
        Task { await check(session) }
        return false
    }

    func check(_ session: PaletteSession) async {
        let go = await OpenSessions.saveBeforeLeaving([session], closing: true, present: present)
        checking = false
        guard go else { return }
        allowed = true
        close()
        allowed = false
    }

    // MARK: NSWindowDelegate

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard shouldClose() else { return false }
        return original?.windowShouldClose?(sender) ?? true
    }

    override func responds(to selector: Selector!) -> Bool {
        super.responds(to: selector) || (original?.responds(to: selector) ?? false)
    }

    override func forwardingTarget(for selector: Selector!) -> Any? {
        if let original, original.responds(to: selector) { return original }
        return super.forwardingTarget(for: selector)
    }
}
