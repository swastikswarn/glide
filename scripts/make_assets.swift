#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: make_assets.swift <output_dir>\n", stderr)
    exit(1)
}

let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconsetDir = outDir.appendingPathComponent("AppIcon.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let rootDir = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let orionURL = rootDir.appendingPathComponent("docs/assets/orion.jpg")
let orionImage = NSImage(contentsOf: orionURL)

func makeBitmap(width: Int, height: Int, draw: (CGContext, CGFloat, CGFloat) -> Void) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: width,
        pixelsHigh: height,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    draw(ctx.cgContext, CGFloat(width), CGFloat(height))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

/// The same rounded pointer as the menu bar, the on-screen cursor, and the website.
func pointerPath(in rect: CGRect) -> CGPath {
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: rect.minX + x * rect.width, y: rect.maxY - y * rect.height)
    }
    let points = [p(0, 0), p(1, 0.37), p(0.53, 0.53), p(0.37, 1)]
    let radii: [CGFloat] = [0.10, 0.09, 0.07, 0.09].map { $0 * min(rect.width, rect.height) }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: (points[3].x + points[0].x) / 2, y: (points[3].y + points[0].y) / 2))
    for i in 0..<4 {
        path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % 4], radius: radii[i])
    }
    path.closeSubpath()
    return path
}

func drawCursor(in cg: CGContext, rect: CGRect, glow: Bool = true, stroke: Bool = true) {
    let path = pointerPath(in: rect)
    let line = max(1.0, min(rect.width, rect.height) * 0.07)

    if glow {
        cg.saveGState()
        cg.setShadow(offset: .zero, blur: min(rect.width, rect.height) * 0.28,
                     color: NSColor(calibratedRed: 0.30, green: 0.72, blue: 1.0, alpha: 0.85).cgColor)
        cg.setFillColor(NSColor(calibratedRed: 0.30, green: 0.72, blue: 1.0, alpha: 1).cgColor)
        cg.addPath(path)
        cg.fillPath()
        cg.restoreGState()
    }

    cg.saveGState()
    cg.addPath(path)
    cg.clip()
    let colors = [
        NSColor(calibratedRed: 0.30, green: 0.84, blue: 1.0, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.24, green: 0.56, blue: 1.0, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.49, green: 0.36, blue: 1.0, alpha: 1).cgColor,
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) {
        cg.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.maxY),
            end: CGPoint(x: rect.maxX, y: rect.minY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
    }
    cg.restoreGState()

    if stroke {
        cg.saveGState()
        cg.setStrokeColor(NSColor.white.cgColor)
        cg.setLineWidth(line)
        cg.setLineJoin(.round)
        cg.setLineCap(.round)
        cg.addPath(path)
        cg.strokePath()
        cg.restoreGState()
    }
}

func drawStars(in cg: CGContext, width: CGFloat, height: CGFloat, count: Int, seed: UInt64) {
    var state = seed
    func next() -> CGFloat {
        state = state &* 6364136223846793005 &+ 1
        return CGFloat(state % 10_000) / 10_000
    }
    for _ in 0..<count {
        let x = next() * width
        let y = next() * height
        let r = 0.6 + next() * 1.8
        let a = 0.25 + next() * 0.7
        cg.setFillColor(NSColor(calibratedWhite: 1, alpha: a).cgColor)
        cg.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r))
    }
}

