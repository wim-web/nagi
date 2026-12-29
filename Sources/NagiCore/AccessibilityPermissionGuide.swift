import AppKit
import ApplicationServices
import SwiftUI

@MainActor
public final class AccessibilityPermissionGuide {
    public static let shared = AccessibilityPermissionGuide()

    private static let settingsBundleID = "com.apple.systempreferences"
    private static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    private struct Session {
        let openedAt: TimeInterval
        var lastWindowAt: TimeInterval?
    }

    private var panel: AccessibilityDragPanel?
    private var timer: Timer?
    private var session: Session?

    private init() {}

    public func openSettings() {
        guard NSWorkspace.shared.open(Self.settingsURL), !AXIsProcessTrusted() else {
            dismiss()
            return
        }

        session = Session(openedAt: ProcessInfo.processInfo.systemUptime)
        if timer == nil {
            let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.update() }
            }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
        update()
    }

    public func dismiss() {
        timer?.invalidate()
        timer = nil
        session = nil
        panel?.orderOut(nil)
        panel = nil
    }

    private func update() {
        if AXIsProcessTrusted() {
            dismiss()
            return
        }

        guard let session else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard let settings = NSRunningApplication.runningApplications(withBundleIdentifier: Self.settingsBundleID).first,
              settings.isActive else {
            panel?.orderOut(nil)
            let deadline = session.lastWindowAt.map { $0 + 5 } ?? session.openedAt + 10
            if now >= deadline { dismiss() }
            return
        }

        let screens = NSScreen.screens
        let windows = Self.windows(for: settings.processIdentifier, primaryTop: screens.first?.frame.maxY ?? 0)
        let settingsFrame = windows?.max { $0.width * $0.height < $1.width * $1.height }
        if settingsFrame != nil {
            self.session?.lastWindowAt = now
        } else if let lastWindowAt = session.lastWindowAt {
            panel?.orderOut(nil)
            if now - lastWindowAt >= 0.75 { dismiss() }
            return
        } else {
            let elapsed = now - session.openedAt
            if elapsed >= 10 { dismiss() }
            guard elapsed >= 1.5, elapsed < 10 else { return }
        }

        let screen = settingsFrame.flatMap { window in
            screens.filter { $0.frame.intersects(window) }.max {
                let first = $0.frame.intersection(window)
                let second = $1.frame.intersection(window)
                return first.width * first.height < second.width * second.height
            }
        } ?? screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? screens.first

        guard let bounds = screen?.visibleFrame else { return }
        let frame = settingsFrame.flatMap { AccessibilityDragPlacement.frame(beside: $0, in: bounds) }
            ?? AccessibilityDragPlacement.compactFrame(
                beside: settingsFrame,
                in: bounds,
                rightToLeft: NSApp.userInterfaceLayoutDirection == .rightToLeft
            )
        guard let frame else {
            panel?.orderOut(nil)
            return
        }

        let guide: AccessibilityDragPanel
        if let panel {
            guide = panel
        } else {
            let bundle = Bundle.main
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? bundle.bundleURL.deletingPathExtension().lastPathComponent
            guide = AccessibilityDragPanel(bundleURL: bundle.bundleURL, appName: name) { [weak self] in
                self?.dismiss()
            }
            panel = guide
        }
        if guide.frame != frame { guide.setFrame(frame, display: true) }
        if !guide.isVisible { guide.orderFrontRegardless() }
    }

    private static func windows(for pid: pid_t, primaryTop: CGFloat) -> [CGRect]? {
        // Window Server exposes these bounds and owner IDs without Screen Recording permission.
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (windows as? [[String: Any]])?.compactMap { window in
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= 240, frame.height >= 160 else { return nil }
            return AccessibilityDragPlacement.appKitFrame(from: frame, primaryTop: primaryTop)
        }
    }
}

