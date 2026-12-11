import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import Observation

/// The four stages of a palette (doc 07 section 7: ⌘1 to ⌘4).
enum Stage: String, CaseIterable, Hashable, Sendable, Codable {
    case iterate, apply, systemize, export

    /// The stage a window kept in its scene storage (audit 1, S32); Iterate when there is none or it is unknown.
    init(storageValue: String) { self = Stage(rawValue: storageValue) ?? .iterate }

    var title: String {
        switch self {
        case .iterate: "Iterate"
        case .apply: "Apply"
        case .systemize: "Systemize"
        case .export: "Export"
        }
    }

    /// The number shown in the stage switcher and used with ⌘.
    var shortcutNumber: Int { (Stage.allCases.firstIndex(of: self) ?? 0) + 1 }
}

/// What the main area shows.
enum Destination: Hashable, Sendable {
    case start
    case topic
    case library
    case image
    case seed
    case harmony
    case yourLibrary
    /// The trash of Your library (no screen draws it; H14a).
    case recentlyDeleted
    /// Curator mode (doc 06 4.12): the palette editor with its queue and dashboard (screen 29), and the
    /// collections editor.
    case curator
    case collections
    case palette(UUID)
    /// Wallpapers home (doc 10 2; screens 85, 89) and one wallpaper's editor (73 to 83).
    case wallpapers
    case wallpaper(UUID)

    var title: String {
        switch self {
        case .start: "Start"
        case .topic: "Topic"
        case .library: "Library"
        case .image: "Image"
        case .seed: "Seed colour"
        case .harmony: "Harmony"
        case .yourLibrary: "Your library"
        case .recentlyDeleted: "Recently deleted"
        case .curator: "Curator"
        case .collections: "Collections"
        case .palette: "Palette"
        case .wallpapers: "Wallpapers"
        case .wallpaper: "Wallpaper"
        }
    }

    var paletteID: UUID? { if case .palette(let id) = self { id } else { nil } }

    var wallpaperID: UUID? { if case .wallpaper(let id) = self { id } else { nil } }

    /// Wallpapers home or a wallpaper's editor.
    var isWallpapers: Bool { self == .wallpapers || wallpaperID != nil }

    /// The value kept in SceneStorage: a name, or "palette:" and the palette ID.
    var storageValue: String {
        switch self {
        case .start: "start"
        case .topic: "topic"
        case .library: "library"
        case .image: "image"
        case .seed: "seed"
        case .harmony: "harmony"
        case .yourLibrary: "yourLibrary"
        case .recentlyDeleted: "recentlyDeleted"
        case .curator: "curator"
        case .collections: "collections"
        case .palette(let id): "palette:\(id.uuidString)"
        case .wallpapers: "wallpapers"
        case .wallpaper(let id): "wallpaper:\(id.uuidString)"
        }
    }

    init?(storageValue: String) {
        switch storageValue {
        case "start": self = .start
        case "topic": self = .topic
        case "library": self = .library
        case "image": self = .image
        case "seed": self = .seed
        case "harmony": self = .harmony
        case "yourLibrary": self = .yourLibrary
        case "recentlyDeleted": self = .recentlyDeleted
        case "curator": self = .curator
        case "collections": self = .collections
        case "wallpapers": self = .wallpapers
        default:
            if storageValue.hasPrefix("wallpaper:") {
                guard let id = UUID(uuidString: String(storageValue.dropFirst("wallpaper:".count))) else { return nil }
                self = .wallpaper(id)
                return
            }
            guard storageValue.hasPrefix("palette:"),
                  let id = UUID(uuidString: String(storageValue.dropFirst("palette:".count))) else { return nil }
            self = .palette(id)
        }
    }
}

