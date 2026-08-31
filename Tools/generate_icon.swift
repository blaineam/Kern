#!/usr/bin/env swift
// Generates the app icon: a tightly-kerned serif "Kn" pair on printshop ink,
// with a red kerning-gap mark at the pair's meeting point — the name,
// practiced. Idempotent output:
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

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// Ink-dark vertical gradient (the Print Shop world).
NSGradient(colors: [rgb(0x2B2B33), rgb(0x131318)])!
    .draw(in: NSRect(x: 0, y: 0, width: size, height: size), angle: -90)

// Type + metrics. Kern tight enough to feel expert, never colliding.
let fontSize: CGFloat = 470
let font = NSFont(descriptor: NSFontDescriptor(name: "Georgia-Bold", size: fontSize), size: fontSize)
    ?? NSFont.systemFont(ofSize: fontSize, weight: .bold)
let ink = rgb(0xF5F1E8)
let kernValue: CGFloat = -34

let pair = NSAttributedString(
    string: "Kn", attributes: [.font: font, .foregroundColor: ink, .kern: kernValue])
let kAlone = NSAttributedString(string: "K", attributes: [.font: font])
let pairWidth = pair.size().width
let kWidth = kAlone.size().width

// Optical centering: center the glyph band (baseline→cap) in the canvas.
let capHeight = font.capHeight
let baselineY = (size - capHeight) / 2
let originX = (size - pairWidth) / 2
let originY = baselineY + font.descender  // draw origin includes the descender

// Specimen-sheet guides: baseline + cap height, full width, behind the pair.
let guide = ink.withAlphaComponent(0.12)
guide.setStroke()
for y in [baselineY, baselineY + capHeight] {
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 72, y: y))
    line.line(to: NSPoint(x: size - 72, y: y))
    line.lineWidth = 5
    line.stroke()
}

pair.draw(at: NSPoint(x: originX, y: originY))

// The kerning mark: a proofreader's caret in ink red, apex kissing the
// baseline exactly where the pair meets — "adjust the space here."
let accent = rgb(0xC8442A)
let gapX = originX + kWidth + kernValue / 2 + 2
let caretHalf: CGFloat = 34
let caretHeight: CGFloat = 52
let caretStroke: CGFloat = 14

accent.setStroke()
let caret = NSBezierPath()
caret.move(to: NSPoint(x: gapX - caretHalf, y: baselineY - 18 - caretHeight))
caret.line(to: NSPoint(x: gapX, y: baselineY - 18))
caret.line(to: NSPoint(x: gapX + caretHalf, y: baselineY - 18 - caretHeight))
caret.lineWidth = caretStroke
caret.lineCapStyle = .round
caret.lineJoinStyle = .round
caret.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
try! FileManager.default.createDirectory(
    atPath: (out as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
try! png.write(to: URL(fileURLWithPath: out))
print(String(format: "wrote %@ (pair %.0fpt wide, gap mark at x=%.0f)", out, pairWidth, gapX))
