#if os(tvOS) || os(iOS)
import MetalKit
import UIKit
import SwiftUI

// Exact plate IDs from Behind The Clock’s ClockMotionSource MSL. A plate ID
// cannot be reused with a different painting because its motion mask is authored.
enum BehindClockPlate: Int, CaseIterable {
    case valley = 2, redwoods = 3, atolls = 4, nebula = 7, solstice = 8, tide = 9, glacier = 11

    // Stills have no Metal motion mask. Keep them outside the shader IDs.
    case balloonValley = 100, windmillHills, fireflyMeadow, moonCastle
    case beaconBay, paperFleet, lotusPond, coralGarden
    case jellyfishDrift, starObservatory, midnightExpress, skyLanterns

    var supportsMotion: Bool {
        switch self {
        case .valley, .redwoods, .atolls, .nebula, .solstice, .tide, .glacier: true
        default: false
        }
    }

    var imageName: String {
        switch self {
        case .redwoods: "StandbyRedwoods"
        case .nebula: "StandbyNebula"
        case .solstice: "StandbySolstice"
        case .tide: "StandbyTide"
        case .glacier: "StandbyGlacier"
        case .atolls: "StandbyAtolls"
        case .valley: "StandbyValley"
        case .balloonValley: "StandbyBalloonValley"
        case .windmillHills: "StandbyWindmillHills"
        case .fireflyMeadow: "StandbyFireflyMeadow"
        case .moonCastle: "StandbyMoonCastle"
        case .beaconBay: "StandbyBeaconBay"
        case .paperFleet: "StandbyPaperFleet"
        case .lotusPond: "StandbyLotusPond"
        case .coralGarden: "StandbyCoralGarden"
        case .jellyfishDrift: "StandbyJellyfishDrift"
        case .starObservatory: "StandbyStarObservatory"
        case .midnightExpress: "StandbyMidnightExpress"
        case .skyLanterns: "StandbySkyLanterns"
        }
    }

    func load() -> UIImage? {
        guard let data = NSDataAsset(name: imageName)?.data else { return nil }
        return UIImage(data: data)?.preparingForDisplay()
    }
}

/// Valley uses its own precompiled geometry passes. The shared imported
/// landscape shader remains untouched for the other six paintings.
private struct SpringMeadow {
    private let ground, turf, grass, oats, stems, poppies: MTLRenderPipelineState

    init(device: MTLDevice, library: MTLLibrary) throws {
        func pass(_ vertex: String, _ fragment: String) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.label = vertex
            desc.vertexFunction = library.makeFunction(name: "Spring::" + vertex)
            desc.fragmentFunction = library.makeFunction(name: "Spring::" + fragment)
            guard desc.vertexFunction != nil, desc.fragmentFunction != nil else {
                throw LandscapeProgram.Failure.missingShader
            }
            let color = desc.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm
            color.isBlendingEnabled = vertex != "springPlate"
            color.sourceRGBBlendFactor = .sourceAlpha
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try device.makeRenderPipelineState(descriptor: desc)
        }
        ground = try pass("springPlate", "springGround")
        turf = try pass("springTurf", "springFill")
        grass = try pass("springGrass", "springFiber")
        oats = try pass("springOats", "springFiber")
        stems = try pass("springStem", "springFiber")
        poppies = try pass("springPoppy", "springPetal")
    }

    func encode(_ encoder: MTLRenderCommandEncoder, settings: SIMD4<Float>) {
        var uniforms = settings
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
        encoder.setRenderPipelineState(ground)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        func strips(_ pipeline: MTLRenderPipelineState, _ vertices: Int, _ count: Int, base: Int = 0) {
            encoder.setRenderPipelineState(pipeline)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: vertices,
                                   instanceCount: count, baseInstance: base)
        }
        let cutouts = 21
        let blooms = cutouts + 7 * 7
        strips(turf, 4, cutouts)
        strips(grass, 10, 8200)
        strips(oats, 12, 450 * 9)
        strips(stems, 14, blooms)
        strips(poppies, 4, blooms)
        strips(grass, 10, 670, base: 8200)
    }
}

/// One immutable pipeline shared between the welcome preview and the clock.
/// Compile the app's bundled MSL once, off the UI thread. No network, extra
/// toolchain or frame sequence is needed. No synchronous GPU waits in the app.
final class LandscapeProgram {
    static let work = DispatchQueue(label: "clock.landscape.prepare", qos: .utility)
    static let shared = try? LandscapeProgram()
    let device: MTLDevice
    let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let meadow: SpringMeadow?

    enum Failure: Error { case noDevice, missingShader, missingSky }

    init() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue() else {
            throw Failure.noDevice
        }
        guard let data = NSDataAsset(name: "ClockMotionSource")?.data,
              let source = String(data: data, encoding: .utf8) else { throw Failure.missingShader }
        let library = try gpu.makeLibrary(source: source, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.label = "Clock • Living landscapes"
        desc.vertexFunction = library.makeFunction(name: "landscapeVertex")
        desc.fragmentFunction = library.makeFunction(name: "landscapeFragment")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline = try gpu.makeRenderPipelineState(descriptor: desc)
        meadow = gpu.makeDefaultLibrary().flatMap { try? SpringMeadow(device: gpu, library: $0) }
        self.queue = queue
        device = gpu
    }

