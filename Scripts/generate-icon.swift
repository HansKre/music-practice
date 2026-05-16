#!/usr/bin/env swift

// Generates a macOS app icon (.icns) for MusicPractice.
// Usage: swift Scripts/generate-icon.swift

import AppKit
import Foundation

let sizes = [16, 32, 64, 128, 256, 512, 1024]

let scriptDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let repoRoot = scriptDir.deletingLastPathComponent()
let iconsetPath = repoRoot.appendingPathComponent("MusicPractice/Resources/AppIcon.iconset")
let icnsPath = repoRoot.appendingPathComponent("MusicPractice/Resources/AppIcon.icns")

// Create iconset directory
try? FileManager.default.removeItem(at: iconsetPath)
try FileManager.default.createDirectory(at: iconsetPath, withIntermediateDirectories: true)

func drawIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let image = NSImage(size: NSSize(width: s, height: s))
    image.lockFocus()

    let ctx = NSGraphicsContext.current!.cgContext

    // Background: rounded rectangle with gradient
    let cornerRadius = s * 0.2
    let bgRect = CGRect(x: 0, y: 0, width: s, height: s)
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.addPath(bgPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let gradientColors = [
        CGColor(red: 0.15, green: 0.35, blue: 0.75, alpha: 1.0),
        CGColor(red: 0.45, green: 0.20, blue: 0.80, alpha: 1.0),
    ] as CFArray
    let gradient = CGGradient(colorsSpace: colorSpace, colors: gradientColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // Draw a music note (eighth note)
    ctx.setFillColor(CGColor.white)
    ctx.setStrokeColor(CGColor.white)

    let noteScale = s / 1024.0

    // Note head (oval)
    let headCenterX = s * 0.38
    let headCenterY = s * 0.28
    let headRx = 90.0 * noteScale
    let headRy = 70.0 * noteScale
    let headRotation = -CGFloat.pi / 6

    ctx.saveGState()
    ctx.translateBy(x: headCenterX, y: headCenterY)
    ctx.rotate(by: headRotation)
    let headRect = CGRect(x: -headRx, y: -headRy, width: headRx * 2, height: headRy * 2)
    ctx.fillEllipse(in: headRect)
    ctx.restoreGState()

    // Stem
    let stemX = headCenterX + headRx * cos(headRotation) * 0.8
    let stemBottom = headCenterY + headRx * sin(headRotation) * 0.3
    let stemTop = s * 0.82
    let stemWidth = 22.0 * noteScale

    ctx.fill(CGRect(x: stemX - stemWidth / 2, y: stemBottom, width: stemWidth, height: stemTop - stemBottom))

    // Flag (curved beam)
    let flagStartY = stemTop
    let flagEndY = stemTop - 200 * noteScale
    let flagWidth = 120.0 * noteScale

    ctx.setLineWidth(22.0 * noteScale)
    ctx.setLineCap(.round)
    ctx.move(to: CGPoint(x: stemX, y: flagStartY))
    ctx.addCurve(
        to: CGPoint(x: stemX + flagWidth, y: flagEndY),
        control1: CGPoint(x: stemX + flagWidth * 1.2, y: flagStartY - 20 * noteScale),
        control2: CGPoint(x: stemX + flagWidth * 0.8, y: flagEndY + 60 * noteScale)
    )
    ctx.strokePath()

    // Second flag
    let flag2StartY = flagStartY - 60 * noteScale
    let flag2EndY = flagEndY - 40 * noteScale
    ctx.move(to: CGPoint(x: stemX, y: flag2StartY))
    ctx.addCurve(
        to: CGPoint(x: stemX + flagWidth * 0.9, y: flag2EndY),
        control1: CGPoint(x: stemX + flagWidth * 1.1, y: flag2StartY - 20 * noteScale),
        control2: CGPoint(x: stemX + flagWidth * 0.7, y: flag2EndY + 60 * noteScale)
    )
    ctx.strokePath()

    // Waveform lines at the bottom
    ctx.setLineWidth(max(2, 8.0 * noteScale))
    ctx.setLineCap(.round)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.4))

    let waveY = s * 0.15
    let waveStartX = s * 0.15
    let waveEndX = s * 0.85
    let waveAmplitudes: [CGFloat] = [0.02, 0.04, 0.06, 0.08, 0.06, 0.09, 0.05, 0.07, 0.03, 0.06, 0.08, 0.04, 0.02]

    for (i, amp) in waveAmplitudes.enumerated() {
        let x = waveStartX + (waveEndX - waveStartX) * CGFloat(i) / CGFloat(waveAmplitudes.count - 1)
        let h = amp * s
        ctx.move(to: CGPoint(x: x, y: waveY - h))
        ctx.addLine(to: CGPoint(x: x, y: waveY + h))
        ctx.strokePath()
    }

    image.unlockFocus()
    return image
}

func saveIcon(_ image: NSImage, name: String) {
    guard let tiffData = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiffData),
          let pngData = bitmap.representation(using: .png, properties: [:]) else {
        print("Failed to create PNG for \(name)")
        return
    }
    let url = iconsetPath.appendingPathComponent(name)
    try! pngData.write(to: url)
}

// Generate all required sizes for macOS iconset
for size in sizes {
    let image = drawIcon(size: size)
    if size <= 512 {
        saveIcon(image, name: "icon_\(size)x\(size).png")
    }
    // @2x versions (each size also serves as 2x of half-size)
    if size >= 32 {
        let halfSize = size / 2
        saveIcon(image, name: "icon_\(halfSize)x\(halfSize)@2x.png")
    }
}

print("Generated iconset at: \(iconsetPath.path)")

// Convert to .icns using iconutil
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconsetPath.path, "-o", icnsPath.path]
try process.run()
process.waitUntilExit()

if process.terminationStatus == 0 {
    // Clean up iconset directory
    try? FileManager.default.removeItem(at: iconsetPath)
    print("Generated .icns at: \(icnsPath.path)")
} else {
    print("iconutil failed with status \(process.terminationStatus)")
    exit(1)
}
