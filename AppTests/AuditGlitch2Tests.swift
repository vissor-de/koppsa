import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, glitches part 2: I37 to I42 and I44. Offscreen; no window or panel is shown, nothing is rendered.
@MainActor @Suite(.serialized) struct AuditGlitch2Tests {
    typealias F = OpenPaletteTests

    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I37

    @Test func i37TheFilterMenuOpensInThePanelHost() throws {
        #expect(WallpaperPopoverDesign.libraryFilter.width == KMetrics.Library.menuWidth)
        #expect(WallpaperPopoverDesign.Kind.allCases.contains(.libraryFilter))
        #expect(LibraryView.filterMenuSpec == WallpaperPopoverPlacement.menu)
        let view = try Self.source("App/Library/LibraryView.swift")
        #expect(view.contains(".wallpaperPanel(isPresented: filter != nil && rect != .zero, spec: Self.filterMenuSpec,"))
        #expect(!view.contains(".offset(x: min(rect.minX"))
        // The panel is key while open: the menu reads its own keys (I7's routing).
        #expect(view.contains("switch LibraryMenuKeys.route(press.key, row: highlighted, count: options.count)"))
    }

    // MARK: I38

    @Test func i38TheCommandPaletteOpensFromListsKeptCurrent() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let rows = await CommandPaletteLists.yourPalettes(in: f.store)
        #expect(rows.map(\.id) == [f.id.uuidString] && rows.first?.detail == "Your library")
        let shell = try Self.source("App/Shell/ShellView.swift")
        let open = try #require(shell.range(of: "fileprivate func openCommandPalette() {"))
        let body = shell[open.lowerBound...].prefix(900)
        #expect(!body.contains("await"))
        #expect(shell.contains("focusMemory.remember()\n                    openCommandPalette()"))
    }

    // MARK: I39

    @Test func i39OnlyARealPointerMoveSelectsARow() throws {
        let model = CommandPaletteModel(sources: CommandPaletteSources(session: PaletteSession()))
        #expect(model.items.count > 2)
        model.select(0)
        // The palette opens under a resting pointer, and Down scrolls a row under it: no selection change.
        model.hover(2, at: CGPoint(x: 300, y: 200))
        model.hover(1, at: CGPoint(x: 300, y: 200))
        #expect(model.selection == 0)
        // The pointer moves: the row under it is selected.
        model.hover(1, at: CGPoint(x: 302, y: 210))
        #expect(model.selection == 1)
        let view = try Self.source("App/Commands/CommandPalette.swift")
        #expect(!view.contains(".onHover { if $0 { model.select(n) } }"))
    }

    // MARK: I40

    @Test func i40ToastsAndTheRenamePillShareOneColumn() throws {
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("ToastStackView(center: session.toastCenter)\n                    renameHint"))
        #expect(!shell.contains("hintBottom"))
    }

    // MARK: I41

    @Test func i41DeletingAWallpaperSelectsItsNeighbour() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        let p = try await WallpaperTests.palette(env)
        for form in [WallpaperForm.mesh, .linear, .aurora] { _ = try #require(await model.create(form: form, from: .yours(p))) }
        await model.reload()
        let ids = model.entries.map(\.id)
        #expect(ids.count == 3)
        model.selection = ids[1]
        await model.delete(ids[1])
        #expect(model.selection == ids[2])
        model.selection = ids[2]
        await model.delete(ids[2])
        #expect(model.selection == ids[0])

        let a = UUID(), b = UUID(), c = UUID()
        #expect(WallpapersModel.neighbour(of: b, in: [a, b, c]) == c)
        #expect(WallpapersModel.neighbour(of: c, in: [a, b, c]) == b)
        #expect(WallpapersModel.neighbour(of: a, in: [a]) == nil)
    }

    // MARK: I42

    @Test func i42TheEditorToastPausesWhileHovered() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await WallpaperTests.editing(env)
        editor.toastLifetime = .milliseconds(120)
        editor.show(WallpaperToast(kind: .done, title: "Exported"))
        editor.hoverToast(true)
        try await Task.sleep(for: .milliseconds(400))
        #expect(editor.toast != nil, "hovered: still shown")
        editor.hoverToast(false)
        #expect(await F.eventually { editor.toast == nil })
        let view = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(view.contains(".onHover { editor.hoverToast($0) }"))
    }

    // MARK: I44

    @Test func i44TheInspectorPictureIsNeverSquashed() async throws {
        let rendering = try Self.source("App/Wallpapers/WallpaperRendering.swift")
        #expect(rendering.contains(".aspectRatio(contentMode: .fill)\n                        .frame(width: geo.size.width, height: geo.size.height)\n                        .clipped()"))

        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let model = env.model()
        let p = try await WallpaperTests.palette(env, 1)
        let id = try #require(await model.create(form: .aurora, from: .yours(p)))
        await model.reload()
        let thumbnails = WallpaperThumbnails()
        model.thumbnails = thumbnails
        thumbnails.inspectorPoints = CGSize(width: 287, height: 185)
        model.selection = nil
        model.selection = id
        let entry = try #require(model.entries.first { $0.id == id })
        let key = try #require(WallpaperThumbnails.key(entry.recipe, palette: model.palette(for: entry.recipe),
                                                       points: CGSize(width: 287, height: 185)))
        // The selection's change started the render at the inspector's size.
        #expect(await F.eventually { thumbnails.cached(key) != nil })
    }
}