func renderIcon(size: Int) -> Data {
    makeBitmap(width: size, height: size) { cg, w, h in
        let s = w / 1024.0
        cg.clear(CGRect(x: 0, y: 0, width: w, height: h))

        let inset = 78.0 * s
        let cardRect = CGRect(x: inset, y: inset, width: w - inset * 2.0, height: h - inset * 2.0)
        let corner = cardRect.width * 0.225
        let cardPath = CGPath(roundedRect: cardRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -18 * s), blur: 28 * s,
                     color: NSColor(calibratedWhite: 0, alpha: 0.45).cgColor)
        cg.setFillColor(NSColor(calibratedRed: 0.04, green: 0.06, blue: 0.12, alpha: 1).cgColor)
        cg.addPath(cardPath)
        cg.fillPath()
        cg.restoreGState()

        cg.saveGState()
        cg.addPath(cardPath)
        cg.clip()

        let cs = CGColorSpaceCreateDeviceRGB()
        let bgColors = [
            NSColor(calibratedRed: 0.10, green: 0.16, blue: 0.34, alpha: 1).cgColor,
            NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.16, alpha: 1).cgColor,
            NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.08, alpha: 1).cgColor,
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 0.48, 1.0]) {
            cg.drawLinearGradient(grad, start: CGPoint(x: w * 0.18, y: h * 0.92), end: CGPoint(x: w * 0.86, y: h * 0.08),
                                  options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }

        let cyanGlow = [
            NSColor(calibratedRed: 0.22, green: 0.72, blue: 1.0, alpha: 0.42).cgColor,
            NSColor(calibratedRed: 0.10, green: 0.20, blue: 0.45, alpha: 0.0).cgColor,
        ] as CFArray
        if let rad = CGGradient(colorsSpace: cs, colors: cyanGlow, locations: [0, 1]) {
            cg.drawRadialGradient(rad, startCenter: CGPoint(x: w * 0.38, y: h * 0.62), startRadius: 0,
                                  endCenter: CGPoint(x: w * 0.38, y: h * 0.62), endRadius: 340 * s,
                                  options: [.drawsBeforeStartLocation])
        }
        let violetGlow = [
            NSColor(calibratedRed: 0.49, green: 0.36, blue: 1.0, alpha: 0.28).cgColor,
            NSColor(calibratedRed: 0.20, green: 0.10, blue: 0.40, alpha: 0.0).cgColor,
        ] as CFArray
        if let rad = CGGradient(colorsSpace: cs, colors: violetGlow, locations: [0, 1]) {
            cg.drawRadialGradient(rad, startCenter: CGPoint(x: w * 0.72, y: h * 0.28), startRadius: 0,
                                  endCenter: CGPoint(x: w * 0.72, y: h * 0.28), endRadius: 300 * s,
                                  options: [.drawsBeforeStartLocation])
        }

        if size >= 64 {
            drawStars(in: cg, width: w, height: h, count: size >= 256 ? 42 : 18, seed: 17)
        }

        let pointer = size <= 32
            ? CGRect(x: 250 * s, y: 214 * s, width: 510 * s, height: 586 * s)
            : CGRect(x: 268 * s, y: 236 * s, width: 470 * s, height: 540 * s)
        drawCursor(in: cg, rect: pointer, glow: size >= 64, stroke: true)
        cg.restoreGState()

        cg.saveGState()
        cg.addPath(cardPath)
        cg.setLineWidth(max(1, 7 * s))
        cg.setStrokeColor(NSColor(calibratedRed: 1, green: 1, blue: 1, alpha: 0.22).cgColor)
        cg.strokePath()
        cg.restoreGState()
    }
}

