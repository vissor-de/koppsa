import SwiftUI

/// One button of an inspector's footer: an icon, a label, and whether it can run.
struct KAction: Identifiable {
    let id: String
    let icon: TablerIcon
    let title: String
    var disabled = false
    let action: () -> Void

    init(_ title: String, icon: TablerIcon, disabled: Bool = false, action: @escaping () -> Void) {
        self.id = title
        self.title = title
        self.icon = icon
        self.disabled = disabled
        self.action = action
    }
}

/// An inspector footer's buttons: each as wide as its label with the style's padding, never truncated. When the
/// labelled buttons do not fit the width they are given, the same buttons show their icons only, with the label as
/// a tooltip and for accessibility.
struct KActionRow: View {
    let actions: [KAction]
    var style = KButtonStyle(kind: .ghost, size: .inspector)
    var spacing: CGFloat = KMetrics.Space.x8

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(labelled: true)
            row(labelled: false)
        }
        .buttonStyle(style)
        .focusEffectDisabled()
    }

    private func row(labelled: Bool) -> some View {
        HStack(spacing: spacing) {
            ForEach(actions) { a in
                Button(action: a.action) {
                    Icon(a.icon, size: KMetrics.Button.iconSize)
                    if labelled { Text(a.title).lineLimit(1).fixedSize() }
                }
                .fixedSize()
                .disabled(a.disabled)
                .help(a.title)
                .accessibilityLabel(a.title)
            }
            Spacer(minLength: 0)
        }
    }
}
