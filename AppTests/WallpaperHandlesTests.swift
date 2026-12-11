import AppKit
import Foundation
import KoppsaEngine
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// K3b: the handles on the preview (doc 10 3.1; screen 73), the Selection card, the tone picker (3.2; 84) and the
/// stops bar (3.3; 74 to 83). Everything runs on the editor's model and offscreen views; no window is opened.
@MainActor @Suite(.serialized) struct WallpaperHandlesTests {
    typealias M = KMetrics.Wallpaper
    /// The preview's size in the tests: screen 73's.
    static let preview = CGSize(width: 727, height: 470)

    /// A window editing a new Mesh. The window holds its wallpapers model weakly, so the test keeps `model`.
    static func editing() async throws -> (WallpaperTests.Env, PaletteSession, WallpapersModel, WallpaperEditorModel) {
        let env = try await WallpaperTests.env()
        let (session, model, editor) = try await WallpaperTests.editing(env)
        return (env, session, model, editor)
    }

    static func near(_ a: CGPoint, _ b: CGPoint, _ tolerance: CGFloat = 0.5) -> Bool {
        hypot(a.x - b.x, a.y - b.y) <= tolerance
    }

    // MARK: Working space and view points

    @Test func workingToViewRoundTripsWithRotationAndZoom() {
        for window in WallpaperTests.windows {
            let display = WallpaperSize(width: Int(window.width), height: Int(window.height))
            for rotation in [0.0, 30, 135, 200, 359] {
                for zoom in [0.5, 1, 1.7, 3] {
                    var finish = Finish()
                    finish.rotation = rotation
                    finish.zoom = zoom
                    let map = WallpaperViewMap(display: display, view: window, finish: finish)
                    for x in stride(from: 0.0, through: window.width, by: window.width / 7) {
                        for y in stride(from: 0.0, through: window.height, by: window.height / 5) {
                            let p = CGPoint(x: x, y: y)
                            let back = map.view(map.working(p))
                            #expect(Self.near(back, p), "\(window) r\(rotation) z\(zoom): \(p) -> \(back)")
                        }
                    }
                    // And from the working square: the centre stays the centre whatever the rotation and zoom.
                    #expect(Self.near(map.view(WorkingPoint(x: 0.5, y: 0.5)), map.centre))
                }
            }
        }
    }

    // MARK: Mesh

