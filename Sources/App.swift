import TVServices
import SwiftUI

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
    @State private var library: Library

    init() {
        let defaults = Self.launchDefaults
        let library = Library(defaults: defaults)
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        let race = env["KIDS_HWVH_SEEK_QA"] == "1"
        if defaults !== UserDefaults.standard, library.timers.isEmpty,
           race || env["KIDS_WEBSLING_SEEK_QA"] == "1" {
            // Start partway through a known sequence to exercise both remote directions.
            let now = Date.now
            var timer = Countdown.duration(title: race ? "HWvH QA" : "WebSling QA", minutes: 5,
                                           theme: race ? .hwvh : .webSling, now: now - 120)
            if race {
                timer.hwvhSeed = 13 // Loop-de-Leap to Mount Kaboom on a minute skip.
            } else {
                timer.webSlingLook = .init(world: .meadow, activity: .cabin)
                timer.webSlingSeed = 2
            }
            let paused = timer.toggledPause(at: now)
            library.save(paused)
            library.remember(paused.id, at: now)
            _selected = State(initialValue: paused)
        }
        #endif
        PreviewCache.preload(library.timers)
        _library = State(initialValue: library)
    }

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
    @State private var pictureID: UUID?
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
                } pictureChanged: { playing in
                    if playing { pictureID = item.id }
                    else if pictureID == item.id {
                        pictureID = nil
                        if selected?.id == item.id { library.remember(item.id, at: .now) }
                    }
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
                // A visible system window is ongoing use, including long timers.
                if let item = selected, item.kind == .duration, item.id != pictureID,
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
            VStack(alignment: .leading, spacing: 32) {
                HStack(spacing: 20) {
                    Image(systemName: "hourglass")
                        .font(.system(size: 37, weight: .bold))
                        .foregroundStyle(.mint)
                        .accessibilityHidden(true)
                    Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? tr("Kids Countdown Timer"))
                        .font(.system(size: 60, weight: .black, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.65)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 35)
                    if !library.timers.isEmpty {
                        Text(tr("Select a timer to start. Hold Select to edit, reorder or delete."))
                            .font(.system(size: 25, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.8))
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2).minimumScaleFactor(0.76)
                            .frame(maxWidth: 840, alignment: .trailing)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 32), count: 3), spacing: 30) {
                    Button { editing = nil; fromPlayer = false; showingEditor = true } label: {
                        LibraryCard(title: tr("New timer"), detail: "", timer: nil)
                    }.buttonStyle(CardStyle()).focused($focus, equals: plus)
                        .accessibilityIdentifier("timer-add")
                        .accessibilityHint(tr("Say or type a timer, or choose a date"))
                    ForEach(library.timers) { item in
                        libraryButton(item)
                    }
                }.focusSection()
                HStack(spacing: 20) {
                    Button(tr("Feedback"), systemImage: "bubble.left") { feedback = true }
                        .fullScreenCover(isPresented: $feedback) { FamilyFeedback() }
                    Button(tr("Privacy & credits"), systemImage: "lock.shield") { showingPrivacy = true }
                        .accessibilityIdentifier("timer-privacy")
                        .fullScreenCover(isPresented: $showingPrivacy) {
                            PrivacyCreditsScreen { showingPrivacy = false }
                        }
                }
                .buttonStyle(SoftButtonStyle())
                .focusSection()
            }.padding(.horizontal, 74).padding(.vertical, 30)
        }
    }

    private func libraryButton(_ item: Countdown) -> some View {
        Button { if actions == nil { open(item) } } label: {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                let canResume = library.canResume(item, at: tick.date)
                let sample = item.sample(at: tick.date)
                let title = item.automaticTitle == true ? automaticCardTitle(item) : item.displayTitle
                let status = item.kind == .date ? (sample.done ? tr("Finished") : tr("Upcoming"))
                    : canResume ? (item.isPaused ? tr("Paused") : tr("Running")) : nil
                let detail = item.kind == .date ? item.targetLabel(compact: true) + (item.automaticTitle == true ? " · " + item.targetClock() : "")
                    : canResume ? sample.clock : Local.duration(item.durationSeconds)
                LibraryCard(title: title, detail: detail, timer: item, status: status,
                            remaining: canResume ? 1 - sample.elapsed : nil)
            }
        }
        .buttonStyle(CardStyle())
        .focused($focus, equals: item.id)
        .accessibilityIdentifier("timer-\(item.id)")
        .accessibilityAction(named: tr("Edit")) { edit(item) }
        .accessibilityAction(named: tr("Reorder")) { moving = item }
        .accessibilityAction(named: tr("Delete")) { confirmDeletion(item) }
    }

    // The date or duration already has its own line on the card.
    private func automaticCardTitle(_ item: Countdown) -> String {
        if item.kind == .date, let event = item.eventPreset, event != .custom { return tr(event.rawValue) }
        if item.randomLook == true { return tr("Random") }
        return item.theme == .coaster ? item.rideLook.layout.title : item.theme.title
    }

    private func showActions(_ item: Countdown) {
        actions = TimerMenu(title: item.displayTitle, choices: [tr("Edit"), tr("Reorder"), tr("Delete"), tr("Cancel")], destructive: 2) { index in
            switch index {
            case 0: edit(item)
            case 1: moving = item
            case 2: confirmDeletion(item)
            default: focus = item.id
            }
        }
    }

    private func edit(_ item: Countdown) {
        editing = item
        fromPlayer = false
        showingEditor = true
    }

    private func confirmDeletion(_ item: Countdown) {
        actions = TimerMenu(title: tr("Delete") + " · " + item.displayTitle,
                            choices: [tr("Keep timer"), tr("Delete timer")], destructive: 1) { choice in
            if choice == 1 {
                Usage.shared.count(.delete)
                library.remove(item.id)
                focus = plus
            } else { focus = item.id }
        }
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

private struct PrivacyCreditsScreen: View {
    let close: () -> Void
    @FocusState private var doneFocused: Bool

    var body: some View {
        ZStack {
            // A full-screen cover must own its canvas; the library atmosphere
            // belongs to the presenting view and is not a readable backdrop here.
            LinearGradient(colors: [Color(red: 0.045, green: 0.12, blue: 0.20),
                                    Color(red: 0.012, green: 0.035, blue: 0.075)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 34) {
                HStack(alignment: .center, spacing: 24) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 45, weight: .semibold))
                        .foregroundStyle(.mint)
                        .accessibilityHidden(true)
                    Text(tr("Privacy & credits"))
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("privacy-title")
                    Spacer(minLength: 24)
                    Button(action: close) {
                        Text(tr("Done"))
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(doneFocused ? Color(red: 0.025, green: 0.08, blue: 0.12) : .white)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 22)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.mint)
                    .focused($doneFocused)
                    .accessibilityIdentifier("privacy-done")
                }
                ScrollView {
                    HStack(alignment: .top, spacing: 32) {
                        VStack(alignment: .leading, spacing: 27) {
                            detail("internaldrive.fill", tr("Timers stay on this Apple TV. Nathan Fennel collects no personal data. No accounts, ads or tracking."))
                                .accessibilityIdentifier("privacy-local-timers")
                            Divider().overlay(.white.opacity(0.13))
                            detail("rectangle.on.rectangle", tr("Recent timers are visible on the Home Screen. Hold Select and choose Delete to remove a timer."))
                            Divider().overlay(.white.opacity(0.13))
                            detail("mic.fill", tr("Apple handles dictation. The app receives text only."))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(34)
                        .background(panel, in: RoundedRectangle(cornerRadius: 28))

                        VStack(alignment: .leading, spacing: 30) {
                            VStack(alignment: .leading, spacing: 14) {
                                heading("envelope.fill", tr("Privacy questions"))
                                Text(verbatim: "Nathan Fennel")
                                Text(verbatim: "nathan@nathanfennel.com")
                                    .foregroundStyle(.mint)
                                    .environment(\.layoutDirection, .leftToRight)
                                    .accessibilityIdentifier("privacy-contact")
                            }
                            Divider().overlay(.white.opacity(0.13))
                            VStack(alignment: .leading, spacing: 14) {
                                heading("sparkles", tr("Castle stars"))
                                Text(verbatim: "David Nash")
                                Text(verbatim: "HYG 4.1 (adapt.) · CC BY-SA 4.0")
                                    .foregroundStyle(Color.white.opacity(0.84))
                                    .environment(\.layoutDirection, .leftToRight)
                                    .accessibilityIdentifier("privacy-credits")
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(34)
                        .background(panel, in: RoundedRectangle(cornerRadius: 28))
                    }
                    .font(.system(size: 34, weight: .medium, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 28)
                }
                .focusSection()
                .defaultScrollAnchor(.top)
            }
            .padding(.horizontal, 90)
            .padding(.vertical, 64)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .defaultFocus($doneFocused, true)
        .onExitCommand(perform: close)
    }

    private var panel: Color { Color(red: 0.085, green: 0.16, blue: 0.24) }

    private func detail(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 20) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.mint)
                .frame(width: 42)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Color.white.opacity(0.93))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func heading(_ symbol: String, _ title: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 36, weight: .bold, design: .rounded))
            .foregroundStyle(.mint)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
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
                                        status: item.id == timer.id ? tr("Moving") : nil, moving: true)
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
    var status: String?
    var remaining: Double?
    var moving = false
    @Environment(\.isFocused) private var focused

    var body: some View {
        Color.clear
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .background {
                if let timer {
                    LibraryArtwork(timer: timer)
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0.32),
                        .init(color: .black.opacity(0.22), location: 0.55),
                        .init(color: .black.opacity(0.75), location: 0.86),
                        .init(color: .black.opacity(0.90), location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                } else {
                    LinearGradient(colors: [Color(red: 0.04, green: 0.31, blue: 0.36),
                                            Color(red: 0.05, green: 0.12, blue: 0.23)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .overlay {
                if timer == nil {
                    VStack(spacing: 18) {
                        Image(systemName: "plus")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundStyle(.mint).frame(width: 88, height: 88)
                            .background(.mint.opacity(0.14), in: Circle())
                            .accessibilityHidden(true)
                        Text(title).font(.system(size: 36, weight: .heavy, design: .rounded))
                            .lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .padding(24)
                }
            }
            .overlay(alignment: .topLeading) {
                if let status {
                    Text(status)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .padding(.horizontal, 15).padding(.vertical, 8)
                        .foregroundStyle(remaining == nil ? Color.white : .black)
                        .background(remaining == nil ? Color.black.opacity(0.7) : .mint, in: Capsule())
                        .padding(20)
                }
            }
            .overlay(alignment: .topTrailing) {
                if timer != nil && focused && !moving {
                    Image(systemName: "play.fill")
                        .font(.system(size: 25, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 58, height: 58)
                        .background(.white, in: Circle())
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                        .padding(22)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if let timer {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.system(size: 36, weight: .heavy, design: .rounded))
                            .lineLimit(2).minimumScaleFactor(0.7)
                        HStack(spacing: 10) {
                            if !moving {
                                Image(systemName: timer.randomLook == true ? "shuffle" : timer.kind == .date ? "calendar" : "timer")
                                    .font(.system(size: 21, weight: .semibold)).accessibilityHidden(true)
                            }
                            Text(detail).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                        }
                        .font(.system(size: 25, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        if let remaining {
                            ProgressView(value: remaining)
                                .progressViewStyle(.linear).tint(.mint)
                                .accessibilityHidden(true)
                        }
                    }
                    .shadow(color: .black.opacity(0.8), radius: 5, y: 2)
                    .padding(.horizontal, 25).padding(.bottom, 22)
                }
            }
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 30))
            .contentShape(RoundedRectangle(cornerRadius: 30))
            .accessibilityElement(children: .combine)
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
        if mode == "new-year", let seconds = Double(env["KIDS_NEWYEAR_QA_SECONDS"] ?? "60"), seconds > 0 {
            var fixture = Countdown(title: "New Year’s Eve", theme: .fuseDisco, kind: .date, minutes: 1,
                                    beganAt: now - 86_400, dueAt: now + seconds,
                                    targetTimeZone: env["KIDS_NEWYEAR_QA_ZONE"] ?? "Pacific/Kiritimati")
            fixture.eventPreset = .newYear
            return fixture
        }
        if let days = Int(env["KIDS_DATE_PREVIEW_DAYS"] ?? ""), (1...9999).contains(days) {
            let time = Int(env["KIDS_DATE_PREVIEW_TIME"] ?? "").flatMap { (0..<86400).contains($0) ? $0 : nil } ?? 45295
            return Countdown(title: env["KIDS_DATE_PREVIEW_NAME"] ?? theme.title, theme: theme, kind: .date, minutes: 1,
                             beganAt: now, dueAt: now.addingTimeInterval(Double(days * 86400 + time)))
        }
        let limit: Double = FuseStyle(theme: theme) != nil ? 86400 : (theme.isCastle || theme == .webSling) ? 1200 : 180
        let requested = min(limit, max(12, Double(env["KIDS_METAL_PREVIEW_SECONDS"] ?? "23") ?? 23))
        let seconds = theme.isAutoplay ? max(30, (requested / 30).rounded() * 30) : requested
        let offset = min(seconds + FuseWorld.celebrationDuration + 1, max(0, Double(env["KIDS_METAL_PREVIEW_ELAPSED"] ?? "0") ?? 0))
        let began = now.addingTimeInterval(-offset)
        var look = RideAppearance(layout: env["KIDS_METAL_RIDE_LAYOUT"].flatMap(RideLayout.init(rawValue:)) ?? .canyonBend,
                                  scenery: env["KIDS_METAL_RIDE_SCENERY"].flatMap(RideScenery.init(rawValue:)) ?? .sandstone,
                                  paint: env["KIDS_METAL_RIDE_PAINT"].flatMap(RidePaint.init(rawValue:)) ?? .automatic,
                                  seed: env["KIDS_METAL_RIDE_SEED"].flatMap(UInt64.init) ?? 819545)
        look.texturePack = env["KIDS_METAL_RIDE_TEXTURE"]
        look.inversions = env["KIDS_METAL_RIDE_INVERSIONS"].flatMap(Int.init).flatMap(RideInversions.init(rawValue:))
        var preview = Countdown(title: theme == .coaster ? look.layout.title : theme.title, theme: theme,
                         kind: .duration, minutes: theme.isAutoplay ? Int(seconds)/60 : 1,
                         extraSeconds: theme.isAutoplay ? Int(seconds)%60 : 0, beganAt: began, dueAt: began.addingTimeInterval(seconds),
                         ride: theme == .coaster ? look : nil, showProgressBar: env["KIDS_METAL_PREVIEW_PROGRESS"] != "off")
        if theme == .hwvh {
            preview.hwvhTrack = env["KIDS_HWVH_TRACK"].flatMap(Int.init).flatMap(HWvHTrack.init(rawValue:))
            preview.hwvhSeed = 0
        }
        if theme == .webSling {
            preview.webSlingLook = .init(world: env["KIDS_WEBSLING_WORLD"].flatMap(WebSlingLook.World.init(rawValue:)) ?? .meadow,
                                        activity: env["KIDS_WEBSLING_ACTIVITY"].flatMap(WebSlingLook.Activity.init(rawValue:)) ?? .cabin)
            preview.webSlingSeed = env["KIDS_WEBSLING_SEED"].flatMap(UInt32.init) ?? 2
        }
        if (theme == .coaster || theme.isAutoplay || FuseStyle(theme: theme) != nil) && env["KIDS_METAL_PREVIEW_FREEZE"] == "1" { preview.pausedAt = now }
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
