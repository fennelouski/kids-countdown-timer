import XCTest
import MetalKit
import CryptoKit
@testable import KidsCountdown

final class BehindClockBackdropTests: XCTestCase {
    func testImportedPaintingsAndShaderMatchOriginalIntegration() throws {
        // Fingerprints of the assets introduced by 30fcb9c, before asset compilation.
        let assets = [
            "ClockMotionSource": "66408b4c45cbf8d0fb7eb7635b4d2091cbce004bdd8994fdbabdfb2bbdd478f9",
            "StandbyNebula": "9215b2fffa24d860cec78db03cc3939ebeade1c4f5b2f106f2c21015ca75129b",
            "StandbyRedwoods": "32ba947eae4bd66eb8bee57b3c47c4f8e6bb1d45a73efd5b50d1f41bfd5daa31",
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
                var timer = Countdown(title: "Tide", theme: theme, kind: kind, minutes: 1,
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

        func render(_ plate: BehindClockPlate, texture: MTLTexture, seconds: Float) throws -> [UInt8] {
            let command = try XCTUnwrap(program.frame(pass, source: texture, plate: plate, seconds: seconds))
            command.commit()
            command.waitUntilCompleted()
            XCTAssertEqual(command.status, .completed)
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            output.getBytes(&bytes, bytesPerRow: width * 4,
                            from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            return bytes
        }

        for plate in BehindClockPlate.allCases {
            let painting = try XCTUnwrap(plate.load()?.cgImage)
            let texture = try program.upload(painting)
            let first = try render(plate, texture: texture, seconds: 0.22)
            let same = try render(plate, texture: texture, seconds: 0.22)
            let later = try render(plate, texture: texture, seconds: 3.48)
            XCTAssertEqual(first, same, "An identical sample must not shift on its own")
            let changed = stride(from: 0, to: first.count, by: 4).reduce(0) { count, index in
                let moves = (0..<3).contains { abs(Int(first[index + $0]) - Int(later[index + $0])) > 3 }
                return count + (moves ? 1 : 0)
            }
            XCTAssertGreaterThan(changed, width * height / 500, "No actual background motion for \(plate)")
            print("Authored Metal \(plate): \(changed) / \(width * height) pixels changed")
        }
    }

    func testNewThemesRoundTripForMinutesAndDates() throws {
        XCTAssertEqual(Theme.clockRedwoods.behindClockPlate, .redwoods)
        XCTAssertEqual(Theme.clockNebula.behindClockPlate, .nebula)
        XCTAssertEqual(Theme.clockTide.behindClockPlate, .tide)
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
