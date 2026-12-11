import AppKit
import KoppsaColor
import SwiftUI
import UniformTypeIdentifiers

/// The Image door: the drop zone (screen 09), the unreadable file (34) and the result (10). Single keys work in
/// the door: I picks from the screen (screen 27, the system loupe), R re-samples, Return opens in Iterate.
struct ImageDoorView: View {
    typealias M = KMetrics.Image
    @Bindable var session: PaletteSession
    let model: ImageDoorModel

    @Environment(AppServices.self) private var services
    @State private var choosing = false
    /// The recent images' row, measured: wider thumbnails keep the drawn shape (C12).
    @State private var opening = false
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if model.result != nil {
                ImageResultView(session: session, model: model, pick: pick, open: openInIterate, makeWallpaper: makeWallpaper)
                    // Audit 2, I17: ⌘V replaces the photo on a result too, as a drop on it does (C43).
                    .background {
                        Button("Paste") { paste() }
                            .keyboardShortcut("v", modifiers: .command)
                            .opacity(0)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
            } else {
                door
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { key($0) }
        .onAppear {
            focused = true
            take()
        }
        .onChange(of: session.pendingImageURL) { take() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: ImageDrop.acceptedTypes) { result in
            if case .success(let url) = result { Task { await model.replace(with: url) } }
        }
    }

    private func take() {
        Task { await model.consumePending(in: session) }
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        // Audit 4, A25: the arrows move the selected dot on the photo (Shift: ten steps).
        if let id = model.selectedID, model.pins.contains(where: { $0.id == id }),
           press.modifiers.isSubset(of: [.shift]), let (dx, dy) = Self.nudge(press.key) {
            model.nudgeSample(id, dx: dx, dy: dy, large: press.modifiers.contains(.shift))
            return .handled
        }
        guard press.modifiers.isEmpty else { return .ignored }
        // Esc (cancel Pick spot) is the window's (EscapeRouter).
        if press.key == .return, model.canOpen { openInIterate(); return .handled }
        switch press.characters.lowercased() {
        case "r" where model.canResample:
            Task { await model.resample() }
            return .handled
        default: return .ignored
        }
    }

    nonisolated static func nudge(_ key: KeyEquivalent) -> (Int, Int)? {
        switch key {
        case .leftArrow: (-1, 0)
        case .rightArrow: (1, 0)
        case .upArrow: (0, -1)
        case .downArrow: (0, 1)
        default: nil
        }
    }

    // MARK: Empty and unreadable (09, 34)

    private var door: some View {
        let unreadable = model.unreadable
        return VStack(alignment: .leading, spacing: M.gap) {
            VStack(alignment: .leading, spacing: M.titleGap) {
                Text("Image").textStyle(KType.title1).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Koppsa reads the tones a trained eye would pick, including small accents.")
                    .textStyle(KType.body).foregroundStyle(KColor.textSecondary)
            }
            if let loading = model.loading { reading(loading) } else { zone(unreadable) }
            recent(showsTones: unreadable == nil)
        }
    }

    /// C14 (doc 06 4.4): the file's picture at once, read from its header, with a quiet progress while the tones
    /// are found; in the drop zone's frame, so nothing jumps when the result comes.
    private func reading(_ preview: ImageDropPreview) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.zoneRadius, style: .continuous)
        return VStack(spacing: M.zoneGap) {
            // Audit 2, I34: the picture's box is held from the start, so the picture arrives in it and nothing
            // moves; it fades in over the icon (KMotion; instant with Reduce Motion).
            ZStack {
                if let image = preview.thumbnail {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: M.imageRadius, style: .continuous))
                        .transition(KMotion.transition)
                } else {
                    Icon(.photo, size: M.icon).foregroundStyle(KColor.textPrimary)
                        .transition(KMotion.transition)
                }
            }
            .kAppearMotion(value: preview.thumbnail != nil)
            .frame(maxWidth: M.explanationWidth)
            .frame(height: M.readingPictureHeight)
            .accessibilityHidden(true)
            HStack(spacing: M.buttonGap) {
                ProgressView().controlSize(.small)
                Text(ImageDoorView.readingTitle).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
            }
            Text(preview.detail).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                .lineLimit(1)
        }
        .padding(M.zoneGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KColor.imageZone, in: shape)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(ImageDoorView.readingTitle), \(preview.detail)")
    }

    static let readingTitle = "Reading the tones"

    private func zone(_ unreadable: ImageUnreadable?) -> some View {
        let shape = RoundedRectangle(cornerRadius: M.zoneRadius, style: .continuous)
        return VStack(spacing: M.zoneGap) {
            Icon(unreadable == nil ? .photo : .alertTriangle, size: M.icon)
                .foregroundStyle(unreadable == nil ? KColor.textPrimary : KColor.statusWarn)
                .frame(width: M.iconRing, height: M.iconRing)
                .background(KColor.panelTop, in: Circle())
                .overlay(KGlowBorder(shape: Circle()))
                .accessibilityHidden(true)
            if let unreadable {
                Text(unreadable.title).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
                Text(unreadable.explanation).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: M.explanationWidth)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: M.pillGap) {
                    Icon(.photo, size: M.pillIcon)
                    Text(unreadable.filePill).textStyle(KType.mono12).lineLimit(1)
                }
                .foregroundStyle(KColor.textSecondary)
                .padding(.horizontal, M.pillPaddingX)
                .frame(height: M.pillHeight)
                .kWell(radius: M.pillRadius)
            } else {
                Text("Drop an image, paste one, or choose a file").textStyle(KType.title4)
                    .foregroundStyle(KColor.textPrimary)
                Text("PNG, JPEG, HEIC, TIFF, WebP, or the first page of a PDF. The image never leaves your Mac.")
                    .textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: M.buttonGap) {
                Button(unreadable == nil ? "Choose file" : "Choose another file") { choosing = true }
                    .buttonStyle(KButtonStyle(kind: .primary))
                Button { paste() } label: {
                    Text("Paste")
                    ButtonShortcut(modifiers: [.command], key: "V")
                }
                .buttonStyle(KButtonStyle(kind: .ghost))
                .keyboardShortcut("v", modifiers: .command)
                Button { pick() } label: {
                    Icon(.colorPicker, size: KMetrics.Button.iconSize)
                    Text("Pick from screen")
                    ButtonShortcut(text: "I")
                }
                .buttonStyle(KButtonStyle(kind: .ghost))
                .accessibilityHint(KShortcutHint.text("I"))
            }
            .focusEffectDisabled()
        }
        .padding(M.zoneGap)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                KColor.imageZone
                Canvas { context, size in
                    let r = M.dotRadius
                    var y = M.dotSpacing / 2
                    while y < size.height {
                        var x = M.dotSpacing / 2
                        while x < size.width {
                            context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)),
                                         with: .color(KColor.imageZoneDot))
                            x += M.dotSpacing
                        }
                        y += M.dotSpacing
                    }
                }
            }
            .clipShape(shape)
        }
        .overlay {
            shape.strokeBorder(KColor.imageZoneDash,
                               style: StrokeStyle(lineWidth: KMetrics.Drop.dashWidth,
                                                  dash: [KMetrics.Drop.dash, KMetrics.Drop.dash]))
                .allowsHitTesting(false)
        }
        // Audit 2, I69 (decided): no drop target of its own: the window's (ImageDropDelegate) takes the file and
        // shows the drop state over the door too, then hands the file here (consumePending).
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func recent(showsTones: Bool) -> some View {
        if !model.recents.isEmpty || showsTones {
            VStack(alignment: .leading, spacing: M.recentGap) {
                HStack {
                    if !model.recents.isEmpty {
                        Text("Recent images").textStyle(KType.caption).foregroundStyle(KColor.textHint)
                    }
                    Spacer(minLength: 0)
                    if showsTones {
                        HStack(spacing: M.optionsGap) {
                            option("Include small accents", isOn: Binding(get: { model.options.includeSmallAccents },
                                                                          set: { (on: Bool) in
                                Task { @MainActor in await model.setIncludeSmallAccents(on) }
                            }))
                            option("Ignore near white", isOn: Binding(get: { model.options.ignoreNearWhite },
                                                                      set: { (on: Bool) in
                                Task { @MainActor in await model.setIgnoreNearWhite(on) }
                            }))
                            HStack(spacing: M.optionGap) {
                                Text("Tones").textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
                                KSegmented("Tones", selection: Binding(get: { model.toneCount }, set: { (n: Int) in
                                    Task { @MainActor in await model.setToneCount(n) }
                                }), options: ImageDoorModel.toneRange.map { ($0, "\($0)") }, size: .tones)
                            }
                        }
                    }
                }
                if !model.recents.isEmpty {
                    HStack(alignment: .top, spacing: M.recentGap) {
                        ForEach(model.recents) { recent in
                            RecentImageButton(recent: recent, thumbnail: model.recentThumbnails[recent.bookmark]) {
                                Task { await model.openRecent(recent) }
                            }
                        }
                        ForEach(model.recents.count..<ImageDoorModel.recentCount, id: \.self) { _ in
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                        }
                    }
                }
            }
        }
    }

    private func option(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).textStyle(KType.callout).foregroundStyle(KColor.textSecondary)
        }
        .toggleStyle(KToggleStyle(gap: M.optionGap))
    }

    /// C12: a thumbnail's height for the row's width: 84 as drawn (270 by 84 on screen 09), taller as the row widens,
    /// keeping that shape, up to twice the drawn height.
    static func thumbHeight(rowWidth: CGFloat) -> CGFloat {
        let count = CGFloat(ImageDoorModel.recentCount)
        return thumbHeight(boxWidth: (rowWidth - (count - 1) * M.recentGap) / count)
    }

    /// Audit 2, I33: a recent's picture height from its own box width, in the layout pass (RecentThumbBox).
    static func thumbHeight(boxWidth width: CGFloat) -> CGFloat {
        guard width.isFinite else { return M.thumbHeight }
        let shaped = (width * M.thumbHeight / M.thumbDrawnWidth).rounded(.down)
        return min(max(shaped, M.thumbHeight), M.thumbMaxHeight)
    }

    // MARK: Actions

    private func paste() {
        // Audit 2, I66: a paste that failed is an error; an empty clipboard only says so.
        Task {
            await model.paste { text in
                session.toastCenter.push(.message(text), kind: text == ImageDoorModel.couldNotPaste ? .error : .info)
            }
        }
    }

    /// The system loupe (doc 08 section 6.3). On a result the picked colour replaces the selected tone with the
    /// image's closest cluster; with no image it goes to the Seed colour door.
    private func pick() {
        Task {
            guard let colour = await ImageDoorModel.sample() else { return }
            if model.result != nil {
                await model.pick(colour)
            } else {
                session.pendingSeedColor = colour
                session.destination = .seed
            }
        }
    }

    /// Saves the palette as shown (once per photo and tones) and opens a new wallpaper from it in Wallpapers.
    private func makeWallpaper() {
        guard !opening, model.canOpen else { return }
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

    private func openInIterate() {
        guard !opening, model.canOpen else { return }
        guard let factory = services.factory else {
            AppServices.log.error("Cannot open the image palette: store or library unavailable")
            DoorFailure.report(DoorFailure.open, in: session)
            return
        }
        opening = true
        Task {
            defer { opening = false }
            do {
                try await model.openInIterate(factory: factory, session: session)
                services.storeChanged()
            } catch {
                AppServices.log.error("Cannot open the image palette: \(String(describing: error), privacy: .public)")
                DoorFailure.report(DoorFailure.open, in: session)
            }
        }
    }
}

