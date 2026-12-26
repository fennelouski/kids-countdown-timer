import AVFoundation
import MetalKit
import UIKit
import XCTest
@testable import KidsCountdown

final class FuseBurstSpriteTests: XCTestCase {
    func testFuseAdvancesContinuouslyBetweenOneSecondSamples() {
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        let end = start.addingTimeInterval(30)
        var clock = FusePlaybackClock()
        clock.sync(deadline: end, wall: start, now: 0)
        for index in 0...960 {
            let t = Double(index) / 30
            if index.isMultiple(of: 30), index > 0, index != 900 {
                // A late readout update and no sample at zero.
                clock.sync(deadline: end, wall: start.addingTimeInterval(t - 0.05), now: t)
            }
            let frame = clock.frame(at: t, span: 30, progress: floor(t) / 30, completeAge: nil)
            XCTAssertEqual(frame.progress, min(1, t / 30), accuracy: 1e-8)
            XCTAssertEqual(frame.age, t < 30 ? -1 : t - 30, accuracy: 1e-8)
        }
        clock.sync(deadline: nil, wall: start, now: 33)
        XCTAssertEqual(clock.frame(at: 40, span: 30, progress: 0.5, completeAge: nil).progress, 0.5)
        clock.sync(deadline: end, wall: start.addingTimeInterval(15), now: 40)
        XCTAssertEqual(clock.frame(at: 43, span: 30, progress: 0.5, completeAge: nil).progress, 0.6, accuracy: 1e-8)
        clock.sync(deadline: end.addingTimeInterval(15), wall: start.addingTimeInterval(18), now: 43)
        XCTAssertEqual(clock.frame(at: 43, span: 30, progress: 0, completeAge: nil).progress, 0.1, accuracy: 1e-8)
    }

    func testAllBundledArtistCutoutsAndAtlasesAreTransparentAndAvailable() throws {
        let heroes = FuseStyle.allCases.map(\.artworkName)
        let atlases = (1...3).map { String(format: "fuse-burst-atlas-%02d", $0) }
        XCTAssertEqual(heroes.count, 32)
        XCTAssertEqual(Set(heroes).count, 32)
        for key in heroes + atlases {
            let image = try XCTUnwrap(UIImage(named: key)?.cgImage, key)
            XCTAssertGreaterThan(image.width, 720, key)
            XCTAssertGreaterThan(image.height, 720, key)
            XCTAssertTrue([.premultipliedFirst, .premultipliedLast, .first, .last].contains(image.alphaInfo), key)
        }
    }

    func testEveryStyleHasFourDistinctValidProps() {
        for id in 0..<32 {
            let props = FuseBurstPalette.props(styleID: id)
            XCTAssertEqual(Set(props).count, 4, "style \(id)")
            XCTAssertTrue(props.allSatisfy { (0...2).contains($0.atlas) && (0...15).contains($0.cell) })
        }
        XCTAssertTrue(FuseBurstPalette.props(styleID: 32).isEmpty)
        XCTAssertEqual(FuseBurstPalette.props(styleID: 28), [.paintedEgg, .chocolateBunny, .chick, .jellyBeans])
        XCTAssertEqual(FuseBurstPalette.props(styleID: 30), [.bell, .redPresent, .tealPresent, .tinsel])
        XCTAssertEqual(FuseBurstPalette.props(styleID: 31), [.ornament, .redBulb, .greenBulb, .tinsel])
        XCTAssertEqual(FuseBurstProp.paintedEgg.cell, 13)
        XCTAssertEqual(FuseBurstProp.coin.atlas, 2)
    }

    func testObjectPassUsesSameSevenSecondWindowAndHonorsReduceMotion() {
        XCTAssertFalse(FuseBurstSprites.shouldDraw(age: -0.01, calm: false))
        XCTAssertTrue(FuseBurstSprites.shouldDraw(age: 0, calm: false))
        XCTAssertTrue(FuseBurstSprites.shouldDraw(age: 6.999, calm: false))
        XCTAssertFalse(FuseBurstSprites.shouldDraw(age: 7, calm: false))
        XCTAssertFalse(FuseBurstSprites.shouldDraw(age: 2, calm: true))
    }

