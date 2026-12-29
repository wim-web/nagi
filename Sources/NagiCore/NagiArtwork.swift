import CoreGraphics

public struct NagiArtwork {
    private let context: CGContext
    private let ink = color(0x2D3459)
    private let white = color(0xFFFFFF)
    private let ice = color(0xCDE4FF)
    private let gold = color(0xFFCA54)

    public init(context: CGContext) {
        self.context = context
    }

    public func panel(in size: CGSize, awake: Bool, cleaning: Bool) {
        context.saveGState()
        defer { context.restoreGState() }
        let scale = min(size.width / 168, size.height / 88)
        context.translateBy(x: (size.width - 168 * scale) / 2, y: (size.height - 88 * scale) / 2)
        context.scaleBy(x: scale, y: scale)
        prepare()
        if awake {
            line(23, 31, 31, 34, gold, 3.4)
            line(30, 19, 36, 25, gold, 3.4)
            line(42, 13, 44, 20, gold, 3.4)
        } else {
            let moon = CGMutablePath()
            moon.move(to: .init(x: 31, y: 16))
            moon.addCurve(to: .init(x: 40, y: 31), control1: .init(x: 26, y: 24), control2: .init(x: 32, y: 32))
            moon.addCurve(to: .init(x: 31, y: 16), control1: .init(x: 26, y: 45), control2: .init(x: 12, y: 20))
            fill(moon, gold)
        }
        if cleaning {
            glint(138, 20, 11, gold)
            glint(150, 33, 5.5, color(0x83B4FF))
            glint(20, 48, 6.5, color(0x83B4FF))
        } else if !awake {
            for (x, y, s) in [(127.0, 26.0, 5.0), (138.0, 12.0, 8.0)] {
                let z = CGMutablePath()
                z.move(to: .init(x: x, y: y + 1))
                z.addLine(to: .init(x: x + s, y: y))
                z.addLine(to: .init(x: x + 1, y: y + s + 1))
                z.addLine(to: .init(x: x + s + 1, y: y + s))
                stroke(z, color(0x8492DC), 2.5)
            }
        } else {
            oval(138, 20, 4.5, 4.5, color(0x91C7FF))
            oval(147, 30, 2.4, 2.4, color(0x91C7FF))
        }
        oval(84, 71, 73, 10, color(0xA8CEFF, 0.4))
        oval(84, 71, 61, 8.5, color(0x85BDF8, 0.65))
        tail()
        portrait(awake: awake)
        line(15, 73, 24, 73, white, 2)
        line(134, 70, 148, 70, white, 2)
        line(32, 81, 41, 81, color(0x91C7FF), 2)
    }

