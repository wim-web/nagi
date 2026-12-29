import Foundation

public enum DisplayMode: String, Equatable {
    case allowSleep
    case keepAwake
}

public enum AssertionKind: Equatable {
    case none
    case systemOnly
    case systemAndDisplay
}

public enum SleepSession: Equatable {
    case off
    case until(Date)
    case indefinite

    public var isActive: Bool { self != .off }

    public func assertion(for displayMode: DisplayMode) -> AssertionKind {
        guard isActive else { return .none }
        return displayMode == .keepAwake ? .systemAndDisplay : .systemOnly
    }

    public func asOf(_ now: Date) -> SleepSession {
        if case .until(let end) = self, end <= now { return .off }
        return self
    }

    public func remainingLabel(at now: Date) -> String {
        switch self {
        case .off:
            return ""
        case .indefinite:
            return "無期限"
        case .until(let end):
            let seconds = Int(max(0, end.timeIntervalSince(now)).rounded(.up))
            let hours = seconds / 3600
            let minutes = (seconds % 3600) / 60
            if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, seconds % 60) }
            return String(format: "%d:%02d", minutes, seconds % 60)
        }
    }

    public static func customMinutes(from text: String) -> Double? {
        guard let minutes = Double(text.trimmingCharacters(in: .whitespaces)),
              (1...1440).contains(minutes) else { return nil }
        return minutes
    }
}
