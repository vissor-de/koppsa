import AppKit
import SwiftUI

/// Sets up the window the shell lives in: a hidden title bar with the content running underneath it, the traffic
/// lights moved to where screens 02 and 49 to 51 draw them (20 from the left, centred in the 56 px toolbar row),
/// and the minimum content size.
///
/// H17: the window joins Koppsa's tab group (WindowOpener), carries the palette or destination name as its title
/// (shown on its tab, screen 72) and brings itself to the front for its session.
struct WindowChrome: NSViewRepresentable {
    var session: PaletteSession?
    var title = "Koppsa"

    func makeNSView(context: Context) -> ChromeView {
        let view = ChromeView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        return view
    }

    func updateNSView(_ view: ChromeView, context: Context) {
        view.session = session
        view.title = title
        view.window?.title = title
    }

    final class ChromeView: NSView {
        private var observers: [NSObjectProtocol] = []
        /// A87: the session may arrive after the view has joined its window (updateNSView runs later than
        /// viewDidMoveToWindow); either order connects it once.
        weak var session: PaletteSession? {
            didSet { if session !== oldValue { connect() } }
        }
        var title = "Koppsa"
        private weak var attached: NSWindow?
        /// F54: asks before closing over a failed save.
        private var closeGuard: WindowCloseGuard?
        /// The window was opened by ⌘N, ⌘T or the tab bar's +, and starts at Start; kept until the session comes.
        private var requested = false
        private weak var connected: PaletteSession?
        /// A85: answers the tab bar's + from inside the window's responder chain.
        private var tabResponder: NewTabResponder?

        /// A87: the session's bring-to-front, close guard and starting place. bringToFront looks up the window
        /// when it is called, so it works whichever came first.
        func connect() {
            guard let session, connected !== session else { return }
            connected = session
            session.hostWindow = { [weak self] in self?.window }
            session.bringToFront = { [weak self] in
                guard let window = self?.window else { return }
                window.tabGroup?.selectedWindow = window
                window.makeKeyAndOrderFront(nil)
            }
            guard let window = attached else { return }
            let guardian = WindowCloseGuard(session: session)
            guardian.install(on: window)
            closeGuard = guardian
            session.isFullScreen = window.styleMask.contains(.fullScreen)
            if requested {
                requested = false
                session.destination = WindowOpener.initialDestination(saved: session.destination.storageValue,
                                                                      requested: true)
            }
        }

        /// Observers are removed when the view leaves its window (viewDidMoveToWindow with no window).
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers = []
            guard let window else { return }
            window.title = title
            if attached !== window {
                attached = window
                connected = nil
                requested = WindowOpener.shared.attach(window)
                let responder = tabResponder ?? NewTabResponder { [weak window] in
                    WindowOpener.shared.request(.tab, from: window)
                }
                tabResponder = responder
                responder.insert(into: window)
                connect()
            }
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.contentMinSize = NSSize(width: KMetrics.Window.minWidth, height: KMetrics.Window.minHeight)
            let names: [Notification.Name] = [NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification,
                                              NSWindow.didExitFullScreenNotification, NSWindow.didEnterFullScreenNotification,
                                              NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification]
            observers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        // A62: View's item reads Enter or Exit full screen from this.
                        if let self, let window = self.window {
                            self.session?.isFullScreen = window.styleMask.contains(.fullScreen)
                        }
                        self?.placeTrafficLights()
                    }
                }
            }
            placeTrafficLights()
            DispatchQueue.main.async { [weak self] in self?.placeTrafficLights() }
        }

        override func layout() {
            super.layout()
            placeTrafficLights()
        }

        /// The title bar container is stretched to the toolbar row's height and the three buttons are centred in it,
        /// 20 pt apart (12 px lights, 8 apart), the first light starting 20 from the left.
        func placeTrafficLights() {
            guard let window, !window.styleMask.contains(.fullScreen),
                  let close = window.standardWindowButton(.closeButton),
                  let titlebar = close.superview, let container = titlebar.superview else { return }
            typealias S = KMetrics.Shell
            let height = S.toolbarHeight
            let frame = WindowChrome.titlebarContainerFrame(current: container.frame, windowSize: window.frame.size,
                                                            tabBarShown: window.tabGroup?.isTabBarVisible == true)
            if container.frame != frame { container.frame = frame }
            if titlebar.frame != container.bounds { titlebar.frame = container.bounds }
            let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
            for (i, type) in buttons.enumerated() {
                guard let b = window.standardWindowButton(type) else { continue }
                let centreX = S.toolbarLeading + S.trafficLight / 2 + CGFloat(i) * (S.trafficLight + S.trafficLightGap)
                let origin = NSPoint(x: (centreX - b.frame.width / 2).rounded(), y: ((height - b.frame.height) / 2).rounded())
                if b.frame.origin != origin { b.setFrameOrigin(origin) }
            }
        }
    }
}

