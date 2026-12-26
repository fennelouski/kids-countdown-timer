import SwiftUI
import MetalKit
import QuartzCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import AVFoundation

// Tie the one-shot to the live player, outside the animation timelines.
// Pausing, adjusting, restarting or leaving cancels the previous deadline.
struct FuseImpact: Equatable {
    let id: UUID
    let deadline: Date

    init?(_ timer: Countdown, active: Bool) {
        guard active, !timer.isPaused, timer.burningFuse != nil else { return nil }
        id = timer.id
        deadline = timer.dueAt
    }

    @MainActor
    func play() async {
        guard deadline > .now else { return } // Never replay an expired timer.
        do {
            while deadline.timeIntervalSinceNow > 1 {
                let delay = min(86400, max(0, deadline.timeIntervalSinceNow - 1))
                try await Task.sleep(for: .seconds(delay))
            }
            try Task.checkCancellation()
            guard let data = NSDataAsset(name: "FuseBoom")?.data else { return }
            #if !os(macOS)
            try AVAudioSession.sharedInstance().setCategory(.ambient)
            #endif
            let player = try AVAudioPlayer(data: data)
            player.volume = 0.7
            try await schedule(player)
        } catch {
            // Cancellation or unavailable audio must never delay the finish.
        }
    }

    @MainActor
    func schedule(_ player: AVAudioPlayer) async throws {
        try Task.checkCancellation()
        guard player.prepareToPlay() else { return }
        defer { player.stop() }
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > -0.25 else { return }
        // Use the audio device clock so even the phone's 1 Hz readout
        // can land the sound on the first burst without polling for zero.
        let delay = max(0, remaining)
        let started = delay > 0 ? player.play(atTime: player.deviceCurrentTime + delay) : player.play()
        guard started else { return }
        try await Task.sleep(for: .seconds(delay + player.duration + 0.1))
    }
}

extension View {
    func fuseImpact(for timer: Countdown, active: Bool) -> some View {
        let impact = FuseImpact(timer, active: active)
        return task(id: impact) { await impact?.play() }
    }
}

// Hold the same monotonic zero across UI ticks, even when the readout updates only once a second.
struct FusePlaybackClock {
    private var deadline: Date?
    private var zero: Double = 0

    mutating func sync(deadline: Date?, wall: Date, now: Double) {
        guard self.deadline != deadline else { return }
        self.deadline = deadline
        if let deadline { zero = now + deadline.timeIntervalSince(wall) }
    }

    func frame(at now: Double, span: Double, progress: Double, completeAge: Double?) -> (progress: Double, age: Double) {
        guard deadline != nil else { return (progress, completeAge ?? -1) }
        let age = now - zero
        return (min(1, max(0, 1 + age / max(1, span))), age >= 0 ? age : -1)
    }
}

// A braided perimeter fuse burns down to the illustrated finish.
// The drawable uses the actual countdown state, not a video or a looping fill.
struct FuseWorld: UIViewRepresentable {
    #if os(macOS)
    typealias NSViewType = MTKView
    #endif
    nonisolated static let celebrationDuration: TimeInterval = 7.0
    let style: FuseStyle
    let progress: Double
    let animate: Bool
    let completeAge: Double?
    let calm: Bool
    let span: Double
    var seed: UInt32 = 0
    var soundName: String? = nil
    var deadline: Date? = nil
    var material: FuseMaterial = .honey

    func makeCoordinator() -> FuseRenderer { FuseRenderer() }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.preferredFramesPerSecond = 30
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = .init(red: 0.045, green: 0.055, blue: 0.09, alpha: 1)
        #if !os(macOS)
        view.isUserInteractionEnabled = false
        view.contentScaleFactor = min(view.contentScaleFactor, 1)
        #endif
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.sample(self)
        context.coordinator.updateSound(self)
        let paused = !animate || calm
        if view.enableSetNeedsDisplay != paused { view.enableSetNeedsDisplay = paused }
        if view.isPaused != paused { view.isPaused = paused }
        if view.isPaused { view.setNeedsDisplay() }
    }
    static func dismantleUIView(_ view: MTKView, coordinator: FuseRenderer) {
        view.isPaused = true
        coordinator.stopSound()
        view.delegate = nil
    }
}

