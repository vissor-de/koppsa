import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import SwiftUI

/// The Systemize inspector: the token (screen 19), the ramp's settings (screen 66) or a step (built from the tone
/// inspector's parts, screen 14, since no screen draws it).
struct SystemizeInspectorView: View {
    let session: PaletteSession

    var body: some View {
        if session.systemizeDark, session.systemizeSelection == nil, let dark = session.systemizeDarkView {
            SystemizeDarkRulesView(session: session, model: dark)
        } else if session.systemizeDark, session.systemizeSelection != nil {
            // E57: the way back to "How dark is built" (Esc too).
            VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
                Button { session.showHowDarkIsBuilt() } label: {
                    Icon(.arrowBackUp, size: KMetrics.Button.iconSize)
                    Text("How dark is built")
                    ButtonShortcut(text: "esc")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
                .focusEffectDisabled()
                shown
            }
        } else {
            shown
        }
    }

    @ViewBuilder private var shown: some View {
        switch session.systemizeShown {
        case .token(let id):
            if let fix = session.failureInspector(id) {
                SystemizeFailureInspectorView(session: session, model: fix).id("fix-\(id)")
            } else if let model = session.tokenInspector(id) {
                TokenInspector(session: session, model: model).id(id)
            }
        case .step(let ref):
            if let model = session.stepInspector(ref) { StepInspector(session: session, model: model).id(ref) }
        case .ramp(let id):
            if let model = session.rampInspector(id) { RampInspector(session: session, model: model).id(id) }
        case nil:
            EmptyView()
        }
    }
}

// MARK: Shared parts

/// A name in the inspector's title style that can be edited (Return renames); a refused name keeps the field as
/// typed and shows why under it, in the hint style, and nothing changes. Audit 1, S10: a click away saves what was
/// typed too (D110), and Esc puts the old name back.
private struct NameField: View {
    typealias M = KMetrics.Systemize
    let caption: String
    let name: String
    let editable: Bool
    /// Audit 2, I64: after Return renamed: the page takes the keys back.
    var committedByReturn: () -> Void = {}
    let rename: (String) -> String?
    @State private var text = ""
    @State private var problem: String?
    /// The last text this field renamed to.
    @State private var committed: String?
    @FocusState private var focused: Bool

    /// Return or a click away: renames when the text differs from the name.
    private func commit() {
        guard text != name else { return }
        problem = rename(text)
        if problem == nil { committed = text }
    }


    var body: some View {
        VStack(alignment: .leading, spacing: M.titleGap) {
            Text(caption).textStyle(KType.caption).foregroundStyle(KColor.textHint)
            if editable {
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .textStyle(KType.mono18Medium)
                    .foregroundStyle(KColor.textPrimary)
                    .focused($focused)
                    .onSubmit {
                        commit()
                        // Audit 2, I64: a name that was taken gives the keys back to the page (P, F, the arrows).
                        if problem == nil {
                            focused = false
                            committedByReturn()
                        }
                    }
                    .onChange(of: focused) { _, now in if !now { commit() } }
                    .escapeLayer(.field, active: focused) {
                        text = name
                        problem = nil
                        focused = false
                        return true
                    }
                    .onChange(of: text) { problem = nil }
                    .accessibilityLabel("\(caption) name")
            } else {
                Text(name).textStyle(KType.mono18Medium).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            if let problem {
                Text(problem).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear { text = name }
        .onChange(of: name) { text = name }
        .onDisappear { if editable, SystemizeNameLeave.saves(text: text, name: name, committed: committed) { _ = rename(text) } }
    }
}

/// Screen 19's notice card: an optional icon and title over a 13 px relaxed line.
struct NoticeCard: View {
    typealias M = KMetrics.Systemize
    var icon: TablerIcon?
    var title: String?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: M.noticeGap) {
            if let title {
                HStack(spacing: M.noticeIconGap) {
                    if let icon { Icon(icon, size: M.noticeIcon).foregroundStyle(KColor.glowFrom) }
                    Text(title).textStyle(KType.cardTitleSmall).foregroundStyle(KColor.textPrimary)
                }
            }
            Text(text).textStyle(KType.calloutRelaxed).foregroundStyle(KColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(M.noticePadding)
        .kCard(radius: M.noticeRadius)
        .accessibilityElement(children: .combine)
    }
}

/// A label 8 above its content (screen 19's Target and Measured against).
struct Labelled<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Systemize.labelGap) {
            Text(label).textStyle(KType.caption).foregroundStyle(KColor.textHint)
            content
        }
    }
}

