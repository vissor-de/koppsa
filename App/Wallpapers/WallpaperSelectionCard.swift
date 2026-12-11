import KoppsaWallpaper
import SwiftUI

/// The Selection card (doc 10 3.7; screens 73 to 78), between the inspector's header and Composition while something
/// is selected: what is selected and where it is in the order, its tone chip (the tone picker), its own properties
/// and Remove. Several mesh points show "4 points" and the values they share; values that differ read "mixed", and
/// a change sets every selected point. Radial's centre and focal point have no tone and are never removed. K4a adds
/// rings (79), stripes (80), tiles (81, several at once), Dots' gradient ends (82) and Flow's pushes (83).
struct WallpaperSelectionCard: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    private var recipe: WallpaperRecipe { editor.recipe }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.selectionRadius, style: .continuous)
        VStack(alignment: .leading, spacing: M.selectionGap) {
            title
            if !editor.selectedTones.isEmpty { WallpaperToneChip(editor: editor) }
            properties
            if Self.removable(editor.primary) { remove }
        }
        .padding(M.selectionPadding)
        .background(KColor.wallpaperSelectionFill, in: shape)
        .overlay { shape.strokeBorder(KColor.wallpaperSelectionStroke, lineWidth: KMetrics.Stroke.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selection")
    }

    // MARK: Title

    private var title: some View {
        HStack {
            Text(Self.title(editor.selection, recipe)).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            Spacer(minLength: KMetrics.Space.x8)
            if let count = Self.count(editor.selection, recipe) {
                Text(count).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
            }
        }
    }

    /// Radial's and Rings' centre, the focal point and Dots' ends stay; tiles are hidden instead (the card's Hide
    /// tiles); everything else has Remove (disabled at the form's minimum).
    static func removable(_ e: WallpaperElement?) -> Bool {
        switch e {
        case .centre?, .focal?, .start?, .end?, .tile?, nil: false
        default: true
        }
    }

    /// "Point, column 3, row 2", "4 points", "Stop 2 of 5", "Band 2 of 5", "Shape 2 of 5", "Focal point".
    static func title(_ selection: [WallpaperElement], _ recipe: WallpaperRecipe) -> String {
        guard let e = selection.last else { return "" }
        let n = recipe.elements.count
        if selection.count > 1 {
            switch e {
            case .point: return "\(selection.count) points"
            case .stop: return "\(selection.count) stops"
            case .band, .node: return "\(selection.count) bands"
            case .ring: return "\(selection.count) rings"
            case .stripe: return "\(selection.count) stripes"
            case .shape: return "\(selection.count) shapes"
            case .tile: return TilesHandles.count(selection.count)
            case .push: return "\(selection.count) strokes"
            case .centre, .focal, .start, .end: break
            }
        }
        switch e {
        case .tile(let k):
            let columns = recipe.tiles?.columns ?? 1
            return "Tile, column \(k % columns + 1), row \(k / columns + 1)"
        case .start: return "Gradient start"
        case .end: return "Gradient end"
        case .push(let i): return "Stroke \(i + 1) of \(recipe.flow?.pushes.count ?? 0)"
        case .centre: return "Centre"
        case .focal: return "Focal point"
        case .shape(let i): return "Shape \(i + 1) of \(recipe.aurora?.shapes.count ?? 0)"
        case .node(let b, _): return "Band \(b + 1) of \(n)"
        case .point(let i):
            let columns = recipe.mesh?.columns ?? 1
            return "Point, column \(i % columns + 1), row \(i / columns + 1)"
        case .stop(let i): return "Stop \(i + 1) of \(n)"
        case .band(let i): return "Band \(i + 1) of \(n)"
        case .ring(let i): return "Ring \(i + 1) of \(n)"
        case .stripe(let i): return "Stripe \(i + 1) of \(n)"
        }
    }

    /// "1 of 16" for one mesh point (73); the other titles carry their count.
    static func count(_ selection: [WallpaperElement], _ recipe: WallpaperRecipe) -> String? {
        guard selection.count == 1, case .point(let i)? = selection.last else { return nil }
        return "\(i + 1) of \(recipe.elements.count)"
    }

    // MARK: Properties

    @ViewBuilder private var properties: some View {
        let c = WallpaperControls(editor: editor)
        switch editor.primary {
        case .point?: pointProperties
        case .stop(let i)?: stopProperties(i)
        case .focal?: focalProperties(c)
        case .centre?: centreProperties
        case .shape?: shapeProperties(c)
        case .band(let b)?, .node(let b, _)?: bandProperties(c, b)
        case .ring(let i)?: ringProperties(c, i)
        case .stripe(let i)?: stripeProperties(c, i)
        case .tile?: tileProperties(c)
        case .start?, .end?: gradientProperties
        case .push(let i)?: pushProperties(i)
        default: EmptyView()
        }
    }

    private var points: [Int] {
        editor.selection.compactMap { e -> Int? in if case .point(let i) = e { i } else { nil } }
    }

    @ViewBuilder private var pointProperties: some View {
        let pts = points.compactMap { recipe.mesh?.points[safe: $0] }
        ruler("Spread", MeshPoint.spreadRange, values: pts.map(\.spread)) { p, v in p.spread = v }
        ruler("Pinch", 0...1, values: pts.map(\.pinch)) { p, v in p.pinch = v }
        WallpaperValueRow(label: "Tangent", value: Self.tangentText(pts))
        ruler("Opacity", 0...1, scale: 100, decimals: 0, suffix: "%", values: pts.map(\.opacity)) { p, v in p.opacity = v }
    }

    /// "24° · 0.32": the tangent's angle and length, or "mixed".
    static func tangentText(_ pts: [MeshPoint]) -> String {
        guard let first = pts.first else { return "" }
        let same = pts.allSatisfy { $0.tangentAngle == first.tangentAngle && $0.tangentLength == first.tangentLength }
        guard same else { return "mixed" }
        return "\(Int(first.tangentAngle.rounded()))° · " + String(format: "%.2f", first.tangentLength)
    }

    /// A ruler over the selected points: the primary's value, "mixed" when they differ; a drag sets them all (one
    /// step when it ends).
    private func ruler(_ name: String, _ range: ClosedRange<Double>, scale: Double = 1, decimals: Int = 2,
                       suffix: String = "", values: [Double],
                       set: @escaping (inout MeshPoint, Double) -> Void) -> some View {
        let shown = (range.lowerBound * scale)...(range.upperBound * scale)
        let spec = KDialSpec(name: name, range: shown, zero: shown.lowerBound, step: KDialSpec.defaultStep(shown),
                             format: KValueFormat(decimals: decimals, suffix: suffix))
        let mixed = Set(values).count > 1
        let editor = editor
        let targets = points
        return KCompactRuler(spec, value: Binding(get: { (values.last ?? range.lowerBound) * scale },
                                                  set: { v in
                                                      editor.live { r in
                                                          for i in targets { r.editPoint(i) { set(&$0, v / scale) } }
                                                      }
                                                  }),
                             valueText: mixed ? "mixed" : nil,
                             onCommit: { _ in editor.commit() })
    }

    @ViewBuilder private func stopProperties(_ i: Int) -> some View {
        if let stop = recipe.stops[safe: i] {
            // Conic's stops sit at angles round the circle (76): "Angle 150°".
            if let p = recipe.conic {
                WallpaperValueRow(label: "Angle", value: "\(Int(ConicHandles.angle(of: stop, p).rounded()))°")
            } else {
                WallpaperValueRow(label: "Position", value: "\(Int((stop.position * 100).rounded()))%")
            }
            VStack(alignment: .leading, spacing: M.rulerHeaderGap) {
                Text("Next blend").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                KSegmented("Next blend", selection: Binding(get: { Self.blendChoice(stop.easing) },
                                                            set: { editor.setEasing(i, $0) }),
                           options: [(Easing.smooth, "Smooth"), (.linear, "Linear"), (.easeOut, "Ease"), (.hard, "Hard")]
                               .map { (value: $0.0, title: $0.1) },
                           size: .tight, fills: true)
            }
        }
    }

    // MARK: Radial (75)

    /// The focal point: its offset from the centre (pt at 1440) and its angle, as 75 draws it (no Focal softness
    /// since the design pass after phase K).
    @ViewBuilder private func focalProperties(_ c: WallpaperControls) -> some View {
        // Audit 3, D99 (screen 75): "Focal offset 45 pt" and "Focal angle 207°", no second Offset row.
        if let p = recipe.radial {
            c.ruler("Focal offset", WallpaperRange.focalDistance, decimals: 0, suffix: " pt",
                    scale: Self.focalPointsPerUnit(p), get: { $0.radial?.focalDistance },
                    set: { r, v in r.editRadial { $0.focalDistance = v } })
            c.fullAngle("Focal angle", get: { $0.radial?.focalAngle }, set: { r, v in r.editRadial { $0.focalAngle = v } })
        }
    }

    /// Points (at 1440) per unit of focal distance at the focal point's angle: the offset is linear in the distance.
    static func focalPointsPerUnit(_ p: RadialParams) -> Double {
        var unit = p
        unit.focalDistance = 1
        return max(RadialHandles.focalOffset(unit), .ulpOfOne) * KMetrics.Wallpaper.referencePoints
    }

    @ViewBuilder private var centreProperties: some View {
        if let p = recipe.rings {
            WallpaperValueRow(label: "Position",
                              value: "\(Int((p.center.x * 100).rounded()))% · \(Int((p.center.y * 100).rounded()))%")
        }
        if let p = recipe.radial {
            WallpaperValueRow(label: "Position",
                              value: "\(Int((p.center.x * 100).rounded()))% · \(Int((p.center.y * 100).rounded()))%")
            WallpaperValueRow(label: "Radius", value: "\(Int((p.radius * M.referencePoints).rounded())) pt")
        }
    }

    // MARK: Aurora (77)

    private var shapes: [Int] {
        editor.selection.compactMap { e -> Int? in if case .shape(let i) = e { i } else { nil } }
    }

    /// Size (pt at 1440), Softness, Blend, then Stretch, Rotation, Opacity and the order buttons. A change sets
    /// every selected shape.
    @ViewBuilder private func shapeProperties(_ c: WallpaperControls) -> some View {
        let targets = shapes
        let primary = targets.last ?? 0
        let get: (WallpaperRecipe, KeyPath<AuroraShape, Double>) -> Double? = { r, k in r.aurora?.shapes[safe: primary]?[keyPath: k] }
        let set: (inout WallpaperRecipe, WritableKeyPath<AuroraShape, Double>, Double) -> Void = { r, k, v in
            for i in targets { r.editShape(i) { $0[keyPath: k] = v } }
        }
        c.ruler("Size", AuroraShape.sizeRange, decimals: 0, suffix: " pt", scale: M.referencePoints,
                get: { get($0, \.size) }, set: { set(&$0, \.size, $1) })
        c.ruler("Softness", 0...1, get: { get($0, \.softness) }, set: { set(&$0, \.softness, $1) })
        // Audit 3, D100 (screen 77): the label above its four segments.
        c.above("Blend", options: AuroraShape.Blend.allCases.map { ($0, AuroraHandles.blendTitle($0)) },
                 get: { $0.aurora?.shapes[safe: primary]?.blend },
                 set: { r, v in for i in targets { r.editShape(i) { $0.blend = v } } })
        c.ruler("Stretch", AuroraShape.stretchRange, get: { get($0, \.stretch) }, set: { set(&$0, \.stretch, $1) })
        c.angle("Rotation", get: { get($0, \.rotation) }, set: { set(&$0, \.rotation, $1) })
        c.ruler("Opacity", 0...1, decimals: 0, suffix: "%", scale: 100, get: { get($0, \.opacity) },
                set: { set(&$0, \.opacity, $1) })
        if targets.count == 1 {
            HStack(spacing: M.selectionGap) {
                orderButton("Bring forward", by: 1, primary)
                orderButton("Send back", by: -1, primary)
            }
        }
    }

    private func orderButton(_ title: String, by: Int, _ i: Int) -> some View {
        let n = recipe.aurora?.shapes.count ?? 0
        let j = i + by
        return Button(title) { editor.moveShape(i, by: by) }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
            .disabled(!(0..<n).contains(j))
    }

    // MARK: Bands (78)

    /// Wave height (pt at 1440), Wave length, Edge (Hard, Soft), then Phase.
    @ViewBuilder private func bandProperties(_ c: WallpaperControls, _ b: Int) -> some View {
        c.ruler("Wave height", Band.waveHeightRange, decimals: 0, suffix: " pt", scale: M.referencePoints,
                get: { $0.bands?.bands[safe: b]?.waveHeight }, set: { r, v in r.editBand(b) { $0.waveHeight = v } })
        c.ruler("Wave length", Band.waveLengthRange, get: { $0.bands?.bands[safe: b]?.waveLength },
                set: { r, v in r.editBand(b) { $0.waveLength = v } })
        c.inline("Edge", options: [(false, "Hard"), (true, "Soft")],
                 get: { ($0.bands?.bands[safe: b]?.edge ?? 0) > 0 },
                 set: { r, soft in r.editBand(b) { $0.edge = Self.edge(soft: soft, from: $0.edge) } })
        c.angle("Phase", get: { $0.bands?.bands[safe: b]?.phase }, set: { r, v in r.editBand(b) { $0.phase = v } })
    }

    // MARK: Rings (79)

    /// Width (pt at 1440; setting it makes the curve Custom), Edge (Hard, Soft), Own offset.
    @ViewBuilder private func ringProperties(_ c: WallpaperControls, _ i: Int) -> some View {
        c.ruler("Width", M.ringWidthRange, decimals: 0, suffix: " pt", scale: M.referencePoints,
                get: { $0.rings?.rings[safe: i]?.width }, set: { r, v in r.editRings { $0 = $0.settingWidth(v, ofRing: i) } })
        c.inline("Edge", options: [(false, "Hard"), (true, "Soft")],
                 get: { ($0.rings?.rings[safe: i]?.edge ?? 0) > 0 },
                 set: { r, soft in r.editRing(i) { $0.edge = Self.ringEdge(soft: soft, from: $0.edge) } })
        if let o = recipe.rings?.rings[safe: i]?.offset {
            WallpaperValueRow(label: "Own offset", value: "\(Int((hypot(o.dx, o.dy) * M.referencePoints).rounded())) pt")
        }
    }

    /// Rings' Edge: Hard is 0; Soft keeps a soft edge or gives the default 0.5 (doc 10 7.3).
    static func ringEdge(soft: Bool, from current: Double) -> Double { soft ? (current > 0 ? current : 0.5) : 0 }

    // MARK: Stripes (80)

    /// Width (its share of the stripes, 1% to 90%; Custom) and Edge softness (pt).
    @ViewBuilder private func stripeProperties(_ c: WallpaperControls, _ i: Int) -> some View {
        c.ruler("Width", M.stripeShareRange, decimals: 0, suffix: "%", scale: 100,
                get: { r in r.stripes.map { Self.share(of: i, in: $0) } },
                set: { r, v in r.editStripes { $0 = Self.setting(share: v, of: i, in: $0) } })
        c.ruler("Edge softness", Stripe.softnessRange, decimals: 0, suffix: " pt",
                get: { $0.stripes?.stripes[safe: i]?.softness }, set: { r, v in r.editStripes { if $0.stripes.indices.contains(i) { $0.stripes[i].softness = v } } })
    }

    static func share(of i: Int, in p: StripesParams) -> Double {
        let total = p.stripes.reduce(0) { $0 + $1.width }
        return total > 0 ? (p.stripes[safe: i]?.width ?? 0) / total : 0
    }

    /// Stripe i's weight for a share of the whole, the others kept.
    static func setting(share s: Double, of i: Int, in p: StripesParams) -> StripesParams {
        guard p.stripes.indices.contains(i) else { return p }
        let others = p.stripes.reduce(0) { $0 + $1.width } - p.stripes[i].width
        let share = min(max(s, 0.001), 0.999)
        return p.settingWidth(others * share / (1 - share), ofStripe: i)
    }

    // MARK: Tiles (81)

    private var tiles: [Int] {
        editor.selection.compactMap { e -> Int? in if case .tile(let k) = e { k } else { nil } }
    }

    /// Fill (Flat, Soft blend, with its angle), Corner radius (an override), Hide tiles, Reset tiles. A change sets
    /// every selected tile; the values shown are the last selected tile's.
    @ViewBuilder private func tileProperties(_ c: WallpaperControls) -> some View {
        let targets = tiles
        let primary = targets.last ?? 0
        let override: (WallpaperRecipe) -> TileOverride? = { r in r.tiles.flatMap { $0.overrides[$0.tileIndex(primary)] } }
        let set: (inout WallpaperRecipe, (inout TileOverride) -> Void) -> Void = { r, f in for k in targets { r.editTile(k, f) } }
        c.inline("Fill", options: [(false, "Flat"), (true, "Soft blend")],
                 get: { if case .soft? = override($0)?.fill { true } else { false } },
                 set: { r, soft in set(&r) { $0.fill = soft ? .soft(angle: Self.softAngle($0.fill)) : .flat } })
        if case .soft(let angle)? = override(recipe)?.fill {
            c.angle("Blend angle", get: { _ in angle }, set: { r, v in set(&r) { $0.fill = .soft(angle: v) } })
        }
        c.ruler("Corner radius", TilesParams.radiusRange, decimals: 0, suffix: " pt",
                get: { r in override(r)?.cornerRadius ?? r.tiles?.cornerRadius },
                set: { r, v in set(&r) { $0.cornerRadius = v } })
        HStack {
            Text("Hide tiles").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            Spacer(minLength: KMetrics.Space.x8)
            // As Show crop of other sizes (A5): the row's label is the only text.
            KToggle("Hide tiles", isOn: Binding(get: { override(editor.recipe)?.hidden ?? false },
                                                set: { v in editor.apply { r in set(&r) { $0.hidden = v } } }),
                    showsTitle: false)
        }
        Button("Reset tiles") { editor.resetTiles() }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
            .disabled(!targets.contains { k in recipe.tiles.map { $0.overrides[$0.tileIndex(k)] != nil } ?? false })
    }

    /// A soft fill's angle, 90° (left to right) when it was flat.
    static func softAngle(_ fill: TileOverride.Fill) -> Double {
        if case .soft(let a) = fill { return a }
        return 90
    }

    // MARK: Dots (82)

    @ViewBuilder private var gradientProperties: some View {
        if let p = recipe.dots {
            WallpaperValueRow(label: "Length", value: "\(DotsHandles.length(p)) pt")
        }
    }

    // MARK: Flow (83)

    @ViewBuilder private func pushProperties(_ i: Int) -> some View {
        if let push = recipe.flow?.pushes[safe: i] {
            WallpaperValueRow(label: "Brush size", value: "\(Int((push.radius * M.referencePoints).rounded())) pt")
            WallpaperValueRow(label: "Strength", value: String(format: "%.2f", push.strength))
        }
    }

    /// 78's Edge is Hard or Soft: Hard is 0; Soft keeps a soft edge or gives the default 0.3 (⌥-scroll sets it finely).
    static func edge(soft: Bool, from current: Double) -> Double { soft ? (current > 0 ? current : 0.3) : 0 }

    /// 74 draws four blends: Ease stands for Ease in and Ease out (the bar's right-click menu has both).
    static func blendChoice(_ e: Easing) -> Easing { e == .easeIn ? .easeOut : e }

    // MARK: Remove

    private var remove: some View {
        Button { editor.removeSelection() } label: {
            Icon(.trash, size: M.actionIcon)
            Text("Remove")
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
        .disabled(!editor.canRemoveSelection)
        .help(editor.canRemoveSelection ? "Remove (⌫)" : "The form keeps at least this many")
    }
}

/// The selected element's tone chip (screens 73, 84): its swatch, the tone's name with "· mixed" or "· adjusted",
/// the hex, a chevron. It opens the tone picker. Several elements on different tones read "mixed".
struct WallpaperToneChip: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    var body: some View {
        let refs = editor.selectedTones
        let table = editor.toneTable
        let shared = refs.dropFirst().allSatisfy { $0 == refs.first }
        let resolved = refs.last.flatMap { r in table?.resolve(r) }
        let shape = RoundedRectangle(cornerRadius: M.toneChipRadius, style: .continuous)
        Button {
            guard !WallpaperPopoverCenter.shared.isClosingClick() else { return }
            editor.tonePicker != nil ? editor.closeTonePicker() : editor.openTonePickerFromKeyboard()
        } label: {
            HStack(spacing: M.toneChipGap) {
                RoundedRectangle(cornerRadius: M.toneChipSwatchRadius, style: .continuous)
                    .fill(resolved.map(WallpaperToneColour.solid) ?? KColor.well)
                    .overlay {
                        RoundedRectangle(cornerRadius: M.toneChipSwatchRadius, style: .continuous)
                            // Audit 3, D106 (screen 88): the tone chip's own stroke, black 10% in light.
                            .strokeBorder(KColor.wallpaperToneChipStroke, lineWidth: KMetrics.Stroke.hairline)
                    }
                    .overlay(alignment: .topTrailing) {
                        WallpaperToneMark(kind: refs.contains(where: \.isCustom) ? .custom
                            : (refs.contains(where: \.isAdjusted) ? .adjusted : nil))
                    }
                    .frame(width: M.toneChipSwatch, height: M.toneChipSwatch)
                HStack(spacing: 0) {
                    Text(shared ? WallpaperToneNames.name(refs.last, table) : "mixed")
                        .foregroundStyle(KColor.textPrimary)
                    if let suffix = WallpaperToneNames.suffix(refs) {
                        Text(" " + suffix).foregroundStyle(KColor.textSecondary)
                    }
                }
                .textStyle(KType.callout)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if shared, let resolved {
                    Text(WallpaperToneColour.hex(resolved)).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                }
                Icon(.chevronDown, size: M.toneChipChevron).foregroundStyle(KColor.textSecondary)
            }
            .padding(.leading, M.toneChipLeading)
            .padding(.trailing, M.toneChipTrailing)
            .frame(height: M.toneChipHeight)
            .background(KColor.well, in: shape)
            .overlay { shape.strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel("Tone, \(shared ? WallpaperAccessibility.tone(refs.last, table) : "mixed")")
        .help("Change tone (↵)")
    }
}

/// Flow's Brush card (screen 83), in the Selection card's place while Flow is open: the push brush's size and
/// strength (kept for the session), and how many strokes the wallpaper has.
struct WallpaperBrushCard: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.selectionRadius, style: .continuous)
        let brush = editor.brush
        VStack(alignment: .leading, spacing: M.selectionGap) {
            Text("Push brush").textStyle(KType.caption).foregroundStyle(KColor.textHint)
            KCompactRuler(KDialSpec(name: "Brush size", range: M.brushSizeRange, zero: M.brushSizeRange.lowerBound,
                                    step: KDialSpec.defaultStep(M.brushSizeRange),
                                    format: KValueFormat(decimals: 0, suffix: " pt")),
                          value: Binding(get: { brush.size }, set: { brush.size = $0 }), onCommit: { _ in })
            KCompactRuler(KDialSpec(name: "Strength", range: M.brushStrengthRange, zero: M.brushStrengthRange.lowerBound,
                                    step: KDialSpec.defaultStep(M.brushStrengthRange),
                                    format: KValueFormat(decimals: 2)),
                          value: Binding(get: { brush.strength }, set: { brush.strength = $0 }), onCommit: { _ in })
            WallpaperValueRow(label: "Strokes", value: "\(editor.recipe.flow?.pushes.count ?? 0)")
            // Clear pushes sits in the card (screen 83; K4b), one step.
            // Audit 3, D103 (screen 83): a 30 high capsule in the well with a swatch.stroke hairline, 12/400 in
            // text.secondary, with the row hover (I57).
            let empty = editor.recipe.flow?.pushes.isEmpty ?? true
            let capsule = Capsule(style: .continuous)
            Button { editor.clearPushes() } label: {
                Text("Clear pushes").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: M.clearPushesHeight)
                    .overlay { capsule.strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline) }
                    .contentShape(capsule)
            }
            .buttonStyle(KRowButtonStyle(radius: M.clearPushesHeight / 2, surface: KColor.wellToken, drawsSurface: true))
            .focusEffectDisabled()
            .disabled(empty)
            .opacity(KMetrics.Control.opacity(enabled: !empty))
        }
        .padding(M.selectionPadding)
        .background(KColor.wallpaperSelectionFill, in: shape)
        .overlay { shape.strokeBorder(KColor.wallpaperSelectionStroke, lineWidth: KMetrics.Stroke.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Push brush")
    }
}
