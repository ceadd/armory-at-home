// Draws the Armory At Home app icon (an original shield + ring mark) and writes the macOS icon set.
// Usage: swift scripts/make-icon.swift App/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outDir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "App/Assets.xcassets/AppIcon.appiconset")
let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])! }

func render(_ px: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(px) / CGFloat(size)
    ctx.scaleBy(x: s, y: s)

    // Tile (Apple grid: 824pt body inside 1024 canvas)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0, 0, 0, 0.35))
    ctx.addPath(tilePath); ctx.setFillColor(rgb(30, 64, 104)); ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    let gradient = CGGradient(colorsSpace: space, colors: [rgb(62, 118, 178), rgb(22, 50, 86)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // soft top sheen
    ctx.setFillColor(rgb(255, 255, 255, 0.06))
    ctx.fillEllipse(in: CGRect(x: -100, y: 560, width: 1224, height: 700))
    ctx.restoreGState()

    // Shield
    let shield = CGMutablePath()
    shield.move(to: CGPoint(x: 512, y: 812))
    shield.addCurve(to: CGPoint(x: 290, y: 730), control1: CGPoint(x: 430, y: 760), control2: CGPoint(x: 350, y: 742))
    shield.addLine(to: CGPoint(x: 290, y: 520))
    shield.addCurve(to: CGPoint(x: 512, y: 212), control1: CGPoint(x: 290, y: 360), control2: CGPoint(x: 400, y: 268))
    shield.addCurve(to: CGPoint(x: 734, y: 520), control1: CGPoint(x: 624, y: 268), control2: CGPoint(x: 734, y: 360))
    shield.addLine(to: CGPoint(x: 734, y: 730))
    shield.addCurve(to: CGPoint(x: 512, y: 812), control1: CGPoint(x: 674, y: 742), control2: CGPoint(x: 594, y: 760))
    shield.closeSubpath()
    ctx.addPath(shield)
    ctx.setFillColor(rgb(255, 255, 255, 0.10))
    ctx.fillPath()
    ctx.addPath(shield)
    ctx.setStrokeColor(rgb(255, 255, 255))
    ctx.setLineWidth(34)
    ctx.setLineJoin(.round)
    ctx.strokePath()

    // Ring sight
    let c = CGPoint(x: 512, y: 520)
    ctx.setStrokeColor(rgb(255, 255, 255))
    ctx.setLineWidth(26)
    ctx.strokeEllipse(in: CGRect(x: c.x - 118, y: c.y - 118, width: 236, height: 236))
    ctx.setLineCap(.round)
    for (dx, dy) in [(0.0, 1.0), (0.0, -1.0), (1.0, 0.0), (-1.0, 0.0)] {
        ctx.move(to: CGPoint(x: c.x + dx * 150, y: c.y + dy * 150))
        ctx.addLine(to: CGPoint(x: c.x + dx * 64, y: c.y + dy * 64))
    }
    ctx.strokePath()
    ctx.setFillColor(rgb(242, 176, 64))
    ctx.fillEllipse(in: CGRect(x: c.x - 26, y: c.y - 26, width: 52, height: 52))
    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
var images: [[String: String]] = []
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        write(render(base * scale), to: outDir.appending(path: name))
        images.append(["idiom": "mac", "scale": "\(scale)x", "size": "\(base)x\(base)", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outDir.appending(path: "Contents.json"))
write(render(512), to: URL(fileURLWithPath: "docs/icon.png"))
print("Wrote icon set to \(outDir.path)")
