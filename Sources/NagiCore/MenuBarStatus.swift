import AppKit

public struct MenuBarStatus: Equatable {
    public let icon: Icon
    public let toolTip: String
    public var accessibilityLabel: String { toolTip }

    public init(session: SleepSession, cleanMode: CleanMode, bluetoothEnabled: Bool, hasUpdate: Bool,
                timeZone: TimeZone = .current) {
        switch (session.isActive, cleanMode) {
        case (false, .inactive): icon = .inactive
        case (true, .inactive): icon = .awake
        case (false, .active): icon = .cleaning
        case (true, .active): icon = .awakeAndCleaning
        }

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

        @MainActor public var image: NSImage { Self.images[self]! }

        @MainActor private static let images = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.drawImage()) })

        @MainActor private func drawImage() -> NSImage {
            let vertical = self == .awake || self == .awakeAndCleaning
            let cleaning = self == .cleaning || self == .awakeAndCleaning
            let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { canvas in
                NSGraphicsContext.saveGraphicsState()
                defer { NSGraphicsContext.restoreGraphicsState() }
                NSColor.black.setFill()

                if cleaning {
                    let x: CGFloat = 16.65
                    let y: CGFloat = 14.65
                    let tip: CGFloat = 3.15
                    let inset: CGFloat = 0.9
                    let sparkle = NSBezierPath()
                    sparkle.move(to: NSPoint(x: x, y: y + tip))
                    sparkle.line(to: NSPoint(x: x + inset, y: y + inset))
                    sparkle.line(to: NSPoint(x: x + tip, y: y))
                    sparkle.line(to: NSPoint(x: x + inset, y: y - inset))
                    sparkle.line(to: NSPoint(x: x, y: y - tip))
                    sparkle.line(to: NSPoint(x: x - inset, y: y - inset))
                    sparkle.line(to: NSPoint(x: x - tip, y: y))
                    sparkle.line(to: NSPoint(x: x - inset, y: y + inset))
                    sparkle.close()
                    sparkle.fill()

                    let clearance = NSBezierPath(rect: canvas)
                    clearance.windingRule = .evenOdd
                    clearance.appendOval(in: NSRect(x: x - 4, y: y - 4, width: 8, height: 8))
                    clearance.addClip()
                }

                let split = NSBezierPath()
                if vertical {
                    split.appendRect(NSRect(x: 0, y: 0, width: 9, height: 18))
                    split.appendRect(NSRect(x: 11, y: 0, width: 9, height: 18))
                } else {
                    split.appendRect(NSRect(x: 0, y: 0, width: 20, height: 8))
                    split.appendRect(NSRect(x: 0, y: 10, width: 20, height: 8))
                }
                split.addClip()
                NSBezierPath(ovalIn: canvas.insetBy(dx: 2, dy: 1)).fill()
                return true
            }
            image.isTemplate = true
            return image
        }
    }
}
