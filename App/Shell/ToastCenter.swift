import Foundation
import Observation
import SwiftUI

/// Audit 4, A19: what VoiceOver is told when something happens off the focus (a toast, an undo, new results). An
/// error is spoken at high priority, so it interrupts.
@MainActor enum KAnnounce {
    /// Tests read what would be spoken, and nothing is posted while it is set.
    static var record: ((String, Bool) -> Void)?

    static func post(_ text: String, high: Bool = false) {
        if let record { record(text, high); return }
        var spoken = AttributedString(text)
        spoken.accessibilitySpeechAnnouncementPriority = high ? .high : .default
        AccessibilityNotification.Announcement(spoken).post()
    }
}

/// The window's toasts (E87, F52, D51): Copied, Exported, and messages. Info and success toasts leave after 4 s;
/// hovering one pauses its timer and leaving resumes it with the time it had left. Error toasts stay until their
/// close button. At most three are shown; a newer one pushes the oldest out.
@Observable @MainActor final class ToastCenter {
    enum Kind: Hashable, Sendable {
        case info, success, error
    }

    enum Content: Hashable {
        case copied(CopiedNote)
        case exported(ExportToast)
        case message(String)
        /// K4b: a wallpaper's export, Set as desktop or error, with its button.
        case wallpaper(WallpaperToast)

        /// Audit 4, A19: the toast as VoiceOver speaks it, the words it shows.
        var spoken: String {
            switch self {
            case .copied(let note): "Copied " + (note.text.split(separator: "\n").first.map(String.init) ?? note.text)
            case .exported(let t): "Exported " + t.text
            case .message(let text): text
            case .wallpaper(let t): ([t.title] + [t.detail].compactMap { $0 }).joined(separator: ", ")
            }
        }
    }

    struct Toast: Identifiable, Hashable {
        let id: UUID
        let kind: Kind
        let content: Content
    }

    static let lifetime: Duration = .seconds(4)
    static let most = 3

    private(set) var toasts: [Toast] = []

    private struct Timer {
        var remaining: Duration
        /// When it last started counting; nil while paused.
        var startedAt: Duration?
        var task: Task<Void, Never>?
    }

    @ObservationIgnored private var timers: [UUID: Timer] = [:]
    /// A toast's button (K4b: Show in Finder, Open Desktop settings, a smaller size).
    @ObservationIgnored private var actions: [UUID: () -> Void] = [:]
    @ObservationIgnored private let elapsed: @Sendable () -> Duration
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    init<C: Clock>(clock: C) where C.Duration == Duration {
        let start = clock.now
        elapsed = { start.duration(to: clock.now) }
        sleep = { try await clock.sleep(for: $0) }
    }

    convenience init() { self.init(clock: ContinuousClock()) }

    /// Shows a toast, newest last; the oldest leaves past three. `action` runs from the toast's button.
    @discardableResult func push(_ content: Content, kind: Kind, action: (() -> Void)? = nil) -> UUID {
        let toast = Toast(id: UUID(), kind: kind, content: content)
        actions[toast.id] = action
        toasts.append(toast)
        KAnnounce.post(content.spoken, high: kind == .error)
        while toasts.count > Self.most { dismiss(toasts[0].id) }
        if kind != .error {
            timers[toast.id] = Timer(remaining: Self.lifetime)
            run(toast.id)
        }
        return toast.id
    }

    /// The close button, or the toast's time ran out.
    func dismiss(_ id: UUID) {
        timers[id]?.task?.cancel()
        timers[id] = nil
        actions[id] = nil
        toasts.removeAll { $0.id == id }
    }

    func dismissAll(where match: (Content) -> Bool) {
        for t in toasts where match(t.content) { dismiss(t.id) }
    }

    /// The pointer entered (pauses) or left (resumes) a toast.
    func setHovering(_ id: UUID, _ inside: Bool) {
        guard var timer = timers[id] else { return }
        if inside {
            guard let started = timer.startedAt else { return }
            timer.task?.cancel()
            timer.task = nil
            timer.remaining = max(.zero, timer.remaining - (elapsed() - started))
            timer.startedAt = nil
            timers[id] = timer
        } else if timer.startedAt == nil {
            run(id)
        }
    }

    /// The toast's button: runs its action and closes it.
    func performAction(_ id: UUID) {
        let action = actions[id]
        dismiss(id)
        action?()
    }

    /// Whether a toast's timer is paused (for tests).
    func isPaused(_ id: UUID) -> Bool { timers[id].map { $0.startedAt == nil } ?? false }

    private func run(_ id: UUID) {
        guard var timer = timers[id] else { return }
        timer.startedAt = elapsed()
        let wait = timer.remaining, sleep = sleep
        timer.task = Task { [weak self] in
            do { try await sleep(wait) } catch { return }
            self?.expire(id)
        }
        timers[id] = timer
    }

    private func expire(_ id: UUID) {
        guard let timer = timers[id], timer.startedAt != nil else { return }
        dismiss(id)
    }
}

/// The toasts, stacked at the foot of the window, newest at the bottom.
struct ToastStackView: View {
    let center: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: KMetrics.Space.x8) {
            ForEach(center.toasts) { toast in
                content(toast)
                    .onHover { center.setHovering(toast.id, $0) }
                    .transition(KMotion.transition)
            }
        }
        // Audit 2, I55: toasts come and go as everything that appears does.
        .animation(KMotion.appear(reduceMotion: reduceMotion), value: center.toasts)
    }

    @ViewBuilder private func content(_ toast: ToastCenter.Toast) -> some View {
        switch toast.content {
        case .copied(let note): CopiedToast(note: note)
        case .exported(let t): ExportToastView(toast: t)
        case .message(let text): MessageToastView(text: text, isError: toast.kind == .error) { center.dismiss(toast.id) }
        // Audit 4, A20: a problem stays until closed (I42), with the close button, as in the editor.
        case .wallpaper(let t):
            WallpaperToastView(toast: t, close: toast.kind == .error ? { center.dismiss(toast.id) } : nil) {
                center.performAction(toast.id)
            }
        }
    }
}

/// A message toast in the Copied toast's style; an error carries its close button.
struct MessageToastView: View {
    typealias T = KMetrics.Iterate
    let text: String
    let isError: Bool
    let close: () -> Void

    var body: some View {
        HStack(spacing: T.toastGap) {
            Icon(isError ? .alertTriangle : .check, size: KMetrics.Button.iconSize)
                .foregroundStyle(isError ? KColor.statusWarn : KColor.textPrimary)
                .frame(width: T.toastSwatch, height: T.toastSwatch)
            Text(text).textStyle(KType.callout).foregroundStyle(KColor.textPrimary).lineLimit(2)
            if isError {
                Button(action: close) { Icon(.x, size: KMetrics.Button.iconSize).foregroundStyle(KColor.textSecondary) }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel("Close")
            }
        }
        .padding(T.toastPadding)
        .background(Capsule().fill(KColor.bgCard))
        .overlay(KGlowBorder(shape: Capsule()))
        .accessibilityElement(children: .combine)
    }
}
