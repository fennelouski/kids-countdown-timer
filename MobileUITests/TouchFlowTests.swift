import XCTest

final class TouchFlowTests: XCTestCase {
    func testStoreScenes() throws {
        guard ProcessInfo.processInfo.environment["COUNTDOWN_STORE_TEST"] == "1" else { throw XCTSkip("Store capture only") }
        for theme in ["clockBalloonValley", "pumpkin", "coaster", "confetti", "clockCoralGarden"] {
            let app = XCUIApplication()
            app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
            app.launchEnvironment["COUNTDOWN_CAPTURE"] = theme
            app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
            app.launch()
            let card = app.buttons.matching(identifier: "mobile-preset").firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 8))
            card.tap()
            let clock = app.descendants(matching: .any)["mobile-readout"].firstMatch
            XCTAssertTrue(clock.waitForExistence(timeout: 8))
            XCTAssertEqual(clock.label, theme == "confetti" ? "0:04" : "3:24")
            Thread.sleep(forTimeInterval: 1.2)
            XCTAssertFalse(app.alerts.firstMatch.exists)
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = theme
            shot.lifetime = .keepAlways
            add(shot)
            app.terminate()
        }
    }

    func testDescribeTimer() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        let description = app.textFields["timer-description"]
        XCTAssertTrue(description.waitForExistence(timeout: 6))
        description.tap()
        description.typeText("18 minutes for reading")
        app.buttons["timer-suggest"].tap()
        let name = app.textFields["mobile-name"]
        XCTAssertEqual((name.value as? String)?.lowercased(), "reading")
        app.buttons["mobile-start"].tap()
        let clock = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        XCTAssertTrue(clock.label.hasPrefix("17:") || clock.label == "18:00", clock.label)
    }

    func testBackgroundGallerySelection() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let newTimer = app.buttons["mobile-new-timer"]
        XCTAssertTrue(newTimer.waitForExistence(timeout: 8))
        newTimer.tap()
        let background = app.buttons["mobile-background"]
        XCTAssertTrue(background.waitForExistence(timeout: 5))
        background.tap()
        let choice = app.buttons["Goodnight Castle"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        XCTAssertTrue(background.waitForExistence(timeout: 5))
        background.tap()
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        XCTAssertTrue(choice.isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Background gallery"
        shot.lifetime = .keepAlways
        add(shot)

        app.buttons["WebSling Autoplay"].firstMatch.tap()
        let meadow = app.buttons["Meadow"].firstMatch
        XCTAssertTrue(meadow.waitForExistence(timeout: 5))
        meadow.tap()
        XCTAssertTrue(meadow.isSelected)
        let explore = app.buttons["Explore"].firstMatch
        explore.tap()
        XCTAssertTrue(explore.isSelected)
        let web = XCTAttachment(screenshot: app.screenshot())
        web.name = "WebSling options"
        web.lifetime = .keepAlways
        add(web)
    }

    func testHWvHTrackSelectionAndPlayback() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons["mobile-background"].tap()
        app.buttons["HWvH Autoplay"].firstMatch.tap()
        let track = app.buttons["hwvh-track"].firstMatch
        XCTAssertTrue(track.waitForExistence(timeout: 5))
        track.tap()
        app.buttons["Loop-de-Leap"].firstMatch.tap()
        XCTAssertTrue(track.label.contains("Loop-de-Leap") || track.value as? String == "Loop-de-Leap")
        app.buttons["mobile-start"].tap()
        let clock = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        let start = clock.label
        Thread.sleep(forTimeInterval: 3)
        XCTAssertNotEqual(clock.label, start)
        if UIDevice.current.userInterfaceIdiom == .phone && !app.otherElements["mobile-duo-playback"].exists {
            XCTAssertGreaterThan(app.frame.width, app.frame.height)
            XCTAssertLessThan(clock.frame.midY, app.frame.height * 0.2)
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "HWvH playback"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testFeedbackRequiresAdultBeforeScreenshotPicker() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let button = app.buttons["mobile-feedback"]
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        button.tap()
        let answer = app.textFields["feedback-answer"]
        XCTAssertTrue(answer.waitForExistence(timeout: 4))
        let screenshot = app.buttons["feedback-screenshot"]
        XCTAssertFalse(screenshot.exists)
        let question = app.staticTexts["feedback-question"]
        let factors = question.label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        guard factors.count == 2 else { return XCTFail(question.label) }
        answer.tap()
        answer.typeText(String(factors[0] * factors[1]))
        app.buttons["feedback-unlock"].tap()
        XCTAssertTrue(screenshot.waitForExistence(timeout: 4))
        // Leave the system picker and email composer untouched.
    }

    func testArabicMediaChoicesReadRightToLeft() {
        let app = XCUIApplication()
        app.launchArguments += ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"]
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let add = app.buttons["mobile-new-timer"]
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap()
        XCTAssertTrue(app.textFields["mobile-name"].waitForExistence(timeout: 8))
        let photos = app.buttons["mobile-media-photos"]
        let files = app.buttons["mobile-media-files"]
        for _ in 0..<3 where !photos.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(photos.waitForExistence(timeout: 3))
        XCTAssertTrue(files.exists)
        XCTAssertTrue(photos.label.contains("الصور"), photos.label)
        XCTAssertTrue(files.label.contains("الملفات"), files.label)
        XCTAssertGreaterThan(photos.frame.midX, files.frame.midX)
        XCTAssertFalse(app.buttons["mobile-media-remove"].exists)
    }

    func testWebSlingLandscapeOnPhoneOnly() {
        let app = XCUIApplication()
        let device = XCUIDevice.shared
        device.orientation = .portrait
        defer { device.orientation = .portrait }
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment["KIDS_COUNTDOWN_QA_WEB_ORIENTATION"] = "1"
        app.launch()
        let tile = app.buttons.matching(identifier: "mobile-preset")
            .matching(NSPredicate(format: "label CONTAINS %@", "WebSling QA")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 6))
        tile.tap()
        let back = app.buttons["mobile-player-library"]
        XCTAssertTrue(back.waitForExistence(timeout: 6))
        func waitForLandscape(_ landscape: Bool) {
            let match = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                (app.frame.width > app.frame.height) == landscape
            }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: 6), .completed)
        }
        let phone = UIDevice.current.userInterfaceIdiom == .phone && !app.otherElements["mobile-duo-playback"].exists
        waitForLandscape(phone)
        device.orientation = .landscapeRight
        waitForLandscape(true)
        device.orientation = .portrait
        if phone {
            let portrait = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                app.frame.height > app.frame.width
            }, object: app)
            portrait.isInverted = true
            XCTAssertEqual(XCTWaiter.wait(for: [portrait], timeout: 1.5), .completed)
        } else {
            waitForLandscape(false)
        }
        back.tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 6))
        waitForLandscape(false)
    }

    func testCleanSecondScreen() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment["KIDS_COUNTDOWN_QA_DISPLAY"] = "1"
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 6), .completed)
        XCTAssertTrue(app.descendants(matching: .any)["timer-countdown-date"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["timer-event-name"].exists)
        XCTAssertEqual(app.buttons.count, 0)
        XCTAssertEqual(app.progressIndicators.count, 0)
        Thread.sleep(forTimeInterval: 1.5)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Spring TV output"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testSceneryCatalogAndPlayback() {
        checkScenes("KIDS_COUNTDOWN_QA_SCENERY", names: ["Spring", "Beacon", "Castle", "Atoll"])
    }

    func testHolidayScenes() {
        checkScenes("KIDS_COUNTDOWN_QA_HOLIDAYS", names: ["Christmas QA", "NYE QA"])
    }

    func testDatePlayPauseLightShow() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment["KIDS_COUNTDOWN_QA_HOLIDAYS"] = "1"
        app.launch()

        // Use the annual starter for the midnight scene. The "NYE QA" tile is a regular date.
        let calendar = Calendar(identifier: .gregorian)
        let now = Date.now
        let beforeReset = calendar.component(.month, from: now) == 1 && calendar.component(.day, from: now) == 1
            && calendar.component(.hour, from: now) < 6
        let year = calendar.component(.year, from: now) + (beforeReset ? 0 : 1)
        for (name, identifier) in [("Christmas QA", "mobile-readout"), (String(year), "new-year-readout")] {
            if beforeReset && identifier == "new-year-readout" { continue }
            XCTAssertTrue(app.buttons["mobile-new-timer"].waitForExistence(timeout: 8))
            let tile = app.buttons.matching(identifier: "mobile-preset")
                .matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            for _ in 0..<3 where !tile.exists || !tile.isHittable { app.swipeUp() }
            tile.tap()
            let clock = app.descendants(matching: .any)[identifier].firstMatch
            XCTAssertTrue(clock.waitForExistence(timeout: 8))
            app.buttons["mobile-player-options"].tap()
            let show = app.buttons["mobile-player-light-show"]
            XCTAssertTrue(show.waitForExistence(timeout: 5))
            XCTAssertEqual(show.value as? String, "Off")
            show.tap()
            XCTAssertEqual(show.value as? String, "On")
            let ticking = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", clock.label), object: clock)
            XCTAssertEqual(XCTWaiter.wait(for: [ticking], timeout: 4), .completed)
            attachScreen(app, "\(name) fireworks")
            show.tap()
            XCTAssertEqual(show.value as? String, "Off")
            XCTAssertFalse(app.buttons["mobile-player-restart"].exists)
            app.buttons["mobile-player-library"].tap()
            XCTAssertTrue(app.buttons["mobile-new-timer"].waitForExistence(timeout: 8))
        }
    }

    private func checkScenes(_ fixture: String, names: [String]) {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment[fixture] = "1"
        app.launch()
        for name in names {
            let tile = app.buttons.matching(identifier: "mobile-preset")
                .matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 6))
            tile.tap()
            let row = app.descendants(matching: .any)["mobile-readout"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 5))
            XCTAssertEqual(row.frame.midX, app.frame.midX, accuracy: 2)
            XCTAssertEqual(row.frame.midY, app.frame.height * 5 / 6, accuracy: 2)
            // Allow the landscape pipeline to replace the initial still.
            if fixture == "KIDS_COUNTDOWN_QA_SCENERY" { Thread.sleep(forTimeInterval: 1.5) }
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name + " iPhone"
            shot.lifetime = .keepAlways
            add(shot)
            if name == "NYE QA" {
                defer { XCUIDevice.shared.orientation = .portrait }
                XCUIDevice.shared.orientation = .landscapeLeft
                let rotated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    app.frame.width > app.frame.height && row.frame.maxY <= app.frame.height
                }, object: app)
                XCTAssertEqual(XCTWaiter.wait(for: [rotated], timeout: 6), .completed)
                XCTAssertEqual(row.frame.midX, app.frame.midX, accuracy: 2)
                XCTAssertEqual(row.frame.midY, app.frame.height * 5 / 6, accuracy: 2)
                let wide = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                wide.name = "NYE landscape"
                wide.lifetime = .keepAlways
                add(wide)
            }
            app.buttons["mobile-player-library"].tap()
        }
    }

    private func showMenu(_ app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.55)).tap()
        XCTAssertTrue(app.buttons["mobile-player-restart"].waitForExistence(timeout: 3))
    }

    func testEdgeProgressInLandscape() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons["mobile-start"].tap()
        let edge = app.descendants(matching: .any)["mobile-edge-progress"].firstMatch
        XCTAssertTrue(edge.waitForExistence(timeout: 8))
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            app.frame.width > app.frame.height && abs(edge.frame.width - app.frame.width) < 1
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 6), .completed)
        XCTAssertEqual(edge.frame.maxY, app.frame.maxY, accuracy: 1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Landscape"
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testThirtySecondPreset() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons["mobile-seconds-30"].tap()
        app.buttons["mobile-start"].tap()
        let time = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 8))
        XCTAssertTrue(time.label.hasPrefix("0:2") || time.label == "0:30", time.label)
        XCTAssertFalse(app.buttons["mobile-player-pause"].exists)
        XCTAssertFalse(app.buttons["mobile-player-restart"].exists)
        let edge = app.descendants(matching: .any)["mobile-edge-progress"].firstMatch
        XCTAssertTrue(edge.exists)
        XCTAssertEqual(edge.frame.maxY, app.frame.maxY, accuracy: 1)
        XCTAssertEqual(edge.frame.width, app.frame.width, accuracy: 1)
        for name in ["Playback", "Menu"] {
            if name == "Menu" { showMenu(app) }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        XCTAssertEqual(app.buttons["mobile-player-pause"].label, "Pause")
        app.buttons["mobile-player-restart"].tap()
        XCTAssertFalse(app.buttons["mobile-player-restart"].exists)
        XCTAssertTrue(time.label.hasPrefix("0:2") || time.label == "0:30", time.label)
    }

    func testCreatePauseResumeRestartAndReopen() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        let name = app.textFields["mobile-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 8))
        app.buttons["mobile-duration-10"].tap()
        name.tap()
        name.typeText("Quiet time")
        app.buttons["mobile-start"].tap()

        let time = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 8))
        XCTAssertTrue(time.label == "10:00" || time.label.hasPrefix("9:"), time.label)

        showMenu(app)
        let pause = app.buttons["mobile-player-pause"]
        pause.tap()
        XCTAssertEqual(pause.label, "Resume")
        let frozen = time.label
        sleep(2)
        XCTAssertEqual(time.label, frozen)
        pause.tap()
        XCTAssertEqual(pause.label, "Pause")
        app.buttons["mobile-player-restart"].tap()
        XCTAssertTrue(time.label == "10:00" || time.label.hasPrefix("9:"), time.label)
        app.buttons["mobile-player-library"].tap()
        XCTAssertTrue(app.buttons["mobile-new-timer"].waitForExistence(timeout: 8))
        let saved = app.buttons.matching(identifier: "mobile-preset").matching(NSPredicate(format: "label CONTAINS %@", "Quiet time")).firstMatch
        XCTAssertTrue(saved.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(saved.waitForExistence(timeout: 8))
        saved.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 8))
    }

    func testSurfaceGesturesCorrespondToRemote() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons["mobile-duration-10"].tap()
        app.buttons["mobile-start"].tap()
        let readout = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 8))
        let center = app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.55))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.55))
        center.press(forDuration: 0.05, thenDragTo: left)
        XCTAssertTrue(["10:", "11:"].contains { readout.label.hasPrefix($0) }, readout.label)
        left.press(forDuration: 0.05, thenDragTo: center)
        XCTAssertTrue(["9:", "10:"].contains { readout.label.hasPrefix($0) }, readout.label)
        center.doubleTap()
        let options = app.buttons["mobile-player-options"]
        XCTAssertEqual(options.label, "Hide controls")
        XCTAssertEqual(app.buttons["mobile-player-pause"].label, "Pause")
        center.press(forDuration: 0.7)
        XCTAssertEqual(options.label, "Show controls")
        XCTAssertFalse(app.buttons["mobile-player-pause"].exists)
        center.tap()
        // Single tap waits out the double-tap window before it dispatches.
        XCTAssertTrue(options.wait(for: \.label, toEqual: "Hide controls", timeout: 3))
        let pause = app.buttons["mobile-player-pause"]
        XCTAssertEqual(pause.label, "Pause")
        pause.tap()
        XCTAssertTrue(pause.wait(for: \.label, toEqual: "Resume", timeout: 3))
        let down = app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.79))
        center.press(forDuration: 0.05, thenDragTo: down)
        XCTAssertTrue(pause.wait(for: \.isSelected, toEqual: true, timeout: 3))
        down.press(forDuration: 0.05, thenDragTo: center)
        XCTAssertTrue(pause.wait(for: \.isSelected, toEqual: false, timeout: 3))
        center.press(forDuration: 0.05, thenDragTo: down)
        center.doubleTap()
        XCTAssertTrue(pause.wait(for: \.label, toEqual: "Pause", timeout: 3))
    }

    func testKeyboardShortcutsRespectEditorAndPlayback() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        XCTAssertTrue(app.buttons["mobile-new-timer"].waitForExistence(timeout: 8))
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
        app.typeKey("n", modifierFlags: .command)
        let name = app.textFields["mobile-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 8))
        name.tap()
        name.typeText("Read together")
        XCTAssertEqual(name.value as? String, "Read together")
        app.buttons["mobile-start"].tap()
        let pause = app.buttons["mobile-player-pause"]
        XCTAssertTrue(app.buttons["mobile-player-options"].waitForExistence(timeout: 8))
        XCTAssertFalse(pause.exists)
        app.typeKey(.space, modifierFlags: [])
        XCTAssertTrue(pause.wait(for: \.label, toEqual: "Resume", timeout: 4))
        app.typeKey("r", modifierFlags: .command)
        XCTAssertTrue(pause.waitForNonExistence(timeout: 4))
        showMenu(app)
        XCTAssertEqual(pause.label, "Pause")
        app.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(app.buttons["mobile-new-timer"].waitForExistence(timeout: 6))
    }

    func testLongestCountdownFitsAtLargestSize() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Countdown size")).firstMatch.tap()
        app.buttons["8×"].tap()
        let minutes = app.buttons["mobile-minutes"]
        XCTAssertTrue(minutes.waitForExistence(timeout: 8))
        minutes.tap()
        let apply = app.buttons["mobile-apply-minutes"]
        XCTAssertTrue(apply.waitForExistence(timeout: 8))
        for digit in "1000000" { app.buttons["mobile-minute-key-\(digit)"].tap() }
        XCTAssertFalse(apply.isEnabled)
        app.buttons["mobile-minute-key-clear"].tap()
        for digit in "999999" { app.buttons["mobile-minute-key-\(digit)"].tap() }
        XCTAssertTrue(app.staticTexts["mobile-minute-draft"].exists)
        XCTAssertEqual(app.staticTexts["mobile-minute-draft"].label, "999999")
        apply.tap()
        XCTAssertTrue(app.buttons["mobile-start"].waitForExistence(timeout: 8))
        app.buttons["mobile-start"].tap()
        let time = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 8))
        XCTAssertTrue(time.label.hasPrefix("16666:39:") || time.label.hasPrefix("16666:38:"), time.label)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Longest countdown at 8x"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