    public func appIcon(in size: CGSize) {
        context.saveGState()
        defer { context.restoreGState() }
        context.scaleBy(x: size.width / 128, y: size.height / 128)
        prepare()
        let tile = CGPath(roundedRect: CGRect(x: 9, y: 9, width: 110, height: 110),
                          cornerWidth: 25, cornerHeight: 25, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -1), blur: 2, color: color(0x233580, 0.35))
        fill(tile, color(0x6881E7))
        context.restoreGState()
        gradient(tile, top: color(0x635ACF), bottom: color(0x96D8FF))
        stroke(tile, color(0xFFFFFF, 0.42), 0.65)
        context.addPath(tile)
        context.clip()
        glint(30, 32, 7, color(0xFFE098))
        glint(93, 22, 4, white)
        oval(104, 39, 2.2, 2.2, white)
        oval(44, 20, 1.5, 1.5, white)
        oval(64, 107, 77, 23, color(0xCCE9FF))
        oval(64, 107, 64, 16, color(0x9FCDFF))
        line(17, 98, 28, 98, white, 1.9)
        line(96, 103, 107, 103, white, 1.9)
        line(83, 107, 88, 107, white, 1.4)
        line(45, 110, 61, 110, color(0xDFF5FF), 1.6)
        context.translateBy(x: -20, y: 21)
        portrait(awake: true)
    }

    private func portrait(awake: Bool) {
        context.saveGState()
        if !awake {
            context.translateBy(x: 0, y: 9.5)
            context.scaleBy(x: 1, y: 0.87)
        }
        let body = CGMutablePath()
        body.move(to: .init(x: 74, y: 13))
        body.addCurve(to: .init(x: 88, y: 4), control1: .init(x: 76, y: 6), control2: .init(x: 83, y: 3))
        body.addQuadCurve(to: .init(x: 85, y: 10), control: .init(x: 85, y: 7))
        body.addQuadCurve(to: .init(x: 96, y: 9), control: .init(x: 91, y: 6))
        body.addQuadCurve(to: .init(x: 92, y: 13), control: .init(x: 93, y: 10))
        body.addCurve(to: .init(x: 129, y: 46), control1: .init(x: 115, y: 15), control2: .init(x: 124, y: 28))
        body.addCurve(to: .init(x: 84, y: 76), control1: .init(x: 138, y: 73), control2: .init(x: 109, y: 76))
        body.addCurve(to: .init(x: 39, y: 46), control1: .init(x: 59, y: 76), control2: .init(x: 30, y: 73))
        body.addCurve(to: .init(x: 74, y: 13), control1: .init(x: 44, y: 29), control2: .init(x: 55, y: 16))
        body.closeSubpath()
        gradient(body, top: color(0xFFFEF7), bottom: color(0xF0F8FF))
        context.saveGState()
        context.addPath(body)
        context.clip()
        let shade = CGMutablePath()
        shade.move(to: .init(x: 37, y: 43))
        shade.addCurve(to: .init(x: 130, y: 39), control1: .init(x: 37, y: 79), control2: .init(x: 129, y: 81))
        shade.addLine(to: .init(x: 141, y: 90))
        shade.addLine(to: .init(x: 27, y: 90))
        fill(shade, ice)
        context.restoreGState()
        stroke(body, ink, 2.5)
        face(awake: awake)
        context.restoreGState()
        for side: CGFloat in [-1, 1] {
            context.saveGState()
            context.translateBy(x: 84, y: 0)
            context.scaleBy(x: side, y: 1)
            let paw = CGMutablePath()
            paw.move(to: .init(x: 18, y: 66))
            paw.addCurve(to: .init(x: 33, y: 80), control1: .init(x: 17, y: 75), control2: .init(x: 25, y: 82))
            paw.addCurve(to: .init(x: 34, y: 63), control1: .init(x: 42, y: 78), control2: .init(x: 39, y: 68))
            gradient(paw, top: white, bottom: ice)
            stroke(paw, ink, 2.45)
            context.restoreGState()
        }
    }

    private func face(awake: Bool) {
        for side: CGFloat in [-1, 1] {
            context.saveGState()
            context.translateBy(x: 84, y: awake ? 0 : 2)
            context.scaleBy(x: side, y: 1)
            oval(28, 52, 7.9, 4.1, color(0xFFB9BC))
            line(25, 51, 26, 50, color(0xFFEEEE), 1.45)
            line(28, 51, 29, 50, color(0xFFEEEE), 1.45)
            if awake {
                oval(19, 42.2, 5.2, 6, ink)
                oval(19 - side * 1.35, 40, 1.7, 1.75, white)
                oval(19 + side * 1.6, 44.7, 0.85, 0.85, color(0xA6C3FF))
            } else {
                let eye = CGMutablePath()
                eye.move(to: .init(x: 13, y: 43))
                eye.addQuadCurve(to: .init(x: 25, y: 42), control: .init(x: 19, y: 49))
                stroke(eye, ink, 3)
            }
            line(37, 47, 48, 44, ink, 1.85)
            line(38, 53, 49, 54.5, ink, 1.85)
            context.restoreGState()
        }
        let y: CGFloat = awake ? 0 : 2
        oval(84, 48 + y, 11.5, 8.3, color(0xE1EEFD))
        let nose = CGMutablePath()
        nose.move(to: .init(x: 80, y: 44 + y))
        nose.addCurve(to: .init(x: 88, y: 44 + y), control1: .init(x: 80, y: 40.5 + y), control2: .init(x: 88, y: 40.5 + y))
        nose.addCurve(to: .init(x: 80, y: 44 + y), control1: .init(x: 87, y: 48.5 + y), control2: .init(x: 81, y: 48.5 + y))
        fill(nose, ink)
        line(84, 45 + y, 84, 48 + y, ink, 1.9)
        let smile = CGMutablePath()
        smile.move(to: .init(x: 77, y: 49 + y))
        smile.addQuadCurve(to: .init(x: 84, y: 48 + y), control: .init(x: 80.5, y: 53 + y))
        smile.addQuadCurve(to: .init(x: 91, y: 49 + y), control: .init(x: 87.5, y: 53 + y))
        stroke(smile, ink, 1.95)
    }

    private func tail() {
        let fin = CGMutablePath()
        fin.move(to: .init(x: 112, y: 67))
        fin.addCurve(to: .init(x: 143, y: 52), control1: .init(x: 140, y: 67), control2: .init(x: 141, y: 27))
        fin.addCurve(to: .init(x: 128, y: 68), control1: .init(x: 165, y: 45), control2: .init(x: 152, y: 70))
        fin.closeSubpath()
        gradient(fin, top: white, bottom: ice)
        stroke(fin, ink, 2.4)
    }

    private func prepare() {
        context.setLineCap(.round)
        context.setLineJoin(.round)
    }

    private func glint(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tint: CGColor) {
        let star = CGMutablePath()
        star.move(to: .init(x: x, y: y - r))
        for (dx, dy) in [(1, 0), (0, 1), (-1, 0), (0, -1)] {
            let a = CGFloat(dx), b = CGFloat(dy)
            star.addQuadCurve(to: .init(x: x + a * r, y: y + b * r),
                              control: .init(x: x + (a + b) * r * 0.18, y: y + (b - a) * r * 0.18))
        }
        fill(star, tint)
    }

    private func fill(_ path: CGPath, _ color: CGColor) {
        context.addPath(path)
        context.setFillColor(color)
        context.fillPath()
    }

    private func stroke(_ path: CGPath, _ color: CGColor, _ width: CGFloat) {
        context.addPath(path)
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.strokePath()
    }

    private func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ color: CGColor) {
        context.setFillColor(color)
        context.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry))
    }

    private func line(_ x: CGFloat, _ y: CGFloat, _ endX: CGFloat, _ endY: CGFloat, _ color: CGColor, _ width: CGFloat) {
        let path = CGMutablePath()
        path.move(to: .init(x: x, y: y))
        path.addLine(to: .init(x: endX, y: endY))
        stroke(path, color, width)
    }

    private func gradient(_ shape: CGPath, top: CGColor, bottom: CGColor) {
        let bounds = shape.boundingBoxOfPath
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top, bottom] as CFArray, locations: nil)!
        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.drawLinearGradient(gradient, start: .init(x: 0, y: bounds.minY), end: .init(x: 0, y: bounds.maxY), options: [])
        context.restoreGState()
    }
}

private func color(_ rgb: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}
