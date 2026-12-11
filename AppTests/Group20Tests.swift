import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Koppsa

/// Group 20 of the interaction audit: hover, focus and visual rules (A12, B18, B53, B83, C55, F59, F60, F62, F70,
/// F75, B23, F84). Logic, offscreen measurement and source tests only: no window is made.
@MainActor @Suite(.serialized) struct Group20Tests {
    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    /// The body of a type in a source file, up to the next top-level declaration.
    static func body(_ text: String, from marker: String, length: Int = 2400) throws -> Substring {
        let start = try #require(text.range(of: marker))
        return text[start.lowerBound...].prefix(length)
    }

    // MARK: A12 sidebar and rail items take hover and press

    @Test func a12SidebarAndRailItemsShowHoverAndPress() throws {
        // The row rule: hover one surface step from the panel, pressed two; none on the selected item or disabled.
        let hover = KInteraction.rowFill(.hover, scheme: .dark), pressed = KInteraction.rowFill(.pressed, scheme: .dark)
        #expect(hover != nil && pressed != nil && hover != pressed)
        #expect(KInteraction.rowFill(.pressed, scheme: .dark, selected: true) == nil)
        #expect(KInteraction.rowFill(.hover, scheme: .dark, enabled: false) == nil)
        let sidebar = try Self.source("App/Shell/SidebarView.swift")
        let style = try Self.body(sidebar, from: "private struct NavItemStyle")
        #expect(style.contains("pressed: configuration.isPressed"))
        #expect(style.contains("KInteraction.State(hovered: hovered, pressed: pressed)"))
        #expect(style.contains("KRowBackground(state: state, selected: selected)"))
        #expect(style.contains(".onHover { hovered = $0 }"))
        // Every sidebar and rail item uses it: none is a plain button.
        let rail = try Self.body(sidebar, from: "struct SidebarRail", length: 4000)
        #expect(rail.contains(".navItem("))
        #expect(sidebar.components(separatedBy: ".navItem(").count - 1 >= 7)
    }

    // MARK: B18, B53, B83 cards step their fill on hover

    @Test func b18StartCardsStepTheirFillOnHover() throws {
        let start = try Self.source("App/Start/StartView.swift")
        let style = try Self.body(start, from: "struct StartCardStyle")
        #expect(style.contains("KInteraction.State(hovered: hovered, pressed: pressed)"))
        #expect(style.contains(".environment(\\.kInteractionState, state)"))
        #expect(style.contains(".onHover { hovered = $0 }"))
        // Doors and palette cards both use it.
        #expect(start.contains(".buttonStyle(StartCardStyle(radius: S.paletteRadius))"))
        #expect(start.contains(".buttonStyle(StartCardStyle(radius: S.doorRadius))"))
        // The card fill reads that state: a hovered card is one surface step on, a pressed one two.
        let rest = KInteraction.cardStops
        let hovered = try #require(KInteraction.fill(rest, .hover, scheme: .dark))
        let pressed = try #require(KInteraction.fill(rest, .pressed, scheme: .dark))
        #expect(hovered != rest && pressed != hovered)
    }

    @Test func b53ProposalCardsStepTheirFillOnHover() throws {
        let topic = try Self.source("App/Topic/TopicView.swift")
        let card = try Self.body(topic, from: "struct ProposalCard: View", length: 4000)
        #expect(card.contains(".kCard(radius: T.cardRadius)"))
        #expect(card.contains(".kCardHover()"))
        // The hover's state reaches the card fill: kCardHover is outside kCard.
        let kCard = try #require(card.range(of: ".kCard(radius: T.cardRadius)"))
        let hover = try #require(card.range(of: ".kCardHover()"))
        #expect(kCard.lowerBound < hover.lowerBound)
    }

    @Test func b83LibraryCardsStepTheirFillOnHover() throws {
        let library = try Self.source("App/Library/LibraryView.swift")
        #expect(library.contains("LibraryCard(item: item, detail: detail(item), selected: selected)\n                }\n                .id(Self.scrollID(item.id))\n                .kCardHover()"))
        // KCardHover sets the state the card fill steps by, and only while enabled.
        let interaction = try Self.source("App/DesignSystem/Controls/KInteraction.swift")
        let hover = try Self.body(interaction, from: "struct KCardHover")
        #expect(hover.contains("KInteraction.State(hovered: hovered && isEnabled, pressed: false)"))
        #expect(hover.contains(".environment(\\.kInteractionState, state)"))
    }

    // MARK: C55 the Seed field's focus stroke only while focused

    @Test func c55TheSeedFieldDrawsTheFocusStrokeOnlyWhileFocused() throws {
        let seed = try Self.source("App/Seed/SeedDoorView.swift")
        // A2: the card's stroke always. No system focus ring, keyboard-only outline: a text field wears none.
        #expect(seed.contains(".kGradientStroke(shape, .card)") && !seed.contains("fieldFocused { FocusBorder"))
        #expect(!seed.contains(".kGradientStroke(shape, .glow)"))
    }

    // MARK: F59, F60 handle borders are never dark

