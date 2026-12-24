import XCTest

@MainActor
class UITestBase: XCTestCase {
    let app = XCUIApplication()

    func start(_ arguments: [String] = []) {
        continueAfterFailure = false
        app.launchArguments = ["--uitesting", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["add_alarm_button"].waitForExistence(timeout: 10))
    }

    func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func editor() {
        app.buttons["add_alarm_button"].tap()
        XCTAssertTrue(app.buttons["save_alarm"].waitForExistence(timeout: 5))
    }

    func save() {
        app.buttons["save_alarm"].tap()
        XCTAssertTrue(app.buttons["save_alarm"].waitForNonExistence(timeout: 5))
    }

    var row: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'alarm_' OR identifier == 'next_alarm'")).firstMatch
    }
}
