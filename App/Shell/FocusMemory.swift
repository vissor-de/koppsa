import AppKit

/// Where keyboard focus was when the command palette or the shortcuts sheet opened over the window; closing it
/// gives focus back there (Group 2: focus returns to where it was).
@MainActor final class FocusMemory {
    private weak var window: NSWindow?
    private weak var responder: NSResponder?

    func remember() {
        guard let window = NSApp?.keyWindow else { return }
        self.window = window
        var r = window.firstResponder
        // A field being edited answers through its field editor; keep the field itself.
        if let editor = r as? NSTextView, editor.isFieldEditor, let field = editor.delegate as? NSResponder { r = field }
        responder = r
    }

    func restore() {
        guard let window, let responder else { return }
        self.responder = nil
        // After the overlay has left the view tree.
        DispatchQueue.main.async { [weak window, weak responder] in
            guard let window, let responder else { return }
            if let view = responder as? NSView, view.window !== window { return }
            window.makeFirstResponder(responder)
        }
    }
}
