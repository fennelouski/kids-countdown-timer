import simd
import XCTest
@testable import KidsCountdown

final class HWvHCourseTests: XCTestCase {
    func testExtendedCoursesKeepStarterDiveAndClearFinishStraight() {
        let lengths: [Float] = [125.654, 148.819, 180.910, 174.652, 210.608, 226.545, 258.913]
        XCTAssertEqual(HWvHTrack.allCases.count, lengths.count)
        for track in HWvHTrack.allCases {
            let course = HWvHCourse(track: track)
            XCTAssertEqual(course.length, lengths[track.id], accuracy: 0.005, track.title)
            XCTAssertEqual(course.sample(at: 0).forward, [0, 0, -1])
            let end = course.sample(at: course.length + 5)
            XCTAssertEqual(end.point.y, 0, accuracy: 0.001)
            XCTAssertEqual(simd_distance(course.sample(at: course.length - 3.8).point, end.point), 3.8, accuracy: 0.001)
            XCTAssertFalse(course.sample(at: 0.79).isTunnel)
            XCTAssertTrue(course.sample(at: 0.81).isTunnel)
            XCTAssertLessThan(course.sample(at: 1.2).forward.y, -0.3)
            XCTAssertEqual(course.sample(at: 1.64).point.y, -0.2, accuracy: 0.001)
            let mouths = zip(course.samples, course.samples.dropFirst()).filter { !$0.isTunnel && $1.isTunnel }
            XCTAssertEqual(mouths.count, [3, 4, 3, 3, 3, 5, 3][track.id], track.title)
        }
    }

    func testDenseStationsAndInterpolatedPosesFollowTheRoad() {
        for track in HWvHTrack.allCases {
            let course = HWvHCourse(track: track)
            for (a, b) in zip(course.samples, course.samples.dropFirst()) {
                let span = b.distance - a.distance
                XCTAssertTrue(span > 0 && span < 0.025)
                // Accumulated distance now exceeds 256 m on Mega Mega.
                XCTAssertEqual(span, simd_distance(a.point, b.point), accuracy: max(0.00001, b.distance.ulp))
                let mid = course.sample(at: (a.distance + b.distance) * 0.5)
                XCTAssertGreaterThan(simd_dot(mid.forward, simd_normalize(b.point - a.point)), 0.999)
                XCTAssertGreaterThan(simd_dot(a.up, b.up), 0.995)
                XCTAssertGreaterThan(simd_dot(a.right, b.right), 0.995)
                XCTAssertEqual(simd_length(mid.forward), 1, accuracy: 0.00001)
                XCTAssertEqual(simd_length(mid.right), 1, accuracy: 0.00001)
                XCTAssertEqual(simd_length(mid.up), 1, accuracy: 0.00001)
                XCTAssertLessThan(simd_distance(mid.right, simd_cross(mid.forward, mid.up)), 0.00001)
            }
        }
    }

    func testLoopCrownAndStaggeredExitForBothDirections() {
        for track in HWvHTrack.allCases {
            let course = HWvHCourse(track: track)
            XCTAssertEqual(course.loops.count, [0, 1, 4, 1, 5, 3, 5][track.id])
            for loop in course.loops {
                let entry = course.sample(at: loop.lowerBound)
                let exit = course.sample(at: loop.upperBound)
                let crown = course.sample(at: (loop.lowerBound + loop.upperBound) / 2)
                XCTAssertTrue(entry.isLoop && exit.isLoop && crown.isLoop)
                XCTAssertLessThan(crown.up.y, -0.999)
                XCTAssertLessThan(simd_dot(crown.forward, entry.forward), -0.8)
                XCTAssertEqual(crown.point.y - entry.point.y, 1.08, accuracy: 0.0001)
                XCTAssertEqual(simd_dot(exit.point - entry.point, entry.right), 0.2, accuracy: 0.0001)
                XCTAssertEqual(simd_dot(exit.point - entry.point, entry.forward), 1.6, accuracy: 0.0001)
                XCTAssertGreaterThan(simd_dot(exit.forward, entry.forward), 0.999)
            }
        }
    }

    func testRampFlightsOutlastBumpHopsAndAlwaysLand() {
        for track in HWvHTrack.allCases {
            let course = HWvHCourse(track: track)
            var hops = 0, jumps = 0
            var start: Float = 0, peak: Float = 0
            for sample in course.samples {
                if sample.jump > 0 {
                    XCTAssertFalse(sample.isLoop)
                    if peak == 0 { start = sample.distance }
                    peak = max(peak, sample.jump)
                } else if peak > 0 {
                    if peak > 0.15 {
                        jumps += 1
                        XCTAssertTrue((1...1.3).contains(sample.distance - start))
                    } else {
                        hops += 1
                        XCTAssertTrue((0.3...0.55).contains(sample.distance - start))
                    }
                    peak = 0
                }
            }
            XCTAssertEqual(peak, 0)
            XCTAssertEqual(jumps, [2, 2, 3, 7, 5, 4, 7][track.id])
            XCTAssertEqual(hops, [6, 8, 6, 6, 5, 6, 9][track.id])
        }
    }
}
