import Foundation
import KoppsaColor
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// The tone picker's two tabs (doc 10 3.2): Palette's wider shifts with Hue, and Custom's fixed colours. Model and
/// logic tests only: no window opens and nothing is drawn.
@MainActor @Suite(.serialized) struct WallpaperCustomToneTests {
    static func close(_ a: OKLCH, _ b: OKLCH, _ tolerance: Double = 0.002) -> Bool {
        let x = a.lab, y = b.lab
        return abs(x.L - y.L) < tolerance && abs(x.a - y.a) < tolerance && abs(x.b - y.b) < tolerance
    }

    @Test func switchingTabsChangesNothing() async throws {
        let (env, _, model, editor) = try await WallpaperHandlesTests.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        editor.setSelection([.point(5)])
        let before = editor.recipe
        let colour = try #require(editor.resolvedColour(of: .point(5)))
        let steps = editor.undoStack.count
        editor.openTonePicker(.preview)
        #expect(editor.tonePickerTab == .palette, "a palette slot opens on Palette")
        editor.tonePickerTab = .custom
        // Custom starts from the colour the element draws with: nothing jumps.
        #expect(editor.customColour == colour)
        editor.tonePickerTab = .palette
        editor.tonePickerTab = .custom
        editor.closeTonePicker()
        #expect(editor.recipe == before && editor.undoStack.count == steps && !editor.canRedo)

        // With mix and adjustments, Custom starts from the resolved colour, and its first edit keeps the rest.
        editor.openTonePicker(.preview)
        let table = try #require(editor.toneTable)
        editor.editPaletteTones {
            $0.mix = .init(tone: table.entries[0].id, lightness: table.entries[0].lab.L, amount: 0.4)
            $0.lightnessShift = 0.1
            $0.hueShift = 30
        }
        let adjusted = try #require(editor.resolvedColour(of: .point(5)))
        editor.tonePickerTab = .custom
        #expect(editor.customColour == adjusted)
        editor.editCustom { _ in }
        #expect(editor.selectedTones.first?.isCustom == true)
        #expect(Self.close(try #require(editor.resolvedColour(of: .point(5))), adjusted, 1e-9))
        editor.closeTonePicker()
        // It reopens on Custom.
        editor.openTonePicker(.preview)
        #expect(editor.tonePickerTab == .custom)
        editor.closeTonePicker()
    }

    @Test func customEditsHistoryAndTheNumberKeys() async throws {
        let (env, _, model, editor) = try await WallpaperHandlesTests.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let table = try #require(editor.toneTable)
        editor.setSelection([.point(2), .point(7)])
        let original = editor.recipe
        let first = try #require(editor.resolvedColour(of: .point(2)))
        let steps = editor.undoStack.count

        // One gesture: a Palette shift, a tab switch, Custom edits, a tab switch, then close: one step.
        editor.openTonePicker(.preview)
        editor.editPaletteTones { $0.lightnessShift = -0.05 }
        editor.tonePickerTab = .custom
        editor.editCustom { $0.L = 0.4 }
        editor.editCustom { $0.C = 0.1 }
        editor.editCustom { $0.h = 300 }
        editor.setCustomOpacity(0.6)
        editor.tonePickerTab = .palette
        editor.closeTonePicker()
        #expect(editor.undoStack.count == steps + 1)
        // Several selected: all take the colour, opacity included.
        let refs = editor.selectedTones
        #expect(refs.count == 2 && refs.allSatisfy { $0.custom == OKLCH(L: 0.4, C: 0.1, h: 300) && $0.opacity == 0.6 })
        #expect(first != OKLCH(L: 0.4, C: 0.1, h: 300))
        let custom = editor.recipe
        editor.undo()
        #expect(editor.recipe == original)
        editor.redo()
        #expect(editor.recipe == custom)

        // Custom shows the first selected element's colour.
        editor.setSelection([.point(9), .point(2)])
        editor.openTonePicker(.preview)
        #expect(editor.customColour == editor.resolvedColour(of: .point(9)))
        editor.closeTonePicker()

        // 1 to 9 from Custom: that palette tone, back on Palette, one step.
        editor.setSelection([.point(2), .point(7)])
        editor.openTonePicker(.preview)
        #expect(editor.tonePickerTab == .custom)
        let n = editor.undoStack.count
        #expect(WallpaperTonePickerPanelContent.key(KeyEquivalent("2"), characters: "2", modifiers: [], editor) == .handled)
        #expect(editor.tonePickerTab == .palette)
        #expect(editor.selectedTones.allSatisfy { !$0.isCustom && $0.tone == table.entries[1].id })
        editor.closeTonePicker()
        #expect(editor.undoStack.count == n + 1)
        editor.undo()
        #expect(editor.recipe == custom)
    }

