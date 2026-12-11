import KoppsaColor
import KoppsaWallpaper
import SwiftUI

/// K5a (doc 10 5.5): VoiceOver in the wallpaper editor. Each element with a handle is an adjustable element, read as
/// "Mesh point, column 3, row 2, Sunrise, spread 1.35"; increment and decrement change its main size property by
/// one step; its actions are Change tone, Move left, right, up and down, and Remove, each only where it works.
@MainActor enum WallpaperAccessibility {
    typealias M = KMetrics.Wallpaper

    enum Action: String, CaseIterable, Hashable, Sendable {
        case changeTone = "Change tone"
        case moveLeft = "Move left"
        case moveRight = "Move right"
        case moveUp = "Move up"
        case moveDown = "Move down"
        case remove = "Remove"
    }

    /// One element as VoiceOver reads it.
    struct Element: Hashable, Sendable {
        let element: WallpaperElement
        /// "Mesh point, column 3, row 2, Sunrise".
        let label: String
        /// "spread 1.35"; nil where the element has no size of its own.
        let value: String?
        let actions: [Action]

        /// The whole line, as the brief writes it: label, then value.
        var spoken: String { [label, value].compactMap { $0 }.joined(separator: ", ") }
        var adjustable: Bool { value != nil && WallpaperAccessibility.step(element) != nil }
    }

    // MARK: Reading

    static func element(_ e: WallpaperElement, _ editor: WallpaperEditorModel) -> Element {
        let r = editor.recipe
        let tone = WallpaperToneNames.name(editor.tone(of: e), editor.toneTable)
        let named: (String) -> String = { tone.isEmpty ? $0 : "\($0), \(tone)" }
        let label: String
        var value: String?
        switch e {
        case .point(let i):
            let columns = r.mesh?.columns ?? 1
            label = named("Mesh point, column \(i % columns + 1), row \(i / columns + 1)")
            value = r.mesh?.points[safe: i].map { "spread " + two($0.spread) }
        case .stop(let i):
            label = named("\(r.form.title) stop \(i + 1) of \(r.stops.count)")
            value = r.stops[safe: i].map { stop in
                if let p = r.conic { return "\(Int(ConicHandles.angle(of: stop, p).rounded())) degrees" }
                return "\(Int((stop.position * 100).rounded())) percent"
            }
        case .shape(let i):
            label = named("Aurora shape \(i + 1) of \(r.aurora?.shapes.count ?? 0)")
            value = r.aurora?.shapes[safe: i].map { "size " + two($0.size) }
        case .band(let b):
            label = named("Band \(b + 1)")
            value = r.bands?.bands[safe: b].map { "wave height \(points($0.waveHeight)) points" }
        case .node(let b, let n):
            label = named("Band \(b + 1), wave node \(n + 1)")
            value = r.bands?.bands[safe: b].map { "wave height \(points($0.waveHeight)) points" }
        case .ring(let i):
            label = named("Ring \(i + 1)")
            value = r.rings?.rings[safe: i].map { "width \(points($0.width)) points" }
        case .stripe(let i):
            label = named("Stripe \(i + 1)")
            value = r.stripes.map { "width \(Int((WallpaperSelectionCard.share(of: i, in: $0) * 100).rounded())) percent" }
        case .tile(let k):
            let columns = r.tiles?.columns ?? 1
            label = named("Tile, column \(k % columns + 1), row \(k / columns + 1)")
            value = r.tiles.map { p in
                "corner radius \(Int((p.overrides[p.tileIndex(k)]?.cornerRadius ?? p.cornerRadius).rounded())) points"
            }
        case .start: label = "Dots start"
        case .end: label = "Dots end"
        case .push(let i): label = "Flow push \(i + 1)"
        case .centre: label = r.rings != nil ? "Rings centre" : "Radial centre"
        case .focal:
            label = "Focal point"
            value = r.radial.map { "offset " + two($0.focalDistance) }
        }
        return Element(element: e, label: label, value: value, actions: actions(e, editor))
    }

