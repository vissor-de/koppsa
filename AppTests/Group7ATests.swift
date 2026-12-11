import Foundation
import KoppsaColor
import KoppsaStore
import Testing
@testable import Koppsa

/// Group 7A of the interaction audit: Settings controls, the Seed field's parser, branch rename and Make main, and
/// the Library's collection chips below 1320 wide. Logic only: nothing here opens a window.
@MainActor @Suite(.serialized) struct Group7ATests {
    typealias F = OpenPaletteTests

    // MARK: Settings (A100 to A109, A27)

    /// The controls for features the app does not have are gone; the rest persist and apply (SettingsTests covers
    /// each remaining one: keys, relaunch, and what it changes). Check now and Check automatically came back with
    /// the update check (I1, UpdateCheckTests); Channel stays out.
    @Test func removedSettingsControlsAreGone() {
        let all = SettingsCopy.all
        for gone in ["Default preset", "Token names", "Comments in files", "Channel"] {
            #expect(!all.contains(gone), "\(gone) is still in Settings")
        }
        for kept in ["Appearance", "Working gamut", "Hex values", "Default folder", "Dark mode switch"] {
            #expect(all.contains { $0.hasPrefix(kept) }, "\(kept) is missing")
        }
    }

    @Test func remainingSettingsPersistAcrossARelaunch() throws {
        let d = try #require(UserDefaults(suiteName: "koppsa-7a-\(UUID().uuidString)"))
        let s = AppSettings(defaults: d)
        s.appearance = .dark
        s.hexCase = .uppercase
        s.showLCH = false
        s.exportRamps = .onlyUsed
        let again = AppSettings(defaults: d)
        #expect(again.appearance == .dark && again.hexCase == .uppercase && !again.showLCH && again.exportRamps == .onlyUsed)
    }

    @Test func disabledControlsDraw40PercentAndEnabledFull() {
        #expect(KMetrics.Control.opacity(enabled: true) == 1)
        #expect(KMetrics.Control.opacity(enabled: false) == 0.4)
    }

    // MARK: Seed field (C47, C48)

    static func hex(_ text: String) -> String? { SeedColourParser.parse(text)?.colour.hex.lowercased() }

    /// Valid inputs in every format, each with the sRGB colour it reads as.
    static let valid: [(String, String)] = [
        ("#1f40b6", "#1f40b6"),
        ("1F40B6", "#1f40b6"),
        ("#f00", "#ff0000"),
        ("f00", "#ff0000"),
        ("#ff000080", "#ff0000"),
        ("#f008", "#ff0000"),
        ("rgb(255, 0, 0)", "#ff0000"),
        ("RGB( 0 128 255 )", "#0080ff"),
        ("rgba(0, 255, 0, 0.5)", "#00ff00"),
        ("rgb(100% 0% 0%)", "#ff0000"),
        ("rgb(0 0 255 / 50%)", "#0000ff"),
        ("hsl(0, 100%, 50%)", "#ff0000"),
        ("hsl(120deg 100% 25%)", "#008000"),
        ("hsla(240, 100%, 50%, 0.3)", "#0000ff"),
        ("hsl(0.5turn 100% 50%)", "#00ffff"),
        ("rebeccapurple", "#663399"),
        ("  CornflowerBlue  ", "#6495ed"),
        ("white", "#ffffff"),
        ("color(srgb 1 0 0)", "#ff0000"),
    ]

    @Test func seedParserReadsEveryFormat() {
        for (input, expected) in Self.valid {
            #expect(Self.hex(input) == expected, "\(input)")
            #expect(SeedColourParser.parse(input)?.clamped == false, "\(input) should not clamp")
        }
    }

    @Test func seedParserReadsOKLCHAndOKLab() throws {
        let fuji = try #require(OKLCH(hex: "#1f40b6"))
        for input in ["oklch(\(fuji.L * 100)% \(fuji.C) \(fuji.h))", "oklch(\(fuji.L) \(fuji.C) \(fuji.h))",
                      "OKLCH( \(fuji.L), \(fuji.C), \(fuji.h) )"] {
            #expect(Self.hex(input) == "#1f40b6", "\(input)")
        }
        let lab = fuji.lab
        #expect(Self.hex("oklab(\(lab.L) \(lab.a) \(lab.b))") == "#1f40b6")
        #expect(Self.hex("oklab(\(lab.L * 100)% \(lab.a) \(lab.b))") == "#1f40b6")
    }

