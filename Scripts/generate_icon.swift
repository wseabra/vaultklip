#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output-icns-path>\n", stderr)
    exit(1)
}

let outputICNS = URL(fileURLWithPath: CommandLine.arguments[1])

func renderPNGData(size: Int) throws -> Data {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: bitmapInfo.rawValue
    ) else {
        throw NSError(domain: "IconGen", code: 1)
    }

    let s = CGFloat(size)

    // Squircle background
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let bgPath = CGPath(roundedRect: rect, cornerWidth: s * 0.20, cornerHeight: s * 0.20, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()

    let colors = [
        CGColor(red: 0.11, green: 0.15, blue: 0.34, alpha: 1.0),
        CGColor(red: 0.08, green: 0.44, blue: 0.56, alpha: 1.0)
    ] as CFArray
    let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    ctx.restoreGState()

    // Subtle border
    ctx.addPath(bgPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    ctx.setLineWidth(max(1, s * 0.015))
    ctx.strokePath()

    // Clipboard body
    let boardW = s * 0.48
    let boardH = s * 0.56
    let boardRect = CGRect(x: (s - boardW) / 2, y: s * 0.19, width: boardW, height: boardH)
    let boardPath = CGPath(roundedRect: boardRect, cornerWidth: s * 0.07, cornerHeight: s * 0.07, transform: nil)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.94))
    ctx.addPath(boardPath)
    ctx.fillPath()

    // Clipboard clip at top
    let clipW = s * 0.22
    let clipH = s * 0.09
    let clipRect = CGRect(x: (s - clipW) / 2, y: boardRect.maxY - clipH * 0.45, width: clipW, height: clipH)
    let clipPath = CGPath(roundedRect: clipRect, cornerWidth: s * 0.035, cornerHeight: s * 0.035, transform: nil)
    ctx.setFillColor(CGColor(red: 0.25, green: 0.80, blue: 0.85, alpha: 1.0))
    ctx.addPath(clipPath)
    ctx.fillPath()

    // Text lines inside clipboard
    ctx.setFillColor(CGColor(red: 0.14, green: 0.24, blue: 0.40, alpha: 0.82))
    let lineH = max(1, s * 0.04)
    let lineX = boardRect.minX + boardW * 0.18
    for (idx, widthRatio) in [0.64, 0.50, 0.58].enumerated() {
        let y = boardRect.maxY - boardH * (0.34 + CGFloat(idx) * 0.19)
        let lineRect = CGRect(x: lineX, y: y, width: boardW * widthRatio, height: lineH)
        let linePath = CGPath(roundedRect: lineRect, cornerWidth: lineH / 2, cornerHeight: lineH / 2, transform: nil)
        ctx.addPath(linePath)
        ctx.fillPath()
    }

    // Subtle security lock badge on bottom-right corner
    let badgeSize = s * 0.24
    let badgeRect = CGRect(x: boardRect.maxX - badgeSize * 0.55, y: boardRect.minY - badgeSize * 0.12, width: badgeSize, height: badgeSize)
    ctx.setFillColor(CGColor(red: 0.10, green: 0.72, blue: 0.55, alpha: 1.0))
    ctx.fillEllipse(in: badgeRect)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
    ctx.setLineWidth(max(1, s * 0.015))
    ctx.strokeEllipse(in: badgeRect)

    // Lock body inside badge
    let lockW = badgeSize * 0.44
    let lockH = badgeSize * 0.34
    let lockRect = CGRect(x: badgeRect.midX - lockW / 2, y: badgeRect.midY - lockH * 0.65, width: lockW, height: lockH)
    let lockPath = CGPath(roundedRect: lockRect, cornerWidth: lockW * 0.18, cornerHeight: lockW * 0.18, transform: nil)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
    ctx.addPath(lockPath)
    ctx.fillPath()

    // Lock shackle
    let shackleR = lockW * 0.30
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
    ctx.setLineWidth(max(1, badgeSize * 0.09))
    ctx.addArc(
        center: CGPoint(x: badgeRect.midX, y: lockRect.maxY),
        radius: shackleR,
        startAngle: 0,
        endAngle: .pi,
        clockwise: false
    )
    ctx.strokePath()

    let outData = NSMutableData()
    guard let cgImage = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithData(outData, UTType.png.identifier as CFString, 1, nil) else {
        throw NSError(domain: "IconGen", code: 2)
    }
    CGImageDestinationAddImage(dest, cgImage, nil)
    guard CGImageDestinationFinalize(dest) else {
        throw NSError(domain: "IconGen", code: 3)
    }
    return outData as Data
}

// Apple ICNS modern PNG-backed chunk types
let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("ic11", 32),
    ("icp5", 32),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
for (code, px) in chunks {
    let png = try renderPNGData(size: px)
    var chunkLength = UInt32(8 + png.count).bigEndian
    body.append(contentsOf: code.utf8)
    body.append(Data(bytes: &chunkLength, count: 4))
    body.append(png)
}

var icns = Data("icns".utf8)
var totalLength = UInt32(8 + body.count).bigEndian
icns.append(Data(bytes: &totalLength, count: 4))
icns.append(body)

try icns.write(to: outputICNS, options: .atomic)
