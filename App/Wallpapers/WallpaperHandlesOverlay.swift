import AppKit
import KoppsaWallpaper
import SwiftUI

/// The handles over the preview (doc 10 3.1; screen 73): a layer of its own, reaching 12 past the image so edge
/// points show whole, never part of the render. It draws the form's guides, knobs and handles, takes the mouse
/// (click, ⌘-click, box, drag with ⇧ snapping and ⌥ duplicating, double-click to add, ⌥-click on a line) and the
/// scroll wheel over a selected element, and shows the label chip next to the selected element.
struct WallpaperHandlesOverlay: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    /// The preview's size in points.
    let size: CGSize
    /// A press on the preview: the editor takes the keyboard.
    var onPress: () -> Void = {}

    private enum Press {
        case element(WallpaperElement)
        /// A press on a tile: a drag selects the range from it (K4a).
        case range(WallpaperElement)
        case knob(HandleKnob)
        /// Flow: a brush stroke (K4a).
        case stroke
        case box(start: CGPoint, adding: Bool, base: [WallpaperElement])
        case done
    }

    @State private var press: Press?
    @State private var box: CGRect?
    @State private var hover: CGPoint?
    @State private var lastEmptyClick: (time: TimeInterval, point: CGPoint)?
    @State private var lastElementClick: (time: TimeInterval, element: WallpaperElement)?
    @State private var scroll = HandleScrollMonitor()

    private var bleed: CGFloat { M.handleBleed }

    private var context: HandleContext? {
        var ctx = editor.handleContext(size)
        ctx?.hover = hover
        if case .knob(let k)? = press { ctx?.activeKnob = k }
        return ctx
    }

    var body: some View {
        let ctx = context
        ZStack(alignment: .topLeading) {
            if let ctx, let handles = editor.handles {
                Canvas { gc, _ in
                    gc.translateBy(x: bleed, y: bleed)
                    if editor.showsHandles { draw(handles.drawing(ctx), in: &gc) }
                    if let box { draw(box: box, in: &gc) }
                    if editor.recipe.flow != nil { drawBrush(ctx, in: &gc) }
                }
                .allowsHitTesting(false)
            }
            Color.clear
                .contentShape(Rectangle())
                .gesture(mouse)
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let p):
                        hover = CGPoint(x: p.x - bleed, y: p.y - bleed)
                        let inside = CGRect(origin: .zero, size: size).contains(hover ?? .zero)
                        if editor.pointerOverPreview != inside { editor.pointerOverPreview = inside }
                    case .ended:
                        hover = nil
                        if editor.pointerOverPreview { editor.pointerOverPreview = false }
                    }
                }
            if let brush = brushChip(ctx) {
                WallpaperBrushChip(editor: editor)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { chipSize = $0 }
                    .offset(x: brush.x + bleed, y: brush.y + bleed)
                    .allowsHitTesting(false)
            } else if let chip = chipPlacement(ctx) {
                WallpaperLabelChip(editor: editor, element: chip.element)
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { chipSize = $0 }
                    .offset(x: chip.origin.x + bleed, y: chip.origin.y + bleed)
            }
        }
        .frame(width: size.width + 2 * bleed, height: size.height + 2 * bleed)
        .onAppear { scroll.install { input, option in takeScroll(input, option: option) } }
        .onDisappear { scroll.remove() }
        .accessibilityHidden(true)
    }

    @State private var chipSize: CGSize = .zero

    // MARK: Drawing (screen 73)

    /// Guides clipped to the preview; knobs and handles outside it as half dots on its edge (K4).
    private func draw(_ drawing: HandleDrawing, in gc: inout GraphicsContext) {
        let d = drawing.fitted(to: size)
        let preview = Path(CGRect(origin: .zero, size: size))
        gc.drawLayer { layer in
            layer.clip(to: preview)
            for guide in d.guides { stroke(guide, in: &layer) }
        }
        if !d.knobsOnTop { draw(knobs: d.knobs, preview: preview, in: &gc) }
        let selected = Set(editor.selection)
        for h in d.handles {
            if h.onEdge {
                gc.drawLayer { layer in
                    layer.clip(to: preview)
                    draw(handle: h, selected: selected.contains(h.element), in: &layer)
                }
            } else {
                draw(handle: h, selected: selected.contains(h.element), in: &gc)
            }
        }
        if d.knobsOnTop { draw(knobs: d.knobs, preview: preview, in: &gc) }
    }

    private func stroke(_ guide: HandleDrawing.Guide, in gc: inout GraphicsContext) {
        let dashed = StrokeStyle(lineWidth: M.guideWidth, dash: M.guideDash)
        switch guide.style {
        case .line: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleGuide), lineWidth: M.guideWidth)
        case .dashed: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleSpread), style: dashed)
        case .tangent: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleRing), lineWidth: M.tangentLine)
        case .axis: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleAxis), lineWidth: M.axisLine)
        case .outline: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleOutline), style: dashed)
        case .circle: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleCircle), style: dashed)
        case .faint: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleFaint), style: dashed)
        case .boundary: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleBoundary), lineWidth: M.guideWidth)
        case .divider:
            gc.stroke(guide.path, with: .color(KColor.wallpaperHandleDivider),
                      style: StrokeStyle(lineWidth: M.axisLine, dash: M.guideDash))
        case .selection: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleRing), lineWidth: M.handleRing)
        case .push: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleFaint), style: pushLine)
        case .pushSelected: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleAxis), style: pushLine)
        case .trail:
            gc.stroke(guide.path, with: .color(KColor.wallpaperHandleTrail),
                      style: StrokeStyle(lineWidth: M.pushLine, lineCap: .round, dash: M.guideDash))
        case .brush: gc.stroke(guide.path, with: .color(KColor.wallpaperHandleAxis), lineWidth: M.brushLine)
        }
    }

    private var pushLine: StrokeStyle { StrokeStyle(lineWidth: M.pushLine, lineCap: .round, lineJoin: .round) }

    // MARK: Flow's brush (screen 83)

    /// The brush: a circle of its size round the pointer with a small ring at its centre, and the stroke's trail.
    private func drawBrush(_ ctx: HandleContext, in gc: inout GraphicsContext) {
        let preview = Path(CGRect(origin: .zero, size: size))
        gc.drawLayer { layer in
            layer.clip(to: preview)
            if let points = editor.stroke, points.count > 1 {
                var trail = Path()
                trail.addLines(points)
                stroke(.init(path: trail, style: .trail), in: &layer)
            }
            if let at = editor.stroke?.last ?? hover, CGRect(origin: .zero, size: size).contains(at) {
                let r = ctx.viewLength(editor.brush.size / M.referencePoints)
                stroke(.init(path: circle(at, r), style: .brush), in: &layer)
                stroke(.init(path: circle(at, M.brushCentre), style: .brush), in: &layer)
            }
        }
    }

    /// The brush's chip to the right of its circle while the pointer is over the preview.
    private func brushChip(_ ctx: HandleContext?) -> CGPoint? {
        guard let ctx, editor.recipe.flow != nil, let at = editor.stroke?.last ?? hover,
              CGRect(origin: .zero, size: size).contains(at) else { return nil }
        let r = ctx.viewLength(editor.brush.size / M.referencePoints)
        let x = min(max(at.x + r + M.chipInset + M.brushChipGap, M.chipInset), size.width - chipSize.width - M.chipInset)
        let y = min(max(at.y - M.chipHeight / 2, M.chipInset), size.height - chipSize.height - M.chipInset)
        return CGPoint(x: x, y: y)
    }

    private func draw(knobs: [HandleDrawing.Knob], preview: Path, in gc: inout GraphicsContext) {
        for knob in knobs {
            if knob.onEdge {
                gc.drawLayer { layer in
                    layer.clip(to: preview)
                    draw(knob: knob, in: &layer)
                }
            } else {
                draw(knob: knob, in: &gc)
            }
        }
    }

    private func draw(knob: HandleDrawing.Knob, in gc: inout GraphicsContext) {
        switch knob.style {
        case .solid:
            gc.fill(circle(knob.centre, M.spreadKnob), with: .color(KColor.wallpaperHandleRing))
        case .hollow:
            let c = circle(knob.centre, M.tangentKnob)
            gc.fill(c, with: .color(KColor.wallpaperHandleKnob))
            gc.stroke(c, with: .color(KColor.wallpaperHandleRing), lineWidth: M.tangentKnobRing)
        case .centre:
            let c = circle(knob.centre, M.centreHandleRadius)
            gc.fill(c, with: .color(KColor.wallpaperHandleRing))
            gc.stroke(c, with: .color(KColor.wallpaperHandleRing), lineWidth: M.handleRing)
        }
    }

    private func draw(handle h: HandleDrawing.Handle, selected: Bool, in gc: inout GraphicsContext) {
        defer {
            if let kind = WallpaperToneMark.Kind(editor.recipe.tone(of: h.element)) {
                WallpaperToneMark.draw(kind, onCircle: h.centre, radius: selected ? h.selectedRadius : h.radius, in: &gc)
            }
        }
        if selected {
            let halo = h.halo ?? (h.fill, h.selectedRadius + M.handleHalo)
            gc.stroke(circle(h.centre, halo.radius), with: .color(halo.color.opacity(M.handleHaloOpacity)),
                      lineWidth: M.handleHaloWidth)
            let c = circle(h.centre, h.selectedRadius)
            gc.fill(c, with: .color(h.fill))
            gc.stroke(c, with: .color(KColor.wallpaperHandleRing), lineWidth: M.handleSelectedRing)
        } else {
            let c = circle(h.centre, h.radius)
            gc.fill(c, with: .color(h.fill))
            gc.stroke(c, with: .color(KColor.wallpaperHandleRing), lineWidth: M.handleRing)
        }
    }

    private func draw(box: CGRect, in gc: inout GraphicsContext) {
        gc.stroke(Path(box), with: .color(KColor.wallpaperHandleSpread),
                  style: StrokeStyle(lineWidth: M.guideWidth, dash: M.guideDash))
    }

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    }

    // MARK: The label chip

    private func chipPlacement(_ ctx: HandleContext?) -> (element: WallpaperElement, origin: CGPoint)? {
        guard let ctx, editor.showsHandles, editor.tonePicker != .preview, let handles = editor.handles,
              let chip = handles.chip(ctx)
        else { return nil }
        let e = chip.element, raw = chip.at
        // An element off the preview labels its edge dot (K4).
        let p = CGPoint(x: min(max(raw.x, 0), size.width), y: min(max(raw.y, 0), size.height))
        let x = min(max(p.x + M.chipOffsetX, M.chipInset), size.width - chipSize.width - M.chipInset)
        let y = min(max(p.y + M.chipOffsetY, M.chipInset), size.height - chipSize.height - M.chipInset)
        return (e, CGPoint(x: x, y: y))
    }

    // MARK: Mouse

    private var mouse: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { g in
                let p = CGPoint(x: g.location.x - bleed, y: g.location.y - bleed)
                let start = CGPoint(x: g.startLocation.x - bleed, y: g.startLocation.y - bleed)
                if press == nil { begin(at: start) }
                let delta = CGVector(dx: p.x - start.x, dy: p.y - start.y)
                let flags = NSEvent.modifierFlags
                switch press {
                case .element:
                    editor.dragSelection(by: delta, snap: flags.contains(.shift),
                                         alternate: flags.contains(.option) && editor.handles?.allowsAdding == false, size: size)
                case .range(let e):
                    if hypot(delta.dx, delta.dy) > 2 { editor.selectRange(from: e, to: p, size: size) }
                case .stroke:
                    editor.extendStroke(to: p, size: size)
                case .knob(let k):
                    editor.dragKnob(k, to: p, snap: flags.contains(.shift), from: start, size: size)
                case .box(let s, let adding, let base):
                    let rect = CGRect(x: min(s.x, p.x), y: min(s.y, p.y), width: abs(p.x - s.x), height: abs(p.y - s.y))
                    box = rect
                    let inside = editor.elements(in: rect, size: size)
                    editor.setSelection(adding ? base + inside : inside)
                case .done, nil: break
                }
            }
            .onEnded { g in
                let p = CGPoint(x: g.location.x - bleed, y: g.location.y - bleed)
                let moved = hypot(g.translation.width, g.translation.height) > 2
                switch press {
                case .element(let e):
                    editor.endDrag()
                    // A click (no drag) on one of several selected elements selects just it.
                    if !moved, !NSEvent.modifierFlags.contains(.command), editor.selection.count > 1 { editor.select(e) }
                    if !moved { elementClick(e) }
                case .range(let e):
                    if !moved { editor.select(e) }
                case .stroke:
                    if editor.stroke != nil, !editor.endStroke(size: size), !moved { flowClick(at: p) }
                case .knob:
                    editor.endDrag()
                case .box(_, let adding, _):
                    if !moved { emptyClick(at: p, adding: adding) }
                case .done, nil: break
                }
                press = nil
                box = nil
            }
    }

    private func begin(at p: CGPoint) {
        onPress()
        let flags = NSEvent.modifierFlags
        guard let handles = editor.handles, let ctx = editor.handleContext(size) else {
            press = .done
            return
        }
        // Flow: the pointer is the push brush (K4a); a click without a drag selects a push.
        if editor.recipe.flow != nil {
            guard CGRect(origin: .zero, size: size).contains(p) else {
                press = .done
                return
            }
            editor.beginStroke(at: p)
            press = .stroke
            return
        }
        let hit = editor.handlesVisible ? handles.hit(p, ctx) : nil
        switch hit {
        case .knob(let k)?:
            editor.beginDrag()
            press = .knob(k)
        case .element(let e)?:
            if flags.contains(.command) {
                editor.select(e, extending: true)
                press = .done
                return
            }
            if handles.range(from: e, to: p, ctx) != nil {
                editor.select(e)
                press = .range(e)
                return
            }
            if !editor.selection.contains(e) { editor.select(e) }
            editor.beginDrag()
            if flags.contains(.option), handles.allowsAdding { editor.duplicateForDrag() }
            press = .element(e)
        case nil:
            if flags.contains(.option), let line = handles.lineHit(p, ctx) {
                editor.insertLine(line)
                press = .done
                return
            }
            let adding = flags.contains(.command)
            if handles.allowsMany {
                press = .box(start: p, adding: adding, base: adding ? editor.selection : [])
            } else {
                emptyClick(at: p, adding: adding)
                press = .done
            }
        }
    }

    /// A click on an element: a double-click splits it (Rings, Stripes).
    private func elementClick(_ e: WallpaperElement) {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastElementClick, last.element == e, now - last.time <= NSEvent.doubleClickInterval {
            lastElementClick = nil
            editor.splitElement(e, size: size)
            return
        }
        lastElementClick = (now, e)
    }

    /// Flow: a click selects the push under it (handles on), else clears the selection.
    private func flowClick(at p: CGPoint) {
        guard editor.handlesVisible, let handles = editor.handles, let ctx = editor.handleContext(size),
              case .element(let e)? = handles.hit(p, ctx) else {
            editor.clearSelection()
            return
        }
        editor.select(e)
    }

    /// A click on empty preview: a double-click adds an element; a single click clears the selection.
    private func emptyClick(at p: CGPoint, adding: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastEmptyClick, now - last.time <= NSEvent.doubleClickInterval,
           hypot(last.point.x - p.x, last.point.y - p.y) < M.hitSlop {
            lastEmptyClick = nil
            editor.addElement(at: p, size: size)
            return
        }
        lastEmptyClick = (now, p)
        if !adding { editor.clearSelection() }
    }

    // MARK: Scroll (doc 10 3.1)

    /// Scroll over a selected element changes its main size; ⌥ its softness. Elsewhere the event goes on.
    private func takeScroll(_ input: KScrollInput, option: Bool) -> Bool {
        // Flow: scroll over the preview (no drag) sizes the brush, ⌥ its strength.
        if editor.recipe.flow != nil, let hover, CGRect(origin: .zero, size: size).contains(hover) {
            if editor.stroke == nil { editor.scrollBrush(steps: input.steps, strength: option) }
            return true
        }
        guard let hover, editor.handlesVisible, let handles = editor.handles, let ctx = editor.handleContext(size),
              let targets = handles.scrollTarget(at: hover, ctx) else { return false }
        editor.scroll(targets, steps: input.steps, softness: option, ended: input.ended)
        return true
    }
}

