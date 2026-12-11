import AppKit
import Foundation

/// Audit 1, S11: what Undo and Redo act on in the focused place. The Edit menu (its titles and enabled state),
/// ⌘Z and ⇧⌘Z, the toolbar's buttons and the command router all read this, so each place has one history.
@MainActor struct UndoPlace {
    enum Kind: Hashable, Sendable {
        case paletteEditor, exportSettings, wallpaperEditor, wallpapersHome, yourLibrary, library, image, curator
    }

    let kind: Kind
    /// The action ⌘Z takes back ("Delete wallpaper"); nil when there is nothing to undo.
    let undoName: String?
    let redoName: String?
    let undoAction: Action
    let redoAction: Action

    /// A synchronous place acts at once (the wallpaper editor, the curator, Export settings); the others write to
    /// the store first.
    enum Action {
        case now(@MainActor () -> Void)
        case later(@MainActor () async -> Void)
    }

    init(kind: Kind, undoName: String?, redoName: String?, undo: Action, redo: Action) {
        self.kind = kind
        self.undoName = undoName
        self.redoName = redoName
        undoAction = undo
        redoAction = redo
    }

    /// Undo, finished when this returns.
    func undo() async { await Self.run(undoAction) }
    func redo() async { await Self.run(redoAction) }

    /// From the menu, a key or a button: a synchronous place acts before this returns, the others in a task.
    /// Audit 4, A19: VoiceOver hears which action was taken back or done again ("Undo Delete wallpaper").
    func startUndo() {
        if canUndo { KAnnounce.post(undoTitle) }
        Self.start(undoAction)
    }
    func startRedo() {
        if canRedo { KAnnounce.post(redoTitle) }
        Self.start(redoAction)
    }

    private static func run(_ a: Action) async {
        switch a {
        case .now(let f): f()
        case .later(let f): await f()
        }
    }

    private static func start(_ a: Action) {
        switch a {
        case .now(let f): f()
        case .later(let f): Task { await f() }
        }
    }

    var canUndo: Bool { undoName != nil }
    var canRedo: Bool { redoName != nil }
    /// "Undo Delete wallpaper", or "Undo" when there is nothing to undo.
    var undoTitle: String { Self.title("Undo", undoName) }
    var redoTitle: String { Self.title("Redo", redoName) }

    nonisolated static func title(_ verb: String, _ name: String?) -> String { name.map { "\(verb) \($0)" } ?? verb }

    /// Changes to saved data that are deliberately not undoable: each writes outside Koppsa's own data or is the
    /// confirmed, final end of something.
    nonisolated static let notUndoable = [
        "Export (writing files to disk)",
        "Export again",
        "Set as desktop",
        "Delete permanently (Recently deleted)",
        "Empty Recently deleted",
        "The 30-day purge of Recently deleted",
    ]
}

extension PaletteSession {
    /// The place ⌘Z acts on for this window's destination; nil where nothing has a history (Start, Topic, Seed,
    /// Harmony, Collections): there ⌘Z goes to the text field being edited, if any.
    var undoPlace: UndoPlace? {
        if let editor = wallpaperEditor {
            return UndoPlace(kind: .wallpaperEditor, undoName: editor.undoActionName, redoName: editor.redoActionName,
                             undo: .now { editor.undo() }, redo: .now { editor.redo() })
        }
        switch destination {
        case .wallpapers:
            guard let model = wallpapersModel else { return nil }
            return UndoPlace(kind: .wallpapersHome, undoName: model.homeUndoName, redoName: model.homeRedoName,
                             undo: .later { await model.undoHome() }, redo: .later { await model.redoHome() })
        case .yourLibrary, .recentlyDeleted:
            guard let model = yourLibraryModel else { return nil }
            return UndoPlace(kind: .yourLibrary, undoName: model.undoActionName, redoName: model.redoActionName,
                             undo: .later { await model.undo() }, redo: .later { await model.redo() })
        case .library:
            guard let model = libraryModel else { return nil }
            return UndoPlace(kind: .library, undoName: model.undoActionName, redoName: model.redoActionName,
                             undo: .later { await model.undoHeart() }, redo: .later { await model.redoHeart() })
        case .image:
            guard let model = imageModel else { return nil }
            return UndoPlace(kind: .image, undoName: model.undoActionName, redoName: model.redoActionName,
                             undo: .later { await model.undo() }, redo: .later { await model.redo() })
        case .curator:
            guard let service = curatorService else { return nil }
            return UndoPlace(kind: .curator, undoName: service.undoActionName, redoName: service.redoActionName,
                             undo: .now { service.undoReject() }, redo: .now { service.redoReject() })
        case .palette:
            guard document != nil else { return nil }
            if stage == .export {
                return UndoPlace(kind: .exportSettings, undoName: exportUndoName, redoName: exportRedoName,
                                 undo: .now { [self] in undoExportSettings() }, redo: .now { [self] in redoExportSettings() })
            }
            // Iterate, Apply and Systemize: the palette's own history (roles and tokens are steps in it).
            return UndoPlace(kind: .paletteEditor, undoName: undoActionName, redoName: redoActionName,
                             undo: .later { [self] in await undo() }, redo: .later { [self] in await redo() })
        default:
            return nil
        }
    }
}

extension CommandRouter {
    /// The session the menu acts on: the focused window's, else (a wallpaper popover's panel is key, which is no
    /// window scene) the session of the window the key panel belongs to (audit 1, S11).
    static func menuSession(_ focused: PaletteSession?, registry: OpenSessions = .shared,
                            keyWindow: NSWindow? = NSApp?.keyWindow) -> PaletteSession? {
        if let focused { return focused }
        guard let key = keyWindow else { return nil }
        let owner = key.parent ?? key
        return registry.sessions.first { $0.hostWindow() === owner }
    }

    /// Undo from the menu, ⌘Z or the toolbar: a text field being edited keeps its own text undo (in a popover
    /// too); otherwise the focused place's history.
    static func undo(_ session: PaletteSession?, textFocus: Bool = textHasFocus) {
        if textFocus || session?.undoPlace == nil {
            NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
            return
        }
        guard let place = session?.undoPlace, place.canUndo else { return }
        place.startUndo()
    }

    static func redo(_ session: PaletteSession?, textFocus: Bool = textHasFocus) {
        if textFocus || session?.undoPlace == nil {
            NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
            return
        }
        guard let place = session?.undoPlace, place.canRedo else { return }
        place.startRedo()
    }
}

/// Whether a text field is being edited, observable, so the Edit menu's Undo and Redo are enabled for the field's
/// own text undo while it has focus (in a wallpaper popover too) and follow the place's history otherwise.
@MainActor @Observable final class TextEditingWatch {
    static let shared = TextEditingWatch()
    private(set) var editing = false
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    private init() {
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didUpdateNotification, object: nil,
                                                          queue: .main) { _ in
            MainActor.assumeIsolated {
                let now = CommandRouter.textHasFocus
                if TextEditingWatch.shared.editing != now { TextEditingWatch.shared.editing = now }
            }
        }
    }
}
