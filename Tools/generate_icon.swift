#!/usr/bin/env swift
// Generates the app icon: a tightly-kerned serif "Kn" pair on printshop ink,
// with kerning-guide ticks — the name, practiced. Idempotent output:
//   Kern/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
import AppKit

let size = CGFloat(1024)
let out = "Kern/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png"

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
else { fatalError("bitmap") }

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

// Ink-dark vertical gradient (the Print Shop world).
let gradient = NSGradient(colors: [rgb(0x2E2E35), rgb(0x16161A)])!
gradient.draw(in: NSRect(x: 0, y: 0, width: size, height: size), angle: -90)

// Faint baseline + cap-height guides, like a type specimen sheet.
let guide = rgb(0xF5F1E8).withAlphaComponent(0.10)
guide.setStroke()
for y: CGFloat in [300, 704] {
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 96, y: y))
    line.line(to: NSPoint(x: size - 96, y: y))
    line.lineWidth = 6
    line.stroke()
}

// The pair. Serif, hand-tightened so the n tucks under the K's arm.
let text = NSAttributedString(
    string: "Kn",
    attributes: [
        .font: NSFont(descriptor: NSFontDescriptor(name: "Georgia-Bold", size: 560), size: 560)
            ?? NSFont.systemFont(ofSize: 560, weight: .bold),
        .foregroundColor: rgb(0xF5F1E8),
        .kern: -74,
    ])
let bounds = text.boundingRect(with: NSSize(width: size, height: size))
text.draw(at: NSPoint(x: (size - bounds.width) / 2 - 12, y: 300 - 148))

// Kerning-guide ticks in ink red under the pair's meeting point.
let accent = rgb(0xC8442A)
accent.setFill()
for x: CGFloat in [472, 512, 552] {
    NSBezierPath(rect: NSRect(x: x, y: 236, width: 16, height: 40)).fill()
}

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
try! FileManager.default.createDirectory(
    atPath: (out as NSString).deletingLastPathComponent,
    withIntermediateDirectories: true)
try! png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
