import Foundation
import simd
import XCTest
@testable import KidsCountdown

final class TimerModelTests: XCTestCase {
    let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    func testNewYearUsesLocalMidnightAndExactLastMinute() throws {
        for zoneName in ["Europe/Amsterdam", "America/Chicago", "Pacific/Auckland", "Asia/Kathmandu"] {
            let zone = try XCTUnwrap(TimeZone(identifier: zoneName))
            var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
            for year in [2026, 2027, 2028, 2029] {
                let dec31 = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: 12, day: 31)))
                let due = EventPreset.newYear.date(after: dec31, calendar: calendar)
                XCTAssertEqual(calendar.component(.year, from: due), year+1)
                XCTAssertEqual(calendar.component(.month, from: due), 1)
                XCTAssertEqual(calendar.component(.day, from: due), 1)
                XCTAssertEqual(calendar.component(.hour, from: due), 0)
                let start = NewYearState(deadline: due, now: dec31, calendar: calendar)
                XCTAssertTrue(start.finalDay)
                XCTAssertEqual(start.clock, "24:00:00")
                XCTAssertEqual(start.ballProgress, 0)
                XCTAssertFalse(NewYearState(deadline: due, now: dec31-1, calendar: calendar).finalDay)
                for n in stride(from: 60, through: 0, by: -1) {
                    let state = NewYearState(deadline: due, now: due-Double(n), calendar: calendar)
                    XCTAssertEqual(state.ballProgress, 1-Double(n)/60, accuracy: 1e-9)
                    XCTAssertEqual(state.seconds, n)
                    XCTAssertEqual(state.celebrationAge != nil, n == 0)
                }
                XCTAssertNotNil(NewYearState(deadline: due, now: due+119.9, calendar: calendar).celebrationAge)
                XCTAssertNil(NewYearState(deadline: due, now: due+120, calendar: calendar).celebrationAge)
                let paused = NewYearState(deadline: due, now: due+4, pausedAt: due-30, calendar: calendar)
                XCTAssertEqual(paused.ballProgress, 0.5)
                XCTAssertNil(paused.celebrationAge)
                XCTAssertGreaterThan(EventPreset.newYear.date(after: due, calendar: calendar), due)
            }
        }
    }

    func testNewYearSkyTracksCivilTimeAndDateNotCountdownProgress() throws {
        for id in ["Europe/Amsterdam","Asia/Kathmandu","America/Chicago","Pacific/Auckland"] {
            var calendar=Calendar(identifier:.gregorian);calendar.timeZone=try XCTUnwrap(TimeZone(identifier:id))
            func local(_ h:Int,_ min:Int=0,_ day:Int=31)->Date { calendar.date(from:DateComponents(year:2026,month:12,day:day,hour:h,minute:min))! }
            let midnight=local(0), dawn=local(7,30), noon=local(12), evening=local(16,30), night=local(20)
            XCTAssertEqual(NewYearSkyState(date:midnight,calendar:calendar).daylight,0,accuracy:1e-9)
            XCTAssertEqual(NewYearSkyState(date:noon,calendar:calendar).daylight,1,accuracy:1e-9)
            XCTAssertGreaterThan(NewYearSkyState(date:dawn,calendar:calendar).warmth,0.5)
            XCTAssertGreaterThan(NewYearSkyState(date:evening,calendar:calendar).warmth,0.5)
            XCTAssertEqual(NewYearSkyState(date:night,calendar:calendar).daylight,0,accuracy:1e-9)
            XCTAssertEqual(NewYearSkyState(date:noon,calendar:calendar).civilHour,12)
            let priorDay=NewYearState(deadline:NewYearState.nextMidnight(after:noon,zone:calendar.timeZone),now:local(12,0,30),calendar:calendar)
            XCTAssertFalse(priorDay.finalDay);XCTAssertEqual(priorDay.sky.daylight,1)
        }
        var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(identifier:"Europe/Amsterdam")!
        let before=c.date(from:DateComponents(year:2026,month:3,day:29,hour:1,minute:59,second:59))!
        XCTAssertEqual(NewYearSkyState(date:before+1,calendar:c).civilHour,3,accuracy:1e-6)
        let fall=c.date(from:DateComponents(year:2026,month:10,day:25,hour:2,minute:59,second:59))!
        XCTAssertEqual(NewYearSkyState(date:fall+1,calendar:c).civilHour,2,accuracy:1e-6)
        let sameInstant=Date(timeIntervalSince1970:1798718400)
        var utc=c;utc.timeZone=TimeZone(secondsFromGMT:0)!
        XCTAssertNotEqual(NewYearSkyState(date:sameInstant,calendar:c).civilHour,NewYearSkyState(date:sameInstant,calendar:utc).civilHour)
    }
    func testNewYearCloudsAndSkyTrafficStableWithTimeSeekAndMotionReduction() throws {
        var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(identifier:"Europe/Amsterdam")!
        let midnight=c.date(from:DateComponents(year:2026,month:12,day:31))!
        let a=NewYearSkyState(date:midnight,calendar:c,seed:42), b=NewYearSkyState(date:midnight+60,calendar:c,seed:42)
        XCTAssertNotEqual(a.cloudOffset(layer:0,motion:true), b.cloudOffset(layer:0,motion:true))
        XCTAssertEqual(a.cloudOffset(layer:0,motion:false), b.cloudOffset(layer:0,motion:false))
        XCTAssertNotEqual(a.cloudOffset(layer:0,motion:true),a.cloudOffset(layer:1,motion:true))
        var counts:[NewYearSkyState.Activity:Int]=[:]
        var minuteEvents=0
        for t in stride(from:0,through:86400,by:1) {
            let date=midnight+Double(t),state=NewYearSkyState(date:date,calendar:c,seed:42)
            XCTAssertEqual(state,NewYearSkyState(date:date,calendar:c,seed:42))
            if let event=state.event {
                counts[event.type,default:0]+=1;minuteEvents+=1
                XCTAssertTrue((0...1).contains(event.progress))
                if event.type == .meteor { XCTAssertLessThan(state.daylight,0.05);XCTAssertLessThan(state.twilight,0.25) }
            }
            if t % 600 == 0 { XCTAssertTrue((0...1).contains(state.daylight));XCTAssertTrue((0...1).contains(state.warmth)) }
        }
        XCTAssertGreaterThan(counts[.birds,default:0],0);XCTAssertGreaterThan(counts[.aircraft,default:0],0);XCTAssertGreaterThan(counts[.meteor,default:0],0)
        XCTAssertLessThan(minuteEvents,4200)
        let before=NewYearSkyState(date:midnight+86399.9,calendar:c), after=NewYearSkyState(date:midnight+86400.1,calendar:c)
        XCTAssertEqual(before.daylight,after.daylight)
        XCTAssertLessThan(abs(before.cloudOffset(layer:0,motion:true)-after.cloudOffset(layer:0,motion:true)),0.001)
    }

    func testNewYearFinalTenAccurateAndSteadilyReadable() throws {
        for n in 1...10 {
            for phase in stride(from:0.0,to:1.0,by:0.025) {
                let remaining=Double(n)-phase
                let beat=try XCTUnwrap(FinaleDigit(remaining:remaining,reduceMotion:false,steadyFinalDigit:true))
                XCTAssertEqual(beat.number,n)
                XCTAssertGreaterThanOrEqual(beat.opacity,0.86)
                XCTAssertGreaterThanOrEqual(beat.height,0.30)
                let calm=try XCTUnwrap(FinaleDigit(remaining:remaining,reduceMotion:true,steadyFinalDigit:true))
                XCTAssertEqual(calm.number,n);XCTAssertEqual(calm.burst,0);XCTAssertEqual(calm.opacity,1)
            }
        }
        XCTAssertNil(FinaleDigit(remaining:10.001,reduceMotion:false,steadyFinalDigit:true))
    }

    func testNewYearFireworksChoreographyIsTwoMinutesAndDeterministic() throws {
        XCTAssertEqual(NewYearState.celebrationDuration,120)
        XCTAssertEqual(NewYearState.reducedCelebrationDuration,12)
        let cues=NewYearFireworkShow.cues
        XCTAssertGreaterThan(cues.count,40)
        XCTAssertTrue(cues.allSatisfy{$0.launch>=0 && $0.flight>0 && $0.life>0 && $0.end<120})
        XCTAssertEqual(cues.map(\.launch),cues.map(\.launch).sorted())
        XCTAssertEqual(Set(cues.map(\.palette)).count,6)
        XCTAssertTrue(NewYearFireworkShow.active(at:-0.001).isEmpty)
        XCTAssertTrue(NewYearFireworkShow.active(at:120).isEmpty)
        XCTAssertGreaterThan(NewYearFireworkShow.active(at:113).count,NewYearFireworkShow.active(at:6).count)
        XCTAssertGreaterThan(NewYearFireworkShow.fountains(at:110),0.8)
        XCTAssertEqual(NewYearFireworkShow.fountains(at:0),0)
        XCTAssertEqual(NewYearFireworkShow.fountains(at:120),0)
        XCTAssertEqual(NewYearFireworkShow.pullback(at:0),0)
        XCTAssertEqual(NewYearFireworkShow.pullback(at:14),1)
        var peak=0
        for age in stride(from:0.0,to:120.0,by:0.1) {
            let active=NewYearFireworkShow.active(at:age)
            XCTAssertEqual(active,NewYearFireworkShow.active(at:age))
            peak=max(peak,active.count)
            XCTAssertTrue(active.allSatisfy{$0.launch<=age && age<$0.end})
        }
        XCTAssertLessThanOrEqual(peak,10)
        var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(identifier:"Europe/Amsterdam")!
        let due=c.date(from:DateComponents(year:2027,month:1,day:1))!
        for age in [0.0,1,12,60,110,119.99,120] {
            let state=NewYearState(deadline:due,now:due+age,calendar:c)
            XCTAssertEqual(state.seconds,0);XCTAssertEqual(state.ballProgress,1)
            XCTAssertEqual(state.celebrationAge != nil, age<120)
        }
    }

    func testNewYearClockShrinksLeadingUnitsWithoutPadding() {
        let cases: [(Int,String,String)] = [
            (86400,"24:00:00","23:59:59"),
            (36000,"10:00:00","9:59:59"),
            (3600,"1:00:00","59:59"),
            (600,"10:00","9:59"),
            (60,"1:00","59"),
            (10,"10","9"),
            (1,"1","0")
        ]
        for (value,before,after) in cases {
            let a=NewYearClockFrame(seconds:value),b=NewYearClockFrame(seconds:value-1)
            XCTAssertEqual(a.display,before)
            XCTAssertEqual(b.display,after)
            let aIDs=Set(a.glyphs.map(\.id)),bIDs=Set(b.glyphs.map(\.id))
            XCTAssertEqual(aIDs.count,a.glyphs.count)
            XCTAssertEqual(bIDs.count,b.glyphs.count)
            XCTAssertTrue(bIDs.isSubset(of:aIDs))
        }
        // No stale units or state survives a backwards or forwards seek.
        XCTAssertEqual(NewYearClockFrame(seconds:9).display,"9")
        XCTAssertEqual(NewYearClockFrame(seconds:86400).display,"24:00:00")
        XCTAssertEqual(NewYearClockFrame(seconds:0).display,"0")
        XCTAssertEqual(NewYearClockFrame(seconds:-1).display,"0")
    }

    func testNewYearRolloverWallClockAndMotionReduction() {
        XCTAssertEqual(NewYearClockFrame.rolloverFraction(remaining:3599,reducedMotion:false,paused:false),0)
        XCTAssertGreaterThan(NewYearClockFrame.rolloverFraction(remaining:3598.83,reducedMotion:false,paused:false),0)
        XCTAssertEqual(NewYearClockFrame.rolloverFraction(remaining:3598.60,reducedMotion:false,paused:false),1)
        XCTAssertEqual(NewYearClockFrame.rolloverFraction(remaining:3598.99,reducedMotion:true,paused:false),1)
        XCTAssertEqual(NewYearClockFrame.rolloverFraction(remaining:3598.99,reducedMotion:false,paused:true),1)
        XCTAssertEqual(NewYearClockFrame.rolloverFraction(remaining:0,reducedMotion:false,paused:false),1)
        XCTAssertEqual(NewYearClockFrame.rolloverFraction(remaining:59.9,reducedMotion:false,paused:false),
                       NewYearClockFrame.rolloverFraction(remaining:9.9,reducedMotion:false,paused:false),accuracy:1e-9)
    }

    func testLegacyEveStarterMigratesToNewYearMidnight() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/Amsterdam"))
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let dec30 = try XCTUnwrap(calendar.date(from: DateComponents(year:2026,month:12,day:30)))
        let due = try XCTUnwrap(calendar.date(from: DateComponents(year:2026,month:12,day:31)))
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName:key)); defer { defaults.removePersistentDomain(forName:key) }
        let library = Library(defaults: defaults)
        var old = Countdown(title:"New Year’s Eve",theme:.fuseDisco,kind:.date,minutes:1,beganAt:dec30,dueAt:due,targetTimeZone:zone.identifier)
        old.starterKey = "eve-2026"
        library.save(old)
        library.refreshStarters(at:dec30,zone:zone)
        let eve = try XCTUnwrap(library.timers.first { $0.isNewYear })
        XCTAssertEqual(eve.id,old.id)
        XCTAssertEqual(eve.dueAt,NewYearState.nextMidnight(after:dec30,zone:zone))
        XCTAssertEqual(library.timers.filter { $0.isNewYear }.count,1)
        XCTAssertEqual(eve.eventPreset,.newYear)
        XCTAssertEqual(eve.displayTitle, Local.digits(2027))
        XCTAssertEqual(eve.playbackEventName, eve.displayTitle)
    }

    func testNewYearKeepsItsMidnightAndIdentityUntilSix() throws {
        for name in ["Europe/Amsterdam", "Asia/Kathmandu", "Pacific/Kiritimati", "America/Los_Angeles"] {
            let zone = try XCTUnwrap(TimeZone(identifier: name))
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1)))
            let six = try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 6)))
            let key = UUID().uuidString
            let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
            defer { defaults.removePersistentDomain(forName: key) }
            let initial = Library(defaults: defaults)
            initial.refreshStarters(at: midnight - 60, zone: zone)
            var event = try XCTUnwrap(initial.timers.first(where: \.isNewYear))
            event.title = "New Year’s Eve" // current-format library saved by the previous build
            initial.save(event)
            let library = Library(defaults: defaults)
            for now in [midnight - 1, midnight, midnight + 120, six - 1, six] {
                library.refreshStarters(at: now, zone: zone)
                let annual = library.timers.filter(\.isNewYear)
                XCTAssertEqual(annual.count, 1)
                let timer = try XCTUnwrap(annual.first)
                let year = now < six ? 2027 : 2028
                XCTAssertEqual(timer.id, event.id)
                XCTAssertEqual(timer.displayTitle, Local.digits(year))
                XCTAssertEqual(timer.playbackEventName, timer.displayTitle)
                XCTAssertEqual(timer.dueAt, calendar.date(from: DateComponents(year: year, month: 1, day: 1)))
                XCTAssertEqual(library.open(timer, at: now).sample(at: now).done, now >= midnight && now < six)
            }
            let saved = try XCTUnwrap(Library(defaults: defaults).timers.first(where: \.isNewYear))
            XCTAssertEqual(saved.displayTitle, Local.digits(2028))
            XCTAssertEqual(saved.id, event.id)
        }
    }

    func testCalendarStartersStayUntilSixAfterTheirEventDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for (key, month, day) in [("valentine", 2, 14), ("easter", 4, 5), ("halloween", 10, 31),
                                  ("christmas", 12, 25), ("season-3", 3, 1), ("season-12", 12, 1)] {
            let target = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: month, day: day)))
            let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: target))
            let six = StarterTimers.nextRefresh(after: nextDay, zone: calendar.timeZone)
            XCTAssertEqual(calendar.component(.hour, from: six), 6)
            XCTAssertTrue(calendar.isDate(six, inSameDayAs: nextDay))
            if key == "halloween" { XCTAssertEqual(six.timeIntervalSince(target), 31 * 3600) }
            func match(_ now: Date) -> Countdown? {
                StarterTimers.make(at: now, zone: calendar.timeZone).first { $0.starterKey == key + "-2026" }
            }
            let item = try XCTUnwrap(match(six - 1), key)
            XCTAssertEqual(item.dueAt, target)
            XCTAssertTrue(item.sample(at: six - 1).done)
            XCTAssertNil(match(six), key)
        }
    }

    func testCustomDateDoesNotRecurOrLoseItsName() throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let library = Library(defaults: defaults)
        let midnight = NewYearState.nextMidnight(after: now, zone: .current)
        var custom = Countdown(title: "Family Party", theme: .fuseDisco, kind: .date, minutes: 1,
                               beganAt: now, dueAt: midnight)
        custom.eventPreset = .newYear
        library.save(custom)
        for next in [midnight, midnight + 5 * 3600, midnight + 2 * 86400] {
            library.refreshStarters(at: next)
            let saved = try XCTUnwrap(library.timers.first { $0.id == custom.id })
            XCTAssertEqual(saved.playbackEventName, "Family Party")
            XCTAssertEqual(library.open(saved, at: next), custom)
        }
    }

    func testHalfMinuteDurationSurvivesEditsAndRestart() throws {
        for seconds in [30, 90, 630] {
            var timer = Countdown(title: "", theme: .fusePinata, kind: .duration,
                                  minutes: seconds/60, extraSeconds: seconds%60, beganAt: now,
                                  dueAt: now.addingTimeInterval(Double(seconds)))
            timer.automaticTitle = true
            XCTAssertTrue(timer.displayTitle.contains(Local.duration(seconds)))
            XCTAssertEqual(timer.sample(at: now).seconds, seconds)
            XCTAssertTrue(timer.sample(at: now.addingTimeInterval(Double(seconds))).done)
            let adjusted = timer.adjustingRemaining(by: 60, at: now)
            let saved = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(adjusted))
            let restart = saved.restarted(at: now)
            XCTAssertEqual(restart.durationSeconds, seconds)
            XCTAssertEqual(restart.sample(at: now).seconds, seconds)
        }
        let original = Countdown.duration(title: "One", minutes: 1, theme: .beams, now: now)
        let data = try JSONEncoder().encode(original)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("extraSeconds"))
        XCTAssertEqual(try JSONDecoder().decode(Countdown.self, from: data).durationSeconds, 60)
    }

    func testCountdownSizePersistence() throws {
        var timer = Countdown.duration(title: "Shoes", minutes: 13, theme: .launch, now: now)
        let legacy = try JSONEncoder().encode(timer)
        XCTAssertFalse(String(decoding: legacy, as: UTF8.self).contains("textSize"))
        XCTAssertEqual(try JSONDecoder().decode(Countdown.self, from: legacy).textSize, .standard)
        for size in CountdownTextSize.allCases {
            timer.textSizeOverride = size
            let saved = try JSONEncoder().encode(timer)
            let restored = try JSONDecoder().decode(Countdown.self, from: saved)
            XCTAssertEqual(restored.restarted(at: now).textSize, size)
            XCTAssertEqual(restored.sample(at: now).clock, "13:00")
        }
    }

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

    func testResumePreservesRemainingTimeAfterClockMovesBackward() throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let library = Library(defaults: defaults)
        let timer = Countdown.duration(title: "", minutes: 5, theme: .blocks, now: now)
        let paused = timer.toggledPause(at: now + 32.5)
        library.save(paused)
        library.remember(paused.id, at: now + 32.5)

        let resume = now - 3_600
        let restored = Library(defaults: defaults)
        let reopened = restored.open(try XCTUnwrap(restored.timers.first), at: resume)
        XCTAssertEqual(reopened, paused)
        let playing = reopened.toggledPause(at: resume)
        XCTAssertEqual(playing.dueAt.timeIntervalSince(resume), 267.5)
        XCTAssertEqual(playing.sample(at: resume).elapsed, paused.sample(at: resume).elapsed)
        XCTAssertTrue(playing.sample(at: resume + 267.5).done)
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

    func testUnknownSceneDoesNotHideOtherTimersOrGetOverwritten() throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let first = Countdown.duration(title: "Shoes", minutes: 5, theme: .launch, now: now)
        let future = Countdown.duration(title: "Reading", minutes: 10, theme: .dusk, now: now)
        let last = Countdown.duration(title: "Cleanup", minutes: 3, theme: .blocks, now: now)
        let data = try JSONEncoder().encode([first, future, last])
        let raw = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "dusk", with: "futureTheme")
        defaults.set(Data(raw.utf8), forKey: Library.key)

        let library = Library(defaults: defaults)
        XCTAssertEqual(library.timers, [first, last])
        let paused = first.toggledPause(at: now + 13)
        library.save(paused)
        library.remember(paused.id, at: now + 13)
        let reopened = Library(defaults: defaults)
        XCTAssertEqual(reopened.lastPlayedID, paused.id)
        XCTAssertEqual(reopened.timers, [paused, last])
        let saved = try XCTUnwrap(defaults.data(forKey: Library.key))
        let recovered = String(decoding: saved, as: UTF8.self).replacingOccurrences(of: "futureTheme", with: "dusk")
        XCTAssertEqual(try JSONDecoder().decode([Countdown].self, from: Data(recovered.utf8)), [paused, future, last])
    }
}

