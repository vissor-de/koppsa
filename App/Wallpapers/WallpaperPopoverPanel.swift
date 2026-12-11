import AppKit
import SwiftUI

// The wallpaper popovers' floating panel (doc 08; doc 10 3.2): the tone picker, the output menu, the palette menus
// and the wallpaper menu (…) open in a borderless, non-activating child panel of the main window, anchored to the
// control that opened them. The panel may extend past the window's edge and is always fully on the screen
// (`WallpaperPopoverPlacement`); `WallpaperPopoverCenter` keeps one open at a time and decides what closes it.

/// Borderless, no shadow, no chrome: the SwiftUI card inside draws exactly as it did in the window.
final class WallpaperPopoverPanel: NSPanel {
    var onEscape: (@MainActor () -> Void)?

    init() {
        // Not deferred: it has its backing store before it is first ordered in, so its first frame is drawn
        // before it shows (tests never draw one).
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
                   defer: AppServices.isTesting)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = false
        isMovable = false
    }

    // Key, so Tab, the sliders' arrows and the picker's 1 to 9 work inside it; never main.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        MainActor.assumeIsolated { onEscape?() }
    }
}

/// What the panel host does to a panel, in order, when a popover opens: the steps the first frame is made of.
enum WallpaperPopoverStep: Equatable {
    case appearance, content, frame(CGRect), layout, display, orderIn
}

/// A popover's panel and hosting controller, as the open sequence uses them. `WallpaperPopoverSlot` is the real
/// one; tests record the steps.
@MainActor protocol WallpaperPopoverSurface: AnyObject {
    func setAppearance(_ appearance: NSAppearance?)
    func setContent(_ root: AnyView)
    func measure(_ design: WallpaperPopoverDesign) -> CGSize
    func setFrame(_ frame: CGRect)
    func layout()
    func display()
    func orderIn(above parent: NSWindow?)
}

/// The one way a popover opens: everything its first frame shows is set, laid out and drawn before it is
/// ordered in, so the first visible frame is the final one.
enum WallpaperPopoverSequence {
    struct Opened {
        let opening: WallpaperPopoverOpening
        let cap: CGFloat?
    }

    @MainActor static func open(_ surface: some WallpaperPopoverSurface, appearance: NSAppearance?,
                                root: (CGFloat?) -> AnyView, design: WallpaperPopoverDesign, anchor: CGRect,
                                visible: CGRect, spec: WallpaperPopoverPlacement.Spec, parent: NSWindow?) -> Opened {
        surface.setAppearance(appearance)
        surface.setContent(root(nil))
        var size = surface.measure(design)
        // Taller than the screen allows (never on a normal display): capped, scrolling inside.
        var cap: CGFloat?
        let room = WallpaperPopoverOpening.room(visible).height
        if size.height > room {
            cap = room
            surface.setContent(root(room))
            size.height = room
        }
        let opening = WallpaperPopoverOpening(measured: size, anchor: anchor, visible: visible, spec: spec)
        surface.setFrame(opening.frame)
        surface.layout()
        surface.display()
        surface.orderIn(above: parent)
        return Opened(opening: opening, cap: cap)
    }
}

/// One kind of popover's panel and hosting controller, made once per window and reused for every opening: only
/// its content changes. The hosting view always has the panel's size; nothing sizes the panel from constraints.
@MainActor final class WallpaperPopoverSlot: WallpaperPopoverSurface {
    let panel = WallpaperPopoverPanel()
    let hosting: NSHostingController<AnyView>
    /// The first layout and draw happened, hidden, before any opening.
    var warmed = false

    init() {
        hosting = NSHostingController(rootView: AnyView(EmptyView()))
        // Measured once per opening; no popover changes size while open, so nothing reports a size later.
        hosting.sizingOptions = []
        hosting.view.translatesAutoresizingMaskIntoConstraints = true
        hosting.view.autoresizingMask = []
        let container = NSView()
        container.addSubview(hosting.view)
        panel.contentView = container
    }

    /// Audit 4, A9: the panel inherits the app's appearance (Settings sets NSApp.appearance; nil follows the Mac)
    /// rather than keeping the one it opened with, so a switch while it is open reaches it too.
    func setAppearance(_ appearance: NSAppearance?) { panel.appearance = Self.panelAppearance(appearance) }
    nonisolated static func panelAppearance(_ parent: NSAppearance?) -> NSAppearance? { nil }
    /// No system focus ring, keyboard-only outline: never the blue ring in a placed menu.
    func setContent(_ root: AnyView) { hosting.rootView = AnyView(root.focusEffectDisabled()) }
    func measure(_ design: WallpaperPopoverDesign) -> CGSize { WallpaperPopoverPanelController.measure(hosting, design: design) }

