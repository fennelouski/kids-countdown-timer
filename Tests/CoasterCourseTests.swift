import Foundation
import simd
import XCTest
@testable import KidsCountdown

final class CoasterCourseTests: XCTestCase {
    private let zero = Date(timeIntervalSinceReferenceDate: 900_000_000)

    func testAnyDurationArrivesAtSameBannerWithoutAnEarlyRepeat() {
        for layout in RideLayout.allCases {
            let track=CoasterTrack(layout:layout)
            XCTAssertGreaterThan(track.length, 420)
            XCTAssertLessThan(track.length, 950)
            let station=track.frame(at:RideTiming.bannerDistance)
            let horizontalTravel=simd_normalize(V3(station.forward.x,0,station.forward.z))
            for duration in [0.14,1,12,60,780,3600,86_400,3_200_000_000] {
                let deadline=zero.addingTimeInterval(duration)
                let anchor=RideClockAnchor(wall:zero,monotonic:41)
                let remaining=anchor.remaining(deadline:deadline,pausedAt:nil,tick:41+duration,skipOutro:false)
                let timing=RideTiming(signedSecondsRemaining:remaining)
                let pose=track.camera(timing:timing,reduced:false)
                // Compare the driver's viewpoint to the actual vertical banner plane.
                XCTAssertEqual(simd_dot(pose.eye-station.position,horizontalTravel),0,accuracy:0.000_02)
                XCTAssertEqual(timing.speed, RideTiming.cruiseMetersPerSecond,accuracy:1e-6)
                XCTAssertTrue(timing.showsBanner)
            }
            let before=track.camera(timing:.init(signedSecondsRemaining:1.0/30),reduced:false)
            let after=track.camera(timing:.init(signedSecondsRemaining:-1.0/30),reduced:false)
            XCTAssertLessThan(simd_dot(before.eye-station.position,horizontalTravel),0)
            XCTAssertGreaterThan(simd_dot(after.eye-station.position,horizontalTravel),0)
            for lap in 1...7 {
                let phase=Double(lap)*track.length/RideTiming.cruiseMetersPerSecond
                let previous=RideTiming(signedSecondsRemaining:phase)
                XCTAssertFalse(previous.showsBanner)
                XCTAssertLessThan(simd_distance(track.point(at:previous.signedDistance),station.position),0.002)
            }
        }
    }

    func testBrakingIsContinuousAndStopsAfterFourSeconds() {
        let v=RideTiming.cruiseMetersPerSecond
        let expectedTravel=v*RideTiming.brakeSeconds/3
        XCTAssertEqual(RideTiming(signedSecondsRemaining:0).signedDistance,0,accuracy:1e-12)
        XCTAssertEqual(RideTiming(signedSecondsRemaining:-0.0001).signedDistance/0.0001,v,accuracy:0.001)
        var last = v
        for i in 0...48 {
            let timing=RideTiming(signedSecondsRemaining:-Double(i)/12)
            XCTAssertLessThanOrEqual(timing.speed,last)
            XCTAssertGreaterThanOrEqual(timing.signedDistance,0)
            last=timing.speed
        }
        XCTAssertEqual(RideTiming(signedSecondsRemaining:-4).speed,0)
        XCTAssertEqual(RideTiming(signedSecondsRemaining:-4).signedDistance,expectedTravel,accuracy:1e-12)
        XCTAssertEqual(RideTiming(signedSecondsRemaining:-80).signedDistance,expectedTravel,accuracy:1e-12)
    }

