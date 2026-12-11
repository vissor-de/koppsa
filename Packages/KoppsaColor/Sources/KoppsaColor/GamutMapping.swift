extension OKLCH {
    /// Maps into `gamut` with the CSS Color 4 method (doc 02, 5.2): same L and h, chroma reduced as little as possible.
    public func mapped(to gamut: Gamut) -> OKLCH {
        mappedWithTrace(to: gamut).result
    }

    /// The mapping result, plus the colour it was clipped from when the jnd early exit was taken.
    func mappedWithTrace(to gamut: Gamut) -> (result: OKLCH, clippedFrom: OKLCH?) {
        // NaN or infinite components count as 0, then the colour is mapped (audit 1, S3).
        guard L.isFinite, C.isFinite, h.isFinite else { return finite.mappedWithTrace(to: gamut) }
        if L >= 1 { return (OKLCH(L: 1, C: 0, h: h), nil) }
        if L <= 0 { return (OKLCH(L: 0, C: 0, h: h), nil) }
        if isInGamut(gamut) { return (self, nil) }

        var lo = 0.0, hi = C
        var clipped = self.clipped(to: gamut)
        if clipped.lab.distance(to: lab) < Threshold.jnd { return (clipped, self) }

        while hi - lo > 0.0001 {
            let mid = (lo + hi) / 2
            let candidate = OKLCH(L: L, C: mid, h: h)
            if candidate.isInGamut(gamut) {
                lo = mid
            } else {
                clipped = candidate.clipped(to: gamut)
                if clipped.lab.distance(to: candidate.lab) < Threshold.jnd { return (clipped, candidate) }
                hi = mid
            }
        }
        return (OKLCH(L: L, C: lo, h: h), nil)
    }
}
