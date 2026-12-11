import KoppsaLibrary
import KoppsaStore
import SwiftUI

/// The window's content: the background and glow, the toolbar row, then sidebar (or rail), main panel and
/// inspector, 12 apart and 12 from the window's sides and bottom. An image dragged over any part of the window
/// shows the drop state on the main panel.
struct ShellView: View {
    typealias S = KMetrics.Shell
    @Bindable var session: PaletteSession
    let sidebar: SidebarModel
    let start: StartModel
    let topic: TopicModel?
    let library: LibraryModel?
    let image: ImageDoorModel?
    var seed: SeedDoorModel?
    var harmony: HarmonyDoorModel?
    var yourLibrary: YourLibraryModel?
    var wallpapers: WallpapersModel?
    /// Audit 2, I2: the window's models are built (ShellRoot's `setUp`).
    var ready = true

    @State private var dropPreview: ImageDropPreview?
    @Environment(AppServices.self) private var services: AppServices?

    /// The inspector is drawn on Library (screen 07), the palette screens and the Topic door's explain (05), not on
    /// Start or the other doors.
    /// The inspector scrolls as one past its height, except where it keeps a scrolling list of its own: the
    /// history panel and Systemize's inspector.
    private var inspectorScrolls: Bool { InspectorView<EmptyView>.scrolls(for: session) }

    /// Which inspector shows: a new one cross-fades in (I55).
    /// Audit 2, I85 (decided): the toasts' distance from the window's bottom: 40, and on Apply (with its role bar
    /// shown) lifted above the role bar, the column's gap over it, so a toast never covers a role card.
    static func toastBottom(_ session: PaletteSession) -> CGFloat {
        let base = KMetrics.Iterate.toastBottom
        guard session.document != nil, session.stage == .apply, !session.roleShuffleOpen, session.roleBarHeight > 0 else {
            return base
        }
        return base + session.roleBarHeight + KMetrics.Apply.gap
    }

    static func inspectorKind(_ session: PaletteSession) -> String {
        if case .palette = session.destination {
            if session.historyPanel != nil { return "history" }
            switch session.stage {
            case .iterate:
                if session.splitModel != nil { return "split" }
                return session.toneInspector != nil ? "tone" : "palette"
            default: return "stage-\(session.stage)"
            }
        }
        if session.destination == .wallpapers { return session.wallpapersModel?.selected == nil ? "wallpapers-empty" : "wallpapers" }
        return "page"
    }

    /// Audit 4, A20: a wallpaper problem on home (Set as desktop) is an error toast, which stays until closed, as the
    /// editor's (I42); the rest leave after 4 s.
    nonisolated static func toastKind(_ toast: WallpaperToast) -> ToastCenter.Kind { toast.kind == .problem ? .error : .info }

    /// Audit 4, A10: the empty Your library (screen 36) draws no inspector, so its three ways cards have the room.
    static func yourLibraryShowsInspector(_ model: YourLibraryModel?) -> Bool {
        guard let model else { return false }
        return !model.isEmpty
    }

    private var showsInspector: Bool {
        guard session.inspectorVisible else { return false }
        switch session.destination {
        // Screen 16 (Compare) and screen 18 (Role shuffle) draw no inspector.
        case .palette: return !session.compareOpen && !(session.stage == .apply && session.roleShuffleOpen)
        // Screen 29 draws the coverage and near-duplicate inspector.
        // Audit 2, I48: kept while the library is read again, so it never comes and goes.
        case .curator: return services.map { $0.curator.library != nil || $0.curator.loadingLibrary } ?? false
        case .library:
            // Screen 68 (similar) draws no inspector. Audit 2, I28 (decided): on no results (08) the inspector stays,
            // with a quiet empty state, so the page never changes width while typing.
            guard let library else { return true }
            return library.similar == nil
        case .topic: return topic?.explaining == true && topic?.selectedProposal != nil
        // Screen 10 draws the inspector; 09 and 34 do not.
        case .image: return image?.result != nil
        // Your library's inspector, as Library's: the selected palette and its actions.
        case .yourLibrary: return Self.yourLibraryShowsInspector(yourLibrary)
        // K3: home's (85) and the empty state's (89) inspectors; the editor's (73) once it is open.
        case .wallpapers: return wallpapers != nil
        case .wallpaper: return session.wallpaperEditor != nil
        default: return false
        }
    }

