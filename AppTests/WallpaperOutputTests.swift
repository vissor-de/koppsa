import AppKit
import Foundation
import ImageIO
import KoppsaColor
import KoppsaEngine
import KoppsaStore
import KoppsaWallpaper
import Testing
@testable import Koppsa

/// The desktop picture, faked: records every set, can refuse, and reads back the new picture only after `lag`
/// reads of each display (or never). The real desktop is never touched.
@MainActor final class FakeDesktop: DesktopPictureSetter {
    struct Refused: Error {}
    var refuse = false
    var lag = 0
    var never = false
    private(set) var sets: [(url: URL, screen: UInt32)] = []
    private var pending: [UInt32: URL] = [:]
    private var shown: [UInt32: URL] = [:]
    private(set) var reads: [UInt32: Int] = [:]

    func setDesktopImageURL(_ url: URL, for screen: UInt32) throws {
        if refuse { throw Refused() }
        sets.append((url, screen))
        pending[screen] = url
        reads[screen] = 0
    }

    func desktopImageURL(for screen: UInt32) -> URL? {
        reads[screen, default: 0] += 1
        if !never, let p = pending[screen], reads[screen, default: 0] > lag { shown[screen] = p }
        return shown[screen]
    }
}

/// Counts calls from any thread (the confirm loop's sleeps).
final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    var value: Int { lock.withLock { n } }
    func add() { lock.withLock { n += 1 } }
}

/// K4b: the output settings, the output menu's lists, the preview's shape and crops, Export and Export again, file
/// names and formats, Set as desktop and the errors (doc 10 5, 5.1, 5.2, 5.4; screens 86, 91, 35). Offscreen: the
/// folder chooser, the displays and the desktop picture are fakes; renders are flat images unless a test needs the
/// renderer.
@MainActor @Suite(.serialized) struct WallpaperOutputTests {
    typealias W = WallpaperTests

    static let retina = WallpaperScreen(id: 1, name: "Built-in Retina", pixels: WallpaperSize(width: 3456, height: 2234),
                                        isMain: true)
    static let studio = WallpaperScreen(id: 2, name: "Studio Display", pixels: WallpaperSize(width: 5120, height: 2880),
                                        isMain: false)
    static let screens = [retina, studio]

    /// A flat image of the size asked for, in the colour space asked for.
    static func flat(_ size: WallpaperSize, _ space: WallpaperColorSpace) throws -> CGImage {
        let cs = CGColorSpace(name: space.cgName)!
        let ctx = try #require(CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(colorSpace: cs, components: [0.8, 0.4, 0.2, 1])!)
        ctx.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        return try #require(ctx.makeImage())
    }

    /// What a test sees: the window's toasts, the folder chooser's calls, Show in Finder and the URLs opened.
    @MainActor final class Probe {
        var windowToasts: [(WallpaperToast, (() -> Void)?)] = []
        var toasts: [(WallpaperToast, (() -> Void)?)] = []
        var chooserCalls: [String] = []
        var revealed: [[URL]] = []
        var opened: [URL] = []
        var renders: [WallpaperSize] = []
        var present: WallpapersModel.Present { { [unowned self] t, a in toasts.append((t, a)) } }
    }

