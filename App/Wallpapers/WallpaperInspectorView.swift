import KoppsaColor
import KoppsaEngine
import KoppsaWallpaper
import SwiftUI

/// The editor's inspector (screens 73 to 83): the form's label, name and line with the "…" menu (Reset form); the
/// Selection card while something is selected (K3b); Composition with exactly the controls each screen draws; Tones folded behind
/// a divider; Finish, open, behind another. A drag changes the wallpaper live and is one undo step when it ends.
struct WallpaperInspectorView: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    var session: PaletteSession? = nil
    /// The window's Wallpapers, for the wallpaper menu (K5).
    var model: WallpapersModel? = nil
    @State private var tonesOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var recipe: WallpaperRecipe { editor.recipe }

    static func showsOutputCard(_ editor: WallpaperEditorModel) -> Bool {
        editor.selection.isEmpty && editor.recipe.flow == nil && !editor.describe.isOpen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: M.editorInspectorGap) {
            header
            if let note = editor.paletteNote {
                WallpaperPaletteNoteView(note: note, paletteName: editor.deletedPaletteName) { perform(.changePalette) }
                    .transition(KMotion.transition)
            }
            // Screens 73 to 93: the Output card only with nothing selected, not on Flow (its brush card is there)
            // and not while Describe it is open (86, 91 draw it; 73, 83, 92, 93 do not).
            if Self.showsOutputCard(editor) {
                WallpaperOutputCard(editor: editor).transition(KMotion.transition)
            }
            if editor.recipe.flow != nil {
                WallpaperBrushCard(editor: editor).transition(KMotion.transition)
            }
            if !editor.selection.isEmpty {
                WallpaperSelectionCard(editor: editor).transition(KMotion.transition)
            }
            section("Composition") { WallpaperComposition(editor: editor) }
            WallpaperDivider()
            WallpaperTonesSection(editor: editor, open: $tonesOpen)
            WallpaperDivider()
            section("Finish") { finish }
        }
        // Cards coming and going ease in and out, the cards below moving with them (instant with Reduce Motion).
        .animation(KMotion.appear(reduceMotion: reduceMotion), value: Self.cards(editor, tonesOpen: tonesOpen))
    }

    /// What decides which cards and sections the inspector shows: a change of any eases.
    struct Cards: Hashable {
        let note: Bool
        let output: Bool
        let brush: Bool
        let selection: Bool
        let form: WallpaperForm
        /// Audit 2, I43: the Tones section unfolding, Finish moving down with it.
        var tones = false
    }

    static func cards(_ editor: WallpaperEditorModel, tonesOpen: Bool = false) -> Cards {
        Cards(note: editor.paletteNote != nil, output: showsOutputCard(editor), brush: editor.recipe.flow != nil,
              selection: !editor.selection.isEmpty, form: editor.recipe.form, tones: tonesOpen)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: M.formHeaderGap) {
                Text("Form").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                Text(recipe.form.title).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                Text(Self.description(recipe.form)).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: M.buttonsGap)
            // Screen 94's menu, here too.
            WallpaperMenuButton(frozen: editor.isFrozen, canFollow: editor.canFollowPalette) { perform($0) }
        }
    }

    /// K5: the wallpaper menu's items (screen 59's pattern).
    private func perform(_ action: WallpaperMenu.Action) {
        guard let model, let session else {
            if action == .resetForm { editor.resetForm() }
            return
        }
        model.perform(action, on: editor.recipe.id, session: session, place: .header)
    }

    /// Each form's line, as the screens write it.
    static func description(_ form: WallpaperForm) -> String {
        switch form {
        case .mesh: "Colour points blended into one soft fabric."
        case .linear: "A straight gradient across the frame."
        case .radial: "Colour spreading out from a centre."
        case .conic: "Colour sweeping around a centre."
        case .aurora: "Soft shapes drifting over a ground tone."
        case .bands: "Layered waves of colour, shaped by hand."
        case .rings: "Concentric rings from a centre point."
        case .stripes: "Bands of tone at an angle."
        case .tiles: "A grid of tiles, each a tone or a blend."
        case .dots: "A field of dots that follows a hidden gradient."
        case .flow: "A marbled field where tones swirl."
        }
    }

    // MARK: Finish

    @ViewBuilder private var finish: some View {
        let c = WallpaperControls(editor: editor)
        c.ruler("Grain", WallpaperRange.unit, get: { $0.finish.grainAmount }, set: { $0.finish.grainAmount = $1 })
        c.inline("Grain size", options: [(Finish.GrainSize.fine, "Fine"), (.medium, "Medium"), (.coarse, "Coarse")],
                 get: { $0.finish.grainSize }, set: { $0.finish.grainSize = $1 })
        c.inline("Blend", options: [(Finish.Blend.natural, "Natural"), (.vivid, "Vivid"), (.soft, "Soft")],
                 get: { $0.finish.blend }, set: { $0.finish.blend = $1 })
        c.ruler("Blur", WallpaperRange.blur, decimals: 0, get: { $0.finish.blur }, set: { $0.finish.blur = $1 })
        c.ruler("Light falloff", WallpaperRange.falloff, signed: true,
                get: { $0.finish.falloff }, set: { $0.finish.falloff = $1 })
        c.angle("Rotate", get: { $0.finish.rotation }, set: { $0.finish.rotation = $1 })
        c.ruler("Zoom", WallpaperRange.zoom, suffix: "×", get: { $0.finish.zoom }, set: { $0.finish.zoom = $1 })
        seed
    }

    private var seed: some View {
        HStack {
            Text("Seed").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            Spacer(minLength: KMetrics.Space.x8)
            Text(String(recipe.seed % 1_000_000)).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
            Button { editor.shuffle() } label: {
                Icon(.dice, size: KMetrics.Stepper.compactIcon).foregroundStyle(KColor.textSecondary)
                    .frame(width: M.diceButton, height: M.diceButton)
                    .background { KGhostFill().clipShape(Circle().inset(by: 1)) }
                    .kGradientStroke(Circle(), .card)
                    .contentShape(Circle())
            }
            .buttonStyle(KStateButtonStyle(focus: .circle))
            .focusEffectDisabled()
            .accessibilityLabel("New seed")
            .help("New seed (Space)")
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            Text(title).textStyle(KType.caption).foregroundStyle(KColor.textHint).accessibilityAddTraits(.isHeader)
            content()
        }
    }
}

