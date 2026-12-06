#!/usr/bin/env swift
// make_icon.swift — Generates VoxTap's matte Studio Emerald macOS squircle AppIcon.icns.
// Zero third-party dependencies. MIT License.
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: swift make_icon.swift <output.icns> [preview_512.png]\n", stderr)
    exit(1)
}
let outIcns = CommandLine.arguments[1]
let previewPng = CommandLine.arguments.count >= 3 ? CommandLine.arguments[2] : nil

func renderIcon(size px: Int) -> Data? {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: px,
        height: px,
        bitsPerComponent: 8,
        bytesPerRow: px * 4,
        space: cs,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let s = CGFloat(px) / 1024.0
    ctx.scaleBy(x: s, y: s)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // Apple macOS squircle grid: 100px inset -> 824x824, corner radius 185
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let radius: CGFloat = 185
    let squircle = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Subtle grounded contact shadow (no neon glow)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 30, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.42))
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.043, green: 0.051, blue: 0.047, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Matte obsidian-charcoal vertical surface (#141816 top -> #0B0D0C bottom)
    let bgColors = [
        CGColor(red: 0.086, green: 0.102, blue: 0.094, alpha: 1.0), // #161A18 subtle matte top
        CGColor(red: 0.043, green: 0.051, blue: 0.047, alpha: 1.0), // #0B0D0C deep obsidian bottom
    ] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    }

    // 5 crisp solid geometric capsule bars (4 off-white #F3F5F4 + 1 center hero Studio Emerald #2EB88A)
    let heights: [CGFloat] = [170, 310, 450, 310, 170]
    let alphas: [CGFloat] = [0.46, 0.92, 1.0, 0.92, 0.46]
    let barW: CGFloat = 66
    let spacing: CGFloat = 106
    let startX: CGFloat = 512 - CGFloat(heights.count - 1) * spacing / 2.0

    for (i, h) in heights.enumerated() {
        let cx = startX + CGFloat(i) * spacing
        let br = CGRect(x: cx - barW / 2, y: 512 - h / 2, width: barW, height: h)
        let path = CGPath(roundedRect: br, cornerWidth: barW / 2, cornerHeight: barW / 2, transform: nil)
        ctx.addPath(path)
        if i == 2 {
            // Center hero bar: Studio Emerald #2EB88A
            ctx.setFillColor(CGColor(red: 0.180, green: 0.722, blue: 0.541, alpha: 1.0))
        } else {
            // Matte off-white #F3F5F4
            ctx.setFillColor(CGColor(red: 0.953, green: 0.961, blue: 0.957, alpha: alphas[i]))
        }
        ctx.fillPath()
    }

    // Crisp hairline inner rim (1.5px @ 1024 -> 6px scaled)
    ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerWidth: radius - 3, cornerHeight: radius - 3, transform: nil))
    ctx.setStrokeColor(CGColor(red: 0.953, green: 0.961, blue: 0.957, alpha: 0.14))
    ctx.setLineWidth(6)
    ctx.strokePath()

    ctx.restoreGState()

    guard let cgImg = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: cgImg)
    rep.size = NSSize(width: px, height: px)
    return rep.representation(using: .png, properties: [:])
}

let iconsetDir = FileManager.default.temporaryDirectory.appendingPathComponent("VoxTap-\(UUID().uuidString).iconset")
defer { try? FileManager.default.removeItem(at: iconsetDir) }
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
]

var cache: [Int: Data] = [:]
for (name, px) in specs {
    let data = cache[px] ?? {
        guard let d = renderIcon(size: px) else {
            fputs("Failed to render \(px)px icon\n", stderr)
            exit(1)
        }
        cache[px] = d
        return d
    }()
    try data.write(to: iconsetDir.appendingPathComponent(name))
}

if let p = previewPng, let d512 = cache[512] {
    try d512.write(to: URL(fileURLWithPath: p))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", outIcns]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(proc.terminationStatus)
}
