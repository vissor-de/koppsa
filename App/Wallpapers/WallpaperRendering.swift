import AppKit
import KoppsaEngine
import KoppsaWallpaper
import Observation
import os
import SwiftUI

/// The main display (doc 10 5; K3): until K4b the preview always has its aspect, and the editor's header shows its
/// size in pixels.
enum WallpaperDisplay {
    /// The menu bar's display in pixels: its frame times its backing scale. Without a screen (a test host with no
    /// display), the size screen 73 draws.
    @MainActor static func mainPixelSize() -> WallpaperSize {
        guard let screen = NSScreen.screens.first else { return drawn }
        let scale = screen.backingScaleFactor
        return WallpaperSize(width: Int((screen.frame.width * scale).rounded()),
                             height: Int((screen.frame.height * scale).rounded()))
    }

    /// Screen 73's size label.
    static let drawn = WallpaperSize(width: 3456, height: 2234)

    /// Width over height: a new Mesh's frame (doc 10 7.2).
    static func aspect(_ size: WallpaperSize) -> Double? {
        size.width > 0 && size.height > 0 ? Double(size.width) / Double(size.height) : nil
    }

    /// "3456 × 2234".
    static func label(_ size: WallpaperSize) -> String { "\(size.width) × \(size.height)" }

    /// The largest size of `aspect` that fits `box`, in points, never larger than the box.
    static func fit(aspect: WallpaperSize, in box: CGSize) -> CGSize {
        guard aspect.width > 0, aspect.height > 0, box.width > 0, box.height > 0 else { return .zero }
        let a = CGFloat(aspect.width) / CGFloat(aspect.height)
        let w = min(box.width, box.height * a)
        return CGSize(width: w.rounded(.down), height: (w / a).rounded(.down))
    }

    /// Pixels for a size in points at the render scale, inside the engine's 16...8192 per side, aspect kept.
    static func pixels(_ points: CGSize, scale: CGFloat = KMetrics.Wallpaper.renderScale) -> WallpaperSize? {
        guard points.width >= 1, points.height >= 1 else { return nil }
        var w = points.width * scale, h = points.height * scale
        let side = CGFloat(WallpaperSize.sideRange.upperBound)
        if max(w, h) > side { let k = side / max(w, h); w *= k; h *= k }
        let low = CGFloat(WallpaperSize.sideRange.lowerBound)
        return WallpaperSize(width: Int(max(low, w.rounded())), height: Int(max(low, h.rounded())))
    }
}

/// How long ago a wallpaper was edited: on cards "now", "2 min", "1 h", "yesterday", "3 Dec" (screen 85); in the
/// inspector the same with "ago" after minutes and hours ("2 min ago").
enum WallpaperAge {
    static func card(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(Int(seconds / 60)) min" }
        return RecentPalette.age(of: date, now: now, calendar: calendar)
    }

    static func inspector(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let text = card(date, now: now, calendar: calendar)
        return text.hasSuffix(" min") || text.hasSuffix(" h") ? text + " ago" : text
    }
}

/// What a render draws: the recipe, the palette (its whole state, so an edit to it renders again) and the size in
/// pixels; for a preview that shows more than the output, the output's frame inside it (K5).
struct WallpaperRenderKey: Hashable, Sendable {
    let recipe: WallpaperRecipe
    let palette: Palette?
    let size: WallpaperSize
    var frame: WallpaperSize? = nil

    /// The other forms' saved states never show: they are left out, so they never start a render.
    init(recipe: WallpaperRecipe, palette: Palette?, size: WallpaperSize, frame: WallpaperSize? = nil) {
        var r = recipe
        r.savedForms = []
        self.recipe = r
        self.palette = palette
        self.size = size
        self.frame = frame
    }
}

/// Renders one image off the main thread: the engine encodes and the GPU draws in a detached task.
enum WallpaperRender {
    static let log = Logger(subsystem: "de.vissor.koppsa", category: "wallpapers")

    static func image(_ key: WallpaperRenderKey, priority: TaskPriority = .userInitiated) async -> CGImage? {
        await Task.detached(priority: priority) {
            do {
                return try await WallpaperRenderer.ready().render(recipe: key.recipe, palette: key.palette,
                                                                   size: key.size, frame: key.frame)
            } catch {
                log.error("Wallpaper render failed: \(String(describing: error), privacy: .public)")
                return nil
            }
        }.value
    }
}

/// Thumbnails (home cards, the empty state, the form strip and the home inspector): live, rendered by the engine off
/// the main thread, flat (no Finish: grain, blur, falloff, rotation and zoom are the preview's), and cached by
/// recipe, palette and size. One cache for every window.
@Observable @MainActor final class WallpaperThumbnails {
    static let shared = WallpaperThumbnails()

    /// At most this many images are kept; the oldest go first.
    static let capacity = 240

    private(set) var images: [WallpaperRenderKey: CGImage] = [:]
    @ObservationIgnored private var order: [WallpaperRenderKey] = []
    @ObservationIgnored private var running: Set<WallpaperRenderKey> = []

