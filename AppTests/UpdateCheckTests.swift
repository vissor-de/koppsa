import Foundation
import Testing
@testable import Koppsa

/// Phase I1: the update check (A6, A55, A106, A115 to A118, A120). Logic only: an injected fetcher stands in for the
/// network, and nothing is put on screen.
@MainActor @Suite(.serialized) struct UpdateCheckTests {
    /// Answers with the queued replies in turn (the last one repeats) and records every request.
    final class FakeFetcher: UpdateFetching, @unchecked Sendable {
        enum Reply { case data(Data), fail }
        var replies: [Reply]
        var requests: [URLRequest] = []

        init(_ replies: [Reply]) { self.replies = replies }

        func data(for request: URLRequest) async throws -> Data {
            requests.append(request)
            let reply = replies.count > 1 ? replies.removeFirst() : replies[0]
            switch reply {
            case .data(let d): return d
            case .fail: throw URLError(.notConnectedToInternet)
            }
        }
    }

    final class Clock: @unchecked Sendable {
        var date = Date(timeIntervalSince1970: 1_800_000_000)
    }

    static func json(version: String = "1.1.0", build: Int = 12, released: String = "2027-01-15",
                     notes: [String] = ["Harmony: Square and rectangle structures", "Small fixes"],
                     dmg: String = "https://koppsa.com/releases/Koppsa-1.1.0.dmg",
                     minimumMacOS: String = "14.0") -> FakeFetcher.Reply {
        let object: [String: Any] = ["version": version, "build": build, "released": released, "notes": notes,
                                     "dmg": dmg, "sha256": String(repeating: "ab", count: 32),
                                     "minimumMacOS": minimumMacOS]
        // Safe in tests: a dictionary of plain values always serialises.
        return .data(try! JSONSerialization.data(withJSONObject: object))
    }

    struct Rig {
        let checker: UpdateChecker
        let fetcher: FakeFetcher
        let clock: Clock
        let settings: AppSettings
        let opened: Box
    }

    final class Box { var urls: [URL] = [] }

    static func rig(_ replies: [FakeFetcher.Reply], version: String = "1.0", build: Int = 14, macOS: String = "14.5.0",
                    defaults: UserDefaults? = nil, clock: Clock = Clock()) -> Rig {
        let d = defaults ?? AppSettings.isolatedDefaults()
        let settings = AppSettings(defaults: d)
        let fetcher = FakeFetcher(replies)
        let box = Box()
        let checker = UpdateChecker(settings: settings, fetcher: fetcher, currentVersion: version, currentBuild: build,
                                    macOS: macOS, now: { clock.date }, openURL: { box.urls.append($0) })
        return Rig(checker: checker, fetcher: fetcher, clock: clock, settings: settings, opened: box)
    }

    // MARK: Version order