/// Screen 19's mono chip on a well.
private struct WellChip: View {
    let text: String

    var body: some View {
        Text(text).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
            .padding(KMetrics.Systemize.chipPadding)
            .background(Capsule().fill(KColor.well))
            .overlay(Capsule().strokeBorder(KColor.line, lineWidth: KMetrics.Stroke.hairline))
    }
}

/// Chips in rows that wrap.
private struct ChipFlow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [(items: [Int], width: CGFloat, height: CGFloat)] {
        var rows = [(items: [Int], width: CGFloat, height: CGFloat)]()
        var current = (items: [Int](), width: CGFloat(0), height: CGFloat(0))
        for (i, v) in subviews.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            let next = current.items.isEmpty ? s.width : current.width + spacing + s.width
            if next > width, !current.items.isEmpty {
                rows.append(current)
                current = ([i], s.width, s.height)
            } else {
                current = (current.items + [i], next, max(current.height, s.height))
            }
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: Token (screen 19)

private struct TokenInspector: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeTokenInspector

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
            NameField(caption: "Semantic token", name: model.name, editable: true,
                      committedByReturn: { session.returnKeysToPage() }) {
                session.renameToken(model.id, to: $0)
            }
            HStack(spacing: M.modeGap) {
                modeCard(.light)
                modeCard(.dark)
            }
            ForEach(model.moved, id: \.self) { moved in
                NoticeCard(icon: .contrast, title: moved.mode == .light ? "Moved for contrast" : "Moved for contrast in dark",
                           text: moved.text)
            }
            ForEach(model.notices, id: \.self) { NoticeCard(text: $0) }
            if let target = model.target {
                Labelled(label: "Target") {
                    KSegmented("Target", selection: Binding(get: { target }, set: { session.setTarget(model.id, $0) }),
                               options: model.targetOptions.map { ($0, PaletteSession.targetText($0)) })
                        .fixedSize()
                }
            }
            if !model.against.isEmpty {
                Labelled(label: "Measured against") {
                    ChipFlow(spacing: M.chipGap) {
                        ForEach(model.against) { row in
                            WellChip(text: "\(row.name) \(PaletteSession.ratioText(row.ratio))")
                                .accessibilityLabel("\(row.name), \(PaletteSession.ratioText(row.ratio)) to 1")
                        }
                    }
                }
            }
            Spacer(minLength: 0)
            Button { session.togglePin(model.id) } label: {
                Icon(model.pinned ? .lockOpen : .lock, size: KMetrics.Button.iconSize)
                Text(model.pinLabel)
                ButtonShortcut(text: "P")
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
            .focusEffectDisabled()
        }
    }

    /// The Light or Dark card: the token in use on its ground (or a ground filled with itself), the effective ref in
    /// the token's colour. Clicking it reads the inspector in that mode.
    private func modeCard(_ mode: TokenMode) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.modeRadius, style: .continuous)
        let measured = model.target != nil
        return Button { session.systemizeMode = mode } label: {
            VStack(alignment: .leading, spacing: M.modeLineGap) {
                Text(mode == .light ? "Light" : "Dark").textStyle(KType.sectionTitle)
                    // Safe: the model fills ink, colour and fill for every Mode case.
                    .foregroundStyle(KTrackGradient.colour(model.ink[mode]!))
                // Audit 3, D53 (screen 19): a sample line in the token's colour; the ref is in the table and on Pin.
                Text(SystemizeTokenInspector.sample).textStyle(KType.callout)
                    .foregroundStyle(KTrackGradient.colour(measured ? model.colour[mode]! : model.ink[mode]!))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(M.modePadding)
            .background(shape.fill(KTrackGradient.colour(model.fill[mode]!)))
            .overlay { if mode == .dark { shape.strokeBorder(KColor.systemizeDarkRing, lineWidth: KMetrics.Stroke.hairline) } }
            .kRingHover(shape)
            .contentShape(shape)
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.modeRadius)))
        .focusEffectDisabled()
        .accessibilityLabel("\(mode == .light ? "Light" : "Dark"), \(model.effectiveLabel(mode))")
        .accessibilityAddTraits(model.mode == mode ? .isSelected : [])
    }
}

// MARK: Step (no screen draws it: the tone inspector's parts)

private struct StepInspector: View {
    typealias M = KMetrics.Inspector
    let session: PaletteSession
    let model: SystemizeStepInspector

