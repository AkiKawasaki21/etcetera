// Draws the app icon: carbon-copy blue ditto marks on ledger paper.
// Usage: swift scripts/make_icon.swift <output folder>.iconset

import AppKit

func drawIcon(side: CGFloat) {
    let tile = NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 0.098, dy: side * 0.098)
    let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = side * 0.02
    shadow.shadowOffset = NSSize(width: 0, height: -side * 0.01)
    shadow.set()
    NSColor(srgbRed: 0.988, green: 0.984, blue: 0.969, alpha: 1).setFill()
    shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    shape.addClip()
    NSColor(srgbRed: 0.87, green: 0.855, blue: 0.81, alpha: 1).setFill()
    for line in 1...4 {
        let y = tile.minY + tile.height * CGFloat(line) / 5
        NSRect(x: tile.minX, y: y, width: tile.width, height: max(1, side * 0.006)).fill()
    }
    // Two slanted strokes, written with a broad nib.
    let ink = NSColor(srgbRed: 0.169, green: 0.247, blue: 0.839, alpha: 1)
    for (offset, alpha) in [(-0.13, 1.0), (0.13, 0.55)] {
        let x = tile.midX + tile.width * offset, width = tile.width * 0.125
        let stroke = NSBezierPath()
        stroke.move(to: NSPoint(x: x + width * 0.95, y: tile.midY + tile.height * 0.2))
        stroke.line(to: NSPoint(x: x - width * 0.1, y: tile.midY + tile.height * 0.2))
        stroke.line(to: NSPoint(x: x - width * 0.75, y: tile.midY - tile.height * 0.2))
        stroke.line(to: NSPoint(x: x - width * 0.25, y: tile.midY - tile.height * 0.2))
        stroke.close()
        ink.withAlphaComponent(alpha).setFill()
        stroke.fill()
    }
}

guard let output = CommandLine.arguments.dropFirst().first else {
    fatalError("Usage: swift make_icon.swift <folder>.iconset")
}
let folder = URL(filePath: output)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { fatalError("Could not make a \(pixels) pixel image") }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        drawIcon(side: CGFloat(pixels))
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: name))
    }
}
