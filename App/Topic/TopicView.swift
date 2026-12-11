import AppKit
import KoppsaEngine
import KoppsaTopic
import SwiftUI

/// The Topic door (screens 04, 05, 06, 54, 55): the field with the words as read, the built-in engine notice, the
/// lens bar (or the thinking bar), the eight proposals (or skeletons, or the nothing-understood message), and the
/// actions. Single keys work when the field has no focus: R new set, ⇧R more like the selected, E explain, arrows
/// move, Return opens.
struct TopicView: View {
    typealias T = KMetrics.Topic
    @Bindable var session: PaletteSession
    @Bindable var model: TopicModel

    @Environment(AppServices.self) private var services
    @State private var opening = false
    @FocusState private var fieldFocused: Bool
    @FocusState private var gridFocused: Bool

    var body: some View {
        let notice = model.showsNotice && model.state != .empty
        VStack(alignment: .leading, spacing: notice ? T.noticeGap : T.gap) {
            field
            if notice { noticeBar.transition(KMotion.transition) }
            switch model.state {
            case .nothingUnderstood where !model.isThinking:
                nothingUnderstood.transition(KMotion.transition)
            case .empty where !model.isThinking:
                EmptyView()
            default:
                if model.isThinking {
                    thinkingBar.transition(KMotion.transition)
                } else if let line = categoryLine {
                    lensBar(line).transition(KMotion.transition)
                }
                grid(stripHeight: stripHeight(notice: notice))
                    // The skeletons and the proposals swap in place: a cross-fade.
                    .kSwapMotion(value: model.isThinking)
                actions
            }
        }
        // Audit 2, I55: the notice bar, the thinking and lens bars and the nothing-understood message come and go
        // with KMotion, what is below moving with them.
        .kAppearMotion(value: TopicMotionKey(notice: notice, thinking: model.isThinking, state: model.state))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($gridFocused)
        .onKeyPress(phases: .down) { press in key(press) }
        .onAppear(perform: takePendingText)
        .onChange(of: session.pendingTopicText) { takePendingText() }
        .onChange(of: model.result) { if model.state == .results { model.editing = false; gridFocused = true } }
        // Hiding the inspector (⌥⌘0) ends Explain, so the cards get their fit scores and full strips back (B39).
        .onChange(of: session.inspectorVisible) { _, visible in if !visible { model.explaining = false } }
    }

    private func takePendingText() {
        guard let text = session.pendingTopicText else {
            if model.text.isEmpty { model.editing = true; fieldFocused = true }
            return
        }
        session.pendingTopicText = nil
        model.draft = text
        Task { await model.run(text) }
    }

    private func stripHeight(notice: Bool) -> CGFloat {
        if model.explaining { return T.explainStripHeight }
        return notice ? T.noticeStripHeight : T.stripHeight
    }

    private var categoryLine: String? {
        guard let result = model.result, let data = services.topicData else { return nil }
        return TopicExplain.categoryLine(result.set.targets, result: result, data: data)
    }

    // MARK: Keys

    private func key(_ press: KeyPress) -> KeyPress.Result {
        // Esc (stop, close Explain) is the window's (EscapeRouter).
        guard !fieldFocused else { return .ignored }
        switch press.key {
        case .leftArrow: model.move(by: -1); return .handled
        case .rightArrow: model.move(by: 1); return .handled
        case .upArrow: model.move(by: -T.columns); return .handled
        case .downArrow: model.move(by: T.columns); return .handled
        case .return: openSelected(); return .handled
        default: break
        }
        // B33: 1 to 8 select a proposal.
        if press.modifiers.isEmpty, let n = TopicKey.number(press.characters) {
            return model.select(number: n) ? .handled : .ignored
        }
        var mods = NSEvent.ModifierFlags()
        if press.modifiers.contains(.shift) { mods.insert(.shift) }
        if press.modifiers.contains(.option) { mods.insert(.option) }
        if press.modifiers.contains(.command) { mods.insert(.command) }
        if press.modifiers.contains(.control) { mods.insert(.control) }
        switch TopicKey.action(characters: press.characters, modifiers: mods) {
        case .newSet: Task { await model.newSet() }
        case .moreLike: Task { await model.moreLikeSelected() }
        case .explain: toggleExplain()
        case nil: return .ignored
        }
        return .handled
    }