/// One window's state (doc 08 section 4): where it is, and the open palette with its document, history, selection
/// and autosave (PaletteSession+Document.swift).
@Observable @MainActor final class PaletteSession {
    var destination: Destination {
        didSet {
            guard destination != oldValue else { return }
            // One palette, one window (H17), and one wallpaper, one window (audit 1, S5): a document open in another
            // window or tab brings that one to the front and selects it instead of opening a second editor.
            if let other = openSessions?.holder(of: destination, except: self) {
                destination = oldValue
                other.bringToFront?()
                return
            }
            // The open palette for Wallpapers (doc 10 6): the palette this window's tab last had open.
            if let id = destination.paletteID { lastPaletteID = id }
            destinationChanged()
        }
    }
    /// The palette this window's tab last had open, kept after leaving it (Wallpapers' "open palette").
    var lastPaletteID: UUID?
    var stage: Stage {
        // E23: the role grid does not come back when the stage is shown again.
        didSet {
            if stage != oldValue { roleShuffleOpen = false }
            // E62: New token belongs to Systemize; leaving the stage closes it.
            if stage != .systemize { newTokenShown = nil }
            // Audit 2, I6: Compare is Iterate's (screen 16); another stage draws its own inspector.
            if stage != .iterate { compareOpen = false }
            // E55: Side by side is Systemize's dark view's.
        }
    }
    var sidebarVisible: Bool
    var inspectorVisible: Bool
    /// Text typed on Start, for the Topic door to run (H4 reads it).
    var pendingTopicText: String?
    /// An image dropped on the window, for the Image door (H6 reads it and starts security-scoped access).
    var pendingImageURL: URL?
    /// A colour picked from the screen in the Image door with no image open, for the Seed colour door (H7 reads it).
    var pendingSeedColor: OKLCH?
    /// Library shuffle (doc 04 7.3): this window's bag, for the collection and filters it was made for.
    var libraryShuffle: LibraryShuffle?
    /// Text for the Library door's search, from the command palette's Find in library (LibraryView reads it).
    var pendingLibraryQuery: String?
    /// The open palette for the Library door's similar view, from Find similar in library (LibraryView reads it).
    var pendingSimilar: SimilarRequest?
    /// B103: a library palette to select in the Library door, from the Curator's "Open kp-0117" (LibraryView reads it).
    var pendingLibraryReveal: String?
    /// The command palette (screen 24) is open over the window.
    var commandPaletteOpen = false
    /// The keyboard shortcuts sheet (screen 37) is open over the window.
    var shortcutsSheetOpen = false
    /// The update sheet (screen 33) is open over the window.
    var updateSheetOpen = false
    /// The app's update check (build plan I1), from AppServices; nil in sessions made without the app.
    var updates: UpdateChecker?
    /// File > Open recent: the newest palettes (KoppsaMenus.recentCount).
    var recentPalettes: [RecentPalette] = []
    /// This window's Your library and Image door, for the menu's Duplicate and Pick from screen.
    @ObservationIgnored weak var yourLibraryModel: YourLibraryModel?
    @ObservationIgnored weak var imageModel: ImageDoorModel?
    /// Audit 1, S23: the drag over this window, so a late file header never brings the drop state back.
    @ObservationIgnored let dropGate = DropPreviewGate()
    /// The Library door, for its ⌘Z (audit 1, S11).
    @ObservationIgnored weak var libraryModel: LibraryModel?
    /// A51: the Topic door, for its actions from the command palette.
    @ObservationIgnored weak var topicModel: TopicModel?
    /// B100: the curator service while its screen shows, for ⌘Z after a Reject.
    @ObservationIgnored weak var curatorService: CuratorService?
    /// K3: this window's Wallpapers (home, the editor), for undo, the keys and flushing.
    @ObservationIgnored weak var wallpapersModel: WallpapersModel?
    /// This session's window, for the wallpaper palette menu's "tab 2".
    @ObservationIgnored var hostWindow: () -> NSWindow? = { nil }
    /// The window's Esc layers (filter popovers, fields being edited), for EscapeRouter.
    @ObservationIgnored let escapeLayers = EscapeLayers()
    /// The windows' registry this session is in (H17: one palette, one window).
    @ObservationIgnored weak var openSessions: OpenSessions?
    /// Brings this session's window or tab to the front.
    @ObservationIgnored var bringToFront: (() -> Void)?
    /// A62: the window is in full screen (WindowChrome follows it), for View's Enter or Exit full screen.
    var isFullScreen = false
    /// A16: the destination's palette file exists but could not be read; MainArea says so.
    internal(set) var openFailed: UUID?

    // MARK: The open palette (H8a)

