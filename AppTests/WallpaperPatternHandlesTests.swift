import AppKit
import Foundation
import KoppsaEngine
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// K4a: Linear's end knobs past the line, and the handles of Rings (79), Stripes (80), Tiles (81), Dots (82) and
/// Flow's push brush (83). Everything runs on the editor's model; no window is opened.
@MainActor @Suite(.serialized) struct WallpaperPatternHandlesTests {
    typealias M = KMetrics.Wallpaper
    typealias F = WallpaperFormHandlesTests
    static let size = WallpaperHandlesTests.preview

    static func ctx(_ editor: WallpaperEditorModel) throws -> HandleContext { try F.ctx(editor) }

    // MARK: Linear

    @Test func linearEndStopsAreFreeAndTheKnobsSitPastTheEnds() async throws {
        let (env, _, model, editor) = try await F.editing(.linear)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        // A line whose ends are on the preview (the default's run off it, to the corners).
        editor.apply { $0.editLinear { $0.angle = 90; $0.length = 0.7 } }
        let ctx = try Self.ctx(editor)
        let handles = LinearHandles()
        let n = editor.recipe.stops.count
        // The stops at the line's ends are grabbed as stops, not knobs.
        let first = try #require(handles.position(of: .stop(0), ctx))
        let last = try #require(handles.position(of: .stop(n - 1), ctx))
        #expect(handles.hit(first, ctx) == .element(.stop(0)))
        #expect(handles.hit(last, ctx) == .element(.stop(n - 1)))
        // The knobs are 14 pt past the ends, and hit there.
        let p = try #require(editor.recipe.linear)
        let k = LinearHandles.knobs(p, ctx)
        #expect(abs(HandleHitTest.dist(k.start, first) - M.lineKnobReach) < 0.01)
        #expect(abs(HandleHitTest.dist(k.end, last) - M.lineKnobReach) < 0.01)
        #expect(handles.hit(k.start, ctx) == .knob(.lineEnd(sign: -1)))
        #expect(handles.hit(k.end, ctx) == .knob(.lineEnd(sign: 1)))
        // The first stop drags along the line on the preview, one step.
        editor.select(.stop(0))
        let line = LinearHandles.line(p)
        let shift = ctx.viewLength(line.length * 0.2)
        let u = ctx.viewDirection(line.dir.x, line.dir.y)
        WallpaperHandlesTests.oneStep(editor, "first stop") {
            F.drag(editor, by: CGVector(dx: u.dx * shift, dy: u.dy * shift))
        }
        #expect(F.close(editor.recipe.stops[0].position, 0.2, 1e-6))
        #expect(editor.recipe.linear?.angle == p.angle && editor.recipe.linear?.length == p.length)
        // A knob shown on the preview's edge follows the pointer from where it is: no jump.
        editor.apply { $0.editLinear { $0.angle = 135; $0.length = 1 } }
        let wide = try #require(editor.recipe.linear)
        let edge = CGPoint(x: Self.size.width, y: Self.size.height)
        #expect(handles.hit(edge, try Self.ctx(editor)) == .knob(.lineEnd(sign: 1)))
        editor.beginDrag()
        editor.dragKnob(.lineEnd(sign: 1), to: CGPoint(x: edge.x - 1, y: edge.y - 1), from: edge, size: Self.size)
        #expect(abs((editor.recipe.linear?.length ?? 0) - wide.length) < 0.01 && editor.recipe.linear?.angle == wide.angle)
        editor.endDrag()
        // A knob still turns and sizes the line.
        WallpaperHandlesTests.oneStep(editor, "end knob") {
            F.knob(editor, .lineEnd(sign: 1), to: F.past(ctx.map, WorkingPoint(x: 0.5, y: 0.2)))
        }
        #expect(F.close(editor.recipe.linear?.angle, 0, 1e-6) && F.close(editor.recipe.linear?.length, 0.6, 1e-6))
    }

    // MARK: Rings (79)

