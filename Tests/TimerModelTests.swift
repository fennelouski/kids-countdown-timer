import Foundation
import XCTest
@testable import KidsCountdown

final class TimerModelTests: XCTestCase {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func test13MinutesUsesDeadlineAndDoesNotRoundEarly() {
        let timer = Countdown.duration(title: "Shoes", minutes: 13, theme: .launch, now: now)
        XCTAssertEqual(timer.sample(at: now).clock, "13:00")
        XCTAssertEqual(timer.sample(at: now.addingTimeInterval(779.1)).clock, "0:01")
        XCTAssertFalse(timer.sample(at: now.addingTimeInterval(779.9)).done)
        XCTAssertTrue(timer.sample(at: now.addingTimeInterval(780)).done)
        XCTAssertEqual(timer.sample(at: now.addingTimeInterval(5000)).elapsed, 1)
    }

    func testPauseSurvivesRelaunchAndResumePreservesElapsed() throws {
        let first = Countdown.duration(title: "Cleanup", minutes: 13, theme: .blocks, now: now)
        let paused = first.toggledPause(at: now.addingTimeInterval(20))
        let storage = try JSONEncoder().encode(paused)
        let restored = try JSONDecoder().decode(Countdown.self, from: storage)
        XCTAssertEqual(restored.sample(at: now.addingTimeInterval(400)).clock, "12:40")
        let resumed = restored.toggledPause(at: now.addingTimeInterval(400))
        XCTAssertEqual(resumed.id, first.id)
        XCTAssertFalse(resumed.isPaused)
        XCTAssertEqual(resumed.sample(at: now.addingTimeInterval(401)).clock, "12:39")
        XCTAssertEqual(resumed.sample(at: now.addingTimeInterval(401)).elapsed, 21.0 / 780.0, accuracy: 1e-9)
        XCTAssertEqual(resumed.restarted(at: now.addingTimeInterval(999)).sample(at: now.addingTimeInterval(999)).clock, "13:00")
    }

    func testDateTargetPreservesLocalMidnightAndAbsoluteDeadline() throws {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Amsterdam"))
        let autumn = try XCTUnwrap(c.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: 11)))
        let event = EventPreset.halloween.date(after: autumn, calendar: c)
        XCTAssertEqual(c.component(.day, from: event), 31)
        XCTAssertEqual(c.component(.hour, from: event), 0)
        let timer = Countdown(title: "Halloween", theme: .pumpkin, kind: .date, minutes: 1,
                              beganAt: autumn, dueAt: event, targetTimeZone: c.timeZone.identifier)
        let roundtripped = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        XCTAssertEqual(roundtripped.dueAt, event)
        XCTAssertEqual(roundtripped.targetTimeZone, "Europe/Amsterdam")
        XCTAssertFalse(roundtripped.toggledPause(at: autumn).isPaused)
    }

    func testSpokenDateCountdownUsesDisplayedUnits() {
        XCTAssertEqual(TimerSample(seconds: 90_122, elapsed: 0).spokenRemaining,
                       "1 day, 1 hour, 2 minutes, 2 seconds remaining")
        XCTAssertEqual(TimerSample(seconds: 1, elapsed: 0.99).spokenRemaining, "1 second remaining")
        XCTAssertEqual(TimerSample(seconds: 0, elapsed: 1).spokenRemaining, "0 seconds remaining")
    }

    func testLocalSuggestions() {
        XCTAssertEqual(Theme.suggest(for: "Time to put SHOES on!", kind: .duration), .launch)
        XCTAssertEqual(Theme.suggest(for: "Bedtime", kind: .duration), .dusk)
        XCTAssertEqual(Theme.suggest(for: "Halloween night", kind: .date), .pumpkin)
        XCTAssertEqual(Theme.suggest(for: "March thing", kind: .date), .confetti)
        XCTAssertEqual(Theme.suggest(for: "BREAD", kind: .duration), .beams)
    }

    func testLibraryRoundTripsAndUpdatesWithoutDuplicates() throws {
        let key = "CountTest-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let lib = Library(defaults: defaults)
        let item = Countdown.duration(title: "Cleanup", minutes: 13, theme: .coaster, now: now)
        lib.save(item)
        lib.save(item.toggledPause(at: now.addingTimeInterval(12)))
        let restored = Library(defaults: defaults)
        XCTAssertEqual(restored.timers.count, 1)
        XCTAssertTrue(restored.timers.first?.isPaused == true)
        XCTAssertEqual(restored.timers.first?.theme, .coaster)
        restored.remove(item.id)
        XCTAssertTrue(Library(defaults: defaults).timers.isEmpty)
    }
}

