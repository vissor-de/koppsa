// Renders the macOS app icon from design/brand/Icon.dc.html ("Paper on ink", the dark tile,
// the variant the board's "macOS sizes" column uses). Every number below is the board's own,
// in its 300 px drawing: tile 300 radius 67.5 #0d0d0d; paper square 210 radius 61.13 #ffffff,
// centred; ink disc at 8.21 size 193.57; four paper dots size 38.5. No shadow, no effects.
//
// The board's tile is the whole icon. For macOS 26 (AppIcon.icon) the full square is the tile: the
// system draws the rounded shape, and nothing there is pre-rounded or has a margin. Two layers:
//   background  the ink colour, full bleed (the .icon's fill);
//   foreground  the paper symbol on transparent: the paper square with the disc cut out (the ink
//               shows through) and the four dots, at 210/300 of the square, centred.
//
// Writes, from the repository root (or the folder given as the first argument):
//   App/Resources/AppIcon.icon                       Icon Composer icon (macOS 26 and later)
//   App/Resources/Assets.xcassets/AppIcon.appiconset the fallback, 16 to 1024 px (macOS 14, 15): those
//                                                    systems draw it as it is, so it is the rounded tile
//                                                    pre-shaped (Audit 3, D90): 824 of 1024, centred with
//                                                    100 transparent around it, radius 67.5 of the
//                                                    board's 300 (about 185 px at 1024)
//   scripts/app-icon-foreground.svg, .png            the foreground layer, vector and 1024 px
//   scripts/app-icon.png                             the full-bleed composite, 1024 px
//
// Usage: swift scripts/render-app-icon.swift [repository root]
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let board: CGFloat = 300
let inkHex = "#0d0d0d", paperHex = "#ffffff"
let inkByte: CGFloat = 0x0d
let ink = CGColor(srgbRed: inkByte / 255, green: inkByte / 255, blue: inkByte / 255, alpha: 1)
let paper = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
let square: CGFloat = 210, squareRadius: CGFloat = 61.13
let squareOrigin = (board - square) / 2   // centred in the tile (flex centring)
let discInset: CGFloat = 8.21, disc: CGFloat = 193.57
let dot: CGFloat = 38.5
let dots: [(CGFloat, CGFloat)] = [(85.75, 44.90), (44.90, 85.75), (126.59, 85.75), (85.75, 126.59)]
/// Audit 3, D90: the macOS 14 and 15 tile: 824 of a 1024 canvas, 100 around it, the board's radius.
let tileCanvas: CGFloat = 1024, tileSize: CGFloat = 824
let tileRadius: CGFloat = 67.5

/// The foreground as an SVG on a 1024 canvas (Icon Composer's), from the same numbers.
func foregroundSVG() -> String {
    let k = 1024 / board
    func f(_ v: CGFloat) -> String { String(format: "%.3f", v * k) }
    let o = squareOrigin
    let c = o + discInset + disc / 2, r = disc / 2
    // The paper square with the disc cut out (even-odd), then the dots.
    let rr = squareRadius
    let squarePath = "M\(f(o + rr)) \(f(o))H\(f(o + square - rr))A\(f(rr)) \(f(rr)) 0 0 1 \(f(o + square)) \(f(o + rr))"
        + "V\(f(o + square - rr))A\(f(rr)) \(f(rr)) 0 0 1 \(f(o + square - rr)) \(f(o + square))"
        + "H\(f(o + rr))A\(f(rr)) \(f(rr)) 0 0 1 \(f(o)) \(f(o + square - rr))"
        + "V\(f(o + rr))A\(f(rr)) \(f(rr)) 0 0 1 \(f(o + rr)) \(f(o))Z"
    let discPath = "M\(f(c - r)) \(f(c))A\(f(r)) \(f(r)) 0 1 0 \(f(c + r)) \(f(c))A\(f(r)) \(f(r)) 0 1 0 \(f(c - r)) \(f(c))Z"
    var s = """
    <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
      <path fill="\(paperHex)" fill-rule="evenodd" d="\(squarePath)\(discPath)"/>

    """
    for (x, y) in dots {
        s += "  <circle cx=\"\(f(o + x + dot / 2))\" cy=\"\(f(o + y + dot / 2))\" r=\"\(f(dot / 2))\" fill=\"\(paperHex)\"/>\n"
    }
    return s + "</svg>\n"
}

