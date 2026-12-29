import CoreGraphics
import Foundation

/// アプリに同梱したオフライン自己診断。システム設定や入力を一切操作せず純粋ロジックだけを検証する。
public enum SelfTest {
    public struct Result {
        public let passed: Int
        public let failed: Int
        public let lines: [String]
    }

    public static func runAll() -> Result {
        var passed = 0
        var failed = 0
        var lines: [String] = []

        func check(_ name: String, _ condition: Bool) {
            if condition {
                passed += 1
                lines.append("PASS  \(name)")
            } else {
                failed += 1
                lines.append("FAIL  \(name)")
            }
        }

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let deadline = now.addingTimeInterval(900)
        let timer = SleepSession.until(deadline)
        check("15分タイマーを開始", timer.isActive && timer.assertion(for: .allowSleep) == .systemOnly)
        check("残り時間を表示", timer.remainingLabel(at: now.addingTimeInterval(10)) == "14:50")
        check("タイマー時間切れで解除", timer.asOf(deadline) == .off)
        check("画面の点灯を維持", timer.assertion(for: .keepAwake) == .systemAndDisplay)
        check("無期限で開始", SleepSession.indefinite.asOf(deadline).isActive)
        check("手動停止後はスリープを許可", SleepSession.off.assertion(for: .keepAwake) == .none)
        check("カスタム時間の範囲", SleepSession.customMinutes(from: "1440") == 1440 && SleepSession.customMinutes(from: "1441") == nil)

        var clean = CleanMode.inactive
        let denied = clean.setEnabled(true, permitted: false, start: { true }, stop: {})
        check("権限がなければ掃除モードを開始しない", denied == .permissionRequired && clean == .inactive)
        _ = clean.setEnabled(true, permitted: true, start: { true }, stop: {})
        check("掃除モードをオン", clean == .active)
        _ = clean.setEnabled(false, permitted: false, start: { false }, stop: {})
        check("掃除モードをオフ", clean == .inactive)
        check("掃除モードでキーだけを遮断", CleanMode.suppresses(.keyDown) && !CleanMode.suppresses(.leftMouseDown))
        check("緊急解除キー", CleanMode.isEmergencyRelease(type: .keyDown, keyCode: 53, flags: [.maskControl, .maskAlternate, .maskCommand]))

        var bluetooth = BluetoothRestoreLogic()
        var power = true
        let prepared = bluetooth.prepareForSleep(currentPower: { power }, turnOff: {
            power = false
            return true
        })
        check("スリープ前に Bluetooth をオフ", prepared && !power)
        let restored = bluetooth.restore {
            power = true
            return true
        }
        check("Bluetooth を元に戻す", restored && power)
        check("blueutil の出力を判定", Blueutil.parsePower("0") == false && Blueutil.parsePower("1") == true)

        return Result(passed: passed, failed: failed, lines: lines)
    }
}
