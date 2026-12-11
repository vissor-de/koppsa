import AppKit
import Foundation
import KoppsaColor
import KoppsaStore
import KoppsaTokens
import Observation

/// The settings (doc 06 4.11, doc 07 6.9; screens 30, 25, 31 and 32), each kept in UserDefaults under its own key.
/// Defaults are the values the screens draw selected, except Appearance, which follows the Mac (H15b). A stored value outside the drawn choices reads as the default.
@Observable @MainActor final class AppSettings {
    enum Key {
        static let appearance = "settingsAppearance"
        static let atLaunch = "settingsAtLaunch"
        static let workingGamut = "settingsWorkingGamut"
        static let defaultTarget = "settingsDefaultTarget"
        static let hexCase = "settingsHexCase"
        static let showLCH = "settingsShowLCH"
        static let namesOnTones = "settingsNamesOnTones"
        static let exportColorFormat = "settingsExportColorFormat"
        static let exportDarkSwitch = "settingsExportDarkSwitch"
        static let exportRamps = "settingsExportRamps"
        static let exportFolder = "settingsExportFolder"
        /// Doc 06 4.11; no screen draws a control for it.
        static let defaultToneCount = "settingsDefaultToneCount"
        /// Doc 06 4.11; no screen draws a control for it.
        static let copyFormat = "settingsCopyFormat"
        /// Updates (screen 32): Check automatically, on by default (build plan I1).
        static let checkAutomatically = "settingsCheckAutomatically"
    }

    /// General: Appearance (System, Dark, Light).
    enum Appearance: String, CaseIterable, Sendable {
        case system, dark, light

        var title: String {
            switch self {
            case .system: "System"
            case .dark: "Dark"
            case .light: "Light"
            }
        }

        /// What the app's windows are drawn in; nil follows the Mac.
        var appearanceName: NSAppearance.Name? {
            switch self {
            case .system: nil
            case .dark: .darkAqua
            case .light: .aqua
            }
        }
    }

    /// General: At launch (Start, Last palette).
    enum Launch: String, CaseIterable, Sendable {
        case start, lastPalette

        var title: String { self == .start ? "Start" : "Last palette" }
    }

    /// Colour: Working gamut (sRGB, Display P3). Display P3 draws swatches in P3 on displays that show it.
    enum Gamut: String, CaseIterable, Sendable {
        case sRGB, displayP3

        var title: String { self == .sRGB ? "sRGB" : "Display P3" }
    }

    /// Colour: Hex values (lowercase, UPPERCASE).
    enum HexCase: String, CaseIterable, Sendable {
        case lowercase, uppercase

        var title: String { self == .lowercase ? "lowercase" : "UPPERCASE" }
    }

    /// What ⌘C copies in Iterate (doc 06 4.11: hex, LCH, P3). ⌥⌘C stays "Copy as LCH".
    enum CopyFormat: String, CaseIterable, Sendable {
        case hex, lch, p3

        var toneCopy: ToneCopy.Format {
            switch self {
            case .hex: .hex
            case .lch: .lch
            case .p3: .p3
            }
        }
    }

    /// Export: Ramps (All steps, Only used).
    enum Ramps: String, CaseIterable, Sendable {
        case allSteps, onlyUsed

        var title: String { self == .allSteps ? "All steps" : "Only used" }
    }

    /// Colour: Default target, as drawn.
    static let targets: [Double] = [3.0, 4.5, 7.0]
    static let toneCounts = ImageDoorModel.toneRange