/// The controls the inspector is built from, all reading and writing the editor's recipe: compact rulers (live,
/// one step when the drag ends), steppers, segmented controls with the label inline or above, and value rows.
@MainActor struct WallpaperControls {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel

    /// A compact ruler over `range`, shown times `scale` with `decimals` and `suffix`.
    func ruler(_ name: String, _ range: ClosedRange<Double>, decimals: Int = 2, suffix: String = "",
               signed: Bool = false, scale: Double = 1, get: @escaping (WallpaperRecipe) -> Double?,
               set: @escaping (inout WallpaperRecipe, Double) -> Void) -> some View {
        let shown = (range.lowerBound * scale)...(range.upperBound * scale)
        let spec = KDialSpec(name: name, range: shown, zero: shown.lowerBound, step: KDialSpec.defaultStep(shown),
                             format: KValueFormat(decimals: decimals, signed: signed, suffix: suffix))
        let editor = editor
        return KCompactRuler(spec, value: Binding(get: { (get(editor.recipe) ?? range.lowerBound) * scale },
                                                  set: { v in editor.live { set(&$0, v / scale) } }),
                             onCommit: { _ in editor.commit() })
    }

    /// An angle in 0..<360 shown and edited from -180 to 180 ("-8°").
    func angle(_ name: String, get: @escaping (WallpaperRecipe) -> Double?,
               set: @escaping (inout WallpaperRecipe, Double) -> Void) -> some View {
        ruler(name, -180...180, decimals: 0, suffix: "°", get: { r in
            get(r).map { $0 > 180 ? $0 - 360 : $0 }
        }, set: { r, v in set(&r, v < 0 ? v + 360 : v) })
    }

    /// An angle in 0..<360 shown and edited from 0° to 359° (screen 75's "Focal angle 207°").
    func fullAngle(_ name: String, get: @escaping (WallpaperRecipe) -> Double?,
                   set: @escaping (inout WallpaperRecipe, Double) -> Void) -> some View {
        ruler(name, 0...359, decimals: 0, suffix: "°", get: { r in get(r).map { $0.truncatingRemainder(dividingBy: 360) } },
              set: set)
    }

    /// "Columns  (–) 4 (+)": one step per press.
    func stepper(_ name: String, _ range: ClosedRange<Int>, noun: String, get: @escaping (WallpaperRecipe) -> Int?,
                 set: @escaping (inout WallpaperRecipe, Int) -> Void) -> some View {
        let editor = editor
        let value = get(editor.recipe) ?? range.lowerBound
        return HStack {
            Text(name).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            Spacer(minLength: KMetrics.Space.x8)
            KStepper(value: "\(value)", size: .compact, decreaseLabel: "Fewer \(noun)", increaseLabel: "More \(noun)",
                     decrease: { if value > range.lowerBound { editor.apply { set(&$0, value - 1) } } },
                     increase: { if value < range.upperBound { editor.apply { set(&$0, value + 1) } } },
                     canDecrease: value > range.lowerBound, canIncrease: value < range.upperBound)
        }
    }

