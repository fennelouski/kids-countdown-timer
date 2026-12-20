import XCTest
@testable import KidsCountdown

final class PlaybackDisplayTests: XCTestCase {
    func testLegacyCountdownShowsProgressWithoutAField() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let legacy = Countdown.duration(title: "Clean up", minutes: 13, theme: .blocks, now: now)
        let data = try JSONEncoder().encode(legacy)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("showProgressBarOverride"))
        XCTAssertTrue(try JSONDecoder().decode(Countdown.self, from: data).showsProgressBar)
    }

    func testHiddenProgressPersistsAcrossReopenPauseAndRestart() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let configured = Countdown(title: "Clean up", theme: .blocks, kind: .duration,
                                   minutes: 13, beganAt: now, dueAt: now.addingTimeInterval(780),
                                   showProgressBar: false)
        let reopened = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(configured))
        XCTAssertFalse(reopened.showsProgressBar)
        XCTAssertFalse(reopened.toggledPause(at: now.addingTimeInterval(3)).showsProgressBar)
        XCTAssertFalse(reopened.restarted(at: now.addingTimeInterval(781)).showsProgressBar)
    }
    func testLeadingZeroThenColonFadeAtExactBoundaries() {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let timer = Countdown.duration(title: "Test", minutes: 2, theme: .pumpkin, now: start)
        let entry = timer.dueAt.addingTimeInterval(-59)
        for (elapsed, zero, colon) in [(-1.0, 1.0, 1.0), (7, 1, 1), (8, 0.5, 1),
                                      (9, 0, 1), (10, 0, 0.5), (11, 0, 0), (59, 0, 0)] {
            let prefix = timer.durationPrefix(at: entry.addingTimeInterval(elapsed))
            XCTAssertEqual(prefix.zero, zero)
            XCTAssertEqual(prefix.colon, colon)
        }
    }

    func testShortCountdownAndPauseRetainSequentialFade() {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let timer = Countdown(title: "Test", theme: .pumpkin, kind: .duration, minutes: 1,
                              beganAt: start, dueAt: start.addingTimeInterval(12))
        let duringFade = start.addingTimeInterval(8)
        XCTAssertEqual(timer.durationPrefix(at: duringFade).zero, 0.5)
        XCTAssertEqual(timer.durationPrefix(at: duringFade, reduceMotion: true).zero, 0)
        let paused = timer.toggledPause(at: duringFade)
        XCTAssertEqual(paused.durationPrefix(at: start.addingTimeInterval(30)).zero, 0.5)
        let resumed = paused.toggledPause(at: start.addingTimeInterval(32))
        XCTAssertEqual(resumed.durationPrefix(at: start.addingTimeInterval(33)).zero, 0)
        XCTAssertEqual(resumed.durationPrefix(at: start.addingTimeInterval(34)).colon, 0.5)
    }

    func testFuseResumedJustBeforeZeroFadesAtRebasedDeadline() {
        let end = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let timer = Countdown(title: "Candy", theme: .candyCane, kind: .duration, minutes: 1,
                              beganAt: end.addingTimeInterval(-12), dueAt: end)
        let paused = timer.toggledPause(at: end.addingTimeInterval(-0.125))
        let resume = end.addingTimeInterval(10)
        XCTAssertEqual(paused.sample(at: resume).seconds, 1)
        let playing = paused.toggledPause(at: resume)
        XCTAssertFalse(playing.sample(at: resume).done)
        XCTAssertTrue(playing.sample(at: resume.addingTimeInterval(0.125)).done)
        XCTAssertEqual(playing.readoutOpacity(at: resume.addingTimeInterval(0.625)), 0.25)
        XCTAssertEqual(playing.readoutOpacity(at: resume.addingTimeInterval(1.125)), 0)
    }

    func testWholeReadoutFadesInOneSecondForDurationAndDate() {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        for kind in [Kind.duration, .date] {
            let timer = Countdown(title: "Test", theme: .pumpkin, kind: kind, minutes: 1,
                                  beganAt: start, dueAt: start.addingTimeInterval(60))
            for (offset, opacity) in [(-1.0, 0.5), (0, 0.5), (0.25, 0.375),
                                      (0.5, 0.25), (0.75, 0.125), (1, 0), (4, 0)] {
                XCTAssertEqual(timer.readoutOpacity(at: timer.dueAt.addingTimeInterval(offset)), opacity)
            }
        }
    }

}
