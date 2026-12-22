// SPDX-License-Identifier: GPL-3.0-only
// Part of Clearsill.
//
// Draws the app icon, a window squeegee wiping away coloured dots, at every size macOS needs.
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

    // Dots below the blade are still to be wiped. Faint traces remain above it,
    // except behind the handle.
    let columns: [UInt32] = [0x338CED, 0xE24D8B, 0xE76624, 0x00A888, 0xD28E05]
    for (x, column) in columns.enumerated() {
        for y in 0..<5 where y < 2 || x != 2 {
            (y < 2 ? color(column) : color(0xFFFFFF, 0.09)).setFill()
            NSBezierPath(ovalIn: NSRect(x: 180 + x * 140, y: 176 + y * 140, width: 104, height: 104)).fill()
        }
    }

    // The squeegee: a rubber edge, the bar that holds it, and a handle with a wider grip.
    func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height), xRadius: radius, yRadius: radius).fill()
    }
    color(0x9A9A9A).setFill()
    bar(196, 446, 632, 60, radius: 16)
    color(0xFFFFFF).setFill()
    bar(164, 480, 696, 92, radius: 46)
    bar(476, 540, 72, 160, radius: 20)
    bar(456, 636, 112, 212, radius: 56)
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
