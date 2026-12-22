import AVFoundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The same display path is used in the editor, library, player and AirPlay
/// scene. Only the active player constructs a movie decoder.
struct BackdropPoster: View {
    let media: BackgroundMedia
    var maxPixels = 4096
    @State private var image: CGImage?

    var body: some View {
        GeometryReader { space in
            ZStack {
                Color.black
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable().scaledToFill()
                        .frame(width: space.size.width, height: space.size.height)
                        .clipped()
                }
            }
        }
        .task(id: media.id) {
            image = nil
            let url = media.poster
            let limit = maxPixels
            let result = await Task.detached(priority: .utility) {
                BackgroundMedia.thumbnail(url, maxPixels: limit)
            }.value
            guard !Task.isCancelled else { return }
            image = result
        }
        .accessibilityHidden(true)
    }
}

struct MediaBackdrop: View {
    let media: BackgroundMedia
    let timer: Countdown
    let done: Bool
    let preview: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            BackdropPoster(media: media)
            if media.isVideo, media.loopSeconds > 0, !preview, timer.animatesLandscape, !reduceMotion {
                LoopingMovie(media: media, beganAt: timer.beganAt,
                             stoppedAt: done ? timer.dueAt : timer.pausedAt,
                             active: phase == .active)
                    .id(media.id)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LoopingMovie: UIViewRepresentable {
    let media: BackgroundMedia
    let beganAt: Date
    let stoppedAt: Date?
    let active: Bool

    final class Surface: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        let queue = AVQueuePlayer()
        var loop: AVPlayerLooper?
        var lastStart: Date?
        var lastStop: Date?
        var lastActive = false

        func install(_ media: BackgroundMedia) {
            guard let display = layer as? AVPlayerLayer else { return }
            queue.isMuted = true
            // AirPlay already presents its own view with the clock on top.
            queue.allowsExternalPlayback = false
            display.videoGravity = .resizeAspectFill
            display.player = queue
            let item = AVPlayerItem(url: media.movie)
            let span = CMTime(seconds: media.loopSeconds, preferredTimescale: 60000)
            loop = AVPlayerLooper(player: queue, templateItem: item,
                                  timeRange: CMTimeRange(start: .zero, duration: span))
        }
    }

    func makeUIView(context: Context) -> Surface {
        let view = Surface()
        view.install(media)
        return view
    }

    func updateUIView(_ view: Surface, context: Context) {
        // TimelineView also ticks for the digits. Re-seeking every tick
        // would make video stutter. Resync only at real state transitions.
        guard view.lastStart != beganAt || view.lastStop != stoppedAt || view.lastActive != active else { return }
        view.lastStart = beganAt
        view.lastStop = stoppedAt
        view.lastActive = active
        guard active else { view.queue.pause(); return }
        let elapsed = max(0, (stoppedAt ?? Date()).timeIntervalSince(beganAt))
        let position = elapsed.truncatingRemainder(dividingBy: media.loopSeconds)
        let time = CMTime(seconds: position, preferredTimescale: 60000)
        view.queue.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
        if stoppedAt == nil { view.queue.play() }
        else { view.queue.pause() }
    }

    static func dismantleUIView(_ view: Surface, coordinator: ()) {
        view.queue.pause()
        view.loop?.disableLooping()
        view.queue.removeAllItems()
        (view.layer as? AVPlayerLayer)?.player = nil
    }
}

enum BackgroundSource: Equatable {
    case photos(PhotosPickerItem)
    case file(URL)

    func imported() async throws -> ImportedBackground {
        switch self {
        case .photos(let selection):
            guard let result = try await selection.loadTransferable(type: ImportedBackground.self)
            else { throw CocoaError(.fileReadCorruptFile) }
            return result
        case .file(let url):
            return try await ImportedBackground.load(url)
        }
    }
}

struct BackgroundChoices: View {
    @Binding var selection: BackgroundMedia?
    @Binding var pending: ImportedBackground?
    @Binding var request: BackgroundSource?
    @Binding var failed: Bool
    @State private var photo: PhotosPickerItem?
    @State private var showingFiles = false

    var body: some View {
        Section {
            if let media = selection {
                BackdropPoster(media: media, maxPixels: 1024)
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .overlay(alignment: .bottomTrailing) {
                        if media.isVideo {
                            Image(systemName: "video.fill")
                                .padding(10).background(.ultraThinMaterial, in: Circle()).padding(10)
                        }
                    }
                    .id(media.id)
                Button("Remove", systemImage: "minus.circle", role: .destructive) {
                    selection = nil
                    pending = nil
                }
                .accessibilityIdentifier("mobile-media-remove")
            }
            HStack {
                PhotosPicker(selection: $photo, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                }
                .accessibilityIdentifier("mobile-media-photos")
                Spacer()
                Button("Files", systemImage: "folder") { showingFiles = true }
                    .accessibilityIdentifier("mobile-media-files")
                if request != nil { ProgressView() }
            }
            .buttonStyle(.bordered)
        } header: {
            Text("Choose a photo or video")
        }
        .disabled(request != nil)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            request = .photos(item)
            photo = nil
        }
        .fileImporter(isPresented: $showingFiles, allowedContentTypes: [.image, .movie]) { result in
            switch result {
            case .success(let url): request = .file(url)
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled { failed = true }
            }
        }
    }
}
