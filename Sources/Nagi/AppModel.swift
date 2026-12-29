import Foundation
import AppKit
import Combine
import CoreAudio
import NagiCore

@MainActor
final class AppModel: ObservableObject {
    // 表示状態
    @Published private(set) var snapshot = EngineSnapshot(
        isPreventingSleep: false, reasons: [], assertion: .none, nearestExpiry: nil,
        autoSuppressedByPower: false, displayMode: .allowSleep
    )
    @Published private(set) var cleanActive = false
    @Published private(set) var cleanRemaining: TimeInterval = 0
    @Published private(set) var cleanMessage: String?
    @Published private(set) var permissionGranted = false
    @Published private(set) var assertionError: String?

    // 設定（保存される）
    @Published var displayMode: DisplayMode
    @Published var autoModeEnabled: Bool
    @Published var autoOnlyOnAC: Bool
    @Published var autoRules: [AutoRule]
    @Published var bluetoothEnabled: Bool
    @Published var cleanDuration: TimeInterval
    @Published var customMinutesText: String = "45"

    // 追加機能
    @Published var audioOutputs: [AudioDeviceInfo] = []
    @Published var currentOutput: AudioDeviceID?
    @Published var micMuted: Bool?
    @Published var volumes: [ExternalVolume] = []
    @Published var actionMessage: String?

    // Bluetooth
    @Published private(set) var bluetoothAvailable = false
    @Published private(set) var bluetoothStatus = ""
    let blueutilPath: String?
    private var btLogic: BluetoothRestoreLogic

