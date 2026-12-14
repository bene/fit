#!/usr/bin/env swift
//
//  make-app-icon.swift
//
//  Renders the app icon into fit/Assets.xcassets/AppIcon.appiconset.
//  A loaded barbell sleeve seen side-on: competition bumper plates
//  (25 red, 20 blue, 15 yellow, 10 green) on the steel-ink ground.
//
//  Usage (from the repo root):  swift Scripts/make-app-icon.swift
//

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Palette (mirrors Theme.swift)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let groundTop: UInt32 = 0x1C2D3E
let groundBottom: UInt32 = 0x0E1822
let plates: [(color: UInt32, width: CGFloat)] = [
    (0xD23A2E, 104), // 25 kg red
    (0x2456C8, 92),  // 20 kg blue
    (0xF4B400, 80),  // 15 kg yellow (Theme.plateYellow)
    (0x23924F, 68),  // 10 kg green
]

enum Variant { case light, dark, tinted }

// MARK: - Drawing

let space = CGColorSpace(name: CGColorSpace.sRGB)!

func linear(_ ctx: CGContext, _ colors: [CGColor], from: CGPoint, to: CGPoint, locations: [CGFloat]? = nil) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
    ctx.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

func pill(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Fills `path` with a flat color, then shades it like a cylinder seen side-on:
/// lit from the upper left, falling off toward the bottom.
func shaded(_ ctx: CGContext, _ path: CGPath, _ color: CGColor, rect: CGRect) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.setFillColor(color)
    ctx.fill(rect)
    // Vertical falloff (CG origin is bottom-left).
    linear(ctx, [rgb(0xFFFFFF, 0.16), rgb(0xFFFFFF, 0), rgb(0x000000, 0.22)],
           from: CGPoint(x: 0, y: rect.maxY), to: CGPoint(x: 0, y: rect.minY), locations: [0, 0.45, 1])
    // Edge: a narrow highlight on the left face, a shadow on the right.
    linear(ctx, [rgb(0xFFFFFF, 0.20), rgb(0xFFFFFF, 0), rgb(0x000000, 0), rgb(0x000000, 0.28)],
           from: CGPoint(x: rect.minX, y: 0), to: CGPoint(x: rect.maxX, y: 0), locations: [0, 0.25, 0.7, 1])
    ctx.restoreGState()
}

/// Draws the artwork into a 1024-point square.
func drawArtwork(_ ctx: CGContext, variant: Variant) {
    let size: CGFloat = 1024
    let mid = size / 2

    if variant == .light {
        linear(ctx, [rgb(groundTop), rgb(groundBottom)],
               from: CGPoint(x: 0, y: size), to: CGPoint(x: 0, y: 0))
        // A faint chalk haze behind the plates.
        let haze = CGGradient(colorsSpace: space, colors: [rgb(0xEEF1EE, 0.10), rgb(0xEEF1EE, 0)] as CFArray, locations: nil)!
        ctx.drawRadialGradient(haze, startCenter: CGPoint(x: 540, y: 560), startRadius: 0,
                               endCenter: CGPoint(x: 540, y: 560), endRadius: 520, options: [])
    } else if variant == .tinted {
        ctx.setFillColor(rgb(0x000000))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    }

    func steel(_ light: UInt32) -> CGColor {
        variant == .tinted ? rgb(0x8C8C8C) : rgb(light)
    }
    func plate(_ hex: UInt32, _ index: Int) -> CGColor {
        // Tinted icons are grayscale: step the plates from bright to dim.
        variant == .tinted ? rgb([0xFFFFFF, 0xE2E2E2, 0xC6C6C6, 0xAAAAAA][index]) : rgb(hex)
    }

    // Layout, left to right: shaft, inner collar, plates, clamp, sleeve end.
    let plateHeight: CGFloat = 640
    let gap: CGFloat = 5
    let platesWidth = plates.reduce(0) { $0 + $1.width } + gap * CGFloat(plates.count - 1)
    let flangeWidth: CGFloat = 44, clampWidth: CGFloat = 52, sleeveWidth: CGFloat = 104
    let total = flangeWidth + gap + platesWidth + gap + clampWidth + sleeveWidth
    var x = mid - total / 2 + 40 // nudge right: the shaft carries weight on the left

    // Shaft, running off the left edge.
    let shaft = CGRect(x: -20, y: mid - 17, width: x + 20, height: 34)
    shaded(ctx, pill(shaft, radius: 6), steel(0xAEB7C0), rect: shaft)

    // Sleeve, drawn first so the plates sit on it.
    let sleeveStart = x + flangeWidth
    let sleeve = CGRect(x: sleeveStart, y: mid - 34, width: total - flangeWidth, height: 68)
    shaded(ctx, pill(sleeve, radius: 16), steel(0xC9D0D6), rect: sleeve)

    // Inner collar (the flange the plates bear against).
    let flange = CGRect(x: x, y: mid - 96, width: flangeWidth, height: 192)
    shaded(ctx, pill(flange, radius: 12), steel(0xC9D0D6), rect: flange)
    x += flangeWidth + gap

    // Plates, with a soft shadow so they read as separate discs.
    for (i, p) in plates.enumerated() {
        let r = CGRect(x: x, y: mid - plateHeight / 2, width: p.width, height: plateHeight)
        let path = pill(r, radius: 26)
        if variant != .tinted {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 6, height: -10), blur: 24, color: rgb(0x000000, 0.45))
            ctx.addPath(path)
            ctx.setFillColor(plate(p.color, i))
            ctx.fillPath()
            ctx.restoreGState()
        }
        shaded(ctx, path, plate(p.color, i), rect: r)
        x += p.width + gap
    }

    // Spring clamp.
    let clamp = CGRect(x: x, y: mid - 78, width: clampWidth, height: 156)
    shaded(ctx, pill(clamp, radius: 14), steel(0xDDE1DC), rect: clamp)
}

// MARK: - Output

func makeContext(_ px: Int) -> CGContext {
    CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func write(_ image: CGImage, _ url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "could not write \(url.path)")
}

/// iOS: full-bleed square; the system applies the mask.
func iosIcon(_ variant: Variant) -> CGImage {
    let ctx = makeContext(1024)
    ctx.interpolationQuality = .high
    drawArtwork(ctx, variant: variant)
    return ctx.makeImage()!
}

/// macOS: the artwork on the standard 824-point rounded square, with its drop shadow.
func macIcon(_ px: Int) -> CGImage {
    let ctx = makeContext(px)
    let s = CGFloat(px) / 1024
    ctx.scaleBy(x: s, y: s)
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = pill(tile, radius: 185.4)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 20, color: rgb(0x000000, 0.3))
    ctx.addPath(shape)
    ctx.setFillColor(rgb(groundBottom))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    ctx.translateBy(x: tile.minX, y: tile.minY)
    ctx.scaleBy(x: tile.width / 1024, y: tile.height / 1024)
    drawArtwork(ctx, variant: .light)
    ctx.restoreGState()
    return ctx.makeImage()!
}

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "fit/Assets.xcassets/AppIcon.appiconset")

write(iosIcon(.light), out.appendingPathComponent("AppIcon.png"))
write(iosIcon(.dark), out.appendingPathComponent("AppIcon-Dark.png"))
write(iosIcon(.tinted), out.appendingPathComponent("AppIcon-Tinted.png"))
for px in [16, 32, 64, 128, 256, 512, 1024] {
    write(macIcon(px), out.appendingPathComponent("AppIcon-mac-\(px).png"))
}
print("Wrote icons to \(out.path)")
