import AVFoundation
import CoreTransferable
import ImageIO
import UniformTypeIdentifiers
import os

extension BackgroundMedia {
    // File paths always derive from generated IDs and known extensions.
    var directory: URL {
        URL.applicationSupportDirectory
            .appending(path: "Timer backgrounds", directoryHint: .isDirectory)
            .appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    var poster: URL { directory.appending(path: "poster.jpg") }
    var movie: URL { directory.appending(path: "loop.\(format.rawValue)") }

    func removeFiles() {
        try? FileManager.default.removeItem(at: directory)
    }

    static func thumbnail(_ url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Keep imported files owned by the draft until the user saves. This also
/// cleans up superseded selections, interrupted transfers and cancelled edits.
final class ImportedBackground: Transferable, Sendable {
    let media: BackgroundMedia
    private let saved = OSAllocatedUnfairLock(initialState: false)

    private init(media: BackgroundMedia) { self.media = media }
    func keep() { saved.withLock { $0 = true } }
    deinit {
        if !saved.withLock({ $0 }) { media.removeFiles() }
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { file in
            try await load(file.file, video: true)
        }
        FileRepresentation(importedContentType: .image) { file in
            try await load(file.file, video: false)
        }
    }

    // The caller must finish copying a provider's temporary file before its
    // FileRepresentation callback returns. Never materialize movies in Data.
    static func load(_ url: URL, video: Bool? = nil) async throws -> ImportedBackground {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let info = try url.resourceValues(forKeys: [.contentTypeKey, .isRegularFileKey, .isSymbolicLinkKey])
        guard url.isFileURL, info.isRegularFile == true, info.isSymbolicLink != true else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        let isVideo = video ?? (info.contentType?.conforms(to: .movie) == true)
        let format: BackgroundMedia.Format
        if isVideo {
            switch url.pathExtension.lowercased() {
            case "mp4": format = .mp4
            case "m4v": format = .m4v
            default: format = .mov
            }
        } else {
            format = .photo
        }
        try Task.checkCancellation()
        let draft = BackgroundMedia(id: UUID(), format: format, loopSeconds: 0)
        var folder = draft.directory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            var attributes = URLResourceValues()
            attributes.isExcludedFromBackup = true
            try folder.setResourceValues(attributes)
            let frame: CGImage
            var duration: Double = 0
            if isVideo {
                try FileManager.default.copyItem(at: url, to: draft.movie)
                try Task.checkCancellation()
                let asset = AVURLAsset(url: draft.movie)
                let (playable, protected, length) = try await asset.load(.isPlayable, .hasProtectedContent, .duration)
                guard playable, !protected, length.seconds.isFinite, length.seconds > 0,
                      try await !asset.loadTracks(withMediaType: .video).isEmpty else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                duration = length.seconds
                let generator = AVAssetImageGenerator(asset: asset)
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 2560, height: 2560)
                frame = try await generator.image(at: .zero).image
            } else {
                guard let image = BackgroundMedia.thumbnail(url, maxPixels: 4096) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                frame = image
            }
            try Task.checkCancellation()
            guard let writer = CGImageDestinationCreateWithURL(draft.poster as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileWriteUnknown) }
            // Decode orientation and write pixels only. Do not carry a photo's
            // original location, file name or camera metadata into the poster.
            CGImageDestinationAddImage(writer, frame, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
            guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
            return ImportedBackground(media: BackgroundMedia(id: draft.id, format: format, loopSeconds: duration))
        } catch {
            draft.removeFiles()
            throw error
        }
    }
}

extension Library {
    /// Remove a replaced or deleted background only after updating the
    /// library, never while someone is still choosing a replacement.
    func saveOnPhone(_ timer: Countdown) {
        let old = timers.first { $0.id == timer.id }?.backgroundMedia
        save(timer)
        removeIfUnused(old)
    }

    func removeOnPhone(_ id: UUID) {
        let old = timers.first { $0.id == id }?.backgroundMedia
        remove(id)
        removeIfUnused(old)
    }

    private func removeIfUnused(_ media: BackgroundMedia?) {
        guard let media, !timers.contains(where: { $0.backgroundMedia?.id == media.id }) else { return }
        media.removeFiles()
    }
}
