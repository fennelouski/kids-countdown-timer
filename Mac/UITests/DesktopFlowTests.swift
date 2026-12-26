import XCTest

final class DesktopFlowTests: XCTestCase {
    func testStoreScenes() throws {
        guard ProcessInfo.processInfo.environment["COUNTDOWN_STORE_TEST"] == "1" else { throw XCTSkip("Store capture only") }
        for theme in ["clockBalloonValley", "pumpkin", "coaster", "confetti", "clockCoralGarden"] {
            let app = XCUIApplication()
            app.launchEnvironment["KIDS_COUNTDOWN_MAC_QA_SUITE"] = UUID().uuidString
            app.launchEnvironment["COUNTDOWN_CAPTURE"] = theme
            app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
            app.launch()
            let window = app.windows.firstMatch
            XCTAssertTrue(window.waitForExistence(timeout: 8))
            XCTAssertTrue(app.buttons["desktop-reset-timer"].waitForExistence(timeout: 8))
            let clock = app.descendants(matching: .any)["desktop-full-readout"].firstMatch
            XCTAssertTrue(clock.waitForExistence(timeout: 8))
            XCTAssertEqual(clock.label, theme == "confetti" ? "0:04" : "3:24")
            Thread.sleep(forTimeInterval: 1.2)
            XCTAssertFalse(app.alerts.firstMatch.exists)
            let shot = XCTAttachment(screenshot: window.screenshot())
            shot.name = theme
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }

    func testDescribeTimer() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_MAC_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons["desktop-new-timer"].click()
        let description = app.textFields["timer-description"]
        XCTAssertTrue(description.waitForExistence(timeout: 6))
        description.click()
        description.typeText("18 minutes for reading")
        app.buttons["timer-suggest"].click()
        let name = app.textFields["desktop-timer-name"]
        XCTAssertEqual((name.value as? String)?.lowercased(), "reading")
        app.buttons["desktop-save-timer"].click()
        let clock = app.descendants(matching: .any)["desktop-full-readout"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        XCTAssertTrue(clock.label.hasPrefix("17:") || clock.label == "18:00", clock.label)
    }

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
