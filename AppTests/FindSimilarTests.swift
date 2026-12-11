import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaLibrary
import Testing
@testable import Koppsa

/// H16 step 0: Find similar in library for the open palette (Palette menu and the command palette), shown in the
/// Library door's similar view (screen 68) with the open palette as the reference card, from all, closest first.
@MainActor @Suite(.serialized) struct FindSimilarTests {
    typealias F = OpenPaletteTests

    @Test func theMenuItemAndTheCommandPaletteOpenTheSimilarViewForTheOpenPalette() async throws {
        #expect(!CommandState(session: PaletteSession()).isEnabled(.findSimilar))
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        #expect(CommandState(session: session).isEnabled(.findSimilar))
        let expected = SimilarRequest(name: "Analogous", hex: session.shown.tones.map { $0.color.mapped(to: .sRGB).hex },
                                      palette: session.shown)
        #expect(session.similarRequest == expected)

        CommandRouter.perform(.findSimilar, session: session)
        #expect(session.destination == .library)
        #expect(session.pendingSimilar == expected)

        // The command palette's action runs the same command.
        session.pendingSimilar = nil
        session.destination = .palette(f.id)
        await session.settled()
        #expect(CommandPaletteModel.actionOrder.contains(.findSimilar) && CommandState(session: session).isEnabled(.findSimilar))
        CommandRouter.perform(CommandPaletteAction.command(.findSimilar), session: session)
        #expect(session.destination == .library && session.pendingSimilar == expected)
    }

    @Test func theOpenPaletteIsTheReferenceAndEveryLibraryPaletteIsRankedClosestFirst() async throws {
        let m = try await LibraryTests.model()
        let id = try #require(m.items.first?.id)
        let palette = try #require(m.catalog.palette(id: id))
        let request = SimilarRequest(name: "Mine", hex: ["#112233", "#445566"], palette: palette)
        await m.findSimilar(to: request)
        #expect(m.similar == SimilarState(source: .palette(request), mode: .wholePalette))
        #expect(m.similarReference == SimilarReference(name: "Mine", hex: ["#112233", "#445566"]))
        // Nothing is left out: an identical library palette comes first, at distance 0.
        #expect(m.similarItems.count == m.catalog.bundle.entries.count)
        #expect(m.similarItems.first?.id == id && (m.similarItems.first?.distance ?? 1) < 1e-9)
        for mode in SimilarMode.allCases {
            await m.setSimilarMode(mode)
            let hits = m.catalog.similar(to: palette, mode: mode.catalogMode)
            #expect(m.similarItems.map(\.id) == hits.map(\.id), "\(mode)")
            let d = m.similarItems.compactMap(\.distance)
            #expect(d == hits.map(\.detail) && d == d.sorted(), "\(mode)")
        }
        // A library palette's reference card is its own name and strip.
        await m.findSimilar(id)
        let item = try #require(m.item(id))
        #expect(m.similarReference == SimilarReference(name: item.name, hex: item.hex))
        m.clearSimilar()
        #expect(m.similarReference == nil)
    }
}
