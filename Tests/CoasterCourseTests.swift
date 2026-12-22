import Metal
import Foundation
import simd
import XCTest
@testable import KidsCountdown

final class CoasterCourseTests: XCTestCase {
    private let zero = Date(timeIntervalSinceReferenceDate: 900_000_000)

    func testAnyDurationArrivesAtSameBannerWithoutAnEarlyRepeat() {
        for layout in RideLayout.allCases {
            let track=CoasterTrack(layout:layout)
            XCTAssertGreaterThan(track.length, 2500)
            XCTAssertLessThan(track.length, 4400)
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
                let phase=Double(lap)*track.lapTravel/RideTiming.cruiseMetersPerSecond
                let previous=RideTiming(signedSecondsRemaining:phase)
                XCTAssertFalse(previous.showsBanner)
                XCTAssertLessThan(simd_distance(track.point(at: track.station(for: previous)),station.position),0.002)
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
        let cells = CoasterWorld.terrainCells
        XCTAssertEqual(items.first?.indices.lowerBound,cells*cells*6)
        let terrain = world.mesh.vertices.prefix((cells+1)*(cells+1))
        XCTAssertTrue(terrain.contains { $0.position.y > 100 })
        XCTAssertTrue(terrain.allSatisfy { $0.normal.y > 0 && abs(simd_length($0.normal)-1) < 0.001 })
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
                let landmarks = props.filter { $0.id < CoasterTrack.backgroundStart }
                XCTAssertGreaterThan(landmarks.count, 5, "\(layout) \(style)")
                XCTAssertNotEqual(landmarks.map(\.position), other.filter { $0.id < CoasterTrack.backgroundStart }.map(\.position))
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
            let cloth = track.point(at: 0) + V3(0, RideTiming.bannerBottom, 0)
            for seconds in [1.5, 2, 2.5, 2.75, 3] {
                let pose = track.camera(timing: .init(signedSecondsRemaining: seconds), reduced: false)
                let forward = simd_normalize(pose.target - pose.eye)
                let right = simd_normalize(simd_cross(V3(0, 1, 0), forward))
                let up = simd_cross(forward, right) * cos(pose.roll) - right * sin(pose.roll)
                let offset = cloth - pose.eye
                let projectedY = simd_dot(up, offset) / (simd_dot(forward, offset) * 0.66)
                XCTAssertGreaterThan(projectedY, 0.54, "\(layout) at \(seconds)s")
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
        XCTAssertEqual(inventory.count, 20)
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
        XCTAssertEqual(profiles.count, 20)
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
        XCTAssertEqual(Array(sequence(old).prefix(4)), [.sailboat, .lighthouse, .sailboat, .lighthouse])
        let versionTwo = Data(#"{"layout":"islandRings","scenery":"lanterns","paint":"mint","seed":992,"landmarkVersion":2}"#.utf8)
        let prior = try JSONDecoder().decode(RideAppearance.self, from: versionTwo)
        XCTAssertEqual(Array(sequence(prior).prefix(4)), [.lighthouse, .sailboat, .pagoda, .lighthouse])
        XCTAssertEqual(prior, try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(prior)))
        let fresh = RideAppearance(layout: old.layout, scenery: old.scenery, paint: old.paint, seed: old.seed)
        XCTAssertEqual(fresh.landmarkVersion, 3)
        XCTAssertEqual(sequence(fresh).first, .lanternGate)
        XCTAssertEqual(prior.rerolled().landmarkVersion, 3)
        XCTAssertEqual(prior.rerolled().approachLandmark, .sailboat)
        XCTAssertEqual(old.rerolled().approachLandmark, .pagoda)
        XCTAssertEqual(old.rerolled().landmarkVersion, fresh.landmarkVersion)
        XCTAssertEqual(old.seed, 992)
    }

    func testFourDesignCycleIsStableAcrossSeedExtremesAndReopening() throws {
        for style in RideScenery.allCases {
            for seed: UInt64 in [0, 256, 512, 768, .max] {
                let start = RideAppearance(scenery: style, seed: seed)
                var current = start
                var designs: [RideLandmark] = []
                for _ in 0..<4 {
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

    func testShortRideShowsAllFourLandmarksAcrossRestarts() throws {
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
                for run in [restored.rideLook, next, next.rerolled(), next.rerolled().rerolled()] {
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
                        XCTAssertLessThan(prop.id, CoasterTrack.backgroundStart)
                        XCTAssertEqual(prop.id % 3, 0)
                        XCTAssertEqual(simd_length(facing), 1, accuracy: 0.0001)
                        XCTAssertEqual(facing.y, 0)
                        XCTAssertGreaterThan(track.minimumClearance(at: prop.position, count: 960), prop.radius + 7)
                        XCTAssertGreaterThan(track.runoutClearance(at: prop.position), prop.radius + 22)
                        let group = prop.id / 3
                        let d = CoasterWorld.clusterDistance(group, on: track, look: look)
                        let view = track.point(at: d - 32) - prop.position
                        XCTAssertGreaterThan(simd_dot(facing, simd_normalize(V3(view.x, 0, view.z))), 0.999)
                        groups.append(group)
                    }
                    XCTAssertFalse(groups.isEmpty, "\(layout) \(style) \(seed)")
                    patterns.insert(groups)
                    if style == .sandstone {
                        print("Landmark groups \(layout) \(seed): \(groups), lap \(track.lapTravel / RideTiming.cruiseMetersPerSecond)s")
                    }
                }
            }
            XCTAssertGreaterThan(patterns.count, 1, "\(layout)")
        }
    }
}

extension CoasterCourseTests {
    func testEarlierLandmarkVersionsKeepTheirDivisorUntilRerolled() throws {
        for version: Int? in [nil, 1, 2] {
            let count = version == 2 ? 3 : 2
            for style in RideScenery.allCases {
                for seed: UInt64 in [0, 255, 256, 512, 768, 992, .max] {
                    let saved = RideAppearance(scenery: style, seed: seed, landmarkVersion: version)
                    let data = try JSONEncoder().encode(saved)
                    let look = try JSONDecoder().decode(RideAppearance.self, from: data)
                    XCTAssertEqual(look, saved)
                    let index = Int((seed >> 8) % UInt64(count))
                    XCTAssertEqual(look.landmarkCount, count)
                    XCTAssertEqual(look.approachLandmark, style.landmarks[index])
                    let next = look.rerolled()
                    XCTAssertEqual(next.landmarkVersion, 3)
                    XCTAssertEqual(next.approachLandmark, style.landmarks[index + 1])
                    XCTAssertEqual(next, saved.rerolled())
                }
            }
        }
    }

    func testWideProfilesClearTrackAndClockDuringShortApproach() throws {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            let side: Float = layout == .ridgeRunner ? -1 : 1
            for style in RideScenery.allCases {
                for seed: UInt64 in [0, 170, 256, 491, 768, 992, .max] {
                    let look = RideAppearance(layout: layout, scenery: style, seed: seed)
                    if look.approachIndex == 1 && style != .alpine { continue }
                    let props = CoasterWorld.placements(on: track, look: look)
                    let prop = try XCTUnwrap(props.first { $0.id == track.approachGroup * 3 })
                    guard case let .landmark(design, facing) = prop.model else { return XCTFail("Missing landmark") }
                    XCTAssertEqual(design, style.landmarks[look.approachIndex])
                    let context = "\(layout) \(design) \(seed)"
                    XCTAssertGreaterThan(track.minimumClearance(at: prop.position, count: 960), prop.radius + 7, context)
                    XCTAssertGreaterThan(track.runoutClearance(at: prop.position), prop.radius + 22, context)

                    var mesh = WorldMesh()
                    CoasterWorld.landmark(&mesh, design, at: prop.position, scale: prop.scale,
                                          facing: facing, tint: prop.color, glow: style.highlight)
                    let offsets = mesh.vertices.map { V3($0.position.x, $0.position.y, $0.position.z) - prop.position }
                    let radius = offsets.map { simd_length(SIMD2($0.x, $0.z)) }.max() ?? .infinity
                    XCTAssertLessThanOrEqual(radius, prop.radius, context)
                    XCTAssertTrue(offsets.contains { $0.y < 0 }, context)

                    // Match MetalWorld's 16:9 projection. Keeping every vertex on one
                    // side of this strip also keeps edges and filled triangles clear.
                    for tick in 0...4 {
                        let timing = RideTiming(signedSecondsRemaining: 12 - Double(tick) / 4)
                        let pose = track.camera(timing: timing, reduced: false)
                        let forward = simd_normalize(pose.target - pose.eye)
                        let horizontal = simd_normalize(simd_cross(V3(0, 1, 0), forward))
                        let right = horizontal * cos(pose.roll) + simd_cross(forward, horizontal) * sin(pose.roll)
                        var nearest = Float.infinity, farthest = -Float.infinity
                        for offset in offsets {
                            let delta = prop.position + offset - pose.eye
                            let depth = simd_dot(forward, delta)
                            guard depth > 0 else { return XCTFail(context) }
                            let x = side * simd_dot(right, delta) / (depth * 0.66 * (16.0 / 9.0))
                            nearest = min(nearest, x)
                            farthest = max(farthest, x)
                        }
                        XCTAssertGreaterThan(nearest, 0.20, context)
                        XCTAssertLessThan(nearest, 0.90, context)
                        if tick == 0 { XCTAssertLessThan(farthest, 1, context) }
                    }
                }
            }
        }
    }

    func testFourthLandmarksStayWholeThroughBrakingHoldAndFall() throws {
        for style in RideScenery.allCases {
            let look = RideAppearance(scenery: style, seed: 992)
            let world = CoasterWorld(look: look)
            let id = world.track.approachGroup * 3
            let parts = world.collapseItems.filter { $0.id == id }
            XCTAssertEqual(parts.count, 1)
            let piece = try XCTUnwrap(parts.first)
            XCTAssertEqual(piece.kind, .scenery)
            var mesh = WorldMesh()
            CoasterWorld.landmark(&mesh, style.landmarks[3], at: .zero, scale: 1,
                                  facing: V3(0, 0, 1), tint: .zero, glow: .zero)
            XCTAssertEqual(piece.indices.count, mesh.indices.count)

            // Put the entire object inside a test frustum, even when parked facing away.
            var camera = simd_float4x4(diagonal: V4(0.0005, 0.0005, 0.0005, 1))
            camera.columns.3.z = 0.5
            let plan = CoasterCollapsePlan(items: parts, camera: camera, seed: look.seed, scenery: style)
            let drop = try XCTUnwrap(plan.meshOrdered.first)
            XCTAssertEqual(RideTiming(signedSecondsRemaining: 0).signedDistance, RideTiming.bannerDistance)
            XCTAssertEqual(RideTiming(signedSecondsRemaining: -4).speed, 0)
            XCTAssertEqual(drop.begins, 14)
            XCTAssertEqual(drop.displacement(at: 13.999), 0)
            XCTAssertLessThan(drop.displacement(at: 14.01), 0)
            XCTAssertLessThan(piece.upper.y + drop.displacement(at: plan.completesAt), -1)
            XCTAssertEqual(plan.completesAt, drop.ends)
        }
    }
}

extension CoasterCourseTests {
    func testTexturePersistenceAndFallback() throws {
        let base = RideAppearance(layout: .islandRings, scenery: .candy, paint: .mint,
                                  seed: 992, shuffleScenery: true, shufflePaint: true)
        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let legacy = try encoder.encode(base)
        XCTAssertFalse(String(decoding: legacy, as: UTF8.self).contains("texturePack"))
        XCTAssertEqual(try decoder.decode(RideAppearance.self, from: legacy).texture, .original)
        var future = base
        future.texturePack = "future"
        let unknown = try decoder.decode(RideAppearance.self, from: encoder.encode(future))
        XCTAssertEqual(unknown.texture, .original)
        XCTAssertEqual(unknown.seed, base.seed)
        for pack in RideTexture.allCases {
            var look = base
            look.texture = pack
            let timer = Countdown(title: "Ride", theme: .coaster, kind: .duration, minutes: 1,
                                  beganAt: zero, dueAt: zero.addingTimeInterval(60), ride: look)
            let saved = try decoder.decode(Countdown.self, from: encoder.encode(timer))
            XCTAssertEqual(saved.rideLook.texture, pack)
            XCTAssertEqual(saved.restarted(at: zero).rideLook.texture, pack)
            var restored = saved.rideLook
            restored.texture = .original
            XCTAssertEqual(restored, base)
        }
    }

    func testTextureLeavesCourseAndCollapseGeometryUnchanged() {
        var look = RideAppearance(scenery: .sandstone, seed: 992)
        let original = CoasterWorld(look: look)
        for pack in RideTexture.allCases.dropFirst() {
            look.texture = pack
            let other = CoasterWorld(look: look)
            XCTAssertEqual(original.mesh.indices, other.mesh.indices)
            XCTAssertEqual(original.mesh.vertices.count, other.mesh.vertices.count)
            XCTAssertTrue(zip(original.mesh.vertices, other.mesh.vertices).allSatisfy {
                $0.position == $1.position && $0.normal == $1.normal &&
                $0.pigment == $1.pigment && $0.surface == $1.surface && $0.material == $1.material
            })
            XCTAssertEqual(original.collapseItems.map(\.id), other.collapseItems.map(\.id))
        }
    }
}

extension CoasterCourseTests {
    func testSurfaceAssignmentsAndProtectedArt() {
        var roles = Set<Int>()
        for layout in [RideLayout.canyonBend, .ridgeRunner] {
            let world = CoasterWorld(look: .init(layout: layout, scenery: layout == .ridgeRunner ? .alpine : .sandstone, seed: 992))
            let vertices = world.mesh.vertices
            roles.formUnion(vertices.map { Int($0.material.w) })
            let station = world.collapseItems.filter { $0.kind == .station }
            XCTAssertFalse(station.isEmpty)
            for piece in station {
                XCTAssertTrue(world.mesh.indices[piece.indices].allSatisfy { vertices[Int($0)].material.w == 0 })
            }
            let rails = vertices.filter { Int($0.material.w) == RideSurface.rail.rawValue }
            XCTAssertTrue(rails.contains { $0.material.y > 0.116 })
            XCTAssertTrue(rails.contains { $0.material.y < 0 })
        }
        XCTAssertEqual(roles, Set(RideSurface.allCases.map(\.rawValue)))
        var balloon = WorldMesh()
        CoasterWorld.landmark(&balloon, .balloon, at: V3(4,3,2), scale: 2, facing: V3(1,0,0),
                              tint: .zero, glow: .zero)
        let fabric = balloon.vertices.filter { $0.material.w == Float(RideSurface.cloth.rawValue) }
        let basket = balloon.vertices.filter { $0.material.w == Float(RideSurface.wicker.rawValue) }
        XCTAssertFalse(fabric.isEmpty)
        XCTAssertFalse(basket.isEmpty)
        XCTAssertTrue(fabric.allSatisfy { $0.material.y > 2.5 })
        XCTAssertTrue(basket.allSatisfy { $0.material.y < 1.4 })
    }

    // Exercise the bundled vertex and fragment functions, varying ONLY the surface ID.
    func testMetalSurfaceRecipes() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let library = try device.makeDefaultLibrary(bundle: .main)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "countdown_mesh_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "countdown_mesh_fragment")
        descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 32, height: 32, mipmapped: false)
        spec.usage = .renderTarget
        spec.storageMode = .shared
        let target = try XCTUnwrap(device.makeTexture(descriptor: spec))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].storeAction = .store
        func sample(_ role: RideSurface, _ pack: RideTexture, height: Float = 0.08) throws -> [UInt32] {
            let buffer = try XCTUnwrap(queue.makeCommandBuffer())
            let encoder = try XCTUnwrap(buffer.makeRenderCommandEncoder(descriptor: pass))
            encoder.setRenderPipelineState(pipeline)
            let vertices = [V4(-1,-1,0,1),V4(3,-1,0,1),V4(-1,3,0,1)].map {
                WorldVertex(position: $0, normal: V4(0,1,0,0), pigment: V4(0.53,0.31,0.18,1),
                            surface: V4(0.4,0.2,0,0), material: V4($0.x,height,$0.y,Float(role.rawValue)))
            }
            var u = WorldUniforms(viewProjection: matrix_identity_float4x4, eyeTime: V4(0,3,2,0),
                                  forwardAspect: .zero, rightProgress: .zero, upCelebration: .zero,
                                  tintScene: .zero, textureID: pack.shaderID)
            var drop: Float = 0
            vertices.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!, length: $0.count, index: 0) }
            encoder.setVertexBytes(&u, length: MemoryLayout<WorldUniforms>.stride, index: 1)
            encoder.setFragmentBytes(&u, length: MemoryLayout<WorldUniforms>.stride, index: 1)
            encoder.setVertexBytes(&drop, length: 4, index: 2)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            buffer.commit()
            buffer.waitUntilCompleted()
            XCTAssertNil(buffer.error)
            var pixels = [UInt32](repeating: 0, count: 1024)
            target.getBytes(&pixels, bytesPerRow: 128, from: MTLRegionMake2D(0,0,32,32), mipmapLevel: 0)
            return pixels
        }
        let baseline = try sample(.protected, .original)
        for pack in RideTexture.allCases {
            let samples = try RideSurface.allCases.map { try sample($0, pack) }
            XCTAssertTrue(samples[0] == baseline)
            XCTAssertEqual(Set(samples).count, pack == .original ? 1 : samples.count, pack.title)
            if pack != .original {
                let crown = try sample(.rail, pack, height: 0.139)
                XCTAssertFalse(crown == samples[RideSurface.rail.rawValue])
            }
        }
    }
}