    @Test func outOfGamutInputIsClampedToSRGB() throws {
        for input in ["color(display-p3 0 1 0)", "oklch(70% 0.4 145)", "rgb(300, 0, 0)", "oklab(0.7 0.3 0.2)"] {
            let r = try #require(SeedColourParser.parse(input), "\(input)")
            #expect(r.clamped, "\(input) should clamp")
            #expect(r.colour.isInGamut(.sRGB), "\(input) should land in sRGB")
        }
        #expect(SeedColourParser.parse("color(display-p3 0.5 0.5 0.5)")?.clamped == false)
    }

    static let invalid = ["", "   ", "#", "#12", "#12345", "#12345g", "blu", "notacolour", "rgb(1, 2)", "rgb(a, b, c)",
                          "hsl(0, 100%)", "oklch(0.5 0.1)", "oklch(a b c)", "oklch(143% 0.1 20)", "color(rec2020 1 0 0)",
                          "rgb(1, 2, 3, 4, 5)"]

    @Test func seedParserRejectsWhatItCannotRead() {
        for input in Self.invalid { #expect(SeedColourParser.parse(input) == nil, "\(input) should be rejected") }
        #expect(Self.valid.count + 5 + 4 + Self.invalid.count >= 25)
    }

    @Test func seedFieldShowsTheErrorAndKeepsTheLastSeed() throws {
        let model = SeedDoorModel()
        model.setText("#1f40b6")
        let seed = model.seed
        #expect(model.error == nil && model.note == nil)
        model.setText("not a colour")
        model.commit()
        #expect(model.error == "Not a colour Koppsa can read")
        #expect(model.seed == seed)
        model.setText("color(display-p3 0 1 0)")
        model.commit()
        #expect(model.error == nil && model.note == "clamped to sRGB")
        #expect(model.seed.isInGamut(.sRGB))
        model.setText("")
        #expect(model.error == nil)
    }

    // MARK: Branches (D91, D93)

    /// A palette with main and one more branch ("Branch 2"), the cursor on Branch 2.
    static func twoBranches(_ f: F.Fixture) async -> PaletteSession {
        let session = await F.open(f)
        _ = session.shuffleUnlocked()
        _ = session.shuffleUnlocked()
        await session.flush()
        _ = await session.undo()
        _ = await session.newBranch()
        await session.syncHistory()
        return session
    }

    @Test func uniqueNamesAddTwoThenThreeIgnoringCase() {
        #expect(PaletteSession.uniqueBranchName("Warm", taken: ["Cool"]) == "Warm")
        #expect(PaletteSession.uniqueBranchName("Warm", taken: ["warm"]) == "Warm 2")
        #expect(PaletteSession.uniqueBranchName("Warm", taken: ["WARM", "warm 2"]) == "Warm 3")
    }

    @Test func renameTrimsRejectsEmptyAndMakesClashesUnique() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.twoBranches(f)
        let branch = try #require(session.branchList.last)
        let mainName = try #require(session.branchList.first?.name)
        #expect(session.renameBranch(branch.head, to: "   ") == nil)
        #expect(session.branchList.last?.name == "Branch 2")
        #expect(session.renameBranch(branch.head, to: "  Warmer  ") == "Warmer")
        #expect(session.branchList.last?.name == "Warmer")
        #expect(session.renameBranch(branch.head, to: mainName.uppercased()) == "\(mainName.uppercased()) 2")
        // Undo puts the previous name back, redo the new one.
        #expect(await session.undo())
        #expect(session.branchList.last?.name == "Warmer")
        #expect(await session.redo())
        #expect(session.branchList.last?.name == "\(mainName.uppercased()) 2")
        // Saved with the palette.
        await session.flush()
        let doc = try await f.store.load(f.id)
        #expect(doc.branchNames[branch.head] == "\(mainName.uppercased()) 2")
    }

