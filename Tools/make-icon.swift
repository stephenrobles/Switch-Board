// Draws the Switch Board app icon (a MultiView as lit switcher keys) at every size the app and
// the website need. Run from the repo root:
//     swift Tools/make-icon.swift
// Writes Switch Board/Assets.xcassets/AppIcon.appiconset/icon_*.png (macOS template: the rounded
// square at 824/1024 of the canvas with a soft shadow) and a full-bleed Design/icon-1024.png.
import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: min(radius, r.width / 2), cornerHeight: min(radius, r.height / 2), transform: nil)
}

/// Apple's continuous-corner icon shape, approximated.
func squircle(_ rect: CGRect) -> CGPath {
    let r = rect.width * 0.2237
    let k: CGFloat = 0.62
    let p = CGMutablePath()
    let minX = rect.minX, maxX = rect.maxX, minY = rect.minY, maxY = rect.maxY
    p.move(to: CGPoint(x: minX + r, y: maxY))
    p.addLine(to: CGPoint(x: maxX - r, y: maxY))
    p.addCurve(to: CGPoint(x: maxX, y: maxY - r), control1: CGPoint(x: maxX - r + r * k, y: maxY), control2: CGPoint(x: maxX, y: maxY - r + r * k))
    p.addLine(to: CGPoint(x: maxX, y: minY + r))
    p.addCurve(to: CGPoint(x: maxX - r, y: minY), control1: CGPoint(x: maxX, y: minY + r - r * k), control2: CGPoint(x: maxX - r + r * k, y: minY))
    p.addLine(to: CGPoint(x: minX + r, y: minY))
    p.addCurve(to: CGPoint(x: minX, y: minY + r), control1: CGPoint(x: minX + r - r * k, y: minY), control2: CGPoint(x: minX, y: minY + r - r * k))
    p.addLine(to: CGPoint(x: minX, y: maxY - r))
    p.addCurve(to: CGPoint(x: minX + r, y: maxY), control1: CGPoint(x: minX, y: maxY - r + r * k), control2: CGPoint(x: minX + r - r * k, y: maxY))
    p.closeSubpath()
    return p
}

/// Draws the icon artwork into `rect`, designed on a 1024-point grid: a MultiView seen as lit
/// switcher keys, with Preview green and Program red above a row of four inputs.
func drawIcon(_ ctx: CGContext, in rect: CGRect, shadow: Bool) {
    let s = rect.width / 1024
    let shape = squircle(rect)
    if shadow {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 22 * s, color: rgb(0x000000, 0.32))
        ctx.setFillColor(rgb(0x1B1E24))
        ctx.addPath(shape)
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    let body = CGGradient(colorsSpace: cs, colors: [rgb(0x3B4049), rgb(0x16181D)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(body, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY), options: [])

    func key(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ top: UInt32, _ bottom: UInt32, glow: UInt32?) {
        let box = CGRect(x: rect.minX + x * s, y: rect.minY + y * s, width: w * s, height: h * s)
        let path = rounded(box, 44 * s)
        ctx.saveGState()
        ctx.setShadow(offset: glow == nil ? CGSize(width: 0, height: -8 * s) : .zero, blur: (glow == nil ? 18 : 70) * s, color: rgb(glow ?? 0x000000, glow == nil ? 0.5 : 0.75))
        ctx.addPath(path)
        ctx.setFillColor(rgb(bottom))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let fill = CGGradient(colorsSpace: cs, colors: [rgb(top), rgb(bottom)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(fill, start: CGPoint(x: box.midX, y: box.maxY), end: CGPoint(x: box.midX, y: box.minY), options: [])
        ctx.restoreGState()
    }
    let margin: CGFloat = 152, gap: CGFloat = 40
    let wide = (1024 - 2 * margin - gap) / 2
    key(margin, 452, wide, 380, 0x4BE07A, 0x17A046, glow: 0x2BD562)
    key(margin + wide + gap, 452, wide, 380, 0xFF6A5E, 0xDB1F1B, glow: 0xFF3B30)
    let small = (1024 - 2 * margin - 3 * gap) / 4
    for index in 0..<4 {
        key(margin + CGFloat(index) * (small + gap), 192, small, 220, 0xF4F6FA, 0xB9C0CC, glow: nil)
    }
    ctx.restoreGState()
}

func render(size: Int, inset: CGFloat, shadow: Bool) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let canvas = CGRect(x: 0, y: 0, width: size, height: size)
    drawIcon(ctx, in: canvas.insetBy(dx: canvas.width * inset, dy: canvas.height * inset), shadow: shadow)
    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(url.path)")
}

// macOS icon template: artwork at 824/1024 of the canvas, shadow included.
let iconset = root.appendingPathComponent("Switch Board/Assets.xcassets/AppIcon.appiconset")
let macInset = (1 - 824.0 / 1024.0) / 2
for size in [16, 32, 64, 128, 256, 512, 1024] {
    write(render(size: size, inset: macInset, shadow: true), to: iconset.appendingPathComponent("icon_\(size).png"))
}
let contents = """
{
  "images" : [
    { "idiom" : "mac", "size" : "16x16", "scale" : "1x", "filename" : "icon_16.png" },
    { "idiom" : "mac", "size" : "16x16", "scale" : "2x", "filename" : "icon_32.png" },
    { "idiom" : "mac", "size" : "32x32", "scale" : "1x", "filename" : "icon_32.png" },
    { "idiom" : "mac", "size" : "32x32", "scale" : "2x", "filename" : "icon_64.png" },
    { "idiom" : "mac", "size" : "128x128", "scale" : "1x", "filename" : "icon_128.png" },
    { "idiom" : "mac", "size" : "128x128", "scale" : "2x", "filename" : "icon_256.png" },
    { "idiom" : "mac", "size" : "256x256", "scale" : "1x", "filename" : "icon_256.png" },
    { "idiom" : "mac", "size" : "256x256", "scale" : "2x", "filename" : "icon_512.png" },
    { "idiom" : "mac", "size" : "512x512", "scale" : "1x", "filename" : "icon_512.png" },
    { "idiom" : "mac", "size" : "512x512", "scale" : "2x", "filename" : "icon_1024.png" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}

"""
try! contents.write(to: iconset.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

// Full-bleed 1024 px version for the README and listings.
write(render(size: 1024, inset: 0, shadow: false), to: root.appendingPathComponent("Design/icon-1024.png"))
