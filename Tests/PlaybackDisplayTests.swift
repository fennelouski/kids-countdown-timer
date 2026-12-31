import XCTest
@testable import KidsCountdown

final class PlaybackDisplayTests: XCTestCase {
    func testStoppedDateShowLetsOnlyExistingFireworksFinish() {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let event = Countdown(title: "Trip", theme: .clockValley, kind: .date, minutes: 1,
                              beganAt: start, dueAt: start + 86400)
        var show = DateSpectacle()
        XCTAssertFalse(show.isVisible(at: start))
        show.toggle(for: event, at: start)
        XCTAssertEqual(show.volleys(at: start).map(\.launch), [start])
        let stop = start + 3600
        let active = show.volleys(at: stop)
        XCTAssertGreaterThan(active.count, 1)
        XCTAssertLessThanOrEqual(active.count, 4)
        show.toggle(for: event, at: stop)
        XCTAssertFalse(show.isPlaying)
        XCTAssertEqual(show.volleys(at: stop), active)
        XCTAssertEqual(show.volleys(at: stop + 1), active.filter { $0.isVisible(at: stop + 1) })
        XCTAssertFalse(show.isVisible(at: stop + DateSpectacle.lifetime))
        XCTAssertTrue(show.volleys(at: stop + DateSpectacle.lifetime).isEmpty)
    }

    func testDateShowCanRestartDuringLastFlightButNeverStartsOnDurationOrAtMidnight() {
        let now = Date.now
        var event = Countdown(title: "NYE", theme: .fuseDisco, kind: .date, minutes: 1,
                              beganAt: now, dueAt: now + 60)
        event.eventPreset = .newYear
        var show = DateSpectacle()
        show.toggle(for: .duration(title: "", minutes: 5, theme: .beams, now: now), at: now)
        XCTAssertFalse(show.isPlaying)
        show.toggle(for: event, at: now)
        show.toggle(for: event, at: now + 0.1)
        show.toggle(for: event, at: now + 0.2)
        XCTAssertEqual(show.volleys(at: now + 0.3).map(\.launch), [now, now + 0.2])
        show.toggle(for: event, at: now + 0.4)
        show.toggle(for: event, at: event.dueAt)
        XCTAssertFalse(show.isVisible(at: event.dueAt))
        XCTAssertEqual(NewYearState(timer: event, now: event.dueAt).celebrationAge, 0)
    }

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
                XCTAssertEqual(timer.readoutOpacity(at: timer.dueAt.addingTimeInterval(offset)),
                               kind == .date ? opacity * 1.7 : opacity, accuracy: 0.00001)
            }
        }
    }

}

extension PlaybackDisplayTests {
    func testFinalTenAccelerateAndFadeWithoutMovingDeadline() throws {
        XCTAssertNil(FinaleDigit(remaining: 10.001, reduceMotion: false))
        XCTAssertNil(FinaleDigit(remaining: -1, reduceMotion: false))
        var lastPeak = 0.0
        for number in (0...10).reversed() {
            let frames = try (0..<60).map { frame in
                try XCTUnwrap(FinaleDigit(remaining: Double(number) - Double(frame) / 60, reduceMotion: false))
            }
            XCTAssertTrue(frames.allSatisfy { $0.number == number && $0.height > 0 && $0.height < 0.6 })
            let peak = try XCTUnwrap(frames.map(\.height).max())
            XCTAssertGreaterThan(peak, lastPeak)
            XCTAssertGreaterThan(peak, frames[0].height)
            XCTAssertLessThan(frames[59].height, frames[0].height)
            XCTAssertLessThan(frames[59].opacity, 0.02)
            lastPeak = peak
            let calm = try XCTUnwrap(FinaleDigit(remaining: Double(number) - 0.5, reduceMotion: true))
            XCTAssertEqual(calm.number, number)
            XCTAssertEqual(calm.burst, 0)
            XCTAssertEqual(calm.height, 0.32)
        }
    }
}

extension PlaybackDisplayTests {
    func testDateIllustrationsNeverBurnEvenWithLegacyFusePreferences() throws {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        for style in FuseStyle.allCases {
            var timer = Countdown.duration(title: "Event", minutes: 5, theme: style.theme, now: start)
            timer.fuseMaterial = .jade
            timer.fuseSound = true
            timer.showProgressBarOverride = true
            XCTAssertEqual(timer.burningFuse, style)
            XCTAssertNil(timer.dateIllustration)
            XCTAssertTrue(timer.showsProgressBar)
            timer.kind = .date
            let saved = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
            XCTAssertEqual(saved.dateIllustration, style)
            XCTAssertNil(saved.burningFuse)
            XCTAssertFalse(saved.showsProgressBar)
            XCTAssertEqual(saved.readoutOpacity(at: start), 0.85)
            let key = StillKey(saved)
            XCTAssertEqual(key.dateIllustration, style)
            timer.fuseSeed = 17
            timer.fuseMaterial = .rose
            XCTAssertEqual(key, StillKey(timer))
        }
        XCTAssertEqual(Theme.suggest(for: "Christmas", kind: .date), .fuseChristmasTree)
        XCTAssertEqual(Theme.suggest(for: "New Year’s Eve", kind: .date), .fuseDisco)
        XCTAssertEqual(Theme.suggest(for: "Valentine’s Day", kind: .date), .fuseFireflyHeart)
    }
}