    func testMetalDrawsBothWavesWithPremultipliedAtlasTextures() throws {
        let gpu = try XCTUnwrap(MTLCreateSystemDefaultDevice())
        let library = try gpu.makeDefaultLibrary(bundle: .main)
        let commands = try XCTUnwrap(gpu.makeCommandQueue())
        let size = 128
        func colorTexture(_ pixel: [UInt8]) throws -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 8, height: 8, mipmapped: false)
            d.storageMode = .shared
            d.usage = .shaderRead
            let texture = try XCTUnwrap(gpu.makeTexture(descriptor: d))
            let rgba = (0..<64).flatMap { _ in pixel }
            rgba.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0,0,8,8), mipmapLevel: 0,
                                                  withBytes: $0.baseAddress!, bytesPerRow: 32) }
            return texture
        }
        let red = try colorTexture([64,0,0,128]), green = try colorTexture([0,64,0,128])
        let empty = try colorTexture([0,0,0,0])
        let pass = try XCTUnwrap(FuseBurstSprites(device: gpu, library: library) { name in
            if name.hasSuffix("01") { return red }
            if name.hasSuffix("03") { return green }
            return nil // Missing-atlas fallback is transparent.
        })

        func samples(age: Double) throws -> (red: Int, green: Int) {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: size, height: size, mipmapped: false)
            d.usage = .renderTarget
            d.storageMode = .shared
            let output = try XCTUnwrap(gpu.makeTexture(descriptor: d))
            let params = MTLRenderPassDescriptor()
            let color = params.colorAttachments[0]!
            color.texture = output
            color.loadAction = .clear
            color.storeAction = .store
            color.clearColor = .init(red: 0,green: 0,blue: 0.25,alpha: 1)
            let command = try XCTUnwrap(commands.makeCommandBuffer())
            let encoder = try XCTUnwrap(command.makeRenderCommandEncoder(descriptor: params))
            pass.encode(encoder, styleID: 0, aspect: 1, age: age, missing: empty)
            encoder.endEncoding()
            command.commit()
            command.waitUntilCompleted()
            XCTAssertNil(command.error)
            var bytes = [UInt8](repeating: 0, count: size*size*4)
            bytes.withUnsafeMutableBytes { output.getBytes($0.baseAddress!, bytesPerRow: size*4,
                                         from: MTLRegionMake2D(0,0,size,size), mipmapLevel: 0) }
            var reds = 0, greens = 0
            for i in stride(from: 0, to: bytes.count, by: 4) {
                let blue = bytes[i], green = bytes[i+1], red = bytes[i+2]
                // Full-strength premultiplied [64,0,0,128] over [0,0,64,255]
                // yields approximately [64,0,32,255], not [32,0,32,255].
                if (61...65).contains(red), green < 4, (30...33).contains(blue) { reds += 1 }
                if (61...65).contains(green), red < 4, (30...33).contains(blue) { greens += 1 }
            }
            return (reds, greens)
        }

        let primary = try samples(age: 1.12)
        let secondary = try samples(age: 3.28)
        XCTAssertGreaterThan(primary.red, 10)
        XCTAssertGreaterThan(primary.green, 10)
        XCTAssertGreaterThan(secondary.red, 10)
        XCTAssertGreaterThan(secondary.green, 10)
        let quiet = try samples(age: 7.01)
        XCTAssertEqual(quiet.red + quiet.green, 0)
    }
}

