import AppKit
import SwiftUI

/// One click acts at once; the event's click count says whether it was the second click of a double-click. The app
/// never uses `TapGesture(count: 2)` on something a click selects: SwiftUI holds every single click on such a view
/// until the double-click time has passed (NSEvent.doubleClickInterval, 0.5 s by default) to rule out a second.
enum KClick {
    /// The click count of the event being handled; 1 outside an event.
    @MainActor static var count: Int { NSApp?.currentEvent?.clickCount ?? 1 }
    nonisolated static func isDouble(_ count: Int) -> Bool { count >= 2 }
}

extension View {
    /// A click handler that runs on the first click, with the click count (2 on the second click of a double-click).
    func onClick(_ action: @escaping @MainActor (_ count: Int) -> Void) -> some View {
        onTapGesture { action(KClick.count) }
    }
}

/// Reads a selection in its own body, so a grid whose cards are wrapped in it does not depend on the selection:
/// a click from card to card updates the two cards that change, not the grid and its sections.
struct KSelected<Content: View>: View {
    let isSelected: @MainActor () -> Bool
    @ViewBuilder let content: (Bool) -> Content

    init(is isSelected: @escaping @MainActor () -> Bool, @ViewBuilder content: @escaping (Bool) -> Content) {
        self.isSelected = isSelected
        self.content = content
    }

    var body: some View { content(isSelected()) }
}

/// One observable flag per item, so a view that asks "is this one selected?" depends on its own item only: moving
/// the selection from one card to another updates those two cards and nothing else, however many cards there are.
@MainActor final class KSelectionFlags<ID: Hashable> {
    @Observable @MainActor final class Flag { var on = false }
    private var flags: [ID: Flag] = [:]

    func flag(_ id: ID) -> Flag {
        if let f = flags[id] { return f }
        let f = Flag()
        flags[id] = f
        return f
    }

    /// Whether `id` is selected; a view reading it updates only when that item's flag changes.
    func isSelected(_ id: ID) -> Bool { flag(id).on }

    /// The selection moved from `old` to `new`.
    func move(from old: ID?, to new: ID?) {
        guard old != new else { return }
        if let old { flags[old]?.on = false }
        if let new { flag(new).on = true }
    }
}
