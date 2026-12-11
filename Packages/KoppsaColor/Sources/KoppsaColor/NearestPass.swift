/// Nearest passing step (doc 02, 9.4): the closest tone that reaches a contrast target, keeping hue and as much chroma as possible.
public enum NearestPass: Sendable, Hashable {
    public enum Result: Sendable, Hashable, Codable {
        case pass(OKLCH)
        case noPass
    }

    /// Search step in L.
    static let stepSize = 0.005

    public static func find(foreground: OKLCH, background: OKLCH, target: Double) -> Result {
        search(foreground: foreground, background: background, target: target).result
    }

    /// The result plus the step that produced it: direction +1 (lighter) or -1 (darker) and the number of steps.
    /// `step` is nil when the foreground already passes or nothing passes.
    static func search(foreground fg: OKLCH, background bg: OKLCH, target: Double)
        -> (result: Result, step: (direction: Int, count: Int)?)
    {
        if WCAG.ratio(fg, bg) >= target { return (.pass(fg), nil) }

        // On a tie, prefer the direction that moves away from the background's L.
        let preferred = fg.L >= bg.L ? 1 : -1
        var k = 1
        while true {
            var anyInRange = false
            for direction in [preferred, -preferred] {
                let L = fg.L + Double(direction) * Double(k) * stepSize
                guard L >= 0, L <= 1 else { continue }
                anyInRange = true
                let candidate = OKLCH(L: L, C: fg.C, h: fg.h).mapped(to: .sRGB)
                if WCAG.ratio(candidate, bg) >= target {
                    return (.pass(candidate), (direction, k))
                }
            }
            if !anyInRange { return (.noPass, nil) }
            k += 1
        }
    }
}
