// Draws the app icon: an outlined hand that taps, tilted to the left, on a blue rounded square.
// It follows the look of the SF Symbol hand.tap in the menu bar. The SF Symbols license does not allow
// symbols in app icons, so the hand is drawn here from simple shapes.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size = 1024.0
let plate = CGRect(x: 100, y: 100, width: 824, height: 824)

func capsule(from a: CGPoint, to b: CGPoint, width: Double) -> CGPath {
    let length = hypot(b.x - a.x, b.y - a.y)
    var transform = CGAffineTransform(translationX: a.x, y: a.y).rotated(by: atan2(b.y - a.y, b.x - a.x))
    return CGPath(
        roundedRect: CGRect(x: -width / 2, y: -width / 2, width: length + width, height: width),
        cornerWidth: width / 2, cornerHeight: width / 2, transform: &transform)
}

// The hand is laid out upright in icon coordinates (y grows down) and turned as a whole later.
let tip = CGPoint(x: 440, y: 270)
let index = capsule(from: tip, to: CGPoint(x: 440, y: 640), width: 96)
let fingertips = [(520.0, 430.0), (600.0, 455.0), (680.0, 490.0)]
let curled = fingertips.map { x, top in
    capsule(from: CGPoint(x: x, y: top), to: CGPoint(x: x, y: 700), width: 84)
}
let palm = CGPath(roundedRect: CGRect(x: 392, y: 520, width: 340, height: 330), cornerWidth: 150, cornerHeight: 150, transform: nil)
let thumb = capsule(from: CGPoint(x: 460, y: 700), to: CGPoint(x: 318, y: 590), width: 90)
let hand = ([curled[0], curled[1], curled[2], palm, thumb] as [CGPath]).reduce(index) { $0.union($1) }

// Each curled finger continues its left side down into the palm, as in the symbol.
let creases = CGMutablePath()
for (x, top) in fingertips {
    creases.move(to: CGPoint(x: x + 42 * cos(.pi * 1.3), y: top + 42 * sin(.pi * 1.3)))
        creases.addArc(center: CGPoint(x: x, y: top), radius: 42, startAngle: .pi * 1.3, endAngle: .pi, clockwise: true)
    creases.addLine(to: CGPoint(x: x - 42, y: top + 130))
}

// One ripple around the fingertip, open toward the hand.
let ripple = CGMutablePath()
ripple.addArc(center: tip, radius: 150, startAngle: .pi * 0.85, endAngle: .pi * 0.15, clockwise: false)

let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
    let context = NSGraphicsContext.current!.cgContext
    let shape = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // macOS icons leave a margin and a soft shadow around the rounded square.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: NSColor.black.withAlphaComponent(0.3).cgColor)
    context.addPath(shape)
    context.setFillColor(NSColor.black.cgColor)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()
    let colors = [NSColor(red: 0.30, green: 0.62, blue: 1.0, alpha: 1).cgColor, NSColor(red: 0.10, green: 0.28, blue: 0.85, alpha: 1).cgColor]
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: plate.minY), end: CGPoint(x: 0, y: plate.maxY), options: [])
    context.restoreGState()

    // Turn the hand to the left around its middle, so the finger points to the upper left, and center it on the plate.
    // Leave room between the hand and the edge of the plate.
        context.translateBy(x: 512, y: 512)
        context.scaleBy(x: 0.78, y: 0.78)
        context.translateBy(x: -512, y: -512)
        context.translateBy(x: 545, y: 560)
    context.rotate(by: -20 * .pi / 180)
    context.translateBy(x: -520, y: -560)
    context.setStrokeColor(NSColor.white.cgColor)
    context.setLineWidth(46)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    for path in [hand, creases, ripple] as [CGPath] {
        context.addPath(path)
        context.strokePath()
    }
    return true
}

guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
    fatalError("cannot render the icon")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
