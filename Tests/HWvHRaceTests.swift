import SceneKit
import XCTest
@testable import KidsCountdown

final class HWvHRaceTests: XCTestCase {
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

    func testEverySeriesStartsOnGridAndEndsAtTheFlag() {
        for track in [nil] + HWvHTrack.allCases.map(Optional.some) {
            for span: Double in [30, 60, 90, 120, 300, 3600, 86400 * 365] {
                let series = HWvHSeries(track: track, seed: 23, duration: span)
                let start = series.heat(remaining: span)
                let last = series.heat(remaining: 0)
                XCTAssertEqual(start.progress, 0)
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
        XCTAssertNotEqual(before.track, heat(ahead).track)
        let restored = heat(ahead.adjustingRemaining(by: 60, at: start + 900))
        XCTAssertEqual(before, restored)
        let race = HWvHRace(course: HWvHCourse(track: before.track))
        let original = race.shot(progress: before.progress, seed: before.seed, aspect: 1.78)
        let rewind = race.shot(progress: restored.progress, seed: restored.seed, aspect: 1.78)
        XCTAssertEqual(original.eye, rewind.eye)
        XCTAssertEqual(original.left.transform, rewind.left.transform)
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