    @Test func ringsSelectWhatShowsAndTheKnobSetsWidthAndRotation() async throws {
        let (env, _, model, editor) = try await F.editing(.rings)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.rings)
        let n = p.rings.count
        let seed = editor.recipe.seed
        #expect(editor.recipe.tabOrder == [.centre] + (0..<n).map { .ring($0) })
        let ctx = try Self.ctx(editor)
        let handles = RingsHandles()
        // A click inside ring 1 (between its boundaries, straight above the centre) selects it.
        let o1 = try #require(RingsHandles.outline(p, 1, seed: seed))
        let inside = ctx.map.view(WorkingPoint(x: o1.c.x, y: o1.c.y - (o1.inner + o1.outer) / 2))
        #expect(handles.hit(inside, ctx) == .element(.ring(1)))
        #expect(handles.hit(ctx.map.view(p.center), ctx) == .element(.centre))
        // The solid knob: ring 1's width and the rotation; the outer rings keep their widths; Custom.
        editor.select(.ring(1))
        let target = WorkingPoint(x: o1.c.x + 0.2 * cos(.pi / 6), y: o1.c.y + 0.2 * sin(.pi / 6))
        WallpaperHandlesTests.oneStep(editor, "ring major") { F.knob(editor, .ellipseMajor, to: ctx.map.view(target)) }
        var q = try #require(editor.recipe.rings)
        #expect(F.close(q.rings[1].width, 0.2 - o1.inner, 1e-6) && F.close(q.rotation, 30, 1e-6))
        #expect(q.widthCurve == .custom)
        for i in q.rings.indices where i != 1 { #expect(F.close(q.rings[i].width, p.rings[i].width, 1e-12)) }
        // ⇧ holds the rotation to 15°.
        F.knob(editor, .ellipseMajor, to: ctx.map.view(WorkingPoint(x: o1.c.x + 0.2 * cos(0.6), y: o1.c.y + 0.2 * sin(0.6))),
               snap: true)
        #expect(F.close(editor.recipe.rings?.rotation, 30, 1e-9))
        // K4b (79): one knob only, on a solid boundary; the ratio is the inspector's.
        let drawn = handles.drawing(try Self.ctx(editor))
        #expect(drawn.knobs.map(\.knob) == [.ellipseMajor])
        #expect(drawn.guides.contains { $0.style == .boundary })
        #expect(!drawn.guides.contains { $0.style == .dashed })
        // ⌥-drag moves the ring's own offset; a plain drag on a ring moves nothing.
        let before = editor.recipe
        F.drag(editor, by: CGVector(dx: 30, dy: 0))
        #expect(editor.recipe == before)
        let d = ctx.working(CGVector(dx: 20, dy: -10))
        WallpaperHandlesTests.oneStep(editor, "ring offset") {
            editor.beginDrag()
            editor.dragSelection(by: CGVector(dx: 20, dy: -10), snap: false, alternate: true, size: Self.size)
            editor.endDrag()
        }
        let off = try #require(editor.recipe.rings?.rings[1].offset)
        #expect(F.close(off.dx, d.x, 1e-9) && F.close(off.dy, d.y, 1e-9))
        editor.beginDrag()
        editor.dragSelection(by: CGVector(dx: 5000, dy: 0), snap: false, alternate: true, size: Self.size)
        editor.endDrag()
        #expect(editor.recipe.rings?.rings[1].offset.dx == Ring.offsetRange.upperBound)
        // The centre moves the centre.
        editor.select(.centre)
        let c0 = try #require(editor.recipe.rings?.center)
        WallpaperHandlesTests.oneStep(editor, "ring centre") { F.drag(editor, by: CGVector(dx: -40, dy: 12)) }
        let dc = ctx.working(CGVector(dx: -40, dy: 12))
        #expect(F.close(editor.recipe.rings?.center.x, c0.x + dc.x, 1e-9))
        // Scroll: width; ⌥ the edge.
        editor.select(.ring(2))
        let r2 = try #require(editor.recipe.rings?.rings[2])
        let now = try Self.ctx(editor)
        let ringsNow = try #require(editor.recipe.rings)
        let o2 = try #require(RingsHandles.outline(ringsNow, 2, seed: seed))
        let inRing2 = now.map.view(WorkingPoint(x: o2.c.x, y: o2.c.y - (o2.inner + o2.outer) / 2))
        #expect(handles.scrollTarget(at: inRing2, now) == [.ring(2)])
        WallpaperHandlesTests.oneStep(editor, "ring scroll") { editor.scrollSelection(steps: 2, softness: false, ended: true) }
        #expect(F.close(editor.recipe.rings?.rings[2].width, r2.width + 0.01, 1e-9))
        editor.scrollSelection(steps: -5, softness: true, ended: true)
        #expect(F.close(editor.recipe.rings?.rings[2].edge, r2.edge - 0.1, 1e-9))
        #expect(handles.chipValue(.ring(2), editor.recipe) == "width \(Int(((r2.width + 0.01) * 1440).rounded())) pt")
        // Double-click splits: two halves, the outer the next tone in order.
        let table = try #require(editor.toneTable)
        let ring = try #require(editor.recipe.rings?.rings[2])
        var added: WallpaperElement?
        WallpaperHandlesTests.oneStep(editor, "ring split") {
            editor.splitElement(.ring(2), size: Self.size)
            added = editor.primary
        }
        q = try #require(editor.recipe.rings)
        #expect(added == .ring(3) && q.rings.count == n + 1)
        #expect(F.close(q.rings[2].width, ring.width / 2, 1e-12) && F.close(q.rings[3].width, ring.width / 2, 1e-12))
        #expect(q.rings[2].tone == ring.tone && q.rings[3].tone == NextTone.after(ring.tone, table))
        // ⌫ never below two.
        for _ in 0..<30 {
            editor.select(.ring(0))
            editor.removeSelection()
        }
        #expect(editor.recipe.rings?.rings.count == RingsParams.countRange.lowerBound)
        #expect(WallpaperSelectionCard.title([.ring(1)], editor.recipe) == "Ring 2 of 2")
    }