extension TimerModelTests {
    func testMetalWorldMeshesHaveValidDepthCoverage() {
        for world in [WorldScene.coaster, .garden] {
            let scene = world.geometry()
            XCTAssertGreaterThan(scene.vertices.count, 5_000)
            XCTAssertGreaterThan(scene.indices.count, scene.vertices.count / 2)
            XCTAssertTrue(scene.indices.allSatisfy { Int($0) < scene.vertices.count })
            XCTAssertGreaterThan(scene.bounds.1.z-scene.bounds.0.z, 60)
            XCTAssertGreaterThan(scene.bounds.1.y-scene.bounds.0.y, 10)
        }
    }

    func testMetalCoasterCameraTravelsForwardWithProgress() {
        let first = WorldScene.coaster.camera(progress: 0.1, seconds: 0, reduced: false)
        let later = WorldScene.coaster.camera(progress: 0.9, seconds: 5, reduced: false)
        XCTAssertGreaterThan(later.eye.z - first.eye.z, 550)
        XCTAssertGreaterThan(first.target.z, first.eye.z)
        XCTAssertGreaterThan(later.target.z, later.eye.z)
    }
}

extension TimerModelTests {
    func testFuseWorldsSelectAndStoreIndependently() throws {
        let choices: [(Theme, FuseStyle, String)] = [
            (.pumpkin, .pumpkin, "Halloween"),
            (.candyCane, .candy, "Peppermint"),
            (.lantern, .lantern, "Fireflies"),
        ]
        for (theme, style, input) in choices {
            XCTAssertEqual(FuseStyle(theme: theme), style)
            XCTAssertEqual(Theme.suggest(for: input, kind: .duration), theme)
            let timer = Countdown.duration(title: input, minutes: 1, theme: theme, now: now)
            let restored = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
            XCTAssertEqual(restored.theme, theme)
            XCTAssertEqual(restored.sample(at: now.addingTimeInterval(45)).elapsed, 0.75, accuracy: 1e-8)
            XCTAssertEqual(restored.sample(at: now.addingTimeInterval(60)).elapsed, 1)
            XCTAssertTrue(restored.sample(at: now.addingTimeInterval(60)).done)
        }
        XCTAssertNil(FuseStyle(theme: .coaster))
        XCTAssertNil(FuseStyle(theme: .dusk))
        XCTAssertNil(FuseStyle(theme: .snow))
    }
}

extension TimerModelTests {
    func testAllCenteredBurstWorldsAreDistinctAndRoundTrip() throws {
        let catalog = FuseStyle.allCases
        XCTAssertEqual(catalog.count, 32)
        XCTAssertEqual(catalog.map(\.rawValue), Array(0..<32))
        XCTAssertEqual(Set(catalog.map(\.title)).count, 32)
        XCTAssertEqual(Set(catalog.map(\.theme)).count, 32)
        for style in catalog {
            XCTAssertEqual(FuseStyle(theme: style.theme), style)
            XCTAssertEqual(style.theme.title, style.title)
            let duration = Countdown.duration(title: style.title, minutes: 1, theme: style.theme, now: now)
            let restored = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(duration))
            XCTAssertEqual(restored.theme, style.theme)
            XCTAssertFalse(restored.sample(at: now.addingTimeInterval(59.9)).done)
            XCTAssertEqual(restored.sample(at: now.addingTimeInterval(60)).elapsed, 1, accuracy: 1e-8)
            XCTAssertTrue(restored.sample(at: now.addingTimeInterval(60)).done)
        }
    }
}
