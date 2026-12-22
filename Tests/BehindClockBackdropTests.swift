import SwiftUI
import XCTest
import MetalKit
import CryptoKit
@testable import KidsCountdown

final class BehindClockBackdropTests: XCTestCase {
    func testCastleResidentsEaseIntoDistinctSwingsOnTheSameRoute() {
        let firstStep = CastleWalk.contactTime(1,count:7,stairs:false,rhythm:0)/7
        var passages = Set<Int>()
        for role in CastleWalk.Resident.allCases {
            let timing = role.timing
            func shoeX(_ phase: Double) -> Double {
                let walk = CastleWalk(-13,28,firstStep*phase,resident:role)
                let shoe = walk.legs(scale:0.91,facing:1).swing
                return walk.hip.x + 0.91*(shoe.toe.x+shoe.heel.x)/2
            }
            let lift = timing.release
            let first = shoeX(lift+0.05)-shoeX(lift)
            let second = shoeX(lift+0.10)-shoeX(lift+0.05)
            XCTAssertGreaterThan(first,0)
            XCTAssertLessThan(first,0.05)
            XCTAssertGreaterThan(second,first*2)
            passages.insert(Int((shoeX(0.28)*1000).rounded()))
        }
        XCTAssertEqual(passages.count,CastleWalk.Resident.allCases.count)
    }

    func testCastleKneeRisesForwardAndShinHangsThroughThePass() {
        for (start,end,stairs,steps) in [(-31.5,38.5,true,10),(-13,28,false,7),(29,13,false,3)] {
            let direction = end > start ? 1.0 : -1.0
            let scale = 0.91
            for i in 0..<steps {
                func time(_ j: Int) -> Double {
                    CastleWalk.contactTime(j,count:steps,stairs:stairs,rhythm:1.2)
                }
                func sample(_ phase: Double) -> (knee: CGPoint, ankle: CGPoint, hip: CGPoint) {
                    let t = (time(i)+(time(i+1)-time(i))*phase)/Double(steps)
                    let pose = CastleWalk(start,end,t,stairs:stairs,rhythm:1.2)
                    let legs = pose.legs(scale:scale,facing:direction)
                    let ankle = legs.swing.ankle
                    let knee = legs.swingKnee
                    func world(_ point: CGPoint) -> CGPoint {
                        CGPoint(x:pose.hip.x+point.x*scale*direction,y:pose.hip.y+point.y*scale)
                    }
                    return (world(knee),world(ankle),pose.hip)
                }
                let startPose = sample(0), pass = sample(0.53), finish = sample(1)
                // By mid-swing the knee has already passed the torso,
                // with the sole still clear of its destination.
                XCTAssertGreaterThan((pass.knee.x-pass.hip.x)*direction,0.45)
                XCTAssertGreaterThan(startPose.knee.y-pass.knee.y,stairs ? 2.6 : 1.9)
                XCTAssertGreaterThan((pass.knee.x-startPose.knee.x)*direction,0)
                XCTAssertLessThan(pass.knee.y,startPose.knee.y)
                XCTAssertGreaterThan(finish.ankle.y,pass.ankle.y)
                XCTAssertGreaterThan((finish.hip.x-pass.hip.x)*direction,0)
                for frame in 47...62 {
                    let pose = sample(Double(frame)/100)
                    XCTAssertLessThan(abs(pose.knee.x-pose.ankle.x),0.85)
                    XCTAssertGreaterThan(pose.ankle.y-pose.knee.y,3.8)
                }
            }
        }
    }