    // 内部
    private var engine: SleepEngine
    private var cleanMode: CleanMode
    private let blocker = CleanInputBlocker()
    private let assertion = SleepAssertionController()
    private let jobDirectory: URL
    private let processProvider: ProcessProviding = PSProcessProvider()
    private var processCache: [ProcessInfoLite] = []
    private var lastProcessScan = Date.distantPast
    private var timer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let displayMode = "nagi.displayMode"
        static let autoMode = "nagi.autoModeEnabled"
        static let autoOnlyAC = "nagi.autoOnlyOnAC"
        static let rules = "nagi.autoRules"
        static let bluetooth = "nagi.bluetoothEnabled"
        static let cleanDuration = "nagi.cleanDuration"
        static let customMinutes = "nagi.customMinutes"
    }

    init() {
        let d = UserDefaults.standard
        let mode = DisplayMode(rawValue: d.string(forKey: Keys.displayMode) ?? "") ?? .allowSleep
        let autoOn = d.object(forKey: Keys.autoMode) == nil ? false : d.bool(forKey: Keys.autoMode)
        let onlyAC = d.object(forKey: Keys.autoOnlyAC) == nil ? true : d.bool(forKey: Keys.autoOnlyAC)
        var rules: [AutoRule] = []
        if let data = d.data(forKey: Keys.rules), let decoded = try? JSONDecoder().decode([AutoRule].self, from: data) {
            rules = decoded
        }
        let btOn = d.object(forKey: Keys.bluetooth) == nil ? false : d.bool(forKey: Keys.bluetooth)
        let requested = d.double(forKey: Keys.cleanDuration)
        let clean: TimeInterval = [30, 60, 180, 300].contains(requested) ? requested : 30

        self.displayMode = mode
        self.autoModeEnabled = autoOn
        self.autoOnlyOnAC = onlyAC
        self.autoRules = rules
        self.bluetoothEnabled = btOn
        self.cleanDuration = clean
        self.customMinutesText = d.string(forKey: Keys.customMinutes) ?? "45"

        var settings = SleepSettings()
        settings.displayMode = mode
        settings.autoModeEnabled = autoOn
        settings.autoOnlyOnAC = onlyAC
        settings.autoRules = rules
        self.engine = SleepEngine(settings: settings)
        self.cleanMode = CleanMode(duration: clean)
        self.btLogic = BluetoothRestoreLogic(enabled: btOn)
        self.blueutilPath = Blueutil.locate()
        self.bluetoothAvailable = blueutilPath != nil
        self.jobDirectory = AgentJobStore.defaultDirectory()
        self.permissionGranted = CleanInputBlocker.isPermitted()

        if bluetoothAvailable {
            bluetoothStatus = btOn ? "有効（スリープ前に切り、復帰時に戻します）" : "無効"
        } else {
            bluetoothStatus = btOn ? Blueutil.installHint : "blueutil が見つかりません。"
        }
    }

    // MARK: - ライフサイクル

    func start() {
        blocker.onEmergency = { [weak self] in
            self?.stopClean(emergency: true)
        }
        refreshAudio()
        refreshVolumes()
        tick()
        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        let center = NSWorkspace.shared.notificationCenter
        workspaceObservers = [
            center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.stopClean()
                    self?.handleBluetoothTransition(waking: false)
                }
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.handleBluetoothTransition(waking: true)
                    self?.tick()
                }
            },
        ]
    }

    func shutdown() {
        for observer in workspaceObservers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        workspaceObservers.removeAll()
        timer?.invalidate()
        timer = nil
        blocker.stop()
        assertion.release()
        if btLogic.appWillTerminate(), let path = blueutilPath {
            BlueutilRunner.setPower(path: path, on: true)
            bluetoothStatus = "終了時に Bluetooth を元のオンへ戻しました"
        }
    }

    // MARK: - 定期評価

    func tick() {
        let now = Date()
        let power = PowerMonitor.current()

        var processes: [ProcessInfoLite] = []
        let canRun = engine.settings.autoModeEnabled && (!engine.settings.autoOnlyOnAC || power == .ac)
        if canRun && engine.settings.autoRules.contains(where: { $0.enabled }) {
            if now.timeIntervalSince(lastProcessScan) >= 2.0 {
                processCache = processProvider.list()
                lastProcessScan = now
            }
            processes = processCache
        } else if !processCache.isEmpty {
            processCache.removeAll()
            lastProcessScan = .distantPast
        }
        let leases = canRun ? AgentJobStore.loadActive(from: jobDirectory, now: now) : []

        let newSnapshot = engine.tick(now: now, power: power, processes: processes, leases: leases)

        assertion.apply(newSnapshot.assertion)
        if let error = assertion.lastError { assertionError = error } else { assertionError = nil }
        snapshot = newSnapshot

        // 掃除モード
        permissionGranted = CleanInputBlocker.isPermitted()
        if cleanMode.isActive {
            let expired = cleanMode.tick(now: now)
            cleanActive = cleanMode.isActive
            cleanRemaining = cleanMode.remaining(at: now)
            if expired {
                blocker.stop()
                cleanActive = false
                cleanRemaining = 0
                cleanMessage = "時間切れのため掃除モードを終了しました。"
            }
        } else {
            cleanActive = false
            cleanRemaining = 0
        }
    }

    // MARK: - 手動スリープ防止

    func startTimer(minutes: Double) {
        guard minutes > 0, minutes.isFinite else { return }
        engine.startManual(duration: minutes * 60, now: Date())
        actionMessage = nil
        tick()
    }

    func startCustomTimer() {
        let trimmed = customMinutesText.trimmingCharacters(in: .whitespaces)
        guard let minutes = Double(trimmed), minutes >= 1, minutes <= 24 * 60 else {
            actionMessage = "任意時間は 1〜1440 分の数値で入力してください。"
            return
        }
        defaults.set(trimmed, forKey: Keys.customMinutes)
        actionMessage = nil
        startTimer(minutes: minutes)
    }

    func startUntilStopped() {
        engine.startManual(duration: nil, now: Date())
        actionMessage = nil
        tick()
    }

    func stopManual() {
        engine.stopManual()
        tick()
    }

    /// すべて停止: 手動・自動モード・掃除モードを止め、自分のアサーションをすべて解放する。
    func stopAll() {
        engine.stopAll()
        engine.setAutoMode(false)
        autoModeEnabled = false
        persistAutoMode()
        if cleanMode.isActive || blocker.isRunning {
            blocker.stop()
            cleanMode.stop()
            cleanActive = false
            cleanRemaining = 0
            cleanMessage = nil
        }
        actionMessage = "すべて停止しました。"
        tick()
    }

    // MARK: - 設定

    func setDisplayMode(_ mode: DisplayMode) {
        displayMode = mode
        engine.setDisplayMode(mode)
        defaults.set(mode.rawValue, forKey: Keys.displayMode)
        tick()
    }

    func setAutoMode(_ enabled: Bool) {
        autoModeEnabled = enabled
        engine.setAutoMode(enabled)
        persistAutoMode()
        lastProcessScan = .distantPast
        tick()
    }

    func setAutoOnlyOnAC(_ onlyAC: Bool) {
        autoOnlyOnAC = onlyAC
        engine.setAutoOnlyOnAC(onlyAC)
        defaults.set(onlyAC, forKey: Keys.autoOnlyAC)
        tick()
    }

    func addRule(kind: AutoRuleKind, label: String, includeGUI: Bool) {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = AutoRule(kind: kind, label: trimmed, enabled: true, includeGUI: includeGUI)
        autoRules.append(rule)
        engine.setRules(autoRules)
        persistRules()
        lastProcessScan = .distantPast
        tick()
    }

    func removeRule(_ id: String) {
        autoRules.removeAll { $0.id == id }
        engine.setRules(autoRules)
        persistRules()
        tick()
    }

    func toggleRule(_ id: String) {
        guard let index = autoRules.firstIndex(where: { $0.id == id }) else { return }
        autoRules[index].enabled.toggle()
        engine.setRules(autoRules)
        persistRules()
        tick()
    }

    func setCleanDuration(_ seconds: TimeInterval) {
        cleanDuration = seconds
        cleanMode.duration = seconds
        defaults.set(seconds, forKey: Keys.cleanDuration)
    }

    func setBluetoothEnabled(_ enabled: Bool) {
        bluetoothEnabled = enabled
        defaults.set(enabled, forKey: Keys.bluetooth)
        let shouldRestore = btLogic.setEnabled(enabled)
        if shouldRestore, let path = blueutilPath {
            BlueutilRunner.setPower(path: path, on: true)
            bluetoothStatus = "設定を無効にしたため Bluetooth を元のオンへ戻しました"
        } else if !enabled {
            bluetoothStatus = "無効"
        } else if bluetoothAvailable {
            bluetoothStatus = "有効（スリープ前に切り、復帰時に戻します）"
        } else {
            bluetoothStatus = Blueutil.installHint
        }
    }

    private func handleBluetoothTransition(waking: Bool) {
        guard bluetoothEnabled else { return }
        guard let path = blueutilPath else {
            bluetoothStatus = Blueutil.installHint
            return
        }
        if waking {
            if btLogic.didWake() {
                if BlueutilRunner.setPower(path: path, on: true) {
                    bluetoothStatus = "スリープ復帰時に Bluetooth をオンへ戻しました"
                } else {
                    // 復帰できなかった場合は「自分でオフにした」状態を残し、次の解除時に再試行する。
                    _ = btLogic.willSleep(currentlyOn: true)
                    bluetoothStatus = "Bluetooth の復帰に失敗しました（blueutil --power 1）"
                }
            }
        } else {
            let isOn = BlueutilRunner.powerState(path: path)
            if let isOn {
                if btLogic.willSleep(currentlyOn: isOn) {
                    if BlueutilRunner.setPower(path: path, on: false) {
                        bluetoothStatus = "スリープ前に Bluetooth をオフにしました（復帰時に元へ戻します）"
                    } else {
                        // オフにできなかった場合は「自分でオフにした」状態を取り消す。
                        _ = btLogic.didWake()
                        bluetoothStatus = "Bluetooth のオフに失敗しました（blueutil --power 0）"
                    }
                }
            } else {
                bluetoothStatus = "Bluetooth の状態を取得できませんでした"
            }
        }
    }

    private func persistAutoMode() {
        defaults.set(autoModeEnabled, forKey: Keys.autoMode)
    }

    private func persistRules() {
        if let data = try? JSONEncoder().encode(autoRules) {
            defaults.set(data, forKey: Keys.rules)
        }
    }

    // MARK: - 掃除モード

    func startClean() {
        permissionGranted = CleanInputBlocker.isPermitted()
        guard permissionGranted else {
            _ = cleanMode.start(now: Date(), permitted: false)
            cleanMessage = "アクセシビリティ権限がありません。システム設定 › プライバシーとセキュリティ › アクセシビリティで Nagi を許可してから再度お試しください。権限を自動では変更しません。"
            return
        }
        if cleanMode.isActive {
            cleanMessage = "すでに掃除モードが作動中です。"
            return
        }
        guard blocker.start() else {
            cleanMessage = "入力遮断を開始できませんでした（イベントタップを作成できません）。アクセシビリティ権限を確認してください。"
            return
        }
        let result = cleanMode.start(now: Date(), permitted: true)
        switch result {
        case .started:
            cleanActive = true
            cleanRemaining = cleanMode.remaining(at: Date())
            cleanMessage = "掃除モード中: キー・クリック・スクロールを無効化しています。緊急解除は Control+Option+Command+Escape。"
        case .alreadyActive:
            blocker.stop()
        case .needsPermission:
            blocker.stop()
        }
    }

    func stopClean(emergency: Bool = false) {
        blocker.stop()
        let wasActive = cleanMode.isActive
        cleanMode.stop()
        cleanActive = false
        cleanRemaining = 0
        if emergency {
            cleanMessage = "緊急解除しました。入力は通常に戻っています。"
        } else if wasActive {
            cleanMessage = "掃除モードを終了しました。入力は通常に戻っています。"
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 追加機能

    func refreshAudio() {
        audioOutputs = AudioControl.outputDevices()
        currentOutput = AudioControl.defaultOutputDevice()
        micMuted = AudioControl.isInputMuted()
    }

    func selectOutput(_ id: AudioDeviceID) {
        if AudioControl.setDefaultOutputDevice(id) {
            currentOutput = AudioControl.defaultOutputDevice()
            actionMessage = nil
        } else {
            actionMessage = "音声出力の切り替えに失敗しました。"
        }
        refreshAudio()
    }

    func setMicMuted(_ muted: Bool) {
        if AudioControl.setInputMuted(muted) {
            actionMessage = nil
        } else {
            actionMessage = "マイクのミュートを切り替えられませんでした（この入力機器は未対応の可能性があります）。"
        }
        refreshAudio()
    }

    func turnDisplayOff() {
        DisplayControl.turnDisplayOff()
    }

    func refreshVolumes() {
        volumes = DiskControl.externalVolumes()
    }

    func eject(_ volume: ExternalVolume) {
        if let error = DiskControl.eject(volume) {
            actionMessage = "取り出しに失敗しました: \(error)"
        } else {
            actionMessage = "「\(volume.name)」を取り出しました。"
        }
        refreshVolumes()
    }
}
