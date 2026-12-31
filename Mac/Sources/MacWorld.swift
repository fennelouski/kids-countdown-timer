import AppKit
import MetalKit
import SwiftUI

/// Native adapter for the exact renderer used by Apple TV. The desktop supplies
/// AppKit's invalidation method instead of UIKit and keeps input in SwiftUI.
struct MacWorld: NSViewRepresentable {
    let timer: Countdown
    let elapsed: Double
    let motion: Bool
    let reducedMotion: Bool

    func makeCoordinator() -> WorldRenderer { WorldRenderer() }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.colorPixelFormat = .bgra8Unorm
        view.depthStencilPixelFormat = .depth32Float
        view.clearDepth = 1
        view.clearColor = .init(red: 0.028, green: 0.056, blue: 0.092, alpha: 1)
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 30
        view.delegate = context.coordinator
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {
        context.coordinator.update(theme: timer.theme, progress: elapsed, animate: motion,
                                   completeAge: nil, calm: reducedMotion,
                                   span: timer.dueAt.timeIntervalSince(timer.beganAt),
                                   ride: timer.theme == .coaster ? timer.rideLook : nil,
                                   deadline: timer.dueAt, pausedAt: timer.pausedAt,
                                   skipOutro: timer.theme != .beams, onRideCollapseFinished: nil)
        view.enableSetNeedsDisplay = !motion
        view.isPaused = !motion
        if !motion { view.needsDisplay = true }
    }

    static func dismantleNSView(_ view: MTKView, coordinator: WorldRenderer) {
        view.isPaused = true
        view.delegate = nil
    }
}

struct MacBackdrop: View {
    let timer: Countdown
    let sample: TimerSample
    let now: Date
    let motion: Bool
    let reducedMotion: Bool

    var body: some View {
        ZStack {
            if timer.theme != .beams || !Self.metalAvailable {
                Atmosphere(theme: timer.theme, ambient: motion, elapsed: sample.elapsed,
                           complete: sample.done, fullBleed: false)
            }
            let age = sample.done ? Date.now.timeIntervalSince(timer.dueAt) : nil
            if timer.isNewYear {
                NewYearWorld(state: NewYearState(timer: timer, now: now), motion: motion && !reducedMotion, showGreeting: false)
            } else if timer.theme == .webSling {
                WebSlingAutoplayView(seed: timer.activeWebSlingSeed, look: timer.webSlingLook ?? .init(),
                                     animate: motion, finished: sample.done,
                                     pullBack: timer.animatesLandscape && !reducedMotion,
                                     buildSeconds: timer.kind == .duration ? timer.dueAt.timeIntervalSince(timer.pausedAt ?? .now) : nil,
                                     buildDeadline: timer.kind == .duration ? timer.dueAt : nil,
                                     runDuration: timer.kind == .duration ? TimeInterval(timer.durationSeconds) : 0)
                    .id(timer.activeWebSlingSeed)
            } else if timer.theme == .hwvh {
                HWvHAutoplayView(timer: timer, now: now, animate: motion)
                    .id(timer.activeHWvHSeed)
            } else if let art = timer.dateIllustration {
                CalendarScene(style: art, animate: motion, finishAge: age)
            } else if let style = timer.burningFuse, Self.metalAvailable {
                FuseWorld(style: style, progress: sample.elapsed,
                          animate: motion || (age ?? 9) < 7 && !reducedMotion,
                          completeAge: age, calm: !motion && !sample.done || reducedMotion,
                          span: timer.dueAt.timeIntervalSince(timer.beganAt), seed: timer.fuseRun,
                          deadline: timer.dueAt, material: timer.activeFuseMaterial)
            } else if let image = Self.plate(timer.theme == .goodnight ? .clockMoonCastle : timer.theme) {
                GeometryReader { space in
                    Image(nsImage: image).resizable().scaledToFill()
                        .frame(width: space.size.width, height: space.size.height).clipped()
                }
            } else if let style = FuseStyle(theme: timer.theme) {
                GeometryReader { space in
                    Image(style.artworkName).resizable().scaledToFit()
                        .frame(width: space.size.width * 0.37, height: space.size.height * 0.57)
                        .opacity(0.52)
                        .position(x: space.size.width * 0.8, y: space.size.height * 0.67)
                }
            } else if Self.metalAvailable && [.coaster, .ocean, .dusk, .beams, .blocks, .snow, .launch, .confetti].contains(timer.theme) {
                MacWorld(timer: timer, elapsed: sample.elapsed, motion: motion, reducedMotion: reducedMotion)
            }
            LinearGradient(colors: [.black.opacity(0.37), .black.opacity(0.27), .black.opacity(0.62)],
                           startPoint: .top, endPoint: .bottom)
                .opacity(timer.theme == .beams ? 0.55 : 1)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private static let metalAvailable = MTLCreateSystemDefaultDevice() != nil
    private static let plates: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 2
        return cache
    }()

    static func plate(_ theme: Theme) -> NSImage? {
        guard theme.rawValue.hasPrefix("clock") else { return nil }
        let name = "Standby" + theme.rawValue.dropFirst(5)
        let key = name as NSString
        if let image = plates.object(forKey: key) { return image }
        guard let data = NSDataAsset(name: name)?.data, let image = NSImage(data: data) else { return nil }
        plates.setObject(image, forKey: key)
        return image
    }
}

struct DesktopArtwork: View {
    let timer: Countdown
    let slides: PhotoSlides
    let photos: DesktopPhotos

    var body: some View {
        if let photo = slides.photos.first, let image = photos.image(photo) {
            Color.black.overlay {
                Image(nsImage: image).resizable().scaledToFill()
            }.clipped().accessibilityHidden(true)
        } else {
            LibraryArtwork(timer: timer)
        }
    }
}
