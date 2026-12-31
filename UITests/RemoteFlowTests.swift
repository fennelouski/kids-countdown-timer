import XCTest
import UIKit

final class RemoteFlowTests: XCTestCase {
    private let remote = XCUIRemote.shared

    override func setUpWithError() throws { continueAfterFailure = false }

    func testPlayPauseRunsDateShowWithoutPausingTheClock() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "clockValley"
        app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "3"
        app.launchEnvironment["KIDS_DATE_PREVIEW_NAME"] = "Summer Vacation"
        app.launch()
        let readout = app.staticTexts["timer-countdown-date"]
        let show = app.buttons["timer-light-show"]
        XCTAssertTrue(readout.waitForExistence(timeout: 10))
        let deadline = readout.label
        let remaining = readout.value as? String
        remote.press(.playPause)
        Thread.sleep(forTimeInterval: 1.25)
        capture("Fireworks over a date timer", app: app)
        XCTAssertFalse(app.buttons["timer-edit"].exists)
        XCTAssertNotEqual(readout.value as? String, remaining)
        remote.press(.select)
        XCTAssertTrue(show.waitForExistence(timeout: 4))
        XCTAssertEqual(show.value as? String, "On")
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        remote.press(.playPause)
        XCTAssertTrue(show.waitForNonExistence(timeout: 3))
        capture("Last fireworks settling", app: app)
        Thread.sleep(forTimeInterval: 3.5)
        capture("Back to the landscape", app: app)
        remote.press(.select)
        XCTAssertTrue(show.waitForExistence(timeout: 4))
        XCTAssertEqual(show.value as? String, "Off")
        XCTAssertEqual(readout.label, deadline)
    }

    func testNewYearFireworksFinishAtZeroAndCanBeSkippedWithRemote() {
        let app=XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"]="new-year"
        app.launchEnvironment["KIDS_NEWYEAR_QA_SECONDS"]="9"
        app.launchEnvironment["KIDS_NEWYEAR_QA_CIVIL"]="1"
        app.launchEnvironment["KIDS_NEWYEAR_QA_ZONE"]="Europe/Amsterdam"
        app.launch()
        let readout=app.descendants(matching:.any)["timer-countdown-date"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout:8))
        remote.press(.playPause)
        Thread.sleep(forTimeInterval: 1.25)
        capture("Manual fireworks before midnight", app: app)
        let skip=app.buttons["new-year-skip-celebration"]
        XCTAssertTrue(skip.waitForExistence(timeout:15))
        XCTAssertTrue(readout.label.contains("Happy New Year"),readout.label)
        XCTAssertTrue(skip.hasFocus,"Done must be directly focusable at midnight")
        capture("New Year completed; skip control",app:app)
        remote.press(.select)
        XCTAssertTrue(app.buttons["coaster-start-over"].waitForExistence(timeout:8))
        XCTAssertFalse(skip.exists)
    }

    func testEditorPreviewIsFrozenUntilExplicitSave() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let preview = app.descendants(matching: .any)["timer-stage"].firstMatch
        let player = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(preview.waitForExistence(timeout: 6))
        XCTAssertTrue((preview.value as? String)?.contains("10:00") == true)
        Thread.sleep(forTimeInterval: 1)
        capture("New timer", app: app)
        activate(app.buttons["seconds-30"], in: app)
        activate(app.buttons["timer-text-size"], in: app)
        activate(app.buttons["size-200"], in: app)
        XCTAssertTrue(preview.waitForExistence(timeout: 6))
        let value = preview.value as? String
        XCTAssertTrue(value?.contains("0:30") == true, value ?? "missing time")
        XCTAssertTrue(value?.contains("2×") == true)
        Thread.sleep(forTimeInterval: 2.2)
        XCTAssertEqual(preview.value as? String, value)
        XCTAssertFalse(player.exists)
        capture("Half minute at double size", app: app)
        activate(app.buttons["kind-date"], in: app)
        let dateValue = preview.value as? String
        activate(app.buttons["date-week"], in: app)
        XCTAssertNotEqual(dateValue, preview.value as? String)
        capture("Date preview", app: app)
        remote.press(.menu)
        XCTAssertTrue(app.buttons["timer-add"].waitForExistence(timeout: 6))
        XCTAssertFalse(player.exists)
    }

    func testCountdownTextSize() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let size = app.buttons["timer-text-size"]
        activate(size, in: app)
        XCTAssertTrue(app.buttons["size-100"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["size-100"].isSelected)
        for value in [50, 100, 200, 400, 800] { XCTAssertTrue(app.buttons["size-\(value)"].exists) }
        Thread.sleep(forTimeInterval: 1)
        capture("Sizes", app: app)
        activate(app.buttons["size-800"], in: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1)
        capture("Large", app: app)
        remote.press(.select)
        remote.press(.down)
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(size.waitForExistence(timeout: 6))
        XCTAssertTrue(size.label.contains("8×"), size.label)
        activate(app.buttons["kind-date"], in: app)
        activate(size, in: app)
        XCTAssertTrue(app.buttons["size-800"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["size-800"].isSelected)
        Thread.sleep(forTimeInterval: 1)
        capture("DateSizes", app: app)
        activate(app.buttons["size-400"], in: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-date"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1)
        capture("DateLarge", app: app)
    }

    func testMaximumDurationAtEightTimes() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let field = app.textFields["timer-description"].firstMatch
        activate(field, in: app)
        field.typeText("999999 minutes")
        remote.press(.menu)
        let plus = app.buttons["plus-one"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        XCTAssertFalse(plus.isEnabled)
        XCTAssertFalse(app.buttons["plus-ten"].isEnabled)
        activate(app.buttons["timer-text-size"], in: app)
        activate(app.buttons["size-800"], in: app)
        activate(app.buttons["timer-save"], in: app)
        let readout = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(readout.waitForExistence(timeout: 10))
        XCTAssertTrue(readout.label.hasPrefix("16666:"), readout.label)
        XCTAssertEqual(readout.label.split(separator: ":").count, 3)
        capture("999999 minutes at 8x", app: app)
    }

    func testThirtySecondPreset() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["seconds-30"], in: app)
        let duration = app.staticTexts["duration-value"]
        XCTAssertEqual(duration.label, "30 seconds")
        capture("Half minute editor", app: app)
        activate(app.buttons["plus-one"], in: app)
        XCTAssertTrue(duration.label.contains("30 seconds"))
        activate(app.buttons["minus-one"], in: app)
        XCTAssertEqual(duration.label, "30 seconds")
        activate(app.buttons["timer-save"], in: app)
        let time = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(time.waitForExistence(timeout: 8))
        XCTAssertTrue(time.label.hasPrefix("0:2") || time.label == "0:30", time.label)
        remote.press(.playPause)
        activate(app.buttons["timer-restart"], in: app)
        XCTAssertTrue(time.label.hasPrefix("0:2") || time.label == "0:30", time.label)
    }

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
        XCTAssertFalse(app.buttons["timer-show-controls"].exists)
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        capture("03b Metal world with hidden controls", app: app)
        remote.press(.playPause)
        XCTAssertTrue(app.buttons["timer-pause-resume"].waitForExistence(timeout: 4))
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
        XCTAssertFalse(app.buttons["timer-restart"].exists)
        remote.press(.select)
        remote.press(.down)
        activate(app.buttons["timer-pause-resume"], in: app)
        XCTAssertTrue(app.buttons["timer-pause-resume"].label.contains("Pause"))
    }

    func testDateLandscapeSurvivesRelaunch() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["kind-date"], in: app)
        let date = app.staticTexts["event-date"]
        let time = app.buttons["date-hour"]
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        let initialDate = date.label, initialTime = time.label
        activate(app.buttons["date-week"], in: app)
        activate(app.buttons["date-minute-fifteen"], in: app)
        let chosenDate = date.label, chosenTime = time.label
        XCTAssertNotEqual(chosenDate, initialDate)
        XCTAssertNotEqual(chosenTime, initialTime)
        activate(app.buttons["timer-category"], in: app)
        activate(app.buttons["background-landscapes"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        activate(app.buttons["look-clockValley"], in: app)
        XCTAssertTrue(app.staticTexts["Valley"].waitForExistence(timeout: 5))
        XCTAssertEqual(date.label, chosenDate)
        XCTAssertEqual(time.label, chosenTime)
        XCTAssertEqual(app.descendants(matching: .any)["timer-landscape-motion"].firstMatch.value as? String, "1")
        capture("Date target and Valley", app: app)
        activate(app.buttons["timer-save"], in: app)
        let readout = app.staticTexts["timer-countdown-date"]
        XCTAssertTrue(readout.waitForExistence(timeout: 8))
        let deadline = readout.label
        XCTAssertTrue(deadline.contains(chosenTime))
        XCTAssertTrue((readout.value as? String)?.contains("remaining") == true)
        capture("Date first playback", app: app)
        app.terminate()
        app.launch()
        let cards = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Valley"))
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(cards.count, 1)
        capture("Date library after relaunch", app: app)
        activate(cards.firstMatch, in: app)
        XCTAssertTrue(readout.waitForExistence(timeout: 8))
        XCTAssertEqual(readout.label, deadline)
        let remaining = readout.value as? String
        Thread.sleep(forTimeInterval: 2)
        XCTAssertNotEqual(readout.value as? String, remaining)
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        capture("Date restored playback", app: app)
        if !app.buttons["timer-edit"].exists { remote.press(.select) }
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(date.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["kind-date"].isSelected)
        XCTAssertEqual(date.label, chosenDate)
        XCTAssertEqual(time.label, chosenTime)
        XCTAssertTrue(app.staticTexts["Valley"].exists)
        XCTAssertEqual(app.descendants(matching: .any)["timer-landscape-motion"].firstMatch.value as? String, "1")
        capture("Date restored editor", app: app)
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
        remote.press(.select)
        remote.press(.down)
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
        XCTAssertTrue(app.buttons["ride-speed-100"].isSelected)
        activate(app.buttons["ride-speed-50"], in: app)
        XCTAssertTrue(app.buttons["ride-speed-50"].isSelected)
        // tvOS can omit the focused 1× button from accessibility focus queries.
        // Traverse the row with the remote and assert the actual selection.
        for percent in [75, 100, 125, 150] {
            remote.press(.right)
            remote.press(.select)
            XCTAssertTrue(app.buttons["ride-speed-\(percent)"].isSelected)
        }
        remote.press(.left)
        remote.press(.select)
        XCTAssertTrue(app.buttons["ride-speed-125"].isSelected)
        for count in [0, 2, 8, 4] {
            let option = app.buttons["ride-inversions-\(count)"]
            activate(option, in: app)
            XCTAssertTrue(option.isSelected)
        }
        capture("Ride inversion choices", app: app)
        let holiday = app.buttons["ride-scenery-option-christmas"]
        activate(holiday, in: app)
        XCTAssertTrue(holiday.isSelected)
        capture("Christmas coaster selected", app: app)
        activate(app.buttons["ride-scenery-option-alpine"], in: app)
        activate(app.buttons["ride-paint-option-mint"], in: app)
        for pack in ["frost", "glaze", "wood", "alloy", "original", "wood"] {
            let button = app.buttons["ride-texture-option-" + pack]
            activate(button, in: app)
            XCTAssertTrue(button.isSelected, pack)
        }
        capture("Storybook Wood selected", app: app)
        let worlds = app.buttons["ride-scenery-shuffle"]
        let colors = app.buttons["ride-paint-shuffle"]
        activate(worlds, in: app)
        activate(colors, in: app)
        XCTAssertEqual(worlds.value as? String, "On")
        XCTAssertEqual(colors.value as? String, "On")
        capture("Independent world and paint changes", app: app)
        // Navigate through compact rows without relying on an intermediate
        // accessibility snapshot during the tvOS focus animation.
        for _ in 0..<6 { remote.press(.up) }
        remote.press(.right)
        activate(app.buttons["ride-settings-done"], in: app)
        let summary = app.staticTexts["ride-settings-summary"]
        XCTAssertEqual(summary.label, "Cloud Figure Eight · Alpine Morning · Mint")
        capture("coaster editor with independent layout scene and paint",app:app)
        activate(app.buttons["timer-save"],in:app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout:10))
        XCTAssertFalse(app.staticTexts["Roller coaster"].exists)
        app.terminate()
        app.launch()
        activate(app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Roller coaster")).firstMatch, in: app)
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
        XCTAssertTrue(app.buttons["ride-texture-option-wood"].isSelected)
        XCTAssertTrue(app.buttons["ride-speed-125"].isSelected)
        XCTAssertTrue(app.buttons["ride-inversions-4"].isSelected)
        capture("Texture restored after relaunch", app: app)
        activate(app.buttons["ride-scenery-option-candy"], in: app)
        XCTAssertTrue(app.buttons["ride-texture-option-wood"].isSelected)
        XCTAssertEqual(worlds.value as? String, "Off")
        XCTAssertEqual(colors.value as? String, "On")
    }

    func testBehindClockLookIsSelectableAndRetained() {
        checkLandscapeSelection(id: "clockNebula", title: "Nebula")
    }

    func testSolsticeIsSelectableAndRetained() {
        checkLandscapeSelection(id: "clockSolstice", title: "Solstice")
    }

    func testValleyPlayback() { checkLandscapeSelection(id: "clockValley", title: "Valley", animate: true) }
    func testAtollsPlayback() { checkLandscapeSelection(id: "clockAtolls", title: "Atolls", animate: true) }
    func testGlacierPlayback() { checkLandscapeSelection(id: "clockGlacier", title: "Glacier", animate: true) }

    private func checkLandscapeSelection(id: String, title: String, animate: Bool = false) {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-category"], in: app)
        activate(app.buttons["background-landscapes"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        let look = app.buttons["look-" + id].firstMatch
        XCTAssertTrue(app.buttons["look-cancel"].waitForExistence(timeout: 6))
        capture("Scenery option gallery", app: app)
        activate(look, in: app)
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        let motion = app.descendants(matching: .any)["timer-landscape-motion"].firstMatch
        if !animate {
            activate(motion, in: app)
            remote.press(.left)
        }
        XCTAssertEqual(motion.value as? String, animate ? "1" : "0")
        capture("Scenery selected look", app: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts[title].exists)
        if animate {
            XCTAssertFalse(app.buttons["timer-edit"].exists)
            capture(title + " running", app: app)
            Thread.sleep(forTimeInterval: 1.8)
            capture(title + " later", app: app)
            remote.press(.playPause)
        } else {
            capture(title + " timer", app: app)
            remote.press(.select)
        }
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5))
        XCTAssertEqual(motion.value as? String, animate ? "1" : "0")
        activate(motion, in: app)
        XCTAssertEqual(motion.value as? String, animate ? "0" : "1")
    }

    func testTrailPickerAndRestart() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-category"], in: app)
        activate(app.buttons["background-trails"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        XCTAssertTrue(app.buttons["look-cancel"].waitForExistence(timeout: 5))
        let target = app.buttons["look-fuseTreasureChest"].firstMatch
        let choices = app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'look-fuse' OR identifier IN %@", ["look-pumpkin", "look-candyCane", "look-lantern"]))
        var seen = Set<String>()
        for _ in 0..<15 {
            seen.formUnion(choices.allElementsBoundByIndex.map(\.identifier))
            if seen.count == 32 && target.exists && target.isHittable { break }
            remote.press(.down)
        }
        print("Trail choices " + seen.sorted().joined(separator: ","))
        XCTAssertEqual(seen.count, 32)
        capture("Trail choices", app: app)
        activate(target, in: app)
        XCTAssertTrue(app.staticTexts["Treasure Chest"].waitForExistence(timeout: 5))
        activate(app.buttons["timer-save"], in: app)
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        let pause = app.buttons["timer-pause-resume"]
        let restart = app.buttons["timer-restart"]
        for cycle in 1...2 {
            XCTAssertFalse(restart.exists)
            remote.press(.playPause)
            let paused = digits.label
            XCTAssertTrue(pause.label.contains("Resume"))
            activate(restart, in: app)
            XCTAssertFalse(pause.exists)
            XCTAssertNotEqual(digits.label, paused)
            capture("Treasure restart \(cycle)", app: app)
        }
        remote.press(.select)
        activate(app.buttons["timer-edit"], in: app)
        XCTAssertTrue(app.staticTexts["Treasure Chest"].waitForExistence(timeout: 5))
    }

    func testRemoteCanReachAndSaveLastTrailInCatalog() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-category"], in: app)
        activate(app.buttons["background-trails"], in: app)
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
        checkSeasonalFinales([("pumpkin", 12), ("candyCane", 60), ("fuseChristmasTree", 180)])
    }

    func testSantaFinale() { checkSeasonalFinales([("fuseSantaSleigh", 45)]) }
    func testEasterFinale() { checkSeasonalFinales([("fuseSpringEggs", 90)]) }

    private func checkSeasonalFinales(_ examples: [(String, Int)]) {
        for (theme, span) in examples {
            let app = XCUIApplication()
            app.launchEnvironment["KIDS_METAL_PREVIEW"] = theme
            app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = String(span)
            app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = String(span - 8)
            app.launchEnvironment["KIDS_METAL_PREVIEW_PROGRESS"] = ["candyCane", "fuseSpringEggs"].contains(theme) ? "off" : "on"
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

    func testIllustratedFinish() { checkFinish("clockBalloonValley") }
    func testBuilderFinish() { checkFinish("webSling") }
    func testFuseFinish() { checkFinish("fusePinata") }

    private func checkFinish(_ theme: String) {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = theme
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "12"
        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = theme == "webSling" ? "25" : "7"
        app.launch()
        let countdown = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 6))
        let restart = app.buttons["coaster-start-over"]
        XCTAssertFalse(restart.waitForExistence(timeout: 6))
        guard restart.waitForExistence(timeout: theme == "webSling" ? 24 : 14) else { return XCTFail("Missing end screen") }
        let clock = app.staticTexts["coaster-clock"]
        let date = app.staticTexts["coaster-date"]
        XCTAssertLessThan(clock.frame.midX, app.frame.midX)
        XCTAssertGreaterThan(date.frame.midX, app.frame.midX)
        XCTAssertLessThan(max(clock.frame.midY, date.frame.midY), app.frame.height * 0.2)
        XCTAssertTrue(date.label.contains(Date.now.formatted(.dateTime.year())))
        XCTAssertEqual(app.buttons.count, 1)
        XCTAssertEqual(restart.frame.midX, app.frame.midX, accuracy: 5)
        XCTAssertGreaterThan(restart.frame.midY, app.frame.height * 0.9)
        let previous = clock.label
        Thread.sleep(forTimeInterval: 1.3)
        XCTAssertNotEqual(clock.label, previous)
        capture("Timer end " + theme, app: app)
        activate(restart, in: app)
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        XCTAssertFalse(restart.exists)
    }

    func testCoasterFinishWaitsThenShowsOneFocusedStartOverButton() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "coaster"
        app.launchEnvironment["KIDS_METAL_RIDE_LAYOUT"] = "ridgeRunner"
        app.launchEnvironment["KIDS_METAL_RIDE_SCENERY"] = "alpine"
        app.launchEnvironment["KIDS_METAL_RIDE_TEXTURE"] = "frost"
        app.launchEnvironment["KIDS_METAL_RIDE_SEED"] = "992"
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

    // Exercise the same sequence of directional presses as a physical remote.
    private func chooseMenuItem(at index: Int) {
        Thread.sleep(forTimeInterval: 0.55)
        for _ in 0..<index { remote.press(.down) }
        remote.press(.select)
        Thread.sleep(forTimeInterval: 0.55)
    }

    private func activate(_ element: XCUIElement, in app: XCUIApplication,
                          file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 8), "Missing \(element.identifier)", file: file, line: line)
        var priorLocation = CGRect.null
        var stuckPresses = 0
        for _ in 0..<24 {
            if element.hasFocus {
                if element.identifier == "timer-name" { capture("Name field focus", app: app) }
                remote.press(.select)
                return
            }
            let current = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
            guard current.exists else { remote.press(.down); continue }
            if current.label == "Hide controls" {
                remote.press(.down)
                continue
            }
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

extension RemoteFlowTests {
    func testFirstLaunchPlayPauseAndPresetShortcut() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let cleanup = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        XCTAssertTrue(cleanup.waitForExistence(timeout: 8))
        XCTAssertTrue(cleanup.hasFocus)
        remote.press(.select)
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        remote.press(.down)
        let pause = app.buttons["timer-pause-resume"]
        XCTAssertTrue(pause.waitForExistence(timeout: 4))
        XCTAssertTrue(pause.hasFocus)
        remote.press(.select)
        let remaining = digits.label
        remote.press(.menu)
        XCTAssertTrue(app.descendants(matching: .any)["timer-paused-status"].firstMatch.waitForExistence(timeout: 4))
        remote.press(.menu)
        XCTAssertTrue(cleanup.waitForExistence(timeout: 5))
        XCTAssertTrue(cleanup.hasFocus)
        XCTAssertTrue(cleanup.label.contains("Paused"))
        XCTAssertTrue(cleanup.label.contains(remaining))
        capture("Resume from library", app: app)

        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["minutes-5"], in: app)
        capture("Quick start editor", app: app)
        remote.press(.playPause)
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        XCTAssertTrue(["5:00", "4:59", "4:58"].contains(digits.label), digits.label)
    }

    func testPictureInPictureFromRemoteWhenSupported() throws {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let cleanup = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        activate(cleanup, in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        remote.press(.select)
        XCTAssertTrue(app.buttons["timer-edit"].waitForExistence(timeout: 3))
        let control = app.buttons["timer-picture"]
        capture("Picture controls", app: app)
        try XCTSkipUnless(control.exists, "System Picture in Picture unavailable on this runtime")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 3), .completed)
        activate(control, in: app)
        let active = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == 'On'"), object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: 4), .completed)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "System picture"
        shot.lifetime = .keepAlways
        add(shot)
        if control.exists, control.value as? String == "On" { activate(control, in: app) }
    }

    func testStarterRemoteControlsAndBack() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let cleanup = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        XCTAssertTrue(cleanup.waitForExistence(timeout: 8))
        capture("Starter timers", app: app)
        activate(cleanup, in: app)
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        let edit = app.buttons["timer-edit"]
        XCTAssertFalse(edit.exists)
        XCTAssertFalse(app.buttons["timer-show-controls"].exists)
        capture("Clean playback", app: app)
        remote.press(.select)
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["timer-hide-controls"].exists)
        XCTAssertFalse(app.buttons["Remove timer"].exists)
        XCTAssertTrue(app.buttons["timer-pause-resume"].label.contains("Pause"))
        capture("Select menu", app: app)
        remote.press(.select)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertTrue(digits.exists)
        remote.press(.playPause)
        let pause = app.buttons["timer-pause-resume"]
        XCTAssertTrue(pause.waitForExistence(timeout: 3))
        XCTAssertTrue(pause.label.contains("Resume"))
        let before = digits.label
        remote.press(.left)
        XCTAssertNotEqual(digits.label, before)
        remote.press(.right)
        XCTAssertEqual(digits.label, before)
        for _ in 0..<5 { remote.press(.right) }
        XCTAssertEqual(digits.label, "0:10")
        capture("Paused and clamped", app: app)
        remote.press(.playPause)
        XCTAssertTrue(pause.label.contains("Pause"))
        Thread.sleep(forTimeInterval: 6.3)
        capture("Final seconds", app: app)
        remote.press(.playPause)
        remote.press(.down)
        remote.press(.down)
        XCTAssertTrue(app.buttons["timer-restart"].hasFocus)
        remote.press(.select)
        XCTAssertFalse(edit.exists)
        XCTAssertTrue(["5:00","4:59","4:58"].contains(digits.label))
        remote.press(.menu)
        XCTAssertTrue(cleanup.waitForExistence(timeout: 4))
    }
}

