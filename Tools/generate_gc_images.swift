#!/usr/bin/env swift
// Game Center artwork: 512×512 letterpress blocks — ink field, cream glyph,
// the red proofreader's caret as the maker's mark. One PNG per vendor id in
// AppStore/gamecenter-images/, uploaded by `rocket gc Kern`. Deterministic;
// always overwrites.
import AppKit

let outDir = "AppStore/gamecenter-images"
let size = CGFloat(512)

// vendorIdentifier : (SF Symbol, accent hex)
let art: [(id: String, symbol: String, accent: UInt32)] = [
    ("kern.daily.combined", "trophy.fill", 0xE8C547),
    ("kern.daily.wheel", "circle.hexagongrid.fill", 0xFF9E5E),
    ("kern.daily.search", "square.grid.3x3.topleft.filled", 0x35C4B5),
    ("kern.daily.chain", "point.topleft.down.to.point.bottomright.curvepath.fill", 0x8B5CF6),
    ("kern.alltime.ems", "sum", 0xC8442A),
    ("kern.achievement.keming", "textformat.abc", 0xC8442A),
    ("kern.achievement.first_ligature", "link", 0xE8842C),
    ("kern.achievement.em_dash", "minus", 0xF5F1E8),
    ("kern.achievement.full_bleed", "rectangle.inset.filled", 0xD64545),
    ("kern.achievement.font_of_knowledge", "books.vertical.fill", 0xB08D57),
    ("kern.achievement.leading", "arrow.up.and.down.text.horizontal", 0x7FB069),
    ("kern.achievement.deep_current", "water.waves", 0x35C4B5),
    ("kern.achievement.old_growth", "tree.fill", 0x7FB069),
    ("kern.achievement.golden_hour", "sun.horizon.fill", 0xFF9E5E),
    ("kern.achievement.dune_walker", "sun.max.fill", 0xE0A458),
    ("kern.achievement.card_catalog", "archivebox.fill", 0xB08D57),
    ("kern.achievement.perennial", "leaf.fill", 0xF2C14E),
    ("kern.achievement.meander", "wave.3.right", 0x63C7B2),
    ("kern.achievement.galley_proof", "printer.fill", 0xC8442A),
]

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

for entry in art {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { fatalError("bitmap") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    NSGradient(colors: [rgb(0x2B2B33), rgb(0x131318)])!
        .draw(in: NSRect(x: 0, y: 0, width: size, height: size), angle: -90)

    // The letterpress block: inset rounded plate with a bevel of two strokes.
    let plate = NSRect(x: 56, y: 56, width: size - 112, height: size - 112)
    let platePath = NSBezierPath(roundedRect: plate, xRadius: 44, yRadius: 44)
    rgb(0x1D1D23).setFill()
    platePath.fill()
    rgb(0xF5F1E8, 0.16).setStroke()
    platePath.lineWidth = 3
    platePath.stroke()
    let inner = NSBezierPath(
        roundedRect: plate.insetBy(dx: 14, dy: 14), xRadius: 34, yRadius: 34)
    rgb(entry.accent, 0.55).setStroke()
    inner.lineWidth = 2
    inner.stroke()

    // Glyph, cream with the item's accent as a soft underglow.
    let config = NSImage.SymbolConfiguration(pointSize: 190, weight: .semibold)
    if let symbol = NSImage(systemSymbolName: entry.symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let tinted = NSImage(size: symbol.size)
        tinted.lockFocus()
        symbol.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
        rgb(0xF5F1E8).set()
        NSRect(origin: .zero, size: symbol.size).fill(using: .sourceAtop)
        tinted.unlockFocus()
        let glyphSize = tinted.size
        let scale = min(240 / max(glyphSize.width, glyphSize.height), 3)
        let w = glyphSize.width * scale, h = glyphSize.height * scale
        let glow = NSRect(x: (size - w) / 2, y: (size - h) / 2 + 26, width: w, height: h)
        rgb(entry.accent, 0.35).set()
        NSBezierPath(
            ovalIn: NSRect(x: size / 2 - 120, y: size / 2 - 78, width: 240, height: 200)).fill()
        tinted.draw(in: glow)
    } else {
        print("MISSING SYMBOL: \(entry.symbol) for \(entry.id)")
    }

    // Maker's mark: the red caret.
    let accent = rgb(0xC8442A)
    accent.setStroke()
    let caret = NSBezierPath()
    caret.move(to: NSPoint(x: size / 2 - 22, y: 84))
    caret.line(to: NSPoint(x: size / 2, y: 108))
    caret.line(to: NSPoint(x: size / 2 + 22, y: 84))
    caret.lineWidth = 9
    caret.lineCapStyle = .round
    caret.lineJoinStyle = .round
    caret.stroke()

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
    try! png.write(to: URL(fileURLWithPath: "\(outDir)/\(entry.id).png"))
    print("wrote \(entry.id).png")
}
print("done: \(art.count) images")
