import SwiftUI

/// Swatch strips (Group 9, F68): two filled items never touch. Swatches sit 2 apart; the strip keeps its outer
/// corner radius, so the first swatch is rounded on its leading side, the last on its trailing side, and the ones
/// between are square. A strip of one swatch is rounded all round.
enum SwatchStripLayout {
    static let gap = KMetrics.Space.x2

    struct Corners: Hashable, Sendable {
        let topLeading: CGFloat
        let bottomLeading: CGFloat
        let bottomTrailing: CGFloat
        let topTrailing: CGFloat

        var radii: RectangleCornerRadii {
            RectangleCornerRadii(topLeading: topLeading, bottomLeading: bottomLeading,
                                 bottomTrailing: bottomTrailing, topTrailing: topTrailing)
        }
    }

    static func corners(index i: Int, count n: Int, radius r: CGFloat) -> Corners {
        let leading = i == 0 ? r : 0, trailing = i == n - 1 ? r : 0
        return Corners(topLeading: leading, bottomLeading: leading, bottomTrailing: trailing, topTrailing: trailing)
    }

    /// Each swatch's width in a strip of `width`: the width less the gaps, shared out.
    static func swatchWidth(width: CGFloat, count n: Int) -> CGFloat {
        guard n > 0 else { return 0 }
        return max(0, (width - CGFloat(n - 1) * gap) / CGFloat(n))
    }
}

/// A strip of flat swatches, 2 apart, each with an optional overlay (its hex, a lock).
struct KSwatchStrip<Overlay: View>: View {
    let colours: [Color]
    let radius: CGFloat
    let overlay: (Int) -> Overlay

    init(colours: [Color], radius: CGFloat, @ViewBuilder overlay: @escaping (Int) -> Overlay) {
        self.colours = colours
        self.radius = radius
        self.overlay = overlay
    }

    var body: some View {
        HStack(spacing: SwatchStripLayout.gap) {
            ForEach(Array(colours.enumerated()), id: \.offset) { i, c in
                UnevenRoundedRectangle(cornerRadii: SwatchStripLayout.corners(index: i, count: colours.count,
                                                                             radius: radius).radii,
                                       style: .continuous)
                    .fill(c)
                    .overlay { overlay(i) }
            }
        }
    }
}

extension KSwatchStrip where Overlay == EmptyView {
    init(colours: [Color], radius: CGFloat) {
        self.init(colours: colours, radius: radius) { _ in EmptyView() }
    }
}