    func testCastleLegsAndShoesKeepTheirLengthsThroughoutTheStride() {
        for (start,end,stairs,rhythm) in [(-31.5,38.5,true,1.2),(-45.5,24.5,true,3.8),
                                          (-13,28,false,1.2),(29,13,false,0.8),(13,8,false,0.0)] {
            for frame in 0...1000 {
                let walk = CastleWalk(start,end,Double(frame)/1000,stairs:stairs,rhythm:rhythm)
                for scale in [0.91,1.12] {
                    let legs = walk.legs(scale:scale,facing:end > start ? 1 : -1)
                    for (knee,shoe) in [(legs.supportKnee,legs.support),(legs.swingKnee,legs.swing)] {
                        XCTAssertEqual(hypot(knee.x,knee.y-legs.pelvis),CastleWalk.Legs.length,accuracy:1e-8)
                        XCTAssertEqual(hypot(knee.x-shoe.ankle.x,knee.y-shoe.ankle.y),CastleWalk.Legs.length,accuracy:1e-8)
                        XCTAssertGreaterThan(shoe.ankle.y-legs.pelvis,6.5)
                        XCTAssertEqual(hypot(shoe.toe.x-shoe.heel.x,shoe.toe.y-shoe.heel.y)
                                       + 2*CastleShoe.radius,4.01,accuracy:1e-8)
                    }
                }
            }
        }
    }

    func testCastleShoesStayRigidAndClearEachRiser() {
        let scale = 0.91
        let radius = scale * CastleShoe.radius
        for (start,rhythm) in [(-31.5,1.2),(-45.5,3.8)] {
            for frame in 0...3000 {
                let walk = CastleWalk(start,start+70,Double(frame)/3000,stairs:true,rhythm:rhythm,
                                      resident:start == -45.5 ? .scout : .apprentice)
                let legs = walk.legs(scale:scale,facing:1)
                for shoe in [legs.support,legs.swing] {
                    XCTAssertEqual(hypot(shoe.toe.x-shoe.heel.x,shoe.toe.y-shoe.heel.y),2.16,accuracy:1e-9)
                    let bottom = walk.hip.y + scale*max(shoe.heel.y,shoe.toe.y) + radius
                    if shoe.ankle == legs.support.ankle { XCTAssertEqual(bottom,walk.planted.y,accuracy:1e-9) }
                    // Test the full bounding box, including the rounded toe.
                    let front = walk.hip.x + scale*shoe.toe.x + radius
                    XCTAssertLessThanOrEqual(bottom,-CastleWalk.stairHeight(front)+1e-9)
                }
            }
        }
    }

    func testCastleClimbersVaryTheirFootfallsAndRestOnTheLanding() {
        let times = [1.2,3.8].map { rhythm in
            (0...10).map { CastleWalk.contactTime($0,count:10,stairs:true,rhythm:rhythm) }
        }
        for sequence in times {
            let periods = zip(sequence.dropFirst(),sequence).map { $0 - $1 }
            XCTAssertTrue(periods.allSatisfy { (0.75...1.25).contains($0) })
            XCTAssertGreaterThan(periods.max()! - periods.min()!,0.1)
            XCTAssertEqual(sequence[5],5)
        }
        XCTAssertGreaterThan(zip(times[0],times[1]).filter { abs($0-$1) > 0.05 }.count,4)
    }

    func testCastleWalkStraightensAtContactAndCarriesMomentum() {
        for stairs in [false,true] {
            let start = stairs ? -31.5 : -13.0
            let end = stairs ? 38.5 : 28.0
            let steps = stairs ? 10 : 7
            func pose(_ step: Double) -> CastleWalk {
                CastleWalk(start,end,step/Double(steps),stairs:stairs)
            }
            for step in 0...steps {
                let t = CastleWalk.contactTime(step,count:steps,stairs:stairs,rhythm:0)
                XCTAssertEqual(pose(t).kneeLift,0,accuracy:0.0001)
                if step < steps {
                    let next = CastleWalk.contactTime(step+1,count:steps,stairs:stairs,rhythm:0)
                    let interval = next-t
                    XCTAssertGreaterThan(pose(t+0.36*interval).kneeLift,0.5)
                    XCTAssertGreaterThan(pose(t+0.3*interval).toePitch,0)
                    XCTAssertLessThan(pose(t+0.79*interval).toePitch,0)
                }
                let before = pose(t-0.0001).hip
                let at = pose(t).hip
                let after = pose(t+0.0001).hip
                XCTAssertEqual((at.x-before.x)*10000,(after.x-at.x)*10000,accuracy:0.01)
                XCTAssertEqual((at.y-before.y)*10000,(after.y-at.y)*10000,accuracy:0.01)
            }
        }
    }

