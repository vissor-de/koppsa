import AppKit
import Foundation
import KoppsaEngine
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// K4: the Mesh frame (doc 10 7.2), handles off the preview (drawn on its edge), and the handles of Linear (74),
/// Radial (75), Conic (76), Aurora (77) and Bands (78). Everything runs on the editor's model; no window is opened.
@MainActor @Suite(.serialized) struct WallpaperFormHandlesTests {
    typealias M = KMetrics.Wallpaper
    static let size = WallpaperHandlesTests.preview

    static func editing(_ form: WallpaperForm) async throws
        -> (WallpaperTests.Env, PaletteSession, WallpapersModel, WallpaperEditorModel) {
        let (env, session, model, editor) = try await WallpaperHandlesTests.editing()
        // The form's own default (doc 10 4), as these tests measure it: a first visit would bring the Mesh's colours.
        editor.switchForm(form)
        editor.resetForm()
        return (env, session, model, editor)
    }

    static func ctx(_ editor: WallpaperEditorModel) throws -> HandleContext {
        try #require(editor.handleContext(size))
    }

    static func near(_ a: CGPoint?, _ b: CGPoint, _ tolerance: CGFloat = 0.5) -> Bool {
        guard let a else { return false }
        return hypot(a.x - b.x, a.y - b.y) <= tolerance
    }

    static func close(_ a: Double?, _ b: Double, _ tolerance: Double = 1e-6) -> Bool {
        guard let a else { return false }
        return abs(a - b) <= tolerance
    }

    /// A knob drag from start to `p`, as one gesture.
    static func knob(_ editor: WallpaperEditorModel, _ k: HandleKnob, to p: CGPoint, snap: Bool = false) {
        editor.beginDrag()
        editor.dragKnob(k, to: p, snap: snap, size: size)
        editor.endDrag()
    }

    /// The selection dragged by `d`, in a few steps, as one gesture.
    static func drag(_ editor: WallpaperEditorModel, by d: CGVector) {
        editor.beginDrag()
        for k in 1...4 {
            editor.dragSelection(by: CGVector(dx: d.dx * CGFloat(k) / 4, dy: d.dy * CGFloat(k) / 4), snap: false, size: size)
        }
        editor.endDrag()
    }

    // MARK: Mesh frame