extension TimerModelTests {
    func testLightShowUsesItsOwnFiveStarMesh() {
        let scene = WorldScene.scene(for: .beams)
        XCTAssertEqual(scene, .lightShow)
        let mesh = scene.geometry()
        XCTAssertEqual(Set(mesh.vertices.map { $0.surface.x }), [0, 1, 2, 3, 4])
        XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
        XCTAssertLessThan(mesh.bounds.0.z, 0)
        XCTAssertGreaterThan(mesh.bounds.1.z, 0)
        XCTAssertTrue(mesh.vertices.allSatisfy { abs(simd_length($0.normal) - 1) < 0.001 })
    }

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

extension TimerModelTests {
    func testSeasonalWindowsAndRollover() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        func options(_ month: Int, _ day: Int) -> [Countdown] {
            let date = calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 18))!
            return StarterTimers.make(at: date, zone: zone)
        }
        func names(_ m: Int, _ d: Int) -> [String] { options(m, d).dropFirst(4).dropLast().map(\.title) }
        XCTAssertEqual(names(1, 1), ["2027", "Valentine’s Day"])
        XCTAssertEqual(names(2, 9), ["2027", "Valentine’s Day"])
        XCTAssertEqual(names(2, 10), ["2027", "Valentine’s Day", "Easter"])
        XCTAssertEqual(names(2, 13), ["2027", "Valentine’s Day", "Easter"])
        XCTAssertEqual(names(2, 14), ["2027", "Valentine’s Day", "Easter"])
        XCTAssertEqual(names(4, 5), ["2027", "Easter"])
        XCTAssertEqual(names(4, 6), ["2027"])
        XCTAssertEqual(names(8, 31), ["2027"])
        XCTAssertEqual(names(9, 1), ["Christmas", "2027"])
        XCTAssertEqual(names(10, 1), ["Christmas", "2027", "Halloween"])
        XCTAssertEqual(names(10, 31), ["Christmas", "2027", "Halloween"])
        XCTAssertEqual(names(11, 1), ["Christmas", "2027"])
        XCTAssertEqual(names(12, 24), ["Christmas", "2027"])
        XCTAssertEqual(names(12, 25), ["Christmas", "2027"])
        XCTAssertEqual(names(12, 31), ["2027"])
        XCTAssertEqual(options(3, 1).last?.title, "First Day of Spring")
        let next = try XCTUnwrap(options(12, 2).last)
        XCTAssertEqual(next.dueAt, calendar.date(from: DateComponents(year: 2027, month: 3, day: 1)))
    }

    func testStartersOrderDeletionAndReturnPolicy() throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let library = Library(defaults: defaults)
        library.refreshStarters(at: now)
        let initial = library.timers
        XCTAssertEqual(initial.prefix(4).map(\.minutes), [5, 15, 20, 30])
        XCTAssertTrue(initial.prefix(4).allSatisfy { $0.ready == true })
        library.remove(initial[0].id)
        library.move(initial[3].id, to: 0)
        let stored = Library(defaults: defaults)
        stored.refreshStarters(at: now)
        XCTAssertEqual(stored.timers, library.timers)
        XCTAssertEqual(stored.timers.first?.id, initial[3].id)
        XCTAssertFalse(stored.timers.contains { $0.id == initial[0].id })
        let random = stored.open(initial[3], at: now)
        XCTAssertNotEqual(random.theme, initial[3].theme)
        XCTAssertEqual(stored.open(random, at: now + 1200), random)
        let fresh = stored.open(random, at: now + 2401)
        XCTAssertNotEqual(fresh.theme, random.theme)
        XCTAssertEqual(fresh.sample(at: now + 2401).seconds, 1800)
        let paused = fresh.toggledPause(at: now + 2420)
        stored.save(paused)
        XCTAssertEqual(Library(defaults: defaults).open(paused, at: now + 2430), paused)
        _ = stored.open(initial[1], at: now + 2431)
        let restart = stored.open(paused, at: now + 2432)
        XCTAssertFalse(restart.isPaused)
        XCTAssertEqual(restart.sample(at: now + 2432).seconds, 1800)
        let date = try XCTUnwrap(initial.last)
        XCTAssertEqual(stored.open(date, at: now + 4432), date)
    }

    func testRemoteMinuteBoundsPauseAndBeat() {
        let timer = Countdown.duration(title: "Test", minutes: 1, theme: .coaster, now: now)
        let more = timer.adjustingRemaining(by: 60, at: now + 8)
        XCTAssertEqual(more.sample(at: now + 8).seconds, 112)
        let paused = timer.toggledPause(at: now + 3).adjustingRemaining(by: -60, at: now + 50)
        XCTAssertEqual(paused.sample(at: now + 100).seconds, 10)
        XCTAssertEqual(paused.finalBeat(at: now + 100).intensity, 0.1)
        XCTAssertEqual(paused.toggledPause(at: now + 100).sample(at: now + 109).seconds, 1)
        XCTAssertEqual(paused.restarted(at: now).sample(at: now).seconds, 60)
        XCTAssertEqual(timer.finalBeat(at: now + 49).intensity, 0)
        XCTAssertEqual(timer.finalBeat(at: now + 59).intensity, 1)
        XCTAssertEqual(timer.finalBeat(at: now + 60).intensity, 0)
    }

    func testSubtractingTimeCannotRewindTheFinalCountdown() {
        let timer = Countdown.duration(title: "", minutes: 1, theme: .coaster, now: now)
        for remaining in [10.0, 9.75, 1, 0.2, 0] {
            let clock = timer.dueAt - remaining
            XCTAssertEqual(timer.adjustingRemaining(by: -60, at: clock), timer)
            let paused = timer.toggledPause(at: clock)
            XCTAssertEqual(paused.adjustingRemaining(by: -60, at: clock + 90), paused)
        }
        XCTAssertEqual(timer.adjustingRemaining(by: 60, at: now + 59).sample(at: now + 59).seconds, 61)
    }
}