    /// A segmented control with its label 72 wide before it.
    func inline<V: Hashable>(_ name: String, options: [(V, String)], get: @escaping (WallpaperRecipe) -> V?,
                             set: @escaping (inout WallpaperRecipe, V) -> Void) -> some View {
        HStack(spacing: M.inlineGap) {
            Text(name).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                .frame(width: M.inlineLabelWidth, alignment: .leading)
            segmented(name, options: options, get: get, set: set)
        }
    }

    /// A segmented control with its label above (Auto-fill, Widths, Shape, Pattern).
    func above<V: Hashable>(_ name: String, options: [(V, String)], get: @escaping (WallpaperRecipe) -> V?,
                            set: @escaping (inout WallpaperRecipe, V) -> Void) -> some View {
        VStack(alignment: .leading, spacing: M.rulerHeaderGap) {
            Text(name).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            segmented(name, options: options, get: get, set: set)
        }
    }

    private func segmented<V: Hashable>(_ name: String, options: [(V, String)], get: @escaping (WallpaperRecipe) -> V?,
                                        set: @escaping (inout WallpaperRecipe, V) -> Void) -> some View {
        let editor = editor
        let first = options[0].0
        return KSegmented(name, selection: Binding(get: { get(editor.recipe) ?? first },
                                                   set: { v in editor.apply { set(&$0, v) } }),
                          options: options.map { (value: $0.0, title: $0.1) }, size: .tight, fills: true)
    }

    /// "Ground … Night": label 13 secondary, value mono 11 secondary.
    func value(_ name: String, _ text: String) -> some View {
        WallpaperValueRow(label: name, value: text)
    }

