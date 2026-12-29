import Darwin

public struct BluetoothRestoreLogic {
    private var needsRestore = false

    public init() {}

    public mutating func prepareForSleep(currentPower: () -> Bool?, turnOff: () -> Void) {
        guard !needsRestore, currentPower() == true else { return }
        needsRestore = true
        turnOff()
    }

    public mutating func restore(turnOn: () -> Void) {
        guard needsRestore else { return }
        needsRestore = false
        turnOn()
    }
}

public final class BluetoothPowerController {
    private typealias GetPowerState = @convention(c) () -> Int32
    private typealias SetPowerState = @convention(c) (Int32) -> Void

    private let framework: UnsafeMutableRawPointer
    private let getPowerState: GetPowerState
    private let setPowerState: SetPowerState

    public init?() {
        let path = "/System/Library/Frameworks/IOBluetooth.framework/Versions/A/IOBluetooth"
        guard let framework = Darwin.dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return nil }
        guard let getter = Darwin.dlsym(framework, "IOBluetoothPreferenceGetControllerPowerState"),
              let setter = Darwin.dlsym(framework, "IOBluetoothPreferenceSetControllerPowerState") else {
            Darwin.dlclose(framework)
            return nil
        }
        self.framework = framework
        getPowerState = unsafeBitCast(getter, to: GetPowerState.self)
        setPowerState = unsafeBitCast(setter, to: SetPowerState.self)
    }

    deinit {
        Darwin.dlclose(framework)
    }

    public func powerState() -> Bool? {
        Self.decodePowerState(getPowerState())
    }

    public func setPower(_ isOn: Bool) {
        setPowerState(isOn ? 1 : 0)
    }

    static func decodePowerState(_ rawValue: Int32) -> Bool? {
        switch rawValue {
        case 0: return false
        case 1: return true
        default: return nil
        }
    }
}
