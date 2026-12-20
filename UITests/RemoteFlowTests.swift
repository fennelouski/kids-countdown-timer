import XCTest

final class RemoteFlowTests: XCTestCase {
    private let remote = XCUIRemote.shared

    override func setUpWithError() throws { continueAfterFailure = false }

    func testCreateThirteenMinuteTimerPauseAndReturnToLibrary() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        capture("01 editor", app: app)
        activate(app.buttons["minutes-10"], in: app)
        for _ in 0..<3 { activate(app.buttons["plus-one"], in: app) }
        XCTAssertTrue(app.staticTexts["duration-value"].label.contains("13"))
        let field = app.textFields["timer-name"].firstMatch
        activate(field, in: app)
        let label = "Shoes on"
        field.typeText(label)
        remote.press(.menu)
        Thread.sleep(forTimeInterval: 0.65)
        capture("02 named timer and suggested theme", app: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts[label].exists)
        capture("03 full-screen quick timer", app: app)
        let reveal = app.buttons["timer-show-controls"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 8), "Cinema should hide controls during a running timer")
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        capture("03b Metal world with hidden controls", app: app)
        remote.press(.playPause)
        XCTAssertTrue(app.buttons["timer-pause-resume"].waitForExistence(timeout: 4))
        activate(app.buttons["timer-pause-resume"], in: app)
        let value = app.staticTexts["timer-countdown-value"].label
        XCTAssertTrue(app.buttons["timer-pause-resume"].label.contains("Resume"))
        activate(app.buttons["timer-library"], in: app)
        let tile = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        capture("04 saved tile", app: app)
        app.terminate()
        app.launch()
        activate(tile, in: app)
        XCTAssertEqual(app.staticTexts["timer-countdown-value"].label, value)
        capture("04b paused after app relaunch", app: app)
        activate(app.buttons["timer-pause-resume"], in: app)
        XCTAssertTrue(app.buttons["timer-pause-resume"].label.contains("Pause"))
    }

    func testDateCountdownWithExactTime() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["kind-date"], in: app)
        XCTAssertTrue(app.staticTexts["event-date"].waitForExistence(timeout: 5))
        let time = app.buttons["date-hour"]
        let before = time.label
        activate(app.buttons["date-minute-fifteen"], in: app)
        let chosenTime = time.label
        let chosenDate = app.staticTexts["event-date"].label
        XCTAssertFalse(chosenTime.isEmpty)
        XCTAssertNotEqual(chosenTime, before)
        capture("05 date and exact local time", app: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["timer-countdown-date"].firstMatch.waitForExistence(timeout: 8))
        let readout = app.staticTexts["timer-countdown-date"]
        XCTAssertTrue(readout.label.contains(chosenTime), readout.label)
        XCTAssertTrue((readout.value as? String)?.contains("remaining") == true)
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        XCTAssertFalse(app.buttons["timer-restart"].exists)
        XCTAssertFalse(app.staticTexts["My big day"].exists)
        capture("06 full-screen date countdown", app: app)
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(app.staticTexts["Edit countdown"].waitForExistence(timeout: 8))
        XCTAssertEqual(time.label, chosenTime)
        XCTAssertEqual(app.staticTexts["event-date"].label, chosenDate)
        capture("07 edit saved date and time", app: app)
        activate(app.buttons["timer-editor-back"], in: app)
        XCTAssertTrue(app.descendants(matching: .any)["timer-countdown-date"].firstMatch.waitForExistence(timeout: 8))
    }

    func testCoasterLayoutSceneryAndPaintAreIndependentAndPersist() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let field=app.textFields["timer-name"].firstMatch
        activate(field, in: app)
        field.typeText("Roller coaster")
        remote.press(.menu)
        Thread.sleep(forTimeInterval: 0.65)
        activate(app.buttons["ride-settings"], in: app)
        activate(app.buttons["ride-layout-option-cloudFigureEight"], in: app)
        activate(app.buttons["ride-scenery-option-alpine"], in: app)
        activate(app.buttons["ride-paint-option-mint"], in: app)
        let worlds = app.buttons["ride-scenery-shuffle"]
        let colors = app.buttons["ride-paint-shuffle"]
        activate(worlds, in: app)
        activate(colors, in: app)
        XCTAssertEqual(worlds.value as? String, "On")
        XCTAssertEqual(colors.value as? String, "On")
        capture("Independent world and paint changes", app: app)
        activate(app.buttons["ride-settings-done"], in: app)
        let summary = app.staticTexts["ride-settings-summary"]
        XCTAssertEqual(summary.label, "Cloud Figure Eight · Alpine Morning · Mint")
        capture("coaster editor with independent layout scene and paint",app:app)
        activate(app.buttons["timer-save"],in:app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout:10))
        XCTAssertFalse(app.staticTexts["Roller coaster"].exists)
        let edit=app.buttons["timer-edit"]
        if !edit.exists {
            remote.press(.playPause)
        }
        activate(edit,in:app)
        XCTAssertTrue(summary.waitForExistence(timeout: 6))
        XCTAssertEqual(summary.label, "Cloud Figure Eight · Alpine Morning · Mint")
        activate(app.buttons["ride-settings"], in: app)
        XCTAssertEqual(worlds.value as? String, "On")
        XCTAssertEqual(colors.value as? String, "On")
        activate(app.buttons["ride-scenery-option-candy"], in: app)
        XCTAssertEqual(worlds.value as? String, "Off")
        XCTAssertEqual(colors.value as? String, "On")
    }

    func testBehindClockLookIsSelectableAndRetained() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        let nebula = app.buttons["look-clockNebula"].firstMatch
        XCTAssertTrue(app.buttons["look-suggestion"].waitForExistence(timeout: 6))
        capture("Behind The Clock option gallery", app: app)
        activate(nebula, in: app)
        XCTAssertTrue(app.staticTexts["Nebula"].waitForExistence(timeout: 5))
        let motion = app.switches["timer-landscape-motion"]
        activate(motion, in: app)
        XCTAssertEqual(motion.value as? String, "0")
        capture("Behind The Clock selected look", app: app)
        remote.press(.left)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Nebula"].exists)
        capture("Nebula timer", app: app)
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(app.staticTexts["Nebula"].waitForExistence(timeout: 5))
        XCTAssertEqual(motion.value as? String, "0")
        activate(motion, in: app)
        XCTAssertEqual(motion.value as? String, "1")
    }

    func testRemoteCanReachAndSaveLastTrailInCatalog() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        let lastTrail = app.buttons["look-fuseChristmasTree"].firstMatch
        for _ in 0..<14 {
            if lastTrail.exists && lastTrail.isHittable { break }
            remote.press(.down)
        }
        activate(lastTrail, in: app)
        XCTAssertTrue(app.staticTexts["Christmas Tree"].waitForExistence(timeout: 5))
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Christmas Tree"].exists)
        capture("Last fuse look playing without a title", app: app)
    }

    func testSeasonalFuseFinales() {
        for (theme, span) in [("pumpkin", 12), ("candyCane", 60), ("fuseChristmasTree", 180)] {
            let app = XCUIApplication()
            app.launchEnvironment["KIDS_METAL_PREVIEW"] = theme
            app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = String(span)
            app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = String(span - 8)
            app.launchEnvironment["KIDS_METAL_PREVIEW_PROGRESS"] = theme == "candyCane" ? "off" : "on"
            app.launch()
            let digits = app.staticTexts["timer-countdown-value"]
            XCTAssertTrue(digits.waitForExistence(timeout: 5))
            XCTAssertTrue(digits.waitForNonExistence(timeout: 20))
            XCTAssertTrue(app.staticTexts.allElementsBoundByIndex.isEmpty)
            XCTAssertTrue(app.buttons.allElementsBoundByIndex.isEmpty)
            capture(theme + " after fade", app: app)
            app.terminate()
        }
    }

    func testTideReadoutDisappearsWithNoCompletionCaption() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "clockTide"
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "12"
        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = "8"
        app.launchEnvironment["KIDS_METAL_PREVIEW_PROGRESS"] = "off"
        app.launch()
        let countdown = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 8))
        let vanished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: countdown)
        XCTAssertEqual(XCTWaiter.wait(for: [vanished], timeout: 9), .completed)
        XCTAssertTrue(app.staticTexts.allElementsBoundByIndex.isEmpty)
        XCTAssertFalse(app.buttons["timer-library"].exists)
        capture("Tide at zero without added text", app: app)
    }

    func testCoasterFinishWaitsThenShowsOneFocusedStartOverButton() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "coaster"
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "12"
        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = "8"
        app.launchEnvironment["KIDS_METAL_PREVIEW_PROGRESS"] = "off"
        app.launch()
        let countdown = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 8))
        let vanished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: countdown)
        XCTAssertEqual(XCTWaiter.wait(for: [vanished], timeout: 9), .completed)
        let restart = app.buttons["coaster-start-over"]
        // The four-second brake and ten seconds parked must precede the screen.
        XCTAssertFalse(restart.waitForExistence(timeout: 8))
        XCTAssertTrue(restart.waitForExistence(timeout: 55))
        XCTAssertTrue(app.staticTexts["coaster-clock"].exists)
        XCTAssertTrue(app.staticTexts["coaster-date"].exists)
        XCTAssertFalse(countdown.exists)
        XCTAssertEqual(app.buttons.allElementsBoundByIndex.map(\.label), ["Start Over"])
        XCTAssertGreaterThan((restart.frame.midY - app.frame.minY) / app.frame.height, 0.90)
        capture("Coaster finale black restart screen", app: app)
        activate(restart, in: app)
        XCTAssertTrue(countdown.waitForExistence(timeout: 8))
        XCTAssertFalse(restart.exists)
        XCTAssertNotEqual(countdown.label, "0:00")
    }

    private func activate(_ element: XCUIElement, in app: XCUIApplication,
                          file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing \(element.identifier)", file: file, line: line)
        var priorLocation = CGRect.null
        var stuckPresses = 0
        for _ in 0..<24 {
            if element.hasFocus {
                remote.press(.select)
                return
            }
            let current = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
            guard current.exists else { remote.press(.down); continue }
            if current.label == element.label, current.frame.contains(element.frame) {
                remote.press(.select)
                return
            }
            let dx = element.frame.midX - current.frame.midX, dy = element.frame.midY - current.frame.midY
            stuckPresses = current.frame == priorLocation ? stuckPresses + 1 : 0
            priorLocation = current.frame
            // Adjacent columns can have staggered rows. Move horizontally when
            // their focus rectangles overlap instead of bouncing between rows.
            let sameRow = abs(dy) < (current.frame.height + element.frame.height) / 2
            if abs(dx) > 18 && (sameRow || stuckPresses % 3 == 2) { remote.press(dx > 0 ? .right : .left) }
            else if abs(dy) > 26 { remote.press(dy > 0 ? .down : .up) }
            else if abs(dx) > 18 { remote.press(dx > 0 ? .right : .left) }
            else { remote.press(.down) }
        }
        let state = XCTAttachment(string: app.debugDescription); state.lifetime = .keepAlways; add(state)
        XCTFail("Cannot focus \(element.identifier)", file: file, line: line)
    }

    private func capture(_ name: String, app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
