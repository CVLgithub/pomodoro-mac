#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate_icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}

let iconsetURL = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconsetURL, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for spec in specs {
    let s = CGFloat(spec.px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: spec.px,
        pixelsHigh: spec.px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        continue
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = s * 0.08
    let tile = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: s * 0.22, yRadius: s * 0.22)

    // Warm crimson-coral Pomodoro gradient
    let grad = NSGradient(
        starting: NSColor(srgbRed: 0.90, green: 0.27, blue: 0.20, alpha: 1.0),
        ending: NSColor(srgbRed: 0.72, green: 0.14, blue: 0.13, alpha: 1.0)
    )
    grad?.draw(in: tilePath, angle: -90)

    // Subtle inner highlight border
    NSColor.white.withAlphaComponent(0.22).setStroke()
    tilePath.lineWidth = max(1, s * 0.014)
    tilePath.stroke()

    let center = NSPoint(x: s * 0.5, y: s * 0.47)
    let ringRadius = s * 0.27

    // Dial track
    let track = NSBezierPath()
    track.appendArc(withCenter: center, radius: ringRadius, startAngle: 0, endAngle: 360)
    track.lineWidth = max(1.6, s * 0.068)
    NSColor.white.withAlphaComponent(0.28).setStroke()
    track.stroke()

    // Active Pomodoro arc (3/4 focus progress)
    let arc = NSBezierPath()
    arc.appendArc(withCenter: center, radius: ringRadius, startAngle: 90, endAngle: -165, clockwise: true)
    arc.lineWidth = max(1.6, s * 0.068)
    arc.lineCapStyle = .round
    NSColor.white.setStroke()
    arc.stroke()

    // Small stem / leaf at top of timer ring
    let stem = NSBezierPath()
    stem.move(to: NSPoint(x: s * 0.5, y: s * 0.76))
    stem.curve(
        to: NSPoint(x: s * 0.61, y: s * 0.83),
        controlPoint1: NSPoint(x: s * 0.52, y: s * 0.81),
        controlPoint2: NSPoint(x: s * 0.57, y: s * 0.83)
    )
    stem.lineWidth = max(1.4, s * 0.05)
    stem.lineCapStyle = .round
    NSColor(srgbRed: 0.65, green: 0.96, blue: 0.72, alpha: 1.0).setStroke()
    stem.stroke()

    // Crisp timer hands inside ring
    let hands = NSBezierPath()
    hands.move(to: NSPoint(x: center.x, y: center.y + ringRadius * 0.56))
    hands.line(to: center)
    hands.line(to: NSPoint(x: center.x + ringRadius * 0.42, y: center.y - ringRadius * 0.14))
    hands.lineWidth = max(1.4, s * 0.052)
    hands.lineCapStyle = .round
    hands.lineJoinStyle = .round
    NSColor.white.setStroke()
    hands.stroke()

    // Center pivot dot
    let dotR = max(1.0, s * 0.036)
    let dot = NSBezierPath(ovalIn: NSRect(x: center.x - dotR, y: center.y - dotR, width: dotR * 2, height: dotR * 2))
    NSColor.white.setFill()
    dot.fill()

    NSGraphicsContext.restoreGraphicsState()

    if let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: iconsetURL.appendingPathComponent(spec.name), options: .atomic)
    }
}
