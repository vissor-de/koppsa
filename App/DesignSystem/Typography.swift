import AppKit
import SwiftUI

/// Geist for all text, Geist Mono for every value (doc 07 2.4). Weights bundled: Geist 400, 500, 600, 700; Geist
/// Mono 400, 500, 600.
enum KFont {
    enum Family: String, Sendable, CaseIterable {
        case geist = "Geist"
        case geistMono = "Geist Mono"
    }

    /// The PostScript name of a bundled face.
    static func postScriptName(_ family: Family, _ weight: Int) -> String {
        let prefix = family == .geist ? "Geist" : "GeistMono"
        let suffix = switch weight {
        case ..<450: "Regular"
        case ..<550: "Medium"
        case ..<650: "SemiBold"
        default: "Bold"
        }
        return "\(prefix)-\(suffix)"
    }

    static let bundled: [String] = ["Geist-Regular", "Geist-Medium", "Geist-SemiBold", "Geist-Bold",
                                    "GeistMono-Regular", "GeistMono-Medium", "GeistMono-SemiBold"]
}

/// A text style from the design: family, size, weight, line height (nil: the font's own, CSS "normal") and letter
/// spacing in em.
struct TextStyle: Hashable, Sendable, Identifiable {
    let name: String
    let family: KFont.Family
    let size: CGFloat
    let weight: Int
    let lineHeight: CGFloat?
    let letterSpacingEm: CGFloat

    var id: String { name }

    var postScriptName: String { KFont.postScriptName(family, weight) }

    /// The same style at `k` times the size (a control drawn larger than the design, such as the Mood dials).
    func scaled(_ k: CGFloat) -> TextStyle {
        k == 1 ? self : TextStyle(name: name, family: family, size: size * k, weight: weight, lineHeight: lineHeight,
                                  letterSpacingEm: letterSpacingEm)
    }

    /// The height of one line of this style (the font's own line height).
    var lineHeightPoints: CGFloat {
        guard let ns = NSFont(name: postScriptName, size: size) else { return size * 1.2 }
        return max(NSLayoutManager().defaultLineHeight(for: ns), (lineHeight ?? 0) * size)
    }
    var font: Font { .custom(postScriptName, fixedSize: size) }
    var nsFont: NSFont { NSFont(name: postScriptName, size: size) ?? .monospacedSystemFont(ofSize: size, weight: .regular) }

    /// How wide one line of `text` is in this style (its glyphs' advances and the tracking).
    func width(_ text: String) -> CGFloat {
        let attributed = NSAttributedString(string: text, attributes: [.font: nsFont, .kern: tracking])
        return ceil(attributed.size().width)
    }
    var tracking: CGFloat { letterSpacingEm * size }

    /// Extra space between lines so lines sit `lineHeight` apart. SwiftUI cannot tighten below the font's natural
    /// line height on macOS 14, so a smaller value (36 px at 1.1) keeps the natural height.
    var lineSpacing: CGFloat {
        guard let lineHeight, let ns = NSFont(name: postScriptName, size: size) else { return 0 }
        let natural = NSLayoutManager().defaultLineHeight(for: ns)
        return max(0, lineHeight * size - natural)
    }
}

/// Every text style the design uses (Controls and the app screens). Doc 07 names only the families.
enum KType {
    private static func sans(_ name: String, _ size: CGFloat, _ weight: Int, lh: CGFloat? = nil, ls: CGFloat = 0) -> TextStyle {
        TextStyle(name: name, family: .geist, size: size, weight: weight, lineHeight: lh, letterSpacingEm: ls)
    }

    private static func mono(_ name: String, _ size: CGFloat, _ weight: Int = 400, lh: CGFloat? = nil,
                             ls: CGFloat = 0) -> TextStyle {
        TextStyle(name: name, family: .geistMono, size: size, weight: weight, lineHeight: lh, letterSpacingEm: ls)
    }

    /// Start greeting, 36/600, line height 1.1, -0.02em.
    static let display = sans("display", 36, 600, lh: 1.1, ls: -0.02)
    /// Page titles (Your library, Export), 28/600, -0.01em.
    static let title1 = sans("title1", 28, 600, ls: -0.01)
    /// Palette title on Iterate, 26/600, -0.01em.
    static let title2 = sans("title2", 26, 600, ls: -0.01)
    static let title3 = sans("title3", 24, 600)
    static let title4 = sans("title4", 22, 600)
    /// Inspector headings, 20/600.
    static let heading = sans("heading", 20, 600)
    /// Screen 60's dialog title, 19/600.
    static let dialogTitle = sans("dialogTitle", 19, 600)
    static let subheading = sans("subheading", 18, 600)
    /// The Start topic field, 17/400.
    static let input = sans("input", 17, 400)
    /// Tone names, card titles, 16/600.
    static let cardTitle = sans("cardTitle", 16, 600)
    /// Section titles, 15/600.
    static let sectionTitle = sans("sectionTitle", 15, 600)
    static let bodyLargeStrong = sans("bodyLargeStrong", 15, 500)
    static let bodyLarge = sans("bodyLarge", 15, 400)
    /// Primary and glow button labels, 14/600.
    static let buttonPrimary = sans("buttonPrimary", 14, 600)
    /// Ghost button labels, 14/500.
    static let buttonSecondary = sans("buttonSecondary", 14, 500)
    static let body = sans("body", 14, 400)
    /// Selected segment, 13/600.
    static let segmentSelected = sans("segmentSelected", 13, 600)
    /// Segments, menu items, 13/500.
    static let segment = sans("segment", 13, 500)
    static let callout = sans("callout", 13, 400)
    static let caption = sans("caption", 12, 400)
    static let captionStrong = sans("captionStrong", 12, 600)
    static let captionMedium = sans("captionMedium", 12, 500)
    static let captionRelaxed = sans("captionRelaxed", 12, 400, lh: 1.4)
    static let footnote = sans("footnote", 11, 400)
    static let micro = sans("micro", 10, 400)
    /// Shortcut keys and small values, Geist Mono 11.
    static let monoKey = mono("monoKey", 11)
    static let mono10 = mono("mono10", 10)
    static let mono12 = mono("mono12", 12)
    static let mono13 = mono("mono13", 13)
    static let mono15 = mono("mono15", 15)
    /// Dial values: Geist Mono 11.4 (88 px dials), 13.5 (104 px), 14.6 (112 px).
    static let dialValueSmall = mono("dialValueSmall", 11.4)
    static let dialValue = mono("dialValue", 13.5)
    static let dialValueLarge = mono("dialValueLarge", 14.6)
    /// The harmony wheel's base hue, Geist Mono 26.
    static let wheelValue = mono("wheelValue", 26)
    /// Captions under the Wheels board dials, 12/400, line height 1.45.
    static let captionLoose = sans("captionLoose", 12, 400, lh: 1.45)
    /// The Topic door (screens 04 to 06): proposal numbers in Geist Mono 14, the explain card 13/400 at 1.55, the
    /// nothing-understood line 14/400 at 1.5.
    static let mono14 = mono("mono14", 14)
    static let calloutLoose = sans("calloutLoose", 13, 400, lh: 1.55)
    static let bodyRelaxed = sans("bodyRelaxed", 14, 400, lh: 1.5)

