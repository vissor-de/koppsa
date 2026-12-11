import Foundation
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// Audit 1: no file content crashes the app. A wallpaper or palette file that is cut short or is not JSON at all
/// opens nothing and shows the existing "could not be opened" state; home and the list go on without it. Runs over
/// temporary stores; no window opens.
@MainActor @Suite(.serialized) struct AuditCorruptFileTests {
    static let damage: [(String, (Data) -> Data)] = [
        ("truncated", { $0.prefix($0.count / 2) }),
        ("garbage", { _ in Data("\u{1}\u{2}not json at all {[".utf8) }),
        ("empty", { _ in Data() }),
    ]

    @Test func aDamagedWallpaperFileOpensNothingAndHomeGoesOn() async throws {
        for (name, damage) in Self.damage {
            let env = try await WallpaperTests.env()
            defer { env.cleanUp() }
            let model = env.model()
            let palette = try await WallpaperTests.palette(env)
            let bad = try #require(await model.create(form: .mesh, from: .yours(palette)))
            let good = try #require(await model.create(form: .linear, from: .yours(palette)))
            await model.show(nil, display: WallpaperDisplay.drawn)
            let file = env.wallpapers.folder.appendingPathComponent("\(bad.uuidString).json")
            try damage(try Data(contentsOf: file)).write(to: file)
            await model.reload()
            #expect(!model.entries.contains { $0.id == bad }, "\(name)")
            #expect(model.entries.contains { $0.id == good }, "\(name)")
            await model.show(bad, display: WallpaperDisplay.drawn)
            #expect(model.editor == nil && model.openFailed == bad, "\(name)")
            // The good one still opens.
            await model.show(good, display: WallpaperDisplay.drawn)
            #expect(model.editor?.recipe.id == good, "\(name)")
        }
    }

    @Test func aDamagedPaletteFileOpensNothingAndSaysSo() async throws {
        for (name, damage) in Self.damage {
            let f = try await OpenPaletteTests.fixture()
            defer { f.cleanUp() }
            let file = f.root.appendingPathComponent("Palettes/\(f.id.uuidString)/palette.json")
            try damage(try Data(contentsOf: file)).write(to: file)
            let session = PaletteSession()
            session.attach(f.environment)
            session.destination = .palette(f.id)
            await session.settled()
            #expect(session.document == nil && session.openFailed == f.id, "\(name)")
            // The store lists it as unreadable instead of failing the whole list.
            let listing = await PaletteStore(root: f.root).list()
            #expect(listing.unreadable.contains { $0.id == f.id } || !listing.summaries.contains { $0.id == f.id }, "\(name)")
        }
    }

    @Test func aWallpaperFileWithEmptyCollectionsOpensRepaired() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        let palette = try await WallpaperTests.palette(env)
        let id = try #require(await model.create(form: .mesh, from: .yours(palette)))
        await model.show(nil, display: WallpaperDisplay.drawn)
        // The file as S1 found it: a mesh with no points.
        let file = env.wallpapers.folder.appendingPathComponent("\(id.uuidString).json")
        var text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
        let range = try #require(text.range(of: #""points"\s*:\s*\[[\s\S]*?\]\s*(?=,\s*"rows"|,\s*"smoothness"|,\s*"warp"|,\s*"autoFill"|,\s*"frame"|\})"#,
                                            options: .regularExpression))
        text.replaceSubrange(range, with: #""points":[]"#)
        try Data(text.utf8).write(to: file)
        await model.reload()
        #expect(model.entries.contains { $0.id == id })
        await model.show(id, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        guard case .mesh(let m) = editor.recipe.formParams else { Issue.record("not a mesh"); return }
        #expect(m.points.count == m.columns * m.rows)
        #expect(editor.strip.images.count == WallpaperForm.allCases.count && editor.preview != nil)
    }
}
