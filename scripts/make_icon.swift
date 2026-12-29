#!/usr/bin/env swift
// Nagi のオリジナルアイコンを生成する（オフライン・標準フレームワークのみ）。
// 使い方: swift scripts/make_icon.swift <出力する .iconset ディレクトリ>
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("usage: make_icon.swift <iconset-dir>\n", stderr)
    exit(2)
}
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let entries: [(pixels: Int, name: String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png"),
]

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixels, height: pixels)
    NSGraphicsContext.saveGraphicsState()
    let nsContext = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsContext
    let cg = nsContext.cgContext
    let scale = CGFloat(pixels) / 1024.0
    cg.scaleBy(x: scale, y: scale)
    cg.setAllowsAntialiasing(true)
    cg.interpolationQuality = .high

    // 角丸の背景（夜から深い海への落ち着いたグラデーション）
    let bounds = CGRect(x: 56, y: 56, width: 912, height: 912)
    let rounded = CGPath(roundedRect: bounds, cornerWidth: 210, cornerHeight: 210, transform: nil)
    cg.saveGState()
    cg.addPath(rounded)
    cg.clip()
    let space = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.055, green: 0.085, blue: 0.165, alpha: 1.0),
        CGColor(red: 0.075, green: 0.235, blue: 0.320, alpha: 1.0),
    ] as CFArray
    let gradient = CGGradient(colorsSpace: space, colors: bgColors, locations: [0.0, 1.0])!
    cg.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 968), end: CGPoint(x: 512, y: 56), options: [])

    // 静かな月（三日月）— 塗りの重ねではなく even-odd で切り抜く
    let crescent = CGMutablePath()
    crescent.addEllipse(in: CGRect(x: 270, y: 380, width: 430, height: 430))
    crescent.addEllipse(in: CGRect(x: 372, y: 478, width: 380, height: 380))
    cg.addPath(crescent)
    cg.setFillColor(CGColor(red: 0.965, green: 0.925, blue: 0.780, alpha: 1.0))
    cg.fillPath(using: .evenOdd)

    // 凪いだ水面の波（3本）
    let waves: [(y: CGFloat, alpha: CGFloat, width: CGFloat)] = [
        (300, 0.90, 26),
        (232, 0.62, 22),
        (168, 0.38, 18),
    ]
    for wave in waves {
        let path = CGMutablePath()
        let left: CGFloat = 210
        let right: CGFloat = 814
        let amp: CGFloat = 30
        let y = wave.y
        path.move(to: CGPoint(x: left, y: y))
        path.addCurve(to: CGPoint(x: 412, y: y), control1: CGPoint(x: left + 60, y: y + amp), control2: CGPoint(x: 350, y: y + amp))
        path.addCurve(to: CGPoint(x: right, y: y), control1: CGPoint(x: 474, y: y - amp), control2: CGPoint(x: right - 70, y: y - amp))
        cg.addPath(path)
        cg.setStrokeColor(CGColor(red: 0.38, green: 0.82, blue: 0.80, alpha: wave.alpha))
        cg.setLineWidth(wave.width)
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.strokePath()
    }

    // 小さな星をひとつ（控えめなアクセント）
    cg.setFillColor(CGColor(red: 0.95, green: 0.93, blue: 0.80, alpha: 0.9))
    cg.fillEllipse(in: CGRect(x: 690, y: 700, width: 34, height: 34))
    cg.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for entry in entries {
    let data = render(pixels: entry.pixels)
    try data.write(to: outDir.appendingPathComponent(entry.name))
}
print("icon generated: \(outDir.path)")
