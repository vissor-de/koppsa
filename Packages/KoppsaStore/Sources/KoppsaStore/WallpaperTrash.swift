import Foundation
import KoppsaEngine
import KoppsaWallpaper

/// One wallpaper in Recently deleted (K5): its document and the days it still waits.
public struct WallpaperTrashEntry: Sendable, Hashable, Identifiable {
    public let id: UUID
    public let deletedAt: Date
    /// 30 minus whole days since deletion, never below 0.
    public let daysLeft: Int
    public let document: WallpaperDocument
}

struct WallpaperDeletedMarker: Codable {
    var schema: Int
    var deletedAt: Date
}

/// Recently deleted for wallpapers (doc 10 5.3; K5): the document and its history move to `Trash/Wallpapers/<id>/`
/// with `deleted.json`, in the trash folder palettes use, and are kept 30 days. Set-as-desktop images stay in
/// `Wallpapers/<id>/` until the purge.
extension WallpaperStore {
    public nonisolated var trashFolder: URL {
        root.appendingPathComponent("Trash", isDirectory: true).appendingPathComponent("Wallpapers", isDirectory: true)
    }

    nonisolated func trashed(_ id: UUID) -> URL { trashFolder.appendingPathComponent(id.uuidString, isDirectory: true) }

    /// The folder of a wallpaper's set-as-desktop images.
    public nonisolated func desktopFolder(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString, isDirectory: true) }

    static let deletedName = "deleted.json"

    /// Moves the document and its history into Recently deleted.
    public func delete(_ id: UUID) throws {
        let file = url(id)
        guard PaletteStore.exists(file) else { throw StoreError.notFound(id) }
        let to = trashed(id)
        guard !PaletteStore.exists(to) else { throw StoreError.alreadyExists(id) }
        historyTails[id] = nil
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: to, withIntermediateDirectories: true)
            let marker = try Self.encoder.encode(WallpaperDeletedMarker(schema: 1, deletedAt: now()))
            try marker.write(to: to.appendingPathComponent(Self.deletedName))
            if PaletteStore.exists(historyURL(id)) {
                try fm.moveItem(at: historyURL(id), to: to.appendingPathComponent(historyURL(id).lastPathComponent))
            }
            try fm.moveItem(at: file, to: to.appendingPathComponent(file.lastPathComponent))
        } catch {
            // Put back what moved; the document stays where it was.
            let history = to.appendingPathComponent(historyURL(id).lastPathComponent)
            if PaletteStore.exists(history) { try? fm.moveItem(at: history, to: historyURL(id)) }
            try? fm.removeItem(at: to)
            throw StoreError.writeFailed(error.localizedDescription)
        }
    }

    /// Newest deleted first. Folders that cannot be read are left out.
    public func trash() -> [WallpaperTrashEntry] {
        var entries: [WallpaperTrashEntry] = []
        for url in PaletteStore.subfolders(trashFolder) {
            guard let id = PaletteStore.paletteID(url.lastPathComponent), let date = deletedAt(id),
                  let entry = try? Self.read(url.appendingPathComponent("\(id.uuidString).json")) else { continue }
            entries.append(WallpaperTrashEntry(id: id, deletedAt: date, daysLeft: daysLeft(date), document: entry.document))
        }
        return entries.sorted {
            $0.deletedAt != $1.deletedAt ? $0.deletedAt > $1.deletedAt : $0.id.uuidString < $1.id.uuidString
        }
    }

    func deletedAt(_ id: UUID) -> Date? {
        guard let data = FileManager.default.contents(atPath: trashed(id).appendingPathComponent(Self.deletedName).path)
        else { return nil }
        return (try? JSONDecoder().decode(WallpaperDeletedMarker.self, from: data))?.deletedAt
    }

    func daysLeft(_ deletedAt: Date) -> Int {
        let days = Int((now().timeIntervalSince(deletedAt) / PaletteStore.day).rounded(.down))
        return min(PaletteStore.trashDays, max(0, PaletteStore.trashDays - days))
    }

    /// Puts it back: the document and its history, as they were. Returns the id it has back in Wallpapers.
    ///
    /// Audit 1, S5: it always comes back while it is in Recently deleted. If a wallpaper with its id is already
    /// there (written by an autosave from before that could not happen), both are kept: the trashed one comes back
    /// as a copy with a new id and a fresh history, and the one already there is left as it is.
    @discardableResult public func restore(_ id: UUID) throws -> UUID {
        let from = trashed(id)
        guard PaletteStore.exists(from) else { throw StoreError.notInTrash(id) }
        if PaletteStore.exists(url(id)) || PaletteStore.exists(historyURL(id)) { return try restoreAsCopy(id) }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let history = from.appendingPathComponent(historyURL(id).lastPathComponent)
            if PaletteStore.exists(history) { try fm.moveItem(at: history, to: historyURL(id)) }
            try fm.moveItem(at: from.appendingPathComponent(url(id).lastPathComponent), to: url(id))
            try fm.removeItem(at: from)
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        historyTails[id] = nil
        return id
    }

    /// The trashed wallpaper back under a new id, its name kept (a copy name if that is taken).
    private func restoreAsCopy(_ id: UUID) throws -> UUID {
        let from = trashed(id)
        let document = try Self.read(from.appendingPathComponent(url(id).lastPathComponent)).document
        var d = document
        d.recipe.id = ids.newID()
        let names = Set(list().entries.map(\.recipe.name))
        if names.contains(d.recipe.name) { d.recipe.name = Self.copyName(d.recipe.name, taken: names) }
        _ = try start(d)
        do { try FileManager.default.removeItem(at: from) } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        Self.log.notice("Restored wallpaper \(id.uuidString, privacy: .public) as a copy: its id was taken")
        return d.recipe.id
    }

    /// Delete now, from Recently deleted. Its desktop images go too unless a display uses one.
    public func deletePermanently(_ id: UUID, desktopInUse: Set<URL> = []) throws {
        guard PaletteStore.exists(trashed(id)) else { throw StoreError.notInTrash(id) }
        do {
            try FileManager.default.removeItem(at: trashed(id))
        } catch {
            throw StoreError.writeFailed(error.localizedDescription)
        }
        removeDesktopImages(id, inUse: desktopInUse)
    }

    /// At launch (doc 10 5.3): removes wallpapers deleted 30 or more days ago, oldest deletion first, and returns
    /// their ids. A wallpaper's desktop images go with it only when no display currently shows one of them
    /// (`desktopInUse`, the desktop picture of every screen); image folders left by wallpapers that no longer exist
    /// anywhere are removed by the same rule.
    @discardableResult
    public func purgeExpired(desktopInUse: Set<URL>) throws -> [UUID] {
        // Audit 1, S35: every folder in Recently deleted, also one whose document or deleted.json cannot be read
        // (its folder's date then stands for when it was deleted).
        let limit = Double(PaletteStore.trashDays) * PaletteStore.day
        let expired = PaletteStore.subfolders(trashFolder).compactMap { url -> (id: UUID, date: Date)? in
            guard let id = PaletteStore.paletteID(url.lastPathComponent),
                  let date = deletedAt(id) ?? PaletteStore.modified(url),
                  now().timeIntervalSince(date) >= limit else { return nil }
            return (id, date)
        }.sorted { $0.date != $1.date ? $0.date < $1.date : $0.id.uuidString > $1.id.uuidString }.map(\.id)
        for id in expired {
            do {
                try FileManager.default.removeItem(at: trashed(id))
            } catch {
                throw StoreError.writeFailed(error.localizedDescription)
            }
        }
        // Desktop images whose wallpaper is neither saved nor in Recently deleted (an earlier purge, or Empty).
        for sub in PaletteStore.subfolders(folder) {
            guard let id = PaletteStore.paletteID(sub.lastPathComponent), !PaletteStore.exists(url(id)),
                  !PaletteStore.exists(trashed(id)) else { continue }
            removeDesktopImages(id, inUse: desktopInUse)
        }
        return expired
    }

    /// Whether a display shows one of the wallpaper's desktop images.
    public nonisolated func desktopImagesInUse(_ id: UUID, inUse: Set<URL>) -> Bool {
        let base = desktopFolder(id).resolvingSymlinksInPath().standardizedFileURL.path + "/"
        return inUse.contains { $0.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(base) }
    }

    func removeDesktopImages(_ id: UUID, inUse: Set<URL>) {
        let images = desktopFolder(id)
        guard PaletteStore.exists(images), !desktopImagesInUse(id, inUse: inUse) else { return }
        try? FileManager.default.removeItem(at: images)
    }

    // MARK: - Palettes going and coming back (doc 10 5.3; K5)

    /// The palette went to Recently deleted: every wallpaper following it (not frozen) is frozen with `palette`'s
    /// tones as it showed them (or, failing that, its last resolved tones) and marked `deleted`, as one history step;
    /// when it was edited stays. Wallpapers in `excluding` (open in an editor, which does this itself) are left.
    /// Returns the ids changed.
    @discardableResult
    public func paletteDeleted(_ paletteID: UUID, palette: Palette?, excluding: Set<UUID> = []) -> [UUID] {
        var changed: [UUID] = []
        for entry in list().entries where entry.recipe.paletteID == paletteID && entry.recipe.frozen == nil
            && !excluding.contains(entry.id) {
            do {
                try change(entry.id, touch: false) { d in
                    guard d.recipe.frozen == nil else { return }
                    if let palette {
                        d.recipe.frozen = FrozenTone.freeze(palette)
                    } else if let last = d.lastResolved, !last.isEmpty {
                        d.recipe.frozen = last.map(\.frozen)
                    }
                    if d.recipe.frozen != nil { d.paletteNote = .deleted }
                }
                changed.append(entry.id)
            } catch {
                Self.log.error("Wallpaper not frozen: \(String(describing: error), privacy: .public)")
            }
        }
        return changed
    }

    /// The palette is back from Recently deleted: its wallpapers lose the note and stay frozen (Follow palette is
    /// offered). Not a history step. Returns the ids changed.
    @discardableResult
    public func paletteRestored(_ paletteID: UUID, excluding: Set<UUID> = []) -> [UUID] {
        var changed: [UUID] = []
        for entry in list().entries where entry.recipe.paletteID == paletteID && entry.document.paletteNote == .deleted
            && !excluding.contains(entry.id) {
            var d = entry.document
            d.paletteNote = nil
            if (try? write(d, touch: false)) != nil { changed.append(entry.id) }
        }
        return changed
    }
}