    var body: some View {
        GeometryReader { geo in
            let style = ShellLayout.sidebarStyle(windowWidth: geo.size.width)
            VStack(spacing: 0) {
                ToolbarView(session: session, showsUpdatePill: !(session.sidebarVisible && style == .full))
                HStack(spacing: S.gap) {
                    if session.sidebarVisible {
                        switch style {
                        case .full: SidebarView(session: session, model: sidebar, library: library)
                        case .rail: SidebarRail(session: session, model: sidebar)
                        }
                    }
                    MainArea(session: session, start: start, topic: topic, library: library, image: image,
                             seed: seed, harmony: harmony, yourLibrary: yourLibrary, wallpapers: wallpapers,
                             compact: style == .rail,
                             dropPreview: dropPreview, ready: ready)
                    .environment(\.kWindowSize, geo.size)
                    if showsInspector {
                        InspectorView(scrolls: inspectorScrolls) {
                            Group {
                            // History (⌘Y, the toolbar) is the same panel on every stage of an open palette.
                            if case .palette = session.destination, let history = session.historyPanel {
                                HistoryInspectorView(session: session, model: history)
                            } else {
                            if session.destination == .topic, let topic { TopicExplainPanel(model: topic) }
                            if session.destination == .library, let library {
                                LibraryInspector(session: session, model: library)
                            }
                            if session.destination == .image, let image { ImageInspector(model: image) }
                            if session.destination == .yourLibrary, let yourLibrary {
                                YourLibraryInspector(session: session, model: yourLibrary)
                            }
                            if session.destination == .wallpapers, let wallpapers {
                                if let entry = wallpapers.selected {
                                    WallpaperHomeInspector(session: session, model: wallpapers, entry: entry)
                                } else {
                                    WallpaperEmptyInspector()
                                }
                            }
                            if let editor = session.wallpaperEditor {
                                WallpaperInspectorView(editor: editor, session: session, model: session.wallpapersModel)
                            }
                            if session.destination == .curator, let curator = services?.curator {
                                CuratorInspectorView(session: session, service: curator)
                            }
                            if case .palette = session.destination, session.stage == .apply,
                               let contrast = session.applyContrast {
                                ApplyInspectorView(session: session, model: contrast)
                            }
                            if case .palette = session.destination, session.stage == .systemize {
                                SystemizeInspectorView(session: session)
                            }
                            if case .palette = session.destination, session.stage == .export,
                               let export = session.exportScreen {
                                ExportInspectorView(session: session, model: export)
                            }
                            if case .palette = session.destination, session.stage == .iterate {
                                if let split = session.splitModel {
                                    SplitInspectorView(session: session, model: split)
                                } else if let tone = session.toneInspector {
                                    ToneInspectorView(session: session, model: tone)
                                } else if let palette = session.paletteInspector {
                                    PaletteInspectorView(session: session, model: palette)
                                }
                            }
                            }
                            }
                            // Audit 2, I55: one inspector giving way to another on the same page (tone, palette,
                            // split, history; a selection and none) cross-fades in place (KMotion.swap). A new page
                            // swaps it at once, with the page.
                            .id(Self.inspectorKind(session))
                            .transition(KMotion.transition)
                            .transaction(value: session.destination) { $0.animation = nil }
                            .kSwapMotion(value: Self.inspectorKind(session))
                        }
                    }
                }
                .padding(.horizontal, S.gap)
                .padding(.bottom, S.gap)
            }
            // Columns come and go without animation. Audit 2, I54: a transaction marked `keepsAnimation` (the pin
            // pulse, Library's scroll to the selection) keeps its own.
            .transaction { if !$0.keepsAnimation { $0.animation = nil } }
        }
        .background { WindowBackground() }
        .ignoresSafeArea()
        .onDrop(of: [.fileURL], delegate: ImageDropDelegate(session: session, preview: $dropPreview))
    }
}

/// bg.window with the faint lilac glow over the top: radial-gradient(900px 260px at 50% -140px, …, transparent 70%).
struct WindowBackground: View {
    private typealias W = KMetrics.Window