/// The scroll wheel over the preview, taken only when the handler wants it (over a selected element).
@MainActor final class HandleScrollMonitor {
    private var token: Any?

    func install(_ handler: @escaping @MainActor (KScrollInput, Bool) -> Bool) {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            let taken = MainActor.assumeIsolated { () -> Bool in
                guard let input = KScrollInput.from(event) else { return false }
                return handler(input, event.modifierFlags.contains(.option))
            }
            return taken ? nil : event
        }
    }

    func remove() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
    }
}

/// The label chip next to the selected element (screen 73): its tone dot, the tone's name, the main value in mono.
/// The dot opens the tone picker.
struct WallpaperLabelChip: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    let element: WallpaperElement

    var body: some View {
        let ref = editor.recipe.tone(of: element)
        let table = editor.toneTable
        let fill = ref.flatMap { r in table.map { WallpaperToneColour.solid($0.resolve(r)) } } ?? KColor.well
        let title = editor.handles?.chipTitle(element, editor.recipe)
        // Tiles name the selection as a whole: "4 tiles".
        let value = editor.recipe.tiles != nil ? TilesHandles.chipCount(editor.selection.count)
            : editor.handles?.chipValue(element, editor.recipe) ?? ""
        Button { if ref != nil || editor.recipe.tiles != nil { editor.openTonePicker(.preview) } } label: {
            HStack(spacing: M.chipGap) {
                if title == nil {
                    Circle().fill(fill)
                        .overlay { Circle().strokeBorder(KColor.wallpaperHandleRing, lineWidth: M.chipDotRing) }
                        .overlay(alignment: .topTrailing) { WallpaperToneMark(kind: .init(ref)) }
                        .frame(width: M.chipDot, height: M.chipDot)
                }
                if title != "" {
                    Text(title ?? WallpaperToneNames.name(ref, table)).textStyle(KType.caption)
                        .foregroundStyle(KColor.wallpaperHandleRing)
                }
                Text(value).textStyle(KType.monoKey).foregroundStyle(KColor.wallpaperChipValue)
            }
            .padding(.leading, title == nil ? M.chipLeading : M.chipTrailing)
            .padding(.trailing, M.chipTrailing)
            .frame(height: M.chipHeight)
            .background(KColor.wallpaperChipFill, in: Capsule())
            .overlay { Capsule().strokeBorder(KColor.wallpaperChipStroke, lineWidth: KMetrics.Stroke.hairline) }
            .fixedSize()
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(title ?? "Tone, \(WallpaperAccessibility.tone(ref, table))")
        .help("Change tone (↵)")
    }
}

