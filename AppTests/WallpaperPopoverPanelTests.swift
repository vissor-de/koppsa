import AppKit
import Foundation
import KoppsaEngine
import KoppsaStore
import KoppsaTokens
import KoppsaWallpaper
import SwiftUI
import Testing
@testable import Koppsa

/// The wallpaper popovers' floating panel: where it goes (a pure function of the anchor, the panel's size and the
/// screens) and what closes it (`WallpaperPopoverCenter`). Logic and source tests only: no panel or window is
/// opened, nothing is drawn, and the desktop picture is never touched.
@MainActor @Suite(.serialized) struct WallpaperPopoverPanelTests {
    typealias P = WallpaperPopoverPlacement
    typealias M = KMetrics.Wallpaper

    // Screens, in AppKit's space (y up, the main screen's origin at 0, 0).
    /// A laptop: the menu bar on top, the Dock hidden.
    static let laptop = (frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                         visible: CGRect(x: 0, y: 0, width: 1512, height: 949))
    /// A display to the right and lower: its menu bar on top and the Dock on its left.
    static let display = (frame: CGRect(x: 1512, y: -300, width: 2560, height: 1440),
                          visible: CGRect(x: 1592, y: -300, width: 2480, height: 1415))
    /// A small screen above the laptop: the Dock at the bottom.
    static let small = (frame: CGRect(x: 200, y: 982, width: 1024, height: 768),
                        visible: CGRect(x: 200, y: 1052, width: 1024, height: 673))

    /// Today's specs, from the views that open them.
    static let specs: [(String, P.Spec)] = [
        ("stops bar picker", WallpaperStopsBar.pickerSpec),
        ("preview picker", WallpaperPreview.pickerSpec(onElement: true)),
        ("picker without a handle", WallpaperPreview.pickerSpec(onElement: false)),
        ("menu", P.menu),
        ("palette menu", WallpaperPaletteMenu.spec),
        ("wallpaper menu", WallpaperMenuButton.spec),
    ]

    static let sizes: [CGSize] = [CGSize(width: 120, height: 60), CGSize(width: 248, height: 230),
                                  CGSize(width: 300, height: 420), CGSize(width: 340, height: 520)]

    static func inside(_ f: CGRect, _ visible: CGRect) -> Bool {
        let room = visible.insetBy(dx: P.margin, dy: P.margin)
        let e: CGFloat = 0.001
        return f.minX >= room.minX - e && f.maxX <= room.maxX + e && f.minY >= room.minY - e && f.maxY <= room.maxY + e
    }

    // MARK: Always on the screen

    @Test func thePanelIsAlwaysInsideTheVisibleFrame() {
        for screen in [Self.laptop, Self.display, Self.small] {
            let v = screen.visible
            // Anchors along every edge, in the corners and the middle, small and wide, some partly off the screen.
            var anchors: [CGRect] = []
            for fx in [-0.02, 0, 0.01, 0.25, 0.5, 0.75, 0.99, 1.0] {
                for fy in [-0.02, 0, 0.01, 0.25, 0.5, 0.75, 0.99, 1.0] {
                    let x = v.minX + v.width * fx, y = v.minY + v.height * fy
                    anchors.append(CGRect(x: x - 15, y: y - 15, width: 30, height: 30))
                    anchors.append(CGRect(x: x, y: y, width: 0, height: 0))
                    anchors.append(CGRect(x: x - 200, y: y - 20, width: 400, height: 40))
                }
            }
            for anchor in anchors {
                for size in Self.sizes {
                    for (name, spec) in Self.specs {
                        let r = P.place(size: size, anchor: anchor, visible: v, spec: spec)
                        #expect(Self.inside(r.frame, v), "\(name) \(size) at \(anchor) on \(v): \(r.frame)")
                        #expect(r.frame.size == size)
                    }
                }
            }
        }
    }

    // MARK: Sides and gaps