    @Test func backToPaletteToneAndPaletteEditsOnACustomSlot() async throws {
        let (env, _, model, editor) = try await WallpaperHandlesTests.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let table = try #require(editor.toneTable)
        editor.setSelection([.point(4)])
        editor.openTonePicker(.preview)
        // A colour just off the third tone comes back to it, with no adjustments.
        var near = OKLCH(table.entries[2].lab)
        near.L += 0.01
        editor.editCustom { $0 = near }
        editor.setCustomOpacity(0.5)
        editor.backToPaletteTone()
        #expect(editor.tonePickerTab == .palette)
        let back = try #require(editor.selectedTones.first)
        #expect(back.tone == table.entries[2].id && !back.isCustom && !back.isAdjusted && back.opacity == 1)
        // A Palette tab change on a custom slot starts from its nearest tone.
        editor.editCustom { $0 = near }
        editor.editPaletteTones { $0.lightnessShift = 0.2 }
        let shifted = try #require(editor.selectedTones.first)
        #expect(!shifted.isCustom && shifted.tone == table.entries[2].id && shifted.lightnessShift == 0.2)
        editor.closeTonePicker()
    }

    @Test func theColourFieldReadsEachFormat() async throws {
        let (env, _, model, editor) = try await WallpaperHandlesTests.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        editor.setSelection([.point(3)])
        editor.openTonePicker(.preview)
        let blue = try #require(OKLCH(hex: "#3a7bd5"))
        for text in ["#3a7bd5", "3A7BD5", "  #3a7bd5\n", "rgb(58, 123, 213)", "rgb(58 123 213 / 50%)",
                     "hsl(214.8, 64.8%, 53.1%)", "oklch(\(blue.L) \(blue.C) \(blue.h))",
                     "oklch(\(blue.L * 100)% \(blue.C) \(blue.h)deg)"] {
            editor.editCustom { $0 = OKLCH(L: 0.2, C: 0, h: 0) }
            #expect(editor.setCustom(text: text), "\(text)")
            let got = try #require(editor.selectedTones.first?.custom)
            #expect(Self.close(got, blue, 0.004), "\(text): \(got)")
        }
        #expect(editor.setCustom(text: "rebeccapurple"))
        #expect(Self.close(try #require(editor.selectedTones.first?.custom), try #require(OKLCH(hex: "#663399"))))
        // Not a colour: false, and the colour stays.
        let kept = editor.recipe
        for text in ["", "blue-ish", "#12", "rgb(1, 2)", "oklch(0.5)", "hsl(nope)"] {
            #expect(!editor.setCustom(text: text), "\(text)")
            #expect(editor.recipe == kept)
        }
        editor.closeTonePicker()
        // The field is marked while its text is not a colour.
        let view = try String(contentsOf: AppSource.root.appendingPathComponent("App/Wallpapers/WallpaperTonePicker.swift"),
                              encoding: .utf8)
        #expect(view.contains("invalid ? KColor.dangerText : KColor.swatchStroke"))
        #expect(view.contains("SeedColourParser") == false && view.contains("editor.setCustom(text: text)"))
        #expect(view.contains("ImageDoorModel.sample()"), "the loupe")
    }

    @Test func marksNamesAndVoiceOver() {
        let id = UUID()
        let plain = ToneRef(tone: id, lightness: 0.5)
        var adjusted = plain
        adjusted.hueShift = 20
        let custom = plain.customised(OKLCH(L: 0.62, C: 0.14, h: 250))
        #expect(WallpaperToneMark.Kind(plain) == nil && WallpaperToneMark.Kind(nil) == nil)
        #expect(WallpaperToneMark.Kind(adjusted) == .adjusted)
        #expect(WallpaperToneMark.Kind(custom) == .custom)
        #expect(KMetrics.Wallpaper.toneMark == 4)
        #expect(WallpaperToneNames.name(custom, nil) == "Custom colour")
        #expect(WallpaperToneNames.suffix([custom]) == nil)
        #expect(WallpaperToneNames.suffix([adjusted]) == "· adjusted")
        #expect(WallpaperAccessibility.tone(custom, nil) == "custom colour, L 0.62, C 0.140, H 250")
        #expect(WallpaperTonePicker.neutralHint == "This tone has almost no hue; use Custom")
    }

    @Test func gamutEdgesFallWhereTheColourLeavesTheGamut() {
        // Lightness across a vivid green: it is outside sRGB in the middle, and P3 holds more of it.
        let edges = KGamutEdge.edges { OKLCH(L: $0, C: 0.2, h: 145) }
        let srgb = edges.filter { $0.gamut == .sRGB }, p3 = edges.filter { $0.gamut == .displayP3 }
        #expect(!srgb.isEmpty && !p3.isEmpty)
        for e in edges {
            let before = OKLCH(L: e.fraction - 0.002, C: 0.2, h: 145).isInGamut(e.gamut)
            let after = OKLCH(L: e.fraction + 0.002, C: 0.2, h: 145).isInGamut(e.gamut)
            #expect(before != after, "\(e)")
        }
        // A grey never leaves sRGB.
        #expect(KGamutEdge.edges { OKLCH(L: $0, C: 0, h: 0) }.isEmpty)
        #expect(KGamutEdge.description([KGamutEdge(fraction: 0.62, gamut: .sRGB)]) == "sRGB edge at 62%")
    }
}