extension CoasterCourseTests {
    func testQuaysOnlyReplaceSpacedLagoonPostsOnNewRuns() throws {
        let oldJSON = Data(#"{"layout":"islandRings","scenery":"lanterns","paint":"mint","seed":170,"landmarkVersion":3}"#.utf8)
        let saved = try JSONDecoder().decode(RideAppearance.self, from: oldJSON)
        XCTAssertNil(saved.quayVersion)
        XCTAssertNil(RideAppearance.legacy(id: UUID()).quayVersion)
        XCTAssertEqual(saved.rerolled().quayVersion, 1)
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            var sequences = Set<[CoasterWorld.Quay]>()
            for seed: UInt64 in [170, 512] {
                var old = saved
                old.layout = layout
                old.seed = seed
                // Isolate the quay migration from later approach placement changes.
                var look = RideAppearance(layout: layout, scenery: .lanterns, paint: .mint, seed: seed)
                look.propVersion = old.propVersion
                let decoded = try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(look))
                let props = CoasterWorld.placements(on: track, look: look)
                XCTAssertEqual(props, CoasterWorld.placements(on: track, look: decoded))
                let prior = CoasterWorld.placements(on: track, look: old)
                XCTAssertEqual(props.count, prior.count)
                var shapes: [CoasterWorld.Quay] = []
                var lastGroup = -2
                for (current, original) in zip(props, prior) {
                    guard case let .quay(shape, facing) = current.model else {
                        XCTAssertEqual(current, original)
                        continue
                    }
                    guard case let .scenery(variant) = original.model else { return XCTFail("Lost a landmark") }
                    XCTAssertEqual(variant.family, .lantern)
                    XCTAssertEqual(current.id, original.id)
                    XCTAssertEqual(current.position, original.position)
                    XCTAssertEqual(current.radius, original.radius)
                    XCTAssertEqual(current.id % 3, 0)
                    let group = current.id / 3
                    XCTAssertLessThan(group, track.approachGroup)
                    XCTAssertGreaterThanOrEqual(group - lastGroup, 2)
                    XCTAssertGreaterThan(track.minimumClearance(at: current.position, count: 960), current.radius + 7)
                    XCTAssertGreaterThan(track.runoutClearance(at: current.position), current.radius + 22)
                    XCTAssertEqual(simd_length(facing), 1, accuracy: 0.00001)
                    XCTAssertEqual(facing.y, 0)
                    lastGroup = group
                    shapes.append(shape)
                }
                XCTAssertEqual(shapes.count, 2)
                XCTAssertEqual(Set(shapes), Set(CoasterWorld.Quay.allCases))
                sequences.insert(shapes)
            }
            XCTAssertEqual(sequences.count, 2)
        }
    }

    func testQuayBoundsSurfacesAndSingleCollapseRange() throws {
        let ride = RideAppearance(scenery: .lanterns, seed: 170)
        let world = CoasterWorld(look: ride)
        var counts = Set<Int>()
        for prop in CoasterWorld.placements(on: world.track, look: ride) {
            guard case let .quay(shape, facing) = prop.model else { continue }
            var mesh = WorldMesh()
            CoasterWorld.quay(&mesh, shape, at: prop.position, scale: prop.scale,
                              facing: facing, glow: ride.scenery.highlight)
            let spans = world.collapseItems.filter { $0.id == prop.id && $0.kind == .scenery }
            XCTAssertEqual(spans.count, 1)
            XCTAssertEqual(spans.first?.indices.count, mesh.indices.count)
            XCTAssertLessThan(mesh.indices.count, 1600)
            XCTAssertTrue(mesh.vertices.allSatisfy { vertex in
                let p = vertex.position
                let r = simd_length(SIMD2(p.x - prop.position.x, p.z - prop.position.z))
                return r <= prop.radius && p.y <= prop.position.y + 5 * prop.scale
            })
            XCTAssertEqual(Set(mesh.vertices.map { Int($0.material.w) }),
                           [RideSurface.trunk.rawValue, RideSurface.protected.rawValue])
            XCTAssertTrue(mesh.vertices.filter { $0.surface.z > 0 }.allSatisfy { $0.material.w == 0 })
            counts.insert(mesh.indices.count)
        }
        XCTAssertEqual(counts.count, 2)
    }
}