extension TimerModelTests {
    func testFuseRopeIsSmoothVisibleAndEvenlySpaced() {
        let aspect: Float = 16/9
        let reference = FuseRope(seed: 42, aspect: aspect).vertices
        XCTAssertEqual(reference, FuseRope(seed: 42, aspect: aspect).vertices)
        XCTAssertNotEqual(reference, FuseRope(seed: 43, aspect: aspect).vertices)
        for seed: UInt32 in Array(0..<64) + [.max] {
            let rope = FuseRope(seed: seed, aspect: aspect)
            XCTAssertEqual(rope.vertices.count, FuseRope.segments+1)
            let spacing = rope.length / Float(FuseRope.segments)
            XCTAssertTrue(rope.vertices.allSatisfy { v in
                abs(v.x) < aspect-0.06 && abs(v.y) < 0.94 &&
                hypot(v.x,v.y) > 0.49
            }, "Rope outside safe area or over artwork for seed \(seed)")
            XCTAssertTrue(zip(rope.vertices, rope.vertices.dropFirst()).allSatisfy { a,b in
                let distance = hypot(b.x-a.x,b.y-a.y)
                return abs(distance-spacing) < spacing*0.04 && a.z*b.z+a.w*b.w > 0.90
            }, "Uneven speed or kink for seed \(seed)")
        }
    }

    func testFuseSoundAndLayoutSurvivePauseReopenAndAdjustment() throws {
        var timer = Countdown.duration(title: "Dragon", minutes: 5, theme: .fuseDragon, now: now)
        let legacy = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        XCTAssertNil(legacy.fuseSound)
        XCTAssertEqual(legacy.fuseRun, timer.fuseRun)
        timer.fuseSound = true
        timer.fuseSeed = 765
        let paused = timer.toggledPause(at: now+20)
        let reopened = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(paused))
        let resumed = reopened.toggledPause(at: now+90).adjustingRemaining(by: 60, at: now+91)
        XCTAssertEqual(resumed.fuseRun, timer.fuseRun)
        XCTAssertEqual(resumed.fuseSoundName, timer.fuseSoundName)
        XCTAssertEqual(resumed.fuseSound, true)
        let next = legacy.restarted(at: now+100)
        XCTAssertNotNil(next.fuseSeed)
        XCTAssertNil(next.fuseSound)
        XCTAssertEqual(resumed.restarted(at: now+100).fuseSound, true)
        var names = Set<String>()
        for seed: UInt32 in 0..<3 {
            timer.fuseSeed = seed
            names.insert(timer.fuseSoundName)
        }
        XCTAssertEqual(names, ["FuseHiss","FuseCrackle","FuseFizz"])
    }
}