    struct Setup {
        let env: W.Env
        let model: WallpapersModel
        let editor: WallpaperEditorModel
        let desktop: FakeDesktop
        let probe: Probe
        let folder: URL
        let sleeps: Counter
        func cleanUp() {
            env.cleanUp()
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// A window with an editor on a new Mesh, the outputs faked; `memoryLimit` makes renders larger than it run
    /// out of memory.
    static func setup(display: WallpaperSize = WallpaperDisplay.drawn, memoryLimit: Int = .max) async throws -> Setup {
        let env = try await W.env()
        let model = env.model()
        let desktop = FakeDesktop()
        let probe = Probe()
        let sleeps = Counter()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("koppsa-k4b-\(UUID().uuidString)",
                                                                                   isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let o = model.outputs
        o.screens = { Self.screens }
        o.setter = desktop
        o.bookmarks = CountingBookmarks()
        o.defaults = env.defaults
        o.chooseFolder = { [probe] _, message in probe.chooserCalls.append(message); return folder }
        o.reveal = { [probe] in probe.revealed.append($0) }
        o.openURL = { [probe] in probe.opened.append($0) }
        o.sleep = { _ in sleeps.add() }
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        o.now = { clock += 1; return clock }
        let limit = memoryLimit
        o.render = { _, _, size, space in
            await MainActor.run { probe.renders.append(size) }
            if max(size.width, size.height) > limit {
                throw WallpaperError.outOfMemory(width: size.width, height: size.height)
            }
            return try await MainActor.run { try Self.flat(size, space) }
        }
        model.windowToast = { [probe] t, a in probe.windowToasts.append((t, a)) }
        let id = try await W.palette(env)
        let wallpaper = try #require(await model.create(form: .mesh, from: .yours(id)))
        await model.show(wallpaper, display: display)
        let editor = try #require(model.editor)
        editor.apply { $0.name = "Dawn" }
        return Setup(env: env, model: model, editor: editor, desktop: desktop, probe: probe, folder: folder,
                     sleeps: sleeps)
    }

    static func files(_ folder: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
    }

    /// Waits until nothing runs (an action started from a toast).
    /// Waits for the export or Set as desktop a button started: until one has run (its token moved) and none
    /// runs. Audit 6, S2: the work runs off the main actor, so it is waited for, not yielded to.
    static func settle(_ model: WallpapersModel) async {
        let token = model.runToken
        for _ in 0..<2000 {
            await Task.yield()
            if model.runToken != token, model.running == nil, model.busy == nil { break }
            try? await Task.sleep(for: .milliseconds(1))
        }
        for _ in 0..<50 { await Task.yield() }
    }

    // MARK: The document

    @Test func aNewWallpaperIsForTheMainDisplay() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let entry = try await s.env.wallpapers.load(s.editor.recipe.id)
        #expect(entry.document.output == WallpaperOutput(target: .display(id: 1), format: .png, showCrops: false))
        #expect(s.editor.output.target == .display(id: 1) && s.editor.screens == Self.screens)
    }

    @Test func outputChangesAutosaveAndAreNoHistoryStep() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        await s.editor.flush()
        let undoBefore = s.editor.canUndo
        s.editor.output.target = .preset(name: "ipad")
        s.editor.output.format = .heic
        s.editor.output.showCrops = true
        #expect(s.editor.canUndo == undoBefore)
        #expect(!s.editor.saved)
        #expect(await s.editor.flush() == nil)
        let stored = try await s.env.wallpapers.load(s.editor.recipe.id).document
        #expect(stored.output == WallpaperOutput(target: .preset(name: "ipad"), format: .heic, showCrops: true))
        #expect(stored.recipe == s.editor.recipe)
        // Undo steps the picture only: the output stays.
        s.editor.undo()
        #expect(s.editor.output.target == .preset(name: "ipad"))
    }

    // MARK: The output menu (86)