    /// Change tone where the element has a tone slot; a move where nudging it changes the wallpaper; Remove where the
    /// form allows it (never below its minimum).
    static func actions(_ e: WallpaperElement, _ editor: WallpaperEditorModel) -> [Action] {
        var out: [Action] = []
        if editor.tone(of: e) != nil { out.append(.changeTone) }
        for (action, d) in [(Action.moveLeft, CGVector(dx: -1, dy: 0)), (.moveRight, CGVector(dx: 1, dy: 0)),
                            (.moveUp, CGVector(dx: 0, dy: -1)), (.moveDown, CGVector(dx: 0, dy: 1))]
        where moves(e, by: d, editor) {
            out.append(action)
        }
        if WallpaperSelectionCard.removable(e.owner), editor.canRemove([e.owner]) { out.append(.remove) }
        return out
    }

    /// Nudging the element this way changes the wallpaper (tried on a copy).
    private static func moves(_ e: WallpaperElement, by d: CGVector, _ editor: WallpaperEditorModel) -> Bool {
        guard editor.recipe.tiles == nil, let handles = editor.handles, let ctx = editor.handleContext() else { return false }
        let start = editor.recipe
        var r = start
        let now = HandleContext(recipe: r, table: ctx.table, map: ctx.map, selection: [e])
        let step = CGVector(dx: d.dx * M.nudgeLarge, dy: d.dy * M.nudgeLarge)
        _ = handles.move([e], by: step, start: start, ctx: now, into: &r)
        return r != start
    }

    // MARK: Adjusting

    /// One increment of the element's main size property, in its own units; nil where it has none.
    nonisolated static func step(_ e: WallpaperElement) -> Double? {
        switch e {
        case .point: 0.05
        case .stop: 0.01
        case .shape: 0.05
        case .band, .node: 1 / M.referencePoints * 5
        case .ring: 1 / M.referencePoints
        case .stripe: 0.01
        case .tile: 1
        case .focal: 0.05
        case .start, .end, .push, .centre: nil
        }
    }

    /// Increment (+1) or decrement (-1): one step, one undo step. Returns whether the wallpaper changed.
    @discardableResult static func adjust(_ e: WallpaperElement, by n: Int, _ editor: WallpaperEditorModel) -> Bool {
        guard let step = step(e) else { return false }
        let d = step * Double(n)
        let before = editor.recipe
        var landed = e
        editor.apply { r in
            switch e {
            case .point(let i):
                r.editPoint(i) { $0.spread = clamp($0.spread + d, MeshPoint.spreadRange) }
            case .stop(let i):
                guard let p = r.stops[safe: i]?.position else { return }
                landed = .stop(WallpaperSequence.moveStop(i, to: p + d, in: &r))
            case .shape(let i):
                r.editShape(i) { $0.size = clamp($0.size + d, AuroraShape.sizeRange) }
            case .band(let b), .node(let b, _):
                r.editBand(b) { $0.waveHeight = clamp($0.waveHeight + d, Band.waveHeightRange) }
            case .ring(let i):
                r.editRings { p in
                    guard let w = p.rings[safe: i]?.width else { return }
                    p = p.settingWidth(clamp(w + d, M.ringWidthRange), ofRing: i)
                }
            case .stripe(let i):
                r.editStripes { p in
                    let share = WallpaperSelectionCard.share(of: i, in: p)
                    p = WallpaperSelectionCard.setting(share: clamp(share + d, M.stripeShareRange), of: i, in: p)
                }
            case .tile(let k):
                let base = r.tiles.map { $0.overrides[$0.tileIndex(k)]?.cornerRadius ?? $0.cornerRadius } ?? 0
                r.editTile(k) { $0.cornerRadius = clamp(base + d, TilesParams.radiusRange) }
            case .focal:
                r.editRadial { $0.focalDistance = clamp($0.focalDistance + d, WallpaperRange.focalDistance) }
            case .start, .end, .push, .centre: break
            }
        }
        if landed != e, editor.selection.contains(e) { editor.select(landed) }
        return editor.recipe != before
    }

