import SwiftUI
import MetalKit
import QuartzCore
import simd

// Both compute passes run once on the render queue, before the first daylight
// frame. The temporary density texture retires with the command buffer.
enum CoasterClouds {
    static func bake(device: MTLDevice, queue: MTLCommandQueue, library: MTLLibrary) -> MTLTexture? {
        let desc = MTLTextureDescriptor()
        desc.textureType = .type3D
        desc.width = 256
        desc.height = 48
        desc.depth = 256
        desc.storageMode = .private
        desc.usage = [.shaderRead, .shaderWrite]
        desc.pixelFormat = .r8Unorm
        guard let field = device.makeTexture(descriptor: desc) else { return nil }
        desc.pixelFormat = .rg8Unorm
        guard let lit = device.makeTexture(descriptor: desc),
              let command = queue.makeCommandBuffer() else { return nil }
        for (name, textures) in [("countdown_condense", [field]), ("countdown_sunlight", [field, lit])] {
            guard let function = library.makeFunction(name: name),
                  let pipeline = try? device.makeComputePipelineState(function: function),
                  let encoder = command.makeComputeCommandEncoder() else { return nil }
            encoder.label = name
            encoder.setComputePipelineState(pipeline)
            for (index, texture) in textures.enumerated() { encoder.setTexture(texture, index: index) }
            encoder.dispatchThreadgroups(MTLSize(width: desc.width/8, height: desc.height/4, depth: desc.depth/4),
                                         threadsPerThreadgroup: MTLSize(width: 8, height: 4, depth: 4))
            encoder.endEncoding()
        }
        command.commit()
        return lit
    }
}

struct WorldUniforms {
    var viewProjection: simd_float4x4
    var eyeTime: V4
    var forwardAspect: V4
    var rightProgress: V4
    var upCelebration: V4
    var tintScene: V4
    var options = V4.zero
    var scenery = V4.zero
    var textureID: Float = 0
}

#if !os(macOS)
/// These worlds are forward-rendered from an actual camera. An indexed vertex
/// buffer owns terrain and mesh materials; the depth buffer resolves occlusion.
struct MetalWorld: UIViewRepresentable {
    var theme: Theme
    var progress: Double
    var animate: Bool
    var completeAge: Double?
    var calm: Bool
    var span: Double? = nil
    var ride: RideAppearance? = nil
    var rideDeadline: Date? = nil
    var ridePausedAt: Date? = nil
    var rideSkipOutro = false
    var onRideCollapseFinished: (() -> Void)? = nil

    func makeCoordinator() -> WorldRenderer { WorldRenderer() }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.preferredFramesPerSecond = 30
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.clearColor = MTLClearColor(red: 0.028, green: 0.056, blue: 0.092, alpha: 1)
        view.clearDepth = 1
        view.framebufferOnly = true
        view.autoResizeDrawable = true
        view.isOpaque = true
        view.isUserInteractionEnabled = false
        view.accessibilityIdentifier = "native-metal-world"
        // Keep the full screen Metal drawable without oversampling on a 4K TV.
        view.contentScaleFactor = min(view.contentScaleFactor, 1.0)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.update(theme: theme, progress: progress, animate: animate, completeAge: completeAge,
                                   calm: calm, span: span, ride: ride, deadline: rideDeadline, pausedAt: ridePausedAt,
                                   skipOutro: rideSkipOutro, onRideCollapseFinished: onRideCollapseFinished)
        let motion = animate && !calm
        view.enableSetNeedsDisplay = !motion
        view.isPaused = !motion
        if !motion { view.setNeedsDisplay() }
    }
}

#endif