extension CoasterCourseTests {
    func testSculptedPropsFitReservedFootprintsAndMeshBudget() {
        for variant in SceneryVariant.catalog {
            let model = CoasterWorld.model(for: variant)
            let radius: Float = variant.family == .mesa ? 6 : 3.2
            XCTAssertLessThanOrEqual(model.indices.count, 1600, "\(variant)")
            XCTAssertTrue(model.vertices.allSatisfy { v in
                let p = v.position
                return p.y >= -0.001 && p.y.isFinite && p.x*p.x+p.z*p.z <= radius*radius &&
                    simd_length_squared(v.normal).isFinite && (v.surface.z == 0 || v.material.w == 0)
            }, "\(variant)")
        }
    }

    func testPropUpgradeKeepsSavedRidesAndSingleCollapseRanges() throws {
        let json = Data(#"{"layout":"canyonBend","scenery":"lanterns","paint":"automatic","seed":170,"landmarkVersion":3,"quayVersion":1}"#.utf8)
        let saved = try JSONDecoder().decode(RideAppearance.self, from: json)
        XCTAssertNil(saved.propVersion)
        XCTAssertNil(RideAppearance.legacy(id: UUID()).propVersion)
        XCTAssertEqual(saved.rerolled().propVersion, 2)
        var families = Set<SceneryFamily>()
        for style in RideScenery.allCases {
            let look = RideAppearance(scenery: style, seed: 170)
            let world = CoasterWorld(look: look)
            for prop in CoasterWorld.placements(on: world.track, look: look) {
                guard case let .scenery(variant) = prop.model else { continue }
                families.insert(variant.family)
                let pieces = world.collapseItems.filter { $0.kind == .scenery && $0.id == prop.id }
                XCTAssertEqual(pieces.count, 1)
                XCTAssertEqual(pieces.first?.indices.count, CoasterWorld.model(for: variant).indices.count)
            }
        }
        XCTAssertEqual(families, Set(SceneryFamily.allCases))
    }
}

extension CoasterCourseTests {
    func testDetailedLandmarksReplayTheirPlacementAndFallAsUnits() throws {
        let cases: [(RideScenery,UInt64)] = [
            (.sandstone,170), (.alpine,170), (.lanterns,170), (.candy,170), (.crystal,170), (.alpine,491)
        ]
        for (style,seed) in cases {
            let look = RideAppearance(scenery: style, seed: seed)
            var prior = look
            prior.propVersion = 1
            let saved = try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(prior))
            XCTAssertEqual(saved, prior)
            XCTAssertEqual(saved.rerolled().propVersion, 2)
            let world = CoasterWorld(look: look)
            let id = world.track.approachGroup * 3
            let reopened = try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(look))
            let props = CoasterWorld.placements(on: world.track, look: look)
            XCTAssertEqual(CoasterWorld.placements(on: world.track, look: reopened), props)
            let prop = try XCTUnwrap(props.first { $0.id == id })
            guard case let .landmark(design, facing) = prop.model else { return XCTFail("Missing landmark") }
            XCTAssertEqual(design, look.approachLandmark)
            var model = WorldMesh()
            CoasterWorld.landmark(&model, design, at: prop.position, scale: prop.scale,
                                  facing: facing, tint: prop.color, glow: style.highlight)
            let parts = world.collapseItems.filter { $0.id == id }
            XCTAssertEqual(parts.count, 1)
            let piece = try XCTUnwrap(parts.first)
            XCTAssertEqual(piece.indices.count, model.indices.count)
            XCTAssertLessThan(piece.indices.count, 16_000, "\(design)")
            XCTAssertTrue(model.vertices.allSatisfy { vertex in
                let v = vertex.position
                return hypot(v.x-prop.position.x, v.z-prop.position.z) <= prop.radius &&
                    v.y.isFinite && (vertex.surface.z == 0 || vertex.material.w == 0)
            }, "\(design)")
            var camera = simd_float4x4(diagonal: V4(0.0005,0.0005,0.0005,1))
            camera.columns.3.z = 0.5
            let plan = CoasterCollapsePlan(items: parts, camera: camera, seed: seed, scenery: style)
            let drop = try XCTUnwrap(plan.meshOrdered.first)
            XCTAssertEqual(drop.displacement(at: 14), 0)
            XCTAssertLessThan(piece.upper.y + drop.displacement(at: plan.completesAt), -1)
        }
    }
}

