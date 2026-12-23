import SwiftUI
import MetalKit
import ImageIO

// Keep the per-second library status and private timer names out of the preview cache.
struct TimerStill: View {
    let key: StillKey
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
            if let style = key.dateIllustration {
                CalendarScene(style: style, animate: false, thumbnail: true)
            } else if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: key.theme.icon).font(.largeTitle).foregroundStyle(key.theme.colors.1)
            }
        }
        .accessibilityHidden(true)
        .task(id: key, priority: .utility) {
            image = nil
            guard key.dateIllustration == nil else { return }
            let result = await StillStore.shared.image(for: key)
            if !Task.isCancelled { image = result }
        }
    }
}

/// Serialize offscreen work. Only small, immutable images survive a render.
actor StillStore {
    static let shared = StillStore()
    private var images: [StillKey: CGImage] = [:]
    private let width: Int, height: Int

    init(width: Int = 640, height: Int = 360) {
        self.width = width
        self.height = height
    }

    func image(for key: StillKey) -> CGImage? {
        if let image = images[key] { return image }
        guard !Task.isCancelled, let image = autoreleasepool(invoking: { render(key) }) else { return nil }
        if images.count >= 16, let victim = images.keys.first { images.removeValue(forKey: victim) }
        images[key] = image
        return image
    }

    private func render(_ key: StillKey) -> CGImage? {
        #if os(macOS)
        let plateName = key.theme.rawValue.hasPrefix("clock") ? "Standby" + key.theme.rawValue.dropFirst(5) : nil
        #else
        let plateName = key.theme.behindClockPlate?.imageName
        #endif
        if let plateName {
            guard let data = NSDataAsset(name: plateName)?.data,
                  let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: width
            ] as CFDictionary)
        }
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let size = CGSize(width: width, height: height)
        let pass = MTLRenderPassDescriptor()
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = .renderTarget
        desc.storageMode = .shared
        guard let target = device.makeTexture(descriptor: desc) else { return nil }
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].storeAction = .store
        if let style = FuseStyle(theme: key.theme) {
            #if os(macOS)
            return nil
            #else
            let renderer = FuseRenderer()
            renderer.sample(FuseWorld(style: style, progress: 0, animate: false, completeAge: nil,
                                      calm: false, span: key.fuseSpan, seed: key.seed, material: key.material))
            guard let command = renderer.frame(pass, size: size) else { return nil }
            command.commit()
            command.waitUntilCompleted()
            guard command.status == .completed else { return nil }
            #endif
        } else {
            desc.pixelFormat = .depth32Float
            desc.storageMode = .private
            guard let depth = device.makeTexture(descriptor: desc) else { return nil }
            pass.depthAttachment.texture = depth
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.clearDepth = 1
            let renderer = WorldRenderer()
            let sample = Date(timeIntervalSinceReferenceDate: 0)
            renderer.update(theme: key.theme, progress: 0.24, animate: false, completeAge: nil, calm: false,
                            span: 60, ride: key.ride, deadline: sample.addingTimeInterval(12), pausedAt: sample,
                            skipOutro: false, onRideCollapseFinished: nil)
            guard let command = renderer.render(pass, size: size, drawable: nil) else { return nil }
            command.waitUntilCompleted()
            guard command.status == .completed else { return nil }
        }
        let row = width * 4
        var pixels = Data(count: row * height)
        pixels.withUnsafeMutableBytes {
            target.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let provider = CGDataProvider(data: pixels as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue)],
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// The same scene in the library and the editor, without playback controls.
struct TimerArtwork: View {
    let timer: Countdown

