import AppKit
import Foundation
import Testing
@testable import Koppsa

private final class BundleToken {}

@Suite struct DesignSystemTests {
    /// docs/07-screen-design.md, copied into the test bundle at build time (the sandboxed host cannot read the repo).
    static func doc07() throws -> String {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "07-screen-design", withExtension: "md"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The colour table of doc 07 2.1: token name to hex, both names of a "a / b" row.
    static func docColours() throws -> [String: String] {
        let doc = try doc07()
        let section = try #require(doc.components(separatedBy: "### 2.1 Colour").dropFirst().first?
            .components(separatedBy: "### 2.2").first)
        var out = [String: String]()
        let row = /^\| `([a-z.]+)`(?: \/ `([a-z.]+)`)? \| `(#[0-9a-f]{6})`(?: \/ `(#[0-9a-f]{6})`)? \|/
        for line in section.split(separator: "\n") {
            guard let m = String(line).firstMatch(of: row) else { continue }
            out[String(m.1)] = String(m.3)
            if let second = m.2, let hex = m.4 { out[String(second)] = String(hex) }
        }
        return out
    }

    /// Values decided in favour of a design file over doc 07 2.1. None: the design files use every doc value.
    static let exceptions: [String: String] = [:]

    // a) Every colour constant equals doc 07's table (dark values; doc 07 sends light values to screens 44 to 48).
    @Test func coloursMatchDoc07() throws {
        let doc = try Self.docColours()
        #expect(doc.count == 14)
        let byName = Dictionary(uniqueKeysWithValues: KColor.all.map { ($0.name, $0) })
        for (name, hex) in doc {
            let token = try #require(byName[name], "\(name) is missing in KColor")
            #expect(token.dark.css == (Self.exceptions[name] ?? hex), "\(name)")
            #expect(token.dark.a == 1 && token.light.a == 1)
        }
        // The doc's tokens come first in KColor.all, in table order.
        #expect(Set(KColor.all.prefix(14).map(\.name)) == Set(doc.keys))
        #expect(Set(KColor.all.map(\.name)).count == KColor.all.count)
    }

    // b) Every icon name referenced in code exists in the asset catalog, as a template image.
    @Test func iconsExist() {
        // 47, then K3's wallpaper, device-desktop, hand-stop, arrows-sort and dice.
        #expect(TablerIcon.allCases.count == 54)
        for icon in TablerIcon.allCases {
            for name in icon.allAssetNames {
                let image = NSImage(named: name)
                #expect(image != nil, "missing asset \(name)")
                #expect(image?.isTemplate == true, "\(name) is not a template")
            }
        }
        #expect(TablerIcon.check.assetName(stroke: 2.5) == "tabler-check-stroke-250")
        #expect(TablerIcon.command.assetName() == "tabler-command")
    }

    // c) The bundled fonts are registered (ATSApplicationFontsPath) and resolve by PostScript and family name.
    @Test func fontsResolve() throws {
        for name in KFont.bundled {
            let font = try #require(NSFont(name: name, size: 13), "\(name) does not resolve")
            #expect(font.fontName == name)
        }
        let families = NSFontManager.shared.availableFontFamilies
        #expect(families.contains("Geist"))
        #expect(families.contains("Geist Mono"))
        for style in KType.all { #expect(NSFont(name: style.postScriptName, size: style.size) != nil, "\(style.name)") }
    }

    // d) KSegmented selection changes on keyboard input.
    @Test func segmentedKeyboard() {
        let nav = KSegmentedNavigator(values: ["Fit in", "Mixed", "Stand out"])
        #expect(nav.selection(after: .right, from: "Mixed") == "Stand out")
        #expect(nav.selection(after: .right, from: "Stand out") == "Stand out")
        #expect(nav.selection(after: .left, from: "Mixed") == "Fit in")
        #expect(nav.selection(after: .left, from: "Fit in") == "Fit in")
        #expect(nav.selection(after: .home, from: "Stand out") == "Fit in")
        #expect(nav.selection(after: .end, from: "Fit in") == "Stand out")
    }

    // The OKLCH glow samples start and end at glow.from and glow.to.
    @Test func glowGradientEnds() {
        let dark = KGradient.oklchSamples(KColor.glowFromToken.dark, KColor.glowToToken.dark, 17)
        #expect(dark.first == KColor.glowFromToken.dark && dark.last == KColor.glowToToken.dark)
    }
}
