import AppKit
import CoreGraphics
import SwiftUI

/// Where a wallpaper popover's panel goes (doc 10 3.2; doc 08): a pure function of the anchor (the control that
/// opened it, in screen coordinates, y up as AppKit has it), the panel's size, the screens' visible frames and the
/// popover's spec. The panel may extend past the app window; it never extends outside the visible frame of the
/// screen the anchor is on, kept `margin` in from its edges.
///
/// The rule: the preferred side, with the design's gap. A side above or below that doesn't fit flips to the other;
/// if neither fits, the panel goes beside the anchor on the side with more room. A side left or right that doesn't
/// fit flips likewise, then goes below or above (more room first). Then the panel is shifted along both axes into
/// the visible frame.
enum WallpaperPopoverPlacement {
    /// Kept clear between the panel and the visible frame's edges.
    static let margin: CGFloat = 8

    /// A6: between a menu and the button that opened it.
    static let menuGap: CGFloat = 6

    /// Every ⋯ and popover menu: directly under its button, 6 below, right edges aligned; above the button only when
    /// there isn't room below (`place` flips it).
    static let menu = Spec(side: .below, gap: menuGap, cross: .trailing)

    enum Side: Equatable, Sendable {
        case below, above, leading, trailing

        var opposite: Side {
            switch self {
            case .below: .above
            case .above: .below
            case .leading: .trailing
            case .trailing: .leading
            }
        }

        var isVertical: Bool { self == .below || self == .above }
    }

    /// How the panel lines up with the anchor across the side: for above and below its leading or trailing edges or
    /// the centres; for left and right its top edges or the centres.
    enum Cross: Equatable, Sendable {
        case leading, trailing, center, top
    }

    struct Spec: Equatable, Sendable {
        var side: Side
        /// From the anchor's edge to the panel's, along the side (negative overlaps the anchor, as screen 90's menu
        /// sits 6 over its pill).
        var gap: CGFloat
        var cross: Cross
        /// Along the cross axis, in SwiftUI's sense: positive moves right, or down.
        var crossOffset: CGFloat = 0
    }

    struct Result: Equatable {
        let frame: CGRect
        let side: Side
    }

    // MARK: The screen

    /// The screen the anchor is on: the one holding its centre, else the one it overlaps most, else the nearest.
    static func screen(for anchor: CGRect, frames: [CGRect]) -> Int? {
        guard !frames.isEmpty else { return nil }
        let centre = CGPoint(x: anchor.midX, y: anchor.midY)
        if let i = frames.firstIndex(where: { $0.contains(centre) }) { return i }
        let overlaps = frames.map { f -> CGFloat in
            let r = f.intersection(anchor)
            return r.isNull ? 0 : r.width * r.height
        }
        if let best = overlaps.indices.max(by: { overlaps[$0] < overlaps[$1] }), overlaps[best] > 0 { return best }
        func distance(_ f: CGRect) -> CGFloat {
            let dx = max(f.minX - centre.x, 0, centre.x - f.maxX)
            let dy = max(f.minY - centre.y, 0, centre.y - f.maxY)
            return dx * dx + dy * dy
        }
        return frames.indices.min { distance(frames[$0]) < distance(frames[$1]) }
    }

    // MARK: The frame

    static func place(size: CGSize, anchor: CGRect, visible: CGRect, spec: Spec) -> Result {
        let room = visible.insetBy(dx: margin, dy: margin)
        let order: [Side]
        if spec.side.isVertical {
            let beside: Side = anchor.minX - room.minX >= room.maxX - anchor.maxX ? .leading : .trailing
            order = [spec.side, spec.side.opposite, beside]
        } else {
            let vertical: Side = anchor.minY - room.minY >= room.maxY - anchor.maxY ? .below : .above
            order = [spec.side, spec.side.opposite, vertical]
        }
        // The first side that fits along its own axis; the last one when none does.
        let side = order.dropLast().first { fits(frame(size, anchor, spec, side: $0), side: $0, in: room) } ?? order[order.count - 1]
        return Result(frame: clamped(frame(size, anchor, spec, side: side), in: room), side: side)
    }