extension CoasterCourseTests {
    func testDownhillBoostScalesWithSelectedPace() {
        for layout in RideLayout.allCases {
            for speed in RideSpeed.allCases {
                let track = CoasterTrack(layout: layout, inversions: .off, speed: speed)
                let cruise = RideTiming.cruiseMetersPerSecond * speed.multiplier
                func station(_ seconds: Double) -> Double {
                    track.station(for: .init(signedSecondsRemaining: seconds))
                }
                let lap = track.lapTravel / cruise
                let peak = stride(from: 0.1, to: lap, by: 0.1).map { seconds in
                    (station(seconds - 0.05) - station(seconds + 0.05)) / 0.1
                }.max() ?? 0
                XCTAssertEqual(peak, cruise * 1.4, accuracy: 0.001)
                // Measure complete laps outside the final speed blend. Brisk
                // and fast rides return to standard pace at the station.
                XCTAssertEqual(station(30 + 3 * lap) - station(30), -3 * track.length, accuracy: 0.0001)
                XCTAssertEqual(station(1), -min(cruise, RideTiming.cruiseMetersPerSecond), accuracy: 0.0001)
                XCTAssertEqual(station(0), 0)
            }
        }
    }

    func testLongCoursesFollowLocalGradeAndReturnToStationOnTime() {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            let cruise = RideTiming.cruiseMetersPerSecond
            func station(_ distance: Double) -> Double {
                track.station(for: RideTiming(signedSecondsRemaining: distance / cruise))
            }
            XCTAssertLessThan(track.lapTravel, track.length)
            for lap in [1.0, 3, 11] {
                for offset in [-0.1, 0, 0.1] {
                    XCTAssertEqual(station(lap * track.lapTravel + offset),
                                   -lap * track.length - offset, accuracy: 0.0001)
                }
            }
            XCTAssertEqual(station(85), -85, accuracy: 0.0001)
            XCTAssertEqual(station(0), 0)
            var uphill = 0, downhill = 0
            for meter in 1..<Int(track.lapTravel) {
                let distance = Double(meter)
                let d = station(distance)
                let rate = station(distance - 0.5) - station(distance + 0.5)
                XCTAssertTrue((0.999...1.401).contains(rate))
                let rail = track.frame(at: d)
                if rail.forward.y > 0.05 {
                    XCTAssertEqual(rate, 1, accuracy: 0.001)
                    uphill += 1
                } else if rail.forward.y < -0.34 {
                    XCTAssertGreaterThan(rate, 1.37)
                    downhill += 1
                }
                let camera = track.camera(timing: .init(signedSecondsRemaining: distance / cruise), reduced: false)
                let view = simd_normalize(camera.target - camera.eye)
                XCTAssertGreaterThan(simd_dot(view, rail.forward), 0.98)
                XCTAssertLessThan(simd_distance(camera.eye, rail.position + rail.up * 1.92), 0.001)
            }
            XCTAssertGreaterThan(min(uphill, downhill), 25)
        }
    }

    func testHeartlineRollsInvertRailsAndViewTogether() {
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            var rolls = 0
            var last = track.frame(at: 0).up
            for i in 1...Int(track.lapTravel) {
                let timing = RideTiming(signedSecondsRemaining: Double(i) / RideTiming.cruiseMetersPerSecond)
                let rail = track.frame(at: track.station(for: timing))
                if last.y >= 0 && rail.up.y < 0 { rolls += 1 }
                XCTAssertGreaterThan(simd_dot(last, rail.up), 0.98)
                if rail.up.y < -0.8 {
                    XCTAssertLessThan(cos(track.camera(timing: timing, reduced: false).roll), -0.65)
                    XCTAssertEqual(track.camera(timing: timing, reduced: true).roll, 0)
                }
                last = rail.up
            }
            XCTAssertEqual(rolls, layout == .cloudFigureEight ? 2 : layout == .ridgeRunner ? 1 : 0)
        }
    }
}

