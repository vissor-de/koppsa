import Foundation
import Observation
import Testing
@testable import Koppsa

/// Selecting a card is instant: the state changes at once, nothing is read from disk, the menu bar is not rebuilt
/// on a click from card to card, only the two cards involved update, the Library inspector re-selects from its
/// cache, and no click waits out a double-click.
@MainActor @Suite(.serialized) struct InstantSelectionTests {
    /// 500 palettes, created a minute apart, five colourways repeated.
    static func content(_ n: Int) -> [(String, [String])] {
        (0..<n).map { i in
            let base = YourLibraryTests.content[i % YourLibraryTests.content.count]
            return ("\(base.0) \(i)", base.1)
        }
    }

    /// Whether `read` (run under observation) is invalidated by `change`.
    static func invalidates(_ read: () -> Void, by change: () -> Void) -> Bool {
        final class Fired: @unchecked Sendable { var value = false }
        let fired = Fired()
        withObservationTracking(read) { fired.value = true }
        change()
        return fired.value
    }

    static func median(_ times: [Double]) -> Double { times.sorted()[times.count / 2] }

    // MARK: Within 1 ms, 500 palettes

    @Test func yourLibrarySelectsWithin1msWith500Palettes() async throws {
        let setup = try await YourLibraryTests.setup(Self.content(500))
        defer { setup.cleanUp() }
        let m = setup.model
        #expect(m.palettes.count == 500)
        let ids = m.palettes.map(\.id)
        var times = [Double]()
        for k in 0..<200 {
            let id = ids[(k * 37) % ids.count]
            let t0 = CFAbsoluteTimeGetCurrent()
            m.selection = id
            times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
            #expect(m.selection == id && m.selected.isSelected(id))
        }
        print("SELECT your library 500: median \(Self.median(times)) ms, max \(times.max()!) ms")
        #expect(Self.median(times) < 1, "median \(Self.median(times)) ms")
        // Recently deleted's grid has the same flags.
        m.trashSelection = ids[0]
        #expect(m.trashSelected.isSelected(ids[0]))
        m.trashSelection = nil
        #expect(!m.trashSelected.isSelected(ids[0]))
    }

    @Test func libraryAndIterateSelectWithin1ms() async throws {
        let library = try await LibraryTests.model()
        let ids = library.items.map(\.id)
        var times = [Double]()
        for k in 0..<100 {
            let t0 = CFAbsoluteTimeGetCurrent()
            library.selectedID = ids[k % ids.count]
            times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        }
        #expect(Self.median(times) < 1, "library: median \(Self.median(times)) ms")

        let f = try await OpenPaletteTests.fixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let session = await OpenPaletteTests.open(f)
        let tones = try #require(session.document?.palette.tones.map(\.id))
        times = []
        for k in 0..<100 {
            let t0 = CFAbsoluteTimeGetCurrent()
            session.clickCard(tones[k % tones.count])
            times.append((CFAbsoluteTimeGetCurrent() - t0) * 1000)
        }
        #expect(Self.median(times) < 1, "iterate: median \(Self.median(times)) ms")
    }

    // MARK: The menu bar is not rebuilt on a click from card to card

