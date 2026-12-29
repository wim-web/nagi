import AppKit
import SwiftUI
import NagiCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private let updater = AppUpdater()
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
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

        let panel = PanelView(updater: updater) { [weak self] in self?.checkForUpdates() }
        let hosting = NSHostingController(rootView: panel.environmentObject(model))
        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = false
        pop.contentViewController = hosting
        pop.contentSize = NSSize(width: 390, height: 600)
        popover = pop

        model.start()
        updater.start()
        updateStatus()

        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateStatus() }
        }
        RunLoop.main.add(t, forMode: .common)
        statusTimer = t
    }

    func applicationWillTerminate(_ notification: Notification) {
        AccessibilityPermissionGuide.shared.dismiss()
        statusTimer?.invalidate()
        updater.shutdown()
        model.shutdown()
    }

    private func updateStatus() {
        guard let button = statusItem.button else { return }
        let snap = model.snapshot
        let title: String
        if model.cleanActive {
            button.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: "掃除モード")
            title = " " + SleepEngine.formatRemaining(model.cleanRemaining)
        } else if snap.isPreventingSleep {
            button.image = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "スリープ防止中")
            let remaining = SleepEngine.formatRemaining(snap.remaining(at: Date()))
            title = " \(remaining)"
        } else {
            button.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "Nagi 通常")
            title = ""
        }
        button.image?.isTemplate = true
        let availability = updater.hasUpdate ? " — アップデートあり" : ""
        button.title = title + (updater.hasUpdate ? " •" : "")
        button.toolTip = "Nagi — スリープ防止とメニューバーユーティリティ\(availability)"
        button.setAccessibilityHelp(button.toolTip)
    }

    private func checkForUpdates() {
        popover.close()
        DispatchQueue.main.async { [weak self] in self?.updater.check() }
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            model.tick()
            model.refreshAudio()
            model.refreshVolumes()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}
