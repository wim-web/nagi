import CoreGraphics

public enum CleanMode: Equatable {
    case inactive
    case active

    public enum StartFailure: Equatable {
        case permissionRequired
        case tapUnavailable
    }

    public mutating func setEnabled(
        _ enabled: Bool,
        permitted: Bool,
        start: () -> Bool,
        stop: () -> Void
    ) -> StartFailure? {
        guard enabled else {
            if self == .active {
                stop()
                self = .inactive
            }
            return nil
        }
        guard self == .inactive else { return nil }
        guard permitted else { return .permissionRequired }
        guard start() else { return .tapUnavailable }
        self = .active
        return nil
    }

    public static let eventMask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged]
        .reduce(0) { $0 | (1 << $1.rawValue) }

    public static func suppresses(_ type: CGEventType) -> Bool {
        type.rawValue < CGEventMask.bitWidth && eventMask & (1 << type.rawValue) != 0
    }

    public static func isEmergencyRelease(type: CGEventType, keyCode: @autoclosure () -> Int64, flags: CGEventFlags) -> Bool {
        type == .keyDown && flags.isSuperset(of: [.maskControl, .maskAlternate, .maskCommand]) && keyCode() == 53
    }
}