    @Test func aClickFromCardToCardDoesNotRebuildTheMenus() async throws {
        let setup = try await YourLibraryTests.setup(Self.content(20))
        defer { setup.cleanUp() }
        let m = setup.model
        let session = PaletteSession()
        session.destination = .yourLibrary
        session.yourLibraryModel = m
        let ids = m.palettes.map(\.id)
        let menus = { for id in CommandID.allCases { _ = CommandState(session: session).isEnabled(id) } }

        // Nothing selected, then a card: Duplicate turns on, so the menus update.
        #expect(Self.invalidates(menus) { m.selection = ids[0] })
        #expect(CommandState(session: session).isEnabled(.duplicate))
        // Card to card: nothing the menus show changes.
        #expect(!Self.invalidates(menus) { m.selection = ids[1] })
        #expect(!Self.invalidates(menus) { m.selection = ids[7] })
        #expect(Self.invalidates(menus) { m.selection = nil })
        #expect(!CommandState(session: session).isEnabled(.duplicate))

        // Iterate: tone to tone (both unlocked) leaves the menus alone; a second tone added changes them.
        let f = try await OpenPaletteTests.fixture()
        defer { try? FileManager.default.removeItem(at: f.root) }
        let iterate = await OpenPaletteTests.open(f)
        let tones = try #require(iterate.document?.palette.tones.map(\.id))
        let iterateMenus = { for id in CommandID.allCases { _ = CommandState(session: iterate).isEnabled(id) } }
        // The fixture's first tone is locked: from it to an unlocked one, Split into two turns on (a real change).
        #expect(iterate.document!.palette.tones[0].locked && !iterate.document!.palette.tones[1].locked)
        #expect(Self.invalidates(iterateMenus) { iterate.clickCard(tones[0]) })
        #expect(Self.invalidates(iterateMenus) { iterate.clickCard(tones[1]) })
        #expect(CommandState(session: iterate).isEnabled(.splitTone))
        // Unlocked tone to unlocked tone: nothing the menus show changes.
        #expect(!Self.invalidates(iterateMenus) { iterate.clickCard(tones[2]) })
        #expect(!Self.invalidates(iterateMenus) { iterate.clickCard(tones[4]) })
        #expect(Self.invalidates(iterateMenus) { iterate.clickCard(tones[3], adding: true) })
        #expect(CommandState(session: iterate).isEnabled(.copyHex))
        #expect(!CommandState(session: iterate).isEnabled(.splitTone))

        // Topic: proposal to proposal.
        let t = try await TopicTests.fixture()
        defer { t.cleanUp() }
        let topic = TopicModel(service: TopicTests.service(t), defaults: t.defaults)
        await topic.run("misty harbour at dawn")
        let topicSession = PaletteSession()
        topicSession.destination = .topic
        topicSession.topicModel = topic
        let topicMenus = { for id in CommandID.allCases { _ = CommandState(session: topicSession).isEnabled(id) } }
        try #require(topic.selectedProposal != nil)
        #expect(!Self.invalidates(topicMenus) { topic.selected = 1 })
        #expect(!Self.invalidates(topicMenus) { topic.selected = 4 })
        #expect(CommandState(session: topicSession).isEnabled(.explain))
    }

    // MARK: Only the two cards involved update

    @Test func aClickUpdatesOnlyTheTwoCardsInvolved() async throws {
        let setup = try await YourLibraryTests.setup(Self.content(500))
        defer { setup.cleanUp() }
        let m = setup.model
        let ids = m.palettes.map(\.id)
        m.selection = ids[0]
        // Every card reads its own flag, as KSelected does in the grid.
        let reads = (0..<ids.count).map { k in { _ = m.selected.isSelected(ids[k]) } }
        var fired = [Int]()
        final class Box: @unchecked Sendable { var hit = false }
        let boxes = ids.indices.map { _ in Box() }
        for (k, read) in reads.enumerated() { withObservationTracking(read) { boxes[k].hit = true } }
        m.selection = ids[42]
        for (k, b) in boxes.enumerated() where b.hit { fired.append(k) }
        #expect(fired == [0, 42], "updated cards: \(fired)")
        // And the grid around them does not read the selection at all.
        #expect(!Self.invalidates({ _ = m.sections; _ = m.palettes }) { m.selection = ids[43] })
    }

    // MARK: The Library inspector re-selects from its cache

