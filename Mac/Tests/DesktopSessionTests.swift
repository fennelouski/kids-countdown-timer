import AVFoundation
import XCTest
@testable import KidsCountdownMac

final class DesktopSessionTests: XCTestCase {
    @MainActor
    func testStarterLaunchAndReplayRespectSavedChanges() throws {
        let name = "KidsCountdownMacModelQA." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let session = DesktopSession(defaults: defaults)
        XCTAssertNil(session.chosen)
        let starter = try XCTUnwrap(session.library.timers.first { $0.starterKey == "cleanup" })
        let now = Date.now
        session.open(starter, now: now)
        let first = try XCTUnwrap(session.chosen)
        XCTAssertEqual(first.beganAt, now)
        XCTAssertEqual(first.sample(at: now).seconds, 300)

        session.leavePlayback()
        session.open(first, now: now.addingTimeInterval(20))
        XCTAssertEqual(session.chosen?.dueAt, first.dueAt)
        session.leavePlayback()
        session.open(first, now: first.dueAt)
        XCTAssertEqual(session.chosen?.sample(at: first.dueAt).seconds, 300)
        XCTAssertEqual(session.chosen?.id, starter.id)
        session.delete(first)
        let reopened = DesktopSession(defaults: defaults)
        XCTAssertFalse(reopened.library.timers.contains { $0.starterKey == "cleanup" })
    }

    @MainActor
    func testQuickStartPreviewMatchesPlaybackAndAdjustmentPreservesRestart() throws {
        let name = "KidsCountdownMacModelQA." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date.now
        let session = DesktopSession(defaults: defaults)
        session.quick.theme = .clockCoralGarden
        session.quick.seconds = 30
        let preview = session.quick.timer(at: now)
        session.startQuick(now: now)
        XCTAssertEqual(session.chosen, preview)
        session.playPause(now: now.addingTimeInterval(10))
        session.adjust(by: 60, now: now.addingTimeInterval(20))
        XCTAssertEqual(session.chosen?.sample(at: now.addingTimeInterval(50)).seconds, 80)
        session.restart(now: now.addingTimeInterval(50))
        XCTAssertEqual(session.chosen?.sample(at: now.addingTimeInterval(50)).seconds, 30)
        session.leavePlayback()
        session.startQuick(now: now.addingTimeInterval(60))
        XCTAssertNotEqual(session.chosen?.id, preview.id)
        XCTAssertEqual(session.library.timers.first { $0.id == preview.id }?.dueAt, now.addingTimeInterval(80))
    }

    @MainActor
    func testHWvHCameraRewindsAfterChangingTracks() {
        let series = HWvHSeries(track: nil, seed: 13, duration: 300)
        let scene = HWvHScene()
        func seek(_ remaining: Double) {
            let heat = series.heat(remaining: remaining)
            scene.install(HWvHArena(track: heat.track))
            scene.display(heat, aspect: 16 / 9)
        }
        seek(180)
        XCTAssertEqual(scene.track, .loopDeLeap)
        let position = scene.camera.simdPosition
        seek(120)
        XCTAssertEqual(scene.track, .mountKaboom)
        XCTAssertNotEqual(scene.camera.simdPosition, position)
        seek(180)
        XCTAssertEqual(scene.camera.simdPosition, position)
    }

    @MainActor
    func testWebSlingRewindsAcrossACompletedLot() async throws {
        let scene = WebSlingScene()
        scene.runDuration = 3600
        func seek(_ remaining: TimeInterval) async {
            await scene.show(seed: 22, look: .init(world: .meadow, activity: .cabin),
                             animate: false, buildSeconds: remaining)
        }
        await seek(2405)
        XCTAssertTrue(scene.ready)
        XCTAssertNil(scene.kit)
        let position = scene.camera.simdPosition
        let built = scene.blocksPlaced
        XCTAssertGreaterThan(built, 0)
        await seek(2345)
        XCTAssertNotNil(scene.kit)
        XCTAssertLessThan(scene.blocksPlaced, built)
        await seek(2405)
        XCTAssertNil(scene.kit)
        XCTAssertEqual(scene.camera.simdPosition, position)
        XCTAssertEqual(scene.blocksPlaced, built)
    }