enum AccessibilityDragPlacement {
    static let panelSize = CGSize(width: 264, height: 152)
    static let compactSize = CGSize(width: 142, height: 48)

    static func appKitFrame(from frame: CGRect, primaryTop: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: primaryTop - frame.maxY, width: frame.width, height: frame.height)
    }

    static func frame(beside window: CGRect, in visibleFrame: CGRect) -> CGRect? {
        outsideFrame(beside: window, in: visibleFrame, size: panelSize, minimumWidth: 194)
    }

    private static func outsideFrame(beside window: CGRect, in visibleFrame: CGRect,
                                     size: CGSize, minimumWidth: CGFloat) -> CGRect? {
        let bounds = visibleFrame.insetBy(dx: 8, dy: 8)
        let gap: CGFloat = 12
        let height = size.height
        guard bounds.width >= minimumWidth, bounds.height >= height else { return nil }

        let right = max(bounds.minX, window.maxX + gap)
        let left = min(bounds.maxX, window.minX - gap)
        let rightWidth = min(bounds.maxX - right, size.width)
        let leftWidth = min(left - bounds.minX, size.width)
        if max(rightWidth, leftWidth) >= minimumWidth {
            let y = min(max(window.maxY - height - 24, bounds.minY), bounds.maxY - height)
            if rightWidth >= leftWidth {
                return CGRect(x: right, y: y, width: rightWidth, height: height)
            }
            return CGRect(x: left - leftWidth, y: y, width: leftWidth, height: height)
        }

        let width = min(bounds.width, size.width)
        let x = min(max(window.minX, bounds.minX), bounds.maxX - width)
        let below = min(bounds.maxY, window.minY - gap) - height
        if below >= bounds.minY { return CGRect(x: x, y: below, width: width, height: height) }

        let above = max(bounds.minY, window.maxY + gap)
        if above + height <= bounds.maxY { return CGRect(x: x, y: above, width: width, height: height) }
        return nil
    }

    static func compactFrame(beside window: CGRect?, in visibleFrame: CGRect, rightToLeft: Bool) -> CGRect? {
        let bounds = visibleFrame.insetBy(dx: 8, dy: 8)
        let width = compactSize.width
        let height = compactSize.height
        guard bounds.width >= width, bounds.height >= height else { return nil }

        guard let window else {
            let edgeX = rightToLeft ? bounds.maxX - width : bounds.minX
            return CGRect(x: edgeX, y: bounds.minY, width: width, height: height)
        }
        if let frame = outsideFrame(beside: window, in: visibleFrame, size: compactSize, minimumWidth: width) {
            return frame
        }

        // Keep the strip in the leading navigation sidebar, outside the permission list.
        let sidebar = CGRect(x: rightToLeft ? window.maxX - 170 : window.minX,
                             y: window.minY, width: 170, height: window.height)
        let available = sidebar.intersection(bounds)
        guard !available.isNull, available.width >= width, available.height >= height else { return nil }
        let x = rightToLeft ? max(available.minX, available.maxX - width - 6)
            : min(available.minX + 6, available.maxX - width)
        let y = min(max(window.minY + 12, available.minY), available.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

@MainActor
final class AccessibilityDragPanel: NSPanel {
    init(bundleURL: URL, appName: String, onClose: @escaping () -> Void) {
        super.init(
            contentRect: CGRect(origin: .zero, size: AccessibilityDragPlacement.panelSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        title = "アクセシビリティの許可"
        level = .floating
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false
        isMovable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false

        let hosting = NSHostingView(rootView: AccessibilityGuideContent(
            bundleURL: bundleURL,
            appName: appName,
            icon: NSWorkspace.shared.icon(forFile: bundleURL.path),
            onClose: onClose
        ))
        hosting.sizingOptions = []
        contentView = hosting
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private struct AccessibilityGuideContent: View {
    let bundleURL: URL
    let appName: String
    let icon: NSImage
    let onClose: () -> Void

    var body: some View {
        GeometryReader { geometry in
            Group {
                if geometry.size.height <= AccessibilityDragPlacement.compactSize.height {
                    HStack(spacing: 4) {
                        dragTile(compact: true)
                        GuideDismissButton(onClose: onClose)
                            .frame(width: 20, height: 20)
                    }
                    .padding(6)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: "lock.shield.fill")
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                            Text("アクセシビリティの許可")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 0)
                            GuideDismissButton(onClose: onClose)
                                .frame(width: 20, height: 20)
                        }
                        .font(.system(size: 12, weight: .bold, design: .rounded))

                        dragTile(compact: false)

                        Text("一覧にある場合はスイッチをオンにします。")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background {
            RoundedRectangle(cornerRadius: 15).fill(Color(nsColor: .windowBackgroundColor))
                .overlay {
                    RoundedRectangle(cornerRadius: 15)
                        .fill(.linearGradient(colors: [Color.accentColor.opacity(0.12), .clear],
                                              startPoint: .topLeading, endPoint: .bottomTrailing))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 15).strokeBorder(Color.primary.opacity(0.12))
                .allowsHitTesting(false)
        }
    }

    private func dragTile(compact: Bool) -> some View {
        HStack(spacing: compact ? 4 : 8) {
            Image(nsImage: icon)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: compact ? 25 : 36, height: compact ? 25 : 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(appName)
                    .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                Text(compact ? "一覧へドラッグ" : "アイコンを一覧へドラッグ")
                    .font(.system(size: compact ? 9 : 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(compact ? 3 : 7)
        .background {
            RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.12))
        }
        .accessibilityHidden(true)
        .overlay {
            GuideDragView(bundleURL: bundleURL, appName: appName, icon: icon)
        }
        .help(compact ? "一覧にある場合はスイッチをオンにします。" : "アイコンを「アクセシビリティ」の一覧へドラッグ")
    }
}

private struct GuideDismissButton: NSViewRepresentable {
    let onClose: () -> Void

    func makeNSView(context: Context) -> GuideCloseButton {
        let button = GuideCloseButton()
        button.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "閉じる")
        button.imageScaling = .scaleProportionallyDown
        button.contentTintColor = .secondaryLabelColor
        button.isBordered = false
        button.toolTip = "閉じる"
        button.setAccessibilityLabel("閉じる")
        button.target = button
        button.action = #selector(GuideCloseButton.dismiss)
        return button
    }

    func updateNSView(_ button: GuideCloseButton, context: Context) {
        button.onClose = onClose
    }
}

private final class GuideCloseButton: NSButton {
    var onClose: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    @objc func dismiss() { onClose?() }
}

private struct GuideDragView: NSViewRepresentable {
    let bundleURL: URL
    let appName: String
    let icon: NSImage

    func makeNSView(context: Context) -> AccessibilityAppDragSource {
        AccessibilityAppDragSource(bundleURL: bundleURL, appName: appName, icon: icon)
    }

    func updateNSView(_ view: AccessibilityAppDragSource, context: Context) {}
}

@MainActor
final class AccessibilityAppDragSource: NSView, NSDraggingSource {
    private let bundleURL: URL
    private let icon: NSImage

    init(bundleURL: URL, appName: String, icon: NSImage) {
        self.bundleURL = bundleURL
        self.icon = icon
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(appName)
        setAccessibilityHelp("アイコンを「アクセシビリティ」の一覧へドラッグ")
    }

    required init?(coder: NSCoder) { nil }

    static func pasteboardWriter(for bundleURL: URL) -> NSURL { bundleURL as NSURL }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let item = NSDraggingItem(pasteboardWriter: Self.pasteboardWriter(for: bundleURL))
        item.setDraggingFrame(CGRect(x: point.x - 20, y: point.y - 20, width: 40, height: 40), contents: icon)
        beginDraggingSession(with: [item], event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .link] : []
    }
}
