// Regenerate the Finder installation panel with the same in-engine still as the loading screen.
// From the repository root, run swift production/macos/installer.swift.
import AppKit
let size = NSSize(width: 660, height: 440)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1320, pixelsHigh: 880,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
let context = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
context.imageInterpolation = .high
let ink = NSColor(srgbRed: 0.095, green: 0.119, blue: 0.13, alpha: 1)
let orange = NSColor(srgbRed: 1, green: 0.485, blue: 0.218, alpha: 1)
let paper = NSColor(srgbRed: 0.977, green: 0.967, blue: 0.945, alpha: 1)
func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ pt: CGFloat,
           _ weight: NSFont.Weight, _ color: NSColor, _ spacing: CGFloat = 0.0,
           center: Bool = false) {
    let at = NSAttributedString(string: text, attributes:
        [.font: NSFont.systemFont(ofSize: pt, weight: weight),
         .foregroundColor: color, .kern: spacing])
    at.draw(at: NSPoint(x: x - (center ? at.size().width/2 : 0), y: y))
}
paper.setFill()
NSRect(origin: .zero, size: size).fill()
let hero = NSRect(x: 0, y: 216, width: 660, height: 224)
NSGraphicsContext.saveGraphicsState()
NSBezierPath(rect: hero).addClip()
let art = NSImage(contentsOfFile: "ui/summit.jpg")!
art.draw(in: NSRect(x: 0, y: 170, width: 660, height: 371.25))
NSGradient(starting: .clear, ending: ink.withAlphaComponent(0.82))!.draw(
    in: NSRect(x: 0, y: 331, width: 660, height: 109), angle: 90)
label("奶团飞车", 26, 388, 28, .heavy, .white, 1)
label("MILKY RALLY", 159, 395, 13, .black, orange, 1)
label("下山见", 566, 394, 16, .bold, .white, 3)
NSGraphicsContext.restoreGraphicsState()
orange.setFill()
for offset in [0.0, 17.0, 34.0] {
    let x = 303.0 + offset
    let chevron = NSBezierPath()
    let points = [(x,123.0),(x+12,138),(x,153),(x+8,153),(x+20,138),(x+8,123)]
    chevron.move(to: NSPoint(x: points[0].0, y: points[0].1))
    for p in points.dropFirst() { chevron.line(to: NSPoint(x: p.0, y: p.1)) }
    chevron.close()
    chevron.fill()
}
NSColor.black.withAlphaComponent(0.10).setFill()
NSRect(x: 26, y: 52, width: 608, height: 0.6).fill()
label("将「奶团飞车」拖到「应用程序」中完成安装", 330, 17, 14, .semibold, ink, 0.4, center: true)
context.flushGraphics()
NSGraphicsContext.restoreGraphicsState()
let output = URL(fileURLWithPath: "production/macos/installer.png")
try rep.representation(using: .png, properties: [:])!.write(to: output)