/// A recent image (screen 09): the picture filling an 84 px box (taller on wide windows, C12), radius 12, an inset ring, the name 8 below.
private struct RecentImageButton: View {
    typealias M = KMetrics.Image
    let recent: RecentImage
    /// Audit 2, I31: read by the model when the recents changed (at the largest box), drawn on the first frame.
    let thumbnail: NSImage?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: M.thumbNameGap) {
                let shape = RoundedRectangle(cornerRadius: M.thumbRadius, style: .continuous)
                RecentThumbBox { Color.clear }
                    .overlay {
                        if let thumbnail { Image(nsImage: thumbnail).resizable().aspectRatio(contentMode: .fill) }
                    }
                    .background(KColor.bgCard)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(KColor.imageThumbRing, lineWidth: KMetrics.Stroke.hairline))
                    .kRingHover(shape)
                Text(recent.name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(recent.name)
    }
}

/// Audit 2, I33: a recent's picture box, the full width it is given and the height that width calls for (C12),
/// decided in the layout pass so the first frame is final.
struct RecentThumbBox: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? KMetrics.Image.thumbDrawnWidth
        return CGSize(width: width, height: ImageDoorView.thumbHeight(boxWidth: width))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for s in subviews { s.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size)) }
    }
}

/// The result (screen 10): the name and size with the tone count, the image with its pins, the coverage bar, the
/// tone cards, Re-sample and Pick spot, and Open in Iterate.
private struct ImageResultView: View {
    let session: PaletteSession
    typealias M = KMetrics.Image
    let model: ImageDoorModel
    let pick: () -> Void
    let open: () -> Void
    let makeWallpaper: () -> Void

