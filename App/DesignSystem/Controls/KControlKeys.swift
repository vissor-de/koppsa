import AppKit

/// Audit 2, I3, I4, I9: one owner for a page's single keys. A page takes the keys back after a change unless a text
/// field is being typed in, or the change came from a control's own key run (Tab to a ruler or a dial, then the
/// arrows: the control keeps the keys until a click or another key moves them). A click, a drag or a scroll on a
/// control always hands the keys back to the page, so the page's shortcuts work again after the control is used.
@MainActor final class KControlKeys {
    static let shared = KControlKeys()

    /// The last key went to a control (set by the control's key handler, cleared by any mouse press or by a key the
    /// control did not take).
    private(set) var controlHasKeys = false
    private var monitor: Any?

    /// Called by a control that handled a key.
    static func mark() { shared.markHandled() }
    func markHandled() { controlHasKeys = true }

    /// What the event monitor does for each event, in order before the event reaches the views.
    func observe(_ type: NSEvent.EventType) {
        switch type {
        case .keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel: controlHasKeys = false
        default: break
        }
    }

    /// Installed once, for the app's life.
    func install() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        ) { event in
            MainActor.assumeIsolated {
                KControlKeys.shared.observe(event.type)
                KKeyboardNavigation.shared.observe(event.type, keyCode: event.type == .keyDown ? event.keyCode : nil)
            }
            return event
        }
    }
}
