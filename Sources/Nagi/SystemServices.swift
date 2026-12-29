import ApplicationServices
import CoreGraphics
import Foundation
import IOKit.pwr_mgt
import NagiCore

final class SleepAssertionController {
    private var assertionID: IOPMAssertionID = 0
    private(set) var current: AssertionKind = .none
    private(set) var lastError: String?

    func apply(_ desired: AssertionKind) {
        guard desired != current else { return }
        release()
        guard desired != .none else { return }

        let type: CFString
        switch desired {
        case .systemOnly:
            type = kIOPMAssertionTypePreventUserIdleSystemSleep as CFString
        case .systemAndDisplay:
            type = kIOPMAssertionTypeNoDisplaySleep as CFString
        case .none:
            return
        }
        var newID: IOPMAssertionID = 0
        let reason = "Nagi: user-requested sleep prevention" as CFString
        let result = IOPMAssertionCreateWithName(type, IOPMAssertionLevel(kIOPMAssertionLevelOn), reason, &newID)
        if result == kIOReturnSuccess {
            assertionID = newID
            current = desired
            lastError = nil
        } else {
            current = .none
            lastError = "スリープ防止を開始できませんでした。"
        }
    }

    func release() {
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
        current = .none
        lastError = nil
    }
}

final class CleanInputBlocker {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    var onRelease: (() -> Void)?
    var onDisabled: (() -> Void)?

    var isOperational: Bool {
        guard let tap else { return false }
        return CFMachPortIsValid(tap) && CGEvent.tapIsEnabled(tap: tap)
    }

    static func isPermitted() -> Bool {
        AXIsProcessTrusted()
    }

    func start() -> Bool {
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let blocker = Unmanaged<CleanInputBlocker>.fromOpaque(refcon).takeUnretainedValue()
            return blocker.handle(type: type, event: event)
        }

        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CleanMode.eventMask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            return false
        }

        tap = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        guard isOperational else {
            stop()
            return false
        }
        return true
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            scheduleStop(emergency: false)
            return Unmanaged.passUnretained(event)
        }
        guard CleanMode.suppresses(type) else { return Unmanaged.passUnretained(event) }

        if CleanMode.isEmergencyRelease(
            type: type,
            keyCode: event.getIntegerValueField(.keyboardEventKeycode),
            flags: event.flags
        ) {
            scheduleStop(emergency: true)
        }
        return nil
    }

    private func scheduleStop(emergency: Bool) {
        guard let tap else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.tap === tap else { return }
            if emergency { self.onRelease?() } else { self.onDisabled?() }
        }
    }
}

enum BlueutilRunner {
    static func powerState(path: String) -> Bool? {
        guard let output = run(path: path, arguments: ["--power"]) else { return nil }
        return Blueutil.parsePower(output)
    }

    @discardableResult
    static func setPower(path: String, on: Bool) -> Bool {
        run(path: path, arguments: ["--power", on ? "1" : "0"]) != nil
    }

    private static func run(path: String, arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
