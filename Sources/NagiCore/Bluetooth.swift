import Foundation

public struct BluetoothRestoreLogic {
    private var needsRestore = false

    public init() {}

    public mutating func prepareForSleep(currentPower: () -> Bool?, turnOff: () -> Bool) -> Bool {
        if needsRestore { return true }
        guard let isOn = currentPower() else { return false }
        guard isOn else { return true }
        needsRestore = turnOff()
        return needsRestore
    }

    public mutating func restore(turnOn: () -> Bool) -> Bool {
        guard needsRestore else { return true }
        needsRestore = !turnOn()
        return !needsRestore
    }
}

public enum Blueutil {
    public static func locate() -> String? {
        let candidates = [
            "/opt/homebrew/bin/blueutil",
            "/usr/local/bin/blueutil",
            NSHomeDirectory() + "/.local/bin/blueutil",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// `blueutil --power` の出力（"0" / "1"）を解釈する。
    public static func parsePower(_ output: String) -> Bool? {
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "1" { return true }
        if trimmed == "0" { return false }
        return nil
    }
}