    @MainActor
    func testSharedScenePlaybackAndSuggestions() async throws {
        let scene = WebSlingScene()
        await scene.show(seed: 172, look: .init(world: .meadow, activity: .cabin), animate: false)
        XCTAssertTrue(scene.ready)
        XCTAssertGreaterThan(scene.scene.rootNode.childNodes.count, 4)
        let request = try XCTUnwrap(TimerRequest("18 minutes for Sam bedtime"))
        let suggestion = try XCTUnwrap(TimerSuggestion(request, currentSize: .large))
        XCTAssertEqual(suggestion.cues, ["sleep"])
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(suggestion), as: UTF8.self).contains("Sam"))
        let timer = Countdown.duration(title: "", minutes: 1, theme: .pumpkin, now: .now)
        XCTAssertEqual(timer.readoutOpacity(at: timer.beganAt), 0.5)
        for second in 0...10 {
            XCTAssertEqual(FinaleDigit(remaining: Double(second), reduceMotion: false)?.number, second)
        }
        XCTAssertEqual(FinaleDigit(remaining: 3, reduceMotion: true)?.burst, 0)
        XCTAssertEqual(timer.readoutOpacity(at: timer.dueAt.addingTimeInterval(1)), 0)
    }

    @MainActor
    func testDurationAndPauseSurviveLibraryReopen() throws {
        let name = "KidsCountdownMacModelQA." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let now = Date.now
        let session = DesktopSession(defaults: defaults)
        session.quick.seconds = Countdown.maximumMinutes * 60
        session.startQuick(now: now)
        let initial = try XCTUnwrap(session.chosen)
        XCTAssertEqual(initial.minutes, 999_999)
        let actual = initial.sample(at: now).clock
        XCTAssertEqual(actual, [Local.digits(16_666), Local.digits(39), Local.digits(0, 2)].joined(separator: Local.clockSeparator))
        session.pause(now: now.addingTimeInterval(13))
        let paused = try XCTUnwrap(session.chosen)
        XCTAssertEqual(paused.sample(at: now.addingTimeInterval(30)).seconds, 59_999_927)

        let reopened = DesktopSession(defaults: defaults)
        XCTAssertEqual(reopened.chosen, paused)
        reopened.leavePlayback()
        XCTAssertNil(reopened.chosen)
        reopened.open(paused, now: now.addingTimeInterval(35))
        XCTAssertEqual(reopened.chosen, paused)
        reopened.pause(now: now.addingTimeInterval(40))
        XCTAssertFalse(try XCTUnwrap(reopened.chosen).isPaused)
        XCTAssertEqual(reopened.chosen?.dueAt, initial.dueAt.addingTimeInterval(27))
        reopened.restart(now: now.addingTimeInterval(45))
        XCTAssertEqual(reopened.chosen?.sample(at: now.addingTimeInterval(45)).seconds, 59_999_940)
    }

    @MainActor
    func testEditingDisablesPlaybackCommandsAndDateTimerCannotPause() throws {
        let name = "KidsCountdownMacModelQA." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let session = DesktopSession(defaults: defaults)
        session.startQuick()
        XCTAssertTrue(session.canPause)
        XCTAssertTrue(session.canRestart)
        let original = try XCTUnwrap(session.chosen)
        session.editing = .new
        XCTAssertFalse(session.canPause)
        XCTAssertFalse(session.canRestart)
        session.pause()
        session.restart()
        session.leavePlayback()
        XCTAssertEqual(session.chosen, original)
        session.editing = nil
        let now = Date.now
        session.save(Countdown(title: "Birthday", theme: .dusk, kind: .date, minutes: 1,
                               beganAt: now, dueAt: now.addingTimeInterval(120)))
        XCTAssertFalse(session.canPause)
        XCTAssertFalse(session.canRestart)
    }

    @MainActor
    func testDatePlayPauseOnlyControlsTheCurrentSpectacle() throws {
        let name = "KidsCountdownMacModelQA." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let session = DesktopSession(defaults: defaults)
        let now = Date.now
        for preset in [EventPreset.custom, .newYear] {
            var event = Countdown(title: "Event", theme: .fuseDisco, kind: .date, minutes: 1,
                                  beganAt: now, dueAt: now + 120)
            event.eventPreset = preset
            session.save(event, now: now)
            XCTAssertFalse(session.canPause)
            XCTAssertFalse(session.canRestart)
            session.editing = .new
            session.playPause(now: now)
            XCTAssertFalse(session.spectacle.isPlaying)
            session.editing = nil
            session.playPause(now: now + 1)
            XCTAssertTrue(session.spectacle.isPlaying)
            XCTAssertEqual(session.chosen?.sample(at: now + 3).seconds, 117)
            session.playPause(now: now + 4)
            XCTAssertFalse(session.spectacle.isPlaying)
            XCTAssertEqual(session.chosen, event)
            session.playPause(now: now + 5)
            XCTAssertTrue(session.spectacle.isPlaying)
            session.open(event, now: now + 6)
            XCTAssertFalse(session.spectacle.isPlaying)
            session.playPause(now: now + 7)
            session.leavePlayback()
            XCTAssertFalse(session.spectacle.isPlaying)
            session.open(event, now: event.dueAt)
            session.playPause(now: event.dueAt)
            XCTAssertFalse(session.spectacle.isPlaying)
            XCTAssertEqual(session.chosen, event)
        }
    }
}

