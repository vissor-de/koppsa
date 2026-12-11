import Foundation

/// The Settings tabs as drawn (doc 07 6.9; screens 30, 25, 31, 32).
enum SettingsTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case general, colour, export, updates

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .colour: "Colour"
        case .export: "Export"
        case .updates: "Updates"
        }
    }

    var icon: TablerIcon {
        switch self {
        case .general: .settings
        case .colour: .droplet
        case .export: .download
        case .updates: .refresh
        }
    }
}

/// Every word the Settings window shows, as the screens write it.
enum SettingsCopy {
    struct Row: Hashable, Sendable {
        let title: String
        var note: String?
    }

    // General (screen 30)
    static let appearance = Row(title: "Appearance")
    static let atLaunch = Row(title: "At launch")
    static let topicEngine = Row(title: "Topic engine",
                                 note: "macOS 26 runs topics through Apple Intelligence on this Mac. Nothing leaves it.")
    static let onDeviceModel = "On-device model"
    /// Not drawn: the status while Apple Intelligence is not available (screen 55 names it the built-in engine).
    static let builtInEngine = "Built-in engine"
    static let palettesLive = Row(title: "Where palettes live")
    static let show = "Show"
    static let tips = Row(title: "Tips")
    static let showAllTips = "Show all tips again"
    /// Settings: tips reset feedback. In place of the button for 3 s after it is clicked.
    static let tipsShownAgain = "Tips will show again."

    // Colour (screen 25)
    static let workingGamut = Row(title: "Working gamut",
                                  note: "Ramps and shuffles can reach the wider P3 range. Exports keep an sRGB fallback.")
    /// The note ("APCA shows as advice only, never enforced.") goes with the APCA option, hidden in 1.0 (doc 07 9.3).
    static let contrastStandard = Row(title: "Contrast standard")
    static let wcag2 = "WCAG 2"
    static let defaultTarget = Row(title: "Default target")
    static let hexValues = Row(title: "Hex values")
    static let showLCH = Row(title: "Show LCH next to hex")
    static let namesOnTones = Row(title: "Names on tones", note: "Shows names like hushed teal under each tone.")

    // Export (screen 31)
    static let defaultFolder = Row(title: "Default folder", note: "Each palette remembers where it was exported last.")
    static let choose = "Choose"
    static let colourFormat = Row(title: "Colour format", note: "oklch inside @supports, hex as the fallback.")
    static let darkSwitch = Row(title: "Dark mode switch")
    static let ramps = Row(title: "Ramps")
    static let exportFooter = "Presets are saved as koppsa-export.json next to the files."

    // Updates (screen 32)
    static let library = Row(title: "Library", note: "New palettes arrive with app updates.")
    static let checkNow = "Check now"
    static let checkAutomatically = Row(title: "Check automatically", note: "Once a day, in the background.")
    static let updatesFooter = "Koppsa only checks for new versions. Nothing about you or your palettes is sent."

    static func versionLine(short: String, build: String) -> String { "Koppsa \(short) (\(build))" }
    static func generalFooter(short: String, build: String) -> String {
        versionLine(short: short, build: build) + " · GPL-3.0-or-later"
    }
    static func colourFooter(short: String, build: String) -> String {
        versionLine(short: short, build: build) + ". Numbers always use a dot for decimals, whatever your Mac’s region."
    }
    static func libraryLine(version: String, count: Int) -> String { "\(version) · \(count) palettes" }

    /// The palettes folder as shown: "~" for the app's home (inside the sandbox, its container's).
    static func abbreviate(_ url: URL) -> String {
        let home = URL(fileURLWithPath: NSHomeDirectory()).standardizedFileURL.path
        let path = url.standardizedFileURL.path
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    static let segments: [String] = AppSettings.Appearance.allCases.map(\.title) + AppSettings.Launch.allCases.map(\.title)
        + AppSettings.Gamut.allCases.map(\.title) + ["3.0", "4.5", "7.0"] + AppSettings.HexCase.allCases.map(\.title)
        + ["hex", "oklch", "both", "System", "Attribute", "Both"] + AppSettings.Ramps.allCases.map(\.title)

    /// Every fixed string, for the tests.
    static var all: [String] {
        let rows = [appearance, atLaunch, topicEngine, palettesLive, tips, workingGamut, contrastStandard,
                    defaultTarget, hexValues, showLCH, namesOnTones, defaultFolder, colourFormat,
                    darkSwitch, ramps, checkAutomatically, library]
        return SettingsTab.allCases.map(\.title) + rows.flatMap { [$0.title] + ($0.note.map { [$0] } ?? []) } + segments
            + [onDeviceModel, builtInEngine, show, showAllTips, tipsShownAgain, wcag2, choose, checkNow, exportFooter,
               updatesFooter, generalFooter(short: "1.0", build: "1"), colourFooter(short: "1.0", build: "1")]
    }
}

/// The About window (doc 07 6.10; screen 70).
enum AboutCopy {
    struct Link: Hashable, Sendable {
        let title: String
        let url: URL
        let icon: TablerIcon
    }

    static let name = "Koppsa"
    static let tagline = "Colour and design tokens for the Mac. Free software under GPL-3.0-or-later."
    static let links = [
        // Safe: a constant, well-formed URL literal.
        Link(title: "koppsa.com", url: URL(string: "https://koppsa.com")!, icon: .smartHome),
        Link(title: "Source code", url: URL(string: "https://koppsa.com/source")!, icon: .code),
        Link(title: "Release notes", url: URL(string: "https://koppsa.com/releases")!, icon: .history),
        Link(title: "Send feedback", url: URL(string: "https://koppsa.com/feedback")!, icon: .message),
    ]
    static let builtWith = "Built with"
    static let credits = ["Tabler Icons, MIT licence", "Geist and Geist Mono, SIL Open Font Licence"]
    /// Doc 07 6.10's third credit; screen 70 does not draw it.
    static let madeBy = "Made by Vissor · © 2026"

    /// The bundle's version and build.
    static func versions(bundle: Bundle) -> (short: String, build: String) {
        let info = bundle.infoDictionary ?? [:]
        return (info["CFBundleShortVersionString"] as? String ?? "", info["CFBundleVersion"] as? String ?? "")
    }

    /// "Version 1.0 (14)".
    static func version(bundle: Bundle) -> String {
        let v = versions(bundle: bundle)
        return "Version \(v.short) (\(v.build))"
    }

    static var all: [String] {
        [name, tagline, builtWith, madeBy, version(bundle: .main)] + credits + links.map(\.title)
    }
}