extension TouchFlowTests {
    func testWebSlingFromNewTimer() throws {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons["mobile-duration-1"].tap()
        app.buttons["mobile-background"].tap()
        app.buttons["WebSling Autoplay"].firstMatch.tap()
        func snap(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        snap("Builder setup")
        app.buttons["mobile-start"].tap()
        let clock = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        sleep(5)
        snap("Builder early")
        sleep(12)
        snap("Builder progress")
        for _ in 0..<50 where clock.label != "0:00" && clock.label != "00:00" { sleep(1) }
        sleep(3)
        snap("Builder reveal")
        XCTAssertFalse(app.buttons["mobile-player-pause"].exists)
    }
}

extension TouchFlowTests {
    func testFuseCompletesAndRestarts() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        app.buttons["mobile-new-timer"].tap()
        app.buttons["mobile-seconds-30"].tap()
        app.buttons["mobile-background"].tap()
        app.buttons["Pumpkin Glow"].firstMatch.tap()
        app.buttons["mobile-start"].tap()
        let clock = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        let zero = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == '0:00'"), object: clock)
        XCTAssertEqual(XCTWaiter.wait(for: [zero], timeout: 36), .completed)
        Thread.sleep(forTimeInterval: 1.6)
        showMenu(app)
        XCTAssertFalse(app.buttons["mobile-player-pause"].exists)
        app.buttons["mobile-player-restart"].tap()
        XCTAssertTrue(clock.label == "0:30" || clock.label.hasPrefix("0:2"), clock.label)
    }
}

