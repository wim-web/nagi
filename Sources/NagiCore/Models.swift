import Foundation

/// 電源の状態。
public enum PowerState: String, Equatable, Codable {
    case ac
    case battery
    case unknown
}

/// 画面の扱い。
public enum DisplayMode: String, Codable, Equatable {
    /// 画面は消えてよい（システムスリープだけ防ぐ）。
    case allowSleep
    /// 画面も点けておく。
    case keepAwake
}

/// スリープ防止の作動理由の種類。
public enum ReasonKind: String, Codable, Equatable {
    case manualTimer
    case manualUntilStopped
    case autoProcess
    case autoPID
    case autoCommand
    case agentJob
}

/// 1つの作動理由。
public struct Reason: Identifiable, Equatable, Codable {
    public var id: String
    public var kind: ReasonKind
    public var label: String
    public var startedAt: Date
    /// nil は無期限（条件が続く限り、または手動停止まで）。
    public var expiresAt: Date?

    public init(id: String, kind: ReasonKind, label: String, startedAt: Date, expiresAt: Date? = nil) {
        self.id = id
        self.kind = kind
        self.label = label
        self.startedAt = startedAt
        self.expiresAt = expiresAt
    }

    public func remaining(at now: Date) -> TimeInterval? {
        guard let expiresAt else { return nil }
        return max(0, expiresAt.timeIntervalSince(now))
    }

    public var isAuto: Bool {
        switch kind {
        case .autoProcess, .autoPID, .autoCommand, .agentJob: return true
        case .manualTimer, .manualUntilStopped: return false
        }
    }
}

/// 実際に保持する電源アサーションの種類。
public enum AssertionKind: Equatable {
    case none
    /// システムスリープのみ防止（画面は消えてよい）。
    case systemOnly
    /// システムスリープも画面スリープも防止。
    case systemAndDisplay
}

/// 自動モードのルール。
public enum AutoRuleKind: Codable, Equatable {
    /// 実行ファイル名（大文字小文字無視）に一致。
    case processName(String)
    /// 指定 PID が存在する。
    case pid(Int32)
    /// コマンドラインに文字列を含む。
    case commandContains(String)
}

public struct AutoRule: Identifiable, Codable, Equatable {
    public var id: String
    public var kind: AutoRuleKind
    public var label: String
    public var enabled: Bool
    /// 常駐 GUI アプリ（.app/Contents/MacOS 配下）も対象にするか。既定は false。
    public var includeGUI: Bool

    public init(id: String = UUID().uuidString, kind: AutoRuleKind, label: String = "", enabled: Bool = true, includeGUI: Bool = false) {
        self.id = id
        self.kind = kind
        self.label = label
        self.enabled = enabled
        self.includeGUI = includeGUI
    }

    public var displayLabel: String {
        if !label.isEmpty { return label }
        switch kind {
        case .processName(let s): return "プロセス: \(s)"
        case .pid(let p): return "PID: \(p)"
        case .commandContains(let s): return "コマンド: \(s)"
        }
    }

    public var matchText: String {
        switch kind {
        case .processName(let s), .commandContains(let s): return s
        case .pid(let p): return String(p)
        }
    }
}

/// エンジンの設定。
public struct SleepSettings: Equatable {
    public var displayMode: DisplayMode = .allowSleep
    public var autoModeEnabled: Bool = false
    public var autoOnlyOnAC: Bool = true
    public var autoRules: [AutoRule] = []

    public init() {}
}

/// 画面表示用のスナップショット。
public struct EngineSnapshot: Equatable {
    public var isPreventingSleep: Bool
    public var reasons: [Reason]
    public var assertion: AssertionKind
    public var nearestExpiry: Date?
    public var autoSuppressedByPower: Bool
    public var displayMode: DisplayMode

    public init(isPreventingSleep: Bool, reasons: [Reason], assertion: AssertionKind, nearestExpiry: Date?, autoSuppressedByPower: Bool, displayMode: DisplayMode) {
        self.isPreventingSleep = isPreventingSleep
        self.reasons = reasons
        self.assertion = assertion
        self.nearestExpiry = nearestExpiry
        self.autoSuppressedByPower = autoSuppressedByPower
        self.displayMode = displayMode
    }

    public func remaining(at now: Date) -> TimeInterval? {
        guard let nearestExpiry else { return nil }
        return max(0, nearestExpiry.timeIntervalSince(now))
    }
}
