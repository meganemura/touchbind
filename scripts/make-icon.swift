// Draws the app icon. It is a solid black hand that taps, tilted to the left, on a white plate in the style of current macOS icons.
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
ripple.addArc(center: tip, radius: 180, startAngle: .pi * 0.85, endAngle: .pi * 0.15, clockwise: false)

// A superellipse gives the continuous corners of current macOS icons; a rounded rectangle shows a kink where the arc meets the side.
func squircle(in rect: CGRect, exponent: Double = 5) -> CGPath {
    let path = CGMutablePath()
    let steps = 720
    for step in 0...steps {
        let angle = Double(step) / Double(steps) * 2 * .pi
        let c = cos(angle), s = sin(angle)
        let x = rect.midX + rect.width / 2 * copysign(pow(abs(c), 2 / exponent), c)
        let y = rect.midY + rect.height / 2 * copysign(pow(abs(s), 2 / exponent), s)
        if step == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
    }
    path.closeSubpath()
    return path
}

func gradient(_ top: Double, _ bottom: Double) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: [CGColor(gray: top, alpha: 1), CGColor(gray: bottom, alpha: 1)] as CFArray, locations: [0, 1])!
}

// The glyph is solid: the outline of the hand is filled and thickened, and the ripple is a thick arc.
let glyph = hand.union(hand.copy(strokingWithWidth: 24, lineCap: .round, lineJoin: .round, miterLimit: 10))
    .union(ripple.copy(strokingWithWidth: 40, lineCap: .round, lineJoin: .round, miterLimit: 10))
let creaseCuts = creases.copy(strokingWithWidth: 22, lineCap: .round, lineJoin: .round, miterLimit: 10)

let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
    let context = NSGraphicsContext.current!.cgContext
    let shape = squircle(in: plate)

    // macOS icons leave a margin and a soft shadow under the plate.
    // Shadow offsets ignore the flipped view, so a negative height puts the shadow below.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(gray: 0, alpha: 0.28))
    context.addPath(shape)
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(shape)
    context.clip()
    context.drawLinearGradient(gradient(1.0, 0.89), start: CGPoint(x: 0, y: plate.minY), end: CGPoint(x: 0, y: plate.maxY), options: [])
    // A thin light rim along the edge, as the glass plates of current icons have.
    context.addPath(shape)
    context.setLineWidth(8)
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
    context.strokePath()
    context.restoreGState()

    // Turn the hand to the left around its middle, so the finger points to the upper left, and center it on the plate.
    context.translateBy(x: 512, y: 512)
    context.scaleBy(x: 0.8, y: 0.8)
    context.translateBy(x: -512, y: -512)
    context.translateBy(x: 545, y: 560)
    context.rotate(by: -20 * .pi / 180)
    context.translateBy(x: -520, y: -560)

    // The shadow under the glyph makes it sit on the plate.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 22, color: CGColor(gray: 0, alpha: 0.3))
    context.addPath(glyph)
    context.setFillColor(CGColor(gray: 0.1, alpha: 1))
    context.fillPath()
    context.restoreGState()

    // A gloss that is lighter toward the top, as on the black glyph of the Music icon.
    let bounds = glyph.boundingBoxOfPath
    context.saveGState()
    context.addPath(glyph)
    context.clip()
    context.drawLinearGradient(gradient(0.24, 0.02), start: CGPoint(x: 0, y: bounds.minY), end: CGPoint(x: 0, y: bounds.maxY), options: [])
    context.restoreGState()

    context.addPath(creaseCuts)
    context.setFillColor(CGColor(gray: 0.95, alpha: 1))
    context.fillPath()
    return true
}


guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
    fatalError("cannot render the icon")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
