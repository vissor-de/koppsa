import AppKit
import Foundation
import KoppsaLibrary
import KoppsaStore
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, glitches part 1: I26, I27, I29 to I34. Offscreen; no window is shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditGlitch1Tests {
    typealias F = OpenPaletteTests
    typealias P = PanelFitTests

    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I26

    @Test func i26TheBottomRowIsLaidOutFromItsProposedWidth() throws {
        // Never a negative width, whatever the row is given.
        for row in [CGFloat(0), -40, .infinity, 300] {
            let w = IterateBottomRow.widths(row: row, spacing: KMetrics.Iterate.bottomGap)
            #expect(w.map >= 0 && w.mood >= 0, "\(row)")
        }
        let row: CGFloat = 900
        let w = IterateBottomRow.widths(row: row, spacing: KMetrics.Iterate.bottomGap)
        #expect(w.map == IterateBottomLayout.mapCardWidth(row: row))
        #expect(w.map + KMetrics.Iterate.bottomGap + w.mood == row)
        let view = try Self.source("App/Iterate/IterateView.swift")
        #expect(!view.contains("bottomWidth"))
    }

    // MARK: I27

    @Test func i27FitOrScrollKeepsOneCopyOfThePage() throws {
        #expect(FitOrScrollLayout.height(least: 300, viewport: 700) == 700)
        #expect(FitOrScrollLayout.height(least: 900, viewport: 700) == 900)
        #expect(FitOrScrollLayout.height(least: 300, viewport: .infinity) == 300)
        let layout = try Self.source("App/Shell/ShellLayout.swift")
        let fit = try #require(layout.range(of: "struct FitOrScroll<Content: View>: View {"))
        let body = layout[fit.lowerBound...].prefix(600)
        #expect(!body.contains("ViewThatFits"))
        #expect(body.contains("Color.clear.containerRelativeFrame(.vertical)\n                content"))
        // Offscreen, in the layout pass: a page that fits takes the viewport's height, one that does not its own,
        // and its least height stays the content's.
        func laidOut(_ content: CGFloat) -> CGFloat {
            NSHostingView(rootView: FitOrScrollLayout {
                Color.clear.frame(height: 600)
                Color.clear.frame(minHeight: content, maxHeight: .infinity)
            }.frame(width: 300).fixedSize(horizontal: false, vertical: true)).fittingSize.height
        }
        #expect(laidOut(400) == 600 && laidOut(800) == 800)
        #expect(P.height(FitOrScroll { Color.clear.frame(height: 450) }, width: 300, try P.services()) == 450)
    }

    // MARK: I29

    @Test func i29YourLibraryIsCurrentBeforeItsPageShows() throws {
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("await yourLibrary?.reload()\n        ready = true"))
        #expect(!shell.contains("[.yourLibrary, .recentlyDeleted].contains(session.destination) { await yourLibrary.reload() }"))
        let page = try Self.source("App/YourLibrary/YourLibraryView.swift")
        #expect(page.contains("if model.loaded && model.trash.isEmpty {"))
    }

    // MARK: I30

    @Test func i30DeletedWallpapersThumbnailsAreReadyWhenTheTrashIs() async throws {
        let (env, clock) = try await RecentlyDeletedCountTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        let p = try await WallpaperTests.palette(env, 2)
        let w = try #require(await model.create(form: .aurora, from: .yours(p)))
        clock.advance(seconds: 60)
        await model.delete(w)
        let page = await RecentlyDeletedCountTests.page(env, clock)
        #expect(page.loaded)
        let thumb = try #require(page.wallpaperTrash.first?.thumbnail)
        let key = try #require(WallpaperThumbnails.key(thumb.recipe, palette: thumb.palette,
                                                       points: YourLibraryModel.defaultTrashThumbnailPoints))
        #expect(WallpaperThumbnails.shared.cached(key) != nil)
    }

    // MARK: I31

    @Test func i31RecentThumbnailsAreReadByTheModelAndKnownByBookmark() async throws {
        let first = try ImageDoorTests.model()
        await first.open(try ImageDoorTests.fuji)
        let recent = try #require(first.recents.first)
        #expect(recent.id == recent.bookmark)
        #expect(await F.eventually { first.recentThumbnails[recent.bookmark] != nil })
        await first.recentThumbnailsTask?.value
        let image = try #require(first.recentThumbnails[recent.bookmark])
        // Read for the largest box a recent fills, so a wide window never shows a small picture enlarged.
        let cover = ImageDoorModel.recentThumbnailCover
        #expect(image.size.height >= cover.box.height || image.size.width >= cover.box.width)
        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(!view.contains("ThumbnailRequest"))
        #expect(view.contains("RecentImageButton(recent: recent, thumbnail: model.recentThumbnails[recent.bookmark])"))
    }

    // MARK: I32

    @Test func i32TheOriginPhotoIsDecodedWhenThePaletteOpens() async throws {
        let data = try AppServices.bundledTopicData()
        let catalog = try await LibraryService.bundled(data: data).catalog()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-i32-\(UUID().uuidString)")
        let suite = "koppsa-i32-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = PaletteStore(root: root)
        let factory = PaletteFactory(store: store, catalog: catalog, naming: data.naming, defaults: defaults)
        let model = try ImageDoorTests.model()
        await model.open(try ImageDoorTests.fuji)
        let id = try await model.openInIterate(factory: factory, session: PaletteSession(destination: .image))
        let doc = try await store.load(id)
        let photo = try #require(await PaletteSession.originPhoto(for: doc, store: store))
        #expect(photo.paletteID == id && photo.image.size.width > 0)
        let inspector = try Self.source("App/Iterate/ToneSelectedViews.swift")
        #expect(inspector.contains("if let origin = session.openOriginPhoto {"))
        #expect(!inspector.contains(".task(id: model.imageID)"))
    }

    // MARK: I33

    @Test func i33SizesComeFromTheLayoutPass() async throws {
        typealias M = KMetrics.Image
        // A recent's box: its height from its own width, as the row's helper has it.
        let row: CGFloat = 1400
        let box = (row - CGFloat(ImageDoorModel.recentCount - 1) * M.recentGap) / CGFloat(ImageDoorModel.recentCount)
        #expect(ImageDoorView.thumbHeight(boxWidth: box) == ImageDoorView.thumbHeight(rowWidth: row))
        #expect(ImageDoorView.thumbHeight(boxWidth: .infinity) == M.thumbHeight)

        // The Apply previews: the least height is known before the first frame, per kind.
        let services = try P.services()
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let colours = try #require(session.applyColours(dark: false))
        let page = PreviewLeast.height("i33-page") { PagePreview(colours: colours) }
        let measured = P.height(PagePreview(colours: colours).environment(\.previewScale, 1),
                                width: KMetrics.Apply.referenceWidth, services)
        #expect(page > 0 && abs(page - measured) < 1)
        #expect(PreviewLeast.known("i33-page") == page)

        for file in ["App/Seed/SeedDoorView.swift", "App/Apply/PreviewViews.swift"] {
            #expect(!(try Self.source(file)).contains("onGeometryChange"), "\(file)")
        }
        #expect(!(try Self.source("App/Image/ImageDoorView.swift")).contains("recentRowWidth"))
    }

    // MARK: I34

    @Test func i34TheReadingPictureKeepsItsBox() throws {
        let view = try Self.source("App/Image/ImageDoorView.swift")
        #expect(view.contains(".frame(maxWidth: M.explanationWidth)\n            .frame(height: M.readingPictureHeight)"))
    }
}