    @Test func meshEdgePointsSlideAlongTheirEdgeAndCornersStay() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let size = Self.preview
        let m = try #require(editor.recipe.mesh)
        // Column 1 on the top edge, column 0 of row 1 on the left edge, the top left corner.
        for (i, fixedX, fixedY) in [(1, false, true), (4, true, false), (0, true, true)] {
            let before = editor.recipe
            let was = m.points[i].position
            editor.select(.point(i))
            editor.beginDrag()
            editor.dragSelection(by: CGVector(dx: 31, dy: 23), snap: false, size: size)
            editor.endDrag()
            let now = try #require(editor.recipe.mesh?.points[i].position)
            if fixedY { #expect(now.y == was.y, "point \(i) left its edge") } else { #expect(now.y != was.y) }
            if fixedX { #expect(now.x == was.x, "point \(i) left its edge") } else { #expect(now.x != was.x) }
            if fixedX && fixedY { #expect(editor.recipe == before, "a corner moved") }
        }
        // An interior point moves by what the drag moved on the preview.
        let ctx = try #require(editor.handleContext(size))
        let from = try #require(MeshHandles().position(of: .point(5), ctx))
        editor.select(.point(5))
        editor.beginDrag()
        editor.dragSelection(by: CGVector(dx: 40, dy: -12), snap: false, size: size)
        editor.endDrag()
        let ctxAfter = try #require(editor.handleContext(size))
        let to = try #require(MeshHandles().position(of: .point(5), ctxAfter))
        #expect(Self.near(to, CGPoint(x: from.x + 40, y: from.y - 12)))
    }

    @Test func tangentKnobsTurnAndStretchTheTangentAndMirror() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let size = Self.preview
        let i = 5
        editor.select(.point(i))
        let handles = MeshHandles()
        let ctx = try #require(editor.handleContext(size))
        let m = try #require(editor.recipe.mesh)
        let centre = try #require(handles.position(of: .point(i), ctx))
        let (plus, _) = try #require(handles.tangentEnds(i, m, editor.recipe.seed, ctx.map))
        // The forward knob turned 30° clockwise on screen (y down) and pulled out to 1.5 times.
        let v = CGVector(dx: plus.x - centre.x, dy: plus.y - centre.y)
        let a = 30.0 * .pi / 180
        let target = CGPoint(x: centre.x + 1.5 * (v.dx * cos(a) - v.dy * sin(a)),
                             y: centre.y + 1.5 * (v.dx * sin(a) + v.dy * cos(a)))
        editor.beginDrag()
        editor.dragKnob(.tangent(point: i, sign: 1), to: target, size: size)
        editor.endDrag()
        let p = try #require(editor.recipe.mesh?.points[i])
        #expect(abs(p.tangentAngle - 30) < 0.5, "angle \(p.tangentAngle)")
        #expect(abs(p.tangentLength - 1.5) < 0.02, "length \(p.tangentLength)")
        #expect(editor.undoStack.count == 1)
        // The two knobs stay mirrored about the point, the forward one where it was dragged.
        let m2 = try #require(editor.recipe.mesh)
        let ctx2 = try #require(editor.handleContext(size))
        let (p2, n2) = try #require(handles.tangentEnds(i, m2, editor.recipe.seed, ctx2.map))
        #expect(Self.near(p2, target, 1))
        #expect(Self.near(CGPoint(x: (p2.x + n2.x) / 2, y: (p2.y + n2.y) / 2), centre, 0.01))
        // Dragging the back knob the same way round gives the same tangent.
        let back = CGPoint(x: 2 * centre.x - target.x, y: 2 * centre.y - target.y)
        editor.beginDrag()
        editor.dragKnob(.tangent(point: i, sign: -1), to: back, size: size)
        editor.endDrag()
        #expect(abs((editor.recipe.mesh?.points[i].tangentAngle ?? 0) - 30) < 0.5)
        // Corners have no tangent knobs.
        #expect(handles.tangentEnds(0, m2, editor.recipe.seed, ctx2.map) == nil)
        // The spread knob sets the spread from its distance (0.12 of the long side per unit).
        let r = 1.35 * M.spreadRingPerUnit * size.width
        editor.beginDrag()
        editor.dragKnob(.spread(point: i), to: CGPoint(x: centre.x + r, y: centre.y), size: size)
        editor.endDrag()
        #expect(abs((editor.recipe.mesh?.points[i].spread ?? 0) - 1.35) < 0.01)
    }

    @Test func optionClickOnAGridLineAddsAColumnOrARow() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let size = Self.preview
        let handles = MeshHandles()
        let m = try #require(editor.recipe.mesh)
        let ctx = try #require(editor.handleContext(size))
        let segments = MeshGrid.segments(m, seed: editor.recipe.seed)
        // Half way along row 1 between columns 1 and 2: a new column there.
        let row = try #require(segments.first { $0.horizontal && $0.line == 1 && $0.from == 1 })
        let p = ctx.map.view(row.points[8])
        let hit = try #require(handles.lineHit(p, ctx))
        #expect(hit.horizontal && hit.after == 1 && abs(hit.share - 0.5) < 0.05)
        editor.insertLine(hit)
        let wide = try #require(editor.recipe.mesh)
        #expect(wide.columns == 5 && wide.rows == 4 && editor.undoStack.count == 1)
        for r in 0..<4 {
            for c in 0..<4 {
                let old = m.points[m.index(column: c, row: r)]
                let new = wide.points[wide.index(column: c <= 1 ? c : c + 1, row: r)]
                #expect(old.tone == new.tone && old.spread == new.spread, "point \(c), \(r) kept")
            }
        }
        // Along column 0 between rows 2 and 3: a new row.
        let ctx2 = try #require(editor.handleContext(size))
        let column = try #require(MeshGrid.segments(wide, seed: editor.recipe.seed)
            .first { !$0.horizontal && $0.line == 2 && $0.from == 1 })
        let hit2 = try #require(handles.lineHit(ctx2.map.view(column.points[8]), ctx2))
        #expect(!hit2.horizontal && hit2.after == 1)
        editor.insertLine(hit2)
        #expect(editor.recipe.mesh?.rows == 5 && editor.undoStack.count == 2)
        // Never past six.
        var six = try #require(editor.recipe.mesh)
        six.columns = 6
        #expect(six.insertingColumn(after: 0, at: 0.5) == nil || wide.columns < 6)
    }

    @Test func severalSelectedPointsAreEditedTogether() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let targets: [WallpaperElement] = [.point(5), .point(6), .point(9)]
        // A box selects the points inside it.
        let ctx = try #require(editor.handleContext(Self.preview))
        let ps = targets.compactMap { MeshHandles().position(of: $0, ctx) }
        let box = CGRect(x: ps.map(\.x).min()! - 1, y: ps.map(\.y).min()! - 1,
                         width: ps.map(\.x).max()! - ps.map(\.x).min()! + 2, height: ps.map(\.y).max()! - ps.map(\.y).min()! + 2)
        #expect(Set(editor.elements(in: box, size: Self.preview)).isSuperset(of: targets))
        editor.setSelection(targets)
        #expect(WallpaperSelectionCard.title(editor.selection, editor.recipe) == "3 points")
        editor.scrollSelection(steps: 4, softness: false, ended: true)
        editor.scrollSelection(steps: 5, softness: true, ended: true)
        let table = try #require(editor.toneTable)
        editor.assignTone(position: 2)
        let pts = try #require(editor.recipe.mesh?.points)
        for case .point(let i) in targets {
            #expect(abs(pts[i].spread - 1.2) < 1e-9 && abs(pts[i].pinch - 0.4) < 1e-9, "point \(i)")
            #expect(pts[i].tone.tone == table.entries[1].id)
        }
        #expect(editor.undoStack.count == 3)
        // The card's shared values, and "mixed" once they differ.
        #expect(WallpaperSelectionCard.tangentText(targets.compactMap { e in pts[safe: e.index] }) == "0° · 1.00")
        editor.select(.point(6))
        editor.beginDrag()
        let c = try #require(editor.handleContext(Self.preview))
        let centre = try #require(MeshHandles().position(of: .point(6), c))
        editor.dragKnob(.tangent(point: 6, sign: 1), to: CGPoint(x: centre.x + 40, y: centre.y + 20), size: Self.preview)
        editor.endDrag()
        let pts2 = try #require(editor.recipe.mesh?.points)
        #expect(WallpaperSelectionCard.tangentText(targets.compactMap { e in pts2[safe: e.index] }) == "mixed")
        #expect(WallpaperSelectionCard.title([.point(6)], editor.recipe) == "Point, column 3, row 2")
        #expect(WallpaperSelectionCard.count([.point(6)], editor.recipe) == "7 of 16")
    }

    // MARK: One step per gesture, and redo

    /// Runs `gesture`, then checks it was one step and that undo and redo take it back and bring it back.
    static func oneStep(_ editor: WallpaperEditorModel, _ name: String, _ gesture: () -> Void) {
        let before = editor.recipe, steps = editor.undoStack.count
        gesture()
        let after = editor.recipe
        #expect(after != before, "\(name) changed nothing")
        #expect(editor.undoStack.count == steps + 1, "\(name): \(editor.undoStack.count - steps) steps")
        editor.undo()
        #expect(editor.recipe == before, "\(name): undo")
        editor.redo()
        #expect(editor.recipe == after, "\(name): redo")
    }

    @Test func everyGestureIsOneUndoStepAndRedoRestoresIt() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let size = Self.preview
        editor.requestPreview(points: size)
        // Mesh: drag, nudge, scroll, tone, line.
        editor.select(.point(5))
        Self.oneStep(editor, "drag") {
            editor.beginDrag()
            for k in 1...12 { editor.dragSelection(by: CGVector(dx: k * 3, dy: k), snap: false, size: size) }
            editor.endDrag()
        }
        Self.oneStep(editor, "nudge") {
            for _ in 0..<5 { editor.nudge(dx: 1, dy: 0) }
            editor.nudge(dx: 0, dy: 10)
            editor.commit()
        }
        Self.oneStep(editor, "scroll") {
            editor.scrollSelection(steps: 1, softness: false, ended: false)
            editor.scrollSelection(steps: 2, softness: false, ended: false)
            editor.scrollSelection(steps: 0, softness: false, ended: true)
        }
        Self.oneStep(editor, "tone change") {
            editor.openTonePicker(.preview)
            editor.assignTone(position: 3)
            editor.editTones { $0.lightnessShift = 0.05 }
            editor.editTones { $0.chromaScale = 1.2 }
            editor.closeTonePicker()
        }
        Self.oneStep(editor, "remove") {
            editor.select(.point(5))
            editor.removeSelection()
        }
        // Linear: stop drag, midpoint, add, remove, distribute, reverse, easing.
        editor.switchForm(.linear)
        editor.select(.stop(1))
        Self.oneStep(editor, "stop drag") {
            for x in stride(from: 0.3, through: 0.7, by: 0.05) { editor.dragStop(editor.primary?.index ?? 1, to: x) }
            editor.endBarDrag()
        }
        Self.oneStep(editor, "midpoint drag") {
            editor.dragMidpoint(0, to: 0.2)
            editor.dragMidpoint(0, to: 0.3)
            editor.endBarDrag()
        }
        Self.oneStep(editor, "add") { editor.addOnBar(at: 0.12) }
        Self.oneStep(editor, "remove stop") { editor.removeSelection() }
        Self.oneStep(editor, "reverse") { editor.reverseSequence() }
        Self.oneStep(editor, "distribute") { editor.distributeStops() }
        Self.oneStep(editor, "easing") { editor.setEasing(0, .hard) }
        // Bands: reorder.
        editor.switchForm(.bands)
        editor.select(.band(0))
        Self.oneStep(editor, "reorder") {
            editor.dragElement(.band(0), toSlot: 1)
            editor.dragElement(editor.primary ?? .band(1), toSlot: 3)
            editor.endBarDrag()
        }
        #expect(editor.primary == .band(3))
    }

    // MARK: Tone picker (84)

    @Test func theTonePickerAssignsMixesAndAdjustsWithinTheEngineRanges() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let table = try #require(editor.toneTable)
        editor.setSelection([.point(5), .point(10)])
        editor.openTonePicker(.preview)
        editor.assignTone(position: 4)
        editor.editTones { $0.mix = ToneRef.Mix(tone: table.entries[0].id, lightness: table.entries[0].lab.L, amount: 0.35) }
        editor.editTones { $0.lightnessShift = 0.4 }
        editor.editTones { $0.chromaScale = 3 }
        editor.editTones { $0.opacity = -1 }
        var refs = editor.selectedTones
        #expect(refs.count == 2)
        for r in refs {
            #expect(r.tone == table.entries[3].id)
            #expect(r.mix?.tone == table.entries[0].id && r.mix?.amount == 0.35)
            #expect(r.lightnessShift == WallpaperRange.lightnessShift.upperBound)
            #expect(r.chromaScale == WallpaperRange.chromaScale.upperBound)
            #expect(r.opacity == 0)
        }
        #expect(WallpaperToneNames.suffix(refs) == "· mixed, adjusted")
        editor.closeTonePicker()
        #expect(editor.undoStack.count == 1)
        // Reset to tone clears the mix and the adjustments, and keeps the tone.
        editor.openTonePicker(.preview)
        editor.editTones(WallpaperTonePicker.reset)
        editor.closeTonePicker()
        refs = editor.selectedTones
        #expect(refs.allSatisfy { !$0.isAdjusted && $0.tone == table.entries[3].id })
        #expect(WallpaperToneNames.suffix(refs) == nil)
        #expect(WallpaperToneNames.suffix([ToneRef(tone: UUID(), lightness: 0.5, mix: .init(tone: UUID(), lightness: 0.5, amount: 0.3))]) == "· mixed")
        #expect(WallpaperToneNames.suffix([ToneRef(tone: UUID(), lightness: 0.5, opacity: 0.5)]) == "· adjusted")
        // A slot holds a palette tone with its mix and shifts, or a custom colour (schema 2); these are palette slots.
        let fields = Set(Mirror(reflecting: refs[0]).children.compactMap(\.label))
        #expect(fields == ["tone", "lightness", "mix", "lightnessShift", "chromaScale", "hueShift", "opacity", "custom"])
        #expect(refs.allSatisfy { !$0.isCustom })
        let ids = Set(table.entries.map(\.id))
        for e in editor.recipe.elements {
            let r = try #require(editor.recipe.tone(of: e))
            #expect(ids.contains(r.tone) && (r.mix.map { ids.contains($0.tone) } ?? true))
        }
        // The tone picker's surface measures inside its drawn width.
        let size = NSHostingView(rootView: WallpaperTonePicker(editor: editor).environment(try WallpaperTests.services())
            .fixedSize()).fittingSize
        #expect(abs(size.width - M.pickerWidth) < 0.5)
    }

    // MARK: Stops bar (74 to 83)

    @Test func theStopsBarAddsRemovesMovesAndArranges() async throws {
        let (env, session, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        editor.switchForm(.linear)
        #expect(editor.recipe.sequenceKind == .stops)
        let n = editor.recipe.stops.count
        // Add: a stop with the colour already there, from the palette (a mix of the two neighbours).
        editor.addOnBar(at: 0.1)
        #expect(editor.recipe.stops.count == n + 1 && editor.primary == .stop(1))
        let added = try #require(editor.recipe.stops[safe: 1])
        #expect(abs(added.position - 0.1) < 1e-9 && added.tone.mix != nil)
        // Drag past its neighbours: it is re-sorted and stays selected.
        editor.dragStop(1, to: 0.6)
        editor.endBarDrag()
        let moved = try #require(editor.primary?.index)
        #expect(abs(editor.recipe.stops[moved].position - 0.6) < 1e-9)
        #expect(editor.recipe.stops.map(\.position) == editor.recipe.stops.map(\.position).sorted())
        // Midpoint: 10% to 90%.
        editor.dragMidpoint(0, to: 0.97)
        editor.endBarDrag()
        #expect(editor.recipe.stops[0].midpoint == 0.9)
        // Easing.
        editor.setEasing(2, .easeIn)
        #expect(editor.recipe.stops[2].easing == .easeIn)
        #expect(WallpaperSelectionCard.blendChoice(.easeIn) == .easeOut)
        // Reverse: positions mirrored, tones the other way, the segment's easing follows it (and flips).
        let before = editor.recipe.stops
        editor.reverseSequence()
        let after = editor.recipe.stops
        #expect(after.map(\.position) == before.reversed().map { 1 - $0.position })
        #expect(after.map(\.tone) == before.reversed().map(\.tone))
        let k = before.count - 1 - 2 - 1
        #expect(after[k].easing == .easeOut)
        // Distribute evenly.
        editor.distributeStops()
        let m = editor.recipe.stops.count
        #expect(editor.recipe.stops.map(\.position) == (0..<m).map { Double($0) / Double(m - 1) })
        // Keyboard: ← → select, ⌥→ moves the stop 1%.
        editor.select(.stop(2))
        editor.selectAdjacent(1)
        #expect(editor.primary == .stop(3))
        let x = editor.recipe.stops[3].position
        editor.nudgeStop(M.stopsNudge)
        #expect(abs(editor.recipe.stops[3].position - x - 0.01) < 1e-9)
        // ⌫ (K5a: the editor's own key) removes, never below two.
        let env2 = CommandEnvironment()
        for _ in 0..<WallpaperRange.maxStops where editor.recipe.stops.count > 2 {
            editor.select(.stop(0))
            CommandRouter.perform(.removeElements, session: session, env: env2)
        }
        #expect(editor.recipe.stops.count == 2, "⌫ in the editor")
        editor.select(.stop(0))
        #expect(!editor.canRemoveSelection)
        editor.removeSelection()
        #expect(editor.recipe.stops.count == 2)
        editor.tearOff(.stop(1))
        #expect(editor.recipe.stops.count == 2)
        // The strip samples the sequence.
        #expect(WallpaperStopsBar.strip(editor.recipe, table: editor.toneTable, samples: 50).count == 50)
        // Repeat: the form's options.
        #expect(WallpaperStopsBar.repeatOptions(editor.recipe)?.map(\.title) == ["None", "Repeat", "Mirror"])
    }

    @Test func elementSequencesReorderAddAndRemove() async throws {
        let (env, _, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        editor.switchForm(.stripes)
        #expect(editor.recipe.sequenceKind == .elements)
        let tones = editor.recipe.elements.compactMap { editor.recipe.tone(of: $0) }
        editor.select(.stripe(0))
        editor.dragElement(.stripe(0), toSlot: 2)
        editor.endBarDrag()
        let now = editor.recipe.elements.compactMap { editor.recipe.tone(of: $0) }
        #expect(now[2] == tones[0] && now[0] == tones[1] && editor.primary == .stripe(2))
        let count = editor.recipe.elements.count
        editor.addOnBar(at: 0.5)
        #expect(editor.recipe.elements.count == count + 1)
        editor.removeSelection()
        #expect(editor.recipe.elements.count == count)
        #expect(WallpaperStopsBar.repeatOptions(editor.recipe) == nil)
        editor.switchForm(.bands)
        let offsets = editor.recipe.elements.compactMap { e -> Double? in
            if case .bands(let p) = editor.recipe.formParams { return p.bands[e.index].offset } else { return nil }
        }
        editor.select(.band(1))
        editor.dragElement(.band(1), toSlot: 0)
        editor.endBarDrag()
        if case .bands(let p) = editor.recipe.formParams { #expect(p.bands.map(\.offset) == offsets, "offsets stay in place") }
        editor.switchForm(.rings)
        #expect(WallpaperStopsBar.repeatOptions(editor.recipe)?.first?.title == "None")
    }

    // MARK: Keys and Esc

    @Test func escClearsTheSelectionBeforeClosingPopovers() async throws {
        let (env, session, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        var popoverOpen = true
        let layers = session.escapeLayers
        layers.set(UUID(), level: .popover) {
            guard popoverOpen else { return false }
            popoverOpen = false
            return true
        }
        layers.set(UUID(), level: .selection) { editor.clearSelection() }
        editor.select(.point(5))
        editor.openTonePicker(.preview)
        #expect(EscapeRouter.escape(session))
        #expect(editor.selection.isEmpty && editor.tonePicker == nil && popoverOpen)
        #expect(EscapeRouter.escape(session))
        #expect(!popoverOpen)
        #expect(!EscapeRouter.escape(session))
    }

    @Test func theEditorKeysAreInTheTable() async throws {
        let (env, session, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        #expect(Shortcuts.command(in: .wallpaper, characters: "h", modifiers: []) == .toggleHandles)
        #expect(Shortcuts.command(in: .wallpaper, characters: "3", modifiers: []) == .assignTone)
        #expect(Shortcuts.command(in: .wallpaper, characters: "\r", modifiers: []) == .openTonePicker)
        let state = CommandState(session: session)
        #expect(state.isEnabled(.toggleHandles))
        #expect(!state.isEnabled(.removeElements) && !state.isEnabled(.removeTone))
        CommandRouter.perform(.toggleHandles, session: session, env: CommandEnvironment())
        #expect(!editor.handlesVisible && !editor.showsHandles)
        editor.handlesVisible = true
        editor.pointerOverPreview = false
        #expect(!editor.showsHandles)
        editor.select(.point(5))
        #expect(editor.showsHandles)
        // Tab and ⇧Tab: row by row, round the ends.
        editor.selectNext(1)
        #expect(editor.primary == .point(6))
        editor.select(.point(15))
        editor.selectNext(1)
        #expect(editor.primary == .point(0))
        editor.selectNext(-1)
        #expect(editor.primary == .point(15))
        // ⌫ on a mesh point takes its column; never below 2 x 2.
        #expect(CommandState(session: session).isEnabled(.removeElements))
        #expect(!CommandState(session: session).isEnabled(.removeTone), "the Palette menu’s Remove tone is off here")
        CommandRouter.perform(.removeElements, session: session, env: CommandEnvironment())
        #expect(editor.recipe.mesh?.columns == 3 && editor.undoStack.count == 1)
        // From K4a every form has handles.
        for form in WallpaperForm.allCases {
            editor.switchForm(form)
            #expect(editor.handles != nil, "\(form)")
        }
        #expect(CommandState(session: session).isEnabled(.toggleHandles))
    }

    // MARK: Fit

    @Test func theSelectionCardAndTheBarFitTheirColumns() async throws {
        let (env, session, model, editor) = try await Self.editing()
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let services = try WallpaperTests.services()
        editor.select(.point(5))
        let card = WallpaperTests.ideal(WallpaperSelectionCard(editor: editor), services)
        let inspector = KMetrics.Shell.inspectorWidth - 2 * KMetrics.Shell.inspectorPadding
        #expect(card.width <= inspector + 0.5, "card \(card.width) in \(inspector)")
        editor.switchForm(.linear)
        editor.select(.stop(1))
        let stopCard = WallpaperTests.ideal(WallpaperSelectionCard(editor: editor), services)
        #expect(stopCard.width <= inspector + 0.5, "stop card \(stopCard.width) in \(inspector)")
        // The stops bar takes its height from the preview and the editor still fits without a scroll.
        let wallpapers = try #require(session.wallpapersModel)
        let view = WallpaperEditorView(session: session, model: wallpapers, editor: editor)
        for window in WallpaperTests.windows {
            let box = ShellLayout.mainContentSize(window: window, sidebarVisible: true, inspector: true)
            let bar = WallpaperTests.fitting(WallpaperStopsBar(editor: editor), width: box.width, services)
            #expect(bar.height == M.stopsHeight)
            let header = WallpaperTests.fitting(view.header, width: box.width, services).height
            let strip = WallpaperTests.fitting(view.formStrip, width: box.width, services).height
            let row = WallpaperTests.fitting(view.actionRow, width: box.width, services).height
            let left = box.height - header - strip - row - bar.height - 4 * M.editorGap
            #expect(left >= 200, "preview at \(window): \(left)")
        }
    }
}