    func testCastleWalkKeepsOneFootPlantedThroughEveryTransfer() {
        for (start,end,stairs) in [(-29.0,-13.0,false),(29,13,false),(-13,28,false),
                                   (13,8,false),(-31.5,38.5,true),(-45.5,24.5,true)] {
            var previous = CastleWalk(start,end,0,stairs:stairs)
            XCTAssertEqual(previous.hip.x,start)
            for frame in 1...600 {
                let pose = CastleWalk(start,end,Double(frame)/600,stairs:stairs)
                XCTAssertTrue(pose.planted == previous.planted || pose.planted == previous.moving)
                XCTAssertEqual(pose.planted.y,stairs ? -CastleWalk.stairHeight(pose.planted.x) : 0)
                XCTAssertLessThanOrEqual(pose.moving.y,stairs ? -CastleWalk.stairHeight(pose.moving.x) : 0)
                XCTAssertLessThan(abs(pose.hip.y-previous.hip.y),0.1)
                previous = pose
            }
            XCTAssertEqual(previous.hip.x,end)
            XCTAssertEqual(previous.moving.y,previous.planted.y,accuracy:0.001)
        }
    }

    func testCastleStageHasSolidFootingAcrossEveryOpening() {
        for room in CastleRoom.layout {
            let y = room.rect.maxY - room.floorDepth
            for x in [-22.9, 0, 22.9] {
                let foot = CGPoint(x: room.rect.midX + x * room.stageScale, y: y)
                XCTAssertTrue(room.outline.contains(foot))
            }
            XCTAssertGreaterThanOrEqual(y - room.rect.minY + 0.001, 51 * room.stageScale)
        }
    }

    func testCastleStarSettlesAtTheZeroAfterItFades() {
        for size in [CGSize(width:1920,height:1080),CGSize(width:3840,height:2160),
                     CGSize(width:1000,height:675)] {
            let scale = max(size.width/1200,size.height/675)
            let start = BedtimeScene.finalStar(in:size,age:0)
            XCTAssertEqual(start.center,CGPoint(x:743,y:81))
            XCTAssertLessThan(BedtimeScene.finalStar(in:size,age:1).arrival,0.5)
            let end = BedtimeScene.finalStar(in:size,age:2)
            XCTAssertEqual(end.center,BedtimeScene.finalStar(in:size,age:60).center)
            XCTAssertEqual((end.center.x-600)*scale+size.width/2,
                           CastleReadoutFrame.skyWidth(in:size)/2,accuracy:0.001)
            XCTAssertEqual(end.center.y,337.5,accuracy:0.001)
        }
    }

    func testCastleClockCentersBetweenScreenAndFoundation() {
        for scale: CGFloat in [0.25, 1, 2] {
            let size = CGSize(width: 1920 * scale, height: 1080 * scale)
            let center = CastleReadoutFrame.skyWidth(in: size) / 2
            XCTAssertEqual(center, 590.4 * scale, accuracy: 0.001)
        }
        // A narrower surface crops 100 points off each side of the stage.
        XCTAssertEqual(CastleReadoutFrame.skyWidth(in: CGSize(width: 1000, height: 675)), 638)
    }

