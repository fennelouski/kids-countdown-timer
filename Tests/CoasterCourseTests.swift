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

    func testAfterBannerEveryCourseStaysExactlyStraightAndFlatPastParkedHorizon() {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            let banner = track.frame(at: 0)
            XCTAssertEqual(banner.forward.y, 0, accuracy: 1e-6)
            XCTAssertLessThan(simd_distance(banner.up, V3(0, 1, 0)), 1e-6)
            for i in -10...80 {
                let d = Double(i) / 2
                let f = track.frame(at: d)
                XCTAssertEqual(f.position.y, banner.position.y, accuracy: 1e-6)
                XCTAssertLessThan(simd_distance(f.position, banner.position + banner.forward * Float(d)), 0.003)
                XCTAssertLessThan(simd_distance(f.forward, banner.forward), 0.0001)
            }
            let parked = track.camera(timing: .init(signedSecondsRemaining: -4), reduced: false)
            XCTAssertEqual(parked.eye.y, parked.target.y, accuracy: 1e-6)
            XCTAssertEqual(parked.roll, 0, accuracy: 1e-5)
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

extension CoasterCourseTests {
    private func collapseItem(_ id: Int, _ lower: V3, _ upper: V3) -> CoasterCollapseItem {
        .init(id: id, kind: .scenery, indices: id*3..<(id+1)*3, lower: lower, upper: upper)
    }

    func testCollapseFrustumIncludesPartialPiecesAndRejectsOutsidePlanes() {
        let camera = matrix_identity_float4x4
        let partial = collapseItem(1,V3(0.98,-0.1,0.1),V3(1.9,0.1,0.8))
        let offscreen = collapseItem(2,V3(1.01,-0.1,0.1),V3(1.9,0.1,0.8))
        let behind = collapseItem(3,V3(-0.2,-0.2,-3),V3(0.2,0.2,-0.01))
        let beyond = collapseItem(4,V3(-0.2,-0.2,1.001),V3(0.2,0.2,2))
        let vertical = collapseItem(5,V3(-0.2,1.01,0.1),V3(0.2,2,0.8))
        XCTAssertTrue(partial.intersectsFrustum(camera))
        for item in [offscreen,behind,beyond,vertical] { XCTAssertFalse(item.intersectsFrustum(camera)) }
        let plan = CoasterCollapsePlan(items: [partial,offscreen,behind,beyond,vertical], camera: camera, seed: 9, scenery: .alpine)
        XCTAssertEqual(plan.meshOrdered.map(\.item.id),[1])
    }

    func testCollapseScheduleUsesExactParkHoldAndOneNewDropEvery150Milliseconds() {
        let items = (1...100).map { collapseItem($0,V3(-0.3,-0.2,0.2),V3(0.3,0.6,0.8)) }
        let a = CoasterCollapsePlan(items: items, camera: matrix_identity_float4x4, seed: 9, scenery: .alpine)
        let b = CoasterCollapsePlan(items: items.reversed(), camera: matrix_identity_float4x4, seed: 9, scenery: .alpine)
        let c = CoasterCollapsePlan(items: items, camera: matrix_identity_float4x4, seed: 33, scenery: .alpine)
        let order = a.meshOrdered.sorted { $0.begins < $1.begins }
        XCTAssertEqual(order.count,100)
        XCTAssertEqual(order[0].begins,RideTiming.brakeSeconds+10,accuracy:1e-12)
        XCTAssertEqual(a.meshOrdered.map(\.begins),b.meshOrdered.map(\.begins))
        XCTAssertEqual(a.meshOrdered.map(\.duration),b.meshOrdered.map(\.duration))
        XCTAssertNotEqual(a.meshOrdered.map(\.begins),c.meshOrdered.map(\.begins))
        XCTAssertNotEqual(a.meshOrdered.map(\.duration),c.meshOrdered.map(\.duration))
        for (i, drop) in order.enumerated() {
            XCTAssertEqual(drop.begins,14+0.15*Double(i),accuracy:1e-12)
            XCTAssertTrue((1...4).contains(drop.duration))
            XCTAssertEqual(drop.displacement(at:drop.begins-1),0)
            XCTAssertEqual(drop.displacement(at:drop.begins),0)
            XCTAssertLessThan(drop.displacement(at:drop.begins+drop.duration/2),0)
            XCTAssertEqual(drop.item.upper.y+drop.displacement(at:drop.ends),-3.9,accuracy:1e-5)
        }
        XCTAssertEqual(a.completesAt,order.map(\.ends).max())
        let empty = CoasterCollapsePlan(items: [], camera: matrix_identity_float4x4, seed: 9, scenery: .alpine)
        XCTAssertEqual(empty.completesAt,14)
    }

    func testCoasterGeometryIncludesTrackStructuralPiecesButNotTerrainInCollapse() {
        let world = CoasterWorld(look: .init(layout: .cloudFigureEight, scenery: .alpine, paint: .mint, seed: 491))
        // The mast, crossarm, hanger and cabin must drop as one object.
        let group = world.track.approachGroup
        let pieces = world.collapseItems.filter { $0.id == group * 3 && $0.kind == .scenery }
        var model = WorldMesh()
        CoasterWorld.landmark(&model, .gondola, at: .zero, scale: 1, facing: V3(0, 0, 1),
                              tint: .zero, glow: .zero)
        XCTAssertEqual(pieces.count, 1)
        XCTAssertEqual(pieces.first?.indices.count, model.indices.count)
        let items = world.collapseItems
        XCTAssertEqual(items.first?.indices.lowerBound,84*84*6)
        XCTAssertEqual(items.last?.indices.upperBound,world.mesh.indices.count)
        XCTAssertEqual(Set(items.map(\.id)).count,items.count)
        XCTAssertEqual(Set(items.map(\.kind)),[.rail,.support,.arch,.scenery,.station])
        for (a,b) in zip(items,items.dropFirst()) { XCTAssertEqual(a.indices.upperBound,b.indices.lowerBound) }
    }

    func testCollapseCompletionTokenEmitsOnceAndDoesNotDeliverSkippedOrStaleRuns() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        var delivery = CoasterCollapseDelivery()
        delivery.update(deadline: start)
        XCTAssertNil(delivery.finish(paused: true, skipOutro: false))
        XCTAssertNil(delivery.finish(paused: false, skipOutro: true))
        let token = try! XCTUnwrap(delivery.finish(paused: false, skipOutro: false))
        XCTAssertTrue(delivery.isCurrent(token))
        delivery.update(deadline: start)
        XCTAssertNil(delivery.finish(paused: false, skipOutro: false))
        delivery.update(deadline: start.addingTimeInterval(5))
        XCTAssertFalse(delivery.isCurrent(token))
        XCTAssertNotNil(delivery.finish(paused: false, skipOutro: false))
        delivery.update(deadline: nil)
        XCTAssertNil(delivery.finish(paused: false, skipOutro: false))
    }
}