    /// The panel on `side`, before it is kept on the screen. A fallback side keeps the spec's gap; the cross
    /// alignment of a side across the spec's axis is its top edge (left, right) or leading edge (above, below).
    static func frame(_ size: CGSize, _ anchor: CGRect, _ spec: Spec, side: Side) -> CGRect {
        let w = size.width, h = size.height
        switch side {
        case .below, .above:
            let y = side == .below ? anchor.minY - spec.gap - h : anchor.maxY + spec.gap
            let (cross, offset) = spec.side.isVertical ? (spec.cross, spec.crossOffset) : (Cross.leading, 0)
            let x: CGFloat = switch cross {
            case .trailing: anchor.maxX - w + offset
            case .center: anchor.midX - w / 2 + offset
            case .leading, .top: anchor.minX + offset
            }
            return CGRect(x: x, y: y, width: w, height: h)
        case .leading, .trailing:
            let x = side == .leading ? anchor.minX - spec.gap - w : anchor.maxX + spec.gap
            let (cross, offset) = spec.side.isVertical ? (Cross.top, 0) : (spec.cross, spec.crossOffset)
            // SwiftUI's down is AppKit's minus.
            let y = cross == .center ? anchor.midY - h / 2 - offset : anchor.maxY - h - offset
            return CGRect(x: x, y: y, width: w, height: h)
        }
    }

    static func fits(_ f: CGRect, side: Side, in room: CGRect) -> Bool {
        let e: CGFloat = 0.5
        return side.isVertical
            ? f.minY >= room.minY - e && f.maxY <= room.maxY + e
            : f.minX >= room.minX - e && f.maxX <= room.maxX + e
    }

    /// Shifted into `room` on both axes. A panel larger than the room keeps its top left corner in it.
    static func clamped(_ f: CGRect, in room: CGRect) -> CGRect {
        var r = f
        r.origin.x = max(min(r.minX, room.maxX - r.width), room.minX)
        r.origin.y = min(max(r.minY, room.minY), room.maxY - r.height)
        return r
    }
}

/// One opening of a popover panel: placed once, from the content's measured size, then never moved by focus, edits,
/// recipe updates or the anchor. Only a change of the content's size reshapes it: the edge nearest the anchor stays
/// put and the panel grows or shrinks away from it, shifted only as much as needed to stay inside the visible frame.
struct WallpaperPopoverOpening: Equatable {
    typealias P = WallpaperPopoverPlacement

    enum Event: Equatable {
        /// The panel or its window became key (the first click inside it).
        case becameKey
        /// The content was edited, or the recipe it shows changed.
        case contentEdited
        /// The control that opened it was laid out again; placement never re-reads it while open.
        case anchorMoved(CGRect)
        /// The content measured a new size (Palette and Custom, the Hue hint).
        case measured(CGSize)
    }

    private(set) var frame: CGRect
    let side: P.Side
    let visible: CGRect

    /// The one placement of this opening, from the size measured before the panel is shown.
    init(measured size: CGSize, anchor: CGRect, visible: CGRect, spec: P.Spec) {
        let placed = P.place(size: size, anchor: anchor, visible: visible, spec: spec)
        frame = placed.frame
        side = placed.side
        self.visible = visible
    }

    /// The visible frame less the margin: the most the panel may cover.
    static func room(_ visible: CGRect) -> CGRect { visible.insetBy(dx: P.margin, dy: P.margin) }

    /// Returns whether the frame changed.
    @discardableResult mutating func handle(_ event: Event) -> Bool {
        guard case .measured(let size) = event, size != frame.size else { return false }
        frame = Self.resized(frame, to: size, side: side, in: visible.insetBy(dx: P.margin, dy: P.margin))
        return true
    }

    /// `f` at `size`, the edge toward the anchor fixed: opened above, its bottom; below, its top; beside, the edge
    /// facing the anchor, top aligned. Then shifted the least amount into `room`.
    static func resized(_ f: CGRect, to size: CGSize, side: P.Side, in room: CGRect) -> CGRect {
        // AppKit's y is up: a fixed top is a fixed maxY.
        let y = side == .above ? f.minY : f.maxY - size.height
        let x = side == .leading ? f.maxX - size.width : f.minX
        return P.clamped(CGRect(x: x, y: y, width: size.width, height: size.height), in: room)
    }
}

