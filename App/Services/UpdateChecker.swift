import AppKit
import Foundation
import Observation
import os

/// One release as https://koppsa.com/releases/latest.json describes it (doc 08, "Update check"):
/// {"version":"1.1.0","build":12,"released":"2027-01-15","notes":["…"],"dmg":"https://…/Koppsa-1.1.0.dmg",
/// "sha256":"<hex>","minimumMacOS":"14.0"}. A field missing or of the wrong type fails the whole file.
struct UpdateRelease: Codable, Equatable, Sendable {
    let version: String
    let build: Int
    let released: String
    let notes: [String]
    let dmg: URL
    let sha256: String
    let minimumMacOS: String

    /// The release date, from "yyyy-MM-dd"; nil when it does not parse.
    var releasedDate: Date? { UpdateVersion.dayFormatter.date(from: released) }

    /// A file that can be used: a version with a number, a positive build and an https disk image.
    var isUsable: Bool {
        !UpdateVersion.components(version).isEmpty && build > 0 && dmg.scheme?.lowercased() == "https"
            && dmg.host?.isEmpty == false && !UpdateVersion.components(minimumMacOS).isEmpty
    }

    /// A note as the sheet draws it (screen 33): "Harmony: Square and rectangle…" is a titled row; a line with no
    /// ": " is its detail alone.
    static func split(note: String) -> (title: String?, detail: String) {
        guard let r = note.range(of: ": "), !note[..<r.lowerBound].isEmpty else { return (nil, note) }
        return (String(note[..<r.lowerBound]), String(note[r.upperBound...]))
    }
}

/// Semantic version order: numbers compared one by one (missing ones are 0); a pre-release or build suffix after
/// "-" or "+" is ignored, so 1.1.0-beta.2 is 1.1.0. Equal versions are ordered by build.
enum UpdateVersion {
    static func components(_ version: String) -> [Int] {
        let core = version.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0 == "-" || $0 == "+" })
            .first.map(String.init) ?? ""
        var out: [Int] = []
        for part in core.split(separator: ".", omittingEmptySubsequences: false) {
            guard let n = Int(part), n >= 0 else { return [] }
            out.append(n)
        }
        return out
    }

    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        let x = components(a), y = components(b)
        for i in 0..<max(x.count, y.count) {
            let l = i < x.count ? x[i] : 0, r = i < y.count ? y[i] : 0
            if l != r { return l < r ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }

    /// Whether version and build are newer than the other pair: by version, then by build.
    static func isNewer(_ version: String, build: Int, than other: String, build otherBuild: Int) -> Bool {
        switch compare(version, other) {
        case .orderedDescending: true
        case .orderedAscending: false
        case .orderedSame: build > otherBuild
        }
    }

    /// The running macOS, "14.5.0".
    static var runningMacOS: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}

/// Gets the file. The live one is a plain HTTPS GET; tests inject their own.
protocol UpdateFetching: Sendable {
    func data(for request: URLRequest) async throws -> Data
}