extension RemoteFlowTests {
    func testHoldReorderEditAndDelete() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        func hold() {
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            for _ in 0..<6 {
                if card.hasFocus { break }
                let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true")).firstMatch
                guard focused.exists else { remote.press(.right); continue }
                if abs(focused.frame.midY - card.frame.midY) > 100 {
                    remote.press(focused.frame.midY > card.frame.midY ? .up : .down)
                } else {
                    remote.press(focused.frame.midX > card.frame.midX ? .left : .right)
                }
            }
            XCTAssertTrue(card.hasFocus)
            remote.press(.select, forDuration: 1.1)
            XCTAssertTrue(app.buttons["Reorder"].waitForExistence(timeout: 3))
            capture("Timer actions", app: app)
        }
        capture("Updated library", app: app)
        hold()
        chooseMenuItem(at: 1) // Reorder
        capture("Choose position", app: app)
        activate(app.buttons["move-to-1"], in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(card.waitForExistence(timeout: 6))
        XCTAssertGreaterThan(card.frame.midX, app.frame.width * 0.6)
        hold()
        chooseMenuItem(at: 0) // Edit
        XCTAssertTrue(app.staticTexts["Edit countdown"].waitForExistence(timeout: 5))
        remote.press(.menu)
        hold()
        chooseMenuItem(at: 2) // Delete
        activate(app.buttons["Delete timer"], in: app)
        XCTAssertTrue(card.waitForNonExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["timer-add"].waitForExistence(timeout: 5))
        XCTAssertFalse(card.exists)
    }