    var body: some View {
        Color.black.overlay {
            #if os(macOS)
            if FuseStyle(theme: timer.theme) != nil {
                MacBackdrop(timer: timer, sample: timer.sample(at: timer.beganAt), motion: false, reducedMotion: true)
            } else {
                TimerStill(key: StillKey(timer))
            }
            #else
            if timer.theme == .webSling {
                WebSlingStill(seed: timer.activeWebSlingSeed, look: timer.webSlingLook ?? .init())
            } else {
                TimerStill(key: StillKey(timer))
            }
            #endif
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct LibraryArtwork: View {
    let timer: Countdown

    var body: some View {
        if timer.randomLook == true {
            RandomPreview(timer: timer)
        } else {
            TimerArtwork(timer: timer)
        }
    }
}

struct RandomPreview: View {
    let timer: Countdown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var current = 0

    private static let looks: [Theme] = [.clockBalloonValley, .fuseDragon, .clockNebula, .clockCoralGarden]

    private func example(_ theme: Theme) -> Countdown {
        var value = timer
        value.theme = theme
        value.randomLook = false
        return value
    }

    var body: some View {
        let cycling = !reduceMotion && phase == .active
        ZStack {
            // Keep the outgoing picture opaque beneath the incoming one so the
            // background never darkens between pictures, including at wraparound.
            ForEach(Self.looks.indices, id: \.self) { i in
                let previous = (current + Self.looks.count - 1) % Self.looks.count
                TimerArtwork(timer: example(Self.looks[i]))
                    .opacity(i == current || i == previous ? 1 : 0)
                    .animation(cycling ? .easeInOut(duration: 1.25) : nil, value: current)
                    .zIndex(i == current ? 2 : i == previous ? 1 : 0)
            }
        }
        .task(id: cycling) {
            guard cycling else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                current = (current + 1) % Self.looks.count
            }
        }
    }
}

// These worlds share the moon garden geometry and vary mainly in tint.
struct WorldBadge: View {
    let theme: Theme

    var body: some View {
        if [.dusk, .beams, .blocks, .snow, .confetti, .ocean, .launch].contains(theme) {
            Image(systemName: theme.icon)
                .font(.headline)
                .foregroundStyle(theme.colors.1)
                .padding(7)
                .background(.black.opacity(0.64), in: Circle())
                .padding(6)
                .accessibilityHidden(true)
        }
    }
}

#if !os(tvOS)
struct BackgroundGallery: View {
    let timer: Countdown
    @Binding var selection: Theme
    @Environment(\.dismiss) private var dismiss

    private var themes: [Theme] {
        #if os(macOS)
        Theme.allCases.filter { $0 != .webSling }
        #else
        Theme.allCases
        #endif
    }

    private func example(_ theme: Theme) -> Countdown {
        var value = timer
        value.theme = theme
        return value
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 240), spacing: 12)], spacing: 16) {
                        ForEach(themes) { theme in
                            Button {
                                selection = theme
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    TimerArtwork(timer: example(theme))
                                        .aspectRatio(16/9, contentMode: .fit)
                                        .clipShape(.rect(cornerRadius: 12))
                                        .overlay {
                                            if theme == selection {
                                                RoundedRectangle(cornerRadius: 12).strokeBorder(.mint, lineWidth: 3)
                                            }
                                        }
                                        .overlay(alignment: .topLeading) { WorldBadge(theme: theme) }
                                        .overlay(alignment: .topTrailing) {
                                            if theme == selection {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(.black, .mint).padding(7)
                                            }
                                        }
                                    Text(theme.title).font(.headline).multilineTextAlignment(.leading)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(theme.title)
                            .accessibilityAddTraits(theme == selection ? .isSelected : [])
                            .id(theme)
                        }
                    }.padding(16)
                }
                .onAppear { reader.scrollTo(selection, anchor: .center) }
            }
            .navigationTitle("Background")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction) }
            }
        }
        #if os(macOS)
        .frame(width: 640, height: 500)
        #endif
    }
}

/// Scale the entire playback layout so the size choices keep their relative proportions.
struct TimerSampleCard<Readout: View>: View {
    @ViewBuilder let readout: () -> Readout

    var body: some View {
        GeometryReader { proxy in
            readout()
                .frame(width: 844, height: 390)
                .scaleEffect(proxy.size.width / 844, anchor: .topLeading)
        }
        .aspectRatio(844/390, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 12))
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
#endif