extension CoasterCourseTests {
    func testArcadesStayClearOfRidersRollsAndFinish() throws {
        let old = try JSONDecoder().decode(RideAppearance.self, from: Data(
            #"{"layout":"canyonBend","scenery":"sandstone","paint":"automatic","seed":992,"propVersion":2}"#.utf8))
        XCTAssertNil(old.arcadeVersion)
        XCTAssertNil(RideAppearance.legacy(id: UUID()).arcadeVersion)
        XCTAssertEqual(old.rerolled().arcadeVersion, 1)
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            XCTAssertTrue(CoasterWorld.arcadeSlots(on: track, look: old).isEmpty)
            var slots = Set<Int>()
            for seed: UInt64 in [0, 170, 992, 42, 819545] {
                let look = RideAppearance(layout: layout, seed: seed)
                let chosen = CoasterWorld.arcadeSlots(on: track, look: look)
                XCTAssertEqual(chosen.count, 3)
                XCTAssertEqual(chosen, CoasterWorld.arcadeSlots(on: track, look: look))
                slots.formUnion(chosen)
            }
            XCTAssertGreaterThan(slots.count, 3)
            for slot in slots {
                let d = Double(slot) * track.length / 19
                XCTAssertGreaterThan(track.length - d, 220)
                for offset in -12...12 {
                    XCTAssertEqual(track.inversion(at: d + Double(offset)), 0)
                }
                for scenery in RideScenery.allCases {
                    var mesh = WorldMesh()
                    CoasterWorld.arcade(&mesh, on: track, at: d, look: .init(layout: layout, scenery: scenery))
                    XCTAssertLessThan(mesh.indices.count, 5000)
                    XCTAssertFalse(mesh.vertices.isEmpty)
                    for offset in stride(from: -10, through: 10, by: 2) {
                        let f = track.frame(at: d + Double(offset))
                        let eye = f.position + f.up * 1.92
                        XCTAssertTrue(mesh.vertices.allSatisfy { v in
                            let p = v.position
                            return simd_distance_squared(eye, V3(p.x,p.y,p.z)) > 4
                        })
                    }
                }
            }
        }
    }
}

extension CoasterCourseTests {
    func testMetalDaylightCloudsRespectCameraSeedAndClock() throws {
        XCTAssertEqual(RideScenery.allCases.filter(\.hasDaylightClouds), [.sandstone, .alpine, .candy])
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let library = try device.makeDefaultLibrary(bundle: .main)
        let clouds = try XCTUnwrap(CoasterClouds.bake(device: device, queue: queue, library: library))
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "countdown_sky_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "countdown_day_fragment")
        descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 96, height: 54, mipmapped: false)
        spec.usage = .renderTarget
        spec.storageMode = .shared
        let target = try XCTUnwrap(device.makeTexture(descriptor: spec))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].storeAction = .store

        func frame(time: Float = 0, phase: Float = 0.4, x: Float = 0) throws -> [UInt32] {
            let command = try XCTUnwrap(queue.makeCommandBuffer())
            let encoder = try XCTUnwrap(command.makeRenderCommandEncoder(descriptor: pass))
            var u = WorldUniforms(viewProjection: matrix_identity_float4x4, eyeTime: V4(x,10,0,time),
                                  forwardAspect: V4(0,0,1,16.0/9), rightProgress: V4(1,0,0,0),
                                  upCelebration: V4(0,1,0,0), tintScene: .zero,
                                  scenery: V4(0,RideScenery.alpine.skyMode+1,0,phase))
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(clouds, index: 0)
            encoder.setFragmentBytes(&u, length: MemoryLayout<WorldUniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
            command.commit()
            command.waitUntilCompleted()
            XCTAssertNil(command.error)
            var pixels = [UInt32](repeating: 0, count: 96*54)
            target.getBytes(&pixels, bytesPerRow: 96*4, from: MTLRegionMake2D(0,0,96,54), mipmapLevel: 0)
            return pixels
        }
        let still = try frame()
        XCTAssertTrue(try frame() == still)
        for other in try [frame(time: 20), frame(phase: 0.9), frame(x: 120)] {
            XCTAssertGreaterThan(zip(still, other).filter { $0 != $1 }.count, 250)
            XCTAssertTrue(still.suffix(96*27) == other.suffix(96*27))
        }
    }
}

