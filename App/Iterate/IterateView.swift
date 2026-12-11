import AppKit
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTopic
import SwiftUI

/// One tone card on Iterate (screen 13): place, lock, name, hex, L, C and hue, and its best contrast in the palette.
struct IterateCard: Sendable, Hashable, Identifiable {
    let id: UUID
    /// "01".
    let number: String
    let name: String
    /// "#efeeff".
    let hex: String
    /// "L 0.95", "C 0.023", "289°" (the design's own format).
    let values: [String]
    /// "16.3:1 with Night".
    let contrast: String
    let colour: OKLCH
    /// The palette tone the card's text is drawn in: the one with the highest contrast against this tone.
    let label: OKLCH
    let locked: Bool
    /// Settings, Colour, Names on tones: the name line shows (the name stays for VoiceOver and contrast lines).
    var showsName = true

    /// Audit 4, A13: the card's whole text, for its tooltip and VoiceOver label, so a line a narrow card leaves out
    /// is still there: "Dusk, #3a5f9c, L 0.45, C 0.090, 254°".
    var fullText: String {
        ([name, hex] + Self.values(colour)).joined(separator: ", ")
    }

    /// What Settings, Colour changes on the cards: hex case, the L, C and hue line, the names.
    struct Display: Hashable, Sendable {
        var uppercaseHex = false
        var showLCH = true
        var showNames = true
    }

    static func cards(_ palette: Palette, naming: Naming?, display: Display = Display()) -> [IterateCard] {
        let tones = palette.tones
        let auto = naming.map { PaletteSession.autoToneNames(tones, naming: $0) } ?? [:]
        func name(_ t: Tone) -> String { t.name ?? auto[t.id] ?? t.hex.lowercased() }
        return tones.enumerated().map { i, t in
            let others = tones.filter { $0.id != t.id }
            let partner = others.max { WCAG.ratio($0.color, t.color) < WCAG.ratio($1.color, t.color) }
            let contrast = partner.map { String(format: "%.1f:1 with %@", WCAG.ratio($0.color, t.color), name($0)) } ?? ""
            return IterateCard(id: t.id, number: String(format: "%02d", i + 1), name: name(t),
                               hex: display.uppercaseHex ? t.hex.uppercased() : t.hex.lowercased(),
                               values: display.showLCH ? values(t.color) : [], contrast: contrast, colour: t.color,
                               label: partner?.color ?? t.color, locked: t.locked, showsName: display.showNames)
        }
    }

    static func values(_ c: OKLCH) -> [String] {
        [String(format: "L %.2f", c.L), String(format: "C %.3f", c.C), String(format: "%.0f°", c.h)]
    }
}

/// The lightness track's markers: the displayed palette's tones (the dials applied), as the cards show them.
enum IterateTrack {
    static func tones(_ palette: Palette) -> [KTrackTone] {
        palette.displayed.tones.map { t in
            let e = t.color.mapped(to: .sRGB).encoded(in: .sRGB)
            func byte(_ v: Double) -> UInt8 { UInt8((min(max(v.finiteOrZero, 0), 1) * 255).rounded()) }
            return KTrackTone(id: t.id.uuidString, value: t.color.L,
                              colour: RGBA(r: byte(e.r), g: byte(e.g), b: byte(e.b), a: 1),
                              name: t.name ?? t.hex.lowercased(), locked: t.locked)
        }
    }
}

/// Iterate main (screen 13): the header, the tone cards, the lightness track, and the Mood card's shuffle controls.
/// The cards, the lightness track and the colour map show the displayed palette (the dials applied). Single keys (doc 07 7.2): 1 to 9 select, L locks, Space shuffles the
/// unlocked tones, ⇧Space the selected one, ⌥Space within the mood.
struct IterateView: View {
    typealias M = KMetrics.Iterate
    @Bindable var session: PaletteSession

    @Environment(AppServices.self) private var services
    @FocusState private var focused: Bool

