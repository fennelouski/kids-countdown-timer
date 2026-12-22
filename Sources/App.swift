import TVServices
import SwiftUI
import MetalKit
import ImageIO

@main struct KidsCountdownApp: App {
    #if DEBUG
    @State private var demo = MetalPreviewFixture.fromEnvironment
    #endif

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                if let demo {
                    FullTimer(timer: demo, close: {}, restart: { self.demo = demo.restarted(at: .now) },
                              togglePause: {}, edit: {})
                } else {
                    LibraryScreen()
                }
                #else
                LibraryScreen()
                #endif
            }.preferredColorScheme(.dark)
        }
    }
}

struct LibraryScreen: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var library = Library(defaults: Self.launchDefaults)

    private static var launchDefaults: UserDefaults {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_SUITE"],
           let suite = UUID(uuidString: raw), let defaults = UserDefaults(suiteName: "KidsCountdownUITest-\(suite.uuidString)") {
            if ProcessInfo.processInfo.environment["KIDS_STORE_LIBRARY"] == "1" {
                let now = Date.now
                let sample = Library(defaults: defaults)
                sample.refreshStarters(at: now)
                for timer in sample.timers { sample.remove(timer.id) }
                for (name, minutes, theme) in [
                    ("Reading time", 15, Theme.clockValley), ("Coaster Ride", 15, .coaster),
                    ("Cleanup", 5, .clockCoralGarden), ("Get Ready for Bed", 20, .goodnight),
                    ("Playtime", 30, .clockBalloonValley)
                ].reversed() {
                    sample.save(.duration(title: name, minutes: minutes, theme: theme, now: now))
                }
            }
            return defaults
        }
        #endif
        return .standard
    }
    @Environment(\.scenePhase) private var phase
    @State private var fromPlayer = false
    @State private var actions: TimerMenu?
    @State private var moving: Countdown?
    @State private var feedback = false
    @State private var showingPrivacy = false
    @State private var showingEditor = false
    @State private var selected: Countdown?
    @State private var editing: Countdown?
    @FocusState private var focus: UUID?
    private let plus = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var body: some View {
        ZStack {
            Atmosphere(theme: .dusk, ambient: false, elapsed: 0, complete: false)
            if !showingEditor && selected == nil {
                libraryGrid
                    .background { LibrarySelectHold(action: holdAction).allowsHitTesting(false) }
                    .defaultFocus($focus, focus ?? library.timers.first?.id ?? plus)
            }
            if showingEditor {
                EditorScreen(editing: editing) {
                    showingEditor = false
                    if fromPlayer, let editing { selected = editing }
                    else { focus = editing?.id ?? plus }
                    editing = nil
                } save: { item in
                    var next = item
                    let starts = fromPlayer || editing == nil
                    next.starterKey = nil
                    if !starts && next.kind == .duration && (editing?.durationSeconds != next.durationSeconds || editing?.kind != .duration) {
                        next.ready = true
                    }
                    if starts && next.kind == .duration && (next.ready == true || next.sample(at: .now).done) {
                        next = next.restarted(at: .now)
                    }
                    Usage.shared.count(editing == nil ? .create : .edit)
                    library.save(next)
                    showingEditor = false
                    editing = nil
                    if starts {
                        Usage.shared.opened(next)
                        library.remember(next.id, at: .now)
                        selected = next
                    } else { focus = next.id }
                }
                .transition(reduceMotion ? .identity : .opacity)
                .zIndex(1)
            }
            if let item = selected {
                FullTimer(timer: item) {
                    library.remember(item.id, at: .now)
                    selected = nil
                    focus = item.id
                } restart: {
                    Usage.shared.count(.restart)
                    let next = item.restarted(at: .now)
                    library.save(next)
                    selected = next
                } togglePause: {
                    Usage.shared.count(item.isPaused ? .resume : .pause)
                    let next = item.toggledPause(at: .now)
                    library.save(next)
                    selected = next
                } edit: {
                    fromPlayer = true
                    editing = item
                    selected = nil
                    showingEditor = true
                } adjust: { seconds in
                    Usage.shared.count(.adjust)
                    let next = item.adjustingRemaining(by: seconds, at: .now)
                    library.save(next)
                    selected = next
                }.id(item.id).transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98))).zIndex(2)
            }
        }
        .onAppear {
            Usage.shared.launched()
            refresh()
            if let first = library.timers.first { focus = first.id }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in refresh() }
        .onChange(of: phase) { old, new in
            if old == .active, let item = selected { library.remember(item.id, at: .now) }
            if new == .active {
                refresh()
                if let item = selected, item.kind == .duration,
                   (library.lastActiveAge(at: .now) ?? 0) > 1200 { open(item) }
            }
        }
        .timerMenu($actions)
        .fullScreenCover(item: $moving) { item in
            MoveTimerScreen(timer: item, timers: library.timers) { index in
                if let index { library.move(item.id, to: index) }
                moving = nil
                focus = item.id
            }
        }
        .onChange(of: library.timers) { _, _ in updateShelf(opening: selected?.id) }
        .onOpenURL { url in
            guard let id = RecentTimer.destination(url),
                  let timer = library.timers.first(where: { $0.id == id }) else { return }
            showingEditor = false
            editing = nil
            moving = nil
            actions = nil
            fromPlayer = false
            if url.host == "details" {
                selected = nil
                editing = timer
                showingEditor = true
            } else {
                open(timer)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: showingEditor)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.29), value: selected?.id)
    }

    private func updateShelf(opening id: UUID? = nil) {
        guard Self.launchDefaults === UserDefaults.standard else { return }
        let previous = ShelfStore.read()
        let items = library.timers.map { timer in
            RecentTimer(id: timer.id, title: timer.displayTitle,
                        detail: timer.kind == .date ? timer.targetLabel(compact: true) : Local.duration(timer.durationSeconds),
                        symbol: timer.theme.icon, theme: timer.randomLook == true ? tr("Random") : timer.theme.title,
                        artwork: timer.shelfArtwork)
        }
        let latest = RecentTimer.latest(items, previous: previous.map(\.id), opening: id)
        guard latest != previous else { return }
        let status = ShelfStore.write(latest)
        if status == 0 { TVTopShelfContentProvider.topShelfContentDidChange() }
        else { print("Recent timers unavailable (\(status))") }
    }

    private var holdAction: (() -> Void)? {
        guard actions == nil, moving == nil,
              let item = library.timers.first(where: { $0.id == focus }) else { return nil }
        return { showActions(item) }
    }

    private var libraryGrid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                HStack(spacing: 19) {
                    Image(systemName: "hourglass").font(.system(size: 37, weight: .bold)).foregroundStyle(.mint)
                    Text(tr("Kids Countdown Timer"))
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.65)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(tr("Select a timer to start. Hold Select to edit, reorder or delete."))
                    .font(.system(size: 29, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.74))
                    .padding(.bottom, 12)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24), count: 3), alignment: .leading, spacing: 22) {
                    Button { editing = nil; fromPlayer = false; showingEditor = true } label: {
                        LibraryCard(title: tr("New timer"), detail: tr("Say or type a timer, or choose a date"), timer: nil)
                    }.buttonStyle(CardStyle()).focused($focus, equals: plus)
                        .accessibilityIdentifier("timer-add")
                    ForEach(library.timers) { item in
                        Button { if actions == nil { open(item) } } label: {
                            TimelineView(.periodic(from: .now, by: 1)) { tick in
                                LibraryCard(title: item.displayTitle, detail: item.kind == .date
                                            ? item.targetLabel(compact: true) : Local.duration(item.durationSeconds),
                                            timer: item, status: status(item, at: tick.date))
                            }
                        }.buttonStyle(CardStyle()).focused($focus, equals: item.id)
                            .accessibilityIdentifier("timer-\(item.id)")
                    }
                }.focusSection()
                Button(tr("Feedback")) { feedback = true }
                    .buttonStyle(SoftButtonStyle())
                    .fullScreenCover(isPresented: $feedback) { FamilyFeedback() }
                Button(tr("Privacy & credits")) { showingPrivacy = true }
                    .buttonStyle(SoftButtonStyle())
                    .accessibilityIdentifier("timer-privacy")
                    .fullScreenCover(isPresented: $showingPrivacy) {
                        VStack(alignment: .leading, spacing: 32) {
                            Text(tr("Privacy & credits")).font(.title.bold())
                            Text(tr("Timers stay on this Apple TV. Nathan Fennel collects no personal data. No accounts, ads or tracking."))
                            Text(tr("Recent timers are visible on the Home Screen. Hold Select and choose Delete to remove a timer."))
                            Text(tr("Apple handles dictation. The app receives text only."))
                            Text(tr("Privacy questions") + " · \u{2066}Nathan Fennel · nathan@nathanfennel.com\u{2069}")
                            Text(tr("Castle stars") + " · \u{2066}David Nash · HYG 4.1 (adapt.) · CC BY-SA 4.0\u{2069}").foregroundStyle(.secondary)
                            Button(tr("Done")) { showingPrivacy = false }.buttonStyle(SoftButtonStyle())
                        }
                        .font(.system(size: 31)).frame(maxWidth: 1380)
                        .onExitCommand { showingPrivacy = false }
                    }
            }.padding(.horizontal, 74).padding(.vertical, 30)
        }
    }

    private func showActions(_ item: Countdown) {
        actions = TimerMenu(title: item.displayTitle, choices: [tr("Edit"), tr("Reorder"), tr("Delete"), tr("Cancel")], destructive: 2) { index in
            switch index {
            case 0:
                editing = item
                fromPlayer = false
                showingEditor = true
            case 1: moving = item
            case 2:
                actions = TimerMenu(title: tr("Delete") + " · " + item.displayTitle, choices: [tr("Keep timer"), tr("Delete timer")], destructive: 1) { choice in
                    if choice == 1 { Usage.shared.count(.delete); library.remove(item.id); focus = plus }
                }
            default: focus = item.id
            }
        }
    }

    private func status(_ item: Countdown, at date: Date) -> String {
        if item.kind == .date { return item.sample(at: date).done ? tr("Finished") : tr("Upcoming") }
        guard library.canResume(item, at: date) else { return tr("Ready") }
        return item.isPaused ? tr("Paused") : tr("Running")
    }

    private func refresh() {
        library.refreshStarters(at: .now)
        updateShelf()
    }

    private func open(_ item: Countdown) {
        Usage.shared.opened(item)
        selected = library.open(item, at: .now)
        updateShelf(opening: item.id)
    }
}