/// A tone slot's name: the palette tone's name, else its position ("Tone 3").
enum WallpaperToneNames {
    static func name(_ ref: ToneRef?, _ table: ToneTable?) -> String {
        guard let ref else { return "" }
        if ref.isCustom { return customTitle }
        guard let table else { return "" }
        if let i = table.entries.firstIndex(where: { $0.id == ref.tone }) {
            return table.entries[i].name ?? "Tone \(i + 1)"
        }
        return "Tone"
    }

    static func name(of entry: ToneTable.Entry, at i: Int) -> String { entry.name ?? "Tone \(i + 1)" }

    /// A custom slot's name, in the Selection card next to its swatch.
    static let customTitle = "Custom colour"

    /// "· mixed", "· adjusted" or "· mixed, adjusted" (screen 84), or nothing for the pure tone.
    static func suffix(_ refs: [ToneRef]) -> String? {
        let mixed = refs.contains { !$0.isCustom && ($0.mix?.amount ?? 0) > 0 }
        let adjusted = refs.contains { !$0.isCustom && ($0.lightnessShift != 0 || $0.chromaScale != 1 || $0.hueShift != 0
            || $0.opacity != 1) }
        switch (mixed, adjusted) {
        case (true, true): return "· mixed, adjusted"
        case (true, false): return "· mixed"
        case (false, true): return "· adjusted"
        case (false, false): return nil
        }
    }
}

/// Flow's brush chip (screen 83): "Push", then the brush size and the stroke it paints.
struct WallpaperBrushChip: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    var body: some View {
        HStack(spacing: M.chipGap) {
            Text("Push").textStyle(KType.caption).foregroundStyle(KColor.wallpaperHandleRing)
            Text(Self.value(editor)).textStyle(KType.monoKey).foregroundStyle(KColor.wallpaperChipValue)
        }
        .padding(.horizontal, M.chipTrailing)
        .frame(height: M.chipHeight)
        .background(KColor.wallpaperChipFill, in: Capsule())
        .overlay { Capsule().strokeBorder(KColor.wallpaperChipStroke, lineWidth: KMetrics.Stroke.hairline) }
        .fixedSize()
    }

    /// "brush 92 pt · stroke 3": the stroke being painted, or the next one.
    static func value(_ editor: WallpaperEditorModel) -> String {
        let n = editor.dragBase?.flow?.pushes.count ?? editor.recipe.flow?.pushes.count ?? 0
        return "brush \(Int(editor.brush.size.rounded())) pt · stroke \(min(n + 1, FlowParams.maxPushes))"
    }
}
