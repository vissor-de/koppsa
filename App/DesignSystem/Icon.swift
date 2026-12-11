import SwiftUI

/// The Tabler outline icons the design uses (@tabler/icons 3.55.0, MIT), as template SVGs in Assets.xcassets.
enum TablerIcon: String, CaseIterable, Sendable {
    case alertTriangle = "alert-triangle", arrowBackUp = "arrow-back-up", arrowBigUp = "arrow-big-up"
    /// K3b: the stops bar's Distribute evenly and Reverse, drawn by screens 74 to 83 (not in Tabler).
    case distributeHorizontal = "distribute-horizontal", arrowsReverse = "arrows-reverse"
    case arrowForwardUp = "arrow-forward-up", arrowRight = "arrow-right", arrowsShuffle = "arrows-shuffle"
    case arrowsSort = "arrows-sort", arrowsSplit2 = "arrows-split-2", books, check, chevronDown = "chevron-down"
    case circles, code, colorPicker = "color-picker", command, contrast, copy, deviceDesktop = "device-desktop", dice
    case dots, download, droplet, eye, folder
    case gitBranch = "git-branch", handStop = "hand-stop", heart, history, layout, layoutDashboard = "layout-dashboard"
    case layoutSidebar = "layout-sidebar", layoutSidebarRight = "layout-sidebar-right", lock
    case lockOpen = "lock-open", message, minus, option, palette, pencil, photo, plus, refresh, search, settings
    case smartHome = "smart-home", sparkles, stack2 = "stack-2", star, trash, typography, wallpaper, x

    /// The stroke the design draws it with most: 2 for the modifier key glyphs, 1.75 for the rest.
    var defaultStroke: CGFloat {
        switch self {
        case .arrowBigUp, .command, .option: KMetrics.Stroke.keyGlyph
        default: KMetrics.Stroke.icon
        }
    }

    /// Other strokes the design draws it with, each its own asset.
    var otherStrokes: [CGFloat] {
        switch self {
        case .check: [2, 2.5]
        case .folder: [1.5]
        case .plus: [2.2]
        default: []
        }
    }

    /// The asset for a stroke: "tabler-<name>" at the default stroke, "tabler-<name>-stroke-<stroke x 100>" otherwise.
    func assetName(stroke: CGFloat? = nil) -> String {
        let s = stroke ?? defaultStroke
        if abs(s - defaultStroke) < 0.001 { return "tabler-\(rawValue)" }
        return "tabler-\(rawValue)-stroke-\(Int((s * 100).rounded()))"
    }

    /// Every asset name, default and other strokes.
    var allAssetNames: [String] { [assetName()] + otherStrokes.map { assetName(stroke: $0) } }
}

/// A Tabler icon at the design's size. The SVGs carry the stroke in their 24-unit viewBox, so it scales with the
/// size exactly as the design's CSS does (a 17 px icon at 1.75 draws a 1.24 px line).
struct Icon: View {
    let icon: TablerIcon
    var size: CGFloat = 16
    var stroke: CGFloat? = nil

    init(_ icon: TablerIcon, size: CGFloat = 16, stroke: CGFloat? = nil) {
        self.icon = icon
        self.size = size
        self.stroke = stroke
    }

    var body: some View {
        Image(icon.assetName(stroke: stroke))
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A shortcut written with Tabler modifier glyphs (doc 07 2.4): glyphs at 1em with stroke 2, 1 px apart, then the
/// key in Geist Mono 11.
struct ShortcutGlyphs: View {
    let modifiers: [TablerIcon]
    let key: String
    var style: TextStyle = KType.monoKey
    /// Modifiers written as text before the glyphs: "⌃" (screen 37).
    var prefix: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            if !prefix.isEmpty { Text(prefix).textStyle(style) }
            ForEach(Array(modifiers.enumerated()), id: \.offset) { _, m in
                Icon(m, size: style.size)
                    // vertical-align: -0.14em: the glyph's bottom sits 0.14em below the text baseline.
                    .alignmentGuide(.firstTextBaseline) { d in d.height - style.size * 0.14 }
            }
            Text(key).textStyle(style)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((prefix.isEmpty ? "" : "Control ") + Self.spoken(modifiers, key))
    }

    static func spoken(_ modifiers: [TablerIcon], _ key: String) -> String {
        let names = modifiers.map { m -> String in
            switch m {
            case .command: "Command"
            case .option: "Option"
            case .arrowBigUp: "Shift"
            default: m.rawValue
            }
        }
        return (names + [key]).joined(separator: " ")
    }
}

/// A keycap: Geist Mono 11, text.hint, padding 2 x 6, radius 6, keycap stroke.
struct Keycap: View {
    let modifiers: [TablerIcon]
    let key: String
    var prefix: String = ""
    /// Drawn this many times its design size (the Harmony wheel's grown disk): type, padding and radius, at the
    /// final size; the stroke stays a hairline.
    var scale: CGFloat = 1
    /// The key's colour and side padding: text.hint and 6, or the Harmony wheel's text.secondary and 7 (D35).
    var colour: Color = KColor.textSecondary
    var paddingX: CGFloat = KMetrics.Keycap.paddingX

    var body: some View {
        ShortcutGlyphs(modifiers: modifiers, key: key, style: KType.monoKey.scaled(scale), prefix: prefix)
            .foregroundStyle(colour)
            .padding(.horizontal, KMetrics.Keycap.insets(scale: scale, paddingX: paddingX).x)
            .padding(.vertical, KMetrics.Keycap.insets(scale: scale).y)
            .overlay(RoundedRectangle(cornerRadius: KMetrics.Radius.keycap * scale)
                .strokeBorder(KColor.keycapStroke, lineWidth: KMetrics.Stroke.hairline))
    }
}

/// Audit 4, A23: a contrast figure that fails carries a mark as well as its colour (doc 06 says no state is colour
/// alone), and VoiceOver hears whether it passes.
struct FailMark: View {
    var body: some View {
        Icon(.alertTriangle, size: KMetrics.Contrast.failMark).foregroundStyle(KColor.statusWarn).accessibilityHidden(true)
    }
}

enum ContrastVerdict {
    /// "3.21, fails" or "7.04, passes".
    nonisolated static func spoken(_ figure: String, passes: Bool) -> String { "\(figure), \(passes ? "passes" : "fails")" }
}

/// Audit 4, A38: a key named as a VoiceOver hint says it is a shortcut ("Shortcut: I"), not a bare letter that sounds
/// like the pronoun.
enum KShortcutHint {
    nonisolated static func text(_ key: String) -> String { "Shortcut: \(key)" }
}
