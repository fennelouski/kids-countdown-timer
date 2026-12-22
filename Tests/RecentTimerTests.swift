import XCTest
@testable import KidsCountdown

final class RecentTimerTests: XCTestCase {
    func testShelfOrderRemovalBackfillAndLinks() throws {
        let entries = (0...6).map {
            RecentTimer(id: UUID(), title: "Timer \($0)", detail: "10 min", symbol: "timer", theme: "Valley")
        }
        let first = RecentTimer.latest(entries, previous: [], opening: nil)
        XCTAssertEqual(first, Array(entries.prefix(5)))
        let reordered = RecentTimer.latest(entries, previous: first.map(\.id), opening: entries[6].id)
        XCTAssertEqual(reordered, [entries[6]] + Array(entries.prefix(4)))
        let removed = RecentTimer.latest(Array(entries.dropLast()), previous: reordered.map(\.id), opening: entries[3].id)
        XCTAssertEqual(removed, [3, 0, 1, 2, 4].map { entries[$0] })
        XCTAssertTrue(RecentTimer.latest([], previous: removed.map(\.id), opening: nil).isEmpty)
        for timer in entries {
            XCTAssertEqual(RecentTimer.destination(timer.url), timer.id)
            XCTAssertNil(RecentTimer.destination(timer.url.appendingPathComponent("extra")))
        }
        XCTAssertNil(RecentTimer.destination(try XCTUnwrap(URL(string: "kidscountdowntimer://timer/no"))))
        let data = try JSONEncoder().encode(removed)
        XCTAssertEqual(try JSONDecoder().decode([RecentTimer].self, from: data), removed)
    }
}

import SwiftUI
import SceneKit

extension RecentTimerTests {
    // Artwork generation only. Export the JPEG attachments into Shelf/Artwork.
    @MainActor func testExportShelfArtwork() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["EXPORT_SHELF_ARTWORK"] == "1")
        let size = CGSize(width: 1920, height: 1080)
        let now = Date(timeIntervalSinceReferenceDate: 0)
        for theme in Theme.allCases where theme != .goodnight {
            let scenes = theme == .coaster ? RideBackdrop.choices : [RideBackdrop(rawValue: "sandstone")]
            for scene in scenes {
                for kind in Kind.allCases where kind == .duration || theme.calendarArt != nil {
                    var ride = RideAppearance(seed: 992)
                    ride.backdrop = scene
                    var timer = Countdown(title: "", theme: theme, kind: kind, minutes: 3, beganAt: now,
                                          dueAt: now.addingTimeInterval(180), ride: ride)
                    timer.fuseSeed = 912
                    timer.fuseMaterial = .honey
                    let key = StillKey(timer)
                    let image: UIImage
                    if let style = key.dateIllustration {
                        let scene = CalendarScene(style: style, animate: false, thumbnail: true)
                            .frame(width: size.width, height: size.height)
                        let renderer = ImageRenderer(content: scene)
                        renderer.isOpaque = true
                        image = try XCTUnwrap(renderer.uiImage)
                    } else if theme == .webSling {
                        let world = WebSlingScene()
                        await world.show(seed: 42, look: .init(), animate: false)
                        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
                        renderer.scene = world.scene
                        renderer.pointOfView = world.camera
                        image = renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling2X)
                    } else {
                        let store = StillStore(width: 1920, height: 1080)
                        let frame = await store.image(for: key)
                        image = UIImage(cgImage: try XCTUnwrap(frame, theme.rawValue))
                    }
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    format.opaque = true
                    let data = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.87) { _ in
                        image.draw(in: CGRect(origin: .zero, size: size))
                    }
                    let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.jpeg")
                    attachment.name = timer.shelfArtwork
                    attachment.lifetime = .keepAlways
                    add(attachment)
                    print("Shelf artwork", timer.shelfArtwork, data.count)
                }
            }
        }
    }
}

extension RecentTimerTests {
    @MainActor func testEmbeddedCarouselAndEveryPreview() throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let bundle = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("RecentTimers.appex")))
        XCTAssertNil(RecentTimer.carousel([], in: bundle))
        var checked = Set<String>()
        for theme in Theme.allCases {
            for style in theme == .coaster ? RideBackdrop.choices : [RideBackdrop(rawValue: "sandstone")] {
                for kind in Kind.allCases {
                    var ride = RideAppearance()
                    ride.backdrop = style
                    let timer = Countdown(title: "Test", theme: theme, kind: kind, minutes: 5, beganAt: .now,
                                          dueAt: .now.addingTimeInterval(300), ride: ride)
                    let name = timer.shelfArtwork
                    if !checked.insert(name).inserted { continue }
                    let recent = RecentTimer(id: timer.id, title: timer.title, detail: "5 min", symbol: theme.icon,
                                             theme: theme.title, artwork: name)
                    let item = try XCTUnwrap(RecentTimer.carousel([recent], in: bundle)?.items.first)
                    XCTAssertEqual(item.title, timer.title)
                    XCTAssertTrue(item.contextTitle?.contains("5 min") == true)
                    XCTAssertEqual(item.playAction?.url, recent.url)
                    XCTAssertEqual(item.displayAction?.url, recent.detailsURL)
                    XCTAssertEqual(RecentTimer.destination(recent.detailsURL), timer.id)
                    let image = try XCTUnwrap(item.imageURL(for: .screenScale1x))
                    XCTAssertEqual(image, item.imageURL(for: .screenScale2x))
                    XCTAssertEqual(image.lastPathComponent, name + ".jpg")
                    XCTAssertTrue(image.path.hasPrefix(bundle.bundleURL.path))
                    try autoreleasepool {
                        let decoded = try XCTUnwrap(UIImage(contentsOfFile: image.path)?.preparingForDisplay())
                        XCTAssertEqual(decoded.size, CGSize(width: 1920, height: 1080), name)
                    }
                }
            }
        }
        XCTAssertEqual(checked.count, bundle.urls(forResourcesWithExtension: "jpg", subdirectory: "Artwork")?.count)
        let legacy = RecentTimer(id: UUID(), title: "Older timer", detail: "5 min", symbol: "timer", theme: "Valley")
        XCTAssertNotNil(RecentTimer.carousel([legacy], in: bundle)?.items.first?.imageURL(for: .screenScale2x))
    }
}
