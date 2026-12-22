import AVFoundation
import CoreGraphics
import CoreText
import CoreVideo
import Foundation
import ImageIO

struct DesktopVideoRequest: Sendable {
    var title: String
    var durationSeconds: Int
    var imageURLs: [URL]
    /// "none", "crossfade", or "slide".
    var transition: String
    var secondsPerSlide: Double
    var clockScale: Double
    // A long export keeps the language and numbering system it began with.
    var locale: Locale = .current

    func clockText(remaining: Int) -> String {
        func digits(_ number: Int, _ width: Int) -> String {
            number.formatted(.number.locale(locale).grouping(.never).precision(.integerLength(width...)))
        }
        let hours = remaining / 3_600
        let minutes = (remaining / 60) % 60
        let seconds = remaining % 60
        return (hours > 0 ? digits(hours, 1) + ":" + digits(minutes, 2) : digits(minutes, 1))
            + ":" + digits(seconds, 2)
    }
}

enum DesktopVideoExporter {
    enum ExportError: LocalizedError {
        case invalidSettings, imageUnreadable(String), unavailable, stalled, encoding, fileExists
        var errorDescription: String? {
            switch self {
            case .invalidSettings: return String(localized: "Choose a shorter segment.")
            case .imageUnreadable(let filename):
                return String(localized: "Couldn’t open this photo or video.") + "\n\u{2068}" + filename + "\u{2069}"
            case .unavailable, .stalled, .encoding:
                return String(localized: "Couldn’t export the video.")
            case .fileExists: return String(localized: "The file changed. Choose the destination again.")
            }
        }
    }

