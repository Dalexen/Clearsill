// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Draws the app icon, an open window above a sill, at every size macOS needs.
// Usage: swift scripts/make-icon.swift <output.iconset>

import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// Draws on a 1024-point canvas with the origin at the bottom left.
func draw() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(colors: [color(0x0B5FC4), color(0x2FA8E8), color(0x9BE3F2)])!.draw(in: tile, angle: 90)
    tile.addClip()

    // The sun, seen partly through the pane.
    NSGradient(colors: [color(0xFFF3C4), color(0xFFB648)])!
        .draw(in: NSBezierPath(ovalIn: NSRect(x: 540, y: 520, width: 250, height: 250)), angle: -90)

    // The window: two panes of glass in a pale frame.
    let frame = NSBezierPath(roundedRect: NSRect(x: 262, y: 318, width: 500, height: 480), xRadius: 56, yRadius: 56)
    for x in [286.0, 524.0] {
        let pane = NSBezierPath(roundedRect: NSRect(x: x, y: 342, width: 214, height: 432), xRadius: 34, yRadius: 34)
        NSGradient(colors: [color(0xFFFFFF, 0.16), color(0xFFFFFF, 0.5)])!.draw(in: pane, angle: 65)
    }
    color(0xFFFFFF, 0.95).setStroke()
    frame.lineWidth = 30
    frame.stroke()
    let bar = NSBezierPath()
    bar.move(to: NSPoint(x: 512, y: 330))
    bar.line(to: NSPoint(x: 512, y: 786))
    bar.lineWidth = 24
    bar.stroke()

    // The sill, with a soft shadow below it.
    let shadow = NSShadow()
    shadow.shadowColor = color(0x06356F, 0.45)
    shadow.shadowBlurRadius = 34
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.set()
    color(0xFFFFFF).setFill()
    NSBezierPath(roundedRect: NSRect(x: 196, y: 250, width: 632, height: 72), xRadius: 36, yRadius: 36).fill()
}

let output = URL(filePath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appending(path: name))
    }
}
