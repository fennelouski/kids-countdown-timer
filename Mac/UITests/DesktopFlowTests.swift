import XCTest

final class DesktopFlowTests: XCTestCase {
    func testBackgroundGallerySelection() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_MAC_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let newTimer = app.buttons["desktop-new-timer"]
        XCTAssertTrue(newTimer.waitForExistence(timeout: 8))
        newTimer.click()
        let background = app.buttons["desktop-background"]
        XCTAssertTrue(background.waitForExistence(timeout: 5))
        background.click()
        let choice = app.buttons["Goodnight Castle"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.click()
        XCTAssertTrue(background.waitForExistence(timeout: 5))
        background.click()
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        XCTAssertTrue(choice.isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Background gallery"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testKeyboardAndMaximumDuration() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_MAC_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        let newButton = app.buttons["desktop-new-timer"]
        XCTAssertTrue(newButton.waitForExistence(timeout: 8))
        app.typeKey("n", modifierFlags: .command)
        let name = app.textFields["desktop-timer-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.click()
        name.typeText("Shoes on")
        XCTAssertEqual(name.value as? String, "Shoes on")
        let duration = app.textFields["desktop-duration"]
        duration.click()
        app.typeKey("a", modifierFlags: .command)
        duration.typeText("999999")
        let maxScale = app.radioButtons["8×"]
        if maxScale.exists { maxScale.click() }
        app.buttons["desktop-save-timer"].click()

        let readout = app.descendants(matching: .any)["desktop-full-readout"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 7))
        XCTAssertTrue(readout.label.hasPrefix("16666:"), readout.label)
        XCTAssertEqual(readout.label.split(separator: ":").count, 3)
        app.typeKey(.space, modifierFlags: [])
        XCTAssertEqual(app.buttons["desktop-toggle-pause"].label, "Resume")
        let paused = readout.label
        Thread.sleep(forTimeInterval: 1.1)
        XCTAssertEqual(readout.label, paused)
        app.typeKey(.space, modifierFlags: [])
        XCTAssertEqual(app.buttons["desktop-toggle-pause"].label, "Pause")
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(readout.label.hasPrefix("16666:"), readout.label)
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.buttons["desktop-quick-5"].waitForExistence(timeout: 6))
        app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Shoes on")).firstMatch.click()
        XCTAssertTrue(readout.waitForExistence(timeout: 6))
    }
}
