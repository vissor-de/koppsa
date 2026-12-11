import AppKit
import KoppsaColor
import SwiftUI

/// Type in a preview: Geist at the design's size and weight, its line height and letter spacing.
private struct PreviewType: ViewModifier {
    let size: CGFloat
    let weight: Int
    var lineHeight: CGFloat?
    var spacing: CGFloat = 0
    @Environment(\.previewScale) private var k

    func body(content: Content) -> some View {
        // Drawn at the final size: the type is set at its size times the preview's scale (no scaleEffect, which
        // would draw the text at its design size and enlarge the result, blurred).
        let style = TextStyle(name: "preview", family: .geist, size: size * k, weight: weight, lineHeight: lineHeight,
                              letterSpacingEm: spacing)
        return content.textStyle(style)
    }
}

extension EnvironmentValues {
    /// The Apply previews' scale against their reference width (ScaledPreview): every length and type size in
    /// PagePreview and AppPreview is multiplied by it, so the preview is drawn at the size it is shown.
    @Entry var previewScale: CGFloat = 1
}

extension EdgeInsets {
    /// These insets times `k`.
    func scaled(_ k: CGFloat) -> EdgeInsets {
        EdgeInsets(top: top * k, leading: leading * k, bottom: bottom * k, trailing: trailing * k)
    }
}

/// Doc 06 4.7's contrast marks (E10): every text in a preview shows its pass or fail on hover, as a tooltip (the
/// app's way of saying a thing on hover), so the preview stays as drawn.
struct ContrastMark: ViewModifier {
    let colours: ApplyColours
    let ink: ApplySlot
    let fill: ApplySlot

    static func text(_ colours: ApplyColours, ink: ApplySlot, on fill: ApplySlot) -> String {
        let r = WCAG.ratio(colours.colour(ink).mapped(to: .sRGB), colours.colour(fill).mapped(to: .sRGB))
        let grade = ToneInspectorModel.Grade(r)
        let verdict = grade == .aa ? "passes 4.5:1" : grade == .aaLarge ? "large text only, below 4.5:1" : "fails 3:1"
        return "\(String(format: "%.2f", r)):1, \(grade.title), \(verdict)"
    }

    func body(content: Content) -> some View {
        content.help(Self.text(colours, ink: ink, on: fill))
    }
}

extension View {
    func contrastMark(_ colours: ApplyColours, _ ink: ApplySlot, on fill: ApplySlot) -> some View {
        modifier(ContrastMark(colours: colours, ink: ink, fill: fill))
    }
}

private extension View {
    func pv(_ size: CGFloat, _ weight: Int = 400, lh: CGFloat? = nil, ls: CGFloat = 0) -> some View {
        modifier(PreviewType(size: size, weight: weight, lineHeight: lh, spacing: ls))
    }
}

/// Lays a preview out as at its reference width (screen 17 at 1440) and draws it at the width it is given: every
/// length and type size times the scale (`previewScale`), so it is sharp at any size; the height it fills follows,
/// so it stretches the way the design's flex layout does.
///
/// E13: the scale stops at one and a half, and never makes the logical height less than the content needs (its
/// least height at the reference width, measured from a hidden copy): past either limit the preview is laid out
/// wider at the smaller scale, so it fills the box and nothing at its foot is cut by the frame's clip.
struct ScaledPreview<Content: View>: View {
    /// Audit 2, I33: which preview this is (its text and layout, not its colours), for its least height.
    let kind: String
    @ViewBuilder let content: Content

    static func scale(box: CGSize, least: CGFloat) -> CGFloat {
        let byWidth = max(box.width, 1) / KMetrics.Apply.referenceWidth
        var s = min(byWidth, KMetrics.Apply.previewMaxScale)
        if least > 0, box.height > 0 { s = min(s, box.height / least) }
        return max(s, 0.01)
    }

    var body: some View {
        // Audit 2, I33: the least height is known before the first frame (measured once per kind), so the
        // preview never draws cut and then shrinks, and Page and App never borrow each other's.
        let least = PreviewLeast.height(kind) { content }
        GeometryReader { geo in
            let s = Self.scale(box: geo.size, least: least)
            content
                .environment(\.previewScale, s)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .clipped()
        }
    }
}

