import CoreServices
import Foundation

/// A file's identity and last change, from one stat: equal stamps mean the same bytes this store last read or wrote.
struct FileStamp: Hashable, Sendable {
    let inode: UInt64
    let size: Int64
    let seconds: Int
    let nanoseconds: Int

    static func of(_ url: URL) -> FileStamp? {
        var s = stat()
        guard stat(url.path, &s) == 0 else { return nil }
        return FileStamp(inode: UInt64(s.st_ino), size: Int64(s.st_size), seconds: s.st_mtimespec.tv_sec,
                         nanoseconds: s.st_mtimespec.tv_nsec)
    }
}

/// One folder in Palettes: its summary, or why it can't be read.
enum PaletteSlot: Sendable, Hashable {
    case summary(PaletteSummary)
    case unreadable(UnreadableEntry)
}

/// One folder in Trash with a palette ID and a readable deleted.json.
struct TrashSlot: Sendable, Hashable {
    let id: UUID
    let deletedAt: Date
    let summary: PaletteSummary?
}

/// How often the store went to disk for palette listings. For tests.
public struct StoreScanCounts: Sendable, Hashable {
    /// Whole Palettes and Trash folders read.
    public var fullScans = 0
    /// Refreshes of named folders after a change outside the app.
    public var narrowedRefreshes = 0
    /// Palette folders read for their summaries, in full scans, refreshes and the store's own moves.
    public var foldersRead = 0
}

/// Audit 6, S4: the Palettes and Trash folders in memory, owned by the store. Built once off the store's actor, then
/// kept current by the store's own writes and by refreshes of the folders that change outside the app.
///
/// Every change to a folder name carries a generation: a write takes a new one, a read takes one when it starts. A
/// read's result only replaces what the index holds when nothing newer reached that name since the read began, so
/// a save made during a refresh stands and the refresh merges around it.
struct FolderIndex: Sendable {
    var palettes: [String: PaletteSlot] = [:]
    var trash: [String: TrashSlot] = [:]
    var loaded = false
    var generation = 0
    var paletteSeen: [String: Int] = [:]
    var trashSeen: [String: Int] = [:]
    var listing: StoreListing?
    var trashOrder: [TrashSlot]?
    var counts = StoreScanCounts()

    mutating func next() -> Int {
        generation += 1
        return generation
    }

    /// Sets a palette folder's slot as of `generation`; false when something newer is already there.
    @discardableResult
    mutating func set(palette name: String, _ slot: PaletteSlot?, at generation: Int) -> Bool {
        guard (paletteSeen[name] ?? 0) < generation else { return false }
        paletteSeen[name] = generation
        let old = palettes[name]
        guard old != slot else { return false }
        palettes[name] = slot
        // The sorted listing is patched in place: the old entry out, the new one in at its place.
        if var l = listing {
            var summaries = l.summaries, unreadable = l.unreadable
            switch old {
            case .summary(let s)?: if let i = summaries.firstIndex(of: s) { summaries.remove(at: i) }
            case .unreadable(let u)?: if let i = unreadable.firstIndex(of: u) { unreadable.remove(at: i) }
            case nil: break
            }
            switch slot {
            case .summary(let s)?: summaries.insert(s, at: summaries.partitionPoint { Self.listedBefore($0, s) })
            case .unreadable(let u)?: unreadable.insert(u, at: unreadable.partitionPoint { $0.name < u.name })
            case nil: break
            }
            l = StoreListing(summaries: summaries, unreadable: unreadable)
            listing = l
        }
        return true
    }

    /// The listing's order: newest modified first, then by name and ID.
    static func listedBefore(_ a: PaletteSummary, _ b: PaletteSummary) -> Bool {
        if a.modified != b.modified { return a.modified > b.modified }
        if a.name != b.name { return a.name < b.name }
        return a.id.uuidString < b.id.uuidString
    }

    /// Recently deleted's order: newest deleted first, then by ID.
    static func deletedBefore(_ a: TrashSlot, _ b: TrashSlot) -> Bool {
        a.deletedAt != b.deletedAt ? a.deletedAt > b.deletedAt : a.id.uuidString < b.id.uuidString
    }