    // MARK: Stripes (80)

    @Test func stripesDividersKeepTheSum() async throws {
        let (env, _, model, editor) = try await F.editing(.stripes)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.stripes)
        let n = p.stripes.count
        #expect(editor.recipe.tabOrder == (0..<n).map { .stripe($0) })
        let ctx = try Self.ctx(editor)
        let handles = StripesHandles()
        // A click selects the stripe whose colour shows there.
        let mid = try #require(handles.position(of: .stripe(3), ctx))
        #expect(handles.hit(mid, ctx) == .element(.stripe(3)))
        // On a divider: its knob.
        let b = p.boundaries
        let onDivider = ctx.map.view(p.point(across: b[3], along: 0.05))
        #expect(handles.hit(onDivider, ctx) == .knob(.divider(3)))
        // A divider drag moves width between its two stripes; their sum stays; Custom.
        let sum = p.stripes[3].width + p.stripes[4].width
        let to = ctx.map.view(p.point(across: (b[2] + b[3]) / 2 + 0.01, along: 0))
        WallpaperHandlesTests.oneStep(editor, "divider") { F.knob(editor, .divider(3), to: to) }
        var q = try #require(editor.recipe.stripes)
        #expect(F.close(q.stripes[3].width + q.stripes[4].width, sum, 1e-9))
        #expect(q.stripes[3].width < p.stripes[3].width && q.widthMode == .custom)
        for i in q.stripes.indices where i != 3 && i != 4 { #expect(q.stripes[i].width == p.stripes[i].width) }
        #expect(F.close(q.boundaries[3], (b[2] + b[3]) / 2 + 0.01, 1e-6))
        // It never passes its neighbours.
        F.knob(editor, .divider(3), to: ctx.map.view(p.point(across: b[1], along: 0)))
        q = try #require(editor.recipe.stripes)
        #expect(q.stripes[3].width >= Stripe.widthRange.lowerBound && F.close(q.stripes[3].width + q.stripes[4].width, sum, 1e-9))
        // K4b (80): no angle line or angle knobs on the preview; the selected stripe's edges are the divider style.
        editor.select(.stripe(3))
        let drawn = handles.drawing(try Self.ctx(editor))
        #expect(!drawn.knobs.contains { if case .lineEnd = $0.knob { true } else { false } })
        #expect(!drawn.guides.contains { $0.style == .axis })
        #expect(drawn.guides.contains { $0.style == .divider })
        // Double-click splits a stripe; the second half takes the next tone.
        let table = try #require(editor.toneTable)
        let s5 = try #require(editor.recipe.stripes?.stripes[5])
        WallpaperHandlesTests.oneStep(editor, "stripe split") { editor.splitElement(.stripe(5), size: Self.size) }
        q = try #require(editor.recipe.stripes)
        #expect(q.stripes.count == n + 1 && editor.primary == .stripe(6))
        #expect(q.stripes[5].width == s5.width / 2 && q.stripes[6].width == s5.width / 2)
        #expect(q.stripes[6].tone == NextTone.after(s5.tone, table) && q.stripes[5].tone == s5.tone)
        // Scroll: width (5% a step); ⌥ softness (0.5 pt a step).
        editor.select(.stripe(2))
        let s2 = try #require(editor.recipe.stripes?.stripes[2])
        WallpaperHandlesTests.oneStep(editor, "stripe scroll") { editor.scrollSelection(steps: 2, softness: false, ended: true) }
        #expect(F.close(editor.recipe.stripes?.stripes[2].width, s2.width * 1.1, 1e-9))
        editor.scrollSelection(steps: 4, softness: true, ended: true)
        #expect(F.close(editor.recipe.stripes?.stripes[2].softness, s2.softness + 2, 1e-9))
        let pts = StripesHandles.points(try #require(editor.recipe.stripes), 2)
        _ = pts
        let share = StripesHandles.percent(try #require(editor.recipe.stripes), 2)
        #expect(handles.chipValue(.stripe(2), editor.recipe) == "width \(share)%")
        // ⌫ never below two.
        for _ in 0..<50 {
            editor.select(.stripe(0))
            editor.removeSelection()
        }
        #expect(editor.recipe.stripes?.stripes.count == StripesParams.countRange.lowerBound)
    }

    // MARK: Tiles (81)

    @Test func tilesSelectRangesStepWithArrowsAndHide() async throws {
        let (env, _, model, editor) = try await F.editing(.tiles)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.tiles)
        let cols = p.columns
        #expect(editor.recipe.tabOrder == (0..<(cols * p.rows)).map { .tile($0) })
        let ctx = try Self.ctx(editor)
        let handles = TilesHandles()
        // A click lands on the tile under it.
        let a = 4 * cols + 5
        let pa = try #require(handles.position(of: .tile(a), ctx))
        #expect(handles.hit(pa, ctx) == .element(.tile(a)))
        // A drag selects the range; the pressed tile first, the far corner last.
        let b = 5 * cols + 7
        let pb = try #require(handles.position(of: .tile(b), ctx))
        editor.select(.tile(a))
        #expect(editor.selectRange(from: .tile(a), to: pb, size: Self.size))
        #expect(editor.selection.count == 6 && editor.selection.first == .tile(a) && editor.selection.last == .tile(b))
        #expect(Set(editor.selection) == Set([a, a + 1, a + 2, a + cols, a + cols + 1, b].map { WallpaperElement.tile($0) }))
        #expect(TilesHandles.block(editor.selection, p) != nil)
        #expect(WallpaperSelectionCard.title(editor.selection, editor.recipe) == "6 tiles")
        #expect(TilesHandles.count(editor.selection.count) == "6 tiles")
        #expect(TilesHandles.chipCount(6) == "6 tiles selected" && TilesHandles.chipCount(1) == "1 tile selected")
        #expect(handles.chip(try Self.ctx(editor))?.element == .tile(b))
        // ⌘-click adds and removes single tiles.
        editor.select(.tile(0), extending: true)
        #expect(editor.selection.count == 7)
        editor.select(.tile(0), extending: true)
        #expect(editor.selection.count == 6)
        // Arrows: a single tile steps; ⇧ extends from it.
        editor.select(.tile(a))
        editor.stepTiles(dx: 1, dy: 0, extend: false)
        #expect(editor.selection == [.tile(a + 1)])
        editor.stepTiles(dx: 0, dy: 1, extend: true)
        editor.stepTiles(dx: 1, dy: 0, extend: true)
        #expect(Set(editor.selection) == Set([a + 1, a + 2, a + 1 + cols, a + 2 + cols].map { WallpaperElement.tile($0) }))
        editor.select(.tile(0))
        editor.stepTiles(dx: -1, dy: -1, extend: false)
        #expect(editor.selection == [.tile(0)])
        #expect(WallpaperSelectionCard.title([.tile(a)], editor.recipe) == "Tile, column 6, row 5")
        // A tone for the selection: overrides, one step, from the pattern's.
        editor.setSelection([.tile(a), .tile(a + 1)])
        let entry = try #require(editor.toneTable?.entries.last)
        WallpaperHandlesTests.oneStep(editor, "tile tone") { editor.assignTone(position: editor.toneTable?.entries.count ?? 1) }
        #expect(editor.recipe.tiles?.overrides[TileIndex(column: 5, row: 4)]?.tone?.tone == entry.id)
        #expect(editor.selectedTones.allSatisfy { $0.tone == entry.id })
        // ⌫ hides; a hidden tile can be selected again; one step.
        WallpaperHandlesTests.oneStep(editor, "hide tiles") { editor.removeSelection() }
        #expect(editor.recipe.tiles?.overrides[TileIndex(column: 6, row: 4)]?.hidden == true)
        #expect(handles.hit(pa, try Self.ctx(editor)) == .element(.tile(a)))
        editor.select(.tile(a))
        #expect(editor.primary == .tile(a) && !editor.canRemoveSelection)
        #expect(handles.drawing(try Self.ctx(editor)).guides.count >= 3)
        // Reset tiles clears their overrides, one step.
        editor.setSelection([.tile(a), .tile(a + 1)])
        WallpaperHandlesTests.oneStep(editor, "reset tiles") { editor.resetTiles() }
        #expect(editor.recipe.tiles?.overrides.isEmpty == true)
        // Nothing moves or scrolls.
        #expect(handles.scrollTarget(at: pa, try Self.ctx(editor)) == nil)
        let before = editor.recipe
        editor.beginDrag()
        editor.dragSelection(by: CGVector(dx: 40, dy: 40), snap: false, size: Self.size)
        editor.endDrag()
        #expect(editor.recipe == before)
    }

    // MARK: Dots (82)

    @Test func dotsStartAndEndMoveAndShiftHoldsTheLine() async throws {
        let (env, _, model, editor) = try await F.editing(.dots)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.dots)
        #expect(Array(editor.recipe.tabOrder.prefix(3)) == [.start, .end, .stop(0)])
        let ctx = try Self.ctx(editor)
        let handles = DotsHandles()
        let a = try #require(handles.position(of: .start, ctx))
        #expect(handles.hit(a, ctx) == .element(.start))
        // The start moves; the end stays; one step.
        editor.select(.start)
        WallpaperHandlesTests.oneStep(editor, "dots start") { F.drag(editor, by: CGVector(dx: 30, dy: -20)) }
        let d = ctx.working(CGVector(dx: 30, dy: -20))
        let q = try #require(editor.recipe.dots)
        #expect(F.close(q.start.x, p.start.x + d.x, 1e-6) && F.close(q.start.y, p.start.y + d.y, 1e-6) && q.end == p.end)
        // ⇧ holds the line to 15°.
        editor.select(.end)
        editor.beginDrag()
        editor.dragSelection(by: CGVector(dx: 13, dy: 21), snap: true, size: Self.size)
        editor.endDrag()
        let r = try #require(editor.recipe.dots)
        let s = ctx.map.view(r.start), e = ctx.map.view(r.end)
        let angle = atan2(e.y - s.y, e.x - s.x) * 180 / .pi
        #expect(abs(angle - (angle / 15).rounded() * 15) < 1e-6)
        // The chip and the card.
        #expect(handles.chipTitle(.end, editor.recipe) == "End")
        #expect(handles.chipValue(.end, editor.recipe) == "\(DotsHandles.length(r)) pt")
        #expect(editor.selectedTones.isEmpty && !editor.canRemoveSelection)
        #expect(handles.scrollTarget(at: a, ctx) == nil)
    }