/// Audit 2, I33: a preview's least height at its reference width (scale 1), measured offscreen the first time the
/// kind is drawn and kept: the previews' text and layout are fixed, only their colours change.
@MainActor enum PreviewLeast {
    private static var heights: [String: CGFloat] = [:]

    static func height<V: View>(_ kind: String, _ content: () -> V) -> CGFloat {
        if let known = heights[kind] { return known }
        let host = NSHostingView(rootView: content()
            .environment(\.previewScale, 1)
            .frame(width: KMetrics.Apply.referenceWidth)
            .fixedSize(horizontal: false, vertical: true))
        let height = host.fittingSize.height
        if height > 0 { heights[kind] = height }
        return height
    }

    static func known(_ kind: String) -> CGFloat? { heights[kind] }
}

// MARK: Page (screen 17)

/// The page preview's values at its reference width (screen 17).
enum PageMetrics {
    static let padding = EdgeInsets(top: 30, leading: 44, bottom: 36, trailing: 44)
    static let logoGap: CGFloat = 9
    static let logo: CGFloat = 18
    static let logoRing: CGFloat = 4
    static let navGap: CGFloat = 28
    static let ctaBorder: CGFloat = 1.5
    static let ctaPadding = EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)
    static let heroGap: CGFloat = 18
    static let heroWidth: CGFloat = 560
    static let pillHeight: CGFloat = 28
    static let pillPadding: CGFloat = 12
    static let bodyWidth: CGFloat = 470
    static let bodyOpacity = 0.82
    static let buttonsGap: CGFloat = 10
    static let buttonsTop: CGFloat = 6
    static let primaryPadding = EdgeInsets(top: 13, leading: 22, bottom: 13, trailing: 22)
    static let secondaryPadding = EdgeInsets(top: 13, leading: 6, bottom: 13, trailing: 6)
    static let cardsGap: CGFloat = 12
    static let cardRadius: CGFloat = 16
    static let cardPadding: CGFloat = 18
    static let cardGap: CGFloat = 10
    static let cardIcon: CGFloat = 26
    static let badgeHeight: CGFloat = 22
    static let badgePadding: CGFloat = 9
    static let cardBodyOpacity = 0.8
}