    private func toggleExplain() { model.toggleExplain(session: session) }

    // MARK: Field

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: KMetrics.Start.fieldRadius, style: .continuous)
        let showTokens = !model.editing && model.result != nil && model.result?.parse.text == model.text
        return HStack(spacing: T.fieldGap) {
            Icon(.sparkles, size: KMetrics.Start.fieldIcon).foregroundStyle(KColor.glowFrom)
            if showTokens, let result = model.result, let data = services.topicData {
                tokens(TopicField.tokens(result.parse, data: data))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { startEditing() }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Topic, \(model.text)")
                    .accessibilityAction { startEditing() }
            } else {
                TextField("", text: $model.draft,
                          prompt: Text("Describe the work: a place, a mood, a season, a business")
                            .foregroundStyle(KColor.textSecondary))
                    .textFieldStyle(.plain)
                    .textStyle(KType.input)
                    .foregroundStyle(KColor.textPrimary)
                    .focused($fieldFocused)
                    .onSubmit(generate)
                    .accessibilityLabel("Topic")
            }
            Button(action: generate) {
                Text("Generate")
                ButtonShortcut(text: "↵")
            }
            .buttonStyle(KButtonStyle(kind: .primary, size: .large))
            .focusEffectDisabled()
            .accessibilityHint(KShortcutHint.text("Return"))
        }
        .padding(.leading, KMetrics.Start.fieldLeading)
        .padding(.trailing, KMetrics.Start.fieldTrailing)
        .frame(height: KMetrics.Start.fieldHeight)
        .background {
            LinearGradient(colors: [KColor.topicFieldTop, KColor.topicFieldBottom], startPoint: .top, endPoint: .bottom)
                .clipShape(shape.inset(by: 1))
        }
        .kGradientStroke(shape, .glow)
    }

    private func startEditing() {
        model.draft = model.text
        model.editing = true
        fieldFocused = true
    }

    private func generate() {
        let text = model.editing || model.result == nil ? model.draft : model.text
        model.editing = false
        fieldFocused = false
        Task { await model.run(text) }
    }

    private func tokens(_ tokens: [TopicField.Token]) -> some View {
        HStack(spacing: T.chipGap) {
            ForEach(tokens) { t in
                if t.matched {
                    HStack(spacing: T.chipGap) {
                        Text(t.text).textStyle(KType.body).foregroundStyle(KColor.textPrimary)
                        if let kind = t.kind { Text(kind).textStyle(KType.footnote).foregroundStyle(KColor.textSecondary) }
                    }
                    .lineLimit(1)
                    .padding(.horizontal, T.chipPaddingX)
                    .frame(height: T.chipHeight)
                    .background(KColor.well, in: Capsule(style: .continuous))
                    .overlay(Capsule(style: .continuous).strokeBorder(KColor.swatchStroke, lineWidth: KMetrics.Stroke.hairline))
                } else {
                    Text(t.text).textStyle(KType.bodyLarge).foregroundStyle(KColor.textSecondary)
                        .strikethrough(true, color: KColor.ignoredStrike)
                        .lineLimit(1)
                        .frame(height: T.ignoredHeight)
                        .help("Not in the vocabulary, ignored")
                }
            }
        }
    }

    // MARK: Bars

    private func bar<Content: View>(leading: CGFloat, radius: CGFloat, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: T.barGap) { content() }
            .padding(.vertical, T.barPadding)
            .padding(.trailing, T.barPadding)
            .padding(.leading, leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .kCard(radius: radius)
    }

    private var noticeBar: some View {
        HStack(spacing: T.barInnerGap) {
            Icon(.sparkles, size: T.noticeIcon).foregroundStyle(KColor.textHint)
            Text("Using the built-in word engine. Turn on Apple Intelligence for topics that read whole phrases.")
                .textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Open System Settings") { NSWorkspace.shared.open(BuiltInEngineNotice.settingsURL) }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
                .focusEffectDisabled()
            KIconButton(icon: .x, label: "Dismiss") { model.dismissNotice() }
        }
        .padding(.vertical, T.barPadding)
        .padding(.trailing, T.barPadding)
        .padding(.leading, T.noticeLeading)
        .kCard(radius: T.noticeRadius)
    }

    private func lensBar(_ line: String) -> some View {
        bar(leading: T.barLeading, radius: T.barRadius) {
            HStack(spacing: T.barInnerGap) {
                if let result = model.result, let data = services.topicData {
                    HStack(spacing: -T.swatchOverlap) {
                        ForEach(Array(TopicExplain.conventionalSwatches(result.set.targets, data: data).enumerated()),
                                id: \.offset) { _, c in
                            Circle().fill(c.color)
                                .frame(width: T.swatch, height: T.swatch)
                                .background(Circle().fill(KColor.bgCard).padding(-T.swatchRing))
                        }
                    }
                    .padding(.leading, T.swatchRing)
                    .accessibilityHidden(true)
                }
                Text(line).textStyle(KType.callout).foregroundStyle(KColor.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            KSegmented("Lens", selection: Binding(get: { model.lens }, set: { l in Task { await model.setLens(l) } }),
                       options: [(LensMode.fitIn, "Fit in"), (.mixed, "Mixed"), (.standOut, "Stand out")])
                .fixedSize()
        }
    }

    private var thinkingBar: some View {
        bar(leading: T.barLeading, radius: T.barRadius) {
            HStack(spacing: T.barInnerGap) {
                HStack(spacing: T.dotGap) {
                    ForEach([KColor.glowFrom, KColor.thinkingMid, KColor.glowTo].indices, id: \.self) { i in
                        Circle().fill([KColor.glowFrom, KColor.thinkingMid, KColor.glowTo][i]).frame(width: T.dot, height: T.dot)
                    }
                }
                .accessibilityHidden(true)
                Text("Reading \(model.readingWordCount) \(model.readingWordCount == 1 ? "word" : "words"), finding 8 directions")
                    .textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
            }
            Spacer(minLength: 0)
            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                let seconds = context.date.timeIntervalSince(model.startedAt ?? context.date)
                Text("on this Mac · \(String(format: "%.1f", seconds)) s")
                    .textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
                    .padding(.trailing, T.timeTrailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Grid

    @ViewBuilder private func grid(stripHeight: CGFloat) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: T.gridGap, alignment: .top), count: T.columns),
                  spacing: T.gridGap) {
            if model.isThinking {
                ForEach(0..<8, id: \.self) { i in
                    skeleton(i, stripHeight: stripHeight).id("skeleton-\(i)").transition(KMotion.transition)
                }
            } else if let result = model.result {
                ForEach(Array(result.set.proposals.enumerated()), id: \.offset) { i, p in
                    ProposalCard(number: i + 1, proposal: p,
                                 fit: Proposals.fit(p, target: TopicExplain.target(of: p, in: result.set)),
                                 selected: i == model.selected, showsFit: !model.explaining, stripHeight: stripHeight)
                        .id("proposal-\(i)")
                        .transition(KMotion.transition)
                        // One click selects at once; the second click of a double-click opens.
                        .onClick { n in
                            model.selected = i
                            gridFocused = true
                            if KClick.isDouble(n) { openSelected() }
                        }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { model.selected = i; openSelected() }
                }
            }
        }
    }

    private func skeleton(_ i: Int, stripHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: T.cardGap) {
            RoundedRectangle(cornerRadius: KMetrics.innerRadius(outer: T.cardRadius, inset: T.cardPadding), style: .continuous)
                .fill(CSSLinearGradient(angle: 100, stops: [.init(color: KColor.skeletonEdge, location: 0.3),
                                                           .init(color: KColor.skeletonMid, location: 0.5),
                                                           .init(color: KColor.skeletonEdge, location: 0.7)])
                    .linear(in: CGSize(width: 300, height: stripHeight)))
                .frame(height: stripHeight)
            HStack {
                Capsule().fill(KColor.skeletonMid)
                    .frame(width: T.skeletonWidths[i % T.skeletonWidths.count], height: T.skeletonBar)
                Spacer(minLength: 0)
                Capsule().fill(KColor.skeletonFit).frame(width: T.skeletonFitWidth, height: T.skeletonBar)
            }
            .padding(.horizontal, T.labelPaddingX)
            .padding(.bottom, T.labelPaddingBottom)
        }
        .padding(T.cardPadding)
        .kCard(radius: T.cardRadius)
        .accessibilityHidden(true)
    }

    // MARK: Actions

    @ViewBuilder private var actions: some View {
        if model.isThinking {
            HStack {
                Spacer()
                Button { model.stop() } label: {
                    Text("Stop")
                    ButtonShortcut(text: "esc")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
                .focusEffectDisabled()
            }
        } else if model.state == .results {
            // Open in Iterate and Make a wallpaper drop under the others when the row is narrow.
            ViewThatFits(in: .horizontal) {
                HStack {
                    resultTools
                    Spacer()
                    openButtons
                }
                VStack(alignment: .trailing, spacing: T.actionsGap) {
                    HStack {
                        resultTools
                        Spacer(minLength: 0)
                    }
                    openButtons
                }
            }
            .focusEffectDisabled()
        }
    }

    private var resultTools: some View {
        HStack(spacing: T.actionsGap) {
            Button { Task { await model.newSet() } } label: {
                Icon(.refresh, size: KMetrics.Button.iconSize)
                Text("New set")
                ButtonShortcut(text: "R")
            }
            Button { Task { await model.moreLikeSelected() } } label: {
                Text("More like \(model.selected + 1)")
                ShortcutGlyphs(modifiers: [.arrowBigUp], key: "R").environment(\.kShortcutColor, KColor.textHint)
                    .foregroundStyle(KColor.textHint)
            }
            Button(action: toggleExplain) {
                Icon(.eye, size: KMetrics.Button.iconSize)
                Text("Explain")
                ButtonShortcut(text: "E")
            }
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
    }

    /// Open in Iterate, then Make a wallpaper (doc 10 2).
    @ViewBuilder private var openButtons: some View {
        HStack(spacing: T.actionsGap) {
            Button(action: openSelected) {
                Text("Open in Iterate")
                Icon(.arrowRight, size: KMetrics.Button.iconSize)
            }
            .buttonStyle(KButtonStyle(kind: .primary, size: .large))
            .fixedSize()
            MakeWallpaperButton(paletteName: model.selectedProposal?.label ?? "", action: makeWallpaper)
        }
    }

    /// Saves the selected proposal (once) and opens a new wallpaper from it in Wallpapers; the results stay.
    private func makeWallpaper() {
        guard !opening else { return }
        guard let factory = services.factory else {
            DoorFailure.report(DoorFailure.makeWallpaper, in: session)
            return
        }
        opening = true
        Task {
            defer { opening = false }
            do {
                try await model.makeWallpaper(factory: factory, session: session)
                services.storeChanged()
            } catch {
                AppServices.log.error("Cannot make a wallpaper: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.makeWallpaper, in: session)
            }
        }
    }

    private func openSelected() {
        guard !opening, model.selectedProposal != nil else { return }
        guard let factory = services.factory else {
            AppServices.log.error("Cannot open a proposal: store or library unavailable")
            DoorFailure.report(DoorFailure.open, in: session)
            return
        }
        opening = true
        Task {
            defer { opening = false }
            do {
                let id = try await model.createPalette(factory: factory)
                services.storeChanged()
                model.explaining = false
                session.destination = .palette(id)
            } catch {
                AppServices.log.error("Cannot open a proposal: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.open, in: session)
            }
        }
    }

    // MARK: Nothing understood

    private var nothingUnderstood: some View {
        VStack(spacing: T.emptyGap) {
            Icon(.message, size: T.emptyIcon)
                .foregroundStyle(KColor.textSecondary)
                .frame(width: T.emptyRing, height: T.emptyRing)
                .background(KColor.panelTop, in: Circle())
                .overlay(KGlowBorder(shape: Circle()))
            Text("None of these words are in the vocabulary yet").textStyle(KType.title3)
                .foregroundStyle(KColor.textPrimary)
            Text("Try a place, a mood, a season, a material or a kind of business. These work well:")
                .textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                .frame(maxWidth: T.emptyTextWidth)
            if let data = services.topicData {
                KFlowLayout(spacing: T.actionsGap) {
                    ForEach(TopicModel.exampleWords(in: data), id: \.self) { word in
                        Button(word) {
                            model.draft = word
                            Task { await model.run(word) }
                        }
                        .buttonStyle(KButtonStyle(kind: .ghost, size: .chip))
                        .focusEffectDisabled()
                    }
                }
                .frame(maxWidth: T.emptyWordsWidth)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Wrapping rows, centred (screen 06's example words) or from the leading edge (screen 07's tags).
struct KFlowLayout: Layout {
    var spacing: CGFloat
    var leading = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, rows.count - 1))
        return CGSize(width: rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews) {
            var x = leading ? bounds.minX : bounds.midX - row.width / 2
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for (i, s) in subviews.enumerated() {
            let size = s.sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row(items: [i], width: size.width, height: size.height))
            } else {
                rows[rows.count - 1].items.append(i)
                rows[rows.count - 1].width += extra
                rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            }
        }
        return rows
    }
}

/// A proposal (screens 04, 05): the strip with the "stands out" tag, the number and label, and the fit bar.
struct ProposalCard: View {
    typealias T = KMetrics.Topic
    let number: Int
    let proposal: Proposal
    let fit: Int
    let selected: Bool
    let showsFit: Bool
    let stripHeight: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: T.cardGap) {
            PaletteStrip(hex: proposal.palette.tones.map(\.color.hex),
                         radius: KMetrics.innerRadius(outer: T.cardRadius, inset: T.cardPadding))
                .frame(height: stripHeight)
                .overlay(alignment: .topTrailing) {
                    if proposal.standsOut {
                        Text("stands out").textStyle(KType.footnote).foregroundStyle(KColor.tagLabel)
                            .padding(.horizontal, T.tagPaddingX)
                            .padding(.vertical, T.tagPaddingY)
                            .background(KColor.tagFill, in: Capsule(style: .continuous))
                            .padding(T.tagInset)
                    }
                }
            HStack(spacing: T.fitGap) {
                // B50: a label longer than the card wraps (never clipped or truncated); the number sits on its first
                // line.
                HStack(alignment: .firstTextBaseline, spacing: T.numberGap) {
                    Text("\(number)").textStyle(KType.mono14).foregroundStyle(KColor.textHint)
                        .fixedSize()
                    Text(proposal.label).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if showsFit {
                    Capsule().fill(KColor.well)
                        .frame(width: T.fitBarWidth, height: T.fitBarHeight)
                        .overlay(alignment: .leading) {
                            Capsule().fill(KGradient.glow.linear(in: CGSize(width: T.fitBarWidth, height: T.fitBarHeight)))
                                .frame(width: T.fitBarWidth * CGFloat(fit) / 100)
                        }
                        .clipShape(Capsule())
                    Text("\(fit)").textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
                }
            }
            .padding(.horizontal, T.labelPaddingX)
            .padding(.bottom, T.labelPaddingBottom)
        }
        // A row's cards are as tall as its tallest (a wrapped label), top aligned.
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(T.cardPadding)
        .kCard(radius: T.cardRadius)
        .overlay { if selected { shape.strokeBorder(KColor.proposalSelected, lineWidth: T.selectedOutline) } }
        .contentShape(shape)
        // B53: the card fill steps on hover, as Library's cards (KInteraction).
        .kCardHover()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(number), \(proposal.label)\(proposal.standsOut ? ", stands out" : ""), fit \(fit)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The explain panel in the inspector (screen 05).
struct TopicExplainPanel: View {
    typealias T = KMetrics.Topic
    let model: TopicModel
    @Environment(AppServices.self) private var services

    var body: some View {
        if let p = model.selectedProposal, let result = model.result, let data = services.topicData {
            VStack(alignment: .leading, spacing: KMetrics.Shell.sidebarGroupGap) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: T.explainTitleGap) {
                        Text("Explain, proposal \(model.selected + 1)").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                        Text(p.label).textStyle(KType.heading).foregroundStyle(KColor.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                    }
                    Spacer(minLength: 0)
                    Button { model.explaining = false } label: {
                        Icon(.x, size: KMetrics.Button.iconOnlyGlyph).foregroundStyle(KColor.textSecondary)
                            .frame(width: T.explainClose, height: T.explainClose)
                            .background(KGhostFill().clipShape(Circle().inset(by: 1)))
                            .overlay(Circle().strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline))
                            .contentShape(Circle())
                    }
                    .buttonStyle(KStateButtonStyle(focus: .circle))
                    .accessibilityLabel("Close explain")
                }
                PaletteStrip(hex: p.palette.tones.map(\.color.hex), radius: T.explainStripRadius)
                    .frame(height: T.explainStrip)
                VStack(alignment: .leading, spacing: T.explainRowsGap) {
                    ForEach(TopicExplain.rows(p)) { row($0) }
                }
                prose(TopicExplain.sentences(p, result: result, data: data))
                VStack(alignment: .leading, spacing: T.explainWordsGap) {
                    Text("Words read as").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    ForEach(Array(TopicExplain.wordsRead(p, result: result, data: data).enumerated()), id: \.offset) { _, w in
                        HStack(alignment: .firstTextBaseline) {
                            Text(w.word).foregroundStyle(KColor.textPrimary)
                            Spacer(minLength: KMetrics.Space.x8)
                            Text(w.detail).foregroundStyle(KColor.textSecondary).multilineTextAlignment(.trailing)
                        }
                        .textStyle(KType.callout)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ r: TopicExplain.Row) -> some View {
        VStack(alignment: .leading, spacing: T.explainRowGap) {
            HStack {
                Text(r.name).foregroundStyle(KColor.textSecondary).textStyle(KType.callout)
                Spacer()
                Text(r.value).textStyle(KType.mono13).foregroundStyle(KColor.textPrimary)
            }
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(KColor.well)
                        .overlay(Capsule().strokeBorder(KColor.wellLine, lineWidth: KMetrics.Stroke.hairline))
                    Capsule().fill(KGradient.glow.linear(in: CGSize(width: w * (r.bandEnd - r.bandStart), height: T.explainTrack)))
                        .opacity(T.explainBandOpacity)
                        .frame(width: max(0, w * (r.bandEnd - r.bandStart)))
                        .offset(x: w * r.bandStart)
                    // Audit 3, D17: the marker's edge is handle.border, as the track, dial and wheel dots (F59, F60).
                    Circle().fill(KColor.textPrimary)
                        .overlay(Circle().strokeBorder(KColor.handleBorder, lineWidth: KMetrics.Stroke.hairline))
                        .frame(width: T.explainMarker, height: T.explainMarker)
                        .offset(x: w * min(max(r.position, 0), 1) - T.explainMarker / 2)
                }
            }
            .frame(height: T.explainTrack)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.name) \(r.value)")
    }

    private func prose(_ sentences: [(word: String?, rest: String)]) -> some View {
        var text = AttributedString()
        for (i, s) in sentences.enumerated() {
            if i > 0 { text += AttributedString(" ") }
            if let word = s.word {
                var w = AttributedString(word)
                w.foregroundColor = KColor.textPrimary
                text += w
            }
            var rest = AttributedString(s.rest)
            rest.foregroundColor = KColor.textSecondary
            text += rest
        }
        return Text(text)
            .textStyle(KType.calloutLoose)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(T.explainCardPadding)
            .kCard(radius: T.explainCardRadius)
    }
}

/// The Topic door's keys (doc 07 7.3), from the shortcut table: R a new set, ⇧R more like the selected, E explain.
enum TopicKey {
    enum Action: Hashable, Sendable { case newSet, moreLike, explain }

    static func command(_ action: Action) -> CommandID {
        switch action {
        case .newSet: .newSet
        case .moreLike: .moreLike
        case .explain: .explain
        }
    }

    /// B33: the proposal number a key names, 1 to 8.
    static func number(_ characters: String) -> Int? {
        guard characters.count == 1, let n = Int(characters), (1...8).contains(n) else { return nil }
        return n
    }

    static func action(characters: String, modifiers: NSEvent.ModifierFlags) -> Action? {
        [Action.newSet, .moreLike, .explain].first {
            Shortcuts.keys(command($0))?.matches(characters: characters, modifiers: modifiers) == true
        }
    }
}

/// Audit 2, I55: what makes the Topic page's parts come and go.
struct TopicMotionKey: Equatable {
    let notice: Bool
    let thinking: Bool
    let state: TopicModel.State
}