extension CoasterCourseTests {
    func testVerticalLoopTurnsBackAboveItsEntryAndKeepsCameraUprightRelativeToRails() throws {
        for layout in RideLayout.allCases {
            for pace in RideSpeed.allCases {
                for level in [RideInversions.couple, .few, .lots] {
                    let track = CoasterTrack(layout: layout, inversions: level, seconds: 60, seed: 992, speed: pace)
                    let slot = try XCTUnwrap(track.rolls?.first { $0.style == .verticalLoop })
                    let top = track.frame(at: slot.center)
                    let base = track.point(at: slot.center)
                    let heading = simd_normalize(track.point(at: slot.center+1)-track.point(at: slot.center-1))
                    XCTAssertGreaterThan(Double(top.position.y-base.y), 0.30 * slot.span)
                    XCTAssertLessThan(simd_dot(top.forward, heading), -0.95)
                    XCTAssertLessThan(top.up.y, -0.8)
                    var path = [V3]()
                    var clearance = Float.infinity
                    for i in 0...160 {
                        let d = slot.center + slot.span * (Double(i)/160 - 0.5)
                        let f = track.frame(at: d)
                        if i >= 80 {
                            for j in 0...min(80,i-40) {
                                clearance = min(clearance, simd_distance(path[j], f.position))
                            }
                        }
                        path.append(f.position)
                        XCTAssertEqual(simd_length(f.right), 1, accuracy: 0.001)
                        XCTAssertEqual(simd_dot(f.up, f.forward), 0, accuracy: 0.001)
                    }
                    XCTAssertGreaterThan(clearance, 4)
                    for tick in 1...600 {
                        let timing = RideTiming(signedSecondsRemaining: Double(tick)/10)
                        let d = track.station(for: timing)
                        guard abs(d-slot.center) < slot.span/2 else { continue }
                        let f = track.frame(at: d)
                        let camera = track.camera(timing: timing, reduced: false)
                        let view = simd_normalize(camera.target-camera.eye)
                        let right = WorldCamera.horizontal(for: view)
                        let up = simd_cross(view,right)*cos(camera.roll) - right*sin(camera.roll)
                        XCTAssertGreaterThan(simd_dot(up,f.up), 0.97)
                        XCTAssertLessThan(simd_distance(camera.eye, f.position+1.92*f.up), 0.001)
                    }
                }
            }
        }
    }

    func testRepeatedLegacyInversionsIncludeALoop() {
        for layout in [RideLayout.ridgeRunner, .cloudFigureEight] {
            let track = CoasterTrack(layout: layout, inversions: nil, seconds: 1800)
            let center = layout == .ridgeRunner ? -364.0 : -283.0
            let top = track.frame(at: center)
            XCTAssertGreaterThan(top.position.y-track.point(at: center).y, 20)
            XCTAssertLessThan(top.up.y, -0.8)
            XCTAssertLessThan(simd_distance(top.position,track.frame(at: center+track.length).position),0.001)
        }
    }

    func testInversionTotalsAcrossWholeTimer() throws {
        for layout in RideLayout.allCases {
            for minutes in [1, 5, 30] {
                for level in RideInversions.allCases {
                    let seconds = Double(minutes * 60)
                    let track = CoasterTrack(layout: layout, inversions: level, seconds: seconds, seed: 37)
                    let rolls = try XCTUnwrap(track.rolls)
                    XCTAssertEqual(rolls.count, level.rawValue)
                    XCTAssertEqual(rolls.filter { $0.style == .verticalLoop }.count, level == .off ? 0 : 1)
                    if level == .lots { XCTAssertEqual(Set(rolls.map(\.style)).count, 5) }
                    var inverted = false
                    var count = 0
                    for tick in 0...Int(seconds*4) {
                        let timing = RideTiming(signedSecondsRemaining: Double(tick)/4)
                        let d = track.station(for: timing)
                        let upsideDown = track.frame(at: d).up.y < 0
                        if upsideDown && !inverted {
                            count += 1
                            XCTAssertEqual(track.camera(timing: timing, reduced: true).roll, 0)
                        }
                        if tick <= 40 { XCTAssertEqual(track.inversion(at: d), 0) }
                        inverted = upsideDown
                    }
                    XCTAssertEqual(count, level.rawValue, "\(layout), \(minutes) min")
                    XCTAssertFalse(inverted)
                    for roll in rolls {
                        XCTAssertLessThan(track.frame(at: roll.center).up.y, -0.8)
                    }
                }
            }
        }
    }

    func testInversionRailVariantsAndPersistence() throws {
        let look = RideAppearance(layout: .cloudFigureEight, seed: 41, inversions: .lots)
        let saved = try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(look))
        XCTAssertEqual(saved.rerolled().inversions, .lots)
        XCTAssertNil(RideAppearance.legacy(id: UUID()).inversions)
        let world = CoasterWorld(look: saved, seconds: 1800)
        let track = world.track
        XCTAssertFalse(world.swaps.isEmpty)
        var end = 0
        for swap in world.swaps {
            XCTAssertGreaterThanOrEqual(swap.original.lowerBound, end)
            end = swap.original.upperBound
            XCTAssertLessThanOrEqual(end, world.baseCount)
            XCTAssertGreaterThanOrEqual(swap.alternate.lowerBound, world.baseCount)
            XCTAssertLessThanOrEqual(swap.alternate.upperBound, world.mesh.indices.count)
            XCTAssertFalse(swap.useAlternate(at: 0, length: track.length))
            XCTAssertEqual(swap.useAlternate(at: swap.center, length: track.length), !swap.finalLap)
            XCTAssertEqual(swap.useAlternate(at: swap.center-track.length, length: track.length), swap.finalLap)
        }
    }
}

extension CoasterCourseTests {
    func testCoasterPaceAndDeadline() throws {
        let old = RideAppearance.legacy(id: UUID())
        XCTAssertEqual(old.speed, .standard)
        for speed in RideSpeed.allCases {
            var look = old
            look.speed = speed
            let saved = try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(look))
            XCTAssertEqual(saved.rerolled().speed, speed)
            func distance(_ remaining: Double) -> Double {
                RideTiming(signedSecondsRemaining: remaining).distance(at: speed)
            }
            XCTAssertEqual(distance(30) - distance(31), RideTiming.cruiseMetersPerSecond * speed.multiplier, accuracy: 0.001)
            XCTAssertEqual(distance(-4), distance(-5))
            for layout in RideLayout.allCases {
                for seconds in [60.0, 300, 1800] {
                    let track = CoasterTrack(layout: layout, inversions: .lots, seconds: seconds, speed: speed)
                    let rolls = try XCTUnwrap(track.rolls)
                    XCTAssertEqual(rolls.count, 8, "\(layout) \(seconds) \(speed)")
                    let approach = track.station(for: .init(signedSecondsRemaining: 10))
                    XCTAssertTrue(rolls.allSatisfy { $0.center + $0.span / 2 < approach })
                    XCTAssertEqual(track.station(for: .init(signedSecondsRemaining: 0)), 0)
                }
            }
        }
    }
}

extension CoasterCourseTests {
    func testChristmasPorchesStayOutsideTheRide() throws {
        for layout in RideLayout.allCases {
            var look = RideAppearance(layout: layout, scenery: .alpine, seed: 992, inversions: .lots)
            let track = CoasterTrack(layout: layout, inversions: .lots, seconds: 180, seed: look.seed)
            XCTAssertTrue(CoasterWorld.cookieStops(on: track, look: look).isEmpty)
            look.backdrop = .christmas
            let restored = try JSONDecoder().decode(RideAppearance.self, from: JSONEncoder().encode(look))
            XCTAssertEqual(restored.rerolled().backdrop, .christmas)
            let stops = CoasterWorld.cookieStops(on: track, look: restored)
            XCTAssertGreaterThan(stops.count, 3)
            XCTAssertEqual(stops.map(\.center), CoasterWorld.cookieStops(on: track, look: look).map(\.center))
            for stop in stops {
                XCTAssertGreaterThan(track.minimumClearance(at: stop.center, count: 4096), 9.5)
                XCTAssertGreaterThan(track.runoutClearance(at: stop.center), 28)
                XCTAssertFalse(track.reserved(stop.station, margin: 25))
                XCTAssertLessThanOrEqual(stop.station, -170)
            }
            look.backdrop = RideBackdrop(rawValue: "alpine")
            XCTAssertNil(look.christmasVillage)
        }
    }