extension FuseBurstSpriteTests {
    func testSeasonalThemeArtworkAndProps() throws {
        let cases: [(Theme, String, [FuseBurstProp])] = [
            (.pumpkin, "hero-01", [.wrappedCandy, .jellyBeans, .miniCandyCane, .leaf]),
            (.candyCane, "hero-02", [.miniCandyCane, .peppermint, .snowflakeCookie, .snowflake]),
            (.fuseSantaSleigh, "hero-31", [.bell, .redPresent, .tealPresent, .tinsel]),
            (.fuseSpringEggs, "hero-29", [.paintedEgg, .chocolateBunny, .chick, .jellyBeans]),
            (.fuseChristmasTree, "hero-32", [.ornament, .redBulb, .greenBulb, .tinsel])
        ]
        XCTAssertEqual(FuseWorld.celebrationDuration, 7)
        let zero = Date(timeIntervalSinceReferenceDate: 800_000_000)
        for (theme, hero, props) in cases {
            let style = try XCTUnwrap(FuseStyle(theme: theme))
            XCTAssertEqual(style.artworkName, hero)
            XCTAssertEqual(FuseBurstPalette.props(styleID: style.rawValue), props)
            let timer = Countdown.duration(title: hero, minutes: 1, theme: theme, now: zero.addingTimeInterval(-60))
            XCTAssertFalse(timer.sample(at: zero.addingTimeInterval(-0.001)).done)
            XCTAssertTrue(timer.sample(at: zero).done)
            XCTAssertEqual(timer.readoutOpacity(at: zero.addingTimeInterval(-1)), 0.5)
            XCTAssertEqual(timer.readoutOpacity(at: zero), 0.5)
            XCTAssertEqual(timer.readoutOpacity(at: zero.addingTimeInterval(0.5)), 0.25)
            XCTAssertEqual(timer.readoutOpacity(at: zero.addingTimeInterval(1)), 0)
        }
    }

    func testSeasonalFinalesRenderTwoReleasesAndSettle() throws {
        try checkFinales([.pumpkin, .candy, .christmasTree])
    }

    func testSantaFinaleRendersTwoReleasesAndSettles() throws {
        try checkFinales([.santaSleigh])
    }

    func testEasterFinaleRendersTwoReleasesAndSettles() throws {
        try checkFinales([.springEggs])
    }

    func testRemainingCatalogFinalesAndRestart() throws {
        let seasonal: Set<FuseStyle> = [.pumpkin, .candy, .springEggs, .santaSleigh, .christmasTree]
        let remaining = FuseStyle.allCases.filter { !seasonal.contains($0) }
        XCTAssertEqual(remaining.count, 27)
        try checkFinales(remaining, seasonal: false)
    }