extension CoasterCourseTests {
    func testRestartChangesOnlyOptedInChoicesAndRestoresTheExactRun() throws {
        for seed in [UInt64.min, 1, 42, UInt64.max] {
            for changeWorld in [false, true] {
                for changePaint in [false, true] {
                    var ride = RideAppearance(layout: .islandRings, scenery: .candy, paint: .mint,
                                              seed: seed, shuffleScenery: changeWorld, shufflePaint: changePaint)
                    for _ in 0..<15 {
                        let next = ride.rerolled()
                        XCTAssertEqual(next, ride.rerolled())
                        XCTAssertEqual(next.layout, .islandRings)
                        XCTAssertNotEqual(next.approachLandmark, ride.approachLandmark)
                        XCTAssertEqual(next.scenery != ride.scenery, changeWorld)
                        XCTAssertEqual(next.paint != ride.paint, changePaint)
                        XCTAssertEqual(next, try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(next)))
                        ride = next
                    }
                }
            }
        }
        let legacy = Data(#"{"layout":"ridgeRunner","scenery":"lanterns","paint":"automatic","seed":1}"#.utf8)
        let old = try JSONDecoder().decode(RideAppearance.self, from: legacy)
        XCTAssertEqual(old.rerolled().scenery, .lanterns)
        XCTAssertEqual(old.rerolled().railTint, RideScenery.lanterns.rails)
    }

