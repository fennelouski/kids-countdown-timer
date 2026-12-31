import SwiftUI
import MetalKit
import ImageIO
import CryptoKit
import UniformTypeIdentifiers

extension StillKey {
    // Stable across launches. Never encode a timer, its label or its deadline.
    var previewID: String? {
        if let ride {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            guard let data = try? encoder.encode(ride) else { return nil }
            return "ride-" + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        if let dateIllustration { return "calendar-\(theme.rawValue)-\(dateIllustration.rawValue)" }
        switch theme {
        case .beams: return "beams-v2"
        case .clockBalloonValley, .clockWindmillHills, .clockFireflyMeadow, .clockMoonCastle,
             .clockBeaconBay, .clockPaperFleet, .clockLotusPond, .clockCoralGarden,
             .clockJellyfishDrift, .clockStarObservatory, .clockMidnightExpress, .clockSkyLanterns:
            // Replace only thumbnails made from the previous illustrated plates.
            return "\(theme.rawValue)-v2"
        default: break
        }
        return "\(theme.rawValue)-\(seed)-\(material.rawValue)-\(Int(fuseSpan))"
    }
}

/// Only generated scenes belong here. Personal media already has a local poster.
/// Disk lookup runs separately from the serialized Metal work, so a cold render
/// cannot hold up the rest of a warm library.
actor PreviewCache {
    static let shared = PreviewCache(directory: URL.cachesDirectory.appending(path: "TimerPreviews"))
    private let directory: URL
    private let limit: Int
    // NSCache supports concurrent access. The first SwiftUI pass can use
    // already-decoded images synchronously without touching the filesystem.
    private final class Images: NSCache<NSString, CGImage>, @unchecked Sendable {}
    private nonisolated let memory = Images()

    init(directory: URL, limit: Int = 96) {
        self.directory = directory
        self.limit = limit
        memory.countLimit = 24
        memory.totalCostLimit = 24 * 1024 * 1024
    }

    nonisolated func resident(_ id: String) -> CGImage? {
        memory.object(forKey: id as NSString)
    }

    // Start decoding the first screen while SwiftUI constructs the library.
    // Only read existing files here. Visible cards handle any cache misses.
    nonisolated static func preload(_ timers: [Countdown]) {
        let first = Array(timers.prefix(12))
        Task(priority: .userInitiated) {
            for timer in first where timer.backgroundMedia == nil {
                if timer.randomLook == true {
                    if let id = StillKey(timer, previewTheme: RandomPreview.looks[0]).previewID {
                        _ = await shared.image(id)
                    }
                } else if timer.theme == .webSling {
                    let look = timer.webSlingLook ?? .init()
                    _ = await shared.image(look.previewID(seed: timer.activeWebSlingSeed))
                } else if timer.theme != .hwvh, let id = StillKey(timer).previewID {
                    _ = await shared.image(id)
                }
            }
        }
    }

    private func file(_ id: String) -> URL {
        // Bump the format version when the artwork or camera changes.
        directory.appending(path: "v1-\(id).jpg")
    }

    func image(_ id: String) -> CGImage? {
        if let image = resident(id) { return image }
        let url = file(id)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetStatus(source) == .statusComplete,
              let image = CGImageSourceCreateImageAtIndex(source, 0, [
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        memory.setObject(image, forKey: id as NSString, cost: image.bytesPerRow * image.height)
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        return image
    }

    func store(_ image: CGImage, as id: String) {
        memory.setObject(image, forKey: id as NSString, cost: image.bytesPerRow * image.height)
        let bytes = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(writer, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else { return }
        let manager = FileManager.default
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            try bytes.write(to: file(id), options: .atomic)
            let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
                .filter { $0.pathExtension == "jpg" }
            guard files.count > limit else { return }
            let dated = files.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            for (url, _) in dated.sorted(by: { $0.1 > $1.1 }).dropFirst(limit) {
                try? manager.removeItem(at: url)
            }
        } catch {
            // The OS may purge Caches or decline writes. The memory hit still works.
        }
    }
}

// Keep the per-second library status and private timer names out of the preview cache.
struct TimerStill: View {
    let key: StillKey
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
            if let image = image ?? key.previewID.flatMap(PreviewCache.shared.resident) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: key.theme.icon).font(.largeTitle).foregroundStyle(key.theme.colors.1)
            }
        }
        .accessibilityHidden(true)
        .task(id: key, priority: .userInitiated) {
            image = nil
            let result = await StillStore.shared.image(for: key)
            if !Task.isCancelled { image = result }
        }
    }
}

