import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import SwiftUI
import Testing
@testable import Koppsa

/// Group 12 of the interaction audit's remaining groups: Apply and Systemize, the main job. Logic, offscreen
/// measurement (NSHostingView.fittingSize) and source only: nothing here opens a window.
@MainActor @Suite(.serialized) struct Group12Tests {
    typealias F = OpenPaletteTests
    typealias S = SystemizeTests

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    static func height<V: View>(_ view: V, width: CGFloat) throws -> CGFloat {
        PanelFitTests.height(view, width: width, try PanelFitTests.services())
    }

    static func roleRecords(_ f: F.Fixture) async throws -> Int {
        let log = try await f.store.loadHistory(for: f.id)
        return log.records.filter { if case .roles = $0.change { true } else { false } }.count
    }

    // MARK: E6: the role bar

    @Test func aRoleMenuPickIsOneChangeAndRebuildsTheTokens() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(session.show(.apply))
        let doc = try #require(session.document)
        let choice = try #require(session.roleChoices(for: .surface).first { !$0.selected && $0.enabled })
        let before = try await Self.roleRecords(f)
        let tokens = doc.tokens
        #expect(session.setRole(.surface, to: choice.toneID))
        await session.flush()
        #expect(try await Self.roleRecords(f) == before + 1)
        #expect(session.document?.roles.surface == .tone(choice.toneID))
        #expect(session.document?.tokens != tokens, "tokens rebuilt from the new roles")
    }

    @Test func theRoleCardsAreDrawnWholeInTheirMenus() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        // Measured: a borderless menu flattens a custom label to one text line (16 pt); the card is 48 pt and more.
        let bar = try Self.height(RoleBar(session: session), width: 1000)
        typealias M = KMetrics.Apply
        #expect(bar >= M.roleSwatch + M.rolePadding.top + M.rolePadding.bottom, "\(bar)")
        let view = try Self.source("App/Apply/ApplyView.swift")
        #expect(!view.contains(".menuStyle(.borderlessButton)"))
    }

    // MARK: E4: ⇧R after focus moves inside Apply

    @Test func applyTakesItsKeysBackAfterAChangeElsewhere() throws {
        #expect(PageKeys.reclaims(textHasFocus: false))
        #expect(!PageKeys.reclaims(textHasFocus: true), "a text field being typed in keeps its keys")
        let view = try Self.source("App/Apply/ApplyView.swift")
        for hook in ["session.changeCount", "session.applyDark", "session.applyPreview", "session.applyCompact",
                     "session.roleShuffleOpen"] {
            #expect(view.contains(".onChange(of: \(hook)) { reclaim() }"), "\(hook)")
        }
        #expect(ApplyKey.action(characters: "R", modifiers: .shift) == .roleShuffle)
    }

    // MARK: E36: Systemize keys after focus moves

    @Test func systemizeTakesItsKeysBackAfterAChangeElsewhere() throws {
        let view = try Self.source("App/Systemize/SystemizeView.swift")
        for hook in ["session.changeCount", "session.systemizeSelection", "session.systemizeDark"] {
            #expect(view.contains(".onChange(of: \(hook)) { reclaim() }"), "\(hook)")
        }
        #expect(SystemizeKey.action(characters: "p", modifiers: []) == .pin)
        #expect(SystemizeKey.action(characters: "f", modifiers: []) == .nextFailure)
    }

    // MARK: E16: Fix in Systemize selects the failing token

    @Test func fixInSystemizeSelectsTheFailingToken() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        #expect(session.show(.apply))
        session.applyPreview = .app
        #expect(session.applyContrast?.action == "Fix in Systemize")
        session.systemizeSelection = nil
        #expect(session.openSystemizeFromApply())
        #expect(session.stage == .systemize)
        // Fuji dawn fails text.on-accent in light (screen 20).
        #expect(session.systemizeSelection == .token("text.on-accent"))
        #expect(session.systemizeMode == .light && !session.systemizeDark)
        // The pair's token: the label on the accent is text.on-accent.
        let pairs = try #require(session.applyContrast?.pairs)
        #expect(pairs.first { $0.name == "Label on accent" }?.tokenID == "text.on-accent")
        #expect(pairs.first { $0.name == "Text on background" }?.tokenID == "text.primary")
        let view = try Self.source("App/Apply/ApplyView.swift")
        #expect(view.contains("Button { session.openSystemizeFromApply() }"))
    }

    // MARK: E17: Density

    @Test func compactDensityTightensTheAppPreview() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let colours = try #require(session.applyColours(dark: false))
        #expect(AppPreviewMetrics.density(compact: false) == 1)
        #expect(AppPreviewMetrics.density(compact: true) == 0.8)
        let comfortable = try Self.height(AppPreview(colours: colours).fixedSize(horizontal: false, vertical: true),
                                          width: KMetrics.Apply.referenceWidth)
        let compact = try Self.height(AppPreview(colours: colours, compact: true).fixedSize(horizontal: false, vertical: true),
                                      width: KMetrics.Apply.referenceWidth)
        #expect(compact < comfortable, "\(compact) < \(comfortable)")
        let view = try Self.source("App/Apply/ApplyView.swift")
        #expect(!view.contains("selection: .constant(0)"))
        #expect(view.contains("AppPreview(colours: colours, compact: session.applyCompact)"))
    }

    // MARK: E9: role markers

    @Test func theRoleBarMarksALowAccentAndASynthesisedRole() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        var doc = try #require(session.document)
        #expect(session.roleBar.allSatisfy { $0.marker == nil })
        var map = doc.roles
        map.lowContrastAccent = true
        map.surface = .synthesised(OKLCH(L: 0.97, C: 0.01, h: 90))
        doc.roles = map
        session.document = doc
        let bar = session.roleBar
        #expect(bar.first { $0.role == .accent }?.marker == "Accent is below 3:1 on the background")
        #expect(bar.first { $0.role == .surface }?.marker == "Added for contrast")
        #expect(bar.first { $0.role == .text }?.marker == nil)
        let view = try Self.source("App/Apply/ApplyView.swift")
        #expect(view.contains("if let marker = item.marker {"))
    }

    // MARK: E48: the failure banner in dark mode

    @Test func darkFailuresGetTheBannerOverTheDarkView() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let system = try S.tokens(session)
        let neutral = try #require(system.ramps.first { $0.name == "neutral" })
        // text.primary pinned in dark on a step next to the dark ground: enforcement leaves it, so it fails.
        #expect(session.togglePin("text.primary"))
        #expect(session.repoint("text.primary", mode: .dark, to: StepRef(rampID: neutral.id, step: 9)))
        let dark = try #require(session.failureBanner(.dark))
        #expect(dark.mode == .dark)
        #expect(dark.title.hasSuffix("in dark mode"))
        session.setSystemizeDark(true)
        #expect(session.failureBanner?.mode == .dark)
        session.setSystemizeDark(false)
        #expect(session.failureBanner?.mode == .light)
        let view = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(view.contains("if let banner = session.failureBanner(.dark) { SystemizeFailureCard("))

        // E49: Fix all reads the banner's mode: it moves the dark tokens that are not pinned, then only the pinned
        // one is left, so it is off and says why.
        #expect(!session.fixAllEdits(.dark).isEmpty)
        #expect(session.fixAllUnavailableReason(.dark) == nil)
        #expect(session.fixAll(.dark))
        let left = session.systemizeFailures.filter { $0.mode == .dark }
        #expect(left.allSatisfy { f in session.pinnedFailures.contains(f) }, "\(left)")
        #expect(session.fixAllUnavailableReason(.dark)?.hasPrefix("Only pinned tokens fail here") == true)
        // Unpinned, enforcement moves it to a passing step: no dark failure, no banner.
        #expect(session.togglePin("text.primary"))
        #expect(!session.systemizeFailures.contains { $0.mode == .dark && $0.tokenID == "text.primary" })
    }

    // MARK: E49: Fix all says why it is off

    @Test func fixAllSaysWhyWhenOnlyPinnedTokensFail() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        // Fuji dawn: text.on-accent fails against the pinned accent (screen 20).
        #expect(session.fixAllEdits(.light).isEmpty)
        #expect(session.fixAllUnavailableReason(.light)
                == "Only pinned tokens fail here, and Koppsa never moves a pinned token. Choose a fix in the inspector.")
        let view = try Self.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(view.contains(".disabled(reason != nil)"))
        #expect(view.contains(".help(reason ?? "))
    }

    // MARK: E53: the inspector opens on the failing token

    @Test func theInspectorDefaultsToTheFailingToken() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        session.systemizeSelection = nil
        #expect(session.systemizeShown == .token("text.on-accent"))
        #expect(session.failureInspector("text.on-accent") != nil)
    }

    // MARK: E38: the Light and Dark cells re-point, on a ramp with its own steps

    @Test func theLightAndDarkCellsRepointOnACustomRamp() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let fuji = try SystemizeFailureTests.fuji(session)
        #expect(session.setRampSteps(fuji.id, .nine))
        let ramp = try #require(session.systemize?.ramps.first { $0.id == fuji.id })
        #expect(ramp.steps.count == 9)
        let light = ramp.steps[6].ref, dark = ramp.steps[2].ref
        // The cell's menu runs selectToken then repoint for its column's mode.
        session.selectToken("text.accent", mode: .light)
        #expect(session.repoint("text.accent", mode: .light, to: light))
        session.selectToken("text.accent", mode: .dark)
        #expect(session.repoint("text.accent", mode: .dark, to: dark))
        let token = try #require(try S.tokens(session).semantic.first { $0.id == "text.accent" })
        #expect(token.light == light && token.dark == dark)
        #expect(token.userSetLight && token.userSetDark)
        let row = try #require(session.systemize?.tokens.first { $0.id == "text.accent" })
        #expect(row.cell(.light).ref == (try S.tokens(session)).enforced["text.accent"]?[.light]?.effective)

        // The cell is drawn whole: swatch and label.
        let view = try Self.source("App/Systemize/SystemizeView.swift")
        #expect(!view.contains(".menuStyle(.borderlessButton)"))
    }

    // MARK: E8: drop a swatch onto a role

    @Test func aSwatchDroppedOnARoleAssignsItsTone() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let doc = try #require(session.document)
        let shown = doc.palette.displayed.tones
        let target = try #require(shown.first { doc.roles.surface != .tone($0.id) && doc.roles.background != .tone($0.id) })
        // A hex in any copy format names the tone.
        #expect(session.droppedTone("background: \(target.hex.uppercased());") == target.id)
        #expect(session.droppedTone(target.id.uuidString) == target.id)
        #expect(session.dropOnRole(.surface, text: target.hex))
        #expect(session.document?.roles.surface == .tone(target.id))
        // A role card drags its tone.
        #expect(session.roleDragText(.surface) == target.id.uuidString)
        // A colour that is not one of the palette's tones says so.
        #expect(!session.dropOnRole(.text, text: "#123456"))
        #expect(Self.messages(session) == [PaletteSession.dropNotATone])
        let view = try Self.source("App/Apply/ApplyView.swift")
        #expect(view.contains(".dropDestination(for: String.self)"))
        #expect(view.contains(".draggable(session.roleDragText(item.role))"))
    }

    // MARK: E10: Reset roles and the hover contrast marks

    @Test func resetRolesRestoresThePalettesOwnRoles() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let auto = try #require(session.automaticRoles)
        if session.document?.roles != auto { #expect(session.resetRoles()) }
        #expect(session.resetRolesUnavailableReason == "The roles are already the palette’s own")
        #expect(!session.resetRoles())
        let choice = try #require(session.roleChoices(for: .surface).first { !$0.selected && $0.enabled })
        #expect(session.setRole(.surface, to: choice.toneID))
        #expect(session.resetRolesUnavailableReason == nil)
        let count = session.changeCount
        #expect(session.resetRoles())
        #expect(session.changeCount == count + 1)
        #expect(session.document?.roles == auto)
    }

    @Test func everyPreviewTextShowsItsContrastOnHover() async throws {
        let (f, session) = try await S.open()
        defer { f.cleanUp() }
        let colours = try #require(session.applyColours(dark: false))
        let mark = ContrastMark.text(colours, ink: .text, on: .ground)
        #expect(mark.hasSuffix("AA, passes 4.5:1"))
        let r = WCAG.ratio(colours.colour(.onAccent).mapped(to: .sRGB), colours.colour(.accent).mapped(to: .sRGB))
        let low = ContrastMark.text(colours, ink: .onAccent, on: .accent)
        #expect(low.hasPrefix(String(format: "%.2f:1, ", r)), "\(low)")
        #expect(low.contains(ToneInspectorModel.Grade(r).title))
        // Every Text in the two previews carries a mark.
        let source = try Self.source("App/Apply/PreviewViews.swift")
        let start = try #require(source.range(of: "struct PagePreview: View {"))
        let body = source[start.lowerBound...]
        let texts = body.components(separatedBy: "Text(").count - 1
        let marks = body.components(separatedBy: ".contrastMark(").count - 1
        #expect(texts == marks, "\(texts) texts, \(marks) marks")
    }
}