    var body: some View {
        if let result = model.result {
            let cards = model.cards
            // No scrolling: the photo takes the height the header, coverage, cards and buttons leave, fitted whole.
            VStack(alignment: .leading, spacing: M.resultGap) {
                header(result)
                ImagePinsView(model: model, image: result.thumbnail)
                    .frame(maxWidth: .infinity)
                    .layoutPriority(-1)
                if let none = model.noColours {
                    // Audit 1, S18: in place of the tone cards, the app's empty state.
                    noColours(none)
                } else {
                    coverage(cards)
                    // Audit 2, I46 (decided): with 7 or more tones, a row where a name and its coverage don't fit
                    // side by side puts every coverage under its name (as Iterate's card text does); names are
                    // never cut. Where they fit (the canvas sizes) the row is as drawn.
                    if ImageCardText.mayStack(toneCount: cards.count) {
                        ViewThatFits(in: .horizontal) {
                            cardRow(cards, text: .fitted)
                            cardRow(cards, text: .stacked).fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        cardRow(cards, text: .line)
                    }
                }
                actions
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    /// "No colours found" and why, as the Library's empty state draws it.
    private func cardRow(_ cards: [ImageToneCard], text: ImageCardText) -> some View {
        HStack(spacing: M.cardGap) {
            ForEach(cards) { card in
                ImageToneCardView(card: card, selected: card.id == model.selectedID, text: text,
                                  locked: model.isLocked(card.id),
                                  toggleLock: { Task { await model.toggleLock(card.id) } }) {
                    model.select(card.id)
                }
                // C42: the card's regions light on the photo.
                .onHover { model.hoverCard(card.id, $0) }
                // Audit 2, I60: the tone's menu, as Iterate's cards have one: what the inspector offers.
                .contextMenu { ImageToneMenu(session: session, model: model, id: card.id) }
                .transition(KMotion.transition)
            }
        }
        // Audit 2, I55: a tone added (Pick spot) or dropped comes and goes with KMotion, the others making room.
        .kAppearMotion(value: cards.map(\.id))
    }

    private func noColours(_ none: ImageDoorModel.NoColours) -> some View {
        typealias L = KMetrics.Library
        return VStack(spacing: L.emptyGap) {
            Icon(.palette, size: L.emptyIcon)
                .foregroundStyle(KColor.textSecondary)
                .frame(width: L.emptyRing, height: L.emptyRing)
                .background(KColor.panelTop, in: Circle())
                .overlay(KGlowBorder(shape: Circle()))
                .accessibilityHidden(true)
            Text(ImageDoorModel.noColoursTitle).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
            Text(none.reason).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: L.emptyTextWidth)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func header(_ result: ExtractionResult) -> some View {
        HStack(alignment: .center) {
            HStack(alignment: .firstTextBaseline, spacing: M.headerGap) {
                Text(result.file.name).textStyle(KType.title3).foregroundStyle(KColor.textPrimary).lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text(model.header).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
            }
            // C14: a new file is being read; this photo stays until its tones are found.
            if let loading = model.loading {
                ProgressView().controlSize(.small)
                    .help("\(ImageDoorView.readingTitle): \(loading.url.lastPathComponent)")
                    .accessibilityLabel("\(ImageDoorView.readingTitle), \(loading.url.lastPathComponent)")
            }
            Spacer(minLength: M.headerGap)
            // C43: back to the drop zone; edited tones can be had back with ⌘Z.
            Button { model.newImage() } label: {
                Icon(.photo, size: KMetrics.Button.iconSize)
                Text("New image")
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
            .focusEffectDisabled()
            .help("Back to the drop zone")
            HStack(spacing: M.stepGap) {
                Text("Tones").textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
                step(.minus, label: "Fewer tones", colour: KColor.textSecondary,
                     enabled: model.toneCount > ImageDoorModel.toneRange.lowerBound) {
                    Task { await model.setToneCount(model.toneCount - 1) }
                }
                Text("\(model.toneCount)").textStyle(KType.mono16).foregroundStyle(KColor.textPrimary)
                    .frame(width: M.stepValueWidth)
                    .accessibilityLabel("\(model.toneCount) tones")
                step(.plus, label: "More tones", colour: KColor.textPrimary,
                     enabled: model.toneCount < ImageDoorModel.toneRange.upperBound) {
                    Task { await model.setToneCount(model.toneCount + 1) }
                }
            }
        }
    }

    private func step(_ icon: TablerIcon, label: String, colour: Color, enabled: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Icon(icon, size: KMetrics.Button.iconOnlyGlyph).foregroundStyle(colour)
                .frame(width: M.stepButton, height: M.stepButton)
                .background(KGradient.ghostFill.clipShape(Circle().inset(by: 1)))
                .overlay(Circle().strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .focusEffectDisabled()
        .accessibilityLabel(label)
    }

    /// Segments in card order, as wide as their coverage, 2 apart, in an 8 px pill.
    private func coverage(_ cards: [ImageToneCard]) -> some View {
        GeometryReader { geo in
            let gaps = M.barGap * CGFloat(max(0, cards.count - 1))
            let total = max(cards.map(\.weight).reduce(0, +), 1e-9)
            HStack(spacing: M.barGap) {
                ForEach(cards) { card in
                    KTrackGradient.colour(card.colour)
                        .frame(width: max(0, (geo.size.width - gaps) * card.weight / total))
                }
            }
        }
        .frame(height: M.barHeight)
        .clipShape(Capsule(style: .continuous))
        // Audit 2, I55: the segments widen and narrow with the cards when a tone comes or goes.
        .kAppearMotion(value: cards.map(\.id))
        .accessibilityElement()
        .accessibilityLabel("Coverage: " + cards.map { "\($0.name) \($0.coverage)" }.joined(separator: ", "))
    }

    private var actions: some View {
        // Open in Iterate, then Make a wallpaper (doc 10 2); the two drop under the others when the row is narrow.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: M.buttonGap) {
                tools
                Spacer(minLength: 0)
                openButtons
            }
            VStack(alignment: .trailing, spacing: M.buttonGap) {
                HStack(spacing: M.buttonGap) {
                    tools
                    Spacer(minLength: 0)
                }
                HStack(spacing: M.buttonGap) { openButtons }
            }
        }
        .focusEffectDisabled()
    }

    @ViewBuilder private var tools: some View {
        Button { Task { await model.resample() } } label: {
            Icon(.refresh, size: KMetrics.Button.iconSize)
            Text("Re-sample")
            ButtonShortcut(text: "R")
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
        .fixedSize()
        // Audit 2, I17: off, with the reason, when it would do nothing.
        .disabled(!model.canResample)
        .help(model.resampleUnavailableReason ?? "New tones from the same image; locked tones stay")
        Button { model.picking ? model.cancelPick() : model.beginPick() } label: {
            Icon(.colorPicker, size: KMetrics.Button.iconSize)
            Text("Pick spot")
            ButtonShortcut(text: "I")
        }
        .buttonStyle(KButtonStyle(kind: .ghost, size: .compact))
        .fixedSize()
    }

    @ViewBuilder private var openButtons: some View {
        Button(action: open) {
            Text("Open in Iterate")
            Icon(.arrowRight, size: KMetrics.Button.iconSize)
        }
        .buttonStyle(KButtonStyle(kind: .primary, size: .large))
        .fixedSize()
        .accessibilityHint(KShortcutHint.text("Return"))
        .disabled(!model.canOpen)
        MakeWallpaperButton(paletteName: model.paletteName, action: makeWallpaper)
            .disabled(!model.canOpen)
    }
}

/// Where the photo and its dots sit: the whole photo fitted to the box (never cropped), each dot kept whole inside
/// it, and the selected dot's label kept inside it too.
enum ImageFit {
    /// The photo at the largest size that fits `box`, centred.
    static func rect(image: CGSize, in box: CGSize) -> CGRect {
        guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return .zero }
        let k = min(box.width / image.width, box.height / image.height)
        let size = CGSize(width: image.width * k, height: image.height * k)
        return CGRect(x: (box.width - size.width) / 2, y: (box.height - size.height) / 2, width: size.width,
                      height: size.height)
    }

    /// A dot's centre for a sample at `position` (0...1 of the photo), moved in so its whole ring shows.
    static func dot(_ position: CGPoint, diameter d: CGFloat, in rect: CGRect) -> CGPoint {
        let x = rect.minX + position.x * rect.width, y = rect.minY + position.y * rect.height
        let r = d / 2
        return CGPoint(x: min(max(x, rect.minX + r), max(rect.maxX - r, rect.minX + r)),
                       y: min(max(y, rect.minY + r), max(rect.maxY - r, rect.minY + r)))
    }

    /// The point in the photo under `point`, as 0...1 of its width and height.
    static func position(of point: CGPoint, in rect: CGRect) -> CGPoint {
        guard rect.width > 0, rect.height > 0 else { return .zero }
        return CGPoint(x: min(max((point.x - rect.minX) / rect.width, 0), 1),
                       y: min(max((point.y - rect.minY) / rect.height, 0), 1))
    }

    /// The label's top-left: `offset` right of the dot's centre, vertically centred on it; on the left when it
    /// would leave the photo on the right; always inside the photo.
    static func label(_ size: CGSize, dot: CGPoint, offset: CGFloat, in rect: CGRect) -> CGPoint {
        var x = dot.x + offset
        if x + size.width > rect.maxX { x = dot.x - offset - size.width }
        x = min(max(x, rect.minX), max(rect.maxX - size.width, rect.minX))
        let y = min(max(dot.y - size.height / 2, rect.minY), max(rect.maxY - size.height, rect.minY))
        return CGPoint(x: x, y: y)
    }
}

/// The whole photo, fitted and never cropped, with a dot per tone where it was sampled; the selected dot is larger
/// and carries the tone's name and hex. A click on a dot selects its tone; dragging it samples the photo under it
/// live (the tone card and inspector follow) and keeps the sample on release, locking the tone. A click away from
/// the dots clears the selection. In pick mode (Pick spot, I) the cursor is a crosshair, a readout shows the colour
/// under it and the nearest tone, and a click (on the photo or a dot) picks that spot; esc cancels.
private struct ImagePinsView: View {
    typealias M = KMetrics.Image
    let model: ImageDoorModel
    let image: CGImage

    /// The dot being dragged: its tone, where on the dot it was grabbed, whether it has moved yet, and whether
    /// the press was a pick (pick mode) rather than a drag.
    @State private var drag: (id: UUID, grab: CGSize, moved: Bool, picked: Bool)?
    @State private var crosshair = false
    /// The pointer over the photo, for the crosshair and the pick readout.
    @State private var hover: CGPoint?
    /// The photo's drawn size, for where the pointer is on it (C42).
    @State private var photoSize: CGSize = .zero

    var body: some View {
        Color.clear
            .aspectRatio(CGFloat(image.width) / CGFloat(max(image.height, 1)), contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let rect = CGRect(origin: .zero, size: geo.size)
                    ZStack(alignment: .topLeading) {
                        Image(decorative: model.displayImage ?? image, scale: 1)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: rect.width, height: rect.height)
                            .contentShape(Rectangle())
                            .onTapGesture(coordinateSpace: .local) { p in
                                // Pick mode picks there; otherwise a click away from the dots clears the selection,
                                // so Pick spot then adds a tone.
                                if model.picking { model.pick(at: ImageFit.position(of: p, in: rect)) } else { model.deselect() }
                            }
                        // C42: a hovered card's tone lit where it is in the photo: the rest dimmed. Audit 2, I82: the
                        // small map scaled smoothly (as the photo is), fading in and out with KMotion's value speed.
                        if let mask = model.hoveredRegionMask {
                            KColor.dialogScrim
                                .frame(width: rect.width, height: rect.height)
                                .mask(Image(decorative: mask, scale: 1).resizable().interpolation(ImageRegionMask.interpolation)
                                    .frame(width: rect.width, height: rect.height))
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                                .id(ObjectIdentifier(mask))
                                .transition(KMotion.transition)
                        }
                        // Audit 2, I50: the selected dot, and the one being dragged, over the others.
                        ForEach(model.pins) { pin in
                            pinView(pin, in: rect)
                                .zIndex(ImagePin.order(pin.id, selected: model.selectedID, dragged: drag?.id))
                        }
                        if let pin = model.pins.first(where: { $0.id == model.selectedID }) { label(pin, in: rect) }
                        if model.picking, let p = hover, let readout = model.pickReadout(at: ImageFit.position(of: p, in: rect)) {
                            readoutView(readout, at: p, in: rect)
                        }
                    }
                    .frame(width: rect.width, height: rect.height, alignment: .topLeading)
                    .coordinateSpace(.named(Self.space))
                    // Audit 2, I82: the hover mask fades (0.15 s, instant with Reduce Motion).
                    .kValueMotion(value: model.hoveredRegionMask.map(ObjectIdentifier.init))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: M.imageRadius, style: .continuous))
            .background {
                GeometryReader { g in
                    Color.clear.onAppear { photoSize = g.size }.onChange(of: g.size) { _, s in photoSize = s }
                }
            }
            .overlay(alignment: .top) { if model.picking { pickBanner.padding(.top, M.labelPaddingX) } }
            .onContinuousHover { phase in
                switch phase {
                case .active(let p):
                    hover = p
                    setCrosshair(model.picking)
                    // C42: the tone nearest the colour under the pointer pulses.
                    model.hoverPhoto(at: ImageFit.position(of: p, in: CGRect(origin: .zero, size: photoSize)))
                case .ended:
                    hover = nil
                    setCrosshair(false)
                    model.hoverPhoto(at: nil)
                }
            }
            // C29: the crosshair shows as pick mode starts with the pointer already over the photo.
            .onChange(of: model.picking) { _, on in setCrosshair(on && hover != nil) }
            // C43: a file dropped on the photo replaces it (⌘Z brings edited tones back), through the window's
            // drop target, so the drop state shows (Audit 2, I69).
            .onDisappear { setCrosshair(false) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(model.result?.file.name ?? "Image") with \(model.pins.count) colour pins")
    }

    static let space = "imagePins"

    private func setCrosshair(_ on: Bool) {
        guard on != crosshair else { return }
        crosshair = on
        if on { NSCursor.crosshair.push() } else { NSCursor.pop() }
    }

    /// Screen 27's details in Pick spot: who the pick is for, the area read (1 px or 5 px), and esc.
    private var pickBanner: some View {
        HStack(spacing: M.labelGap) {
            Text(model.pickTarget).textStyle(KType.caption).foregroundStyle(KColor.textPrimary)
            KSegmented("Sample area", selection: Binding(get: { model.pickArea }, set: { model.pickArea = $0 }),
                       options: PickArea.allCases.map { ($0, $0.title) }, size: .small)
                .fixedSize()
            Button { model.cancelPick() } label: {
                Text("Cancel")
                ButtonShortcut(text: "esc")
            }
            .buttonStyle(KButtonStyle(kind: .ghost, size: .small))
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, M.labelPaddingX)
        .frame(height: M.labelHeight + 8)
        .background(KColor.imagePinLabel, in: Capsule(style: .continuous))
        .fixedSize()
    }

    /// Under the pointer in pick mode: the colour, its hex, and the nearest tone with its ΔE.
    private func readoutView(_ r: PickReadout, at p: CGPoint, in rect: CGRect) -> some View {
        HStack(spacing: M.labelGap) {
            Circle().fill(KTrackGradient.colour(r.colour)).frame(width: M.pin, height: M.pin)
                .overlay(Circle().strokeBorder(KColor.imagePinBorder, lineWidth: KMetrics.Stroke.hairline))
            Text(r.hex).textStyle(KType.mono12).foregroundStyle(KColor.textPrimary)
            if let near = r.nearest, let de = r.deltaE {
                Text(ImageDoorModel.readoutText(near: near, deltaE: de)).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
            }
        }
        .padding(.horizontal, M.labelPaddingX)
        .frame(height: M.labelHeight)
        .background(KColor.imagePinLabel, in: Capsule(style: .continuous))
        .fixedSize()
        .alignmentGuide(.leading) { d in
            -ImageFit.label(CGSize(width: d.width, height: d.height), dot: p, offset: M.labelOffset, in: rect).x
        }
        .alignmentGuide(.top) { d in
            -ImageFit.label(CGSize(width: d.width, height: d.height), dot: p, offset: M.labelOffset, in: rect).y
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func pinView(_ pin: ImagePin, in rect: CGRect) -> some View {
        let selected = pin.id == model.selectedID
        let d = selected ? M.pinSelected : M.pin
        let centre = ImageFit.dot(pin.position, diameter: d, in: rect)
        let name = model.cards.first { $0.id == pin.id }?.name ?? ""
        Circle().fill(KTrackGradient.colour(pin.colour))
            .overlay(Circle().strokeBorder(KColor.imagePinBorder, lineWidth: M.pinBorder))
            .frame(width: d, height: d)
            // C42: the tone nearest the colour under the pointer pulses.
            .modifier(ImagePinPulse(on: pin.id == model.nearestHoveredToneID && !selected))
            .overlay(alignment: .bottomTrailing) {
                // A locked tone's dot carries the lock.
                if model.isLocked(pin.id) {
                    Icon(.lock, size: M.pinBorder * 3).foregroundStyle(KColor.textPrimary)
                        .padding(KMetrics.Stroke.hairline)
                        .background(KColor.imagePinLabel, in: Circle())
                        .offset(x: M.pinBorder, y: M.pinBorder)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Circle())
            .position(centre)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                .onChanged { g in
                    if drag?.id != pin.id {
                        // C33: in pick mode a press on a dot picks that spot for the tone being picked for (or
                        // adds one); it does not select the pressed dot. With nothing to pick for, it selects it.
                        if model.picking {
                            drag = (pin.id, .zero, false, true)
                            if model.selectedID == nil, !model.canAddTone {
                                model.select(pin.id)
                            } else {
                                model.pick(at: ImageFit.position(of: g.startLocation, in: rect))
                            }
                            return
                        }
                        // Where on the dot it was grabbed, so the dot does not jump to the pointer.
                        let raw = CGPoint(x: rect.minX + pin.position.x * rect.width,
                                          y: rect.minY + pin.position.y * rect.height)
                        drag = (pin.id, CGSize(width: raw.x - g.startLocation.x, height: raw.y - g.startLocation.y),
                                false, false)
                        model.select(pin.id)
                    }
                    guard var d = drag, !d.picked else { return }
                    if !d.moved, hypot(g.translation.width, g.translation.height) < ImagePinDrag.slop { return }
                    d.moved = true
                    drag = d
                    model.previewSample(pin.id, at: ImageFit.position(of: CGPoint(x: g.location.x + d.grab.width,
                                                                                  y: g.location.y + d.grab.height),
                                                                      in: rect))
                }
                .onEnded { g in
                    if let d = drag, d.moved, !d.picked {
                        model.commitSample(pin.id, at: ImageFit.position(of: CGPoint(x: g.location.x + d.grab.width,
                                                                                    y: g.location.y + d.grab.height),
                                                                        in: rect))
                    }
                    drag = nil
                })
            .accessibilityElement()
            .accessibilityLabel(name)
            // Audit 4, A25: its colour and place, and moves without the mouse, as wallpaper elements have.
            .accessibilityValue(ImageDoorModel.pinValue(pin))
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.select(pin.id) }
            .accessibilityAction(named: "Move left") { model.nudgeSample(pin.id, dx: -1, dy: 0) }
            .accessibilityAction(named: "Move right") { model.nudgeSample(pin.id, dx: 1, dy: 0) }
            .accessibilityAction(named: "Move up") { model.nudgeSample(pin.id, dx: 0, dy: -1) }
            .accessibilityAction(named: "Move down") { model.nudgeSample(pin.id, dx: 0, dy: 1) }
    }

    @ViewBuilder private func label(_ pin: ImagePin, in rect: CGRect) -> some View {
        if let card = model.cards.first(where: { $0.id == pin.id }) {
            let centre = ImageFit.dot(pin.position, diameter: M.pinSelected, in: rect)
            HStack(spacing: M.labelGap) {
                Text(card.name).textStyle(KType.caption).foregroundStyle(KColor.textPrimary)
                Text(card.hex.lowercased()).textStyle(KType.mono12).foregroundStyle(KColor.textSecondary)
            }
            .padding(.horizontal, M.labelPaddingX)
            .frame(height: M.labelHeight)
            .background(KColor.imagePinLabel, in: Capsule(style: .continuous))
            .fixedSize()
            .alignmentGuide(.leading) { d in
                -ImageFit.label(CGSize(width: d.width, height: d.height), dot: centre, offset: M.labelOffset, in: rect).x
            }
            .alignmentGuide(.top) { d in
                -ImageFit.label(CGSize(width: d.width, height: d.height), dot: centre, offset: M.labelOffset, in: rect).y
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A press on a dot becomes a drag past this many points; less only selects.
enum ImagePinDrag {
    static let slop: CGFloat = 2
}

/// A tone card (screen 10): the swatch with its sheen, the name and the coverage; the selected card has a 2 px
/// outline inside.
private struct ImageToneCardView: View {
    typealias M = KMetrics.Image
    let card: ImageToneCard
    let selected: Bool
    var text: ImageCardText = .line
    var locked = false
    var toggleLock: () -> Void = {}
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: M.cardRadius, style: .continuous)
        let swatch = RoundedRectangle(cornerRadius: KMetrics.innerRadius(outer: M.cardRadius, inset: M.cardPadding),
                                      style: .continuous)
        Button(action: action) {
            VStack(spacing: M.cardInnerGap) {
                swatch.fill(KTrackGradient.colour(card.colour))
                    .frame(height: M.swatchHeight)
                label
                    .padding(.horizontal, M.cardLabelPaddingX)
                    .padding(.bottom, M.cardLabelPaddingBottom)
            }
            .frame(maxHeight: text == .stacked ? .infinity : nil, alignment: .top)
            .padding(M.cardPadding)
            .frame(maxWidth: .infinity)
            .kCard(radius: M.cardRadius)
            .overlay {
                if selected { shape.strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline) }
            }
            .contentShape(shape)
            .kRingHover(shape)
        }
        .buttonStyle(.plain)
        // Audit 4, A35 and A36: the card's own button carries its name, colour and state, before the Unlock
        // overlay, which keeps its own label.
        .accessibilityLabel("\(card.name), \(card.coverage)\(locked ? ", locked" : "")")
        .accessibilityValue(HarmonyResultSwatches.hex(card.colour))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .overlay(alignment: .topTrailing) {
            // A tone set by hand is locked: Re-sample keeps it. One click unlocks it.
            if locked {
                Button(action: toggleLock) {
                    Icon(.lock, size: KMetrics.Button.iconSize).foregroundStyle(KColor.textPrimary)
                        .padding(M.labelGap)
                        .background(KColor.imagePinLabel, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(M.cardPadding + M.labelGap)
                .focusEffectDisabled()
                .help("Unlock: Re-sample can change it")
                .accessibilityLabel("Unlock \(card.name)")
            }
        }
    }

    @ViewBuilder private var label: some View {
        let name = Text(card.name).textStyle(KType.segmentSelected).foregroundStyle(KColor.textPrimary)
        let coverage = Text(card.coverage).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
        switch text {
        case .line:
            HStack {
                name.lineLimit(1)
                Spacer(minLength: 0)
                coverage
            }
        case .fitted:
            // Both at their full width: a row that can't give them that takes the stacked text instead.
            HStack {
                name.lineLimit(1).fixedSize()
                Spacer(minLength: KMetrics.Space.x4)
                coverage.fixedSize()
            }
        case .stacked:
            VStack(alignment: .leading, spacing: KMetrics.Space.x2) {
                name.fixedSize(horizontal: false, vertical: true)
                coverage
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Audit 2, I46 (decided): how a tone card sets its name and coverage. `line` is screen 10's (6 tones or fewer);
/// from 7 tones, `fitted` where every name fits beside its coverage, else `stacked`, the coverage under the name.
enum ImageCardText: Hashable, Sendable {
    case line, fitted, stacked

    static let stackingTones = 7
    static func mayStack(toneCount: Int) -> Bool { toneCount >= stackingTones }
}

/// C42: a dot that pulses (grows and settles, over and over) while its tone is the one nearest the pointer; with
/// Reduce motion it stays a little larger instead.
struct ImagePinPulse: ViewModifier {
    typealias M = KMetrics.Image
    let on: Bool
    @State private var phase = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func scale(on: Bool, phase: Bool, reduceMotion: Bool) -> CGFloat {
        guard on else { return 1 }
        if reduceMotion { return M.pinPulseScale }
        return phase ? M.pinPulseScale : 1
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(Self.scale(on: on, phase: phase, reduceMotion: reduceMotion))
            .onChange(of: on) { _, now in
                if now && !reduceMotion {
                    withTransaction(.kept(.easeInOut(duration: M.pinPulseDuration).repeatForever(autoreverses: true))) {
                        phase = true
                    }
                } else {
                    withAnimation(nil) { phase = false }
                }
            }
    }
}

/// Audit 2, I50: the dragged dot over the selected one, the selected one over the rest.
extension ImagePin {
    static func order(_ id: UUID, selected: UUID?, dragged: UUID?) -> Double {
        id == dragged ? 2 : id == selected ? 1 : 0
    }
}

/// Audit 2, I60: an Image tone card's menu (the inspector's Lock and Drop, and Copy hex), with the keys the menu bar
/// gives them there. Each acts on that card's tone, selecting it first.
struct ImageToneMenu: View {
    let session: PaletteSession
    let model: ImageDoorModel
    let id: UUID

    var body: some View {
        let locked = model.isLocked(id)
        Button {
            model.select(id)
            Task { await model.toggleLock() }
        } label: {
            Label { Text(locked ? "Unlock tone" : "Lock tone") } icon: {
                Icon(locked ? .lockOpen : .lock, size: KMetrics.Iterate.menuIcon)
            }
        }
        Button {
            model.select(id)
            session.copy(.hex)
        } label: {
            Label { Text("Copy hex") } icon: { Icon(.copy, size: KMetrics.Iterate.menuIcon) }
        }
        Divider()
        Button(role: .destructive) {
            model.select(id)
            Task { await model.dropSelected() }
        } label: {
            Label { Text("Drop") } icon: { Icon(.trash, size: KMetrics.Iterate.menuIcon) }
        }
        .disabled(!model.canDropTone)
    }
}

/// Audit 2, I82: the hover mask is a 160 px map; it is scaled up smoothly, never in blocks.
enum ImageRegionMask {
    static let interpolation: Image.Interpolation = .medium
}
