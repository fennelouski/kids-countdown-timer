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
        XCTAssertTrue(app.staticTexts["timer-running-title"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["timer-running-title"].label, label)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].exists)
        capture("03 full-screen quick timer", app: app)
        let reveal = app.buttons["timer-show-controls"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 8), "Cinema should hide controls during a running timer")
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        capture("03b Metal world with hidden controls", app: app)
        remote.press(.playPause)
        XCTAssertTrue(app.buttons["timer-pause-resume"].waitForExistence(timeout: 4))
        activate(app.buttons["timer-pause-resume"], in: app)
        let value = app.staticTexts["timer-countdown-value"].label
        XCTAssertTrue(app.staticTexts["PAUSED"].exists)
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
        XCTAssertFalse(app.staticTexts["PAUSED"].exists)
    }

    func testDateCountdownWithExactTime() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["kind-date"], in: app)
        XCTAssertTrue(app.staticTexts["event-date"].waitForExistence(timeout: 5))
        activate(app.buttons["date-minute-fifteen"], in: app)
        capture("05 date and exact local time", app: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-running-title"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["timer-running-title"].label, "My big day")
        XCTAssertTrue(app.descendants(matching: .any)["timer-countdown-date"].firstMatch.exists)
        capture("06 full-screen date countdown", app: app)
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(app.staticTexts["Edit countdown"].waitForExistence(timeout: 8))
        capture("07 edit saved date and time", app: app)
        activate(app.buttons["timer-editor-back"], in: app)
        XCTAssertTrue(app.staticTexts["timer-running-title"].waitForExistence(timeout: 8))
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
        activate(app.buttons["ride-settings-done"], in: app)
        let summary = app.staticTexts["ride-settings-summary"]
        XCTAssertEqual(summary.label, "Cloud Figure Eight · Alpine Morning · Mint")
        capture("coaster editor with independent layout scene and paint",app:app)
        activate(app.buttons["timer-save"],in:app)
        XCTAssertTrue(app.staticTexts["timer-running-title"].waitForExistence(timeout:10))
        XCTAssertEqual(app.staticTexts["timer-running-title"].label,"Roller coaster")
        let edit=app.buttons["timer-edit"]
        if !edit.exists {
            remote.press(.playPause)
        }
        activate(edit,in:app)
        XCTAssertTrue(summary.waitForExistence(timeout: 6))
        XCTAssertEqual(summary.label, "Cloud Figure Eight · Alpine Morning · Mint")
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
            if abs(dx) > 18 && stuckPresses % 3 == 2 { remote.press(dx > 0 ? .right : .left) }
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