extension WindowChrome {
    typealias S = KMetrics.Shell

    /// Where the toolbar's first button (the sidebar toggle) starts, from the window's left edge: after the
    /// traffic lights' room and the row's gap (ToolbarView).
    static var toolbarButtonsMinX: CGFloat {
        S.toolbarLeading + 3 * S.trafficLight + 2 * S.trafficLightGap + S.toolbarLeftGap
    }

    /// A21: the title bar container, as tall as the toolbar row (so the lights centre in it) but only as wide as
    /// the lights' room: stretched over the whole row it lay above the toolbar's buttons, and AppKit's title bar
    /// could take their clicks. With the tab bar showing it keeps its width (the tab bar lives in it).
    static func titlebarContainerFrame(current: NSRect, windowSize: NSSize, tabBarShown: Bool) -> NSRect {
        let height = S.toolbarHeight
        let width = tabBarShown ? windowSize.width : min(windowSize.width, toolbarButtonsMinX)
        return NSRect(x: 0, y: windowSize.height - height, width: width, height: height)
    }
}

/// A85: the tab bar's + sends newWindowForTab(_:) up the window's responder chain. SwiftUI wraps the app delegate,
/// so whether the adaptor's method is found there is not certain; this responder sits right after the window and
/// answers it for that window (a new tab at Start, as ⌘T).
final class NewTabResponder: NSResponder {
    let open: () -> Void

    init(open: @escaping () -> Void) {
        self.open = open
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func newWindowForTab(_ sender: Any?) { open() }

    /// Puts itself after `responder` in its chain, once.
    func insert(into responder: NSResponder) {
        var r: NSResponder? = responder.nextResponder
        while let x = r {
            if x === self { return }
            r = x.nextResponder
        }
        nextResponder = responder.nextResponder
        responder.nextResponder = self
    }
}

/// The empty parts of the toolbar row move the window, and a double-click there does what the system setting
/// asks (zoom by default), as a title bar does.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        return view
    }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if event.clickCount == 2 {
                let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") ?? "Maximize"
                switch action {
                case "Minimize": window.performMiniaturize(nil)
                case "None": break
                default: window.performZoom(nil)
                }
            } else {
                window.performDrag(with: event)
            }
        }
    }
}

/// The one window setup of the dialog-like windows (Settings and its four tabs, About; screens 25, 30 to 32, 70): no
/// title text, the content running under a transparent title bar, no toolbar, moved by its background. Applied when
/// the content is about to enter its window, before the window first draws; a tab never changes it.
@MainActor enum DialogWindowStyle {
    struct Configuration: Equatable, Sendable {
        var titleHidden: Bool
        var titlebarTransparent: Bool
        var fullSizeContent: Bool
        var hasToolbar: Bool
        var movableByBackground: Bool
    }

    /// What every dialog window shows.
    static let designed = Configuration(titleHidden: true, titlebarTransparent: true, fullSizeContent: true,
                                        hasToolbar: false, movableByBackground: true)

    static func configuration(of window: NSWindow) -> Configuration {
        Configuration(titleHidden: window.titleVisibility == .hidden,
                      titlebarTransparent: window.titlebarAppearsTransparent,
                      fullSizeContent: window.styleMask.contains(.fullSizeContentView),
                      hasToolbar: window.toolbar != nil,
                      movableByBackground: window.isMovableByWindowBackground)
    }

    /// Sets what differs and nothing else, so applying it again changes nothing on screen.
    static func apply(to window: NSWindow) {
        if window.titleVisibility != .hidden { window.titleVisibility = .hidden }
        if !window.titlebarAppearsTransparent { window.titlebarAppearsTransparent = true }
        if !window.styleMask.contains(.fullSizeContentView) { window.styleMask.insert(.fullSizeContentView) }
        if window.toolbar != nil { window.toolbar = nil }
        if !window.isMovableByWindowBackground { window.isMovableByWindowBackground = true }
    }
}