    func testCastleFlagsTravelAndChangeOnlyAtTheRoof() {
        let towers = [783.0,857,957,1057,1133]
        func flag(_ i: Int, _ time: Double, still: Bool = false) -> CastleFlag {
            CastleFlag(tower:i,x:towers[i],seconds:time,progress:time/1200,still:still)
        }
        for i in towers.indices {
            XCTAssertEqual(flag(i,4,still:true),flag(i,12,still:true))
            XCTAssertNotEqual(flag(i,17).point(1,edge:0),flag(i,17.5).point(1,edge:0))
            XCTAssertGreaterThan(flag(i,0).wind,0.5)
            XCTAssertTrue((1...20).contains { flag(i,Double($0)).wind < -0.5 })
            XCTAssertEqual(flag(i,1200).raised,1)
            for act in 1...3 {
                let swap = 300*Double(act)+(Double(i)-2)*0.48
                XCTAssertEqual(flag(i,swap).raised,0,accuracy:1e-9)
                XCTAssertEqual(flag(i,swap-3.1).banner.rawValue,act-1)
                XCTAssertEqual(flag(i,swap+3.1).banner.rawValue,act)
            }
        }
        XCTAssertEqual(Set(towers.indices.map { flag($0,3).flutter }).count,5)
        XCTAssertTrue((0...200).contains { step in
            let t = Double(step)/10
            return flag(0,t).wind * flag(4,t).wind < 0
        })
    }

    func testCastleRoomsHaveDistinctOpeningsAndClearTheGate() {
        let rooms = CastleRoom.layout
        XCTAssertEqual(rooms.count, BedtimeLights.count)
        XCTAssertGreaterThan(Set(rooms.map { Int($0.rect.width) }).count, 5)
        let gate = CGRect(x:922,y:424,width:70,height:87)
        for (index,room) in rooms.enumerated() {
            let frame = room.rect.insetBy(dx:-4,dy:-4)
            XCTAssertTrue(CGRect(x:748,y:133,width:422,height:365).contains(frame))
            XCTAssertFalse(frame.intersects(gate))
            for other in rooms.dropFirst(index+1) {
                XCTAssertFalse(frame.intersects(other.rect.insetBy(dx:-4,dy:-4)))
            }
        }
    }

    func testImportedPaintingsAndShaderMatchOriginalIntegration() throws {
        // Bundled fingerprints, including the local Atolls sky revision documented in Behind-Clock-Provenance.md.
        let assets = [
            "StandbyGlacier": "c6e56b1fb50869bfcfd0fe16f8acce426c70f42b87f942c40ba4ebfaf51d94f2",
            "AtollSky": "97ca6b30f062e0c1c278b1f5c1156069581f454d7ace40d0f4dbecb881c003ad",
            "StandbyAtolls": "b8a4c69b30d914bca2a6456663ee76fbf8f2f7a911f03479722ea845840a2198",
            "StandbyValley": "20d33a433febbd3ba4669b3a9979553fab913d25890f5ba015f706f3497b630b",
            "ClockMotionSource": "22b92d8a443c0cf4b657a4dd54a6677db0304133557f28ce8e4b2f808439e323",
            "StandbyNebula": "9215b2fffa24d860cec78db03cc3939ebeade1c4f5b2f106f2c21015ca75129b",
            "StandbyRedwoods": "32ba947eae4bd66eb8bee57b3c47c4f8e6bb1d45a73efd5b50d1f41bfd5daa31",
            "StandbySolstice": "88f045fb3ad9b3ea6b0682dc01cf5c86581481905c9ab3cef60efdb9ac46098f",
            "StandbyTide": "fb9fd7e33c42dab0bdd67588efa5fe185b2718d699b2c4039439c860f2741d70"
        ]
        for (name, expected) in assets {
            let data = try XCTUnwrap(NSDataAsset(name: name)?.data)
            let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            XCTAssertEqual(actual, expected, name)
        }
    }

