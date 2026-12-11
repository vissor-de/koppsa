import AppKit
import Foundation
import KoppsaEngine
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, app-wide motion: I55 (KMotion everywhere), I43, I42's and I34's fades, I36 (the Harmony card keeps its
/// height). Offscreen only: views are measured in a window that is never shown, nothing is rendered to an image.
@MainActor @Suite(.serialized) struct AuditMotionTests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    // MARK: I55: the rule

    @Test func i55TheHelpersCurvesAndDurations() {
        #expect(KMotion.appearDuration == 0.2 && KMotion.valueDuration == 0.15 && KMotion.swapDuration == 0.12)
        #expect(KMotion.appear(reduceMotion: false) == .easeInOut(duration: 0.2))
        #expect(KMotion.value(reduceMotion: false) == .easeInOut(duration: 0.15))
        #expect(KMotion.swap(reduceMotion: false) == .easeInOut(duration: 0.12))
        #expect(KMotionModifier<Bool>.animation(.appear, reduceMotion: false) == KMotion.appear(reduceMotion: false))
        #expect(KMotionModifier<Bool>.animation(.value, reduceMotion: false) == KMotion.value(reduceMotion: false))
        #expect(KMotionModifier<Bool>.animation(.swap, reduceMotion: false) == KMotion.swap(reduceMotion: false))
        // A fade, never a slide.
        let motion = try? Self.source("App/DesignSystem/Motion.swift")
        #expect(motion?.contains("static var transition: AnyTransition { .opacity }") == true)
        #expect(motion?.contains(".move(edge") == false && motion?.contains(".slide") == false)
        // Wallpapers runs on the same helper; its own is gone.
        #expect(!FileManager.default.fileExists(atPath: AppSource.root.appendingPathComponent("App/Wallpapers/WallpaperMotion.swift").path))
    }

    @Test func i55ReduceMotionMakesEveryPathInstant() throws {
        #expect(KMotion.appear(reduceMotion: true) == nil && KMotion.value(reduceMotion: true) == nil
                && KMotion.swap(reduceMotion: true) == nil)
        for kind in [KMotionModifier<Bool>.Kind.appear, .value, .swap] {
            #expect(KMotionModifier<Bool>.animation(kind, reduceMotion: true) == nil)
        }
        #expect(!KMotion.moves(reduceMotion: true) && KMotion.moves(reduceMotion: false))
        // Every animation in the app is KMotion's, Reduce Motion aware, or a hover colour step (not movement).
        let allowed = ["KMotion.", "KInteraction.motion(", "withAnimation(nil)", "KInteraction.animation, value: state",
                       "KInteraction.animation, value: hovered", "KInteraction.animation, value: fieldFocused"]
        let root = AppSource.root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" && $0.lastPathComponent != "Motion.swift" }
        for url in files {
            let text = try String(contentsOf: url, encoding: .utf8)
            for line in text.split(separator: "\n") where line.contains(".animation(") || line.contains("withAnimation(") {
                #expect(allowed.contains { line.contains($0) }, "\(url.lastPathComponent): \(line)")
            }
            for line in text.split(separator: "\n") where line.contains(".transition(") {
                #expect(line.contains(".transition(KMotion.transition)"), "\(url.lastPathComponent): \(line)")
            }
        }
    }

    // MARK: I55: the places

    @Test func i55EveryPlaceThatSnappedNowUsesTheHelper() throws {
        let shell = try Self.source("App/Shell/ShellView.swift")
        for dialog in ["KAppear(session.newTokenShown)", "KAppear(session.exportFlow)", "KAppear(wallpapers?.folderError)",
                       "KAppear(yourLibrary?.deleteDialog)", "KAppear(yourLibrary?.trashConfirm)",
                       "KAppear(if: session.shortcutsSheetOpen)", "KAppear(commandPalette.flatMap"] {
            #expect(shell.contains(dialog), "\(dialog)")
        }
        #expect(try Self.source("App/Shell/UpdateViews.swift").contains("KAppear(if: session.updateSheetOpen"))
        // Inspector swaps cross-fade within a page; a new page swaps at once.
        #expect(shell.contains(".id(Self.inspectorKind(session))\n                            .transition(KMotion.transition)\n                            .transaction(value: session.destination) { $0.animation = nil }\n                            .kSwapMotion(value: Self.inspectorKind(session))"))
        // Columns stay instant.
        #expect(shell.contains(".transaction { if !$0.keepsAnimation { $0.animation = nil } }"))
        #expect(try Self.source("App/Shell/ToastCenter.swift").contains(".animation(KMotion.appear(reduceMotion: reduceMotion), value: center.toasts)"))
        let topic = try Self.source("App/Topic/TopicView.swift")
        #expect(topic.contains("if notice { noticeBar.transition(KMotion.transition) }"))
        #expect(topic.contains(".kAppearMotion(value: TopicMotionKey(") && topic.contains(".kSwapMotion(value: model.isThinking)"))
        #expect(topic.contains("skeleton(i, stripHeight: stripHeight).id(\"skeleton-\\(i)\").transition(KMotion.transition)"))
        let yours = try Self.source("App/YourLibrary/YourLibraryView.swift")
        #expect(yours.contains(".kAppearMotion(value: Self.layoutKey(model))") && yours.contains(".kAppearMotion(value: model.trash.map(\\.id))"))
        let image = try Self.source("App/Image/ImageDoorView.swift")
        #expect(image.components(separatedBy: ".kAppearMotion(value: cards.map(\\.id))").count == 3)
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(iterate.contains(".transaction(value: Self.renderKey(session)) { $0.animation = nil }\n            .kAppearMotion(value: Self.motionKey(session, p))"))
        #expect(iterate.contains("WhatsMissingCard(session: session, model: missing)\n                        .transition(KMotion.transition)"))
        #expect(iterate.contains("card($0, layout: layout).transition(KMotion.transition)"))
        let systemize = try Self.source("App/Systemize/SystemizeView.swift")
        #expect(systemize.contains("SystemizeFailureCard(session: session, banner: banner).transition(KMotion.transition)"))
        #expect(systemize.contains(".kAppearMotion(value: SystemizeMotionKey("))
        #expect(try Self.source("App/Curator/CuratorView.swift").contains(".kAppearMotion(value: CuratorQueueView.motionKey(service))"))
        // Doc 06 says what doc 07 says: instant with Reduce Motion.
        let doc06 = try Self.source("docs/06-screens-flows.md")
        #expect(!doc06.contains("replaced by fades") && doc06.contains("With Reduce Motion on, they are instant"))
    }

    /// Your library's cards ease on delete and move, but not while a search is typed.
    @Test func i55YourLibraryKeepsSearchResultsInstant() throws {
        let yours = try Self.source("App/YourLibrary/YourLibraryView.swift")
        #expect(yours.contains("model.isSearching ? [] : model.sections.map { $0.cards.map(\\.id) }"))
    }

    // MARK: I43, I42, I34

    @Test func i43TheTonesFoldAndTheCropLegendEase() throws {
        let inspector = try Self.source("App/Wallpapers/WallpaperInspectorView.swift")
        #expect(inspector.contains("value: Self.cards(editor, tonesOpen: tonesOpen))"))
        #expect(inspector.contains("ForEach(entries, id: \\.id) { e in row(e).transition(KMotion.transition) }"))
        #expect(inspector.contains(".buttonStyle(KRowButtonStyle())\n            .focusEffectDisabled()\n            .accessibilityLabel(open ? \"Fold tones\""))
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.contains("legend: editor.output.showCrops && !editor.canvas.others.isEmpty))"))
        #expect(try Self.source("App/Wallpapers/WallpaperOutputViews.swift").contains(".accessibilityElement(children: .contain)\n        // Audit 2, I43: it fades in and out beside the preview (the editor's rows key eases the room it takes).\n        .transition(KMotion.transition)"))
        #expect(WallpaperEditorView.EditorRows(describe: false, stopsBar: false, legend: true)
                != WallpaperEditorView.EditorRows(describe: false, stopsBar: false))
    }

    @Test func i42TheEditorsToastFades() throws {
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.contains(".overlay(alignment: .bottom) { WallpaperPreviewToast(editor: editor) }"))
        #expect(editor.contains(".id(shown.id)\n                .transition(KMotion.transition)"))
        #expect(editor.contains(".animation(KMotion.appear(reduceMotion: reduceMotion), value: editor.toast?.id)"))
    }

    @Test func i34TheImageDoorsPictureFadesIn() throws {
        let image = try Self.source("App/Image/ImageDoorView.swift")
        #expect(image.contains(".clipShape(RoundedRectangle(cornerRadius: M.imageRadius, style: .continuous))\n                        .transition(KMotion.transition)"))
        #expect(image.contains(".kAppearMotion(value: preview.thumbnail != nil)"))
        // The box is still held from the start, so nothing moves.
        #expect(image.contains(".frame(height: M.readingPictureHeight)"))
    }

    // MARK: I36

    @Test func i36TheHarmonyCardKeeps12bsHeightForEveryStructure() async throws {
        let size = CGSize(width: 1440, height: 900)
        var heights: [HarmonyStructure: CGFloat] = [:]
        for s in HarmonyDoorModel.structures {
            heights[s] = try await Harmony12bTests.measure(size: size, baseHue: 266, structure: s).card.height
        }
        for (s, h) in heights { #expect(abs(h - 574) < 0.01, "\(s): \(h)") }
        // Each structure's sentence: one line, plain words, no em dash; Triad has one too.
        for s in HarmonyDoorModel.structures {
            let text = HarmonyDoorModel.description(s)
            #expect(!text.isEmpty && !text.contains("\u{2014}") && !text.contains("\n") && text.count <= 80, "\(s)")
        }
        let view = try Self.source("App/Harmony/HarmonyDoorView.swift")
        #expect(view.contains("help: { HarmonyDoorModel.description($0) })") && !view.contains("model.structureDescription"))
        #expect(try Self.source("App/DesignSystem/Controls/KSegmented.swift").contains("segment(option.value, option.title).help(text).accessibilityHint(text)"))
    }
}