    @Test func aNewMeshPutsItsCornersOnThePreviewsCorners() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let id = try await WallpaperTests.palette(env)
        for display in [WallpaperSize(width: 1440, height: 900), WallpaperSize(width: 1200, height: 760),
                        WallpaperSize(width: 1320, height: 760)] {
            let model = env.model()
            model.displaySize = { display }
            let wallpaper = try #require(await model.create(form: .mesh, from: .yours(id)))
            await model.show(wallpaper, display: display)
            let editor = try #require(model.editor)
            let view = CGSize(width: display.width, height: display.height)
            for way in ["created", "switched"] {
                if way == "switched" {
                    editor.switchForm(.linear)
                    editor.switchForm(.mesh)
                }
                let m = try #require(editor.recipe.mesh)
                #expect(m.frame == MeshFrame.crop(aspect: Double(display.width) / Double(display.height)))
                let ctx = try #require(editor.handleContext(view))
                let corners = [(0, CGPoint.zero), (m.columns - 1, CGPoint(x: view.width, y: 0)),
                               ((m.rows - 1) * m.columns, CGPoint(x: 0, y: view.height)),
                               (m.rows * m.columns - 1, CGPoint(x: view.width, y: view.height))]
                for (i, corner) in corners {
                    let p = MeshHandles().position(of: .point(i), ctx)
                    #expect(Self.near(p, corner), "\(display) \(way): corner \(i) at \(String(describing: p))")
                }
                // Every point is in view.
                for i in m.points.indices {
                    let p = try #require(MeshHandles().position(of: .point(i), ctx))
                    #expect(CGRect(origin: .zero, size: view).insetBy(dx: -0.5, dy: -0.5).contains(p))
                }
                // Edge points stay on the frame's edges when dragged.
                editor.select(.point(1))
                editor.beginDrag()
                editor.dragSelection(by: CGVector(dx: 25, dy: 60), snap: false, size: view)
                editor.endDrag()
                let viewCtx = try #require(editor.handleContext(view))
                let top = try #require(MeshHandles().position(of: .point(1), viewCtx))
                #expect(abs(top.y) < 0.5 && top.x > 0 && top.x < view.width)
                editor.select(.point(m.columns))
                editor.beginDrag()
                editor.dragSelection(by: CGVector(dx: 80, dy: 10), snap: false, size: view)
                editor.endDrag()
                let viewCtx2 = try #require(editor.handleContext(view))
                let left = try #require(MeshHandles().position(of: .point(m.columns), viewCtx2))
                #expect(abs(left.x) < 0.5)
                // Relax puts the points back on the frame's grid.
                editor.apply { $0.editMesh { $0 = $0.relaxed() } }
                let relaxed = try #require(editor.recipe.mesh)
                #expect(relaxed.points[1].position == relaxed.home(column: 1, row: 0))
            }
        }
    }

    // MARK: Off the preview

    @Test func aHandleOffThePreviewIsDrawnOnItsEdgeAndDragsInside() async throws {
        let (env, _, model, editor) = try await Self.editing(.aurora)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let steps = editor.undoStack.count
        // Shape 0 above the visible crop.
        editor.apply { r in r.editAurora { $0.drift = 0 }; r.editShape(0) { $0.center = WorkingPoint(x: 0.4, y: 0.05) } }
        let ctx = try Self.ctx(editor)
        let raw = try #require(AuroraHandles().position(of: .shape(0), ctx))
        #expect(raw.y < 0)
        let shown = try #require(AuroraHandles().drawing(ctx).fitted(to: Self.size).handles.first { $0.element == .shape(0) })
        #expect(shown.onEdge && abs(shown.centre.y) < 0.01 && abs(shown.centre.x - raw.x) < 0.01)
        // It is grabbed on the edge and follows the pointer inside.
        #expect(AuroraHandles().hit(CGPoint(x: raw.x, y: 2), ctx) == .element(.shape(0)))
        editor.select(.shape(0))
        Self.drag(editor, by: CGVector(dx: 0, dy: 40))
        let now = try #require(AuroraHandles().position(of: .shape(0), try Self.ctx(editor)))
        #expect(Self.near(now, CGPoint(x: raw.x, y: 40), 0.5))
        let inside = try #require(AuroraHandles().drawing(try Self.ctx(editor)).fitted(to: Self.size).handles
            .first { $0.element == .shape(0) })
        #expect(!inside.onEdge)
        #expect(editor.undoStack.count == steps + 2)
    }

    // MARK: Linear (74)

    @Test func linearEndsSetAngleAndLengthAndStopsSlideAlongTheLine() async throws {
        let (env, _, model, editor) = try await Self.editing(.linear)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let map = try Self.ctx(editor).map
        // The end knob to the right of the centre: 90°, the line 0.6 long.
        WallpaperHandlesTests.oneStep(editor, "end knob") {
            Self.knob(editor, .lineEnd(sign: 1), to: Self.past(map, WorkingPoint(x: 0.8, y: 0.5)))
        }
        #expect(Self.close(editor.recipe.linear?.angle, 90, 1e-6) && Self.close(editor.recipe.linear?.length, 0.6, 1e-6))
        // The start knob below the centre: the line points up (0°).
        Self.knob(editor, .lineEnd(sign: -1), to: Self.past(map, WorkingPoint(x: 0.5, y: 0.75)))
        #expect(Self.close(editor.recipe.linear?.angle, 0, 1e-6) && Self.close(editor.recipe.linear?.length, 0.5, 1e-6))
        // ⇧ holds the angle to 15° steps.
        Self.knob(editor, .lineEnd(sign: 1), to: map.view(WorkingPoint(x: 0.8, y: 0.47)), snap: true)
        #expect(Self.close(editor.recipe.linear?.angle, 90, 1e-9))
        let stops = editor.recipe.stops
        // A stop dragged along the line moves only its own position.
        editor.select(.stop(1))
        let ctx = try Self.ctx(editor)
        let line = LinearHandles.line(try #require(editor.recipe.linear))
        let shift = ctx.viewLength(line.length * 0.1)
        WallpaperHandlesTests.oneStep(editor, "stop drag") { Self.drag(editor, by: CGVector(dx: shift, dy: 30)) }
        #expect(Self.close(editor.recipe.stops[1].position, stops[1].position + 0.1, 1e-6))
        #expect(editor.recipe.stops.map(\.tone) == stops.map(\.tone))
        #expect(editor.recipe.linear?.angle == 90)
        #expect(LinearHandles().chipValue(.stop(1), editor.recipe) == "\(Int((editor.recipe.stops[1].position * 100).rounded()))%")
        // Double-click on the line adds a stop there; off the line adds nothing.
        let at = ctx.map.view(LinearHandles.point(try #require(editor.recipe.linear), 0.9))
        let count = editor.recipe.stops.count
        var addedAt: Double?
        WallpaperHandlesTests.oneStep(editor, "add on line") {
            editor.addElement(at: at, size: Self.size)
            addedAt = editor.primary.map { editor.recipe.stops[$0.index].position }
        }
        #expect(editor.recipe.stops.count == count + 1)
        #expect(Self.close(addedAt, 0.9, 0.01))
        editor.addElement(at: CGPoint(x: at.x, y: at.y + 60), size: Self.size)
        #expect(editor.recipe.stops.count == count + 1)
        // Tab: the stops in order; scroll over a stop changes nothing; never below two stops.
        editor.clearSelection()
        editor.selectNext(1)
        #expect(editor.primary == .stop(0))
        #expect(LinearHandles().scrollTarget(at: at, try Self.ctx(editor)) == nil)
        for _ in 0..<WallpaperRange.maxStops {
            editor.select(.stop(0))
            editor.removeSelection()
        }
        #expect(editor.recipe.stops.count == 2)
    }

    /// Where an end knob sits for a line end at `w`: 14 pt past it, away from the centre (K4a).
    static func past(_ map: WallpaperViewMap, _ w: WorkingPoint) -> CGPoint {
        let c = map.view(WorkingPoint(x: 0.5, y: 0.5)), p = map.view(w)
        let l = hypot(p.x - c.x, p.y - c.y)
        return CGPoint(x: p.x + (p.x - c.x) / l * M.lineKnobReach, y: p.y + (p.y - c.y) / l * M.lineKnobReach)
    }

    // MARK: Radial (75)

    @Test func radialCentreEllipseAndFocal() async throws {
        let (env, _, model, editor) = try await Self.editing(.radial)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        #expect(Array(editor.recipe.tabOrder.prefix(3)) == [.centre, .focal, .stop(0)])
        let start = try #require(editor.recipe.radial)
        // The centre moves the centre only.
        editor.select(.centre)
        let ctx = try Self.ctx(editor)
        WallpaperHandlesTests.oneStep(editor, "centre") { Self.drag(editor, by: CGVector(dx: 30, dy: -20)) }
        let moved = try #require(editor.recipe.radial)
        let d = ctx.working(CGVector(dx: 30, dy: -20))
        #expect(Self.close(moved.center.x, start.center.x + d.x) && Self.close(moved.center.y, start.center.y + d.y))
        #expect(moved.radius == start.radius && moved.ellipseRatio == start.ellipseRatio && moved.stops == start.stops)
        // The major knob: radius and rotation together (ratio 1: the major axis runs across).
        let c = moved.center
        let map = try Self.ctx(editor).map
        WallpaperHandlesTests.oneStep(editor, "major knob") {
            Self.knob(editor, .ellipseMajor, to: map.view(WorkingPoint(x: c.x + 0.3 * cos(.pi / 6), y: c.y + 0.3 * sin(.pi / 6))))
        }
        var p = try #require(editor.recipe.radial)
        #expect(Self.close(p.rotation, 30, 1e-6) && Self.close(p.radius, 0.3, 1e-6) && p.ellipseRatio == 1)
        Self.knob(editor, .ellipseMajor, to: map.view(WorkingPoint(x: c.x + 0.3 * cos(0.6), y: c.y + 0.3 * sin(0.6))), snap: true)
        p = try #require(editor.recipe.radial)
        #expect(Self.close(p.rotation, 30, 1e-9))
        // The minor knob: the ratio; the major axis stays.
        let s = RadialHandles.shape(p)
        WallpaperHandlesTests.oneStep(editor, "minor knob") {
            Self.knob(editor, .ellipseMinor, to: map.view(Self.add(s.c, s.y, 0.15)))
        }
        p = try #require(editor.recipe.radial)
        #expect(Self.close(p.ellipseRatio, 2, 1e-6) && Self.close(p.radius * p.ellipseRatio, 0.3, 1e-6) && p.rotation == 30)
        // The focal point: distance and angle, held within 0.95 of the radius.
        editor.select(.focal)
        let f0 = try #require(RadialHandles().position(of: .focal, try Self.ctx(editor)))
        WallpaperHandlesTests.oneStep(editor, "focal") { Self.drag(editor, by: CGVector(dx: -900, dy: 400)) }
        p = try #require(editor.recipe.radial)
        #expect(p.focalDistance == WallpaperRange.focalDistance.upperBound && p.radius * p.ellipseRatio > 0.29)
        editor.apply { $0.editRadial { $0.focalDistance = 0.5; $0.focalAngle = 207 } }
        #expect(RadialHandles().chipTitle(.focal, editor.recipe) == "Focal")
        let pts = Int((RadialHandles.focalOffset(try #require(editor.recipe.radial)) * 1440).rounded())
        #expect(RadialHandles().chipValue(.focal, editor.recipe) == "\(pts) pt · 207°")
        #expect(f0.x.isFinite)
        // Scroll over the centre or the ellipse: the radius.
        let now = try Self.ctx(editor)
        let centre = try #require(RadialHandles().position(of: .centre, now))
        #expect(RadialHandles().scrollTarget(at: centre, now) == [.centre])
        let rim = now.map.view(RadialHandles.shape(try #require(editor.recipe.radial)).major)
        #expect(RadialHandles().scrollTarget(at: rim, now) == [.centre])
        #expect(RadialHandles().scrollTarget(at: CGPoint(x: centre.x + 3, y: centre.y + 40), now) == nil)
        let r0 = try #require(editor.recipe.radial?.radius)
        WallpaperHandlesTests.oneStep(editor, "scroll radius") {
            editor.scroll([.centre], steps: 3, softness: false, ended: false)
            editor.scroll([.centre], steps: 0, softness: false, ended: true)
        }
        #expect(Self.close(editor.recipe.radial?.radius, r0 + 0.03, 1e-9))
        // The centre and the focal point have no tone and are never removed.
        #expect(!editor.canRemoveSelection && editor.selectedTones.isEmpty)
        #expect(WallpaperSelectionCard.title([.focal], editor.recipe) == "Focal point")
    }

    static func add(_ p: WorkingPoint, _ v: (x: Double, y: Double), _ k: Double) -> WorkingPoint {
        WorkingPoint(x: p.x + v.x * k, y: p.y + v.y * k)
    }

    // MARK: Conic (76)

    @Test func conicStopsGoRoundTheCircleAndTheStartKnobTurns() async throws {
        let (env, _, model, editor) = try await Self.editing(.conic)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.conic)
        #expect(editor.recipe.tabOrder == p.stops.indices.map { .stop($0) })
        // Stops on the circle (0.2 of the long side), at start + position x sweep.
        let ctx = try Self.ctx(editor)
        let c = ctx.map.view(p.center)
        let s1 = try #require(ConicHandles().position(of: .stop(1), ctx))
        #expect(abs(hypot(s1.x - c.x, s1.y - c.y) - 0.2 * Self.size.width) < 0.5)
        #expect(ConicHandles().chipValue(.stop(1), editor.recipe) == "\(Int((p.stops[1].position * 360).rounded()))°")
        // Dragging stop 1 round to 30° past the start.
        editor.select(.stop(1))
        let a = (p.startAngle + 30) * .pi / 180
        let target = CGPoint(x: c.x + 100 * sin(a), y: c.y - 100 * cos(a))
        WallpaperHandlesTests.oneStep(editor, "conic stop") {
            Self.drag(editor, by: CGVector(dx: target.x - s1.x, dy: target.y - s1.y))
        }
        let moved = try #require(editor.primary?.index)
        #expect(Self.close(editor.recipe.stops[moved].position, 30.0 / 360, 1e-3))
        #expect(editor.recipe.conic?.startAngle == p.startAngle)
        // The start knob, with ⇧ to 15°.
        let w = WorkingPoint(x: p.center.x + 0.2 * sin(0.9), y: p.center.y - 0.2 * cos(0.9))
        WallpaperHandlesTests.oneStep(editor, "start knob") { Self.knob(editor, .startAngle, to: ctx.map.view(w), snap: true) }
        #expect(editor.recipe.conic?.startAngle == 45)
        // The centre knob moves the centre.
        Self.knob(editor, .conicCentre, to: ctx.map.view(WorkingPoint(x: 0.4, y: 0.45)))
        #expect(Self.close(editor.recipe.conic?.center.x, 0.4, 1e-6) && Self.close(editor.recipe.conic?.center.y, 0.45, 1e-6))
        #expect(ConicHandles().scrollTarget(at: c, ctx) == nil)
        editor.select(.stop(2))
        #expect(WallpaperSelectionCard.title(editor.selection, editor.recipe) == "Stop 3 of \(p.stops.count)")
    }

    // MARK: Aurora (77)

    @Test func auroraShapesAddRemoveDuplicateAndShape() async throws {
        let (env, _, model, editor) = try await Self.editing(.aurora)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let n = try #require(editor.recipe.aurora?.shapes.count)
        #expect(editor.recipe.tabOrder == (0..<n).map { .shape($0) })
        // Double-click on empty preview: a shape there, size 0.45, at the front, selected.
        let at = CGPoint(x: 120, y: 300)
        var added: WallpaperElement?
        WallpaperHandlesTests.oneStep(editor, "add shape") {
            editor.addElement(at: at, size: Self.size)
            added = editor.primary
        }
        #expect(editor.recipe.aurora?.shapes.count == n + 1)
        #expect(added == .shape(n))
        #expect(editor.recipe.aurora?.shapes[n].size == AuroraHandles.addedSize)
        #expect(Self.near(AuroraHandles().position(of: .shape(n), try Self.ctx(editor)), at, 0.5))
        // Up to twelve.
        for k in 0..<20 { editor.addElement(at: CGPoint(x: 60 + 30 * k, y: 80 + 20 * k), size: Self.size) }
        #expect(editor.recipe.aurora?.shapes.count == AuroraParams.countRange.upperBound)
        // ⌫ down to three.
        for _ in 0..<20 {
            editor.select(.shape(0))
            editor.removeSelection()
        }
        #expect(editor.recipe.aurora?.shapes.count == AuroraParams.countRange.lowerBound && !editor.canRemoveSelection)
        // ⌥-drag duplicates and moves the copy; the original stays.
        editor.select(.shape(1))
        let original = try #require(editor.recipe.aurora?.shapes[1])
        var copy: WallpaperElement?
        WallpaperHandlesTests.oneStep(editor, "duplicate") {
            editor.beginDrag()
            editor.duplicateForDrag()
            editor.dragSelection(by: CGVector(dx: 50, dy: 0), snap: false, size: Self.size)
            editor.endDrag()
            copy = editor.primary
        }
        #expect(editor.recipe.aurora?.shapes.count == 4)
        #expect(copy == .shape(3))
        #expect(editor.recipe.aurora?.shapes[1] == original)
        #expect(editor.recipe.aurora?.shapes[3].center != original.center)
        // The major knob: size and rotation; the minor knob: stretch.
        editor.select(.shape(1))
        let ctx = try Self.ctx(editor)
        let c = try #require(AuroraHandles.centres(editor.recipe)[safe: 1])
        WallpaperHandlesTests.oneStep(editor, "shape major") {
            Self.knob(editor, .shapeMajor(1), to: ctx.map.view(WorkingPoint(x: c.x, y: c.y + 0.3)))
        }
        var s = try #require(editor.recipe.aurora?.shapes[1])
        #expect(Self.close(s.size, 0.3, 1e-6) && Self.close(s.rotation, 90, 1e-6))
        WallpaperHandlesTests.oneStep(editor, "shape minor") {
            Self.knob(editor, .shapeMinor(1), to: ctx.map.view(WorkingPoint(x: c.x - 0.1, y: c.y)))
        }
        s = try #require(editor.recipe.aurora?.shapes[1])
        #expect(Self.close(s.stretch, 3, 1e-6) && Self.close(s.size, 0.3, 1e-9))
        // Scroll: size; ⌥ softness.
        let pos = try #require(AuroraHandles().position(of: .shape(1), try Self.ctx(editor)))
        #expect(AuroraHandles().scrollTarget(at: pos, try Self.ctx(editor)) == [.shape(1)])
        WallpaperHandlesTests.oneStep(editor, "scroll size") { editor.scrollSelection(steps: 2, softness: false, ended: true) }
        #expect(Self.close(editor.recipe.aurora?.shapes[1].size, 0.32, 1e-9))
        let soft = try #require(editor.recipe.aurora?.shapes[1].softness)
        editor.scrollSelection(steps: -5, softness: true, ended: true)
        #expect(Self.close(editor.recipe.aurora?.shapes[1].softness, soft - 0.1, 1e-9))
        // The label: blend and opacity.
        editor.apply { $0.editShape(1) { $0.blend = .screen; $0.opacity = 0.9 } }
        #expect(AuroraHandles().chipValue(.shape(1), editor.recipe) == "Screen · 0.90")
        // Bring forward.
        let one = try #require(editor.recipe.aurora?.shapes[1])
        editor.moveShape(1, by: 1)
        #expect(editor.recipe.aurora?.shapes[2] == one && editor.primary == .shape(2))
        #expect(WallpaperSelectionCard.title(editor.selection, editor.recipe) == "Shape 3 of 4")
    }

    // MARK: Bands (78)

    @Test func bandsSelectWhatShowsAndNodesMoveAcrossOnly() async throws {
        let (env, _, model, editor) = try await Self.editing(.bands)
        defer { env.cleanUp(); withExtendedLifetime(model) {} }
        let p = try #require(editor.recipe.bands)
        let n = p.bands.count
        let seed = editor.recipe.seed
        let ctx = try Self.ctx(editor)
        // A click selects the band whose colour shows there (the engine's own covering), the back band at the top.
        let low = CGPoint(x: 360, y: Self.size.height - 4)
        let showing = try #require(p.band(at: ctx.map.working(low), seed: seed))
        #expect(showing > 0 && BandsHandles().hit(low, ctx) == .element(.band(showing)))
        #expect(BandsHandles().hit(CGPoint(x: 360, y: 4), ctx) == .element(.band(0)))
        // Under a band's edge it is that band; just above it, the one behind.
        let b = 2
        let edge = ctx.map.view(p.workingPoint(WorkingPoint(x: 0.3, y: p.edge(b, at: 0.3, seed: seed))))
        #expect(BandsHandles().hit(CGPoint(x: edge.x, y: edge.y + 3), ctx) == .element(.band(b)))
        #expect(BandsHandles().hit(CGPoint(x: edge.x, y: edge.y - 3), ctx) == .element(.band(b - 1)))
        // Tab: each band, then its nodes left to right (band 0 has none).
        let order = editor.recipe.tabOrder
        #expect(order.first == .band(0) && order[1] == .band(1) && order[2] == .node(band: 1, node: 0))
        #expect(order.count == n + p.bands.dropFirst().map(\.nodes.count).reduce(0, +))
        // A node drags only across the band, within -0.2...0.2.
        editor.select(.band(b))
        let nodes = BandsHandles().drawing(try Self.ctx(editor)).handles
        #expect(nodes.count == p.bands[b].nodes.count)
        let k = 3
        editor.select(.node(band: b, node: k))
        WallpaperHandlesTests.oneStep(editor, "node") { Self.drag(editor, by: CGVector(dx: 60, dy: -20)) }
        var q = try #require(editor.recipe.bands)
        let across = ctx.working(CGVector(dx: 60, dy: -20)).y
        #expect(Self.close(q.bands[b].nodes[k], p.bands[b].nodes[k] + across, 1e-6))
        #expect(q.bands[b].offset == p.bands[b].offset && q.bands[b].nodes.count == p.bands[b].nodes.count)
        for j in q.bands[b].nodes.indices where j != k { #expect(q.bands[b].nodes[j] == p.bands[b].nodes[j]) }
        let pts = Int((q.bands[b].nodes[k] * 1440).rounded())
        #expect(BandsHandles().chipValue(.node(band: b, node: k), editor.recipe) == "node 4 · \(pts > 0 ? "+" : "")\(pts) pt")
        Self.drag(editor, by: CGVector(dx: 0, dy: -2000))
        #expect(editor.recipe.bands?.bands[b].nodes[k] == Band.nodeRange.lowerBound)
        // The body moves the offset.
        editor.select(.band(b))
        WallpaperHandlesTests.oneStep(editor, "band body") { Self.drag(editor, by: CGVector(dx: 0, dy: 47)) }
        q = try #require(editor.recipe.bands)
        #expect(Self.close(q.bands[b].offset, p.bands[b].offset + ctx.working(CGVector(dx: 0, dy: 47)).y, 1e-6))
        #expect(BandsHandles().chipValue(.band(b), editor.recipe) == "offset " + String(format: "%.2f", q.bands[b].offset))
        // Scroll: wave height; ⌥ the edge; over another band, nothing.
        let here = try #require(BandsHandles().position(of: .band(b), try Self.ctx(editor)))
        #expect(BandsHandles().scrollTarget(at: CGPoint(x: here.x, y: here.y + 4), try Self.ctx(editor)) == [.band(b)])
        #expect(BandsHandles().scrollTarget(at: CGPoint(x: 360, y: 4), try Self.ctx(editor)) == nil)
        let h0 = q.bands[b].waveHeight, e0 = q.bands[b].edge
        WallpaperHandlesTests.oneStep(editor, "wave height") { editor.scrollSelection(steps: 2, softness: false, ended: true) }
        editor.scrollSelection(steps: -3, softness: true, ended: true)
        q = try #require(editor.recipe.bands)
        #expect(Self.close(q.bands[b].waveHeight, h0 + 0.01, 1e-9) && Self.close(q.bands[b].edge, e0 - 0.06, 1e-9))
        // The card's Edge: Hard is 0, Soft the default 0.3.
        #expect(WallpaperSelectionCard.edge(soft: false, from: 0.4) == 0 && WallpaperSelectionCard.edge(soft: true, from: 0) == 0.3)
        editor.select(.node(band: b, node: 0))
        #expect(WallpaperSelectionCard.title(editor.selection, editor.recipe) == "Band \(b + 1) of \(n)")
        #expect(editor.selectedTones == [q.bands[b].tone] && editor.canRemoveSelection)
    }
}
