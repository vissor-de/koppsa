import AppKit
import CryptoKit
import Foundation
import KoppsaColor
import KoppsaStore
import KoppsaWallpaper

// K4b: what a wallpaper is rendered at (doc 10 5; screens 86 and 91): this Mac's displays, the common sizes and a
// custom size; the preview's shape and the crops of the other sizes; and the export's file names.

/// One display of this Mac: its CoreGraphics id, its name and the pixel size of its current mode.
struct WallpaperScreen: Hashable, Sendable, Identifiable {
    let id: UInt32
    let name: String
    let pixels: WallpaperSize
    let isMain: Bool
}

enum WallpaperScreens {
    /// The connected displays, the main one first: NSScreen's localizedName and CGDisplayModeGetPixelWidth and
    /// Height of the current mode.
    @MainActor static func current() -> [WallpaperScreen] {
        let main = CGMainDisplayID()
        let screens = NSScreen.screens.compactMap { screen -> WallpaperScreen? in
            guard let id = displayID(screen) else { return nil }
            let size: WallpaperSize
            if let mode = CGDisplayCopyDisplayMode(id) {
                size = WallpaperSize(width: mode.pixelWidth, height: mode.pixelHeight)
            } else {
                let scale = screen.backingScaleFactor
                size = WallpaperSize(width: Int((screen.frame.width * scale).rounded()),
                                     height: Int((screen.frame.height * scale).rounded()))
            }
            return WallpaperScreen(id: id, name: screen.localizedName, pixels: size, isMain: id == main)
        }
        return screens.filter(\.isMain) + screens.filter { !$0.isMain }
    }

    /// The desktop picture of every screen now (K5: a purge keeps the images a display shows). Reads only.
    @MainActor static func desktopImages() -> Set<URL> {
        Set(NSScreen.screens.compactMap { NSWorkspace.shared.desktopImageURL(for: $0) })
    }