    func upload(_ image: CGImage) throws -> MTLTexture {
        try MTKTextureLoader(device: device).newTexture(cgImage: image, options: [
            .SRGB: false, .origin: MTKTextureLoader.Origin.topLeft, .generateMipmaps: false
        ])
    }

    func cloudTexture(for plate: BehindClockPlate) throws -> MTLTexture? {
        guard plate == .atolls else { return nil }
        guard let data = NSDataAsset(name: "AtollSky")?.data,
              let sky = UIImage(data: data)?.cgImage else { throw Failure.missingSky }
        return try upload(sky)
    }

    func frame(_ pass: MTLRenderPassDescriptor, source: MTLTexture,
               plate: BehindClockPlate, seconds: Float, clouds: MTLTexture? = nil, fall: Float = 0) -> MTLCommandBuffer? {
        guard plate.supportsMotion, plate != .atolls || clouds != nil, plate != .valley || meadow != nil, let target = pass.colorAttachments[0].texture,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        // Match UIImageView's aspect fill, including when the TV scales the drawable.
        let ratio = Float(target.width * source.height) / Float(target.height * source.width)
        var uniforms = SIMD4<Float>(seconds, Float(plate.rawValue), min(1, ratio), min(1, 1 / ratio))
        encoder.setFragmentTexture(source, index: 0)
        if plate == .valley, let meadow {
            uniforms.y = Float(source.width) * uniforms.z / Float(target.width)
            var phase = fall
            encoder.setVertexBytes(&phase, length: MemoryLayout<Float>.stride, index: 1)
            meadow.encode(encoder, settings: uniforms)
        } else {
            encoder.setRenderPipelineState(pipeline)
            encoder.setFragmentTexture(clouds ?? source, index: 1)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        encoder.endEncoding()
        return buffer
    }
}

/// The ordinary decoded UIImageView remains underneath every frame. The
/// clock, attribution, remote focus, and photo wipe stay in UIKit, at native
/// resolution. A slow shader compile, interrupted upload, or missing GPU
/// therefore leaves exactly the existing instant-on static painting visible.
final class BehindClockMetalView: UIView, MTKViewDelegate {
    var fall: Float = 0
    private let painting = UIImageView(frame: .zero)
    private var currentPlate: BehindClockPlate?
    private var source: (plate: BehindClockPlate, image: CGImage)?
    private var program: LandscapeProgram?
    private var texture: MTLTexture?
    private var clouds: MTLTexture?
    private var screen: MTKView?
    private var revision = 0
    private var startedAt: CFTimeInterval = 0
    private var frozenAt: CFTimeInterval?
    private var firstFramePending = false
    private var active = false
    private var applicationActive = false
    private let slots = DispatchSemaphore(value: 2)
    private var observations: [NSObjectProtocol] = []