    func testUnburnedPileIsPresentBeforeTheEmberMoves() throws {
        let renderer = FuseRenderer()
        let device = try XCTUnwrap(renderer.device)
        let width = 640, height = 360
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
            width: width, height: height, mipmapped: false)
        desc.storageMode = .shared
        desc.usage = .renderTarget
        let target = try XCTUnwrap(device.makeTexture(descriptor: desc))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].storeAction = .store
        func coverage(_ span: Double, _ elapsed: Double) throws -> Int {
            renderer.sample(FuseWorld(style: .dragon, progress: elapsed / span, animate: false,
                                      completeAge: nil, calm: true, span: span, seed: 172))
            let command = try XCTUnwrap(renderer.frame(pass, size: CGSize(width: width, height: height)))
            command.commit()
            command.waitUntilCompleted()
            XCTAssertEqual(command.status, .completed)
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            target.getBytes(&pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
            // Count warm honey braid pixels outside the central artwork.
            return (0..<(width * height)).reduce(0) { total, i in
                let edge = abs(i % width - width/2) > 155 || abs(i / width - height/2) > 120
                return total + (edge && pixels[i*4+2] > 110 && pixels[i*4+2] > pixels[i*4] ? 1 : 0)
            }
        }
        let pair = try coverage(360, 0)
        let pile = try coverage(1800, 0)
        XCTAssertGreaterThan(pile, pair * 2)
        XCTAssertEqual(try coverage(1800, 0), pile)
        XCTAssertEqual(try coverage(1800, 1440), pair, accuracy: 100)
        XCTAssertGreaterThan(try coverage(86400, 0), pile)
    }

    private func checkFinales(_ styles: [FuseStyle], seasonal: Bool = true) throws {
        let renderer = FuseRenderer()
        let gpu = try XCTUnwrap(renderer.device)
        let width = 640, height = 360
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .renderTarget
        let texture = try XCTUnwrap(gpu.makeTexture(descriptor: descriptor))
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].storeAction = .store
        let size = CGSize(width: width, height: height)
        for style in styles {
            func frame(_ age: Double?, capture: Bool = true) throws -> [UInt8] {
                // Freeze the sampling clock, keeping the ordinary illustrated effects enabled.
                renderer.sample(FuseWorld(style: style, progress: age == nil ? 0 : 1, animate: false,
                                          completeAge: age, calm: false, span: 12))
                let command = try XCTUnwrap(renderer.frame(pass, size: size))
                command.commit()
                command.waitUntilCompleted()
                XCTAssertEqual(command.status, .completed)
                var bytes = [UInt8](repeating: 0, count: width * height * 4)
                texture.getBytes(&bytes, bytesPerRow: width * 4,
                                 from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
                guard capture, let age else { return bytes }
                let provider = try XCTUnwrap(CGDataProvider(data: Data(bytes) as CFData))
                let image = try XCTUnwrap(CGImage(width: width, height: height, bitsPerComponent: 8,
                    bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)],
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
                let attachment = XCTAttachment(image: UIImage(cgImage: image))
                attachment.name = "\(style)-\(Int((age * 1000).rounded()))ms"
                attachment.lifetime = .keepAlways
                add(attachment)
                return bytes
            }

            let start = seasonal ? [] : try frame(nil)
            let rest = try frame(7)
            // The asymptotic wake light can straddle an 8-bit rounding boundary.
            let settled = try frame(8)
            XCTAssertTrue(zip(rest, settled).allSatisfy { abs(Int($0) - Int($1)) <= 1 },
                          "Late burst in \(style)")
            for age in [0.26, 1.1, 2.55, 3.4, 5.4, 6.45] {
                let pixels = try frame(age)
                if !seasonal {
                    // Trails include vertical launches, narrow hearts and broad arcs.
                    // Compare RGB activity without imposing a horizontal flight path.
                    let active = stride(from: 0, to: pixels.count, by: 4).reduce(0) { count, i in
                        let delta = max(abs(Int(pixels[i]) - Int(rest[i])),
                                        abs(Int(pixels[i+1]) - Int(rest[i+1])),
                                        abs(Int(pixels[i+2]) - Int(rest[i+2])))
                        return count + (delta > 24 ? 1 : 0)
                    }
                    print("Fuse pixels \(style) \(age) \(active)")
                    XCTAssertGreaterThan(active, age < 4 ? 500 : 10, "\(style) at \(age)")
                    continue
                }
                // The TV illustration falls away before the rest frame. Compare
                // particles against the same pose, including the late drop.
                var baseline = rest
                #if DEBUG
                renderer.omitParticlesForComparison = true
                defer { renderer.omitParticlesForComparison = false }
                baseline = try frame(age, capture: false)
                #endif
                var center = 0, outside = 0
                for i in stride(from: 0, to: pixels.count, by: 4) {
                    guard abs(Int(pixels[i+1]) - Int(baseline[i+1])) > 24 else { continue }
                    let x = abs(i / 4 % width - width / 2)
                    let y = abs(i / 4 / width - height / 2)
                    if x < 55 && y < 55 { center += 1 }
                    if x > 109 { outside += 1 }
                }
                // Two launches at the hero, two outward flights, then a quieter echo.
                switch age {
                case 0.26, 2.55: XCTAssertGreaterThan(center, 500, "\(style) at \(age)")
                case 1.1, 3.4: XCTAssertGreaterThan(outside, 350, "\(style) at \(age)")
                default:
                    XCTAssertLessThan(center, 100, "\(style) at \(age)")
                    XCTAssertGreaterThan(outside, 15, "\(style) at \(age)")
                }
            }
            if !seasonal {
                let reset = try frame(nil)
                XCTAssertTrue(start == reset, "Residual effects on restart for \(style)")
                XCTAssertTrue(start != rest, "Missing initial trail for \(style)")
            }
        }
    }
}