extension TimerModelTests {
    func testFuseReachesOpaqueEdgeFromEveryCornerWithoutBurningThroughIt() throws {
        // Use an offset silhouette with a transparent border and soft halo.
        let center = SIMD2<Float>(0.09,-0.06)
        func radius(_ point: SIMD2<Float>) -> Float {
            let delta = point-center
            return hypot(delta.x, delta.y)
        }
        let contacts = FuseRope.Contacts(size: SIMD2(1.42,1.29)) { p in
            radius(p) <= 0.44 ? 255 : (radius(p) < 0.52 ? 36 : 0)
        }
        var corners = Set<Int>()
        for seed: UInt32 in 0..<32 {
            let rope = FuseRope(seed: seed, aspect: 16/9, contacts: contacts)
            let last = try XCTUnwrap(rope.vertices.last)
            let point = SIMD2(last.x,last.y)
            let tangent = SIMD2(last.w,-last.z)
            corners.insert((last.x > 0 ? 1 : 0) + (last.y > 0 ? 2 : 0))
            XCTAssertEqual(radius(point), 0.44, accuracy: 0.0031)
            XCTAssertLessThan(radius(point+tangent*0.042), 0.42)
            XCTAssertTrue(rope.vertices.dropLast().allSatisfy { radius(SIMD2($0.x,$0.y)) > 0.44 })
            let spacing = rope.length / Float(FuseRope.segments)
            XCTAssertTrue(zip(rope.vertices,rope.vertices.dropFirst()).allSatisfy { a,b in
                abs(hypot(a.x-b.x,a.y-b.y)-spacing) < spacing*0.04 && a.z*b.z+a.w*b.w > 0.90
            })
        }
        XCTAssertEqual(corners.count, 4)
    }
}

extension TimerModelTests {
    func testFuseFinishMovesTwiceAndSettlesInsideFrame() {
        for style in FuseStyle.allCases {
            func pose(_ age: Double, calm: Bool = false) -> FuseFinishPose {
                FuseFinishPose.sample(style: style, age: age, calm: calm)
            }
            let rest = FuseFinishPose()
            for age in [-1.0, 0, 1.6, 1.85, 3.35, 7, 60] {
                XCTAssertEqual(pose(age), rest, "\(style) at \(age)")
            }
            XCTAssertNotEqual(pose(0.46), rest)
            XCTAssertNotEqual(pose(2.31), rest)
            for tick in 0...210 {
                let seconds = Double(tick) / 60
                XCTAssertEqual(pose(seconds, calm: true), rest)
                let frame = pose(seconds)
                let c = abs(cos(frame.angle)) * frame.scale
                let s = abs(sin(frame.angle)) * frame.scale
                // Largest possible fitted artwork, including its transparent corners.
                XCTAssertLessThan(abs(frame.offset.y) + 0.645 * c + 0.785 * s, 0.97)
                XCTAssertLessThan(abs(frame.offset.x) + 0.785 * c + 0.645 * s, 1.65)
            }
        }
    }
}

extension TimerModelTests {
    func testFuseMaterialSelectionAndShuffle() throws {
        var timer = Countdown.duration(title: "Dragon", minutes: 5, theme: .fuseDragon, now: now)
        let legacy = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        XCTAssertNil(legacy.fuseMaterial)
        var seen = Set<FuseMaterial>()
        for seed in 0..<32 {
            timer.fuseSeed = UInt32(seed) << 12
            seen.insert(timer.activeFuseMaterial)
            XCTAssertEqual(timer.toggledPause(at: now+1).activeFuseMaterial, timer.activeFuseMaterial)
        }
        XCTAssertEqual(seen, Set(FuseMaterial.allCases))
        for material in FuseMaterial.allCases {
            timer.fuseMaterial = material
            let saved = try JSONEncoder().encode(timer)
            let reopened = try JSONDecoder().decode(Countdown.self, from: saved)
            XCTAssertEqual(reopened.restarted(at: now+10).activeFuseMaterial, material)
        }
    }
}

extension TimerModelTests {
    func testTimerSuggestion() throws {
        let request = try XCTUnwrap(TimerRequest("18 minutes for Sam bedtime"))
        let query = try XCTUnwrap(TimerSuggestion(request, currentSize: .large))
        XCTAssertEqual(query.seconds, 1080)
        XCTAssertEqual(query.cues, ["sleep"])
        XCTAssertEqual(query.size, 125)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(query), as: UTF8.self).lowercased().contains("sam"))
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let latency = SuggestionLatency(defaults: defaults)
        for _ in 0..<5 { latency.record(seconds: 5, at: now) }
        XCTAssertFalse(latency.shouldSkip(at: now))
        latency.record(seconds: 6, at: now)
        XCTAssertTrue(SuggestionLatency(defaults: defaults).shouldSkip(at: now))
        XCTAssertFalse(latency.shouldSkip(at: now.addingTimeInterval(1800)))
    }

    func testTimerTitleCase() {
        let english = Locale(identifier: "en_US")
        XCTAssertEqual(TimerName.titleCase("get ready for bed", locale: english), "Get Ready for Bed")
        XCTAssertEqual(TimerName.titleCase("emma’s big day! 🎉", locale: english), "Emma’s Big Day! 🎉")
        XCTAssertEqual(TimerName.titleCase("LEGO and iPad", locale: english), "LEGO and iPad")
        XCTAssertEqual(TimerName.titleCase("izmir", locale: Locale(identifier: "tr_TR")), "İzmir")
        XCTAssertEqual(TimerName.titleCase("ύπνο", locale: Locale(identifier: "el_GR")), "Ύπνο")
        XCTAssertEqual(TimerName.titleCase(""), "")
        XCTAssertEqual(TimerRequest("20 minute Emma's LEGO challenge timer")?.name, "Emma's LEGO Challenge")
    }

    func testTimerRequests() throws {
        let plain = try XCTUnwrap(TimerRequest("20-minute countdown timer"))
        XCTAssertEqual(plain.minutes, 20)
        XCTAssertEqual(plain.name, "")
        XCTAssertEqual(plain.theme, .beams)
        let bedtime = try XCTUnwrap(TimerRequest("18-minute bedtime timer"))
        XCTAssertEqual(bedtime.minutes, 18)
        XCTAssertEqual(bedtime.name, "Bedtime")
        XCTAssertEqual(bedtime.theme, .dusk)
        XCTAssertEqual(TimerRequest("Set a timer for eighteen minutes for bedtime."), bedtime)
        XCTAssertEqual(TimerRequest("a twenty-five minute cleanup timer")?.minutes, 25)
        XCTAssertEqual(TimerRequest("Cleanup for 5 min")?.theme, .blocks)
        XCTAssertEqual(TimerRequest("Start a 15 minute roller coaster timer")?.theme, .coaster)
        XCTAssertEqual(TimerRequest("one hour and ten minutes for reading")?.minutes, 70)
        XCTAssertEqual(TimerRequest("30min random timer")?.random, true)
        XCTAssertEqual(TimerRequest("24 hours")?.minutes, 1440)
        for invalid in ["", "timer", "zero minutes", "1.5 minutes", "2 minutes 30 seconds",
                        "18 or 20 minutes", "-5 minutes", "5 minutes or 10 minutes", "half an hour"] {
            XCTAssertNil(TimerRequest(invalid), invalid)
        }
    }

    func testStillKeysOnlyFollowVisualChanges() {
        var timer = Countdown.duration(title: "Bed", minutes: 18, theme: .dusk, now: now)
        let key = StillKey(timer)
        timer.title = "Night"
        timer.fuseSeed = 123
        XCTAssertEqual(key, StillKey(timer.toggledPause(at: now+1)))
        timer.theme = .fuseDragon
        timer.fuseMaterial = .rose
        let rose = StillKey(timer)
        XCTAssertNotEqual(key, rose)
        timer.fuseMaterial = .jade
        XCTAssertNotEqual(rose, StillKey(timer))
        timer.theme = .coaster
        let original = StillKey(timer)
        timer.ride = RideAppearance(seed: 1234)
        XCTAssertNotEqual(original, StillKey(timer))
    }
}

