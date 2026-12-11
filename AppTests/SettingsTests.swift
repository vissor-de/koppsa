import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import Testing
@testable import Koppsa

/// H15a: Settings (screens 30 General, 25 Colour, 31 Export, 32 Updates) and About (screen 70). Each setting is kept
/// in UserDefaults under its own key and changes what it names; About shows the bundle's version and the four links.
@MainActor @Suite(.serialized) struct SettingsTests {
    typealias F = OpenPaletteTests

    static func defaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: "koppsa-settings-tests-\(UUID().uuidString)"))
    }

    // MARK: a) Keys and defaults

    @Test func theDefaultsAreTheDrawnOnes() throws {
        let s = AppSettings(defaults: try Self.defaults())
        #expect(s.appearance == .system && s.atLaunch == .lastPalette)
        #expect(s.workingGamut == .displayP3 && s.defaultTarget == 4.5 && s.hexCase == .lowercase)
        #expect(s.showLCH && s.namesOnTones)
        #expect(s.exportColorFormat == .both && s.exportDarkSwitch == .both && s.exportRamps == .allSteps)
        #expect(s.exportFolder == "~/Sites")
        // Doc 06 4.11's two General settings the design does not draw.
        #expect(s.defaultToneCount == 5 && s.copyFormat == .hex)
    }

    @Test func everySettingWritesItsKeyAndSurvivesARelaunch() throws {
        let d = try Self.defaults()
        let s = AppSettings(defaults: d)
        s.appearance = .light
        s.atLaunch = .start
        s.workingGamut = .sRGB
        s.defaultTarget = 7.0
        s.hexCase = .uppercase
        s.showLCH = false
        s.namesOnTones = false
        s.exportColorFormat = .hex
        s.exportDarkSwitch = .attribute
        s.exportRamps = .onlyUsed
        s.exportFolder = "~/Projects/site"
        s.defaultToneCount = 3
        s.copyFormat = .lch
        typealias K = AppSettings.Key
        #expect(d.string(forKey: K.appearance) == "light" && d.string(forKey: K.atLaunch) == "start")
        #expect(d.string(forKey: K.workingGamut) == "sRGB" && d.double(forKey: K.defaultTarget) == 7.0)
        #expect(d.string(forKey: K.hexCase) == "uppercase")
        #expect(d.object(forKey: K.showLCH) as? Bool == false && d.object(forKey: K.namesOnTones) as? Bool == false)
        #expect(d.string(forKey: K.exportColorFormat) == "hex" && d.string(forKey: K.exportDarkSwitch) == "attribute")
        #expect(d.string(forKey: K.exportRamps) == "onlyUsed" && d.string(forKey: K.exportFolder) == "~/Projects/site")
        #expect(d.integer(forKey: K.defaultToneCount) == 3 && d.string(forKey: K.copyFormat) == "lch")

        let again = AppSettings(defaults: d)
        #expect(again.appearance == .light && again.atLaunch == .start && again.workingGamut == .sRGB)
        #expect(again.defaultTarget == 7.0 && again.hexCase == .uppercase && !again.showLCH && !again.namesOnTones)
        #expect(again.exportColorFormat == .hex && again.exportDarkSwitch == .attribute && again.exportRamps == .onlyUsed)
        #expect(again.exportFolder == "~/Projects/site" && again.defaultToneCount == 3 && again.copyFormat == .lch)

        // Values outside the drawn choices read as the default.
        d.set(12, forKey: K.defaultToneCount)
        d.set(5.5, forKey: K.defaultTarget)
        d.set("purple", forKey: K.appearance)
        let odd = AppSettings(defaults: d)
        #expect(odd.defaultToneCount == 5 && odd.defaultTarget == 4.5 && odd.appearance == .system)
    }

    // MARK: a) Effects

    @Test func theToneCountStartsTheImageDoor() throws {
        let d = try Self.defaults()
        let naming = try AppServices.bundledTopicData().naming
        #expect(ImageDoorModel(service: ExtractionService(), naming: naming, defaults: d).toneCount == 5)
        AppSettings(defaults: d).defaultToneCount = 7
        #expect(ImageDoorModel(service: ExtractionService(), naming: naming, defaults: d).toneCount == 7)
        AppSettings(defaults: d).defaultToneCount = 3
        #expect(ImageDoorModel(service: ExtractionService(), naming: naming, defaults: d).toneCount == 3)
    }

    @Test func commandCCopiesInTheChosenFormatAndOptionCommandCAsLCH() async throws {
        for format in AppSettings.CopyFormat.allCases {
            #expect(IterateKey.copyFormat(characters: "c", modifiers: .command, preferred: format) == format.toneCopy)
            #expect(IterateKey.copyFormat(characters: "c", modifiers: [.option, .command], preferred: format) == .lch)
        }
        #expect(AppSettings.CopyFormat.hex.toneCopy == .hex && AppSettings.CopyFormat.lch.toneCopy == .lch)
        #expect(AppSettings.CopyFormat.p3.toneCopy == .p3)

        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let settings = AppSettings(defaults: try Self.defaults())
        session.settings = settings
        let board = ToneSelectedTests.pasteboard()
        session.pasteboard = board
        let tone = session.shown.displayed.tones[2]
        session.select(tone.id)

        session.copyCommand()
        #expect(board.string(forType: .string) == tone.hex.lowercased())
        settings.hexCase = .uppercase
        session.copyCommand()
        #expect(board.string(forType: .string) == tone.hex.uppercased())
        settings.copyFormat = .lch
        session.copyCommand()
        #expect(board.string(forType: .string) == ToneCopy.lch(tone.color))
        settings.copyFormat = .p3
        session.copyCommand()
        #expect(board.string(forType: .string) == NumberFormat.displayP3(tone.color))
    }

    @Test func theGamutSwitchDrawsSwatchesInP3OnlyWhereTheDisplayCan() throws {
        #expect(AppSettings.drawsP3(gamut: .displayP3, screenSupportsP3: true))
        #expect(!AppSettings.drawsP3(gamut: .displayP3, screenSupportsP3: false))
        #expect(!AppSettings.drawsP3(gamut: .sRGB, screenSupportsP3: true))

        // A green outside sRGB: P3 keeps more of it; off, it is gamut-mapped into sRGB (doc 08 6.1).
        let green = OKLCH(L: 0.85, C: 0.3, h: 145)
        #expect(!green.isInGamut(.sRGB))
        let p3 = KTrackGradient.swatch(green, p3: true)
        let p3Expected = green.mapped(to: .displayP3).encoded(in: .displayP3)
        #expect(p3.space == .displayP3)
        #expect(abs(p3.r - p3Expected.r) < 1e-9 && abs(p3.g - p3Expected.g) < 1e-9 && abs(p3.b - p3Expected.b) < 1e-9)
        let srgb = KTrackGradient.swatch(green, p3: false)
        let srgbExpected = green.mapped(to: .sRGB).encoded(in: .sRGB)
        #expect(srgb.space == .sRGB)
        #expect(abs(srgb.r - srgbExpected.r) < 1e-9 && abs(srgb.g - srgbExpected.g) < 1e-9)

        // The setting reaches the shared switch the swatches read.
        let s = AppSettings(defaults: try Self.defaults())
        let before = SwatchSpace.shared.p3
        defer { SwatchSpace.shared.p3 = before }
        s.workingGamut = .displayP3
        s.applySwatchSpace(screenSupportsP3: true)
        #expect(SwatchSpace.shared.p3)
        s.workingGamut = .sRGB
        s.applySwatchSpace(screenSupportsP3: true)
        #expect(!SwatchSpace.shared.p3)
    }

    @Test func exportDefaultsSetUpAPaletteWithNoPreset() async throws {
        let (f, session) = try await ExportTests.open()
        defer { f.cleanUp() }
        let settings = AppSettings(defaults: try Self.defaults())
        session.settings = settings
        // As drawn: every format, both colour formats, both dark switches, all steps.
        var draft = session.exportState.draft
        #expect(draft.formats == ExportFormat.allCases && draft.colorFormat == .both)
        #expect(draft.css.darkSwitch == .both && draft.tailwind.darkSwitch == .both && !draft.css.onlyStepsInUse)

        settings.exportColorFormat = .hex
        settings.exportDarkSwitch = .attribute
        settings.exportRamps = .onlyUsed
        draft = session.exportState.draft
        #expect(session.exportState.presetID == nil)
        #expect(draft.colorFormat == .hex)
        #expect(draft.css.darkSwitch == .attribute && draft.tailwind.darkSwitch == .attribute)
        #expect(draft.markdown.css.darkSwitch == .attribute)
        #expect(draft.css.onlyStepsInUse && draft.markdown.css.onlyStepsInUse)

        // The folder chooser starts in the default folder until the palette has one of its own.
        settings.exportFolder = "~/Sites"
        #expect(session.exportChooserStart == AppSettings.expand("~/Sites"))
        #expect(AppSettings.expand("~/Sites").path.hasSuffix("/Sites") && !AppSettings.expand("~/Sites").path.contains("~"))

        // Once the palette has a preset, the preset wins.
        #expect(await session.saveExportPreset("Website tokens") == nil)
        settings.exportColorFormat = .both
        #expect(session.exportState.draft.colorFormat == .hex)
    }

    @Test func theDefaultTargetIsANewTextTokensTarget() throws {
        let s = AppSettings(defaults: try Self.defaults())
        #expect(SystemizeNewToken.Kind.text.target(text: s.defaultTarget) == 4.5)
        s.defaultTarget = 7.0
        #expect(SystemizeNewToken.Kind.text.target(text: s.defaultTarget) == 7.0)
        // Borders keep 3.0 and fills have none.
        #expect(SystemizeNewToken.Kind.border.target(text: 7.0) == 3.0 && SystemizeNewToken.Kind.fill.target(text: 7.0) == nil)
    }

    @Test func theNewTokenFormUsesTheDefaultTarget() async throws {
        let (f, session) = try await SystemizeTests.open()
        defer { f.cleanUp() }
        let settings = AppSettings(defaults: try Self.defaults())
        settings.defaultTarget = 7.0
        session.settings = settings
        var draft = try #require(session.newTokenDraft())
        draft.kind = .text
        draft.name = "text.calm"
        draft.light = StepRef(rampID: "neutral", step: 9)
        draft.dark = StepRef(rampID: "neutral", step: 1)
        #expect(session.addToken(draft) == nil)
        let token = try #require(try SystemizeTests.tokens(session).semantic.first { $0.name == "text.calm" })
        #expect(token.target == 7.0)
    }

    @Test func hexCaseLCHAndNamesChangeTheToneCards() async throws {
        let f = try await F.fixture()
        defer { f.cleanUp() }
        let session = await F.open(f)
        let palette = session.shown.displayed
        let s = AppSettings(defaults: try Self.defaults())
        var cards = IterateCard.cards(palette, naming: f.naming, display: s.cardDisplay)
        #expect(cards[0].hex == palette.tones[0].hex.lowercased() && cards[0].values.count == 3 && cards[0].showsName)
        s.hexCase = .uppercase
        s.showLCH = false
        s.namesOnTones = false
        cards = IterateCard.cards(palette, naming: f.naming, display: s.cardDisplay)
        #expect(cards[0].hex == palette.tones[0].hex.uppercased() && cards[0].values.isEmpty && !cards[0].showsName)
        // The name stays for VoiceOver and the contrast line.
        #expect(!cards[0].name.isEmpty)
    }

    @Test func appearanceAndLaunch() throws {
        #expect(AppSettings.Appearance.system.appearanceName == nil)
        #expect(AppSettings.Appearance.dark.appearanceName == .darkAqua)
        #expect(AppSettings.Appearance.light.appearanceName == .aqua)

        let id = UUID()
        let restored = Destination.palette(UUID())
        #expect(AppSettings.launchDestination(.start, restored: restored, mostRecent: id) == .start)
        #expect(AppSettings.launchDestination(.lastPalette, restored: restored, mostRecent: id) == restored)
        #expect(AppSettings.launchDestination(.lastPalette, restored: .start, mostRecent: id) == .palette(id))
        #expect(AppSettings.launchDestination(.lastPalette, restored: .start, mostRecent: nil) == .start)
        #expect(AppSettings.launchDestination(.lastPalette, restored: .library, mostRecent: id) == .library)
    }

    @Test func showAllTipsAgainBringsBackTheDismissedTips() throws {
        let d = try Self.defaults()
        BuiltInEngineNotice.dismiss(defaults: d)
        #expect(d.bool(forKey: BuiltInEngineNotice.dismissedKey))
        AppSettings(defaults: d).showAllTipsAgain()
        #expect(!d.bool(forKey: BuiltInEngineNotice.dismissedKey))
    }

    @Test func theTabsAreTheDrawnOnes() {
        #expect(SettingsTab.allCases.map(\.title) == ["General", "Colour", "Export", "Updates"])
        #expect(SettingsTab.allCases.map(\.icon) == [.settings, .droplet, .download, .refresh])
        #expect(SettingsCopy.libraryLine(version: "1.4", count: 412) == "1.4 · 412 palettes")
        #expect(SettingsCopy.versionLine(short: "1.0", build: "14") == "Koppsa 1.0 (14)")
        #expect(SettingsCopy.generalFooter(short: "1.0", build: "14") == "Koppsa 1.0 (14) · GPL-3.0-or-later")
        #expect(SettingsCopy.colourFooter(short: "1.0", build: "14")
                == "Koppsa 1.0 (14). Numbers always use a dot for decimals, whatever your Mac’s region.")
        #expect(SettingsCopy.abbreviate(URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/Koppsa"))
                == "~/Library/Application Support/Koppsa")
    }

    // MARK: b) About

    @Test func aboutShowsTheBundleVersionAndTheFourLinks() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = try #require(info["CFBundleShortVersionString"] as? String)
        let build = try #require(info["CFBundleVersion"] as? String)
        #expect(AboutCopy.version(bundle: .main) == "Version \(short) (\(build))")
        #expect(AboutCopy.links.map(\.title) == ["koppsa.com", "Source code", "Release notes", "Send feedback"])
        #expect(AboutCopy.links.map(\.url.absoluteString)
                == ["https://koppsa.com", "https://koppsa.com/source", "https://koppsa.com/releases", "https://koppsa.com/feedback"])
        #expect(AboutCopy.links.map(\.icon) == [.smartHome, .code, .history, .message])
        #expect(AboutCopy.tagline == "Colour and design tokens for the Mac. Free software under GPL-3.0-or-later.")
        #expect(AboutCopy.credits == ["Tabler Icons, MIT licence", "Geist and Geist Mono, SIL Open Font Licence"])
        #expect(AboutCopy.madeBy == "Made by Vissor · © 2026")
    }

    /// The Settings and About sources, read from the repository next to this test file.
    static func sources() throws -> [String: String] {
        let app = AppSource.root.appendingPathComponent("App/Settings")
        let files = try FileManager.default.contentsOfDirectory(at: app, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(files.count >= 3)
        return try Dictionary(uniqueKeysWithValues: files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) })
    }

    @Test func noTextInSettingsOrAboutNamesGitHub() throws {
        let shown = SettingsCopy.all + AboutCopy.all + AboutCopy.links.map(\.url.absoluteString)
        #expect(!shown.isEmpty)
        for text in shown { #expect(!text.lowercased().contains("github"), "\(text)") }
        for (name, source) in try Self.sources() { #expect(!source.lowercased().contains("github"), "\(name)") }
        // Nor the colour maths' name (doc 07 8.1); export code keeps its CSS function names.
        for text in shown { #expect(!text.lowercased().contains("oklab"), "\(text)") }
    }

    // MARK: c) Curator mode

    @Test func curatorModeIsNotVisibleInSettings() throws {
        for text in SettingsCopy.all { #expect(!text.lowercased().contains("curat"), "\(text)") }
        for (name, source) in try Self.sources() { #expect(!source.lowercased().contains("curat"), "\(name)") }
    }
}