/// Serialize offscreen work. Only small, immutable images survive a render.
actor StillStore {
    static let shared = StillStore()
    private let renderer: StillRenderer
    private let cache: PreviewCache
    private var pending: [StillKey: Task<CGImage?, Never>] = [:]

    init(width: Int = 640, height: Int = 360, cache: PreviewCache = .shared) {
        renderer = StillRenderer(width: width, height: height)
        self.cache = cache
    }

    func image(for key: StillKey) async -> CGImage? {
        // Full-resolution artwork exports always render from source.
        guard renderer.width == 640, renderer.height == 360 else { return await renderer.render(key) }
        if let work = pending[key] { return await work.value }
        let work = Task<CGImage?, Never> {
            guard let id = key.previewID else { return await makeStill(key) }
            if let image = await cache.image(id) { return image }
            guard let image = await makeStill(key) else { return nil }
            await cache.store(image, as: id)
            return image
        }
        pending[key] = work
        defer { pending[key] = nil }
        return await work.value
    }

    private func makeStill(_ key: StillKey) async -> CGImage? {
        if let style = key.dateIllustration {
            return await MainActor.run {
                let scene = CalendarScene(style: style, animate: false, thumbnail: true)
                return ImageRenderer(content: scene.frame(width: 640, height: 360)).cgImage
            }
        }
        return await renderer.render(key)
    }
}

private actor StillRenderer {
    let width: Int, height: Int

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    func render(_ key: StillKey) -> CGImage? {
        autoreleasepool { renderFrame(key) }
    }

    private func renderFrame(_ key: StillKey) -> CGImage? {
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
            let renderer = FuseRenderer()
            renderer.sample(FuseWorld(style: style, progress: 0, animate: false, completeAge: nil,
                                      calm: false, span: key.fuseSpan, seed: key.seed, material: key.material))
            guard let command = renderer.frame(pass, size: size) else { return nil }
            command.commit()
            command.waitUntilCompleted()
            guard command.status == .completed else { return nil }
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
            if timer.isNewYear {
                NewYearWorld(state: NewYearState(timer: timer, now: Date.now), motion: false, showGreeting: false)
            } else if timer.theme == .webSling {
                WebSlingStill(seed: timer.activeWebSlingSeed, look: timer.webSlingLook ?? .init())
            } else if timer.theme == .hwvh {
                HWvHStill(track: timer.hwvhTrack, seed: timer.activeHWvHSeed)
            } else {
                TimerStill(key: StillKey(timer))
            }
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

    nonisolated static let looks: [Theme] = [.clockBalloonValley, .fuseDragon, .clockNebula, .clockCoralGarden]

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
        if [.dusk, .blocks, .snow, .confetti, .ocean, .launch].contains(theme) {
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

    @State private var filter: LookCategory?
    private var themes: [Theme] {
        Theme.allCases.filter { filter == nil || LookCategory.category(for: $0) == filter || (filter == .worlds && $0.isAutoplay) }
    }

    private var categories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(LookCategory.allCases.filter { $0 != .random && !$0.first.isAutoplay }) { category in
                    let selected = category == filter
                    Button {
                        filter = selected ? nil : category
                    } label: {
                        Label(category.title(for: timer.kind), systemImage: selected ? "xmark.circle.fill" : category.first.icon)
                            .font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 9)
                            .background(selected ? Color.mint : Color.secondary.opacity(0.14), in: Capsule())
                            .foregroundStyle(selected ? Color.black : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(.horizontal, 16)
        }.padding(.vertical, 6)
    }

    private func example(_ theme: Theme) -> Countdown {
        var value = timer
        value.theme = theme
        return value
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                categories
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
                .id(filter)
                }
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
