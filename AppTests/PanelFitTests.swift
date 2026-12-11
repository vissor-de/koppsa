import AppKit
import KoppsaEngine
import KoppsaLibrary
import SwiftUI
import Testing
@testable import Koppsa

/// Group 1 of docs/notes/interaction-audit.md: the panels that overflowed at 1200 x 760. Each panel is measured
/// offscreen with NSHostingView.fittingSize (its least height, as FitOrScroll measures it); nothing is put on screen.
@MainActor @Suite(.serialized) struct PanelFitTests {
    typealias I = KMetrics.Iterate
    static let minimum = CGSize(width: 1200, height: 760)
    static let large = CGSize(width: 2500, height: 1480)
    /// Audit 4: 1320 x 760, the narrowest window that shows the inspector with the sidebar.
    static let inspectorEdge = CGSize(width: 1320, height: 760)
    static let windows = [minimum, inspectorEdge, CGSize(width: 1440, height: 900), large]

    static func services() throws -> AppServices {
        let data = try AppServices.bundledTopicData()
        return AppServices(store: nil, library: .bundled(data: data), topicData: data)
    }

    /// The least height of `view` at `width`.
    static func height<V: View>(_ view: V, width: CGFloat, _ services: AppServices) -> CGFloat {
        NSHostingView(rootView: view.environment(services).frame(width: width).fixedSize(horizontal: false, vertical: true))
            .fittingSize.height
    }

    static func width<V: View>(_ view: V, _ services: AppServices) -> CGFloat {
        NSHostingView(rootView: view.environment(services).fixedSize()).fittingSize.width
    }

    /// The inspector's content box at a window size: the column less the panel's padding.
    static func inspectorContent(_ window: CGSize) -> CGSize {
        typealias S = KMetrics.Shell
        return CGSize(width: S.inspectorWidth - 2 * S.inspectorPadding,
                      height: window.height - S.toolbarHeight - S.gap - 2 * S.inspectorPadding)
    }

    // MARK: D66, D85, D113: Iterate's modes fit the main panel at every size