    func testChristmasVisitorDropsWithItsPorch() {
        var look = RideAppearance(seed: 992)
        look.backdrop = .christmas
        let world = CoasterWorld(look: look)
        let groups = world.collapseItems.filter { $0.id >= 5000 && $0.id < 5100 }
        XCTAssertEqual(groups.count, CoasterWorld.cookieStops(on: world.track, look: look).count)
        for group in groups {
            let vertices = world.mesh.indices[group.indices].map { world.mesh.vertices[Int($0)] }
            let animated = vertices.filter { $0.surface.w == 8 }
            XCTAssertEqual(Set(animated.map { $0.material.w }), [-2,-1,0,1,2,3])
            XCTAssertEqual(Set(animated.map { $0.position.w }).count, 1)
            XCTAssertTrue(vertices.contains { $0.surface.w != 8 })
        }
    }
}

extension CoasterCourseTests {
    func testGrovePlacementAndLegacyReplay() throws {
        let legacy = Data(#"{"layout":"ridgeRunner","scenery":"lanterns","paint":"automatic","seed":1}"#.utf8)
        let old = try JSONDecoder().decode(RideAppearance.self, from: legacy)
        XCTAssertNil(old.groveVersion)
        XCTAssertTrue(CoasterWorld.groves(on: CoasterTrack(layout: old.layout), look: old, props: [], stops: []).isEmpty)
        XCTAssertEqual(old.rerolled().groveVersion, 2)

        var trees = Set<CoasterWorld.Tree>()
        var animals = Set<CoasterWorld.Animal>()
        for layout in RideLayout.allCases {
            let track = CoasterTrack(layout: layout)
            for option in RideBackdrop.choices {
                var look = RideAppearance(layout: layout, seed: 992)
                look.backdrop = option
                let props = CoasterWorld.placements(on: track, look: look)
                let stops = CoasterWorld.cookieStops(on: track, look: look)
                let sites = CoasterWorld.groves(on: track, look: look, props: props, stops: stops)
                XCTAssertEqual(sites, CoasterWorld.groves(on: track, look: look, props: props, stops: stops))
                XCTAssertGreaterThanOrEqual(sites.count, 6, "\(layout) \(option)")
                XCTAssertTrue(sites.contains { $0.falls && $0.pool })
                XCTAssertTrue(sites.contains { !$0.pool })
                for (index, site) in sites.enumerated() {
                    trees.insert(site.tree)
                    animals.insert(site.animal)
                    func distance(_ p: V3) -> Float {
                        simd_length(SIMD2(site.center.x-p.x, site.center.z-p.z))
                    }
                    XCTAssertGreaterThan(track.minimumClearance(at: site.center, count: 4096), 16.6)
                    XCTAssertGreaterThan(track.runoutClearance(at: site.center), 35)
                    XCTAssertTrue(props.allSatisfy { distance($0.position) >= $0.radius + 12 })
                    XCTAssertTrue(stops.allSatisfy { distance($0.center) >= 18 })
                    XCTAssertTrue(sites.prefix(index).allSatisfy { distance($0.center) >= 25 })
                }
            }
        }
        XCTAssertEqual(trees, Set(CoasterWorld.Tree.allCases))
        XCTAssertEqual(animals, Set(CoasterWorld.Animal.allCases))
    }
}

extension CoasterCourseTests {
    func testVisitorsHaveDryClearingsAndReplayPriorGroves() throws {
        var seen = Set<CoasterWorld.Visitor>()
        for option in RideBackdrop.choices {
            var look = RideAppearance(seed: 992)
            look.backdrop = option
            let track = CoasterTrack(layout: look.layout)
            let props = CoasterWorld.placements(on: track, look: look)
            let stops = CoasterWorld.cookieStops(on: track, look: look)
            func sites(_ ride: RideAppearance) -> [CoasterWorld.Grove] {
                CoasterWorld.groves(on: track, look: ride, props: props, stops: stops)
            }
            let current = sites(look)
            let cast = Set(current.compactMap(\.visitor))
            seen.formUnion(cast)
            XCTAssertEqual(cast, Set(CoasterWorld.Visitor.cast(for: look)))
            XCTAssertEqual(cast.contains(.elf), option == .christmas)
            XCTAssertTrue(current.allSatisfy { $0.visitor == nil || (!$0.pool && !$0.falls) })
            XCTAssertTrue(current.contains { $0.visitor == nil && !$0.pool })
            look.groveVersion = 1
            let saved = try JSONEncoder().encode(look)
            let prior = sites(try JSONDecoder().decode(RideAppearance.self, from: saved))
            XCTAssertTrue(prior.allSatisfy { $0.visitor == nil })
            XCTAssertEqual(prior.map(\.station), current.map(\.station))
            XCTAssertEqual(prior.filter { $0.pool }, current.filter { $0.pool })
        }
        XCTAssertEqual(seen, Set(CoasterWorld.Visitor.allCases))
    }

