import Testing
@testable import KoppsaColor

@Suite struct NearestPassTests {
    @Test func greyOnWhiteDarkens() throws {
        let fg = try #require(OKLCH(hex: "#777777"))
        let bg = try #require(OKLCH(hex: "#FFFFFF"))
        guard case .pass(let found) = NearestPass.find(foreground: fg, background: bg, target: 4.5) else {
            Issue.record("expected a pass")
            return
        }
        #expect(WCAG.ratio(found, bg) >= 4.5)
        #expect(found.L < fg.L)
    }

    @Test func passingColourComesBackUnchanged() throws {
        let fg = try #require(OKLCH(hex: "#1F3A5F"))
        let bg = try #require(OKLCH(hex: "#E9E4DA"))
        #expect(NearestPass.find(foreground: fg, background: bg, target: 4.5) == .pass(fg))
    }

    @Test func impossibleTargetIsNoPass() throws {
        let grey = try #require(OKLCH(hex: "#808080"))
        #expect(NearestPass.find(foreground: grey, background: grey, target: 21) == .noPass)
    }

    @Test func seededPairsAreMinimal() {
        var rng = SplitMix64(seed: 11)
        var passes = 0, unchanged = 0, noPasses = 0
        for _ in 0..<500 {
            let fg = OKLCH(L: rng.nextUnit(), C: rng.nextUnit() * 0.4, h: rng.nextHalfOpen() * 360)
            let bg = OKLCH(L: rng.nextUnit(), C: rng.nextUnit() * 0.4, h: rng.nextHalfOpen() * 360)
            let trace = NearestPass.search(foreground: fg, background: bg, target: 4.5)
            #expect(trace.result == NearestPass.find(foreground: fg, background: bg, target: 4.5))
            guard case .pass(let found) = trace.result else { noPasses += 1; continue }
            passes += 1
            #expect(WCAG.ratio(found, bg) >= 4.5, "fg \(fg) bg \(bg) -> \(found)")
            guard let step = trace.step else { unchanged += 1; continue }

            // One step back toward the original L no longer passes (doc 02, 16.8).
            let back = OKLCH(L: fg.L + Double(step.direction) * Double(step.count - 1) * NearestPass.stepSize, C: fg.C, h: fg.h)
            #expect(WCAG.ratio(back, bg) < 4.5, "fg \(fg) bg \(bg): step back still passes")
            // Nor does the other direction at the same or a smaller distance.
            for k in 1..<step.count {
                let other = fg.L - Double(step.direction) * Double(k) * NearestPass.stepSize
                if other < 0 || other > 1 { break }
                #expect(WCAG.ratio(OKLCH(L: other, C: fg.C, h: fg.h), bg) < 4.5)
            }
        }
        print("NearestPass seeded: \(passes) pass (\(unchanged) unchanged), \(noPasses) noPass")
    }
}
