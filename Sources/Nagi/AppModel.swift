import AppKit
import Combine
import Foundation
import NagiCore

@MainActor
final class AppModel: ObservableObject {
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
    let blueutilPath: String?

    private let blocker = CleanInputBlocker()
    private let assertion = SleepAssertionController()
    private var bluetooth = BluetoothRestoreLogic()
    private var timer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let displayMode = "nagi.displayMode"
        static let bluetooth = "nagi.bluetoothEnabled"
        static let customMinutes = "nagi.customMinutes"
    }

    init() {
        let defaults = UserDefaults.standard
        displayMode = defaults.string(forKey: Keys.displayMode).flatMap(DisplayMode.init(rawValue:)) ?? .allowSleep
        customMinutesText = defaults.string(forKey: Keys.customMinutes) ?? "45"
        bluetoothEnabled = defaults.bool(forKey: Keys.bluetooth)
        blueutilPath = Blueutil.locate()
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
        bluetoothEnabled = enabled
        defaults.set(enabled, forKey: Keys.bluetooth)
        if !enabled { restoreBluetooth() }
    }

    private func prepareBluetoothForSleep() {
        guard bluetoothEnabled, let path = blueutilPath else { return }
        let prepared = bluetooth.prepareForSleep(
            currentPower: { BlueutilRunner.powerState(path: path) },
            turnOff: { BlueutilRunner.setPower(path: path, on: false) }
        )
        bluetoothError = prepared ? nil : "Bluetooth をオフにできませんでした。"
    }

    private func restoreBluetooth() {
        guard let path = blueutilPath else { return }
        let restored = bluetooth.restore { BlueutilRunner.setPower(path: path, on: true) }
        bluetoothError = restored ? nil : "Bluetooth をオンに戻せませんでした。"
    }
}
