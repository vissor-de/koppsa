import CoreGraphics
import SwiftUI

/// How the sidebar is drawn at a window width.
enum SidebarStyle: Hashable, Sendable {
    /// The full 232 px sidebar.
    case full
    /// The 64 px icon rail (below 1320 wide).
    case rail
}

enum ShellLayout {
    /// The rail below 1320 points of window width, the full sidebar from 1320 up (doc 07 sections 1 and 3).
    static func sidebarStyle(windowWidth: CGFloat) -> SidebarStyle {
        windowWidth < KMetrics.Window.railBelow ? .rail : .full
    }

    static func sidebarWidth(_ style: SidebarStyle) -> CGFloat {
        style == .rail ? KMetrics.Shell.railWidth : KMetrics.Shell.sidebarWidth
    }
}

extension ShellLayout {
    /// The main panel's content box at a window size: the window less the toolbar row, the 12 px gaps round and
    /// between the columns, the sidebar or rail, the inspector when shown, and the panel's 28 px padding.
    static func mainContentSize(window: CGSize, sidebarVisible: Bool = true, inspector: Bool = false) -> CGSize {
        typealias S = KMetrics.Shell
        let columns = (sidebarVisible ? 1 : 0) + (inspector ? 1 : 0)
        var width = window.width - 2 * S.gap - CGFloat(columns) * S.gap - 2 * S.mainPadding
        if sidebarVisible { width -= sidebarWidth(sidebarStyle(windowWidth: window.width)) }
        if inspector { width -= S.inspectorWidth }
        let height = window.height - S.toolbarHeight - S.gap - 2 * S.mainPadding
        return CGSize(width: max(0, width), height: max(0, height))
    }

    /// Audit 4, A17 (decided): a card grid's columns. The card keeps the width drawn at the default 1440 x 900 window
    /// (`drawn` columns there, with the page's own inspector), and a wider grid adds columns at that width rather
    /// than stretch the cards; never fewer than drawn, so 1200 to 1440 are as before.
    static func gridColumns(width: CGFloat, drawn: Int, gap: CGFloat, inspector: Bool) -> Int {
        let window = CGSize(width: KMetrics.Window.defaultWidth, height: KMetrics.Window.defaultHeight)
        let row = mainContentSize(window: window, inspector: inspector).width
        let card = (row - CGFloat(drawn - 1) * gap) / CGFloat(drawn)
        guard width.isFinite, width > 0, card > 0 else { return drawn }
        // A hair of slack so the drawn width itself gives the drawn count.
        return max(drawn, Int(((width + gap) / (card + gap) + 0.001).rounded(.down)))
    }

    /// A fixed-size drawn element (a wheel, map, preview or dial) in a box: its drawn size, or smaller to fit,
    /// proportions kept. Never larger than drawn and never negative.
    static func fit(drawn: CGSize, in box: CGSize) -> CGFloat {
        guard drawn.width > 0, drawn.height > 0 else { return 1 }
        return max(0, min(1, box.width / drawn.width, box.height / drawn.height))
    }
}

/// A column of two parts where the second keeps its natural height (the colour map and Mood dials, the
/// alternatives, the suggestions, what changed) and the first, the tone cards, gives way: from its drawn height
/// down to the least its content needs, as screen 49 (1200 x 760) draws Iterate's cards at 196 for 318 (F1).
/// Its ideal height is that least, so a FitOrScroll round it scrolls the page only when even that does not fit.
struct FitColumnLayout: Layout {
    var spacing: CGFloat

    /// The heights: the first part between `topMin` and `topMax`, the second at least `bottomNatural`, sharing
    /// `height`. Below `topMin + spacing + bottomNatural` the first stays at `topMin` (the page scrolls).
    static func split(height: CGFloat, spacing: CGFloat, topMin: CGFloat = 0, topMax: CGFloat, bottomNatural: CGFloat)
        -> (top: CGFloat, bottom: CGFloat) {
        let top = min(topMax, max(topMin, height - spacing - bottomNatural))
        return (top, max(bottomNatural, height - spacing - top))
    }

    /// The least height the column needs: the first part at its least, the second at its natural height.
    static func minimum(spacing: CGFloat, topMin: CGFloat, bottomNatural: CGFloat) -> CGFloat {
        topMin + spacing + bottomNatural
    }

    private func parts(width: CGFloat, _ subviews: Subviews) -> (min: CGFloat, max: CGFloat, bottom: CGFloat) {
        let w = ProposedViewSize(width: width, height: nil)
        let topMin = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: 0)).height
        let topMax = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: .infinity)).height
        return (topMin, max(topMin, topMax), subviews[1].sizeThatFits(w).height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        let p = parts(width: width, subviews)
        let least = Self.minimum(spacing: spacing, topMin: p.min, bottomNatural: p.bottom)
        guard let height = proposal.height, height.isFinite else { return CGSize(width: width, height: least) }
        return CGSize(width: width, height: max(height, least))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let w = bounds.width
        let p = parts(width: w, subviews)
        let h = Self.split(height: bounds.height, spacing: spacing, topMin: p.min, topMax: p.max, bottomNatural: p.bottom)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: w, height: h.top))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + h.top + spacing),
                          proposal: ProposedViewSize(width: w, height: h.bottom))
    }
}

/// The page as one: the content at the height it is given when its least height fits, else the whole content in
/// one scroll view (never a small box inside the page). The content's ideal height must be its least height.
/// Audit 2, I27: one copy of the content, always in the scroll view, so crossing the boundary (What's missing
/// opening, a resize) keeps its focus, its typed text and its measured sizes; it only stops fitting.
struct FitOrScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView(.vertical) {
            FitOrScrollLayout {
                // The viewport's height, read in the layout pass.
                Color.clear.containerRelativeFrame(.vertical)
                content
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// FitOrScroll's content (its second subview; the first is the viewport's height): the viewport's height when its
/// least height fits there (so it fills, and nothing scrolls), else its least height (it scrolls), decided in the
/// layout pass, so the first frame is final.
struct FitOrScrollLayout: Layout {
    static func height(least: CGFloat, viewport: CGFloat) -> CGFloat { max(least, viewport.isFinite ? viewport : 0) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let viewport = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height
        let least = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: proposal.width ?? least.width, height: Self.height(least: least.height, viewport: viewport))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
        subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}