    @Test func versionsCompareBySemverThenBuild() {
        typealias V = UpdateVersion
        #expect(V.compare("1.1.0", "1.0") == .orderedDescending)
        #expect(V.compare("1.0.0", "1.0") == .orderedSame)
        #expect(V.compare("1.10", "1.9") == .orderedDescending)
        #expect(V.compare("2.0", "10.0") == .orderedAscending)
        // A pre-release or build suffix is ignored.
        #expect(V.compare("1.1.0-beta.2", "1.1.0") == .orderedSame)
        #expect(V.compare("1.1.0+exp.sha", "1.1") == .orderedSame)
        #expect(V.isNewer("1.1.0", build: 1, than: "1.0", build: 99))
        #expect(V.isNewer("1.0.0", build: 15, than: "1.0", build: 14))
        #expect(!V.isNewer("1.0", build: 14, than: "1.0", build: 14))
        #expect(!V.isNewer("1.0", build: 20, than: "1.1", build: 1))
        #expect(V.components("one.two").isEmpty && V.components("").isEmpty)
        #expect(UpdateChecker.short("1.1.0") == "1.1" && UpdateChecker.short("1.1.2") == "1.1.2"
                && UpdateChecker.short("2.0.0") == "2.0")
    }

    @Test func onlyANewerReleaseIsAvailable() async {
        let older = Self.rig([Self.json(version: "1.0", build: 14)])
        await older.checker.checkNow()
        #expect(older.checker.available == nil && older.checker.result == .upToDate && !older.checker.showsPill)

        let newerBuild = Self.rig([Self.json(version: "1.0.0", build: 15)])
        await newerBuild.checker.checkNow()
        #expect(newerBuild.checker.available?.build == 15 && newerBuild.checker.showsPill)

        let preRelease = Self.rig([Self.json(version: "1.1.0-beta.1", build: 3)])
        await preRelease.checker.checkNow()
        #expect(preRelease.checker.result == .available("1.1.0-beta.1"))
    }

    // MARK: minimumMacOS

    @Test func aReleaseForANewerMacOSIsIgnored() async {
        let tooNew = Self.rig([Self.json(minimumMacOS: "15.0")], macOS: "14.5.0")
        await tooNew.checker.checkNow()
        #expect(tooNew.checker.available == nil && tooNew.checker.result == .upToDate && !tooNew.checker.showsPill)

        let fits = Self.rig([Self.json(minimumMacOS: "14.5")], macOS: "14.5.0")
        await fits.checker.checkNow()
        #expect(fits.checker.available?.version == "1.1.0")
    }

    // MARK: 24 h throttle

    @Test func automaticChecksRunAtMostOnceADay() async {
        let r = Self.rig([Self.json()])
        await r.checker.checkIfDue()
        #expect(r.fetcher.requests.count == 1)
        await r.checker.checkIfDue()
        r.clock.date += 23 * 3600
        await r.checker.checkIfDue()
        #expect(r.fetcher.requests.count == 1)
        r.clock.date += 3600
        await r.checker.checkIfDue()
        #expect(r.fetcher.requests.count == 2)
        // Check now always asks.
        await r.checker.checkNow()
        #expect(r.fetcher.requests.count == 3)
        // The throttle outlives a relaunch.
        let again = Self.rig([Self.json()], defaults: r.settings.defaults, clock: r.clock)
        await again.checker.checkIfDue()
        #expect(again.fetcher.requests.isEmpty)
    }

    @Test func checkAutomaticallyOffNeverChecksByItself() async {
        let r = Self.rig([Self.json()])
        #expect(r.settings.checkAutomatically)
        r.settings.checkAutomatically = false
        #expect(AppSettings(defaults: r.settings.defaults).checkAutomatically == false)
        await r.checker.checkIfDue()
        r.clock.date += 3 * 24 * 3600
        await r.checker.checkIfDue()
        #expect(r.fetcher.requests.isEmpty)
        await r.checker.checkNow()
        #expect(r.fetcher.requests.count == 1)
    }

    // MARK: Silent failure

    @Test func aFailureKeepsTheLastKnownState() async {
        let wrongTypes = FakeFetcher.Reply.data(Data(#"{"version":"1.2.0","build":"twelve","released":"x","notes":[],"dmg":"https://koppsa.com/a.dmg","sha256":"","minimumMacOS":"14.0"}"#.utf8))
        let missing = FakeFetcher.Reply.data(Data(#"{"version":"1.2.0","build":20}"#.utf8))
        let badJSON = FakeFetcher.Reply.data(Data("<html>404</html>".utf8))
        let notHTTPS = Self.json(version: "1.3.0", dmg: "http://koppsa.com/a.dmg")
        let r = Self.rig([Self.json(), .fail, wrongTypes, missing, badJSON, notHTTPS])
        await r.checker.checkIfDue()
        let known = r.checker.available
        #expect(known?.version == "1.1.0" && r.checker.result == .available("1.1.0"))
        for _ in 0..<5 {
            r.clock.date += 24 * 3600
            await r.checker.checkIfDue()
            // Automatic: nothing the person sees changes.
            #expect(r.checker.available == known && r.checker.result == .available("1.1.0") && r.checker.showsPill)
        }
        #expect(r.fetcher.requests.count == 6)
        // Check now says it could not check, and still keeps the release.
        r.fetcher.replies = [.fail]
        let result = await r.checker.checkNow()
        #expect(result == .failed && r.checker.statusLine() == "Couldn’t check right now.")
        #expect(r.checker.available == known && r.checker.showsPill)
    }

    @Test func theKnownReleaseOutlivesARelaunch() async {
        let r = Self.rig([Self.json()])
        await r.checker.checkNow()
        let again = Self.rig([.fail], defaults: r.settings.defaults, clock: r.clock)
        #expect(again.checker.available?.version == "1.1.0" && again.checker.showsPill)
        #expect(again.checker.result == .available("1.1.0"))
        // Once the app itself is 1.1.0 the stored release no longer applies.
        let updated = Self.rig([.fail], version: "1.1.0", build: 12, defaults: r.settings.defaults, clock: r.clock)
        #expect(updated.checker.available == nil && !updated.checker.showsPill)
    }

    // MARK: Later

    @Test func laterHidesThePillUntilANewerRelease() async {
        let r = Self.rig([Self.json()])
        await r.checker.checkNow()
        #expect(r.checker.showsPill && r.checker.pillText == "1.1 ready")
        r.checker.putOffAvailable()
        #expect(!r.checker.showsPill)
        // The same release again: still hidden, also after a relaunch.
        await r.checker.checkNow()
        #expect(!r.checker.showsPill && r.checker.available != nil)
        let again = Self.rig([Self.json(version: "1.2.0", build: 20)], defaults: r.settings.defaults, clock: r.clock)
        #expect(!again.checker.showsPill)
        // A newer one brings it back.
        await again.checker.checkNow()
        #expect(again.checker.showsPill && again.checker.pillText == "1.2 ready")
    }

    // MARK: Pill and menu items only when newer

    @Test func thePillAndMenuItemsAppearOnlyWhenNewer() async {
        let session = PaletteSession()
        // No checker (a session made without the app): nothing to check or download.
        #expect(!CommandState(session: session).isEnabled(.checkForUpdates))
        #expect(!CommandState(session: session).isEnabled(.downloadUpdate) && session.updatePillText == nil)

        let r = Self.rig([Self.json(version: "1.0", build: 14)])
        session.updates = r.checker
        #expect(CommandState(session: session).isEnabled(.checkForUpdates))
        await r.checker.checkNow()
        #expect(!CommandState(session: session).isEnabled(.downloadUpdate) && session.updatePillText == nil)
        #expect(KoppsaMenus.updateItems(available: r.checker.showsPill) == [.checkForUpdates])

        r.fetcher.replies = [Self.json()]
        await r.checker.checkNow()
        #expect(CommandState(session: session).isEnabled(.downloadUpdate) && session.updatePillText == "1.1 ready")
        #expect(KoppsaMenus.updateItems(available: r.checker.showsPill) == [.checkForUpdates, .downloadUpdate])
        // The command palette offers it under its own name; the Koppsa menu as drawn on screen 71 is unchanged.
        #expect(CommandPaletteModel.actionOrder.contains(.downloadUpdate))
        #expect(CommandPaletteModel.title(of: .downloadUpdate) == "Download update")
        #expect(CommandPaletteModel.title(of: .checkForUpdates) == "Check for updates…")
        #expect(KoppsaMenus.koppsa.items.map(\.command).contains(.checkForUpdates))
        #expect(!KoppsaMenus.koppsa.items.map(\.command).contains(.downloadUpdate))

        // Later: the pill and Download update go.
        r.checker.putOffAvailable()
        #expect(!CommandState(session: session).isEnabled(.downloadUpdate) && session.updatePillText == nil)
    }

    @Test func theSheetBlocksMenuKeysAndEscClosesIt() async {
        let session = PaletteSession()
        let r = Self.rig([Self.json()])
        session.updates = r.checker
        await r.checker.checkNow()
        session.updateSheetOpen = true
        #expect(!CommandState(session: session).isEnabled(.search) && !CommandState(session: session).isEnabled(.topic))
        #expect(EscapeRouter.escape(session) && !session.updateSheetOpen)
        // Esc is not Later: the pill stays.
        #expect(r.checker.showsPill)
    }

    // MARK: Download

    @Test func downloadOpensTheDiskImageInTheBrowser() async {
        let r = Self.rig([Self.json()])
        r.checker.download()
        #expect(r.opened.urls.isEmpty)
        await r.checker.checkNow()
        r.checker.download()
        #expect(r.opened.urls == [URL(string: "https://koppsa.com/releases/Koppsa-1.1.0.dmg")])
    }

    // MARK: The request

    @Test func theRequestCarriesNothingButTheUserAgent() async throws {
        let r = Self.rig([Self.json()], version: "1.0")
        await r.checker.checkNow()
        let request = try #require(r.fetcher.requests.first)
        #expect(request.url == URL(string: "https://koppsa.com/releases/latest.json"))
        #expect(request.httpMethod == "GET" && request.httpBody == nil)
        #expect(request.allHTTPHeaderFields == ["User-Agent": "Koppsa/1.0"])
        #expect(!request.httpShouldHandleCookies)
        #expect(request.timeoutInterval == 10)
        #expect(request.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        // Nothing about the Mac, the person or their palettes is in the address.
        #expect(request.url?.query == nil)
    }

    // MARK: Text

    @Test func theTextsReadAsDrawn() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let r = Self.rig([Self.json(released: "2026-12-18")])
        #expect(r.checker.statusLine() == nil)
        await r.checker.checkNow()
        let status = try #require(r.checker.statusLine(calendar: calendar))
        #expect(status.hasPrefix("Koppsa 1.1.0 is available. Checked today at "))
        let release = try #require(r.checker.available)
        #expect(r.checker.sheetTitle(release) == "Koppsa 1.1 is ready")
        // The clock is in 2027: the year shows.
        #expect(r.checker.sheetSubline(release, calendar: calendar) == "You have 1.0 (14). Released 18 Dec 2026")
        #expect(UpdateChecker.Result.upToDate.text == "Koppsa is up to date")
        #expect(UpdateChecker.Result.failed.text == "Couldn’t check right now")
        let note = UpdateRelease.split(note: "Library 1.5: 64 new palettes")
        #expect(note.title == "Library 1.5" && note.detail == "64 new palettes")
        #expect(UpdateRelease.split(note: "Small fixes").title == nil)
        #expect(UpdateChecker.when(r.clock.date - 86400, now: r.clock.date, calendar: calendar).hasPrefix("yesterday at "))
    }

    @Test func settingsHasCheckNowAndCheckAutomaticallyButNoChannel() {
        let all = SettingsCopy.all
        #expect(all.contains("Check now") && all.contains("Check automatically"))
        #expect(all.contains("Once a day, in the background."))
        #expect(!all.contains("Channel"))
    }

    @Test func noAppSourceNamesGitHub() throws {
        let root = AppSource.root.appendingPathComponent("App")
        let files = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.localizedCaseInsensitiveContains("github"), "\(url.lastPathComponent)")
            checked += 1
        }
        #expect(checked > 50)
    }
}
