import AppKit
import Foundation
import KoppsaColor
import SwiftUI
import Testing
@testable import Koppsa

/// H16: light mode across all screens. Every named colour has a light value that was drawn, matched (an alias of a
/// drawn colour) or is listed as intentionally the same in both modes; no colour literal lives outside the design
/// system.
@MainActor @Suite struct ColourModeTests {
    /// The colour as the window would draw it in an appearance, in sRGB.
    static func resolved(_ token: ColorToken, dark: Bool) -> RGBA {
        var out = RGBA(r: 0, g: 0, b: 0, a: 0)
        NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
            let c = token.nsColor.usingColorSpace(.sRGB)!
            out = RGBA(r: UInt8((c.redComponent * 255).rounded()), g: UInt8((c.greenComponent * 255).rounded()),
                       b: UInt8((c.blueComponent * 255).rounded()), a: (Double(c.alphaComponent) * 1000).rounded() / 1000)
        }
        return out
    }

    static func sameColour(_ a: RGBA, _ b: RGBA) -> Bool { a.r == b.r && a.g == b.g && a.b == b.b && abs(a.a - b.a) < 0.002 }

    // MARK: a) Light differs from dark unless listed

    @Test func everyColourResolvesDifferentlyInLightAndDarkUnlessListed() {
        for token in KColor.all {
            let dark = Self.resolved(token, dark: true), light = Self.resolved(token, dark: false)
            #expect(Self.sameColour(dark, Self.resolved(ColorToken(name: "x", dark: token.dark, light: token.dark,
                                                                   source: .drawn), dark: true)), "\(token.name)")
            if KColor.intentionallySame.contains(token.name) {
                #expect(Self.sameColour(dark, light), "\(token.name) is listed as the same in both")
            } else {
                #expect(!Self.sameColour(dark, light), "\(token.name) shows its dark value in light mode")
            }
        }
        // The list is exactly: the unmatched TODOs, the overlays, the colours drawn identical in both, and aliases of
        // those.
        for token in KColor.all {
            let listed: Bool = switch token.source {
            case .unmatched, .overlay, .fixedDark: true
            case .drawn, .lightOf: KColor.drawnSameInBoth.contains(token.name)
            case .matched(let source, _): KColor.intentionallySame.contains(source)
            }
            #expect(KColor.intentionallySame.contains(token.name) == listed, "\(token.name)")
        }
        for name in KColor.drawnSameInBoth {
            let token = KColor.token(named: name)
            #expect(token?.source == .drawn && token?.dark == token?.light, "\(name)")
        }
    }

    /// The colours no design file draws in light: the dark value stands in both, for Visar's design list.
    @Test func unmatchedColoursAreTheDesignList() {
        let unmatched = KColor.all.filter { $0.source == .unmatched }.map(\.name)
        #expect(Set(unmatched) == [
            "status.warn", "danger.text", "danger.fill", "panel.wash.peach.board", "panel.wash.blue.board",
            "panel.wash.peach.dialog", "panel.wash.blue.dialog", "panel.wash.peach.sheet",
            "thinking.mid", "temperature.cool", "temperature.neutral", "temperature.warm",
            "compare.delta.down", "systemize.fail.disc",
        ])
        #expect(KColor.token(named: "rename.selection") == nil, "unused, removed in H17")
        for token in KColor.all where [.unmatched, .overlay, .fixedDark].contains(token.source) {
            #expect(token.dark == token.light, "\(token.name)")
        }
        for token in KColor.all where token.source == .overlay {
            #expect(token.dark.a < 1 || token.name == "start.ring.mask", "\(token.name) is an opacity rule")
        }
    }

    // MARK: c) Aliases follow their source

    @Test func aliasedColoursEqualTheirSourceInBothModes() {
        var aliases = 0
        for token in KColor.all {
            guard case .matched(let name, let opacity) = token.source else { continue }
            aliases += 1
            let source = KColor.token(named: name)
            #expect(source != nil, "\(token.name) → \(name)")
            guard let source else { continue }
            #expect(source.source == .drawn, "\(token.name) → \(name) has a drawn light value")
            #expect(token.dark == source.dark.with(alpha: source.dark.a * opacity)
                    && token.light == source.light.with(alpha: source.light.a * opacity), "\(token.name) → \(name)")
            for dark in [true, false] {
                let s = Self.resolved(source, dark: dark), t = Self.resolved(token, dark: dark)
                #expect(Self.sameColour(t, s.with(alpha: s.a * opacity)), "\(token.name) → \(name), dark \(dark)")
            }
        }
        // 39, then K3's eight for Wallpapers (screens 85, 89, 90), less iterate.suggestion.ink (audit 3, D11).
        // Less compare.graph.node and library.empty.number, which keep their former values (audit 4, A3).
        // Less menu.selected, now its own role of two existing values (Menus: stronger hover fill).
        #expect(aliases == 43)
        // A few by hand, as the audit decided them.
        #expect(KColor.imageZoneToken.source == .matched("well"))
        // Menus: stronger hover fill; the chosen row one step past it.
        #expect(KColor.menuSelectedToken.source == .lightOf("dial.knob.centre"))
        #expect(KColor.menuRowHoverToken.source == .lightOf("bg.control"))
        #expect(KColor.proposalSelectedToken.source == .matched("text.primary"))
        #expect(KColor.menuFillToken.source == .matched("bg.panel", opacity: 0.97))
        #expect(KColor.wheelDiskCentreToken.source == .matched("dial.knob.edge"))
        #expect(KColor.systemizeRadioOffToken.source == .matched("track.scale.major"))
    }

    /// Screen 45 draws the strength ruler's ticks and screen 45 the palette tags in light.
    @Test func rulerTicksAndTagsUseTheirDrawnLightValues() {
        #expect(KColor.rulerTickMajorToken.light == RGBA(0x9a9ca1))
        #expect(KColor.rulerTickMidToken.light == RGBA(0xc4c6ca))
        #expect(KColor.rulerTickMinorToken.light == RGBA(0xdcdce0))
        #expect(KColor.iterateTagFillToken.light == RGBA(0xefeff1))
        #expect(KColor.iterateTagBorderToken.light == RGBA(0xe4e4e7))
    }

    // MARK: b) No colour literal outside the design system

    static let appRoot = AppSource.root.appendingPathComponent("App")

    /// Hex in a string, RGBA built from numbers, Color/NSColor/CGColor from numbers, and the named white and black.
    static let literalPatterns = [
        ##""#[0-9a-fA-F]{3,8}""##,
        #"RGBA\(\s*0x"#,
        #"RGBA\(\s*r:\s*[0-9]"#,
        #"\bColor\(\s*(red|white|hue):\s*[0-9.]"#,
        #"NSColor\(\s*(srgbRed|red|white|calibratedRed|calibratedWhite|deviceRed|deviceWhite|displayP3Red):\s*[0-9.]"#,
        #"CGColor\(\s*(red|srgbRed|gray):\s*[0-9.]"#,
        #"\b(Color|NSColor|CGColor)\.(white|black|gray|red|green|blue|yellow|orange|purple|pink)\b"#,
        #"(?<![A-Za-z0-9_])\.(white|black)\b"#,
    ]

    /// The design system holds every colour (Colors.swift, its gradients, wheels and gallery).
    static let allowList = ["DesignSystem/"]

    static func violations(in text: String) -> [String] {
        let patterns = literalPatterns.map { try! NSRegularExpression(pattern: $0) }
        var out = [String]()
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("//") { continue }
            let code = line.range(of: " // ").map { String(line[..<$0.lowerBound]) } ?? line
            let range = NSRange(code.startIndex..., in: code)
            if patterns.contains(where: { $0.firstMatch(in: code, range: range) != nil }) { out.append(trimmed) }
        }
        return out
    }

    @Test func theScanCatchesEveryKindOfLiteral() {
        for bad in ["let a = OKLCH(hex: \"#1f40b6\")", "RGBA(0x0b0b0c)", "RGBA(r: 11, g: 11, b: 12, a: 0.8)",
                    "Color(red: 0.1, green: 0.2, blue: 0.3)", "Color(white: 0.5)", "NSColor(white: 0, alpha: 1)",
                    "x.fill(Color.black)", "flag ? .white : KColor.bgWindow", ".init(color: .black, location: 1)"] {
            #expect(Self.violations(in: bad).count == 1, "\(bad)")
        }
        for fine in ["/// \"#1f40b6\": the seed", "RGBA(v).color", "return \"Color(red: \\(v[0]))\"", "Color.clear",
                     "KColor.textPrimary.opacity(0.5)", "case .light: .aqua"] {
            #expect(Self.violations(in: fine).isEmpty, "\(fine)")
        }
    }

    @Test func noColourLiteralLivesOutsideTheDesignSystem() throws {
        let files = try #require(FileManager.default.enumerator(at: Self.appRoot, includingPropertiesForKeys: nil))
        var scanned = 0, found = [String]()
        for case let url as URL in files where url.pathExtension == "swift" {
            let relative = String(url.path.dropFirst(Self.appRoot.path.count + 1))
            if Self.allowList.contains(where: { relative.hasPrefix($0) }) { continue }
            scanned += 1
            found += Self.violations(in: try String(contentsOf: url, encoding: .utf8)).map { "\(relative): \($0)" }
        }
        #expect(scanned > 50)
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")
    }

    // MARK: Moved colours

    @Test func coloursMovedIntoTheDesignSystemKeepTheirValues() {
        #expect(KColor.systemizeAnchorDotToken.dark == RGBA(0xffffff) && KColor.systemizeAnchorDotToken.light == RGBA(0xffffff))
        #expect(KColor.startRingMaskToken.dark == RGBA(0x000000) && KColor.startRingMaskToken.light == RGBA(0x000000))
        #expect(KColor.exampleSeedHex == "#1f40b6")
        #expect(SeedDoorModel.exampleSeed == OKLCH(hex: "#1f40b6")!)
    }
}
