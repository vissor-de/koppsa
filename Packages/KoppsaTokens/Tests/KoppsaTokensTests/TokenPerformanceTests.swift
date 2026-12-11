#if !DEBUG
import Foundation
import Testing
import KoppsaColor
import KoppsaEngine
@testable import KoppsaTokens

/// Release-only timing (doc 02, 15; doc 05, 13: full token build under 10 ms). Run with
/// `swift test -c release --no-parallel --filter Performance`.
@Suite struct TokenPerformanceTests {
    typealias F = TokenFixtures

    @Test func eightToneBuildWithEnforcement() {
        let colours = [
            F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250), OKLCH(L: 0.20, C: 0.01, h: 60),
            OKLCH(L: 0.80, C: 0.12, h: 90), OKLCH(L: 0.60, C: 0.14, h: 150), OKLCH(L: 0.70, C: 0.08, h: 320),
            OKLCH(L: 0.90, C: 0.02, h: 70),
        ]
        let p = F.palette(colours)
        let roles = Roles.automatic(for: p)
        _ = F.naming
        var slowest = 0.0
        var system: TokenSystem?
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            system = TokenSystem.build(palette: p, roles: roles, naming: F.naming)
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        print(String(format: "token build with enforcement, 8 tones (%d ramps): slowest of 5 %.3f ms", system!.ramps.count, slowest))
        #expect(slowest < 10)
    }

    @Test func eightToneExports() throws {
        let colours = [
            F.white, F.rust, OKLCH(L: 0.45, C: 0.10, h: 250), OKLCH(L: 0.20, C: 0.01, h: 60),
            OKLCH(L: 0.80, C: 0.12, h: 90), OKLCH(L: 0.60, C: 0.14, h: 150), OKLCH(L: 0.70, C: 0.08, h: 320),
            OKLCH(L: 0.90, C: 0.02, h: 70),
        ]
        let p = F.palette(colours)
        let system = TokenSystem.build(palette: p, roles: Roles.automatic(for: p), naming: F.naming)
        let context = ExportContext(appVersion: "1.0", paletteName: "Perf", date: "2026-12-20")
        var slowest = 0.0, bytes = 0
        for _ in 0..<5 {
            let start = DispatchTime.now().uptimeNanoseconds
            let css = try CSSExporter.export(system, context: context, options: CSSOptions(p3Block: true))
            let tw = try TailwindExporter.export(system, context: context, options: TailwindOptions())
            let dtcg = try DTCGExporter.export(system, context: context, options: DTCGOptions())
            let md = try MarkdownExporter.export(system, context: context, options: MarkdownOptions())
            slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
            bytes = css.utf8.count + tw.utf8.count + dtcg.reduce(0) { $0 + $1.contents.utf8.count } + md.utf8.count
        }
        print(String(format: "CSS, Tailwind, DTCG and Markdown export, 8 tones (%d bytes): slowest of 5 %.3f ms", bytes, slowest))
        #expect(slowest < 10)
    }

    /// Build step H8b: one Mood dial preview step on Iterate (the dial operation, the inverse search and the token
    /// rebuild) stays under 16 ms, so a drag keeps 60 fps.
    @Test func dialPreviewStep() throws {
        let p = Fixtures.fujiDawn
        let roles = Roles.automatic(for: p)
        let tokens = TokenSystem.build(palette: p, roles: roles, naming: F.naming)
        var slowest = 0.0
        for (i, dial) in [DialState.Dial.temperature, .chroma, .contrast, .fade].enumerated() {
            for k in 0..<10 {
                let start = DispatchTime.now().uptimeNanoseconds
                let wanted = DialInverse.measured(dial, of: p) + 0.002 * Double(k + 1)
                var dials = p.dials
                dials[dial] = DialInverse.offset(for: wanted, dial: dial, palette: p)
                let next = try Operations.apply(.setDials(dials), to: p)
                _ = TokenSystem.rebuild(from: tokens, palette: next, roles: roles, naming: F.naming)
                _ = DialInverse.measured(dial, of: next)
                slowest = max(slowest, Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
                _ = i
            }
        }
        print(String(format: "H8b dial preview step (inverse, operation, token rebuild): slowest of 40 %.3f ms", slowest))
        #expect(slowest < 16)
    }
}

#endif