    func testAutomaticTitleAndCategory() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let name = app.staticTexts["timer-title-preview"]
        XCTAssertTrue(name.waitForExistence(timeout: 6))
        XCTAssertTrue(name.label.contains("10 min"))
        activate(app.buttons["minutes-15"], in: app)
        XCTAssertTrue(name.label.contains("15 min"))
        activate(app.buttons["timer-category"], in: app)
        capture("Background categories", app: app)
        activate(app.buttons["background-trails"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        activate(app.buttons["look-lantern"], in: app)
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.label.contains("Lantern Trail"))
        capture("Automatic title", app: app)
        let field = app.textFields["timer-name"]
        activate(field, in: app)
        field.typeText("Story time")
        remote.press(.menu)
        activate(app.buttons["minutes-20"], in: app)
        XCTAssertEqual(name.label, "Story time")
        activate(field, in: app)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10))
        remote.press(.menu)
        XCTAssertTrue(name.label.contains("20 min"))
        XCTAssertTrue(name.label.contains("Lantern Trail"))
    }
}

extension RemoteFlowTests {
    func testDescribeBedtimeTimer() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let add = app.buttons["timer-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 2)
        capture("Timer stills", app: app)
        activate(add, in: app)
        let field = app.textFields["timer-description"].firstMatch
        activate(field, in: app)
        field.typeText("18-minute bedtime timer")
        remote.press(.menu)
        Thread.sleep(forTimeInterval: 0.65)
        if field.hasFocus { remote.press(.down) }
        let suggested = app.buttons["timer-theme"]
        let ready = NSPredicate(format: "label CONTAINS 'Goodnight Castle'")
        let expectation = XCTNSPredicateExpectation(predicate: ready, object: suggested)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 11), .completed)
        capture("Bedtime description", app: app)
        XCTAssertTrue(app.staticTexts["duration-value"].label.contains("18"))
        XCTAssertEqual(app.staticTexts["timer-title-preview"].label, "Bedtime")
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
    }
}


