import AppKit
import SwiftUI
import NagiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private let updater = AppUpdater()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var panelWindow: NSWindow!
    private var statusTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        model = AppModel()
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "Nagi")
            button.imagePosition = .imageLeading
        }

        let panel = PanelView(
            updater: updater,
            onCheckUpdate: { [weak self] in self?.checkForUpdates() },
            onResize: { [weak self] height in
                DispatchQueue.main.async { self?.resizePanel(height: height) }
            }
        )
        let hosting = NSHostingController(rootView: panel.environmentObject(model))
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = false
        pop.contentSize = NSSize(width: PanelView.width, height: ceil(hosting.view.fittingSize.height))
        popover = pop

        panelWindow = NSWindow(contentRect: NSRect(origin: .zero, size: pop.contentSize),
                               styleMask: [.titled, .closable, .miniaturizable],
                               backing: .buffered, defer: false)
        panelWindow.title = "Nagi"
        panelWindow.isReleasedWhenClosed = false
        panelWindow.contentViewController = hosting
        panelWindow.center()

        model.start()
        updater.start()
        updateStatus()

        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateStatus() }
        }
        RunLoop.main.add(t, forMode: .common)
        statusTimer = t
        showPanelWindow()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanelWindow()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        AccessibilityPermissionGuide.shared.dismiss()
        statusTimer?.invalidate()
        model.shutdown()
        updater.shutdown()
    }

    private func updateStatus() {
        guard let button = statusItem.button else { return }
        let title: String
        if model.cleanMode == .active {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "掃除モード")
            title = ""
        } else if model.session.isActive {
            button.image = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "スリープ防止中")
            title = " " + model.session.remainingLabel(at: Date())
        } else {
            button.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "Nagi 通常")
            title = ""
        }
        button.image?.isTemplate = true
        button.title = title + (updater.hasUpdate ? " •" : "")
        button.toolTip = updater.hasUpdate ? "Nagi（アップデートあり）" : "Nagi"
        button.setAccessibilityHelp(button.toolTip)
    }

    private func checkForUpdates() {
        popover.close()
        DispatchQueue.main.async { [weak self] in self?.updater.check() }
    }

    private func resizePanel(height: CGFloat) {
        guard let popover, let panelWindow, height > 0 else { return }
        let size = NSSize(width: PanelView.width, height: ceil(height))
        if popover.contentSize != size { popover.contentSize = size }
        let oldFrame = panelWindow.frame
        guard panelWindow.contentRect(forFrameRect: oldFrame).size != size else { return }
        var frame = panelWindow.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        frame.origin = NSPoint(x: oldFrame.minX, y: oldFrame.maxY - frame.height)
        panelWindow.setFrame(frame, display: true)
    }

    private func showPanelWindow() {
        if let hosting = popover.contentViewController {
            popover.close()
            popover.contentViewController = nil
            panelWindow.contentViewController = hosting
        }
        model.tick()
        NSApp.activate(ignoringOtherApps: true)
        if panelWindow.isMiniaturized { panelWindow.deminiaturize(nil) }
        panelWindow.makeKeyAndOrderFront(nil)
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if panelWindow.isVisible || panelWindow.isMiniaturized {
            showPanelWindow()
        } else if popover.isShown {
            popover.performClose(sender)
        } else {
            if let hosting = panelWindow.contentViewController {
                panelWindow.contentViewController = nil
                popover.contentViewController = hosting
            }
            model.tick()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