    func setFrame(_ frame: CGRect) {
        panel.setFrame(frame, display: false, animate: false)
        hosting.view.frame = CGRect(origin: .zero, size: frame.size)
    }

    func layout() { panel.contentView?.layoutSubtreeIfNeeded() }

    func display() {
        panel.alphaValue = 1
        panel.display()
    }

    func orderIn(above parent: NSWindow?) {
        panel.makeKeyAndOrderFront(nil)
        parent?.addChildWindow(panel, ordered: .above)
    }

    /// Hidden first use (offscreen, alpha 0, never ordered in): the content built, laid out and drawn once, so
    /// fonts, materials and the SwiftUI graph are ready before the first click.
    func warm(_ root: AnyView, design: WallpaperPopoverDesign, appearance: NSAppearance?) {
        setAppearance(appearance)
        setContent(root)
        panel.alphaValue = 0
        setFrame(CGRect(origin: CGPoint(x: -10_000, y: -10_000), size: measure(design)))
        layout()
        guard let view = panel.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
    }
}

/// A window's popover panels: one slot per kind, made when the editor or home first shows the control that opens
/// it, kept for the window's lifetime and reused by every opening.
@MainActor final class WallpaperPopoverPool {
    private static let pools = NSMapTable<NSWindow, WallpaperPopoverPool>.weakToStrongObjects()

    static func pool(for window: NSWindow) -> WallpaperPopoverPool {
        if let pool = pools.object(forKey: window) { return pool }
        let pool = WallpaperPopoverPool()
        pools.setObject(pool, forKey: window)
        return pool
    }

    private(set) var slots: [WallpaperPopoverDesign.Kind: WallpaperPopoverSlot] = [:]
    /// Panels (and hosting controllers) made so far: one per kind, ever.
    private(set) var made = 0

    func slot(_ kind: WallpaperPopoverDesign.Kind) -> WallpaperPopoverSlot {
        if let slot = slots[kind] { return slot }
        let slot = WallpaperPopoverSlot()
        slots[kind] = slot
        made += 1
        return slot
    }

    /// Makes the kind's panel and draws its content once, hidden. Tests make the panel and skip the drawing.
    func prewarm(_ kind: WallpaperPopoverDesign.Kind, root: @autoclosure () -> AnyView, design: WallpaperPopoverDesign,
                 appearance: NSAppearance?) {
        let slot = slot(kind)
        // Never over a panel that is showing (another anchor of the same kind opened it first).
        guard !slot.warmed, !slot.panel.isVisible else { return }
        slot.warmed = true
        if !AppServices.isTesting { slot.warm(root(), design: design, appearance: appearance) }
    }
}

/// One popover's anchor: opens its content in the window's panel for its kind, next to the anchor view, keeps it
/// placed, and closes it on the triggers `WallpaperPopoverCenter` names.
@MainActor final class WallpaperPopoverPanelController {
    let id = UUID()
    private let center: WallpaperPopoverCenter
    /// The window's panel for this kind while it is open here.
    private var slot: WallpaperPopoverSlot?
    private var panel: WallpaperPopoverPanel? { slot?.panel }
    private var hosting: NSHostingController<AnyView>? { slot?.hosting }
    /// The popover's drawn size: its width is the width it is measured at, and the size it falls back to.
    private var design = WallpaperPopoverDesign.tonePicker
    /// Set when the content is taller than the screen allows: the card is capped there and scrolls inside.
    private var cap: CGFloat?
    private var content: AnyView?
    private var environment: EnvironmentValues?
    private weak var anchor: NSView?
    private weak var parent: NSWindow?
    private var spec = WallpaperPopoverPlacement.Spec(side: .below, gap: 0, cross: .leading)
    private var observers: [NSObjectProtocol] = []
    private var monitor: Any?
    /// This opening's frame: placed once from the measured size, and kept until it closes (every popover keeps one
    /// size while open: doc 07).
    private(set) var opening: WallpaperPopoverOpening?
    /// Each opening's content is new (its own state), in the same panel and hosting controller.
    private var openings = 0
    private var prewarmed = false
    /// The panel's own Esc layers (a menu's page or field closes before the popover).
    let layers = EscapeLayers()
    var onClose: (@MainActor () -> Void)?

    init(center: WallpaperPopoverCenter = .shared) { self.center = center }

    var isShown: Bool { slot != nil }

    /// Shows, updates or closes the panel as the anchor's view asks.
    func sync(presented: Bool, anchor view: NSView, spec: WallpaperPopoverPlacement.Spec, design: WallpaperPopoverDesign,
              environment: EnvironmentValues, content: () -> AnyView, onClose: @escaping @MainActor () -> Void) {
        self.onClose = onClose
        self.spec = spec
        self.design = design
        self.environment = environment
        if !presented {
            if isShown { hide(restoreFocus: true) }
            self.content = content()
            prewarm(view)
            return
        }
        if isShown {
            // Open: its content observes the editor itself; an update of the anchor changes nothing shown.
            handle(.contentEdited)
        } else {
            self.content = content()
            show(anchor: view)
        }
    }