    /// A value row whose value opens a menu of choices (Ground, Direction).
    func menu<V: Hashable>(_ name: String, _ text: String, options: [(V, String)],
                           choose: @escaping (inout WallpaperRecipe, V) -> Void) -> some View {
        let editor = editor
        return HStack {
            Text(name).textStyle(KType.callout)
            Spacer(minLength: KMetrics.Space.x8)
            Menu {
                ForEach(Array(options.enumerated()), id: \.offset) { _, o in
                    Button(o.1) { editor.apply { choose(&$0, o.0) } }
                }
            } label: {
                // Audit 2, I72: a value that opens a menu shows its chevron.
                HStack(spacing: KMetrics.Space.x4) {
                    Text(text).textStyle(KType.monoKey).lineLimit(1)
                    Icon(.chevronDown, size: M.valueMenuChevron).foregroundStyle(KColor.textHint)
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("\(name), \(text)")
        }
        // Audit 2, I72: and the row hover, as the app's rows.
        .kRowHover(radius: M.valueMenuRadius, surface: KColor.bgPanelToken)
        .foregroundStyle(KColor.textSecondary)
    }

    /// The tones the controls offer (enabled, in the user's order).
    var table: ToneTable? { try? ToneTable(recipe: editor.recipe, palette: editor.palette) }
}

/// Composition: per form, exactly the controls its screen draws (73 to 83).
struct WallpaperComposition: View {
    let editor: WallpaperEditorModel

    var body: some View {
        let c = WallpaperControls(editor: editor)
        switch editor.recipe.formParams {
        case .linear: linear(c)
        case .radial: radial(c)
        case .conic: conic(c)
        case .mesh: mesh(c)
        case .aurora(let p): aurora(c, p)
        case .bands(let p): bands(c, p)
        case .rings: rings(c)
        case .stripes: stripes(c)
        case .tiles: tiles(c)
        case .dots(let p): dots(c, p)
        case .flow: flow(c)
        }
    }

    // Each form's params, read and written.
    private static func linearP(_ r: WallpaperRecipe) -> LinearParams? { if case .linear(let p) = r.formParams { p } else { nil } }
    private static func radialP(_ r: WallpaperRecipe) -> RadialParams? { if case .radial(let p) = r.formParams { p } else { nil } }
    private static func conicP(_ r: WallpaperRecipe) -> ConicParams? { if case .conic(let p) = r.formParams { p } else { nil } }
    private static func meshP(_ r: WallpaperRecipe) -> MeshParams? { if case .mesh(let p) = r.formParams { p } else { nil } }
    private static func auroraP(_ r: WallpaperRecipe) -> AuroraParams? { if case .aurora(let p) = r.formParams { p } else { nil } }
    private static func bandsP(_ r: WallpaperRecipe) -> BandsParams? { if case .bands(let p) = r.formParams { p } else { nil } }
    private static func ringsP(_ r: WallpaperRecipe) -> RingsParams? { if case .rings(let p) = r.formParams { p } else { nil } }
    private static func stripesP(_ r: WallpaperRecipe) -> StripesParams? { if case .stripes(let p) = r.formParams { p } else { nil } }
    private static func tilesP(_ r: WallpaperRecipe) -> TilesParams? { if case .tiles(let p) = r.formParams { p } else { nil } }
    private static func dotsP(_ r: WallpaperRecipe) -> DotsParams? { if case .dots(let p) = r.formParams { p } else { nil } }
    private static func flowP(_ r: WallpaperRecipe) -> FlowParams? { if case .flow(let p) = r.formParams { p } else { nil } }

    private static func linear(_ r: inout WallpaperRecipe, _ f: (inout LinearParams) -> Void) {
        if case .linear(var p) = r.formParams { f(&p); r.formParams = .linear(p) }
    }
    private static func radial(_ r: inout WallpaperRecipe, _ f: (inout RadialParams) -> Void) {
        if case .radial(var p) = r.formParams { f(&p); r.formParams = .radial(p) }
    }
    private static func conic(_ r: inout WallpaperRecipe, _ f: (inout ConicParams) -> Void) {
        if case .conic(var p) = r.formParams { f(&p); r.formParams = .conic(p) }
    }
    private static func mesh(_ r: inout WallpaperRecipe, _ f: (inout MeshParams) -> Void) {
        if case .mesh(var p) = r.formParams { f(&p); r.formParams = .mesh(p) }
    }
    private static func aurora(_ r: inout WallpaperRecipe, _ f: (inout AuroraParams) -> Void) {
        if case .aurora(var p) = r.formParams { f(&p); r.formParams = .aurora(p) }
    }
    private static func bands(_ r: inout WallpaperRecipe, _ f: (inout BandsParams) -> Void) {
        if case .bands(var p) = r.formParams { f(&p); r.formParams = .bands(p) }
    }
    private static func rings(_ r: inout WallpaperRecipe, _ f: (inout RingsParams) -> Void) {
        if case .rings(var p) = r.formParams { f(&p); r.formParams = .rings(p) }
    }
    private static func stripes(_ r: inout WallpaperRecipe, _ f: (inout StripesParams) -> Void) {
        if case .stripes(var p) = r.formParams { f(&p); r.formParams = .stripes(p) }
    }
    private static func tiles(_ r: inout WallpaperRecipe, _ f: (inout TilesParams) -> Void) {
        if case .tiles(var p) = r.formParams { f(&p); r.formParams = .tiles(p) }
    }
    private static func dots(_ r: inout WallpaperRecipe, _ f: (inout DotsParams) -> Void) {
        if case .dots(var p) = r.formParams { f(&p); r.formParams = .dots(p) }
    }
    private static func flow(_ r: inout WallpaperRecipe, _ f: (inout FlowParams) -> Void) {
        if case .flow(var p) = r.formParams { f(&p); r.formParams = .flow(p) }
    }

    private static let repeatOptions: [(RepeatMode, String)] = [(.none, "None"), (.repeat, "Repeat"), (.mirror, "Mirror")]

    /// The tone table for count changes; nil leaves the recipe as it is.
    private static func table(_ r: WallpaperRecipe, _ editor: WallpaperEditorModel) -> ToneTable? {
        try? ToneTable(recipe: r, palette: editor.palette)
    }

    // MARK: 74 Linear

    @ViewBuilder private func linear(_ c: WallpaperControls) -> some View {
        c.ruler("Angle", 0...360, decimals: 0, suffix: "°", get: { Self.linearP($0)?.angle },
                set: { r, v in Self.linear(&r) { $0.angle = v.truncatingRemainder(dividingBy: 360) } })
        c.ruler("Length", WallpaperRange.linearLength, decimals: 0, suffix: "%", scale: 100,
                get: { Self.linearP($0)?.length }, set: { r, v in Self.linear(&r) { $0.length = v } })
        c.inline("Repeat", options: Self.repeatOptions, get: { Self.linearP($0)?.repeatMode },
                 set: { r, v in Self.linear(&r) { $0.repeatMode = v } })
    }

    // MARK: 75 Radial

    /// Radius in points of the 1440 pt wide reference view.
    static let radialPoints = 1440.0

    @ViewBuilder private func radial(_ c: WallpaperControls) -> some View {
        c.ruler("Radius", WallpaperRange.radius, decimals: 0, suffix: " pt", scale: Self.radialPoints,
                get: { Self.radialP($0)?.radius }, set: { r, v in Self.radial(&r) { $0.radius = v } })
        c.ruler("Ellipse ratio", WallpaperRange.ellipseRatio, get: { Self.radialP($0)?.ellipseRatio },
                set: { r, v in Self.radial(&r) { $0.ellipseRatio = v } })
        c.angle("Rotation", get: { Self.radialP($0)?.rotation }, set: { r, v in Self.radial(&r) { $0.rotation = v } })
        c.inline("Repeat", options: Self.repeatOptions, get: { Self.radialP($0)?.repeatMode },
                 set: { r, v in Self.radial(&r) { $0.repeatMode = v } })
    }

    // MARK: 76 Conic

    @ViewBuilder private func conic(_ c: WallpaperControls) -> some View {
        c.ruler("Start angle", 0...360, decimals: 0, suffix: "°", get: { Self.conicP($0)?.startAngle },
                set: { r, v in Self.conic(&r) { $0.startAngle = v.truncatingRemainder(dividingBy: 360) } })
        c.ruler("Sweep", ConicParams.sweepRange, decimals: 0, suffix: "°", get: { Self.conicP($0)?.sweep },
                set: { r, v in Self.conic(&r) { $0.sweep = v } })
        c.ruler("Centre softness", WallpaperRange.unit, get: { Self.conicP($0)?.centreSoftness },
                set: { r, v in Self.conic(&r) { $0.centreSoftness = v } })
        c.stepper("Repeat", ConicParams.repeatRange, noun: "repeats", get: { Self.conicP($0)?.repeatCount },
                  set: { r, v in Self.conic(&r) { $0.repeatCount = v } })
    }

    // MARK: 73 Mesh

    @ViewBuilder private func mesh(_ c: WallpaperControls) -> some View {
        let editor = editor
        c.stepper("Columns", MeshParams.sideRange, noun: "columns", get: { Self.meshP($0)?.columns }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            let seed = r.seed
            Self.mesh(&r) { $0 = $0.resized(columns: v, rows: $0.rows, tones: table, seed: seed) }
        }
        c.stepper("Rows", MeshParams.sideRange, noun: "rows", get: { Self.meshP($0)?.rows }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            let seed = r.seed
            Self.mesh(&r) { $0 = $0.resized(columns: $0.columns, rows: v, tones: table, seed: seed) }
        }
        c.ruler("Warp", WallpaperRange.unit, get: { Self.meshP($0)?.warp }, set: { r, v in Self.mesh(&r) { $0.warp = v } })
        c.ruler("Smoothness", WallpaperRange.unit, get: { Self.meshP($0)?.smoothness },
                set: { r, v in Self.mesh(&r) { $0.smoothness = v } })
        c.above("Auto-fill", options: [(MeshParams.AutoFill.even, "Even"), (.diagonal, "Diag."), (.centreLight, "Centre"),
                                       (.random, "Random")],
                get: { Self.meshP($0)?.autoFill }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            let seed = r.seed
            Self.mesh(&r) { $0 = $0.autoFilled(v, tones: table, seed: seed) }
        }
    }

    // MARK: 77 Aurora

    @ViewBuilder private func aurora(_ c: WallpaperControls, _ p: AuroraParams) -> some View {
        let editor = editor
        let tones = c.table?.usable ?? []
        c.menu("Ground", tones.first { $0.id == p.ground.tone }?.name ?? "Tone",
               options: tones.map { ($0.id, $0.name ?? "Tone") }) { r, id in
            guard let entry = tones.first(where: { $0.id == id }) else { return }
            Self.aurora(&r) { $0.ground = ToneRef(tone: id, lightness: entry.lab.L) }
        }
        c.stepper("Shapes", AuroraParams.countRange, noun: "shapes", get: { Self.auroraP($0)?.shapes.count }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            let seed = r.seed
            Self.aurora(&r) { $0 = $0.withShapeCount(v, tones: table, seed: seed) }
        }
        c.ruler("Drift", WallpaperRange.unit, get: { Self.auroraP($0)?.drift }, set: { r, v in Self.aurora(&r) { $0.drift = v } })
        c.ruler("Glow", WallpaperRange.unit, get: { Self.auroraP($0)?.glow }, set: { r, v in Self.aurora(&r) { $0.glow = v } })
    }

    // MARK: 78 Bands

    /// "bottom to top" for 0 (doc 10 4.6: 0 runs from the bottom up, clockwise).
    static func directionText(_ degrees: Double) -> String {
        switch Int(degrees.rounded()) % 360 {
        case 0: "bottom to top"
        case 90: "left to right"
        case 180: "top to bottom"
        case 270: "right to left"
        default: "\(Int(degrees.rounded()))°"
        }
    }

    @ViewBuilder private func bands(_ c: WallpaperControls, _ p: BandsParams) -> some View {
        let editor = editor
        c.menu("Direction", Self.directionText(p.direction),
               options: [0.0, 90, 180, 270].map { ($0, Self.directionText($0)) }) { r, v in
            Self.bands(&r) { $0.direction = v }
        }
        c.ruler("Variation", WallpaperRange.unit, get: { Self.bandsP($0)?.variation },
                set: { r, v in Self.bands(&r) { $0.variation = v } })
        c.ruler("Depth", WallpaperRange.unit, get: { Self.bandsP($0)?.depth }, set: { r, v in Self.bands(&r) { $0.depth = v } })
        c.stepper("Bands", BandsParams.countRange, noun: "bands", get: { Self.bandsP($0)?.bands.count }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            Self.bands(&r) { $0 = $0.withBandCount(v, tones: table) }
        }
    }

    // MARK: 79 Rings

    @ViewBuilder private func rings(_ c: WallpaperControls) -> some View {
        let editor = editor
        c.stepper("Rings", RingsParams.countRange, noun: "rings", get: { Self.ringsP($0)?.rings.count }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            Self.rings(&r) { $0 = $0.withRingCount(v, tones: table) }
        }
        c.above("Widths", options: [(RingsParams.WidthCurve.even, "Even"), (.grow, "Grow"), (.shrink, "Shrink"),
                                    (.custom, "Custom")],
                get: { Self.ringsP($0)?.widthCurve }, set: { r, v in Self.rings(&r) { $0.widthCurve = v } })
        c.ruler("Ellipse ratio", WallpaperRange.ellipseRatio, get: { Self.ringsP($0)?.ellipseRatio },
                set: { r, v in Self.rings(&r) { $0.ellipseRatio = v } })
        c.ruler("Wobble", WallpaperRange.unit, get: { Self.ringsP($0)?.wobble }, set: { r, v in Self.rings(&r) { $0.wobble = v } })
    }

    // MARK: 80 Stripes

    @ViewBuilder private func stripes(_ c: WallpaperControls) -> some View {
        let editor = editor
        c.ruler("Angle", 0...360, decimals: 0, suffix: "°", get: { Self.stripesP($0)?.angle },
                set: { r, v in Self.stripes(&r) { $0.angle = v.truncatingRemainder(dividingBy: 360) } })
        c.stepper("Stripes", StripesParams.countRange, noun: "stripes", get: { Self.stripesP($0)?.stripes.count }) { r, v in
            guard let table = Self.table(r, editor) else { return }
            let seed = r.seed
            Self.stripes(&r) { $0 = $0.withStripeCount(v, tones: table, seed: seed) }
        }
        c.inline("Widths", options: [(StripesParams.WidthMode.even, "Even"), (.varied, "Varied"), (.custom, "Custom")],
                 get: { Self.stripesP($0)?.widthMode }) { r, v in
            let seed = r.seed
            Self.stripes(&r) { $0 = $0.withWidthMode(v, seed: seed) }
        }
        c.ruler("Bend", WallpaperRange.unit, get: { Self.stripesP($0)?.bend }, set: { r, v in Self.stripes(&r) { $0.bend = v } })
    }

    // MARK: 81 Tiles

    @ViewBuilder private func tiles(_ c: WallpaperControls) -> some View {
        c.stepper("Columns", TilesParams.countRange, noun: "columns", get: { Self.tilesP($0)?.columns },
                  set: { r, v in Self.tiles(&r) { $0.columns = v } })
        c.ruler("Gap", TilesParams.gapRange, decimals: 0, suffix: " pt", get: { Self.tilesP($0)?.gap },
                set: { r, v in Self.tiles(&r) { $0.gap = v } })
        c.above("Shape", options: [(TilesParams.Shape.square, "Square"), (.rounded, "Rounded"), (.circle, "Circle"),
                                   (.pill, "Pill")],
                get: { Self.tilesP($0)?.shape }, set: { r, v in Self.tiles(&r) { $0.shape = v } })
        c.above("Pattern", options: [(TilesParams.Pattern.sequence, "Sequence"), (.checker, "Checker"),
                                     (.gradient, "Gradient"), (.random, "Random")],
                get: { Self.tilesP($0)?.pattern }, set: { r, v in Self.tiles(&r) { $0.pattern = v } })
        c.ruler("Jitter", WallpaperRange.unit, get: { Self.tilesP($0)?.jitter }, set: { r, v in Self.tiles(&r) { $0.jitter = v } })
    }

    // MARK: 82 Dots

    @ViewBuilder private func dots(_ c: WallpaperControls, _ p: DotsParams) -> some View {
        c.inline("Grid", options: [(DotsParams.Grid.square, "Square"), (.hex, "Hex")],
                 get: { Self.dotsP($0)?.grid }, set: { r, v in Self.dots(&r) { $0.grid = v } })
        c.value("Spacing", "\(Int(p.spacing.rounded())) pt")
        c.value("Dot size", "\(Self.points(p.sizeMin)) to \(Self.points(p.sizeMax)) pt")
        c.inline("Drive", options: [(DotsParams.Drive.size, "Size"), (.tone, "Tone"), (.both, "Both")],
                 get: { Self.dotsP($0)?.drive }, set: { r, v in Self.dots(&r) { $0.drive = v } })
        c.inline("Dot", options: [(DotsParams.Shape.circle, "Circle"), (.roundedSquare, "Square"), (.line, "Line")],
                 get: { Self.dotsP($0)?.shape }, set: { r, v in Self.dots(&r) { $0.shape = v } })
    }

    /// "2", "0.5": whole points without decimals.
    static func points(_ v: Double) -> String {
        v.rounded() == v ? "\(Int(v))" : String(format: "%.1f", v)
    }

    // MARK: 83 Flow

    @ViewBuilder private func flow(_ c: WallpaperControls) -> some View {
        c.ruler("Scale", FlowParams.scaleRange, get: { Self.flowP($0)?.scale }, set: { r, v in Self.flow(&r) { $0.scale = v } })
        c.ruler("Swirl", WallpaperRange.unit, get: { Self.flowP($0)?.swirl }, set: { r, v in Self.flow(&r) { $0.swirl = v } })
        c.stepper("Detail", FlowParams.detailRange, noun: "detail", get: { Self.flowP($0)?.detail },
                  set: { r, v in Self.flow(&r) { $0.detail = v } })
        c.ruler("Contrast", WallpaperRange.unit, get: { Self.flowP($0)?.contrast },
                set: { r, v in Self.flow(&r) { $0.contrast = v } })
    }
}

/// Tones (doc 10 3.5): folded, a row with a mini per tone; unfolded, each tone with its on/off and weight (0 to
/// 200%), dragged to reorder. Every change is one step (a weight drag when it ends).
struct WallpaperTonesSection: View {
    typealias M = KMetrics.Wallpaper
    let editor: WallpaperEditorModel
    @Binding var open: Bool

    /// The chevron-down glyph turned: right (-90°) while folded, down while open.
    nonisolated static func chevronAngle(open: Bool) -> Double { open ? 0 : -90 }

    private var entries: [ToneTable.Entry] { (try? ToneTable(recipe: editor.recipe, palette: editor.palette))?.entries ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: M.toneRowGap) {
            Button { open.toggle() } label: {
                HStack {
                    Text("Tones").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    Spacer(minLength: KMetrics.Space.x8)
                    HStack(spacing: M.toneMiniGap) {
                        ForEach(entries, id: \.id) { e in
                            let shape = RoundedRectangle(cornerRadius: M.toneMiniRadius, style: .continuous)
                            shape.fill(Self.colour(e))
                                .overlay { shape.strokeBorder(KColor.wallpaperMiniRing, lineWidth: KMetrics.Stroke.hairline) }
                                .frame(width: M.toneMini, height: M.toneMini)
                                .opacity(e.enabled ? 1 : KMetrics.Control.disabledOpacity)
                        }
                        // Audit 3, D95 (screen 73): right while folded, down while open.
                        Icon(.chevronDown, size: M.tonesChevron).foregroundStyle(KColor.textHint)
                            .rotationEffect(.degrees(Self.chevronAngle(open: open)))
                    }
                }
                .padding(.horizontal, M.tonesRowPaddingX)
                .frame(height: M.tonesRowHeight)
                .contentShape(Rectangle())
            }
            // Audit 2, I43: the header is a row, with the row hover.
            .buttonStyle(KRowButtonStyle())
            .focusEffectDisabled()
            .accessibilityLabel(open ? "Fold tones" : "Unfold tones")
            if open {
                ForEach(entries, id: \.id) { e in row(e).transition(KMotion.transition) }
            }
        }
    }

    static func colour(_ e: ToneTable.Entry) -> Color { KTrackGradient.colour(OKLCH(e.lab)) }

    private func row(_ e: ToneTable.Entry) -> some View {
        let editor = editor
        let shape = RoundedRectangle(cornerRadius: M.toneSwatchRadius, style: .continuous)
        let spec = KDialSpec(name: e.name ?? "Tone", range: 0...200, zero: 0, step: 2,
                             format: KValueFormat(decimals: 0, suffix: "%"))
        return VStack(alignment: .leading, spacing: M.rulerHeaderGap) {
            HStack(spacing: M.toneRowInnerGap) {
                shape.fill(Self.colour(e))
                    .overlay { shape.strokeBorder(KColor.wallpaperMiniRing, lineWidth: KMetrics.Stroke.hairline) }
                    .frame(width: M.toneSwatch, height: M.toneSwatch)
                Text(e.name ?? "Tone").textStyle(KType.callout).foregroundStyle(KColor.textPrimary).lineLimit(1)
                Spacer(minLength: KMetrics.Space.x8)
                Toggle("", isOn: Binding(get: { e.enabled }, set: { on in
                    editor.apply { r in Self.edit(&r, editor, for: e.id) { $0.enabled = on } }
                }))
                .labelsHidden()
                .toggleStyle(KToggleStyle(gap: 0))
                .accessibilityLabel("Use \(e.name ?? "tone")")
            }
            KCompactRuler(spec, value: Binding(get: { e.weight * 100 }, set: { v in
                editor.live { r in Self.edit(&r, editor, for: e.id) { $0.weight = v / 100 } }
            }), onCommit: { _ in editor.commit() })
            .disabled(!e.enabled)
        }
        .draggable(e.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first.flatMap(UUID.init(uuidString:)), moved != e.id else { return false }
            editor.apply { r in Self.move(&r, editor, moved, before: e.id) }
            return true
        }
        // Audit 4, A27: the tones' order without a drag.
        .contextMenu {
            Button(KReorder.earlier) { editor.apply { r in Self.step(&r, editor, e.id, by: -1) } }
            Button(KReorder.later) { editor.apply { r in Self.step(&r, editor, e.id, by: 1) } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: KReorder.earlier) { editor.apply { r in Self.step(&r, editor, e.id, by: -1) } }
        .accessibilityAction(named: KReorder.later) { editor.apply { r in Self.step(&r, editor, e.id, by: 1) } }
    }

    /// Audit 4, A27: a tone one place earlier or later in the list shown.
    private static func step(_ r: inout WallpaperRecipe, _ editor: WallpaperEditorModel, _ id: UUID, by step: Int) {
        var settings = listed(r, editor)
        guard let order = KReorder.stepped(settings.entries.map(\.tone), moving: id, by: step) else { return }
        settings.entries = order.compactMap { t in settings.entries.first { $0.tone == t } }
        r.tones = settings
    }

    /// The recipe's tone settings with every tone listed, in the order shown.
    private static func listed(_ r: WallpaperRecipe, _ editor: WallpaperEditorModel) -> ToneSettings {
        let ids = (try? ToneTable(recipe: r, palette: editor.palette))?.entries.map(\.id) ?? []
        return ToneSettings(entries: r.tones.ordered(ids).map { r.tones.entry(for: $0) })
    }

    private static func edit(_ r: inout WallpaperRecipe, _ editor: WallpaperEditorModel, for id: UUID,
                             _ change: (inout ToneSettings.Entry) -> Void) {
        var settings = listed(r, editor)
        guard let i = settings.entries.firstIndex(where: { $0.tone == id }) else { return }
        change(&settings.entries[i])
        r.tones = settings
    }

    private static func move(_ r: inout WallpaperRecipe, _ editor: WallpaperEditorModel, _ id: UUID, before target: UUID) {
        var settings = listed(r, editor)
        guard let from = settings.entries.firstIndex(where: { $0.tone == id }) else { return }
        let entry = settings.entries.remove(at: from)
        let to = settings.entries.firstIndex(where: { $0.tone == target }) ?? settings.entries.count
        settings.entries.insert(entry, at: to)
        r.tones = settings
    }
}