    func testVisitorGeometryKeepsRestCoordinatesAndProtectedMaterials() {
        for role in CoasterWorld.Visitor.allCases {
            var mesh = WorldMesh()
            CoasterWorld.addVisitor(&mesh, role, origin: .zero, facing: V3(0,0,1), phase: 2.5)
            XCTAssertFalse(mesh.indices.isEmpty)
            XCTAssertTrue(mesh.indices.allSatisfy { Int($0) < mesh.vertices.count })
            XCTAssertTrue(mesh.vertices.allSatisfy { v in
                v.surface.w == Float(role.rawValue) && v.position.w == 2.5 && v.material.w == 0 &&
                v.material == V4(v.position.x,v.position.y,v.position.z,0) &&
                simd_length(SIMD2(v.position.x,v.position.z)) < 3.5
            }, "\(role)")
        }
    }
}

extension CoasterCourseTests {
    func testChaletGablesHaveOneRoofSurfacePerPixel() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let library = try device.makeDefaultLibrary(bundle: .main)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "countdown_mesh_vertex")
        desc.fragmentFunction = library.makeFunction(name: "countdown_mesh_fragment")
        desc.colorAttachments[0].pixelFormat = .rgba8Unorm
        desc.depthAttachmentPixelFormat = .depth32Float
        let pipeline = try device.makeRenderPipelineState(descriptor: desc)
        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .lessEqual
        depth.isDepthWriteEnabled = true
        let state = try XCTUnwrap(device.makeDepthStencilState(descriptor: depth))
        let size = 256
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: false)
        spec.usage = .renderTarget
        spec.storageMode = .shared
        let target = try XCTUnwrap(device.makeTexture(descriptor: spec))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        spec.pixelFormat = .depth32Float
        spec.storageMode = .private
        pass.depthAttachment.texture = try XCTUnwrap(device.makeTexture(descriptor: spec))
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1

        var mesh = WorldMesh()
        CoasterWorld.landmark(&mesh, .chalet, at: .zero, scale: 1, facing: V3(0,0,1),
                              tint: V4(repeating: 1), glow: RideScenery.alpine.highlight)
        // Distinguish the two roof halves even if they share the same snow.
        // Any coincident faces then change color when draw order is reversed.
        var roof = mesh.vertices.filter { $0.material.w == Float(RideSurface.snow.rawValue) }
        XCTAssertFalse(roof.isEmpty)
        for i in roof.indices {
            roof[i].pigment = i < roof.count/2 ? V4(1,0,0,1) : V4(0,0,1,1)
        }
        func render(_ angle: Float, reversed: Bool) throws -> [UInt8] {
            let x = sin(angle), z = cos(angle)
            let matrix = simd_float4x4(columns: (V4(z,0,-x/10,0), V4(0,1,0,0),
                                                 V4(-x,0,-z/10,0), V4(0,-5.9,0.5,1)))
            var u = WorldUniforms(viewProjection: matrix, eyeTime: V4(x*10,5.9,z*10,0),
                                  forwardAspect: .zero, rightProgress: .zero, upCelebration: .zero,
                                  tintScene: .zero, options: V4(0,0,0,1), scenery: V4(1,2,0,0))
            let command = try XCTUnwrap(queue.makeCommandBuffer())
            let encoder = try XCTUnwrap(command.makeRenderCommandEncoder(descriptor: pass))
            encoder.setRenderPipelineState(pipeline)
            encoder.setDepthStencilState(state)
            let vertices = try XCTUnwrap(device.makeBuffer(bytes: roof, length: roof.count * MemoryLayout<WorldVertex>.stride))
            var drop: Float = 0
            encoder.setVertexBuffer(vertices, offset: 0, index: 0)
            encoder.setVertexBytes(&u, length: MemoryLayout<WorldUniforms>.stride, index: 1)
            encoder.setVertexBytes(&drop, length: 4, index: 2)
            encoder.setFragmentBytes(&u, length: MemoryLayout<WorldUniforms>.stride, index: 1)
            for start in reversed ? [roof.count/2, 0] : [0, roof.count/2] {
                encoder.drawPrimitives(type: .triangle, vertexStart: start, vertexCount: roof.count/2)
            }
            encoder.endEncoding()
            command.commit()
            command.waitUntilCompleted()
            XCTAssertNil(command.error)
            var bytes = [UInt8](repeating: 0, count: size*size*4)
            target.getBytes(&bytes, bytesPerRow: size*4, from: MTLRegionMake2D(0,0,size,size), mipmapLevel: 0)
            return bytes
        }
        for end: Float in [0, .pi] {
            for offset: Float in [-0.24, 0, 0.24] {
                let a = try render(end+offset, reversed: false)
                let b = try render(end+offset, reversed: true)
                XCTAssertGreaterThan(a.filter { $0 != 0 }.count, 5000)
                XCTAssertTrue(a == b, "Depth conflict at angle \(end+offset)")
            }
        }
    }

    // Pan by two quarter-pixel steps. A resolved slope changes smoothly,
    // while undersampled snow grain flashes between the two end samples.
    func testSnowRemainsStableDuringSubpixelCameraMotion() throws {
        let device = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let queue = try XCTUnwrap(device.makeCommandQueue())
        let library = try device.makeDefaultLibrary(bundle: .main)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "countdown_mesh_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "countdown_mesh_fragment")
        descriptor.colorAttachments[0].pixelFormat = .rgba8Unorm
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let size = 96
        let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: false)
        spec.usage = .renderTarget
        spec.storageMode = .shared
        let target = try XCTUnwrap(device.makeTexture(descriptor: spec))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].storeAction = .store

        func frame(_ height: Float, _ alpha: Float, _ pack: RideTexture, _ shift: Float, _ pixel: Float) throws -> [Int] {
            let half = Float(size)*pixel*0.5
            let center = V3(shift*pixel,height,height > 0 ? 760 : 167)
            let normal = height > 0 ? V4(0,0.55,-0.835,0) : V4(0,1,0,0)
            let vertices = [V3(-1,0,-1),V3(3,0,-1),V3(-1,0,3)].map { corner -> WorldVertex in
                let p = center + corner*half
                return WorldVertex(position: V4(p,1), normal: normal, pigment: V4(0.19,0.37,0.23,alpha),
                                   surface: V4(0.89,0,0,2), material: V4(p,Float(RideSurface.snow.rawValue)))
            }
            let matrix = simd_float4x4(columns: (V4(1/half,0,0,0),.zero,V4(0,1/half,0,0),
                                                  V4(-center.x/half,-center.z/half,0.5,1)))
            var u = WorldUniforms(viewProjection:matrix, eyeTime:V4(0,25,0,0), forwardAspect:.zero,
                                  rightProgress:.zero, upCelebration:.zero, tintScene:.zero,
                                  options:V4(0,0,0,1), scenery:V4(1,2,0,0), textureID:pack.shaderID)
            let buffer = try XCTUnwrap(queue.makeCommandBuffer())
            let encoder = try XCTUnwrap(buffer.makeRenderCommandEncoder(descriptor: pass))
            encoder.setRenderPipelineState(pipeline)
            var drop: Float = 0
            vertices.withUnsafeBytes { encoder.setVertexBytes($0.baseAddress!,length:$0.count,index:0) }
            encoder.setVertexBytes(&u,length:MemoryLayout<WorldUniforms>.stride,index:1)
            encoder.setVertexBytes(&drop,length:4,index:2)
            encoder.setFragmentBytes(&u,length:MemoryLayout<WorldUniforms>.stride,index:1)
            encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
            encoder.endEncoding()
            buffer.commit()
            buffer.waitUntilCompleted()
            XCTAssertNil(buffer.error)
            var bytes = [UInt8](repeating:0,count:size*size*4)
            target.getBytes(&bytes,bytesPerRow:size*4,from:MTLRegionMake2D(0,0,size,size),mipmapLevel:0)
            return stride(from:1,to:bytes.count,by:4).map { Int(bytes[$0]) }
        }

        for (height,alpha,pixel): (Float,Float,Float) in [(0,1,0.65),(0,0,0.65),(0,0,1.4),(101,0,2.2)] {
            for pack in [RideTexture.original,.frost] {
                let a = try frame(height,alpha,pack,-0.25,pixel)
                let b = try frame(height,alpha,pack,0,pixel)
                let c = try frame(height,alpha,pack,0.25,pixel)
                var error = 0
                for i in b.indices { error += abs(2*b[i]-a[i]-c[i]) }
                let mean = Double(error)/Double(b.count*2)
                let label = "height \(height) alpha \(alpha) \(pack)"
                print("Snow interpolation error",label,mean)
                XCTAssertLessThan(mean,height > 0 ? 0.7 : 0.32,label)
                XCTAssertGreaterThan((b.max() ?? 0)-(b.min() ?? 0),12,label)
            }
        }
    }
}