    func testSeededLandmarksKeepClearanceAndVaryAcrossCourses() {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            for style in RideScenery.allCases {
                let look = RideAppearance(layout: layout, scenery: style, seed: 170)
                let props = CoasterWorld.placements(on: track, look: look)
                XCTAssertEqual(props, CoasterWorld.placements(on: track, look: look))
                let other = CoasterWorld.placements(on: track, look: look.rerolled())
                let landmarks = props.filter { $0.id < 100 }
                XCTAssertGreaterThan(landmarks.count, 5, "\(layout) \(style)")
                XCTAssertNotEqual(landmarks.map(\.position), other.filter { $0.id < 100 }.map(\.position))
                XCTAssertEqual(Set(props.map(\.id)).count, props.count)
                for prop in props {
                    XCTAssertGreaterThan(track.runoutClearance(at: prop.position), prop.radius + 22)
                    XCTAssertEqual(prop.position.y, CoasterWorld.ground(prop.position.x, prop.position.z, style))
                }
                for prop in landmarks {
                    XCTAssertGreaterThan(track.minimumClearance(at: prop.position, count: 960), prop.radius + 7)
                }
            }
        }
    }

    func testExtremeDurationsRemainOnTheMeasuredCourseUntilTheLastApproach() {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            for duration in [0.001, 1.0, 86_400.0, 3_200_000_000.0, 31_557_600_000.0] {
                let timing = RideTiming(signedSecondsRemaining: duration)
                let position = track.point(at: timing.signedDistance)
                XCTAssertTrue(position.x.isFinite && position.y.isFinite && position.z.isFinite)
                let oneLapLater = track.point(at: timing.signedDistance + track.length)
                XCTAssertLessThan(simd_distance(position, oneLapLater), 0.001)
                XCTAssertEqual(timing.showsBanner, duration <= RideTiming.bannerApproachSeconds)
            }
        }
    }
}

extension CoasterCourseTests {
    func testFinishClothClearsCenteredReadoutOnApproach() {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            let cloth = track.point(at: 0) + V3(0, 4.05, 0)
            for seconds in [1.5, 2, 2.5, 3] {
                let pose = track.camera(timing: .init(signedSecondsRemaining: seconds), reduced: false)
                let forward = simd_normalize(pose.target - pose.eye)
                let right = simd_normalize(simd_cross(V3(0, 1, 0), forward))
                let up = simd_cross(forward, right) * cos(pose.roll) - right * sin(pose.roll)
                let offset = cloth - pose.eye
                let projectedY = simd_dot(up, offset) / (simd_dot(forward, offset) * 0.66)
                XCTAssertGreaterThan(projectedY, 0.16, "\(layout) at \(seconds)s")
            }
        }
    }
}

extension CoasterCourseTests {
    func testSkippedZeroFrameKeepsBannerDigitsAndFadeOnOneDeadline() {
        let timer = Countdown.duration(title: "Ride", minutes: 1, theme: .coaster, now: zero)
        let anchor = RideClockAnchor(wall: zero, monotonic: 100)
        let track = CoasterTrack(layout: .ridgeRunner)
        let station = track.frame(at: RideTiming.bannerDistance)
        let forward = simd_normalize(V3(station.forward.x, 0, station.forward.z))

        // No render at zero. The next update must already be braking and fading.
        for offset in [-0.009, 0.024, 0.487, 1.006] {
            let frame = timer.dueAt.addingTimeInterval(offset)
            let tick = anchor.monotonic + frame.timeIntervalSince(anchor.wall)
            let timing = RideTiming(signedSecondsRemaining: anchor.remaining(
                deadline: timer.dueAt, pausedAt: nil, tick: tick, skipOutro: false))
            let eye = track.camera(timing: timing, reduced: false).eye
            let beyondBanner = simd_dot(eye - station.position, forward) > 0
            let digits = timer.sample(at: frame)
            XCTAssertEqual(digits.clock, offset < 0 ? "0:01" : "0:00")
            XCTAssertEqual(beyondBanner, digits.done)
            XCTAssertEqual(timing.speed < RideTiming.cruiseMetersPerSecond, digits.done)
            XCTAssertEqual(timer.readoutOpacity(at: frame), 0.5 * min(1, max(0, 1 - offset)), accuracy: 1e-6)
        }
    }

    func testParkedHoldAndFadeWaitForLongFirstFall() throws {
        let items = (1...3).map { collapseItem($0, V3(-0.3, -0.2, 0.2), V3(0.3, 0.6, 0.8)) }
        let plan = CoasterCollapsePlan(items: items, camera: matrix_identity_float4x4, seed: 96, scenery: .alpine)
        let drops = plan.meshOrdered.sorted { $0.begins < $1.begins }
        let first = try XCTUnwrap(drops.first)
        let last = try XCTUnwrap(drops.last)
        let stoppedAt = first.begins - 10
        let parked = RideTiming(signedSecondsRemaining: -stoppedAt)
        XCTAssertGreaterThan(RideTiming(signedSecondsRemaining: -stoppedAt + 0.001).speed, 0)
        XCTAssertEqual(parked.speed, 0)
        XCTAssertEqual(parked.signedDistance, RideTiming(signedSecondsRemaining: -first.begins).signedDistance)
        XCTAssertEqual(first.displacement(at: stoppedAt + 9.999), 0)
        XCTAssertLessThan(first.displacement(at: stoppedAt + 10.001), 0)

        // Seed 96 starts a 3.81 s fall before two shorter falls. The last
        // object to start is underground while the first is still in flight.
        XCTAssertEqual(drops.count, 3)
        XCTAssertGreaterThan(first.ends, last.ends + 2)
        XCTAssertGreaterThan(first.displacement(at: last.ends), first.displacement(at: first.ends))
        XCTAssertEqual(plan.completesAt, first.ends)
        XCTAssertTrue(drops.allSatisfy { $0.ends <= plan.completesAt })
    }
}

