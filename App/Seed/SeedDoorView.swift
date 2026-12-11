import KoppsaColor
import KoppsaEngine
import SwiftUI

/// The Seed colour door (screen 11): the seed field with its swatch, hex and L, C, H; Pick from screen (I); and
/// the generator's four proposals, each with its strip, the seed's lock, the contrast line and Open.
struct SeedDoorView: View {
    typealias M = KMetrics.Seed
    @Bindable var session: PaletteSession
    let model: SeedDoorModel

    @Environment(AppServices.self) private var services
    @State private var opening = false
    @FocusState private var focused: Bool
    @FocusState private var fieldFocused: Bool

    /// C57: the strip's height: 150 as drawn (528 wide on screen 11), taller as the cards widen, keeping that
    /// shape, but never so tall that the two rows of cards no longer fit under the field, and at most twice the
    /// drawn height.
    static func stripHeight(page: CGSize, top: CGFloat, label: CGFloat) -> CGFloat {
        guard page.width > 0, page.height > 0 else { return M.stripHeight }
        let card = (page.width - M.gridGap) / 2
        let shaped = (card - 2 * M.cardPadding) * M.stripHeight / M.stripDrawnWidth
        let chrome = 2 * M.cardPadding + M.cardGap + label
        let room = (page.height - top - M.gap - M.gridGap) / 2 - chrome
        return max(M.stripHeight, min(shaped, room, M.stripMaxHeight)).rounded(.down)
    }

