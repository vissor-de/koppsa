import AppKit
import KoppsaEngine
import KoppsaLibrary
import SwiftUI

/// Start (screens 01, 02, 44, 50): the headline, the topic field with Generate, the five doors, the palettes to
/// continue and the starting points. First launch shows the example topic and eight starting points; afterwards
/// Start greets by name, shows four to continue and four starting points. At the minimum window (rail width,
/// screen 50) Start shows Continue only, with shorter strips.
struct StartView: View {
    typealias S = KMetrics.Start
    @Bindable var session: PaletteSession
    @Bindable var model: StartModel
    let compact: Bool

    @Environment(AppServices.self) private var services
    @State private var opening = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        if model.loaded {
            VStack(alignment: .leading, spacing: model.isFirstLaunch ? S.firstLaunchGap : S.gap) {
                header
                topicField
                doors
                if !model.isFirstLaunch && !model.recent.isEmpty { continueSection }
                if showsStartingPoints { startingPointsSection }
            }
            // B21: up to the column's widest, centred in the panel past it.
            .frame(maxWidth: S.maxWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .onAppear { if model.isFirstLaunch && model.topicDraft.isEmpty { model.topicDraft = StartModel.exampleTopic } }
        }
    }

    private var showsStartingPoints: Bool {
        guard !model.startingPoints.isEmpty else { return false }
        if model.isFirstLaunch { return true }
        return !(compact && !model.recent.isEmpty)
    }

    private var startingPoints: [StartPalette] {
        Array(model.startingPoints.prefix(model.isFirstLaunch ? S.firstLaunchStartingPoints : S.startingPoints))
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: S.headerGap) {
            Text(model.isFirstLaunch ? "Where do you begin with colour?" : Self.greeting)
                .textStyle(KType.display).foregroundStyle(KColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(model.isFirstLaunch ? "New here? Try a topic like the one below, or drop an image anywhere."
                                     : "Type a topic, drop an image anywhere, or pick a door.")
                .textStyle(KType.bodyLarge).foregroundStyle(KColor.textSecondary)
        }
    }

    /// "Good to see you again, Visar.": the first word of the Mac account's full name.
    static var greeting: String {
        let first = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? "Good to see you again." : "Good to see you again, \(first)."
    }

    // MARK: Topic field

    private var topicField: some View {
        let shape = RoundedRectangle(cornerRadius: S.fieldRadius, style: .continuous)
        return HStack(spacing: S.fieldGap) {
            Icon(.sparkles, size: S.fieldIcon).foregroundStyle(KColor.glowFrom)
            TextField("", text: $model.topicDraft,
                      prompt: Text("Describe the work: a place, a mood, a season, a business")
                        .foregroundStyle(KColor.textSecondary))
                .textFieldStyle(.plain)
                .textStyle(KType.input)
                .foregroundStyle(KColor.textPrimary)
                .focused($fieldFocused)
                .onSubmit { model.generateDraft(in: session) }
                .accessibilityLabel("Topic")
            Button { model.generateDraft(in: session) } label: {
                Text("Generate")
                ButtonShortcut(text: "↵")
            }
            .buttonStyle(KButtonStyle(kind: .primary, size: .large))
            .focusEffectDisabled()
            .accessibilityHint(KShortcutHint.text("Return"))
        }
        .padding(.leading, S.fieldLeading)
        .padding(.trailing, S.fieldTrailing)
        .frame(height: S.fieldHeight)
        .background {
            LinearGradient(colors: [KColor.topicFieldTop, KColor.topicFieldBottom], startPoint: .top, endPoint: .bottom)
                .clipShape(shape.inset(by: 1))
        }
        .kGradientStroke(shape, .glow)
        .contentShape(shape)
        .onTapGesture { fieldFocused = true }
    }

    // MARK: Doors

    private var doors: some View {
        HStack(spacing: S.gridGap) {
            ForEach(StartDoor.allCases, id: \.self) { door in
                StartDoorCard(door: door, libraryCount: services.libraryCount,
                              libraryStrips: Array(model.startingPoints.prefix(S.libraryDoorStrips)).map(\.hex)) {
                    session.destination = door.destination
                }
            }
        }
    }

    // MARK: Palettes