    let defaults: UserDefaults

    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: Key.appearance) } }
    var atLaunch: Launch { didSet { defaults.set(atLaunch.rawValue, forKey: Key.atLaunch) } }
    var workingGamut: Gamut { didSet { defaults.set(workingGamut.rawValue, forKey: Key.workingGamut) } }
    var defaultTarget: Double {
        didSet {
            if !Self.targets.contains(defaultTarget) { defaultTarget = oldValue; return }
            defaults.set(defaultTarget, forKey: Key.defaultTarget)
        }
    }
    var hexCase: HexCase { didSet { defaults.set(hexCase.rawValue, forKey: Key.hexCase) } }
    var showLCH: Bool { didSet { defaults.set(showLCH, forKey: Key.showLCH) } }
    var namesOnTones: Bool { didSet { defaults.set(namesOnTones, forKey: Key.namesOnTones) } }
    var exportColorFormat: ColorFormat { didSet { defaults.set(exportColorFormat.rawValue, forKey: Key.exportColorFormat) } }
    var exportDarkSwitch: DarkSwitch { didSet { defaults.set(exportDarkSwitch.rawValue, forKey: Key.exportDarkSwitch) } }
    var exportRamps: Ramps { didSet { defaults.set(exportRamps.rawValue, forKey: Key.exportRamps) } }
    /// Where the folder chooser starts for a palette that has never been exported ("~/Sites" as drawn).
    var exportFolder: String { didSet { defaults.set(exportFolder, forKey: Key.exportFolder) } }
    var defaultToneCount: Int {
        didSet {
            if !Self.toneCounts.contains(defaultToneCount) { defaultToneCount = oldValue; return }
            defaults.set(defaultToneCount, forKey: Key.defaultToneCount)
        }
    }
    var copyFormat: CopyFormat { didSet { defaults.set(copyFormat.rawValue, forKey: Key.copyFormat) } }
    /// Updates: at most once a day, at launch or when the app becomes active.
    var checkAutomatically: Bool { didSet { defaults.set(checkAutomatically, forKey: Key.checkAutomatically) } }

    /// A private, empty suite: settings nobody has shared yet read as the defaults and write nowhere that matters.
    nonisolated static func isolatedDefaults() -> UserDefaults {
        UserDefaults(suiteName: "koppsa-unshared-settings-\(UUID().uuidString)") ?? .standard
    }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        tipsDismissed = Self.anyTipDismissed(defaults)
        func read<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            guard let raw = defaults.string(forKey: key) else { return fallback }
            return T(rawValue: raw) ?? fallback
        }
        func bool(_ key: String) -> Bool { defaults.object(forKey: key) as? Bool ?? true }
        appearance = read(Key.appearance, .system)
        atLaunch = read(Key.atLaunch, .lastPalette)
        workingGamut = read(Key.workingGamut, .displayP3)
        let target = defaults.double(forKey: Key.defaultTarget)
        defaultTarget = Self.targets.contains(target) ? target : 4.5
        hexCase = read(Key.hexCase, .lowercase)
        showLCH = bool(Key.showLCH)
        namesOnTones = bool(Key.namesOnTones)
        exportColorFormat = read(Key.exportColorFormat, .both)
        exportDarkSwitch = read(Key.exportDarkSwitch, .both)
        exportRamps = read(Key.exportRamps, .allSteps)
        exportFolder = defaults.string(forKey: Key.exportFolder) ?? "~/Sites"
        defaultToneCount = Self.toneCount(defaults)
        copyFormat = read(Key.copyFormat, .hex)
        checkAutomatically = bool(Key.checkAutomatically)
        observeTips()
    }

    /// The tone count a door starts with (the Image door's screen 09).
    static func toneCount(_ defaults: UserDefaults) -> Int {
        let n = defaults.integer(forKey: Key.defaultToneCount)
        return toneCounts.contains(n) ? n : ImageDoorModel.defaultToneCount
    }

    // MARK: Colour

    /// A hex value in the chosen case.
    func hex(_ value: String) -> String { hexCase == .uppercase ? value.uppercased() : value.lowercased() }

    var cardDisplay: IterateCard.Display {
        IterateCard.Display(uppercaseHex: hexCase == .uppercase, showLCH: showLCH, showNames: namesOnTones)
    }

    /// Swatches draw in Display P3 only when the setting asks for it and the display shows it (doc 08 6.1).
    nonisolated static func drawsP3(gamut: Gamut, screenSupportsP3: Bool) -> Bool {
        gamut == .displayP3 && screenSupportsP3
    }

    /// The main screen shows P3 colours.
    static var screenSupportsP3: Bool { NSScreen.main?.canRepresent(.p3) ?? false }

    func applySwatchSpace(screenSupportsP3: Bool = AppSettings.screenSupportsP3) {
        let p3 = Self.drawsP3(gamut: workingGamut, screenSupportsP3: screenSupportsP3)
        if SwatchSpace.shared.p3 != p3 { SwatchSpace.shared.p3 = p3 }
    }

    /// Appearance and the swatch space, for every window.
    func apply() {
        NSApp?.appearance = appearance.appearanceName.flatMap(NSAppearance.init(named:))
        applySwatchSpace()
    }

    /// The app's settings once a window has started following them.
    private(set) static weak var live: AppSettings?

    /// Applies the settings now and again whenever appearance or the gamut changes (the first window calls it).
    func follow() {
        guard Self.live !== self else { return }
        Self.live = self
        apply()
        track()
    }

    private func track() {
        withObservationTracking {
            _ = appearance
            _ = workingGamut
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.apply()
                self?.track()
            }
        }
    }

    // MARK: Export

    /// A palette's setup before it has a preset of its own: every format (screen 21) with the Export defaults.
    func exportDraft(id: UUID) -> ExportPreset {
        let onlyUsed = exportRamps == .onlyUsed
        var css = CSSOptions()
        css.darkSwitch = exportDarkSwitch
        css.onlyStepsInUse = onlyUsed
        var tailwind = TailwindOptions()
        tailwind.darkSwitch = exportDarkSwitch
        var markdown = MarkdownOptions()
        markdown.css = css
        var preset = ExportPreset(id: id, name: "", formats: ExportFormat.allCases, css: css, tailwind: tailwind,
                                  markdown: markdown)
        preset.colorFormat = exportColorFormat
        return preset
    }

    var exportFolderURL: URL { Self.expand(exportFolder) }

    /// "~/Sites" in the user's own home folder (not the app's container).
    nonisolated static func expand(_ path: String) -> URL {
        guard path.hasPrefix("~") else { return URL(fileURLWithPath: path, isDirectory: true) }
        let rest = path.dropFirst().drop { $0 == "/" }
        let home = realHome
        return rest.isEmpty ? home : home.appendingPathComponent(String(rest), isDirectory: true)
    }

    /// The user's home folder, also from inside the sandbox.
    nonisolated static var realHome: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    // MARK: General

    /// Where a window opens at launch: Start, or the palette it showed (else the newest one).
    nonisolated static func launchDestination(_ launch: Launch, restored: Destination, mostRecent: UUID?) -> Destination {
        switch launch {
        case .start: return .start
        case .lastPalette:
            if restored != .start { return restored }
            return mostRecent.map { .palette($0) } ?? .start
        }
    }

    /// Every one-time tip's dismissed flag: today only the built-in engine notice (Topic, screen 55).
    static let tipKeys = [BuiltInEngineNotice.dismissedKey]

    static func anyTipDismissed(_ defaults: UserDefaults) -> Bool { tipKeys.contains { defaults.bool(forKey: $0) } }

    /// Settings: tips reset feedback. A tip has been dismissed, so Show all tips again has something to do.
    private(set) var tipsDismissed = false
    @ObservationIgnored private var tipObserver: (any NSObjectProtocol)?

    /// Follows tips dismissed while Settings is open.
    private func observeTips() {
        tipObserver = NotificationCenter.default.addObserver(forName: Self.tipDismissed, object: defaults,
                                                             queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshTips() }
        }
    }

    func refreshTips() { tipsDismissed = Self.anyTipDismissed(defaults) }

    /// Tips: every dismissed tip shows again (today the built-in engine notice, screen 55).
    func showAllTipsAgain() {
        for key in Self.tipKeys { defaults.removeObject(forKey: key) }
        tipsDismissed = false
        // Audit 2, I13: and in every open window now, not at the next launch.
        NotificationCenter.default.post(name: Self.tipsShownAgain, object: defaults)
    }

    /// Posted with the defaults in which a tip was dismissed.
    nonisolated static let tipDismissed = Notification.Name("KoppsaTipDismissed")

    /// Posted with the defaults whose tips came back.
    static let tipsShownAgain = Notification.Name("KoppsaTipsShownAgain")
}

/// Whether swatches draw in Display P3; views read it while drawing, so a change redraws them.
@Observable final class SwatchSpace: @unchecked Sendable {
    static let shared = SwatchSpace()
    var p3 = false
}
