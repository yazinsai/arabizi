#!/usr/bin/env swift
import Cocoa

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: make-icon.swift <output.tiff>\n", stderr)
    exit(2)
}

let outputPath = CommandLine.arguments[1]

func renderRep(pixelSize: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: 18, height: 18)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: 18, height: 18)
    NSColor.clear.setFill()
    rect.fill()

    // Rounded border badge with Arabic ع glyph (template black for Light/Dark auto-tinting).
    let badgeRect = NSRect(x: 1, y: 1, width: 16, height: 16)
    let path = NSBezierPath(roundedRect: badgeRect, xRadius: 3.5, yRadius: 3.5)
    NSColor.black.setStroke()
    path.lineWidth = 1.25
    path.stroke()

    let font = NSFont(name: "GeezaPro-Bold", size: 12.5)
        ?? NSFont.systemFont(ofSize: 12.5, weight: .semibold)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.black
    ]
    let glyph = NSAttributedString(string: "ع", attributes: attrs)
    let size = glyph.size()
    let drawPoint = NSPoint(
        x: (18 - size.width) / 2.0,
        y: (18 - size.height) / 2.0 + 0.5
    )
    glyph.draw(at: drawPoint)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let image = NSImage(size: NSSize(width: 18, height: 18))
image.addRepresentation(renderRep(pixelSize: 18))
image.addRepresentation(renderRep(pixelSize: 36))
image.isTemplate = true

guard let tiff = image.tiffRepresentation else {
    fputs("Failed to generate TIFF\n", stderr)
    exit(1)
}
try tiff.write(to: URL(fileURLWithPath: outputPath))
print("Wrote icon: \(outputPath)")
