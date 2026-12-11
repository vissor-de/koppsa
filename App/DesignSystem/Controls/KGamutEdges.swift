import KoppsaColor
import SwiftUI

/// Where a colour slider's colour leaves a gamut (doc 02 5.4): marks drawn on the ruler at each place the colour along
/// the track crosses the sRGB or Display P3 edge, so a value past the mark is gamut mapped.
struct KGamutEdge: Hashable, Sendable {
    /// 0...1 along the track.
    let fraction: Double
    let gamut: Gamut

    /// The crossings of `colour(fraction)` over 0...1, found on `samples` steps and refined by halving to within
    /// 1/1000 of the track.
    static func edges(samples: Int = 64, _ colour: (Double) -> OKLCH) -> [KGamutEdge] {
        var out: [KGamutEdge] = []
        for gamut in [Gamut.sRGB, .displayP3] {
            func inside(_ f: Double) -> Bool { colour(f).isInGamut(gamut) }
            var previous = inside(0)
            for i in 1...samples {
                let f = Double(i) / Double(samples)
                let now = inside(f)
                guard now != previous else { continue }
                var lo = Double(i - 1) / Double(samples), hi = f
                while hi - lo > 0.001 {
                    let mid = (lo + hi) / 2
                    if inside(mid) == previous { lo = mid } else { hi = mid }
                }
                out.append(KGamutEdge(fraction: (lo + hi) / 2, gamut: gamut))
                previous = now
            }
        }
        return out.sorted { $0.fraction < $1.fraction }
    }

    /// The mark's colour: sRGB's edge in secondary text, Display P3's in the warning colour.
    func token(_ scheme: ColorScheme) -> Color {
        gamut == .sRGB ? KColor.textSecondaryToken.color(scheme) : KColor.statusWarnToken.color(scheme)
    }

    /// One mark: a 1 pt line the height of the well, between the insets.
    static func draw(_ edges: [KGamutEdge], in context: GraphicsContext, height: CGFloat, inset: CGFloat,
                     x: (Double) -> CGFloat, scheme: ColorScheme) {
        for e in edges {
            let px = x(e.fraction)
            context.fill(Path(CGRect(x: px - 0.5, y: inset, width: 1, height: height - 2 * inset)),
                         with: .color(e.token(scheme).opacity(KMetrics.Track.gamutEdgeOpacity)))
        }
    }

    /// "sRGB edge at 62%, Display P3 edge at 80%" for VoiceOver.
    static func description(_ edges: [KGamutEdge]) -> String? {
        guard !edges.isEmpty else { return nil }
        return edges.map { "\($0.gamut == .sRGB ? "sRGB" : "Display P3") edge at \(Int(($0.fraction * 100).rounded()))%" }
            .joined(separator: ", ")
    }
}
