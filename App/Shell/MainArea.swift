import SwiftUI

/// The main panel (screen wash, padding 28) with the destination's view. Each is empty for now: its name, centred,
/// in the hint style.
struct MainArea: View {
    let session: PaletteSession
    let start: StartModel
    let topic: TopicModel?
    let library: LibraryModel?
    let image: ImageDoorModel?
    var seed: SeedDoorModel?
    var harmony: HarmonyDoorModel?
    var yourLibrary: YourLibraryModel?
    var wallpapers: WallpapersModel?
    /// The window is at the rail width: Start shows Continue only (screen 50).
    let compact: Bool
    let dropPreview: ImageDropPreview?
    /// Audit 2, I2: the window has built its models (its services loaded). Until then a page with no model yet is
    /// the empty panel, never the "is not available" error.
    var ready = true
    @Environment(AppServices.self) private var services: AppServices?

    var body: some View {
        Group {
            switch Self.pageScroll(session) {
            case .fitOrScroll:
                // When even the least layout does not fit (the minimum window), the page scrolls as one, the
                // padding inside the scroll so nothing is cut short of the panel's edge. Audit 2, I59: these pages
                // get the proxy too, to bring their selection into view.
                ScrollViewReader { proxy in
                    FitOrScroll { padded.environment(\.pageScrollProxy, proxy) }
                }
            case .scroll:
                // Long grids (Library, Your library): the page always scrolls as one, padding inside, so no
                // inner box clips a card at its edge (Group 9).
                // B68: the page's scroll proxy goes to the page, which brings its selection into view.
                ScrollViewReader { proxy in
                    ScrollView(.vertical) { padded.environment(\.pageScrollProxy, proxy) }
                        .scrollBounceBehavior(.basedOnSize)
                }
            case .none:
                padded
            }
        }
        .kPanel(wash: .screen)
        // Audit 2, I69: the drop state comes and goes with KMotion (instant with Reduce Motion).
        .overlay { KAppear(dropPreview) { ImageDropOverlay(preview: $0) } }
    }

