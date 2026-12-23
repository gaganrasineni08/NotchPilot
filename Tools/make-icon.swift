// Draws NotchPilot's app icon and writes Resources/AppIcon.icns.
// Usage: xcrun swiftc Tools/make-icon.swift -o /tmp/make-icon && /tmp/make-icon Resources/AppIcon.icns
import AppKit
import SwiftUI

let side: CGFloat = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ v: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
}

func gradient(_ stops: [(CGColor, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map(\.0) as CFArray, locations: stops.map(\.1))!
}

/// The open island: a neck as wide as the notch and a body hanging below it. y points down here.
func island(neck: CGFloat, body: CGFloat, top: CGFloat, shoulder: CGFloat, bottom: CGFloat, radius r: CGFloat, hollow k: CGFloat) -> CGPath {
    let cx = side / 2, n = neck / 2, b = body / 2, p = CGMutablePath()
    p.move(to: CGPoint(x: cx - n, y: top))
    p.addLine(to: CGPoint(x: cx - n, y: shoulder - k))
    p.addQuadCurve(to: CGPoint(x: cx - n - k, y: shoulder), control: CGPoint(x: cx - n, y: shoulder))
    p.addArc(tangent1End: CGPoint(x: cx - b, y: shoulder), tangent2End: CGPoint(x: cx - b, y: shoulder + r), radius: r)
    p.addArc(tangent1End: CGPoint(x: cx - b, y: bottom), tangent2End: CGPoint(x: cx - b + r, y: bottom), radius: r)
    p.addArc(tangent1End: CGPoint(x: cx + b, y: bottom), tangent2End: CGPoint(x: cx + b, y: bottom - r), radius: r)
    p.addArc(tangent1End: CGPoint(x: cx + b, y: shoulder), tangent2End: CGPoint(x: cx + b - r, y: shoulder), radius: r)
    p.addLine(to: CGPoint(x: cx + n + k, y: shoulder))
    p.addQuadCurve(to: CGPoint(x: cx + n, y: shoulder - k), control: CGPoint(x: cx + n, y: shoulder))
    p.addLine(to: CGPoint(x: cx + n, y: top))
    p.closeSubpath()
    return p
}

func draw(_ c: CGContext) {
    c.translateBy(x: 0, y: side)
    c.scaleBy(x: 1, y: -1)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let outline = RoundedRectangle(cornerRadius: 186, style: .continuous).path(in: tile).cgPath

    // Shadow under the tile
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: rgb(0, 0.42))
    c.addPath(outline); c.setFillColor(rgb(0x150B33)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(outline); c.clip()

    // Evening light
    c.drawLinearGradient(gradient([(rgb(0x160C3D), 0), (rgb(0x4B1B8C), 0.34), (rgb(0xE0407E), 0.68), (rgb(0xFF9A4A), 0.9), (rgb(0xFFCF7A), 1)]),
                         start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    func light(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Int, _ a: CGFloat) {
        c.drawRadialGradient(gradient([(rgb(color, a), 0), (rgb(color, 0), 1)]), startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
    }
    light(140, 640, 420, 0x5B2BFF, 0.75)
    light(900, 560, 400, 0x2B6BFF, 0.6)
    light(512, 760, 420, 0xFFE3A0, 0.8)

    // The island, glowing from below
    let shape = island(neck: 262, body: 676, top: 60, shoulder: 232, bottom: 634, radius: 112, hollow: 44)
    for (blur, color, a) in [(120, 0xFFB45A, 0.95), (60, 0xFF4F8B, 0.9), (26, 0xFFF1D6, 0.75)] as [(CGFloat, Int, CGFloat)] {
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -14), blur: blur, color: rgb(color, a))
        c.addPath(shape); c.setFillColor(rgb(0)); c.fillPath()
        c.restoreGState()
    }
    c.saveGState()
    c.addPath(shape); c.clip()
    c.drawLinearGradient(gradient([(rgb(0x000000), 0), (rgb(0x000000), 0.35), (rgb(0x1B1430), 1)]), start: CGPoint(x: 512, y: 200), end: CGPoint(x: 512, y: 634), options: [])
    c.restoreGState()
    c.saveGState()
    c.addPath(shape.copy(strokingWithWidth: 7, lineCap: .round, lineJoin: .round, miterLimit: 2)); c.clip()
    c.drawLinearGradient(gradient([(rgb(0xFFFFFF, 0), 0), (rgb(0xFFFFFF, 0.28), 0.4), (rgb(0xFFFFFF, 0.95), 1)]), start: CGPoint(x: 512, y: 200), end: CGPoint(x: 512, y: 640), options: [])
    c.restoreGState()

    // A record
    let disc = CGPoint(x: 312, y: 434), r: CGFloat = 100
    c.setFillColor(rgb(0x101014)); c.fillEllipse(in: CGRect(x: disc.x - r, y: disc.y - r, width: r * 2, height: r * 2))
    c.setStrokeColor(rgb(0xFFFFFF, 0.34)); c.setLineWidth(5); c.strokeEllipse(in: CGRect(x: disc.x - r, y: disc.y - r, width: r * 2, height: r * 2).insetBy(dx: 2.5, dy: 2.5))
    for k in [0.84, 0.7, 0.57] as [CGFloat] {
        c.setStrokeColor(rgb(0xFFFFFF, 0.16)); c.setLineWidth(3)
        c.strokeEllipse(in: CGRect(x: disc.x - r * k, y: disc.y - r * k, width: r * 2 * k, height: r * 2 * k))
    }
    c.saveGState()
    c.addEllipse(in: CGRect(x: disc.x - 45, y: disc.y - 45, width: 90, height: 90)); c.clip()
    c.drawLinearGradient(gradient([(rgb(0xFFD166), 0), (rgb(0xFF4F7B), 1)]), start: CGPoint(x: disc.x, y: disc.y - 45), end: CGPoint(x: disc.x, y: disc.y + 45), options: [])
    c.restoreGState()
    c.setFillColor(rgb(0x15101F)); c.fillEllipse(in: CGRect(x: disc.x - 10, y: disc.y - 10, width: 20, height: 20))

    // Sound
    let bars: [(h: CGFloat, color: Int)] = [(74, 0xFF5C8A), (152, 0xFF7A5C), (206, 0xFFA24A), (126, 0xFFC857), (62, 0xFFE28A)]
    for (i, b) in bars.enumerated() {
        let x = 427 + CGFloat(i) * 37, rect = CGRect(x: x, y: 434 - b.h / 2, width: 22, height: b.h)
        c.saveGState()
        c.setShadow(offset: .zero, blur: 20, color: rgb(b.color, 0.9))
        c.addPath(CGPath(roundedRect: rect, cornerWidth: 11, cornerHeight: 11, transform: nil)); c.setFillColor(rgb(b.color)); c.fillPath()
        c.restoreGState()
    }

    // A timer ring
    let ring = CGPoint(x: 714, y: 434)
    c.setLineWidth(30); c.setLineCap(.round)
    c.setStrokeColor(rgb(0xFFFFFF, 0.16)); c.addArc(center: ring, radius: 78, startAngle: 0, endAngle: .pi * 2, clockwise: false); c.strokePath()
    c.saveGState()
    c.setShadow(offset: .zero, blur: 22, color: rgb(0x3DF0C0, 0.9))
    c.setStrokeColor(rgb(0x4BF3C3)); c.addArc(center: ring, radius: 78, startAngle: -.pi / 2, endAngle: .pi * 0.86, clockwise: false); c.strokePath()
    c.restoreGState()

    // The dock of tabs below
    let dock = CGRect(x: 324, y: 716, width: 376, height: 112), tiles = [0xFF4F7B, 0x3D9BFF, 0xFFC02E, 0x2ED180]
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: rgb(0x5A1030, 0.55))
    c.addPath(CGPath(roundedRect: dock, cornerWidth: 56, cornerHeight: 56, transform: nil)); c.setFillColor(rgb(0x1B1026, 0.86)); c.fillPath()
    c.restoreGState()
    c.addPath(CGPath(roundedRect: dock.insetBy(dx: 2, dy: 2), cornerWidth: 54, cornerHeight: 54, transform: nil)); c.setStrokeColor(rgb(0xFFFFFF, 0.38)); c.setLineWidth(4); c.strokePath()
    for (i, t) in tiles.enumerated() {
        let box = CGRect(x: 354 + CGFloat(i) * 84, y: 740, width: 64, height: 64)
        c.addPath(RoundedRectangle(cornerRadius: 20, style: .continuous).path(in: box).cgPath); c.setFillColor(rgb(t)); c.fillPath()
        c.saveGState()
        c.addPath(RoundedRectangle(cornerRadius: 20, style: .continuous).path(in: box).cgPath); c.clip()
        c.drawLinearGradient(gradient([(rgb(0xFFFFFF, 0.42), 0), (rgb(0xFFFFFF, 0), 1)]), start: CGPoint(x: 0, y: 740), end: CGPoint(x: 0, y: 786), options: [])
        c.restoreGState()
    }

    // Light on the upper edge of the tile
    c.addPath(outline.copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 2)); c.clip()
    c.drawLinearGradient(gradient([(rgb(0xFFFFFF, 0.5), 0), (rgb(0xFFFFFF, 0.05), 0.4), (rgb(0xFFFFFF, 0.25), 1)]), start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    c.restoreGState()
}

func picture(_ px: Int) -> Data {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    if px == Int(side) { draw(c) } else {
        // Shadows don't scale with the context, so every size comes from the full-size drawing.
        let big = CGContext(data: nil, width: Int(side), height: Int(side), bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(big)
        c.draw(big.makeImage()!, in: CGRect(x: 0, y: 0, width: px, height: px))
    }
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.icns")
let set = FileManager.default.temporaryDirectory.appendingPathComponent("NotchPilot-\(UUID().uuidString).iconset", isDirectory: true)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try! picture(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try! picture(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", out.path]
try! p.run()
p.waitUntilExit()
if CommandLine.arguments.count > 2 { try! picture(1024).write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }
try? FileManager.default.removeItem(at: set)
print(p.terminationStatus == 0 ? "Wrote \(out.path)" : "iconutil failed")
