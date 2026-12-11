import AppKit
import Foundation
import KoppsaEngine
import KoppsaLibrary
import KoppsaStore
import KoppsaTokens
import KoppsaTopic
import SwiftUI
import Testing
@testable import Koppsa

/// Group 19 of the interaction audit: layout at 1200 x 760, 1440 x 900 and 2500 x 1480 (B21, B50, B106, B107, C12,
/// C45, C57, C75, E13, E89, A33, A80). Offscreen measurement (NSHostingView.fittingSize, never shown), logic and
/// source tests only: no window is made.
@MainActor @Suite(.serialized) struct Group19Tests {
    typealias P = PanelFitTests

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: B21 Start stops at a max width, centred

    @Test func b21StartKeepsSensibleProportionsOnLargeWindows() throws {
        typealias S = KMetrics.Start
        let large = ShellLayout.mainContentSize(window: P.large)
        let column = min(large.width, S.maxWidth)
        let door = (column - CGFloat(S.doorColumns - 1) * S.gridGap) / CGFloat(S.doorColumns)
        let card = (column - CGFloat(S.paletteColumns - 1) * S.gridGap) / CGFloat(S.paletteColumns)
        let drawn = ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900))
        let drawnDoor = (drawn.width - CGFloat(S.doorColumns - 1) * S.gridGap) / CGFloat(S.doorColumns)
        // At 2500 the column stops at 1440, so a door is at most 1.3 times as wide as drawn (it was twice).
        #expect(large.width > S.maxWidth)
        #expect(door / drawnDoor <= 1.31, "\(door) vs \(drawnDoor)")
        #expect(card < 360)
        // Below the cap (1200, 1440) the column is the panel's, as drawn.
        for window in [P.minimum, P.inspectorEdge, CGSize(width: 1440, height: 900)] {
            #expect(ShellLayout.mainContentSize(window: window).width <= S.maxWidth)
        }
        let view = try Self.source("App/Start/StartView.swift")
        #expect(view.contains(".frame(maxWidth: S.maxWidth, alignment: .leading)\n            .frame(maxWidth: .infinity)"))
    }

    // MARK: B50 a proposal's label fits its card with Explain open

    /// A proposal with another label (Proposal is Codable; its other values stay as made).
    static func relabelled(_ p: Proposal, _ label: String) throws -> Proposal {
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any])
        object["label"] = label
        return try JSONDecoder().decode(Proposal.self, from: JSONSerialization.data(withJSONObject: object))
    }

    static func card(_ p: Proposal, _ n: Int = 1) -> ProposalCard {
        ProposalCard(number: n, proposal: p, fit: 100, selected: false, showsFit: false,
                     stripHeight: KMetrics.Topic.explainStripHeight)
    }

    /// The card's height when laid out at `width` (offscreen, never shown).
    static func height(_ p: Proposal, width: CGFloat, _ services: AppServices) -> CGFloat {
        NSHostingView(rootView: card(p).frame(width: width).environment(services)).fittingSize.height
    }

    static func cardWidth(_ window: CGSize) -> CGFloat {
        // Explain open: the inspector takes 320 + 12.
        let box = ShellLayout.mainContentSize(window: window, inspector: true)
        return (box.width - CGFloat(KMetrics.Topic.columns - 1) * KMetrics.Topic.gridGap) / CGFloat(KMetrics.Topic.columns)
    }

    /// Labels come from a fresh random seed on every run, so the old check measured different labels each time and
    /// failed only when a long one came up ("classic dusty rose", 170 in a 169 card at 1200 x 760). Labels now wrap;
    /// this checks fixed seeds, so every run measures the same labels: the longest word of each label (with the number)
    /// fits the card with its full padding, and a label longer than the card wraps onto more lines instead of being cut.
    @Test func b50ProposalLabelsFitTheirCardsWithExplainOpen() async throws {
        let services = try P.services()
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let service = TopicTests.service(f)
        var proposals: [Proposal] = []
        for topic in ["calm mount fuji at dawn", "a bakery in lisbon, warm and friendly",
                      "fintech app, trustworthy and modern", "children’s toy shop, playful"] {
            for seed: UInt64 in [1, 2, 3, 42] {
                proposals += try await service.make(text: topic, lens: .mixed, seed: seed).set.proposals
            }
        }
        let sample = try #require(proposals.first)
        proposals.append(try Self.relabelled(sample, "classic dusty rose"))
        let oneLine = Self.height(try Self.relabelled(sample, "rose"), width: 400, services)
        for window in P.windows {
            let card = Self.cardWidth(window)
            for p in proposals {
                let word = p.label.components(separatedBy: " ").max { $0.count < $1.count } ?? p.label
                let least = P.width(Self.card(try Self.relabelled(p, word)), services)
                #expect(least <= card, "\(window) \(p.label): its longest word needs \(least) in \(card)")
                let need = P.width(Self.card(p), services)
                if need > card {
                    #expect(Self.height(p, width: card, services) > oneLine, "\(window) \(p.label) does not wrap")
                }
            }
        }
        // The observed case wraps at 1200 x 760.
        let dusty = try Self.relabelled(sample, "classic dusty rose")
        #expect(Self.height(dusty, width: Self.cardWidth(P.minimum), services) > oneLine)
        // The label is never held to one line or truncated.
        let view = try Self.source("App/Topic/TopicView.swift")
        let body = try #require(view.components(separatedBy: "struct ProposalCard: View").last?.prefix(3000))
        #expect(!body.contains(".lineLimit(1)") && !body.contains(".truncationMode"))
        #expect(view.contains("GridItem(.flexible(), spacing: T.gridGap, alignment: .top)"))
    }

    /// Heights reported by the cards of one grid row.
    final class Heights: @unchecked Sendable { var values: [Int: CGFloat] = [:] }

    /// A wrapped label makes its card taller; the other cards of its row grow with it (top aligned, as the page's grid).
    @Test func b50ARowsCardsShareTheTallestHeight() async throws {
        let services = try P.services()
        let f = try await TopicTests.fixture()
        defer { f.cleanUp() }
        let made = try await TopicTests.service(f).make(text: "calm mount fuji at dawn", lens: .mixed, seed: 1)
        let base = try #require(made.set.proposals.first)
        let labels = ["a much longer label that has to wrap", "rose", "dawn", "calm"]
        let cards = try labels.map { try Self.relabelled(base, $0) }
        let width = Self.cardWidth(P.minimum)
        let heights = Heights()
        typealias T = KMetrics.Topic
        let grid = LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: T.gridGap, alignment: .top), count: T.columns),
                             spacing: T.gridGap) {
            ForEach(Array(cards.enumerated()), id: \.offset) { i, p in
                Self.card(p, i + 1).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { heights.values[i] = $0 }
            }
        }
        let host = NSHostingView(rootView: grid.frame(width: 4 * width + 3 * T.gridGap).environment(services))
        host.frame.size = host.fittingSize
        host.layoutSubtreeIfNeeded()
        let tall = Self.height(cards[0], width: width, services), short = Self.height(cards[1], width: width, services)
        #expect(tall > short)
        #expect(heights.values.count == 4)
        for i in 0..<4 { #expect(abs((heights.values[i] ?? 0) - tall) < 0.5, "card \(i + 1): \(heights.values[i] ?? 0) vs \(tall)") }
    }

    // MARK: B106 the curator's editor card at 1200

    @Test func b106TheEditorCardFitsItsColumnAndThePageScrollsAsOne() throws {
        let services = try P.services()
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        let draft = try CuratorTests.tagged(service, "Fuji dawn morning light")
        let editor = try #require(service.editor(for: draft.id))
        #expect(editor.palette.tones.count == 5)
        // Its least width (five hex chips, the footer) is within the column at every size.
        let least = P.width(CuratorEditorCard(service: service, editor: editor, renaming: .constant(false)), services)
        for window in P.windows {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            #expect(least <= box.width, "\(window): \(least) in \(box.width)")
        }
        // Taller than the panel at 760: the page scrolls as one (no clip, no inner box).
        #expect(MainArea.pageScroll(PaletteSession(destination: .curator)) == .fitOrScroll)
    }

    // MARK: B107 the sidebar in curator mode at 760

    @Test func b107TheCuratorSidebarScrollsAsOneAt760() async throws {
        let suite = "koppsa-g19-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: CuratorService.modeKey)
        let data = try AppServices.bundledTopicData()
        let services = AppServices(store: nil, library: .bundled(data: data), topicData: data, defaults: defaults)
        #expect(services.curator.isOn)
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let palette = Fixtures.fujiDawn
        let roles = Roles.automatic(for: palette)
        let tokens = TokenSystem.build(palette: palette, roles: roles, naming: try ShellTests.naming())
        for name in ["Sage studio", "Coastal noon", "Velvet night"] {
            _ = try await f.store.create(name: name, palette: palette, roles: roles, tokens: tokens, topic: nil,
                                         libraryOrigin: nil)
        }
        let model = SidebarModel()
        await model.reload(from: f.store)
        #expect(model.recent.count == 4)
        let session = PaletteSession()
        let column = P.minimum.height - KMetrics.Shell.toolbarHeight - KMetrics.Shell.gap
        let least = P.height(SidebarView(session: session, model: model), width: KMetrics.Shell.sidebarWidth, services)
        #expect(least > column, "\(least) in \(column)")
        // Offscreen, never shown: at 692 the sidebar takes its scrolling form, so Settings is reached, not clipped.
        let host = NSHostingView(rootView: SidebarView(session: session, model: model).environment(services))
        host.frame = NSRect(x: 0, y: 0, width: KMetrics.Shell.sidebarWidth, height: column)
        host.layoutSubtreeIfNeeded()
        #expect(Group18Tests.scrolls(host))
    }

    // MARK: C12 recent thumbnails keep the drawn shape

    @Test func c12RecentThumbnailsKeepTheirShapeOnWideWindows() async throws {
        typealias M = KMetrics.Image
        // 1440: 270 by 84 as drawn.
        let drawn = ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900))
        #expect(ImageDoorView.thumbHeight(rowWidth: drawn.width) == M.thumbHeight)
        #expect(ImageDoorView.thumbHeight(rowWidth: ShellLayout.mainContentSize(window: P.minimum).width) == M.thumbHeight)
        let large = ShellLayout.mainContentSize(window: P.large)
        let tall = ImageDoorView.thumbHeight(rowWidth: large.width)
        let width = (large.width - 3 * M.recentGap) / 4
        #expect(tall > M.thumbHeight && tall <= M.thumbMaxHeight)
        #expect(abs(width / tall - M.thumbDrawnWidth / M.thumbHeight) < 0.05, "\(width) x \(tall)")
        #expect(ImageDoorView.thumbHeight(rowWidth: 10_000) == M.thumbMaxHeight)

        // The drop page with a recent image still fits each panel with the taller thumbnails.
        let services = try P.services()
        let model = try ImageDoorTests.model()
        await model.replace(with: try ImageDoorTests.fuji)
        model.clear()
        #expect(!model.recents.isEmpty)
        let session = PaletteSession(destination: .image)
        for window in P.windows {
            let box = ShellLayout.mainContentSize(window: window)
            let least = P.height(ImageDoorView(session: session, model: model), width: box.width, services)
            let grown = least + ImageDoorView.thumbHeight(rowWidth: box.width) - M.thumbHeight
            #expect(grown <= box.height, "\(window): \(grown) in \(box.height)")
        }
    }

    // MARK: C45 the image result fits at 1200 x 760

    @Test func c45TheImageResultFitsEveryPanel() async throws {
        let services = try P.services()
        let model = try ImageDoorTests.model()
        await model.replace(with: try ImageDoorTests.fuji)
        let result = try #require(model.result)
        let aspect = CGFloat(result.thumbnail.width) / CGFloat(result.thumbnail.height)
        let session = PaletteSession(destination: .image)
        for window in P.windows {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            // The photo flexes (it takes what the rest leaves): the rest is the least height less the photo's ideal.
            let least = P.height(ImageDoorView(session: session, model: model), width: box.width, services)
            let rest = least - box.width / aspect
            let photo = box.height - rest
            #expect(rest > 0 && photo >= box.height / 2, "\(window): the rest \(rest), photo \(photo) of \(box.height)")
        }
    }

    // MARK: C57 Seed's strips grow with the cards

    @Test func c57SeedStripsGrowWithTheCardsWhileThePageFits() throws {
        typealias M = KMetrics.Seed
        let services = try P.services()
        let view = SeedDoorView(session: PaletteSession(destination: .seed), model: SeedDoorModel())
        // The title and field rows, and a card's label row, as drawn.
        let top = P.height(VStack(alignment: .leading, spacing: M.gap) {
            Text("Seed colour").textStyle(KType.title1)
            Color.clear.frame(height: M.fieldHeight)
        }, width: 500, services)
        let label = P.height(VStack(spacing: M.labelGap) {
            Text("Analogous").textStyle(KType.buttonPrimary)
            Text("text 13.8:1").textStyle(KType.monoKey)
        }, width: 300, services)
        for window in P.windows {
            let box = ShellLayout.mainContentSize(window: window)
            let strip = SeedDoorView.stripHeight(page: box, top: top, label: label)
            let least = P.height(view, width: box.width, services)
            #expect(strip >= M.stripHeight && strip <= M.stripMaxHeight)
            // Two rows of cards: the page with the taller strips still fits the panel.
            #expect(least + 2 * (strip - M.stripHeight) <= box.height, "\(window): strip \(strip)")
        }
        // 1440 keeps the drawn 150; 2500 grows to twice it; a wide, short window grows only as far as fits.
        #expect(SeedDoorView.stripHeight(page: ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900)),
                                         top: top, label: label) == M.stripHeight)
        #expect(SeedDoorView.stripHeight(page: ShellLayout.mainContentSize(window: P.large), top: top, label: label)
                == M.stripMaxHeight)
        let short = ShellLayout.mainContentSize(window: CGSize(width: 2500, height: 900))
        let shortStrip = SeedDoorView.stripHeight(page: short, top: top, label: label)
        #expect(shortStrip > M.stripHeight && shortStrip < M.stripMaxHeight)
        #expect(top + M.gap + 2 * (2 * M.cardPadding + M.cardGap + label + shortStrip) + M.gridGap <= short.height)
        // Not yet measured: the drawn height.
        #expect(SeedDoorView.stripHeight(page: .zero, top: 0, label: 0) == M.stripHeight)
    }

    // MARK: C75 Harmony's wheel grows past the controls' drawn width

    @Test func c75TheHarmonyWheelGrowsOnLargeWindows() throws {
        typealias M = KMetrics.Harmony
        let title: CGFloat = 60
        for window in P.windows {
            let content = ShellLayout.mainContentSize(window: window)
            let row = CGSize(width: content.width, height: content.height - title - M.gap)
            let p = HarmonyRowLayout.parts(proposal: ProposedViewSize(row), cardLeast: M.cardMinWidth)
            #expect(p.diameter <= 2 * KMetrics.HarmonyWheel.designDiameter && p.side <= row.height + 0.5, "\(window)")
        }
        // Screen 12b's large window: the wheel at twice its drawn D, the card staying 536.
        let large = ShellLayout.mainContentSize(window: P.large)
        let p = HarmonyRowLayout.parts(proposal: ProposedViewSize(width: large.width, height: large.height - title - M.gap),
                                       cardLeast: M.cardMinWidth)
        #expect(p.diameter == 2 * KMetrics.HarmonyWheel.designDiameter && p.card == M.cardWidth)
    }

    // MARK: E13 the Apply preview's scale has limits

    @Test func e13ThePreviewNeverCutsItsFootAndStopsGrowing() async throws {
        typealias M = KMetrics.Apply
        let services = try P.services()
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let colours = try #require(session.applyColours(dark: false))
        let page = P.height(PagePreview(colours: colours), width: M.referenceWidth, services)
        let app = P.height(AppPreview(colours: colours), width: M.referenceWidth, services)
        let bar = P.height(RoleBar(session: session), width: 1000, services)
        let header = P.height(KSegmented("Preview mode", selection: .constant(false),
                                         options: [(false, "Light"), (true, "Dark")], size: .compact).fixedSize(),
                              width: 400, services)
        for window in P.windows {
            let box = ShellLayout.mainContentSize(window: window, inspector: true)
            let preview = CGSize(width: box.width, height: box.height - header - bar - 2 * M.gap)
            for least in [page, app] {
                let s = ScaledPreview<EmptyView>.scale(box: preview, least: least)
                #expect(s <= M.previewMaxScale)
                // The logical height is at least what the content needs: nothing cut by the clip.
                #expect(preview.height / s >= least - 0.5, "\(window): \(preview.height / s) for \(least)")
                // And at least the reference width: wider, never narrower than drawn.
                #expect(preview.width / s >= M.referenceWidth - 0.5)
            }
        }
        // Before, 2500 x 1480 cut the page preview's foot: width alone gave about 2.35.
        let large = ShellLayout.mainContentSize(window: P.large, inspector: true)
        #expect(large.width / M.referenceWidth > M.previewMaxScale)
        // 1440 keeps the reference scale, 1 (screen 17).
        let drawn = ShellLayout.mainContentSize(window: CGSize(width: 1440, height: 900), inspector: true)
        #expect(ScaledPreview<EmptyView>.scale(box: CGSize(width: drawn.width, height: 600), least: page) == 1)
    }

    // MARK: E89 the Export inspector at 760

    @Test func e89TheExportInspectorScrollsAsOneWhenItsLinesDoNotFit() async throws {
        let services = try P.services()
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        session.setExportDarkSwitch(.attribute)
        session.setExportDarkSelector("[[[")
        session.exportMessage = "Koppsa can’t keep access to this folder. Choose another."
        let model = try #require(session.exportScreen)
        #expect(model.error != nil && model.message != nil)
        let inner = P.inspectorContent(P.minimum)
        let least = P.height(ExportInspectorView(session: session, model: model), width: inner.width, services)
        #expect(least > inner.height, "\(least) in \(inner.height)")
        // The inspector scrolls as one, so the Export button below the lines is reached, never pushed off.
        #expect(InspectorView<EmptyView>.scrolls(for: session))
        let host = NSHostingView(rootView: InspectorView { ExportInspectorView(session: session, model: model) }
            .environment(services))
        host.frame = NSRect(x: 0, y: 0, width: KMetrics.Shell.inspectorWidth,
                            height: P.minimum.height - KMetrics.Shell.toolbarHeight - KMetrics.Shell.gap)
        host.layoutSubtreeIfNeeded()
        #expect(Group18Tests.scrolls(host))
    }

    // MARK: A33 the palette's name keeps its room at 1200

    @Test func a33TheSwitcherMovesRightSoTheNameFits() async throws {
        // Centred while the left part fits beside it.
        #expect(ToolbarRowLayout.centreX(width: 1400, left: 300, centre: 469, right: 230) == CGFloat(465.5))
        // Moved right, just enough, when it does not; never past what the right part needs.
        #expect(ToolbarRowLayout.centreX(width: 1164, left: 400, centre: 469, right: 230) == CGFloat(400))
        #expect(ToolbarRowLayout.centreX(width: 1164, left: 600, centre: 469, right: 230) == CGFloat(465))

        let services = try P.services()
        let f = try await OpenPaletteTests.fixture()
        defer { f.cleanUp() }
        let session = await OpenPaletteTests.open(f)
        #expect(await session.renamePalette(to: "Coastal noon by the harbour") == nil)
        #expect(session.showsStageSwitcher)
        let row = P.minimum.width - KMetrics.Shell.toolbarLeading - KMetrics.Shell.toolbarTrailing
        // The whole toolbar's own width (a 27-letter name) fits the row at 1200, so the layout gives the left part
        // all it needs: the name does not truncate.
        let ideal = P.width(ToolbarView(session: session), services)
        #expect(ideal <= row, "\(ideal) in \(row)")
        let name = P.width(ToolbarPaletteName(session: session), services)
        #expect(name > 150)
        let toolbar = try Self.source("App/Shell/ToolbarView.swift")
        #expect(toolbar.contains("ToolbarRowLayout {"))
        #expect(!toolbar.contains(".frame(maxWidth: .infinity, alignment: .trailing)"))
    }

    // MARK: A80 the shortcuts sheet at 1200 x 760 and 2500 x 1480

    @Test func a80TheShortcutsSheetFitsEveryWindow() throws {
        typealias M = KMetrics.ShortcutSheet
        let services = try P.services()
        let ideal = P.width(ShortcutsSheetView(close: {}).sheet, services)
        for window in P.windows {
            let width = min(M.width, window.width - 2 * M.margin)
            // Every column's longest row (title fixed, key caps) fits: the sheet's own width is within its frame.
            #expect(ideal <= width, "\(window): \(ideal) in \(width)")
            let height = P.height(ShortcutsSheetView(close: {}).sheet, width: width, services)
            #expect(height <= window.height - 2 * M.margin, "\(window): \(height)")
        }
    }
}
