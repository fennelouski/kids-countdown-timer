import MetalKit

/// 4x4 row-major cells on three transparent, already-padded render atlases.
enum FuseBurstProp: UInt32 {
    case wrappedCandy, peppermint, snowflakeCookie, bell, redPresent, tealPresent, ornament, tinsel
    case redBulb, greenBulb, jellyBeans, chick, chocolateBunny, paintedEgg, miniCandyCane, gingerbreadStar
    case pinball, silkStreamer, confetti, toyPlanet, carnivalTicket, discoTile, moonflowerPetal, firefly
    case marshmallow, dandelionSeed, star, paperSail, popcorn, bubble, butter, gear
    case feather, sock, domino, marble, brick, jigsaw, paintDrip, snowflake
    case coin, jewel, leaf, honeyJar, gingerbreadCookie, spark, acorn, snowball

    var atlas: Int { Int(rawValue) / 16 }
    var cell: Int { Int(rawValue) % 16 }
}

enum FuseBurstPalette {
    /// Four independently recognizable hero props per style. Saved style IDs
    /// are append-only; states 30 and 31 map the two Christmas scenes.
    static func props(styleID: Int) -> [FuseBurstProp] {
        switch styleID {
        case 0: [.wrappedCandy, .jellyBeans, .miniCandyCane, .leaf]
        case 1: [.miniCandyCane, .peppermint, .snowflakeCookie, .snowflake]
        case 2: [.bell, .leaf, .spark, .tinsel]
        case 3: [.pinball, .discoTile, .confetti, .star]
        case 4: [.silkStreamer, .confetti, .spark, .bell]
        case 5: [.wrappedCandy, .jellyBeans, .confetti, .star]
        case 6: [.toyPlanet, .star, .spark, .discoTile]
        case 7: [.carnivalTicket, .silkStreamer, .confetti, .star]
        case 8: [.discoTile, .star, .confetti, .tinsel]
        case 9: [.moonflowerPetal, .dandelionSeed, .firefly, .star]
        case 10: [.firefly, .moonflowerPetal, .spark, .dandelionSeed]
        case 11: [.marshmallow, .spark, .acorn, .leaf]
        case 12: [.dandelionSeed, .leaf, .acorn, .moonflowerPetal]
        case 13: [.star, .snowflake, .spark, .toyPlanet]
        case 14: [.paperSail, .bubble, .confetti, .leaf]
        case 15: [.popcorn, .carnivalTicket, .butter, .confetti]
        case 16: [.bubble, .star, .snowball, .confetti]
        case 17: [.butter, .honeyJar, .marshmallow, .star]
        case 18: [.gear, .discoTile, .redBulb, .greenBulb]
        case 19: [.feather, .leaf, .bubble, .paperSail]
        case 20: [.sock, .confetti, .star, .domino]
        case 21: [.domino, .confetti, .marble, .star]
        case 22: [.marble, .pinball, .jewel, .confetti]
        case 23: [.brick, .jigsaw, .confetti, .gear]
        case 24: [.jigsaw, .confetti, .paintDrip, .star]
        case 25: [.paintDrip, .confetti, .jigsaw, .discoTile]
        case 26: [.snowflake, .snowball, .ornament, .snowflakeCookie]
        case 27: [.gingerbreadCookie, .gingerbreadStar, .peppermint, .miniCandyCane]
        case 28: [.paintedEgg, .chocolateBunny, .chick, .jellyBeans]
        case 29: [.coin, .jewel, .star, .spark]
        case 30: [.bell, .redPresent, .tealPresent, .tinsel]
        case 31: [.ornament, .redBulb, .greenBulb, .tinsel]
        default: []
        }
    }
}

struct FuseBurstSprites {
    // Freeze each launch point in world space at birth. Even a skipped frame
    // or a resumed timer gets the same flight, independent of later recoil.
    static let launches: [[SIMD4<Float>]] = FuseStyle.allCases.map { style in
        (0..<22).map { index in
            let echo = index >= 12
            let lane = echo ? index - 12 : index
            let age = (echo ? 1.85 : 0) + 0.09 + Double((lane * 7) % (echo ? 10 : 12)) * 0.026
            let pose = FuseFinishPose.explosion(style: style, age: age, calm: false)
            return SIMD4<Float>(pose.offset.x, pose.offset.y, Float(age), echo ? 1 : 0)
        }
    }

    private let state: MTLRenderPipelineState
    private let atlases: [MTLTexture?]

    static func shouldDraw(age: Double, calm: Bool) -> Bool {
        !calm && age >= 0 && age < FuseWorld.celebrationDuration
    }

    init?(device: MTLDevice, library: MTLLibrary, loadAtlas: (String) -> MTLTexture?) {
        guard let vertex = library.makeFunction(name: "fuse_sprite_vertex"),
              let fragment = library.makeFunction(name: "fuse_sprite_fragment") else { return nil }
        let images = (1...3).map { loadAtlas(String(format: "fuse-burst-atlas-%02d", $0)) }
        guard images.contains(where: { $0 != nil }) else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.label = "Premultiplied illustrated fuse props"
        d.vertexFunction = vertex
        d.fragmentFunction = fragment
        let color = d.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.sourceAlphaBlendFactor = .one
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        do { state = try device.makeRenderPipelineState(descriptor: d) }
        catch { NSLog("Countdown fuse prop shaders: %@", error.localizedDescription); return nil }
        atlases = images
    }

    func encode(_ encoder: MTLRenderCommandEncoder, styleID: Int, aspect: Float, age: Double,
                missing: MTLTexture) {
        let props = FuseBurstPalette.props(styleID: styleID)
        guard props.count == 4 else { return }
        var timing = SIMD4<Float>(max(1,aspect), Float(age), Float(styleID), 0)
        var cells = SIMD4<UInt32>(props[0].rawValue, props[1].rawValue, props[2].rawValue, props[3].rawValue)
        encoder.setRenderPipelineState(state)
        encoder.setVertexBytes(&timing, length: MemoryLayout.size(ofValue: timing), index: 0)
        encoder.setVertexBytes(&cells, length: MemoryLayout.size(ofValue: cells), index: 1)
        for (i, texture) in atlases.enumerated() { encoder.setFragmentTexture(texture ?? missing, index: i) }
        let launches = Self.launches[styleID]
        launches.withUnsafeBytes { bytes in
            encoder.setVertexBytes(bytes.baseAddress!, length: bytes.count, index: 2)
        }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: launches.count)
    }
}
