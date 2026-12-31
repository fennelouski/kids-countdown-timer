#if os(tvOS)
import AVKit
import SwiftUI

/// The inline tile and the system window play the same low-rate video.
/// A new frame is sampled from the real deadline, never a second countdown.
@MainActor
final class CountdownPicture: NSObject, ObservableObject, @MainActor AVPictureInPictureControllerDelegate,
                              @MainActor AVPictureInPictureSampleBufferPlaybackDelegate {
    static var supported: Bool { AVPictureInPictureController.isPictureInPictureSupported() }
    @Published private(set) var possible = false
    @Published private(set) var active = false
    private var starting = false
    private var inline = false
    private var player: AVPictureInPictureController?
    private var observations: [NSKeyValueObservation] = []
    private var pumping: Task<Void, Never>?
    private var timer: Countdown?
    private var togglePause: (() -> Void)?
    private var previousAudio: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    let display = AVSampleBufferDisplayLayer()

    func update(_ value: Countdown, togglePause: @escaping () -> Void) {
        if timer?.id != value.id || timer?.beganAt != value.beganAt && !value.isPaused && timer?.isPaused != true {
            stop()
        }
        timer = value
        self.togglePause = togglePause
        guard player != nil else { return }
        player?.invalidatePlaybackState()
        scheduleFrames()
    }

    func attach() {
        guard Self.supported else { return }
        inline = true
        if player == nil {
            let source = AVPictureInPictureController.ContentSource(sampleBufferDisplayLayer: display,
                                                                   playbackDelegate: self)
            let pip = AVPictureInPictureController(contentSource: source)
            pip.requiresLinearPlayback = true
            pip.delegate = self
            player = pip
            // tvOS exposes other apps' sessions through canStopPictureInPicture.
            // Only offer to start if the system window is free.
            observations = [\AVPictureInPictureController.isPictureInPicturePossible, \.canStopPictureInPicture].map { key in
                pip.observe(key, options: [.initial, .new]) { [weak self] _, _ in
                    Task { @MainActor [weak self] in
                        guard let self, let player = self.player else { return }
                        self.possible = player.isPictureInPicturePossible && !player.canStopPictureInPicture
                    }
                }
            }
        }
        scheduleFrames()
    }

    func detach() {
        inline = false
        if !active && !starting { stopFrames() }
    }

    func toggle() {
        guard let player, !starting else { return }
        if active && player.isPictureInPictureActive {
            player.stopPictureInPicture()
            return
        }
        guard player.isPictureInPicturePossible, !player.canStopPictureInPicture, let timer, !timer.sample(at: .now).done else { return }
        let audio = AVAudioSession.sharedInstance()
        previousAudio = (audio.category, audio.mode, audio.categoryOptions)
        do {
            try audio.setCategory(.playback, mode: .moviePlayback, options: .mixWithOthers)
            try audio.setActive(true)
            starting = true
            player.startPictureInPicture()
        } catch {
            restoreAudio()
        }
    }

    private func restoreAudio() {
        guard let (category, mode, options) = previousAudio else { return }
        previousAudio = nil
        let audio = AVAudioSession.sharedInstance()
        guard audio.category == .playback && audio.mode == .moviePlayback else { return }
        try? audio.setActive(false, options: .notifyOthersOnDeactivation)
        try? audio.setCategory(category, mode: mode, options: options)
    }

    func stop() {
        // On tvOS a stop sent to an idle controller can close another app's window.
        if active && player?.isPictureInPictureActive == true { player?.stopPictureInPicture() }
        stopFrames()
        restoreAudio()
        starting = false
        active = false
        togglePause = nil
        timer = nil
    }

    private func stopFrames() {
        pumping?.cancel()
        pumping = nil
        display.sampleBufferRenderer.flush()
    }

    private func scheduleFrames() {
        pumping?.cancel()
        guard inline || active || starting else { return }
        pumping = Task { [weak self] in
            while !Task.isCancelled {
                guard let delay = self?.draw() else { return }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
        }
    }

    private func draw() -> Double? {
        guard let timer else { return nil }
        let now = Date.now
        let sample = timer.sample(at: now)
        if sample.done { stop(); return nil }
        let renderer = display.sampleBufferRenderer
        if renderer.status == .failed { renderer.flush() }
        if renderer.isReadyForMoreMediaData, let buffer = Self.frame(timer: timer, at: now) {
            renderer.enqueue(buffer)
        }
        if timer.isPaused { return nil }
        return max(0.04, min(1, timer.dueAt.timeIntervalSince(now) - Double(sample.seconds - 1)))
    }

    static func frame(timer: Countdown, at now: Date) -> CMSampleBuffer? {
        let sample = timer.sample(at: now)
        let width = 640, height = 360
        var pixel: CVPixelBuffer?
        let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as [String: String]] as CFDictionary
        guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, attributes, &pixel) == kCVReturnSuccess,
              let pixel else { return nil }
        CVPixelBufferLockBaseAddress(pixel, [])
        defer { CVPixelBufferUnlockBaseAddress(pixel, []) }
        let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let canvas = CGContext(data: CVPixelBufferGetBaseAddress(pixel), width: width, height: height,
                                     bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixel),
                                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: flags) else { return nil }
        canvas.translateBy(x: 0, y: CGFloat(height))
        canvas.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(canvas)
        defer { UIGraphicsPopContext() }
        let tint = UIColor(timer.theme.colors.1)
        let colors = [UIColor(timer.theme.colors.0).cgColor, UIColor(red: 0.025, green: 0.04, blue: 0.11, alpha: 1).cgColor]
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) {
            canvas.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 640, y: 360), options: [])
        }
        func line(_ text: String, size: CGFloat, center: CGFloat, color: UIColor) {
            let font = UIFont.monospacedDigitSystemFont(ofSize: size, weight: .heavy)
            let initial = (text as NSString).size(withAttributes: [.font: font]).width
            let fitted = font.withSize(size * min(1, 584 / max(1, initial)))
            let attrs: [NSAttributedString.Key: Any] = [.font: fitted, .foregroundColor: color]
            let bounds = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: CGPoint(x: (640 - bounds.width) / 2, y: center - bounds.height / 2),
                                    withAttributes: attrs)
        }
        let date = timer.kind == .date
        let title = date ? Local.unit(sample.day, .day) : timer.isPaused ? tr("Paused") : timer.theme.title
        line(title, size: 47, center: 71, color: tint)
        let time = date ? [sample.hour, sample.minute, sample.second].map { Local.digits($0, 2) }
            .joined(separator: Local.clockSeparator) : sample.clock
        line(time, size: 170, center: 204, color: .white)
        if timer.showsProgressBar {
            canvas.setFillColor(tint.cgColor)
            canvas.fill(CGRect(x: 0, y: 348, width: 640 * sample.elapsed, height: 12))
        }

        var format: CMVideoFormatDescription?
        guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixel,
                                                           formatDescriptionOut: &format) == noErr, let format else { return nil }
        var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 1),
                                        presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
                                        decodeTimeStamp: .invalid)
        var buffer: CMSampleBuffer?
        guard CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: pixel, formatDescription: format,
                                                       sampleTiming: &timing, sampleBufferOut: &buffer) == noErr else { return nil }
        return buffer
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        guard starting && timer != nil else { controller.stopPictureInPicture(); return }
        starting = false
        active = true
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        active = false
        starting = false
        restoreAudio()
        if !inline { stopFrames() }
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        pictureInPictureControllerDidStopPictureInPicture(controller)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completion: @escaping (Bool) -> Void) {
        completion(timer != nil)
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {
        guard let timer, timer.kind == .duration, timer.isPaused == playing,
              !timer.sample(at: .now).done else { return }
        togglePause?()
    }

    func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        timer == nil ? .invalid : CMTimeRange(start: .zero, duration: .positiveInfinity)
    }

    func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool {
        timer?.isPaused ?? true
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize size: CMVideoDimensions) {}
    func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval interval: CMTime,
                                    completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
}

struct CountdownPictureTile: UIViewRepresentable {
    let picture: CountdownPicture

    final class Tile: UIView {
        var owner: CountdownPicture?
        override func layoutSubviews() {
            super.layoutSubviews()
            owner?.display.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Tile {
        let tile = Tile()
        tile.owner = picture
        tile.isUserInteractionEnabled = false
        tile.layer.addSublayer(picture.display)
        picture.attach()
        return tile
    }

    func updateUIView(_ view: Tile, context: Context) {}

    static func dismantleUIView(_ view: Tile, coordinator: ()) {
        guard let owner = view.owner, owner.display.superlayer === view.layer else { return }
        owner.detach()
        owner.display.removeFromSuperlayer()
        view.owner = nil
    }
}
#endif