extension FuseBurstSpriteTests {
    func testImpactOnlyArmsForActiveDurationFuses() throws {
        let now = Date.now
        var timer = Countdown.duration(title: "Party", minutes: 1, theme: .fusePinata, now: now)
        let initial = try XCTUnwrap(FuseImpact(timer, active: true))
        XCTAssertNil(FuseImpact(timer, active: false))
        XCTAssertNil(FuseImpact(timer.toggledPause(at: now), active: true))
        XCTAssertNotEqual(initial, FuseImpact(timer.adjustingRemaining(by: 60, at: now), active: true))
        XCTAssertNotEqual(initial, FuseImpact(timer.restarted(at: now + 10), active: true))
        timer.fuseSound = true
        XCTAssertEqual(initial, FuseImpact(timer, active: true))
        timer.kind = .date
        XCTAssertNil(FuseImpact(timer, active: true))
        timer.kind = .duration
        timer.theme = .coaster
        XCTAssertNil(FuseImpact(timer, active: true))
    }

    @MainActor
    func testImpactStartsAtDeadlineAndCancelsSilently() async throws {
        let data = try XCTUnwrap(NSDataAsset(name: "FuseBoom")?.data)
        let player = try AVAudioPlayer(data: data)
        player.volume = 0
        XCTAssertEqual(player.numberOfLoops, 0)
        XCTAssertEqual(player.duration, 1.45, accuracy: 0.01)
        var timer = Countdown.duration(title: "Party", minutes: 1, theme: .fusePinata, now: .now)
        timer.dueAt = .now + 0.6
        let impact = try XCTUnwrap(FuseImpact(timer, active: true))
        let task = Task { try await impact.schedule(player) }
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertEqual(player.currentTime, 0, accuracy: 0.02)
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertTrue(player.isPlaying)
        XCTAssertGreaterThan(player.currentTime, 0)
        task.cancel()
        _ = await task.result
        XCTAssertFalse(player.isPlaying)

        timer.dueAt = .now + 0.6
        let next = try XCTUnwrap(FuseImpact(timer, active: true))
        let pending = Task { try await next.schedule(player) }
        try await Task.sleep(for: .milliseconds(100))
        pending.cancel()
        _ = await pending.result
        try await Task.sleep(for: .milliseconds(650))
        XCTAssertFalse(player.isPlaying)
    }

    func testBundledFuseLoopsDecodeWithoutPlayback() throws {
        for name in ["FuseHiss", "FuseCrackle", "FuseFizz"] {
            let data = try XCTUnwrap(NSDataAsset(name: name)?.data)
            let player = try AVAudioPlayer(data: data)
            XCTAssertEqual(player.numberOfChannels, 1)
            XCTAssertGreaterThan(player.duration, 10)
            XCTAssertFalse(player.isPlaying)
        }
    }
}

extension FuseBurstSpriteTests {
    func testPropsLaunchFromRecoilPositionInBothWaves() {
        for style in FuseStyle.allCases {
            let launches = FuseBurstSprites.launches[style.rawValue]
            XCTAssertEqual(launches.count, 22)
            for launch in launches {
                let pose = FuseFinishPose.explosion(style: style, age: Double(launch.z), calm: false)
                XCTAssertEqual(launch.x, pose.offset.x, accuracy: 0.00001)
                XCTAssertEqual(launch.y, pose.offset.y, accuracy: 0.00001)
                XCTAssertEqual(launch.w, launch.z >= 1.85 ? 1 : 0)
            }
        }
    }
}