extension TimerModelTests {
    func testBedtimeStarterUpgradePreservesExistingTimers() throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let library = Library(defaults: defaults)
        library.refreshStarters(at: now)
        var bed = try XCTUnwrap(library.timers.first { $0.starterKey == "bedtime" })
        XCTAssertEqual(bed.theme, .goodnight)
        XCTAssertEqual(bed.minutes, 20)
        XCTAssertEqual(StillKey(bed).theme, .clockMoonCastle)
        XCTAssertEqual(bed.finalBeat(at: bed.dueAt - 1).intensity, 0)
        bed = library.open(bed, at: now).toggledPause(at: now + 30)
        bed.theme = .dusk
        library.save(bed)
        let custom = Countdown.duration(title: "Nighttime", minutes: 20, theme: .dusk, now: now)
        library.save(custom)
        let stored = Library(defaults: defaults)
        stored.refreshStarters(at: now + 60)
        bed.theme = .goodnight
        XCTAssertEqual(stored.timers.first { $0.id == bed.id }, bed)
        XCTAssertEqual(stored.timers.first { $0.id == custom.id }, custom)
        XCTAssertEqual(stored.open(bed, at: now + 60), bed)
    }

    func testBedtimeWindowsGoDarkEveryFivePercent() {
        for span in [30.0,300,1200,2400,86400] {
            for seed: UInt32 in [0,42,.max] {
                var previous = Array(repeating:1.0,count:20)
                for step in 0...2000 {
                    let remaining = span * Double(2000-step)/2000
                    let scene = BedtimeLights(progress:1-remaining/span,seed:seed)
                    let lights = scene.rooms.indices.map { scene.light(at:$0) }
                    XCTAssertEqual(lights.filter { $0 > 0 }.count,20-step/100)
                    XCTAssertTrue(zip(previous,lights).allSatisfy { $0 >= $1 && $1 >= 0 })
                    XCTAssertEqual(scene.slot,min(19,step/100))
                    previous = lights
                }
            }
        }
    }

    func testCastleStory() throws {
        func frame(_ t: Double, _ span: Double, _ seed: UInt32) -> BedtimeLights {
            BedtimeLights(progress: t / span, seed: seed)
        }
        let start = frame(0,1200,42)
        XCTAssertEqual(start.rooms.sorted(),Array(0..<20))
        XCTAssertNotEqual(start.rooms,frame(0,1200,43).rooms)
        for t in 0..<1200 {
            let story = frame(Double(t),1200,42)
            XCTAssertEqual(story.rooms,start.rooms)
            XCTAssertEqual(story.chapter,t/60)
            XCTAssertEqual(story.slot,story.chapter)
            XCTAssertGreaterThan(story.light(at:story.slot),0)
            XCTAssertLessThan(story.phase,1)
        }
        XCTAssertEqual(frame(1200,1200,42).phase,1)
        XCTAssertEqual(frame(300,300,42).chapter,19)
        XCTAssertEqual(frame(1200,2400,42).chapter,10)
        let now = Date()
        let timer = Countdown.duration(title: "Castle", minutes: 20, theme: .clockMoonCastle, now: now).restarted(at: now)
        XCTAssertNotNil(timer.storySeed)
        XCTAssertEqual(try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer)).storySeed, timer.storySeed)
    }
}

extension TimerModelTests {
    func testLocalizedDurationUnitsAndDigits() {
        for (locale, input, minutes, hours, expected) in [
            ("ja", "18分", "分間 分", "時間", 18),
            ("ar", "١٨ دقيقة", "دقيقة دقائق", "ساعة ساعات", 18),
            ("hi", "१८ मिनट", "मिनट", "घंटा घंटे", 18),
            ("fr", "1 heure 20 minutes", "minute minutes", "heure heures", 80),
            ("zh_Hant", "1小時30分鐘", "分鐘 分", "小時", 90),
            ("de", "achtzehn Minuten", "minute minuten", "stunde stunden", 18)
        ] {
            let normalized = TimerRequest.normalize(input, locale: Locale(identifier: locale),
                                                    minutes: minutes, hours: hours)
            XCTAssertEqual(TimerRequest(normalized)?.minutes, expected, locale)
        }
    }

    func testCustomNamesAndGregorianEventsSurviveLocaleChanges() {
        let item = Countdown.duration(title: "Christmas", minutes: 12, theme: .snow, now: now)
        XCTAssertEqual(item.displayTitle, item.title)
        var alternate = Calendar(identifier: .islamicCivil)
        alternate.timeZone = .gmt
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .gmt
        XCTAssertEqual(EventPreset.christmas.date(after: now, calendar: alternate),
                       EventPreset.christmas.date(after: now, calendar: gregorian))
    }
}

extension TimerModelTests {
    func testFuseImpactCompressesReboundsAndSettles() {
        for style in FuseStyle.allCases {
            func pose(_ age: Double) -> FuseFinishPose {
                FuseFinishPose.explosion(style: style, age: age, calm: false)
            }
            XCTAssertEqual(pose(0), FuseFinishPose())
            XCTAssertLessThan(pose(0.045).scale, 0.9)
            XCTAssertGreaterThan(pose(0.17).scale, 1.2)
            XCTAssertGreaterThan(pose(2.02).scale, 1.15)
            XCTAssertEqual(pose(3.35), FuseFinishPose())
            for tick in 0...210 {
                let age = Double(tick) / 60
                let p = pose(age)
                XCTAssertEqual(FuseFinishPose.explosion(style: style, age: age, calm: true), FuseFinishPose())
                let extent = 0.645 * abs(cos(p.angle)) + 0.785 * abs(sin(p.angle))
                XCTAssertLessThan(abs(p.offset.y) + p.scale * extent, 1.0, "\(style) at \(age)")
            }
        }
    }
}

extension TimerModelTests {
    func testFuseSpoolShowsFullPathAndBurnsByRemainingTime() {
        for span in [12.0, 60, 180, 181, 300, 600, 1800, 86400] {
            for seconds in [span, span/2, 180.01, 180, 179, 178.99, 0.01, 0] where seconds <= span {
                let spool = FuseSpool(span: span, progress: 1 - seconds/span)
                let turns = Double(spool.first+1) - Double(spool.progress)*Double(spool.count)
                XCTAssertEqual(turns, seconds/min(180,span), accuracy: 0.00002)
                XCTAssertEqual(Double(spool.rate)*Double(spool.count), 1/min(180,span), accuracy: 0.000001)
                XCTAssertEqual(spool.count, Int(ceil(span/180)))
                XCTAssertLessThanOrEqual(spool.liveEnd, spool.count)
                XCTAssertGreaterThanOrEqual(spool.liveEnd, Int(spool.progress * Float(spool.count)))
                XCTAssertTrue((0...1).contains(spool.progress))
            }
        }
        let halfHour = FuseSpool(span: 1800, progress: 0)
        XCTAssertEqual(halfHour.first + 1, 10)
        let path = halfHour.path(seed: 172, aspect: 16/9, contacts: nil)
        XCTAssertEqual(path.count, halfHour.segments + 1)
        let next = FuseSpool(span: 1800, progress: 182/1800)
        let advanced = next.path(seed: 172, aspect: 16/9, contacts: nil)
        XCTAssertEqual(path, advanced)
        XCTAssertEqual(next.progress, Float(182.0/1800), accuracy: 0.00001)
        XCTAssertEqual(FuseSpool(span: 120, progress: 0).path(seed: 172, aspect: 16/9, contacts: nil),
                       FuseRope(seed: 172, aspect: 16/9).vertices)
    }

    func testFuseSectionsCanDoubleBackIndependently() {
        var localPieces = 0
        var traversals = 0
        var interior = 0
        for seed: UInt32 in 0..<32 {
            let turns = (0..<10).map { FuseRope(seed: seed, aspect: 16/9, turn: $0).vertices }
            for (previous, next) in zip(turns, turns.dropFirst()) {
                let start = previous[0], end = next.last!
                XCTAssertEqual(start.x, end.x, accuracy: 0.00001)
                XCTAssertEqual(start.y, end.y, accuracy: 0.00001)
                XCTAssertGreaterThan(start.z*end.z + start.w*end.w, 0.90)
            }
            for path in turns {
                let crossings = zip(path, path.dropFirst()).filter { $0.x * $1.x < 0 }.count
                if crossings == 0 { localPieces += 1 }
                if crossings >= 2 { traversals += 1 }
                if path.contains(where: { abs($0.x) < 0.81 && abs($0.y) < 0.67 }) { interior += 1 }
            }
        }
        XCTAssertGreaterThan(localPieces, 0)
        XCTAssertGreaterThan(traversals, 0)
        XCTAssertGreaterThan(interior, 100)
    }

    func testFuseRepeatsCoincidentLoopsForVeryLongTimers() {
        let span = Double(Countdown.maximumMinutes) * 60
        let spool = FuseSpool(span: span, progress: 0)
        XCTAssertEqual(spool.count, 480)
        for index in [0, 1, 119] {
            XCTAssertEqual(FuseRope(seed: 172, aspect: 16/9, turn: 479-index).vertices,
                           FuseRope(seed: 172, aspect: 16/9, turn: 359-index).vertices)
        }
        let final = FuseSpool(span: span, progress: 1 - 90/span)
        XCTAssertEqual((1 - final.progress) * Float(final.count), 0.5, accuracy: 0.00002)
    }

    func testFuseSpoolJoinsAndFinalContact() {
        let contacts = FuseRope.Contacts(size: SIMD2(1.3,1.3)) { hypot($0.x, $0.y) < 0.56 ? 255 : 0 }
        for seed: UInt32 in 0..<32 {
            let spool = FuseSpool(span: 720, progress: 0)
            let path = spool.path(seed: seed, aspect: 16/9, contacts: contacts)
            XCTAssertTrue(path.dropLast(FuseRope.segments).allSatisfy {
                abs($0.x) < 1.72 && abs($0.y) < 0.94 && hypot($0.x,$0.y) > 0.49
            })
            XCTAssertTrue(zip(path,path.dropFirst()).allSatisfy { a,b in
                let step = hypot(a.x-b.x,a.y-b.y)
                return step > 0.002 && step < 0.025 && a.z*b.z+a.w*b.w > 0.90
            }, "Kink or gap for seed \(seed)")
            let tip = path.last!
            XCTAssertEqual(hypot(tip.x,tip.y), 0.56, accuracy: 0.004)
        }
    }
}