    /// The store, naming and autosaver maker, once the services are loaded.
    @ObservationIgnored var environment: Environment?
    /// Fresh shuffle seeds; tests set their own.
    @ObservationIgnored var seedSource: () -> UInt64 = { UInt64.random(in: 0 ... .max) }
    /// The palette as saved in the document (committed changes).
    internal(set) var document: PaletteDocument? { didSet { syncToneMenu() } }
    /// Audit 2, I32: the open palette's origin photo (PaletteSession+Document).
    internal(set) var originPhoto: OriginPhoto?
    /// The live preview of a drag, shown instead of the document's palette until it is committed.
    internal(set) var previewPalette: Palette?
    internal(set) var history: HistoryLog?
    /// Selected tones, in the order they were selected.
    internal(set) var selection: [UUID] = [] {
        didSet {
            // Audit 1, S13: tone by tone stays open only while exactly one tone is selected, whatever set it.
            if selection.count != 1, toneByTone { toneByTone = false }
            syncToneMenu()
        }
    }
    /// What the menu bar needs from the tone selection. It changes only when what the menus show changes, so a
    /// click from one tone to another like it does not rebuild the menus.
    struct ToneMenuState: Equatable, Sendable {
        var hasSelection = false
        var hasSingle = false
        /// Why Split into two is off (D52); nil when it is on.
        var splitReason: String? = "Select one tone to split it"
    }
    private(set) var toneMenu = ToneMenuState()

    private func syncToneMenu() {
        let state = ToneMenuState(hasSelection: !selection.isEmpty, hasSingle: singleSelection != nil,
                                  splitReason: splitUnavailableReason(singleSelection))
        if toneMenu != state { toneMenu = state }
    }
    /// Iterate shows the tone-by-tone layout (screen 14: the alternatives and the tone in use) for the one selected
    /// tone. It opens only on purpose (double-click a card, Return, the card's menu, View > Tone by tone or the
    /// command palette); selecting a tone keeps the cards, ruler, colour map and dials.
    internal(set) var toneByTone = false
    /// The colour map's view in this window: Chroma or Light.
    var colourMapView: ColourMapGeometry.View = .chroma
    internal(set) var saveState: SaveState = .saved
    /// Saves finished and changes applied, for the toolbar and tests.
    internal(set) var saveCount = 0
    internal(set) var changeCount = 0
    /// Audit 2, I64: a field outside the page (an inspector's name) was committed: the page takes the keys back, as
    /// Library, Your library and Seed hand focus back after Return.
    private(set) var pageKeysRequest = 0
    func returnKeysToPage() { pageKeysRequest += 1 }
    /// Audit 2, I65: the toolbar's rename field is open; the window shows screen 61's hint pill under it, with a
    /// refusal in the pill (as Your library's rename does).
    var toolbarRenaming = false
    var toolbarRenameError: String?
    /// "Keep mood while shuffling" (doc 07 6.3: on by default) and the shuffle strength (0.35).
    var keepMoodWhileShuffling = true
    var shuffleStrength = Shuffle.defaultStrength

    @ObservationIgnored var saver: AutosaveHandle?
    @ObservationIgnored var openID: UUID?
    /// The parent for the next change: the loaded cursor until the first change is noted, then nil (the change
    /// before it in the autosaver's queue).
    @ObservationIgnored var nextParent: UUID?
    @ObservationIgnored var transition: Task<Void, Never>?
    @ObservationIgnored var notes: Task<Void, Never>?
    @ObservationIgnored var listener: Task<Void, Never>?
    /// True while changes are on their way to the autosaver.
    @ObservationIgnored var noting = false
    /// The Mood dial being turned (H8b): which dial, and the value the pointer, wheel or keys ask for.
    @ObservationIgnored var dialRun: DialRun?
    /// The selected tone's colour when it was selected (screen 14's "before" swatch).
    internal(set) var selectionBefore: OKLCH?
    /// The alternative being previewed, as an index into `alternativeList`.
    internal(set) var alternativeIndex: Int?
    /// The window's toasts (Copied, Exported, messages), each leaving on its own timer.
    @ObservationIgnored let toastCenter = ToastCenter()
    /// What was copied last, for the Copied toast (screen 58); cleared by the next action or after 4 s.
    internal(set) var copied: CopiedNote? {
        get {
            toastCenter.toasts.last { if case .copied = $0.content { true } else { false } }
                .flatMap { if case .copied(let n) = $0.content { n } else { nil } }
        }
        set {
            if let newValue { toastCenter.push(.copied(newValue), kind: .success) }
            else { toastCenter.dismissAll { if case .copied = $0 { true } else { false } } }
        }
    }
    /// When the last save finished.
    internal(set) var lastSaved: Date?
    /// Where copies go; tests use their own pasteboard.
    @ObservationIgnored var pasteboard: NSPasteboard = .general
    @ObservationIgnored var alternativesCache: AlternativesCache?
    /// What's missing (screen 15): open or not, and the suggestion tried in place.
    internal(set) var whatsMissingOpen = false
    internal(set) var missingTryIndex: Int?
    /// Split (screen 57): the tone being split and the mode, while its preview shows.
    internal(set) var splitState: SplitState?

