import AppKit
import XCTest
@testable import NagiCore

final class AccessibilityPermissionGuideTests: XCTestCase {
    func testPanelUsesFreeSideOfSettingsWindow() throws {
        let screen = CGRect(x: 0, y: 24, width: 1440, height: 850)
        let settingsOnLeft = CGRect(x: 180, y: 84, width: 800, height: 620)
        let settingsOnRight = CGRect(x: 420, y: 84, width: 800, height: 620)

        let right = try XCTUnwrap(AccessibilityDragPlacement.frame(beside: settingsOnLeft, in: screen))
        let left = try XCTUnwrap(AccessibilityDragPlacement.frame(beside: settingsOnRight, in: screen))

        XCTAssertGreaterThan(right.minX, settingsOnLeft.maxX)
        XCTAssertLessThan(left.maxX, settingsOnRight.minX)
        XCTAssertTrue(screen.contains(right))
        XCTAssertTrue(screen.contains(left))
    }

    func testPanelClampsToNarrowDisplayWithNegativeOrigin() throws {
        let screen = CGRect(x: -1024, y: -190, width: 1024, height: 650)
        let settings = CGRect(x: -990, y: -180, width: 760, height: 620)

        let frame = try XCTUnwrap(AccessibilityDragPlacement.frame(beside: settings, in: screen))

        XCTAssertGreaterThan(frame.minX, settings.maxX)
        XCTAssertLessThan(frame.width, AccessibilityDragPlacement.panelSize.width)
        XCTAssertTrue(screen.contains(frame))
        XCTAssertEqual(
            AccessibilityDragPlacement.appKitFrame(
                from: CGRect(x: -990, y: 460, width: 760, height: 620), primaryTop: 900
            ),
            settings
        )
    }

    func testPanelUsesSpaceBelowAndAvoidsSettingsWindow() throws {
        let screen = CGRect(x: 0, y: 0, width: 1024, height: 850)
        let settings = CGRect(x: 72, y: 204, width: 880, height: 630)

        let frame = try XCTUnwrap(AccessibilityDragPlacement.frame(beside: settings, in: screen))

        XCTAssertLessThan(frame.maxY, settings.minY)
        XCTAssertTrue(screen.contains(frame))
    }

    func testCompactGuideUsesNavigationSidebarWhenSettingsFillsDisplay() throws {
        let screen = CGRect(x: 0, y: 0, width: 1024, height: 700)
        XCTAssertNil(AccessibilityDragPlacement.frame(beside: screen, in: screen))

        let left = try XCTUnwrap(AccessibilityDragPlacement.compactFrame(beside: screen, in: screen, rightToLeft: false))
        let right = try XCTUnwrap(AccessibilityDragPlacement.compactFrame(beside: screen, in: screen, rightToLeft: true))

        XCTAssertLessThan(left.maxX, 170)
        XCTAssertGreaterThan(right.minX, screen.maxX - 170)
        XCTAssertTrue(screen.contains(left))
        XCTAssertTrue(screen.contains(right))
    }

    func testCompactGuideStaysOnDisplayWhileSettingsBoundsAreUnavailable() throws {
        let screen = CGRect(x: -1050, y: 450, width: 1024, height: 720)

        let frame = try XCTUnwrap(AccessibilityDragPlacement.compactFrame(beside: nil, in: screen, rightToLeft: false))

        XCTAssertTrue(screen.contains(frame))
        XCTAssertLessThan(frame.midX, screen.midX)
    }

    @MainActor
    func testDragWriterTransfersTheAppBundleFileURL() async throws {
        let bundleURL = URL(fileURLWithPath: "/Applications/Example Drag App.app", isDirectory: true)
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("AccessibilityDragTest-\(UUID())"))
        defer { pasteboard.releaseGlobally() }

        XCTAssertTrue(pasteboard.writeObjects([AccessibilityAppDragSource.pasteboardWriter(for: bundleURL)]))
        let decoded = try XCTUnwrap(
            pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
        )
        XCTAssertEqual(decoded, [bundleURL])
    }
}
