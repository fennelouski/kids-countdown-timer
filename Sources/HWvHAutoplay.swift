import SwiftUI
import SceneKit

/// All three players use the same non-interactive SceneKit surface. The
/// display link belongs to this view so the countdown text can tick slowly.
struct HWvHAutoplayView: View {
    let timer: Countdown
    let now: Date
    let animate: Bool

    var body: some View {
        RaceSurface(series: HWvHSeries(timer: timer), deadline: timer.dueAt,
                    pausedAt: timer.pausedAt, now: now, animate: animate)
            .overlay {
                LinearGradient(colors: [.black.opacity(0.36), .clear, .clear],
                               startPoint: .top, endPoint: .bottom)
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

struct HWvHStill: View {
    let track: HWvHTrack?
    let seed: UInt32

    var body: some View {
        let selected = track ?? HWvHSeries.rotation(seed: seed)[0]
        if let url = Bundle.main.url(forResource: "track-\(selected.id)", withExtension: "jpg", subdirectory: "native-tv/hwvh"),
           let image = UIImage(contentsOfFile: url.path)?.cgImage {
            GeometryReader { proxy in
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height).clipped()
            }
        } else {
            Color.indigo.overlay { Image(systemName: "flag.checkered") }
        }
    }
}

@MainActor
final class HWvHScene {
    let scene = SCNScene()
    let camera = SCNNode()
    private let sun = SCNNode()
    private var trackNode: SCNNode?
    private var racers: [SCNNode] = []
    private var jets: [SCNNode] = []
    private var lastSeed: UInt32?
    private var lastAspect: Float?
    private(set) var track: HWvHTrack?
    private(set) var variant = 0
    private var race: HWvHRace?

    init() {
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 54
        camera.camera?.zNear = 0.014
        camera.camera?.zFar = 35
        scene.rootNode.addChildNode(camera)
        scene.background.contents = UIColor(red: 0.39, green: 0.79, blue: 1, alpha: 1)
        scene.fogColor = UIColor(red: 0.74, green: 0.91, blue: 1, alpha: 1)
        scene.fogStartDistance = 3
        scene.fogEndDistance = 18
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 940
        sun.light?.castsShadow = true
        sun.light?.shadowMapSize = CGSize(width: 1536, height: 1536)
        sun.light?.shadowSampleCount = 4
        sun.light?.shadowRadius = 2
        sun.light?.shadowBias = 0.0004
        sun.light?.orthographicScale = 3
        sun.light?.automaticallyAdjustsShadowProjection = false
        sun.light?.zNear = 0.5
        sun.light?.zFar = 11
        sun.simdEulerAngles = [-0.94, -0.67, 0]
        scene.rootNode.addChildNode(sun)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 680
        scene.rootNode.addChildNode(fill)
    }

    func install(_ arena: HWvHArena) {
        trackNode?.removeFromParentNode()
        let node = arena.node()
        scene.rootNode.addChildNode(node)
        trackNode = node
        track = arena.track
        variant = arena.variant
        race = arena.race
    }

    private func grid(seed: UInt32) {
        for car in racers { car.removeFromParentNode() }
        racers.removeAll()
        jets.removeAll()
        let first = Int(seed % 4)
        let second = (first + 1 + Int((seed / 4) % 3)) % 4
        for index in [first, second] {
            let car = HWvHCars.make(index: index, width: 0.10)
            let jet = SCNNode()
            jet.simdPosition = [0,0.021,Float(car.boundingBox.max.z) - 0.014]
            for side: Float in [-1,1] {
                let flame = SCNCone(topRadius: 0, bottomRadius: 0.008, height: 0.10)
                flame.firstMaterial?.lightingModel = .constant
                flame.firstMaterial?.diffuse.contents = UIColor(red: 0.28, green: 0.96, blue: 1, alpha: 1)
                let nozzle = SCNNode(geometry: flame)
                nozzle.simdEulerAngles.x = .pi / 2
                nozzle.simdPosition = [side*0.02,0,0.05]
                jet.addChildNode(nozzle)
            }
            car.addChildNode(jet)
            scene.rootNode.addChildNode(car)
            racers.append(car)
            jets.append(jet)
        }
        lastSeed = seed
    }

    func display(_ heat: HWvHSeries.Heat, aspect: Float) {
        guard let race, track == heat.track else { return }
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        defer { SCNTransaction.commit() }
        if lastSeed != heat.seed { grid(seed: heat.seed) }
        if lastAspect != aspect {
            // Reserve space for the clock on wide phones and for both
            // lanes when a resizable player becomes narrow.
            let halfSpan = max(0.49 / max(0.1, aspect), 0.28 * aspect)
            camera.camera?.fieldOfView = CGFloat(max(58, min(90, 360 / Float.pi * atan(halfSpan))))
            lastAspect = aspect
        }
        let shot = race.shot(progress: heat.progress, seed: heat.seed, aspect: aspect)
        sun.simdPosition = shot.target - sun.simdWorldFront * 5
        camera.simdPosition = shot.eye
        camera.simdLook(at: shot.target, up: [0,1,0], localFront: [0,0,-1])
        for (i, pose) in [shot.left, shot.right].enumerated() {
            let car = racers[i]
            car.simdTransform = pose.transform
            HWvHCars.roll(car, distance: pose.distance)
            jets[i].isHidden = pose.boost < 0.05
            jets[i].simdScale.z = max(0.01, pose.boost * (0.88 + 0.12 * sin(pose.distance * 42)))
        }
    }

    func poster(track: HWvHTrack, size: CGSize) -> UIImage {
        let arena = HWvHArena(track: track)
        install(arena)
        // Individual shots show the signature element of each layout.
        let frames: [Float] = [0.005, 0.285, 0.415, 0.523, 0.071, 0.113, 0.182]
        let shot = HWvHSeries.Heat(track: track, number: 0, progress: frames[track.id], seed: UInt32(track.id))
        display(shot, aspect: Float(size.width/size.height))
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }
}

private struct RaceSurface: UIViewRepresentable {
    #if os(macOS)
    typealias NSViewType = SCNView
    #endif
    let series: HWvHSeries
    let deadline: Date
    let pausedAt: Date?
    let now: Date
    let animate: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        let coordinator = context.coordinator
        view.scene = coordinator.stage.scene
        view.pointOfView = coordinator.stage.camera
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        #if os(macOS)
        let link = view.displayLink(target: coordinator, selector: #selector(Coordinator.tick))
        #else
        view.isUserInteractionEnabled = false
        let link = CADisplayLink(target: coordinator, selector: #selector(Coordinator.tick))
        #endif
        coordinator.view = view
        coordinator.link = link
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        coordinator.tick()
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let driver = context.coordinator
        let prior = driver.input
        // With Reduce Motion the outer timer still ticks. Keep one frame
        // until an edit, a pause, a resize or the final crossing.
        if prior.series != series || prior.deadline != deadline || prior.pausedAt != pausedAt ||
            prior.animate != animate || (prior.now < deadline && now >= deadline) {
            driver.input = self
            driver.tick()
        } else if !animate && driver.size != view.bounds.size {
            driver.tick()
        }
    }

    static func dismantleUIView(_ view: SCNView, coordinator: Coordinator) {
        coordinator.link?.invalidate()
        coordinator.link = nil
        coordinator.work?.cancel()
        coordinator.view = nil
    }

    @MainActor
    final class Coordinator: NSObject {
        let stage = HWvHScene()
        weak var view: SCNView?
        var link: CADisplayLink?
        var input: RaceSurface
        var size = CGSize.zero
        var work: Task<Void, Never>?
        private var loading: Int?
        private var prepared: HWvHArena?

        init(_ input: RaceSurface) { self.input = input }

        @objc func tick() {
            guard let view else { return }
            let playing = input.animate && input.pausedAt == nil
            let clock = input.pausedAt ?? (playing ? Date.now : input.now)
            let remaining = input.deadline.timeIntervalSince(clock)
            link?.isPaused = !playing || remaining <= 0
            let heat = input.series.heat(remaining: remaining)
            let opacity = playing ? CGFloat(heat.opacity) : 1
            #if os(macOS)
            view.alphaValue = opacity
            #else
            view.alpha = opacity
            #endif
            if stage.track != heat.track || stage.variant != heat.variant {
                guard let prepared, prepared.track == heat.track, prepared.variant == heat.variant else {
                    prepare(heat)
                    return
                }
                stage.install(prepared)
                self.prepared = nil
            }
            size = view.bounds.size
            let aspect = size.height > 0 ? Float(size.width / size.height) : 16.0 / 9
            stage.display(heat, aspect: aspect)
            view.setNeedsDisplay()
            if playing && remaining > 0 && heat.progress > 0.70 {
                prepare(input.series.heat(remaining: max(0,remaining - 9)))
            }
        }

        private func prepare(_ heat: HWvHSeries.Heat) {
            let track = heat.track, variant = heat.variant
            guard track != stage.track || variant != stage.variant,
                  track != prepared?.track || variant != prepared?.variant,
                  loading != heat.number else { return }
            work?.cancel()
            loading = heat.number
            work = Task { [weak self] in
                let arena = await Task.detached(priority: .userInitiated) { HWvHArena(track: track, variant: variant) }.value
                guard let self, !Task.isCancelled else { return }
                self.loading = nil
                self.prepared = arena
                self.tick()
            }
        }
    }
}
