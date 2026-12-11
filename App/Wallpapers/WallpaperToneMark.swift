import KoppsaWallpaper
import SwiftUI

/// A tone slot's mark at the top right of its stop chip, preview handle, label chip and Selection card swatch (doc 10
/// 3.2): a 4 pt square for a custom colour, a 4 pt round dot for an adjusted palette tone, so the two read
/// differently. White with a dark ring, to show on any colour.
struct WallpaperToneMark: View {
    typealias M = KMetrics.Wallpaper

    enum Kind: Hashable, Sendable {
        case custom, adjusted

        init?(_ ref: ToneRef?) {
            guard let ref else { return nil }
            if ref.isCustom { self = .custom } else if ref.isAdjusted { self = .adjusted } else { return nil }
        }
    }

    let kind: Kind?

    var body: some View {
        if let kind {
            let size = M.toneMark + 2 * M.toneMarkRing
            Group {
                if kind == .custom {
                    Rectangle().fill(KColor.wallpaperHandleRing)
                        .overlay { Rectangle().strokeBorder(KColor.wallpaperChipStroke, lineWidth: M.toneMarkRing) }
                } else {
                    Circle().fill(KColor.wallpaperHandleRing)
                        .overlay { Circle().strokeBorder(KColor.wallpaperChipStroke, lineWidth: M.toneMarkRing) }
                }
            }
            .frame(width: size, height: size)
            .offset(x: M.toneMarkRing, y: -M.toneMarkRing)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// The mark on a handle drawn on the preview: centred on the circle's top right, 45° out.
    static func draw(_ kind: Kind, onCircle centre: CGPoint, radius: CGFloat, in gc: inout GraphicsContext) {
        let d = radius * 0.7071
        let size = M.toneMark + 2 * M.toneMarkRing
        let rect = CGRect(x: centre.x + d - size / 2, y: centre.y - d - size / 2, width: size, height: size)
        let path = kind == .custom ? Path(rect) : Path(ellipseIn: rect)
        gc.fill(path, with: .color(KColor.wallpaperChipStroke))
        let inner = rect.insetBy(dx: M.toneMarkRing, dy: M.toneMarkRing)
        gc.fill(kind == .custom ? Path(inner) : Path(ellipseIn: inner), with: .color(KColor.wallpaperHandleRing))
    }
}