extension TimerModelTests {
    func testPlaybackShowsOnlyTheDateEventName() {
        var event = Countdown(title: "Christmas", theme: .fuseChristmasTree, kind: .date,
                              minutes: 1, beganAt: now, dueAt: now+86400)
        event.starterKey = "christmas-2026"
        XCTAssertEqual(event.playbackEventName, tr("Christmas Day"))
        event.starterKey = "eve-2026"
        event.title = "New Year’s Eve"
        XCTAssertEqual(event.playbackEventName, Local.digits(event.newYearCalendar.component(.year, from: event.dueAt), 4))
        event.starterKey = nil
        event.automaticTitle = true
        event.eventPreset = .christmas
        event.title = "Christmas · Dec 25 · 12:00 AM · Christmas Tree"
        XCTAssertEqual(event.playbackEventName, tr("Christmas Day"))
        event.eventPreset = .vacation
        XCTAssertEqual(event.playbackEventName, tr("Vacation"))
        event.automaticTitle = false
        event.title = "Trip · Day One"
        XCTAssertEqual(event.playbackEventName, "Trip · Day One")
        event.eventPreset = nil
        event.automaticTitle = true
        XCTAssertEqual(event.playbackEventName, event.targetLabel(compact: true))
        event.kind = .duration
        XCTAssertNil(event.playbackEventName)
    }
}

extension TimerModelTests {
    func testExtendedDurationAndLegacyReadoutSizes() throws {
        XCTAssertEqual(CountdownTextSize.allCases.map(\.scale), [0.5, 1, 2, 4, 8])
        let legacySizes: [(Int, CountdownTextSize)] = [(75, .small), (100, .standard), (125, .large), (150, .extraLarge)]
        for (legacy, current) in legacySizes {
            XCTAssertEqual(try JSONDecoder().decode(CountdownTextSize.self, from: Data(String(legacy).utf8)), current)
        }
        let minutes = Countdown.maximumMinutes
        XCTAssertEqual(minutes, 999_999)
        let timer = Countdown.duration(title: "Maximum", minutes: minutes + 1, theme: .beams, now: now)
        XCTAssertEqual(timer.minutes, minutes)
        XCTAssertEqual(timer.sample(at: now).seconds, 59_999_940)
        XCTAssertEqual(timer.sample(at: now).clock, [Local.digits(16_666), Local.digits(39), Local.digits(0, 2)].joined(separator: ":"))
        XCTAssertEqual(TimerRequest("999999 minutes")?.minutes, minutes)
        XCTAssertNil(TimerRequest("1000000 minutes"))
        XCTAssertEqual(timer.adjustingRemaining(by: 10, at: now).dueAt, timer.dueAt)
    }

    func testReadoutFitNeverDropsDigits() {
        let wholeReadout = CGSize(width: 912, height: 175)
        for viewport in [CGSize(width: 1_690, height: 756), CGSize(width: 270, height: 120)] {
            for size in CountdownTextSize.allCases {
                let scale = CountdownReadoutFit.scale(requested: size.scale, content: wholeReadout, available: viewport)
                XCTAssertGreaterThan(scale, 0)
                XCTAssertLessThanOrEqual(scale, size.scale)
                XCTAssertLessThanOrEqual(wholeReadout.width * scale, viewport.width + 0.000_001)
                XCTAssertLessThanOrEqual(wholeReadout.height * scale, viewport.height + 0.000_001)
            }
        }
    }
}

extension TimerModelTests {
    func testWebSlingConfigurationIsPersistedAndOptIn() throws {
        let now = Date(timeIntervalSinceReferenceDate: 700)
        var timer = Countdown.duration(title: "Quiet time", minutes: 5, theme: .webSling, now: now)
        timer.webSlingLook = .init(world: .snowfield, activity: .cabin)
        timer.webSlingSeed = 15
        let roundTrip = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        XCTAssertEqual(roundTrip.webSlingLook, timer.webSlingLook)
        XCTAssertEqual(roundTrip.activeWebSlingSeed, 15)
        XCTAssertEqual(LookCategory.category(for: roundTrip.theme), .webSling)
        XCTAssertEqual(LookCategory.webSling.first, roundTrip.theme)
        XCTAssertEqual(roundTrip.restarted(at: now + 4).webSlingLook, timer.webSlingLook)
        XCTAssertEqual(roundTrip.restarted(at: now + 4).theme, .webSling)
        XCTAssertNotEqual(Theme.suggest(for: Theme.webSling.title, kind: .duration), .webSling)
        timer.theme = .beams
        timer.randomLook = true
        for _ in 0..<250 { XCTAssertNotEqual(timer.restarted(at: now + 4).theme, .webSling) }
    }

    @MainActor
    func testBundledWebSlingStartsAndStopsNativeFrames() async throws {
        let scene = WebSlingScene()
        let look = WebSlingLook(world: .meadow, activity: .explore)
        await scene.show(seed: 172, look: look, animate: false)
        XCTAssertTrue(scene.ready)
        XCTAssertEqual(scene.frameCount, 1)
        XCTAssertGreaterThan(scene.scene.rootNode.childNodes.count, 4)
        let ongoing = Task { await scene.show(seed: 172, look: look, animate: true) }
        for _ in 0..<50 where scene.frameCount < 3 { try await Task.sleep(for: .milliseconds(40)) }
        ongoing.cancel()
        await ongoing.value
        XCTAssertGreaterThan(scene.frameCount, 2)
        let pausedKit = try XCTUnwrap(scene.kit)
        XCTAssertEqual(pausedKit.health, 10)
        XCTAssertEqual(pausedKit.food, 10)
        for block in pausedKit.slots.compactMap({ $0 }) {
            XCTAssertNotNil(WebslingTVMeshBuilder.texture(block.top))
            XCTAssertNotNil(WebslingTVMeshBuilder.texture(block.side))
        }
        let pausedFrames = scene.frameCount
        await scene.show(seed: 172, look: look, animate: false)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(scene.frameCount, pausedFrames)
        XCTAssertEqual(scene.kit, pausedKit)
        await scene.reveal(animated: false)
        XCTAssertEqual(scene.frameCount, pausedFrames)
        XCTAssertEqual(scene.camera.eulerAngles.x, -0.71, accuracy: 0.001)
        let initial = try await WebslingTVBridge().invoke("start", arguments: ["172", "meadow", "explore", "builder"], as: WebslingTVFrame.self)
        XCTAssertEqual(scene.camera.position.z - initial.overview[2], 19 * 0.42, accuracy: 0.01)
    }
}

import SceneKit
import UIKit

extension TimerModelTests {
    @MainActor
    func testWebSlingMinuteJumpsDuringPlayback() async throws {
        let scene = WebSlingScene()
        let look = WebSlingLook(world: .meadow, activity: .cabin)
        scene.runDuration = 300
        let deadline = Date.now + 180
        scene.countdownDeadline = deadline
        let playback = Task { await scene.show(seed: 2, look: look, animate: true, buildSeconds: 180) }
        defer { playback.cancel() }

        func waitForFrames() async throws {
            // A request already in flight can still carry the previous deadline.
            let target = scene.frameCount + 3
            let timeout = ContinuousClock.now.advanced(by: .seconds(4))
            while scene.frameCount < target && ContinuousClock.now < timeout {
                try await Task.sleep(for: .milliseconds(20))
            }
            XCTAssertGreaterThanOrEqual(scene.frameCount, target)
        }

        try await waitForFrames()
        let original = scene.blocksPlaced
        XCTAssertGreaterThan(original, 0)
        scene.countdownDeadline = deadline - 60
        try await waitForFrames()
        let ahead = scene.blocksPlaced
        // This cabin places about 100 blocks in this minute. Ordinary
        // camera motion or a few swings must not count as a seek.
        XCTAssertGreaterThan(ahead - original, 50)
        scene.countdownDeadline = deadline
        try await waitForFrames()
        XCTAssertGreaterThan(ahead - scene.blocksPlaced, 50)
        XCTAssertGreaterThanOrEqual(scene.blocksPlaced, original)
    }

    @MainActor
    func testWebSlingSeeksWhilePausedAndRestoresOnReopen() async throws {
        let look = WebSlingLook(world: .meadow, activity: .cabin)
        let paused = Countdown.duration(title: "", minutes: 5, theme: .webSling, now: now)
            .toggledPause(at: now + 120)
        func show(_ timer: Countdown, on scene: WebSlingScene) async {
            scene.runDuration = TimeInterval(timer.durationSeconds)
            scene.countdownDeadline = timer.dueAt
            await scene.show(seed: 22, look: look, animate: false,
                             buildSeconds: timer.dueAt.timeIntervalSince(timer.pausedAt ?? now))
        }

        let scene = WebSlingScene()
        await show(paused, on: scene)
        XCTAssertTrue(scene.ready)
        let blocks = scene.blocksPlaced
        let position = scene.camera.simdPosition
        let kit = try XCTUnwrap(scene.kit)
        XCTAssertGreaterThan(blocks, 0)

        let ahead = paused.adjustingRemaining(by: -60, at: now + 400)
        await show(ahead, on: scene)
        XCTAssertGreaterThan(scene.blocksPlaced, blocks)
        XCTAssertEqual(scene.frameCount, 2)
        let reopened = WebSlingScene()
        await show(ahead, on: reopened)
        XCTAssertEqual(reopened.blocksPlaced, scene.blocksPlaced)
        XCTAssertEqual(reopened.camera.simdPosition, scene.camera.simdPosition)
        XCTAssertEqual(reopened.kit, scene.kit)

        let back = ahead.adjustingRemaining(by: 60, at: now + 450)
        await show(back, on: scene)
        XCTAssertEqual(scene.blocksPlaced, blocks)
        XCTAssertEqual(scene.camera.simdPosition, position)
        XCTAssertEqual(scene.kit, kit)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(scene.frameCount, 3)
    }

