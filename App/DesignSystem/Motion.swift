import SwiftUI

/// The app's motion (audit 2, I55, decided; doc 07's motion rules), one rule for every screen:
/// - `appear`: a card, section, row, banner, inspector content or toast that comes, goes or changes size eases over
///   0.2 s ease in-out, fading (`transition`) while its space opens or closes, the items below moving with it.
/// - `value`: a small change in place (a ring, a mark, a swatch's colour, enabling) eases over 0.15 s.
/// - `swap`: content replaced in place (tabs, an inspector's content) cross-fades over 0.12 s, never a slide.
///
/// With Reduce Motion every one is instant: no movement, no fade. Never animated: palette and wallpaper renders,
/// the preview image, text while typing, window and column resizing, and scroll position (except the existing
/// scroll to the selection). An action's effect is never delayed; only its appearance eases.
enum KMotion {
    static let appearDuration = 0.2
    static let valueDuration = 0.15
    static let swapDuration = 0.12

    /// Something coming, going or changing size, and what is below making room.
    static func appear(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: appearDuration)
    }

    /// A small value changing in place.
    static func value(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: valueDuration)
    }

    /// Content swapping in place.
    static func swap(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeInOut(duration: swapDuration)
    }

    /// How something comes and goes: a fade while its space opens or closes (the animation moves what is below);
    /// never a slide.
    static var transition: AnyTransition { .opacity }

    /// Whether anything moves at all.
    static func moves(reduceMotion: Bool) -> Bool { !reduceMotion }
}

extension View {
    /// Audit 2, I55: eases this view's content as `KMotion.appear` when `value` changes (instant with Reduce
    /// Motion). Put it on the container whose children come and go, with `.transition(KMotion.transition)` on them.
    func kAppearMotion<V: Equatable>(value: V) -> some View {
        modifier(KMotionModifier(kind: .appear, value: value))
    }

    /// Eases a small in-place change as `KMotion.value`.
    func kValueMotion<V: Equatable>(value: V) -> some View {
        modifier(KMotionModifier(kind: .value, value: value))
    }

    /// Cross-fades content swapped in place as `KMotion.swap`.
    func kSwapMotion<V: Equatable>(value: V) -> some View {
        modifier(KMotionModifier(kind: .swap, value: value))
    }
}

/// Reads Reduce Motion and applies the rule's animation for `value`.
struct KMotionModifier<V: Equatable>: ViewModifier {
    enum Kind { case appear, value, swap }
    let kind: Kind
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(Self.animation(kind, reduceMotion: reduceMotion), value: value)
    }

    static func animation(_ kind: Kind, reduceMotion: Bool) -> Animation? {
        switch kind {
        case .appear: KMotion.appear(reduceMotion: reduceMotion)
        case .value: KMotion.value(reduceMotion: reduceMotion)
        case .swap: KMotion.swap(reduceMotion: reduceMotion)
        }
    }
}

/// Audit 2, I55: a view that comes and goes with `KMotion`: shown while `item` is set, fading in and out over
/// 0.2 s (instant with Reduce Motion). The animation is scoped to this view, so nothing else on the screen moves
/// with it.
struct KAppear<Item, Content: View>: View {
    let item: Item?
    @ViewBuilder let content: (Item) -> Content

    init(_ item: Item?, @ViewBuilder content: @escaping (Item) -> Content) {
        self.item = item
        self.content = content
    }

    var body: some View {
        ZStack {
            if let item { content(item).transition(KMotion.transition) }
        }
        .kAppearMotion(value: item != nil)
    }
}

extension KAppear where Item == Bool {
    /// Shown while `shown` is true.
    init(if shown: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.init(shown ? true : nil) { _ in content() }
    }
}