final class WorldRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice? = MTLCreateSystemDefaultDevice()
    private var commands: MTLCommandQueue?
    private var shadowPipeline: MTLRenderPipelineState?
    private var litPipeline: MTLRenderPipelineState?
    private var shadows: MTLTexture?
    private var shadowRails: Int?
    private var geometryPipeline: MTLRenderPipelineState?
    private var cloudVolume: MTLTexture?
    private var daylightPipeline: MTLRenderPipelineState?
    private var skyPipeline: MTLRenderPipelineState?
    private var particlesPipeline: MTLRenderPipelineState?
    private var zWrite: MTLDepthStencilState?
    private var zOff: MTLDepthStencilState?
    private var zRead: MTLDepthStencilState?
    private var scene = WorldScene.garden
    private var rideCache: RideCache?
    private var rideTexture = RideTexture.original
    private var rideDeadline: Date?
    private var lightShowDeadline: Date?
    private var ridePausedAt: Date?
    private var rideSkipOutro = false
    private var collapsePlan: CoasterCollapsePlan?
    private var collapseDelivery = CoasterCollapseDelivery()
    private var onRideCollapseFinished: (() -> Void)?
    private var rideClock = RideClockAnchor(wall: .now, monotonic: CACurrentMediaTime())
    private var theme = Theme.dusk
    private var buffers: [WorldScene: RenderBuffers] = [:]
    private var motionStarted = CACurrentMediaTime()
    private var heldTime: Float = 0
    private var progress: Float = 0
    private var span: Double?
    private var sampleTime = CACurrentMediaTime()
    private var calm = false
    private var animate = false
    private var finishAge: Float? = nil

    private struct RenderBuffers {
        let vertices: MTLBuffer
        let indices: MTLBuffer
        var count: Int
    }

    private struct RideCache {
        let look: RideAppearance
        let track: CoasterTrack
        let seconds: Double
        let swaps: [CoasterWorld.RailSwap]
        let buffers: RenderBuffers
        let collapseItems: [CoasterCollapseItem]
    }

    override init() {
        super.init()
        guard let device else { return }
        commands = device.makeCommandQueue()
        guard let shaders = try? device.makeDefaultLibrary(bundle: .main) else {
            NSLog("CountdownWorld: bundled Metal library could not be loaded.")
            return
        }
        func pipeline(_ vertex: String, _ fragment: String, additive: Bool = false) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.label = vertex
            d.vertexFunction = shaders.makeFunction(name: vertex)
            d.fragmentFunction = shaders.makeFunction(name: fragment)
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            d.depthAttachmentPixelFormat = .depth32Float
            if additive {
                let c = d.colorAttachments[0]!
                c.isBlendingEnabled = true
                c.sourceRGBBlendFactor = .sourceAlpha
                c.destinationRGBBlendFactor = .one
                c.sourceAlphaBlendFactor = .one
                c.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            do { return try device.makeRenderPipelineState(descriptor: d) }
            catch {
                NSLog("CountdownWorld Metal pipeline %@: %@", vertex, error.localizedDescription)
                return nil
            }
        }
        geometryPipeline = pipeline("countdown_mesh_vertex", "countdown_mesh_fragment")
        litPipeline = pipeline("countdown_mesh_vertex", "coaster_lit_fragment")
        let depthOnly = MTLRenderPipelineDescriptor()
        depthOnly.vertexFunction = shaders.makeFunction(name: "coaster_shadow_vertex")
        depthOnly.depthAttachmentPixelFormat = .depth32Float
        shadowPipeline = try? device.makeRenderPipelineState(descriptor: depthOnly)
        skyPipeline = pipeline("countdown_sky_vertex", "countdown_sky_fragment")
        daylightPipeline = pipeline("countdown_sky_vertex", "countdown_day_fragment")
        particlesPipeline = pipeline("countdown_particle_vertex", "countdown_particle_fragment", additive: true)
        func depth(_ test: MTLCompareFunction, _ writes: Bool) -> MTLDepthStencilState? {
            let descriptor = MTLDepthStencilDescriptor()
            descriptor.depthCompareFunction = test
            descriptor.isDepthWriteEnabled = writes
            return device.makeDepthStencilState(descriptor: descriptor)
        }
        zWrite = depth(.lessEqual,true)
        zRead = depth(.lessEqual,false)
        zOff = depth(.always,false)
    }

    func update(theme: Theme, progress: Double, animate: Bool, completeAge: Double?, calm: Bool, span: Double?,
                ride: RideAppearance?, deadline: Date?, pausedAt: Date?, skipOutro: Bool,
                onRideCollapseFinished: (() -> Void)?) {
        self.theme = theme
        self.scene = WorldScene.scene(for: theme)
        self.progress = Float(min(1, max(0, progress)))
        self.span = span
        self.sampleTime = CACurrentMediaTime()
        self.calm = calm
        let wantsMotion = animate && !calm
        let wasMoving = self.animate
        if wasMoving && !wantsMotion { heldTime += Float(CACurrentMediaTime()-motionStarted) }
        if !wasMoving && wantsMotion { motionStarted = CACurrentMediaTime() }
        self.animate = wantsMotion
        lightShowDeadline = scene == .lightShow && wantsMotion && !skipOutro ? deadline : nil
        self.finishAge = completeAge.map(Float.init)
        let nextDeadline = theme == .coaster ? deadline : nil
        if self.rideDeadline != nextDeadline { collapsePlan = nil }
        collapseDelivery.update(deadline: nextDeadline)
        self.rideDeadline = nextDeadline
        self.onRideCollapseFinished = onRideCollapseFinished
        self.ridePausedAt = pausedAt
        self.rideSkipOutro = skipOutro
        rideClock.reconcile(wall: .now, monotonic: CACurrentMediaTime())
        // A surface change needs only a uniform update, never a mesh rebuild.
        rideTexture = ride?.texture ?? .original
        var geometry = ride
        geometry?.texturePack = nil
        let rideSeconds = geometry?.inversions == nil ? 0 : (span ?? 60).rounded()
        if theme == .coaster, let ride = geometry, rideCache?.look != ride || rideCache?.seconds != rideSeconds {
            if ride.scenery.hasDaylightClouds, cloudVolume == nil, daylightPipeline != nil,
               let device, let commands, let library = try? device.makeDefaultLibrary(bundle: .main) {
                cloudVolume = CoasterClouds.bake(device: device, queue: commands, library: library)
            }
            let terrain = CoasterWorld(look: ride, seconds: rideSeconds)
            if var gpu = renderBuffers(terrain.mesh) {
                shadowRails = nil
                gpu.count = terrain.baseCount
                rideCache = RideCache(look: ride, track: terrain.track, seconds: rideSeconds,
                                      swaps: terrain.swaps, buffers: gpu,
                                      collapseItems: terrain.collapseItems)
                collapsePlan = nil
            }
        }
        if (theme != .coaster || ride == nil) && buffers[scene] == nil {
            buffers[scene] = renderBuffers(scene.geometry())
        }
    }

    private func renderBuffers(_ mesh: WorldMesh) -> RenderBuffers? {
        guard let device else { return nil }
        let verts = mesh.vertices
        let indices = mesh.indices
        guard let v = verts.withUnsafeBytes({ bytes in bytes.baseAddress.flatMap {
            device.makeBuffer(bytes: $0, length: bytes.count, options: .storageModeShared)
        }}), let i = indices.withUnsafeBytes({ bytes in bytes.baseAddress.flatMap {
            device.makeBuffer(bytes: $0, length: bytes.count, options: .storageModeShared)
        }}) else { return nil }
        v.label = "Countdown terrain vertices"
        i.label = "Countdown terrain indices"
        return RenderBuffers(vertices: v, indices: i, count: indices.count)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let frame = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
        _ = render(frame, size: view.drawableSize, drawable: drawable)
    }

    func render(_ frame: MTLRenderPassDescriptor, size: CGSize, drawable: CAMetalDrawable?) -> MTLCommandBuffer? {
        let activeRide = theme == .coaster && rideDeadline != nil ? rideCache : nil
        guard let commands, let cmd = commands.makeCommandBuffer(),
              let skyPipeline, let geometryPipeline, let triangles = activeRide?.buffers ?? buffers[scene],
              size.width > 1 && size.height > 1 else { return nil }
        let now = CACurrentMediaTime()
        let elapsed: Float = calm ? 0 : heldTime + (animate ? Float(now-motionStarted) : 0)
        let sinceSample = animate ? min(0.55, max(0, now-sampleTime)) : 0
        // The player can sample only once a second. Anchor launches to zero
        // on the render clock, including the interval before the next sample.
        let showRemaining = lightShowDeadline.map {
            rideClock.remaining(deadline: $0, pausedAt: nil, tick: now, skipOutro: false)
        }
        let renderProgress: Float
        if let showRemaining, let span {
            renderProgress = Float(min(1, max(0, 1 - showRemaining / max(1,span))))
        } else {
            renderProgress = min(1, progress + (span.map { Float(sinceSample / max(1,$0)) } ?? 0))
        }
        let timing = activeRide.flatMap { _ in
            rideDeadline.map { deadline in
                RideTiming(signedSecondsRemaining: rideClock.remaining(deadline: deadline, pausedAt: ridePausedAt,
                                                                       tick: now, skipOutro: rideSkipOutro))
            }
        }
        let age: Float
        if calm || rideSkipOutro { age = -1 }
        else if let showRemaining { age = Float(-showRemaining) }
        else if let ride = timing, ride.signedSecondsRemaining <= 0 { age = Float(-ride.signedSecondsRemaining) }
        else { age = finishAge.map { $0+Float(sinceSample) } ?? -1 }
        let camera = activeRide.flatMap { course in timing.map { course.track.camera(timing: $0, reduced: calm) } }
            ?? scene.camera(progress: calm ? 0.21 : renderProgress, seconds: elapsed, reduced: calm)
        let aspect = Float(size.width/size.height)
        let forward = simd_normalize(camera.target-camera.eye)
        let right0 = WorldCamera.horizontal(for: forward)
        let up0 = simd_cross(forward,right0)
        let right = right0*cos(camera.roll)+up0*sin(camera.roll)
        let up = up0*cos(camera.roll)-right0*sin(camera.roll)
        let cameraMatrix = simd_float4x4(columns: (
            V4(right.x,up.x,forward.x,0), V4(right.y,up.y,forward.y,0),
            V4(right.z,up.z,forward.z,0),
            V4(-simd_dot(right,camera.eye),-simd_dot(up,camera.eye),-simd_dot(forward,camera.eye),1)
        ))
        let vertical: Float = 1/0.66
        let near: Float = 0.16
        let far: Float = activeRide == nil ? 840 : 1690
        let distance = far/(far-near)
        let projection = simd_float4x4(columns: (
            V4(vertical/aspect,0,0,0), V4(0,vertical,0,0),
            V4(0,0,distance,1), V4(0,0,-near*distance,0)
        ))
        var u = WorldUniforms(viewProjection: projection * cameraMatrix,
                             eyeTime: V4(camera.eye,elapsed), forwardAspect: V4(forward,aspect),
                             rightProgress: V4(right,renderProgress), upCelebration: V4(up,age),
                             tintScene: V4(theme.worldTint,scene.rawValue))
        if scene == .lightShow {
            u.options.x = Float(min(size.width,size.height))
            u.options.y = calm ? 0 : 1
        }
        if let activeRide, let timing {
            let p=activeRide.track.point(at: 1.3)+V3(0,7.2,0)
            u.options = V4(p,1)
            u.textureID = rideTexture.shaderID
            let seed = activeRide.look.seed
            u.scenery = V4(timing.showsBanner ? 1 : 0, activeRide.look.scenery.skyMode + 1,
                           RideRandom.unit(seed, 0, 781) * 2 - 1, RideRandom.unit(seed, 0, 782))
        }
        let station = activeRide.flatMap { ride in timing.map { ride.track.station(for: $0) } } ?? 0
        var mask = 0
        if let ride = activeRide, !rideSkipOutro {
            for (index,swap) in ride.swaps.enumerated() where swap.useAlternate(at: station, length: ride.track.length) {
                mask |= 1 << index
            }
        }
        let depth = activeRide.flatMap { shadowMap(for: $0, mask: mask, command: cmd, uniforms: &u) }
        guard let encoder = cmd.makeRenderCommandEncoder(descriptor: frame) else { return nil }
        encoder.label = "Full-bleed countdown: sky, depth-tested geometry, completion particles"
        encoder.setCullMode(.none)
        encoder.setDepthStencilState(zOff)
        if activeRide?.look.scenery.hasDaylightClouds == true, let daylightPipeline, let cloudVolume {
            encoder.setRenderPipelineState(daylightPipeline)
            encoder.setFragmentTexture(cloudVolume, index: 0)
        } else {
            encoder.setRenderPipelineState(skyPipeline)
        }
        encoder.setFragmentBytes(&u,length: MemoryLayout<WorldUniforms>.stride,index: 1)
        encoder.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3)
        if let depth, let litPipeline {
            encoder.setRenderPipelineState(litPipeline)
            encoder.setFragmentTexture(depth, index: 0)
        } else {
            encoder.setRenderPipelineState(geometryPipeline)
        }
        encoder.setDepthStencilState(zWrite)
        encoder.setVertexBuffer(triangles.vertices,offset: 0,index: 0)
        encoder.setVertexBytes(&u,length: MemoryLayout<WorldUniforms>.stride,index: 1)
        encoder.setFragmentBytes(&u,length: MemoryLayout<WorldUniforms>.stride,index: 1)
        var collapseHasFinished = false
        if let activeRide, let timing, !rideSkipOutro {
            let collapseAge = -timing.signedSecondsRemaining
            if collapseAge >= CoasterCollapsePlan.startsAfterZero {
                if calm {
                    // Leave a still finish view and let the overlay cut to black.
                    collapseHasFinished = true
                    encode(triangles, range: 0..<triangles.count, encoder: encoder)
                } else {
                    if collapsePlan == nil {
                        collapsePlan = CoasterCollapsePlan(items: activeRide.collapseItems,
                                                          camera: u.viewProjection, seed: activeRide.look.seed,
                                                          scenery: activeRide.look.scenery)
                    }
                    if let plan = collapsePlan {
                        encodeCollapse(triangles, plan: plan, age: collapseAge, encoder: encoder)
                        collapseHasFinished = collapseAge >= plan.completesAt
                    }
                }
            } else {
                drawRide(activeRide, mask: mask, from: 0, encoder: encoder)
            }
        } else {
            encode(triangles, range: 0..<triangles.count, encoder: encoder)
        }
        if let particlesPipeline, age >= 0 && age < 3.4 {
            encoder.setRenderPipelineState(particlesPipeline)
            encoder.setDepthStencilState(zRead)
            encoder.setVertexBytes(&u,length: MemoryLayout<WorldUniforms>.stride,index: 1)
            let count = scene == .lightShow ? 5 * 8 * 64 : 320
            encoder.drawPrimitives(type: .point,vertexStart: 0,vertexCount: count)
        }
        encoder.endEncoding()
        if let drawable { cmd.present(drawable) }
        cmd.commit()
        if collapseHasFinished, onRideCollapseFinished != nil,
           let token = collapseDelivery.finish(paused: ridePausedAt != nil, skipOutro: rideSkipOutro) {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.collapseDelivery.isCurrent(token), !self.rideSkipOutro else { return }
                self.onRideCollapseFinished?()
            }
        }
        return cmd
    }

    // The light is fixed in the world. Reproject only when a different
    // physical rail section becomes active, never just because the eye moved.
    private func shadowMap(for ride: RideCache, mask: Int, command: MTLCommandBuffer,
                           uniforms: inout WorldUniforms) -> MTLTexture? {
        guard let shadowPipeline, litPipeline != nil, let device else { return nil }
        if shadowRails == mask { return shadows }
        if shadows == nil {
            let spec = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float,
                width: 3072, height: 1536, mipmapped: false)
            spec.usage = [.renderTarget,.shaderRead]
            spec.storageMode = .private
            shadows = device.makeTexture(descriptor: spec)
        }
        guard let shadows else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadows
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.clearDepth = 1
        pass.depthAttachment.storeAction = .store
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.label = "Coaster sunlight"
        encoder.setRenderPipelineState(shadowPipeline)
        encoder.setDepthStencilState(zWrite)
        encoder.setVertexBuffer(ride.buffers.vertices,offset: 0,index: 0)
        encoder.setVertexBytes(&uniforms,length: MemoryLayout<WorldUniforms>.stride,index: 1)
        // Terrain receives shadows. Leave it out of the caster pass to avoid
        // self-shadowing at the low sun angle.
        drawRide(ride, mask: mask, from: ride.collapseItems.first?.indices.lowerBound ?? 0, encoder: encoder)
        encoder.endEncoding()
        shadowRails = mask
        return shadows
    }

    private func drawRide(_ ride: RideCache, mask: Int, from start: Int, encoder: MTLRenderCommandEncoder) {
        var cursor = start
        for (i,swap) in ride.swaps.enumerated() where mask & (1 << i) != 0 {
            encode(ride.buffers, range: cursor..<swap.original.lowerBound, encoder: encoder)
            encode(ride.buffers, range: swap.alternate, encoder: encoder)
            cursor = swap.original.upperBound
        }
        encode(ride.buffers, range: cursor..<ride.buffers.count, encoder: encoder)
    }

    private func encode(_ buffers: RenderBuffers, range: Range<Int>, drop: Float = 0, encoder: MTLRenderCommandEncoder) {
        guard !range.isEmpty else { return }
        var offset = drop
        encoder.setVertexBytes(&offset, length: MemoryLayout<Float>.stride, index: 2)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: range.count, indexType: .uint32,
                                      indexBuffer: buffers.indices, indexBufferOffset: range.lowerBound * MemoryLayout<UInt32>.stride)
    }

    private func encodeCollapse(_ buffers: RenderBuffers, plan: CoasterCollapsePlan, age: Double,
                                encoder: MTLRenderCommandEncoder) {
        var cursor = 0
        // Most of the mesh is still a contiguous static draw. Split only
        // around pieces that have started, and skip pieces already underground.
        for drop in plan.meshOrdered where age >= drop.begins {
            let indices = drop.item.indices
            encode(buffers, range: cursor..<indices.lowerBound, encoder: encoder)
            if age < drop.ends {
                encode(buffers, range: indices, drop: drop.displacement(at: age), encoder: encoder)
            }
            cursor = indices.upperBound
        }
        encode(buffers, range: cursor..<buffers.count, encoder: encoder)
    }
}