    @MainActor
    func testWebSlingArchitecturalFraming() async throws {
        for (seed, activity) in [(UInt32(20),WebSlingLook.Activity.cabin),(UInt32(7),.tower),(UInt32(8),.tower)] {
            let model = WebSlingScene()
            let look = WebSlingLook(world: .meadow, activity: activity)
            await model.show(seed: seed, look: look, animate: false)
            XCTAssertTrue(model.ready)
            XCTAssertNotNil(model.kit)
            if seed == 8 {
                XCTAssertEqual(model.camera.camera?.zFar, 190)
                let play = Task { await model.show(seed: seed, look: look, animate: true) }
                let deadline = ContinuousClock.now.advanced(by: .seconds(10))
                while model.blocksPlaced == 0 && ContinuousClock.now < deadline {
                    try await Task.sleep(for: .milliseconds(20))
                }
                play.cancel()
                await play.value
                XCTAssertGreaterThan(model.blocksPlaced, 0)
            }
            let priorFrames = model.frameCount
            let initial = model.camera.position
            await model.reveal(animated: false)
            XCTAssertGreaterThan(model.camera.position.z - initial.z, 12)
            XCTAssertLessThan(model.camera.eulerAngles.x, 0)
            XCTAssertEqual(model.frameCount, priorFrames)
        }
    }

    @MainActor
    func testWebSlingFinishRetainsAuthoredCellsAndUsesSafeRoute() async throws {
        struct Removal: Decodable, Sendable {
            let retained: Int
            let intact: Bool
            struct Prop: Decodable, Sendable { let id: Int }
            let pieces: [Prop]
        }
        struct EndPose: Decodable, Sendable {
            struct Tour: Decodable, Sendable { let room, porch: [Float] }
            let tour: Tour?
        }
        let bridge = WebslingTVBridge()
        for seconds in ["30", "300"] {
            let frame = try await bridge.invoke("start", arguments: ["2", "meadow", "cabin", "builder", "", seconds, "0"],
                                                as: WebslingTVFrame.self)
            let drop = try await bridge.invoke("dismantle", arguments: [], as: Removal.self)
            XCTAssertTrue(drop.intact)
            XCTAssertEqual(drop.retained, frame.blocksPlaced)
            XCTAssertGreaterThan(drop.retained, 0)
            XCTAssertFalse(drop.pieces.isEmpty)
            XCTAssertFalse(drop.pieces.contains { [1, 2, 3, 4, 8].contains($0.id) })
            let pose = try await bridge.invoke("reveal", arguments: [], as: EndPose.self)
            if seconds == "30" {
                let path = try XCTUnwrap(pose.tour)
                XCTAssertNotEqual(path.room, path.porch)
                XCTAssertEqual(path.room[1], path.porch[1])
            } else {
                XCTAssertNil(pose.tour)
            }
        }
    }

