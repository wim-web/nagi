import CoreGraphics
import XCTest
@testable import NagiCore

final class SleepSessionTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testTimerExpiresAtDeadline() {
        let session = SleepSession.until(start.addingTimeInterval(900))
        let now = start.addingTimeInterval(1)
        XCTAssertTrue(session.asOf(now).isActive)
        XCTAssertEqual(session.remainingLabel(at: now), "14:59")
        let expired = session.asOf(start.addingTimeInterval(900))
        XCTAssertFalse(expired.isActive)
        XCTAssertEqual(expired.assertion(for: .keepAwake), .none)
    }

    func testDisplaySettingControlsAssertionDuringEitherKindOfSession() {
        for session in [SleepSession.until(start.addingTimeInterval(900)), .indefinite] {
            XCTAssertEqual(session.assertion(for: .allowSleep), .systemOnly)
            XCTAssertEqual(session.assertion(for: .keepAwake), .systemAndDisplay)
        }
    }

    func testIndefiniteSessionLastsUntilStopped() {
        var session = SleepSession.indefinite.asOf(start.addingTimeInterval(86_400))
        XCTAssertTrue(session.isActive)
        XCTAssertEqual(session.remainingLabel(at: start), "無期限")
        session = .off
        XCTAssertFalse(session.isActive)
        XCTAssertEqual(session.assertion(for: .allowSleep), .none)
    }

    func testRemainingTimeRoundsUpAndFormatsHours() {
        XCTAssertEqual(SleepSession.until(start.addingTimeInterval(3660.1)).remainingLabel(at: start), "1:01:01")
        XCTAssertEqual(SleepSession.until(start.addingTimeInterval(64.1)).remainingLabel(at: start), "1:05")
        XCTAssertEqual(SleepSession.until(start).remainingLabel(at: start), "0:00")
    }

    func testCustomMinutesAcceptsExistingRangeAndFractionalValues() {
        XCTAssertEqual(SleepSession.customMinutes(from: " 45.5 "), 45.5)
        XCTAssertEqual(SleepSession.customMinutes(from: "1"), 1)
        XCTAssertEqual(SleepSession.customMinutes(from: "1440"), 1440)
        for invalid in ["", "abc", "-1", "0.9", "1441", "inf", "nan"] {
            XCTAssertNil(SleepSession.customMinutes(from: invalid), invalid)
        }
    }
}

final class CleanModeTests: XCTestCase {
    func testTurnOnAndOffWithoutATimer() {
        var mode = CleanMode.inactive
        var starts = 0
        var stops = 0
        func start() -> Bool {
            starts += 1
            return true
        }
        func stop() { stops += 1 }

        XCTAssertNil(mode.setEnabled(true, permitted: true, start: start, stop: stop))
        XCTAssertEqual(mode, .active)
        XCTAssertNil(mode.setEnabled(true, permitted: true, start: start, stop: stop))
        XCTAssertEqual(starts, 1)

        XCTAssertNil(mode.setEnabled(false, permitted: false, start: start, stop: stop))
        XCTAssertEqual(mode, .inactive)
        XCTAssertNil(mode.setEnabled(false, permitted: false, start: start, stop: stop))
        XCTAssertEqual(stops, 1)
    }

    func testMissingPermissionDoesNotInstallEventTap() {
        var mode = CleanMode.inactive
        let result = mode.setEnabled(true, permitted: false, start: {
            XCTFail("An event tap must not be created without permission")
            return true
        }, stop: { XCTFail("No event tap is active") })

        XCTAssertEqual(result, .permissionRequired)
        XCTAssertEqual(mode, .inactive)
    }

    func testTapFailureLeavesSwitchOffAndAllowsRetry() {
        var mode = CleanMode.inactive
        XCTAssertEqual(mode.setEnabled(true, permitted: true, start: { false }, stop: {}), .tapUnavailable)
        XCTAssertEqual(mode, .inactive)
        XCTAssertNil(mode.setEnabled(true, permitted: true, start: { true }, stop: {}))
        XCTAssertEqual(mode, .active)
    }

