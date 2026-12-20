import MetalKit
import UIKit
import XCTest
@testable import KidsCountdown

final class FuseBurstSpriteTests: XCTestCase {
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
    func testSeasonalFinalesRenderTwoReleasesAndSettle() throws {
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
        for style in [FuseStyle.pumpkin, .candy, .christmasTree] {
            func frame(_ age: Double) throws -> [UInt8] {
                // Freeze the sampling clock, keeping the ordinary illustrated effects enabled.
                renderer.sample(FuseWorld(style: style, progress: 1, animate: false,
                                          completeAge: age, calm: false, span: 12))
                let command = try XCTUnwrap(renderer.frame(pass, size: size))
                command.commit()
                command.waitUntilCompleted()
                XCTAssertEqual(command.status, .completed)
                var bytes = [UInt8](repeating: 0, count: width * height * 4)
                texture.getBytes(&bytes, bytesPerRow: width * 4,
                                 from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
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

            let rest = try frame(7)
            // The asymptotic wake light can straddle an 8-bit rounding boundary.
            let settled = try frame(8)
            XCTAssertTrue(zip(rest, settled).allSatisfy { abs(Int($0) - Int($1)) <= 1 },
                          "Late burst in \(style)")
            for age in [0.26, 1.1, 2.55, 3.4, 5.4, 6.45] {
                let pixels = try frame(age)
                var center = 0, outside = 0
                for i in stride(from: 0, to: pixels.count, by: 4) {
                    guard abs(Int(pixels[i+1]) - Int(rest[i+1])) > 24 else { continue }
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
        }
    }
}
