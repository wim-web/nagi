import AppKit

public struct MenuBarStatus: Equatable {
    public let icon: Icon
    public let toolTip: String
    public var accessibilityLabel: String { toolTip }

    public init(session: SleepSession, cleanMode: CleanMode, bluetoothEnabled: Bool, hasUpdate: Bool,
                timeZone: TimeZone = .current) {
        icon = Icon(session: session, cleanMode: cleanMode)

        var lines = ["Nagi"]
        switch session {
        case .off:
            lines.append("スリープ防止オフ")
        case .indefinite:
            lines.append("スリープ防止中（無期限）")
        case .until(let end):
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "ja_JP")
            formatter.timeZone = timeZone
            formatter.dateFormat = "HH:mm"
            lines.append("スリープ防止中（\(formatter.string(from: end))まで）")
        }
        if cleanMode == .active { lines.append("掃除モード中") }
        if bluetoothEnabled { lines.append("スリープ時に Bluetooth をオフ") }
        if hasUpdate { lines.append("アップデートあり") }
        toolTip = lines.joined(separator: "\n")
    }

    public enum Icon: CaseIterable {
        case inactive
        case awake
        case cleaning
        case awakeAndCleaning

        public init(session: SleepSession, cleanMode: CleanMode) {
            switch (session.isActive, cleanMode) {
            case (false, .inactive): self = .inactive
            case (true, .inactive): self = .awake
            case (false, .active): self = .cleaning
            case (true, .active): self = .awakeAndCleaning
            }
        }

        public var isAwake: Bool { self == .awake || self == .awakeAndCleaning }
        public var isCleaning: Bool { self == .cleaning || self == .awakeAndCleaning }

        @MainActor public var image: NSImage { Self.images[self]! }

        @MainActor private static let images = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.drawImage()) })

        @MainActor private func drawImage() -> NSImage {
            let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
                guard let context = NSGraphicsContext.current?.cgContext else { return false }
                context.saveGState()
                defer { context.restoreGState() }

                // Cut the face out of the template alpha without clearing the menu bar underneath.
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                context.addPath(Self.sealOutline)
                context.fillPath()

                if isCleaning {
                    context.addLines(between: [
                        CGPoint(x: 17.15, y: 17.1), CGPoint(x: 18.05, y: 15.2),
                        CGPoint(x: 19.8, y: 14.25), CGPoint(x: 18.05, y: 13.3),
                        CGPoint(x: 17.15, y: 11.4), CGPoint(x: 16.25, y: 13.3),
                        CGPoint(x: 14.5, y: 14.25), CGPoint(x: 16.25, y: 15.2),
                    ])
                    context.closePath()
                    context.fillPath()
                }
                context.setBlendMode(.clear)
                Self.drawFace(in: context, awake: isAwake)
                context.endTransparencyLayer()
                return true
            }
            image.isTemplate = true
            return image
        }

        private static let sealOutline: CGPath = {
            let outline = CGMutablePath()
            outline.move(to: CGPoint(x: 3.65, y: 2.35))
            outline.addCurve(to: CGPoint(x: 0.8, y: 2.95),
                             control1: CGPoint(x: 2.2, y: 1.85), control2: CGPoint(x: 0.65, y: 1.75))
            outline.addCurve(to: CGPoint(x: 1.75, y: 4.9),
                             control1: CGPoint(x: 0.95, y: 3.7), control2: CGPoint(x: 1.25, y: 4.2))
            outline.addCurve(to: CGPoint(x: 6.65, y: 13.3),
                             control1: CGPoint(x: 0.9, y: 7.8), control2: CGPoint(x: 2.8, y: 12.5))
            outline.addCurve(to: CGPoint(x: 10.25, y: 16.3),
                             control1: CGPoint(x: 6.8, y: 15.1), control2: CGPoint(x: 8.5, y: 16.5))
            outline.addQuadCurve(to: CGPoint(x: 9.35, y: 14.8), control: CGPoint(x: 9.5, y: 15.75))
            outline.addQuadCurve(to: CGPoint(x: 12.4, y: 14.6), control: CGPoint(x: 10.75, y: 15.5))
            outline.addQuadCurve(to: CGPoint(x: 11.15, y: 13.3), control: CGPoint(x: 11.35, y: 14.1))
            outline.addCurve(to: CGPoint(x: 16.4, y: 4.9),
                             control1: CGPoint(x: 14.9, y: 12.8), control2: CGPoint(x: 17.35, y: 8.1))
            outline.addCurve(to: CGPoint(x: 17.35, y: 2.95),
                             control1: CGPoint(x: 16.75, y: 4.2), control2: CGPoint(x: 17.2, y: 3.7))
            outline.addCurve(to: CGPoint(x: 14.5, y: 2.35),
                             control1: CGPoint(x: 17.5, y: 1.75), control2: CGPoint(x: 15.95, y: 1.85))
            outline.addCurve(to: CGPoint(x: 3.65, y: 2.35),
                             control1: CGPoint(x: 12, y: 1.15), control2: CGPoint(x: 6.15, y: 1.15))
            outline.closeSubpath()
            return outline
        }()

        private static func drawFace(in context: CGContext, awake: Bool) {
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setLineWidth(1.2)
            for x: CGFloat in [5.35, 12.65] {
                if awake {
                    context.fillEllipse(in: CGRect(x: x - 1.15, y: 7, width: 2.3, height: 2.45))
                } else {
                    context.move(to: CGPoint(x: x - 1.1, y: 8.35))
                    context.addQuadCurve(to: CGPoint(x: x + 1.1, y: 8.35), control: CGPoint(x: x, y: 6.85))
                    context.strokePath()
                }
            }

            context.move(to: CGPoint(x: 7.75, y: 6.45))
            context.addQuadCurve(to: CGPoint(x: 10.25, y: 6.45), control: CGPoint(x: 9, y: 7.2))
            context.addQuadCurve(to: CGPoint(x: 9, y: 5.2), control: CGPoint(x: 10.3, y: 5.65))
            context.addQuadCurve(to: CGPoint(x: 7.75, y: 6.45), control: CGPoint(x: 7.7, y: 5.65))
            context.closePath()
            context.fillPath()

            context.setLineWidth(1)
            context.move(to: CGPoint(x: 6.65, y: 5.05))
            context.addQuadCurve(to: CGPoint(x: 9, y: 5.35), control: CGPoint(x: 7.65, y: 3.8))
            context.addQuadCurve(to: CGPoint(x: 11.35, y: 5.05), control: CGPoint(x: 10.35, y: 3.8))
            context.strokePath()
        }
    }
}