    func testStillChoiceSurvivesReopenAndRestartWithoutChangingClock() throws {
        let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
        for kind in Kind.allCases {
            for theme in Theme.allCases where theme.behindClockPlate != nil {
                var timer = Countdown(title: theme.title, theme: theme, kind: kind, minutes: 1,
                                      beganAt: now, dueAt: now.addingTimeInterval(60))
                let legacy = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
                XCTAssertTrue(legacy.animatesLandscape)
                timer.landscapeMotionOverride = false
                let saved = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
                XCTAssertFalse(saved.animatesLandscape)
                XCTAssertFalse(saved.restarted(at: now.addingTimeInterval(65)).animatesLandscape)
                XCTAssertFalse(saved.toggledPause(at: now.addingTimeInterval(5)).animatesLandscape)
                XCTAssertEqual(saved.dueAt, legacy.dueAt)
                XCTAssertEqual(saved.sample(at: now.addingTimeInterval(30)).elapsed, 0.5, accuracy: 1e-8)
                XCTAssertTrue(saved.sample(at: saved.dueAt).done)
            }
        }
    }

    func testExactBundledPlatesRenderRealMotion() throws {
        // Read back offscreen GPU output. No countdown text or view transition can
        // masquerade as movement inside the authored painting.
        let program = try LandscapeProgram()
        let width = 320, height = 180
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false
        )
        descriptor.storageMode = .shared
        descriptor.usage = .renderTarget
        let output = try XCTUnwrap(program.device.makeTexture(descriptor: descriptor))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = output
        pass.colorAttachments[0].storeAction = .store

        let clouds = try XCTUnwrap(program.cloudTexture(for: .atolls))
        func render(_ plate: BehindClockPlate, texture: MTLTexture, seconds: Float) throws -> [UInt8] {
            let command = try XCTUnwrap(program.frame(pass, source: texture, plate: plate, seconds: seconds, clouds: plate == .atolls ? clouds : nil))
            command.commit()
            command.waitUntilCompleted()
            XCTAssertEqual(command.status, .completed)
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            output.getBytes(&bytes, bytesPerRow: width * 4,
                            from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            return bytes
        }

        for plate in BehindClockPlate.allCases where plate.supportsMotion {
            let painting = try XCTUnwrap(plate.load()?.cgImage)
            let texture = try program.upload(painting)
            let first = try render(plate, texture: texture, seconds: 0.22)
            let same = try render(plate, texture: texture, seconds: 0.22)
            let later = try render(plate, texture: texture, seconds: 3.48)
            XCTAssertEqual(first, same, "An identical sample must not shift on its own")
            func changedPixels(x: Range<Int>, y: Range<Int>, against sample: [UInt8]? = nil, threshold: Int = 3) -> Int {
                let comparison = sample ?? later
                var count = 0
                for row in y {
                    for column in x {
                        let index = (row * width + column) * 4
                        if (0..<3).contains(where: { abs(Int(first[index + $0]) - Int(comparison[index + $0])) > threshold }) {
                            count += 1
                        }
                    }
                }
                return count
            }
            let changed = changedPixels(x: 0..<width, y: 0..<height)
            XCTAssertGreaterThan(changed, width * height / 500, "No actual background motion for \(plate)")
            // Test the authored regions independently of the clock and editor.
            if plate == .valley {
                XCTAssertEqual(changedPixels(x: 0..<320, y: 0..<94), 0, "The horizon and villa should be fixed")
                XCTAssertEqual(changedPixels(x: 0..<70, y: 94..<144), 0, "The road should stay fixed")
                XCTAssertGreaterThan(changedPixels(x: 210..<310, y: 104..<122), 5, "Missing distant blades")
                XCTAssertGreaterThan(changedPixels(x: 160..<320, y: 155..<180), 100, "Missing wind in grass")
                // Only the middle slope or the valley mist can change above the
                // independently animated grass. Both return to the untouched plate.
                let hill = try render(plate, texture: texture, seconds: 9.5)
                let fog = try render(plate, texture: texture, seconds: 81)
                XCTAssertGreaterThan(changedPixels(x: 118..<199, y: 74..<98, against: hill), 50)
                XCTAssertEqual(changedPixels(x: 0..<320, y: 0..<58, against: hill, threshold: 0), 0)
                XCTAssertEqual(changedPixels(x: 0..<65, y: 55..<100, against: hill, threshold: 0), 0)
                XCTAssertGreaterThan(changedPixels(x: 100..<206, y: 40..<50, against: fog, threshold: 1), 20)
                XCTAssertEqual(changedPixels(x: 0..<320, y: 0..<39, against: fog, threshold: 0), 0)
                XCTAssertEqual(changedPixels(x: 0..<320, y: 50..<100, against: fog, threshold: 0), 0)
                for t: Float in [15, 59, 90, 120] {
                    let still = try render(plate, texture: texture, seconds: t)
                    XCTAssertEqual(changedPixels(x: 0..<320, y: 0..<100, against: still, threshold: 0), 0)
                }
                var petalsMoved = 0
                for row in 150..<178 {
                    for column in 190..<318 {
                        let k = (row * width + column) * 4
                        func redPetal(_ bytes: [UInt8]) -> Bool {
                            Int(bytes[k+2]) > Int(bytes[k+1]) + 78 && bytes[k+1] < 90
                        }
                        if redPetal(first) != redPetal(later) { petalsMoved += 1 }
                    }
                }
                XCTAssertGreaterThan(petalsMoved, 8, "Poppy silhouettes should move relative to the hillside")
            } else if plate == .atolls {
                let minute = try render(plate, texture: texture, seconds: 60)
                let sky = changedPixels(x: 0..<320, y: 0..<26, against: minute)
                XCTAssertGreaterThan(sky, 1000, "Clouds should drift across the sky")
                XCTAssertLessThan(changedPixels(x: 0..<320, y: 0..<26), sky)
                XCTAssertEqual(changedPixels(x: 186..<192, y: 31..<48, against: minute, threshold: 0), 0,
                               "The central peak must stay fixed")
                XCTAssertGreaterThan(changedPixels(x: 30..<240, y: 95..<160), 100, "Missing lagoon ripples")
            } else if plate == .glacier {
                XCTAssertGreaterThan(changedPixels(x: 60..<280, y: 111..<170), 100, "Missing polar reflections")
            }
            if plate == .solstice {
                // At 320 × 180, the warm window is on the left and moonlight
                // falls across the lower right. Snow alone must not pass both checks.
                XCTAssertGreaterThan(changedPixels(x: 25..<66, y: 85..<111), 100, "Missing window light")
                XCTAssertGreaterThan(changedPixels(x: 140..<261, y: 123..<155), 400, "Missing lake reflections")
                XCTAssertGreaterThan(changedPixels(x: 0..<width, y: 0..<72), 5, "Missing snowfall")
            }
            print("Authored Metal \(plate): \(changed) / \(width * height) pixels changed")
        }
    }

