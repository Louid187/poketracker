// Draws an app icon: a shiny HOME render on the purple gradient with three gold sparkles.
// swift tools/draw_icon.swift <sprite.png> <icon.png>
// Sprites: https://github.com/PokeAPI/sprites, sprites/pokemon/other/home/shiny/<id>.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let sprite = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
let gradient = CGGradient(colorsSpace: space, colors: [CGColor(red: 0.20, green: 0.14, blue: 0.40, alpha: 1),
                                                       CGColor(red: 0.04, green: 0.04, blue: 0.10, alpha: 1)] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 512, y: 600), startRadius: 0,
                       endCenter: CGPoint(x: 512, y: 512), endRadius: 760, options: [.drawsAfterEndLocation])
ctx.setFillColor(CGColor(red: 1, green: 0.82, blue: 0.3, alpha: 0.95))
for (x, y, r) in [(180.0, 830.0, 60.0), (850.0, 230.0, 44.0), (840.0, 850.0, 30.0)] {
    ctx.beginPath()
    for i in 0..<8 {
        let angle = Double(i) * .pi / 4 + .pi / 2, length = i % 2 == 0 ? r : r * 0.28
        let point = CGPoint(x: x + length * cos(angle), y: y + length * sin(angle))
        if i == 0 { ctx.move(to: point) } else { ctx.addLine(to: point) }
    }
    ctx.closePath()
    ctx.fillPath()
}
ctx.draw(sprite, in: CGRect(x: 102, y: 102, width: 820, height: 820))
let target = CGImageDestinationCreateWithURL(URL(fileURLWithPath: args[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(target, ctx.makeImage()!, nil)
CGImageDestinationFinalize(target)