    var body: some View {
        if let doc = session.document {
            Group {
                if let compare = session.compareModel {
                    CompareView(session: session, model: compare, header: AnyView(compareHeader(doc.name, tags: doc.tags)))
                } else {
                    column(doc)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(phases: [.down, .repeat]) { key($0) }
            .onCopyCommand {
                // Edit > Copy (⌘C) lands here: Settings' copy format, as the key path uses (D49). Not while Compare
                // covers the cards (Audit 2, I84).
                if session.compareOpen { return [] }
                session.copyCommand()
                return session.copied.map { [NSItemProvider(object: $0.text as NSString)] } ?? []
            }
            .onAppear { focused = true }
            // After a change made outside the page (an inspector ruler, a menu), the single keys come back to
            // Iterate unless a text field is being typed in (D36).
            .onChange(of: session.changeCount) {
                if PageKeys.reclaims(textHasFocus: CommandRouter.textHasFocus) { focused = true }
            }
        }
    }

    /// The palette shown: the live preview, else the open document's (this view only draws with a document).
    @ViewBuilder private func column(_ doc: PaletteDocument) -> some View {
            let p = session.palette ?? doc.palette
            VStack(alignment: .leading, spacing: M.gap) {
                if let preview = session.historyPreview {
                    HistoryPreviewBanner(session: session, model: preview)
                }
                header(doc.name, tags: doc.tags)
                if let preview = session.historyPreview {
                    // Previewing a past state (screen 26): its cards and track, then what changed since. The cards
                    // give way (280 drawn) so what changed stays whole.
                    FitColumnLayout(spacing: M.gap) {
                        VStack(spacing: M.cardsTrackGap) {
                            cards(p).frame(maxHeight: M.cardHeightHistory)
                            track(p)
                        }
                        HistoryDeltaCard(model: preview, uppercaseHex: session.settings.hexCase == .uppercase)
                    }
                } else if session.splitState != nil {
                    // Split (screen 57): the bracket over the two new tones, compact cards, no track.
                    FitColumnLayout(spacing: M.gap) {
                        splitCards(p)
                        bottom(p)
                    }
                } else if let missing = session.whatsMissing {
                    // What's missing (screen 15): shorter cards, the track, then the suggestions.
                    // The cards give way (300 drawn) so the suggestions and their buttons stay whole.
                    FitColumnLayout(spacing: M.gap) {
                        VStack(spacing: M.cardsTrackGap) {
                            cards(p).frame(maxHeight: M.cardHeightMissing)
                            track(p)
                        }
                        WhatsMissingCard(session: session, model: missing)
                        .transition(KMotion.transition)
                    }
                } else if session.showsToneAlternatives, let id = session.singleSelection,
                          let tone = p.displayed.tones.first(where: { $0.id == id }) {
                    // One tone selected (screen 14): shorter cards, its alternatives and the tone in use.
                    // The cards give way (204 drawn) so the alternatives and the tone in use stay whole.
                    FitColumnLayout(spacing: M.gap) {
                        cards(p).frame(maxHeight: M.cardHeightSelected)
                        VStack(spacing: M.gap) {
                            AlternativesCard(session: session, name: session.toneName(tone))
                            InUseCard(session: session, tone: tone)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        .transition(KMotion.transition)
                    }
                } else {
                    // The cards give way (318 drawn, 196 on screen 49) so the colour map and the dials stay whole.
                    FitColumnLayout(spacing: M.gap) {
                        VStack(spacing: M.cardsTrackGap) {
                            cards(p, addTile: true).frame(maxHeight: M.cardHeight)
                            track(p)
                        }
                        bottom(p)
                    }
                    // A click on empty space clears the selection: the inspector shows the palette.
                    .background { Color.clear.contentShape(Rectangle()).onTapGesture { session.clickEmptySpace() } }
                }
            }
            // Audit 2, I55: What's missing, the alternatives and the tone in use come and go with KMotion, the
            // cards giving way smoothly; a tone added or removed eases the 6 and 7-tone layout. Previewing a past
            // state or a split changes the palette render itself in the same step, and a render never animates:
            // those stay instant (the inner override wins for them).
            .transaction(value: Self.renderKey(session)) { $0.animation = nil }
            .kAppearMotion(value: Self.motionKey(session, p))
    }

    struct MotionKey: Equatable {
        let missing: Bool
        let alternatives: Bool
        let tones: [UUID]
    }

    struct RenderKey: Equatable {
        let history: HistoryPreviewModel?
        let split: Bool
    }

    static func motionKey(_ session: PaletteSession, _ p: Palette) -> MotionKey {
        MotionKey(missing: session.whatsMissing != nil, alternatives: session.showsToneAlternatives,
                  tones: p.tones.map(\.id))
    }

    static func renderKey(_ session: PaletteSession) -> RenderKey {
        RenderKey(history: session.historyPreview, split: session.splitState != nil)
    }

    private func cards(_ p: Palette, addTile: Bool = false) -> some View {
        let layout = IterateCardLayout.forToneCount(p.tones.count)
        return HStack(spacing: layout.gap) {
            ForEach(IterateCard.cards(p.displayed, naming: services.naming, display: services.settings.cardDisplay)) {
                card($0, layout: layout).transition(KMotion.transition)
            }
            if addTile, session.canAddTone { addToneTile(layout).transition(KMotion.transition) }
        }
    }

    /// The + tile after the last card (Group 7B): Add tone, ⌘=; hidden at seven tones.
    private func addToneTile(_ layout: IterateCardLayout) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.radius, style: .continuous)
        return Button { session.addBestTone() } label: {
            VStack(spacing: M.addTileGap) {
                Icon(.plus, size: M.addTileIcon)
                Text("Add tone").textStyle(KType.callout).fixedSize()
                ShortcutGlyphs(modifiers: [.command], key: "=").foregroundStyle(KColor.textHint)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(KColor.textSecondary)
            .frame(width: M.addTileWidth)
            .frame(maxHeight: .infinity)
            .background {
                shape.strokeBorder(KColor.line, style: StrokeStyle(lineWidth: KMetrics.Stroke.hairline,
                                                                   dash: [M.addTileDash, M.addTileDash]))
            }
            .contentShape(shape)
        }
        .buttonStyle(KCardPressStyle(shape: shape, filled: false))
        .focusEffectDisabled()
        .help("Add tone (⌘=)")
        .accessibilityLabel("Add tone")
    }

    private func bottom(_ p: Palette) -> some View {
                // Audit 2, I26: the map card's share comes from the row's proposed width in the layout pass, so the
                // first frame is final (no 0-wide measure first).
                IterateBottomRow(spacing: M.bottomGap) {
                    ColourMapCard(session: session, palette: p)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(M.panelPadding)
                        .kCard(radius: M.panelRadius)
                    mood
                }
                .frame(maxHeight: .infinity)
    }

    // MARK: Header

    private func header(_ name: String, tags: [String]) -> some View {
        HStack {
            titleAndTags(name, tags: tags)
            Spacer(minLength: KMetrics.Space.x8)
            if session.splitState != nil {
                tones
            } else {
                actions
            }
        }
        .frame(height: M.headerHeight)
    }

    private func titleAndTags(_ name: String, tags: [String]) -> some View {
            HStack(spacing: M.titleGap) {
                // Audit 4, A15: a name cut at the small sizes is shown whole on hover.
                Text(name).textStyle(KType.title2).foregroundStyle(KColor.textPrimary).lineLimit(1)
                    .help(name)
                    .accessibilityAddTraits(.isHeader)
                if !tags.isEmpty {
                    HStack(spacing: M.tagGap) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                                .padding(.horizontal, M.tagPaddingX)
                                .frame(height: M.tagHeight)
                                .background(Capsule().fill(KColor.iterateTagFill))
                                .overlay(Capsule().strokeBorder(KColor.iterateTagBorder, lineWidth: KMetrics.Stroke.hairline))
                        }
                    }
                }
            }
    }

