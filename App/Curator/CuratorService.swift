import AppKit
import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaTopic
import Observation

/// Curator mode (doc 04 9 and 10, doc 08 9.1): a hidden launch setting, the repo checkout it writes into, the
/// intake queue of drafts, the dashboard and the collections editor.
///
/// Turned on with `defaults write de.vissor.koppsa curatorMode -bool true`; never shown in menus or Settings. The
/// first time it is used the app asks for the repo folder with an open panel and keeps it as a security-scoped
/// bookmark. The app writes only inside library/ of that checkout; committing and pushing stay with Visar: the app
/// never runs git.
@Observable @MainActor final class CuratorService {
    static let modeKey = "curatorMode"
    static let repoKey = "curatorRepoBookmark"
    static let missingPalettesMessage = "The folder needs library/palettes."
    static let curatorName = "visar"

    enum RepoCheck: Sendable, Hashable { case ok, missingPalettes }
    /// A queue row's dot (screen 29): a hard rule fails, ready with warnings, ready.
    enum QueueState: Sendable, Hashable { case notReady, warnings, ready }

    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let store: CuratorDraftStore
    @ObservationIgnored let extraction: ExtractionService
    /// The checkout in use, with its security scope started.
    private(set) var repo: URL?
    /// The checkout's library folder, read live from the repo files.
    private(set) var library: CuratorLibrary?
    private(set) var libraryVersion: String?
    /// Audit 2, I48: the library is being read in the background; the page and its inspector keep their places.
    private(set) var loadingLibrary = false
    @ObservationIgnored private var libraryRead = 0
    private(set) var drafts: [CuratorDraft]
    private(set) var selectedID: UUID?
    /// A coverage word clicked in the dashboard: the queue shows only drafts with that tag.
    private(set) var filter: CuratorFilter?
    private(set) var importing = false
    /// The last Publish batch check, shown until dismissed.
    var publishResult: CuratorPublishResult?
    /// B93: an id was taken by the time of Accept, so the palette was written under another; shown until dismissed.
    var idNotice: String?
    /// B104: what Merge did, or why it could not; shown until dismissed.
    var mergeNotice: String?
    /// B100: rejected drafts, newest last, with where they stood in the queue; ⌘Z puts the last one back.
    private(set) var rejected: [(draft: CuratorDraft, index: Int)] = []
    /// Drafts ⌘Z brought back, for ⇧⌘Z (audit 1, S11).
    private(set) var unrejected: [UUID] = []
    /// B100, B111: a sentence for the window's info toast (set by the curator screens).
    @ObservationIgnored var onNotice: (String) -> Void = { _ in }
    /// Audit 2, I66: a failure, said in the error toast.
    @ObservationIgnored var onError: (String) -> Void = { _ in }

    @ObservationIgnored private var accessing: URL?
    @ObservationIgnored private var editors: [UUID: CuratorEditor] = [:]
    @ObservationIgnored private var issueCache: [UUID: (file: PaletteFile, issues: [LibraryIssue])] = [:]
    @ObservationIgnored private var reportCache: (files: [PaletteFile], report: LibraryReport)?

    init(defaults: UserDefaults = .standard, draftsFolder: URL?, extraction: ExtractionService = ExtractionService()) {
        self.defaults = defaults
        store = CuratorDraftStore(folder: draftsFolder)
        self.extraction = extraction
        drafts = store.load()
        selectedID = drafts.first?.id
    }

    /// Read on every use, so the setting needs no relaunch.
    var isOn: Bool { defaults.bool(forKey: Self.modeKey) }

    // MARK: Repo folder

    /// A checkout must hold the folder library/palettes.
    nonisolated static func check(_ url: URL) -> RepoCheck {
        var isFolder: ObjCBool = false
        let path = url.appendingPathComponent("library/palettes").path
        return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
            ? .ok : .missingPalettes
    }

