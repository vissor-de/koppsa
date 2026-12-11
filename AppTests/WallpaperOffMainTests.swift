import Foundation
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 6, S2: Set as desktop and Export run off the main actor. A newer Set as desktop takes over from the one
/// running and only the latest is set; an export is never cancelled; displays of one size share one image. Fakes
/// for the displays, the desktop picture and the renderer; the real desktop is never touched; no clocks.
@MainActor @Suite(.serialized) struct WallpaperOffMainTests {
    typealias O = WallpaperOutputTests

    static func wallpaper(_ s: O.Setup, _ n: Int) async throws -> UUID {
        let id = try await WallpaperTests.palette(s.env, n)
        return try #require(await s.model.create(form: .linear, from: .yours(id)))
    }

    @Test func threeQuickSetAsDesktopsSetOnlyTheLatest() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        let ids = [s.editor.recipe.id, try await Self.wallpaper(s, 1), try await Self.wallpaper(s, 2)]
        await s.model.reload()
        try #require(ids.allSatisfy { s.model.currentDocument($0) != nil })
        let runs = ids.map { id in Task { await s.model.setDesktop(id, present: s.probe.present) } }
        for run in runs { await run.value }
        // Every display shows the latest wallpaper; the two before it set nothing and wrote nothing.
        let latest = s.model.outputs.desktopFolder(ids[2]).standardizedFileURL.path
        #expect(s.desktop.sets.count == O.screens.count)
        #expect(s.desktop.sets.allSatisfy { $0.url.deletingLastPathComponent().standardizedFileURL.path == latest })
        for id in ids.prefix(2) {
            #expect(O.files(s.model.outputs.desktopFolder(id)).isEmpty)
        }
        // One toast, the latest's; a superseded run shows nothing.
        #expect(s.probe.toasts.map(\.0.title) == ["Set as desktop on 2 displays"])
        #expect(s.model.running == nil && s.model.busy == nil)
    }

    @Test func displaysOfOneSizeShareOneImage() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        let twin = WallpaperScreen(id: 3, name: "Second Retina", pixels: O.retina.pixels, isMain: false)
        s.model.outputs.screens = { O.screens + [twin] }
        await s.model.setDesktop(s.editor.recipe.id, present: s.probe.present)
        #expect(s.probe.renders == [O.retina.pixels, O.studio.pixels])
        #expect(s.desktop.sets.count == 3)
        let names = O.files(s.model.outputs.desktopFolder(s.editor.recipe.id))
        #expect(names.count == 3 && names.contains { $0.hasPrefix("Second Retina ") })
        // The same bytes for both Retina-sized displays.
        let folder = s.model.outputs.desktopFolder(s.editor.recipe.id)
        let built = try #require(names.first { $0.hasPrefix("Built-in Retina ") })
        let second = try #require(names.first { $0.hasPrefix("Second Retina ") })
        #expect(FileManager.default.contents(atPath: folder.appendingPathComponent(built).path)
                == FileManager.default.contents(atPath: folder.appendingPathComponent(second).path))
    }

    @Test func setAsDesktopNeverCancelsAnExport() async throws {
        let s = try await O.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        s.editor.exportRecord = WallpaperExportRecord(lastFolderBookmark: Data("ok:\(s.folder.path)".utf8),
                                                      lastFolderPath: s.folder.path)
        let export = Task { await s.model.export(id, present: s.probe.present) }
        let desktop = Task { await s.model.setDesktop(id, present: s.probe.present) }
        await export.value
        await desktop.value
        #expect(O.files(s.folder) == ["Dawn 3456x2234.png"])
        #expect(s.desktop.sets.isEmpty)
        #expect(s.probe.windowToasts.last?.0.title == "Saved 1 image to \(s.folder.lastPathComponent)")
    }
}