    @Test func theLibraryInspectorFillsFromItsCacheOnReselect() async throws {
        let m = try await LibraryTests.model()
        let ids = Array(m.items.prefix(6).map(\.id))
        for id in ids { m.selectedID = id; #expect(m.selectedDetail?.id == id) }
        let built = m.detailBuilds
        #expect(built == ids.count)
        for _ in 0..<3 { for id in ids.reversed() { m.selectedID = id; #expect(m.selectedDetail?.id == id) } }
        #expect(m.detailBuilds == built, "re-selecting built \(m.detailBuilds - built) details again")
    }

    // MARK: Source: no click waits out a double-click; selection does no I/O and starts no load

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func appFiles() throws -> [String] {
        let root = AppSource.root
        let e = FileManager.default.enumerator(at: root.appendingPathComponent("App"), includingPropertiesForKeys: nil)
        var files = [String]()
        while let u = e?.nextObject() as? URL {
            if u.pathExtension == "swift" { files.append(String(u.path.dropFirst(root.path.count + 1))) }
        }
        return files
    }

    @Test func noSelectableItemWaitsForADoubleClick() throws {
        let files = try Self.appFiles()
        #expect(files.count > 100)
        for f in files {
            let lines = try Self.source(f).components(separatedBy: "\n")
            for (n, line) in lines.enumerated() {
                let code = line.components(separatedBy: "//").first ?? ""
                // A tap counted to two holds every single click on that view until the double-click time has passed.
                #expect(!code.contains("onTapGesture(count:"), "\(f):\(n + 1): \(line)")
                // The dials' double-click reset runs beside their drag (simultaneous), which delays nothing.
                if code.contains("TapGesture(count:") {
                    #expect(code.contains(".simultaneousGesture(TapGesture(count: 2)"), "\(f):\(n + 1): \(line)")
                }
            }
        }
        // The grids and rows act on the first click, reading the click count for a double-click.
        for (f, n) in [("App/YourLibrary/YourLibraryView.swift", 3), ("App/Library/LibraryView.swift", 1),
                       ("App/Topic/TopicView.swift", 1), ("App/Iterate/HistoryViews.swift", 1),
                       ("App/Iterate/CompareView.swift", 1), ("App/Iterate/IterateView.swift", 1)] {
            #expect(try Self.source(f).components(separatedBy: ".onClick {").count - 1 == n, "\(f)")
        }
    }

    /// The body of `func name` or `var name` in `text`, by brace matching from its first `{`.
    static func body(of declaration: String, in text: String) -> String? {
        guard let start = text.range(of: declaration) else { return nil }
        guard let open = text[start.upperBound...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var i = open
        while i < text.endIndex {
            if text[i] == "{" { depth += 1 }
            if text[i] == "}" { depth -= 1; if depth == 0 { return String(text[open...i]) } }
            i = text.index(after: i)
        }
        return nil
    }

    @Test func selectingReadsNoFileAndStartsNoLoad() throws {
        // Everything a click on a card runs before the highlight draws.
        let paths: [(String, String)] = [
            ("App/YourLibrary/YourLibraryModel.swift", "var selection: UUID? {"),
            ("App/YourLibrary/YourLibraryModel.swift", "var trashSelection: UUID? {"),
            ("App/YourLibrary/YourLibraryModel.swift", "private func syncSelectionFlags()"),
            ("App/YourLibrary/YourLibraryModel.swift", "func canExportAgain(_ id: UUID)"),
            ("App/DesignSystem/Controls/KClick.swift", "func move(from old: ID?, to new: ID?)"),
            ("App/DesignSystem/Controls/KClick.swift", "func flag(_ id: ID)"),
            ("App/Library/LibraryModel.swift", "var selectedID: String? {"),
            ("App/Library/LibraryModel.swift", "var selectedDetail: LibraryDetail? {"),
            ("App/Library/LibraryModel.swift", "func detail(_ id: String) -> LibraryDetail?"),
            ("App/Topic/TopicModel.swift", "private func syncHasSelectedProposal()"),
            ("App/Session/PaletteSession+Tone.swift", "func clickCard("),
            ("App/Session/PaletteSession.swift", "private func syncToneMenu()"),
        ]
        let banned = ["store", "FileManager", "contentsOf", "Data(", "await", "Task {", "Task.detached", "DispatchQueue"]
        for (path, declaration) in paths {
            let text = try Self.source(path)
            let body = try #require(Self.body(of: declaration, in: text), "\(path): \(declaration)")
            for word in banned {
                #expect(!body.contains(word), "\(path): \(declaration) uses \(word)")
            }
        }
    }
}
