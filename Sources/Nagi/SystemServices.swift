import Foundation
import IOKit
import IOKit.pwr_mgt
import IOKit.ps
import CoreAudio
import ApplicationServices
import CoreGraphics
import NagiCore

// MARK: - 電源

enum PowerMonitor {
    static func current() -> PowerState {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return .unknown }
        guard let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? else { return .unknown }
        if type == kIOPSACPowerValue { return .ac }
        if type == kIOPSBatteryPowerValue { return .battery }
        return .unknown
    }
}

// MARK: - スリープ防止アサーション（自分が作ったものだけを保持・解放する）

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
            lastError = "スリープ防止の取得に失敗しました (\(result))"
        }
    }

    func release() {
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
        current = .none
    }
}

// MARK: - 掃除モードの入力遮断（CGEventTap）

final class CleanInputBlocker {
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private(set) var isRunning = false
    var onEmergency: (() -> Void)?

    /// アクセシビリティ権限の有無（ダイアログは出さない）。
    static func isPermitted() -> Bool {
        AXIsProcessTrusted()
    }

    /// キー・クリック・ドラッグ・スクロールを飲み込む。マウス移動は通すのでカーソルは動かせる。
    /// 緊急解除は Control+Option+Command+Escape。
    func start() -> Bool {
        guard !isRunning else { return true }
        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.rightMouseUp.rawValue) |
            (1 << CGEventType.otherMouseDown.rawValue) |
            (1 << CGEventType.otherMouseUp.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue) |
            (1 << CGEventType.scrollWheel.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let blocker = Unmanaged<CleanInputBlocker>.fromOpaque(refcon).takeUnretainedValue()
            return blocker.handle(type: type, event: event)
        }

        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }
        tap = port
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            stop()
            return false
        }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        isRunning = true
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            DispatchQueue.main.async { [weak self] in self?.onEmergency?() }
            return Unmanaged.passUnretained(event)
        }
        if type == .keyDown {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            let flags = event.flags
            let emergencyFlags: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
            // Escape = 53。3 つの修飾キーがすべて押されていれば緊急解除してイベントは通さない。
            if keyCode == 53 && flags.isSuperset(of: emergencyFlags) {
                DispatchQueue.main.async { [weak self] in self?.onEmergency?() }
                return nil
            }
        }
        // 入力内容は見ない・保存しない。単に破棄する。
        return nil
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        runLoopSource = nil
        tap = nil
        isRunning = false
    }
}

// MARK: - blueutil（任意依存）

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

// MARK: - 音声出力・マイク（CoreAudio）

struct AudioDeviceInfo: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
}

enum AudioControl {
    private static let system = AudioObjectID(kAudioObjectSystemObject)

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func name(of id: AudioDeviceID) -> String? {
        var addr = address(kAudioObjectPropertyName)
        var size = UInt32(MemoryLayout<CFString?>.size)
        var value: CFString? = nil
        let status = withUnsafeMutablePointer(to: &value) { ptr in
            AudioObjectGetPropertyData(id, &addr, 0, nil, &size, ptr)
        }
        guard status == noErr, let value else { return nil }
        return value as String
    }

    private static func hasStreams(_ id: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = address(kAudioDevicePropertyStreams, scope: scope)
        var size: UInt32 = 0
        let status = AudioObjectGetPropertyDataSize(id, &addr, 0, nil, &size)
        return status == noErr && size > 0
    }

    static func outputDevices() -> [AudioDeviceInfo] {
        allDeviceIDs().compactMap { id in
            guard hasStreams(id, scope: kAudioObjectPropertyScopeOutput), let name = name(of: id) else { return nil }
            return AudioDeviceInfo(id: id, name: name)
        }
    }

    static func defaultOutputDevice() -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var id: AudioDeviceID = 0
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    @discardableResult
    static func setDefaultOutputDevice(_ id: AudioDeviceID) -> Bool {
        var addr = address(kAudioHardwarePropertyDefaultOutputDevice)
        var value = id
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        return AudioObjectSetPropertyData(system, &addr, 0, nil, size, &value) == noErr
    }

    static func defaultInputDevice() -> AudioDeviceID? {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var id: AudioDeviceID = 0
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    static func isInputMuted() -> Bool? {
        guard let id = defaultInputDevice() else { return nil }
        var addr = address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var value: UInt32 = 0
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value != 0
    }

    @discardableResult
    static func setInputMuted(_ muted: Bool) -> Bool {
        guard let id = defaultInputDevice() else { return false }
        var addr = address(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeInput)
        var value: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectSetPropertyData(id, &addr, 0, nil, size, &value) == noErr
    }

    private static func allDeviceIDs() -> [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }
}

// MARK: - 画面オフ・外付けディスク

enum DisplayControl {
    /// 画面だけをオフにする（スリープ防止とは独立。ユーザー操作時のみ呼ぶ）。
    static func turnDisplayOff() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["displaysleepnow"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return }
        process.waitUntilExit()
    }
}

struct ExternalVolume: Identifiable, Equatable {
    let id: String
    let name: String
    let url: URL
}

enum DiskControl {
    static func externalVolumes() -> [ExternalVolume] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsInternalKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []
        var result: [ExternalVolume] = []
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            let internalDisk = values.volumeIsInternal ?? true
            let removable = values.volumeIsRemovable ?? false
            let ejectable = values.volumeIsEjectable ?? false
            guard !internalDisk && (removable || ejectable) else { continue }
            let name = values.volumeName ?? url.lastPathComponent
            result.append(ExternalVolume(id: url.path, name: name, url: url))
        }
        return result.sorted { $0.name < $1.name }
    }

    /// 取り出しはユーザーがボタンを押したときだけ実行する。失敗時は理由を返す。
    static func eject(_ volume: ExternalVolume) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        process.arguments = ["eject", volume.url.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
        } catch {
            return "diskutil を実行できません: \(error.localizedDescription)"
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus == 0 { return nil }
        let message = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (message?.isEmpty == false ? message : "取り出しに失敗しました") ?? "取り出しに失敗しました"
    }
}
