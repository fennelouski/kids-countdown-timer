import SwiftUI
import MetalKit

/// Local to a player. Only launches already in flight survive a stop, so
/// pressing Play again can start a fresh pair while the old sparks settle.
struct DateSpectacle {
    struct Volley: Equatable {
        let launch: Date
        let index: Int

        func isVisible(at now: Date) -> Bool {
            (0..<DateSpectacle.lifetime).contains(now.timeIntervalSince(launch))
        }
    }

    static let lifetime: TimeInterval = 3.4
    private static let interval: TimeInterval = 0.95
    private var start: Date?
    private var settling: [Volley] = []

    var isPlaying: Bool { start != nil }

    mutating func toggle(for timer: Countdown, at now: Date = .now) {
        guard timer.kind == .date, now < timer.dueAt else { return }
        settling = volleys(at: now)
        start = isPlaying ? nil : now
    }

    func isVisible(at now: Date) -> Bool {
        // The outer readout can still be on the tick just before a quick
        // double press. Keep the surface until the last launch has expired.
        isPlaying || settling.contains { now < $0.launch + Self.lifetime }
    }

    func volleys(at now: Date) -> [Volley] {
        var result = settling.filter { $0.isVisible(at: now) }
        if let start, now >= start {
            // Seek directly to the current window even for a months-long event.
            let elapsed = now.timeIntervalSince(start)
            let first = max(0, Int((elapsed - Self.lifetime) / Self.interval))
            let last = Int(elapsed / Self.interval)
            for index in first...last {
                let cue = Volley(launch: start + Double(index) * Self.interval, index: index)
                if cue.isVisible(at: now) { result.append(cue) }
            }
        }
        // Bound the GPU work even when the remote is pressed repeatedly.
        return Array(result.suffix(8))
    }
}

struct DateSpectacleLayer: View {
    let show: DateSpectacle
    let timer: Countdown
    let now: Date
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        if timer.kind == .date, now < timer.dueAt, phase == .active,
           reduced ? show.isPlaying : show.isVisible(at: now) {
            FireworkSurface(show: show, deadline: timer.dueAt, still: reduced)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }
}

private struct FireworkSurface: UIViewRepresentable {
    #if os(macOS)
    typealias NSViewType = MTKView
    #endif
    let show: DateSpectacle
    let deadline: Date
    let still: Bool

    func makeCoordinator() -> FireworkRenderer { FireworkRenderer() }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: FireworkRenderer.device)
        #if os(macOS)
        view.wantsLayer = true
        view.layer?.isOpaque = false
        #else
        view.isOpaque = false
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        #endif
        view.preferredFramesPerSecond = 30
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.surface = self
        view.enableSetNeedsDisplay = still
        view.isPaused = still
        if still { view.setNeedsDisplay() }
    }

    static func dismantleUIView(_ view: MTKView, coordinator: FireworkRenderer) {
        view.isPaused = true
        view.delegate = nil
    }
}

private final class FireworkRenderer: NSObject, MTKViewDelegate {
    static let device = MTLCreateSystemDefaultDevice()
    private let queue = FireworkRenderer.device?.makeCommandQueue()
    var surface: FireworkSurface?

    private static let pipeline: MTLRenderPipelineState? = {
        guard let device, let library = try? device.makeDefaultLibrary(bundle: .main) else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "date_firework_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "date_firework_fragment")
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.destinationRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }()

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let surface, let pipeline = Self.pipeline, let command = queue?.makeCommandBuffer(),
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
        let now = Date.now
        // Leave the automatic celebration (especially midnight) its own stage.
        let remaining = surface.deadline.timeIntervalSince(now)
        let fade = min(1, max(0, remaining / 0.65))
        var launches: [SIMD4<Float>] = []
        if remaining > 0 {
            let cues = surface.still ? [DateSpectacle.Volley(launch: now - 1.55, index: 0)] : surface.show.volleys(at: now)
            for cue in cues {
                let age = Float(now.timeIntervalSince(cue.launch))
                let side: Float = cue.index.isMultiple(of: 2) ? -1 : 1
                let pair = cue.index.isMultiple(of: 3)
                launches.append(.init(age, side, Float(cue.index % 120), Float(fade)))
                if pair { launches.append(.init(age, -side, Float(cue.index % 120), Float(fade))) }
            }
        }

        // A translucent wash keeps the sparks legible even over daylight scenes.
        let strength = launches.reduce(Float.zero) { peak, shell in
            max(peak, min(1, shell.x * 3, (Float(DateSpectacle.lifetime) - shell.x) * 1.5))
        }
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0.38 * Double(strength) * fade)
        guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        if !launches.isEmpty {
            var size = SIMD2<Float>(Float(view.drawableSize.width), Float(view.drawableSize.height))
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(&size, length: MemoryLayout.size(ofValue: size), index: 0)
            launches.withUnsafeBytes { buffer in
                encoder.setVertexBytes(buffer.baseAddress!, length: buffer.count, index: 1)
            }
            // 128 rising sparks followed by 112 stars with 16 samples per trail.
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: 128 + 112 * 16,
                                   instanceCount: launches.count)
        }
        encoder.endEncoding()
        command.present(drawable)
        command.commit()
    }
}
