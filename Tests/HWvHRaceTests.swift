import SceneKit
import XCTest
@testable import KidsCountdown

final class HWvHRaceTests: XCTestCase {
    func testLegacyRacetrackKeepsSelectionAndArtwork() throws {
        let data = Data("""
        {"id":"6B363557-76A9-4359-BAC1-472762946580","title":"5 min · HWvH Autoplay",
         "kind":"duration","theme":"hwvh","minutes":5,"automaticTitle":true,
         "beganAt":100,"dueAt":400,"hwvhTrack":4,"hwvhSeed":13}
        """.utf8)
        let timer = try JSONDecoder().decode(Countdown.self, from: data)
        XCTAssertEqual(timer.theme, .hwvh)
        XCTAssertEqual(timer.theme.title, tr("Racetrack"))
        XCTAssertEqual(LookCategory.category(for: timer.theme).title(for: timer.kind), tr("Racetrack"))
        XCTAssertTrue(timer.displayTitle.contains(tr("Racetrack")))
        XCTAssertFalse(timer.displayTitle.contains("HWvH"))
        let heat = HWvHSeries(timer: timer).heat(remaining: 300)
        XCTAssertEqual(heat.track, .loopDeLeap)
        XCTAssertEqual(heat.seed, 13)
        let url = try XCTUnwrap(Bundle.main.url(forResource: "track-4", withExtension: "jpg", subdirectory: "native-tv/hwvh"))
        XCTAssertNotNil(UIImage(contentsOfFile: url.path)?.cgImage)
        XCTAssertEqual(try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer)), timer)
    }

    func testTrackSelectionRoundTripsAndStaysOptIn() throws {
        var timer = Countdown.duration(title: "", minutes: 5, theme: .hwvh, now: .now)
        timer.hwvhTrack = .megaMega
        timer.hwvhSeed = 13
        let read = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        XCTAssertEqual(read.hwvhTrack, .megaMega)
        XCTAssertEqual(read.activeHWvHSeed, 13)
        XCTAssertEqual(read.restarted(at: .now).hwvhTrack, .megaMega)
        XCTAssertEqual(LookCategory.category(for: .hwvh), .hwvh)
        XCTAssertNotEqual(Theme.suggest(for: Theme.hwvh.title, kind: .duration), .hwvh)
        XCTAssertTrue(Theme.hwvh.isAutoplay)
    }

    func testEverySeriesJoinsAtNaturalSpeedAndEndsAtTheFlag() {
        for track in [nil] + HWvHTrack.allCases.map(Optional.some) {
            for span: Double in [30, 60, 90, 120, 300, 3600, 86400 * 365] {
                let series = HWvHSeries(track: track, seed: 23, duration: span)
                let start = series.heat(remaining: span)
                let last = series.heat(remaining: 0)
                XCTAssertTrue((0..<1).contains(start.progress))
                if span <= 60 {
                    XCTAssertEqual(start.number, last.number)
                    XCTAssertEqual(start.progress, 1 - Float(span / HWvHSeries.seconds(start.track)), accuracy: 0.0001)
                }
                XCTAssertEqual(last.progress, 1, accuracy: 0.0001)
                XCTAssertEqual(series.heat(remaining: 0.01).number, last.number)
                if let track {
                    XCTAssertEqual(start.track, track)
                    XCTAssertEqual(last.track, track)
                }
            }
        }
        let order = HWvHSeries.rotation(seed: 3)
        XCTAssertEqual(Set(order), Set(HWvHTrack.allCases))
        XCTAssertNotEqual(order, HWvHSeries.rotation(seed: 4))
    }

    func testPausedMinuteSkipsReproduceTheExactShot() {
        let start = Date(timeIntervalSinceReferenceDate: 100)
        let timer = Countdown.duration(title: "", minutes: 5, theme: .hwvh, now: start).toggledPause(at: start + 120)
        func heat(_ t: Countdown) -> HWvHSeries.Heat {
            HWvHSeries(timer: t).heat(remaining: t.dueAt.timeIntervalSince(t.pausedAt!))
        }
        let before = heat(timer)
        let ahead = timer.adjustingRemaining(by: -60, at: start + 400)
        XCTAssertNotEqual(before, heat(ahead))
        let restored = heat(ahead.adjustingRemaining(by: 60, at: start + 900))
        XCTAssertEqual(before, restored)
        let race = HWvHRace(course: HWvHCourse(track: before.track))
        let original = race.shot(progress: before.progress, seed: before.seed, aspect: 1.78)
        let rewind = race.shot(progress: restored.progress, seed: restored.seed, aspect: 1.78)
        XCTAssertEqual(original.eye, rewind.eye)
        XCTAssertEqual(original.left.transform, rewind.left.transform)
    }

    func testVariantsAtRealTimeAndContinuousHandoff() {
        for track in HWvHTrack.allCases {
            let span = HWvHSeries.seconds(track)
            XCTAssertTrue((60...180).contains(span))
            let series = HWvHSeries(track: track, seed: 38, duration: span * 3)
            let start = series.heat(remaining: span * 3)
            let finish = series.heat(remaining: span * 2 + 0.6)
            let next = series.heat(remaining: span * 2)
            XCTAssertEqual(start.progress, 0)
            XCTAssertEqual(finish.progress, 1)
            XCTAssertEqual(finish.opacity, 1)
            XCTAssertEqual(next.opacity, 0)
            XCTAssertNotEqual(next.seed, start.seed)
            XCTAssertNotEqual(next.variant, start.variant)
            XCTAssertEqual(next.track, start.track)
            var signatures = Set<SIMD3<Float>>()
            for variant in 0..<3 {
                let course = HWvHCourse(track: track, variant: variant)
                let race = HWvHRace(course: course)
                XCTAssertEqual(race.travelTime, span, accuracy: 3)
                signatures.insert(course.sample(at: course.length * 0.62).point)
                XCTAssertGreaterThan(course.length, 120)
            }
            XCTAssertEqual(signatures.count, 3)
        }
    }

    func testBrakingBankingAndInversionMomentum() throws {
        let course = HWvHCourse(track: .loopDeLeap)
        let race = HWvHRace(course: course)
        func speed(_ d: Float) -> Float {
            var lo: Float = 0, hi: Float = 1
            for _ in 0..<24 {
                let mid = (lo + hi) / 2
                if race.distance(at: mid) < d { lo = mid } else { hi = mid }
            }
            let delta = Float(1 / race.travelTime) * 0.025
            return (race.distance(at: lo + delta) - race.distance(at: lo - delta)) / 0.05
        }
        let corner = try XCTUnwrap(course.samples.first { !$0.isLoop && $0.forward.x > 0.999 })
        XCTAssertGreaterThan(abs(corner.right.y), 0.15)
        XCTAssertGreaterThan(speed(corner.distance - 1.6), speed(corner.distance - 0.4))
        XCTAssertGreaterThan(speed(corner.distance + 1.6), speed(corner.distance + 0.4))
        let loop = try XCTUnwrap(course.loops.first)
        let top = (loop.lowerBound + loop.upperBound) * 0.5
        XCTAssertGreaterThan(speed(loop.lowerBound + 0.82), speed(top) + 0.8)
        XCTAssertGreaterThan(speed(top), 1.6)
        XCTAssertGreaterThan(speed(loop.upperBound - 0.82), speed(top) + 0.8)
        for frame in 0..<600 {
            let t = Float(frame + 1) / 601
            let shot = race.shot(progress: t, seed: 13, aspect: 1.78)
            for car in [shot.left, shot.right] {
                let frame = course.sample(at: car.distance)
                let p = car.transform.columns.3
                let offset = SIMD3(p.x, p.y - frame.jump, p.z) - frame.point
                XCTAssertLessThan(abs(simd_dot(offset, frame.up)), 0.018)
            }
        }
    }

    func testNoStallsOrInvertedCameraThroughStunts() {
        for track in HWvHTrack.allCases {
            let race = HWvHRace(course: HWvHCourse(track: track))
            var distance: Float = 0
            for step in 0...1200 {
                let shot = race.shot(progress: Float(step)/1200, seed: 20, aspect: 1.78)
                XCTAssertGreaterThan(shot.left.distance, distance)
                distance = shot.left.distance
                // An upright look-at camera needs a horizontal component
                // even when it looks up at the drivers on a loop.
                let direction = simd_normalize(shot.target - shot.eye)
                XCTAssertLessThan(abs(direction.y), 0.96)
                XCTAssertGreaterThan(simd_distance(shot.eye,shot.target), 0.30)
                // Reserve the top fifth for the timer and leave room for
                // each car's nose and tail during a jump or inversion.
                let right = simd_normalize(simd_cross(direction, [0, 1, 0]))
                let up = simd_cross(right, direction)
                for car in [shot.left, shot.right] {
                    let center = car.transform.columns.3
                    let offset = SIMD3(center.x, center.y + 0.025, center.z) - shot.eye
                    let halfHeight = simd_dot(offset, direction) * tan(Float.pi * 29 / 180)
                    XCTAssertGreaterThan(halfHeight, 0)
                    XCTAssertTrue((-0.68 ... 0.55).contains(simd_dot(offset, up) / halfHeight))
                }
                XCTAssertEqual(simd_determinant(shot.left.transform), 1, accuracy: 0.001)
                XCTAssertEqual(simd_determinant(shot.right.transform), 1, accuracy: 0.001)
            }
        }
    }

    @MainActor func testPackagedCarsAndPosters() throws {
        for i in 0..<4 {
            let car = HWvHCars.make(index: i, width: 0.1)
            XCTAssertGreaterThan(car.childNodes.count, 4)
        }
        for track in HWvHTrack.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: "track-\(track.id)", withExtension: "jpg", subdirectory: "native-tv/hwvh"))
            XCTAssertNotNil(UIImage(contentsOfFile: url.path))
        }
    }
}
