// Standalone macOS integration test against the production renderer.
// From the repository root:
// xcrun swiftc -O -o /tmp/verify-countdown-export Mac/Sources/DesktopVideoExporter.swift Mac/Tools/VerifyDesktopVideoExport.swift
// /tmp/verify-countdown-export /path/to/new/evidence-directory
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

@main
enum VerifyDesktopVideoExport {
    static let fps: Int32 = 30
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    static func main() async throws {
        let fm = FileManager.default
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        let red = directory.appendingPathComponent("test-red.png")
        let blue = directory.appendingPathComponent("test-blue.png")
        try plate(red, color: CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), size: (700, 1100))
        try plate(blue, color: CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1), size: (1200, 700))

        var template = DesktopVideoRequest(title: "Export integration test", durationSeconds: 2,
                                           imageURLs: [red, blue], transition: "crossfade",
                                           secondsPerSlide: 2, clockScale: 8)
        let fade = directory.appendingPathComponent("crossfade.mp4")
        let slide = directory.appendingPathComponent("slide.mp4")
        let cut = directory.appendingPathComponent("cut.mp4")
        let blank = directory.appendingPathComponent("neutral.mp4")
        try await DesktopVideoExporter.export(template, to: fade)
        template.transition = "slide"
        try await DesktopVideoExporter.export(template, to: slide)
        template.transition = "none"
        try await DesktopVideoExporter.export(template, to: cut)
        template.imageURLs = []
        template.durationSeconds = 1
        try await DesktopVideoExporter.export(template, to: blank)

        let (before, middle, after) = try await frames(fade, seconds: 3)
        let r = try pixel(before, x: 200, y: 100)
        let blend = try pixel(middle, x: 200, y: 100)
        let b = try pixel(after, x: 200, y: 100)
        try require(r[0] > 140 && r[2] < 25, "red first, got \(r)")
        try require(blend[0] > 55 && blend[2] > 55, "red and blue blended, got \(blend)")
        try require(b[0] < 25 && b[2] > 140, "blue after transition, got \(b)")
        try png(before, directory.appendingPathComponent("opening.png"))
        try png(after, directory.appendingPathComponent("zero.png"))
        let (opening, zero) = (try recognized(before), try recognized(after))
        try require(opening.filter { !$0.isWhitespace }.contains("0:02"), "all 8× opening digits, got \(opening)")
        try require(zero.filter { !$0.isWhitespace }.contains("0:00"), "all 8× zero digits, got \(zero)")
        try png(middle, directory.appendingPathComponent("crossfade-mid.png"))

        let (_, slideMiddle, _) = try await frames(slide, seconds: 3)
        let slideLeft = try pixel(slideMiddle, x: 160, y: 100)
        let slideRight = try pixel(slideMiddle, x: 1_760, y: 100)
        try require(slideLeft[0] > 140 && slideRight[2] > 140 &&
                    slideLeft[2] < 25 && slideRight[0] < 25,
                    "spatial push showed red left and blue right, got \(slideLeft) / \(slideRight)")
        try png(slideMiddle, directory.appendingPathComponent("slide-mid.png"))

        let (_, cutMiddle, cutAfter) = try await frames(cut, seconds: 3)
        let cutR = try pixel(cutMiddle, x: 200, y: 100)
        let cutB = try pixel(cutAfter, x: 200, y: 100)
        try require(cutR[0] > 140 && cutR[2] < 25 && cutB[2] > 140 && cutB[0] < 25,
                    "hard cut held red until slide boundary: \(cutR) / \(cutB)")
        let (blankFirst, _, _) = try await frames(blank, seconds: 2)
        let navy = try pixel(blankFirst, x: 200, y: 100)
        try require(navy[0] < navy[1] && navy[1] < navy[2] && navy[2] < 45, "no-photo navy, got \(navy)")

        let preserved = directory.appendingPathComponent("existing.mp4")
        let sentinel = Data("unchanged".utf8)
        try sentinel.write(to: preserved)
        template.durationSeconds = 120
        let cancelledRequest = template
        let task = Task { try await DesktopVideoExporter.export(cancelledRequest, to: preserved) }
        try await Task.sleep(for: .milliseconds(60))
        task.cancel()
        do {
            try await task.value
            throw Failure.assertion("cancelled export completed")
        } catch is CancellationError {}
        try require(try Data(contentsOf: preserved) == sentinel, "cancel must preserve existing destination")

        template.durationSeconds = 1
        try await DesktopVideoExporter.export(template, to: preserved)
        _ = try await frames(preserved, seconds: 2)
        let changed = Data("external edit".utf8)
        do {
            try await DesktopVideoExporter.export(template, to: preserved) { progress in
                if progress == 0 { try? changed.write(to: preserved, options: .atomic) }
            }
            throw Failure.assertion("export overwrote an externally changed destination")
        } catch DesktopVideoExporter.ExportError.fileExists {}
        try require(try Data(contentsOf: preserved) == changed, "externally changed destination remains untouched")

        print("PASS: H.264 MP4 at 1920×1080/30 fps; exact duration including one second of zero, all 8× digits; decoded crossfade/slide/cut; neutral fallback; cancellation preserved file; replacement succeeded; replaced-file race guarded.")
    }

    enum Failure: Error { case assertion(String) }
    static func require(_ condition: Bool, _ note: String) throws {
        guard condition else { throw Failure.assertion(note) }
    }

    static func plate(_ url: URL, color: CGColor, size: (Int, Int)) throws {
        let context = CGContext(data: nil, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: 0,
                                space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.setFillColor(color)
        context.fill(CGRect(x: 0, y: 0, width: size.0, height: size.1))
        try png(context.makeImage()!, url)
    }

    static func png(_ image: CGImage, _ url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw Failure.assertion("could not create PNG") }
        CGImageDestinationAddImage(destination, image, nil)
        try require(CGImageDestinationFinalize(destination), "could not write PNG")
    }

    static func frames(_ url: URL, seconds: Int) async throws -> (CGImage, CGImage, CGImage) {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        try require(abs(duration.seconds - Double(seconds)) < 0.01, "duration got \(duration.seconds)")
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw Failure.assertion("no video track") }
        let size = try await track.load(.naturalSize)
        let rate = try await track.load(.nominalFrameRate)
        let formats = try await track.load(.formatDescriptions)
        try require(size.width == 1_920 && size.height == 1_080 && rate == 30, "size or frame rate mismatched")
        try require(formats.first.map(CMFormatDescriptionGetMediaSubType) == kCMVideoCodecType_H264, "not H264")
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let first = try await generator.image(at: .zero).image
        let mid = try await generator.image(at: CMTime(value: 49, timescale: fps)).image
        let end = try await generator.image(at: CMTime(value: Int64(seconds) * Int64(fps) - 2, timescale: fps)).image
        return (first, mid, end)
    }

    static func pixel(_ image: CGImage, x: Int, y: Int) throws -> [UInt8] {
        guard let crop = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)) else { throw Failure.assertion("crop") }
        var bytes = [UInt8](repeating: 0, count: 4)
        let valid = bytes.withUnsafeMutableBytes { memory in
            guard let context = CGContext(data: memory.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                          space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        try require(valid, "pixel codec")
        return bytes
    }

    static func recognized(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }
}