/// An ephemeral session: no cookies, no cache, no credentials; 10 s; only a 200 answer counts.
struct LiveUpdateFetcher: UpdateFetching {
    func data(for request: URLRequest) async throws -> Data {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = UpdateChecker.timeout
        config.timeoutIntervalForResource = UpdateChecker.timeout
        var request = request
        // The system would send the Mac's languages; a constant says nothing about the person.
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

/// Under the test runner: never on the network.
struct OfflineUpdateFetcher: UpdateFetching {
    func data(for request: URLRequest) async throws -> Data { throw URLError(.notConnectedToInternet) }
}

/// The update check (build plan I1; doc 07 6.8; screens 32 and 33). It asks koppsa.com for the newest release at
/// most once a day while Check automatically is on (at launch and when the app becomes active), and whenever Check
/// now is pressed. A failure of any kind is logged and changes nothing the person sees, except after Check now,
/// which says it could not check. Download update opens the disk image in the default browser; nothing is
/// downloaded or installed in the app.
@Observable @MainActor final class UpdateChecker {
    enum Result: Equatable, Sendable {
        case upToDate
        case available(String)
        case failed

        /// Settings' status text and the menu check's toast.
        var text: String {
            switch self {
            case .upToDate: "Koppsa is up to date"
            case .available(let v): "Koppsa \(v) is available"
            case .failed: "Couldn’t check right now"
            }
        }
    }

    enum Key {
        static let available = "updatesAvailableRelease"
        static let lastChecked = "updatesLastChecked"
        static let lastResult = "updatesLastResult"
        /// "Later": the version and build whose pill was put away.
        static let laterVersion = "updatesLaterVersion"
        static let laterBuild = "updatesLaterBuild"
    }

    // Safe: a constant, well-formed URL literal.
    static let url = URL(string: "https://koppsa.com/releases/latest.json")!
    static let interval: TimeInterval = 24 * 60 * 60
    nonisolated static let timeout: TimeInterval = 10
    static let log = Logger(subsystem: "de.vissor.koppsa", category: "updates")

    let currentVersion: String
    let currentBuild: Int
    let macOS: String
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let fetcher: UpdateFetching
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored var openURL: (URL) -> Void

    /// A release newer than this app that runs on this Mac, from the last check that worked.
    private(set) var available: UpdateRelease?
    /// The last attempt, worked or not: the 24 h throttle counts from it.
    private(set) var lastChecked: Date?
    /// What the last check said; a failed automatic check leaves it as it was.
    private(set) var result: Result?
    private(set) var isChecking = false
    private(set) var later: (version: String, build: Int)?
    @ObservationIgnored private var observer: NSObjectProtocol?

    init(settings: AppSettings, fetcher: UpdateFetching, currentVersion: String, currentBuild: Int,
         macOS: String = UpdateVersion.runningMacOS, now: @escaping () -> Date = Date.init,
         openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        self.settings = settings
        self.fetcher = fetcher
        self.currentVersion = currentVersion
        self.currentBuild = currentBuild
        self.macOS = macOS
        self.now = now
        self.openURL = openURL
        let d = settings.defaults
        lastChecked = d.object(forKey: Key.lastChecked) as? Date
        if let v = d.string(forKey: Key.laterVersion) { later = (v, d.integer(forKey: Key.laterBuild)) }
        if let data = d.data(forKey: Key.available), let r = try? JSONDecoder().decode(UpdateRelease.self, from: data),
           applies(r) {
            available = r
        }
        // The last known state: a release still newer than this app, else up to date if a check ever worked.
        if let a = available {
            result = .available(a.version)
        } else if d.string(forKey: Key.lastResult) != nil {
            result = .upToDate
        }
    }

    /// The app's own checker: the bundle's version, the live fetcher (none under the test runner).
    static func live(settings: AppSettings, bundle: Bundle = .main) -> UpdateChecker {
        let v = AboutCopy.versions(bundle: bundle)
        let fetcher: UpdateFetching = AppServices.isTesting ? OfflineUpdateFetcher() : LiveUpdateFetcher()
        return UpdateChecker(settings: settings, fetcher: fetcher, currentVersion: v.short,
                             currentBuild: Int(v.build) ?? 0)
    }

    /// The request: a plain GET with only the User-Agent "Koppsa/<version>"; no cookies, no cache, 10 s.
    static func request(version: String) -> URLRequest {
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: timeout)
        r.httpMethod = "GET"
        r.httpShouldHandleCookies = false
        r.setValue("Koppsa/\(version)", forHTTPHeaderField: "User-Agent")
        return r
    }

    /// Newer than this app, and this Mac is new enough for it.
    func applies(_ r: UpdateRelease) -> Bool {
        r.isUsable && UpdateVersion.isNewer(r.version, build: r.build, than: currentVersion, build: currentBuild)
            && UpdateVersion.compare(r.minimumMacOS, macOS) != .orderedDescending
    }

    /// The pill (and the menu's Download update) shows while a newer release is known and Later was not pressed
    /// for it or anything newer.
    var showsPill: Bool {
        guard let a = available else { return false }
        guard let later else { return true }
        return UpdateVersion.isNewer(a.version, build: a.build, than: later.version, build: later.build)
    }

    /// The pill's text, "1.1 ready" (screen 33): the version without a trailing ".0".
    var pillText: String? { available.map { "\(Self.short($0.version)) ready" } }

    /// "1.1.0" as "1.1"; "1.1.2" stays.
    static func short(_ version: String) -> String {
        var c = UpdateVersion.components(version)
        while c.count > 2, c.last == 0 { c.removeLast() }
        return c.isEmpty ? version : c.map(String.init).joined(separator: ".")
    }

    /// Check automatically is on and a day has passed since the last attempt.
    func isDue(at date: Date) -> Bool {
        guard settings.checkAutomatically else { return false }
        guard let lastChecked else { return true }
        return date.timeIntervalSince(lastChecked) >= Self.interval || date < lastChecked
    }

    /// At launch and when the app becomes active.
    func checkIfDue() async {
        guard !isChecking, isDue(at: now()) else { return }
        await check(manual: false)
    }

    /// Settings' Check now and Koppsa > Check for updates…: always asks.
    @discardableResult func checkNow() async -> Result? {
        guard !isChecking else { return result }
        await check(manual: true)
        return result
    }

    private func check(manual: Bool) async {
        isChecking = true
        defer { isChecking = false }
        let date = now()
        lastChecked = date
        settings.defaults.set(date, forKey: Key.lastChecked)
        let release: UpdateRelease
        do {
            let data = try await fetcher.data(for: Self.request(version: currentVersion))
            release = try JSONDecoder().decode(UpdateRelease.self, from: data)
            guard release.isUsable else { throw CocoaError(.coderValueNotFound) }
        } catch {
            Self.log.notice("Update check failed: \(String(describing: error), privacy: .public)")
            if manual { result = .failed }
            return
        }
        if applies(release) {
            available = release
            result = .available(release.version)
            if let data = try? JSONEncoder().encode(release) { settings.defaults.set(data, forKey: Key.available) }
            settings.defaults.set("available", forKey: Key.lastResult)
        } else {
            available = nil
            result = .upToDate
            settings.defaults.removeObject(forKey: Key.available)
            settings.defaults.set("upToDate", forKey: Key.lastResult)
        }
    }

    /// The sheet's Later: the pill stays away until a newer release than this one is known.
    func putOffAvailable() {
        guard let a = available else { return }
        later = (a.version, a.build)
        settings.defaults.set(a.version, forKey: Key.laterVersion)
        settings.defaults.set(a.build, forKey: Key.laterBuild)
    }

    /// Download update: the disk image in the default browser.
    func download() {
        guard let a = available, a.dmg.scheme?.lowercased() == "https" else { return }
        openURL(a.dmg)
    }

    /// Checks at launch and whenever the app becomes active, while Check automatically is on.
    func startAutomaticChecks() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in await self?.checkIfDue() }
        }
        Task { await checkIfDue() }
    }

    // MARK: Text

    /// Settings' status line: "Koppsa is up to date. Checked today at 20:58." (screen 32).
    func statusLine(calendar: Calendar = .current) -> String? {
        guard let result else { return nil }
        guard result != .failed, let lastChecked else { return result.text + "." }
        return result.text + ". Checked " + Self.when(lastChecked, now: now(), calendar: calendar) + "."
    }

    /// "today at 20:58", "yesterday at 9:05", "on 18 Dec at 20:58".
    static func when(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(AppLocale.text))
        if calendar.isDate(date, inSameDayAs: now) { return "today at \(time)" }
        if let y = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: y) {
            return "yesterday at \(time)"
        }
        return "on \(day(date, now: now, calendar: calendar)) at \(time)"
    }

    /// "18 Dec", with the year when it is not this year's.
    static func day(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let f = DateFormatter()
        f.locale = AppLocale.text
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = calendar.component(.year, from: date) == calendar.component(.year, from: now) ? "d MMM" : "d MMM yyyy"
        return f.string(from: date)
    }

    /// The sheet's title, "Koppsa 1.1 is ready".
    func sheetTitle(_ r: UpdateRelease) -> String { "Koppsa \(Self.short(r.version)) is ready" }

    /// The sheet's subline, "You have 1.0 (14). Released 18 Dec".
    func sheetSubline(_ r: UpdateRelease, calendar: Calendar = .current) -> String {
        let have = "You have \(currentVersion) (\(currentBuild))."
        guard let date = r.releasedDate else { return have }
        var utc = calendar
        utc.timeZone = TimeZone(identifier: "UTC") ?? calendar.timeZone
        return have + " Released " + Self.day(date, now: now(), calendar: utc)
    }

    /// The sheet's note well, for a download in the browser.
    static let installNote = "Download update opens the disk image in your browser. Open it and drag Koppsa into Applications. Your palettes stay where they are."
}