    /// A screen's CoreGraphics display id.
    static func displayID(_ screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

/// A common size of the output menu (doc 10 5).
struct WallpaperPreset: Hashable, Sendable, Identifiable {
    /// Stored in the document as `preset(name:)`.
    let id: String
    let name: String
    let size: WallpaperSize

    static let all: [WallpaperPreset] = [
        .init(id: "8k", name: "8K", size: .init(width: 7680, height: 4320)),
        .init(id: "6k", name: "6K", size: .init(width: 6016, height: 3384)),
        .init(id: "5k", name: "5K", size: .init(width: 5120, height: 2880)),
        .init(id: "4k", name: "4K", size: .init(width: 3840, height: 2160)),
        .init(id: "macbook-air-13", name: "MacBook Air 13", size: .init(width: 2560, height: 1664)),
        .init(id: "macbook-pro-14", name: "MacBook Pro 14", size: .init(width: 3024, height: 1964)),
        .init(id: "macbook-pro-16", name: "MacBook Pro 16", size: .init(width: 3456, height: 2234)),
        .init(id: "iphone", name: "iPhone Pro Max", size: .init(width: 1320, height: 2868)),
        .init(id: "iphone-1179", name: "iPhone", size: .init(width: 1179, height: 2556)),
        .init(id: "ipad", name: "iPad", size: .init(width: 2064, height: 2752)),
    ]

    static func named(_ id: String) -> WallpaperPreset? { all.first { $0.id == id } }
}

/// One image an output makes: its name for files and labels, its pixel size, and the display it is for.
struct WallpaperOutputImage: Hashable, Sendable {
    let name: String
    let size: WallpaperSize
    let screen: WallpaperScreen?
}

/// Targets resolved against this Mac's displays.
enum WallpaperOutputs {
    /// Custom sizes: 16 to 8192 on either side.
    static let customRange = WallpaperSize.sideRange

    /// The display a target names, or the main display when it is not connected; nil without displays.
    static func screen(_ target: WallpaperTarget, _ screens: [WallpaperScreen]) -> WallpaperScreen? {
        if case .display(let id) = target, let s = screens.first(where: { $0.id == id }) { return s }
        return screens.first(where: \.isMain) ?? screens.first
    }

    /// The images a target makes: one, or one per display for All displays. `fallback` stands in for the main
    /// display when there is none (a test host).
    static func images(_ target: WallpaperTarget, _ screens: [WallpaperScreen], fallback: WallpaperSize) -> [WallpaperOutputImage] {
        switch target {
        case .display:
            let s = screen(target, screens)
            return [WallpaperOutputImage(name: s?.name ?? "Display", size: s?.pixels ?? fallback, screen: s)]
        case .allDisplays:
            guard !screens.isEmpty else { return [WallpaperOutputImage(name: "Display", size: fallback, screen: nil)] }
            return screens.map { WallpaperOutputImage(name: $0.name, size: $0.pixels, screen: $0) }
        case .preset(let id):
            let p = WallpaperPreset.named(id)
            return [WallpaperOutputImage(name: p?.name ?? "Custom", size: p?.size ?? fallback, screen: nil)]
        case .custom(let w, let h):
            return [WallpaperOutputImage(name: "Custom", size: WallpaperSize(width: w, height: h), screen: nil)]
        }
    }

    /// The size the preview takes its shape from (All displays: the main display's).
    static func previewSize(_ target: WallpaperTarget, _ screens: [WallpaperScreen], fallback: WallpaperSize) -> WallpaperSize {
        if case .allDisplays = target { return screen(.allDisplays, screens)?.pixels ?? fallback }
        return images(target, screens, fallback: fallback)[0].size
    }

    /// The header button's label (screens 86, 91): a name and the size, or "All displays" and "2 images".
    static func label(_ target: WallpaperTarget, _ screens: [WallpaperScreen], fallback: WallpaperSize) -> (name: String, detail: String) {
        if case .allDisplays = target {
            let n = max(screens.count, 1)
            return ("All displays", "\(n) \(n == 1 ? "image" : "images")")
        }
        let image = images(target, screens, fallback: fallback)[0]
        return (image.name, WallpaperDisplay.label(image.size))
    }

    /// The inspector's Size row (screen 91): "iPhone Pro Max · 1320 × 2868".
    static func sizeLine(_ target: WallpaperTarget, _ screens: [WallpaperScreen], fallback: WallpaperSize) -> String {
        let l = label(target, screens, fallback: fallback)
        return "\(l.name) · \(l.detail)"
    }

    /// Home's Last export (screen 85): "3456 × 2234 PNG", from the newest file's name; "Not yet" before one.
    static func lastExport(_ record: WallpaperExportRecord) -> String {
        guard let file = record.files.max(by: { $0.date < $1.date }) else { return "Not yet" }
        let pattern = #"(\d+)x(\d+)(?: \d+)?\.(\w+)$"#
        guard let m = file.name.range(of: pattern, options: .regularExpression) else { return "Exported" }
        let tail = String(file.name[m])
        let parts = tail.split(whereSeparator: { "x .".contains($0) })
        guard parts.count >= 3, let w = Int(parts[0]), let h = Int(parts[1]) else { return "Exported" }
        let format = WallpaperFormat.allCases.first { $0.fileExtension == String(parts.last!).lowercased() }
        return "\(WallpaperDisplay.label(WallpaperSize(width: w, height: h))) \(format?.title ?? String(parts.last!).uppercased())"
    }

    /// Home's Desktop (screen 85): "2 displays"; "Not yet" before one.
    static func desktopLine(_ record: WallpaperDesktopRecord) -> String {
        guard record.lastSet != nil, !record.displays.isEmpty else { return "Not yet" }
        let n = record.displays.count
        return "\(n) \(n == 1 ? "display" : "displays")"
    }

    /// A custom size typed into the menu, or nil when either side is outside 16 to 8192 or not a number.
    static func custom(width: String, height: String) -> WallpaperTarget? {
        guard let w = Int(width.trimmingCharacters(in: .whitespaces)), let h = Int(height.trimmingCharacters(in: .whitespaces)),
              customRange.contains(w), customRange.contains(h) else { return nil }
        return .custom(width: w, height: h)
    }
}

// MARK: The preview's shape and the crops (screen 91)

/// What the preview shows (doc 10 5.1): the canvas (the chosen output's shape; a portrait output and the crops of
/// other sizes widen it to the part of the working square they need, dimmed around the output), the output's own
/// crop, and the other displays' crops. Rectangles are in display units: the working square's side is 1, centred.
struct WallpaperCanvas: Hashable, Sendable {
    struct Crop: Hashable, Sendable {
        let name: String
        let size: WallpaperSize
        let rect: CGRect
    }

    /// The canvas, in display units, centred on the square's centre.
    let extent: CGSize
    /// The output's crop.
    let target: CGRect
    /// The other displays' crops, drawn as dashed frames.
    let others: [Crop]

    /// An output's crop: its long side is the square's side, centred (doc 10 5.1).
    static func crop(_ size: WallpaperSize) -> CGRect {
        let long = Double(max(size.width, size.height, 1))
        let w = Double(size.width) / long, h = Double(size.height) / long
        return CGRect(x: 0.5 - w / 2, y: 0.5 - h / 2, width: w, height: h)
    }

    init(output: WallpaperSize, others: [(name: String, size: WallpaperSize)]) {
        target = Self.crop(output)
        self.others = others.map { Crop(name: $0.name, size: $0.size, rect: Self.crop($0.size)) }
        var union = target
        // A portrait output shows the rest of the working square dimmed around it.
        if output.height > output.width { union = union.union(CGRect(x: 0, y: 0, width: 1, height: 1)) }
        for c in self.others { union = union.union(c.rect) }
        extent = union.size
    }

    /// The output's crop in a render of the canvas at `size` pixels (K5: the falloff is measured on it), centred, its
    /// margins whole pixels; nil when the output fills the canvas.
    func frame(in size: WallpaperSize) -> WallpaperSize? {
        guard !isPlain else { return nil }
        func side(_ share: Double, _ total: Int) -> Int {
            var n = min(total, max(1, Int((share * Double(total)).rounded())))
            if (total - n) % 2 != 0 { n += n < total ? 1 : -1 }
            return n
        }
        return WallpaperSize(width: side(target.width / extent.width, size.width),
                             height: side(target.height / extent.height, size.height))
    }

    /// The output alone fills the preview: nothing dimmed, no frames.
    var isPlain: Bool { others.isEmpty && abs(extent.width - target.width) < 1e-9 && abs(extent.height - target.height) < 1e-9 }

    /// The canvas's own pixel shape for the render: its aspect at the output's long side.
    func renderAspect(long: Int) -> WallpaperSize {
        let k = Double(long) / max(extent.width, extent.height)
        return WallpaperSize(width: max(1, Int((extent.width * k).rounded())), height: max(1, Int((extent.height * k).rounded())))
    }

    /// A rectangle in display units placed in a view of `view` points showing the canvas.
    func viewRect(_ r: CGRect, in view: CGSize) -> CGRect {
        let k = view.width / extent.width
        let ox = 0.5 - extent.width / 2, oy = 0.5 - extent.height / 2
        return CGRect(x: (r.minX - ox) * k, y: (r.minY - oy) * k, width: r.width * k, height: r.height * k)
    }

    /// The canvas for an output and, when the crops are shown, this Mac's other displays.
    static func make(output: WallpaperOutput, screens: [WallpaperScreen], fallback: WallpaperSize) -> WallpaperCanvas {
        let size = WallpaperOutputs.previewSize(output.target, screens, fallback: fallback)
        guard output.showCrops else { return WallpaperCanvas(output: size, others: []) }
        let mine: UInt32? = {
            if case .display = output.target { return WallpaperOutputs.screen(output.target, screens)?.id }
            return nil
        }()
        let others = screens.filter { $0.id != mine }.map { (name: $0.name, size: $0.pixels) }
        return WallpaperCanvas(output: size, others: others)
    }
}

// MARK: Colour (doc 10 5)

enum WallpaperExportColour {
    /// Display P3 only when Settings > Colour > Working gamut is Display P3 and the palette has a tone outside sRGB.
    static func space(workingGamut: Gamut, table: ToneTable?) -> WallpaperColorSpace {
        workingGamut == .displayP3 && (table?.hasWideTones ?? false) ? .displayP3 : .sRGB
    }
}

// MARK: File names (doc 10 5.2)

enum WallpaperFileNames {
    /// "<name> <W>x<H>.<ext>"; for All displays "<name>, <display> <W>x<H>.<ext>". Characters macOS forbids in a
    /// file name (/ and :, and control characters) become a space.
    static func name(_ wallpaper: String, display: String?, size: WallpaperSize, format: WallpaperFormat) -> String {
        let base = clean(wallpaper).isEmpty ? "Wallpaper" : clean(wallpaper)
        let middle = display.map { ", " + clean($0) } ?? ""
        return "\(base)\(middle) \(size.width)x\(size.height).\(format.fileExtension)"
    }

    static func clean(_ s: String) -> String {
        let mapped = s.unicodeScalars.map { c -> Character in
            c == "/" || c == ":" || CharacterSet.controlCharacters.contains(c) ? " " : Character(c)
        }
        return String(mapped).trimmingCharacters(in: .whitespaces)
    }

    /// "<stem> 2.<ext>", "<stem> 3.<ext>", …
    static func numbered(_ name: String, _ n: Int) -> String {
        let ext = (name as NSString).pathExtension, stem = (name as NSString).deletingPathExtension
        return ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)"
    }

    /// The name to write under: the name itself when free, or when the file there is one Koppsa wrote for this
    /// wallpaper (its hash is recorded: replace it); otherwise " 2", " 3" and so on by the same rule.
    static func resolve(_ name: String, existing: (String) -> Data?, recorded: Set<String>) -> String {
        var n = 1
        while true {
            let candidate = n == 1 ? name : numbered(name, n)
            guard let data = existing(candidate) else { return candidate }
            if recorded.contains(sha256(data)) { return candidate }
            n += 1
        }
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