    @Test func makeMainSwapsAndOneUndoPutsItBack() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.twoBranches(f)
        let before = session.branchList
        #expect(before.count == 2 && before[0].isMain)
        let cursor = session.document!.historyCursor
        #expect(session.makeMain(before[1].head))
        let after = session.branchList
        #expect(after[0].head == before[1].head && after[0].isMain && after[0].label == "main")
        #expect(after[0].name == "Branch 2")
        #expect(after[1].head == before[0].head && !after[1].isMain && after[1].name == "previous main")
        #expect(session.document!.historyCursor == cursor, "Make main moves no cursor")
        #expect(!session.makeMain(after[0].head), "the main branch is already main")

        // It survives saving.
        await session.flush()
        let doc = try await f.store.load(f.id)
        #expect(doc.mainHead == before[1].head)

        // One ⌘Z puts main and the names back; ⇧⌘Z does it again.
        #expect(session.canUndo)
        #expect(await session.undo())
        #expect(session.branchList.map(\.head) == before.map(\.head))
        #expect(session.branchList.map(\.name) == before.map(\.name))
        #expect(session.document!.historyCursor == cursor)
        #expect(await session.redo())
        #expect(session.branchList[0].head == before[1].head)

        // Making the old line main again names the demoted one uniquely.
        #expect(session.makeMain(before[0].head))
        #expect(session.branchList[0].head == before[0].head && session.branchList[0].name == "previous main")
        #expect(session.branchList[1].name == "previous main 2")
    }

    @Test func mainFollowsItsBranchWhenItGetsLaterChanges() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.twoBranches(f)
        let branch = try #require(session.branchList.last)
        #expect(session.makeMain(branch.head))
        #expect(session.shuffleUnlocked())
        await session.syncHistory()
        let list = session.branchList
        #expect(list[0].isMain && list[0].isCurrent && list[0].head != branch.head)
        #expect(session.document!.mainHead == list[0].head)
    }

    // MARK: Library collections below 1320 (A10, B55)

    @Test func collectionChipsShowBelow1320Only() {
        #expect(LibraryModel.showsCollectionChips(windowWidth: 1200))
        #expect(LibraryModel.showsCollectionChips(windowWidth: 1319))
        #expect(!LibraryModel.showsCollectionChips(windowWidth: 1320))
        #expect(!LibraryModel.showsCollectionChips(windowWidth: 1600))
    }

    @Test func collectionChipsFilterLikeTheSidebar() async throws {
        let m = try await LibraryTests.model()
        let chips = m.collectionChips
        #expect(chips.first?.title == "All" && chips.first?.selected == true)
        #expect(chips.count == 1 + m.groups.count, "facets start closed")
        for (chip, group) in zip(chips.dropFirst(), m.groups) { #expect(chip.title == group.title && chip.count == group.count) }

        // An editorial chip selects its collection, as its sidebar row does.
        if let editorial = chips.first(where: { if case .select(.editorial) = $0.action { true } else { false } }) {
            await m.perform(editorial)
            guard case .select(let ref) = editorial.action else { return }
            #expect(m.collection == ref)
            #expect(m.items.map(\.id) == m.catalog.ids(in: ref))
        }

        // A facet chip opens its collections after it; one of them filters the grid.
        let facetIndex = try #require(m.collectionChips.firstIndex { if case .toggle = $0.action { true } else { false } })
        await m.perform(m.collectionChips[facetIndex])
        let opened = m.collectionChips
        #expect(opened[facetIndex].selected)
        let child = opened[facetIndex + 1]
        guard case .select(let ref) = child.action else { Issue.record("no collection after the facet"); return }
        await m.perform(child)
        #expect(m.collection == ref)
        #expect(m.items.map(\.id) == m.catalog.ids(in: ref))
        #expect(m.collectionChips.first { $0.id == child.id }?.selected == true)

        // All goes back to the whole library.
        await m.perform(m.collectionChips[0])
        #expect(m.collection == .all && m.items.count == m.catalog.ids(in: .all).count)
    }
}