    @Test func f59AndF60HandleBordersAreTheSubtleLightBorder() throws {
        #expect(KColor.handleBorderToken == KColor.markerRingToken)
        // Light in both modes: white at low opacity, never the dark line (#26272a) or text.primary.
        for value in [KColor.handleBorderToken.dark, KColor.handleBorderToken.light] {
            #expect(value.r == 255 && value.g == 255 && value.b == 255 && value.a < 0.5)
        }
        #expect(KColor.handleBorderToken.dark != KColor.lineToken.dark)
        let track = try Self.source("App/DesignSystem/Controls/KToneTrack.swift")
        #expect(track.contains("let border = KColor.handleBorder"))
        #expect(!track.contains("let border = KColor.line"))
        let dial = try Self.source("App/DesignSystem/Controls/KDial.swift")
        #expect(dial.contains("context.stroke(dot, with: .color(KColor.handleBorderToken.color(scheme)), lineWidth: M.handleBorder)"))
        #expect(KMetrics.Dial.handleBorder == 1)
    }

    // MARK: F62 the selected tone dot's ring

    @Test func f62TheSelectedDotRingIsTheControlsBoardsLightRing() throws {
        // The Controls board: 1.5 px #f4f4f5. Screen 45 (light) draws its markers' borders white (#ffffff, #f3f3f4),
        // so the ring stays the light foreground in light mode too.
        #expect(KColor.handleRingValue == RGBA(0xf4f4f5))
        #expect(KMetrics.Track.dotRing == 1.5)
        #expect(KToneTrack.ringsSelected("a", selection: "a"))
        #expect(!KToneTrack.ringsSelected("a", selection: "b"))
        let track = try Self.source("App/DesignSystem/Controls/KToneTrack.swift")
        #expect(track.contains(".strokeBorder(selected ? KColor.handleRing : KColor.markerRing, lineWidth: KMetrics.Track.dotRing)"))
    }

    // MARK: F70 text keeps 12 from a card's edges

    @Test func f70CardTextKeeps12FromEveryEdge() {
        typealias I = KMetrics.Image
        #expect(I.cardPadding + I.cardLabelPaddingX >= 12)
        #expect(I.cardPadding + I.cardLabelPaddingBottom >= 12)
        for (padding, x, bottom) in [(KMetrics.Topic.cardPadding, KMetrics.Topic.labelPaddingX, KMetrics.Topic.labelPaddingBottom),
                                     (KMetrics.Library.cardPadding, KMetrics.Library.labelPaddingX, KMetrics.Library.labelPaddingBottom),
                                     (KMetrics.Start.palettePadding, KMetrics.Start.labelPaddingX, KMetrics.Start.labelPaddingBottom)] {
            #expect(padding + x >= 12 && padding + bottom >= 12)
        }
        #expect(KMetrics.Seed.cardPadding >= 12)
    }

    @Test func f70TheImageToneCardLabelIsPaddedAtItsFoot() throws {
        let view = try Self.source("App/Image/ImageDoorView.swift")
        // Audit 2, I46: the label is one of three text layouts now, padded the same way.
        #expect(view.contains("label\n                    .padding(.horizontal, M.cardLabelPaddingX)\n                    .padding(.bottom, M.cardLabelPaddingBottom)"))
    }

    // MARK: F75 disabled buttons look disabled

    @Test func f75KButtonStyleDrawsTheDisabledLook() throws {
        #expect(KMetrics.Control.opacity(enabled: false) == 0.4)
        #expect(KMetrics.Control.opacity(enabled: true) == 1)
        // No hover or press change while disabled.
        #expect(KInteraction.fill(KInteraction.buttonStops(.primary), .hover, scheme: .dark, enabled: false) == nil)
        #expect(KInteraction.fill(KInteraction.buttonStops(.ghost), .pressed, scheme: .light, enabled: false) == nil)
        let style = try Self.source("App/DesignSystem/Controls/KButtonStyle.swift")
        #expect(style.contains("@Environment(\\.isEnabled) private var isEnabled"))
        #expect(style.contains(".opacity(KMetrics.Control.opacity(enabled: isEnabled))"))
        #expect(style.components(separatedBy: "enabled: isEnabled").count - 1 >= 3)
    }

    // MARK: B23 no shadows, tracked caps or underlines on Start

    @Test func b23StartHasNoShadowsCapsOrUnderlines() throws {
        let folder = AppSource.root.appendingPathComponent("App/Start")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for banned in [".shadow(", ".underline(", "textCase(.uppercase", ".uppercased()", ".tracking(", ".kerning("] {
                #expect(!text.contains(banned), "\(file.lastPathComponent): \(banned)")
            }
        }
        // The near-black window is the design's (A36): #0b0b0c in dark.
        #expect(KColor.bgWindowToken.dark == RGBA(0x0b0b0c))
    }

    // MARK: F84 the light primary button against bg.panel

    @Test func f84TheLightPrimaryButtonIsRecordedAsWaitingForDesignValues() throws {
        let panel = KColor.bgPanelToken.light
        let top = KColor.primaryTopToken.light, bottom = KColor.primaryBottomToken.light
        // Screen 46 draws these values (#ffffff to #e9e9ec, the stroke black 14% to 10%): the app matches it.
        #expect(top == RGBA(0xffffff) && bottom == RGBA(0xe9e9ec))
        let fill = max(LightRoleTests.ratio(top, panel), LightRoleTests.ratio(bottom, panel))
        let stroke = LightRoleTests.ratio(LightRoleTests.over(KColor.primaryStrokeTopToken.light, panel), panel)
        // Against bg.panel neither the fill nor its edge reaches 3:1: waiting for design values.
        #expect(fill < 3 && stroke < 3, "\(fill), \(stroke)")
        // Its label still reads.
        #expect(LightRoleTests.ratio(KColor.textPrimaryToken.light, bottom) >= 4.5)
        // Listed for design as row 13 of docs/notes/light-mode-colours.md.
    }
}
