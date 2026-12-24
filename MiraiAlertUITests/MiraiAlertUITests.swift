import XCTest

final class MiraiAlertUITests: UITestBase {
    func testCreateEditDisableDelete() {
        start()
        editor()
        attachScreen("Editor")
        app.buttons["Tomorrow"].tap()
        save()
        XCTAssertTrue(app.buttons["next_alarm"].waitForExistence(timeout: 5))
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        attachScreen("Upcoming")
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit Alarm"].waitForExistence(timeout: 4))
        let toggle = app.switches["editor_switch"].firstMatch
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        save()
        XCTAssertTrue(app.buttons["next_alarm"].waitForNonExistence(timeout: 4))
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["No Alarms"].waitForExistence(timeout: 5))
    }

    func testCancelAndEmptyState() {
        start()
        editor()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["No Alarms"].waitForExistence(timeout: 5))
    }
}