    @discardableResult
    mutating func set(trash name: String, _ slot: TrashSlot?, at generation: Int) -> Bool {
        guard (trashSeen[name] ?? 0) < generation else { return false }
        trashSeen[name] = generation
        let old = trash[name]
        guard old != slot else { return false }
        trash[name] = slot
        if var t = trashOrder {
            if let old, let i = t.firstIndex(of: old) { t.remove(at: i) }
            if let slot { t.insert(slot, at: t.partitionPoint { Self.deletedBefore($0, slot) }) }
            trashOrder = t
        }
        return true
    }
}

extension PaletteStore {
    // MARK: - Reading folders (off the actor)

    /// Whether a listing counts this entry: a folder that isn't hidden.
    static func isListed(_ url: URL) -> Bool {
        guard let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isHiddenKey]) else { return false }
        return v.isDirectory == true && v.isHidden != true
    }

    static func paletteSlot(name: String, result: Result<PaletteSummary, StoreError>) -> PaletteSlot {
        guard let id = paletteID(name) else {
            return .unreadable(UnreadableEntry(id: nil, name: name, reason: "The folder name is not a palette ID."))
        }
        switch result {
        case .success(let s) where s.id == id: return .summary(s)
        case .success:
            return .unreadable(UnreadableEntry(id: id, name: name, reason: "\(documentName) belongs to another palette ID."))
        case .failure(let e): return .unreadable(UnreadableEntry(id: id, name: name, reason: e.message))
        }
    }

    static func readSummaryResult(in folder: URL) -> Result<PaletteSummary, StoreError> {
        do { return .success(try readSummary(in: folder)) } catch let e as StoreError { return .failure(e) } catch {
            return .failure(.unreadable(reason(error, file: documentName)))
        }
    }

    /// One Palettes folder as a listing sees it; nil when the listing leaves it out.
    static func readPaletteSlot(_ url: URL) -> PaletteSlot? {
        guard isListed(url) else { return nil }
        let name = url.lastPathComponent
        guard paletteID(name) != nil else { return paletteSlot(name: name, result: .failure(.unreadable(""))) }
        return paletteSlot(name: name, result: readSummaryResult(in: url))
    }

    static func readDeletedAt(_ folder: URL) -> Date? {
        guard let data = FileManager.default.contents(atPath: folder.appendingPathComponent(deletedName).path),
              let marker = try? decoder.decode(DeletedMarker.self, from: data) else { return nil }
        return marker.deletedAt
    }

    /// One Trash folder as Recently deleted sees it; nil when it is left out (no palette ID or no deleted.json).
    static func readTrashSlot(_ url: URL) -> TrashSlot? {
        guard isListed(url), let id = paletteID(url.lastPathComponent), let date = readDeletedAt(url) else { return nil }
        return TrashSlot(id: id, deletedAt: date, summary: try? readSummary(in: url))
    }

    /// The whole Palettes folder, read in parallel (what list() read on every call before).
    static func scanPalettes(_ folder: URL) -> [String: PaletteSlot] {
        let urls = subfolders(folder)
        var out = [String: PaletteSlot](minimumCapacity: urls.count)
        var candidates = [URL]()
        for url in urls {
            if paletteID(url.lastPathComponent) != nil { candidates.append(url) } else {
                out[url.lastPathComponent] = paletteSlot(name: url.lastPathComponent, result: .failure(.unreadable("")))
            }
        }
        for (url, result) in zip(candidates, readSummaries(candidates)) {
            out[url.lastPathComponent] = paletteSlot(name: url.lastPathComponent, result: result)
        }
        return out
    }

    /// The whole Trash folder, read in parallel.
    static func scanTrash(_ folder: URL) -> [String: TrashSlot] {
        let urls = subfolders(folder)
        let box = SlotBox<TrashSlot>(count: urls.count)
        DispatchQueue.concurrentPerform(iterations: urls.count) { k in box.set(k, readTrashSlot(urls[k])) }
        var out = [String: TrashSlot](minimumCapacity: urls.count)
        for (url, slot) in zip(urls, box.values) where slot != nil { out[url.lastPathComponent] = slot }
        return out
    }

    // MARK: - The index (on the actor)

    func ensureIndex() async {
        guard !folders.loaded else { return }
        if let running = fullScan { await running.value; return }
        await rescan()
    }

    /// Reads the whole Palettes and Trash folders off the actor and merges them. A rescan asked for while one runs
    /// runs once more after it, never twice at once.
    public func rescan() async {
        if let running = fullScan {
            rescanAgain = true
            await running.value
            return
        }
        let task = Task {
            repeat {
                rescanAgain = false
                await scanOnce()
            } while rescanAgain
            fullScan = nil
        }
        fullScan = task
        await task.value
    }

    /// Whether a full scan is running. For tests.
    var isScanning: Bool { fullScan != nil }

    private func scanOnce() async {
        let start = folders.next()
        let p = palettesFolder, t = trashFolder
        let (palettes, trash) = await Task.detached(priority: .userInitiated) {
            (Self.scanPalettes(p), Self.scanTrash(t))
        }.value
        folders.counts.fullScans += 1
        folders.counts.foldersRead += palettes.count + trash.count
        var changed = false
        for name in Set(folders.palettes.keys).union(palettes.keys) {
            changed = folders.set(palette: name, palettes[name], at: start) || changed
        }
        for name in Set(folders.trash.keys).union(trash.keys) {
            changed = folders.set(trash: name, trash[name], at: start) || changed
        }
        let first = !folders.loaded
        folders.loaded = true
        if changed, !first { externalChange?() }
    }

    /// Reads the named folders again, off the actor, and merges what nothing newer has replaced.
    func refresh(palettes: Set<String>, trash: Set<String>) async {
        guard !palettes.isEmpty || !trash.isEmpty else { return }
        let start = folders.next()
        let p = palettesFolder, t = trashFolder
        let (readP, readT) = await Task.detached(priority: .userInitiated) {
            (palettes.map { ($0, Self.readPaletteSlot(p.appendingPathComponent($0, isDirectory: true))) },
             trash.map { ($0, Self.readTrashSlot(t.appendingPathComponent($0, isDirectory: true))) })
        }.value
        folders.counts.narrowedRefreshes += 1
        folders.counts.foldersRead += readP.count + readT.count
        var changed = false
        for (name, slot) in readP { changed = folders.set(palette: name, slot, at: start) || changed }
        for (name, slot) in readT { changed = folders.set(trash: name, slot, at: start) || changed }
        if changed, folders.loaded { externalChange?() }
    }

    /// The store wrote palette.json: its summary from the bytes written, without reading the file back.
    func indexWrote(_ data: Data, in id: UUID) {
        let result: Result<PaletteSummary, StoreError>
        do { result = .success(try Self.summary(from: data)) } catch let e as StoreError { result = .failure(e) } catch {
            result = .failure(.unreadable(Self.reason(error, file: Self.documentName)))
        }
        folders.set(palette: id.uuidString, Self.paletteSlot(name: id.uuidString, result: result), at: folders.next())
    }

    /// The store moved or removed a palette's folder: that one folder read again, in Palettes and in Trash.
    func indexMoved(_ id: UUID) {
        let p = Self.readPaletteSlot(folder(id)), t = Self.readTrashSlot(trashed(id))
        folders.counts.foldersRead += 2
        let g = folders.next()
        folders.set(palette: id.uuidString, p, at: g)
        folders.set(trash: id.uuidString, t, at: g)
    }

    /// Folders removed from Trash by name (emptying it removes entries of any name).
    func indexRemovedFromTrash(_ names: [String]) {
        let g = folders.next()
        for name in names { folders.set(trash: name, nil, at: g) }
    }

    func indexedListing() -> StoreListing {
        if let l = folders.listing { return l }
        var summaries = [PaletteSummary](), unreadable = [UnreadableEntry]()
        summaries.reserveCapacity(folders.palettes.count)
        for slot in folders.palettes.values {
            switch slot {
            case .summary(let s): summaries.append(s)
            case .unreadable(let u): unreadable.append(u)
            }
        }
        summaries.sort(by: FolderIndex.listedBefore)
        unreadable.sort { $0.name < $1.name }
        let l = StoreListing(summaries: summaries, unreadable: unreadable)
        folders.listing = l
        return l
    }

    func indexedTrash() -> [TrashSlot] {
        if let t = folders.trashOrder { return t }
        let t = folders.trash.values.sorted(by: FolderIndex.deletedBefore)
        folders.trashOrder = t
        return t
    }

    /// How often the store has read palette folders. For tests.
    public var scanCounts: StoreScanCounts { folders.counts }

    // MARK: - Changes outside the app

    /// Watches the store's folder for changes made outside the app (Finder, sync, another copy of the app). Events
    /// within 250 ms are taken together; the folders they name are read again, and the whole store only when an
    /// event can't be narrowed. `onChange` runs when the listings changed.
    public func startWatching(onChange: @escaping @Sendable () -> Void) {
        externalChange = onChange
        guard watcher == nil else { return }
        let rootPath = Self.realPath(root)
        watcher = StoreWatcher(path: rootPath) { [weak self] paths, unnarrowable in
            guard let self else { return }
            Task { await self.noteExternal(paths: paths, unnarrowable: unnarrowable) }
        }
        realRoot = rootPath
    }

    public func stopWatching() {
        watcher?.stop()
        watcher = nil
        externalChange = nil
    }

    static func realPath(_ url: URL) -> String {
        guard let p = realpath(url.path, nil) else { return url.standardizedFileURL.path }
        defer { free(p) }
        return String(cString: p)
    }

    /// Takes changed paths in; the first change starts the 250 ms window.
    func noteExternal(paths: [String], unnarrowable: Bool) {
        let real = realRoot ?? Self.realPath(root), given = root.standardizedFileURL.path
        if unnarrowable { pendingFull = true }
        for path in paths {
            // FSEvents gives real paths (/private/var/...); the store may have been given another spelling.
            let root = path.hasPrefix(real) ? real : given
            guard path.hasPrefix(root) else {
                // The store's folder itself, or a folder above it, moved or changed.
                if root.hasPrefix(path) { pendingFull = true }
                continue
            }
            let parts = path.dropFirst(root.count).split(separator: "/").map(String.init)
            guard let top = parts.first else { pendingFull = true; continue }
            guard top == "Palettes" || top == "Trash" else { continue }
            guard parts.count >= 2 else { pendingFull = true; continue }
            if top == "Palettes" { pendingPalettes.insert(parts[1]) } else { pendingTrash.insert(parts[1]) }
        }
        guard drain == nil, pendingFull || !pendingPalettes.isEmpty || !pendingTrash.isEmpty else { return }
        drain = Task {
            try? await Task.sleep(for: .milliseconds(250))
            await drainExternal()
        }
    }

    func drainExternal() async {
        let full = pendingFull, p = pendingPalettes, t = pendingTrash
        pendingFull = false
        pendingPalettes = []
        pendingTrash = []
        drain = nil
        if full { await rescan() } else { await refresh(palettes: p, trash: t) }
    }

    /// Waits until the changes noted so far are in the index. For tests.
    func settle() async {
        while let d = drain { await d.value }
        if let running = fullScan { await running.value }
    }
}