    /// The editor or home showed the control: the window's panel for this kind is made and drawn once, hidden.
    private func prewarm(_ view: NSView) {
        guard !prewarmed, let window = view.window else { return }
        prewarmed = true
        let design = design
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isShown else { return }
                WallpaperPopoverPool.pool(for: window).prewarm(design.kind, root: self.root(cap: nil), design: design,
                                                                appearance: window.effectiveAppearance)
            }
        }
    }

    private func root(cap: CGFloat?) -> AnyView {
        guard let content, let environment else { return AnyView(EmptyView()) }
        return AnyView(Self.root(AnyView(content
            .environment(\.escapeLayers, layers)
            .environment(\.self, environment)
            // Drawn as the key panel from its first frame: no inactive tint that turns active after it shows.
            .environment(\.controlActiveState, .key)), cap: cap)
            .id(openings))
    }

    /// The content at its ideal size, never the window's: fixed width and natural height. Capped (taller than the
    /// screen allows), its height is the cap and the tone picker scrolls below its tabs.
    static func root(_ content: AnyView, cap: CGFloat?) -> AnyView {
        guard let cap else { return AnyView(content.fixedSize()) }
        return AnyView(content
            .environment(\.wallpaperPopoverCap, cap)
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: cap, alignment: .top))
    }

    private func show(anchor view: NSView) {
        // Tests never open a window; a view not in a window (a fitting test) has nothing to anchor to.
        guard !AppServices.isTesting, let parent = view.window else { return }
        anchor = view
        self.parent = parent
        // The center closes any other popover first: it may have been using this kind's panel.
        center.open(id) { [weak self] in self?.closedByCenter() }
        let slot = WallpaperPopoverPool.pool(for: parent).slot(design.kind)
        self.slot = slot
        slot.warmed = true
        openings += 1
        slot.panel.onEscape = { [weak self] in
            guard let self else { return }
            if !self.layers.run() { self.center.dismiss(.escape) }
        }
        // Shown once the update that asked for it has been laid out, so the anchor is where it will stay.
        DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.present() } }
    }

    /// The one open sequence: appearance, content, measured size, frame, layout, display, then ordered in as key.
    private func present() {
        guard let slot, opening == nil, let parent, let anchor, anchor.window === parent else { return }
        let rect = parent.convertToScreen(anchor.convert(anchor.bounds, to: nil))
        let screens = NSScreen.screens
        guard let i = WallpaperPopoverPlacement.screen(for: rect, frames: screens.map(\.frame)) else { return }
        let opened = WallpaperPopoverSequence.open(slot, appearance: parent.effectiveAppearance,
                                                   root: { self.root(cap: $0) }, design: design, anchor: rect,
                                                   visible: screens[i].visibleFrame, spec: spec, parent: parent)
        opening = opened.opening
        cap = opened.cap
        watch(parent, slot.panel)
        NSAccessibility.post(element: slot.panel, notification: .focusedWindowChanged)
    }

    /// The content's size at its design width and unlimited height: the size the panel is placed with. A size that
    /// is not positive and finite, or not at the design width (content not there yet: an empty hosting controller
    /// answers 10 by 10), falls back to the design size, never to zero.
    static func measure<V: View>(_ hosting: NSHostingController<V>, design: WallpaperPopoverDesign) -> CGSize {
        let s = hosting.sizeThatFits(in: CGSize(width: design.width, height: CGFloat.greatestFiniteMagnitude))
        guard s.width > 0, s.height > 0, abs(s.width - design.width) <= 1, s.height < 100_000 else { return design.size }
        return CGSize(width: s.width.rounded(.up), height: s.height.rounded(.up))
    }

    /// Every event goes through the opening: none of them moves the panel while it is open.
    private func handle(_ event: WallpaperPopoverOpening.Event) {
        guard let slot, var opened = opening else { return }
        if opened.handle(event) {
            opening = opened
            slot.setFrame(opened.frame)
        }
    }

    /// The anchor's view was laid out again: noted, never a new placement.
    func anchorMoved() {
        guard let anchor, let window = anchor.window else { return }
        handle(.anchorMoved(window.convertToScreen(anchor.convert(anchor.bounds, to: nil))))
    }

    /// The anchor's view left its window (the element or the control is gone).
    func anchorGone() {
        guard isShown, center.current?.id == id else { return }
        center.dismiss(.anchorGone)
    }

    private func watch(_ parent: NSWindow, _ panel: NSPanel) {
        let nc = NotificationCenter.default
        func on(_ name: Notification.Name, _ object: AnyObject?, _ trigger: @escaping @MainActor () -> WallpaperPopoverCenter.Trigger?) {
            observers.append(nc.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.center.current?.id == self.id, let t = trigger() else { return }
                    self.center.dismiss(t)
                }
            })
        }
        on(NSWindow.didMoveNotification, parent) { .windowMoved }
        on(NSWindow.didResizeNotification, parent) { .windowResized }
        on(NSWindow.willMiniaturizeNotification, parent) { .windowMiniaturized }
        on(NSWindow.willEnterFullScreenNotification, parent) { .windowFullScreen }
        on(NSWindow.willExitFullScreenNotification, parent) { .windowFullScreen }
        on(NSApplication.didResignActiveNotification, NSApp) { .appDeactivated }
        // Becoming key (the first click inside it) never places it again.
        observers.append(nc.addObserver(forName: NSWindow.didBecomeKeyNotification, object: panel, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.handle(.becameKey) }
        })
        // Key moves on after the notification: look once it has landed.
        for window in [parent, panel] {
            observers.append(nc.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) {
                [weak self, weak panel] _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, self.center.current?.id == self.id else { return }
                        self.center.dismiss(.resignedKey(toPanel: NSApp.keyWindow === panel && panel != nil))
                    }
                }
            })
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) {
            [weak self, weak panel] event in
            MainActor.assumeIsolated {
                guard let self, event.window !== panel, self.center.current?.id == self.id else { return }
                self.center.dismiss(.clickOutside(eventNumber: event.eventNumber))
            }
            return event
        }
    }

    /// The center closed it: the owner hears it through `onClose`.
    private func closedByCenter() {
        let restore = NSApp.isActive
        tearDown(restoreFocus: restore)
        onClose?()
    }

    /// The owner closed it (its state went false).
    private func hide(restoreFocus: Bool) {
        center.closed(id)
        tearDown(restoreFocus: restoreFocus)
    }

    private func tearDown(restoreFocus: Bool) {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers = []
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        opening = nil
        guard let panel else { return }
        let wasKey = panel.isKeyWindow
        parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        // The panel and its hosting controller stay in the window's pool for the next opening.
        slot = nil
        cap = nil
        // Back to the window, and VoiceOver back to the control that opened it.
        if restoreFocus, let parent, parent.isVisible {
            if wasKey { parent.makeKey() }
            if let anchor {
                NSAccessibility.post(element: parent, notification: .layoutChanged,
                                     userInfo: [.uiElements: [anchor]])
            }
        }
    }
}