/// Draws the icon at `pixels` square: the ink background (full bleed) when `background`, then the foreground.
/// `tiled` (the macOS 14 and 15 set) draws the board's rounded tile, 824 of 1024 and centred, on transparent.
func image(pixels: Int, background: Bool, tiled: Bool = false) throws -> CGImage {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw NSError(domain: "icon", code: 1)
    }
    // Flip so the board's top-left coordinates apply directly.
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: 1, y: -1)
    if tiled {
        let side = CGFloat(pixels) * tileSize / tileCanvas
        let margin = (CGFloat(pixels) - side) / 2
        ctx.translateBy(x: margin, y: margin)
        ctx.scaleBy(x: side / board, y: side / board)
    } else {
        let k = CGFloat(pixels) / board
        ctx.scaleBy(x: k, y: k)
    }
    ctx.setShouldAntialias(true)

    if tiled {
        ctx.setFillColor(ink)
        ctx.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: board, height: board),
                           cornerWidth: tileRadius, cornerHeight: tileRadius, transform: nil))
        ctx.fillPath()
    } else if background {
        ctx.setFillColor(ink)
        ctx.fill(CGRect(x: 0, y: 0, width: board, height: board))
    }
    let o = squareOrigin
    let path = CGMutablePath()
    path.addRoundedRect(in: CGRect(x: o, y: o, width: square, height: square),
                        cornerWidth: squareRadius, cornerHeight: squareRadius)
    path.addEllipse(in: CGRect(x: o + discInset, y: o + discInset, width: disc, height: disc))
    ctx.setFillColor(paper)
    ctx.addPath(path)
    ctx.fillPath(using: .evenOdd)
    for (x, y) in dots {
        ctx.fillEllipse(in: CGRect(x: o + x, y: o + y, width: dot, height: dot))
    }
    guard let image = ctx.makeImage() else { throw NSError(domain: "icon", code: 2) }
    return image
}

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "icon", code: 3)
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { throw NSError(domain: "icon", code: 4) }
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath,
               isDirectory: true)
let resources = root.appendingPathComponent("App/Resources")
let fm = FileManager.default

// 1. The legacy set (macOS 14 and 15 draw it as it is): the rounded tile, pre-shaped (Audit 3, D90).
let set = resources.appendingPathComponent("Assets.xcassets/AppIcon.appiconset")
try fm.createDirectory(at: set, withIntermediateDirectories: true)
var entries: [String] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try writePNG(image(pixels: points * scale, background: true, tiled: true), to: set.appendingPathComponent(name))
        entries.append("""
            { "idiom" : "mac", "size" : "\(points)x\(points)", "scale" : "\(scale)x", "filename" : "\(name)" }
        """)
    }
}
try """
{
  "images" : [
\(entries.joined(separator: ",\n"))
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}

""".write(to: set.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

// 2. The Icon Composer icon: the ink fill, one group with the foreground, flat (no glass, specular,
//    shadow or translucency). Dark uses the same fill and art; tinted is left to the system.
let icon = resources.appendingPathComponent("AppIcon.icon")
let assets = icon.appendingPathComponent("Assets")
try? fm.removeItem(at: icon)
try fm.createDirectory(at: assets, withIntermediateDirectories: true)
try foregroundSVG().write(to: assets.appendingPathComponent("foreground.svg"), atomically: true, encoding: .utf8)
let inkComponent = String(format: "%.5f", inkByte / 255)
let inkFill = "srgb:\(inkComponent),\(inkComponent),\(inkComponent),1.00000"
try """
{
  "fill" : {
    "solid" : "\(inkFill)"
  },
  "fill-specializations" : [
    {
      "appearance" : "dark",
      "value" : {
        "solid" : "\(inkFill)"
      }
    }
  ],
  "groups" : [
    {
      "layers" : [
        {
          "glass" : false,
          "image-name" : "foreground.svg",
          "name" : "foreground"
        }
      ],
      "shadow" : {
        "kind" : "none",
        "opacity" : 0
      },
      "specular" : false,
      "translucency" : {
        "enabled" : false,
        "value" : 0
      }
    }
  ],
  "supported-platforms" : {
    "squares" : [
      "macOS"
    ]
  }
}

""".write(to: icon.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)

// 3. The masters next to this script.
let scripts = root.appendingPathComponent("scripts")
try foregroundSVG().write(to: scripts.appendingPathComponent("app-icon-foreground.svg"), atomically: true, encoding: .utf8)
try writePNG(image(pixels: 1024, background: false), to: scripts.appendingPathComponent("app-icon-foreground.png"))
try writePNG(image(pixels: 1024, background: true), to: scripts.appendingPathComponent("app-icon.png"))
try? fm.removeItem(at: scripts.appendingPathComponent("app-icon.svg"))

print("Rendered \(entries.count) fallback sizes, AppIcon.icon and the masters")
