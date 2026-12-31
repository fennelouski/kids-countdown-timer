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
                    } else if theme == .hwvh {
                        image = HWvHScene().poster(track: .loopDeLeap, size: size)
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

extension RecentTimerTests {
    func testPreviewCacheAcrossLaunches() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = PreviewCache(directory: directory, limit: 2)
        let timer = Countdown.duration(title: "Private name", minutes: 3, theme: .clockValley, now: .now)
        let key = StillKey(timer)
        let id = try XCTUnwrap(key.previewID)
        let store = StillStore(cache: cache)
        async let first = store.image(for: key)
        async let second = store.image(for: key)
        let (one, two) = await (first, second)
        let original = try XCTUnwrap(one)
        XCTAssertTrue(original === two)
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        let file = try XCTUnwrap(files.first)
        XCTAssertFalse(file.lastPathComponent.contains(timer.title))

        // A new instance has no memory entries and no renderer.
        let reloaded = await PreviewCache(directory: directory).image(id)
        XCTAssertEqual(reloaded?.width, original.width)
        XCTAssertEqual(reloaded?.height, original.height)

        try Data("truncated".utf8).write(to: file)
        let cold = PreviewCache(directory: directory, limit: 2)
        let miss = await cold.image(id)
        XCTAssertNil(miss)
        let repaired = await StillStore(cache: cold).image(for: key)
        XCTAssertNotNil(repaired)
        let restored = await PreviewCache(directory: directory).image(id)
        XCTAssertNotNil(restored)
        await cold.store(original, as: "second")
        await cold.store(original, as: "third")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).count, 2)
    }

    func testUpdatedIllustrationsHaveFreshDistinctPosters() throws {
        let now = Date(timeIntervalSinceReferenceDate: 123)
        let scenes = Theme.allCases.filter { $0.behindClockPlate?.supportsMotion == false }
        var keys = Set<String>()
        for theme in scenes {
            let timer = Countdown.duration(title: "", minutes: 5, theme: theme, now: now)
            let id = try XCTUnwrap(StillKey(timer).previewID)
            XCTAssertEqual(id, "\(theme.rawValue)-v2")
            XCTAssertTrue(keys.insert(id).inserted)
            XCTAssertEqual(id, StillKey(timer.toggledPause(at: now+1)).previewID)
        }
        XCTAssertEqual(keys.count, 12)
        let bedtime = Countdown.duration(title: "", minutes: 5, theme: .goodnight, now: now)
        XCTAssertEqual(StillKey(bedtime).previewID, "clockMoonCastle-v2")
    }

    func testPreviewIdentityTracksVisualChoices() throws {
        var timer = Countdown.duration(title: "Read", minutes: 5, theme: .fuseDragon, now: .now)
        timer.fuseSeed = 25
        timer.fuseMaterial = .jade
        let first = try XCTUnwrap(StillKey(timer).previewID)
        timer.title = "Renamed"
        XCTAssertEqual(first, StillKey(timer.toggledPause(at: .now)).previewID)
        timer.fuseMaterial = .rose
        XCTAssertNotEqual(first, StillKey(timer).previewID)
        timer.fuseMaterial = .jade
        timer.kind = .date
        XCTAssertNotEqual(first, StillKey(timer).previewID)
        timer.theme = .coaster
        timer.ride = RideAppearance(seed: 56)
        let ride = try XCTUnwrap(StillKey(timer).previewID)
        let copy = try JSONDecoder().decode(Countdown.self, from: JSONEncoder().encode(timer))
        XCTAssertEqual(ride, StillKey(copy).previewID)
        timer.ride?.paint = .mint
        XCTAssertNotEqual(ride, StillKey(timer).previewID)
    }

    @MainActor func testWebSlingCardArtwork() {
        var names = Set<String>()
        for world in WebSlingLook.World.allCases where world != .surprise {
            for activity in WebSlingLook.Activity.allCases where activity != .surprise {
                let name = WebSlingLook(world: world, activity: activity).artwork(seed: 0)
                XCTAssertNotNil(UIImage(named: name), name)
                names.insert(name)
            }
        }
        XCTAssertEqual(names.count, 12)
        XCTAssertEqual(Set((0..<12).map { WebSlingLook().artwork(seed: 172, offset: $0) }), names)
    }
}