extension Theme {
    var worldTint: V3 {
        switch self {
        case .coaster: V3(1.0,0.37,0.11)
        case .lantern: V3(1.0,0.72,0.29)
        case .candyCane, .snow: V3(0.45,0.91,1.0)
        case .dusk: V3(0.54,0.68,1.0)
        case .ocean: V3(0.13,0.96,0.82)
        case .blocks: V3(0.27,0.96,0.55)
        case .pumpkin: V3(1.0,0.32,0.10)
        case .beams: V3(0.49,0.32,1.0)
        case .confetti: V3(1.0,0.44,0.72)
        case .launch: V3(0.83,0.59,1.0)
        case .clockRedwoods, .clockNebula, .clockTide, .clockSolstice, .clockValley, .clockAtolls, .clockGlacier,
             .clockBalloonValley, .clockWindmillHills, .clockFireflyMeadow,
             .clockMoonCastle, .clockBeaconBay, .clockPaperFleet,
             .clockLotusPond, .clockCoralGarden, .clockJellyfishDrift,
             .clockStarObservatory, .clockMidnightExpress, .clockSkyLanterns: V3(0.54,0.68,1.0) // these themes use their own renderer
        default: FuseStyle(theme: self)?.tint ?? V3(0.4,0.8,1.0)
        }
    }
}