    /// A countdown of N seconds produces N seconds of countdown plus one second at zero.
    /// The renderer holds at most two downsampled slides and writes frames incrementally.
    static func export(_ request: DesktopVideoRequest, to destination: URL,
                       progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let worker = Task.detached(priority: .userInitiated) {
            try await render(request, destination: destination, progress: progress)
        }
        try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private static let fps: Int32 = 30
    private static let width = 1_920
    private static let height = 1_080
    private static let canvas = CGRect(x: 0, y: 0, width: width, height: height)
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    private static func render(_ request: DesktopVideoRequest, destination: URL,
                               progress: @escaping @Sendable (Double) -> Void) async throws {
        guard (1...59_999_940).contains(request.durationSeconds),
              request.secondsPerSlide.isFinite, request.secondsPerSlide > 0,
              request.clockScale.isFinite, request.clockScale > 0,
              let transition = Transition(rawValue: request.transition), destination.isFileURL else {
            throw ExportError.invalidSettings
        }
        try Task.checkCancellation()
        let fm = FileManager.default
        let scoped = destination.startAccessingSecurityScopedResource()
        defer { if scoped { destination.stopAccessingSecurityScopedResource() } }
        let existingDestination = fm.fileExists(atPath: destination.path)
        let initialRevision = existingDestination ? try DestinationRevision(destination, fm) : nil
        let scratch = (try? fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                   appropriateFor: destination, create: true)) ??
            fm.temporaryDirectory.appendingPathComponent("CountdownExport-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: scratch) }

        // Preflight formats before committing to an export; decode only current/next slide later.
        for url in request.imageURLs {
            try Task.checkCancellation()
            let open = url.startAccessingSecurityScopedResource()
            defer { if open { url.stopAccessingSecurityScopedResource() } }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                  CGImageSourceGetCount(source) > 0 else { throw ExportError.imageUnreadable(url.lastPathComponent) }
        }
        let output = scratch.appendingPathComponent("countdown.mp4")
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = true
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 5_000_000,
                AVVideoExpectedSourceFrameRateKey: Int(fps),
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ])
        input.expectsMediaDataInRealTime = false
        let pixels = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ])
        guard writer.canAdd(input) else { throw ExportError.unavailable }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? ExportError.unavailable }
        writer.startSession(atSourceTime: .zero)
        defer { if writer.status == .writing { writer.cancelWriting() } }
        guard let pool = pixels.pixelBufferPool else { throw ExportError.unavailable }

        let frameCount = (request.durationSeconds + 1) * Int(fps)
        let painter = Painter(request: request, transition: transition)
        progress(0)
        let clock = ContinuousClock()
        for index in 0..<frameCount {
            let waitStart = clock.now
            while !input.isReadyForMoreMediaData {
                try Task.checkCancellation()
                guard writer.status == .writing else { throw writer.error ?? ExportError.encoding }
                guard clock.now - waitStart < .seconds(20) else { throw ExportError.stalled }
                try await Task.sleep(for: .milliseconds(5))
            }
            try Task.checkCancellation()
            try autoreleasepool {
                var storage: CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &storage) == kCVReturnSuccess,
                      let pixel = storage else { throw ExportError.encoding }
                let remaining = max(0, request.durationSeconds - index / Int(fps))
                let elapsed = Double(index) / Double(fps)
                try painter.draw(pixel, elapsed: elapsed, remaining: remaining)
                guard pixels.append(pixel, withPresentationTime: CMTime(value: Int64(index), timescale: fps)) else {
                    throw writer.error ?? ExportError.encoding
                }
            }
            if index % Int(fps) == 0 { progress(Double(index) / Double(frameCount)) }
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: Int64(frameCount), timescale: fps))
        await writer.finishWriting()
        try Task.checkCancellation()
        guard writer.status == .completed else { throw writer.error ?? ExportError.encoding }

        // Keep existing video intact until the replacement is finished; a fresh
        // destination is never overwritten if another process created it first.
        if let initialRevision {
            guard let current = try? DestinationRevision(destination, fm), current == initialRevision else {
                throw ExportError.fileExists
            }
            _ = try fm.replaceItemAt(destination, withItemAt: output, backupItemName: nil, options: [])
        } else {
            guard !fm.fileExists(atPath: destination.path) else { throw ExportError.fileExists }
            try fm.moveItem(at: output, to: destination)
        }
        progress(1)
    }

    private struct DestinationRevision: Equatable {
        let volume: NSNumber
        let fileID: NSNumber
        let modified: Date
        let size: NSNumber

        init(_ url: URL, _ manager: FileManager) throws {
            let attributes = try manager.attributesOfItem(atPath: url.path)
            guard let volume = attributes[.systemNumber] as? NSNumber,
                  let fileID = attributes[.systemFileNumber] as? NSNumber,
                  let modified = attributes[.modificationDate] as? Date,
                  let size = attributes[.size] as? NSNumber else { throw ExportError.fileExists }
            self.volume = volume
            self.fileID = fileID
            self.modified = modified
            self.size = size
        }
    }

    private enum Transition: String { case none, crossfade, slide }

    private final class Painter {
        let request: DesktopVideoRequest
        let transition: Transition
        var slides: [Int: CGImage] = [:]
        var clockCache: (Int, CTLine)?
        let title: CTLine?

        init(request: DesktopVideoRequest, transition: Transition) {
            self.request = request
            self.transition = transition
            let normalized = request.title.trimmingCharacters(in: .whitespacesAndNewlines)
            title = normalized.isEmpty ? nil : Self.line(normalized, size: 54, locale: request.locale, bold: false)
        }

        private static func line(_ string: String, size: CGFloat, locale: Locale, bold: Bool = true) -> CTLine {
            let language = locale.identifier(.bcp47) as CFString
            let system = CTFontCreateUIFontForLanguage(bold ? .emphasizedSystem : .system, size, language)
                ?? CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil)
            let font: CTFont
            if bold {
                let base = CTFontCopyFontDescriptor(system)
                // Tabular numerals retain equal widths without using a code font's slashed zero.
                let tabular = CTFontDescriptorCreateCopyWithAttributes(base, [
                    kCTFontFeatureSettingsAttribute as String: [[
                        kCTFontFeatureTypeIdentifierKey as String: kNumberSpacingType,
                        kCTFontFeatureSelectorIdentifierKey as String: kMonospacedNumbersSelector
                    ]]
                ] as CFDictionary)
                font = CTFontCreateWithFontDescriptor(tabular, size, nil)
            } else {
                font = system
            }
            var attributes: [String: Any] = [
                kCTLanguageAttributeName as String: language,
                kCTFontAttributeName as String: font,
                kCTForegroundColorAttributeName as String: CGColor(gray: 1, alpha: 1)
            ]
            if bold {
                // Keep clock fields in hours-to-seconds order even with Arabic
                // or Persian digits. Titles retain natural bidirectional shaping.
                attributes[kCTWritingDirectionAttributeName as String] = [Int(CTWritingDirection.leftToRight.rawValue) | kCTWritingDirectionOverride]
            }
            let attributed = CFAttributedStringCreate(nil, string as CFString, attributes as CFDictionary)!
            return CTLineCreateWithAttributedString(attributed)
        }

        private func clock(_ remaining: Int) -> CTLine {
            if let cache = clockCache, cache.0 == remaining { return cache.1 }
            let line = Self.line(request.clockText(remaining: remaining), size: 150, locale: request.locale)
            clockCache = (remaining, line)
            return line
        }

        private func slide(_ index: Int) throws -> CGImage {
            if let cached = slides[index] { return cached }
            let url = request.imageURLs[index]
            let open = url.startAccessingSecurityScopedResource()
            defer { if open { url.stopAccessingSecurityScopedResource() } }
            guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: width * 2
                  ] as CFDictionary) else { throw ExportError.imageUnreadable(url.lastPathComponent) }
            slides[index] = image
            return image
        }

        private func drawSlide(_ slide: CGImage, in context: CGContext, offset: CGFloat = 0, alpha: CGFloat = 1) {
            // Clip each moving image to its translated tile, so overscan from
            // aspect-fill never overlaps the adjacent tile during a slide.
            let tile = canvas.offsetBy(dx: offset, dy: 0)
            let scale = max(tile.width / CGFloat(slide.width), tile.height / CGFloat(slide.height))
            let w = CGFloat(slide.width) * scale, h = CGFloat(slide.height) * scale
            context.saveGState()
            context.clip(to: tile)
            context.setAlpha(alpha)
            context.interpolationQuality = .high
            context.draw(slide, in: CGRect(x: tile.midX - w / 2, y: tile.midY - h / 2, width: w, height: h))
            context.restoreGState()
        }

        private func drawText(_ line: CTLine, in context: CGContext, box: CGRect, requestedScale: CGFloat, shadow: Bool) {
            let natural = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            guard natural.width > 0, natural.height > 0 else { return }
            let scale = min(requestedScale, box.width / natural.width, box.height / natural.height)
            context.saveGState()
            if shadow { context.setShadow(offset: CGSize(width: 0, height: -4), blur: 14, color: CGColor(gray: 0, alpha: 0.85)) }
            context.translateBy(x: box.midX, y: box.midY)
            context.scaleBy(x: scale, y: scale)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -natural.midX, y: -natural.midY)
            CTLineDraw(line, context)
            context.restoreGState()
        }

        func draw(_ pixel: CVPixelBuffer, elapsed: Double, remaining: Int) throws {
            guard CVPixelBufferLockBaseAddress(pixel, []) == kCVReturnSuccess else { throw ExportError.encoding }
            defer { CVPixelBufferUnlockBaseAddress(pixel, []) }
            guard let address = CVPixelBufferGetBaseAddress(pixel),
                  let context = CGContext(data: address, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: CVPixelBufferGetBytesPerRow(pixel), space: colorSpace,
                    bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue) else {
                throw ExportError.encoding
            }
            context.setFillColor(CGColor(srgbRed: 0.025, green: 0.045, blue: 0.10, alpha: 1))
            context.fill(canvas)
            let count = request.imageURLs.count
            if count > 0 {
                let interval = max(0.1, request.secondsPerSlide)
                let position = elapsed / interval
                let index = Int(position.rounded(.down)) % count
                let next = (index + 1) % count
                let into = (position - position.rounded(.down)) * interval
                let fadeTime = min(0.75, interval / 2)
                let linear = max(0, min(1, (into - interval + fadeTime) / fadeTime))
                let blend = linear * linear * (3 - 2 * linear)
                // Evict before decoding, so peak residency is two slides.
                slides = slides.filter { $0.key == index || (blend > 0 && $0.key == next) }
                let current = try slide(index)
                if count > 1, transition != .none, blend > 0 {
                    let incoming = try slide(next)
                    switch transition {
                    case .none: drawSlide(current, in: context)
                    case .crossfade:
                        drawSlide(current, in: context)
                        drawSlide(incoming, in: context, alpha: blend)
                    case .slide:
                        drawSlide(current, in: context, offset: -canvas.width * blend)
                        drawSlide(incoming, in: context, offset: canvas.width * (1 - blend))
                    }
                } else {
                    drawSlide(current, in: context)
                }
                context.setFillColor(CGColor(gray: 0, alpha: 0.30))
                context.fill(canvas)
            }
            if let title {
                drawText(title, in: context, box: CGRect(x: 120, y: 860, width: 1_680, height: 120),
                         requestedScale: 1, shadow: true)
            }
            drawText(clock(remaining), in: context, box: CGRect(x: 116, y: 190, width: 1_688, height: 700),
                     requestedScale: request.clockScale, shadow: true)
        }
    }
}