    @Test func iterateModesFitTheMainPanel() async throws {
        let f = try await OpenPaletteTests.fixture()
        let session = await OpenPaletteTests.open(f)
        let services = try Self.services()
        // A little history to preview.
        session.shuffleUnlocked()
        session.shuffleUnlocked()
        await session.settled()
        for window in Self.windows {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            func least() -> CGFloat { Self.height(IterateView(session: session), width: box.width, services) }

            #expect(least() <= box.height, "default at \(window): \(least()) in \(box.height)")

            // D66: tone by tone.
            session.select(session.document!.palette.tones[0].id)
            session.openToneByTone()
            #expect(session.showsToneAlternatives)
            #expect(least() <= box.height, "tone by tone at \(window): \(least()) in \(box.height)")
            session.closeToneByTone()

            // D85: What's missing.
            session.toggleWhatsMissing()
            #expect(session.whatsMissing != nil)
            #expect(least() <= box.height, "What’s missing at \(window): \(least()) in \(box.height)")
            session.toggleWhatsMissing()

            // D113: a history preview.
            await session.openHistory()
            let entries = try #require(session.historyPanel?.entries)
            session.previewHistory(try #require(entries.last { !$0.isCurrent }).id)
            #expect(session.historyPreview != nil)
            #expect(least() <= box.height, "history preview at \(window): \(least()) in \(box.height)")
            session.closeHistory()

            // These pages scroll as one only past their least layout, never in a box inside them.
            #expect(MainArea.scrollsAsOne(session))
        }
    }

    /// The cards give way only down to what their content needs, and keep their drawn height when there is room.
    @Test func cardsGiveWayBetweenTheirLeastAndDrawnHeights() {
        // Room for everything: the drawn height.
        let roomy = FitColumnLayout.split(height: 1200, spacing: I.gap, topMin: 120, topMax: I.cardHeightSelected,
                                          bottomNatural: 400)
        #expect(roomy.top == I.cardHeightSelected)
        // The minimum window: less, never under the least.
        let tight = FitColumnLayout.split(height: 600, spacing: I.gap, topMin: 120, topMax: I.cardHeightSelected,
                                          bottomNatural: 400)
        #expect(tight.top == 180 && tight.top + I.gap + tight.bottom == 600)
    }

    // MARK: D26: the shuffle row

    @Test func theShuffleRowFitsTheMoodCard() async throws {
        let f = try await OpenPaletteTests.fixture()
        let session = await OpenPaletteTests.open(f)
        let services = try Self.services()
        let full = Self.width(ShuffleRow(session: session, one: true), services)
        let short = Self.width(ShuffleRow(session: session, one: false), services)
        #expect(short < full)
        for window in Self.windows {
            let row = ShellLayout.mainContentSize(window: window, inspector: true).width
            let mood = row - IterateBottomLayout.mapCardWidth(row: row) - I.bottomGap - 2 * I.panelPadding
            // The row drawn is the full one where it fits, else the one without Shuffle one (screen 49); that one
            // always fits whole.
            #expect(short <= mood, "\(window): \(short) in \(mood)")
            if window == Self.large { #expect(full <= mood) }
        }
    }

    // MARK: D45, B41, B74: inspectors

    @Test func theToneInspectorFitsOrScrollsAsOne() async throws {
        let f = try await OpenPaletteTests.fixture()
        let session = await OpenPaletteTests.open(f)
        let services = try Self.services()
        session.select(session.document!.palette.tones[0].id)
        let model = try #require(session.toneInspector)
        let natural = Self.height(ToneInspectorView(session: session, model: model),
                                  width: Self.inspectorContent(Self.minimum).width, services)
        // At 2500 x 1480 it fits the column as drawn.
        #expect(natural <= Self.inspectorContent(Self.large).height)
        // At 1200 x 760 it is taller than the column (794 against 652 measured; at the drawn 1440 x 900 it is
        // 2 short too): the inspector scrolls as one, its padding inside the scroll.
        if natural > Self.inspectorContent(Self.minimum).height {
            #expect(InspectorView<EmptyView>.scrolls(for: session))
        }
    }

    @Test func theExplainPanelFitsOrScrollsAsOne() async throws {
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let services = try Self.services()
        let model = TopicModel(service: TopicTests.service(f), defaults: f.defaults)
        await model.run("calm warm bold playful mount fuji at dawn")
        _ = try #require(model.selectedProposal)
        model.explaining = true
        let natural = Self.height(TopicExplainPanel(model: model), width: Self.inspectorContent(Self.minimum).width,
                                  services)
        #expect(natural > 0)
        let session = PaletteSession(destination: .topic)
        if natural > Self.inspectorContent(Self.minimum).height {
            #expect(InspectorView<EmptyView>.scrolls(for: session))
        }
        #expect(natural <= Self.inspectorContent(Self.large).height)
        print("Explain panel least height: \(natural) in \(Self.inspectorContent(Self.minimum).height)")
    }

    @Test func theLibraryInspectorFitsOrScrollsAsOne() async throws {
        let m = try await LibraryTests.model()
        let services = try Self.services()
        // The palette with the most tones in any collection (B74: seven or eight tones).
        var biggest: (ref: CollectionRef, id: String, tones: Int)?
        for group in m.groups {
            let refs: [CollectionRef] = switch group.kind {
            case .editorial(let id): [.editorial(id: id)]
            case .facet: group.collections.map(\.ref)
            }
            for ref in refs {
                await m.select(ref)
                if let top = m.items.max(by: { $0.toneCount < $1.toneCount }), top.toneCount > (biggest?.tones ?? 0) {
                    biggest = (ref, top.id, top.toneCount)
                }
            }
            if (biggest?.tones ?? 0) >= 8 { break }
        }
        let item = try #require(biggest)
        await m.select(item.ref)
        m.selectedID = item.id
        let session = PaletteSession(destination: .library)
        let natural = Self.height(LibraryInspector(session: session, model: m),
                                  width: Self.inspectorContent(Self.minimum).width, services)
        #expect(natural > 0)
        if natural > Self.inspectorContent(Self.minimum).height {
            #expect(InspectorView<EmptyView>.scrolls(for: session))
        }
        #expect(natural <= Self.inspectorContent(Self.large).height)
        print("Library inspector, \(item.tones) tones, least height: \(natural)")
    }

    // MARK: E58: Systemize's dark table

    @Test func theDarkTableScrollsWithThePage() async throws {
        let f = try await OpenPaletteTests.fixture()
        let session = await OpenPaletteTests.open(f)
        let services = try Self.services()
        session.stage = .systemize
        session.setSystemizeDark(true)
        let dark = try #require(session.systemizeDarkView)
        // The whole page scrolls as one past its height: every row reachable, the padding inside the scroll.
        #expect(MainArea.scrollsAsOne(session))
        for window in [Self.minimum, Self.inspectorEdge, Self.large] {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            let natural = Self.height(SystemizeDarkScreen(session: session, model: dark), width: box.width, services)
            #expect(natural > CGFloat(dark.rows.count) * 20)
            if window == Self.large { #expect(natural <= box.height) }
            print("Dark screen least height at \(window): \(natural) in \(box.height)")
        }
    }

    // MARK: B65: the Library filter bar

    @Test func theFilterBarWrapsInsteadOfTruncating() async throws {
        let m = try await LibraryTests.model()
        let services = try Self.services()
        let row = Self.width(LibraryFilterBar(model: m, openFilter: .constant(nil), wrapped: false), services)
        let narrowest = ShellLayout.mainContentSize(window: Self.minimum, inspector: true).width
        let wrapped = Self.height(LibraryFilterBar(model: m, openFilter: .constant(nil), wrapped: true),
                                  width: narrowest, services)
        // One row where it fits; at the minimum window the wrapped bar is whole at that width.
        #expect(wrapped >= KMetrics.Library.filterHeight)
        if row > narrowest { #expect(wrapped >= 2 * KMetrics.Library.filterHeight) }
        let large = ShellLayout.mainContentSize(window: Self.large, inspector: true).width
        #expect(row <= large)
        print("Filter bar one row: \(row); minimum column \(narrowest)")
    }
}
