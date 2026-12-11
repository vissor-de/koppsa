import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaTokens
import SwiftUI
import Testing
@testable import Koppsa

/// Audit 2, Visar's decisions part 2: I57, I60, I62, I63, I66, I68, I69, one test each. Offscreen only: no window
/// is shown, nothing is rendered to an image, the real clipboard is never touched (sessions use their own).
@MainActor @Suite(.serialized) struct AuditDecisions2Tests {
    static func source(_ path: String) throws -> String { try AuditInteraction2Tests.source(path) }

    static func messages(_ session: PaletteSession) -> [(String, ToastCenter.Kind)] {
        session.toastCenter.toasts.compactMap { t in
            if case .message(let text) = t.content { (text, t.kind) } else { nil }
        }
    }

    // MARK: I57

    /// Colour and picture items brighten their ring on hover, through one modifier: no lift, no scale.
    @Test func i57ColourAndPictureItemsBrightenTheirRingOnHover() throws {
        let interaction = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        #expect(interaction.contains("struct KRingHover<S: InsettableShape>: ViewModifier"))
        #expect(interaction.contains("shape.strokeBorder(KColor.itemRingHover, lineWidth: KMetrics.Stroke.hairline)"))
        let ring = interaction[interaction.range(of: "struct KRingHover")!.lowerBound...].prefix(900)
        #expect(!ring.contains("scaleEffect") && !ring.contains("offset(") && !ring.contains("shadow("))
        #expect(KColor.itemRingHover == KColor.seedSwatchRing)
        let places: [(String, String, Int)] = [
            ("App/Image/ImageDoorView.swift", ".kRingHover(shape)", 2),            // tone cards, recents
            ("App/Iterate/IterateView.swift", ".kRingHover(shape)", 1),            // tone cards
            ("App/Iterate/ToneSelectedViews.swift", ".kRingHover(shape)", 1),      // alternatives
            ("App/Apply/ApplyView.swift", ".kRingHover(", 2),                      // role cards, role shuffle
            ("App/Systemize/SystemizeView.swift", ".kRingHover(shape)", 1),        // ramp steps
            ("App/Systemize/SystemizeInspectorView.swift", ".kRingHover(shape)", 1), // Light and Dark cards
        ]
        for (path, call, count) in places {
            #expect(try Self.source(path).components(separatedBy: call).count - 1 == count, "\(path)")
        }
    }

    // MARK: I60

    /// Decided: outside Your library, palette cards keep Open and Make a wallpaper only; Topic proposals no menu.
    @Test func i60CardsOutsideYourLibraryKeepTwoItemsAndProposalsHaveNoMenu() throws {
        let start = try Self.source("App/Start/StartView.swift")
        let menu = start[start.range(of: "struct PaletteCardMenu: View")!.lowerBound...].prefix(1200)
        #expect(menu.components(separatedBy: "Button").count - 1 == 2)
        #expect(!menu.contains("Rename") && !menu.contains("Duplicate") && !menu.contains("Delete"))
        #expect(!(try Self.source("App/Topic/TopicView.swift")).contains(".contextMenu"))
    }

    // MARK: I62

    @Test func i62SeedAndRoleShuffleCardsAreChosenWithArrowsAndOpenedWithReturn() async throws {
        // Seed: none chosen at rest (screen 11), the arrows move through two columns, Return opens the chosen.
        let seed = SeedDoorModel()
        #expect(seed.selected == nil && seed.selectedKind == nil)
        seed.move(by: 1)
        #expect(seed.selected == 0)
        seed.move(by: SeedDoorView.columns)
        #expect(seed.selected == 2)
        seed.move(by: 99)
        #expect(seed.selected == seed.proposals.count - 1)
        #expect(seed.selectedKind == seed.proposals.last?.kind)
        let seedView = try Self.source("App/Seed/SeedDoorView.swift")
        #expect(seedView.contains(".onKeyPress(phases: .down) { key($0) }") && seedView.contains("case .return:"))
        // Role shuffle: Current chosen when it opens, the arrows move, Return applies the chosen mapping.
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        let before = session.document!.roles
        session.openRoleShuffle()
        #expect(session.roleShuffleSelected == 0)
        session.moveRoleSelection(by: 1)
        #expect(session.roleShuffleSelected == 1)
        session.moveRoleSelection(by: -5)
        #expect(session.roleShuffleSelected == 0)
        session.moveRoleSelection(by: KMetrics.Apply.gridColumns)
        let chosen = try #require(session.roleShuffleModel?.options[session.roleShuffleSelected])
        #expect(session.pickSelectedRoleOption())
        #expect(!session.roleShuffleOpen && session.document!.roles == chosen.map && chosen.map != before)
        #expect(try Self.source("App/Apply/ApplyView.swift").contains("case .return: session.pickSelectedRoleOption(); return .handled"))
        // Harmony: Return is Open in Iterate.
        let harmony = try Self.source("App/Harmony/HarmonyDoorView.swift")
        #expect(harmony.contains(".onKeyPress(.return, phases: .down) { press in\n            guard press.modifiers.isEmpty else { return .ignored }\n            open()"))
    }

    // MARK: I63

    @Test func i63EscOnAStepGoesBackToTheTokenAndOnATokenIsNotConsumed() async throws {
        let (f, session) = try await SystemizeTests.open()
        defer { f.cleanUp() }
        let tokens = try SystemizeTests.tokens(session)
        let token = try #require(tokens.semantic.dropFirst().first?.id)
        session.selectToken(token)
        // On a token: nothing, and the key goes on.
        #expect(!session.escapeStage())
        #expect(session.systemizeShown == .token(token))
        // A step, then Esc: back to that token.
        session.selectStep(StepRef(rampID: "neutral", step: 4))
        #expect(session.escapeStage())
        #expect(session.systemizeShown == .token(token))
        // A ramp's settings, then Esc: the same.
        session.selectRamp("neutral")
        #expect(session.escapeStage())
        #expect(session.systemizeSelection == .token(token))
    }