#if os(tvOS)
import SwiftUI
import UIKit

extension PlaybackDisplayTests {
    @MainActor
    func testPlayerKeepsTVAwakeOnlyDuringVisiblePlayback() async throws {
        let app = UIApplication.shared
        let scene = try XCTUnwrap(app.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: TestPlayer())
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }

        func check(_ expected: Bool, _ step: String) async throws {
            // Allow the hosting controller to apply the new SwiftUI tree.
            try await Task.sleep(for: .milliseconds(100))
            for _ in 0..<30 where app.isIdleTimerDisabled != expected {
                try await Task.sleep(for: .milliseconds(30))
            }
            XCTAssertEqual(app.isIdleTimerDisabled, expected, step)
        }

        try await check(false, "library")
        let timer = Countdown.duration(title: "Cleanup", minutes: 5, theme: .blocks, now: .now)
        host.rootView = TestPlayer(timer: timer)
        try await check(true, "duration")
        let paused = timer.toggledPause(at: .now)
        host.rootView = TestPlayer(timer: paused)
        try await check(false, "pause")
        let resumed = paused.toggledPause(at: .now)
        host.rootView = TestPlayer(timer: resumed)
        try await check(true, "resume")
        host.rootView = TestPlayer(timer: resumed, phase: .inactive)
        try await check(false, "inactive")
        host.rootView = TestPlayer(timer: resumed, phase: .background)
        try await check(false, "background")
        host.rootView = TestPlayer(timer: resumed)
        try await check(true, "foreground")
        let event = Countdown(title: "Christmas", theme: .fuseChristmasTree, kind: .date,
                              minutes: 1, beganAt: .now, dueAt: .now.addingTimeInterval(86400))
        host.rootView = TestPlayer(timer: event)
        try await check(true, "switch directly to a date countdown")
        host.rootView = TestPlayer()
        try await check(false, "back to library")
        var short = timer
        short.dueAt = .now.addingTimeInterval(0.75)
        host.rootView = TestPlayer(timer: short)
        try await check(true, "final second")
        try await check(false, "automatic completion")
        host.rootView = TestPlayer(timer: short.restarted(at: .now))
        try await check(true, "restart")
        host.rootView = TestPlayer()
        try await check(false, "dismiss")
    }
}

private struct TestPlayer: View {
    var timer: Countdown?
    var phase: ScenePhase = .active

    var body: some View {
        if let timer {
            FullTimer(timer: timer, close: {}, restart: {}, togglePause: {}, edit: {})
                .id(timer.id)
                .environment(\.scenePhase, phase)
        }
    }
}

import AVKit

extension PlaybackDisplayTests {
    @MainActor
    func testPictureInPictureUsesActualClockAndStopsOnPause() throws {
        let start = Date.now
        let timer = Countdown.duration(title: "Reading", minutes: 5, theme: .beams, now: start)
        func pixels(_ value: Countdown, _ offset: TimeInterval) throws -> Data {
            let sample = try XCTUnwrap(CountdownPicture.frame(timer: value, at: start + offset))
            let pixel = try XCTUnwrap(CMSampleBufferGetImageBuffer(sample))
            XCTAssertTrue(CMSampleBufferDataIsReady(sample))
            XCTAssertEqual(CVPixelBufferGetWidth(pixel), 640)
            XCTAssertEqual(CVPixelBufferGetHeight(pixel), 360)
            CVPixelBufferLockBaseAddress(pixel, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(pixel, .readOnly) }
            return Data(bytes: try XCTUnwrap(CVPixelBufferGetBaseAddress(pixel)),
                        count: CVPixelBufferGetBytesPerRow(pixel) * CVPixelBufferGetHeight(pixel))
        }
        let paused = timer.toggledPause(at: start + 20)
        XCTAssertNotEqual(try pixels(timer, 20), try pixels(timer, 25))
        XCTAssertEqual(try pixels(paused, 20), try pixels(paused, 65))
        let resumed = paused.toggledPause(at: start + 70)
        XCTAssertEqual(try pixels(timer, 20), try pixels(resumed, 70))
        let date = Countdown(title: "Trip", theme: .clockValley, kind: .date, minutes: 1,
                             beganAt: start, dueAt: start + 86403)
        XCTAssertNotEqual(try pixels(date, 0), try pixels(date, 4))
        XCTAssertEqual(timer.dueAt, start + 300)
        XCTAssertTrue((Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String])?.contains("audio") == true)
        print("System Picture in Picture supported: \(CountdownPicture.supported)")
    }
}
#endif
