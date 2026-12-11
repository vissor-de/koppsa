import AppKit
import KoppsaColor
import Testing
@testable import Koppsa

/// Audit 4 (docs/audit/04-modes-access-copy.md), batch 3: A13 finished.
@MainActor @Suite(.serialized) struct AuditModes4dTests {
    static let windows = [PanelFitTests.minimum, PanelFitTests.inspectorEdge, PanelFitTests.large]

    /// For 6 to 12 tones at 1200 x 760, 1320 x 760 and 2500 x 1480, every line a card keeps fits inside its padding
    /// and the lock badge, at its full size, fits the card. The lines themselves go through ViewThatFits (source).
    @Test func a13NothingOverlapsOrRunsPastTheCard() throws {
        var hidden: [String] = []
        for window in Self.windows {
            let row = ShellLayout.mainContentSize(window: window, inspector: true).width
            for n in 6...12 {
                let l = IterateCardLayout.forToneCount(n)
                let card = IterateCardLayout.cardWidth(toneCount: n, row: row)
                let inner = card - 2 * l.padding
                let at = "\(n) tones at \(Int(window.width)) x \(Int(window.height)): card \(card)"
                // The badge keeps its full size and never runs past the card.
                #expect(l.lockBadge <= card, "\(at)")
                // The number shows only beside room for the badge; the hex and the L line only where they fit.
                #expect(!l.showsNumber(cardWidth: card) || l.topRowWidth <= inner, "\(at)")
                #expect(!l.showsHex(cardWidth: card) || l.hexWidth <= inner, "\(at)")
                #expect(!l.showsValues(cardWidth: card) || l.valuesWidth <= inner, "\(at)")
                if !l.showsValues(cardWidth: card) { hidden.append("\(n)@\(Int(window.width))") }
            }
        }
        // The L line goes only on the narrow cards: 11 and 12 tones at 1200, 10 to 12 at 1320, none at 2500.
        #expect(hidden == ["11@1200", "12@1200", "10@1320", "11@1320", "12@1320"], "\(hidden)")
        let view = try AuditInteraction2Tests.source("App/Iterate/IterateView.swift")
        #expect(view.contains("Text(l).textStyle(KType.mono10half).opacity(M.numberOpacity).fixedSize()\n                        Color.clear.frame(width: 0, height: 0)"))
        #expect(view.contains("lockButton(c, layout: layout).fixedSize()"))
        #expect(view.contains(".help(c.fullText)\n        .accessibilityLabel(c.fullText)"))
    }

    @Test func a13TheCardsTooltipAndLabelCarryTheValues() {
        let c = IterateCard(id: UUID(), number: "12", name: "Dusk", hex: "#3a5f9c", values: [], contrast: "",
                            colour: OKLCH(L: 0.45, C: 0.09, h: 254), label: OKLCH(L: 0.95, C: 0, h: 0), locked: false)
        #expect(c.fullText == "Dusk, #3a5f9c, L 0.45, C 0.090, 254°")
    }

    /// A2, option (b) (Visar): text that informs takes text.secondary, which reads at 4.5:1 or more on every surface
    /// text.hint is drawn on; text.hint keeps its value for decoration (captions, chevrons, repeated glyphs).
    @Test func a2InformativeTextTakesTheSecondaryColour() throws {
        let surfaces = [KColor.bgPanelToken, KColor.bgCardToken, KColor.cardTopToken, KColor.ghostTopToken,
                        KColor.navSelectedTopToken, KColor.wellToken]
        for s in surfaces {
            #expect(Group21Tests.ratio(KColor.textSecondaryToken.dark, s.dark) >= 4.5, "\(s.name) dark")
            #expect(Group21Tests.ratio(KColor.textSecondaryToken.light, s.light) >= 4.5, "\(s.name) light")
        }
        #expect(KColor.textHintToken.dark == RGBA(0x76787e) && KColor.textHintToken.light == RGBA(0x86888e))
        let settings = try AuditInteraction2Tests.source("App/Settings/SettingsView.swift")
        #expect(settings.contains("Text(note).textStyle(KType.captionRelaxed).foregroundStyle(KColor.textSecondary)"))
        let failures = try AuditInteraction2Tests.source("App/Systemize/SystemizeFailureViews.swift")
        #expect(failures.contains("Text(problem).textStyle(KType.caption).foregroundStyle(KColor.textSecondary)"))
        let palette = try AuditInteraction2Tests.source("App/Commands/CommandPalette.swift")
        #expect(palette.contains("prompt: Text(CommandPaletteModel.placeholder).foregroundStyle(KColor.textSecondary)"))
        // Decoration keeps text.hint: the shortcut under Add tone.
        let iterate = try AuditInteraction2Tests.source("App/Iterate/IterateView.swift")
        #expect(iterate.contains("ShortcutGlyphs(modifiers: [.command], key: \"=\").foregroundStyle(KColor.textHint)"))
    }

