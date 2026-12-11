import AppKit
import Foundation
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import os

// K4b: Export (⌘E), Export again (⇧⌘E) and Set as desktop (doc 10 5, 5.2, 5.4; screens 86, 35). Everything the
// system does goes through what is set here: the renderer, the folder chooser, the bookmarks, the desktop picture
// setter and the clock; tests set fakes and never touch the real desktop or a real folder of the user's.

/// Sets and reads a display's desktop picture. The app uses `WorkspaceDesktopSetter`; tests a fake.
@MainActor protocol DesktopPictureSetter: AnyObject {
    func setDesktopImageURL(_ url: URL, for screen: UInt32) throws
    func desktopImageURL(for screen: UInt32) -> URL?
}

/// NSWorkspace's desktop picture, scaled proportionally up or down and clipped to fill (doc 10 5).
@MainActor final class WorkspaceDesktopSetter: DesktopPictureSetter {
    enum SetterError: Error { case noScreen }

    private func screen(_ id: UInt32) -> NSScreen? { NSScreen.screens.first { WallpaperScreens.displayID($0) == id } }

    func setDesktopImageURL(_ url: URL, for screen: UInt32) throws {
        guard let s = self.screen(screen) else { throw SetterError.noScreen }
        let options: [NSWorkspace.DesktopImageOptionKey: Any] = [
            .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
            .allowClipping: true,
        ]
        try NSWorkspace.shared.setDesktopImageURL(url, for: s, options: options)
    }

    func desktopImageURL(for screen: UInt32) -> URL? {
        self.screen(screen).flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
    }
}

/// The default outside the app: refuses, so nothing ever reaches the real desktop.
@MainActor final class RefusingDesktopSetter: DesktopPictureSetter {
    struct Refused: Error {}
    func setDesktopImageURL(_ url: URL, for screen: UInt32) throws { throw Refused() }
    func desktopImageURL(for screen: UInt32) -> URL? { nil }
}

/// Screen 35's pattern for an export folder Koppsa cannot write to.
struct WallpaperFolderError: Hashable, Sendable {
    let path: String
    /// How many images were to be written.
    let total: Int
    /// macOS refused the write (permission) rather than the access running out (a stale or broken bookmark).
    let denied: Bool

    var title: String { "Koppsa can’t write to this folder" }
    var subtitle: String { "Nothing was written. 0 of \(total) \(total == 1 ? "image" : "images")." }
    var body: String { denied ? PaletteSession.folderWriteDenied : PaletteSession.folderAccessRanOut }
}

enum WallpaperExportOutcome: Sendable {
    /// Written: the export record to keep, the folder and the files.
    case done(WallpaperExportRecord, folder: URL, files: [URL])
    /// No folder chosen.
    case cancelled
    case folderError(WallpaperFolderError)
    /// A render ran out of memory: the largest size that rendered (halving both sides, never below 1024 on the long
    /// side), or nil when none did.
    case tooLarge(WallpaperSize?)
    case failed(String)
}

enum WallpaperDesktopOutcome: Sendable {
    /// Set: the record to keep, the files and their displays' sizes.
    case done(WallpaperDesktopRecord, files: [URL], sizes: [WallpaperSize])
    /// macOS refused: the images stay in the wallpaper's folder.
    case refused(folder: URL)
    case tooLarge(WallpaperSize?)
    case failed(String)
    /// A newer Set as desktop took over (audit 6, S2): nothing was set and nothing is shown.
    case superseded
}

@MainActor final class WallpaperOutputService {
    typealias Render = @Sendable (WallpaperRecipe, Palette?, WallpaperSize, WallpaperColorSpace) async throws -> CGImage

    static let log = Logger(subsystem: "de.vissor.koppsa", category: "wallpapers")
    /// The export folder, app-wide (doc 10 5.2).
    static let folderKey = "wallpaperExportFolder"
    static let folderMessage = "Choose where Koppsa saves wallpapers. A folder like Pictures/Koppsa Wallpapers works well."
    /// Set as desktop: the newest files kept per display (doc 10 5.2).
    static let keptPerDisplay = 3
    /// The desktop picture's read-back lags (docs/notes/wallpaper-k0.md): read again every 50 ms for up to 5 s.
    static let confirmEvery: Duration = .milliseconds(50)
    static let confirmFor: Duration = .seconds(5)
    /// The memory fallback never goes below this on the long side.
    static let smallestFallback = 1024

