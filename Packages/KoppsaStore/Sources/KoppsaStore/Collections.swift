import Foundation

/// User collections in Collections.json (doc 06, 4.10). The palettes themselves never move.
extension PaletteStore {
    public static let collectionNameLength = 1...40

    /// Nil when the file does not exist. Throws when it cannot be read; it is then never overwritten.
    func readCollections() throws -> CollectionsFile? {
        // Audit 6, S4: unchanged since the last read (same file, size and date), it isn't read again.
        let stamp = FileStamp.of(collectionsURL)
        if let stamp, let cached = collectionsCache, cached.stamp == stamp { return cached.file }
        guard let data = FileManager.default.contents(atPath: collectionsURL.path) else { return nil }
        do {
            let schema = try Self.decoder.decode(SchemaProbe.self, from: data).schema
            if schema > CollectionsFile.currentSchema { throw StoreError.newerSchema(found: schema) }
            if schema < 1 { throw StoreError.unsupportedSchema(found: schema) }
            let file = try Self.decoder.decode(CollectionsFile.self, from: data)
            if let stamp { collectionsCache = (stamp, file) }
            return file
        } catch let e as StoreError {
            throw e
        } catch {
            throw StoreError.unreadable(Self.reason(error, file: "Collections.json"))
        }
    }

    func writeCollections(_ file: CollectionsFile) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var file = file
        file.schema = CollectionsFile.currentSchema
        try writeAtomically(Self.encoder.encode(file), to: collectionsURL)
    }

    func updateCollections(_ change: (inout [UserCollection]) throws -> Void) throws {
        var file = try readCollections() ?? CollectionsFile(collections: [])
        try change(&file.collections)
        try writeCollections(file)
    }

    func checkedName(_ raw: String, in collections: [UserCollection], except id: UUID? = nil) throws -> String {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.collectionNameLength.contains(name.count) else { throw StoreError.invalidCollectionName(raw) }
        let folded = name.lowercased()
        if collections.contains(where: { $0.id != id && $0.name.lowercased() == folded }) {
            throw StoreError.duplicateCollectionName(name)
        }
        return name
    }

    static func index(_ id: UUID, _ collections: [UserCollection]) throws -> Int {
        guard let i = collections.firstIndex(where: { $0.id == id }) else { throw StoreError.collectionNotFound(id) }
        return i
    }

    /// In creation order.
    public func collections() throws -> [UserCollection] {
        try readCollections()?.collections ?? []
    }

    @discardableResult
    public func createCollection(name: String) throws -> UserCollection {
        var created: UserCollection?
        try updateCollections { all in
            let c = UserCollection(id: ids.newID(), name: try checkedName(name, in: all), paletteIDs: [], created: now())
            all.append(c)
            created = c
        }
        // Safe: set in the transaction just above, which threw otherwise.
        return created!
    }

    public func renameCollection(_ id: UUID, to name: String) throws {
        try updateCollections { all in
            let i = try Self.index(id, all)
            all[i].name = try checkedName(name, in: all, except: id)
        }
    }

    /// The palettes stay.
    public func deleteCollection(_ id: UUID) throws {
        try updateCollections { all in all.remove(at: try Self.index(id, all)) }
    }

    /// Appends the palette; adding one that is already there changes nothing.
    public func add(_ paletteID: UUID, to collectionID: UUID) throws {
        try updateCollections { all in
            let i = try Self.index(collectionID, all)
            if !all[i].paletteIDs.contains(paletteID) { all[i].paletteIDs.append(paletteID) }
        }
    }

    public func remove(_ paletteID: UUID, from collectionID: UUID) throws {
        try updateCollections { all in
            let i = try Self.index(collectionID, all)
            all[i].paletteIDs.removeAll { $0 == paletteID }
        }
    }

    /// The new order must hold exactly the collection's palettes.
    public func reorder(_ collectionID: UUID, to paletteIDs: [UUID]) throws {
        try updateCollections { all in
            let i = try Self.index(collectionID, all)
            guard paletteIDs.count == all[i].paletteIDs.count, Set(paletteIDs) == Set(all[i].paletteIDs) else {
                throw StoreError.invalidOrder(collectionID)
            }
            all[i].paletteIDs = paletteIDs
        }
    }

    /// Undo and redo (audit 1, S29): a collection's palettes set as they were, whatever moved since. Palettes that
    /// are gone from the store are kept too (the store's list tolerates them, as after a delete).
    public func setPaletteIDs(_ collectionID: UUID, to paletteIDs: [UUID]) throws {
        try updateCollections { all in
            let i = try Self.index(collectionID, all)
            var seen = Set<UUID>()
            all[i].paletteIDs = paletteIDs.filter { seen.insert($0).inserted }
        }
    }

    /// The projects in a new order: exactly the same collections (F20, the sidebar order).
    public func reorderCollections(to ids: [UUID]) throws {
        try updateCollections { all in
            guard ids.count == all.count, Set(ids) == Set(all.map(\.id)) else { throw StoreError.invalidCollectionOrder }
            let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            all = ids.compactMap { byID[$0] }
        }
    }

    /// Puts a deleted collection back where it was, with its id and palettes (undoing Delete project). Audit 1, S8:
    /// a name taken since then gives "<name> 2" (then 3 and on, as new and renamed projects do), so it never fails
    /// on the name. Returns the name it came back with.
    @discardableResult
    public func restoreCollection(_ collection: UserCollection, at index: Int) throws -> String {
        var name = collection.name
        try updateCollections { all in
            if let there = all.first(where: { $0.id == collection.id }) {
                name = there.name
                return
            }
            var c = collection
            c.name = Self.freeCollectionName(c.name, in: all)
            name = c.name
            all.insert(c, at: max(0, min(index, all.count)))
        }
        return name
    }

    /// The name if no other collection has it (case ignored), else "<name> 2", "<name> 3" …, within 40 characters.
    static func freeCollectionName(_ raw: String, in all: [UserCollection]) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = trimmed.isEmpty ? "Project" : String(trimmed.prefix(collectionNameLength.upperBound))
        let taken = Set(all.map { $0.name.lowercased() })
        guard taken.contains(name.lowercased()) else { return name }
        var n = 2
        while true {
            let suffix = " \(n)"
            let candidate = String(name.prefix(collectionNameLength.upperBound - suffix.count))
                .trimmingCharacters(in: .whitespaces) + suffix
            if !taken.contains(candidate.lowercased()) { return candidate }
            n += 1
        }
    }
}