private struct MoveTimerScreen: View {
    let timer: Countdown
    let timers: [Countdown]
    let finish: (Int?) -> Void
    @FocusState private var destination: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 25) {
            Text(tr("Move") + " · " + timer.displayTitle).font(.largeTitle.bold()).lineLimit(1)
            Text(tr("Choose a position and press Select. Press Back to cancel.")).foregroundStyle(.secondary)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24), count: 3), spacing: 22) {
                    ForEach(Array(timers.enumerated()), id: \.element.id) { index, item in
                        Button { finish(index) } label: {
                            LibraryCard(title: item.displayTitle, detail: tr("Position") + " " + (index + 1).formatted(), timer: item,
                                        status: item.id == timer.id ? tr("Moving") : nil)
                        }.buttonStyle(CardStyle())
                            .focused($destination, equals: item.id)
                            .accessibilityIdentifier("move-to-\(index)")
                    }
                }.padding(12)
            }
        }
        .padding(65)
        .background(Color(red: 0.025, green: 0.06, blue: 0.12).ignoresSafeArea())
        .defaultFocus($destination, timer.id)
        .onExitCommand { finish(nil) }
    }
}

private struct LibraryCard: View {
    let title: String
    let detail: String
    let timer: Countdown?
    var status: String? = nil

    var body: some View {
        Color.clear
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .background {
                if let timer {
                    if timer.randomLook == true {
                        RandomPreview(timer: timer)
                    } else {
                        TimerStill(key: StillKey(timer))
                    }
                } else {
                    LinearGradient(colors: [Color(red: 0.04, green: 0.31, blue: 0.36),
                                            Color(red: 0.05, green: 0.12, blue: 0.23)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .overlay {
                if timer != nil {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.26),
                        .init(color: .black.opacity(0.18), location: 0.49),
                        .init(color: .black.opacity(0.74), location: 0.83),
                        .init(color: .black.opacity(0.90), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
            }
            .overlay(alignment: .topLeading) {
                if let status {
                    HStack(spacing: 8) {
                        if timer?.randomLook == true {
                            Image(systemName: "shuffle").accessibilityLabel(tr("Random"))
                        }
                        Text(status)
                    }
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(.black.opacity(0.65), in: Capsule())
                    .padding(20)
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 6) {
                    if timer == nil {
                        Image(systemName: "plus").font(.system(size: 42, weight: .bold))
                            .foregroundStyle(.mint).frame(width: 84, height: 84)
                            .background(.mint.opacity(0.14), in: Circle()).accessibilityHidden(true)
                            .padding(.bottom, 16)
                    }
                    Text(title).font(.system(size: 36, weight: .heavy, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.7)
                    Text(detail).font(.system(size: 23, weight: .medium, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.62).foregroundStyle(.white.opacity(0.9))
                }
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.8), radius: 5, y: 2)
                .padding(.horizontal, 25).padding(.bottom, 22)
            }
            .clipShape(RoundedRectangle(cornerRadius: 30))
            .contentShape(RoundedRectangle(cornerRadius: 30))
            .accessibilityElement(children: .combine)
    }
}

private struct RandomPreview: View {
    let timer: Countdown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var current = 0

    private static let looks: [Theme] = [.clockBalloonValley, .fuseDragon, .clockNebula, .clockCoralGarden]

    var body: some View {
        let cycling = !reduceMotion && phase == .active
        ZStack {
            // Keep the outgoing picture opaque beneath the incoming one so the
            // background never darkens between pictures, including at wraparound.
            ForEach(Self.looks.indices, id: \.self) { i in
                let previous = (current + Self.looks.count - 1) % Self.looks.count
                TimerStill(key: StillKey(timer, previewTheme: Self.looks[i]))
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

// Keep the per-second library status and private timer names out of the preview cache.
struct TimerStill: View {
    let key: StillKey
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Color.black.opacity(0.32)
            if let style = key.dateIllustration {
                CalendarScene(style: style, animate: false, thumbnail: true)
            } else if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: key.theme.icon).font(.largeTitle).foregroundStyle(key.theme.colors.1)
            }
        }
        .accessibilityHidden(true)
        .task(id: key, priority: .utility) {
            image = nil
            guard key.dateIllustration == nil else { return }
            let result = await StillStore.shared.image(for: key)
            if !Task.isCancelled { image = result }
        }
    }
}

/// Serialize offscreen work. Only small, immutable images survive a render.
actor StillStore {
    static let shared = StillStore()
    private var images: [StillKey: CGImage] = [:]
    private let width: Int, height: Int

    init(width: Int = 640, height: Int = 360) {
        self.width = width
        self.height = height
    }

    func image(for key: StillKey) -> CGImage? {
        if let image = images[key] { return image }
        guard !Task.isCancelled, let image = autoreleasepool(invoking: { render(key) }) else { return nil }
        if images.count >= 16, let victim = images.keys.first { images.removeValue(forKey: victim) }
        images[key] = image
        return image
    }

    private func render(_ key: StillKey) -> CGImage? {
        if let plate = key.theme.behindClockPlate {
            guard let data = NSDataAsset(name: plate.imageName)?.data,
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

#if DEBUG
/// The preview only supplies a synthetic timer. Every visible frame uses
/// the same native timer/player, Metal shaders and progression as the live app.
private enum MetalPreviewFixture {
    static let fromEnvironment: Countdown? = {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["KIDS_METAL_PREVIEW"] else { return nil }
        let theme = mode == "candy" ? .candyCane : (Theme(rawValue: mode) ?? .dusk)
        let now = Date.now
        if let days = Int(env["KIDS_DATE_PREVIEW_DAYS"] ?? ""), (1...9999).contains(days) {
            let time = Int(env["KIDS_DATE_PREVIEW_TIME"] ?? "").flatMap { (0..<86400).contains($0) ? $0 : nil } ?? 45295
            return Countdown(title: env["KIDS_DATE_PREVIEW_NAME"] ?? theme.title, theme: theme, kind: .date, minutes: 1,
                             beganAt: now, dueAt: now.addingTimeInterval(Double(days * 86400 + time)))
        }
        let limit: Double = FuseStyle(theme: theme) != nil ? 86400 : theme.isCastle ? 1200 : 180
        let seconds = min(limit, max(12, Double(env["KIDS_METAL_PREVIEW_SECONDS"] ?? "23") ?? 23))
        let offset = min(seconds + FuseWorld.celebrationDuration + 1, max(0, Double(env["KIDS_METAL_PREVIEW_ELAPSED"] ?? "0") ?? 0))
        let began = now.addingTimeInterval(-offset)
        var look = RideAppearance(layout: env["KIDS_METAL_RIDE_LAYOUT"].flatMap(RideLayout.init(rawValue:)) ?? .canyonBend,
                                  scenery: env["KIDS_METAL_RIDE_SCENERY"].flatMap(RideScenery.init(rawValue:)) ?? .sandstone,
                                  paint: env["KIDS_METAL_RIDE_PAINT"].flatMap(RidePaint.init(rawValue:)) ?? .automatic,
                                  seed: env["KIDS_METAL_RIDE_SEED"].flatMap(UInt64.init) ?? 819545)
        look.texturePack = env["KIDS_METAL_RIDE_TEXTURE"]
        look.inversions = env["KIDS_METAL_RIDE_INVERSIONS"].flatMap(Int.init).flatMap(RideInversions.init(rawValue:))
        var preview = Countdown(title: theme == .coaster ? look.layout.title : theme.title, theme: theme,
                         kind: .duration, minutes: 1, beganAt: began, dueAt: began.addingTimeInterval(seconds),
                         ride: theme == .coaster ? look : nil, showProgressBar: env["KIDS_METAL_PREVIEW_PROGRESS"] != "off")
        if (theme == .coaster || FuseStyle(theme: theme) != nil) && env["KIDS_METAL_PREVIEW_FREEZE"] == "1" { preview.pausedAt = now }
        if FuseStyle(theme: theme) != nil {
            preview.fuseSeed = env["KIDS_METAL_FUSE_SEED"].flatMap(UInt32.init) ?? 172
        }
        if theme.isCastle { preview.storySeed = 2026 }
        return preview
    }()
}
#endif

extension Countdown {
    var shelfArtwork: String {
        if theme == .coaster { return "shelf-ride-" + rideLook.backdrop.rawValue }
        if let style = dateIllustration { return "shelf-date-" + String(describing: style) }
        return "shelf-" + (theme == .goodnight ? Theme.clockMoonCastle : theme).rawValue
    }
}