    func testSharedSceneryStills() throws {
        XCTAssertEqual(LookCategory.landscapes.rawValue, "Scenery")
        let stills = BehindClockPlate.allCases.filter { !$0.supportsMotion }
        XCTAssertEqual(stills.count, 12)
        XCTAssertEqual(Set(stills.map(\.imageName)).count, 12)
        for plate in stills {
            let image = try XCTUnwrap(plate.load()?.cgImage)
            XCTAssertEqual(image.width, 2560)
            XCTAssertEqual(image.height, 1440)
            let theme = try XCTUnwrap(Theme.allCases.first { $0.behindClockPlate == plate })
            XCTAssertTrue(LookCategory.category(for: theme) == .landscapes)
            XCTAssertNil(FuseStyle(theme: theme))
        }
    }

    func testNewThemesRoundTripForMinutesAndDates() throws {
        XCTAssertEqual(Theme.clockRedwoods.behindClockPlate, .redwoods)
        XCTAssertEqual(Theme.clockNebula.behindClockPlate, .nebula)
        XCTAssertEqual(Theme.clockTide.behindClockPlate, .tide)
        XCTAssertEqual(Theme.clockSolstice.behindClockPlate, .solstice)
        XCTAssertEqual(BehindClockPlate.solstice.rawValue, 8)
        XCTAssertEqual(BehindClockPlate.solstice.imageName, "StandbySolstice")
        XCTAssertNil(FuseStyle(theme: .clockSolstice))
        XCTAssertEqual(Theme.clockGlacier.behindClockPlate?.rawValue, 11)
        XCTAssertEqual(Theme.clockGlacier.behindClockPlate?.imageName, "StandbyGlacier")
        XCTAssertEqual(Theme.clockAtolls.behindClockPlate?.rawValue, 4)
        XCTAssertEqual(Theme.clockAtolls.behindClockPlate?.imageName, "StandbyAtolls")
        XCTAssertEqual(Theme.clockValley.behindClockPlate?.rawValue, 2)
        XCTAssertEqual(Theme.clockValley.behindClockPlate?.imageName, "StandbyValley")
        XCTAssertEqual(Set(Theme.allCases.compactMap(\.behindClockPlate)), Set(BehindClockPlate.allCases))
        let now = Date()
        for theme in Theme.allCases where theme.behindClockPlate != nil {
            for kind in Kind.allCases {
                let timer = Countdown(title: "Test", theme: theme, kind: kind, minutes: 5,
                                      beganAt: now, dueAt: now.addingTimeInterval(300))
                let restored = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
                XCTAssertEqual(timer, restored)
            }
        }
    }
}

