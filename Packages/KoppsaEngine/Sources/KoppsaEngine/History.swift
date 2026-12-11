import Foundation

/// One state in the history tree. The root has no operation; its palette is `History.start`.
public struct HistoryNode: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public let parent: UUID?
    public let operation: Operation?

    public init(id: UUID, parent: UUID?, operation: Operation?) {
        self.id = id
        self.parent = parent
        self.operation = operation
    }
}

public struct Branch: Sendable, Hashable, Codable, Identifiable {
    public let id: UUID
    public var name: String
    public var head: UUID

    public init(id: UUID = UUID(), name: String, head: UUID) {
        self.id = id
        self.name = name
        self.head = head
    }
}

/// Operation history with undo, redo and branches (doc 02, 14; screens 16 and 26). Storage (snapshots every 50
/// operations, the 5,000 cap) is KoppsaStore's job.
public struct History: Sendable, Hashable, Codable {
    public static let mainName = "Main"

    public private(set) var nodes: [UUID: HistoryNode]
    /// The first is main.
    public private(set) var branches: [Branch]
    public private(set) var currentBranch: UUID
    /// The node shown now.
    public private(set) var cursor: UUID
    public let root: UUID
    /// The starting palette, held by the root.
    public let start: Palette

    public init(start: Palette) {
        let root = HistoryNode(id: UUID(), parent: nil, operation: nil)
        let main = Branch(name: History.mainName, head: root.id)
        self.nodes = [root.id: root]
        self.branches = [main]
        self.currentBranch = main.id
        self.cursor = root.id
        self.root = root.id
        self.start = start
    }

    // Safe: the cursor always names a node; this type is not used by the app (it uses KoppsaStore history).
    public var current: Palette { palette(at: cursor)! }

    /// Preview of any moment, without moving the cursor.
    public func palette(at nodeID: UUID) -> Palette? {
        guard let node = nodes[nodeID] else { return nil }
        return node.operation?.after ?? start
    }

    // MARK: - Recording

    /// Applies the operation to `current`, adds it as a child of the cursor, and moves the cursor and the current
    /// branch's head to it. Nothing changes when it throws (for example `OperationError.noChange`).
    public mutating func record(_ kind: OperationKind, date: Date = Date()) throws {
        let before = current
        let after = try Operations.apply(kind, to: before)
        append(Operation(kind: kind, date: date, before: before, after: after))
    }

    /// Records a non-replayable operation (extract or restore) with the result it produced, exactly as `record`
    /// does for the others. Throws `OperationError.useRecord` for a replayable kind.
    public mutating func recordResult(_ kind: OperationKind, after: Palette, date: Date = Date()) throws {
        guard !kind.isReplayable else { throw OperationError.useRecord }
        append(Operation(kind: kind, date: date, before: current, after: after))
    }

    /// Records a jump back to `nodeID`: a new node whose `after` is that node's palette.
    public mutating func restore(_ nodeID: UUID) throws {
        guard let target = palette(at: nodeID) else { throw OperationError.unknownNode }
        append(Operation(kind: .restore(nodeID: nodeID), date: Date(), before: current, after: target))
    }

    mutating func append(_ op: Operation) {
        let node = HistoryNode(id: UUID(), parent: cursor, operation: op)
        nodes[node.id] = node
        cursor = node.id
        // Safe: the current branch always exists; not used by the app.
        branches[branchIndex(currentBranch)!].head = node.id
    }

    // MARK: - Undo and redo

    public var canUndo: Bool { nodes[cursor]?.parent != nil }

    public var canRedo: Bool { nextOnBranch() != nil }

    public mutating func undo() {
        if let parent = nodes[cursor]?.parent { cursor = parent }
    }

    public mutating func redo() {
        if let next = nextOnBranch() { cursor = next }
    }

    /// The node after the cursor on the path from the root to the current branch's head.
    func nextOnBranch() -> UUID? {
        // Safe: the current branch always exists; not used by the app.
        let path = self.path(to: branches[branchIndex(currentBranch)!].head)
        guard let i = path.firstIndex(of: cursor), i + 1 < path.count else { return nil }
        return path[i + 1]
    }

    // MARK: - Branches

    /// A new branch whose head is the cursor; it becomes the current branch.
    public mutating func branch(named name: String) {
        let b = Branch(name: name, head: cursor)
        branches.append(b)
        currentBranch = b.id
    }

    /// Switches to the branch and shows its head. An unknown ID does nothing.
    public mutating func switchTo(branch: UUID) {
        guard let i = branchIndex(branch) else { return }
        currentBranch = branch
        cursor = branches[i].head
    }

    /// Moves the branch to the front of the list. An unknown ID does nothing.
    public mutating func makeMain(_ branch: UUID) {
        guard let i = branchIndex(branch) else { return }
        branches.insert(branches.remove(at: i), at: 0)
    }

    /// Number of operations from the root to the branch head; 0 for an unknown branch.
    public func changes(on branch: UUID) -> Int {
        max(0, timeline(on: branch).count - 1)
    }

    /// Root to head, newest last; empty for an unknown branch.
    public func timeline(on branch: UUID) -> [HistoryNode] {
        guard let i = branchIndex(branch) else { return [] }
        // Safe: paths only hold known node ids; not used by the app.
        return path(to: branches[i].head).map { nodes[$0]! }
    }

    func branchIndex(_ id: UUID) -> Int? {
        branches.firstIndex { $0.id == id }
    }

    /// Node IDs from the root to `nodeID`.
    func path(to nodeID: UUID) -> [UUID] {
        var out = [UUID](), id: UUID? = nodeID
        while let current = id, let node = nodes[current] {
            out.append(current)
            id = node.parent
        }
        return out.reversed()
    }
}
