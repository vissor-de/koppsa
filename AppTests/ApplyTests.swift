import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H11: Apply (screens 17, 18 and 62): previews driven by roles and tokens, the role bar, role shuffle, light and
/// dark, over a temporary store.
@MainActor @Suite(.serialized) struct ApplyTests {
    typealias F = OpenPaletteTests

    static func open(_ palette: Palette = Fixtures.fujiDawn) async throws -> (F.Fixture, PaletteSession) {
        let f = try await MissingSplitTests.fixture(palette, name: "Fuji dawn")
        let session = await F.open(f)
        session.show(.apply)
        return (f, session)
    }

    static func tone(_ session: PaletteSession, _ hex: String) -> Tone {
        session.shown.tones.first { $0.hex == hex }!
    }

    static func roleRecords(_ f: F.Fixture) async throws -> [RoleMap] {
        let log = try await f.store.loadHistory(for: f.id)
        return log.records.compactMap { if case .roles(let m) = $0.change { m } else { nil } }
    }

    /// What a paint source resolves to, straight from the roles and the token system.
    static func resolve(_ paint: ApplyPaint, _ doc: PaletteDocument, dark: Bool) throws -> OKLCH {
        switch paint {
        case .role(let role): return Roles.color(doc.roles[role], in: doc.palette)
        case .token(let id): return try doc.tokens.resolveEffective(tokenID: id, mode: dark ? .dark : .light)
        }
    }

    // MARK: Stage

