import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper

/// What is running: its button shows progress once it has taken longer than 300 ms.
enum WallpaperBusy: Hashable, Sendable { case export, desktop }

/// A wallpaper toast (screen 86): a check or a warning, the line, a mono detail, and one button.
struct WallpaperToast: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case done, problem }
    let kind: Kind
    let title: String
    var detail: String?
    var button: String?
}

/// K4b: Export (⌘E), Export again (⇧⌘E) and Set as desktop, from the editor or home's inspector (doc 10 5.2, 5.4).
extension WallpapersModel {
    typealias Present = (WallpaperToast, (() -> Void)?) -> Void

    /// The wallpaper's file as it is now: the open editor's, else the stored one.
    func currentDocument(_ id: UUID) -> (document: WallpaperDocument, palette: Palette?)? {
        if let editor, editor.recipe.id == id { return (editor.wallpaperDocument, editor.palette) }
        guard let entry = entries.first(where: { $0.id == id }) else { return nil }
        return (entry.document, palette(for: entry.recipe))
    }

    /// Export again needs a folder this wallpaper was exported to.
    func canExportAgain(_ id: UUID) -> Bool {
        currentDocument(id).map { WallpaperOutputService.canExportAgain($0.document) } ?? false
    }

    /// Keeps a record in the wallpaper's file: through the editor (autosaved), or written now.
    ///
    /// Audit 1, S38: an editor open on it in any window takes the record (its autosave writes it with its edits);
    /// otherwise only the record fields change in the stored file, never the recipe from this window's list.
    private func record(_ id: UUID, _ change: (inout WallpaperDocument) -> Void) async {
        let editors = [editor] + OpenSessions.shared.sessions.map { $0.wallpapersModel?.editor }
        if let holder = editors.compactMap({ $0 }).first(where: { $0.recipe.id == id && !$0.closed }) {
            var d = holder.wallpaperDocument
            change(&d)
            holder.exportRecord = d.export
            holder.desktopRecord = d.desktop
            return
        }
        do {
            var d = try await store.load(id).document
            change(&d)
            let export = d.export, desktop = d.desktop
            try await store.change(id) { stored in
                stored.export = export
                stored.desktop = desktop
            }
            await reload()
            onChange()
        } catch {
            onError("Couldn’t save the wallpaper")
        }
    }

    /// Runs one export or Set as desktop at a time in this window. Audit 6, S2: a Set as desktop started while one
    /// runs takes over (`supersedes`); the busy state stays until the latest one ends. An export is never taken over.
    private func run<T>(_ kind: WallpaperBusy, supersedes: Bool = false, _ body: () async -> T) async -> T? {
        if let running, !(supersedes && running == kind) { return nil }
        runToken += 1
        let token = runToken
        setRunning(kind)
        let shown = Task { [weak self] in
            try? await Task.sleep(for: KMetrics.Wallpaper.progressDelay)
            guard !Task.isCancelled, self?.running == kind, self?.runToken == token else { return }
            self?.busy = kind
        }
        let result = await body()
        shown.cancel()
        if runToken == token {
            setRunning(nil)
            busy = nil
        }
        return result
    }

    // MARK: Export

    /// Export (⌘E): the output into the export folder, choosing it the first time. Export again (⇧⌘E) never asks.
    /// `choosing` asks anyway (Choose another folder).
    func export(_ id: UUID, again: Bool = false, choosing: Bool = false, present: @escaping Present) async {
        guard let (document, palette) = currentDocument(id) else { return }
        guard let outcome = await run(.export, {
            await outputs.export(document, palette: palette, again: again, choosing: choosing)
        }) else { return }
        switch outcome {
        case .done(let record, let folder, let files):
            await self.record(id) { $0.export = record }
            let n = files.count
            let outputs = outputs
            windowToast(WallpaperToast(kind: .done, title: "Saved \(n) \(n == 1 ? "image" : "images") to \(folder.lastPathComponent)",
                                       button: "Show in Finder")) { outputs.reveal(files) }
        case .cancelled:
            break
        case .folderError(let e):
            folderError = e
            folderErrorRetry = { [weak self] in
                Task { await self?.export(id, choosing: true, present: present) }
            }
        case .tooLarge(let size):
            tooLarge(id, size, present: present) { [weak self] in
                await self?.export(id, again: again, present: present)
            }
        case .failed(let text):
            present(WallpaperToast(kind: .problem, title: text), nil)
        }
    }

    func closeFolderError() {
        folderError = nil
        folderErrorRetry = nil
    }

    func chooseAnotherFolder() {
        let retry = folderErrorRetry
        closeFolderError()
        retry?()
    }

    /// "That size is too large for this Mac right now", with the largest size that rendered: choosing it makes
    /// that the custom size and runs again.
    private func tooLarge(_ id: UUID, _ size: WallpaperSize?, present: @escaping Present,
                          again: @escaping () async -> Void) {
        let title = "That size is too large for this Mac right now"
        guard let size else {
            present(WallpaperToast(kind: .problem, title: title), nil)
            return
        }
        present(WallpaperToast(kind: .problem, title: title, button: "Use \(WallpaperDisplay.label(size))")) { [weak self] in
            guard let self else { return }
            Task {
                if let editor = self.editor, editor.recipe.id == id {
                    editor.output.target = .custom(width: size.width, height: size.height)
                } else {
                    await self.record(id) { $0.output.target = .custom(width: size.width, height: size.height) }
                }
                await again()
            }
        }
    }

    // MARK: Set as desktop

    /// Set as desktop on every display, or only `display` (the editor's Only this display).
    func setDesktop(_ id: UUID, only display: UInt32? = nil, present: @escaping Present) async {
        guard let (document, palette) = currentDocument(id) else { return }
        guard let outcome = await run(.desktop, supersedes: true, {
            await outputs.setDesktop(document, palette: palette, only: display)
        }) else { return }
        switch outcome {
        case .done(let record, let files, let sizes):
            await self.record(id) { $0.desktop = record }
            let n = files.count
            let outputs = outputs
            present(WallpaperToast(kind: .done, title: "Set as desktop on \(n) \(n == 1 ? "display" : "displays")",
                                   detail: sizes.map(WallpaperDisplay.label).joined(separator: " · "),
                                   button: "Show in Finder")) { outputs.reveal(files) }
        case .refused:
            let outputs = outputs
            present(WallpaperToast(kind: .problem, title: "Couldn’t set the desktop picture",
                                   button: "Open Desktop settings")) { outputs.openURL(WallpaperOutputService.desktopSettings) }
        case .tooLarge:
            // Displays have their own sizes: there is no smaller one to offer.
            present(WallpaperToast(kind: .problem, title: "That size is too large for this Mac right now"), nil)
        case .failed(let text):
            present(WallpaperToast(kind: .problem, title: text), nil)
        case .superseded:
            break
        }
    }
}