    /// The Image door (screens 10, 34): the tone count in Geist Mono 16, the explain card 13/400 at 1.5.
    static let mono16 = mono("mono16", 16)
    static let calloutRelaxed = sans("calloutRelaxed", 13, 400, lh: 1.5)

    /// The Seed field's hex in Geist Mono 17 (screen 11); the Harmony door's base hue in Geist Mono 30 (12).
    static let mono17 = mono("mono17", 17)
    static let wheelValueLarge = mono("wheelValueLarge", 30)
    /// The Harmony door's base hue (screen 12b): Geist Mono 40/500, -0.02 em.
    static let wheelValueDoor = mono("wheelValueDoor", 40, 500, ls: -0.02)
    /// Screen 14's "in use" ground sample: 20 / 600, -0.02 em.
    static let inUseGround = sans("inUseGround", 20, 600, ls: -0.02)
    /// What's missing reasons (screen 15): 12 / 400 at 1.5.
    static let captionReason = sans("captionReason", 12, 400, lh: 1.5)
    /// Screen 57's compact tone cards (H10): the name 13 / 600, the lightness 10.5 mono.
    static let cardTitleSmall = sans("cardTitleSmall", 13, 600)
    static let mono10half = mono("mono10half", 10.5)
    /// Apply's "Aa" contrast chip (screens 17, 62): 11 px 700.
    static let chip = sans("chip", 11, 700)
    /// The Systemize inspector's token or ramp name (screens 19 and 66): mono 18/500.
    static let mono18Medium = mono("mono18Medium", 18, 500)
    /// Screen 38's token names.
    static let mono12half = mono("mono12half", 12.5)
    /// Screen 20's failure count.
    static let mono14Strong = mono("mono14Strong", 14, 600)
    /// Export's code preview: 12 on 19 (screen 21), and its headings in colors.md at 600 (screen 65).
    static let code = mono("code", 12, lh: 19.0 / 12.0)
    static let codeStrong = mono("codeStrong", 12, 600, lh: 19.0 / 12.0)
    /// Screen 35's explanation: 14, line height 1.55.
    static let bodyLoose = sans("bodyLoose", 14, 400, lh: 1.55)
    /// The command palette's field (screen 24): 16.
    static let paletteInput = sans("paletteInput", 16, 400)
    /// The command palette's matched letters (screen 24): 14 at 600.
    static let bodyStrong = sans("bodyStrong", 14, 600)
    /// The update sheet's release notes (screen 33): 13 / 400 at 1.45.
    static let calloutNote = sans("calloutNote", 13, 400, lh: 1.45)
    /// The wallpaper form strip's labels (screen 73): 11 px 500, the current one 600.
    static let formLabel = sans("formLabel", 11, 500)
    static let formLabelSelected = sans("formLabelSelected", 11, 600)

    static let all: [TextStyle] = [formLabel, formLabelSelected, paletteInput, bodyStrong, calloutNote, dialogTitle, bodyLoose, mono18Medium, mono12half, mono14Strong, code, codeStrong, chip, cardTitleSmall, mono10half, inUseGround, display, title1, title2, title3, title4, heading, subheading, input, cardTitle,
                                   sectionTitle, bodyLargeStrong, bodyLarge, buttonPrimary, buttonSecondary, body,
                                   segmentSelected, segment, callout, caption, captionStrong, captionMedium,
                                   captionRelaxed, footnote, micro, monoKey, mono10, mono12, mono13, mono15, dialValueSmall,
                                   dialValue, dialValueLarge, wheelValue, captionLoose, mono14, calloutLoose,
                                   bodyRelaxed, mono16, calloutRelaxed, mono17, wheelValueLarge, wheelValueDoor, captionReason]
}

struct TextStyleModifier: ViewModifier {
    let style: TextStyle

    func body(content: Content) -> some View {
        content
            .font(style.font)
            .tracking(style.tracking)
            .lineSpacing(style.lineSpacing)
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View { modifier(TextStyleModifier(style: style)) }
}
