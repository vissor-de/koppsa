import AppKit
import SwiftUI

/// One scroll-wheel event for a control: movement in steps (a mouse notch is one step, a trackpad 10 points one
/// step) and whether the gesture ended with it.
struct KScrollInput: Sendable, Hashable {
    let steps: Double
    let ended: Bool

    /// Points of trackpad travel per step.
    static let pointsPerStep: Double = 10

    /// Reads an event. Momentum after the fingers lift is ignored, so one gesture is one run.
    @MainActor static func from(_ event: NSEvent) -> KScrollInput? {
        guard event.momentumPhase.isEmpty else { return nil }
        let precise = event.hasPreciseScrollingDeltas
        let delta = Double(event.scrollingDeltaY)
        let steps = precise ? delta / pointsPerStep : delta
        // A mouse wheel has no phases: every notch is a whole run.
        let ended = event.phase.isEmpty || event.phase.contains(.ended) || event.phase.contains(.cancelled)
        if steps == 0 && !ended { return nil }
        return KScrollInput(steps: steps, ended: ended)
    }
}

/// Scroll-wheel input on macOS 14, where SwiftUI has none for plain views: while the pointer is over the view, a
/// local event monitor takes the scroll events and hands them on.
private struct KScrollWheelModifier: ViewModifier {
    let action: @MainActor (KScrollInput) -> Void
    @State private var monitor = KScrollMonitor()

    func body(content: Content) -> some View {
        content
            .onHover { monitor.hovering = $0 }
            .onAppear { monitor.install(action) }
            .onDisappear { monitor.remove() }
    }
}

/// Audit 2, I1 (decided): which scroll events a control takes. A control takes a gesture only when it began over
/// it, and keeps it to the end even if the pointer drifts off; a gesture that began elsewhere (scrolling the
/// inspector past the control) and all momentum go on to the scroll view behind. A mouse wheel has no phases: notches
/// closer together than `wheelGap` are one gesture, owned by where its first notch was.
struct KScrollClaim: Equatable {
    enum Phase: Equatable { case began, changed, ended, wheel }

    static let wheelGap: TimeInterval = 0.3
    private(set) var owning = false
    private var lastWheel: TimeInterval = -.infinity

    /// True when the control takes this event.
    mutating func take(_ phase: Phase, momentum: Bool, hovering: Bool, at time: TimeInterval) -> Bool {
        if momentum { return false }
        switch phase {
        case .began:
            owning = hovering
            return owning
        case .changed:
            return owning
        case .ended:
            defer { owning = false }
            return owning
        case .wheel:
            if time - lastWheel > Self.wheelGap { owning = hovering }
            lastWheel = time
            return owning
        }
    }

    @MainActor static func phase(of event: NSEvent) -> Phase {
        let p = event.phase
        if p.isEmpty { return .wheel }
        if p.contains(.began) || p.contains(.mayBegin) { return .began }
        if p.contains(.ended) || p.contains(.cancelled) { return .ended }
        return .changed
    }
}

@MainActor private final class KScrollMonitor {
    var hovering = false
    private var claim = KScrollClaim()
    private var token: Any?

    func install(_ action: @escaping @MainActor (KScrollInput) -> Void) {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let taken = MainActor.assumeIsolated { () -> Bool in
                guard let self else { return false }
                let takes = self.claim.take(KScrollClaim.phase(of: event), momentum: !event.momentumPhase.isEmpty,
                                            hovering: self.hovering, at: event.timestamp)
                guard takes else { return false }
                if let input = KScrollInput.from(event) { action(input) }
                return true
            }
            return taken ? nil : event
        }
    }

    func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
        hovering = false
        claim = KScrollClaim()
    }
}

extension View {
    /// Calls `action` for scroll-wheel events over this view, and keeps them from scrolling what is behind it.
    func kScrollWheel(_ action: @escaping @MainActor (KScrollInput) -> Void) -> some View {
        modifier(KScrollWheelModifier(action: action))
    }
}