/// "Oriel", the page preview (screen 17): every colour from the preview's colours, none of its own.
struct PagePreview: View {
    typealias M = PageMetrics
    let colours: ApplyColours
    private let copy = ApplyCopy.page
    @Environment(\.previewScale) private var k

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            nav
            Spacer(minLength: 0)
            hero
            Spacer(minLength: 0)
            cards
        }
        .padding(M.padding.scaled(k))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(colours.color(.text))
        .background(colours.color(.ground))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Page preview")
    }

    private var nav: some View {
        HStack(spacing: 0) {
            HStack(spacing: M.logoGap * k) {
                Circle().strokeBorder(colours.color(.accent), lineWidth: M.logoRing * k).frame(width: M.logo * k, height: M.logo * k)
                Text(copy.studio).pv(17, 600, ls: -0.03).contrastMark(colours, .text, on: .ground)
            }
            Spacer(minLength: M.navGap * k)
            HStack(spacing: M.navGap * k) {
                ForEach(copy.nav, id: \.self) { Text($0).pv(14, 500).contrastMark(colours, .text, on: .ground) }
            }
            Spacer(minLength: M.navGap * k)
            Text(copy.cta).pv(13, 600).contrastMark(colours, .text, on: .ground)
                .padding(M.ctaPadding.scaled(k))
                .overlay(Capsule().strokeBorder(colours.color(.text), lineWidth: M.ctaBorder * k))
        }
        .lineLimit(1)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: M.heroGap * k) {
            Text(copy.pill).pv(12, 600).contrastMark(colours, .onHighlight, on: .highlight)
                .foregroundStyle(colours.color(.onHighlight))
                .padding(.horizontal, M.pillPadding * k)
                .frame(height: M.pillHeight * k)
                .background(Capsule().fill(colours.color(.highlight)))
            Text(copy.headline.joined(separator: "\n")).pv(56, 600, lh: 0.98, ls: -0.05)
                .contrastMark(colours, .text, on: .ground)
                .fixedSize(horizontal: false, vertical: true)
            Text(copy.body).pv(16, lh: 1.55).contrastMark(colours, .text, on: .ground)
                .opacity(M.bodyOpacity)
                .frame(maxWidth: M.bodyWidth * k, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: M.buttonsGap * k) {
                Text(copy.primary).pv(14, 600).contrastMark(colours, .onAccent, on: .accent)
                    .foregroundStyle(colours.color(.onAccent))
                    .padding(M.primaryPadding.scaled(k))
                    .background(Capsule().fill(colours.color(.accent)))
                Text(copy.secondary).pv(14, 600).contrastMark(colours, .accentText, on: .ground)
                    .foregroundStyle(colours.color(.accentText))
                    .padding(M.secondaryPadding.scaled(k))
            }
            .padding(.top, M.buttonsTop * k)
        }
        .frame(maxWidth: M.heroWidth * k, alignment: .leading)
    }

    private var cards: some View {
        HStack(alignment: .top, spacing: M.cardsGap * k) {
            ForEach(copy.cards, id: \.title) { card in
                VStack(alignment: .leading, spacing: M.cardGap * k) {
                    HStack {
                        Icon(card.icon, size: M.cardIcon * k)
                        Spacer(minLength: 0)
                        if let badge = card.badge {
                            Text(badge).pv(11, 600).contrastMark(colours, .onHighlight, on: .highlight)
                                .foregroundStyle(colours.color(.onHighlight))
                                .padding(.horizontal, M.badgePadding * k)
                                .frame(height: M.badgeHeight * k)
                                .background(Capsule().fill(colours.color(.highlight)))
                        }
                    }
                    Text(card.title).pv(17, 600, ls: -0.02).contrastMark(colours, .onSurface, on: .surface)
                    Text(card.body).pv(13, lh: 1.45).contrastMark(colours, .onSurface, on: .surface).opacity(M.cardBodyOpacity)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(colours.color(.onSurface))
                .padding(M.cardPadding * k)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: M.cardRadius * k, style: .continuous).fill(colours.color(.surface)))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: App (screen 62)

/// The app preview's values at its reference width (screen 62).
enum AppPreviewMetrics {
    static let sidebarWidth: CGFloat = 156
    static let sidebarPadding = EdgeInsets(top: 15.6, leading: 10.4, bottom: 15.6, trailing: 10.4)
    static let sidebarGap: CGFloat = 5.2
    static let workspaceGap: CGFloat = 7.8
    static let workspaceDot: CGFloat = 15.6
    static let workspacePadding = EdgeInsets(top: 0, leading: 7.8, bottom: 10.4, trailing: 7.8)
    static let navHeight: CGFloat = 33.8
    static let navPadding: CGFloat = 10.4
    static let navRadius: CGFloat = 9.1
    static let navGap: CGFloat = 10.4
    static let navGlyph: CGFloat = 10.4
    static let navGlyphRadius: CGFloat = 2.6
    static let navGlyphStroke: CGFloat = 1.5
    static let dimmed = 0.75
    /// The sidebar's edge and the list's lines: the text colour at 0x1a and 0x1f; status pills at 0x40.
    static let edgeOpacity = 0x1a / 255.0
    static let lineOpacity = 0x1f / 255.0
    static let pillOpacity = 0x40 / 255.0
    static let mainPadding: CGFloat = 18.2
    static let mainGap: CGFloat = 13
    static let buttonsGap: CGFloat = 7.8
    static let shareBorder: CGFloat = 1.5
    static let sharePadding = EdgeInsets(top: 5.2, leading: 13, bottom: 5.2, trailing: 13)
    static let newPadding = EdgeInsets(top: 6.5, leading: 14.3, bottom: 6.5, trailing: 14.3)
    static let statsGap: CGFloat = 10.4
    static let cardRadius: CGFloat = 13
    static let cardPadding: CGFloat = 13
    static let statGap: CGFloat = 5.2
    static let statLabelOpacity = 0.75
    static let rowHeight: CGFloat = 33.8
    static let rowGap: CGFloat = 10.4
    static let rowDot: CGFloat = 20.8
    static let dateOpacity = 0.7
    static let pillHeight: CGFloat = 20.8
    static let pillPadding: CGFloat = 9.1
    static let bottomGap: CGFloat = 10.4
    static let cardInner: CGFloat = 10.4
    static let avatar: CGFloat = 28.6
    static let avatarGap: CGFloat = 5.2
    static let barHeight: CGFloat = 7.8
    /// The storage bar's track: the card's text at 0x26.
    static let trackOpacity = 0x26 / 255.0
    /// Compact density (E17, not drawn): rows, nav items and block gaps at 0.8 of Comfortable.
    static let compact: CGFloat = 0.8
    static func density(compact: Bool) -> CGFloat { compact ? Self.compact : 1 }
}

/// The dashboard preview (screen 62).
struct AppPreview: View {
    typealias M = AppPreviewMetrics
    let colours: ApplyColours
    @Environment(\.previewScale) private var k
    /// Density (E17): Compact draws the nav items, the list rows and the gaps between the blocks at
    /// `AppPreviewMetrics.compact` of their drawn (Comfortable) height.
    var compact = false
    private let copy = ApplyCopy.app
    private var d: CGFloat { M.density(compact: compact) }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            main
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(colours.color(.text))
        .background(colours.color(.ground))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("App preview")
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: M.sidebarGap * k) {
            HStack(spacing: M.workspaceGap * k) {
                Circle().fill(colours.color(.text)).frame(width: M.workspaceDot * k, height: M.workspaceDot * k)
                Text(copy.workspace).pv(14.3, 600).contrastMark(colours, .text, on: .ground)
            }
            .padding(M.workspacePadding.scaled(k))
            ForEach(Array(copy.nav.enumerated()), id: \.offset) { i, item in
                let selected = i == 0
                HStack(spacing: M.navGap * k) {
                    RoundedRectangle(cornerRadius: M.navGlyphRadius * k, style: .continuous)
                        .strokeBorder(lineWidth: M.navGlyphStroke * k)
                        .frame(width: M.navGlyph * k, height: M.navGlyph * k)
                    Text(item).pv(13, selected ? 600 : 500)
                        .contrastMark(colours, selected ? .onAccent : .text, on: selected ? .accent : .ground)
                }
                .padding(.horizontal, M.navPadding * k)
                .frame(maxWidth: .infinity, minHeight: M.navHeight * k * d, maxHeight: M.navHeight * k * d, alignment: .leading)
                .foregroundStyle(selected ? colours.color(.onAccent) : colours.color(.text))
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: M.navRadius * k, style: .continuous).fill(colours.color(.accent))
                    }
                }
                .opacity(selected ? 1 : M.dimmed)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(M.sidebarPadding.scaled(k))
        .frame(width: M.sidebarWidth * k)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .trailing) {
            Rectangle().fill(colours.color(.text).opacity(M.edgeOpacity)).frame(width: k)
        }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: M.mainGap * k * d) {
            HStack {
                Text(copy.title).pv(22.1, 600, ls: -0.03).contrastMark(colours, .text, on: .ground)
                Spacer(minLength: 0)
                HStack(spacing: M.buttonsGap * k) {
                    Text(copy.share).pv(12.3, 500).contrastMark(colours, .text, on: .ground)
                        .padding(M.sharePadding.scaled(k))
                        .overlay(Capsule().strokeBorder(colours.color(.text), lineWidth: M.shareBorder * k))
                    Text(copy.newProject).pv(12.3, 600).contrastMark(colours, .onAccent, on: .accent)
                        .foregroundStyle(colours.color(.onAccent))
                        .padding(M.newPadding.scaled(k))
                        .background(Capsule().fill(colours.color(.accent)))
                }
            }
            HStack(spacing: M.statsGap * k) {
                ForEach(Array(copy.stats.enumerated()), id: \.offset) { i, stat in
                    let fill: ApplySlot = i == 1 ? .highlight : .surface
                    let ink: ApplySlot = i == 1 ? .onHighlight : .onSurface
                    VStack(alignment: .leading, spacing: M.statGap * k) {
                        Text(stat.label).pv(11.7).contrastMark(colours, ink, on: fill).opacity(M.statLabelOpacity)
                        Text(stat.value).pv(23.4, 600, ls: -0.03).contrastMark(colours, ink, on: fill)
                        Text(stat.note).pv(11.7, 500).contrastMark(colours, ink, on: fill)
                    }
                    .foregroundStyle(colours.color(ink))
                    .padding(M.cardPadding * k)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: M.cardRadius * k, style: .continuous).fill(colours.color(fill)))
                }
            }
            VStack(spacing: 0) {
                ForEach(Array(copy.rows.enumerated()), id: \.offset) { i, row in
                    let dot: [ApplySlot] = [.accent, .highlight, .surface]
                    HStack(spacing: M.rowGap * k) {
                        Circle().fill(colours.color(dot[i % 3])).frame(width: M.rowDot * k, height: M.rowDot * k)
                        Text(row.name).pv(13, 500).contrastMark(colours, .text, on: .ground).frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.date).pv(13).contrastMark(colours, .text, on: .ground).opacity(M.dateOpacity)
                        Text(row.status).pv(11.1).contrastMark(colours, .text, on: .ground)
                            .padding(.horizontal, M.pillPadding * k)
                            .frame(height: M.pillHeight * k)
                            .overlay(Capsule().strokeBorder(colours.color(.text).opacity(M.pillOpacity), lineWidth: k))
                    }
                    .frame(height: M.rowHeight * k * d)
                    .overlay(alignment: .top) {
                        Rectangle().fill(colours.color(.text).opacity(M.lineOpacity)).frame(height: k)
                    }
                }
            }
            HStack(alignment: .top, spacing: M.bottomGap * k) {
                VStack(alignment: .leading, spacing: M.cardInner * k) {
                    Text(copy.team).pv(13, 600).contrastMark(colours, .onSurface, on: .surface)
                    HStack(spacing: M.avatarGap * k) {
                        let fills: [(ApplySlot, ApplySlot)] = [(.accent, .onAccent), (.highlight, .onHighlight),
                                                               (.surface, .onSurface), (.ground, .text)]
                        ForEach(Array(copy.initials.enumerated()), id: \.offset) { i, initials in
                            Text(initials).pv(10.4, 600).contrastMark(colours, fills[i % 4].1, on: fills[i % 4].0)
                                .foregroundStyle(colours.color(fills[i % 4].1))
                                .frame(width: M.avatar * k, height: M.avatar * k)
                                .background(Circle().fill(colours.color(fills[i % 4].0)))
                        }
                    }
                }
                .modifier(AppCard(colours: colours))
                VStack(alignment: .leading, spacing: M.cardInner * k) {
                    HStack {
                        Text(copy.storage).pv(13, 700).contrastMark(colours, .onSurface, on: .surface)
                        Spacer(minLength: 0)
                        Text(copy.storageValue).pv(13).contrastMark(colours, .onSurface, on: .surface)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(colours.color(.onSurface).opacity(M.trackOpacity))
                            Capsule().fill(colours.color(.accent)).frame(width: geo.size.width * copy.storageFill)
                        }
                    }
                    .frame(height: M.barHeight * k)
                }
                .modifier(AppCard(colours: colours))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(M.mainPadding * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The Team and Storage cards: surface, its text, radius 13, padding 13.
private struct AppCard: ViewModifier {
    let colours: ApplyColours
    @Environment(\.previewScale) private var k

    func body(content: Content) -> some View {
        content
            .foregroundStyle(colours.color(.onSurface))
            .padding(AppPreviewMetrics.cardPadding * k)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: AppPreviewMetrics.cardRadius * k, style: .continuous)
                .fill(colours.color(.surface)))
    }
}