// MARK: SwiftUI

extension View {
    /// Opens `content` in the wallpaper popover panel while `isPresented`, anchored to this view's frame by `spec`.
    /// `onClose` runs when the panel closes on its own (Esc, a click outside, the window moving, …); the owner sets
    /// its state false there. Esc in the window closes it before the editor's selection.
    func wallpaperPanel<Content: View>(isPresented: Bool, spec: WallpaperPopoverPlacement.Spec, design: WallpaperPopoverDesign,
                                       onClose: @escaping @MainActor () -> Void,
                                       @ViewBuilder content: @escaping () -> Content) -> some View {
        background(WallpaperPanelAnchor(isPresented: isPresented, spec: spec, design: design, onClose: onClose,
                                        content: { AnyView(content()) }))
            .escapeLayer(.panel, active: isPresented) {
                onClose()
                return true
            }
    }
}

/// The anchor: an empty view with the control's frame that the panel hangs from.
struct WallpaperPanelAnchor: NSViewRepresentable {
    let isPresented: Bool
    let spec: WallpaperPopoverPlacement.Spec
    let design: WallpaperPopoverDesign
    let onClose: @MainActor () -> Void
    let content: () -> AnyView

    func makeCoordinator() -> WallpaperPopoverPanelController { WallpaperPopoverPanelController() }

    func makeNSView(context: Context) -> AnchorView {
        let view = AnchorView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        view.controller = context.coordinator
        return view
    }

    func updateNSView(_ view: AnchorView, context: Context) {
        view.controller = context.coordinator
        view.sync = { [weak view] in
            guard let view else { return }
            context.coordinator.sync(presented: isPresented, anchor: view, spec: spec, design: design,
                                     environment: context.environment, content: content, onClose: onClose)
        }
        view.sync?()
    }

    static func dismantleNSView(_ view: AnchorView, coordinator: WallpaperPopoverPanelController) {
        coordinator.anchorGone()
    }

    final class AnchorView: NSView {
        weak var controller: WallpaperPopoverPanelController?
        var sync: (@MainActor () -> Void)?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil { controller?.anchorGone() } else { sync?() }
        }

        override func setFrameOrigin(_ p: NSPoint) {
            super.setFrameOrigin(p)
            controller?.anchorMoved()
        }

        override func setFrameSize(_ s: NSSize) {
            super.setFrameSize(s)
            controller?.anchorMoved()
        }
    }
}
