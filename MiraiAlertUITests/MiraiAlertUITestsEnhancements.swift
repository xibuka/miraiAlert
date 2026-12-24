import XCTest

final class MiraiAlertUITestsEnhancements: UITestBase {
    func testDeniedPermissionAndDisabledEdit() {
        start(["--denied"])
        editor()
        app.buttons["save_alarm"].tap()
        let saveOff = app.alerts.buttons["Save without alerts"]
        XCTAssertTrue(saveOff.waitForExistence(timeout: 5))
        saveOff.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["next_alarm"].exists)
        row.tap()
        XCTAssertTrue(app.navigationBars["Edit Alarm"].waitForExistence(timeout: 5))
        save()
        XCTAssertFalse(app.buttons["next_alarm"].exists)
    }

    func testDuplicateAndReset() {
        start()
        editor()
        save()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1)
        app.buttons["Duplicate"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Add Alarm"].waitForExistence(timeout: 4))
        save()
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'alarm_' OR identifier == 'next_alarm'")).count, 2)
        app.terminate()
        start()
        XCTAssertTrue(app.staticTexts["No Alarms"].waitForExistence(timeout: 4))
    }
}