/// A dialog-like window's chrome (DialogWindowStyle) and its traffic lights, placed where the screens draw them:
/// the first `leading` from the left, centred `centreY` from the top, 8 apart. When the content changes height (a
/// Settings tab), the window keeps its top edge, so the title bar and the lights never move.
struct DialogWindowChrome: NSViewRepresentable {
    let title: String
    let leading: CGFloat
    let centreY: CGFloat

    func makeNSView(context: Context) -> ChromeView {
        let view = ChromeView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        view.title = title
        view.leading = leading
        view.centreY = centreY
        return view
    }

    /// A tab names the window (Window menu, VoiceOver); the style is held, never changed by a tab.
    func updateNSView(_ view: ChromeView, context: Context) {
        view.leading = leading
        view.centreY = centreY
        if view.title != title {
            view.title = title
            if let window = view.window, window.title != title { window.title = title }
        }
        view.hold()
    }

    final class ChromeView: NSView {
        var title = ""
        var leading: CGFloat = 20
        var centreY: CGFloat = 24
        /// The window's top edge, kept through content resizes.
        private(set) var top: CGFloat?
        private var observers: [NSObjectProtocol] = []
        private var pinning = false

        /// Before the window draws with this content: the one setup.
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            guard let newWindow else { return }
            DialogWindowStyle.apply(to: newWindow)
            if newWindow.title != title { newWindow.title = title }
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach { NotificationCenter.default.removeObserver($0) }
            observers = []
            guard let window else { top = nil; return }
            top = window.frame.maxY
            hold()
            // SwiftUI and AppKit may set the title bar back when the window is shown, becomes key or updates: the
            // style is put back in the same event-loop turn, before the window draws (didUpdate comes before
            // display). Setting only what differs, it changes nothing when nothing was undone.
            let names: [Notification.Name] = [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification,
                                              NSWindow.didUpdateNotification]
            observers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: nil) { [weak self] _ in
                    MainActor.assumeIsolated { self?.hold() }
                }
            }
            // Posted inside setFrame, before the window draws: the top edge goes back at once.
            observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification,
                                                                    object: window, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.keepTop() }
            })
            observers.append(NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification,
                                                                    object: window, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.remember() }
            })
        }

        /// The designed style and the lights, put back wherever anything changed them.
        func hold() {
            guard let window else { return }
            DialogWindowStyle.apply(to: window)
            placeTrafficLights()
        }

        /// A move by the user (or the system placing the window) sets the edge kept.
        private func remember() {
            guard !pinning, let window else { return }
            top = window.frame.maxY
        }

        /// The content grew or shrank: the window keeps its top edge (AppKit keeps the bottom one).
        func keepTop() {
            guard let window else { return }
            if let top, !window.inLiveResize, abs(window.frame.maxY - top) > 0.5 {
                pinning = true
                window.setFrameOrigin(NSPoint(x: window.frame.minX, y: top - window.frame.height))
                pinning = false
            } else {
                top = window.frame.maxY
            }
            hold()
        }

        override func layout() {
            super.layout()
            hold()
        }

        func placeTrafficLights() {
            guard let window, let close = window.standardWindowButton(.closeButton),
                  let titlebar = close.superview, let container = titlebar.superview else { return }
            typealias S = KMetrics.Shell
            let height = 2 * centreY
            let frameHeight = window.frame.height
            if container.frame.height != height || container.frame.minY != frameHeight - height {
                container.frame = NSRect(x: container.frame.minX, y: frameHeight - height,
                                         width: container.frame.width, height: height)
            }
            if titlebar.frame != container.bounds { titlebar.frame = container.bounds }
            let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
            for (i, type) in buttons.enumerated() {
                guard let b = window.standardWindowButton(type) else { continue }
                let centreX = leading + S.trafficLight / 2 + CGFloat(i) * (S.trafficLight + S.trafficLightGap)
                let origin = NSPoint(x: (centreX - b.frame.width / 2).rounded(), y: ((height - b.frame.height) / 2).rounded())
                if b.frame.origin != origin { b.setFrameOrigin(origin) }
            }
        }
    }
}
