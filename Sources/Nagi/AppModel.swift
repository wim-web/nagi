import AppKit
import Combine
import CoreBluetooth
import Foundation
import NagiCore

@MainActor
final class AppModel: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published private(set) var session = SleepSession.off
    @Published private(set) var displayMode: DisplayMode
    @Published private(set) var assertionError: String?
    @Published var customMinutesText: String {
        didSet { if timerError != nil { timerError = nil } }
    }
    @Published private(set) var timerError: String?

    @Published private(set) var cleanMode = CleanMode.inactive
    @Published private(set) var permissionGranted = false
    @Published private(set) var cleanError: String?

    @Published private(set) var bluetoothEnabled: Bool
    @Published private(set) var bluetoothError: String?
    @Published private var bluetoothAuthorization: CBManagerAuthorization?

    var bluetoothAvailable: Bool { bluetoothPower != nil }

    var bluetoothPermissionNotice: String? {
        guard bluetoothAvailable, let bluetoothAuthorization else { return nil }
        switch bluetoothAuthorization {
        case .allowedAlways:
            return nil
        case .notDetermined:
            return bluetoothEnabled ? "Bluetooth の許可が必要です。スイッチを一度オフにしてからオンにしてください。" : nil
        case .denied, .restricted:
            return "「システム設定」＞「プライバシーとセキュリティ」＞「Bluetooth」で Nagi の許可を確認してください。"
        @unknown default:
            return "Bluetooth の使用が許可されていません。"
        }
    }

    private let blocker = CleanInputBlocker()
    private let assertion = SleepAssertionController()
    private let bluetoothPower = BluetoothPowerController()
    private var bluetoothPermissionRequest: CBCentralManager?
    private var bluetooth = BluetoothRestoreLogic()
    private var timer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let displayMode = "nagi.displayMode"
        static let bluetooth = "nagi.bluetoothEnabled"
        static let customMinutes = "nagi.customMinutes"
    }

    override init() {
        let defaults = UserDefaults.standard
        displayMode = defaults.string(forKey: Keys.displayMode).flatMap(DisplayMode.init(rawValue:)) ?? .allowSleep
        customMinutesText = defaults.string(forKey: Keys.customMinutes) ?? "45"
        bluetoothEnabled = defaults.bool(forKey: Keys.bluetooth)
        super.init()
        if bluetoothEnabled { refreshBluetoothAuthorization() }
    }

    func start() {
        blocker.onRelease = { [weak self] in self?.setCleaning(false) }
        blocker.onDisabled = { [weak self] in self?.handleTapFailure() }
        tick()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.setCleaning(false)
                    self?.prepareBluetoothForSleep()
                }
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.restoreBluetooth()
                    self?.tick()
                }
            },
        ]
    }

    func shutdown() {
        setCleaning(false)
        timer?.invalidate()
        timer = nil
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        workspaceObservers.removeAll()
        assertion.release()
        restoreBluetooth()
    }

    func tick() {
        let current = session.asOf(Date())
        if current != session { session = current }
        updateAssertion()

        let permitted = CleanInputBlocker.isPermitted()
        if permissionGranted != permitted { permissionGranted = permitted }
        if cleanMode == .active && (!permitted || !blocker.isOperational) {
            handleTapFailure()
        }

        if bluetoothAuthorization != nil && NSApp.isActive { refreshBluetoothAuthorization() }
    }

    func startTimer(minutes: Double) {
        timerError = nil
        setSession(.until(Date().addingTimeInterval(minutes * 60)))
    }

    func startCustomTimer() -> Bool {
        guard let minutes = SleepSession.customMinutes(from: customMinutesText) else {
            timerError = "1〜1440分の数値を入力してください。"
            return false
        }
        defaults.set(customMinutesText.trimmingCharacters(in: .whitespaces), forKey: Keys.customMinutes)
        startTimer(minutes: minutes)
        return true
    }

    func setSession(_ session: SleepSession) {
        self.session = session
        updateAssertion()
    }

    func setDisplayMode(_ mode: DisplayMode) {
        displayMode = mode
        defaults.set(mode.rawValue, forKey: Keys.displayMode)
        updateAssertion()
    }

    private func updateAssertion() {
        assertion.apply(session.assertion(for: displayMode))
        if assertionError != assertion.lastError { assertionError = assertion.lastError }
    }

    func setCleaning(_ enabled: Bool) {
        if enabled { permissionGranted = CleanInputBlocker.isPermitted() }
        var next = cleanMode
        let failure = next.setEnabled(enabled, permitted: permissionGranted, start: blocker.start, stop: blocker.stop)
        if next != cleanMode { cleanMode = next }
        cleanError = failure == .tapUnavailable ? "掃除モードを開始できませんでした。" : nil
    }

    private func handleTapFailure() {
        permissionGranted = CleanInputBlocker.isPermitted()
        setCleaning(false)
        if permissionGranted { cleanError = "キーの一時停止が解除されました。" }
    }

    func setBluetoothEnabled(_ enabled: Bool) {
        if enabled {
            guard bluetoothAvailable else { return }
            refreshBluetoothAuthorization()
            if bluetoothAuthorization == .notDetermined, bluetoothPermissionRequest == nil {
                bluetoothPermissionRequest = CBCentralManager(
                    delegate: self, queue: nil, options: [CBCentralManagerOptionShowPowerAlertKey: false]
                )
            }
            guard bluetoothAuthorization == .allowedAlways else { return }
            bluetoothError = nil
        }
        bluetoothPermissionRequest = nil
        bluetoothEnabled = enabled
        defaults.set(enabled, forKey: Keys.bluetooth)
        if !enabled {
            bluetoothAuthorization = nil
            restoreBluetooth()
        }
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            guard central === bluetoothPermissionRequest else { return }
            refreshBluetoothAuthorization()
            guard bluetoothAuthorization != .notDetermined else { return }
            bluetoothPermissionRequest = nil
            if bluetoothAuthorization == .allowedAlways { setBluetoothEnabled(true) }
        }
    }

    private func refreshBluetoothAuthorization() {
        let authorization = CBManager.authorization
        if bluetoothAuthorization != authorization { bluetoothAuthorization = authorization }
    }

    private func prepareBluetoothForSleep() {
        guard bluetoothEnabled, let bluetoothPower, CBManager.authorization == .allowedAlways else { return }
        bluetoothError = nil
        bluetooth.prepareForSleep(
            currentPower: bluetoothPower.powerState,
            turnOff: { bluetoothPower.setPower(false) }
        )
    }

    private func restoreBluetooth() {
        guard let bluetoothPower else { return }
        bluetooth.restore {
            guard CBManager.authorization == .allowedAlways else {
                bluetoothError = "Bluetooth の許可がないためオンに戻せませんでした。"
                return
            }
            bluetoothPower.setPower(true)
        }
    }
}
