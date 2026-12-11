// Renders the DMG install window's background (design/app/52-Install-DMG.dc.html, audit row A119) from the design's
// numbers, at 1x and 2x, and the icon positions for the DMG's .DS_Store. No screenshot and no window: CoreGraphics
// and CoreText draw into bitmaps.
//
//   swift scripts/render-dmg-background.swift <output folder>
//
// Writes background.png, background@2x.png and layout.json ({"window":[w,h],"iconSize":96,"textSize":13,
// "app":[x,y],"applications":[x,y]}; positions are icon centres in points from the window content's top left).
//
// Screen 52 (window 660 x 440, title bar 36, so the content is 660 x 404):
//   content: radial-gradient(500px 260px at 50% 0%, rgba(206,172,247,0.10), transparent 70%), #0f0f11;
//            a centred column, 26 between parts:
//   row:     Koppsa icon 96 (label 13 px, 10 below), 64, the arrow (120 x 24), 64, Applications 96 (same label);
//            the icons and their labels are Finder's own, placed by the .DS_Store;
//   arrow:   M2 12 H110, stroke 2, dash 4 6, round caps, gradient #f9c9a9 to #ceacf7;
//            M104 5 L114 12 L104 19, stroke #ceacf7 2, round caps and joins;
//   title:   "Drag Koppsa into Applications", 15 px 600, #f4f4f5;
//   note:    "The first time you open it, …", 12 px, line height 1.5, #76787e, centred, at most 440 wide.

import AppKit
import CoreGraphics
import CoreText
import Foundation

let args = CommandLine.arguments
guard args.count == 2 else {
    FileHandle.standardError.write(Data("usage: render-dmg-background.swift <output folder>\n".utf8))
    exit(2)
}
let out = URL(fileURLWithPath: args[1], isDirectory: true)
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let fonts = root.appendingPathComponent("App/Resources/Fonts")

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("render-dmg-background: \(message)\n".utf8))
    exit(1)
}

for name in ["Geist-Regular.otf", "Geist-SemiBold.otf"] {
    var error: Unmanaged<CFError>?
    let url = fonts.appendingPathComponent(name)
    if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error) {
        fail("cannot load \(url.path)")
    }
}

// Design numbers.
let width: CGFloat = 660, height: CGFloat = 404
let icon: CGFloat = 96, iconLabelGap: CGFloat = 10, labelSize: CGFloat = 13
let rowGap: CGFloat = 64, arrowWidth: CGFloat = 120, arrowHeight: CGFloat = 24
let columnGap: CGFloat = 26
let titleSize: CGFloat = 15, noteSize: CGFloat = 12, noteLineHeight: CGFloat = 1.5, noteMaxWidth: CGFloat = 440
let title = "Drag Koppsa into Applications"
let note = "The first time you open it, macOS asks you to confirm in System Settings. It takes ten seconds and only happens once."

func rgba(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func font(_ name: String, _ size: CGFloat) -> CTFont {
    let f = CTFontCreateWithName(name as CFString, size, nil)
    guard (CTFontCopyPostScriptName(f) as String) == name else { fail("font \(name) not found") }
    return f
}

/// CSS line-height: normal for a font: ascent + descent + line gap.
func normalLineHeight(_ f: CTFont) -> CGFloat { CTFontGetAscent(f) + CTFontGetDescent(f) + CTFontGetLeading(f) }

let titleFont = font("Geist-SemiBold", titleSize)
let noteFont = font("Geist-Regular", noteSize)
let labelFont = font("Geist-Regular", labelSize)

func attributed(_ text: String, _ f: CTFont, _ colour: CGColor, lineHeight: CGFloat? = nil) -> NSAttributedString {
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    if let lineHeight {
        style.minimumLineHeight = lineHeight
        style.maximumLineHeight = lineHeight
    }
    return NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): f,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): colour,
        .paragraphStyle: style,
    ])
}

// The note's lines, as the browser wraps them at 440.
let noteText = attributed(note, noteFont, rgba(0x76787e), lineHeight: noteSize * noteLineHeight)
let noteSetter = CTFramesetterCreateWithAttributedString(noteText)
let noteFit = CTFramesetterSuggestFrameSizeWithConstraints(noteSetter, CFRange(location: 0, length: 0), nil,
                                                           CGSize(width: noteMaxWidth, height: .greatestFiniteMagnitude), nil)
let noteLines = (noteFit.height / (noteSize * noteLineHeight)).rounded()
let noteHeight = noteLines * noteSize * noteLineHeight