    var render: Render = { recipe, palette, size, space in
        try await Task.detached(priority: .userInitiated) {
            try await WallpaperRenderer.ready().render(recipe: recipe, palette: palette, size: size, colorSpace: space)
        }.value
    }
    var bookmarks: any BookmarkResolver = SecurityScopedBookmarks()
    /// The folder chooser: starts at a folder, shows the message; nil when cancelled.
    /// Nothing outside the app: the window sets the system panel.
    var chooseFolder: @MainActor (URL?, String) -> URL? = { _, _ in nil }
    var defaults: UserDefaults = AppSettings.isolatedDefaults()
    var setter: any DesktopPictureSetter = RefusingDesktopSetter()
    var screens: @MainActor () -> [WallpaperScreen] = { [] }
    /// The main display's size when there are no screens (a test host).
    var fallback = WallpaperDisplay.drawn
    var workingGamut: @MainActor () -> Gamut = { .sRGB }
    var now: () -> Date = Date.init
    var sleep: @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    /// Show in Finder and Open Desktop settings; tests record them.
    var reveal: @MainActor ([URL]) -> Void = { NSWorkspace.shared.activateFileViewerSelecting($0) }
    var openURL: @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }
    /// Desktop settings (doc 10 5.4).
    static let desktopSettings = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!
    /// Where Set as desktop writes: `Wallpapers/<wallpaper id>/` in Koppsa's container.
    let desktopRoot: URL

    init(desktopRoot: URL) {
        self.desktopRoot = desktopRoot
    }

    /// The system's folder chooser: ~/Pictures first, new folders allowed (doc 10 5.2).
    static func openPanel(_ start: URL?, _ message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = message
        panel.directoryURL = start ?? FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// A new wallpaper's target: the main display.
    func mainTarget() -> WallpaperTarget {
        screens().first(where: \.isMain).map { .display(id: $0.id) } ?? .mainDisplay
    }

    // MARK: Colour

    func colorSpace(_ recipe: WallpaperRecipe, palette: Palette?) -> WallpaperColorSpace {
        WallpaperExportColour.space(workingGamut: workingGamut(), table: try? ToneTable(recipe: recipe, palette: palette))
    }

    // MARK: Export

    /// The export folder's bookmark: this wallpaper's, else the app's.
    func folderBookmark(_ document: WallpaperDocument) -> Data? {
        document.export.lastFolderBookmark ?? defaults.data(forKey: Self.folderKey)
    }

    /// Export again works once a folder is known for this wallpaper.
    static func canExportAgain(_ document: WallpaperDocument) -> Bool { document.export.lastFolderBookmark != nil }

    /// Renders the output and writes it into the folder. With no folder known, the chooser opens (unless `again`);
    /// `choosing` opens it anyway (Choose another folder).
    func export(_ document: WallpaperDocument, palette: Palette?, again: Bool = false,
                choosing: Bool = false) async -> WallpaperExportOutcome {
        let images = WallpaperOutputs.images(document.output.target, screens(), fallback: fallback)
        var record = document.export
        let folder: URL
        if !choosing, let bookmark = folderBookmark(document) {
            let path = record.lastFolderPath ?? ""
            guard let resolved = try? bookmarks.resolve(bookmark), !resolved.isStale else {
                return .folderError(WallpaperFolderError(path: PaletteSession.displayPath(path), total: images.count,
                                                         denied: false))
            }
            folder = resolved.url
            record.lastFolderBookmark = bookmark
            if record.lastFolderPath == nil { record.lastFolderPath = folder.path }
        } else {
            if again && !choosing { return .cancelled }
            let start = record.lastFolderPath.map { URL(fileURLWithPath: $0, isDirectory: true) }
            guard let chosen = chooseFolder(start, Self.folderMessage) else { return .cancelled }
            guard let bookmark = try? bookmarks.makeBookmark(for: chosen) else {
                return .folderError(WallpaperFolderError(path: PaletteSession.displayPath(chosen.path),
                                                         total: images.count, denied: true))
            }
            defaults.set(bookmark, forKey: Self.folderKey)
            record.lastFolderBookmark = bookmark
            record.lastFolderPath = chosen.path
            folder = chosen
        }

        // Render and encode everything before anything is written.
        let space = colorSpace(document.recipe, palette: palette)
        // Audit 6, S2: rendered and encoded off the main actor, one image per distinct size.
        var encoded: [(name: String, data: Data)] = []
        var made: [WallpaperSize: Data] = [:]
        for image in images {
            let data: Data
            if let same = made[image.size] {
                data = same
            } else {
                switch await renderAndEncode(document.recipe, palette: palette, size: image.size, space: space,
                                             format: document.output.format, encodeFailure: "Couldn’t make the image") {
                case .success(let d): data = d
                case .failure(let outcome): return outcome.asExport
                }
                made[image.size] = data
            }
            let display: String? = if case .allDisplays = document.output.target { image.name } else { nil }
            encoded.append((WallpaperFileNames.name(document.recipe.name, display: display, size: image.size,
                                                    format: document.output.format), data))
        }
        made = [:]

        // Write inside the folder's access.
        let recorded = Set(record.files.map(\.sha256))
        let date = now()
        let path = PaletteSession.displayPath(record.lastFolderPath ?? folder.path)
        let bookmarks = bookmarks, files = encoded
        encoded = []
        do {
            // Off the main actor, inside the folder's access.
            let written: [(String, String)] = try await Task.detached(priority: .userInitiated) {
                try bookmarks.access(folder) {
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else {
                    throw CocoaError(.fileNoSuchFile)
                }
                var out: [(String, String)] = []
                for file in files {
                    let name = WallpaperFileNames.resolve(file.name, existing: { candidate in
                        FileManager.default.contents(atPath: folder.appendingPathComponent(candidate).path)
                    }, recorded: recorded)
                    try file.data.write(to: folder.appendingPathComponent(name), options: .atomic)
                    out.append((name, WallpaperFileNames.sha256(file.data)))
                }
                return out
                }
            }.value
            for (name, hash) in written {
                record.files.removeAll { $0.name == name }
                record.files.append(.init(name: name, sha256: hash, date: date))
            }
            return .done(record, folder: folder, files: written.map { folder.appendingPathComponent($0.0) })
        } catch {
            let denied = PaletteSession.isWriteDenied(error)
            Self.log.error("Wallpaper export failed: \(String(describing: error), privacy: .public)")
            return .folderError(WallpaperFolderError(path: path, total: images.count, denied: denied))
        }
    }

    // MARK: Rendering, with the memory fallback

    enum RenderFailure: Error {
        case tooLarge(WallpaperSize?)
        case failed(String)
        case cancelled

        var asExport: WallpaperExportOutcome {
            switch self {
            case .tooLarge(let s): .tooLarge(s)
            case .failed(let m): .failed(m)
            // An export is never superseded; a cancelled one reads as not done.
            case .cancelled: .cancelled
            }
        }

        var asDesktop: WallpaperDesktopOutcome {
            switch self {
            case .tooLarge(let s): .tooLarge(s)
            case .failed(let m): .failed(m)
            case .cancelled: .superseded
            }
        }
    }

    /// Audit 6, S2 and S9: the render and its encode as one job off the main actor (`WallpaperImageJob`, at most
    /// two at once app-wide); only the file's bytes come back. Errors read as before: a render that ran out of
    /// memory offers the largest size that renders, a failed render or encode its own line.
    func renderAndEncode(_ recipe: WallpaperRecipe, palette: Palette?, size: WallpaperSize, space: WallpaperColorSpace,
                         format: WallpaperFormat, encodeFailure: String) async -> Result<Data, RenderFailure> {
        let render = render
        do {
            return .success(try await WallpaperImageJob.make(format: format, title: recipe.name) {
                try await render(recipe, palette, size, space)
            })
        } catch is CancellationError {
            return .failure(.cancelled)
        } catch WallpaperError.outOfMemory {
            return .failure(.tooLarge(await largestThatRenders(recipe, palette: palette, below: size, space: space)))
        } catch is WallpaperImageFile.EncodeError {
            return .failure(.failed(encodeFailure))
        } catch {
            Self.log.error("Wallpaper render failed: \(String(describing: error), privacy: .public)")
            return .failure(.failed("Couldn’t render the wallpaper"))
        }
    }

    /// Both sides halved until a render succeeds, never below 1024 on the long side.
    func largestThatRenders(_ recipe: WallpaperRecipe, palette: Palette?, below size: WallpaperSize,
                            space: WallpaperColorSpace) async -> WallpaperSize? {
        var s = size
        while true {
            s = WallpaperSize(width: max(1, s.width / 2), height: max(1, s.height / 2))
            guard max(s.width, s.height) >= Self.smallestFallback, WallpaperSize.sideRange.contains(s.width),
                  WallpaperSize.sideRange.contains(s.height) else { return nil }
            if (try? await render(recipe, palette, s, space)) != nil { return s }
        }
    }

    // MARK: Set as desktop

    /// The wallpaper's own folder for desktop pictures.
    func desktopFolder(_ id: UUID) -> URL { desktopRoot.appendingPathComponent(id.uuidString, isDirectory: true) }

    /// "2026-12-09 14.03.22" (no colons: macOS forbids them in names).
    static func stamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return f.string(from: date)
    }

    /// Renders each display at its own pixel size (the same picture, cropped to its aspect), writes PNGs into the
    /// wallpaper's folder and sets them; on every display (`only` nil) or one. The read-back is confirmed every
    /// 50 ms for up to 5 s; a set that threw nothing but never reads back counts as done. Older files beyond the
    /// newest three per display go only after their display's new picture is in place.
    func setDesktop(_ document: WallpaperDocument, palette: Palette?, only: UInt32? = nil) async -> WallpaperDesktopOutcome {
        // Audit 6, S2: a newer Set as desktop, from any window, cancels the one running; only the latest is set.
        Self.desktopJob?.cancel()
        let job = Task { await self.performSetDesktop(document, palette: palette, only: only) }
        Self.desktopJob = job
        let outcome = await withTaskCancellationHandler { await job.value } onCancel: { job.cancel() }
        if Self.desktopJob == job { Self.desktopJob = nil }
        return outcome
    }

    /// The Set as desktop running now, app-wide.
    static var desktopJob: Task<WallpaperDesktopOutcome, Never>?

    private func performSetDesktop(_ document: WallpaperDocument, palette: Palette?,
                                   only: UInt32?) async -> WallpaperDesktopOutcome {
        let all = screens()
        let targets: [WallpaperScreen] = {
            guard let only else { return all }
            return all.filter { $0.id == only }.isEmpty ? Array(all.prefix(1)) : all.filter { $0.id == only }
        }()
        guard !targets.isEmpty else { return .failed("No display to set") }
        let space = colorSpace(document.recipe, palette: palette)
        let folder = desktopFolder(document.recipe.id)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failed("Couldn’t save the desktop picture")
        }
        let stamp = Self.stamp(now())
        // One image per distinct display size, used for every display of that size.
        var made: [WallpaperSize: Data] = [:]
        for screen in targets where made[screen.pixels] == nil {
            switch await renderAndEncode(document.recipe, palette: palette, size: screen.pixels, space: space,
                                         format: .png, encodeFailure: "Couldn’t save the desktop picture") {
            case .success(let data): made[screen.pixels] = data
            case .failure(let f): return f.asDesktop
            }
        }
        var files: [(WallpaperScreen, URL)] = []
        func removeWritten() { for (_, url) in files { try? FileManager.default.removeItem(at: url) } }
        for screen in targets {
            guard !Task.isCancelled else {
                removeWritten()
                return .superseded
            }
            // Safe: every target's size was made above.
            let data = made[screen.pixels]!
            do {
                var name = "\(WallpaperFileNames.clean(screen.name)) \(stamp).png"
                var n = 2
                while FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path) {
                    name = WallpaperFileNames.numbered("\(WallpaperFileNames.clean(screen.name)) \(stamp).png", n)
                    n += 1
                }
                let url = folder.appendingPathComponent(name)
                try await WallpaperImageJob.write(data, to: url)
                files.append((screen, url))
            } catch {
                return .failed("Couldn’t save the desktop picture")
            }
        }
        made = [:]
        guard !Task.isCancelled else {
            removeWritten()
            return .superseded
        }
        var set: [(WallpaperScreen, URL)] = []
        for (screen, url) in files {
            do {
                try setter.setDesktopImageURL(url, for: screen.id)
                set.append((screen, url))
            } catch where !screens().contains(where: { $0.id == screen.id }) {
                // Audit 1, S26: the display went during the run: skipped, its picture removed; the others count.
                Self.log.info("Set as desktop: a display went during the run; skipped")
                try? FileManager.default.removeItem(at: url)
            } catch {
                Self.log.error("Set as desktop refused: \(String(describing: error), privacy: .public)")
                return .refused(folder: folder)
            }
        }
        guard !set.isEmpty else { return .failed("No display to set") }
        files = set
        await confirm(files)
        for (screen, _) in files { prune(folder, display: screen.name) }
        let record = WallpaperDesktopRecord(lastSet: now(), displays: files.map(\.0.name))
        return .done(record, files: files.map(\.1), sizes: files.map(\.0.pixels))
    }

    /// Reads the pictures back until every display reports its new one, or 5 s have passed.
    func confirm(_ files: [(WallpaperScreen, URL)]) async {
        let rounds = Int(Self.confirmFor / Self.confirmEvery)
        for round in 0...rounds {
            let pending = files.filter { screen, url in
                setter.desktopImageURL(for: screen.id)?.standardizedFileURL.path != url.standardizedFileURL.path
            }
            if pending.isEmpty { return }
            if round == rounds {
                Self.log.info("Desktop picture not read back after 5 s on \(pending.count) displays; taken as set")
                return
            }
            await sleep(Self.confirmEvery)
        }
    }

    /// Keeps the newest three pictures of a display; older ones are removed.
    func prune(_ folder: URL, display: String) {
        let prefix = WallpaperFileNames.clean(display) + " "
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasPrefix(prefix) && $0.hasSuffix(".png") }
            .filter { Self.isStamped(String($0.dropFirst(prefix.count))) }
            .sorted()
        for name in names.dropLast(Self.keptPerDisplay) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// "2026-12-09 14.03.22.png" or "… 2.png": one of this display's own files, not another display whose name
    /// starts the same way.
    static func isStamped(_ rest: String) -> Bool {
        rest.range(of: #"^\d{4}-\d{2}-\d{2} \d{2}\.\d{2}\.\d{2}( \d+)?\.png$"#, options: .regularExpression) != nil
    }
}