    var body: some View {
        GeometryReader { geo in
            ZStack {
                KColor.bgWindow
                // An ellipse of 2 x the radii, where the radius fraction 0.5 is its edge, so 70% is 0.35.
                EllipticalGradient(colors: [KColor.windowGlow, .clear], center: .center,
                                   startRadiusFraction: 0, endRadiusFraction: 0.35)
                    .frame(width: 2 * W.glowWidth, height: 2 * W.glowHeight)
                    .position(x: geo.size.width / 2, y: W.glowTop)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// K3: ⌥⌘W Wallpapers, and ⌘] / ⌘[ for the editor's forms; no drawn menu has them, so the window carries them.
private struct WallpaperWindowKeys: View {
    let session: PaletteSession
    /// Every wallpaper written moves it: the window's lists reload.
    let revision: Int
    /// The window whose autosave moved it (audit 1, S7).
    let writer: ObjectIdentifier?
    let reload: () -> Void
    @State private var waiting: Task<Void, Never>?

    var body: some View {
        // K5a: ⌥⌘W, ⌘] ⌘[ and ⌘E are menu items now (View, File).
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .onChange(of: revision) {
                // Audit 1, S7: never for this window's own autosave, and once per burst of writes.
                guard WallpaperReloadRule.reloads(writer: writer, window: ObjectIdentifier(session)) else { return }
                waiting?.cancel()
                waiting = Task {
                    try? await Task.sleep(for: WallpaperReloadRule.debounce)
                    guard !Task.isCancelled else { return }
                    reload()
                }
            }
    }
}

/// When a window reloads its wallpapers after a write (audit 1, S7).
enum WallpaperReloadRule {
    static let debounce: Duration = .milliseconds(300)

    /// Every change but this window's own autosave.
    static func reloads(writer: ObjectIdentifier?, window: ObjectIdentifier) -> Bool { writer != window }
}

/// One window: its own session, restored from and kept in SceneStorage (sidebar, inspector, last destination and
/// stage).
struct ShellRoot: View {
    @SceneStorage("sidebarVisible") private var sidebarVisible = true
    @SceneStorage("inspectorVisible") private var inspectorVisible = true
    @SceneStorage("destination") private var destination = Destination.start.storageValue
    /// Audit 1, S32: the stage too, so a window restored onto a palette opens where it was.
    @SceneStorage("stage") private var stage = Stage.iterate.rawValue

    @Environment(AppServices.self) private var services
    @State private var session = PaletteSession()
    @State private var sidebar = SidebarModel()
    @State private var start = StartModel()
    @State private var topic: TopicModel?
    @State private var library: LibraryModel?
    @State private var image: ImageDoorModel?
    @State private var seed = SeedDoorModel()
    @State private var harmony: HarmonyDoorModel?
    @State private var yourLibrary: YourLibraryModel?
    @State private var wallpapers: WallpapersModel?
    @State private var restored = false
    /// Audit 2, I2: `setUp` has built the window's models.
    @State private var ready = false
    @State private var commandPalette: CommandPaletteModel?
    /// Audit 2, I38: Your library and the wallpapers as the command palette lists them, kept current on every
    /// store change, so ⌘K opens at once with nothing to wait for.
    @State private var commandLists = CommandPaletteLists()
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    /// Where keyboard focus was when the command palette or the shortcuts sheet opened, given back on close.
    @State private var focusMemory = FocusMemory()
    /// Settings' At launch is Last palette and this launch window had none to restore: it opens the newest one.
    @State private var opensNewestPalette = false
    /// At launch applies to the first window only; later windows restore as before.
    @MainActor private static var launched = false

    /// Your library's rename pill (screen 61), or a wallpaper's name being edited (K5); in the toasts' column.
    @ViewBuilder private var renameHint: some View {
        if let m = yourLibrary, m.renaming != nil || m.renamingProject != nil, session.destination == .yourLibrary {
            YourLibraryHintPill(error: m.renameError ?? m.projectError)
        } else if wallpapers?.renamingField == true {
            YourLibraryHintPill(error: nil)
        } else if session.toolbarRenaming {
            // Audit 2, I65: the toolbar's rename is the same field, with the same pill.
            YourLibraryHintPill(error: session.toolbarRenameError)
        }
    }

    var body: some View {
        ShellView(session: session, sidebar: sidebar, start: start, topic: topic, library: library, image: image,
                  seed: seed, harmony: harmony, yourLibrary: yourLibrary, wallpapers: wallpapers, ready: ready)
            .background(WindowChrome(session: session, title: session.windowTitle))
            // Audit 2, I55: dialogs, sheets and their scrims fade in and out (KMotion; instant with Reduce Motion).
            .overlay {
                KAppear(session.newTokenShown) { draft in SystemizeNewTokenDialog(session: session, draft: draft) }
            }
            // Copied, Exported and messages, stacked (at most three), each on its own timer. Audit 2, I40: one
            // bottom column with the rename hint pill (screen 61) under the toasts, so a toast never covers it.
            .overlay(alignment: .bottom) {
                VStack(spacing: KMetrics.Space.x8) {
                    ToastStackView(center: session.toastCenter)
                    renameHint
                }
                .padding(.bottom, ShellView.toastBottom(session))
                // Audit 2, I85: the lift on Apply eases as everything that moves does (instant with Reduce Motion).
                .kAppearMotion(value: ShellView.toastBottom(session))
            }
            .overlay {
                KAppear(session.exportFlow) { flow in ExportFlowDialog(session: session, flow: flow) }
            }
            // Audit 2, I87: the curator's notices, drawn as the other dialogs are.
            .overlay {
                KAppear(session.destination == .curator ? services.curator.notice : nil) { notice in
                    CuratorNoticeDialog(notice: notice) { services.curator.dismissNotice() }
                }
            }
            // K4b: a wallpaper export folder Koppsa can't write to (screen 35's pattern).
            .overlay {
                KAppear(wallpapers?.folderError) { error in
                    WallpaperFolderErrorDialog(error: error, cancel: { wallpapers?.closeFolderError() },
                                               chooseAnother: { wallpapers?.chooseAnotherFolder() })
                }
            }
            // Your library's delete dialog (60), over the whole window.
            .overlay {
                KAppear(yourLibrary?.deleteDialog) { d in
                    if let m = yourLibrary { YourLibraryDeleteDialogView(model: m, dialog: d) }
                }
            }
            .overlay {
                KAppear(yourLibrary?.trashConfirm) { c in
                    if let m = yourLibrary { YourLibraryTrashConfirmView(model: m, confirm: c) }
                }
            }
            // ⌘/ and Help > Keyboard shortcuts (screen 37).
            .overlay {
                KAppear(if: session.shortcutsSheetOpen) {
                    ShortcutsSheetView { session.shortcutsSheetOpen = false }
                }
            }
            // I1: the update sheet (screen 33), from the pill.
            .modifier(UpdateSheetOverlay(session: session, focusMemory: focusMemory))
            // ⌘K and the toolbar's search pill (screen 24).
            .overlay {
                KAppear(commandPalette.flatMap { $0.isOpen ? $0 : nil }) { palette in CommandPaletteView(model: palette) }
            }
            // ⌥⌘L: the Library door. No drawn menu has it, so the window carries it.
            .background {
                Button("Library") { CommandRouter.perform(.library, session: session) }
                    .keyboardShortcut(CommandID.library)
                    .hidden()
                    .accessibilityHidden(true)
            }
            .background {
                WallpaperWindowKeys(session: session, revision: services.wallpaperRevision, writer: services.wallpaperWriter) {
                    Task { await reloadWallpapers() }
                }
            }
            .onChange(of: session.commandPaletteOpen) { _, open in
                if open {
                    focusMemory.remember()
                    openCommandPalette()
                } else {
                    if commandPalette?.isOpen == true { commandPalette?.close() }
                    focusMemory.restore()
                }
            }
            .onChange(of: commandPalette?.isOpen) { _, open in if open == false { session.commandPaletteOpen = false } }
            .onChange(of: session.shortcutsSheetOpen) { _, open in
                if open { focusMemory.remember() } else { focusMemory.restore() }
            }

            // Esc for the whole window: the topmost thing closes first, whatever has focus (EscapeRouter).
            .background {
                EscapeMonitor(handler: { [session, topic, library] in
                    EscapeRouter.escape(session, topic: topic, library: library)
                }, onReturn: { [session] in ReturnRouter.handle(session) })
            }
            .environment(\.escapeLayers, session.escapeLayers)
            .frame(minWidth: KMetrics.Window.minWidth, minHeight: KMetrics.Window.minHeight)
            .focusedSceneValue(\.paletteSession, session)
            .onAppear {
                session.settings = services.settings
                session.updates = services.updates
                services.settings.follow()
                // Registered first: a restored palette already open in another window stays there (H17).
                OpenSessions.shared.register(session)
                restore()
                if WindowOpener.shared.open == nil {
                    WindowOpener.shared.open = { [openWindow] in openWindow(id: WindowOpener.windowGroupID) }
                }
            }
            // Closing the window writes its pending changes.
            .onDisappear { Task { await session.flush() } }
            .onChange(of: session.sidebarVisible) { _, v in sidebarVisible = v }
            .onChange(of: session.inspectorVisible) { _, v in inspectorVisible = v }
            .onChange(of: session.stage) { _, s in stage = s.rawValue }
            .onChange(of: session.destination) { _, d in
                destination = d.storageValue
                Task { await reload() }
            }
            .onChange(of: services.storeRevision) { Task { await reload() } }
            .task { await setUp() }
    }

    /// The window's models, once the services have loaded.
    private func setUp() async {
        KControlKeys.shared.install()
        await services.load()
        if let store = services.store, let naming = services.naming {
            session.attach(.live(store: store, naming: naming))
        }
        if topic == nil, let proposals = services.proposals {
            topic = TopicModel(service: proposals, defaults: services.defaults)
        }
        if library == nil, let catalog = services.catalog, let naming = services.naming {
            library = LibraryModel(catalog: catalog, naming: naming, licence: AppServices.bundledLibraryLicence())
            library?.onStoreChange = { [services] in services.storeChanged() }
        }
        if image == nil, let naming = services.naming {
            image = ImageDoorModel(service: services.extraction, naming: naming, defaults: services.defaults)
        }
        if yourLibrary == nil, let store = services.store {
            let model = YourLibraryModel(store: store)
            model.onStoreChange = { [services] in services.storeChanged() }
            model.wallpapers = services.wallpaperStore
            model.onWallpapersChange = { [services] in services.wallpapersChanged() }
            model.desktopImages = { WallpaperScreens.desktopImages() }
            model.onPaletteDeleted = { [services] id, palette in
                await WallpaperPaletteEvents.paletteDeleted(id, palette: palette, store: services.wallpaperStore)
                services.wallpapersChanged()
            }
            model.onPaletteRestored = { [services, store] id in
                let doc = try? await store.load(id)
                await WallpaperPaletteEvents.paletteRestored(doc, id: id, store: services.wallpaperStore)
                services.wallpapersChanged()
            }
            // F29: store errors in the window's info toast.
            model.onError = { [session] text in session.toastCenter.push(.message(text), kind: .error) }
            yourLibrary = model
        }
        session.yourLibraryModel = yourLibrary
        if wallpapers == nil { wallpapers = makeWallpapers() }
        session.wallpapersModel = wallpapers
        session.imageModel = image
        session.libraryModel = library
        session.topicModel = topic
        if harmony == nil {
            harmony = HarmonyDoorModel(moods: services.topicData.map(HarmonyMood.drawn(from:)) ?? [])
        }
        await yourLibrary?.reload()
        ready = true
        await reload()
        if opensNewestPalette {
            opensNewestPalette = false
            if session.destination == .start, let newest = sidebar.recent.first {
                session.destination = .palette(newest.id)
            }
        }
    }

    private func restore() {
        guard !restored else { return }
        restored = true
        session.sidebarVisible = sidebarVisible
        session.inspectorVisible = inspectorVisible
        session.stage = Stage(storageValue: stage)
        let saved = Destination(storageValue: destination) ?? .start
        guard !Self.launched else {
            session.destination = saved
            return
        }
        // Settings, General, At launch (screen 30).
        Self.launched = true
        let launch = services.settings.atLaunch
        session.destination = AppSettings.launchDestination(launch, restored: saved, mostRecent: nil)
        opensNewestPalette = launch == .lastPalette && session.destination == .start
    }

    private func reload() async {
        sidebar.update(libraryCount: services.libraryCount)
        if let store = services.store {
            await sidebar.reload(from: store)
            session.recentPalettes = await RecentPalette.newest(in: store, count: KoppsaMenus.recentCount)
            commandLists.yourPalettes = await CommandPaletteLists.yourPalettes(in: store)
        }
        // Audit 2, I29: always current (on setUp and every store change), so Your library and Recently deleted
        // show their cards on the first frame instead of empty, then the cards.
        await yourLibrary?.reload()
        await start.reload(store: services.store, catalog: services.catalog, defaults: services.defaults)
        await reloadWallpapers()
    }

    /// K3: this window's Wallpapers.
    private func makeWallpapers() -> WallpapersModel? {
        guard let store = services.store, let wallpaperStore = services.wallpaperStore else { return nil }
        let model = WallpapersModel(store: wallpaperStore, palettes: store, catalog: services.catalog)
        model.fromLibrary = { [services] id in
            guard let factory = services.factory else { throw StoreError.notFound(UUID()) }
            return try await factory.fromLibrary(id: id)
        }
        model.onChange = { [services] in services.wallpapersChanged() }
        model.onAutosaved = { [services, session] in services.wallpapersChanged(by: ObjectIdentifier(session)) }
        model.onError = { [session] text in session.toastCenter.push(.message(text), kind: .error) }
        // K4b: the real displays, desktop picture, folder and settings, only in the app's windows.
        model.outputs.setter = WorkspaceDesktopSetter()
        model.outputs.chooseFolder = WallpaperOutputService.openPanel
        model.outputs.screens = { WallpaperScreens.current() }
        model.outputs.defaults = services.defaults
        model.outputs.workingGamut = { [services] in services.settings.workingGamut == .displayP3 ? .displayP3 : .sRGB }
        model.windowToast = { [session] toast, action in
            session.toastCenter.push(.wallpaper(toast), kind: ShellView.toastKind(toast), action: action)
        }
        return model
    }

    /// K3: the sidebar's count, home's list, and the editor for a wallpaper destination.
    private func reloadWallpapers() async {
        if let store = services.wallpaperStore {
            await sidebar.reload(wallpapers: store)
            commandLists.wallpapers = await CommandPaletteLists.wallpapers(in: store)
        }
        guard let wallpapers else { return }
        await wallpapers.show(session.destination.wallpaperID, display: WallpaperDisplay.mainPixelSize())
        if session.destination.isWallpapers { await wallpapers.reload(session: session) }
    }
}

extension ShellRoot {
    /// Opens the command palette with what it searches now: the actions that can run, Your library, the library's
    /// palettes and collections.
    /// Audit 2, I38: opens at once, on the same key press, from the lists kept current (`commandLists`): no key
    /// typed straight after ⌘K can reach the page behind it.
    fileprivate func openCommandPalette() {
        var sources = CommandPaletteSources(session: session)
        sources.yourPalettes = commandLists.yourPalettes
        // K5a: "Open <name>" for every saved wallpaper.
        sources.wallpapers = commandLists.wallpapers
        if let library {
            let names = CommandPaletteSources.libraryCollections(library)
            sources.libraryPalettes = library.catalog.ids(in: .all).compactMap { id in
                library.item(id).map { .init(id: id, title: $0.name, detail: "Library · \(names[id] ?? "")", hex: $0.hex) }
            }
            sources.collections = library.groups.flatMap { g -> [CommandPaletteSources.Collection] in
                if g.collections.isEmpty {
                    return [.init(id: g.id, title: g.title, detail: "Library · \(g.count) palettes")]
                }
                return g.collections.map { c in
                    .init(id: CommandPaletteSources.collectionID(c.ref), title: LibraryModel.display(c.title),
                          detail: "Library · \(g.title)")
                }
            }
        }
        let model = CommandPaletteModel(sources: sources)
        var env = CommandEnvironment(openAbout: { openWindow(id: AboutCommand.windowID) })
        env.openSettings = { [openSettings] in openSettings() }
        model.perform = { [session, library, services] action in
            // The palette has closed: the command acts on the window, not under the palette.
            session.commandPaletteOpen = false
            CommandRouter.perform(action, session: session, env: env, openLibraryPalette: { id in
                guard let library else { return DoorFailure.report(DoorFailure.open, in: session) }
                Task {
                    if await library.openOrReport(id, factory: services.factory, session: session) {
                        services.storeChanged()
                    }
                }
            }, openCollection: { id in
                guard let library, let ref = CommandPaletteSources.collectionRef(id) else { return }
                session.destination = .library
                Task { await library.select(ref) }
            })
        }
        model.isOpen = true
        commandPalette = model
    }
}

/// Audit 2, I38: the command palette's lists that come from the stores, read when the stores change.
struct CommandPaletteLists {
    var yourPalettes: [CommandPaletteSources.Palette] = []
    var wallpapers: [CommandPaletteSources.Wallpaper] = []

    static func yourPalettes(in store: PaletteStore) async -> [CommandPaletteSources.Palette] {
        await store.list().summaries.sorted { $0.modified > $1.modified }.map {
            .init(id: $0.id.uuidString, title: $0.name, detail: "Your library", hex: $0.hex)
        }
    }

    static func wallpapers(in store: WallpaperStore) async -> [CommandPaletteSources.Wallpaper] {
        await store.list().entries.sorted { $0.edited > $1.edited }.map {
            .init(id: $0.id, name: $0.recipe.name, detail: "\($0.recipe.form.title) wallpaper")
        }
    }
}

/// Audit 2, I54: an animation the shell's column rule lets through.
extension Transaction {
    @Entry var keepsAnimation = false

    static func kept(_ animation: Animation?) -> Transaction {
        var t = Transaction(animation: animation)
        t.keepsAnimation = true
        return t
    }
}
