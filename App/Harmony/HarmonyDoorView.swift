import KoppsaColor
import KoppsaEngine
import SwiftUI

/// The Harmony door (screen 12b's layout and wheel; screens 12 and 39 to 43 for behaviour): the wheel with the base
/// hue and structure handles, and the controls card: the structure picker with each structure's description,
/// stretch, base chroma, the mood words, the result swatches and Open in Iterate. ← and → turn the base hue.
struct HarmonyDoorView: View {
    typealias M = KMetrics.Harmony
    @Bindable var session: PaletteSession
    let model: HarmonyDoorModel

    @Environment(AppServices.self) private var services
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.kWindowSize) private var windowSize
    @State private var opening = false
    @FocusState private var focused: Bool

    var body: some View {
        // The header at the top; the row centred in the height left under it (HarmonyPageLayout).
        HarmonyPageLayout {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text("Harmony").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Turn the wheel to move every handle together. Drag one handle to stretch the structure.")
                    .textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            .reportsHarmonyFrame(.header)
            // The row lays the wheel out from the room it is offered (HarmonyRowLayout), and the wheel draws
            // itself at that size: the ring, ticks, labels, handles and type are drawn sharp, never scaled up.
            // No inner scroll (Group 9): past what fits, the whole page scrolls as one (MainArea).
            HarmonyRowLayout {
                GeometryReader { geo in
                    KHarmonyWheel(model: Binding(get: { model.wheel }, set: { model.setWheel($0) }),
                                  handleColours: model.handleColours,
                                  geometry: .door(fitting: min(geo.size.width, geo.size.height)),
                                  structureName: HarmonyDoorModel.label)
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .reportsHarmonyFrame(.wheel)
                card.reportsHarmonyFrame(.controls)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(keys: [.leftArrow, .rightArrow], phases: [.down, .repeat]) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            model.turn(by: press.key == .rightArrow ? KHarmonyWheelModel.hueStep : -KHarmonyWheelModel.hueStep)
            return .handled
        }
        // Audit 2, I62: Open in Iterate is the page's default action: Return opens, as on Image.
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.isEmpty else { return .ignored }
            open()
            return .handled
        }
        .onAppear { focused = true }
    }

    /// Screen 12b's controls card: padding 28, radius 20, its content 20 apart.
    private var cardMetrics: HarmonyCardMetrics { .forWindow(height: windowSize?.height) }

    private var card: some View {
        let card = cardMetrics
        let shape = RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
        return controls
            .padding(card.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { HarmonyCardFill().clipShape(shape.inset(by: KMetrics.Stroke.hairline)) }
            .overlay {
                GeometryReader { geo in
                    shape.strokeBorder(KGradient.harmonyCardStroke.linear(in: geo.size), lineWidth: KMetrics.Stroke.hairline)
                }
                .allowsHitTesting(false)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Harmony controls")
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: cardMetrics.gap) {
            VStack(alignment: .leading, spacing: M.labelGap) {
                Text("Structure").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                // Stretched to the card's width, each segment its label's width plus an equal share.
                // Audit 2, I36 (decided): each structure's sentence is its segment's hover text and VoiceOver hint,
                // so the card keeps screen 12b's height whichever structure is chosen.
                KSegmented("Structure", selection: Binding(get: { model.structure }, set: { model.setStructure($0) }),
                           options: HarmonyDoorModel.structures.map { ($0, HarmonyDoorModel.label($0)) }, fills: true,
                           help: { HarmonyDoorModel.description($0) })
            }
            stretch
            KRuler(HarmonyDoorModel.baseChromaSpec,
                   value: Binding(get: { model.baseChroma }, set: { model.setBaseChroma($0) }),
                   bar: KTrackGradient.oklab(from: model.chromaBar.from, to: model.chromaBar.to))
            if !model.moods.isEmpty { moods }
            VStack(alignment: .leading, spacing: M.labelGap) {
                Text(model.resultLabel).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                HarmonyResultSwatches(tones: model.strip, height: cardMetrics.resultHeight)
            }
            // Open in Iterate, then Make a wallpaper (doc 10 2); one above the other when the card is too narrow.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: KMetrics.Space.x8) {
                    Spacer(minLength: 0)
                    openButton
                    wallpaperButton
                }
                VStack(alignment: .trailing, spacing: KMetrics.Space.x8) {
                    openButton
                    wallpaperButton
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }

    @ViewBuilder private var stretch: some View {
        if let spec = model.stretchSpec {
            KRuler(spec, value: Binding(get: { model.stretchValue }, set: { model.setStretchValue($0) }))
                .id(model.structure)
        } else {
            // Complementary and square (40, 42): the stretch is fixed, drawn at 40%.
            VStack(spacing: KMetrics.Ruler.headerGap) {
                HStack {
                    Text("Stretch").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    Spacer(minLength: KMetrics.Space.x8)
                    Text(model.stretchText).textStyle(KType.mono13).foregroundStyle(KColor.textPrimary)
                }
                // Audit 2, I36: the header holds the stepper's height, as the ruler's does, so the card is 12b's
                // 574 for every structure.
                .frame(minHeight: KMetrics.Stepper.small)
                KRulerFace(fraction: KDialSpec.stretch.model(model.stretch).fraction, bar: nil, scheme: colorScheme)
                    .padding(KMetrics.Stroke.hairline)
                    .frame(height: KMetrics.Ruler.height)
                    .kWell(radius: KMetrics.Ruler.radius)
            }
            .opacity(M.fixedOpacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Stretch, fixed")
        }
    }

    private var moods: some View {
        VStack(alignment: .leading, spacing: M.labelGap) {
            Text("Mood sets lightness and chroma").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            KFlowLayout(spacing: M.moodGap, leading: true) {
                ForEach(model.moods) { mood in
                    let selected = model.mood?.id == mood.id
                    Button(mood.id) { model.setMood(mood) }
                        .buttonStyle(KButtonStyle(kind: selected ? .primary : .ghost, size: .chipCompact))
                        .focusEffectDisabled()
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private var openButton: some View {
        Button(action: open) {
            Text("Open in Iterate")
            Icon(.arrowRight, size: KMetrics.Button.iconSize)
        }
        .buttonStyle(KButtonStyle(kind: .primary, size: .large))
        .fixedSize()
        .focusEffectDisabled()
        .accessibilityHint(KShortcutHint.text("Return"))
    }

    private var wallpaperButton: some View {
        MakeWallpaperButton(paletteName: model.paletteName, action: makeWallpaper)
    }

    /// Saves the palette (once for these settings) and opens a new wallpaper from it in Wallpapers.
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

    private func open() {
        guard !opening else { return }
        guard let factory = services.factory else {
            AppServices.log.error("Cannot open the harmony palette: store or library unavailable")
            DoorFailure.report(DoorFailure.open, in: session)
            return
        }
        opening = true
        Task {
            defer { opening = false }
            do {
                try await model.open(factory: factory, session: session)
                services.storeChanged()
            } catch {
                AppServices.log.error("Cannot open the harmony palette: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.open, in: session)
            }
        }
    }
}

/// The Harmony row (screen 12b): the wheel, then the controls card, on one vertical centre line, the pair centred
/// across the row. Sized from the room the row is offered only, never from its own measured size:
/// - the card is 536 and the gap from the wheel's circle 80 from the design's 1440 window up; toward the minimum
///   window both shrink in step, to 440 and 48 (never under what the card's content needs);
/// - the wheel takes the rest across and the height offered, up to twice its drawn D 500; its slot holds its whole
///   drawing (handles, halos, degree labels), and the label outside its circle on the card's side sits in the gap;
/// - with no height offered (measuring what fits, or the page scrolling as one) the wheel is D 500 at most.
struct HarmonyRowLayout: Layout {
    typealias M = KMetrics.Harmony
    typealias W = KMetrics.HarmonyWheel
    typealias G = KHarmonyWheel.Geometry

    struct Parts: Equatable {
        /// The wheel's square slot and its diameter D.
        var side: CGFloat
        var diameter: CGFloat
        /// From the wheel's circle to the card, and the card's width.
        var gap: CGFloat
        var card: CGFloat
        var width: CGFloat
        /// The pair's left edge and the card's, in the row.
        var wheelX: CGFloat
        var cardX: CGFloat
    }

    /// The main panel's content width at the minimum window (with the icon rail) and at the design's 1440 x 900.
    static var narrowWidth: CGFloat { ShellLayout.mainContentSize(window: CGSize(width: 1200, height: 760)).width }
    static var designWidth: CGFloat { ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900)).width }

    /// 0 at the minimum window's content width, 1 at the design's and above.
    static func step(width: CGFloat) -> CGFloat {
        min(1, max(0, (width - narrowWidth) / max(1, designWidth - narrowWidth)))
    }

    static func parts(proposal: ProposedViewSize, cardLeast: CGFloat) -> Parts {
        let design = G.doorDesign
        let width = proposal.width ?? (design.size / 2 + W.designDiameter / 2 + M.wheelGap + max(cardLeast, M.cardWidth))
        let offered = proposal.height.flatMap { $0.isFinite ? $0 : nil }
        let t = step(width: width)
        let gap = M.wheelGapMin + (M.wheelGap - M.wheelGapMin) * t
        let card = max(cardLeast, M.cardMinWidth + (M.cardWidth - M.cardMinWidth) * t)
        // The tallest slot: the height offered, or the design's when none is; never past twice the design.
        let maxD = offered == nil ? W.designDiameter : 2 * W.designDiameter
        var d = min(maxD, G.door(fitting: offered ?? design.size).diameter)
        // Across: half the slot (the labels on the left), half D, the gap and the card.
        func across(_ d: CGFloat) -> CGFloat { G.door(diameter: d).size / 2 + d / 2 + gap + card }
        if across(d) > width {
            d = max(0, (width - gap - card - G.labelWidth) / (1 - (W.labelRadius / W.designDiameter - 0.5)))
            d = min(d, maxD)
            while d > 0, across(d) > width + 0.001 { d -= 0.5 }
        }
        d = d.rounded(.down)
        let side = G.door(diameter: d).size
        let used = across(d)
        let wheelX = max(0, (width - used) / 2)
        return Parts(side: side, diameter: d, gap: gap, card: card, width: width, wheelX: wheelX,
                     cardX: wheelX + side / 2 + d / 2 + gap)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let least = subviews[1].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
        let p = Self.parts(proposal: proposal, cardLeast: least)
        let cardHeight = subviews[1].sizeThatFits(ProposedViewSize(width: p.card, height: nil)).height
        return CGSize(width: p.width, height: max(p.side, cardHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let least = subviews[1].sizeThatFits(ProposedViewSize(width: 0, height: nil)).width
        let p = Self.parts(proposal: proposal, cardLeast: least)
        // The shorter part is centred against the taller one: both share the row's vertical centre.
        subviews[0].place(at: CGPoint(x: bounds.minX + p.wheelX, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: p.side, height: p.side))
        subviews[1].place(at: CGPoint(x: bounds.minX + p.cardX, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: p.card, height: nil))
    }
}

/// The controls card's spacing: screen 12b's from a 900 pt window up, compact below it.
struct HarmonyCardMetrics: Equatable, Sendable {
    typealias M = KMetrics.Harmony
    var padding: CGFloat
    var gap: CGFloat
    var resultHeight: CGFloat

    static let regular = HarmonyCardMetrics(padding: M.cardPadding, gap: M.cardGap, resultHeight: M.resultHeight)
    static let compact = HarmonyCardMetrics(padding: M.compactCardPadding, gap: M.compactCardGap,
                                            resultHeight: M.compactResultHeight)

    /// Compact below a 900 pt window; the design's when the window's height is not known.
    static func forWindow(height: CGFloat?) -> HarmonyCardMetrics {
        guard let height else { return .regular }
        return height < M.compactBelowHeight ? .compact : .regular
    }
}

/// The controls card's fill: harmony.card.top to harmony.card.bottom over its first 220 (screen 12b).
struct HarmonyCardFill: View {
    var body: some View {
        GeometryReader { geo in
            LinearGradient(stops: [.init(color: KColor.harmonyCardTop, location: 0),
                                   .init(color: KColor.harmonyCardBottom,
                                         location: min(1, KMetrics.Harmony.cardFillDepth / max(geo.size.height, 1)))],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The result (screen 12b): flat swatches 92 high, 2 apart, the strip's ends rounded 12, each with its hex in
/// mono 11 at the bottom left, in the tone card rule's ink (the palette's tone with the highest contrast on it).
struct HarmonyResultSwatches: View {
    typealias M = KMetrics.Harmony
    let tones: [OKLCH]
    var height: CGFloat = KMetrics.Harmony.resultHeight

    var body: some View {
        KSwatchStrip(colours: tones.map(KTrackGradient.colour), radius: M.stripRadius) { i in
            Text(Self.hex(tones[i]))
                .textStyle(KType.monoKey)
                .foregroundStyle(KTrackGradient.colour(Self.ink(i, tones)))
                .lineLimit(1)
                .padding(.leading, M.resultHexInset)
                .padding(.bottom, M.resultHexBottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("\(tones.count) tones")
        .accessibilityValue(tones.map(Self.hex).joined(separator: ", "))
    }

    static func hex(_ c: OKLCH) -> String { c.mapped(to: .sRGB).hex.lowercased() }

    /// The tone card rule (MissingSuggestionModel.ink): the strip's tone with the highest contrast on tone `i`.
    static func ink(_ i: Int, _ tones: [OKLCH]) -> OKLCH { MissingSuggestionModel.ink(for: tones[i], among: tones) }
}

/// The Harmony page: the header at the top, then the row centred in the height left under the header and its gap,
/// with equal space above and below. Offered no height (measuring what fits, or the page scrolling as one), or less
/// than the row needs, it is the header, the gap and the row, top to bottom: nothing centres or clips, and the
/// page scrolls as one past what fits (MainArea).
struct HarmonyPageLayout: Layout {
    typealias M = KMetrics.Harmony

    /// Where the row starts, under a header `header` high, for a row `row` high in a page `height` high.
    static func rowY(height: CGFloat?, header: CGFloat, row: CGFloat) -> CGFloat {
        let top = header + M.gap
        guard let height, height.isFinite else { return top }
        return top + max(0, (height - top - row) / 2)
    }

    private func parts(_ proposal: ProposedViewSize, _ subviews: Subviews) -> (header: CGSize, row: CGSize) {
        let header = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let left = proposal.height.flatMap { $0.isFinite ? max(0, $0 - header.height - M.gap) : nil }
        let row = subviews[1].sizeThatFits(ProposedViewSize(width: proposal.width, height: left))
        return (header, row)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let p = parts(proposal, subviews)
        let least = p.header.height + M.gap + p.row.height
        let height = proposal.height.flatMap { $0.isFinite ? max($0, least) : nil } ?? least
        return CGSize(width: proposal.width ?? max(p.header.width, p.row.width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let p = parts(ProposedViewSize(width: bounds.width, height: proposal.height == nil ? nil : bounds.height), subviews)
        subviews[0].place(at: bounds.origin, anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: p.header.height))
        let y = Self.rowY(height: proposal.height == nil ? nil : bounds.height, header: p.header.height, row: p.row.height)
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + y), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: p.row.height))
    }
}

/// The Harmony page's parts, for measuring their frames offscreen.
enum HarmonyPart: Sendable { case header, wheel, controls }

extension EnvironmentValues {
    /// Set by a measurement only: told each part's frame in the window (points, top-down) when it changes.
    @Entry var harmonyFrames: (@MainActor (HarmonyPart, CGRect) -> Void)?
}

private struct HarmonyFrameReport: ViewModifier {
    let part: HarmonyPart
    @Environment(\.harmonyFrames) private var report

    func body(content: Content) -> some View {
        if let report {
            content.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { report(part, $0) }
        } else {
            content
        }
    }
}

extension View {
    fileprivate func reportsHarmonyFrame(_ part: HarmonyPart) -> some View { modifier(HarmonyFrameReport(part: part)) }
}