extension DesktopSessionTests {
    @MainActor
    func testLocalPhotoCopiesAndSlideTiming() throws {
        let suite = "KidsCountdownMacPhotoQA." + UUID().uuidString
        let root = URL.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = root.appendingPathComponent("app-slides", isDirectory: true)
        let one = root.appendingPathComponent("Window.png")
        let two = root.appendingPathComponent("Forest.png")
        let pixels = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg=="))
        try pixels.write(to: one)
        try pixels.write(to: two)
        let photos = DesktopPhotos(defaults: defaults, directory: directory)
        let first = try DesktopPhotoImport.copy(from: one, into: directory)
        let second = try DesktopPhotoImport.copy(from: two, into: directory)
        let chosen = UUID()
        let reversed = PhotoSlides(photos: [second, first], transition: .slide, secondsPerSlide: 8)
        photos.set(reversed, for: chosen)
        XCTAssertEqual(first.name, "Window")
        XCTAssertNotNil(photos.image(second))
        XCTAssertEqual(DesktopPhotos(defaults: defaults, directory: directory).sequence(for: chosen), reversed)
        XCTAssertEqual(reversed.frame(at: 8)?.current, 1)
        XCTAssertEqual(reversed.frame(at: 16)?.current, 0)
        XCTAssertEqual(reversed.frame(at: 7.625)?.progress, 0.5)
        XCTAssertEqual(reversed.frame(at: 7.625, reduceMotion: true)?.progress, 0)
        photos.deleteUnreferenced([second])
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.url(in: directory).path))
        photos.set(PhotoSlides(), for: chosen)
        XCTAssertFalse(FileManager.default.fileExists(atPath: second.url(in: directory).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: two.path))
    }
}

extension DesktopSessionTests {
    @MainActor
    func testActualMP4FromDesktopExportWithLocalPhoto() async throws {
        let suite = "KidsCountdownMacVideoQA." + UUID().uuidString
        let root = URL.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let session = DesktopSession(defaults: defaults, photoDirectory: root.appendingPathComponent("slides"))
        let image = root.appendingPathComponent("sample.png")
        let bytes = try XCTUnwrap(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg=="))
        try bytes.write(to: image)
        let imported = try DesktopPhotoImport.copy(from: image, into: session.photos.directory)
        var timer = Countdown.duration(title: "Export QA", minutes: 1, theme: .dusk, now: .now)
        timer.textSizeOverride = .huge
        session.save(timer, slides: PhotoSlides(photos: [imported]))
        session.prepareExport()
        let request = try XCTUnwrap(session.export.setup)
        session.export.setup = nil
        let output = root.appendingPathComponent("Video.mp4")
        let cancelled = root.appendingPathComponent("Cancelled.mp4")
        session.export.startExport(request, seconds: 8, to: cancelled)
        XCTAssertTrue(session.export.busy)
        session.export.startExport(request, seconds: 1, to: output)
        session.export.cancel()
        let cancelUntil = Date.now.addingTimeInterval(8)
        while session.export.busy && Date.now < cancelUntil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(session.export.busy)
        XCTAssertNil(session.export.saved)
        XCTAssertNil(session.export.errorMessage)
        XCTAssertFalse(FileManager.default.fileExists(atPath: cancelled.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))

        session.export.startExport(request, seconds: 1, to: output)
        XCTAssertTrue(session.export.busy)
        let until = Date.now.addingTimeInterval(20)
        while session.export.busy && Date.now < until { try await Task.sleep(for: .milliseconds(75)) }
        XCTAssertFalse(session.export.busy)
        XCTAssertNil(session.export.errorMessage)
        XCTAssertEqual(session.export.saved, output)
        let asset = AVURLAsset(url: output)
        let duration = try await asset.load(.duration)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let size = try await track.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 1920, height: 1080))
        XCTAssertEqual(duration.seconds, 2, accuracy: 0.05)
    }
}