    /// The flat recipe a thumbnail draws.
    nonisolated static func flat(_ recipe: WallpaperRecipe) -> WallpaperRecipe {
        var r = recipe
        r.finish = Finish(blend: recipe.finish.blend)
        // The name and id do not change the image: one cache entry per look.
        r.name = ""
        r.id = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        return r
    }

    static func key(_ recipe: WallpaperRecipe, palette: Palette?, points: CGSize) -> WallpaperRenderKey? {
        guard let size = WallpaperDisplay.pixels(points) else { return nil }
        return WallpaperRenderKey(recipe: flat(recipe), palette: palette, size: size)
    }

    /// The same picture at any size: what a thumbnail shows while its own size renders.
    private struct Look: Hashable {
        let recipe: WallpaperRecipe
        let palette: Palette?
        init(_ key: WallpaperRenderKey) {
            recipe = key.recipe
            palette = key.palette
        }
    }

    @ObservationIgnored private var looks: [Look: WallpaperRenderKey] = [:]

    /// The last sizes, in points, a home card's and a form strip's thumbnail were drawn at in this session: what the
    /// first frame of the next home or editor renders ahead at.
    @ObservationIgnored var cardPoints: CGSize? { didSet { if let cardPoints { layout.noteCard(cardPoints) } } }
    /// Audit 2, I44: home's inspector picture, as last drawn.
    @ObservationIgnored var inspectorPoints: CGSize?
    @ObservationIgnored var stripPoints: CGSize? { didSet { if let stripPoints { layout.noteStrip(stripPoints) } } }
    /// Where the sizes are kept across launches.
    @ObservationIgnored var layout: WallpaperLayoutMemory = .shared
    /// The size a first frame renders a card and a strip thumbnail at: this session's, else the last launch's, else
    /// the first launch's guess.
    var cardSize: CGSize { cardPoints ?? layout.card ?? Self.defaultCardPoints }
    var stripSize: CGSize { stripPoints ?? layout.strip ?? Self.defaultStripPoints }
    /// Before any was measured: a home card in a window of the minimum width, a form strip thumbnail.
    static let defaultCardPoints = CGSize(width: 248, height: KMetrics.Wallpaper.cardThumbHeight)
    static let defaultStripPoints = CGSize(width: 72, height: KMetrics.Wallpaper.formThumbHeight)

    /// The cached image, if any; starts nothing.
    func cached(_ key: WallpaperRenderKey) -> CGImage? { images[key] }

    /// The same picture rendered at another size, if any.
    func sameLook(_ key: WallpaperRenderKey) -> CGImage? { looks[Look(key)].flatMap { images[$0] } }

    /// An image rendered elsewhere (the form strip, a first frame), kept like the others.
    func insert(_ key: WallpaperRenderKey, _ image: CGImage) {
        guard images[key] == nil else { return }
        images[key] = image
        looks[Look(key)] = key
        order.append(key)
        if order.count > Self.capacity {
            let gone = order.removeFirst()
            images[gone] = nil
            if looks[Look(gone)] == gone { looks[Look(gone)] = nil }
        }
    }

    /// Renders the keys not cached yet, all at once, and waits for them (a first frame, the next rows of home).
    func prepare(_ keys: [WallpaperRenderKey], priority: TaskPriority = .userInitiated) async {
        let missing = keys.filter { images[$0] == nil && !running.contains($0) }
        guard !missing.isEmpty else { return }
        for key in missing { running.insert(key) }
        let done = await withTaskGroup(of: (WallpaperRenderKey, CGImage?).self) { group in
            for key in missing { group.addTask { (key, await WallpaperRender.image(key, priority: priority)) } }
            var out: [(WallpaperRenderKey, CGImage?)] = []
            for await r in group { out.append(r) }
            return out
        }
        for (key, image) in done {
            running.remove(key)
            if let image { insert(key, image) }
        }
    }

    /// The cached image; while it renders (the render starts here and the view updates when it lands), the same
    /// picture at another size if there is one, so a thumbnail never goes empty when its size changes.
    func image(_ key: WallpaperRenderKey) -> CGImage? {
        if let image = images[key] { return image }
        start(key)
        return sameLook(key)
    }

    private func start(_ key: WallpaperRenderKey) {
        guard !running.contains(key) else { return }
        running.insert(key)
        Task {
            let image = await WallpaperRender.image(key)
            running.remove(key)
            guard let image else { return }
            insert(key, image)
        }
    }
}

/// A thumbnail view: the cached render, or the well colour while it renders.
struct WallpaperThumbnail: View {
    let recipe: WallpaperRecipe?
    let palette: Palette?
    let radius: CGFloat
    /// Told the size drawn at (home's cards: the size the next first frame renders ahead at).
    var remember: ((CGSize) -> Void)? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        GeometryReader { geo in
            Group {
                if let recipe, let key = WallpaperThumbnails.key(recipe, palette: palette, points: geo.size),
                   let image = WallpaperThumbnails.shared.image(key) {
                    // Audit 2, I44: filled and cropped, never squashed: the same picture at another size (shown
                    // while this size renders) may have another shape.
                    Image(decorative: image, scale: KMetrics.Wallpaper.renderScale)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    KColor.well
                }
            }
            .onAppear { remember?(geo.size) }
            .onChange(of: geo.size) { _, size in remember?(size) }
        }
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}