// The column: the row (icon, gap, label), the title, the note; centred in the content.
let labelHeight = normalLineHeight(labelFont)
let rowHeight = icon + iconLabelGap + labelHeight
let titleHeight = normalLineHeight(titleFont)
let columnHeight = rowHeight + columnGap + titleHeight + columnGap + noteHeight
let top = ((height - columnHeight) / 2).rounded()
let rowWidth = icon + rowGap + arrowWidth + rowGap + icon
let rowLeft = (width - rowWidth) / 2
let appCentre = CGPoint(x: rowLeft + icon / 2, y: top + icon / 2)
let applicationsCentre = CGPoint(x: rowLeft + icon + rowGap + arrowWidth + rowGap + icon / 2, y: top + icon / 2)
let arrowOrigin = CGPoint(x: rowLeft + icon + rowGap, y: top + (rowHeight - arrowHeight) / 2)
let titleTop = top + rowHeight + columnGap
let noteTop = titleTop + titleHeight + columnGap

func render(scale: CGFloat) -> Data {
    let w = Int(width * scale), h = Int(height * scale)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { fail("no bitmap context") }
    // Top-left origin, in points.
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: scale, y: -scale)

    // #0f0f11, then the lilac wash: an ellipse 500 x 260 at the top centre, 10% to transparent at 70%.
    ctx.setFillColor(rgba(0x0f0f11))
    ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    ctx.saveGState()
    ctx.translateBy(x: width / 2, y: 0)
    ctx.scaleBy(x: 1, y: 260 / 500)
    let wash = CGGradient(colorsSpace: space, colors: [rgba(0xceacf7, 0.10), rgba(0xceacf7, 0)] as CFArray,
                          locations: [0, 1])!
    ctx.drawRadialGradient(wash, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 500 * 0.7, options: [])
    ctx.restoreGState()

    // The arrow: the dashed line in the gradient, then the chevron.
    ctx.saveGState()
    ctx.translateBy(x: arrowOrigin.x, y: arrowOrigin.y)
    ctx.setLineWidth(2)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    let line = CGMutablePath()
    line.move(to: CGPoint(x: 2, y: 12))
    line.addLine(to: CGPoint(x: 110, y: 12))
    ctx.saveGState()
    ctx.addPath(line.copy(dashingWithPhase: 0, lengths: [4, 6]).copy(strokingWithWidth: 2, lineCap: .round,
                                                                       lineJoin: .round, miterLimit: 10))
    ctx.clip()
    let stroke = CGGradient(colorsSpace: space, colors: [rgba(0xf9c9a9), rgba(0xceacf7)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(stroke, start: CGPoint(x: 2, y: 12), end: CGPoint(x: 110, y: 12),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
    ctx.setStrokeColor(rgba(0xceacf7))
    ctx.move(to: CGPoint(x: 104, y: 5))
    ctx.addLine(to: CGPoint(x: 114, y: 12))
    ctx.addLine(to: CGPoint(x: 104, y: 19))
    ctx.strokePath()
    ctx.restoreGState()

    // Text: CoreText draws with a bottom-left origin, so flip back around each block.
    func draw(_ text: NSAttributedString, top: CGFloat, height blockHeight: CGFloat, width blockWidth: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: 0, y: top + blockHeight)
        ctx.scaleBy(x: 1, y: -1)
        let rect = CGRect(x: (width - blockWidth) / 2, y: 0, width: blockWidth, height: blockHeight)
        let setter = CTFramesetterCreateWithAttributedString(text)
        let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), CGPath(rect: rect, transform: nil), nil)
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
    }
    draw(attributed(title, titleFont, rgba(0xf4f4f5)), top: titleTop, height: titleHeight, width: width)
    draw(noteText, top: noteTop, height: noteHeight, width: noteMaxWidth)

    guard let image = ctx.makeImage() else { fail("no image") }
    let rep = NSBitmapImageRep(cgImage: image)
    rep.size = NSSize(width: width, height: height)  // 72 dpi at 1x, 144 at 2x
    guard let png = rep.representation(using: .png, properties: [:]) else { fail("no png") }
    return png
}

do {
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    try render(scale: 1).write(to: out.appendingPathComponent("background.png"))
    try render(scale: 2).write(to: out.appendingPathComponent("background@2x.png"))
    let layout: [String: Any] = [
        "window": [Int(width), Int(height)], "iconSize": Int(icon), "textSize": Int(labelSize),
        "app": [Int(appCentre.x.rounded()), Int(appCentre.y.rounded())],
        "applications": [Int(applicationsCentre.x.rounded()), Int(applicationsCentre.y.rounded())],
    ]
    let json = try JSONSerialization.data(withJSONObject: layout, options: [.sortedKeys])
    try json.write(to: out.appendingPathComponent("layout.json"))
    print(String(decoding: json, as: UTF8.self))
} catch {
    fail(error.localizedDescription)
}