/// Results by position, set from several threads.
final class SlotBox<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [T?]
    init(count: Int) { storage = Array(repeating: nil, count: count) }
    func set(_ k: Int, _ v: T?) { lock.withLock { storage[k] = v } }
    var values: [T?] { lock.withLock { storage } }
}

/// File-level FSEvents on one folder. The handler gets the changed paths and whether they can't be narrowed (the
/// system dropped events or asks for a full scan).
final class StoreWatcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "de.vissor.koppsa.store-watcher")
    private let handler: @Sendable ([String], Bool) -> Void

    init?(path: String, handler: @escaping @Sendable ([String], Bool) -> Void) {
        self.handler = handler
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                           retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info else { return }
            let watcher = Unmanaged<StoreWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            let wide = FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagUserDropped
                | kFSEventStreamEventFlagKernelDropped | kFSEventStreamEventFlagEventIdsWrapped
                | kFSEventStreamEventFlagRootChanged)
            let unnarrowable = (0..<count).contains { flags[$0] & wide != 0 }
            watcher.handler(list, unnarrowable)
        }
        let flags = FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
            | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot)
        guard let s = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                          FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.05, flags) else {
            return nil
        }
        stream = s
        FSEventStreamSetDispatchQueue(s, queue)
        FSEventStreamStart(s)
    }

    func stop() {
        guard let s = stream else { return }
        FSEventStreamStop(s)
        FSEventStreamInvalidate(s)
        FSEventStreamRelease(s)
        stream = nil
    }

    deinit { stop() }
}

extension Array {
    /// The first index whose element is not `before` (the array is partitioned by it): where a new element goes.
    func partitionPoint(_ before: (Element) -> Bool) -> Int {
        var low = 0, high = count
        while low < high {
            let mid = (low + high) / 2
            if before(self[mid]) { low = mid + 1 } else { high = mid }
        }
        return low
    }
}