extension RemoteFlowTests {
    func testSelectOnReopenedPauseAndDate() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let cleanup = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        let edit = app.buttons["timer-edit"]
        activate(cleanup, in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 5))
        let digits = app.staticTexts["timer-countdown-value"]
        remote.press(.select)
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        remote.press(.menu)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertTrue(digits.exists)
        remote.press(.playPause)
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        let paused = digits.label
        remote.press(.down)
        XCTAssertTrue(app.buttons["timer-pause-resume"].hasFocus)
        remote.press(.menu)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertEqual(digits.label, paused)
        remote.press(.menu)
        XCTAssertTrue(cleanup.waitForExistence(timeout: 4))
        activate(cleanup, in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 5))
        XCTAssertFalse(edit.exists)
        remote.press(.select)
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["timer-pause-resume"].label.contains("Resume"))
        remote.press(.select)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        remote.press(.menu)
        let dateCard = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Upcoming'")).firstMatch
        activate(dateCard, in: app)
        // The next date may be NYE, which groups its animated digits.
        let readout = app.descendants(matching: .any)["timer-countdown-date"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        XCTAssertFalse(edit.exists)
        remote.press(.select)
        XCTAssertTrue(edit.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["timer-pause-resume"].exists)
        XCTAssertTrue(app.buttons["timer-light-show"].exists)
        XCTAssertFalse(app.buttons["Remove timer"].exists)
        remote.press(.menu)
        XCTAssertTrue(edit.waitForNonExistence(timeout: 3))
        XCTAssertTrue(readout.exists)
        remote.press(.menu)
        XCTAssertTrue(dateCard.waitForExistence(timeout: 4))
    }
}

