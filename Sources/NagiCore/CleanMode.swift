import Foundation

public enum CleanStartResult: Equatable {
    case started
    case alreadyActive
    case needsPermission
}

/// 掃除モードの純粋な状態機械。入力の遮断そのものはアプリ側の CGEventTap が行う。
public struct CleanMode {
    public var duration: TimeInterval
    public private(set) var endsAt: Date?

    public init(duration: TimeInterval = 300) {
        self.duration = max(1, duration)
    }

    public var isActive: Bool { endsAt != nil }

    public mutating func start(now: Date, permitted: Bool) -> CleanStartResult {
        if isActive { return .alreadyActive }
        guard permitted else { return .needsPermission }
        endsAt = now.addingTimeInterval(duration)
        return .started
    }

    /// 緊急解除・手動停止。
    public mutating func stop() {
        endsAt = nil
    }

    /// 時間切れなら終了して true を返す。
    @discardableResult
    public mutating func tick(now: Date) -> Bool {
        guard let endsAt else { return false }
        if now >= endsAt {
            self.endsAt = nil
            return true
        }
        return false
    }

    public func remaining(at now: Date) -> TimeInterval {
        guard let endsAt else { return 0 }
        return max(0, endsAt.timeIntervalSince(now))
    }
}