    /// Screen 16's header: the name and tags, New branch and Done comparing.
    private func compareHeader(_ name: String, tags: [String]) -> some View {
        HStack {
            titleAndTags(name, tags: tags)
            Spacer(minLength: KMetrics.Space.x8)
            HStack(spacing: M.actionGap) {
                Button { Task { await session.branchOrSayWhy() } } label: {
                    Icon(.gitBranch, size: KMetrics.Button.iconSize)
                    Text("New branch")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                .disabled(!session.canBranch)
                .help(session.branchUnavailableReason ?? "Start a branch from this state (B)")
                Button { session.closeCompare() } label: { Text("Done comparing") }
                    .buttonStyle(KButtonStyle(kind: .primary, size: .action))
            }
            .focusEffectDisabled()
        }
        .frame(height: M.headerHeight)
    }

    /// Screen 57: "Tones", Fewer (takes the split back), the count, More (drawn inactive).
    private var tones: some View {
        HStack(spacing: M.tonesGap) {
            Text("Tones").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            toneStep(.minus, "Fewer tones", enabled: session.canFewerTones) { session.fewerTones() }
            Text("\((session.palette?.tones ?? []).count)").textStyle(KType.mono16).foregroundStyle(KColor.textPrimary)
                .frame(width: M.tonesValueWidth)
            toneStep(.plus, "More tones", enabled: session.canMoreTones) {}
        }
        .focusEffectDisabled()
    }

    private func toneStep(_ icon: TablerIcon, _ label: String, enabled: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Icon(icon, size: M.tonesIcon).foregroundStyle(enabled ? KColor.textPrimary : KColor.textSecondary)
                .frame(width: M.tonesButton, height: M.tonesButton)
                .background { KGradient.ghostFill.clipShape(Circle().inset(by: 1)) }
                .kGradientStroke(Circle(), .card)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var actions: some View {
            HStack(spacing: M.actionGap) {
                Button { Task { await session.branchOrSayWhy() } } label: {
                    Icon(.gitBranch, size: KMetrics.Button.iconSize)
                    Text("Branch")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                .disabled(!session.canBranch)
                .help(session.branchUnavailableReason ?? "Start a branch from this state (B)")
                Button { session.toggleCompare() } label: {
                    Icon(.arrowsSplit2, size: KMetrics.Button.iconSize)
                    Text("Compare")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                .disabled(!session.canCompare)
                // Audit 2, I67: off, it says why, in the menu's words (as Branch does).
                .help(CommandState(session: session).reason(.compareBranches) ?? "Compare branches")
                Button { session.toggleWhatsMissing() } label: {
                    Icon(.sparkles, size: KMetrics.Button.iconSize)
                    Text("What’s missing")
                    ButtonShortcut(text: "W")
                }
                .buttonStyle(KButtonStyle(kind: .ghost, size: .action))
                .disabled(!session.canShowWhatsMissing && !session.whatsMissingOpen)
                .help(CommandState(session: session).reason(.whatsMissing) ?? "What’s missing (W)")
                .accessibilityAddTraits(session.whatsMissingOpen ? .isSelected : [])
            }
            .focusEffectDisabled()
    }

    // MARK: Split cards (screen 57)

    private func splitCards(_ p: Palette) -> some View {
        let shown = IterateCard.cards(p.displayed, naming: services.naming, display: services.settings.cardDisplay)
        return VStack(spacing: M.bracketGap) {
            GeometryReader { geo in
                if let b = session.splitBracket, !shown.isEmpty {
                    let n = CGFloat(shown.count), w = geo.size.width
                    let left = CGFloat(b.first) / n * w + M.bracketInset
                    let width = CGFloat(b.count) / n * w - M.bracketShort
                    UnevenRoundedRectangle(topLeadingRadius: M.bracketRadius, topTrailingRadius: M.bracketRadius,
                                           style: .continuous)
                        .stroke(KColor.glowTo, lineWidth: M.bracketLine)
                        .mask(alignment: .top) { Rectangle().frame(height: M.bracketHeight - M.bracketLine / 2) }
                        .frame(width: max(width, 0), height: M.bracketHeight)
                        .offset(x: left, y: M.bracketTop)
                    Text(b.title).textStyle(KType.caption).foregroundStyle(KColor.glowTo).lineLimit(1).fixedSize()
                        .padding(.horizontal, M.bracketLabelPaddingX)
                        .background(KColor.splitBracketLabel)
                        .position(x: (CGFloat(b.first) + CGFloat(b.count) / 2) / n * w, y: M.bracketLabelTop + M.bracketRow / 2)
                }
            }
            .frame(height: M.bracketRow)
            .accessibilityElement(children: .combine)
            HStack(spacing: M.splitCardGap) {
                ForEach(shown) { splitCard($0) }
            }
            .frame(maxHeight: M.splitCardHeight)
        }
    }

    private func splitCard(_ c: IterateCard) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.splitCardRadius, style: .continuous)
        let L = (session.palette?.displayed.tones ?? []).first { $0.id == c.id }?.color.L ?? 0
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text(c.number).textStyle(KType.monoKey).opacity(M.numberOpacity)
                Spacer(minLength: 0)
                Icon(c.locked ? .lock : .lockOpen, size: M.splitLockIcon).foregroundStyle(KColor.seedLockIcon)
                    .frame(width: M.splitLockBadge, height: M.splitLockBadge)
                    .background(Circle().fill(KColor.iterateLockFill))
                    .overlay(Circle().strokeBorder(KColor.iterateLockBorder, lineWidth: KMetrics.Stroke.hairline))
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: M.splitCardTextGap) {
                if c.showsName { Text(c.name).textStyle(KType.cardTitleSmall).lineLimit(1) }
                Text(c.hex).textStyle(KType.monoKey).opacity(M.hexOpacity)
                Text("L " + String(format: "%.2f", L)).textStyle(KType.mono10half).opacity(M.numberOpacity)
            }
        }
        .foregroundStyle(KTrackGradient.colour(c.label))
        .padding(M.splitCardPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            shape.fill(KTrackGradient.colour(c.colour))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: KColor.iterateCardSheen, location: 0),
                                                            .init(color: .clear, location: M.cardSheenEnd)],
                                                    startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(KColor.iterateCardRing, lineWidth: KMetrics.Stroke.hairline))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(c.name) \(c.hex)")
    }

    // MARK: Tone cards

    private func cardText(_ c: IterateCard, values: Bool, layout: IterateCardLayout) -> some View {
        VStack(alignment: .leading, spacing: layout.textGap) {
            // The name may take a second line on narrow cards rather than being cut.
            if c.showsName {
                Text(c.name).textStyle(layout.nameStyle).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            // Audit 4, A13 (decided): on a card too narrow for the hex (9 to 12 tones), the hex line goes rather
            // than run past the card; the name and the values stay.
            ViewThatFits(in: .horizontal) {
                Text(c.hex).textStyle(layout.hexStyle).opacity(M.hexOpacity).fixedSize()
                Color.clear.frame(width: 0, height: 0)
            }
            if values, layout.compact {
                if let l = c.values.first {
                    // Audit 4, A13 (decided): too narrow for the line (10 to 12 tones in small windows), it goes on
                    // that card only; the tooltip, VoiceOver and the inspector keep the values.
                    ViewThatFits(in: .horizontal) {
                        Text(l).textStyle(KType.mono10half).opacity(M.numberOpacity).fixedSize()
                        Color.clear.frame(width: 0, height: 0)
                    }
                }
            } else if values {
                Rectangle().frame(height: KMetrics.Stroke.hairline).opacity(M.dividerOpacity)
                    .padding(.vertical, M.dividerMargin)
                if !c.values.isEmpty {
                    // L, C and hue on one line; on a card too narrow for all three the line goes, as screen 49
                    // draws it (D8), rather than cut.
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            ForEach(Array(c.values.enumerated()), id: \.offset) { i, v in
                                if i > 0 { Spacer(minLength: KMetrics.Space.x4) }
                                Text(v).fixedSize()
                            }
                        }
                        EmptyView()
                    }
                    .textStyle(KType.monoKey).opacity(M.valueOpacity)
                }
                Text(c.contrast).textStyle(KType.footnote).opacity(M.valueOpacity).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func lockButton(_ c: IterateCard, layout: IterateCardLayout) -> some View {
        Button { session.toggleLock(c.id) } label: {
            Icon(c.locked ? .lock : .lockOpen, size: layout.lockIcon).foregroundStyle(KColor.seedLockIcon)
                .frame(width: layout.lockBadge, height: layout.lockBadge)
                .background(Circle().fill(KColor.iterateLockFill))
                .overlay(Circle().strokeBorder(KColor.iterateLockBorder, lineWidth: KMetrics.Stroke.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .accessibilityLabel(c.locked ? "Unlock \(c.name)" : "Lock \(c.name)")
    }

    private func card(_ c: IterateCard, layout: IterateCardLayout) -> some View {
        let shape = RoundedRectangle(cornerRadius: layout.radius, style: .continuous)
        let selected = session.selection.contains(c.id)
        let ink = KTrackGradient.colour(c.label)
        return VStack(alignment: .leading, spacing: 0) {
            // Audit 4, A13: on a card too narrow for both (9 to 12 tones, sizes no canvas draws), the number gives
            // way and the lock badge stays, as the hex line does; the card's place still says its order.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top) {
                    Text(c.number).textStyle(KType.monoKey).opacity(M.numberOpacity)
                    Spacer(minLength: 0)
                    lockButton(c, layout: layout)
                }
                // The badge keeps its full size; on the narrowest card (12 tones at 1320 x 760) it may use a point
                // of the padding, never more than the card.
                HStack(alignment: .top) {
                    Spacer(minLength: 0)
                    lockButton(c, layout: layout).fixedSize()
                }
            }
            Spacer(minLength: 0)
            // Short cards (the minimum window with tone by tone, What's missing or a history preview open) keep
            // the name and hex and leave the values to the inspector, so nothing is cut at the card's padding.
            ViewThatFits(in: .vertical) {
                cardText(c, values: true, layout: layout)
                cardText(c, values: false, layout: layout)
            }
            .layoutPriority(1)
        }
        .foregroundStyle(ink)
        .padding(layout.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            shape.fill(KTrackGradient.colour(c.colour))
                .overlay(shape.fill(LinearGradient(stops: [.init(color: KColor.iterateCardSheen, location: 0),
                                                            .init(color: .clear, location: M.cardSheenEnd)],
                                                    startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(KColor.iterateCardRing, lineWidth: KMetrics.Stroke.hairline))
        }
        .overlay {
            // Audit 2, I68 (decided): with more than one card selected the outlines are drawn inside each card, so
            // neighbours' outlines never touch; one selected card keeps screen 14's outline outside.
            if selected, session.selection.count > 1 {
                shape.strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline).allowsHitTesting(false)
            } else if selected {
                // 2 px, 3 outside (screen 14): the outline's outer radius is the card's plus 5.
                let o = M.selectedOffset + M.selectedOutline
                RoundedRectangle(cornerRadius: layout.radius + o, style: .continuous)
                    .strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline)
                    .padding(-o)
                    .allowsHitTesting(false)
            }
        }
        .kRingHover(shape)
        .contentShape(shape)
        .onClick { n in session.clickCard(c.id, adding: NSEvent.modifierFlags.contains(.command), clickCount: n) }
        .contextMenu { menu(c) }
        .accessibilityElement(children: .contain)
        .help(c.fullText)
        .accessibilityLabel(c.fullText)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        // Audit 4, A36: the button trait has its action: a click's selection.
        .accessibilityAction { session.clickCard(c.id, adding: false, clickCount: 1) }
    }

    // MARK: Lightness track

    private func track(_ p: Palette) -> some View {
        KToneTrack(.lightness, tones: IterateTrack.tones(p),
                          selection: Binding(get: { session.selection.last?.uuidString },
                                             set: { s in if let s, let id = UUID(uuidString: s) { session.select(id) } }),
                          style: .bars,
                          onChange: { id, L in if let u = UUID(uuidString: id) { session.previewLightness(u, L) } },
                          onCommit: { id, L in if let u = UUID(uuidString: id) { session.commitLightness(u, L) } })
    }

    // MARK: Mood card: shuffle controls

    private var mood: some View {
        VStack(alignment: .leading, spacing: M.moodGap) {
            HStack {
                Text("Mood").textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                Spacer(minLength: KMetrics.Space.x8)
                Toggle(isOn: $session.keepMoodWhileShuffling) {
                    Text("Keep mood while shuffling").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                }
                .toggleStyle(KToggleStyle())
            }
            // The dials take the space between the header and Shuffle strength: as large as four across and that
            // height allow, never below the drawn 88, centred in it (screens 13, 49, 57).
            GeometryReader { geo in
                let size = MoodDialLayout.size(width: geo.size.width, height: geo.size.height)
                HStack(spacing: 0) {
                    ForEach(Array(DialState.Dial.allCases.enumerated()), id: \.offset) { i, dial in
                        if i > 0 { Spacer(minLength: 0) }
                        MoodDial(session: session, dial: dial, size: size)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(minHeight: MoodDialLayout.height(of: KMetrics.Dial.screen))
            .padding(.horizontal, M.dialsPaddingX)
            KRuler(M.strengthSpec, value: $session.shuffleStrength, stepper: false)
            // Screen 49: where the row is too narrow for Shuffle one, it is left out (⇧Space and the menu keep
            // it); no button is ever squeezed or truncated.
            ViewThatFits(in: .horizontal) {
                ShuffleRow(session: session, one: true)
                ShuffleRow(session: session, one: false)
            }
        }
        .padding(M.panelPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .kCard(radius: M.panelRadius)
    }


    // MARK: Right-click menu (screen 58)

    @ViewBuilder private func menu(_ c: IterateCard) -> some View {
        ForEach(Array(ToneMenu.items.enumerated()), id: \.offset) { _, item in
            if item.dividerAbove { Divider() }
            menuButton(item, c)
        }
    }

    @ViewBuilder private func menuButton(_ item: ToneMenu.Item, _ c: IterateCard) -> some View {
        let title = item.action == .lock && c.locked ? "Unlock tone" : item.title
        let button = Button(role: item.action == .remove ? .destructive : nil) {
            session.perform(item.action, on: c.id)
        } label: {
            switch item.action {
            case .copy(.hex): Label { Text(title) } icon: { Icon(.copy, size: M.menuIcon) }
            case .lock: Label { Text(title) } icon: { Icon(c.locked ? .lockOpen : .lock, size: M.menuIcon) }
            case .split: Label { Text(title) } icon: { Icon(.arrowsSplit2, size: M.menuIcon) }
            case .findSimilar: Label { Text(title) } icon: { Icon(.books, size: M.menuIcon) }
            case .remove: Label { Text(title) } icon: { Icon(.trash, size: M.menuIcon) }
            case .toneByTone: Label { Text(title) } icon: { Icon(.layoutDashboard, size: M.menuIcon) }
            default: Text(title)
            }
        }
        switch item.action {
        // The shortcuts the context menu shows, from the shortcut table.
        case .copy(.hex): button.keyboardShortcut(CommandID.copyHex)
        case .copy(.lch): button.keyboardShortcut(CommandID.copyLCH)
        case .lock: button.keyboardShortcut(CommandID.lockTone)
        case .remove: button.keyboardShortcut(CommandID.removeTone)
        case .split:
            let reason = session.splitUnavailableReason(c.id)
            button.disabled(reason != nil).help(reason ?? "")
        default: button
        }
    }

    // MARK: Keys

    private func key(_ press: KeyPress) -> KeyPress.Result {
        // Audit 2, I84 (decided): Compare covers the cards, so their single keys (Space, L, ⌫, W, ...) do nothing.
        if session.compareOpen { return .ignored }
        // ← → step through the alternatives, Return takes the one shown, esc puts the tone back (doc 07 7.1, 7.2).
        if press.modifiers.isEmpty {
            switch press.key {
            case .leftArrow, .rightArrow:
                guard session.showsToneAlternatives else { return .ignored }
                session.stepAlternative(press.key == .rightArrow ? 1 : -1)
                return .handled
            case .return:
                guard press.phase == .down else { return .ignored }
                if session.historyPreviewID != nil {
                    Task { await session.restoreHistoryPreview() }
                    return .handled
                }
                if session.acceptAlternative() { return .handled }
                // Return with one tone selected opens tone by tone.
                guard !session.showsToneAlternatives, session.singleSelection != nil else { return .ignored }
                session.openToneByTone()
                return .handled
            // Esc is the window's (EscapeRouter).
            // ⌫ is Palette > Remove tone on the menu bar.
            default: break
            }
        }
        guard press.phase == .down else { return .ignored }
        var mods = NSEvent.ModifierFlags()
        if press.modifiers.contains(.shift) { mods.insert(.shift) }
        if press.modifiers.contains(.option) { mods.insert(.option) }
        if press.modifiers.contains(.command) { mods.insert(.command) }
        if press.modifiers.contains(.control) { mods.insert(.control) }
        let characters = press.key == .space ? " " : press.characters
        if let format = IterateKey.copyFormat(characters: characters, modifiers: mods, preferred: session.settings.copyFormat) {
            session.copy(format)
            return .handled
        }
        guard let action = IterateKey.action(characters: characters, modifiers: mods),
              !Shortcuts.isMenuBound(IterateKey.command(action)) else { return .ignored }
        session.perform(action)
        return .handled
    }
}

/// The tone cards' layout by tone count: up to five as screen 13 draws them; six and seven as screen 56 (8 apart,
/// radius 18, padding 12, name 13, hex 11, the L value only). The Add tone tile takes its fixed width after the
/// last card while there is room for another tone.
struct IterateCardLayout: Hashable, Sendable {
    typealias M = KMetrics.Iterate
    let gap: CGFloat
    let radius: CGFloat
    let padding: CGFloat
    let textGap: CGFloat
    let lockBadge: CGFloat
    /// Audit 3, D49 (screen 56): the lock glyph, 14, or 12 at seven tones.
    let lockIcon: CGFloat
    let nameStyle: TextStyle
    let hexStyle: TextStyle
    /// Screen 56: the L value under the hex, no divider, no C, hue or contrast line.
    let compact: Bool

    static let standard = IterateCardLayout(gap: M.cardGap, radius: M.cardRadius, padding: M.cardPadding,
                                            textGap: M.cardTextGap, lockBadge: M.lockBadge, lockIcon: M.lockIcon,
                                            nameStyle: KType.cardTitle,
                                            hexStyle: KType.mono12, compact: false)
    static let seven = IterateCardLayout(gap: M.compactCardGap, radius: M.compactCardRadius, padding: M.compactCardPadding,
                                         textGap: M.compactCardTextGap, lockBadge: M.compactLockBadge,
                                         lockIcon: M.splitLockIcon,
                                         nameStyle: KType.cardTitleSmall, hexStyle: KType.monoKey, compact: true)

    static func forToneCount(_ n: Int) -> IterateCardLayout { n >= 6 ? seven : standard }

    /// Whether the Add tone tile shows after the cards.
    static func showsAddTile(toneCount n: Int) -> Bool { n < PaletteSession.addToneLimit }

    /// One card's width in a row: the row less the tile (and its gap) and the gaps between cards, shared out.
    static func cardWidth(toneCount n: Int, row: CGFloat) -> CGFloat {
        let l = forToneCount(n)
        let slots = CGFloat(n) + (showsAddTile(toneCount: n) ? 1 : 0)
        let tile = showsAddTile(toneCount: n) ? M.addTileWidth : 0
        return max(0, (row - tile - (slots - 1) * l.gap) / CGFloat(max(n, 1)))
    }

    /// Audit 4, A13: the widest the hex line runs ("#efeeff"), the card's own measure for keeping it.
    var hexWidth: CGFloat { 7 * hexStyle.size * 0.6 }

    /// Whether a card this wide keeps its hex line inside its padding.
    func showsHex(cardWidth: CGFloat) -> Bool { cardWidth - 2 * padding >= hexWidth }

    /// Audit 4, A13: the number, the 8 pt gap and the lock badge across the top.
    var topRowWidth: CGFloat { KType.monoKey.size * 0.6 * 2 + KMetrics.Space.x8 + lockBadge }

    /// Audit 4, A13: the compact L line ("L 0.82" at mono 10.5) and whether a card this wide keeps it.
    var valuesWidth: CGFloat { 6 * KType.mono10half.size * 0.6 }
    func showsValues(cardWidth: CGFloat) -> Bool { !compact || cardWidth - 2 * padding >= valuesWidth }

    /// Whether a card this wide keeps its number beside the lock badge.
    func showsNumber(cardWidth: CGFloat) -> Bool { cardWidth - 2 * padding >= topRowWidth }

    /// The narrowest card whose text and badge stay inside the padding once the hex and the number have given way:
    /// the lock badge alone (the name wraps).
    var leastCardWidth: CGFloat { 2 * padding + lockBadge }

    /// The narrowest card whose text needs no cut: the padding round the hex ("#efeeff", the widest line that never
    /// wraps; the name may take two lines) or the number and lock badge, whichever is wider.
    var minimumCardWidth: CGFloat {
        let hex = hexWidth
        return 2 * padding + max(hex, topRowWidth)
    }

    /// The cards fit a window when each is at least its minimum width in Iterate's column (sidebar or rail and
    /// inspector shown).
    static func fits(toneCount n: Int, window: CGSize) -> Bool {
        let row = ShellLayout.mainContentSize(window: window, inspector: true).width
        return cardWidth(toneCount: n, row: row) >= forToneCount(n).minimumCardWidth
    }
}

/// Iterate's bottom row: the colour map card takes 28% of the row, never narrower than the drawn 300 (screens 13,
/// 49) nor wider than 520; the Mood card takes the rest.
enum IterateBottomLayout {
    static let mapShare: CGFloat = 0.28
    static let mapMaxWidth: CGFloat = 520

    /// The Mood card's narrowest: four dials at the drawn 88, `dialMinGap` apart, inside its padding (D20).
    static var moodMinimum: CGFloat {
        typealias I = KMetrics.Iterate
        return MoodDialLayout.count * MoodDialLayout.minimum + (MoodDialLayout.count - 1) * I.dialMinGap
            + 2 * I.dialsPaddingX + 2 * I.panelPadding
    }

    /// The drawn 300, a share of a wide row up to 520; where the row is too narrow for that and Mood's four dials
    /// 16 apart (the minimum window: 256), the map gives way, as the photo does on screen 49. The map inside fits
    /// whatever square it is given.
    static func mapCardWidth(row: CGFloat) -> CGFloat {
        let wanted = min(max(KMetrics.Iterate.mapWidth, (row * mapShare).rounded(.down)), mapMaxWidth)
        return max(0, min(wanted, row - KMetrics.Iterate.bottomGap - moodMinimum))
    }
}

/// Audit 2, I26: Iterate's bottom row, the colour map card at `IterateBottomLayout.mapCardWidth` of the row's
/// width and Mood in the rest, both the row's height, laid out from the proposed size.
struct IterateBottomRow: Layout {
    var spacing: CGFloat

    static func widths(row: CGFloat, spacing: CGFloat) -> (map: CGFloat, mood: CGFloat) {
        let row = max(0, row.isFinite ? row : 0)
        let map = IterateBottomLayout.mapCardWidth(row: row)
        return (map, max(0, row - map - spacing))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = proposal.width ?? (KMetrics.Iterate.mapWidth + spacing + IterateBottomLayout.moodMinimum)
        let w = Self.widths(row: width, spacing: spacing)
        let height = proposal.height ?? max(
            subviews[0].sizeThatFits(ProposedViewSize(width: w.map, height: nil)).height,
            subviews[1].sizeThatFits(ProposedViewSize(width: w.mood, height: nil)).height)
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let w = Self.widths(row: bounds.width, spacing: spacing)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: w.map, height: bounds.height))
        subviews[1].place(at: CGPoint(x: bounds.minX + w.map + spacing, y: bounds.minY),
                          proposal: ProposedViewSize(width: w.mood, height: bounds.height))
    }
}

/// The Mood dials' size on Iterate: the largest that fits four across (at least `dialMinGap` apart) and, with its
/// label below, the height it is given; never below the drawn 88 (screen 49, the minimum window), no maximum. The
/// arc, track and handle grow with the dial; the value text is 0.09 of the dial, never below the drawn 11.4; the label
/// is a fixed 15 pt line 12 under the dial.
enum MoodDialLayout {
    static let count: CGFloat = 4
    static var minimum: CGFloat { KMetrics.Dial.screen }
    /// The value text's size over the dial's diameter (never below the drawn 11.4).
    static let valueShare: CGFloat = 0.09

    /// The name under each dial: 15 pt regular, in the label colour.
    static var labelStyle: TextStyle { KType.bodyLarge }
    static var labelGap: CGFloat { KMetrics.Iterate.dialLabelGap }

    /// Size over the drawn 88: the arc, track and handle.
    static func scale(_ size: CGFloat) -> CGFloat { size / minimum }
    /// The value text over its drawn size: 0.09 of the diameter, never below the drawn size.
    static func textScale(_ size: CGFloat) -> CGFloat {
        let drawn = KDial.valueStyle(minimum).size
        return max(1, valueShare * size / drawn)
    }
    static func valueStyle(_ size: CGFloat) -> TextStyle { KDial.valueStyle(minimum).scaled(textScale(size)) }

    /// A dial with its label: the dial, the fixed gap and one label line.
    static func height(of size: CGFloat) -> CGFloat { size + labelGap + labelStyle.lineHeightPoints }

    static func size(width: CGFloat, height: CGFloat) -> CGFloat {
        let across = (width - (count - 1) * KMetrics.Iterate.dialMinGap) / count
        let tall = height - labelGap - labelStyle.lineHeightPoints
        // Visar's decision (commit 8cfc8a8, big dials): no maximum; Audit 4's A18 cap is undone.
        return max(minimum, min(across, tall).rounded(.down))
    }
}

/// One Mood dial on Iterate: the measured value on its scale (PaletteSession.dialScale), turned by dragging round
/// it, the scroll wheel or the arrow keys; double-click resets the engine's offset. Each drag, scroll gesture or
/// key run is one change.
struct MoodDial: View {
    let session: PaletteSession
    let dial: DialState.Dial
    var size: CGFloat = KMetrics.Dial.screen

    @State private var lastPoint: CGPoint?
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) private var scheme

    private var spec: KDialSpec { KDialSpec.mood(dial) }
    private var span: Double {
        let s = PaletteSession.dialScale(dial)
        return s.upperBound - s.lowerBound
    }

    var body: some View {
        let text = spec.format.string(session.dialValue(dial))
        VStack(spacing: MoodDialLayout.labelGap) {
            KDialFace(geometry: KDialGeometry(size: size, fraction: session.dialFraction(dial)),
                      text: text, style: MoodDialLayout.valueStyle(size), scheme: scheme,
                      strokeScale: MoodDialLayout.scale(size), textScale: MoodDialLayout.textScale(size))
                .frame(width: size, height: size)
                // Audit 2, I58: the focus ring round the face when the dial has the keys.
                .overlay { if focused { FocusBorder(shape: Circle()).allowsHitTesting(false) } }
                .contentShape(Circle())
                .gesture(drag)
                .simultaneousGesture(TapGesture(count: 2).onEnded { session.dialReset(dial) })
                .kScrollWheel { input in
                    if input.steps != 0 { session.dialStep(dial, steps: input.steps) }
                    if input.ended { session.dialEnd(dial) }
                }
            Text(spec.name).textStyle(MoodDialLayout.labelStyle).foregroundStyle(KColor.textSecondary).fixedSize()
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.upArrow, .rightArrow, .downArrow, .leftArrow], phases: [.down, .repeat, .up]) { press in
            if press.phase == .up {
                session.dialEnd(dial)
            } else {
                session.dialStep(dial, steps: press.key == .upArrow || press.key == .rightArrow ? 1 : -1)
            }
            return .handled
        }
        // Audit 4, A31: Delete on the focused dial resets it, as a double-click does.
        .onKeyPress(keys: MoodDial.resetKeys, phases: .down) { _ in
            session.dialReset(dial)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.name)
        .accessibilityValue(text)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: session.dialStep(dial, steps: 1)
            case .decrement: session.dialStep(dial, steps: -1)
            @unknown default: return
            }
            session.dialEnd(dial)
        }
        .accessibilityAction(named: "Reset") { session.dialReset(dial) }
    }

    /// Delete (backspace) and forward delete.
    static let resetKeys: Set<KeyEquivalent> = [.delete, .deleteForward]

    private var drag: some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .local)
            .onChanged { g in
                if let last = lastPoint {
                    let f = KDialGeometry.dragFraction(from: last, to: g.location, centre: CGPoint(x: size / 2, y: size / 2))
                    session.dialMove(dial, by: f * span)
                } else {
                    session.dialBegin(dial)
                }
                lastPoint = g.location
            }
            .onEnded { _ in
                session.dialEnd(dial)
                lastPoint = nil
            }
    }
}