extension RemoteFlowTests {
    func testIllustratedDateHasNoFuse() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let add = app.buttons["timer-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1.4)
        capture("Calendar cards", app: app)
        activate(add, in: app)
        activate(app.buttons["kind-date"], in: app)
        activate(app.buttons["timer-event"], in: app)
        chooseMenuItem(at: 1)
        XCTAssertTrue(app.buttons["timer-category"].label.contains("Illustrations"))
        XCTAssertFalse(app.buttons["timer-fuse-material"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["timer-fuse-sound"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["timer-show-progress"].exists)
        capture("Christmas editor", app: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-date"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.descendants(matching: .any)["timer-edge-progress"].exists)
        XCTAssertEqual(app.staticTexts["timer-event-name"].label, "Christmas Day")
        capture("Christmas", app: app)
        Thread.sleep(forTimeInterval: 2)
        capture("Christmas later", app: app)
        remote.press(.menu)
        XCTAssertTrue(add.waitForExistence(timeout: 5))
    }
}

extension RemoteFlowTests {
    func testEventTitleOnDatePlayback() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "10"
        for (theme, title) in [("fuseDisco", "New Year’s Eve"), ("clockValley", "First Day of Spring")] {
            app.launchEnvironment["KIDS_METAL_PREVIEW"] = theme
            app.launchEnvironment["KIDS_DATE_PREVIEW_NAME"] = title
            app.launch()
            let name = app.staticTexts["timer-event-name"]
            XCTAssertTrue(name.waitForExistence(timeout: 8))
            XCTAssertEqual(name.label, title)
            XCTAssertTrue(app.frame.contains(name.frame))
            XCTAssertFalse(name.frame.intersects(app.staticTexts["timer-countdown-date"].frame))
            capture(theme + " event", app: app)
            app.terminate()
        }
    }

    func testDateColumnsStayAlignedAcrossDigitChange() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "fuseChristmasTree"
        app.launchEnvironment["KIDS_DATE_PREVIEW_NAME"] = "Christmas Day"
        app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "3"
        app.launchEnvironment["KIDS_DATE_PREVIEW_TIME"] = String(7 * 3600 + 6 * 60 + 17)
        app.launch()
        let clock = app.staticTexts["timer-countdown-date"]
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        let before = clock.frame
        capture("Christmas spacing", app: app)
        let single = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value MATCHES %@", ".*, [2-9] seconds remaining"), object: clock)
        XCTAssertEqual(XCTWaiter.wait(for: [single], timeout: 12), .completed)
        capture("Christmas single digits", app: app)
        // The accessibility frame hugs the visible glyphs. Its right edge
        // contracts with seconds, but the unchanged days must stay put.
        XCTAssertEqual(clock.frame.minX, before.minX, accuracy: 1)
        XCTAssertEqual(clock.frame.midY, before.midY, accuracy: 1)
        XCTAssertTrue(app.frame.contains(clock.frame))
    }

    func testWideIllustratedDate() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "fuseChristmasTree"
        app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "365"
        app.launch()
        let clock = app.staticTexts["timer-countdown-date"]
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        let start = clock.value as? String
        XCTAssertTrue(start?.contains("365") == true)
        capture("Wide start", app: app)
        Thread.sleep(forTimeInterval: 7)
        capture("Wide end", app: app)
        XCTAssertNotEqual(clock.value as? String, start)
        XCTAssertTrue(app.frame.contains(clock.frame))
    }
}

extension RemoteFlowTests {
    func testBedtimeStarterAndQuietFinish() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let bed = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Get Ready for Bed'")).firstMatch
        activate(bed, in: app)
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        XCTAssertTrue(digits.label.hasPrefix("19:") || digits.label == "20:00")
        capture("Bedtime start", app: app)
        app.terminate()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "goodnight"
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "1200"
        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = "547"
        app.launch()
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        capture("Bedtime middle", app: app)
        Thread.sleep(forTimeInterval: 9)
        capture("Bedtime later", app: app)
        app.terminate()
        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = "1192"
        app.launch()
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        capture("Bedtime ending", app: app)
        XCTAssertTrue(digits.waitForNonExistence(timeout: 12))
        capture("Bedtime resting", app: app)
    }
}

extension RemoteFlowTests {
    func testSpringMeadowDatePlayback() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "clockValley"
        app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "71"
        app.launch()
        let date = app.staticTexts["timer-countdown-date"]
        XCTAssertTrue(date.waitForExistence(timeout: 8))
        let first = date.value as? String
        Thread.sleep(forTimeInterval: 1.5)
        capture("Spring start", app: app)
        Thread.sleep(forTimeInterval: 10)
        capture("Spring end", app: app)
        XCTAssertNotEqual(date.value as? String, first)
        XCTAssertFalse(app.buttons["timer-edit"].exists)
    }
}