    /// A custom action: the element is selected first, as a click would; a move is one 10 pt nudge, one step.
    static func perform(_ action: Action, on e: WallpaperElement, _ editor: WallpaperEditorModel) {
        editor.select(e)
        switch action {
        case .changeTone: editor.openTonePickerFromKeyboard()
        case .remove: editor.removeSelection()
        case .moveLeft, .moveRight, .moveUp, .moveDown:
            let s = M.nudgeLarge
            let (dx, dy): (CGFloat, CGFloat) = switch action {
            case .moveLeft: (-s, 0)
            case .moveRight: (s, 0)
            case .moveUp: (0, -s)
            default: (0, s)
            }
            editor.nudge(dx: dx, dy: dy)
            editor.commit()
        }
    }

    // MARK: The preview and home

    /// "Mesh wallpaper from Fuji dawn, 3456 by 2234".
    static func previewLabel(_ editor: WallpaperEditorModel) -> String {
        let palette = editor.paletteName.isEmpty ? "frozen colours" : editor.paletteName
        return "\(editor.recipe.form.title) wallpaper from \(palette), "
            + "\(editor.outputSize.width) by \(editor.outputSize.height)"
    }

    /// A home card: "Dawn fabric, Mesh wallpaper from Fuji dawn, edited 2 hours ago".
    static func cardLabel(name: String, form: WallpaperForm, palette: String?, edited: Date, now: Date) -> String {
        let when = edited > now.addingTimeInterval(-60) ? "just now" : AppLocale.relative(edited, now: now)
        let from = palette.map { " from \($0)" } ?? " from frozen colours"
        return "\(name), \(form.title) wallpaper\(from), edited \(when)"
    }

    /// A tone picker swatch: "Sunrise, tone 3".
    static func swatchLabel(name: String, index i: Int) -> String { "\(name), tone \(i + 1)" }

    /// A custom slot: "custom colour, L 0.62, C 0.140, H 250".
    static func customColour(_ c: OKLCH) -> String {
        "custom colour, L \(two(c.L)), C \(String(format: "%.3f", c.C)), H \(Int(c.h.rounded()) % 360)"
    }

    /// A tone slot for VoiceOver: its custom colour with its values, or the palette tone's name.
    static func tone(_ ref: ToneRef?, _ table: ToneTable?) -> String {
        if let c = ref?.custom { return customColour(c) }
        return WallpaperToneNames.name(ref, table)
    }

    private static func two(_ v: Double) -> String { String(format: "%.2f", v) }
    private static func points(_ v: Double) -> Int { Int((v * M.referencePoints).rounded()) }
    private static func clamp(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }
}

/// The elements over the preview for VoiceOver: one adjustable element at each handle, in Tab order. Drawn nothing
/// and takes no clicks (the handles layer does).
struct WallpaperAccessibilityLayer: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    let size: CGSize

    var body: some View {
        let ctx = editor.handleContext(size)
        ZStack(alignment: .topLeading) {
            if let ctx, let handles = editor.handles {
                ForEach(editor.recipe.tabOrder, id: \.self) { e in
                    if let p = handles.position(of: e, ctx) {
                        WallpaperElementAX(editor: editor, element: e)
                            .frame(width: M.axElement, height: M.axElement)
                            .offset(x: p.x - M.axElement / 2, y: p.y - M.axElement / 2)
                    }
                }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Handles")
    }
}

/// One element for VoiceOver (also the stops bar's chips).
struct WallpaperElementAX: View {
    let editor: WallpaperEditorModel
    let element: WallpaperElement

    var body: some View {
        let ax = WallpaperAccessibility.element(element, editor)
        let base = Color.clear
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel(ax.label)
            .accessibilityValue(ax.value ?? "")
            .accessibilityAddTraits(editor.selection.contains(element) ? .isSelected : [])
            .accessibilityActions {
                ForEach(ax.actions, id: \.self) { action in
                    Button(action.rawValue) { WallpaperAccessibility.perform(action, on: element, editor) }
                }
            }
        if ax.adjustable {
            base.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: WallpaperAccessibility.adjust(element, by: 1, editor)
                case .decrement: WallpaperAccessibility.adjust(element, by: -1, editor)
                @unknown default: break
                }
            }
        } else {
            base
        }
    }
}
