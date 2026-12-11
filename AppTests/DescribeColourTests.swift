import Foundation
import KoppsaEngine
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Describe it: colour requests. Each request visibly changes the recipe and says what changed, on a wallpaper that
/// follows its palette and on one with its own (custom) tones; the palette never changes; each request is one undo
/// step; requests the word list reads in full never call the model. A fake model only: no window, no on-device model,
/// and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct DescribeColourTests {
    typealias W = WallpaperTests
    typealias D = WallpaperDescribeTests

    /// Counts its calls and answers nothing.
    actor CountingModel: WallpaperIntentModel {
        private(set) var calls = 0
        func fill(text: String, toneNames: [String], words: [String]) async throws -> WallpaperModelFields {
            calls += 1
            return WallpaperModelFields()
        }
    }

    static let requests: [(text: String, line: String)] = [
        ("make this purple and blue tones", "Tones set to purple and blue."),
        ("purple and blue", "Tones set to purple and blue."),
        ("teal", "Tones set to teal."),
        ("warm orange and pink", "Tones set to warm orange and pink."),
        ("warmer", "Warmer."),
        ("cooler", "Cooler."),
        ("darker", "Darker."),
        ("lighter", "Lighter."),
        ("softer", "Softer."),
        ("more contrast", "More contrast."),
        ("muted", "Muted."),
    ]

    /// The colour requests (they make every slot custom).
    static let colourRequests: Set<String> = ["make this purple and blue tones", "purple and blue", "teal",
                                              "warm orange and pink"]

    /// A wallpaper with its own tones: every slot custom, rose and mint.
    static func customTones(_ editor: WallpaperEditorModel) throws -> WallpaperRecipe {
        let palette = try #require(editor.formPalette)
        let intent = WallpaperIntent(colours: [try #require(WallpaperColours.colour("rose")),
                                               try #require(WallpaperColours.colour("mint"))])
        return try IntentMapper.apply(intent, to: editor.recipe, palette: palette)
    }

    private func run(custom: Bool) async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        let counting = CountingModel()
        d.describer = WallpaperHybridDescriber(model: counting)
        let palette = editor.palette
        let base = custom ? try Self.customTones(editor) : editor.recipe
        let baseSlots = IntentMapper.slots(base.formParams)
        let allCustom = baseSlots.allSatisfy(\.isCustom), noneCustom = !baseSlots.contains(where: \.isCustom)
        #expect(custom ? allCustom : noneCustom)

        for request in Self.requests {
            d.close()
            editor.apply { $0 = base }
            let steps = editor.undoStack.count
            d.open()
            await D.type(d, request.text)
            d.submit()
            await d.settle()
            let label = "\(custom ? "custom" : "palette"): \(request.text)"
            #expect(d.failure == nil, "\(label): \(String(describing: d.failure))")
            #expect(d.applied?.summary == request.line, "\(label): \(d.applied?.summary ?? "nothing")")
            #expect(editor.recipe != base, "\(label): the recipe changes")
            #expect(editor.undoStack.count == steps + 1, "\(label): one undo step")
            #expect(editor.palette == palette, "\(label): the palette never changes")
            let slots = IntentMapper.slots(editor.recipe.formParams)
            if Self.colourRequests.contains(request.text) || custom {
                let customTones = slots.allSatisfy { $0.isCustom }
                #expect(customTones, "\(label): custom tones")
                for slot in slots {
                    let c = try #require(slot.custom)
                    #expect(c.isInGamut(.displayP3), "\(label): inside Display P3")
                }
            } else {
                let following = !slots.contains(where: \.isCustom)
                #expect(following, "\(label): it keeps following the palette")
            }
        }
        #expect(await counting.calls == 0, "word-list requests never call the model")
    }

    @Test func onAPaletteFollowingWallpaper() async throws { try await run(custom: false) }

    @Test func onACustomToneWallpaper() async throws { try await run(custom: true) }

    @Test func colourKeepsEachSlotsLightnessAndTheNamedOrder() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        let palette = try #require(editor.formPalette)
        let table = try ToneTable(recipe: editor.recipe, palette: palette)
        let before = IntentMapper.slots(editor.recipe.formParams).map { table.unmapped($0).L }
        d.open()
        await D.type(d, "purple and blue")
        d.submit()
        await d.settle()
        let after = IntentMapper.slots(editor.recipe.formParams).compactMap(\.custom)
        #expect(after.count == before.count)
        for (l, c) in zip(before, after) { #expect(abs(l - c.L) < 1e-6, "the slot keeps its lightness") }
        // Purple first, blue after.
        let purple = try #require(WallpaperColours.names["purple"]).hue
        let blue = try #require(WallpaperColours.names["blue"]).hue
        #expect(after.first.map { abs($0.h - purple) < 1 || $0.C < 0.001 } == true)
        #expect(after.last.map { abs($0.h - blue) < 1 || $0.C < 0.001 } == true)
    }

    @Test func theModelOnlyForWhatTheWordListCannotRead() async throws {
        let counting = CountingModel()
        let describer = WallpaperHybridDescriber(model: counting)
        _ = await describer.interpret("purple and blue", tones: [])
        _ = await describer.interpret("darker and softer", tones: [])
        #expect(await counting.calls == 0)
        _ = await describer.interpret("like a sunset over lavender fields by the sea", tones: [])
        #expect(await counting.calls == 1, "words the list does not know go to the model")
        // And the model may name colours and changes.
        let fields = WallpaperModelFields(colours: ["purple", "nonsense"], adjustments: ["warmer", "louder"])
        let intent = WallpaperHybridDescriber.checked(fields, tones: [], textWords: [])
        #expect(intent.colours.map(\.name) == ["purple"] && intent.adjust == WallpaperIntent.Adjust(warmth: 1))
    }

    @Test func theLines() {
        func line(_ text: String) -> String {
            IntentMapper.summary(WallpaperWords.shared.parse(text).intent, tones: [])
        }
        #expect(line("darker and softer") == "Darker and softer.")
        #expect(line("pink and gold") == "Tones set to pink and gold.")
        #expect(line("more colourful") == "More colourful.")
        #expect(WallpaperDescribeModel.Failure.nothing.message == "Couldn’t make a wallpaper from that. Try other words.")
    }

    @Test func theSameRequestAgainAddsNoUndoStep() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, model, editor, d) = try await D.describing(env)
        defer { _ = model }
        d.open()
        await D.type(d, "teal")
        d.submit()
        await d.settle()
        #expect(d.applied != nil)
        let steps = editor.undoStack.count
        await D.type(d, "teal ")
        d.submit()
        await d.settle()
        #expect(d.applied != nil && editor.undoStack.count == steps, "the same colours again: no new undo step")
    }
}