    @Test func theMenuListsThisMacsDisplaysThePresetsAndCustom() throws {
        let screens = Self.screens
        let fallback = WallpaperDisplay.drawn
        #expect(WallpaperOutputs.label(.display(id: 1), screens, fallback: fallback) == ("Built-in Retina", "3456 × 2234"))
        #expect(WallpaperOutputs.label(.display(id: 2), screens, fallback: fallback) == ("Studio Display", "5120 × 2880"))
        // A display no longer connected: the main one stands in.
        #expect(WallpaperOutputs.label(.display(id: 99), screens, fallback: fallback).name == "Built-in Retina")
        #expect(WallpaperOutputs.label(.allDisplays, screens, fallback: fallback) == ("All displays", "2 images"))
        #expect(WallpaperOutputs.images(.allDisplays, screens, fallback: fallback).map(\.size) == screens.map(\.pixels))
        #expect(WallpaperOutputs.previewSize(.allDisplays, screens, fallback: fallback) == Self.retina.pixels)
        #expect(WallpaperOutputs.sizeLine(.preset(name: "iphone"), screens, fallback: fallback) == "iPhone Pro Max · 1320 × 2868")
        // The common sizes, in order.
        let presets = WallpaperPreset.all.map { "\($0.name) \($0.size.width)x\($0.size.height)" }
        #expect(presets == ["8K 7680x4320", "6K 6016x3384", "5K 5120x2880", "4K 3840x2160", "MacBook Air 13 2560x1664",
                            "MacBook Pro 14 3024x1964", "MacBook Pro 16 3456x2234", "iPhone Pro Max 1320x2868",
                            "iPhone 1179x2556", "iPad 2064x2752"])
        #expect(Set(WallpaperPreset.all.map(\.id)).count == WallpaperPreset.all.count)
        // Custom: 16 to 8192 a side.
        #expect(WallpaperOutputs.custom(width: "16", height: "8192") == .custom(width: 16, height: 8192))
        #expect(WallpaperOutputs.custom(width: " 640 ", height: "480") == .custom(width: 640, height: 480))
        for (w, h) in [("15", "100"), ("100", "8193"), ("0", "0"), ("abc", "100"), ("", "100"), ("-20", "100")] {
            #expect(WallpaperOutputs.custom(width: w, height: h) == nil, "\(w) x \(h)")
        }
        #expect(WallpaperOutputs.label(.custom(width: 640, height: 480), screens, fallback: fallback) == ("Custom", "640 × 480"))
    }

    @Test func theDisplaysComeFromTheInjectedList() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        s.editor.output.target = .display(id: 2)
        #expect(s.editor.outputSize == Self.studio.pixels)
        #expect(s.editor.outputLabel == ("Studio Display", "5120 × 2880"))
    }

    // MARK: The preview's shape and the crops (91)

    @Test func aPortraitOutputShowsTheSquareAndTheCropsAreFramed() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        // The main display alone: the preview is the output.
        #expect(s.editor.canvas.isPlain && s.editor.canvasPixels == Self.retina.pixels)
        // A portrait output: the whole working square, the output's crop bright in its middle.
        s.editor.output.target = .preset(name: "iphone")
        let c = s.editor.canvas
        #expect(!c.isPlain && c.extent == CGSize(width: 1, height: 1))
        #expect(abs(c.target.height - 1) < 1e-12 && abs(c.target.width - 1320.0 / 2868) < 1e-12)
        #expect(abs(c.target.midX - 0.5) < 1e-12)
        #expect(s.editor.canvasPixels == WallpaperSize(width: 2868, height: 2868))
        let map = try #require(s.editor.viewMap(CGSize(width: 470, height: 470)))
        // In screen 91's 470 square, the crop is 214 by 468 and 128 from the left.
        let r = c.viewRect(c.target, in: CGSize(width: 470, height: 470))
        #expect(abs(r.width - 216.3) < 1 && abs(r.minX - 126.8) < 1)
        _ = map
        // Show crop: the other displays as frames, all cut from the centre.
        s.editor.output.showCrops = true
        let shown = s.editor.canvas
        #expect(shown.others.map(\.name) == ["Built-in Retina", "Studio Display"])
        for crop in shown.others {
            #expect(abs(crop.rect.width - 1) < 1e-12 && abs(crop.rect.midY - 0.5) < 1e-12)
        }
        // A landscape display with crops: the canvas is the tallest of them, the output's own frame not repeated.
        s.editor.output.target = .display(id: 2)
        let wide = s.editor.canvas
        #expect(wide.others.map(\.name) == ["Built-in Retina"])
        #expect(abs(wide.extent.height - 2234.0 / 3456) < 1e-12 && wide.extent.width == 1)
    }

    @Test func handlesMapOverTheWholeCanvas() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        s.editor.output.target = .preset(name: "iphone")
        let size = CGSize(width: 470, height: 470)
        let ctx = try #require(s.editor.handleContext(size))
        // Mesh points sit everywhere in the square; the handles map over the whole canvas.
        let handles = try #require(s.editor.handles)
        let drawing = handles.drawing(ctx)
        #expect(!drawing.handles.isEmpty)
        let c = s.editor.canvas
        let bright = c.viewRect(c.target, in: size)
        #expect(bright.width < size.width && bright.height <= size.height)
    }

    // MARK: Linear default (Part 0)

    @Test func theLinearDefaultsHandlesAreAllFullAt1440By900() async throws {
        let s = try await Self.setup(display: WallpaperSize(width: 1440, height: 900))
        defer { s.cleanUp() }
        s.model.outputs.screens = { [] }
        s.editor.screens = []
        s.editor.switchForm(.linear)
        let size = CGSize(width: 1440, height: 900)
        let ctx = try #require(s.editor.handleContext(size))
        let drawing = try #require(s.editor.handles).drawing(ctx).fitted(to: size)
        #expect(drawing.handles.count >= 2)
        for h in drawing.handles {
            #expect(!h.onEdge && CGRect(origin: .zero, size: size).insetBy(dx: 8, dy: 8).contains(h.centre), "\(h.element)")
        }
        for k in drawing.knobs { #expect(!k.onEdge, "\(k.knob)") }
    }

    // MARK: Names (doc 10 5.2)

    @Test func namesReplaceForbiddenCharactersAndNumberFreshFiles() throws {
        let size = WallpaperSize(width: 3456, height: 2234)
        #expect(WallpaperFileNames.name("Fuji dawn mesh", display: nil, size: size, format: .png) == "Fuji dawn mesh 3456x2234.png")
        #expect(WallpaperFileNames.name("a/b:c", display: nil, size: size, format: .heic) == "a b c 3456x2234.heic")
        #expect(WallpaperFileNames.name("Dawn", display: "Studio Display", size: size, format: .jpeg)
                == "Dawn, Studio Display 3456x2234.jpg")
        #expect(WallpaperFileNames.name("x\u{0}y", display: "LG: 4K", size: size, format: .png) == "x y, LG  4K 3456x2234.png")
        #expect(WallpaperFileNames.numbered("Dawn 10x10.png", 2) == "Dawn 10x10 2.png")
        // Replace only a file whose hash is recorded for this wallpaper; otherwise " 2", " 3".
        let mine = Data("mine".utf8), theirs = Data("theirs".utf8)
        let recorded: Set<String> = [WallpaperFileNames.sha256(mine)]
        #expect(WallpaperFileNames.resolve("D.png", existing: { _ in nil }, recorded: recorded) == "D.png")
        #expect(WallpaperFileNames.resolve("D.png", existing: { $0 == "D.png" ? mine : nil }, recorded: recorded) == "D.png")
        #expect(WallpaperFileNames.resolve("D.png", existing: { $0 == "D.png" ? theirs : nil }, recorded: recorded) == "D 2.png")
        #expect(WallpaperFileNames.resolve("D.png", existing: { ["D.png", "D 2.png"].contains($0) ? theirs : nil },
                                           recorded: recorded) == "D 3.png")
        #expect(WallpaperFileNames.sha256(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    // MARK: Export

    @Test func theFirstExportAsksForAFolderAndLaterOnesUseIt() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        #expect(!s.model.canExportAgain(id))
        // Export again before any export does nothing and never asks.
        await s.model.export(id, again: true, present: s.probe.present)
        #expect(s.probe.chooserCalls.isEmpty && Self.files(s.folder).isEmpty)
        await s.model.export(id, present: s.probe.present)
        #expect(s.probe.chooserCalls == [WallpaperOutputService.folderMessage])
        #expect(s.probe.chooserCalls.first == "Choose where Koppsa saves wallpapers. A folder like Pictures/Koppsa Wallpapers works well.")
        #expect(Self.files(s.folder) == ["Dawn 3456x2234.png"])
        #expect(s.probe.renders == [Self.retina.pixels])
        // The folder is kept app-wide and in the wallpaper.
        #expect(s.env.defaults.data(forKey: "wallpaperExportFolder") != nil)
        #expect(s.editor.exportRecord.lastFolderBookmark != nil && s.editor.exportRecord.files.map(\.name) == ["Dawn 3456x2234.png"])
        #expect(s.model.canExportAgain(id))
        // The window's info toast, with Show in Finder.
        let (toast, action) = try #require(s.probe.windowToasts.last)
        #expect(toast.title == "Saved 1 image to \(s.folder.lastPathComponent)" && toast.button == "Show in Finder")
        action?()
        #expect(s.probe.revealed == [[s.folder.appendingPathComponent("Dawn 3456x2234.png")]])
        // Export again: no question; the same file is replaced (its hash is recorded).
        await s.model.export(id, again: true, present: s.probe.present)
        #expect(s.probe.chooserCalls.count == 1 && Self.files(s.folder) == ["Dawn 3456x2234.png"])
        // Someone else's file under the next name stays; the export takes " 2".
        s.editor.output.target = .custom(width: 640, height: 400)
        try Data("not koppsa".utf8).write(to: s.folder.appendingPathComponent("Dawn 640x400.png"))
        await s.model.export(id, present: s.probe.present)
        #expect(Self.files(s.folder) == ["Dawn 3456x2234.png", "Dawn 640x400 2.png", "Dawn 640x400.png"])
        #expect(try Data(contentsOf: s.folder.appendingPathComponent("Dawn 640x400.png")) == Data("not koppsa".utf8))
        #expect(s.probe.chooserCalls.count == 1)
        // All displays: one file per display, each at its own size.
        s.editor.output.target = .allDisplays
        await s.model.export(id, present: s.probe.present)
        #expect(Self.files(s.folder).contains("Dawn, Built-in Retina 3456x2234.png"))
        #expect(Self.files(s.folder).contains("Dawn, Studio Display 5120x2880.png"))
        #expect(s.probe.windowToasts.last?.0.title == "Saved 2 images to \(s.folder.lastPathComponent)")
        // The record is autosaved with the wallpaper.
        await s.editor.flush()
        let stored = try await s.env.wallpapers.load(id).document
        #expect(stored.export.files.count == 4 && stored.export.lastFolderBookmark != nil)
        #expect(WallpaperOutputs.lastExport(stored.export) == "5120 × 2880 PNG" || WallpaperOutputs.lastExport(stored.export) == "3456 × 2234 PNG")
    }

    @Test func formatsDecodeWithTheirSizeProfileAndTitle() async throws {
        let renderer = try WallpaperRenderer.shared()
        let recipe = try WallpaperRecipe.makeDefault(form: .linear, palette: Fixtures.fujiDawn, seed: 3)
        for space in [WallpaperColorSpace.sRGB, .displayP3] {
            let image = try await renderer.render(recipe: recipe, palette: Fixtures.fujiDawn,
                                                  size: WallpaperSize(width: 64, height: 40), colorSpace: space)
            for format in WallpaperFormat.allCases {
                let data = try WallpaperImageFile.data(image, format: format, title: "Fuji: dawn")
                let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
                #expect(CGImageSourceGetType(source) as String? == WallpaperImageFile.type(format).identifier)
                let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
                #expect(props[kCGImagePropertyPixelWidth] as? Int == 64 && props[kCGImagePropertyPixelHeight] as? Int == 40)
                let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
                let name = decoded.colorSpace?.name as String?
                #expect(name == (space == .sRGB ? CGColorSpace.sRGB : CGColorSpace.displayP3) as String, "\(format) \(space)")
                switch format {
                case .png:
                    let png = props[kCGImagePropertyPNGDictionary] as? [CFString: Any]
                    let title = png?[kCGImagePropertyPNGTitle] as? String
                    #expect(title == "Fuji: dawn")
                case .heic, .jpeg:
                    let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
                    let iptc = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any]
                    let description = tiff?[kCGImagePropertyTIFFImageDescription] as? String
                    let objectName = iptc?[kCGImagePropertyIPTCObjectName] as? String
                    #expect(description == "Fuji: dawn", "\(format)")
                    #expect(objectName == "Fuji: dawn", "\(format)")
                    // Nothing else: no GPS fields.
                    let gps = props[kCGImagePropertyGPSDictionary]
                    #expect(gps == nil)
                }
            }
        }
    }

    @Test func displayP3OnlyWhenTheGamutIsP3AndATonesOutsideSRGB() throws {
        let fuji = Fixtures.fujiDawn
        let wideTones = fuji.tones.map { t -> Tone in
            guard t.name == "Sunrise" else { return t }
            return Tone(id: t.id, color: OKLCH(L: 0.64, C: 0.285, h: 29), name: t.name, weight: t.weight,
                        salience: t.salience, role: t.role, locked: t.locked, origin: t.origin)
        }
        let wide = try Palette(id: fuji.id, name: "Wide", tones: wideTones, source: fuji.source)
        let narrow = ToneTable(palette: fuji), wideTable = ToneTable(palette: wide)
        #expect(WallpaperExportColour.space(workingGamut: .displayP3, table: wideTable) == .displayP3)
        #expect(WallpaperExportColour.space(workingGamut: .sRGB, table: wideTable) == .sRGB)
        #expect(WallpaperExportColour.space(workingGamut: .displayP3, table: narrow) == .sRGB)
        #expect(WallpaperExportColour.space(workingGamut: .sRGB, table: narrow) == .sRGB)
        #expect(WallpaperExportColour.space(workingGamut: .displayP3, table: nil) == .sRGB)
    }

    // MARK: Set as desktop

    @Test func setAsDesktopRendersEachDisplayAtItsSizeAndConfirms() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        s.desktop.lag = 3
        await s.model.setDesktop(id, present: s.probe.present)
        #expect(s.probe.renders == [Self.retina.pixels, Self.studio.pixels])
        #expect(s.desktop.sets.map(\.screen) == [1, 2])
        let folder = s.model.outputs.desktopFolder(id)
        #expect(folder.path.hasPrefix(s.env.wallpapers.folder.path))
        for (url, screen) in s.desktop.sets {
            #expect(url.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL)
            #expect(url.pathExtension == "png")
            let source = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
            let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            let want = screen == 1 ? Self.retina.pixels : Self.studio.pixels
            #expect(props[kCGImagePropertyPixelWidth] as? Int == want.width && props[kCGImagePropertyPixelHeight] as? Int == want.height)
            #expect(url.lastPathComponent.hasPrefix(screen == 1 ? "Built-in Retina " : "Studio Display "))
        }
        // The read-back lagged 3 reads: confirmed after 3 waits of 50 ms, not 5 s.
        #expect(s.sleeps.value == 3)
        // The toast as 86, with Show in Finder.
        let (toast, action) = try #require(s.probe.toasts.last)
        #expect(toast == WallpaperToast(kind: .done, title: "Set as desktop on 2 displays",
                                        detail: "3456 × 2234 · 5120 × 2880", button: "Show in Finder"))
        action?()
        #expect(s.probe.revealed.last == s.desktop.sets.map(\.url))
        // Recorded in the wallpaper; home's Desktop row reads it.
        #expect(s.editor.desktopRecord.displays == ["Built-in Retina", "Studio Display"] && s.editor.desktopRecord.lastSet != nil)
        #expect(WallpaperOutputs.desktopLine(s.editor.desktopRecord) == "2 displays")
        #expect(WallpaperOutputs.desktopLine(WallpaperDesktopRecord()) == "Not yet")
        // Only this display.
        await s.model.setDesktop(id, only: 2, present: s.probe.present)
        #expect(s.desktop.sets.last?.screen == 2 && s.probe.toasts.last?.0.title == "Set as desktop on 1 display")
    }

    @Test func aReadBackThatNeverComesCountsAsDoneAfterFiveSeconds() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        s.desktop.never = true
        await s.model.setDesktop(s.editor.recipe.id, present: s.probe.present)
        #expect(s.sleeps.value == 100)
        #expect(s.probe.toasts.last?.0.title == "Set as desktop on 2 displays")
    }

    @Test func setAsDesktopKeepsTheNewestThreePerDisplay() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        for _ in 0..<5 { await s.model.setDesktop(id, present: s.probe.present) }
        let names = Self.files(s.model.outputs.desktopFolder(id))
        #expect(names.filter { $0.hasPrefix("Built-in Retina ") }.count == 3)
        #expect(names.filter { $0.hasPrefix("Studio Display ") }.count == 3)
        // The ones kept are the newest: the last set is among them.
        let last = try #require(s.desktop.sets.last?.url.lastPathComponent)
        #expect(names.contains(last))
        let first = try #require(s.desktop.sets.first?.url.lastPathComponent)
        #expect(!names.contains(first))
    }

    @Test func aRefusedSetSaysSoAndKeepsTheImage() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        s.desktop.refuse = true
        let id = s.editor.recipe.id
        await s.model.setDesktop(id, present: s.probe.present)
        let (toast, action) = try #require(s.probe.toasts.last)
        #expect(toast == WallpaperToast(kind: .problem, title: "Couldn’t set the desktop picture", button: "Open Desktop settings"))
        action?()
        #expect(s.probe.opened == [URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension")!])
        #expect(!Self.files(s.model.outputs.desktopFolder(id)).isEmpty)
        #expect(s.editor.desktopRecord.lastSet == nil)
    }

    @Test func outsideTheAppTheDesktopIsNeverTouched() async throws {
        let env = try await W.env()
        defer { env.cleanUp() }
        let model = env.model()
        #expect(model.outputs.setter is RefusingDesktopSetter)
        #expect(model.outputs.screens().isEmpty)
        #expect(model.outputs.chooseFolder(nil, "") == nil)
    }

    // MARK: Errors (doc 10 5.4)

    @Test func anUnwritableFolderShowsScreen35sPatternAndChoosesAnother() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        // The folder was moved: its bookmark no longer resolves to a folder.
        s.editor.exportRecord = WallpaperExportRecord(lastFolderBookmark: Data("ok:/nonexistent-\(UUID().uuidString)".utf8),
                                                      lastFolderPath: "/Users/me/Pictures/Gone")
        await s.model.export(id, present: s.probe.present)
        let error = try #require(s.model.folderError)
        #expect(error.title == "Koppsa can’t write to this folder")
        #expect(error.subtitle == "Nothing was written. 0 of 1 image.")
        #expect(!error.denied && error.body == PaletteSession.folderAccessRanOut)
        #expect(Self.files(s.folder).isEmpty && s.probe.chooserCalls.isEmpty)
        // Choose another folder: the chooser, then the export.
        s.model.chooseAnotherFolder()
        await Self.settle(s.model)
        #expect(s.model.folderError == nil && s.probe.chooserCalls.count == 1)
        #expect(Self.files(s.folder) == ["Dawn 3456x2234.png"])
        // A folder macOS will not let Koppsa write to.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: s.folder.path)
        s.editor.output.target = .preset(name: "4k")
        await s.model.export(id, present: s.probe.present)
        let denied = try #require(s.model.folderError)
        #expect(denied.denied && denied.body == PaletteSession.folderWriteDenied)
        s.model.closeFolderError()
        #expect(s.model.folderError == nil)
    }

    @Test func aSizeTooLargeOffersTheLargestThatRendered() async throws {
        let s = try await Self.setup(memoryLimit: 2048)
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        s.editor.exportRecord = WallpaperExportRecord(lastFolderBookmark: Data("ok:\(s.folder.path)".utf8),
                                                      lastFolderPath: s.folder.path)
        s.editor.output.target = .custom(width: 8192, height: 8192)
        await s.model.export(id, present: s.probe.present)
        // 8192 failed, then 4096; 2048 rendered.
        #expect(s.probe.renders == [8192, 4096, 2048].map { WallpaperSize(width: $0, height: $0) })
        let (toast, action) = try #require(s.probe.toasts.last)
        #expect(toast == WallpaperToast(kind: .problem, title: "That size is too large for this Mac right now",
                                        button: "Use 2048 × 2048"))
        #expect(Self.files(s.folder).isEmpty)
        action?()
        await Self.settle(s.model)
        #expect(s.editor.output.target == .custom(width: 2048, height: 2048))
        #expect(Self.files(s.folder) == ["Dawn 2048x2048.png"])
    }

    @Test func theFallbackNeverGoesBelow1024() async throws {
        let s = try await Self.setup(memoryLimit: 100)
        defer { s.cleanUp() }
        let id = s.editor.recipe.id
        s.editor.exportRecord = WallpaperExportRecord(lastFolderBookmark: Data("ok:\(s.folder.path)".utf8),
                                                      lastFolderPath: s.folder.path)
        s.editor.output.target = .custom(width: 4096, height: 2048)
        await s.model.export(id, present: s.probe.present)
        #expect(s.probe.renders == [WallpaperSize(width: 4096, height: 2048), WallpaperSize(width: 2048, height: 1024),
                                    WallpaperSize(width: 1024, height: 512)])
        #expect(s.probe.toasts.last?.0 == WallpaperToast(kind: .problem, title: "That size is too large for this Mac right now"))
    }

    // MARK: Commands

    @Test func exportAgainIsOffUntilTheFirstExport() async throws {
        let s = try await Self.setup()
        defer { s.cleanUp() }
        let session = PaletteSession()
        session.wallpapersModel = s.model
        session.destination = .wallpaper(s.editor.recipe.id)
        let state = CommandState(session: session)
        #expect(!state.isEnabled(.exportAgain) && state.isEnabled(.exportWallpaper))
        #expect(Shortcuts.command(in: .wallpaper, characters: "e", modifiers: .command) == .exportWallpaper)
        await s.model.export(s.editor.recipe.id, present: s.probe.present)
        #expect(CommandState(session: session).isEnabled(.exportAgain))
    }
}