    @Test func commandTwoShowsApply() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        session.show(.iterate)
        #expect(session.show(.apply))
        #expect(session.stage == .apply)
    }

    // MARK: a) Every preview colour is a role or a token

    @Test func everyPreviewColourComesFromARoleOrAToken() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let doc = try #require(session.document)
        for dark in [false, true] {
            let colours = try #require(session.applyColours(dark: dark))
            for kind in ApplyPreviewKind.allCases {
                #expect(!kind.slots.isEmpty)
                for slot in kind.slots {
                    let paint = colours.paint(slot)
                    #expect(colours.colour(slot) == (try Self.resolve(paint, doc, dark: dark)), "\(kind) \(slot) \(dark)")
                }
            }
        }
        // Screen 17 in light: the role tones as drawn.
        let light = try #require(session.applyColours(dark: false))
        #expect(NumberFormat.hex(light.colour(.ground)).lowercased() == "#efeeff")
        #expect(NumberFormat.hex(light.colour(.surface)).lowercased() == "#050d39")
        #expect(NumberFormat.hex(light.colour(.onSurface)).lowercased() == "#efeeff")
        #expect(NumberFormat.hex(light.colour(.accent)).lowercased() == "#1f40b6")
        #expect(NumberFormat.hex(light.colour(.onAccent)).lowercased() == "#efeeff")
        #expect(NumberFormat.hex(light.colour(.highlight)).lowercased() == "#fdaa24")
        #expect(NumberFormat.hex(light.colour(.onHighlight)).lowercased() == "#050d39")
    }

    @Test func contrastOnThePageMatchesScreen17() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let model = try #require(session.applyContrast)
        #expect(model.title == "5 pairs")
        #expect(model.pairs.map(\.name) == ["Night on Snow", "Snow on Night", "Night on Sunrise", "Snow on Fuji", "Fuji on Snow"])
        #expect(model.pairs.map(\.ratio) == ["16.33", "16.33", "9.75", "7.44", "7.44"])
        #expect(model.pairs.allSatisfy { $0.grade == .aa })
        #expect(model.hint == "All five pairs pass 4.5:1 for small text. The weakest is Snow on Fuji at 7.44:1.")
        session.applyPreview = .app
        let app = try #require(session.applyContrast)
        #expect(app.title == "4 pairs")
        #expect(app.pairs.map(\.name) == ["Text on background", "Text on cards", "Label on accent", "Label on highlight"])
        #expect(app.pairs.map(\.ratio) == ["16.33", "16.33", "7.44", "9.75"])
    }

    @Test func roleBarShowsTheAssignedTones() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        #expect(session.roleBar.map(\.title) == ["Background", "Surface", "Text", "Accent", "Highlight"])
        #expect(session.roleBar.map(\.toneName) == ["Snow", "Night", "Night", "Fuji", "Sunrise"])
    }

    // MARK: b) Changing a role

    @Test func changingARoleRecordsOneChangeAndRebuildsTokens() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let before = try #require(session.document)
        let reed = Self.tone(session, "#C85C2E")
        #expect(session.setRole(.accent, to: reed.id))
        let doc = try #require(session.document)
        #expect(doc.roles.accent == .tone(reed.id))
        #expect(doc.tokens == TokenSystem.rebuild(from: before.tokens, palette: doc.palette, roles: doc.roles,
                                                  naming: f.naming))
        let colours = try #require(session.applyColours(dark: false))
        #expect(colours.colour(.accent) == Roles.color(.tone(reed.id), in: doc.palette))
        let dark = try #require(session.applyColours(dark: true))
        #expect(dark.colour(.accent) == (try doc.tokens.resolveEffective(tokenID: "accent", mode: .dark)))
        await session.flush()
        #expect(try await Self.roleRecords(f) == [doc.roles])
        // The same tone again changes nothing and records nothing.
        #expect(!session.setRole(.accent, to: reed.id))
        await session.flush()
        #expect(try await Self.roleRecords(f).count == 1)
    }

    @Test func aToneHeldByAnotherRoleSwapsAndSurfaceMayShareText() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let snow = Self.tone(session, "#EFEEFF"), night = Self.tone(session, "#050D39")
        #expect(session.setRole(.background, to: night.id))
        let m = try #require(session.document?.roles)
        #expect(m.background == .tone(night.id))
        #expect(m.text == .tone(snow.id))
        #expect(m.surface != m.background)
        // Highlight stays at least 60° from the accent: the menu offers no tone closer than that.
        let fuji = Self.tone(session, "#1F40B6")
        let offered = session.roleChoices(for: .highlight)
        for c in offered where c.enabled && c.toneID != fuji.id {
            let t = session.shown.displayed.tones.first { $0.id == c.toneID }!
            let accent = Roles.color(m.accent, in: session.shown)
            #expect(abs(Hue.difference(from: accent.h, to: t.color.h)) >= 60)
        }
    }

    // MARK: c) Role shuffle

    /// Group 4 (E5): opening the grid changes nothing; a card is one change.
    @Test func roleShuffleOpensWithoutAChangeAndAPickIsOneChange() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let before = try #require(session.document?.roles)
        let changes = session.changeCount
        #expect(session.roleShuffle())
        #expect(session.roleShuffleOpen)
        #expect(session.document?.roles == before && session.changeCount == changes)
        await session.flush()
        #expect(try await Self.roleRecords(f).isEmpty)
        // The grid: the current mapping first, then the engine's other options.
        let grid = try #require(session.roleShuffleModel)
        #expect(grid.options.count == 6)
        #expect(grid.options[0].map == before && grid.options[0].label == "Current")
        // Shuffle again (⇧R in the grid) reorders the others and still changes nothing.
        #expect(session.roleShuffle())
        #expect(session.document?.roles == before && session.roleShuffleOpen)
        let again = try #require(session.roleShuffleModel)
        #expect(Set(again.options.map(\.map)) == Set(grid.options.map(\.map)))
        // Picking one is one change, and closes the grid.
        let chosen = again.options[1].map
        #expect(session.pickRoleOption(1))
        #expect(!session.roleShuffleOpen && session.document?.roles == chosen)
        await session.flush()
        #expect(try await Self.roleRecords(f) == [chosen])
    }

    @Test func roleShuffleWithNoOtherMappingRecordsNothing() async throws {
        let two = try Palette(name: "Two", tones: [Tone(color: OKLCH(hex: "#efeeff")!, weight: 1),
                                                   Tone(color: OKLCH(hex: "#050d39")!, weight: 1)], source: .manual)
        #expect(Roles.shuffled(for: two).count == 1)
        let (f, session) = try await Self.open(two)
        defer { f.cleanUp() }
        // The grid opens with Current alone; nothing is recorded.
        #expect(session.roleShuffle())
        #expect(session.roleShuffleModel?.options.count == 1)
        await session.flush()
        #expect(try await Self.roleRecords(f).isEmpty)
    }

    @Test func roleShuffleGridLabelsMatchScreen18() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        session.openRoleShuffle()
        let grid = try #require(session.roleShuffleModel)
        #expect(grid.title == "Role shuffle")
        #expect(grid.subtitle == "Same five tones, six ways to spread them")
        #expect(grid.options[0].label == "Current")
        #expect(grid.options[0].text == "16.3" && grid.options[0].accent == "7.4")
        #expect(grid.options[1].label == "Night ground")
        #expect(grid.options[1].text == "16.3" && grid.options[1].accent == "9.8")
        // A card whose ground was already shown names its accent (screen 18's last card).
        let seen = Set(grid.options.prefix(1).map(\.map.background))
        for o in grid.options.dropFirst() where seen.contains(o.map.background) {
            #expect(o.label.hasSuffix(" accent"))
        }
        // Picking the current mapping closes the grid and changes nothing (E19).
        let roles = session.document?.roles
        #expect(session.pickRoleOption(0))
        #expect(!session.roleShuffleOpen && session.document?.roles == roles)
    }

    // MARK: d) Light and dark

    @Test func dSwitchesBetweenRolesAndTheDarkTokens() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        let doc = try #require(session.document)
        #expect(!session.applyDark)
        session.toggleApplyMode()
        #expect(session.applyDark)
        let dark = try #require(session.applyColours)
        for (slot, token) in [(ApplySlot.ground, "bg"), (.text, "text.primary"), (.surface, "surface"),
                              (.accent, "accent"), (.onAccent, "text.on-accent"), (.accentText, "text.accent")] {
            #expect(dark.paint(slot) == .token(token))
            #expect(dark.colour(slot) == (try doc.tokens.resolveEffective(tokenID: token, mode: .dark)))
        }
        session.toggleApplyMode()
        let light = try #require(session.applyColours)
        #expect(light.paint(.ground) == .role(.background))
        #expect(light.colour(.ground) == Roles.color(doc.roles.background, in: doc.palette))
        #expect(ApplyKey.action(characters: "d", modifiers: []) == .toggleMode)
        #expect(ApplyKey.action(characters: "R", modifiers: [.shift]) == .roleShuffle)
    }

    // MARK: e) Thumbnails

    @Test func roleThumbnailsAreCachedPerState() async throws {
        let (f, session) = try await Self.open()
        defer { f.cleanUp() }
        session.openRoleShuffle()
        let grid = try #require(session.roleShuffleModel)
        let start = session.roleThumbnailRenders
        for o in grid.options { #expect(session.roleThumbnail(o.map) != nil) }
        #expect(session.roleThumbnailRenders == start + grid.options.count)
        for o in grid.options { _ = session.roleThumbnail(o.map) }
        #expect(session.roleThumbnailRenders == start + grid.options.count)
        // A change of state renders them again.
        #expect(session.shuffleUnlocked())
        let again = try #require(session.roleShuffleModel)
        _ = session.roleThumbnail(again.options[0].map)
        #expect(session.roleThumbnailRenders == start + grid.options.count + 1)
    }

    // MARK: g) Preview content

    @Test func previewContentIsTheDesignCopyWithNoRealNames() {
        #expect(ApplyCopy.replacedNames.isEmpty)
        let all = ApplyCopy.all.joined(separator: " ")
        for name in ApplyCopy.replacedNames { #expect(!all.contains(name.original)) }
        #expect(ApplyCopy.page.studio == "Oriel")
        #expect(ApplyCopy.page.headline == ["Design systems", "that hold up."])
        #expect(ApplyCopy.app.rows.map(\.name) == ["Spring campaign", "Annual report", "Onboarding flow",
                                                   "Pricing page", "Investor deck", "Help centre"])
    }
}