    // MARK: History and branches (H10)

    /// The history panel (screen 26) in the inspector, its filter, and the record being previewed.
    internal(set) var historyOpen = false
    var historyFilter: HistoryFilter = .all
    internal(set) var historyPreviewID: UUID?
    /// Compare (screen 16) in the main area.
    internal(set) var compareOpen = false
    /// Changes handed to the autosaver that the loaded history does not have yet.
    internal(set) var pendingRecords = false
    /// A shuffle among those pending changes (Previous shuffle can go back past it).
    @ObservationIgnored var pendingShuffle = false
    /// The cursor was moved and its save has not been read back yet: a save event must not put the old one back.
    @ObservationIgnored var cursorMovePending = false
    /// Parent record to the child the cursor last came from or went to, so redo follows it.
    @ObservationIgnored var visitedChild: [UUID: UUID] = [:] { didSet { visitedRevision &+= 1 } }
    /// Counts changes to visitedChild: the history panel's line follows it.
    @ObservationIgnored var visitedRevision = 0
    /// Branch renames and Make main (Group 7A) change no history record: ⌘Z and ⇧⌘Z undo and redo them from these,
    /// while the history has not moved since.
    @ObservationIgnored var branchUndo: [BranchEdit] = []
    @ObservationIgnored var branchRedo: [BranchEdit] = []
    /// Audit 6, S1: the loaded history's states (checkpoints and the states used last), updated off the main actor.
    @ObservationIgnored var historyStates: HistoryStates?
    /// What the history panel, the undo names, the branches and Compare show of each record, worked out off the
    /// main actor.
    internal(set) var historyFacts: [UUID: HistoryStepFacts] = [:]
    /// Audit 6, S7: the history panel's line in words, worked out off the main actor.
    internal(set) var historyRows: HistoryRows?
    @ObservationIgnored var historyRowsPending: HistoryRows.Key?
    @ObservationIgnored var historyShape: HistoryShape?
    @ObservationIgnored var historyFactsPending: Set<UUID> = []
    /// The panel's entries for one line, filter and marks.
    @ObservationIgnored var historyPanelMemo: (key: HistoryPanelMemo, entries: [HistoryEntry])?
    @ObservationIgnored var toneNamesMemo: (palette: Palette?, names: [UUID: String])?
    /// The record a preview waits for while its state is replayed.
    @ObservationIgnored var historyPreviewWanted: UUID?
    /// History work under way off the main actor.
    @ObservationIgnored var historyWork: [Task<HistoryWorkResult, Never>] = []
    @ObservationIgnored var historyRefresh: Task<Void, Never>?
    /// The last change noted, named, until its record is in the history (audit 1, S11).
    var pendingChangeName: String?
    /// The palette at the last note: what the next change is named against.
    @ObservationIgnored var lastNotedPalette: Palette?

    // MARK: Apply (H11)

    /// Page or App (screens 17 and 62), and the light or dark preview (D).
    var applyPreview: ApplyPreviewKind = .page
    var applyDark = false
    /// The App preview's Density (screen 62, E17): Comfortable as drawn, or Compact.
    var applyCompact = false
    /// Role shuffle (screen 18) in the main area.
    internal(set) var roleShuffleOpen = false
    /// Audit 2, I62: the role shuffle card the arrows have chosen (0, Current, when the grid opens).
    internal(set) var roleShuffleSelected = 0
    /// Audit 2, I85: the role bar's height as laid out, so the toasts can sit above it on Apply.
    var roleBarHeight: CGFloat = 0
    /// The seed the grid's other mappings are ordered by (Shuffle again draws a new one).
    internal(set) var roleShuffleSeed: UInt64 = 0
    /// Rendered role-shuffle thumbnails for one palette state and mode, and how many were rendered (for tests).
    @ObservationIgnored var roleThumbnailCache: (state: RoleThumbnailState?, images: [RoleThumbnailKey: NSImage]) = (nil, [:])
    @ObservationIgnored var roleThumbnailRenders = 0

