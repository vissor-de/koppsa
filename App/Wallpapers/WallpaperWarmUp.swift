import AppKit
import CoreGraphics
import Foundation
import KoppsaEngine
import KoppsaWallpaper

/// The GPU made ready at launch: right after the app finishes launching, off the main thread at utility
/// priority, the Metal device and queue are made and every wallpaper kernel compiled into the renderer's own cache
/// (`WallpaperRenderer.ready()`), then each form draws once at 16 x 16 and the image is thrown away. It runs once; an
/// opening that comes before it ends waits for it instead of starting its own.
@MainActor final class WallpaperWarmUp {
    static let shared = WallpaperWarmUp()

    private(set) var task: Task<Void, Never>?
    /// How many times the work started (tests: once).
    private(set) var starts = 0
    /// The work (tests count it and slow it down).
    var work: @Sendable () async -> Void = { await WallpaperWarmUp.warm() }

    /// Starts the warm-up unless it already ran or runs.
    func start() {
        guard task == nil else { return }
        starts += 1
        let work = work
        task = Task.detached(priority: .utility) { await work() }
    }

    /// Waits for the warm-up when one was started; returns at once otherwise.
    func wait() async { await task?.value }

    /// The renderer made, and every form drawn once, tiny.
    nonisolated static func warm() async {
        guard let renderer = try? await WallpaperRenderer.ready() else { return }
        let palette = Fixtures.fujiDawn
        for form in WallpaperForm.allCases {
            guard let recipe = try? WallpaperRecipe.makeDefault(form: form, palette: palette, seed: 1, aspect: 1.6) else {
                continue
            }
            // Audit 6, S19: the smallest size a render takes (8 x 8 was refused, so nothing was drawn).
            let side = WallpaperSize.sideRange.lowerBound
            _ = try? await renderer.render(recipe: recipe, palette: palette, size: WallpaperSize(width: side, height: side))
        }
    }
}

/// The sizes the wallpaper views were last laid out at, kept across launches, so the first frame after a launch
/// renders at the size it will show: the preview's room (the space it fits its picture in), a form strip thumbnail
/// and a home card thumbnail. Writes wait 1 s after the last change, never every frame.
@MainActor final class WallpaperLayoutMemory {
    static let shared = WallpaperLayoutMemory(defaults: AppServices.isTesting ? nil : .standard)

    static let previewKey = "wallpaper.layout.previewRoom"
    static let stripKey = "wallpaper.layout.stripThumbnail"
    static let cardKey = "wallpaper.layout.cardThumbnail"

    private let defaults: UserDefaults?
    private(set) var previewRoom: CGSize?
    private(set) var strip: CGSize?
    private(set) var card: CGSize?
    var delay: Duration = .seconds(1)
    private var saving: Task<Void, Never>?

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        previewRoom = Self.read(defaults, Self.previewKey)
        strip = Self.read(defaults, Self.stripKey)
        card = Self.read(defaults, Self.cardKey)
    }

    func notePreviewRoom(_ size: CGSize) { note(\.previewRoom, size) }
    func noteStrip(_ size: CGSize) { note(\.strip, size) }
    func noteCard(_ size: CGSize) { note(\.card, size) }

    /// Writes now what is waiting (tests, quitting).
    func save() {
        saving?.cancel()
        saving = nil
        guard let defaults else { return }
        for (key, size) in [(Self.previewKey, previewRoom), (Self.stripKey, strip), (Self.cardKey, card)] {
            if let size { defaults.set([Double(size.width), Double(size.height)], forKey: key) }
        }
    }

    /// Waits for the pending write (tests).
    func settled() async { await saving?.value }

    private func note(_ path: ReferenceWritableKeyPath<WallpaperLayoutMemory, CGSize?>, _ size: CGSize) {
        guard size.width >= 1, size.height >= 1, self[keyPath: path] != size else { return }
        self[keyPath: path] = size
        saving?.cancel()
        saving = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    private static func read(_ defaults: UserDefaults?, _ key: String) -> CGSize? {
        guard let a = defaults?.array(forKey: key) as? [Double], a.count == 2, a[0] >= 1, a[1] >= 1 else { return nil }
        return CGSize(width: a[0], height: a[1])
    }
}

/// The editor's room for the preview worked out from the window's content size and the fixed layout (doc 07 3, doc 10
/// 5.4), for the very first launch, before anything was laid out: the window's columns (sidebar or rail, the main
/// area's padding, the inspector) and the editor's rows (header, form strip with its labels, actions, the stops bar
/// where the form has one, the gaps between them). A small error only means the exact render follows at once.
enum WallpaperEditorLayout {
    static let headerHeight: CGFloat = 40
    static let stripLabelHeight: CGFloat = 15
    static let stopsBarHeight: CGFloat = 40

    static func previewRoom(content: CGSize, stopsBar: Bool) -> CGSize {
        let S = KMetrics.Shell.self, W = KMetrics.Wallpaper.self
        let sidebar = ShellLayout.sidebarWidth(ShellLayout.sidebarStyle(windowWidth: content.width))
        let width = content.width - 4 * S.gap - sidebar - S.inspectorWidth - 2 * S.mainPadding
        let strip = W.formThumbHeight + W.formLabelGap + stripLabelHeight
        var rows = headerHeight + strip + KMetrics.Button.actionHeight + 3 * W.editorGap
        if stopsBar { rows += stopsBarHeight + W.editorGap }
        let height = content.height - S.toolbarHeight - S.gap - 2 * S.mainPadding - rows
        return CGSize(width: max(width, 160), height: max(height, 100))
    }

    /// The key (or main) window's content size, if a window is open.
    @MainActor static func keyWindowContent() -> CGSize? {
        (NSApp?.keyWindow ?? NSApp?.mainWindow)?.contentLayoutRect.size
    }
}