/// The Mood card's shuffle buttons (screen 13): Shuffle unlocked, Shuffle one, Previous shuffle. `one: false` is
/// screen 49's row, without Shuffle one, drawn where the card is too narrow for it.
struct ShuffleRow: View {
    typealias M = KMetrics.Iterate
    @Bindable var session: PaletteSession
    let one: Bool

    var body: some View {
            HStack(spacing: M.shuffleGap) {
                Button { session.shuffleUnlocked() } label: {
                    Icon(.arrowsShuffle, size: KMetrics.Button.iconSize)
                    Text("Shuffle unlocked")
                    ButtonShortcut(text: "Space")
                }
                .buttonStyle(KButtonStyle(kind: .glow, size: .large))
                .fixedSize()
                if one {
                    Button { session.shuffleSelected() } label: {
                        Text("Shuffle one")
                        ButtonShortcut(text: "⇧Space")
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .largeCompact))
                    .fixedSize()
                    .disabled(session.selection.isEmpty)
                }
                Spacer(minLength: M.shuffleGap)
                Button { Task { await session.previousShuffle() } } label: {
                    Icon(.arrowBackUp, size: M.previousIcon).foregroundStyle(KColor.textPrimary)
                        .frame(width: M.previousSize, height: M.previousSize)
                        .background { KGradient.ghostFill.clipShape(Circle().inset(by: 1)) }
                        .kGradientStroke(Circle(), .card)
                }
                .buttonStyle(.plain)
                .disabled(!session.canPreviousShuffle)
                .accessibilityLabel("Previous shuffle")
            }
            .focusEffectDisabled()
    }
}