    private var padded: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(KMetrics.Shell.mainPadding)
    }

    /// How a page scrolls: never in an inner box (Group 9). It fits the panel, or the whole page scrolls as one.
    enum PageScroll: Equatable { case none, fitOrScroll, scroll }

    /// The page scrolls as one past what fits: every page that had an inner scroll box (Start, Topic, Library, Seed,
    /// Harmony, Your library, Recently deleted, Curator, Collections, Systemize) and Iterate. Apply, Image and
    /// Export fit by their own layout (Export's code panel scrolls inside its box, both ways).
    static func pageScroll(_ session: PaletteSession) -> PageScroll {
        switch session.destination {
        case .library, .yourLibrary, .wallpapers: return .scroll
        // K3: the editor fits its panel by its own layout (the preview scales, nothing scrolls).
        case .wallpaper: return .none
        case .start, .topic, .seed, .harmony, .recentlyDeleted, .curator, .collections: return .fitOrScroll
        case .image: return .none
        case .palette:
            guard session.document != nil else { return .none }
            switch session.stage {
            case .iterate, .systemize: return .fitOrScroll
            case .apply, .export: return .none
            }
        }
    }

    static func scrollsAsOne(_ session: PaletteSession) -> Bool { pageScroll(session) != .none }

    @ViewBuilder private var content: some View {
        switch session.destination {
        case .start: StartView(session: session, model: start, compact: compact)
        case .topic:
            if let topic { TopicView(session: session, model: topic) } else { unavailable("Topic") }
        case .library:
            if let library { LibraryView(session: session, model: library, showsCollectionChips: compact) } else { unavailable("Library") }
        case .image:
            if let image { ImageDoorView(session: session, model: image) } else { unavailable("Image") }
        case .seed:
            if let seed { SeedDoorView(session: session, model: seed) } else { unavailable("Seed colour") }
        case .harmony:
            if let harmony { HarmonyDoorView(session: session, model: harmony) } else { unavailable("Harmony") }
        case .yourLibrary:
            if let yourLibrary {
                YourLibraryView(session: session, model: yourLibrary, libraryCount: services?.libraryCount)
            } else {
                unavailable("Your library")
            }
        case .recentlyDeleted:
            if let yourLibrary { RecentlyDeletedView(model: yourLibrary) } else { unavailable("Recently deleted") }
        case .curator:
            if let curator = services?.curator { CuratorView(session: session, service: curator) } else { unavailable("Curator") }
        case .collections:
            if let curator = services?.curator { CollectionsEditorView(session: session, service: curator) } else { unavailable("Collections") }
        case .wallpapers:
            if let wallpapers { WallpapersHomeView(session: session, model: wallpapers) } else { unavailable("Wallpapers") }
        case .wallpaper(let id):
            if let wallpapers, let editor = wallpapers.editor, editor.recipe.id == id {
                WallpaperEditorView(session: session, model: wallpapers, editor: editor)
            } else if (ready && wallpapers == nil) || wallpapers?.openFailed == id {
                message(Self.wallpaperFailedText)
            } else {
                Color.clear
            }
        case .palette(let id) where session.document == nil && session.openFailed == id:
            message(Self.openFailedText)
        case .palette:
            switch session.stage {
            case .iterate:
                if session.document != nil { IterateView(session: session) } else { placeholder("Iterate") }
            case .apply:
                if session.document != nil { withHistoryBanner { ApplyView(session: session) } } else { placeholder("Apply") }
            case .systemize:
                if session.document != nil { withHistoryBanner { SystemizeView(session: session) } } else { placeholder("Systemize") }
            case .export:
                if session.document != nil { withHistoryBanner { ExportView(session: session) } } else { placeholder("Export") }
            }
        }
    }

    /// Apply, Systemize and Export under a history preview: the same banner as Iterate's (Back to now, Restore
    /// this) above the stage, which shows the previewed state.
    @ViewBuilder private func withHistoryBanner<V: View>(@ViewBuilder _ stage: () -> V) -> some View {
        if let preview = session.historyPreview {
            VStack(alignment: .leading, spacing: KMetrics.Iterate.gap) {
                HistoryPreviewBanner(session: session, model: preview)
                stage()
            }
        } else {
            stage()
        }
    }

    private func placeholder(_ name: String) -> some View {
        Text(name).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)
    }

    /// B52: a door whose service could not start (its data or the palette store could not be read) says so, in the
    /// unreadable file's pattern (screen 34), instead of showing its bare name.
    static func unavailableText(_ name: String) -> (title: String, detail: String) {
        ("\(name) is not available",
         "Koppsa couldn’t read the files \(name) needs. Quit and open Koppsa again; if it stays, reinstalling Koppsa brings them back.")
    }

    /// A16: a palette whose file is there but cannot be read.
    static let openFailedText = (title: "This palette couldn’t be opened",
                                 detail: "Koppsa couldn’t read its file. Your other palettes are not affected; choose another in the sidebar or in Your library.")

    /// K3: a wallpaper whose file cannot be read.
    static let wallpaperFailedText = (title: "This wallpaper couldn’t be opened",
                                      detail: "Koppsa couldn’t read its file. Your other wallpapers are not affected; choose another in Wallpapers.")

    @ViewBuilder private func unavailable(_ name: String) -> some View {
        if let text = Self.missingModelText(name, ready: ready) { message(text) } else { Color.clear }
    }

    /// What a page with no model shows: nothing while the window is still loading, the error once it has loaded.
    static func missingModelText(_ name: String, ready: Bool) -> (title: String, detail: String)? {
        ready ? unavailableText(name) : nil
    }

    /// Screen 34's pattern: the warning in its ring, the title and what to do.
    private func message(_ text: (title: String, detail: String)) -> some View {
        VStack(spacing: KMetrics.Image.zoneGap) {
            Icon(.alertTriangle, size: KMetrics.Image.icon)
                .foregroundStyle(KColor.statusWarn)
                .frame(width: KMetrics.Image.iconRing, height: KMetrics.Image.iconRing)
                .background(KColor.panelTop, in: Circle())
                .overlay(KGlowBorder(shape: Circle()))
                .accessibilityHidden(true)
            Text(text.title).textStyle(KType.title4).foregroundStyle(KColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(text.detail).textStyle(KType.bodyRelaxed).foregroundStyle(KColor.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: KMetrics.Image.explanationWidth)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The inspector column (screens 07, 13 and the other palette screens): 320 wide, padding 20, a panel without
/// washes. Empty for now; the design draws no empty-state hint.
struct InspectorView<Content: View>: View {
    /// Whether the inspector scrolls as one when its content is taller than the column. False for the
    /// inspectors that keep a list of their own (history, Systemize's token list).
    var scrolls = true
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if scrolls {
                // The padding is inside the scroll, so a long inspector (the tone inspector at 760, Explain with
                // six axes, a library palette of eight tones) is never cut at the panel's padding.
                FitOrScroll { padded }
            } else {
                padded
            }
        }
            .frame(width: KMetrics.Shell.inspectorWidth)
            .frame(maxHeight: .infinity)
            .kPanel(wash: .none)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Inspector")
    }

    /// Whether the inspector for the session's page scrolls as one: every inspector does, Systemize's too (E65: a
    /// step's inspector is 685 high at 1200 x 760 against 652; it no longer keeps a scroll box of its own). The
    /// history panel scrolls as one: entries, saved versions and its buttons (D112).
    static func scrolls(for session: PaletteSession) -> Bool { true }

    private var padded: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(KMetrics.Shell.inspectorPadding)
    }
}

extension EnvironmentValues {
    /// B68: the scroll view of a page that always scrolls as one (Library, Your library); nil elsewhere.
    @Entry var pageScrollProxy: ScrollViewProxy?
    /// The window's content size, for a page whose metrics change with it (Harmony's compact card).
    @Entry var kWindowSize: CGSize? = nil
}

/// Audit 2, I59: brings a page's selection into view as it moves (arrows, Duplicate, Restore, F, a new name field),
/// as Library's did first (B68, B69). The selection is read here, not in the page's body, so a move updates this
/// view only; the items carry `.id(scrollID)`. Instant with Reduce Motion (I56).
struct PageSelectionFollower<ID: Equatable>: View {
    let selection: () -> ID?
    let scrollID: (ID) -> String?
    @Environment(\.pageScrollProxy) private var proxy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Color.clear
            .onChange(of: selection()) { _, id in
                guard let id, let target = scrollID(id) else { return }
                withTransaction(.kept(KInteraction.motion(reduceMotion: reduceMotion))) { proxy?.scrollTo(target) }
            }
    }
}

extension View {
    func followsSelection<ID: Equatable>(_ selection: @escaping () -> ID?,
                                         scrollID: @escaping (ID) -> String?) -> some View {
        background { PageSelectionFollower(selection: selection, scrollID: scrollID) }
    }
}