func renderDMGBackground(scale: CGFloat) -> Data {
    let wPx = Int(700 * scale)
    let hPx = Int(440 * scale)
    return makeBitmap(width: wPx, height: hPx) { cg, w, h in
        let s = scale
        let cs = CGColorSpaceCreateDeviceRGB()

        cg.setFillColor(NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.07, alpha: 1).cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: w, height: h))

        if let orionImage, let cgImage = orionImage.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            cg.saveGState()
            cg.translateBy(x: 0, y: h)
            cg.scaleBy(x: 1, y: -1)
            cg.setAlpha(0.72)
            cg.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            cg.restoreGState()
        }

        let veil = [
            NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.08, alpha: 0.22).cgColor,
            NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.08, alpha: 0.62).cgColor,
        ] as CFArray
        if let g = CGGradient(colorsSpace: cs, colors: veil, locations: [0, 1]) {
            cg.drawLinearGradient(g, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: 0), options: [])
        }

        drawStars(in: cg, width: w, height: h, count: Int(70 * s), seed: 91)

        drawCursor(in: cg, rect: CGRect(x: w / 2 - 18 * s, y: h - 62 * s, width: 32 * s, height: 38 * s))

        // Light plates keep Finder labels readable in both light and dark appearances.
        let cardY = 96 * s
        let cardW = 188 * s
        let cardH = 196 * s
        for cx in [185.0 * s, 515.0 * s] {
            let rect = CGRect(x: cx - cardW / 2, y: cardY, width: cardW, height: cardH)
            let path = CGPath(roundedRect: rect, cornerWidth: 30 * s, cornerHeight: 30 * s, transform: nil)
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 24 * s,
                         color: NSColor(calibratedRed: 0, green: 0, blue: 0, alpha: 0.35).cgColor)
            cg.setFillColor(NSColor(calibratedRed: 0.95, green: 0.97, blue: 1.0, alpha: 0.92).cgColor)
            cg.addPath(path)
            cg.fillPath()
            cg.restoreGState()
            cg.setStrokeColor(NSColor(calibratedRed: 1, green: 1, blue: 1, alpha: 0.55).cgColor)
            cg.setLineWidth(1.4 * s)
            cg.addPath(path)
            cg.strokePath()
        }

        let arrowY = cardY + cardH / 2 + 10 * s
        cg.saveGState()
        cg.setShadow(offset: .zero, blur: 10 * s, color: NSColor(calibratedRed: 0.30, green: 0.72, blue: 1.0, alpha: 0.8).cgColor)
        cg.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.82, blue: 1.0, alpha: 1).cgColor)
        cg.setLineWidth(3.4 * s)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.move(to: CGPoint(x: 308 * s, y: arrowY))
        cg.addLine(to: CGPoint(x: 392 * s, y: arrowY))
        cg.strokePath()
        cg.move(to: CGPoint(x: 376 * s, y: arrowY + 12 * s))
        cg.addLine(to: CGPoint(x: 394 * s, y: arrowY))
        cg.addLine(to: CGPoint(x: 376 * s, y: arrowY - 12 * s))
        cg.strokePath()
        cg.restoreGState()

        let center = NSMutableParagraphStyle()
        center.alignment = .center
        ("Glide" as NSString).draw(in: CGRect(x: 0, y: h - 112 * s, width: w, height: 40 * s), withAttributes: [
            .font: NSFont.systemFont(ofSize: 30 * s, weight: .bold),
            .foregroundColor: NSColor.white,
            .paragraphStyle: center,
        ])
        ("Say it. Glide does it." as NSString).draw(in: CGRect(x: 0, y: h - 136 * s, width: w, height: 22 * s), withAttributes: [
            .font: NSFont.systemFont(ofSize: 13 * s, weight: .medium),
            .foregroundColor: NSColor(calibratedRed: 0.72, green: 0.84, blue: 1.0, alpha: 1),
            .paragraphStyle: center,
        ])
        ("Drag Glide into Applications" as NSString).draw(in: CGRect(x: 0, y: 36 * s, width: w, height: 22 * s), withAttributes: [
            .font: NSFont.systemFont(ofSize: 13 * s, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.78, green: 0.88, blue: 1.0, alpha: 1),
            .paragraphStyle: center,
        ])
    }
}

let iconSpecs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

var preview512: Data?
for spec in iconSpecs {
    let data = renderIcon(size: spec.px)
    if spec.px == 512 && spec.name == "icon_512x512.png" {
        preview512 = data
    }
    try data.write(to: iconsetDir.appendingPathComponent(spec.name))
}

if let preview512 {
    try preview512.write(to: outDir.appendingPathComponent("AppIcon_preview.png"))
}
try renderDMGBackground(scale: 1).write(to: outDir.appendingPathComponent("dmg_background.png"))
try renderDMGBackground(scale: 2).write(to: outDir.appendingPathComponent("dmg_background@2x.png"))
print("Generated iconset and DMG background in \(outDir.path)")