    func testEventMaskIncludesOnlyKeyboardEvents() {
        let expected: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue)
        XCTAssertEqual(CleanMode.eventMask, expected)
        XCTAssertTrue(CleanMode.suppresses(.keyDown))
        XCTAssertTrue(CleanMode.suppresses(.keyUp))
        XCTAssertTrue(CleanMode.suppresses(.flagsChanged))
        for event: CGEventType in [
            .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
            .otherMouseDown, .otherMouseUp, .mouseMoved, .leftMouseDragged,
            .rightMouseDragged, .otherMouseDragged, .scrollWheel,
            .tapDisabledByTimeout, .tapDisabledByUserInput,
        ] {
            XCTAssertFalse(CleanMode.suppresses(event))
        }
    }

    func testOnlyEmergencyChordReleasesCleaningMode() {
        let chord: CGEventFlags = [.maskControl, .maskAlternate, .maskCommand]
        XCTAssertTrue(CleanMode.isEmergencyRelease(type: .keyDown, keyCode: 53, flags: chord))
        XCTAssertFalse(CleanMode.isEmergencyRelease(type: .keyDown, keyCode: 53, flags: [.maskControl, .maskCommand]))
        XCTAssertFalse(CleanMode.isEmergencyRelease(type: .keyDown, keyCode: 51, flags: chord))
        XCTAssertFalse(CleanMode.isEmergencyRelease(type: .keyUp, keyCode: 53, flags: chord))
    }
}

final class BluetoothRestoreLogicTests: XCTestCase {
    func testOriginallyOffStaysOff() {
        var bluetooth = BluetoothRestoreLogic()
        var powerRequests: [Bool] = []
        bluetooth.prepareForSleep(currentPower: { false }, turnOff: { powerRequests.append(false) })
        bluetooth.restore { powerRequests.append(true) }
        XCTAssertTrue(powerRequests.isEmpty)
    }

    func testUnknownPowerStateDoesNotChangePower() {
        var bluetooth = BluetoothRestoreLogic()
        var powerRequests: [Bool] = []
        bluetooth.prepareForSleep(currentPower: { nil }, turnOff: { powerRequests.append(false) })
        bluetooth.restore { powerRequests.append(true) }
        XCTAssertTrue(powerRequests.isEmpty)
    }

    func testDuplicateNotificationsWithLaggingPowerStateSendOneRequestEach() {
        var bluetooth = BluetoothRestoreLogic()
        var powerRequests: [Bool] = []
        bluetooth.prepareForSleep(currentPower: { true }, turnOff: { powerRequests.append(false) })
        bluetooth.prepareForSleep(currentPower: {
            XCTFail("A power-off request is already pending")
            return true
        }, turnOff: { powerRequests.append(false) })
        XCTAssertEqual(powerRequests, [false])

        bluetooth.restore { powerRequests.append(true) }
        bluetooth.restore { powerRequests.append(true) }
        XCTAssertEqual(powerRequests, [false, true])
    }

    func testNextSleepUsesNewPowerState() {
        var bluetooth = BluetoothRestoreLogic()
        var powerRequests: [Bool] = []
        bluetooth.prepareForSleep(currentPower: { true }, turnOff: { powerRequests.append(false) })
        bluetooth.restore { powerRequests.append(true) }
        bluetooth.prepareForSleep(currentPower: { false }, turnOff: { powerRequests.append(false) })
        bluetooth.restore { powerRequests.append(true) }
        XCTAssertEqual(powerRequests, [false, true])
    }

    func testNativePowerStateValues() {
        XCTAssertEqual(BluetoothPowerController.decodePowerState(0), false)
        XCTAssertEqual(BluetoothPowerController.decodePowerState(1), true)
        for unknownState in [Int32.min, -1, 2, Int32.max] {
            XCTAssertNil(BluetoothPowerController.decodePowerState(unknownState))
        }
    }
}