    @Test func dotsStopsSitOnTheLineAndMoveAlongIt() async throws {
        let (env, _, model, editor) = try await F.editing(.dots)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.dots)
        let ctx = try Self.ctx(editor)
        let handles = DotsHandles()
        // The start and end dots sit 14 pt past the line's ends (as Linear's knobs), the stops on the line.
        let e = DotsHandles.ends(p, ctx)
        let s0 = ctx.map.view(p.start), s1 = ctx.map.view(p.end)
        #expect(abs(hypot(e.start.x - s0.x, e.start.y - s0.y) - 14) < 1e-6)
        #expect(abs(hypot(e.end.x - s1.x, e.end.y - s1.y) - 14) < 1e-6)
        let i = p.stops.count / 2
        let stop = try #require(p.stops[safe: i])
        let at = try #require(handles.position(of: .stop(i), ctx))
        let onLine = ctx.map.view(DotsHandles.point(p, stop.position))
        #expect(abs(at.x - onLine.x) < 1e-6 && abs(at.y - onLine.y) < 1e-6)
        #expect(handles.hit(at, ctx) == .element(.stop(i)))
        // A drag along the line moves the stop's position, one step; the line stays.
        editor.select(.stop(i))
        let along = CGVector(dx: (s1.x - s0.x) * 0.05, dy: (s1.y - s0.y) * 0.05)
        WallpaperHandlesTests.oneStep(editor, "dots stop") { F.drag(editor, by: along) }
        let q = try #require(editor.recipe.dots)
        #expect(q.start == p.start && q.end == p.end)
        #expect(q.stops[i].position > stop.position)
        #expect(handles.chipValue(.stop(i), editor.recipe)
                == "\(Int((q.stops[i].position * 100).rounded()))% · dot \(DotsHandles.dotSize(q, at: q.stops[i].position)) pt")
    }

    // MARK: Flow (83)

    static func painting(_ editor: WallpaperEditorModel, from p: CGPoint, steps: Int, by d: CGVector) {
        editor.beginStroke(at: p)
        for k in 1...steps { editor.extendStroke(to: CGPoint(x: p.x + d.dx * CGFloat(k), y: p.y + d.dy * CGFloat(k)), size: Self.size) }
    }

    @Test func aFlowStrokeIsOnePushAndOneStep() async throws {
        let (env, _, model, editor) = try await F.editing(.flow)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        editor.brush.size = 92
        editor.brush.strength = 0.55
        let map = try Self.ctx(editor).map
        // A stroke of 1 pt moves keeps a point every 4 pt; release stores it simplified, one push, one step.
        WallpaperHandlesTests.oneStep(editor, "stroke") {
            Self.painting(editor, from: CGPoint(x: 100, y: 200), steps: 120, by: CGVector(dx: 1, dy: 0.25))
            #expect(editor.stroke?.count == 31)
            #expect(editor.recipe.flow?.pushes.count == 1)
            #expect(editor.endStroke(size: Self.size))
        }
        let push = try #require(editor.recipe.flow?.pushes.first)
        let kept = (0...30).map { k in map.working(CGPoint(x: 100 + 4 * CGFloat(k), y: 200 + CGFloat(k))) }
        #expect(push.points == FlowPush.stroke(kept))
        #expect(push.points.count == 2)
        #expect(F.close(push.radius, 92.0 / 1440, 1e-12) && push.strength == 0.55)
        #expect(editor.stroke == nil)
        // Esc during a stroke: nothing changes, no step.
        let before = editor.recipe, steps = editor.undoStack.count
        Self.painting(editor, from: CGPoint(x: 300, y: 100), steps: 40, by: CGVector(dx: 0, dy: 2))
        #expect(editor.recipe != before)
        #expect(editor.cancelStroke())
        #expect(editor.recipe == before && editor.undoStack.count == steps && editor.stroke == nil)
        // A click is no push.
        editor.beginStroke(at: CGPoint(x: 50, y: 50))
        #expect(!editor.endStroke(size: Self.size))
        #expect(editor.recipe == before && editor.undoStack.count == steps)
        // The brush: 6 to 240 pt, strength 0.05 to 1.
        editor.scrollBrush(steps: 3, strength: false)
        #expect(editor.brush.size == 98)
        editor.scrollBrush(steps: -500, strength: false)
        #expect(editor.brush.size == M.brushSizeRange.lowerBound)
        editor.scrollBrush(steps: 500, strength: false)
        #expect(editor.brush.size == M.brushSizeRange.upperBound)
        editor.scrollBrush(steps: -100, strength: true)
        #expect(editor.brush.strength == M.brushStrengthRange.lowerBound)
        editor.scrollBrush(steps: 100, strength: true)
        #expect(editor.brush.strength == M.brushStrengthRange.upperBound)
        // A small brush keeps its size in the push.
        editor.brush.size = 6
        Self.painting(editor, from: CGPoint(x: 100, y: 300), steps: 10, by: CGVector(dx: 5, dy: 0))
        editor.endStroke(size: Self.size)
        #expect(F.close(editor.recipe.flow?.pushes.last?.radius, 6.0 / 1440, 1e-12))
        editor.brush.size = 92
        editor.brush.strength = 0.55
        // A push is selected by a click on its line (handles on) and ⌫ deletes it, one step.
        let ctx = try Self.ctx(editor)
        let onLine = map.view(push.points[0])
        #expect(FlowHandles().hit(CGPoint(x: onLine.x + 2, y: onLine.y), ctx) == .element(.push(0)))
        editor.select(.push(0))
        #expect(FlowHandles().chipValue(.push(0), editor.recipe) == "stroke 1")
        #expect(WallpaperSelectionCard.title([.push(0)], editor.recipe) == "Stroke 1 of 2")
        WallpaperHandlesTests.oneStep(editor, "delete push") { editor.removeSelection() }
        #expect(editor.recipe.flow?.pushes.count == 1)
        // Clear pushes: one step.
        WallpaperHandlesTests.oneStep(editor, "clear pushes") { editor.clearPushes() }
        #expect(editor.recipe.flow?.pushes.isEmpty == true)
    }

    @Test func flowKeepsAtMost64PushesByTheEnginesMerge() async throws {
        let (env, _, model, editor) = try await F.editing(.flow)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        editor.apply { r in
            r.editFlow { f in
                f.pushes = (0..<64).map { k in
                    FlowPush(points: [WorkingPoint(x: 0.1, y: Double(k) / 64), WorkingPoint(x: 0.9, y: Double(k) / 64)])
                }
            }
        }
        let first = try #require(editor.recipe.flow?.pushes)
        Self.painting(editor, from: CGPoint(x: 100, y: 100), steps: 30, by: CGVector(dx: 6, dy: 3))
        editor.endStroke(size: Self.size)
        let after = try #require(editor.recipe.flow?.pushes)
        #expect(after.count == FlowParams.maxPushes)
        #expect(after[0].points == first[0].points + first[1].points)
        #expect(Array(after[1..<63]) == Array(first[2..<64]))
    }
}
