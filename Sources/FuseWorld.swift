import SwiftUI
import MetalKit
import QuartzCore
import UIKit

// A stylized glowing trail that carries a spark to each decorative object.
// The drawable uses the actual countdown state, not a video or a looping fill.
struct FuseWorld: UIViewRepresentable {
    static let celebrationDuration: TimeInterval = 7.0
    let style: FuseStyle
    let progress: Double
    let animate: Bool
    let completeAge: Double?
    let calm: Bool
    let span: Double

    func makeCoordinator() -> FuseRenderer { FuseRenderer() }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.delegate = context.coordinator
        view.preferredFramesPerSecond = 30
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = .init(red: 0.045, green: 0.055, blue: 0.09, alpha: 1)
        view.isUserInteractionEnabled = false
        view.contentScaleFactor = min(view.contentScaleFactor, 1)
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.sample(self)
        view.enableSetNeedsDisplay = !animate || calm
        view.isPaused = !animate || calm
        if view.isPaused { view.setNeedsDisplay() }
    }
}

final class FuseRenderer: NSObject, MTKViewDelegate {
    let device = MTLCreateSystemDefaultDevice()
    private var queue: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    private var pathPipeline: MTLComputePipelineState?
    private var pathPoints: MTLBuffer?
    private var sparks: MTLRenderPipelineState?
    private var props: FuseBurstSprites?
    private struct Hero {
        let texture: MTLTexture
        let visibleUV: SIMD4<Float>
    }
    private var heroArtwork: Hero?
    private var emptyTexture: MTLTexture?
    private var motionSeconds = 0.0
    private var lastTick = CACurrentMediaTime()
    private var changedAt = CACurrentMediaTime()
    private var input: FuseWorld?

    override init() {
        super.init()
        guard let device, let shaders = try? device.makeDefaultLibrary(bundle: .main) else { return }
        queue = device.makeCommandQueue()
        emptyTexture = Self.texture(device, width: 1, height: 1, bytes: [0, 0, 0, 0])
        if let path = shaders.makeFunction(name: "fuse_path") {
            do { pathPipeline = try device.makeComputePipelineState(function: path) }
            catch { NSLog("Countdown path shader: %@", error.localizedDescription) }
            pathPoints = device.makeBuffer(length: 98 * MemoryLayout<SIMD2<Float>>.stride, options: .storageModePrivate)
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = shaders.makeFunction(name: "fuse_vertex")
        descriptor.fragmentFunction = shaders.makeFunction(name: "fuse_fragment")
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        do { pipeline = try device.makeRenderPipelineState(descriptor: descriptor) }
        catch { NSLog("Countdown fuse shaders: %@", error.localizedDescription) }
        let particles = MTLRenderPipelineDescriptor()
        particles.vertexFunction = shaders.makeFunction(name: "fuse_spark_vertex")
        particles.fragmentFunction = shaders.makeFunction(name: "fuse_spark_fragment")
        let color = particles.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .sourceAlpha
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        do { sparks = try device.makeRenderPipelineState(descriptor: particles) }
        catch { NSLog("Countdown particle shaders: %@", error.localizedDescription) }
        props = FuseBurstSprites(device: device, library: shaders) {
            Self.loadImage(named: $0, device: device, cropToAlpha: false)?.texture
        }
    }

    func sample(_ input: FuseWorld) {
        if self.input?.style != input.style {
            heroArtwork = device.flatMap { Self.loadImage(named: input.style.artworkName, device: $0, cropToAlpha: true) }
        }
        self.input = input
        self.changedAt = CACurrentMediaTime()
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
        return Hero(texture: texture, visibleUV: SIMD4(Float(left) / w, Float(top) / h,
                                                        Float(right - left) / w, Float(bottom - top) / h))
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

    // Use the same render pass for on-screen playback and fixed-time GPU checks.
    func frame(_ pass: MTLRenderPassDescriptor, size: CGSize) -> MTLCommandBuffer? {
        guard let input, let pipeline, let queue, let hero = heroArtwork?.texture ?? emptyTexture,
              let pathPipeline, let pathPoints, let command = queue.makeCommandBuffer(),
              let compute = command.makeComputeCommandEncoder() else { return nil }
        let now = CACurrentMediaTime()
        let moving = input.animate && !input.calm
        let delta = moving ? min(0.55, max(0, now - changedAt)) : 0
        if moving { motionSeconds += min(0.1, now - lastTick) }
        lastTick = now
        let progress = min(1, max(0, input.progress + delta / max(1, input.span)))
        let age = input.completeAge.map { $0 + delta } ?? -1
        var uniforms = (
            SIMD4<Float>(Float(size.width / max(1, size.height)), Float(progress),
                         input.calm ? 0 : Float(motionSeconds), Float(input.style.rawValue)),
            SIMD4<Float>(Float(age), input.calm ? 1 : 0, 0, 0),
            SIMD4<Float>(input.style.tint, 0),
            heroArtwork?.visibleUV ?? SIMD4<Float>(0, 0, 1, 1)
        )
        // One serial queue orders each write before its draw and the next frame.
        compute.setComputePipelineState(pathPipeline)
        compute.setBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
        compute.setBuffer(pathPoints, offset: 0, index: 1)
        compute.dispatchThreadgroups(MTLSize(width: 4, height: 1, depth: 1),
                                    threadsPerThreadgroup: MTLSize(width: 32, height: 1, depth: 1))
        compute.endEncoding()

        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBuffer(pathPoints, offset: 0, index: 1)
        encoder.setFragmentTexture(hero, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let sparks, age >= 0, age < FuseWorld.celebrationDuration, !input.calm {
            encoder.setRenderPipelineState(sparks)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout.size(ofValue: uniforms), index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: 78)
        }
        if let props, let emptyTexture, FuseBurstSprites.shouldDraw(age: age, calm: input.calm) {
            props.encode(encoder, styleID: input.style.rawValue, aspect: uniforms.0.x, age: age, missing: emptyTexture)
        }
        encoder.endEncoding()
        return command
    }
}