    var body: some View {
        // Audit 2, I33: the strips' height (C57) is worked out from the page's proposed size in the layout pass
        // (SeedPageLayout), so the first frame is final; the strips take the height their cards are given.
        SeedPageLayout {
            // The title and the field.
            VStack(alignment: .leading, spacing: M.gap) {
                VStack(alignment: .leading, spacing: M.titleGap) {
                    Text("Seed colour").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text("The seed stays locked. Four ways to build around it.")
                        .textStyle(KType.body).foregroundStyle(KColor.textSecondary)
                }
                HStack(alignment: .top, spacing: M.rowGap) {
                    VStack(alignment: .leading, spacing: M.titleGap) {
                        field
                        // C48: the error (danger text, as the curator's field errors) or the clamped note.
                        if let error = model.error {
                            Text(error).textStyle(KType.caption).foregroundStyle(KColor.dangerText)
                                .accessibilityAddTraits(.updatesFrequently)
                        } else if let note = model.note {
                            Text(note).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                        }
                    }
                    Button { CommandRouter.pickFromScreen(session) } label: {
                        Icon(.colorPicker, size: M.pickIcon)
                        Text("Pick from screen")
                        ButtonShortcut(text: "I")
                    }
                    .buttonStyle(KButtonStyle(kind: .ghost, size: .tall))
                    .focusEffectDisabled()
                    .accessibilityHint(KShortcutHint.text("I"))
                }
            }
            ForEach(Array(model.cards.enumerated()), id: \.element.id) { i, c in card(card: c, index: i) }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { key($0) }
        .onAppear {
            focused = true
            model.consumePending(in: session)
        }
        .onChange(of: session.pendingSeedColor) { model.consumePending(in: session) }
    }

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: M.fieldRadius, style: .continuous)
        let swatch = RoundedRectangle(cornerRadius: M.swatchRadius, style: .continuous)
        return HStack(spacing: M.fieldGap) {
            swatch.fill(KTrackGradient.colour(model.seed))
                .overlay(swatch.strokeBorder(KColor.seedFieldRing, lineWidth: KMetrics.Stroke.hairline))
                .frame(width: M.swatch, height: M.swatch)
                .accessibilityHidden(true)
            TextField("", text: Binding(get: { model.text }, set: { model.setText($0) }))
                .textFieldStyle(.plain)
                .textStyle(KType.mono17)
                .foregroundStyle(KColor.textPrimary)
                .focused($fieldFocused)
                .onSubmit { model.commit(); fieldFocused = false; focused = true }
                // Audit 2, I61: Esc leaves the field for the page, as Return does (Library's field layer).
                .escapeLayer(.field, active: fieldFocused) { fieldFocused = false; focused = true; return true }
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Seed colour")
                .accessibilityValue("\(model.hexText), \(model.lchText)")
            Text(model.lchText).textStyle(KType.mono13).foregroundStyle(KColor.textSecondary)
                .lineLimit(1)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, M.fieldPaddingX)
        .frame(height: M.fieldHeight)
        .background {
            LinearGradient(colors: [KColor.topicFieldTop, KColor.topicFieldBottom], startPoint: .top, endPoint: .bottom)
                .clipShape(shape.inset(by: 1))
        }
        // C55: the card's calm stroke. No system focus ring, keyboard-only outline: a text field wears none, its
        // caret says it has the keys.
        .kGradientStroke(shape, .card)
        .animation(KInteraction.animation, value: fieldFocused)
    }

    /// Audit 2, I62 (decided): the arrows choose a proposal and Return opens it, as on Topic (two columns here).
    static let columns = 2

    private func key(_ press: KeyPress) -> KeyPress.Result {
        guard !fieldFocused, press.modifiers.isEmpty else { return .ignored }
        switch press.key {
        case .leftArrow: model.move(by: -1)
        case .rightArrow: model.move(by: 1)
        case .upArrow: model.move(by: -Self.columns)
        case .downArrow: model.move(by: Self.columns)
        case .return:
            guard let kind = model.selectedKind else { return .ignored }
            open(kind)
        default: return .ignored
        }
        return .handled
    }

    private func card(card: SeedCard, index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
        let selected = model.selected == index
        return VStack(spacing: M.cardGap) {
            KSwatchStrip(colours: card.tones.map { KTrackGradient.colour($0.colour) }, radius: M.stripRadius) { i in
                if card.tones[i].locked {
                    lockBadge.padding(M.lockInset).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(minHeight: M.stripHeight, maxHeight: .infinity)
            .accessibilityElement()
            .accessibilityLabel("\(card.tones.count) tones, the seed locked")
            // Audit 4, A35: the colours, as Harmony's strip says them.
            .accessibilityValue(card.tones.map { HarmonyResultSwatches.hex($0.colour) }.joined(separator: ", "))
            HStack {
                VStack(alignment: .leading, spacing: M.labelGap) {
                    Text(card.title).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary).lineLimit(1)
                    Text(card.contrast).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary).lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: KMetrics.Space.x8)
                // Open (in Iterate), then Make a wallpaper (doc 10 2); one above the other on a narrow card.
                // Audit 4 (1320 x 760): the buttons take their row first, so they stack only when they alone do not
                // fit; stacked, the two rows of cards outgrew the 760 window's panel.
                ViewThatFits(in: .horizontal) {
                    // Audit 3, D32 (screen 11): paired buttons 8 apart, as on Image and Harmony.
                    HStack(spacing: KMetrics.Button.gap) { cardButtons(card) }
                    VStack(alignment: .trailing, spacing: KMetrics.Button.gap) { cardButtons(card) }
                }
                .layoutPriority(1)
            }
            .padding(.horizontal, M.labelPaddingX)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(M.cardPadding)
        .kCard(radius: M.cardRadius)
        // I62: the chosen card's outline, as Topic's (drawn inside the card, so nothing moves).
        .overlay { if selected { shape.strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline) } }
        .contentShape(shape)
        // A click on the card (not its buttons) chooses it.
        .onTapGesture { model.selected = index; focused = true }
        // Audit 4, A36: the card is one container that chooses itself; its selected state stays on it.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(card.title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.selected = index; focused = true }
    }

    private var lockBadge: some View {
        Icon(.lock, size: M.lockIcon).foregroundStyle(KColor.seedLockIcon)
            .frame(width: M.lockBadge, height: M.lockBadge)
            .background(Circle().fill(KColor.seedLockFill))
            .overlay(Circle().strokeBorder(KColor.seedLockBorder, lineWidth: KMetrics.Stroke.hairline))
            .accessibilityLabel("Seed, locked")
    }


    @ViewBuilder private func cardButtons(_ card: SeedCard) -> some View {
        Button("Open") { open(card.kind) }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .chipCompact))
            .fixedSize()
            .focusEffectDisabled()
            .accessibilityLabel("Open \(card.title)")
        MakeWallpaperButton(paletteName: card.title, size: .chipCompact) { makeWallpaper(card.kind) }
    }

    /// Saves the proposal (once) and opens a new wallpaper from it in Wallpapers; the door keeps its seed.
    private func makeWallpaper(_ kind: SeedProposalKind) {
        guard !opening else { return }
        guard let factory = services.factory else {
            DoorFailure.report(DoorFailure.makeWallpaper, in: session)
            return
        }
        opening = true
        Task {
            defer { opening = false }
            do {
                try await model.makeWallpaper(kind, factory: factory, session: session)
                services.storeChanged()
            } catch {
                AppServices.log.error("Cannot make a wallpaper: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.makeWallpaper, in: session)
            }
        }
    }

    private func open(_ kind: SeedProposalKind) {
        guard !opening else { return }
        guard let factory = services.factory else {
            AppServices.log.error("Cannot open the seed palette: store or library unavailable")
            DoorFailure.report(DoorFailure.open, in: session)
            return
        }
        opening = true
        Task {
            defer { opening = false }
            do {
                try await model.open(kind, factory: factory, session: session)
                services.storeChanged()
            } catch {
                AppServices.log.error("Cannot open the seed palette: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.open, in: session)
            }
        }
    }
}

/// Audit 2, I33: Seed's page: the title and field rows, then the cards two across, `gridGap` apart. Each card's strip
/// is `SeedDoorView.stripHeight` for the height the page is given (150 when none is), worked out here from the
/// rows' own least heights, and the page fills the height it is given.
struct SeedPageLayout: Layout {
    typealias M = KMetrics.Seed

    struct Parts: Equatable {
        var top: CGFloat
        var cardWidth: CGFloat
        var cardHeight: CGFloat
        var rows: Int
        var content: CGFloat
    }

    static func parts(width: CGFloat, height: CGFloat?, subviews: Subviews) -> Parts {
        let top = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0
        let cards = subviews.dropFirst()
        let cardWidth = max(0, (width - M.gridGap) / 2)
        // A card's least height has its strip at the drawn 150; the rest is its label row and padding.
        let least = cards.map { $0.sizeThatFits(ProposedViewSize(width: cardWidth, height: nil)).height }.max() ?? 0
        let label = max(0, least - M.stripHeight - 2 * M.cardPadding - M.cardGap)
        let page = CGSize(width: width, height: height.flatMap { $0.isFinite ? $0 : nil } ?? 0)
        let strip = SeedDoorView.stripHeight(page: page, top: top, label: label)
        let rows = (cards.count + 1) / 2
        let cardHeight = least - M.stripHeight + strip
        let content = top + (rows > 0 ? M.gap + CGFloat(rows) * cardHeight + CGFloat(rows - 1) * M.gridGap : 0)
        return Parts(top: top, cardWidth: cardWidth, cardHeight: cardHeight, rows: rows, content: content)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 2 * M.stripDrawnWidth + M.gridGap
        let p = Self.parts(width: width, height: proposal.height, subviews: subviews)
        let offered = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 0
        return CGSize(width: width, height: max(p.content, offered))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = Self.parts(width: bounds.width, height: bounds.height, subviews: subviews)
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: p.top))
        for (i, card) in subviews.dropFirst().enumerated() {
            let x = bounds.minX + CGFloat(i % 2) * (p.cardWidth + M.gridGap)
            let y = bounds.minY + p.top + M.gap + CGFloat(i / 2) * (p.cardHeight + M.gridGap)
            card.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: p.cardWidth, height: p.cardHeight))
        }
    }
}