    func testPauseResumeRebaseAndDormantReopen() throws {
        let look=RideAppearance(layout:.cloudFigureEight,scenery:.alpine,paint:.mint,seed:29)
        let deadline=zero.addingTimeInterval(780)
        var anchor=RideClockAnchor(wall:zero,monotonic:2)
        let a = Countdown(title:"Figure Eight",theme:.coaster,kind:.duration,minutes:13,beganAt:zero,dueAt:deadline,ride:look)
        let paused=a.toggledPause(at:zero.addingTimeInterval(173.5))
        XCTAssertEqual(anchor.remaining(deadline:paused.dueAt,pausedAt:paused.pausedAt,tick:300,skipOutro:false),606.5)
        let resumed=paused.toggledPause(at:zero.addingTimeInterval(283.5))
        XCTAssertEqual(anchor.remaining(deadline:resumed.dueAt,pausedAt:nil,tick:285.5,skipOutro:false),606.5)
        XCTAssertEqual(resumed.rideLook,look)
        let restored=try JSONDecoder().decode(Countdown.self,from:JSONEncoder().encode(resumed))
        XCTAssertEqual(restored.rideLook,look)
        XCTAssertEqual(a.restarted(at:zero).rideLook.layout,look.layout)
        XCTAssertEqual(a.restarted(at:zero).rideLook.scenery,look.scenery)
        XCTAssertEqual(a.restarted(at:zero).rideLook.paint,look.paint)
        XCTAssertNotEqual(a.restarted(at:zero).rideLook.seed,look.seed)
        XCTAssertEqual(anchor.remaining(deadline:deadline,pausedAt:nil,tick:782.1,skipOutro:true),-4)
        anchor.reconcile(wall:zero.addingTimeInterval(300),monotonic:200)
        XCTAssertEqual(anchor.remaining(deadline:deadline,pausedAt:nil,tick:200,skipOutro:false),480)
        let date=Countdown(title:"October",theme:.coaster,kind:.date,minutes:1,beganAt:zero,dueAt:deadline,ride:look)
        XCTAssertEqual(date.restarted(at:zero.addingTimeInterval(800)),date)
        let legacy = Countdown(title:"Classic",theme:.coaster,kind:.duration,minutes:1,beganAt:zero,dueAt:deadline)
        let legacyLoaded=try JSONDecoder().decode(Countdown.self,from:JSONEncoder().encode(legacy))
        XCTAssertEqual(legacyLoaded.rideLook,legacy.rideLook)
    }

    func testFourLoopLayoutsAndHundredsOfActualMeshes() {
        let curves = RideLayout.allCases.map(CoasterTrack.init(layout:))
        let signatures = curves.map { curve in
            (0..<24).flatMap { index -> [Int] in
                let p=curve.point(at:Double(index)*curve.length/24)
                return [Int((p.x*1000).rounded()),Int((p.y*1000).rounded()),Int((p.z*1000).rounded())]
            }
        }
        XCTAssertEqual(Set(signatures).count,4,"Routes with similar lengths still need distinct geometry.")
        XCTAssertGreaterThan(abs(curves[2].point(at:0).y-curves[2].point(at:curves[2].length/2).y),15)
        var fingerprints = Set<UInt64>()
        for variant in SceneryVariant.catalog {
            let model=CoasterWorld.model(for:variant)
            XCTAssertFalse(model.vertices.isEmpty)
            XCTAssertEqual(model.vertices.map { $0.position.y }.min() ?? 10,0,accuracy:0.014)
            XCTAssertGreaterThan(model.bounds.1.y,1)
            var hash: UInt64=14695981039346656037
            for vertex in model.vertices {
                for coordinate in [vertex.position.x,vertex.position.y,vertex.position.z] {
                    let value=Int32((coordinate*10_000).rounded())
                    hash=(hash ^ UInt64(UInt32(bitPattern:value))) &* 1099511628211
                }
            }
            fingerprints.insert(hash)
        }
        XCTAssertEqual(SceneryVariant.catalog.count,384)
        XCTAssertEqual(fingerprints.count,384,"Different art keys must produce different 3D meshes")
        let a=(0..<64).map { SceneryVariant.curated(.alpine,seed:502,slot:$0) }
        let b=(0..<64).map { SceneryVariant.curated(.alpine,seed:503,slot:$0) }
        XCTAssertEqual(a,(0..<64).map { SceneryVariant.curated(.alpine,seed:502,slot:$0) })
        XCTAssertGreaterThan(zip(a,b).filter { $0 != $1 }.count,53)
    }
}