    /// A3, A4, A5 and A7 (Visar, option B): every approved value against every surface it is drawn on, 4.5:1 for
    /// text and 3:1 for the toggle knob and the checkbox outline; the borders and text.hint unchanged.
    @Test func a3a4a5a7ApprovedValuesReachTheirTargets() throws {
        func check(_ token: ColorToken, dark: Bool, value: UInt32, on surfaces: [ColorToken], target: Double) {
            let c = dark ? token.dark : token.light
            #expect(c == RGBA(value), "\(token.name)")
            for s in surfaces {
                let r = Group21Tests.ratio(c, dark ? s.dark : s.light)
                #expect(r >= target, "\(token.name) on \(s.name), \(dark ? "dark" : "light"): \(r)")
            }
        }
        let k = KColor.self
        check(k.textTertiaryToken, dark: true, value: 0x93959a, on: [k.wellToken, k.bgPanelToken, k.bgCardToken,
              k.cardTopToken, k.navSelectedTopToken, k.panelTopToken], target: 4.5)
        check(k.codeGutterToken, dark: true, value: 0x7d7f84, on: [k.codeBackgroundToken, k.bgPanelToken], target: 4.5)
        check(k.primaryShortcutToken, dark: true, value: 0xb9bbc1, on: [k.primaryTopToken, k.primaryBottomToken],
              target: 4.5)
        check(k.statusOkTextToken, dark: false, value: 0x007c3f, on: [k.bgPanelToken, k.bgCardToken, k.wellToken,
              k.panelTopToken, k.cardTopToken], target: 4.5)
        check(k.codeValueToken, dark: false, value: 0xb15928, on: [k.codeBackgroundToken], target: 4.5)
        check(k.toggleOffKnobToken, dark: false, value: 0x808287, on: [k.bgControlToken], target: 3)
        check(k.checkboxStrokeToken, dark: true, value: 0x65666a, on: [k.panelTopToken, k.bgPanelToken], target: 3)
        check(k.checkboxStrokeToken, dark: false, value: 0x929294, on: [k.panelTopToken, k.bgPanelToken], target: 3)
        // Unchanged in both appearances.
        #expect(k.lineToken.dark == RGBA(0x26272a) && k.lineToken.light == RGBA(0xe4e4e7))
        #expect(k.wellStrokeToken.dark == RGBA(0x242528) && k.wellStrokeToken.light == RGBA(0xe2e2e5))
        #expect(k.textHintToken.dark == RGBA(0x76787e) && k.textHintToken.light == RGBA(0x86888e))
        // The decoration keeps the old values.
        #expect(k.textFaintToken.dark == RGBA(0x55575c) && k.compareGraphNodeToken.dark == RGBA(0x8a8c92))
        #expect(k.libraryEmptyNumberToken.dark == RGBA(0x45474c) && k.statusOkToken.light == RGBA(0x1f8a4c))
        // The text uses moved; the fills and icons did not.
        let toggle = try AuditInteraction2Tests.source("App/DesignSystem/Controls/KToggle.swift")
        #expect(toggle.contains("shape.strokeBorder(KColor.checkboxStroke, lineWidth: KMetrics.Stroke.hairline)"))
        let curator = try AuditInteraction2Tests.source("App/Curator/CuratorView.swift")
        #expect(curator.contains(".fill(c.thin ? KColor.statusWarn : KColor.textFaint)"))
        let apply = try AuditInteraction2Tests.source("App/Apply/ApplyView.swift")
        #expect(apply.contains("pair.grade == .aa ? KColor.statusOkText : KColor.statusWarn"))
        let sidebar = try AuditInteraction2Tests.source("App/Shell/SidebarView.swift")
        #expect(sidebar.contains("ShortcutGlyphs(modifiers: s.modifiers, key: s.key).foregroundStyle(KColor.textTertiary)"))
    }
}
