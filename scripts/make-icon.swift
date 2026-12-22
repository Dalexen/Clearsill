// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Draws the app icon, a chart of dots standing on a sill, at every size macOS needs.
// Usage: swift scripts/make-icon.swift <output.iconset>

import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// Draws on a 1024-point canvas with the origin at the bottom left.
func draw() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(colors: [color(0x050505), color(0x2A2A2A)])!.draw(in: tile, angle: 90)

    // Columns of dots. The coloured ones are in use, and the grey ones are free.
    let columns: [(color: UInt32, used: Int)] = [(0x338CED, 4), (0xE24D8B, 2), (0xE76624, 5), (0x00A888, 3), (0xD28E05, 1)]
    for (x, column) in columns.enumerated() {
        for y in 0..<5 {
            (y < column.used ? color(column.color) : color(0xFFFFFF, 0.16)).setFill()
            NSBezierPath(ovalIn: NSRect(x: 249 + x * 111, y: 344 + y * 98, width: 82, height: 82)).fill()
        }
    }

    // The sill.
    color(0xFFFFFF).setFill()
    NSBezierPath(roundedRect: NSRect(x: 212, y: 236, width: 600, height: 64), xRadius: 32, yRadius: 32).fill()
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
