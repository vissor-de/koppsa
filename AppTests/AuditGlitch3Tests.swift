import AppKit
import Foundation
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, glitches part 3: I45, I47 to I54. Offscreen; no window is shown, nothing is rendered.
@MainActor @Suite(.serialized) struct AuditGlitch3Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I45

    @Test func i45TheCompactFromPillIsCappedAndTheNameKeepsItsRoom() throws {
        #expect(KMetrics.Wallpaper.fromCompactMaxWidth == 180)
        let view = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(view.contains(".frame(maxWidth: compact ? M.fromCompactMaxWidth : nil, alignment: .leading)"))
        #expect(view.contains(".fixedSize(horizontal: !compact, vertical: true)"))
        #expect(view.contains("place: .header)\n                    .layoutPriority(1)"))
    }

    // MARK: I47

    @Test func i47TheCuratorCardWrapsWhereItDoesNotFit() throws {
        #expect(KMetrics.Curator.noteMaxWidth == 160)
        let card = try Self.source("App/Curator/CuratorEditorView.swift")
        #expect(card.contains("CuratorFlow(spacing: M.hexGap) {"))
        #expect(card.contains(".frame(maxWidth: M.noteMaxWidth)\n                    .fixedSize()"))
        #expect(card.contains("VStack(alignment: .trailing, spacing: M.footerGap) {"))
    }

    // MARK: I48

    @Test func i48TheLibraryIsReadInTheBackgroundAndThePageKeepsItsPlaces() async throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        #expect(service.library != nil)
        let read = try #require(service.reloadLibraryInBackground())
        #expect(service.loadingLibrary && !service.needsRepo && service.library != nil)
        await read.value
        #expect(!service.loadingLibrary && service.library != nil)
        // A later read wins over one still running.
        let first = try #require(service.reloadLibraryInBackground())
        service.reloadLibrary()
        await first.value
        #expect(!service.loadingLibrary)
        let shell = try Self.source("App/Shell/ShellView.swift")
        #expect(shell.contains("$0.curator.library != nil || $0.curator.loadingLibrary"))
        #expect(try Self.source("App/Curator/CuratorView.swift").contains("service.openPage()"))
    }

    // MARK: I49

    @Test func i49AFilterThatHidesTheSelectionSaysSo() throws {
        let w = CuratorTests.World()
        defer { w.cleanUp() }
        let service = try CuratorTests.ready(w)
        let draft = try CuratorTests.tagged(service, "Fuji dawn")
        service.select(draft.id)
        service.toggleFilter(.mood, "no-such-word")
        #expect(service.visibleDrafts.isEmpty)
        #expect(service.selectedID == nil, "the editor shows no draft the queue no longer lists")
        #expect(service.queueTitle == "0 ready of 0")
        service.clearFilter()
        #expect(service.filter == nil && service.selectedID == draft.id)
        #expect(try Self.source("App/Curator/CuratorView.swift").contains("No drafts tagged \\(filter.word)."))
    }

    // MARK: I50

    @Test func i50TheSelectedAndDraggedPinsAreOnTop() throws {
        let a = UUID(), b = UUID()
        #expect(ImagePin.order(a, selected: a, dragged: nil) > ImagePin.order(b, selected: a, dragged: nil))
        #expect(ImagePin.order(b, selected: a, dragged: b) > ImagePin.order(a, selected: a, dragged: b))
    }

    // MARK: I51

    @Test func i51TheResultShowsWithTheWorkingCopyRead() throws {
        let model = try Self.source("App/Image/ImageDoorModel.swift")
        let read = try #require(model.range(of: "            await loadSampler(url)\n            guard mine == request else { return }\n            state = .result(shown)"))
        #expect(!model[read.upperBound...].prefix(900).contains("await loadSampler(url)"))
    }

    // MARK: I52

    @Test func i52TheColourMapKeepsTheLastFewSizes() {
        let renderer = ColourMapRenderer()
        for size in 100...112 { _ = renderer.image(size: CGFloat(size), scale: 1, scheme: .dark) }
        #expect(renderer.count == ColourMapRenderer.kept)
        // The most recently used stays.
        _ = renderer.image(size: 108, scale: 1, scheme: .dark)
        _ = renderer.image(size: 140, scale: 1, scheme: .dark)
        #expect(renderer.count == ColourMapRenderer.kept)
    }

    // MARK: I53

    @Test func i53TheCodePreviewIsOneTextAndOpensAtTheTop() throws {
        let view = try Self.source("App/Export/ExportView.swift")
        #expect(view.contains(".scrollIndicators(.never)\n            // Audit 2, I53: another file or format opens at its top left.\n            .id(model.file)"))
        #expect(view.contains("CodeSyntax.joined(shown, format)\n                .fixedSize()\n                .textSelection(.enabled)"))
        #expect(!view.contains("LazyVStack"))
    }

    // MARK: I54

    @Test func i54ThePulseAndLibraryScrollKeepTheirAnimation() throws {
        #expect(Transaction.kept(.default).keepsAnimation)
        #expect(!Transaction(animation: .default).keepsAnimation)
        #expect(try Self.source("App/Shell/ShellView.swift").contains(".transaction { if !$0.keepsAnimation { $0.animation = nil } }"))
        #expect(try Self.source("App/Image/ImageDoorView.swift").contains("withTransaction(.kept(.easeInOut(duration: M.pinPulseDuration)"))
        // Library's scroll is the shared page follower's now (Audit 2, I59), still marked to keep its animation.
        #expect(try Self.source("App/Shell/MainArea.swift").contains("withTransaction(.kept(KInteraction.motion(reduceMotion: reduceMotion)))"))
    }
}
