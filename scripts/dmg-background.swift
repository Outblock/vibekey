// Renders Resources/dmg-background.png (and @2x). Run: swift scripts/dmg-background.swift
import AppKit

func render(scale: Int) -> Data {
    let w = 640 * scale, h = 400 * scale, s = CGFloat(scale)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let full = NSRect(x: 0, y: 0, width: w, height: h)
    NSGradient(colors: [NSColor(red: 0.98, green: 0.95, blue: 1.0, alpha: 1),
                        NSColor(red: 1.0, green: 0.93, blue: 0.95, alpha: 1)])!.draw(in: full, angle: -30)

    // arrow between the app (x=170) and Applications (x=470), icon centre y=200 from top
    let y = CGFloat(h) - 200 * s
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 265 * s, y: y))
    arrow.line(to: NSPoint(x: 375 * s, y: y))
    arrow.move(to: NSPoint(x: 355 * s, y: y + 16 * s))
    arrow.line(to: NSPoint(x: 377 * s, y: y))
    arrow.line(to: NSPoint(x: 355 * s, y: y - 16 * s))
    arrow.lineWidth = 6 * s
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    NSColor(red: 0.6, green: 0.4, blue: 0.9, alpha: 0.55).setStroke()
    arrow.stroke()

    let para = NSMutableParagraphStyle(); para.alignment = .center
    let text = NSAttributedString(string: "Drag VibeKey to Applications", attributes: [
        .font: NSFont.systemFont(ofSize: 15 * s, weight: .medium),
        .foregroundColor: NSColor(white: 0.35, alpha: 1), .paragraphStyle: para])
    text.draw(in: NSRect(x: 0, y: 70 * s, width: CGFloat(w), height: 24 * s))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
try! render(scale: 1).write(to: URL(fileURLWithPath: "Resources/dmg-background.png"))
try! render(scale: 2).write(to: URL(fileURLWithPath: "Resources/dmg-background@2x.png"))