    // MARK: I66

    @Test func i66OneCopiedToastFailuresAsErrorsAndShortConfirmations() async throws {
        // Copies: the one Copied toast, the swatch only for a colour (the toast draws it only then).
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        session.pasteboard = NSPasteboard(name: NSPasteboard.Name("koppsa-audit-i66-\(UUID().uuidString)"))
        session.copyExportFile()
        let file = try #require(session.copied)
        #expect(file.colour == nil && file.text == session.exportScreen?.file)
        #expect(Self.messages(session).isEmpty, "no info message for a copy")
        session.copyText("#4a6fd1", colour: OKLCH(L: 0.5, C: 0.1, h: 260))
        #expect(session.copied?.colour != nil)
        #expect(try Self.source("App/Iterate/ToneSelectedViews.swift").contains("if let colour = note.colour {\n                Circle()"))
        // Failures are error toasts.
        DoorFailure.report(DoorFailure.open, in: session)
        #expect(Self.messages(session).last.map { $0.0 == "Couldn’t open the palette" && $0.1 == .error } == true)
        // Short confirmations.
        #expect(CuratorService.importedText(12) == "Imported 12 drafts" && CuratorService.importedText(1) == "Imported 1 draft")
        #expect(CuratorService.markedReadyText("Harbour fog") == "Marked Harbour fog ready")
        #expect(CollectionsEditorView.savedText == "Saved the collections")
        #expect(PaletteSession.startedBranchText("Branch 2") == "Started Branch 2")
        // Curly apostrophes and "Couldn’t" in every string the app shows.
        let root = AppSource.root.appendingPathComponent("App")
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)!
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        let literal = try NSRegularExpression(pattern: #""(?:[^"\\\n]|\\.)*""#)
        let straight = try NSRegularExpression(pattern: "[A-Za-z]'[A-Za-z]")
        for url in files {
            for line in try String(contentsOf: url, encoding: .utf8).split(separator: "\n") {
                let l = String(line)
                guard !l.trimmingCharacters(in: .whitespaces).hasPrefix("//"), !l.contains("AppServices.log"),
                      !l.contains("Logger") else { continue }
                for m in literal.matches(in: l, range: NSRange(l.startIndex..., in: l)) {
                    let text = (l as NSString).substring(with: m.range)
                    #expect(straight.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) == nil,
                            "\(url.lastPathComponent): \(text)")
                    #expect(!text.contains("Could not") && !text.contains("could not"), "\(url.lastPathComponent): \(text)")
                }
            }
        }
    }

    @Test func i66ABranchSaysItStarted() async throws {
        let (f, session) = try await ApplyTests.open()
        defer { f.cleanUp() }
        session.show(.iterate)
        #expect(session.shuffleUnlocked())
        await session.syncHistory()
        #expect(await session.newBranch())
        #expect(Self.messages(session).contains { $0.0 == "Started Branch 2" && $0.1 == .info })
    }

    // MARK: I68

    @Test func i68FillsSitOneInAndTheMultiSelectOutlineIsInside() throws {
        #expect(KMetrics.Shell.rowFillInsetY == 1)
        let interaction = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        #expect(interaction.contains("shape.fill(fill.color).padding(.vertical, drawsSurface ? 0 : KMetrics.Shell.rowFillInsetY)"))
        let sidebar = try Self.source("App/Shell/SidebarView.swift")
        #expect(sidebar.contains("KGradient.navSelectedFill.clipShape(shape.inset(by: 1)).padding(.vertical, inset)"))
        #expect(sidebar.contains("shape.strokeBorder(KGradient.cardStroke, lineWidth: KMetrics.Stroke.hairline).padding(.vertical, inset)"))
        #expect(try Self.source("App/Library/LibraryView.swift").contains(".padding(.vertical, KMetrics.Shell.rowFillInsetY)"))
        let iterate = try Self.source("App/Iterate/IterateView.swift")
        #expect(iterate.contains("if selected, session.selection.count > 1 {\n                shape.strokeBorder(KColor.proposalSelected, lineWidth: M.selectedOutline)"))
    }

    // MARK: I69

    @Test func i69TheWindowDeliversDropsInTheDoorAndUnreadableTypesShowTheirVariant() throws {
        let photo = ImageDropPreview(url: URL(fileURLWithPath: "/tmp/fuji-dawn.jpg"), pixelSize: CGSize(width: 2576, height: 1610),
                                     thumbnail: nil)
        #expect(photo.readable && photo.title == "Drop to extract colours")
        #expect(photo.line == "fuji-dawn.jpg · 2576 × 1610 · stays on your Mac")
        let psd = ImageDropPreview.unreadable(URL(fileURLWithPath: "/tmp/poster.psd"))
        #expect(!psd.readable && psd.title == "Koppsa can’t read this type")
        #expect(psd.line == "poster.psd · Koppsa reads PNG, JPEG, HEIC, TIFF, WebP and PDF")
        let drop = try Self.source("App/Start/ImageDrop.swift")
        #expect(drop.contains("guard let url, ImageDrop.takes(url) else { return }"))
        #expect(drop.contains("Text(preview.title)") && drop.contains("Text(preview.line)"))
        // The door has no drop target of its own, so the window's shows its state over the door too.
        #expect(!(try Self.source("App/Image/ImageDoorView.swift")).contains(".onDrop("))
        #expect(try Self.source("App/Shell/MainArea.swift").contains("KAppear(dropPreview) { ImageDropOverlay(preview: $0) }"))
    }
}