    private func section<Content: View>(_ title: String, link: String, action: @escaping () -> Void,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: S.sectionGap) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).textStyle(KType.cardTitle).foregroundStyle(KColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                // Audit 2, I57, I58: the app's text link (text.primary on hover and press, the focus ring).
                Button(link, action: action)
                    .buttonStyle(KLinkButtonStyle(inline: true))
                    .textStyle(KType.callout)
                    .focusEffectDisabled()
            }
            content()
        }
    }

    private var continueSection: some View {
        section("Continue", link: "Your library", action: { session.destination = .yourLibrary }) {
            grid(model.recent.map { p in
                PaletteCardData(id: p.id.uuidString, name: p.name, hex: p.hex,
                                detail: RecentPalette.continueAge(of: p.modified, now: Date()), source: .yours(p.id)) {
                    session.destination = .palette(p.id)
                }
            })
        }
    }

    private var startingPointsSection: some View {
        section(services.catalog?.editorialCollections().first { $0.id == StartModel.startingPointsCollection }?.title
                ?? "Starting points",
                link: "Open library", action: { session.destination = .library }) {
            grid(startingPoints.map { p in
                PaletteCardData(id: p.libraryID, name: p.name, hex: p.hex, detail: p.detail,
                                source: .library(p.libraryID)) { open(p) }
            })
        }
    }

    private func grid(_ cards: [PaletteCardData]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: S.gridGap), count: S.paletteColumns),
                  spacing: S.gridGap) {
            ForEach(cards) { card in
                StartPaletteCard(card: card, stripHeight: compact ? S.compactStripHeight : S.paletteStripHeight)
                    // Audit 2, I60: the palette's menu, Open and Make a wallpaper, as on Your library's and the
                    // Library's cards (their titles and icons).
                    .contextMenu {
                        if let source = card.source { PaletteCardMenu(session: session, source: source, open: card.action) }
                    }
            }
        }
    }

    /// A starting point becomes a new palette in the store, then opens.
    private func open(_ p: StartPalette) {
        guard !opening else { return }
        opening = true
        Task {
            defer { opening = false }
            await Self.open(p, factory: services.factory, session: session) { services.storeChanged() }
        }
    }

    /// B11: copies the starting point into the store and opens it; when that fails, the error toast says so (and it
    /// is logged), so a click never does nothing silently.
    @discardableResult static func open(_ p: StartPalette, factory: PaletteFactory?, session: PaletteSession,
                                        changed: () -> Void) async -> Bool {
        guard let factory else {
            AppServices.log.error("Cannot open \(p.libraryID, privacy: .public): store or library unavailable")
            session.toastCenter.push(.message(openFailure(p.name)), kind: .error)
            return false
        }
        do {
            let id = try await factory.fromLibrary(id: p.libraryID)
            changed()
            session.destination = .palette(id)
            return true
        } catch {
            AppServices.log.error("Cannot open \(p.libraryID, privacy: .public): \(String(describing: error), privacy: .public)")
            session.toastCenter.push(.message(openFailure(p.name)), kind: .error)
            return false
        }
    }

    static func openFailure(_ name: String) -> String {
        "Couldn’t open \(name). Try again, or find it in Library."
    }
}

struct PaletteCardData: Identifiable {
    let id: String
    let name: String
    let hex: [String]
    let detail: String
    /// Audit 2, I60: the palette the card's menu acts on (Your library's or the Library's).
    var source: WallpaperPaletteSource? = nil
    let action: () -> Void
}

/// A palette card (screens 01, 02): the strip, then the name and its detail.
private struct StartPaletteCard: View {
    typealias S = KMetrics.Start
    let card: PaletteCardData
    let stripHeight: CGFloat

    var body: some View {
        Button(action: card.action) {
            VStack(alignment: .leading, spacing: S.paletteGap) {
                PaletteStrip(hex: card.hex, radius: KMetrics.innerRadius(outer: S.paletteRadius, inset: S.palettePadding))
                    .frame(height: stripHeight)
                HStack(alignment: .firstTextBaseline, spacing: S.labelGap) {
                    Text(card.name).textStyle(KType.buttonPrimary).foregroundStyle(KColor.textPrimary)
                        .lineLimit(1).truncationMode(.tail)
                        .help(card.name)
                    Spacer(minLength: 0)
                    Text(card.detail).textStyle(KType.caption).foregroundStyle(KColor.textSecondary).lineLimit(1)
                        .fixedSize()
                }
                .padding(.horizontal, S.labelPaddingX)
                .padding(.bottom, S.labelPaddingBottom)
            }
            .padding(S.palettePadding)
        }
        .buttonStyle(StartCardStyle(radius: S.paletteRadius))
        .accessibilityLabel("\(card.name), \(card.detail)")
    }
}

/// Door and palette cards: the card fill and stroke; focus draws the glow border.
struct StartCardStyle: ButtonStyle {
    let radius: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        Body(radius: radius, pressed: configuration.isPressed, label: configuration.label)
    }

    struct Body<Label: View>: View {
        let radius: CGFloat
        let pressed: Bool
        let label: Label
        @Environment(\.isFocused) private var focusReported
        /// This control's own focus, never the page's (`KControlFocus`).
        private var isFocused: Bool { KControlFocus.own(focusReported) }
        @Environment(\.kForceFocus) private var forceFocus
        @State private var hovered = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            let state = KInteraction.State(hovered: hovered, pressed: pressed)
            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .kCard(radius: radius)
                .environment(\.kInteractionState, state)
                .overlay { if isFocused || forceFocus { FocusBorder(shape: shape) } }
                .contentShape(shape)
                .focusEffectDisabled()
                .onHover { hovered = $0 }
                .animation(KInteraction.animation, value: state)
        }
    }
}

