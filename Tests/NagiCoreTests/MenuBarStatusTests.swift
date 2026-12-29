import XCTest
import NagiCore

final class MenuBarStatusTests: XCTestCase {
    func testSleepPreventionAndCleaningHaveFourDistinctIcons() {
        let icons = [
            MenuBarStatus(session: .off, cleanMode: .inactive, bluetoothEnabled: false, hasUpdate: false).icon,
            MenuBarStatus(session: .indefinite, cleanMode: .inactive, bluetoothEnabled: false, hasUpdate: false).icon,
            MenuBarStatus(session: .off, cleanMode: .active, bluetoothEnabled: false, hasUpdate: false).icon,
            MenuBarStatus(session: .indefinite, cleanMode: .active, bluetoothEnabled: false, hasUpdate: false).icon,
        ]
        XCTAssertEqual(icons, [.inactive, .awake, .cleaning, .awakeAndCleaning])
        XCTAssertEqual(Set(icons), Set(MenuBarStatus.Icon.allCases))
    }

    func testTimersAndIndefiniteSessionsUseTheSameIcon() {
        let end = Date(timeIntervalSince1970: 6 * 3600 + 30 * 60)
        for mode in [CleanMode.inactive, .active] {
            let timer = MenuBarStatus(session: .until(end), cleanMode: mode, bluetoothEnabled: false, hasUpdate: false)
            let indefinite = MenuBarStatus(session: .indefinite, cleanMode: mode, bluetoothEnabled: false, hasUpdate: false)
            XCTAssertEqual(timer.icon, indefinite.icon)
        }
    }

    func testTimerDescriptionIncludesTheLocalEndTimeAndOtherEnabledFeatures() throws {
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let end = Date(timeIntervalSince1970: 6 * 3600 + 30 * 60)
        let status = MenuBarStatus(session: .until(end), cleanMode: .active, bluetoothEnabled: true, hasUpdate: true,
                                   timeZone: tokyo)
        let expected = "Nagi\nスリープ防止中（15:30まで）\n掃除モード中\nスリープ時に Bluetooth をオフ\nアップデートあり"
        XCTAssertEqual(status.toolTip, expected)
        XCTAssertEqual(status.accessibilityLabel, expected)
    }

    func testIndefiniteDescriptionAndOptionalUpdateUseTheSameIcon() {
        let status = MenuBarStatus(session: .indefinite, cleanMode: .inactive, bluetoothEnabled: false, hasUpdate: false)
        let update = MenuBarStatus(session: .indefinite, cleanMode: .inactive, bluetoothEnabled: false, hasUpdate: true)
        XCTAssertEqual(status.icon, update.icon)
        XCTAssertEqual(status.toolTip, "Nagi\nスリープ防止中（無期限）")
        XCTAssertEqual(update.toolTip, "Nagi\nスリープ防止中（無期限）\nアップデートあり")
    }

    func testBluetoothSettingDoesNotChangeTheIcon() {
        let status = MenuBarStatus(session: .off, cleanMode: .inactive, bluetoothEnabled: false, hasUpdate: false)
        let bluetooth = MenuBarStatus(session: .off, cleanMode: .inactive, bluetoothEnabled: true, hasUpdate: false)
        XCTAssertEqual(status.icon, bluetooth.icon)
        XCTAssertEqual(status.toolTip, "Nagi\nスリープ防止オフ")
        XCTAssertEqual(bluetooth.toolTip, "Nagi\nスリープ防止オフ\nスリープ時に Bluetooth をオフ")
    }

    @MainActor
    func testIconsShareOneFixedTemplateSize() async {
        for icon in MenuBarStatus.Icon.allCases {
            XCTAssertEqual(icon.image.size, NSSize(width: 20, height: 18))
            XCTAssertTrue(icon.image.isTemplate)
        }
    }
}