    // MARK: Systemize (H12a)

    /// The ramp step, token or ramp the inspector shows (screens 19 and 66).
    var systemizeSelection: SystemizeSelection?
    /// Audit 2, I63: the token shown before a step or ramp was chosen (Esc goes back to it).
    @ObservationIgnored var systemizeTokenBefore: String?
    /// The mode the token inspector reads (the Light or Dark card, or the column of the cell clicked).
    var systemizeMode: TokenMode = .light
    /// A step's colour while its ruler is dragged: shown, not recorded.
    var tokenPreview: TokenSystem?
    /// Screen 38's dark view (D, or its Light and Dark segments).
    var systemizeDark = false
    /// Screen 38's third view (E55): the light and dark page previews side by side, over the dark view.
    var systemizeSideBySide = false
    /// Export (H13a): the setup shown, nil until the first change (then the palette's preset is used).
    var exportStored: ExportState? {
        // Audit 1, S12: each palette's export setup is kept for the session, so leaving the palette keeps it.
        didSet { if let id = document?.id, let s = exportStored { exportDrafts[id] = s } }
    }
    @ObservationIgnored var exportDrafts: [UUID: ExportState] = [:]
    /// Export settings' history per palette (audit 1, S11), kept for the session.
    var exportUndo: [UUID: [ExportSettingsStep]] = [:]
    var exportRedo: [UUID: [ExportSettingsStep]] = [:]
    /// Preset writes, in order.
    @ObservationIgnored var exportTask: Task<String?, Never>?
    /// Export's dialogs (H13b): the overwrite check (screen 22), done (28) or the folder error (35).
    internal(set) var exportFlow: ExportFlow?
    /// Audit 2, I18: an export (Export, Export again, Replace, Keep both, a folder chosen again) is running; another
    /// waits for it to end instead of writing twice.
    internal(set) var isExporting = false
    /// Export again's quiet confirmation, shown where the window is; cleared by the next action or after 4 s.
    internal(set) var exportToast: ExportToast? {
        get {
            toastCenter.toasts.last { if case .exported = $0.content { true } else { false } }
                .flatMap { if case .exported(let t) = $0.content { t } else { nil } }
        }
        set {
            if let newValue { toastCenter.push(.exported(newValue), kind: .success) }
            else { toastCenter.dismissAll { if case .exported = $0 { true } else { false } } }
        }
    }
    /// A message under the Export button, in the hint style (a file changed before the write, a refused write).
    internal(set) var exportMessage: String?
    /// The folder chooser (NSOpenPanel, folders only), starting in a folder; tests answer it themselves.
    @ObservationIgnored var chooseFolder: @MainActor (URL?) -> URL? = PaletteSession.openFolderPanel
    /// Show in Finder; tests record the files instead.
    @ObservationIgnored var revealInFinder: @MainActor ([URL]) -> Void = { NSWorkspace.shared.activateFileViewerSelecting($0) }
    /// Screen 67's form while it is open.
    var newTokenShown: SystemizeNewToken?
    /// The app's settings; the window sets the shared ones, tests their own.
    @ObservationIgnored var settings = AppSettings(defaults: AppSettings.isolatedDefaults())

    init(destination: Destination = .start, stage: Stage = .iterate, sidebarVisible: Bool = true,
         inspectorVisible: Bool = true) {
        self.destination = destination
        self.stage = stage
        self.sidebarVisible = sidebarVisible
        self.inspectorVisible = inspectorVisible
    }

    /// Stages belong to an open palette: the switcher and ⌘1 to ⌘4 work only there.
    var canChangeStage: Bool { destination.paletteID != nil }
    var showsStageSwitcher: Bool { canChangeStage }

    /// Switches to a stage when a palette is open; returns whether it did.
    @discardableResult func show(_ stage: Stage) -> Bool {
        guard canChangeStage else { return false }
        self.stage = stage
        return true
    }

    func toggleSidebar() { sidebarVisible.toggle() }
    func toggleInspector() { inspectorVisible.toggle() }
}