final class FuseRenderer: NSObject, MTKViewDelegate {
    let device = MTLCreateSystemDefaultDevice()
    private var queue: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    private var ropePipeline: MTLRenderPipelineState?
    private var emberPipeline: MTLRenderPipelineState?
    private var underlay: MTLTexture?
    private var underlayStart = 0
    private var ropeSeed: UInt32?
    private var ropeAspect: Float = 0
    private var ropeKey: Int?
    private var player: AVAudioPlayer?
    private var playingSeed: UInt32?
    private var stopAt: Date?
    private var cutoff: DispatchWorkItem?
    private var pathPoints: MTLBuffer?
    private var sparks: MTLRenderPipelineState?
    private var props: FuseBurstSprites?
    private struct Hero {
        let texture: MTLTexture
        let visibleUV: SIMD4<Float>
        var contacts: FuseRope.Contacts? = nil
    }
    private var heroArtwork: Hero?
    private var emptyTexture: MTLTexture?
    private var motionSeconds = 0.0
    private var lastTick = CACurrentMediaTime()
    private var playback = FusePlaybackClock()
    private var input: FuseWorld?

    override init() {
        super.init()
        guard let device, let shaders = try? device.makeDefaultLibrary(bundle: .main) else { return }
        queue = device.makeCommandQueue()
        emptyTexture = Self.texture(device, width: 1, height: 1, bytes: [0, 0, 0, 0])
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = shaders.makeFunction(name: "fuse_vertex")
        descriptor.fragmentFunction = shaders.makeFunction(name: "fuse_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        do { pipeline = try device.makeRenderPipelineState(descriptor: descriptor) }
        catch { NSLog("Countdown fuse shaders: %@", error.localizedDescription) }
        func overlay(_ name: String) -> MTLRenderPipelineState? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = shaders.makeFunction(name: name + "_vertex")
            descriptor.fragmentFunction = shaders.makeFunction(name: name + "_fragment")
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm
            color.isBlendingEnabled = true
            if name == "fuse_rope" {
                // Accumulate premultiplied color and coverage at crossings.
                color.sourceAlphaBlendFactor = .one
                color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            color.sourceRGBBlendFactor = .sourceAlpha
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            do { return try device.makeRenderPipelineState(descriptor: descriptor) }
            catch { NSLog("Countdown %@ shader: %@", name, error.localizedDescription); return nil }
        }
        sparks = overlay("fuse_spark")
        ropePipeline = overlay("fuse_rope")
        emberPipeline = overlay("fuse_ember")
        props = FuseBurstSprites(device: device, library: shaders) {
            Self.loadImage(named: $0, device: device, cropToAlpha: false)?.texture
        }
    }

    func stopSound() {
        cutoff?.cancel()
        cutoff = nil
        stopAt = nil
        player?.stop()
        player = nil
        playingSeed = nil
    }

    func updateSound(_ input: FuseWorld) {
        guard input.animate, input.completeAge == nil, input.progress < 1,
              let name = input.soundName, let end = input.deadline, end > Date.now else {
            if player != nil { stopSound() }
            return
        }
        if playingSeed != input.seed {
            stopSound()
            guard let bytes = NSDataAsset(name: name)?.data,
                  let loop = try? AVAudioPlayer(data: bytes) else { return }
            #if !os(macOS)
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
            #endif
            loop.numberOfLoops = -1
            loop.volume = 0
            guard loop.play() else { return }
            loop.setVolume(0.65, fadeDuration: 0.18)
            player = loop
            playingSeed = input.seed
        }
        // End on the deadline even between SwiftUI timeline samples.
        if stopAt != end {
            cutoff?.cancel()
            stopAt = end
            let stop = DispatchWorkItem { [weak self] in
                if self?.stopAt == end { self?.stopSound() }
            }
            cutoff = stop
            DispatchQueue.main.asyncAfter(deadline: .now() + end.timeIntervalSinceNow, execute: stop)
        }
    }

    func sample(_ input: FuseWorld) {
        if self.input?.seed != input.seed { motionSeconds = 0 }
        if self.input?.animate != input.animate { lastTick = CACurrentMediaTime() }
        if self.input?.style != input.style {
            pathPoints = nil
            heroArtwork = device.flatMap { Self.loadImage(named: input.style.artworkName, device: $0, cropToAlpha: true) }
        }
        if self.input?.material != input.material { underlay = nil }
        self.input = input
        playback.sync(deadline: input.animate && !input.calm ? input.deadline : nil,
                      wall: .now, now: CACurrentMediaTime())
    }
    private static func loadImage(named key: String, device: MTLDevice, cropToAlpha: Bool) -> Hero? {
        guard let image = UIImage(named: key)?.cgImage,
              let colors = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let scale = min(1, 1536.0 / Double(max(image.width, image.height)))
        let width = max(1, Int(Double(image.width) * scale))
        let height = max(1, Int(Double(image.height) * scale))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drew = bytes.withUnsafeMutableBytes { (memory: UnsafeMutableRawBufferPointer) -> Bool in
            guard let ctx = CGContext(data: memory.baseAddress, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: width * 4, space: colors,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                          CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew, let texture = texture(device, width: width, height: height, bytes: bytes) else { return nil }
        guard cropToAlpha else { return Hero(texture: texture, visibleUV: SIMD4(0, 0, 1, 1)) }
        var left = width, top = height, right = -1, bottom = -1
        for y in 0..<height {
            for x in 0..<width where bytes[(y * width + x) * 4 + 3] > 20 {
                left = min(left, x); right = max(right, x)
                top = min(top, y); bottom = max(bottom, y)
            }
        }
        guard right >= left, bottom >= top else { return nil }
        let bleed = max(2, min(width, height) / 90)
        left = max(0, left - bleed); top = max(0, top - bleed)
        right = min(width, right + 1 + bleed); bottom = min(height, bottom + 1 + bleed)
        let w = Float(width), h = Float(height)
        let crop = SIMD4<Float>(Float(left)/w, Float(top)/h, Float(right-left)/w, Float(bottom-top)/h)
        let ratio = Float(right-left)/Float(bottom-top)
        let size = SIMD2<Float>(min(1.57,1.29*ratio), min(1.29,1.57/ratio))
        let contacts = FuseRope.Contacts(size: size) { point in
            let u = 0.5 + point.x/size.x, v = 0.5 - point.y/size.y
            guard u >= 0, u < 1, v >= 0, v < 1 else { return 0 }
            let x = left + Int(u*Float(right-left)), y = top + Int(v*Float(bottom-top))
            return bytes[(y*width+x)*4+3]
        }
        return Hero(texture: texture, visibleUV: crop, contacts: contacts)
    }

    private static func texture(_ device: MTLDevice, width: Int, height: Int, bytes: [UInt8]) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.usage = .shaderRead
        guard let result = device.makeTexture(descriptor: descriptor) else { return nil }
        bytes.withUnsafeBytes { buffer in
            if let address = buffer.baseAddress {
                result.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                               withBytes: address, bytesPerRow: width * 4)
            }
        }
        return result
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let target = view.currentDrawable, let pass = view.currentRenderPassDescriptor,
              let command = frame(pass, size: view.drawableSize) else { return }
        command.present(target)
        command.commit()
    }

    #if DEBUG && os(tvOS)
    // Reference pass for pixel comparisons while the illustration itself falls.
    var omitParticlesForComparison = false
    #endif

    // Use the same render pass for on-screen playback and fixed-time GPU checks.
    func frame(_ pass: MTLRenderPassDescriptor, size: CGSize) -> MTLCommandBuffer? {
        guard let input, let pipeline, let queue, let hero = heroArtwork?.texture ?? emptyTexture,
              let device, let command = queue.makeCommandBuffer(), size.width > 0, size.height > 0 else { return nil }
        let aspect = Float(size.width/size.height)
        let now = CACurrentMediaTime()
        let moving = input.animate && !input.calm
        if moving { motionSeconds += min(0.1, now - lastTick) }
        lastTick = now
        let (progress, age) = playback.frame(at: now, span: input.span, progress: input.progress,
                                             completeAge: input.completeAge)
        let spool = FuseSpool(span: input.span, progress: progress)
        if ropeSeed != input.seed || aspect != ropeAspect || ropeKey != spool.cacheKey || pathPoints == nil {
            underlay = nil
            let path = spool.path(seed: input.seed, aspect: aspect, contacts: heroArtwork?.contacts)
            pathPoints = path.withUnsafeBytes { bytes in
                device.makeBuffer(bytes: bytes.baseAddress!, length: bytes.count, options: .storageModeShared)
            }
            ropeKey = spool.cacheKey
            ropeSeed = input.seed
            ropeAspect = aspect
        }
        guard let pathPoints else { return nil }
        let artSize = heroArtwork?.contacts?.size ?? SIMD2<Float>(1,1)
        let pose = FuseFinishPose.explosion(style: input.style, age: age, calm: input.calm)
        // Leave both bursts intact. Move the entire cutout as the last sparks settle.
        #if os(tvOS)
        let fall = input.calm ? 0 : Float(min(1, max(0, (age - 5.85) / 1.05)))
        #else
        let fall: Float = 0
        #endif
        var uniforms = (
            SIMD4<Float>(Float(size.width / max(1, size.height)), spool.progress,
                         input.calm ? 0 : Float(motionSeconds), Float(input.style.rawValue)),
            SIMD4<Float>(Float(age), input.calm ? 1 : 0, Float(input.seed % 65521), spool.rate),
            SIMD4<Float>(input.style.tint, Float(spool.count) * 14),
            heroArtwork?.visibleUV ?? SIMD4<Float>(0, 0, 1, 1),
            SIMD4<Float>(Float(spool.segments), artSize.x, artSize.y, Float(input.material.rawValue)),
            SIMD4<Float>(pose.offset.x, pose.offset.y - 2 * fall * fall, cos(pose.angle) / pose.scale, sin(pose.angle) / pose.scale),
            SIMD4<Float>(Float(spool.first), Float(spool.count), 0, 0)
        )
        // Draw from the illustration back toward the ember. The burning
        // winding sits on top, exposing the next one as it disappears.
        func drawTurns(_ encoder: MTLRenderCommandEncoder, _ turns: Range<Int>, from start: Int) {
            for turn in turns.reversed() {
                let first = max(start, turn * FuseRope.segments)
                let end = (turn + 1) * FuseRope.segments
                if first < end {
                    encoder.drawPrimitives(type: .triangleStrip, vertexStart: 2 * first,
                                           vertexCount: 2 * (end - first + 1))
                }
            }
        }

        var liveEnd = spool.count
        if age < 0, spool.liveEnd < spool.count, let ropePipeline {
            let width = Int(size.width), height = Int(size.height)
            if underlayStart != spool.liveEnd || underlay?.width != width || underlay?.height != height {
                underlay = nil
                let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
                    width: width, height: height, mipmapped: false)
                desc.storageMode = .private
                desc.usage = [.renderTarget, .shaderRead]
                let layer = MTLRenderPassDescriptor()
                if let texture = device.makeTexture(descriptor: desc) {
                    layer.colorAttachments[0].texture = texture
                    layer.colorAttachments[0].loadAction = .clear
                    layer.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0)
                    layer.colorAttachments[0].storeAction = .store
                    if let cache = command.makeRenderCommandEncoder(descriptor: layer) {
                        cache.setRenderPipelineState(ropePipeline)
                        cache.setVertexBuffer(pathPoints, offset: 0, index: 1)
                        cache.setVertexBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
                        cache.setFragmentBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
                        cache.setFragmentTexture(hero, index: 0)
                        drawTurns(cache, spool.liveEnd..<spool.count, from: 0)
                        cache.endEncoding()
                        underlayStart = spool.liveEnd
                        underlay = texture
                    }
                }
            }
            if underlay != nil {
                uniforms.6.z = 1
                liveEnd = spool.liveEnd
            }
        } else {
            underlay = nil
        }
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(pathPoints, offset: 0, index: 1)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
        encoder.setFragmentTexture(hero, index: 0)
        encoder.setFragmentTexture(underlay ?? hero, index: 1)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if age < 0, progress < 1 {
            if let ropePipeline {
                encoder.setRenderPipelineState(ropePipeline)
                let start = max(0, Int(spool.progress * Float(spool.segments)) - 2)
                drawTurns(encoder, (start / FuseRope.segments)..<liveEnd, from: start)
            }
            if let emberPipeline {
                encoder.setRenderPipelineState(emberPipeline)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: input.calm ? 1 : 43)
            }
        }
        #if DEBUG && os(tvOS)
        if omitParticlesForComparison {
            encoder.endEncoding()
            return command
        }
        #endif
        if let sparks, age >= 0, age < FuseWorld.celebrationDuration, !input.calm {
            encoder.setRenderPipelineState(sparks)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: 144)
        }
        if let props, let emptyTexture, FuseBurstSprites.shouldDraw(age: age, calm: input.calm) {
            props.encode(encoder, styleID: input.style.rawValue, aspect: uniforms.0.x, age: age, missing: emptyTexture)
        }
        encoder.endEncoding()
        return command
    }
}