extension BehindClockBackdropTests {
    func testFlocksFollowSceneTimeAndLeaveBetweenPasses() {
        for (period,height) in [(49.0,169.0),(83,112),(83,249),(131,139)] {
            func flock(_ time: Double) -> [BirdFlight.Pass] {
                BirdFlight.flock(time, period: period, height: height)
            }
            for cycle in 0..<6 {
                let start = period * Double(cycle)
                let sample = flock(start+9)
                XCTAssertEqual(sample.count, 1+cycle%3)
                XCTAssertEqual(sample, flock(start+9))
                XCTAssertTrue(flock(start).isEmpty)
                XCTAssertTrue(flock(start+23.99).isEmpty)
                XCTAssertTrue(flock(start+period-0.01).isEmpty)
                let direction: Double = cycle.isMultiple(of: 2) ? 1 : -1
                var gliding = false, beating = false
                for frame in 0..<180 {
                    let t = start + 4 + Double(frame)/15
                    let birds = flock(t)
                    XCTAssertEqual(birds.count, sample.count)
                    for (a,b) in zip(birds,flock(t+1.0/15)) {
                        XCTAssertTrue((3...6).contains((b.x-a.x)*direction))
                        XCTAssertLessThan(abs(a.y-height),49)
                        XCTAssertLessThan(abs(a.y-b.y),2)
                        if a.arm == 0.16 && a.tip == -0.12 { gliding = true }
                        if abs(a.arm-a.tip) > 0.5 { beating = true }
                    }
                }
                XCTAssertTrue(gliding && beating)
            }
        }
    }
}

extension BehindClockBackdropTests {
    @MainActor func testEveryIllustrationMovesAndFreezesOnTimerTime() throws {
        for plate in BehindClockPlate.allCases where !plate.supportsMotion {
            @MainActor func frame(_ seconds: Double) throws -> Data {
                let content = ZStack {
                    if plate == .moonCastle {
                        BedtimeScene(progress:seconds/1200,seconds:seconds,seed:7)
                    } else {
                        SceneryVignette(plate:plate,seconds:seconds)
                    }
                }.frame(width:384,height:216)
                let renderer = ImageRenderer(content:content)
                renderer.scale = 1
                let image = try XCTUnwrap(renderer.uiImage)
                return try XCTUnwrap(image.pngData())
            }
            let a = try frame(2)
            let b = try frame(5.75)
            XCTAssertTrue(a != b, "No motion in \(plate)")
            XCTAssertTrue(try frame(2) == a, "Same timer time rendered differently in \(plate)")
        }
    }
}
