import Foundation
import Testing
import KoppsaColor
@testable import KoppsaEngine

@Suite struct RoleTests {
    static let fuji = Fixtures.fujiDawn
    static func id(_ name: String) -> UUID { fuji.tones.first { $0.name == name }!.id }

    static func name(_ s: RoleSource, in p: Palette) -> String {
        switch s {
        case .tone(let id): p.tones.first { $0.id == id }?.name ?? id.uuidString
        case .synthesised(let c): "synthesised \(c.hex)"
        }
    }

    static func describe(_ m: RoleMap, in p: Palette) -> String {
        let text = WCAG.ratio(Roles.color(m.text, in: p), Roles.color(m.background, in: p))
        let accent = WCAG.ratio(Roles.color(m.accent, in: p), Roles.color(m.background, in: p))
        return "background \(name(m.background, in: p)), surface \(name(m.surface, in: p)), text \(name(m.text, in: p)), "
            + "accent \(name(m.accent, in: p)), highlight \(name(m.highlight, in: p)), lowContrastAccent \(m.lowContrastAccent)"
            + String(format: " | text %.2f:1, accent %.2f:1", text, accent)
    }

    @Test func fujiDawnGetsTheDoc07Roles() {
        let m = Roles.automatic(for: Self.fuji)
        print("Fuji dawn automatic: \(Self.describe(m, in: Self.fuji))")
        #expect(m.background == .tone(Self.id("Snow")))
        #expect(m.surface == .tone(Self.id("Night")))
        #expect(m.text == .tone(Self.id("Night")))
        #expect(m.accent == .tone(Self.id("Fuji")))
        #expect(m.highlight == .tone(Self.id("Sunrise")))
        #expect(!m.lowContrastAccent)
    }

    @Test func onColorsForFujiDawn() {
        let p = Self.fuji, m = Roles.automatic(for: p)
        let snow = Roles.color(.tone(Self.id("Snow")), in: p)
        let night = Roles.color(.tone(Self.id("Night")), in: p)
        #expect(Roles.onColor(for: Roles.color(m.surface, in: p), in: p, map: m) == snow)
        #expect(Roles.onColor(for: Roles.color(m.accent, in: p), in: p, map: m) == snow)
        #expect(Roles.onColor(for: Roles.color(m.highlight, in: p), in: p, map: m) == night)
    }

    @Test func midGreysSynthesiseText() throws {
        let tones = [0.45, 0.50, 0.55, 0.60, 0.65].map { Tone(color: OKLCH(L: $0, C: 0, h: 0), weight: 0.2) }
        let p = try Palette(name: "greys", tones: tones, source: .manual)
        let m = Roles.automatic(for: p)
        print("Mid greys: \(Self.describe(m, in: p))")
        guard case .synthesised = m.text else {
            Issue.record("text was not synthesised: \(m.text)")
            return
        }
        #expect(WCAG.ratio(Roles.color(m.text, in: p), Roles.color(m.background, in: p)) >= 4.5)
    }

    @Test func noStrongChromaSetsLowContrastAccent() throws {
        let colours = ["#f4f2ee", "#1c1b1a", "#8a8580", "#b5aea5", "#5f5a55"]
        let tones = colours.map { Tone(color: OKLCH(hex: $0)!, weight: 0.2) }
        let p = try Palette(name: "muted", tones: tones, source: .manual)
        #expect(p.tones.allSatisfy { $0.color.C < 0.08 })
        let m = Roles.automatic(for: p)
        print("Muted: \(Self.describe(m, in: p))")
        #expect(m.lowContrastAccent)
    }

    @Test func shuffleForFujiDawn() {
        let p = Self.fuji
        let maps = Roles.shuffled(for: p)
        for (i, m) in maps.enumerated() { print("Role shuffle \(i + 1): \(Self.describe(m, in: p))") }
        #expect(maps.count <= 6 && !maps.isEmpty)
        #expect(maps.first == Roles.automatic(for: p))
        for m in maps {
            #expect(WCAG.ratio(Roles.color(m.text, in: p), Roles.color(m.background, in: p)) >= 4.5)
        }
        #expect(Set(maps).count == maps.count)
    }

    @Test func rolesUseTheDisplayedPalette() {
        var p = Self.fuji
        p.dials = DialState(temperature: 0, chroma: 0, contrast: 0, fade: 1)
        let m = Roles.automatic(for: p)
        print("Fuji dawn, fade 1: \(Self.describe(m, in: p))")
        #expect(m == Roles.automatic(for: p.displayed))
        // Colours come from the displayed tones, and the text reaches 4.5 on them.
        let night = p.displayed.tones.first { $0.name == "Night" }!.color
        #expect(Roles.color(.tone(Self.id("Night")), in: p) == night.mapped(to: .sRGB))
        #expect(Roles.color(.tone(Self.id("Night")), in: p) != Roles.color(.tone(Self.id("Night")), in: Self.fuji))
        #expect(WCAG.ratio(Roles.color(m.text, in: p), Roles.color(m.background, in: p)) >= 4.5)
        for m in Roles.shuffled(for: p) {
            #expect(WCAG.ratio(Roles.color(m.text, in: p), Roles.color(m.background, in: p)) >= 4.5)
        }
    }
}