final class DesktopLocalizationTests: XCTestCase {
    func testDurationAndClipFieldsAcceptLocalizedDecimalDigits() {
        XCTAssertEqual(DesktopNumber.parse(" ١٨٠ "), 180)
        XCTAssertEqual(DesktopNumber.parse("۱۲۳۴۵۶"), 123456)
        XCTAssertEqual(DesktopNumber.parse("৪২"), 42)
        XCTAssertEqual(DesktopNumber.parse("３０"), 30)
        for invalid in ["", "-1", "½", "٢٫٥", "1,000", "3:00", "123456789012345678901234"] {
            XCTAssertNil(DesktopNumber.parse(invalid))
        }
    }

    func testVideoClockUsesRequestedDigitsAndKeepsFieldOrder() {
        var request = DesktopVideoRequest(title: "العد التنازلي", durationSeconds: 3723, imageURLs: [],
                                          transition: "none", secondsPerSlide: 8, clockScale: 1,
                                          locale: Locale(identifier: "ar_EG@numbers=arab"))
        XCTAssertEqual(request.clockText(remaining: 3723), "١:٠٢:٠٣")
        XCTAssertEqual(request.clockText(remaining: 0), "٠:٠٠")
        request.locale = Locale(identifier: "fa_IR@numbers=arabext")
        XCTAssertEqual(request.clockText(remaining: 63), "۱:۰۳")
        request.locale = Locale(identifier: "bn_BD@numbers=beng")
        XCTAssertEqual(request.clockText(remaining: 3723), "১:০২:০৩")
        request.locale = Locale(identifier: "en_US")
        XCTAssertEqual(request.clockText(remaining: 59_999_940), "16666:39:00")
    }

    @MainActor
    func testExportFilenamePreservesLocalizedTitlesAndCompleteCharacters() {
        var timer = Countdown.duration(title: "عيد / نور: ٢٠٢٧", minutes: 5, theme: .dusk, now: .now)
        XCTAssertEqual(DesktopExport.filename(for: timer), "عيد – نور– ٢٠٢٧.mp4")
        timer.title = String(repeating: "👨‍👧‍👦", count: 90)
        let filename = DesktopExport.filename(for: timer)
        XCTAssertLessThanOrEqual(filename.utf8.count, 255)
        XCTAssertTrue(filename.hasSuffix(".mp4"))
        XCTAssertFalse(filename.dropLast(4).isEmpty)
        XCTAssertTrue(filename.dropLast(4).allSatisfy { $0 == "👨‍👧‍👦" })
        timer.title = "Christmas"
        timer.starterKey = "christmas-2026"
        XCTAssertEqual(DesktopExport.filename(for: timer), tr("Christmas") + ".mp4")
    }
}

extension DesktopSessionTests {
    func testCardPreviewSurvivesRelaunch() async throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = StillStore(cache: PreviewCache(directory: directory))
        for theme in [Theme.fuseDragon, .clockRedwoods, .dusk, .beams] {
            let key = StillKey(.duration(title: "", minutes: 5, theme: theme, now: .now))
            let frame = await store.image(for: key)
            let image = try XCTUnwrap(frame)
            let id = try XCTUnwrap(key.previewID)
            let newSession = PreviewCache(directory: directory)
            let disk = await newSession.image(id)
            XCTAssertEqual(disk?.width, image.width)
            XCTAssertEqual(disk?.height, image.height)
            XCTAssertNotNil(newSession.resident(id))
        }
    }
}
