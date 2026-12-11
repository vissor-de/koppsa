import CoreGraphics
import Foundation
import KoppsaEngine
import KoppsaWallpaper
import Observation
import SwiftUI

/// The form strip's thumbnails (doc 10 5.4): one image per form, showing what a click on it gives.
///
/// - A form's image changes only when its render key does (the strip recipe, the palette, the strip size).
/// - A key already in the shared thumbnail cache shows at once (opening the editor, undo back to a look).
/// - A form with no image yet renders at once; any other change waits until 400 ms after the last one, then renders
///   at low priority, one form after the other, only the forms whose key changed. A newer change cancels the wait
///   and drops the results of renders it made stale.
/// - An image is replaced only by its finished successor, in one step: once a form has an image, it always has one.
/// - Opening a wallpaper (`prepare`) fills all eleven before the editor shows: from this session's memory of that
///   wallpaper's strip, the shared cache, or a render; a failed render falls back to the form's last image or a CPU
///   drawing of its colours.
@Observable @MainActor final class WallpaperStripThumbnails {
    /// One form's image as shown, and what it was drawn from.
    struct Shown {
        let key: WallpaperRenderKey
        let image: CGImage
    }

    /// Every wallpaper's strip as last shown in this session, by wallpaper id.
    static var memory: [UUID: [WallpaperForm: Shown]] = [:]

    /// What each form shows. Never set back to nothing.
    private(set) var images: [WallpaperForm: CGImage] = [:]
    /// The key each shown image was drawn from.
    private(set) var shown: [WallpaperForm: WallpaperRenderKey] = [:]

    /// The keys waiting for the debounce.
    @ObservationIgnored private var pending: [WallpaperForm: WallpaperRenderKey] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var first: [WallpaperForm: Task<Void, Never>] = [:]
    /// How long after the last change the strip renders.
    @ObservationIgnored var delay: Duration = .milliseconds(400)
    /// The render (tests count it and make it fail), off the main thread: low priority in the background, user
    /// initiated for an opening.
    @ObservationIgnored var render: (WallpaperRenderKey, TaskPriority) async -> CGImage? = {
        await WallpaperRender.image($0, priority: $1)
    }
    /// The wallpaper shown, for the session's memory.
    @ObservationIgnored var wallpaper: UUID?
    /// The shared cache, where finished strip images go too.
    @ObservationIgnored var cache: WallpaperThumbnails = .shared

    /// The key `form` should show now.
    func want(_ form: WallpaperForm, _ key: WallpaperRenderKey) {
        if shown[form] == key {
            pending[form] = nil
            return
        }
        if let image = cache.cached(key) {
            pending[form] = nil
            publish(form, key, image)
            return
        }
        guard images[form] != nil else {
            // Nothing shown yet: no reason to wait.
            pending[form] = key
            guard first[form] == nil else { return }
            first[form] = Task { [weak self] in
                guard let self else { return }
                await self.renderPending([form])
                self.first[form] = nil
            }
            return
        }
        pending[form] = key
        task?.cancel()
        task = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            await self.renderPending(nil)
        }
    }

    /// Waits for the scheduled renders (tests).
    func settled() async {
        while let t = task ?? first.values.first {
            await t.value
            if task == t { task = nil }
        }
    }

    /// Renders the pending keys (all, or `only`), each once; a result whose key changed meanwhile is dropped.
    private func renderPending(_ only: [WallpaperForm]?) async {
        let forms = (only ?? WallpaperForm.allCases).filter { pending[$0] != nil }
        for form in forms {
            guard !Task.isCancelled || only != nil, let key = pending[form] else { continue }
            let image = await render(key, .utility)
            guard pending[form] == key else { continue }
            pending[form] = nil
            if let image {
                cache.insert(key, image)
                publish(form, key, image)
            }
        }
    }

    private func publish(_ form: WallpaperForm, _ key: WallpaperRenderKey, _ image: CGImage) {
        images[form] = image
        shown[form] = key
        if let wallpaper { Self.memory[wallpaper, default: [:]][form] = Shown(key: key, image: image) }
    }

    // MARK: Opening

    /// Before the editor's first frame: every form gets an image. This session's memory of the wallpaper shows at
    /// once (a stale one is refreshed by the 400 ms rule when the strip asks for its key); the rest come from the
    /// shared cache or render now, together. A render that fails shows the form's last image, or a CPU drawing of its
    /// colours, never nothing.
    func prepare(_ recipes: [WallpaperForm: WallpaperRecipe], palette: Palette?, points: CGSize) async {
        let remembered = wallpaper.flatMap { Self.memory[$0] } ?? [:]
        var missing: [(WallpaperForm, WallpaperRenderKey, WallpaperRecipe)] = []
        for form in WallpaperForm.allCases {
            if let m = remembered[form] {
                images[form] = m.image
                shown[form] = m.key
                continue
            }
            guard let recipe = recipes[form],
                  let key = WallpaperThumbnails.key(recipe, palette: palette, points: points) else { continue }
            if let image = cache.cached(key) {
                publish(form, key, image)
            } else {
                missing.append((form, key, recipe))
            }
        }
        // All at once: the GPU takes them one after the other, about 15 ms for the eleven.
        let render = self.render
        let running = missing.map { m in (m.0, Task { await render(m.1, .userInitiated) }) }
        var results: [WallpaperForm: CGImage] = [:]
        for (form, task) in running { if let image = await task.value { results[form] = image } }
        for (form, key, recipe) in missing {
            if let image = results[form] {
                cache.insert(key, image)
                publish(form, key, image)
            } else {
                // Not the form's picture: no key, so the strip renders it again when it asks.
                images[form] = cache.sameLook(key) ?? Self.cpuDrawing(recipe, palette: palette, size: key.size)
                shown[form] = nil
            }
        }
    }

    /// A drawing of the form's colours in order, made on the CPU: what a thumbnail shows when the GPU could not draw
    /// it. Always an image (grey when the colours cannot be read).
    nonisolated static func cpuDrawing(_ recipe: WallpaperRecipe, palette: Palette?, size: WallpaperSize) -> CGImage {
        let w = max(size.width, 1), h = max(size.height, 1)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        var colours: [CGColor] = []
        if let table = try? ToneTable(recipe: recipe, palette: palette) {
            colours = recipe.colourSequence(tones: table).map { slot in
                let c = table.resolve(slot.tone).linear
                func g(_ v: Double) -> CGFloat { CGFloat(v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055) }
                return CGColor(colorSpace: space, components: [g(c.r), g(c.g), g(c.b), 1])!
            }
        }
        if colours.isEmpty { colours = [CGColor(colorSpace: space, components: [0.5, 0.5, 0.5, 1])!] }
        if colours.count == 1 { colours.append(colours[0]) }
        let gradient = CGGradient(colorsSpace: space, colors: colours as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: w, y: h), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        return ctx.makeImage()!
    }
}

/// One form's strip thumbnail: the store's image for it, kept until its replacement is ready.
struct WallpaperStripThumbnail: View {
    let form: WallpaperForm
    let editor: WallpaperEditorModel
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        GeometryReader { geo in
            let key = editor.stripRecipe(form).flatMap {
                WallpaperThumbnails.key($0, palette: editor.palette, points: geo.size)
            }
            Group {
                if let image = editor.strip.images[form] {
                    Image(decorative: image, scale: KMetrics.Wallpaper.renderScale)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    KColor.well
                }
            }
            .onAppear {
                editor.strip.cache.stripPoints = geo.size
                if let key { editor.strip.want(form, key) }
            }
            .onChange(of: key) { _, key in if let key { editor.strip.want(form, key) } }
        }
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}
