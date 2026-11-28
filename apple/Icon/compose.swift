// Composes the app icon from two engine renders: a dawn sky in the macOS icon shape, with a sun.
// Usage: swift compose.swift sky.png sun.png out.png [full]
// "full" fills the whole square with no shadow, as iOS wants: the system cuts the shape itself.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func load(_ path: String) -> CGImage {
    CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!, 0, nil)!
}

let args = CommandLine.arguments
let (sky, sun) = (load(args[1]), load(args[2]))
let size: CGFloat = 1024
let context = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

// Apple's macOS icon grid: an 824 pt rounded square centred in 1024, with a soft shadow beneath.
let full = args.count > 4
let plate = full ? CGRect(x: 0, y: 0, width: size, height: size) : CGRect(x: 100, y: 100, width: 824, height: 824)
let radius: CGFloat = full ? 0 : 185
let shape = CGPath(roundedRect: plate, cornerWidth: radius, cornerHeight: radius, transform: nil)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: -10), blur: 22, color: CGColor(gray: 0, alpha: 0.32))
context.addPath(shape)
context.setFillColor(CGColor(gray: 0, alpha: 1))
context.fillPath()
context.restoreGState()

context.saveGState()
context.addPath(shape)
context.clip()
context.draw(sky, in: plate)

// The sun, a little above centre, with a glow.
let sunRadius = 190 * plate.width / 824
let disc = CGRect(x: 512 - sunRadius, y: 512 - sunRadius + 24, width: sunRadius * 2, height: sunRadius * 2)
context.setShadow(offset: .zero, blur: 90, color: CGColor(red: 1, green: 0.86, blue: 0.7, alpha: 0.75))
context.fillEllipse(in: disc)
context.setShadow(offset: .zero, blur: 0, color: nil)
context.addEllipse(in: disc)
context.clip()
context.draw(sun, in: disc)
context.restoreGState()

// A faint top highlight on the plate's edge.
if !full {
    context.addPath(shape)
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.16))
    context.setLineWidth(3)
    context.strokePath()
}

let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[3]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, context.makeImage()!, nil)
precondition(CGImageDestinationFinalize(out), "could not write \(args[3])")