extension RemoteFlowTests {
    func testWidescreenTimerCards() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let cleanup = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        let random = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Random'")).firstMatch
        XCTAssertTrue(cleanup.waitForExistence(timeout: 8))
        XCTAssertTrue(random.waitForExistence(timeout: 4))
        for tile in [cleanup, random, app.buttons["timer-add"]] {
            XCTAssertEqual(tile.frame.width / tile.frame.height, 16.0 / 9.0, accuracy: 0.03)
        }
        Thread.sleep(forTimeInterval: 1.2)
        capture("Cards start", app: app)
        let initial = random.frame
        Thread.sleep(forTimeInterval: 5)
        capture("Cards second", app: app)
        XCTAssertEqual(random.frame, initial)
        Thread.sleep(forTimeInterval: 5)
        capture("Cards end", app: app)
        activate(random, in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        remote.press(.menu)
        XCTAssertTrue(random.waitForExistence(timeout: 4))
    }
}

extension RemoteFlowTests {
    func testCastleStory() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "1200"
        for (theme, offset, name) in [("goodnight", 4, "Castle opening"), ("clockMoonCastle", 752, "Castle start"),
                                      ("goodnight", 1171, "Castle sleep"), ("clockCoralGarden", 25, "Reef")] {
            app.launchEnvironment["KIDS_METAL_PREVIEW"] = theme
            app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = String(offset)
            app.launch()
            XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
            capture(name, app: app)
            if name == "Castle start" {
                Thread.sleep(forTimeInterval: 10)
                capture("Castle end", app: app)
            }
            app.terminate()
        }
    }
}

extension RemoteFlowTests {
    func testStoreLibrary() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment["KIDS_STORE_LIBRARY"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Reading time'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["timer-add"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        capture("StoreLibrary", app: app)
        app.terminate()
        activatePrivacy(app)
    }

    func testPrivacyAndCreditsTVPresentation() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-privacy"], in: app)
        let done = app.buttons["privacy-done"]
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["privacy-title"].exists)
        XCTAssertTrue(app.staticTexts["privacy-contact"].exists)
        XCTAssertTrue(app.staticTexts["privacy-credits"].exists)
        XCTAssertTrue(done.hasFocus)
        capture("Privacy and credits", app: app)
        remote.press(.select)
        XCTAssertTrue(app.buttons["timer-add"].waitForExistence(timeout: 8))
        activate(app.buttons["timer-privacy"], in: app)
        XCTAssertTrue(done.waitForExistence(timeout: 8))
        remote.press(.menu)
        XCTAssertTrue(app.buttons["timer-add"].waitForExistence(timeout: 8))
    }

    private func activatePrivacy(_ app: XCUIApplication) {
        app.launch()
        activate(app.buttons["timer-privacy"], in: app)
        XCTAssertTrue(app.buttons["privacy-done"].waitForExistence(timeout: 6))
        remote.press(.menu)
        XCTAssertTrue(app.buttons["timer-add"].waitForExistence(timeout: 6))
        app.terminate()
    }

    func testStoreScenes() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        for (theme, offset, name) in [("coaster", 37, "StoreRide"), ("goodnight", 26, "StoreCastle"),
                                      ("fuseDragon", 18, "StoreDragon"), ("clockCoralGarden", 28, "StoreReef"),
                                      ("clockValley", 0, "StoreSpring")] {
            app.launchEnvironment["KIDS_METAL_PREVIEW"] = theme
            app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = theme == "goodnight" ? "1200" : "180"
            app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = String(offset)
            let date = theme == "clockValley"
            if date { app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "71" }
            app.launch()
            XCTAssertTrue(app.staticTexts[date ? "timer-countdown-date" : "timer-countdown-value"].waitForExistence(timeout: 10))
            Thread.sleep(forTimeInterval: 2)
            capture(name, app: app)
            app.terminate()
        }
    }
}

extension RemoteFlowTests {
    func testLocalizedLibrary() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        for (language, locale, label) in [("nl", "nl_NL", "Nieuwe timer"), ("ar", "ar_SA", "مؤقت جديد"),
                                          ("he", "he_IL", "טיימר חדש"), ("ur", "ur_PK", "نیا ٹائمر"),
                                          ("ta", "ta_IN", "புதிய டைமர்"), ("ja", "ja_JP", "新規タイマー"),
                                          ("de", "de_DE", "Neuer Timer")] {
            app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.launch()
            let create = app.buttons["timer-add"]
            XCTAssertTrue(create.waitForExistence(timeout: 10))
            capture("Library-\(language)", app: app)
            XCTAssertTrue(create.label.contains(label), create.label)
            activate(create, in: app)
            XCTAssertTrue(app.buttons["timer-save"].waitForExistence(timeout: 5))
            capture("Editor-\(language)", app: app)
            app.terminate()
        }
    }
}

extension RemoteFlowTests {
    func testLongCoasterViews() {
        captureCoasterViews([
            ("canyonBend", "sandstone", 38.46, "Arch entry"),
            ("canyonBend", "sandstone", 36.26, "Arch inside"),
            ("islandRings", "crystal", 34.55, "Crystal arch"),
            ("ridgeRunner", "alpine", 28.6, "Ridge roll"),
            ("cloudFigureEight", "lanterns", 22.3, "Cloud roll"),
            ("islandRings", "crystal", 9.75, "Ten"),
            ("canyonBend", "sandstone", 2.75, "Banner")
        ])
    }

    func testCoasterDaylightSkies() {
        captureCoasterViews([
            ("canyonBend", "sandstone", 38.46, "Sunset clouds"),
            ("canyonBend", "alpine", 38.46, "Alpine clouds"),
            ("islandRings", "candy", 34.55, "Candy clouds"),
            ("islandRings", "crystal", 34.55, "Night sky")
        ])
    }

    func testVerticalLoopPlayback() {
        captureCoasterViews([
            ("canyonBend", "alpine", 51.08, "Loop approach"),
            ("canyonBend", "alpine", 48.29, "Loop climb"),
            ("canyonBend", "alpine", 46.32, "Loop crown"),
            ("canyonBend", "alpine", 44.46, "Loop dive")
        ], inversions: 2)
    }

    private func captureCoasterViews(_ views: [(String, String, Double, String)], inversions: Int? = nil) {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "coaster"
        app.launchEnvironment["KIDS_METAL_PREVIEW_FREEZE"] = "1"
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "60"
        app.launchEnvironment["KIDS_METAL_RIDE_SEED"] = "992"
        if let inversions { app.launchEnvironment["KIDS_METAL_RIDE_INVERSIONS"] = String(inversions) }
        for (layout, scenery, remaining, name) in views {
            app.launchEnvironment["KIDS_METAL_RIDE_LAYOUT"] = layout
            app.launchEnvironment["KIDS_METAL_RIDE_SCENERY"] = scenery
            app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = String(60 - remaining)
            app.launch()
            XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
            capture(name, app: app)
            app.terminate()
        }
    }
}