    var body: some View {
        VStack(alignment: .leading, spacing: M.sectionGap) {
            NameField(caption: "Ramp step", name: model.title, editable: false) { _ in nil }
            swatch
            rulers
            values
            against
            if !model.usedBy.isEmpty {
                Labelled(label: "Tokens on this step") {
                    ChipFlow(spacing: KMetrics.Systemize.chipGap) {
                        ForEach(model.usedBy) { WellChip(text: $0.title) }
                    }
                }
            }
            if model.overridden {
                Button { session.clearOverride(model.ref) } label: {
                    Icon(.x, size: KMetrics.Button.iconSize)
                    Text("Clear override")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
                .focusEffectDisabled()
            }
        }
    }

    private var swatch: some View {
        let shape = RoundedRectangle(cornerRadius: M.swatchRadius, style: .continuous)
        return shape.fill(KTrackGradient.colour(model.colour))
            .overlay(shape.strokeBorder(KColor.iterateCardRing, lineWidth: KMetrics.Stroke.hairline))
            .frame(height: M.swatchHeight)
            .accessibilityLabel("\(model.title) \(model.hex)")
    }

    /// Lightness, chroma and hue: a drag previews the hand edit, letting go records it once.
    private var rulers: some View {
        let c = model.colour, ref = model.ref
        let maxC = max(MaxChroma.exact(L: c.L, h: c.h, gamut: .sRGB), 0.001)
        func spec(_ name: String, _ range: ClosedRange<Double>, _ decimals: Int, _ suffix: String = "") -> KDialSpec {
            KDialSpec(name: name, range: range, zero: range.lowerBound, step: KDialSpec.defaultStep(range),
                      format: KValueFormat(decimals: decimals, suffix: suffix))
        }
        func stops(_ make: (Double) -> OKLCH, _ n: Int) -> Gradient {
            Gradient(colors: (0..<n).map { KTrackGradient.colour(make(Double($0) / Double(n - 1)).mapped(to: .sRGB)) })
        }
        func binding(_ v: PaletteSession.ToneValue, _ get: @escaping () -> Double) -> Binding<Double> {
            Binding(get: get, set: { session.previewOverride(ref, v, $0) })
        }
        return VStack(spacing: M.sectionGap) {
            KRuler(spec("Lightness", 0...1, 3), value: binding(.lightness) { model.colour.L },
                   bar: stops({ OKLCH(L: $0, C: c.C, h: c.h) }, 9),
                   onCommit: { session.commitOverride(ref, .lightness, $0) })
            KRuler(spec("Chroma", 0...maxC, 4), value: binding(.chroma) { model.colour.C },
                   bar: stops({ OKLCH(L: c.L, C: $0 * maxC, h: c.h) }, 9),
                   onCommit: { session.commitOverride(ref, .chroma, $0) })
                .id("\(ref.rampID)-\(ref.step)-\(maxC)")
            KRuler(spec("Hue", 0...360, 1, "°"), value: binding(.hue) { model.colour.h },
                   bar: stops({ OKLCH(L: c.L, C: c.C, h: $0 * 360) }, 13),
                   onCommit: { session.commitOverride(ref, .hue, $0) })
        }
    }

    private var values: some View {
        VStack(spacing: M.valueGap) {
            valueRow("hex", model.hex)
            valueRow("lch", model.lch)
        }
    }

    private func valueRow(_ label: String, _ value: String) -> some View {
        Button { session.copyText(value, colour: model.colour) } label: {
            HStack {
                Text(label).foregroundStyle(KColor.textSecondary)
                Spacer(minLength: KMetrics.Space.x8)
                HStack(spacing: M.copyGap) {
                    Text(value).foregroundStyle(KColor.textPrimary)
                    Icon(.copy, size: M.copyIcon).foregroundStyle(KColor.textHint)
                }
            }
            .textStyle(KType.mono12)
            .padding(.horizontal, M.valuePaddingX)
            .frame(height: M.valueHeight)
            // Audit 2, I57: the well steps on hover as a row on it does.
            .kRowHover(radius: M.valueRadius, surface: KColor.wellToken)
            .kWell(radius: M.valueRadius)
            .contentShape(Rectangle())
        }
        .buttonStyle(KPlainFocusButtonStyle(focus: .rounded(M.valueRadius)))
        .focusEffectDisabled()
        .accessibilityLabel("Copy \(label) \(value)")
    }

    /// Against bg and surface, light / dark, as the tokens table writes them.
    private var against: some View {
        VStack(alignment: .leading, spacing: M.againstGap) {
            Text("WCAG, light / dark").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            ForEach(model.against) { row in
                HStack(spacing: M.againstPartGap) {
                    Text(row.name).textStyle(KType.mono13).foregroundStyle(KColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: KMetrics.Systemize.cellGap) {
                        Text(PaletteSession.ratioText(row.light)).foregroundStyle(KColor.textPrimary)
                        Text("/").foregroundStyle(KColor.textHint)
                        Text(PaletteSession.ratioText(row.dark)).foregroundStyle(KColor.textPrimary)
                    }
                    .textStyle(KType.mono12)
                }
                .frame(height: M.againstRow)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Ramp settings (screen 66)

private struct RampInspector: View {
    typealias M = KMetrics.Systemize
    let session: PaletteSession
    let model: SystemizeRampInspector

    var body: some View {
        VStack(alignment: .leading, spacing: KMetrics.Inspector.sectionGap) {
            HStack(alignment: .top) {
                NameField(caption: "Ramp", name: model.name, editable: model.kind != .neutral,
                          committedByReturn: { session.returnKeysToPage() }) {
                    session.renameRamp(model.id, to: $0)
                }
                Spacer(minLength: KMetrics.Space.x8)
                CloseCircle(size: M.close, label: "Close ramp settings") { session.perform(.close) }
            }
            Labelled(label: "Steps") {
                KSegmented("Steps", selection: Binding(get: { model.steps }, set: { session.setRampSteps(model.id, $0) }),
                           options: RampSteps.allCases.map { ($0, "\($0.rawValue)") }, size: .compact)
            }
            Labelled(label: "Names") {
                KSegmented("Names", selection: Binding(get: { model.names }, set: { session.setRampStepNames(model.id, $0) }),
                           options: model.nameOptions, size: .compact)
            }
            VStack(alignment: .leading, spacing: M.labelGap) {
                HStack {
                    Text("Lightness per step").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    Spacer(minLength: KMetrics.Space.x8)
                    if let caption = model.anchorCaption {
                        Text(caption).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                    }
                }
                // E47 (doc 06 4.8): drag a point to set that step's lightness; one change at the end of the drag. The
                // palette tone's own point stays (it is edited on Iterate).
                LightnessChart(points: model.points, ramp: model.name,
                               onChange: { step, L in session.previewOverride(StepRef(rampID: model.id, step: step), .lightness, L) },
                               onCommit: { step, L in session.commitOverride(StepRef(rampID: model.id, step: step), .lightness, L) })
                    .frame(height: M.chartHeight)
                    .padding(M.chartPadding)
                    .kWell(radius: M.chartRadius)
            }
            KRuler(Self.chroma, value: Binding(get: { model.chromaInLights * 100 },
                                               set: { session.previewRampChroma(model.id, $0 / 100) }),
                   onCommit: { session.commitRampChroma(model.id, $0 / 100) })
                // Rebuilt when the stored amount changes (undo, redo), not while a drag previews.
                .id("\(model.id)-\(committedChroma)")
            Toggle(isOn: Binding(get: { model.warmDarks }, set: { session.setRampWarm(model.id, $0) })) {
                VStack(alignment: .leading, spacing: M.settingLineGap) {
                    Text("Warm the darks").textStyle(KType.callout).foregroundStyle(KColor.textPrimary)
                    Text(model.warmCaption).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(KToggleStyle(gap: M.settingRowGap))
            ForEach(model.notices, id: \.self) { NoticeCard(text: $0) }
            Spacer(minLength: 0)
        }
    }

    private var committedChroma: Double {
        session.document?.tokens.ramps.first { $0.id == model.id }?.settings.chromaInLights ?? 0
    }

    /// Chroma in the lights as screen 66 writes it: 0% to 100% in steps of 1% (doc 02, 11.8).
    static let chroma = KDialSpec(name: "Chroma in the lights", range: 0...100, zero: 0, step: KDialSpec.defaultStep(0...100),
                                  format: KValueFormat(decimals: 0, suffix: "%"))
}

/// Screen 66's chart: each step's lightness from 1.0 (top) to 0.2 (the axis), joined by a line, each dot the step's
/// colour, the palette tone's dot larger. A point drags up and down (E47).
struct LightnessChart: View {
    typealias M = KMetrics.Systemize
    let points: [SystemizeRampInspector.Point]
    /// The ramp's name, for VoiceOver ("fuji.300").
    var ramp: String = ""
    var onChange: (Int, Double) -> Void = { _, _ in }
    var onCommit: (Int, Double) -> Void = { _, _ in }
    /// The point being dragged, as an index into `points`.
    @State private var dragging: Int?

    /// The point nearest a pointer x in a chart `width` wide.
    static func index(x: CGFloat, width: CGFloat, count: Int) -> Int {
        guard count > 1, width > 0 else { return 0 }
        let sx = width / M.chartWidth
        let t = (x / sx - M.chartLeft) / (M.chartRight - M.chartLeft)
        return min(count - 1, max(0, Int((t * CGFloat(count - 1)).rounded())))
    }

    /// The lightness at a pointer y in a chart `height` high: 1.0 at the top line, 0.2 at the axis, clamped.
    static func lightness(y: CGFloat, height: CGFloat) -> Double {
        guard height > 0 else { return 1 }
        let sy = height / M.chartHeight
        let t = Double((y / sy - M.chartTop) / (M.chartAxis - M.chartTop))
        return min(1, max(M.chartFloor, 1 - t * (1 - M.chartFloor)))
    }

    var body: some View {
        GeometryReader { geo in
            chart
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    let i = dragging ?? Self.index(x: g.startLocation.x, width: geo.size.width, count: points.count)
                    guard points.indices.contains(i), !points[i].anchor else { return }
                    dragging = i
                    onChange(points[i].step, Self.lightness(y: g.location.y, height: geo.size.height))
                }.onEnded { g in
                    defer { dragging = nil }
                    guard let i = dragging, points.indices.contains(i) else { return }
                    onCommit(points[i].step, Self.lightness(y: g.location.y, height: geo.size.height))
                })
        }
    }

    private var chart: some View {
        Canvas { ctx, size in
            let sx = size.width / M.chartWidth, sy = size.height / M.chartHeight
            func point(_ i: Int) -> CGPoint {
                let n = max(1, points.count - 1)
                let x = M.chartLeft + (M.chartRight - M.chartLeft) * CGFloat(i) / CGFloat(n)
                let t = (1 - min(1, max(M.chartFloor, points[i].L))) / (1 - M.chartFloor)
                let y = M.chartTop + (M.chartAxis - M.chartTop) * CGFloat(t)
                return CGPoint(x: x * sx, y: y * sy)
            }
            var axis = Path()
            axis.move(to: CGPoint(x: M.chartLeft * sx, y: M.chartAxis * sy))
            axis.addLine(to: CGPoint(x: M.chartRight * sx, y: M.chartAxis * sy))
            ctx.stroke(axis, with: .color(KColor.bgControl), lineWidth: KMetrics.Stroke.hairline)
            guard !points.isEmpty else { return }
            var line = Path()
            line.addLines(points.indices.map(point))
            ctx.stroke(line, with: .color(KColor.trackScaleMajor), lineWidth: M.chartLine)
            for i in points.indices {
                let r = points[i].anchor ? M.chartAnchorDot : M.chartDot
                let p = point(i)
                let dot = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
                ctx.fill(dot, with: .color(KTrackGradient.colour(points[i].colour)))
                ctx.stroke(dot, with: .color(KColor.handleRing.opacity(KMetrics.ColourMap.dotRingOpacity)),
                           lineWidth: M.chartDotStroke)
            }
        }
        // Audit 4, A28: one adjustable element per step, "fuji.300", "lightness 0.82"; the palette's own tone is
        // fixed, as the drag leaves it.
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Lightness per step")
        .accessibilityChildren {
            VStack {
                ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                    Rectangle()
                        .accessibilityLabel(Self.spokenStep(ramp: ramp, step: p.step))
                        .accessibilityValue(Self.spokenLightness(p.L) + (p.anchor ? ", the palette tone" : ""))
                        .accessibilityAdjustableAction { direction in
                            guard !p.anchor else { return }
                            onCommit(p.step, Self.nudged(p.L, up: direction == .increment))
                        }
                }
            }
        }
    }

    static func spokenStep(ramp: String, step: Int) -> String { ramp.isEmpty ? "Step \(step)" : "\(ramp).\(step)" }
    static func spokenLightness(_ L: Double) -> String { "lightness " + NumberFormat.fixed(L, 2) }

    /// A VoiceOver step: 0.01 of lightness, kept between the axis's 0.2 and 1.
    static func nudged(_ L: Double, up: Bool) -> Double {
        min(1, max(M.chartFloor, ((L + (up ? 0.01 : -0.01)) * 100).rounded() / 100))
    }
}

/// Audit 2, I14: whether a name field that goes away (another row clicked: the inspector is replaced before its field
/// ever loses focus) still has typed text to save.
enum SystemizeNameLeave {
    static func saves(text: String, name: String, committed: String?) -> Bool {
        text != name && text != committed && !text.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