extension TouchFlowTests {
    func testFirstRunStartFinishReplay() throws {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let first = app.buttons.matching(identifier: "mobile-preset").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 12))
        XCTAssertTrue(first.label.contains("Balloon Valley"), first.label)
        XCTAssertTrue(first.label.contains("Start"), first.label)
        XCTAssertTrue(app.buttons["mobile-new-timer"].isHittable)
        attachScreen(app, "First launch")

        first.tap()
        let clock = app.descendants(matching: .any)["mobile-readout"].firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 10))
        XCTAssertTrue(clock.label.hasPrefix("0:"), clock.label)
        app.buttons["mobile-player-options"].tap()
        app.buttons["mobile-player-pause"].tap()
        let paused = clock.label
        app.buttons["mobile-player-add"].tap()
        XCTAssertTrue(clock.label.hasPrefix("1:"), clock.label)
        app.buttons["mobile-player-subtract"].tap()
        XCTAssertEqual(clock.label, paused)
        attachScreen(app, "Paused")
        app.buttons["mobile-player-edit"].tap()
        let start = app.buttons["mobile-start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        attachScreen(app, "Timer editor")
        start.tap()
        let resume = app.buttons["mobile-player-pause"]
        XCTAssertTrue(resume.waitForExistence(timeout: 6))
        XCTAssertEqual(resume.label, "Resume")
        XCTAssertEqual(clock.label, paused)
        resume.tap()
        app.buttons["mobile-player-subtract"].tap()
        app.buttons["mobile-player-options"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["mobile-finished"].firstMatch.waitForExistence(timeout: 16))
        attachScreen(app, "Finished")
        app.buttons["mobile-player-restart"].tap()
        XCTAssertTrue(clock.waitForExistence(timeout: 6))
        XCTAssertTrue(clock.label.hasPrefix("0:2") || clock.label == "0:30", clock.label)
    }

    private func attachScreen(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