extension RemoteFlowTests {
    func testFuseLayoutVariation() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "fuseDragon"
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "1800"
        app.launchEnvironment["KIDS_METAL_PREVIEW_FREEZE"] = "1"
        for seed in ["43","125"] {
            app.launchEnvironment["KIDS_METAL_FUSE_SEED"] = seed
            app.launch()
            XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
            Thread.sleep(forTimeInterval: 1)
            capture("Fuse layout " + seed, app: app)
            app.terminate()
        }
    }

    func testHalfHourFusePileBurnsThroughJoinAndFinishes() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "fuseDragon"
        app.launchEnvironment["KIDS_METAL_PREVIEW_SECONDS"] = "1800"
        app.launchEnvironment["KIDS_METAL_PREVIEW_FREEZE"] = "1"
        app.launch()
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1)
        capture("Half hour full pile", app: app)
        app.terminate()
        app.launchEnvironment["KIDS_METAL_PREVIEW_FREEZE"] = "0"
        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = "174"
        app.launch()
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        let before = digits.label
        capture("Half hour before join", app: app)
        Thread.sleep(forTimeInterval: 8)
        XCTAssertTrue(digits.exists)
        XCTAssertNotEqual(digits.label, before)
        capture("Half hour next winding", app: app)
        app.terminate()

        app.launchEnvironment["KIDS_METAL_PREVIEW_ELAPSED"] = "1792"
        app.launch()
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        XCTAssertTrue(digits.waitForNonExistence(timeout: 15))
        capture("Half hour burst", app: app)
    }
}

extension RemoteFlowTests {
    func testVisualGalleries() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let category = app.buttons["timer-category"]
        activate(category, in: app)
        let trails = app.buttons["background-trails"]
        XCTAssertTrue(trails.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["background-random"].exists)
        Thread.sleep(forTimeInterval: 2)
        capture("Gallery first", app: app)
        Thread.sleep(forTimeInterval: 8)
        capture("Gallery next", app: app)
        activate(trails, in: app)
        let material = app.buttons["timer-fuse-material"]
        activate(material, in: app)
        let glacier = app.buttons["material-1"]
        XCTAssertTrue(glacier.waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 2)
        capture("Gallery materials", app: app)
        activate(glacier, in: app)
        XCTAssertTrue(material.waitForExistence(timeout: 6))
        XCTAssertTrue(material.label.contains("Glacier Braid"))
        activate(app.buttons["timer-theme"], in: app)
        XCTAssertTrue(app.buttons["look-pumpkin"].waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 2)
        capture("Gallery fuses", app: app)
        remote.press(.menu)
        activate(category, in: app)
        XCTAssertTrue(trails.waitForExistence(timeout: 6))
        XCTAssertTrue(trails.isSelected)
        activate(app.buttons["background-coasters"], in: app)
        activate(app.buttons["ride-settings"], in: app)
        let mint = app.buttons["ride-paint-option-mint"]
        activate(mint, in: app)
        XCTAssertTrue(mint.isSelected)
        capture("Gallery ride", app: app)
        Thread.sleep(forTimeInterval: 4)
        capture("Gallery ride next", app: app)
        activate(app.buttons["ride-settings-done"], in: app)
        activate(app.buttons["kind-date"], in: app)
        activate(category, in: app)
        XCTAssertTrue(trails.waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["background-random"].exists)
        XCTAssertEqual(trails.label, "Illustrations")
        Thread.sleep(forTimeInterval: 1)
        capture("Gallery date", app: app)
        activate(app.buttons["background-landscapes"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        XCTAssertTrue(app.buttons["look-clockRedwoods"].waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 1)
        capture("Gallery scenery", app: app)
        remote.press(.menu)
        activate(category, in: app)
        activate(app.buttons["background-worlds"], in: app)
        activate(app.buttons["timer-theme"], in: app)
        XCTAssertTrue(app.buttons["look-goodnight"].waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 1)
        capture("Gallery worlds", app: app)
    }
}

extension RemoteFlowTests {
    func testWebSlingMinuteJumpsDuringPauseAndPlayback() throws {
        try checkMinuteJumps(background: "WebSling", launchKey: "KIDS_WEBSLING_SEEK_QA")
    }

    func testHWvHMinuteJumpsAcrossTracksDuringPauseAndPlayback() throws {
        try checkMinuteJumps(background: "HWvH", launchKey: "KIDS_HWVH_SEEK_QA")
    }

    private func checkMinuteJumps(background: String, launchKey: String) throws {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launchEnvironment[launchKey] = "1"
        app.launch()
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))

        // Exclude clock and HUD. Only a change in the scene can pass.
        func scene() throws -> [UInt8] {
            let image = try XCTUnwrap(app.screenshot().image.cgImage)
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let crop = CGRect(x: w * 0.36, y: h * 0.36, width: w * 0.26, height: h * 0.28)
            let site = try XCTUnwrap(image.cropping(to: crop))
            var pixels = [UInt8](repeating: 0, count: 32 * 18)
            try pixels.withUnsafeMutableBytes { buffer in
                let ctx = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: 32, height: 18,
                    bitsPerComponent: 8, bytesPerRow: 32, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue))
                ctx.draw(site, in: CGRect(x: 0, y: 0, width: 32, height: 18))
            }
            return pixels
        }
        func difference(_ a: [UInt8], _ b: [UInt8]) -> Double {
            Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count)
        }

        XCTAssertEqual(digits.label, "3:00")
        Thread.sleep(forTimeInterval: 2)
        let original = try scene()
        capture("\(background) paused at 3 minutes", app: app)
        remote.press(.right)
        XCTAssertEqual(digits.label, "2:00")
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertGreaterThan(difference(original, try scene()), 10)
        capture("\(background) a minute ahead", app: app)
        remote.press(.left)
        XCTAssertEqual(digits.label, "3:00")
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertLessThan(difference(original, try scene()), 2)
        capture("\(background) rewound", app: app)

        remote.press(.playPause)
        XCTAssertTrue(app.buttons["timer-pause-resume"].waitForExistence(timeout: 4))
        remote.press(.menu)
        Thread.sleep(forTimeInterval: 3)
        func seconds() throws -> Int {
            let parts = digits.label.split(separator: ":").compactMap { Int($0) }
            return try XCTUnwrap(parts.count == 2 ? parts[0] * 60 + parts[1] : nil)
        }
        for change in [-60, 60] {
            let before = try scene()
            let time = try seconds()
            remote.press(change < 0 ? .right : .left)
            // Allow a normal tick during the remote press.
            XCTAssertEqual(try seconds() - time, change, accuracy: 1)
            Thread.sleep(forTimeInterval: 0.5)
            let jumped = try scene()
            XCTAssertGreaterThan(difference(before, jumped), 10)
            Thread.sleep(forTimeInterval: 3)
            XCTAssertGreaterThan(difference(jumped, try scene()), 3)
        }
    }

    func testWebSlingAutoplayLookStartsWithoutTakingRemoteFocus() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-category"], in: app)
        Thread.sleep(forTimeInterval: 1.2)
        capture("Top level WebSling", app: app)
        activate(app.buttons["background-webSling"], in: app)
        XCTAssertFalse(app.buttons["timer-theme"].exists)
        activate(app.buttons["websling-world"], in: app)
        activate(app.buttons["Meadow"], in: app)
        activate(app.buttons["websling-activity"], in: app)
        activate(app.buttons["Build a Cabin"], in: app)
        activate(app.buttons["minutes-1"], in: app)
        capture("WebSling setup", app: app)
        activate(app.buttons["timer-save"], in: app)
        let time = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(time.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 2)
        capture("WebSling autoplay with readable clock", app: app)
        remote.press(.playPause)
        XCTAssertTrue(app.buttons["timer-pause-resume"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["timer-pause-resume"].label.contains("Resume"))
        let pausedValue = time.label
        Thread.sleep(forTimeInterval: 1.2)
        XCTAssertEqual(time.label, pausedValue)
        capture("WebSling paused with native controls", app: app)
        remote.press(.playPause)
        remote.press(.menu)
        Thread.sleep(forTimeInterval: 0.8)
        capture("Village start", app: app)
        Thread.sleep(forTimeInterval: 5)
        capture("Village growing", app: app)
        remote.press(.right)
        Thread.sleep(forTimeInterval: 14)
        XCTAssertFalse(time.exists)
        capture("Village end", app: app)
    }
}

