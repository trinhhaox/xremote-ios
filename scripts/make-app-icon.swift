// Draws the app icon: swift scripts/make-app-icon.swift <output.png>
import AppKit

let side = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(colorSpace: space, components: [r, g, b, 1])! }
let gradient = CGGradient(colorsSpace: space, colors: [color(0.12, 0.72, 0.50), color(0.01, 0.36, 0.27)] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: side), end: CGPoint(x: side, y: 0), options: [])
// Phone outline with a pointer leaving its screen.
context.setStrokeColor(.white)
context.setLineWidth(52)
context.addPath(CGPath(roundedRect: CGRect(x: 262, y: 170, width: 420, height: 684), cornerWidth: 96, cornerHeight: 96, transform: nil))
context.strokePath()
let tip = CGPoint(x: 452, y: 640)
let outline = [(0, 0), (0, -392), (96, -304), (160, -446), (244, -408), (180, -270), (308, -262)].map {
    CGPoint(x: tip.x + CGFloat($0.0), y: tip.y + CGFloat($0.1))
}
let pointer = CGMutablePath()
pointer.addLines(between: outline)
pointer.closeSubpath()
context.setLineJoin(.round)
context.setStrokeColor(color(0.03, 0.46, 0.33))
context.setLineWidth(84)
context.addPath(pointer)
context.strokePath()
context.setFillColor(.white)
context.setStrokeColor(.white)
context.setLineWidth(22)
context.addPath(pointer)
context.drawPath(using: .fillStroke)
let image = NSBitmapImageRep(cgImage: context.makeImage()!)
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