extension CoasterCourseTests {
    func testLandmarkMeshesHaveDistinctProfilesAndFitTheirPlacementRadius() {
        let inventory = RideScenery.allCases.flatMap { $0.landmarks }
        XCTAssertEqual(inventory.count, 15)
        XCTAssertEqual(Set(inventory), Set(RideLandmark.allCases))
        var profiles = Set<[Int]>()
        for design in RideLandmark.allCases {
            var mesh = WorldMesh()
            let white = V4(repeating: 1)
            CoasterWorld.landmark(&mesh, design, at: .zero, scale: 1, facing: V3(0, 0, 1),
                                  tint: white, glow: white)
            XCTAssertLessThanOrEqual(mesh.bounds.0.y, 0)
            XCTAssertGreaterThan(mesh.bounds.1.y, 6)
            // Compare the front silhouettes without relying on color or triangle counts.
            var profile = [Int](repeating: 0, count: 20)
            for vertex in mesh.vertices {
                let p = vertex.position
                XCTAssertLessThanOrEqual(p.x * p.x + p.z * p.z, 3.2 * 3.2, "\(design)")
                let row = max(0, min(19, Int(p.y * 2)))
                profile[row] = max(profile[row], Int((abs(p.x) * 10).rounded()))
            }
            XCTAssertTrue(profiles.insert(profile).inserted, "\(design)")
        }
        XCTAssertEqual(profiles.count, 15)
    }

