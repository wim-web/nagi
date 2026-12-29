import Foundation

/// Bluetooth の「元に戻す」判定だけを行う純粋ロジック。
///
/// - 設定が無効なら何もしない。
/// - 元からオフ（currentlyOn == false）ならオフにしないし、後でオンにもしない。
/// - 自分でオフにした場合だけ、復帰時・終了時・設定解除時にオンへ戻す。
public struct BluetoothRestoreLogic: Equatable {
    public private(set) var enabled: Bool
    /// Nagi がオフにしたため、後でオンへ戻す必要があるか。
    public private(set) var poweredOffByUs: Bool = false

    public init(enabled: Bool = false) {
        self.enabled = enabled
    }

    /// Mac がスリープに入る直前に呼ぶ。true なら blueutil でオフにする。
    public mutating func willSleep(currentlyOn: Bool) -> Bool {
        guard enabled, !poweredOffByUs, currentlyOn else { return false }
        poweredOffByUs = true
        return true
    }

    /// Mac がスリープから復帰したときに呼ぶ。true ならオンへ戻す。
    public mutating func didWake() -> Bool {
        guard poweredOffByUs else { return false }
        poweredOffByUs = false
        return true
    }

    /// アプリ終了時に呼ぶ。true ならオンへ戻す。
    public mutating func appWillTerminate() -> Bool {
        guard poweredOffByUs else { return false }
        poweredOffByUs = false
        return true
    }

    /// 設定を切り替える。無効化したときに自分でオフにしていたら true（オンへ戻す）。
    public mutating func setEnabled(_ newValue: Bool) -> Bool {
        if newValue {
            enabled = true
            return false
        }
        enabled = false
        guard poweredOffByUs else { return false }
        poweredOffByUs = false
        return true
    }
}

/// blueutil の探索と実行。
public enum Blueutil {
    public static func locate() -> String? {
        let candidates = [
            "/opt/homebrew/bin/blueutil",
            "/usr/local/bin/blueutil",
            NSHomeDirectory() + "/.local/bin/blueutil",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    public static let installHint = "blueutil が見つかりません。任意依存です。Homebrew がある場合は `brew install blueutil` で導入し、Nagi を再起動してください。"

    /// `blueutil --power` の出力（"0" / "1"）を解釈する。
    public static func parsePower(_ output: String) -> Bool? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "1" { return true }
        if trimmed == "0" { return false }
        return nil
    }
}