/// A door card (screens 01, 02): the icon in a glow ring with its ⌥⌘ key, a small preview, the title and a line.
private struct StartDoorCard: View {
    typealias S = KMetrics.Start
    let door: StartDoor
    let libraryCount: Int?
    let libraryStrips: [[String]]
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Icon(door.icon, size: S.doorIcon)
                        .foregroundStyle(KColor.textPrimary)
                        .frame(width: S.doorIconCircle, height: S.doorIconCircle)
                        .background(KColor.panelTop, in: Circle())
                        .overlay(KGlowBorder(shape: Circle()))
                    Spacer(minLength: 0)
                    Keycap(modifiers: [.option, .command], key: door.key)
                }
                Spacer(minLength: 0)
                preview
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: S.doorPreviewHeight)
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: S.doorTextGap) {
                    Text(door.title).textStyle(KType.sectionTitle).foregroundStyle(KColor.textPrimary)
                    Text(door.line(libraryCount: libraryCount)).textStyle(KType.captionRelaxed)
                        .foregroundStyle(KColor.textSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(S.doorPadding)
            .frame(height: S.doorHeight)
        }
        .buttonStyle(StartCardStyle(radius: S.doorRadius))
        .accessibilityLabel(door.title)
        .accessibilityHint(door.line(libraryCount: libraryCount))
    }

    @ViewBuilder private var preview: some View {
        switch door {
        case .topic:
            HStack(spacing: S.chipGap) {
                ForEach(StartModel.exampleWords, id: \.self) { word in
                    Text(word).textStyle(KType.micro).foregroundStyle(KColor.textSecondary)
                        .padding(.horizontal, S.chipPaddingX)
                        .frame(height: S.chipHeight)
                        .background(KColor.well, in: Capsule(style: .continuous))
                        .overlay(Capsule(style: .continuous).strokeBorder(KColor.swatchStroke,
                                                                          lineWidth: KMetrics.Stroke.hairline))
                }
            }
        case .library:
            VStack(spacing: S.libraryStripGap) {
                ForEach(Array(libraryStrips.enumerated()), id: \.offset) { _, hex in
                    PaletteStrip(hex: hex, radius: S.libraryStripRadius).frame(height: S.libraryStripHeight)
                }
            }
        case .image:
            GeometryReader { geo in
                Image("start-image-door")
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: geo.size.width, height: S.imageHeight)
                    .offset(y: Self.focusOffset(width: geo.size.width))
                    .frame(width: geo.size.width, height: S.imageHeight)
                    .clipShape(RoundedRectangle(cornerRadius: S.imageRadius, style: .continuous))
            }
            .frame(height: S.imageHeight)
            .accessibilityHidden(true)
        case .seed:
            HStack(spacing: S.seedGap) {
                Circle().fill(Self.seed.color)
                    .frame(width: S.seedSwatch, height: S.seedSwatch)
                    .overlay(Circle().stroke(KColor.seedSwatchRing, lineWidth: KMetrics.Stroke.hairline)
                        .padding(-KMetrics.Stroke.hairline / 2))
                Text(Self.seed.hex).textStyle(KType.monoKey).foregroundStyle(KColor.textSecondary)
            }
        case .harmony:
            Circle().fill(KGradient.harmonyRing)
                .frame(width: S.harmonyRing, height: S.harmonyRing)
                .mask(RadialGradient(stops: [.init(color: .clear, location: 0),
                                             .init(color: .clear, location: S.harmonyRingInner),
                                             .init(color: KColor.startRingMask, location: S.harmonyRingOuter),
                                             .init(color: KColor.startRingMask, location: 1)],
                                     center: .center, startRadius: 0, endRadius: S.harmonyRing / 2))
                .accessibilityHidden(true)
        }
    }

    /// The seed the Seed door shows: Fuji from the example palette (doc 07 section 4).
    static let seed: (color: Color, hex: String) = {
        let fuji = Fixtures.fujiDawn.tones.first { $0.name == "Fuji" } ?? Fixtures.fujiDawn.tones[0]
        let hex = fuji.color.hex
        return (PaletteStrip.colour(hex), hex)
    }()

    /// `center 55% / cover`: the picture's vertical position for the door's width.
    static func focusOffset(width: CGFloat) -> CGFloat {
        guard let size = NSImage(named: "start-image-door")?.size, size.width > 0 else { return 0 }
        let scaled = size.height * width / size.width
        let overflow = max(0, scaled - KMetrics.Start.imageHeight)
        return (0.5 - KMetrics.Start.imageFocusY) * overflow
    }
}

/// Audit 2, I60: a palette card's menu where the palette is shown outside its own page (Start, the sidebar's
/// Recent): Open, and Make a wallpaper (K5a), in Your library's menu's words and icons.
struct PaletteCardMenu: View {
    let session: PaletteSession
    let source: WallpaperPaletteSource
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            Label { Text(Self.title(.open)) } icon: { Icon(.arrowRight, size: KMetrics.Iterate.menuIcon) }
        }
        Button { session.makeWallpaper(from: source) } label: {
            Label { Text(Self.title(.makeWallpaper)) } icon: { Icon(.wallpaper, size: KMetrics.Iterate.menuIcon) }
        }
        .disabled(session.wallpapersModel == nil)
    }

    static func title(_ action: YourLibraryMenu.Action) -> String {
        YourLibraryMenu.items.first { $0.action == action }?.title ?? ""
    }
}