/// A popover's drawn size (doc 10 screens 84, 86, 87, 90): its width is fixed by the design and is the width its
/// content is measured at; the height is the content's natural height. The whole size is the fallback when a
/// measurement comes back empty, so a panel is never sized to zero.
struct WallpaperPopoverDesign: Equatable, Sendable {
    /// Which panel of the window's pool it opens in: one per kind.
    enum Kind: Hashable, Sendable, CaseIterable { case tonePicker, outputMenu, wallpaperMenu, paletteMenu, libraryFilter }

    let kind: Kind
    let width: CGFloat
    let height: CGFloat
    var size: CGSize { CGSize(width: width, height: height) }

    typealias M = KMetrics.Wallpaper
    /// Screen 84, the Palette tab.
    static let tonePicker = WallpaperPopoverDesign(kind: .tonePicker, width: M.pickerWidth, height: M.pickerDesignHeight)
    /// Screen 86.
    static let outputMenu = WallpaperPopoverDesign(kind: .outputMenu, width: M.outputMenuWidth, height: M.outputMenuDesignHeight)
    /// The … menu.
    static let wallpaperMenu = WallpaperPopoverDesign(kind: .wallpaperMenu, width: M.wallpaperMenuWidth, height: M.wallpaperMenuDesignHeight)
    /// Screen 90, and Pick a palette.
    static let paletteMenu = WallpaperPopoverDesign(kind: .paletteMenu, width: M.menuWidth, height: M.paletteMenuDesignHeight)
    /// Audit 2, I37: Library's filter menu (69), five rows.
    static let libraryFilter = WallpaperPopoverDesign(kind: .libraryFilter, width: KMetrics.Library.menuWidth,
                                                      height: 5 * KMetrics.Library.menuRowHeight
                                                          + 2 * KMetrics.Library.menuPadding)
}

extension EnvironmentValues {
    /// Set only when a popover is taller than the screen allows: the height its card is capped at.
    @Entry var wallpaperPopoverCap: CGFloat?
}

/// A6: an AppKit menu opened by a button (Apply's role cards, Compare's ⋯) placed as the panel menus are: under the
/// button, 6 below, right edges aligned, above it only when there isn't room below.
@MainActor enum KMenuPopUp {
    /// The menu's top left in screen coordinates (y up), for an anchor in screen coordinates.
    nonisolated static func origin(menuSize: CGSize, anchor: CGRect, visible: CGRect) -> CGPoint {
        let f = WallpaperPopoverPlacement.place(size: menuSize, anchor: anchor, visible: visible,
                                                spec: WallpaperPopoverPlacement.menu).frame
        return CGPoint(x: f.minX, y: f.maxY)
    }

    static func show(_ menu: NSMenu, under view: NSView) {
        guard let window = view.window else { return }
        let anchor = window.convertToScreen(view.convert(view.bounds, to: nil))
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? anchor
        menu.popUp(positioning: nil, at: origin(menuSize: menu.size, anchor: anchor, visible: visible), in: nil)
    }
}

extension KMenuPopUp {
    /// A menu item that runs `run`; the menu keeps its target.
    static func item(_ title: String, enabled: Bool = true, run: @escaping () -> Void) -> NSMenuItem {
        let target = WallpaperCardMenu.Target(run)
        let item = NSMenuItem(title: title, action: #selector(WallpaperCardMenu.Target.fire), keyEquivalent: "")
        item.target = target
        item.representedObject = target
        item.isEnabled = enabled
        return item
    }
}

/// The views menus open under, by key (Compare's ⋯ per branch).
@MainActor final class KMenuAnchors {
    var views: [AnyHashable: NSView] = [:]
}

/// Records a button's view for `KMenuPopUp`.
struct KMenuAnchor: NSViewRepresentable {
    let key: AnyHashable
    let anchors: KMenuAnchors

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.focusRingType = .none  // No system focus ring, keyboard-only outline.
        anchors.views[key] = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { anchors.views[key] = view }
}
