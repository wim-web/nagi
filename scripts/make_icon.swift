import AppKit

@main
struct MakeIcon {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            fputs("usage: make_icon <iconset-dir>\n", stderr)
            exit(2)
        }
        let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        for entry in entries {
            let data = try render(pixels: entry.pixels)
            try data.write(to: outDir.appendingPathComponent(entry.name))
        }
    }

    private static let entries: [(pixels: Int, name: String)] = [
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

    private static func render(pixels: Int) throws -> Data {
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap)?.cgContext else {
            throw CocoaError(.fileWriteUnknown)
        }
        let size = CGSize(width: pixels, height: pixels)
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        NagiArtwork(context: context).appIcon(in: size)
        guard let data = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return data
    }
}
