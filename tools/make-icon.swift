// Draws the app icon (1024×1024 PNG): a blue rounded square with three "windows".
// Usage: swift tools/make-icon.swift output.png
import AppKit

let output = CommandLine.arguments.dropFirst().first ?? "icon_1024.png"
let size: CGFloat = 1024

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Base shape (Apple's template: 824×824 with a radius of about 185, centered).
let base = NSRect(x: 100, y: 100, width: 824, height: 824)
let basePath = NSBezierPath(roundedRect: base, xRadius: 185, yRadius: 185)
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
NSColor(calibratedRed: 0.20, green: 0.36, blue: 0.95, alpha: 1).setFill()
basePath.fill()
NSGraphicsContext.restoreGraphicsState()

NSGradient(colors: [
    NSColor(calibratedRed: 0.33, green: 0.55, blue: 1.00, alpha: 1),
    NSColor(calibratedRed: 0.27, green: 0.24, blue: 0.85, alpha: 1),
])!.draw(in: basePath, angle: -90)

// The "display" that holds the windows.
let screen = base.insetBy(dx: 118, dy: 140)
NSColor.white.withAlphaComponent(0.14).setFill()
NSBezierPath(roundedRect: screen, xRadius: 42, yRadius: 42).fill()

// Three windows: a large one on the left, two stacked on the right.
let gap: CGFloat = 26
let inner = screen.insetBy(dx: gap, dy: gap)
let halfW = (inner.width - gap) / 2
let halfH = (inner.height - gap) / 2
let tiles: [(NSRect, CGFloat)] = [
    (NSRect(x: inner.minX, y: inner.minY, width: halfW, height: inner.height), 0.97),
    (NSRect(x: inner.minX + halfW + gap, y: inner.minY + halfH + gap, width: halfW, height: halfH), 0.80),
    (NSRect(x: inner.minX + halfW + gap, y: inner.minY, width: halfW, height: halfH), 0.62),
]
for (rect, alpha) in tiles {
    NSColor.white.withAlphaComponent(alpha).setFill()
    NSBezierPath(roundedRect: rect, xRadius: 26, yRadius: 26).fill()
    // The window's title bar.
    let bar = NSRect(x: rect.minX, y: rect.maxY - 46, width: rect.width, height: 46)
    NSColor(calibratedRed: 0.27, green: 0.30, blue: 0.85, alpha: 0.18).setFill()
    let barPath = NSBezierPath(roundedRect: bar, xRadius: 26, yRadius: 26)
    barPath.append(NSBezierPath(rect: NSRect(x: bar.minX, y: bar.minY, width: bar.width, height: 20)))
    barPath.fill()
}

NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