    @MainActor
    func testWebSlingDaylightAndBuilderViews() async throws {
        let bridge = WebslingTVBridge()
        let frame = try await bridge.invoke("start", arguments:["22","meadow","cabin","builder","","300"],
                                            as:WebslingTVFrame.self)
        let initial = try XCTUnwrap(frame.kit)
        XCTAssertTrue(frame.wildlife?.contains { $0.habitat == .ground } == true)
        let model = WebSlingScene()
        await model.show(seed:22,look:.init(world:.meadow,activity:.cabin),animate:false,buildSeconds:300)
        XCTAssertTrue(model.ready)
        let renderer = SCNRenderer(device:nil, options:nil)
        renderer.scene = model.scene
        renderer.pointOfView = model.camera
        let panel = BuilderPanel(frame:CGRect(x:0,y:0,width:960,height:540))
        func pose(_ name:String, _ kit:BuilderKit?) {
            panel.kit = kit
            let world = renderer.snapshot(atTime:CACurrentMediaTime(),with:panel.bounds.size,antialiasingMode:.multisampling2X)
            let capture = UIGraphicsImageRenderer(bounds:panel.bounds).image { _ in
                world.draw(in:panel.bounds)
                panel.draw(panel.bounds)
            }
            let attachment = XCTAttachment(image:capture)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        for swing:CGFloat in [0,0.5,1] {
            pose("Tool \(swing)",BuilderKit(tool:.pickaxe,slots:initial.slots,selected:0,health:10,food:9,
                 swing:swing,actionProgress:0,recovering:false,snack:nil,incoming:nil,reserve:[],pantry:[]))
        }
        let reserve = Array(initial.slots.compactMap { $0 }.suffix(3))
        var bar = initial.slots
        bar.removeLast(3)
        for phase:CGFloat in [0.1,0.35,0.6,0.94] {
            pose("Exchange \(phase)",BuilderKit(tool:.axe,slots:bar,selected:3,health:10,food:8,
                 swing:0,actionProgress:phase,recovering:false,snack:nil,incoming:reserve[1],reserve:reserve,pantry:[]))
        }
        let scene = SCNScene(), camera = SCNNode()
        camera.camera = SCNCamera()
        scene.rootNode.addChildNode(camera)
        let source = SCNNode()
        source.light = SCNLight()
        source.light?.type = .directional
        source.light?.intensity = 820
        scene.rootNode.addChildNode(source)
        let weather = WebSlingAmbience()
        func sun(_ elapsed:Double, duration:Double = 1260) -> CGFloat {
            weather.update(scene:scene,camera:camera,frame:frame,seed:22,elapsed:elapsed,duration:duration)
            return source.light?.intensity ?? 0
        }
        XCTAssertEqual(sun(900,duration:1259),820)
        XCTAssertEqual(sun(300),820)
        XCTAssertLessThan(sun(625),820)
        XCTAssertEqual(sun(900),350)
        XCTAssertEqual(sun(1500),820)
        XCTAssertEqual(sun(2100),350)
        XCTAssertEqual(sun(900,duration:1200),820)
    }

    @MainActor
    func testWebSlingMinesCactusBeforeResumingCabin() async throws {
        let model = WebSlingScene()
        let look = WebSlingLook(world: .desert, activity: .cabin)
        await model.show(seed: 22, look: look, animate: false)
        XCTAssertTrue(model.ready)
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = model.scene
        renderer.pointOfView = model.camera
        let panel = BuilderPanel(frame: CGRect(x: 0, y: 0, width: 960, height: 540))
        let playback = Task { await model.show(seed: 22, look: look, animate: true) }
        defer { playback.cancel() }
        // Observe the real playback task without advancing it from the test.
        let deadline = ContinuousClock.now.advanced(by: .seconds(20))
        for (tick, name) in [(105, "Cactus"), (111, "Lower stalk"), (126, "Back to floor beams")] {
            while model.frameCount <= tick && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertGreaterThan(model.frameCount, tick)
            let kit = try XCTUnwrap(model.kit)
            if tick < 120 {
                XCTAssertEqual(kit.selected, 0)
                XCTAssertEqual(model.blocksPlaced, 12)
            } else {
                XCTAssertEqual(kit.slots[kit.selected]?.side, 128)
                XCTAssertGreaterThan(model.blocksPlaced, 12)
            }
            panel.kit = kit
            let image = renderer.snapshot(atTime: CACurrentMediaTime(), with: panel.bounds.size,
                                          antialiasingMode: .multisampling2X)
            let shot = UIGraphicsImageRenderer(bounds: panel.bounds).image { _ in
                image.draw(in: panel.bounds)
                panel.draw(panel.bounds)
            }
            let attachment = XCTAttachment(image: shot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testWebSlingFlowerAcrossCameraSweep() throws {
        // Meadow seed 172, tile 17, translated to the origin.
        let corners: [[Float]] = [
            [-0.5,-0.5,-0.5, 0.5,-0.5,0.5, 0.5,0.5,0.5, -0.5,0.5,-0.5],
            [0.5,-0.5,-0.5, -0.5,-0.5,0.5, -0.5,0.5,0.5, 0.5,0.5,-0.5]
        ]
        var positions: [Float] = [], normals: [Float] = [], indices: [UInt32] = []
        for (side, quad) in corners.enumerated() {
            for reverse in [false, true] {
                let base = UInt32(positions.count / 3)
                let z: Float = reverse ? 0.70710677 : -0.70710677
                for j in 0..<4 {
                    let k = (reverse ? 3 - j : j) * 3
                    positions += quad[k..<(k + 3)]
                    normals += [side == 0 ? -z : z, 0, z]
                }
                indices += [base, base+1, base+2, base, base+2, base+3]
            }
        }
        let builder = WebslingTVMeshBuilder()
        func flower(_ faces: [UInt32]) throws -> SCNNode {
            let mesh = WebslingTVMesh(positions: positions, normals: normals,
                uvs: Array(repeating: [Float](arrayLiteral: 0,0,1,0,1,1,0,1), count: 4).flatMap { $0 },
                layers: Array(repeating: 17, count: 16), colors: Array(repeating: 1, count: 48), indices: faces)
            return try builder.node(mesh, blended: false)
        }
        let node = try flower(indices)
        let geometry = try XCTUnwrap(node.geometry)
        XCTAssertEqual(geometry.elements.first?.primitiveCount, 4)
        XCTAssertEqual(geometry.firstMaterial?.isDoubleSided, true)
        let upright = Array(indices[6..<12]) + Array(indices[18..<24])
        XCTAssertEqual(geometry.elements.first?.data, upright.withUnsafeBytes { Data($0) })
        XCTAssertEqual(try flower(Array(indices.prefix(6))).geometry?.elements.first?.primitiveCount, 2)

        let scene = WebSlingScene().scene
        scene.rootNode.addChildNode(node)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        scene.rootNode.addChildNode(camera)
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        for frame in 0..<24 {
            let theta = Float(frame) * .pi / 12
            camera.position = SCNVector3(1.9*cos(theta), 0.22, 1.9*sin(theta))
            camera.look(at: SCNVector3Zero)
            let image = renderer.snapshot(atTime: Double(frame)/30, with: CGSize(width: 384, height: 216), antialiasingMode: .none)
            let attachment = XCTAttachment(image: image)
            attachment.name = "Flower \(frame)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    func testBoundaryLeavesAcrossCameraSweep() throws {
        // Two leaves at the positive X chunk boundary, cherry and oak.
        // Fixtures from the greedy and reference meshers respectively.
        let fixtures = [
            #"{"positions":[-0.5,-0.5,-1.5,-0.5,0.5,-1.5,-0.5,0.5,-0.5,-0.5,-0.5,-0.5,-0.5,-0.5,0.5,-0.5,0.5,0.5,-0.5,0.5,1.5,-0.5,-0.5,1.5,0.5,-0.5,-1.5,0.5,0.5,-1.5,0.5,0.5,-0.5,0.5,-0.5,-0.5,0.5,-0.5,0.5,0.5,0.5,0.5,0.5,0.5,1.5,0.5,-0.5,1.5,-0.5,-0.5,-1.5,-0.5,-0.5,-0.5,0.5,-0.5,-0.5,0.5,-0.5,-1.5,-0.5,-0.5,0.5,-0.5,-0.5,1.5,0.5,-0.5,1.5,0.5,-0.5,0.5,-0.5,0.5,-1.5,-0.5,0.5,-0.5,0.5,0.5,-0.5,0.5,0.5,-1.5,-0.5,0.5,0.5,-0.5,0.5,1.5,0.5,0.5,1.5,0.5,0.5,0.5,-0.5,-0.5,-1.5,0.5,-0.5,-1.5,0.5,0.5,-1.5,-0.5,0.5,-1.5,-0.5,-0.5,-0.5,0.5,-0.5,-0.5,0.5,0.5,-0.5,-0.5,0.5,-0.5,-0.5,-0.5,0.5,0.5,-0.5,0.5,0.5,0.5,0.5,-0.5,0.5,0.5,-0.5,-0.5,1.5,0.5,-0.5,1.5,0.5,0.5,1.5,-0.5,0.5,1.5],"normals":[-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,1,0,0,1,0,0,1,0,0,1],"uvs":[0,0,0,1,1,1,1,0,0,0,0,1,1,1,1,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,0,0,0,1,1,1,1,0,0,0,0,1,1,1,1,0,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,1,0,0,0,0,1,1,1,0,0,1,0,1,1,0,1,1,0,0,0,0,1,1,1,0,0,1,0,1,1,0,1],"layers":[127,127,127,127,9,9,9,9,127,127,127,127,9,9,9,9,127,127,127,127,9,9,9,9,127,127,127,127,9,9,9,9,127,127,127,127,127,127,127,127,9,9,9,9,9,9,9,9],"colors":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"indices":[0,2,1,0,3,2,4,6,5,4,7,6,8,9,10,8,10,11,12,13,14,12,14,15,16,18,17,16,19,18,20,22,21,20,23,22,24,25,26,24,26,27,28,29,30,28,30,31,32,34,33,32,35,34,36,37,38,36,38,39,40,42,41,40,43,42,44,45,46,44,46,47]}"#,
            #"{"positions":[0.5,-0.5,-0.5,0.5,-0.5,-1.5,0.5,0.5,-1.5,0.5,0.5,-0.5,-0.5,-0.5,-1.5,-0.5,-0.5,-0.5,-0.5,0.5,-0.5,-0.5,0.5,-1.5,-0.5,0.5,-0.5,0.5,0.5,-0.5,0.5,0.5,-1.5,-0.5,0.5,-1.5,-0.5,-0.5,-1.5,0.5,-0.5,-1.5,0.5,-0.5,-0.5,-0.5,-0.5,-0.5,-0.5,-0.5,-0.5,0.5,-0.5,-0.5,0.5,0.5,-0.5,-0.5,0.5,-0.5,0.5,-0.5,-1.5,-0.5,-0.5,-1.5,-0.5,0.5,-1.5,0.5,0.5,-1.5,0.5,-0.5,1.5,0.5,-0.5,0.5,0.5,0.5,0.5,0.5,0.5,1.5,-0.5,-0.5,0.5,-0.5,-0.5,1.5,-0.5,0.5,1.5,-0.5,0.5,0.5,-0.5,0.5,1.5,0.5,0.5,1.5,0.5,0.5,0.5,-0.5,0.5,0.5,-0.5,-0.5,0.5,0.5,-0.5,0.5,0.5,-0.5,1.5,-0.5,-0.5,1.5,-0.5,-0.5,1.5,0.5,-0.5,1.5,0.5,0.5,1.5,-0.5,0.5,1.5,0.5,-0.5,0.5,-0.5,-0.5,0.5,-0.5,0.5,0.5,0.5,0.5,0.5],"normals":[1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1,0,0,0,1,0,0,1,0,0,1,0,0,1,0,0,-1,0,0,-1,0,0,-1,0,0,-1],"uvs":[0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1,0,0,1,0,1,1,0,1],"layers":[127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,127,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9,9],"colors":[1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1],"indices":[0,1,2,0,2,3,4,5,6,4,6,7,8,9,10,8,10,11,12,13,14,12,14,15,16,17,18,16,18,19,20,21,22,20,22,23,24,25,26,24,26,27,28,29,30,28,30,31,32,33,34,32,34,35,36,37,38,36,38,39,40,41,42,40,42,43,44,45,46,44,46,47]}"#
        ]
        for (index, json) in fixtures.enumerated() {
            let data = try JSONDecoder().decode(WebslingTVMesh.self, from: Data(json.utf8))
            XCTAssertEqual(Set(data.layers), [9,127])
            let scene = SCNScene()
            scene.background.contents = UIColor.lightGray
            let node = try WebslingTVMeshBuilder().node(data, blended: false)
            scene.rootNode.addChildNode(node)
            let camera = SCNNode()
            camera.camera = SCNCamera()
            scene.rootNode.addChildNode(camera)
            let renderer = SCNRenderer(device: nil, options: nil)
            renderer.scene = scene
            renderer.autoenablesDefaultLighting = true
            renderer.pointOfView = camera
            for frame in 0...12 {
                let theta = Float(frame - 6) * 0.14
                camera.position = SCNVector3(3*cos(theta), 1.25, 3*sin(theta))
                camera.look(at: SCNVector3Zero)
                let image = renderer.snapshot(atTime: Double(frame)/30, with: CGSize(width: 384, height: 216), antialiasingMode: .none)
                if frame.isMultiple(of: 3) {
                    let attachment = XCTAttachment(image: image)
                    attachment.name = "Leaves \(index) angle \(frame)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
        }
    }
}

extension TimerModelTests {
    func testGingerbreadWalkVisitsBothSidesWithoutJumping() {
        for seed in [0, 1, 831, 65535] {
            var previous = GingerbreadWalk.sample(seconds: 0, seed: seed)
            var left = false, right = false, waved = false, watched = false
            for frame in 1...3360 {
                let pose = GingerbreadWalk.sample(seconds: Double(frame)/24, seed: seed)
                XCTAssertLessThan(abs(pose.x-previous.x), 0.006)
                XCTAssertLessThan(abs(pose.feet-previous.feet), 0.003)
                XCTAssertGreaterThan(pose.feet-pose.height, 0.80)
                XCTAssertTrue((0.09...0.91).contains(pose.x))
                if abs(pose.x-0.5) < 0.08 {
                    XCTAssertGreaterThan(pose.feet-pose.height, 0.89)
                }
                left = left || pose.x < 0.15
                right = right || pose.x > 0.85
                waved = waved || pose.wave > 0.9
                watched = watched || pose.watch > 0.9
                previous = pose
            }
            XCTAssertTrue(left && right && waved && watched)
        }
    }
}

extension TimerModelTests {
    func testPersonalEventDescriptions() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
        }
        let today = try date(2026, 1, 16, 10)
        func parse(_ phrase: String) -> EventRequest? {
            EventRequest(phrase, now: today, calendar: calendar)
        }
        for phrase in ["Emma's birthday on January 16th", "Make a countdown to Emma's birthday on January sixteenth.",
                       "Countdown to Emma's birthday on the 16th of January", "Emma's birthday Jan 16"] {
            let request = try XCTUnwrap(parse(phrase), phrase)
            XCTAssertEqual(request.name, "Emma's Birthday")
            XCTAssertEqual(request.preset, .birthday)
            XCTAssertEqual(request.target, try date(2027, 1, 16))
            XCTAssertEqual(Theme.suggest(for: request.name, kind: .date), .confetti)
        }
        let timed = try XCTUnwrap(parse("Emma’s birthday on January 16th at 3:30 PM"))
        XCTAssertEqual(timed.name, "Emma’s Birthday")
        XCTAssertEqual(timed.target, try date(2026, 1, 16, 15, 30))
        XCTAssertEqual(parse("Trip on February 29")?.target, try date(2028, 2, 29))
        XCTAssertEqual(parse("Countdown to May 5, 2029")?.name, "")
        XCTAssertEqual(parse("Countdown to May 5, 2029")?.target, try date(2029, 5, 5))
        XCTAssertEqual(parse("Festival ١٦ January")?.target, try date(2027, 1, 16))
        XCTAssertEqual(parse("Festival १६. January २०३०")?.target, try date(2030, 1, 16))
        for invalid in ["February 30", "January 16, 2025", "March 8, 2026 at 2:30 AM", "April 1 at 28:00",
                        "18-minute birthday timer", "Emma’s birthday", "January 0"] {
            XCTAssertNil(parse(invalid), invalid)
        }
    }
}

extension TimerModelTests {
    func testSceneryFallTiming() {
        var offsets = Set<Double>()
        for item in 0..<100 {
            XCTAssertEqual(SceneryFall.fraction(age: SceneryFall.start, item: item), 0)
            let halfway = SceneryFall.fraction(age: 4.5, item: item)
            offsets.insert(halfway)
            XCTAssertLessThanOrEqual(halfway, SceneryFall.fraction(age: 5, item: item))
            XCTAssertEqual(SceneryFall.fraction(age: SceneryFall.end, item: item), 1)
        }
        XCTAssertGreaterThan(offsets.count, 60)
    }
}