    /// Uses the folder when it passes the check and keeps it as a bookmark; a refused folder changes nothing.
    @discardableResult func setRepo(_ url: URL) -> RepoCheck {
        let result = Self.check(url)
        guard result == .ok else { return result }
        use(url)
        if let data = try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil,
                                             relativeTo: nil) {
            defaults.set(data, forKey: Self.repoKey)
        }
        reloadLibrary()
        return .ok
    }

    /// The folder from the stored bookmark, when it still resolves and passes the check.
    @discardableResult func restoreRepo(background: Bool = false) -> URL? {
        if let repo { return repo }
        guard let data = defaults.data(forKey: Self.repoKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        use(url)
        guard Self.check(url) == .ok else {
            stopAccessing()
            repo = nil
            return nil
        }
        if stale { setRepo(url) } else if background { reloadLibraryInBackground() } else { reloadLibrary() }
        return url
    }

    /// The repo folder: the bookmark, or else the open panel, asked again with the short line while the chosen folder
    /// has no library/palettes. Nil when the panel is cancelled.
    func ensureRepo() -> URL? {
        if let url = restoreRepo() { return url }
        guard !AppServices.isTesting else { return nil }
        var message = "Choose the Koppsa repo checkout."
        while true {
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.allowsMultipleSelection = false
            panel.prompt = "Choose"
            panel.message = message
            guard panel.runModal() == .OK, let url = panel.url else { return nil }
            if setRepo(url) == .ok { return url }
            message = Self.missingPalettesMessage
        }
    }

    private func use(_ url: URL) {
        stopAccessing()
        if url.startAccessingSecurityScopedResource() { accessing = url }
        repo = url
    }

    private func stopAccessing() {
        accessing?.stopAccessingSecurityScopedResource()
        accessing = nil
    }

    /// Reads the checkout's library folder again (after Accept, or when the curator screen opens).
    func reloadLibrary() {
        guard let repo else { return }
        libraryRead += 1
        loadingLibrary = false
        apply(Self.readLibrary(repo))
    }

    /// Audit 2, I48: the same read off the main thread (opening the page, the launch). What shows stays until it is
    /// read; a later read wins.
    @discardableResult func reloadLibraryInBackground() -> Task<Void, Never>? {
        guard let repo else { return nil }
        libraryRead += 1
        let read = libraryRead
        loadingLibrary = true
        return Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) { Self.readLibrary(repo) }.value
            guard read == libraryRead else { return }
            loadingLibrary = false
            apply(result)
        }
    }

    struct LibraryRead: Sendable {
        let library: CuratorLibrary?
        let version: String?
    }

    nonisolated static func readLibrary(_ repo: URL) -> LibraryRead {
        var library: CuratorLibrary?
        do {
            library = try CuratorLibrary.load(root: repo)
        } catch {
            CuratorDraftStore.log.error("Repo library unreadable: \(String(describing: error), privacy: .public)")
        }
        let version = try? String(contentsOf: repo.appendingPathComponent("library/VERSION"), encoding: .utf8)
        return LibraryRead(library: library, version: version?.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func apply(_ read: LibraryRead) {
        library = read.library
        libraryVersion = read.version
        issueCache = [:]
        reportCache = nil
        assignIDs()
    }

    /// Audit 2, I48: opening Curator or Collections. A known repo is read again in the background; else the bookmark,
    /// else the folder panel.
    func openPage() {
        if repo != nil { reloadLibraryInBackground() }
        else if restoreRepo(background: true) == nil { _ = ensureRepo() }
    }

    /// The prompt in place of the editor while there is no library to write into (B86, B110).
    var needsRepo: Bool { library == nil && !loadingLibrary }
    var repoPromptText: String {
        repo == nil ? "Choose the Koppsa repo checkout. Koppsa writes only inside its library folder."
            : "The library folder of this checkout couldn’t be read. Choose the checkout again."
    }

    /// The Choose folder button: the open panel again. True when a library is now in use.
    @discardableResult func chooseRepo() -> Bool {
        if repo != nil, library == nil { stopAccessing(); repo = nil }
        return ensureRepo() != nil && library != nil
    }

    /// The header pill (screen 29, drawn as "Library 1.5 in progress"): library/VERSION of the repo with the suffix.
    var pillTitle: String { "Library \(libraryVersion ?? "") in progress" }

    /// The highest id among the palettes and the retired ids, plus one (doc 08 9.1).
    nonisolated static func nextID(palettes: [String: PaletteFile], retiredIDs: Set<String>) -> String {
        format(nextNumber(palettes: palettes, retiredIDs: retiredIDs))
    }

    nonisolated static func nextNumber(palettes: [String: PaletteFile], retiredIDs: Set<String>) -> Int {
        let ids = palettes.values.map(\.id) + Array(retiredIDs)
        return (ids.compactMap { id -> Int? in id.hasPrefix("kp-") ? Int(id.dropFirst(3)) : nil }.max() ?? 0) + 1
    }

    nonisolated static func format(_ n: Int) -> String { String(format: "kp-%04d", n) }

    // MARK: Drafts

    func draft(_ id: UUID) -> CuratorDraft? { drafts.first { $0.id == id } }
    var selected: CuratorDraft? { selectedID.flatMap(draft) }

    /// A new draft at the end of the queue, selected when nothing is. The accent marker starts on the engine's
    /// accent tone.
    @discardableResult func add(palette: Palette, name: String, documentID: UUID? = nil, imageName: String? = nil,
                                accentToneID: UUID? = nil) -> CuratorDraft {
        var accent = accentToneID
        if accent == nil, case .tone(let id) = Roles.automatic(for: palette).accent { accent = id }
        var draft = CuratorDraft(order: (drafts.map(\.order).max() ?? 0) + 1, palette: palette,
                                 documentID: documentID, imageName: imageName, name: name, accentToneID: accent)
        draft.paletteID = library.map { _ in Self.format(nextFreeNumber()) }
        drafts.append(draft)
        store.save(draft)
        if selectedID == nil { selectedID = draft.id }
        return draft
    }

    /// Replaces a draft and writes it.
    func update(_ draft: CuratorDraft) {
        guard let i = drafts.firstIndex(where: { $0.id == draft.id }), drafts[i] != draft else { return }
        drafts[i] = draft
        store.save(draft)
    }

    /// "Send to curator" on an open palette: a new draft, or the palette's draft updated with its colours now.
    @discardableResult func send(palette: Palette, name: String, documentID: UUID, accentToneID: UUID?) -> CuratorDraft {
        if var existing = drafts.first(where: { $0.documentID == documentID }) {
            existing.palette = palette
            if let accentToneID, palette.tones.contains(where: { $0.id == accentToneID }) {
                existing.accentToneID = existing.accentToneID.flatMap { id in palette.tones.contains { $0.id == id } ? id : nil }
                    ?? accentToneID
            }
            update(existing)
            selectedID = existing.id
            return existing
        }
        let draft = add(palette: palette, name: name, documentID: documentID, accentToneID: accentToneID)
        selectedID = draft.id
        return draft
    }

    func select(_ id: UUID) {
        guard draft(id) != nil else { return }
        selectedID = id
    }

    /// The queue as shown: every draft, or those with the dashboard's filter word.
    var visibleDrafts: [CuratorDraft] {
        guard let filter else { return drafts }
        return drafts.filter { CuratorEditor.values($0.tags, filter.facet).contains(filter.word) }
    }

    func toggleFilter(_ facet: Facet, _ word: String) {
        let f = CuratorFilter(facet: facet, word: word)
        filter = filter == f ? nil : f
        keepSelectionVisible()
    }

    func clearFilter() {
        filter = nil
        keepSelectionVisible()
    }

    /// Audit 2, I49: the editor shows a draft the queue lists: the first one shown when the selected one is filtered
    /// out, none when the filter shows none.
    private func keepSelectionVisible() {
        let list = visibleDrafts
        if !list.contains(where: { $0.id == selectedID }) { selectedID = list.first?.id }
    }

    /// ↑ and ↓: the previous or next draft in the queue, stopping at the ends.
    func moveSelection(by step: Int) {
        let list = visibleDrafts
        guard !list.isEmpty else { return }
        guard let i = list.firstIndex(where: { $0.id == selectedID }) else { selectedID = list[0].id; return }
        selectedID = list[max(0, min(list.count - 1, i + step))].id
    }

    /// Skip: the next draft, round to the first after the last; the draft stays in the queue.
    func skip() {
        let list = visibleDrafts
        guard !list.isEmpty else { return }
        let i = list.firstIndex { $0.id == selectedID } ?? -1
        selectedID = list[(i + 1) % list.count].id
    }

    /// Reject (Delete): the draft leaves the queue; nothing is written to the repo.
    /// B100: Delete or Reject: the draft leaves the queue at once, no confirm, and the toast says ⌘Z brings it back.
    /// Audit 1, S9: its file goes to the hidden trash (drafts/.rejected), kept 30 days, never deleted at once. ⌘Z
    /// brings it back in this session; Recently deleted does not list drafts, so after a relaunch it stays there
    /// until the purge.
    @discardableResult func reject() -> CuratorDraft? {
        guard let id = selectedID, let index = drafts.firstIndex(where: { $0.id == id }) else { return nil }
        let draft = drafts[index]
        store.trash(draft)
        remove(id)
        unrejected = []
        rejected.append((draft, index))
        onNotice(Self.rejectedText(draft.name))
        return draft
    }

    nonisolated static func rejectedText(_ name: String) -> String {
        "Rejected \(name.isEmpty ? "the draft" : name). \u{2318}Z brings it back."
    }

    var canUndoReject: Bool { !rejected.isEmpty }
    var canRedoReject: Bool { !unrejected.isEmpty }
    /// "Undo Reject draft" (audit 1, S11).
    var undoActionName: String? { canUndoReject ? "Reject draft" : nil }
    var redoActionName: String? { canRedoReject ? "Reject draft" : nil }

    /// ⇧⌘Z on the curator screen: the draft ⌘Z brought back is rejected again.
    @discardableResult func redoReject() -> Bool {
        guard let id = unrejected.popLast(), drafts.contains(where: { $0.id == id }) else { return false }
        let keep = unrejected
        selectedID = id
        reject()
        unrejected = keep
        return true
    }

    /// B100: ⌘Z on the curator screen: the last rejected draft back where it was, selected, its file written again.
    @discardableResult func undoReject() -> Bool {
        guard let last = rejected.popLast() else { return false }
        drafts.insert(last.draft, at: min(last.index, drafts.count))
        store.restore(last.draft)
        unrejected.append(last.draft.id)
        selectedID = last.draft.id
        return true
    }

    /// Accept (Return): writes library/palettes/kp-NNNN.json with PaletteFileWriter under the id the draft shows, reads
    /// the library again and moves to the next draft. Nil, writing nothing, while a hard rule fails.
    @discardableResult func accept(today: String = CuratorEditor.today()) throws -> URL? {
        guard let id = selectedID else { return nil }
        return try accept(id, today: today)
    }

    /// B93: the id shown is the id written. When it was taken in the meantime (another accept, a file that appeared),
    /// the next free id is used and idNotice names both.
    @discardableResult func accept(_ id: UUID, today: String) throws -> URL? {
        guard let editor = editor(for: id), editor.canAccept, let library, var draft = draft(id) else { return nil }
        if let shown = draft.paletteID, isTaken(shown) {
            let next = Self.format(nextFreeNumber(excluding: id))
            idNotice = "\(shown) was taken, so \(draft.name) was written as \(next)."
            draft.paletteID = next
            update(draft)
        } else if draft.paletteID == nil {
            draft.paletteID = Self.format(nextFreeNumber(excluding: id))
            update(draft)
        }
        let url = library.palettesFolder.appendingPathComponent(editor.fileName)
        // Never over an existing file (isTaken checked the folder).
        guard !FileManager.default.fileExists(atPath: url.path) else { throw CocoaError(.fileWriteFileExists) }
        try PaletteFileWriter.encode(editor.file(added: today)).write(to: url, options: .atomic)
        remove(id)
        reloadLibrary()
        onNotice(Self.markedReadyText(draft.name))
        return url
    }

    /// An id the library has (a palette or a retired id) or a file in library/palettes already holds.
    func isTaken(_ paletteID: String) -> Bool {
        guard let library else { return false }
        return library.palettes.values.contains { $0.id == paletteID } || library.retiredIDs.contains(paletteID)
            || FileManager.default.fileExists(atPath: library.palettesFolder.appendingPathComponent(paletteID + ".json").path)
    }

    /// The next id nothing holds: after the library's palettes and retired ids, and after every id given to a draft.
    func nextFreeNumber(excluding draftID: UUID? = nil) -> Int {
        let given = drafts.filter { $0.id != draftID }.compactMap { $0.paletteID.flatMap(Self.number) }
        var n = max(library?.nextNumber ?? 1, (given.max() ?? 0) + 1)
        while isTaken(Self.format(n)) { n += 1 }
        return n
    }

    nonisolated static func number(_ id: String) -> Int? { id.hasPrefix("kp-") ? Int(id.dropFirst(3)) : nil }

    /// Drafts that entered the queue before the library was read get their ids now, in queue order.
    private func assignIDs() {
        guard library != nil else { return }
        for d in drafts where d.paletteID == nil {
            var d = d
            d.paletteID = Self.format(nextFreeNumber(excluding: d.id))
            update(d)
        }
    }

    private func remove(_ id: UUID) {
        let list = visibleDrafts
        let i = list.firstIndex { $0.id == id }
        drafts.removeAll { $0.id == id }
        editors[id] = nil
        issueCache[id] = nil
        store.remove(id)
        guard selectedID == id else { return }
        let rest = visibleDrafts
        if let i, !rest.isEmpty { selectedID = rest[min(i, rest.count - 1)].id } else { selectedID = drafts.first?.id }
    }

    /// The id a draft was given when it entered the queue (screen 29 lists it beside the name).
    func queueID(of draft: CuratorDraft) -> String {
        self.draft(draft.id)?.paletteID ?? draft.paletteID ?? ""
    }

    /// Audit 2, I49: with a filter, the counts are of the drafts shown.
    var queueTitle: String {
        guard filter != nil else { return "\(readyCount) ready of \(drafts.count)" }
        let shown = visibleDrafts
        return "\(shown.filter { state(of: $0) != .notReady }.count) ready of \(shown.count)"
    }
    var readyCount: Int { drafts.filter { state(of: $0) != .notReady }.count }

    func state(of draft: CuratorDraft) -> QueueState {
        let issues = issues(for: draft)
        if issues.contains(where: { !$0.isWarning }) { return .notReady }
        return issues.isEmpty ? .ready : .warnings
    }

    // MARK: Editor and checks

    var editor: CuratorEditor? { selectedID.flatMap(editor(for:)) }

    func editor(for id: UUID) -> CuratorEditor? {
        guard library != nil, draft(id) != nil else { return nil }
        if let e = editors[id] { return e }
        guard let e = CuratorEditor(service: self, draftID: id) else { return nil }
        editors[id] = e
        return e
    }

    /// The draft's issues from LibraryValidator, against the library only (one pass, doc 04 8).
    func issues(for draft: CuratorDraft) -> [LibraryIssue] {
        guard let library else { return [] }
        // A shown id taken meanwhile is replaced on Accept, so it is not held against the draft here.
        let id = draft.paletteID.flatMap { isTaken($0) ? nil : $0 } ?? library.nextID
        let file = CuratorEditor.file(for: draft, id: id, added: CuratorEditor.today())
        if let c = issueCache[draft.id], c.file == file { return c.issues }
        let issues = LibraryValidator.validate(draft: file, fileName: id + ".json", against: library.prepared)
        issueCache[draft.id] = (file, issues)
        return issues
    }

    // MARK: Import (doc 04 10.2)

    /// Dropped images waiting for the running import.
    @ObservationIgnored private var importQueue: [URL] = []

    /// One image of an import: a request stopped from outside is tried again, never skipped (audit 1, S17).
    private func extractRetrying(_ file: URL) async throws -> ExtractionResult {
        var attempts = 0
        while true {
            do {
                return try await extraction.extract(url: file, toneCount: ImageDoorModel.defaultToneCount,
                                                    caller: "curator import")
            } catch is CancellationError where attempts < 3 && !Task.isCancelled {
                attempts += 1
            }
        }
    }

    /// Import drafts and dropping on the queue: every image (and every image directly inside a folder) is extracted
    /// with the default options into a draft named after its file. Images stay where they are. Returns how many
    /// drafts were added.
    /// Audit 1, S17: a drop while an import runs joins it (its images are read after the ones already waiting);
    /// that call returns 0 and the running one counts them.
    @discardableResult func importImages(_ urls: [URL]) async -> Int {
        importQueue += urls
        guard !importing else { return 0 }
        importing = true
        defer { importing = false }
        var added = 0, failed = 0, images = 0
        while !importQueue.isEmpty {
            let url = importQueue.removeFirst()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var isFolder: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
            let files = isFolder.boolValue
                ? ((try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? [])
                    .filter(ImageDrop.accepts).sorted { $0.lastPathComponent < $1.lastPathComponent }
                : (ImageDrop.accepts(url) ? [url] : [])
            images += files.count
            for file in files {
                do {
                    let r = try await extractRetrying(file)
                    let name = NameClip.fromFileName(file.lastPathComponent)
                    let palette = try Palette(name: name, tones: r.tones,
                                              source: .image(imageID: r.imageID, fileName: file.lastPathComponent))
                    add(palette: palette, name: name, imageName: file.lastPathComponent)
                    added += 1
                } catch {
                    failed += 1
                    CuratorDraftStore.log.error("Cannot extract \(file.lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)")
                }
            }
        }
        if let text = Self.importNotice(added: added, failed: failed, images: images) {
            onError(text)
        } else if added > 0 {
            onNotice(Self.importedText(added))
        }
        return added
    }

    /// Audit 2, I24: what an import says when something went wrong: images that could not be read, or nothing to
    /// import at all (an error toast). A clean import says "Imported 12 drafts" (I66).
    static func importNotice(added: Int, failed: Int, images: Int) -> String? {
        func n(_ count: Int, _ one: String) -> String { "\(count) \(one)\(count == 1 ? "" : "s")" }
        if images == 0 { return "Couldn’t find an image to import" }
        guard failed > 0 else { return nil }
        let unread = "Couldn’t read \(n(failed, "image"))."
        return added > 0 ? "Imported \(n(added, "draft")). \(unread)" : unread
    }

    /// Audit 2, I24: an action of the curator that failed, logged and said in the window's toast.
    func report(_ text: String, _ error: Error) {
        AppServices.log.error("\(text, privacy: .public): \(String(describing: error), privacy: .public)")
        onError(text)
    }

    /// Audit 2, I66 (decided): short confirmations for what said nothing.
    nonisolated static func importedText(_ added: Int) -> String { "Imported \(added) draft\(added == 1 ? "" : "s")" }
    nonisolated static func markedReadyText(_ name: String) -> String {
        "Marked \(name.isEmpty ? "the draft" : name) ready"
    }

    static let acceptFailed = "Couldn’t mark the draft ready"
    static let publishFailed = "Couldn’t publish the batch"
    static let mergeFailed = "Couldn’t merge the draft"

    /// The Import drafts panel: folders or images.
    func chooseAndImport() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = ImageDrop.acceptedTypes + [.folder]
        panel.prompt = "Import"
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        Task { await importImages(urls) }
    }

    // MARK: Dashboard (doc 04 9)

    /// Coverage after this batch: LibraryReport over the library and the ready drafts.
    var dashboard: CuratorDashboard? {
        guard let library else { return nil }
        let ready = drafts.filter { state(of: $0) != .notReady }
        let files = ready.map { CuratorEditor.file(for: $0, id: queueID(of: $0), added: CuratorEditor.today()) }
        let report: LibraryReport
        if let c = reportCache, c.files == files {
            report = c.report
        } else {
            let entries = library.entries + files.compactMap { try? LibraryEntry(file: $0, naming: library.data.naming) }
            guard let r = try? LibraryReport.make(entries: entries, data: library.data) else { return nil }
            reportCache = (files, r)
            report = r
        }
        let all = library.palettes.values.map(\.tags) + files.map(\.tags)
        return CuratorDashboard(report: report, tags: all, data: library.data, selected: selected,
                                suggestions: editor?.suggestions ?? [], near: selected.flatMap { nearest(to: $0) })
    }

    /// The library palette closest to a draft, when it is a near duplicate (w1).
    func nearest(to draft: CuratorDraft) -> CuratorDashboard.NearDuplicate? {
        guard let library else { return nil }
        let p = draft.palette.displayed
        var best: (CuratorLibrary.Built, Double)?
        for b in library.built {
            let d = Proposals.paletteDistance(b.palette, p)
            // Safe: best! runs only after best == nil is false.
            if best == nil || d < best!.1 { best = (b, d) }
        }
        guard let (b, d) = best, d < LibraryValidator.nearDuplicate else { return nil }
        return CuratorDashboard.NearDuplicate(id: b.file.id, name: b.file.name, distance: d,
                                              hex: b.palette.tones.map { $0.color.mapped(to: .sRGB).hex },
                                              draftName: draft.name)
    }

    // MARK: Collections (doc 04 5.2)

    /// Audit 2, I25: the collections being edited, kept while they have unsaved changes so a visit to another page
    /// never loses them.
    @ObservationIgnored private(set) var collectionsDraft: CuratorCollections?

    /// The collections editor's model: the unsaved one when there is one for this repo, else a fresh one.
    func openCollectionsEditor() -> CuratorCollections? {
        if let draft = collectionsDraft, draft.hasChanges, draft.repo == repo { return draft }
        collectionsDraft = collectionsEditor()
        return collectionsDraft
    }

    func collectionsEditor() -> CuratorCollections? {
        guard let library, let repo else { return nil }
        return CuratorCollections(repo: repo, collections: library.collections,
                                  paletteIDs: Set(library.palettes.values.map(\.id)), retiredIDs: library.retiredIDs,
                                  palettes: library.palettes.values.sorted { $0.id < $1.id })
    }

    // MARK: Merge (B104)

    /// Merge, beside Open on the near-duplicate card: the draft joins the library palette it nearly repeats. Tag words
    /// the library palette lacks are added to its file (revision + 1) when the library still passes its rules; the
    /// draft leaves the queue. Returns the notice.
    @discardableResult func merge(_ draftID: UUID) throws -> String {
        guard let library, let draft = draft(draftID), let near = nearest(to: draft),
              let name = library.palettes.first(where: { $0.value.id == near.id })?.key,
              var file = library.palettes[name] else { throw CocoaError(.fileNoSuchFile) }
        let merged = Self.union(file.tags, draft.tags)
        let notice: String
        if merged == file.tags {
            notice = "\(draft.name) merged into \(file.name), \(file.id). Its tags were already there."
        } else {
            file.tags = merged
            file.revision += 1
            var palettes = library.palettes
            palettes[name] = file
            let problems = LibraryValidator.validate(library: palettes, retiredIDs: library.retiredIDs,
                                                     collections: library.collections, data: library.data)
                .filter { !$0.isWarning && $0.file == name }
            if let first = problems.first {
                let text = "\(file.id) was not changed: \(first.message)"
                mergeNotice = text
                return text
            }
            try PaletteFileWriter.encode(file).write(to: library.palettesFolder.appendingPathComponent(name), options: .atomic)
            notice = "\(draft.name) merged into \(file.name), \(file.id): its tags were added."
        }
        remove(draftID)
        reloadLibrary()
        mergeNotice = notice
        return notice
    }

    /// Each facet's words, the library palette's first, then the draft's new ones.
    nonisolated static func union(_ a: FileTags, _ b: FileTags) -> FileTags {
        func u(_ x: [String], _ y: [String]) -> [String] { x + y.filter { !x.contains($0) } }
        return FileTags(mood: u(a.mood, b.mood), light: u(a.light, b.light), season: u(a.season, b.season),
                        material: u(a.material, b.material), place: u(a.place, b.place), era: u(a.era, b.era),
                        audience: u(a.audience, b.audience), industry: u(a.industry, b.industry))
    }

    // MARK: Publish batch

    /// Publish batch (screen 29): every ready draft (no hard rule failing) is accepted in queue order, each under the id
    /// it shows, then the whole repo library is checked with LibraryValidator, read fresh from the files, and the
    /// result reported. It writes only inside library/palettes and never runs git.
    @discardableResult func publishBatch(today: String = CuratorEditor.today()) throws -> CuratorPublishResult {
        guard let repo else { throw CocoaError(.fileNoSuchFile) }
        var written = [String]()
        for d in drafts where state(of: d) != .notReady {
            if let url = try accept(d.id, today: today) { written.append(url.deletingPathExtension().lastPathComponent) }
        }
        let folder = try LibraryFolder.load(root: repo)
        let issues = folder.decodeErrors + LibraryValidator.validate(library: folder.palettes, retiredIDs: folder.retiredIDs,
                                                                     collections: folder.collections, data: folder.data)
        let result = CuratorPublishResult(written: written, palettes: folder.palettes.count,
                                          problems: issues.filter { !$0.isWarning }.count,
                                          warnings: issues.filter(\.isWarning).count,
                                          firstProblems: issues.filter { !$0.isWarning }.prefix(5).map { "\($0.file): \($0.message)" })
        publishResult = result
        return result
    }
}

struct CuratorFilter: Hashable, Sendable {
    let facet: Facet
    let word: String
}

/// What Publish batch found.
struct CuratorPublishResult: Hashable, Sendable {
    /// The ids written by this batch, in queue order.
    let written: [String]
    let palettes: Int
    let problems: Int
    let warnings: Int
    let firstProblems: [String]

    var message: String {
        let p = "\(palettes) palette\(palettes == 1 ? "" : "s")"
        let problemText = problems == 0 ? "no problems" : "\(problems) problem\(problems == 1 ? "" : "s")"
        let warningText = "\(warnings) warning\(warnings == 1 ? "" : "s")"
        let wrote = written.isEmpty ? "No drafts were ready, so nothing was written."
            : "Wrote \(written.count) palette\(written.count == 1 ? "" : "s"): \(written.joined(separator: ", "))."
        return "\(wrote) The library has \(p), \(problemText), \(warningText)."
    }
}

/// One read of the checkout's library folder, with what the checks need prepared once.
struct CuratorLibrary: @unchecked Sendable {
    struct Built { let file: PaletteFile; let palette: Palette }

    let root: URL
    let palettes: [String: PaletteFile]
    let retiredIDs: Set<String>
    let collections: [KoppsaLibrary.Collection]
    let data: TopicData
    let prepared: LibraryValidator.DraftLibrary
    let entries: [LibraryEntry]
    let built: [Built]

    static func load(root: URL) throws -> CuratorLibrary {
        let f = try LibraryFolder.load(root: root)
        let sorted = f.palettes.values.sorted { $0.id < $1.id }
        return CuratorLibrary(root: root, palettes: f.palettes, retiredIDs: f.retiredIDs, collections: f.collections,
                              data: f.data,
                              prepared: LibraryValidator.DraftLibrary(library: f.palettes, retiredIDs: f.retiredIDs, data: f.data),
                              entries: sorted.compactMap { try? LibraryEntry(file: $0, naming: f.data.naming) },
                              built: sorted.compactMap { file in (try? file.palette()).map { Built(file: file, palette: $0) } })
    }

    var palettesFolder: URL { root.appendingPathComponent("library/palettes") }
    var nextNumber: Int { CuratorService.nextNumber(palettes: palettes, retiredIDs: retiredIDs) }
    var nextID: String { CuratorService.format(nextNumber) }
}
