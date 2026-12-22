import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum PhotoTransition: String, Codable, CaseIterable, Identifiable {
    case none, crossfade, slide
    var id: Self { self }
    var name: String {
        switch self {
        case .none: tr("Cut")
        case .crossfade: tr("Crossfade")
        case .slide: tr("Slide left")
        }
    }
}

struct CountdownPhoto: Identifiable, Codable, Equatable {
    let id: UUID
    let name: String

    func url(in directory: URL) -> URL {
        directory.appendingPathComponent(id.uuidString).appendingPathExtension("jpg")
    }
}

struct PhotoSlides: Codable, Equatable {
    static let maximumPhotos = 24
    static let transitionSeconds = 0.75
    var photos: [CountdownPhoto] = []
    var transition = PhotoTransition.crossfade
    var secondsPerSlide: Double = 8

    struct Frame: Equatable {
        var current: Int
        var next: Int
        var progress: Double
    }

    func frame(at seconds: TimeInterval, reduceMotion: Bool = false) -> Frame? {
        guard !photos.isEmpty, seconds.isFinite else { return nil }
        let span = max(2, secondsPerSlide.isFinite ? secondsPerSlide : 8)
        let total = span * Double(photos.count)
        let cycle = max(0, seconds).truncatingRemainder(dividingBy: total)
        let current = min(photos.count - 1, Int(cycle / span))
        let next = (current + 1) % photos.count
        let part = cycle - Double(current) * span
        let fraction = transition == .none || reduceMotion || next == current
            ? 0 : max(0, min(1, (part - span + Self.transitionSeconds) / Self.transitionSeconds))
        return Frame(current: current, next: next, progress: fraction)
    }
}

@MainActor @Observable
final class DesktopPhotos {
    private static let key = "desktop-photo-sequences-v1"
    private let defaults: UserDefaults
    private let images: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 4
        return cache
    }()
    let directory: URL
    private(set) var sequences: [UUID: PhotoSlides]

    init(defaults: UserDefaults, directory: URL? = nil) {
        self.defaults = defaults
        self.directory = directory ?? URL.applicationSupportDirectory
            .appendingPathComponent("Kids Countdown Timer", isDirectory: true)
            .appendingPathComponent("Photo slides", isDirectory: true)
        self.sequences = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([UUID: PhotoSlides].self, from: $0) } ?? [:]
    }

    func sequence(for timer: UUID?) -> PhotoSlides {
        timer.flatMap { sequences[$0] } ?? PhotoSlides()
    }

    func set(_ sequence: PhotoSlides, for timer: UUID) {
        let retired = sequences[timer]?.photos ?? []
        if sequence.photos.isEmpty { sequences.removeValue(forKey: timer) }
        else { sequences[timer] = sequence }
        if let encoded = try? JSONEncoder().encode(sequences) { defaults.set(encoded, forKey: Self.key) }
        deleteUnreferenced(retired)
    }

    func image(_ photo: CountdownPhoto) -> NSImage? {
        let key = photo.id.uuidString as NSString
        if let value = images.object(forKey: key) { return value }
        guard let value = NSImage(contentsOf: photo.url(in: directory)) else { return nil }
        images.setObject(value, forKey: key)
        return value
    }

    func deleteUnreferenced(_ photos: [CountdownPhoto]) {
        guard !photos.isEmpty else { return }
        let retained = Set(sequences.values.flatMap { $0.photos.map(\.id) })
        for photo in photos where !retained.contains(photo.id) {
            images.removeObject(forKey: photo.id.uuidString as NSString)
            try? FileManager.default.removeItem(at: photo.url(in: directory))
        }
    }
}

enum PhotoImportFailure: LocalizedError {
    case unreadable(String)
    var errorDescription: String? {
        switch self {
        case .unreadable(let name): tr("Choose a readable image under 50 MB.") + "\n\u{2068}" + name + "\u{2069}"
        }
    }
}

/// Runs away from the main actor; grants exist only while each selected local file is read.
enum DesktopPhotoImport {
    static func copy(from sourceURL: URL, into directory: URL) throws -> CountdownPhoto {
        let granted = sourceURL.startAccessingSecurityScopedResource()
        defer { if granted { sourceURL.stopAccessingSecurityScopedResource() } }
        let name = String(sourceURL.deletingPathExtension().lastPathComponent.prefix(80))
        let properties = try? sourceURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard properties?.isRegularFile == true, (properties?.fileSize ?? Int.max) <= 50_000_000,
              let source = CGImageSourceCreateWithURL(sourceURL as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 4096,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { throw PhotoImportFailure.unreadable(name) }

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let photo = CountdownPhoto(id: UUID(), name: name)
        let bytes = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(bytes, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw PhotoImportFailure.unreadable(name)
        }
        CGImageDestinationAddImage(writer, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(writer) else { throw PhotoImportFailure.unreadable(name) }
        // No original paths, raw originals, EXIF/GPS, or security bookmarks are saved.
        try (bytes as Data).write(to: photo.url(in: directory), options: .atomic)
        return photo
    }
}

struct DesktopSlides: View {
    let sequence: PhotoSlides
    let photos: DesktopPhotos
    let seconds: TimeInterval
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { region in
            if let frame = sequence.frame(at: seconds, reduceMotion: reduceMotion),
               let current = photos.image(sequence.photos[frame.current]) {
                let w = region.size.width
                let h = region.size.height
                let p = frame.progress
                let sliding = sequence.transition == .slide && p > 0
                ZStack {
                    bounded(current, width: w, height: h)
                        .offset(x: sliding ? -w * p : 0)
                    if p > 0, let next = photos.image(sequence.photos[frame.next]) {
                        bounded(next, width: w, height: h)
                            .offset(x: sliding ? w * (1 - p) : 0)
                            .opacity(sliding ? 1 : p)
                    }
                }
                .clipped()
                .accessibilityHidden(true)
            }
        }
    }

    private func bounded(_ image: NSImage, width: CGFloat, height: CGFloat) -> some View {
        Image(nsImage: image).resizable().scaledToFill()
            .frame(width: width, height: height).clipped()
    }
}
