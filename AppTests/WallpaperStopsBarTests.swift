import AppKit
import Foundation
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// The stops bar's snapshot (`WallpaperStopsBarLayout`). The bar crashed in
/// `diamonds(_:)` with Tiles open: leaving the gradient pattern made `sequenceKind` nil, the bar fell back to stops
/// and read chip positions (none) by the stops' indices (four). Logic and source tests only: nothing is put on
/// screen, and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct WallpaperStopsBarTests {
    typealias W = WallpaperTests
    typealias L = WallpaperStopsBarLayout

    /// The layout agrees with the recipe it was built from, whatever the count: every segment joins two
    /// neighbouring stops that exist, every chip is an element of the recipe.
    static func check(_ r: WallpaperRecipe, _ step: String, sourceLocation: SourceLocation = #_sourceLocation) {
        let layout = L(r)
        switch r.sequenceKind {
        case .stops:
            let stops = r.stops
            #expect(layout.chips.map(\.id) == stops.indices.map { .stop($0) }, "\(step)", sourceLocation: sourceLocation)
            #expect(layout.segments.count == max(stops.count - 1, 0), "\(step)", sourceLocation: sourceLocation)
            for s in layout.segments {
                #expect(stops.indices.contains(s.left.index) && s.right.index == s.left.index + 1
                        && stops.indices.contains(s.right.index), "\(step)", sourceLocation: sourceLocation)
                #expect(s.diamond >= min(s.leftPosition, s.rightPosition) - 1e-9
                        && s.diamond <= max(s.leftPosition, s.rightPosition) + 1e-9, "\(step)", sourceLocation: sourceLocation)
            }
        case .elements:
            #expect(layout.chips.map(\.id) == r.elements && layout.segments.isEmpty, "\(step)", sourceLocation: sourceLocation)
        case nil:
            #expect(layout.chips.isEmpty && layout.segments.isEmpty, "\(step)", sourceLocation: sourceLocation)
        }
        #expect(WallpaperStopsBar.positions(r) == layout.chips.map(\.position), "\(step)", sourceLocation: sourceLocation)
    }

    /// A drag or a menu that started on the old layout finds its segment in the new one by key, or finds nothing.
    static func carriesOver(from old: L, to r: WallpaperRecipe, _ step: String,
                            sourceLocation: SourceLocation = #_sourceLocation) {
        let new = L(r)
        for s in old.segments {
            if let found = new.segments.first(where: { $0.id == s.id }) {
                #expect(r.stops.indices.contains(found.right.index), "\(step)", sourceLocation: sourceLocation)
            }
        }
        for c in old.chips where new.chips.contains(where: { $0.id == c.id }) {
            #expect(r.elements.contains(c.id), "\(step)", sourceLocation: sourceLocation)
        }
    }

    static func stops(_ n: Int) -> [GradientStop] {
        let tone = ToneRef(tone: UUID(), lightness: 0.5)
        return (0..<n).map { GradientStop(position: n > 1 ? Double($0) / Double(n - 1) : 0.5, tone: tone, midpoint: 0.4) }
    }

    // MARK: The snapshot is total

    @Test func theLayoutIsTotalForEveryCount() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await W.editing(env)
        for form in [WallpaperForm.linear, .tiles] {
            editor.switchForm(form)
            if form == .tiles { editor.apply { $0.editTiles { $0.pattern = .gradient } } }
            for n in 0...WallpaperRange.maxStops {
                var r = editor.recipe
                r.editStops { $0 = Self.stops(n) }
                Self.check(r, "\(form) with \(n) stops")
                let layout = L(r)
                #expect(layout.segments.count == max(n - 1, 0))
                if n < 2 { #expect(layout.segments.isEmpty, "no diamonds for \(n) stops") }
                #expect(layout.segment(at: 0.5) == nil || n >= 2)
            }
        }
        // The pure builder: none for an empty or one-stop list.
        #expect(L.segments([]).isEmpty && L.segments(Self.stops(1)).isEmpty && L.segments(Self.stops(2)).count == 1)
    }

    // MARK: Every path that changes the count while the bar is shown

    @Test func everyPathThatChangesTheStopsKeepsTheBarInStep() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await W.editing(env)
        let other = try await env.palettes.load(try await W.palette(env, 1))
        let describe = editor.describe
        describe.describer = WallpaperWordsDescriber()
        describe.markDelay = 0

        for form in [WallpaperForm.linear, .tiles] {
            func start() {
                editor.switchForm(form)
                if form == .tiles { editor.apply { $0.editTiles { $0.pattern = .gradient } } }
            }
            start()
            var steps: [(String, () async -> Void)] = [
                ("add", { editor.addOnBar(at: 0.37); editor.addOnBar(at: 0.81) }),
                ("remove", { editor.setSelection([.stop(1)]); editor.removeSelection() }),
                ("drag off the bar", { editor.tearOff(.stop(0)) }),
                ("reverse", { editor.setSelection([.stop(9)]); editor.reverseSequence() }),
                ("distribute", { editor.distributeStops() }),
                ("shuffle tones", { editor.shuffleTones() }),
                ("shuffle", { editor.shuffle() }),
                ("undo", { editor.undo() }),
                ("redo", { editor.redo() }),
                ("palette change", { editor.changePalette(to: other) }),
                ("form switch away", { editor.switchForm(.mesh) }),
                ("undo the switch", { editor.undo() }),
                ("form switch to Bands", { editor.switchForm(.bands) }),
                ("back", { start() }),
                ("Describe it", {
                    describe.open()
                    describe.textChanged("a soft linear glow, grainy")
                    await describe.markTask?.value
                    describe.submit()
                    await describe.settle()
                    describe.close()
                }),
                ("back again", { start() }),
                ("drag a stop", { editor.dragStop(0, to: 0.9); editor.endBarDrag() }),
                ("easing on a gone segment", { editor.setEasing(40, .hard) }),
                ("midpoint on a gone segment", { editor.dragMidpoint(40, to: 0.3); editor.endBarDrag() }),
            ]
            if form == .tiles {
                steps.append(("leave the gradient pattern", { editor.apply { $0.editTiles { $0.pattern = .checker } } }))
                steps.append(("undo to the gradient", { editor.undo() }))
            }
            for (name, step) in steps {
                let old = L(editor.recipe, selection: editor.selection)
                await step()
                Self.check(editor.recipe, "\(form): \(name)")
                Self.carriesOver(from: old, to: editor.recipe, "\(form): \(name)")
                // The tone picker over the bar finds its chip by key or falls back to the middle.
                if let p = editor.primary, let chip = L(editor.recipe).chips.first(where: { $0.id == p }) {
                    #expect(editor.recipe.elements.contains(chip.id))
                }
            }
        }
    }

    // MARK: The crash

    @Test func tilesLeavingTheGradientPatternDrawsAnEmptyBar() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await W.editing(env)
        editor.switchForm(.tiles)
        editor.apply { $0.editTiles { $0.pattern = .gradient } }
        editor.addOnBar(at: 0.5)
        let shown = L(editor.recipe, selection: editor.selection)
        #expect(shown.kind == .stops && shown.chips.count >= 3 && shown.segments.count == shown.chips.count - 1)

        // The frame SwiftUI draws before it removes the bar: the pattern changed, the stops are still there.
        editor.apply { $0.editTiles { $0.pattern = .random } }
        let r = editor.recipe
        #expect(r.sequenceKind == nil && !r.hasStopsBar)
        #expect(r.stops.count == shown.chips.count, "Tiles keeps its stops when the pattern changes")
        let after = L(r, selection: editor.selection)
        // Before the fix the bar took this as stops (`sequenceKind ?? .stops`), drew a diamond per stop and read
        // its x from the chip positions, which were empty: xs[0], out of range.
        #expect(after.kind == nil && after.chips.isEmpty && after.segments.isEmpty)
        #expect(WallpaperStopsBar.positions(r).isEmpty)
        Self.check(r, "Tiles, pattern random")

        // And back, by undo: the bar comes back whole.
        editor.undo()
        Self.check(editor.recipe, "Tiles, gradient again")
        #expect(L(editor.recipe).segments.count == shown.segments.count)

        // The view never indexes the live recipe in a ForEach: it walks the layout's values by key.
        let view = try String(contentsOf: AppSource.root.appendingPathComponent("App/Wallpapers/WallpaperStopsBar.swift"),
                              encoding: .utf8)
        #expect(!view.contains("id: \\.offset") && !view.contains("indices.dropLast()") && !view.contains("xs["))
        #expect(view.contains("ForEach(layout.segments)") && view.contains("ForEach(layout.chips)"))
    }
}