extension RemoteFlowTests {
    func testChristmasVisitorCrossesBehindTree() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_METAL_PREVIEW"] = "fuseChristmasTree"
        app.launchEnvironment["KIDS_DATE_PREVIEW_NAME"] = "Christmas Day"
        app.launchEnvironment["KIDS_DATE_PREVIEW_DAYS"] = "3"
        app.launchEnvironment["KIDS_DATE_PREVIEW_TIME"] = "25694"
        app.launch()
        let clock = app.staticTexts["timer-countdown-date"]
        XCTAssertTrue(clock.waitForExistence(timeout: 8))
        let value = clock.value as? String
        capture("Cookie start", app: app)
        Thread.sleep(forTimeInterval: 7)
        capture("Cookie at tree", app: app)
        Thread.sleep(forTimeInterval: 7)
        capture("Cookie exploring", app: app)
        Thread.sleep(forTimeInterval: 12)
        capture("Cookie end", app: app)
        XCTAssertNotEqual(value,clock.value as? String)
        XCTAssertTrue(app.frame.contains(clock.frame))
        XCTAssertEqual(app.staticTexts["timer-event-name"].label, "Christmas Day")
    }
}

extension RemoteFlowTests {
    func testBirthdayDescriptionStartsAndReopens() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let field = app.textFields["timer-description"].firstMatch
        activate(field, in: app)
        field.typeText("Emma's birthday on January 16th")
        remote.press(.menu)
        if field.hasFocus { remote.press(.down) }
        XCTAssertTrue(app.buttons["kind-date"].isSelected)
        XCTAssertTrue(app.buttons["timer-event"].label.contains("Birthday"))
        let date = app.staticTexts["event-date"].label
        XCTAssertTrue(date.contains("Jan") && date.contains("16"), date)
        let name = app.staticTexts["timer-title-preview"].label
        XCTAssertEqual(name.replacingOccurrences(of: "’", with: "'"), "Emma's Birthday")
        XCTAssertTrue(app.buttons["timer-save"].isEnabled)
        capture("Birthday editor", app: app)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-date"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["timer-event-name"].label, name)
        app.terminate()
        app.launch()
        activate(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Emma'")).firstMatch, in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-date"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["timer-event-name"].label, name)
        capture("Birthday reopened", app: app)
    }

    func testPlainDescriptionAllowsManualDate() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        let field = app.textFields["timer-description"].firstMatch
        activate(field, in: app)
        field.typeText("Family reunion")
        remote.press(.menu)
        activate(app.buttons["kind-date"], in: app)
        XCTAssertTrue(app.buttons["timer-save"].isEnabled)
        activate(app.buttons["timer-save"], in: app)
        XCTAssertTrue(app.staticTexts["timer-countdown-date"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["timer-event-name"].label, "Family reunion")
    }
}

extension RemoteFlowTests {
    func testRecentTimerLinks() throws {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        let cleanup = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Cleanup'")).firstMatch
        XCTAssertTrue(cleanup.waitForExistence(timeout: 8))
        let id = try XCTUnwrap(UUID(uuidString: String(cleanup.identifier.dropFirst("timer-".count))))
        app.open(try XCTUnwrap(URL(string: "kidscountdowntimer://details/\(id)")))
        XCTAssertTrue(app.buttons["timer-save"].waitForExistence(timeout: 8))
        XCTAssertEqual(app.staticTexts["timer-title-preview"].label, "Cleanup")
        app.open(try XCTUnwrap(URL(string: "kidscountdowntimer://timer/\(id)")))
        XCTAssertTrue(app.staticTexts["timer-countdown-value"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["timer-save"].exists)
    }
}

extension RemoteFlowTests {
    func testHWvHTrackPickerAndRemotePlayback() {
        let app = XCUIApplication()
        app.launchEnvironment["KIDS_COUNTDOWN_QA_SUITE"] = UUID().uuidString
        app.launch()
        activate(app.buttons["timer-add"], in: app)
        activate(app.buttons["timer-category"], in: app)
        XCTAssertTrue(app.buttons["background-hwvh"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["background-hwvh"].label, "Racetrack")
        capture("Racetrack background category", app: app)
        activate(app.buttons["background-hwvh"], in: app)
        activate(app.buttons["hwvh-track"], in: app)
        activate(app.buttons["Loop-de-Leap"], in: app)
        XCTAssertTrue(app.buttons["hwvh-track"].label.contains("Loop-de-Leap"))
        XCTAssertTrue(app.buttons["timer-category"].label.contains("Racetrack"))
        capture("Selected Racetrack course", app: app)
        activate(app.buttons["timer-save"], in: app)
        let digits = app.staticTexts["timer-countdown-value"]
        XCTAssertTrue(digits.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 3)
        capture("HWvH race", app: app)
        remote.press(.playPause)
        XCTAssertTrue(app.buttons["timer-pause-resume"].waitForExistence(timeout: 4))
        remote.press(.menu)
        let paused = digits.label
        remote.press(.left)
        XCTAssertNotEqual(digits.label, paused)
        remote.press(.right)
        XCTAssertEqual(digits.label, paused)
        remote.press(.playPause)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertNotEqual(digits.label, paused)
    }
}
