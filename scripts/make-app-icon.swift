// Draws the Xremote icons in the shared indigo palette.
//   swift scripts/make-app-icon.swift phone <output.png>    iOS app icon (full bleed, 1024 px)
//   swift scripts/make-app-icon.swift monitor <output.png>  macOS host icon (rounded tile with shadow, 1024 px)
// The same file lives in the host repo as scripts/make-xremote-icon.swift; keep the two in step.
import AppKit

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, 1])!
}
// Palette: indigo 500 → indigo 800, with indigo 700 as the ring around the pointer.
let top = color(0x6366F1), bottom = color(0x312E81), ring = color(0x3F3AB0)

let arguments = CommandLine.arguments
guard arguments.count == 3, ["phone", "monitor"].contains(arguments[1]) else {
    FileHandle.standardError.write(Data("usage: make-app-icon.swift phone|monitor <output.png>\n".utf8))
    exit(2)
}
let isMonitor = arguments[1] == "monitor"
let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: (isMonitor ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)!

if isMonitor {
    // macOS tiles sit inside a 824 px rounded square with a soft shadow, leaving the corners clear.
    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: CGColor(gray: 0, alpha: 0.35))
    context.addPath(tile)
    context.setFillColor(bottom)
    context.fillPath()
    context.restoreGState()
    context.addPath(tile)
    context.clip()
    context.translateBy(x: 100, y: 100)
    context.scaleBy(x: 824 / 1024, y: 824 / 1024)
}
let gradient = CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: side), end: CGPoint(x: side, y: 0), options: [])
// A faint sheen across the top keeps the flat gradient from looking dull.
let sheen = CGGradient(colorsSpace: space, colors: [CGColor(gray: 1, alpha: 0.14), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(sheen, start: CGPoint(x: 0, y: side), end: CGPoint(x: 0, y: side / 2), options: [])

context.setStrokeColor(.white)
context.setLineCap(.round)
context.setLineWidth(52)
let tip: CGPoint, scale: CGFloat
if isMonitor {
    context.addPath(CGPath(roundedRect: CGRect(x: 160, y: 340, width: 704, height: 480), cornerWidth: 72, cornerHeight: 72, transform: nil))
    context.move(to: CGPoint(x: 512, y: 340)); context.addLine(to: CGPoint(x: 512, y: 236))
    context.move(to: CGPoint(x: 372, y: 210)); context.addLine(to: CGPoint(x: 652, y: 210))
    context.strokePath()
    tip = CGPoint(x: 500, y: 660); scale = 0.86
} else {
    context.addPath(CGPath(roundedRect: CGRect(x: 262, y: 170, width: 420, height: 684), cornerWidth: 96, cornerHeight: 96, transform: nil))
    context.strokePath()
    tip = CGPoint(x: 452, y: 640); scale = 1
}
// The pointer leaves the device's screen: the device is what Xremote reaches into.
let outline = [(0, 0), (0, -392), (96, -304), (160, -446), (244, -408), (180, -270), (308, -262)].map {
    CGPoint(x: tip.x + CGFloat($0.0) * scale, y: tip.y + CGFloat($0.1) * scale)
}
let pointer = CGMutablePath()
pointer.addLines(between: outline)
pointer.closeSubpath()
context.setLineJoin(.round)
context.setStrokeColor(ring)
context.setLineWidth(84 * scale)
context.addPath(pointer)
context.strokePath()
context.setFillColor(.white)
context.setStrokeColor(.white)
context.setLineWidth(22 * scale)
context.addPath(pointer)
context.drawPath(using: .fillStroke)

let image = NSBitmapImageRep(cgImage: context.makeImage()!)
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: arguments[2]))
