import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// Group 11 of the interaction audit's remaining groups: History, branches, Compare, and the last Iterate polish.
/// Logic, offscreen measurement (NSHostingView.fittingSize) and source only: nothing here opens a window.
@MainActor @Suite(.serialized) struct Group11Tests {
    typealias F = OpenPaletteTests
    typealias I = KMetrics.Iterate

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    static func messages(_ session: PaletteSession) -> [String] {
        session.toastCenter.toasts.compactMap { if case .message(let m) = $0.content { m } else { nil } }
    }

    /// A palette with one change, so it can branch.
    static func changed(_ f: OpenPaletteTests.Fixture) async -> PaletteSession {
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        await session.flush()
        return session
    }

    // MARK: D87: the Branch buttons say why

    @Test func theBranchButtonsBranchOrSayWhy() async throws {
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(!iterate.contains("await session.newBranch()"), "every Branch button goes through branchOrSayWhy")
        #expect(iterate.components(separatedBy: "await session.branchOrSayWhy()").count - 1 >= 2)

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let reason = try #require(session.branchUnavailableReason)
        #expect(!(await session.branchOrSayWhy()))
        #expect(Self.messages(session) == [reason])
    }

    // MARK: D98: Branch while a change is still being saved

    @Test func branchStaysOnWhileAChangeIsBeingSaved() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(session.shuffleUnlocked())
        session.pendingRecords = true
        #expect(session.canBranch)
        #expect(session.branchUnavailableReason == nil)
        session.pendingRecords = false
        // newBranch waits for the save, then branches from the change.
        #expect(await session.branchOrSayWhy())
        // Audit 2, I66: the only message is the branch's confirmation, no refusal.
        #expect(Self.messages(session) == ["Started Branch 2"])
    }

    // MARK: D100: the "Started branch" entry

    @Test func aNewBranchReadsStartedBranchInHistory() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.changed(f)
        #expect(await session.branchOrSayWhy())
        await session.flush()
        await session.openHistory()
        let entries = try #require(session.historyPanel?.entries)
        let first = try #require(entries.first)
        #expect(first.title.hasPrefix("Started branch "), "\(entries.map(\.title))")
        #expect(first.title == "Started branch Branch 2" || first.title.hasPrefix("Started branch Branch"))
        #expect(first.isCurrent)
    }

    // MARK: D110: a version's name saves on a click away

    @Test func aVersionRenameSavesWhenFocusLeaves() throws {
        var r = InlineRename()
        let id = UUID()
        let none = r.end(save: true)
        #expect(none == nil, "nothing being renamed")
        r.begin(id, name: "Version 1")
        #expect(r.editing == id && r.draft == "Version 1")
        r.draft = "Harbour"
        let ended = r.end(save: true)
        let saved = try #require(ended)
        #expect(saved.id == id && saved.name == "Harbour")
        #expect(r.editing == nil)
        let again = r.end(save: true)
        #expect(again == nil, "ends once")
        r.begin(id, name: "Harbour")
        r.draft = "Dropped"
        let dropped = r.end(save: false)
        #expect(dropped == nil, "esc drops the draft")

        let view = try Self.source("App/Iterate/HistoryViews.swift")
        #expect(view.contains(".onChange(of: nameFocused) { _, focused in if !focused { endRename(save: true) } }"))
        #expect(view.contains("endRename(save: false)"))
    }

    // MARK: D112: the history inspector scrolls as one

    @Test func theHistoryPanelScrollsAsOne() async throws {
        let view = try Self.source("App/Iterate/HistoryViews.swift")
        #expect(!view.contains("ScrollView"), "no inner scroll box")
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.changed(f)
        session.stage = .systemize
        // Every inspector scrolls as one since E65 (Group 13), Systemize's too.
        #expect(InspectorView<EmptyView>.scrolls(for: session))
        await session.openHistory()
        #expect(session.historyPanel != nil)
        #expect(InspectorView<EmptyView>.scrolls(for: session))
    }

    // MARK: D114: an edit while an earlier state is previewed

    @Test func editsWaitWhileAnEarlierStateIsPreviewed() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.changed(f)
        await session.openHistory()
        let entries = try #require(session.historyPanel?.entries)
        let earlier = try #require(entries.first { !$0.isCurrent })
        session.previewHistory(earlier.id)
        let shown = try #require(session.previewPalette)
        #expect(session.historyPreviewID == earlier.id)
        let count = session.changeCount
        let tone = try #require(session.document?.palette.tones.first { !$0.locked })

        // An edit is refused, with one notice, and the earlier state stays on show.
        #expect(!session.apply(.setLock(toneID: tone.id, locked: true)))
        #expect(Self.messages(session) == [PaletteSession.editWhilePreviewingHistory])
        session.previewLightness(tone.id, 0.4)
        session.commitLightness(tone.id, 0.4)
        #expect(!session.shuffleUnlocked())
        #expect(Self.messages(session) == [PaletteSession.editWhilePreviewingHistory], "one notice, no shuffle notice")
        #expect(session.changeCount == count)
        #expect(session.previewPalette == shown)
        #expect(session.historyPreviewID == earlier.id)
        #expect(PaletteSession.editWhilePreviewingHistory == "Restore this version to change it, or go back to now.")

        // Back to now: edits work again.
        session.cancelHistoryPreview()
        #expect(session.apply(.setLock(toneID: tone.id, locked: true)))
    }

    // MARK: D95: Compare's buttons on a narrow column

    @Test func compareButtonsNeverSqueeze() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await Self.changed(f)
        #expect(await session.branchOrSayWhy())
        await session.flush()
        // Back on main, so the branch's column is neither current nor main: Continue here, Make main and More.
        await session.openCompare()
        var model = try #require(session.compareModel)
        let mainHead = try #require(model.columns.first { $0.branch.isMain }?.branch.head)
        #expect(await session.switchBranch(to: mainHead))
        model = try #require(session.compareModel)
        let branch = try #require(model.columns.first { !$0.branch.isMain && !$0.branch.isCurrent }?.branch)

        let services = try PanelFitTests.services()
        let view = CompareView(session: session, model: model, header: AnyView(EmptyView()))
        let full = PanelFitTests.width(view.buttons(branch, makeMain: true), services)
        let short = PanelFitTests.width(view.buttons(branch, makeMain: false), services)
        #expect(short < full)
        typealias C = KMetrics.Compare
        let n = CGFloat(PaletteSession.compareLimit)
        let row = ShellLayout.mainContentSize(window: PanelFitTests.minimum, inspector: false).width
        let inner = (row - (n - 1) * C.columnGap) / n - 2 * C.columnPadding
        // The row without Make main always fits a column; the full one is chosen only where it fits.
        #expect(short <= inner, "\(short) in \(inner)")

        let source = try Self.source("App/Iterate/CompareView.swift")
        #expect(source.contains("buttons(b, makeMain: true)\n                buttons(b, makeMain: false)"))
    }

    // MARK: D20: the dials at 1200 x 760

    @Test func theDialsSit16ApartAtTheMinimumWindow() {
        let row = ShellLayout.mainContentSize(window: PanelFitTests.minimum, inspector: true).width
        let mood = row - IterateBottomLayout.mapCardWidth(row: row) - I.bottomGap
        let dials = mood - 2 * I.panelPadding - 2 * I.dialsPaddingX
        let size = MoodDialLayout.size(width: dials, height: MoodDialLayout.height(of: 88))
        #expect(size == 88)
        #expect(4 * size + 3 * I.dialMinGap <= dials + 0.5, "\(dials)")
        // The map card gives way only where it must: 1440 and up keep the drawn 300 or more.
        for w in [CGFloat(1440), 1920, 2500] {
            let r = ShellLayout.mainContentSize(window: CGSize(width: w, height: 900), inspector: true).width
            #expect(IterateBottomLayout.mapCardWidth(row: r) >= I.mapWidth, "\(w)")
        }
    }

    @Test func theNarrowerMapCardStillHoldsItsHeader() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let services = try PanelFitTests.services()
        let header = HStack {
            Text("Colour map").textStyle(KType.buttonPrimary)
            Spacer(minLength: KMetrics.Space.x8)
            KSegmented("Colour map view", selection: .constant(ColourMapGeometry.View.chroma),
                       options: [(ColourMapGeometry.View.chroma, "Chroma"), (.light, "Light")], size: .small)
                .fixedSize()
        }
        let row = ShellLayout.mainContentSize(window: PanelFitTests.minimum, inspector: true).width
        let inner = IterateBottomLayout.mapCardWidth(row: row) - 2 * I.panelPadding
        #expect(PanelFitTests.width(header, services) <= inner)
        _ = session
    }

    // MARK: D8: the values line on narrow cards

    @Test func narrowCardsDropTheValuesLineRatherThanCut() throws {
        let view = try Self.source("App/Iterate/IterateView.swift")
        let start = try #require(view.range(of: "// L, C and hue on one line"))
        let body = view[start.lowerBound...].prefix(700)
        #expect(body.contains("EmptyView()"))
        #expect(!body.contains("Text(c.values[0])"))
    }

    @Test func theValuesLineIsWiderThanACardAtTheMinimumWindow() throws {
        let services = try PanelFitTests.services()
        let line = HStack {
            ForEach(Array(["L 0.62", "C 0.124", "H 213°"].enumerated()), id: \.offset) { i, v in
                if i > 0 { Spacer(minLength: KMetrics.Space.x4) }
                Text(v).fixedSize()
            }
        }
        .textStyle(KType.monoKey)
        let width = PanelFitTests.width(line, services)
        // Seven tones across the minimum window's main panel: each card is narrower than the line, so the line goes.
        let row = ShellLayout.mainContentSize(window: PanelFitTests.minimum, inspector: true).width
        let card = (row - 6 * I.gap) / 7
        #expect(card < width, "measured \(width) in \(card)")
    }

    // MARK: D67: the in-use card hugs its samples

    @Test func theInUseCardIsAsTallAsItsSamples() async throws {
        let source = try Self.source("App/Iterate/ToneSelectedViews.swift")
        let start = try #require(source.range(of: "struct InUseCard: View {"))
        let end = try #require(source.range(of: "private func roleName(", range: start.upperBound..<source.endIndex))
        let card = source[start.lowerBound..<end.lowerBound]
        #expect(!card.contains("maxHeight: .infinity"))
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(iterate.contains("InUseCard(session: session, tone: tone)\n                        }\n                        .frame(maxHeight: .infinity, alignment: .top)"))

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let tone = try #require(session.document?.palette.tones[1])
        let services = try PanelFitTests.services()
        let natural = PanelFitTests.height(InUseCard(session: session, tone: tone), width: 600, services)
        // Its natural height, far short of the ~800 pt empty card the audit measured at 2500 x 1480.
        #expect(natural > 0 && natural < 400, "\(natural)")
    }

    // MARK: D83: the suggestion swatch's ink

    @Test func theSuggestionInkIsThePalettesHighestContrastTone() async throws {
        let light = OKLCH(L: 0.82, C: 0.08, h: 80)
        let dark = OKLCH(L: 0.2, C: 0.03, h: 260)
        let mid = OKLCH(L: 0.6, C: 0.1, h: 30)
        #expect(MissingSuggestionModel.ink(for: light, among: [mid, dark]) == dark)
        #expect(MissingSuggestionModel.ink(for: dark, among: [mid, OKLCH(L: 0.95, C: 0.01, h: 90)])
                == OKLCH(L: 0.95, C: 0.01, h: 90))

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        session.whatsMissingOpen = true
        for s in session.whatsMissing?.suggestions ?? [] {
            let others = s.strip.filter { $0 != s.colour }
            let best = others.map { WCAG.ratio($0, s.colour) }.max() ?? 1
            #expect(abs(WCAG.ratio(s.ink, s.colour) - best) < 0.001, "\(s.name)")
        }
        let view = try Self.source("App/Iterate/MissingSplitViews.swift")
        #expect(view.contains(".foregroundStyle(KTrackGradient.colour(model.ink))"))
        #expect(!view.contains("iterateSuggestionInk"))
    }
}