    @Test func thePreferredSideKeepsTodaysGaps() {
        let v = Self.display.visible
        let mid = CGRect(x: 2600, y: 500, width: 30, height: 30)
        let size = CGSize(width: 300, height: 420)
        // A6: the wallpaper menu, 6 under the … button, right edges aligned.
        let menu = P.place(size: CGSize(width: 248, height: 230), anchor: mid, visible: v, spec: WallpaperMenuButton.spec)
        #expect(menu.side == .below && menu.frame.maxY == mid.minY - 6 && menu.frame.maxX == mid.maxX)
        // The stops bar's picker: centred on the chip, its bottom 12 above the bar's bottom.
        let bar = CGRect(x: 2600, y: 400, width: 0, height: M.stopsHeight)
        let overBar = P.place(size: size, anchor: bar, visible: v, spec: WallpaperStopsBar.pickerSpec)
        #expect(overBar.side == .above && overBar.frame.minY == bar.minY + M.stopsGap && overBar.frame.midX == bar.midX)
        // The preview's picker (84): 24 left of the element, its top 40 above it.
        let point = CGRect(x: 2800, y: 500, width: 0, height: 0)
        let beside = P.place(size: size, anchor: point, visible: v, spec: WallpaperPreview.pickerSpec(onElement: true))
        #expect(beside.side == .leading && beside.frame.maxX == point.minX - M.pickerGapToElement
                && beside.frame.maxY == point.maxY - M.pickerOffsetY)
        // A6: the output menu and the palette menu, 6 under their pills, right edges aligned.
        let pill = CGRect(x: 2400, y: 900, width: 160, height: 32)
        let output = P.place(size: CGSize(width: 320, height: 400), anchor: pill, visible: v, spec: P.menu)
        #expect(output.side == .below && output.frame.maxY == pill.minY - 6 && output.frame.maxX == pill.maxX)
        let palette = P.place(size: CGSize(width: 340, height: 400), anchor: pill, visible: v, spec: WallpaperPaletteMenu.spec)
        #expect(palette.frame.maxY == pill.minY - 6 && palette.frame.maxX == pill.maxX)
    }

    @Test func aSideThatDoesNotFitFlips() {
        let v = Self.laptop.visible
        let size = CGSize(width: 300, height: 420)
        // A stop near the bottom of the screen: the preview's picker would go below the Dock line; it moves up,
        // and stays left of the element.
        let low = CGRect(x: 900, y: 40, width: 0, height: 0)
        let picker = P.place(size: size, anchor: low, visible: v, spec: WallpaperPreview.pickerSpec(onElement: true))
        #expect(picker.side == .leading && picker.frame.minY == v.minY + P.margin && Self.inside(picker.frame, v))
        // Below that does not fit: above.
        let bottom = CGRect(x: 700, y: 100, width: 30, height: 30)
        let up = P.place(size: CGSize(width: 248, height: 230), anchor: bottom, visible: v, spec: WallpaperMenuButton.spec)
        #expect(up.side == .above && up.frame.minY == bottom.maxY + 6)
        // Above that does not fit: below.
        let top = CGRect(x: 700, y: v.maxY - 60, width: 0, height: 40)
        let down = P.place(size: size, anchor: top, visible: v, spec: WallpaperStopsBar.pickerSpec)
        #expect(down.side == .below && Self.inside(down.frame, v))
        // Neither: beside, on the side with more room.
        let tall = CGSize(width: 300, height: 600)
        let middle = CGRect(x: 1100, y: v.midY - 15, width: 30, height: 30)
        let side = P.place(size: tall, anchor: middle, visible: v, spec: WallpaperMenuButton.spec)
        #expect(side.side == .leading && side.frame.maxX == middle.minX - 6 && Self.inside(side.frame, v))
        let left = CGRect(x: 300, y: v.midY - 15, width: 30, height: 30)
        #expect(P.place(size: tall, anchor: left, visible: v, spec: WallpaperMenuButton.spec).side == .trailing)
        // Left that does not fit: right.
        let edge = CGRect(x: 100, y: 500, width: 0, height: 0)
        let right = P.place(size: size, anchor: edge, visible: v, spec: WallpaperPreview.pickerSpec(onElement: true))
        #expect(right.side == .trailing && right.frame.minX == edge.maxX + M.pickerGapToElement)
        // Near the right edge: shifted left to the margin, side kept.
        let near = CGRect(x: v.maxX - 20, y: 600, width: 30, height: 30)
        let shifted = P.place(size: CGSize(width: 248, height: 230), anchor: near, visible: v, spec: WallpaperMenuButton.spec)
        #expect(shifted.side == .below && shifted.frame.maxX == v.maxX - P.margin)
        // The Dock on the left of the second display: a menu at its left edge starts 8 right of the Dock.
        let dock = CGRect(x: Self.display.frame.minX + 10, y: 300, width: 30, height: 30)
        let pastDock = P.place(size: CGSize(width: 340, height: 400), anchor: dock, visible: Self.display.visible,
                               spec: WallpaperPaletteMenu.spec)
        #expect(pastDock.frame.minX == Self.display.visible.minX + P.margin)
    }

    @Test func theScreenIsTheOneTheAnchorIsOn() {
        let frames = [Self.laptop.frame, Self.display.frame, Self.small.frame]
        #expect(P.screen(for: CGRect(x: 2000, y: 100, width: 30, height: 30), frames: frames) == 1)
        #expect(P.screen(for: CGRect(x: 500, y: 1200, width: 30, height: 30), frames: frames) == 2)
        // Straddling the laptop and the display, mostly on the display.
        #expect(P.screen(for: CGRect(x: 1500, y: 100, width: 100, height: 30), frames: frames) == 1)
        // Off every screen: the nearest.
        #expect(P.screen(for: CGRect(x: -400, y: 400, width: 30, height: 30), frames: frames) == 0)
        #expect(P.screen(for: .zero, frames: []) == nil)
        // A panel larger than the screen keeps its top left corner inside.
        let huge = P.place(size: CGSize(width: 3000, height: 2000), anchor: CGRect(x: 600, y: 600, width: 1, height: 1),
                           visible: Self.laptop.visible, spec: WallpaperMenuButton.spec)
        #expect(huge.frame.minX == P.margin && huge.frame.maxY == Self.laptop.visible.maxY - P.margin)
    }

    // MARK: What closes it

    @Test func everyTriggerClosesTheOpenPopover() {
        let center = WallpaperPopoverCenter()
        let triggers: [WallpaperPopoverCenter.Trigger] = [
            .escape, .clickOutside(eventNumber: 7), .windowMoved, .windowResized, .windowMiniaturized,
            .windowFullScreen, .resignedKey(toPanel: false), .appDeactivated, .anchorGone, .replaced,
        ]
        for trigger in triggers {
            var closed = 0
            center.open(UUID()) { closed += 1 }
            #expect(center.isOpen)
            #expect(center.dismiss(trigger), "\(trigger)")
            #expect(!center.isOpen && closed == 1, "\(trigger) closes it once")
            #expect(!center.dismiss(trigger), "nothing left to close")
        }
        // The panel taking key on its own open is not a reason to close.
        var closed = false
        center.open(UUID()) { closed = true }
        #expect(!center.dismiss(.resignedKey(toPanel: true)) && center.isOpen && !closed)
        center.reset()
    }

    @Test func openingASecondClosesTheFirst() {
        let center = WallpaperPopoverCenter()
        var first = 0, second = 0
        let a = UUID(), b = UUID()
        center.open(a) { first += 1 }
        center.open(b) { second += 1 }
        #expect(first == 1 && second == 0 && center.current?.id == b)
        // The owner closing it (its state went false) calls nothing back.
        center.closed(b)
        #expect(!center.isOpen && second == 0)
        // Reopening the same one does not close it.
        center.open(a) { first += 1 }
        center.open(a) { first += 1 }
        #expect(first == 1 && center.isOpen)
        center.reset()
    }

    @Test func theClickThatClosedItDoesNotReopenIt() throws {
        let center = WallpaperPopoverCenter()
        center.open(UUID()) {}
        center.dismiss(.clickOutside(eventNumber: 41))
        func click(_ type: NSEvent.EventType, _ n: Int) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                            context: nil, eventNumber: n, clickCount: 1, pressure: 1))
        }
        #expect(center.isClosingClick(try click(.leftMouseUp, 41)), "the same click’s mouse-up")
        #expect(!center.isClosingClick(try click(.leftMouseUp, 42)), "a later click opens it")
        #expect(!center.isClosingClick(nil))
        center.open(UUID()) {}
        #expect(!center.isClosingClick(try click(.leftMouseUp, 41)), "cleared when one opens")
        center.reset()
    }

    /// The tone picker's element leaving (form switch, undo, Describe it, delete) closes it in the model, which
    /// closes its panel.
    @Test func thePickerClosesWhenItsElementGoes() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (_, _, editor) = try await WallpaperTests.editing(env)
        func openOn(_ e: WallpaperElement) {
            editor.setSelection([e])
            editor.openTonePicker(.preview)
            #expect(editor.tonePicker == .preview)
        }
        // Form switch: a mesh point is gone in Rings.
        openOn(.point(1))
        editor.switchForm(.rings)
        #expect(editor.tonePicker == nil && editor.selection.isEmpty)
        // Delete.
        openOn(.ring(2))
        editor.removeSelection()
        #expect(editor.tonePicker == nil)
        // Undo: the remove comes back and the ring stays (open), then back to Mesh, where rings are gone.
        openOn(.ring(0))
        editor.undo()
        #expect(editor.tonePicker == .preview, "its element is still there")
        editor.undo()
        #expect(editor.recipe.form == .mesh && editor.tonePicker == nil)
        // Describe it to another form.
        openOn(.point(0))
        let describe = editor.describe
        describe.describer = WallpaperWordsDescriber()
        describe.markDelay = 0
        describe.open()
        describe.textChanged("rings")
        await describe.markTask?.value
        describe.submit()
        await describe.settle()
        #expect(editor.recipe.form == .rings && editor.tonePicker == nil)
        // The picker's keys: 1 to 9 assign, Return closes.
        openOn(.ring(0))
        #expect(WallpaperTonePickerPanelContent.key(KeyEquivalent("2"), characters: "2", modifiers: [], editor) == .handled)
        #expect(editor.tonePicker == .preview)
        #expect(WallpaperTonePickerPanelContent.key(KeyEquivalent("0"), characters: "0", modifiers: [], editor) == .ignored)
        #expect(WallpaperTonePickerPanelContent.key(KeyEquivalent("2"), characters: "2", modifiers: .command, editor) == .ignored)
        #expect(WallpaperTonePickerPanelContent.key(.return, characters: "\r", modifiers: [], editor) == .handled)
        #expect(editor.tonePicker == nil)
    }

    // MARK: Built as asked

    @Test func everyWallpaperPopoverOpensInThePanel() throws {
        func source(_ path: String) throws -> String {
            try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
        }
        let editor = try source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.components(separatedBy: ".wallpaperPanel(").count - 1 == 2, "preview picker, palette menu")
        // A6: the output menu opens from its size pill.
        #expect(try source("App/Wallpapers/WallpaperOutputViews.swift").contains(".wallpaperPanel(isPresented: isOpen, spec: WallpaperPopoverPlacement.menu"))
        #expect(try source("App/Wallpapers/WallpaperStopsBar.swift").contains(".wallpaperPanel(isPresented: editor.tonePicker == .bar"))
        #expect(try source("App/Wallpapers/WallpaperManageViews.swift").contains(".wallpaperPanel(isPresented: isOpen, spec: Self.spec"))
        #expect(try source("App/Wallpapers/WallpapersHomeView.swift").contains(".wallpaperPanel(isPresented: picking"))
        // Nothing in the wallpaper area draws a popover in the window any more.
        let folder = AppSource.root.appendingPathComponent("App/Wallpapers")
        for file in try FileManager.default.contentsOfDirectory(atPath: folder.path) where file.hasSuffix(".swift") {
            let text = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            #expect(!text.contains("OutsideClickCloser("), "\(file)")
        }
        #expect(!(try source("App/Shell/ShellView.swift")).contains("wallpaperPopoverLayer"))
        // The panel: borderless, non-activating, no shadow, no animation; Esc in the window closes it before the
        // editor's selection.
        let panel = try source("App/Wallpapers/WallpaperPopoverPanel.swift")
        for part in ["styleMask: [.borderless, .nonactivatingPanel]", "hasShadow = false", "animationBehavior = .none",
                     "backgroundColor = .clear", "parent?.addChildWindow(panel, ordered: .above)",
                     "guard !AppServices.isTesting", ".escapeLayer(.panel, active: isPresented)"] {
            #expect(panel.contains(part), "\(part)")
        }
        #expect(EscapeLevel.panel > .selection && EscapeLevel.gesture > .panel)
    }

    // MARK: Placed once, never jumps

    static func source(_ path: String) throws -> String {
        try String(contentsOf: AppSource.root.appendingPathComponent(path), encoding: .utf8)
    }

    @Test func placementIsComputedOnceForAnOpening() {
        let v = Self.laptop.visible
        let anchor = CGRect(x: 600, y: 500, width: 22, height: 22)
        for (name, spec) in Self.specs {
            var o = WallpaperPopoverOpening(measured: CGSize(width: 248, height: 230), anchor: anchor, visible: v, spec: spec)
            let placed = o.frame
            #expect(placed == P.place(size: CGSize(width: 248, height: 230), anchor: anchor, visible: v, spec: spec).frame)
            // The first click makes it key; an edit; the recipe changes; the anchor is laid out somewhere else;
            // the same size measured again.
            for e: WallpaperPopoverOpening.Event in [.becameKey, .contentEdited, .anchorMoved(anchor.offsetBy(dx: 80, dy: -40)),
                                                     .contentEdited, .becameKey, .measured(placed.size)] {
                let changed1 = o.handle(e)
                #expect(!changed1, "\(name): \(e)")
            }
            #expect(o.frame == placed, "\(name)")
        }
    }

    @Test func aHeightChangeKeepsTheEdgeNearestTheAnchor() {
        let v = Self.laptop.visible
        let room = v.insetBy(dx: P.margin, dy: P.margin)
        let small = CGSize(width: 248, height: 200), tall = CGSize(width: 248, height: 280)
        func opened(_ side: P.Side, _ anchor: CGRect) -> WallpaperPopoverOpening {
            let o = WallpaperPopoverOpening(measured: small, anchor: anchor, visible: v,
                                            spec: P.Spec(side: side, gap: 8, cross: side.isVertical ? .leading : .top))
            #expect(o.side == side)
            return o
        }
        let mid = CGRect(x: 600, y: 450, width: 22, height: 22)
        // Below: the top stays.
        var below = opened(.below, mid)
        let belowTop = below.frame.maxY, belowX = below.frame.minX
        let changed2 = below.handle(.measured(tall))
        #expect(changed2)
        #expect(below.frame.maxY == belowTop && below.frame.minX == belowX && below.frame.size == tall)
        let changed3 = below.handle(.measured(small))
        #expect(changed3 && below.frame.maxY == belowTop)
        // Above: the bottom stays.
        var above = opened(.above, mid)
        let aboveBottom = above.frame.minY
        let changed4 = above.handle(.measured(tall))
        #expect(changed4)
        #expect(above.frame.minY == aboveBottom && above.frame.size == tall)
        // Beside, on the right: the left edge (toward the anchor) and the top stay.
        var trailing = opened(.trailing, mid)
        let tl = (trailing.frame.minX, trailing.frame.maxY)
        let changed5 = trailing.handle(.measured(CGSize(width: 280, height: 280)))
        #expect(changed5)
        #expect(trailing.frame.minX == tl.0 && trailing.frame.maxY == tl.1)
        // Beside, on the left: the right edge (toward the anchor) and the top stay.
        var leading = opened(.leading, mid)
        let tr = (leading.frame.maxX, leading.frame.maxY)
        let changed6 = leading.handle(.measured(CGSize(width: 280, height: 280)))
        #expect(changed6)
        #expect(leading.frame.maxX == tr.0 && leading.frame.maxY == tr.1)
        // Near the bottom of the screen: opened below, it grows down only to the margin, shifted up just enough.
        let low = CGRect(x: 600, y: room.minY + small.height + 8 + 10, width: 22, height: 22)
        var nearEdge = opened(.below, low)
        let before = nearEdge.frame
        let changed7 = nearEdge.handle(.measured(tall))
        #expect(changed7)
        #expect(nearEdge.frame.minY == room.minY, "inside, with the 8 pt margin")
        #expect(nearEdge.frame.maxY == before.maxY + (tall.height - small.height) - 10, "shifted the least amount")
        #expect(Self.inside(nearEdge.frame, v))
        // Near the top: opened above, it grows up to the margin and no further.
        let high = CGRect(x: 600, y: room.maxY - small.height - 8 - 22 - 30, width: 22, height: 22)
        var top = opened(.above, high)
        let changed8 = top.handle(.measured(tall))
        #expect(changed8)
        #expect(top.frame.maxY == room.maxY && Self.inside(top.frame, v))
        #expect(top.frame.minY == high.maxY + 8 - (tall.height - small.height - 30))
    }

    @Test func theMeasuredSizeIsTheFirstPlacementsSize() throws {
        let hosting = NSHostingController(rootView: WallpaperPopoverPanelController.root(
            AnyView(Color.clear.frame(width: 248, height: 214)), cap: nil))
        let size = WallpaperPopoverPanelController.measure(hosting, design: .wallpaperMenu)
        #expect(size == CGSize(width: 248, height: 214))
        let o = WallpaperPopoverOpening(measured: size, anchor: CGRect(x: 600, y: 500, width: 22, height: 22),
                                        visible: Self.laptop.visible, spec: WallpaperStopsBar.pickerSpec)
        #expect(o.frame.size == size)
        // Empty content never sizes a panel to zero: the design size instead.
        let empty = NSHostingController(rootView: WallpaperPopoverPanelController.root(AnyView(EmptyView()), cap: nil))
        #expect(WallpaperPopoverPanelController.measure(empty, design: .tonePicker) == WallpaperPopoverDesign.tonePicker.size)
        // One path: measured with the hosting controller, placed, then shown; the panel's content view always gets
        // the panel's size, and nothing sizes the panel from constraints.
        let host = try Self.source("App/Wallpapers/WallpaperPopoverPanel.swift")
        #expect(host.contains("hosting = NSHostingController(rootView: AnyView(EmptyView()))") && host.contains("hosting.sizingOptions = []"))
        #expect(host.contains("hosting.sizeThatFits(in: CGSize(width: design.width, height: CGFloat.greatestFiniteMagnitude))"))
        #expect(!host.contains("fittingSize") && !host.contains("autoresizingMask = [.width, .height]"))
        #expect(host.contains("hosting.view.frame = CGRect(origin: .zero, size: frame.size)"))
        // The order itself is tested on the sequence (firstAndSecondOpeningsTakeTheSameSteps); the panel opens
        // only through it.
        #expect(host.contains("WallpaperPopoverSequence.open(slot,") && host.components(separatedBy: "makeKeyAndOrderFront").count == 2)
        #expect(!host.contains("func place()") && host.contains("handle(.contentEdited)")
                && host.contains("handle(.becameKey)") && host.contains("handle(.anchorMoved(")
                && host.contains("animate: false"))
        // Every popover passes its design size; no root of popover content is flexible.
        for (path, design) in [("App/Wallpapers/WallpaperManageViews.swift", "design: .wallpaperMenu"),
                               ("App/Wallpapers/WallpaperEditorView.swift", "design: .paletteMenu"),
                               ("App/Wallpapers/WallpaperOutputViews.swift", "design: .outputMenu"),
                               ("App/Wallpapers/WallpaperEditorView.swift", "design: .tonePicker"),
                               ("App/Wallpapers/WallpapersHomeView.swift", "design: .paletteMenu"),
                               ("App/Wallpapers/WallpaperStopsBar.swift", "design: .tonePicker")] {
            #expect(try Self.source(path).contains(design), "\(path) \(design)")
        }
    }

    // MARK: Real sizes, measured (no window)

    /// A Your library palette of these colours, a Mesh on it, its first element selected, the picker open.
    static func picker(_ env: WallpaperTests.Env, _ hex: [String]) async throws -> WallpaperEditorModel {
        let p = YourLibraryTests.palette("Test \(hex.count)", hex)
        let roles = Roles.automatic(for: p)
        let doc = try await env.palettes.create(name: p.name, palette: p, roles: roles,
                                                tokens: TokenSystem.build(palette: p, roles: roles, naming: env.data.naming),
                                                topic: nil, libraryOrigin: nil)
        let model = env.model()
        let wallpaper = try #require(await model.create(form: .mesh, from: .yours(doc.id)))
        await model.show(wallpaper, display: WallpaperDisplay.drawn)
        let editor = try #require(model.editor)
        editor.select(try #require(editor.recipe.tabOrder.first))
        editor.openTonePicker(.preview)
        return editor
    }

    /// The position (1 based) of the palette's grey tone, or of its most colourful one.
    static func position(_ editor: WallpaperEditorModel, grey: Bool) throws -> Int {
        let chroma = try #require(editor.toneTable).entries.map { ($0.lab.a * $0.lab.a + $0.lab.b * $0.lab.b).squareRoot() }
        let i = try #require(grey ? chroma.indices.min { chroma[$0] < chroma[$1] } : chroma.indices.max { chroma[$0] < chroma[$1] })
        return i + 1
    }

    /// The content as the panel hosts it, measured as the panel measures it, and its ideal height on its own.
    static func measured(_ view: some View, _ design: WallpaperPopoverDesign, _ services: AppServices,
                         _ scheme: ColorScheme) -> (size: CGSize, ideal: CGFloat) {
        let root = WallpaperPopoverPanelController.root(
            AnyView(view.environment(services).environment(\.colorScheme, scheme)), cap: nil)
        let size = WallpaperPopoverPanelController.measure(NSHostingController(rootView: root), design: design)
        let ideal = NSHostingView(rootView: root).fittingSize.height
        return (size, ideal)
    }

    static func check(_ name: String, _ m: (size: CGSize, ideal: CGFloat), _ design: WallpaperPopoverDesign,
                      spec: P.Spec) {
        print("POPOVER \(name): \(m.size.width) x \(m.size.height)")
        #expect(m.size.width == design.width, "\(name)")
        #expect(m.size.height > 0 && abs(m.size.height - m.ideal) <= 1, "\(name): \(m.size.height) vs \(m.ideal)")
        let o = WallpaperPopoverOpening(measured: m.size, anchor: CGRect(x: 700, y: 520, width: 22, height: 22),
                                        visible: Self.display.visible, spec: spec)
        #expect(o.frame.width >= m.size.width && o.frame.height >= m.size.height, "\(name): never cropped")
    }

    static let grey2 = ["#808080", "#2048bd"]
    static let grey12 = ["#808080", "#f2f8fb", "#cfe6f0", "#8cc4dc", "#3d8fb3", "#123447", "#fdaa24", "#c85c2e",
                         "#1f40b6", "#050d39", "#c58fa8", "#8a3f62"]

    /// Mix on (with the next tone, half way) or off for the selection.
    static func setMix(_ editor: WallpaperEditorModel, _ on: Bool) throws {
        let entries = try #require(editor.toneTable).entries
        editor.editPaletteTones { r in
            guard on else { r.mix = nil; return }
            let i = entries.firstIndex { $0.id == r.tone } ?? 0
            let next = entries[(i + 1) % entries.count]
            r.mix = ToneRef.Mix(tone: next.id, lightness: next.lab.L, amount: 0.5)
        }
    }

    @Test func everyPopoverIsMeasuredAtItsDesignWidthAndOneHeight() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let services = try WallpaperTests.services()
        var pickerHeights = Set<CGFloat>()
        for scheme in [ColorScheme.light, .dark] {
            for hex in [Self.grey2, Self.grey12] {
                let editor = try await Self.picker(env, hex)
                func measure(_ name: String) {
                    let m = Self.measured(WallpaperTonePickerPanelContent(editor: editor), .tonePicker, services, scheme)
                    Self.check("picker, \(name), \(hex.count) tones, \(scheme)", m, .tonePicker, spec: WallpaperStopsBar.pickerSpec)
                    pickerHeights.insert(m.size.height)
                }
                // Palette: the Hue hint (the grey tone) or not (the blue), Mix off and on; then Custom.
                for grey in [true, false] {
                    editor.assignTone(position: try Self.position(editor, grey: grey))
                    for mix in [false, true] {
                        try Self.setMix(editor, mix)
                        measure("Palette, \(grey ? "Hue hint" : "no hint"), Mix \(mix ? "on" : "off")")
                    }
                }
                editor.tonePickerTab = .custom
                measure("Custom")
                try Self.setMix(editor, false)
                measure("Custom, Mix off")
                editor.tonePickerTab = .palette
            }
            let (session, model, editor) = try await WallpaperTests.editing(env)
            // The output menu, whatever is chosen (its Custom size row swaps for its fields in place).
            var outputHeights = Set<CGFloat>()
            for target in [WallpaperTarget.mainDisplay, .allDisplays, .preset(name: WallpaperPreset.all[0].id)] {
                editor.output.target = target
                let output = Self.measured(WallpaperOutputMenu(editor: editor) {}, .outputMenu, services, scheme)
                Self.check("output menu, \(scheme)", output, .outputMenu, spec: P.menu)
                outputHeights.insert(output.size.height)
                #expect(output.size == WallpaperPopoverDesign.outputMenu.size, "the fallback is the measured size")
            }
            #expect(outputHeights.count == 1)
            // The … menu: Follow enabled or not.
            var menuHeights = Set<CGFloat>()
            for canFollow in [true, false] {
                let menu = Self.measured(WallpaperMenuPopover(frozen: false, canFollow: canFollow) { _ in }, .wallpaperMenu, services, scheme)
                Self.check("… menu, \(scheme)", menu, .wallpaperMenu, spec: WallpaperMenuButton.spec)
                menuHeights.insert(menu.size.height)
                #expect(menu.size == WallpaperPopoverDesign.wallpaperMenu.size)
            }
            #expect(menuHeights.count == 1)
            // The palette menus: every page, while typing, before and after its lists load.
            var paletteHeights = Set<CGFloat>()
            for loaded in [false, true] {
                if loaded { await model.refreshPaletteMenuLists(session: session) }
                for mode in [WallpaperPaletteMenu.Mode.change, .create] {
                    for page in [WallpaperPaletteMenu.Page.main, .yours, .library] {
                        for query in ["", "a", "al", "no such palette"] {
                            let m = Self.measured(WallpaperPaletteMenu(session: session, model: model, mode: mode, page: page,
                                                                       query: query) {}, .paletteMenu, services, scheme)
                            Self.check("palette menu \(mode) \(page) \"\(query)\", \(scheme)", m, .paletteMenu,
                                       spec: WallpaperPaletteMenu.spec)
                            paletteHeights.insert(m.size.height)
                        }
                    }
                }
            }
            #expect(paletteHeights.count == 1, "\(paletteHeights)")
            #expect(paletteHeights.first == WallpaperPopoverDesign.paletteMenu.height)
        }
        #expect(pickerHeights.count == 1, "\(pickerHeights)")
        #expect(pickerHeights.first == WallpaperPopoverDesign.tonePicker.height)
    }

    @Test func togglingMixOrTheTabWhileOpenNeverChangesThePanel() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let services = try WallpaperTests.services()
        let editor = try await Self.picker(env, Self.grey12)
        editor.assignTone(position: try Self.position(editor, grey: false))
        let opened = Self.measured(WallpaperTonePickerPanelContent(editor: editor), .tonePicker, services, .dark).size
        let anchor = CGRect(x: 900, y: 500, width: 22, height: 22)
        var o = WallpaperPopoverOpening(measured: opened, anchor: anchor, visible: Self.display.visible,
                                        spec: WallpaperStopsBar.pickerSpec)
        let frame = o.frame
        for step in 0..<6 {
            if step % 3 == 2 { editor.tonePickerTab = editor.tonePickerTab == .palette ? .custom : .palette }
            else { try Self.setMix(editor, step % 3 == 0) }
            let now = Self.measured(WallpaperTonePickerPanelContent(editor: editor), .tonePicker, services, .dark).size
            #expect(now == opened, "step \(step)")
            let changed = o.handle(.measured(now))
            #expect(!changed && o.frame == frame)
        }
        // Nothing in the host resizes an open panel any more.
        let host = try Self.source("App/Wallpapers/WallpaperPopoverPanel.swift")
        #expect(!host.contains("preferredContentSize") && !host.contains("scheduleMeasure") && !host.contains("remeasure")
                && !host.contains("leftMouseUp") && host.contains("hosting.sizingOptions = []"))
        #expect(!host.contains("handle(.measured"))
        // The picker keeps every conditional row's space: Mix's controls dimmed, the Hue hint's line empty, both
        // tabs in one space.
        let picker = try Self.source("App/Wallpapers/WallpaperTonePicker.swift")
        #expect(!picker.contains("if mixOn {") && !picker.contains("if !hue {"))
        #expect(picker.contains(".mixControl(enabled: mixOn") && picker.contains(".opacity(hue ? 0 : 1)")
                && picker.contains(".tabLayer(shown: palette)") && picker.contains(".tabLayer(shown: !palette)"))
        #expect(picker.contains("KMetrics.Control.opacity(enabled: enabled)"), "the app’s disabled style")
    }

    @Test func aPopoverTallerThanTheScreenIsCappedAndScrollsBelowItsTabs() throws {
        let room = WallpaperPopoverOpening.room(Self.small.visible)
        // Capped, the card is exactly the cap high; the tone picker scrolls its tab content only.
        let capped = NSHostingController(rootView: WallpaperPopoverPanelController.root(
            AnyView(Color.clear.frame(width: 300, height: 2000)), cap: room.height))
        let size = WallpaperPopoverPanelController.measure(capped, design: .tonePicker)
        #expect(size.height == room.height.rounded(.up))
        let picker = try Self.source("App/Wallpapers/WallpaperTonePicker.swift")
        #expect(picker.contains("ScrollView(.vertical) { tabContent }") && picker.contains(".fixedSize(horizontal: true, vertical: cap == nil)"))
        // On this display every popover fits with room to spare.
        #expect(WallpaperPopoverDesign.tonePicker.height < WallpaperPopoverOpening.room(Self.laptop.visible).height)
    }

    // MARK: Prewarmed, first frame is final

    /// Records what the open sequence does, in order; measures a set size.
    @MainActor final class Recorder: WallpaperPopoverSurface {
        var steps: [WallpaperPopoverStep] = []
        var size: CGSize
        init(_ size: CGSize) { self.size = size }
        func setAppearance(_ appearance: NSAppearance?) { steps.append(.appearance) }
        func setContent(_ root: AnyView) { steps.append(.content) }
        func measure(_ design: WallpaperPopoverDesign) -> CGSize { size }
        func setFrame(_ frame: CGRect) { steps.append(.frame(frame)) }
        func layout() { steps.append(.layout) }
        func display() { steps.append(.display) }
        func orderIn(above parent: NSWindow?) { steps.append(.orderIn) }
    }

    @Test func firstAndSecondOpeningsTakeTheSameSteps() {
        let surface = Recorder(CGSize(width: 300, height: 498))
        let anchor = CGRect(x: 700, y: 520, width: 22, height: 22)
        func open() -> WallpaperPopoverSequence.Opened {
            WallpaperPopoverSequence.open(surface, appearance: NSAppearance(named: .darkAqua), root: { _ in AnyView(EmptyView()) },
                                          design: .tonePicker, anchor: anchor, visible: Self.display.visible,
                                          spec: WallpaperStopsBar.pickerSpec, parent: nil)
        }
        let first = open()
        let firstSteps = surface.steps
        // Appearance and content first, then the measured frame, layout, a full display, and only then in.
        #expect(firstSteps == [.appearance, .content, .frame(first.opening.frame), .layout, .display, .orderIn])
        #expect(first.opening.frame.size == surface.size && first.cap == nil)
        // Open: becoming key, an edit of an unchanged recipe and the same size reported change nothing.
        var opened = first.opening
        for e: WallpaperPopoverOpening.Event in [.becameKey, .contentEdited, .measured(surface.size)] {
            let changed = opened.handle(e)
            #expect(!changed)
        }
        #expect(surface.steps == firstSteps, "nothing after it is ordered in")
        // The second opening, in the same panel: the same steps, the same frame.
        surface.steps = []
        let second = open()
        #expect(surface.steps == firstSteps && second.opening == first.opening)
        // Taller than the screen: the capped content is set before the frame, still before it is shown.
        let tall = Recorder(CGSize(width: 300, height: 5000))
        let capped = WallpaperPopoverSequence.open(tall, appearance: nil, root: { _ in AnyView(EmptyView()) }, design: .tonePicker,
                                                   anchor: anchor, visible: Self.laptop.visible,
                                                   spec: WallpaperStopsBar.pickerSpec, parent: nil)
        #expect(tall.steps == [.appearance, .content, .content, .frame(capped.opening.frame), .layout, .display, .orderIn])
        #expect(capped.cap == WallpaperPopoverOpening.room(Self.laptop.visible).height)
    }

    @Test func reduceMotionMakesEveryChangeInstant() {
        #expect(KMotion.appear(reduceMotion: false) == .easeInOut(duration: 0.2))
        #expect(KMotion.value(reduceMotion: false) == .easeInOut(duration: 0.15))
        #expect(KMotion.swap(reduceMotion: false) == .easeInOut(duration: 0.12))
        #expect(KMotion.appear(reduceMotion: true) == nil && KMotion.value(reduceMotion: true) == nil
                && KMotion.swap(reduceMotion: true) == nil)
        #expect(KMotion.moves(reduceMotion: false) && !KMotion.moves(reduceMotion: true))
    }

    @Test func inspectorCardsAndEditorRowsEaseInAndOut() throws {
        let inspector = try Self.source("App/Wallpapers/WallpaperInspectorView.swift")
        // Audit 2, I43: the Tones fold is one of the keys.
        #expect(inspector.contains(".animation(KMotion.appear(reduceMotion: reduceMotion), value: Self.cards(editor, tonesOpen: tonesOpen))"))
        for card in ["WallpaperSelectionCard(editor: editor).transition(KMotion.transition)",
                     "WallpaperOutputCard(editor: editor).transition(KMotion.transition)",
                     "WallpaperBrushCard(editor: editor).transition(KMotion.transition)"] {
            #expect(inspector.contains(card), "\(card)")
        }
        #expect(inspector.contains("perform(.changePalette) }\n                    .transition(KMotion.transition)"))
        let editor = try Self.source("App/Wallpapers/WallpaperEditorView.swift")
        #expect(editor.contains("WallpaperDescribeRow(describe: editor.describe).zIndex(2).transition(KMotion.transition)")
                && editor.contains("WallpaperStopsBar(editor: editor).transition(KMotion.transition)")
                && editor.contains("value: EditorRows(describe: editor.describe.isOpen, stopsBar: editor.recipe.hasStopsBar,"))
        // No slides anywhere: cards fade while the layout eases.
        #expect(!(try Self.source("App/DesignSystem/Motion.swift")).contains(".move(edge"))
        #expect(!inspector.contains(".move(edge") && !inspector.contains(".slide"))
    }

    @Test func panelsAreMadeOncePerWindowAndReused() throws {
        let pool = WallpaperPopoverPool()
        // The editor and home show their controls: every kind's panel and hosting controller is made.
        for kind in WallpaperPopoverDesign.Kind.allCases {
            pool.prewarm(kind, root: AnyView(EmptyView()), design: .tonePicker, appearance: nil)
        }
        #expect(pool.made == WallpaperPopoverDesign.Kind.allCases.count)
        let made = pool.slots
        // Opening, again and again, and a second prewarm, make nothing new.
        for _ in 0..<3 {
            for kind in WallpaperPopoverDesign.Kind.allCases {
                #expect(pool.slot(kind) === made[kind])
                #expect(pool.slot(kind).hosting === made[kind]?.hosting)
                pool.prewarm(kind, root: AnyView(EmptyView()), design: .tonePicker, appearance: nil)
            }
        }
        #expect(pool.made == WallpaperPopoverDesign.Kind.allCases.count)
        let host = try Self.source("App/Wallpapers/WallpaperPopoverPanel.swift")
        // The anchors prewarm when their control appears; an opening takes the window's slot, never a new panel.
        #expect(host.contains("prewarm(view)") && host.contains("WallpaperPopoverPool.pool(for: parent).slot(design.kind)"))
        #expect(host.components(separatedBy: "WallpaperPopoverPanel()").count == 2, "made only in a slot")
        #expect(host.components(separatedBy: "NSHostingController(rootView:").count == 2, "made only in a slot")
        // Drawn active from the first frame; no fade.
        #expect(host.contains(".environment(\\.controlActiveState, .key)") && host.contains("animationBehavior = .none"))
    }

    @Test func popoverContentChangesNothingAfterItShows() throws {
        for path in ["App/Wallpapers/WallpaperTonePicker.swift", "App/Wallpapers/WallpaperPaletteMenu.swift",
                     "App/Wallpapers/WallpaperOutputViews.swift"] {
            let view = try Self.source(path)
            #expect(!view.contains(".task {") && !view.contains(".task(") && !view.contains(".onAppear"), "\(path)")
        }
        let manage = try Self.source("App/Wallpapers/WallpaperManageViews.swift")
        let popover = try #require(manage.range(of: "struct WallpaperMenuPopover"))
        let next = manage[popover.upperBound...].range(of: "\nstruct ") ?? manage[popover.upperBound...].range(of: "\n// MARK")
        let body = manage[popover.lowerBound..<(next?.lowerBound ?? manage.endIndex)]
        #expect(!body.contains(".task") && !body.contains(".onAppear"))
        // The palette menus read lists loaded with the editor and home.
        let menu = try Self.source("App/Wallpapers/WallpaperPaletteMenu.swift")
        #expect(menu.contains("model.paletteMenuLists") && menu.contains(".defaultFocus($searchFocused, true)"))
        #expect(try Self.source("App/Wallpapers/WallpaperTonePicker.swift").contains(".defaultFocus($focused, true)"))
        for path in ["App/Wallpapers/WallpaperEditorView.swift", "App/Wallpapers/WallpapersHomeView.swift"] {
            #expect(try Self.source(path).contains("await model.refreshPaletteMenuLists(session: session)"), "\(path)")
        }
    }

    @Test func thePaletteMenuListsAreLoadedBeforeTheMenuOpens() async throws {
        let env = try await WallpaperTests.env()
        defer { env.cleanUp() }
        let (session, model, _) = try await WallpaperTests.editing(env)
        await model.refreshPaletteMenuLists(session: session)
        let lists = model.paletteMenuLists
        #expect(!lists.allYours.isEmpty && !lists.library.isEmpty)
        #expect(lists == (await model.menuLists(session: session, current: nil)))
    }
}