    var isAnimatingScene: Bool { screen?.isPaused == false && screen?.alpha == 1 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        autoresizingMask = [.flexibleWidth, .flexibleHeight]
        clipsToBounds = true
        painting.contentMode = .scaleAspectFill
        painting.clipsToBounds = true
        addSubview(painting)
        applicationActive = UIApplication.shared.applicationState == .active
        // Read before subscribing: thermal notifications are opt-in.
        _ = ProcessInfo.processInfo.thermalState
        for name in [UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification,
                     UIAccessibility.reduceMotionStatusDidChangeNotification,
                     ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            observations.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] notification in
                guard let self else { return }
                if notification.name == UIApplication.willResignActiveNotification { self.applicationActive = false }
                if notification.name == UIApplication.didBecomeActiveNotification { self.applicationActive = true }
                self.reconcile()
            })
        }
    }

    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    deinit {
        observations.forEach { NotificationCenter.default.removeObserver($0) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        reconcile()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Match the meadow shader's crop so the poppies stay in frame before
        // Metal starts and when Reduce Motion keeps the painting static.
        if currentPlate == .valley, let image = painting.image {
            let excess = max(0, bounds.height * image.size.width / image.size.height - bounds.width)
            painting.frame = CGRect(x: -0.84 * excess, y: 0, width: bounds.width + excess, height: bounds.height)
        } else {
            painting.frame = bounds
        }
        guard let screen else { return }
        screen.frame = bounds
        let fair = ProcessInfo.processInfo.thermalState == .fair
        let width = min(bounds.width, fair ? 1280 : 1920)
        let size = CGSize(width: width, height: (width * bounds.height / max(1, bounds.width)).rounded())
        if size.width > 0, size.height > 0, screen.drawableSize != size {
            screen.drawableSize = size
        }
        screen.preferredFramesPerSecond = fair ? 15 : 30
    }

    func setActive(_ value: Bool) {
        guard value != active else { return }
        active = value
        // Keep the current sky on screen while paused. Reverting to the
        // fallback illustration would jump back to a different cloud bank.
        if currentPlate == .atolls, let screen, screen.alpha == 1, clouds != nil {
            let now = CACurrentMediaTime()
            if !value {
                frozenAt = now
                screen.isPaused = true
                return
            }
            if canAnimate, let frozenAt {
                startedAt += now - frozenAt
                self.frozenAt = nil
                screen.isPaused = false
                return
            }
        }
        reconcile()
    }

    func show(_ plate: BehindClockPlate) {
        guard currentPlate != plate else { return }
        currentPlate = plate
        let image = plate.load()
        painting.image = image
        setNeedsLayout()
        source = (image?.cgImage).map { (plate, $0) }
        reconcile()
    }

    private var canAnimate: Bool {
        let power = ProcessInfo.processInfo
        return currentPlate?.supportsMotion == true && active && window != nil && applicationActive && !UIAccessibility.isReduceMotionEnabled
            && !power.isLowPowerModeEnabled && power.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }

    private func reconcile() {
        revision += 1
        let expected = revision
        stop()
        guard canAnimate, source != nil else { return }
        // Rapid changes invalidate queued uploads without retaining stale plates.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.revision == expected, self.canAnimate, let source = self.source else { return }
            LandscapeProgram.work.async { [weak self] in
                guard let pipeline = LandscapeProgram.shared, let texture = try? pipeline.upload(source.image) else { return }
                let clouds = try? pipeline.cloudTexture(for: source.plate)
                guard source.plate != .atolls || clouds != nil else { return }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.revision == expected, self.canAnimate else { return }
                    self.clouds = clouds
                    self.begin(pipeline, texture: texture)
                }
            }
        }
    }

    private func stop() {
        screen?.isPaused = true
        screen?.layer.removeAllAnimations()
        screen?.alpha = 0
        screen?.releaseDrawables()
        texture = nil
        clouds = nil
        frozenAt = nil
        firstFramePending = false
    }

    private func begin(_ pipeline: LandscapeProgram, texture: MTLTexture) {
        self.program = pipeline
        self.texture = texture
        if screen == nil {
            let view = MTKView(frame: bounds, device: pipeline.device)
            view.alpha = 0
            view.isPaused = true
            view.autoResizeDrawable = false
            view.isUserInteractionEnabled = false
            view.delegate = self
            addSubview(view)
            screen = view
        }
        setNeedsLayout()
        layoutIfNeeded()
        startedAt = CACurrentMediaTime()
        firstFramePending = true
        screen?.isPaused = false
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard canAnimate, let program, let texture, let source, slots.wait(timeout: .now()) == .success else { return }
        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let frame = program.frame(pass, source: texture, plate: source.plate,
                                        seconds: Float(CACurrentMediaTime() - startedAt), clouds: clouds, fall: fall) else {
            slots.signal()
            return
        }
        let reveal = firstFramePending
        firstFramePending = false
        let expected = revision
        frame.present(drawable)
        frame.addCompletedHandler { [weak self, slots] result in
            slots.signal()
            let failed = result.status == .error
            guard failed || reveal else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.revision == expected else { return }
                guard !failed, self.canAnimate, self.texture != nil else { self.stop(); return }
                UIView.animate(withDuration: 0.65, delay: 0, options: .curveEaseInOut) {
                    self.screen?.alpha = 1
                }
            }
        }
        frame.commit()
    }
}

extension Theme {
    var behindClockPlate: BehindClockPlate? {
        switch self {
        case .clockRedwoods: .redwoods
        case .clockNebula: .nebula
        case .clockTide: .tide
        case .clockSolstice: .solstice
        case .clockGlacier: .glacier
        case .clockAtolls: .atolls
        case .clockValley: .valley
        case .clockBalloonValley: .balloonValley
        case .clockWindmillHills: .windmillHills
        case .clockFireflyMeadow: .fireflyMeadow
        case .clockMoonCastle: .moonCastle
        case .clockBeaconBay: .beaconBay
        case .clockPaperFleet: .paperFleet
        case .clockLotusPond: .lotusPond
        case .clockCoralGarden: .coralGarden
        case .clockJellyfishDrift: .jellyfishDrift
        case .clockStarObservatory: .starObservatory
        case .clockMidnightExpress: .midnightExpress
        case .clockSkyLanterns: .skyLanterns
        default: nil
        }
    }
}

struct BehindClockBackdrop: UIViewRepresentable {
    let plate: BehindClockPlate
    let animate: Bool
    var finishAge: Double? = nil

    func makeUIView(context: Context) -> BehindClockMetalView { BehindClockMetalView(frame: .zero) }

    func updateUIView(_ view: BehindClockMetalView, context: Context) {
        view.fall = Float(max(0, (finishAge ?? 0) - SceneryFall.start))
        view.show(plate)
        view.setActive(animate)
    }

    static func dismantleUIView(_ view: BehindClockMetalView, coordinator: Void) {
        view.setActive(false)
    }
}
#endif