    func testUnversionedSavesRetainBothOriginalSelectorsUntilExplicitRemix() throws {
        // Bits 8 and 9 are set. The pair selects the sailboat, whereas the
        // three-design sequence starts on the lighthouse for this same seed.
        let data = Data(#"{"layout":"islandRings","scenery":"lanterns","paint":"mint","seed":992}"#.utf8)
        let old = try JSONDecoder().decode(RideAppearance.self, from: data)
        XCTAssertNil(old.landmarkVersion)
        let saved = try JSONEncoder().encode(old)
        XCTAssertEqual(try JSONDecoder().decode(RideAppearance.self, from: saved), old)
        XCTAssertNil(RideAppearance.legacy(id: UUID()).landmarkVersion)
        let track = CoasterTrack(layout: old.layout)
        func sequence(_ ride: RideAppearance) -> [RideLandmark] {
            CoasterWorld.placements(on: track, look: ride).compactMap { prop in
                guard case let .landmark(design, _) = prop.model else { return nil }
                return design
            }
        }
        XCTAssertEqual(sequence(old), [.sailboat, .lighthouse, .sailboat, .lighthouse])
        let fresh = RideAppearance(layout: old.layout, scenery: old.scenery, paint: old.paint, seed: old.seed)
        XCTAssertEqual(sequence(fresh), [.lighthouse, .sailboat, .pagoda, .lighthouse])
        XCTAssertEqual(old.rerolled().approachLandmark, .pagoda)
        XCTAssertEqual(old.rerolled().landmarkVersion, fresh.landmarkVersion)
        XCTAssertEqual(old.seed, 992)
    }

    func testThreeDesignCycleIsStableAcrossSeedExtremesAndReopening() throws {
        for style in RideScenery.allCases {
            for seed: UInt64 in [0, 256, 512, .max] {
                let start = RideAppearance(scenery: style, seed: seed)
                var current = start
                var designs: [RideLandmark] = []
                for _ in 0..<3 {
                    let data = try JSONEncoder().encode(current)
                    let restored = try JSONDecoder().decode(RideAppearance.self, from: data)
                    XCTAssertEqual(current, restored)
                    designs.append(restored.approachLandmark)
                    XCTAssertEqual(current.rerolled(), restored.rerolled())
                    current = restored.rerolled()
                }
                XCTAssertEqual(Set(designs), Set(style.landmarks))
                XCTAssertEqual(current.approachLandmark, start.approachLandmark)
            }
        }
    }

    func testShortRideShowsAllThreeLandmarksAcrossRestarts() throws {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            // One second into a 12-second ride, the landmark should be beside the
            // readout, and ahead of the camera rather than behind the rider.
            let camera = track.camera(timing: RideTiming(signedSecondsRemaining: 11), reduced: false)
            let forward = simd_normalize(camera.target - camera.eye)
            let horizontal = simd_normalize(simd_cross(V3(0, 1, 0), forward))
            let vertical = simd_cross(forward, horizontal)
            let right = horizontal * cos(camera.roll) + vertical * sin(camera.roll)
            let up = vertical * cos(camera.roll) - horizontal * sin(camera.roll)
            for style in RideScenery.allCases {
                let look = RideAppearance(layout: layout, scenery: style, seed: 170)
                let timer = Countdown(title: "Ride", theme: .coaster, kind: .duration, minutes: 1,
                                      beganAt: zero, dueAt: zero.addingTimeInterval(12), ride: look)
                let restored = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
                let next = restored.restarted(at: zero).rideLook
                XCTAssertEqual(next, timer.restarted(at: zero).rideLook)
                XCTAssertEqual(next.scenery, style)
                var visible = Set<RideLandmark>()
                for run in [restored.rideLook, next, next.rerolled()] {
                    let props = CoasterWorld.placements(on: track, look: run)
                    let prop = try XCTUnwrap(props.first { $0.id == track.approachGroup * 3 })
                    guard case let .landmark(design, _) = prop.model else {
                        return XCTFail("Missing approach landmark on \(layout)")
                    }
                    visible.insert(design)
                    let center = prop.position + V3(0, prop.scale * 4.5, 0)
                    let delta = center - camera.eye
                    let depth = simd_dot(forward, delta)
                    XCTAssertGreaterThan(depth, 0)
                    let x = abs(simd_dot(right, delta) / (depth * 0.66 * (16.0 / 9.0)))
                    let y = abs(simd_dot(up, delta) / (depth * 0.66))
                    XCTAssertTrue((0.28...0.88).contains(x), "\(layout) \(design) x=\(x)")
                    XCTAssertLessThan(y, 0.86, "\(layout) \(design)")
                }
                XCTAssertEqual(visible, Set(style.landmarks))
            }
        }
    }

    func testSavedSeedsReplayLandmarkGroupsAndRerollsChangeTheirSpacing() throws {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            var patterns = Set<[Int]>()
            for style in RideScenery.allCases {
                for seed: UInt64 in [170, 491, 992] {
                    let look = RideAppearance(layout: layout, scenery: style, seed: seed)
                    let data = try JSONEncoder().encode(look)
                    let restored = try JSONDecoder().decode(RideAppearance.self, from: data)
                    let props = CoasterWorld.placements(on: track, look: look)
                    XCTAssertEqual(props, CoasterWorld.placements(on: track, look: restored))
                    var groups: [Int] = []
                    for prop in props {
                        guard case let .landmark(design, facing) = prop.model else { continue }
                        XCTAssertTrue(style.landmarks.contains(design))
                        XCTAssertLessThan(prop.id, 100)
                        XCTAssertEqual(prop.id % 3, 0)
                        XCTAssertEqual(simd_length(facing), 1, accuracy: 0.0001)
                        XCTAssertEqual(facing.y, 0)
                        XCTAssertGreaterThan(track.minimumClearance(at: prop.position, count: 960), prop.radius + 7)
                        XCTAssertGreaterThan(track.runoutClearance(at: prop.position), prop.radius + 22)
                        let group = prop.id / 3
                        let d = CoasterWorld.clusterDistance(group, on: track, seed: seed)
                        let view = track.point(at: d - 32) - prop.position
                        XCTAssertGreaterThan(simd_dot(facing, simd_normalize(V3(view.x, 0, view.z))), 0.999)
                        groups.append(group)
                    }
                    XCTAssertFalse(groups.isEmpty, "\(layout) \(style) \(seed)")
                    patterns.insert(groups)
                    if style == .sandstone {
                        print("Landmark groups \(layout) \(seed): \(groups), lap \(track.length / RideTiming.cruiseMetersPerSecond)s")
                    }
                }
            }
            XCTAssertGreaterThan(patterns.count, 1, "\(layout)")
        }
    }
}
