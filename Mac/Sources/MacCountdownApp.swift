import AppKit
import SwiftUI

@main
struct MacCountdownApp: App {
    @State private var session: DesktopSession

    init() {
        var defaults = UserDefaults.standard
        var photoDirectory: URL?
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_MAC_QA_SUITE"],
           let id = UUID(uuidString: raw),
           let isolated = UserDefaults(suiteName: "KidsCountdownMacQA.\(id.uuidString)") {
            defaults = isolated
            photoDirectory = URL.temporaryDirectory.appendingPathComponent("KidsCountdownMacQA-\(id.uuidString)", isDirectory: true)
        }
        #endif
        let session = DesktopSession(defaults: defaults, photoDirectory: photoDirectory)
        #if DEBUG
        if photoDirectory != nil, let scene = ProcessInfo.processInfo.environment["COUNTDOWN_CAPTURE"] {
            if let timer = Countdown.screenshotTimer(scene) { session.save(timer) }
        }
        #endif
        PreviewCache.preload(session.library.timers)
        _session = State(initialValue: session)
    }

    var body: some Scene {
        Window("Kids Countdown Timer", id: "countdown") {
            DesktopLibrary(session: session)
                .frame(minWidth: 690, minHeight: 410)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1040, height: 645)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(tr("New timer") + "…") { session.editing = .new }
                    .keyboardShortcut("n")
                    .disabled(session.showingSheet)
            }
            CommandMenu("Playback") {
                if let timer = session.chosen, timer.kind == .date {
                    Button(tr("Light Show"), systemImage: session.spectacle.isPlaying ? "pause.fill" : "play.fill") {
                        session.playPause()
                    }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(session.showingSheet || timer.sample(at: .now).done)
                } else {
                    Button(session.chosen?.isPaused == true ? tr("Resume") : tr("Pause")) { session.playPause() }
                        .keyboardShortcut(.space, modifiers: [])
                        .disabled(!session.canPause)
                }
                Button("Start Over") { session.restart() }
                    .keyboardShortcut("r")
                    .disabled(!session.canRestart)
                Button(tr("Export video") + "…") { session.prepareExport() }
                    .keyboardShortcut("e")
                    .disabled(!session.canExport)
                Divider()
                Button("Library") { session.leavePlayback() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .disabled(session.chosen == nil || session.showingSheet)
            }
        }
    }
}

@MainActor @Observable
final class DesktopSession {
    struct QuickTimer {
        var id = UUID()
        var seconds = 300
        var theme = Theme.clockBalloonValley

        func timer(at now: Date) -> Countdown {
            var timer = Countdown(id: id, title: "", theme: theme, kind: .duration,
                                  minutes: seconds / 60, extraSeconds: seconds % 60, beganAt: now,
                                  dueAt: now.addingTimeInterval(TimeInterval(seconds)))
            timer.automaticTitle = true
            return timer
        }
    }

    struct Edit: Identifiable {
        var timer: Countdown?
        var quick = QuickTimer(theme: .dusk)
        var id: UUID = UUID()
        static var new: Edit { Edit(timer: nil) }
    }

    let library: Library
    let photos: DesktopPhotos
    let export = DesktopExport()
    var spectacle = DateSpectacle()
    var selection: UUID? {
        didSet { spectacle = DateSpectacle() }
    }
    var editing: Edit?
    var quick = QuickTimer()
    var showingBackgrounds = false
    var showingFeedback = false
    var pendingDeletion: Countdown?

    var showingSheet: Bool {
        editing != nil || showingBackgrounds || showingFeedback || pendingDeletion != nil ||
            export.setup != nil || export.saving
    }

    init(defaults: UserDefaults = .standard, photoDirectory: URL? = nil) {
        library = Library(defaults: defaults)
        photos = DesktopPhotos(defaults: defaults, directory: photoDirectory)
        self.defaults = defaults
        library.refreshStarters(at: .now)
        if let id = defaults.string(forKey: "desktop-selection").flatMap(UUID.init(uuidString:)),
           let timer = library.timers.first(where: { $0.id == id }),
           timer.kind == .date || !timer.sample(at: .now).done {
            selection = id
        }
    }

    private let defaults: UserDefaults
    var chosen: Countdown? { library.timers.first { $0.id == selection } }
    var canExport: Bool {
        !showingSheet && !export.busy &&
            (chosen.map { $0.kind == .duration || !$0.sample(at: .now).done } ?? false)
    }

    func prepareExport() {
        guard canExport, let chosen else { return }
        export.prepare(chosen, using: photos)
    }

    var canRestart: Bool { !showingSheet && chosen?.kind == .duration }
    var canPause: Bool {
        guard canRestart, let chosen else { return false }
        return !chosen.sample(at: .now).done
    }

    func leavePlayback() {
        guard !showingSheet else { return }
        selection = nil
        defaults.removeObject(forKey: "desktop-selection")
    }

    func open(_ value: Countdown, now: Date = .now) {
        let needsStart = value.kind == .duration && (value.ready == true || value.sample(at: now).done)
        let timer = needsStart ? value.restarted(at: now) : value
        if timer != value { library.save(timer) }
        Usage.shared.opened(timer)
        selection = timer.id
        defaults.set(timer.id.uuidString, forKey: "desktop-selection")
    }

    func save(_ value: Countdown, slides: PhotoSlides? = nil, now: Date = .now) {
        Usage.shared.count(library.timers.contains { $0.id == value.id } ? .edit : .create)
        if let slides { photos.set(slides, for: value.id) }
        library.save(value)
        open(value, now: now)
    }

    func startQuick(now: Date = .now) {
        guard !showingSheet else { return }
        save(quick.timer(at: now), now: now)
        quick.id = UUID()
    }

    func adjust(by seconds: TimeInterval, now: Date = .now) {
        guard canRestart, let chosen else { return }
        let adjusted = chosen.adjustingRemaining(by: seconds, at: now)
        guard adjusted != chosen else { return }
        Usage.shared.count(.adjust)
        library.save(adjusted)
    }

    func playPause(now: Date = .now) {
        guard !showingSheet, let chosen else { return }
        if chosen.kind == .date {
            spectacle.toggle(for: chosen, at: now)
        } else {
            pause(now: now)
        }
    }

    func pause(now: Date = .now) {
        guard canRestart, let chosen, !chosen.sample(at: now).done else { return }
        Usage.shared.count(chosen.isPaused ? .resume : .pause)
        library.save(chosen.toggledPause(at: now))
    }

    func restart(now: Date = .now) {
        guard canRestart, let chosen else { return }
        Usage.shared.count(.restart)
        library.save(chosen.restarted(at: now))
    }

    func delete(_ timer: Countdown) {
        photos.set(PhotoSlides(), for: timer.id)
        Usage.shared.count(.delete)
        library.remove(timer.id)
        if selection == timer.id {
            selection = nil
            defaults.removeObject(forKey: "desktop-selection")
        }
    }
}

private struct DesktopLibrary: View {
    @Bindable var session: DesktopSession

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Rectangle().fill(.white.opacity(0.09)).frame(width: 1)
            Group {
                if let timer = session.chosen {
                    DesktopPlayer(timer: timer, sequence: session.photos.sequence(for: timer.id), photos: session.photos,
                                  spectacle: $session.spectacle,
                                  playPause: { session.playPause() }, restart: { session.restart() },
                                  adjust: { session.adjust(by: $0) },
                                  edit: { session.editing = .init(timer: timer) },
                                  back: { session.leavePlayback() },
                                  export: { session.prepareExport() }, canExport: session.canExport)
                    .id(timer.id)
                } else {
                    DesktopQuickStart(session: session)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { Usage.shared.launched() }
        .modifier(StarterRefresh { session.library.refreshStarters(at: .now) })
        .sheet(isPresented: $session.showingFeedback) { FamilyFeedback() }
        .sheet(isPresented: $session.showingBackgrounds) {
            BackgroundGallery(timer: session.quick.timer(at: .now), selection: $session.quick.theme)
        }
        .confirmationDialog("Delete timer", isPresented: Binding(
            get: { session.pendingDeletion != nil },
            set: { if !$0 { session.pendingDeletion = nil } }
        ), presenting: session.pendingDeletion) { timer in
            Button("Delete", role: .destructive) { session.delete(timer) }
            Button("Keep timer", role: .cancel) {}
        } message: { Text(verbatim: $0.displayTitle) }
        .sheet(item: $session.editing) { draft in
            DesktopEditor(timer: draft.timer, quick: draft.quick, photos: session.photos) { session.save($0, slides: $1) }
        }
        .sheet(item: Binding(get: { session.export.setup }, set: { session.export.setup = $0 })) { setup in
            DesktopExportSetup(setup: setup) { duration in session.export.chooseFile(for: setup, seconds: duration) }
        }
        .alert("Export video", isPresented: Binding(
            get: { session.export.errorMessage != nil },
            set: { if !$0 { session.export.errorMessage = nil } }
        )) {
            Button("Done", role: .cancel) {}
        } message: { Text(session.export.errorMessage ?? "") }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let progress = session.export.progress {
                HStack(spacing: 12) {
                    Text("Exporting video…")
                    ProgressView(value: max(0, min(1, progress))).frame(maxWidth: 170)
                    Button("Cancel") { session.export.cancel() }
                }.padding(10).frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            } else if let url = session.export.saved {
                HStack {
                    Label("Video saved", systemImage: "checkmark.circle")
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }.padding(10).frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("Timers").font(.system(.title2, design: .rounded, weight: .bold))
                Spacer(minLength: 0)
                Button { session.showingFeedback = true } label: { Image(systemName: "bubble.left") }
                    .help(tr("Feedback"))
                    .accessibilityLabel(Text(tr("Feedback")))
                Button { session.editing = .new } label: {
                    Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.mint)
                }
                .help(tr("New timer"))
                .accessibilityLabel("New timer")
                .accessibilityIdentifier("desktop-new-timer")
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 18).padding(.top, 16)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 9) {
                        ForEach(session.library.timers) { timer in
                            DesktopTimerRow(timer: timer, photos: session.photos,
                                            selected: session.selection == timer.id) {
                                session.open(timer)
                            }
                            .contextMenu {
                                Button(tr("Edit") + "…") { session.editing = .init(timer: timer) }
                                Button("Delete", role: .destructive) { session.pendingDeletion = timer }
                            }
                            .id(timer.id)
                        }
                    }.padding(.horizontal, 10).padding(.bottom, 10)
                }
                .onChange(of: session.selection, initial: true) { _, selected in
                    if let selected { reader.scrollTo(selected) }
                }
            }
        }
        .frame(width: 218)
        .background(Color(red: 0.075, green: 0.09, blue: 0.14))
    }
}

private struct DesktopTimerRow: View {
    let timer: Countdown
    let photos: DesktopPhotos
    let selected: Bool
    let open: () -> Void
    @State private var hovering = false

    private var title: String {
        if timer.automaticTitle == true {
            if timer.eventPreset != nil, let event = timer.playbackEventName { return event }
            if !photos.sequence(for: timer.id).photos.isEmpty { return tr("Photos") }
            if timer.randomLook == true { return tr("Random") }
            return timer.theme == .coaster ? timer.rideLook.layout.title : timer.theme.title
        }
        return timer.displayTitle
    }

    var body: some View {
        Button(action: open) {
            ZStack(alignment: .leading) {
                DesktopArtwork(timer: timer, slides: photos.sequence(for: timer.id), photos: photos)
                LinearGradient(colors: [.clear, .black.opacity(0.86)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading) {
                    status
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.black.opacity(0.64), in: Capsule())
                    Spacer(minLength: 0)
                    Text(verbatim: title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                .padding(10)
            }
            .frame(height: 101)
            .foregroundStyle(.white)
            .clipShape(.rect(cornerRadius: 13))
            .overlay {
                RoundedRectangle(cornerRadius: 13)
                    .strokeBorder(selected ? .mint : .white.opacity(hovering ? 0.8 : 0.12),
                                  lineWidth: selected || hovering ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var status: some View {
        if timer.kind == .date {
            Label(timer.targetLabel(compact: true), systemImage: "calendar")
        } else if timer.ready == true {
            Label(Local.duration(timer.durationSeconds), systemImage: "play.fill")
        } else {
            TimelineView(.periodic(from: timer.beganAt, by: 1)) { context in
                let sample = timer.sample(at: context.date)
                if sample.done {
                    Label(Local.duration(timer.durationSeconds), systemImage: "arrow.counterclockwise")
                } else {
                    Label(sample.clock, systemImage: timer.isPaused ? "pause.fill" : "timer")
                        .accessibilityLabel((timer.isPaused ? tr("Paused") : tr("Running")) + " · " + sample.spokenRemaining)
                }
            }
        }
    }
}

private struct DesktopQuickStart: View {
    @Bindable var session: DesktopSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let durations = [30, 60, 300, 600, 1200]

    var body: some View {
        let preview = session.quick.timer(at: .now)
        let sample = preview.sample(at: preview.beganAt)
        ZStack {
            if let image = MacBackdrop.plate(preview.theme == .goodnight ? .clockMoonCastle : preview.theme) {
                Color.black.overlay { Image(nsImage: image).resizable().scaledToFill() }.clipped()
                    .accessibilityHidden(true)
            } else {
                TimerArtwork(timer: preview)
            }
            LinearGradient(colors: [.clear, .black.opacity(0.18), .black.opacity(0.61)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 20) {
                Button { session.showingBackgrounds = true } label: {
                    HStack {
                        Image(systemName: "photo.on.rectangle.angled")
                        Text(verbatim: preview.theme.title)
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                }
                .buttonStyle(DesktopAction())
                .help(tr("Background"))
                .accessibilityLabel(tr("Background") + " · " + preview.theme.title)
                .accessibilityIdentifier("desktop-quick-background")

                Text(verbatim: sample.clock)
                    .environment(\.layoutDirection, .leftToRight)
                    .font(.system(size: 124, weight: .heavy, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                    .contentTransition(reduceMotion ? .identity : .numericText())
                    .accessibilityLabel(sample.spokenRemaining)

                ViewThatFits(in: .horizontal) {
                    presets(compact: false)
                    presets(compact: true)
                }
                HStack(spacing: 14) {
                    Button {
                        session.startQuick()
                    } label: {
                        Label("Start", systemImage: "play.fill")
                            .frame(minWidth: 104).padding(.vertical, 4)
                    }
                    .buttonStyle(DesktopAction(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("desktop-start")
                    Button {
                        session.editing = .init(timer: nil, quick: session.quick)
                    } label: {
                        Label("Edit timer", systemImage: "slider.horizontal.3").padding(.vertical, 4)
                    }
                    .buttonStyle(DesktopAction())
                    .accessibilityIdentifier("desktop-quick-edit")
                }
                .padding(.top, 5)
            }
            .padding(20)
        }
    }

    private func presets(compact: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(durations, id: \.self) { seconds in
                let selected = session.quick.seconds == seconds
                let title = Local.duration(seconds)
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                        session.quick.seconds = seconds
                    }
                } label: {
                    Text(verbatim: compact ? TimerSample(seconds: seconds, elapsed: 0).clock : title)
                        .lineLimit(1).monospacedDigit()
                }
                .buttonStyle(DesktopAction(selected: selected))
                .accessibilityLabel(title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("desktop-quick-\(seconds == 30 ? "30s" : String(seconds / 60))")
            }
        }
    }
}

private struct DesktopPlayer: View {
    let timer: Countdown
    let sequence: PhotoSlides
    let photos: DesktopPhotos
    @Binding var spectacle: DateSpectacle
    let playPause: () -> Void
    let restart: () -> Void
    let adjust: (TimeInterval) -> Void
    let edit: () -> Void
    let back: () -> Void
    let export: () -> Void
    let canExport: Bool
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.scenePhase) private var scenePhase

    private func toolbar(_ sample: TimerSample) -> some View {
        HStack {
            Button("Timers", systemImage: "chevron.backward", action: back)
                .buttonStyle(DesktopAction())
                .help(tr("Timers"))
                .accessibilityIdentifier("desktop-back-to-timers")
            Text(verbatim: timer.playbackEventName ?? timer.displayTitle)
                .font(.system(.headline, design: .rounded, weight: .bold)).lineLimit(2)
                .shadow(color: .black.opacity(0.6), radius: 4)
            Spacer()
            if timer.kind == .date && !sample.done {
                Button(tr("Light Show"), systemImage: spectacle.isPlaying ? "pause.fill" : "play.fill", action: playPause)
                    .labelStyle(.iconOnly)
                    .buttonStyle(DesktopAction(selected: spectacle.isPlaying))
                    .help(tr("Light Show"))
                    .accessibilityValue(Text(tr(spectacle.isPlaying ? "On" : "Off")))
                    .accessibilityIdentifier("desktop-date-spectacle")
            }
            Button("Export video", systemImage: "film", action: export)
                .buttonStyle(DesktopAction())
                .help(tr("Export video"))
                .accessibilityLabel("Export video")
                .accessibilityIdentifier("desktop-export-video")
                .disabled(!canExport)
            Button("Edit", systemImage: "slider.horizontal.3", action: edit)
                .buttonStyle(DesktopAction())
                .help(tr("Edit"))
                .accessibilityIdentifier("desktop-edit-timer")
        }
    }

    var body: some View {
        TimelineView(.periodic(from: timer.beganAt, by: timer.isNewYear && !reducedMotion && !timer.isPaused ? 1.0/30 : 1)) { timeline in
            let sample = timer.sample(at: timeline.date)
            ZStack {
                let celebrating = timer.isNewYear && NewYearState(timer:timer,now:timeline.date).celebrationAge != nil
                    || (timer.theme == .beams && sample.done && sequence.photos.isEmpty
                        && timeline.date.timeIntervalSince(timer.dueAt) < SceneryFall.start)
                let animated = scenePhase == .active && timer.animatesLandscape && !timer.isPaused && (!sample.done || celebrating) && !reducedMotion
                if sequence.photos.isEmpty {
                    MacBackdrop(timer: timer, sample: sample, now: timeline.date, motion: animated, reducedMotion: reducedMotion)
                } else {
                    Atmosphere(theme: timer.theme, ambient: false, elapsed: sample.elapsed, complete: sample.done, fullBleed: false)
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !animated)) { frame in
                        let local = min(timer.dueAt, timer.pausedAt ?? frame.date).timeIntervalSince(timer.beganAt)
                        DesktopSlides(sequence: sequence, photos: photos, seconds: local,
                                      reduceMotion: reducedMotion || !timer.animatesLandscape)
                    }
                    LinearGradient(colors: [.black.opacity(0.4), .black.opacity(0.25), .black.opacity(0.63)],
                                   startPoint: .top, endPoint: .bottom)
                        .accessibilityHidden(true)
                }
                DateSpectacleLayer(show: spectacle, timer: timer, now: timeline.date)
                VStack(spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        toolbar(sample)
                        toolbar(sample).labelStyle(.iconOnly)
                    }
                    Group {
                        if timer.isNewYear {
                            NewYearReadout(timer: timer, now: timeline.date, identifier: "desktop-full-readout")
                        } else if sample.done && timeline.date.timeIntervalSince(timer.dueAt) >= 1 {
                            Label("Finished", systemImage: "checkmark.circle.fill")
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .shadow(color: .black.opacity(0.75), radius: 8)
                                .frame(maxHeight: .infinity)
                        } else if sample.seconds > FinaleDigit.start + 1 {
                            DesktopReadout(timer: timer, sample: sample)
                        } else {
                            LiveReadout(timer: timer, now: timeline.date) { value in
                                DesktopReadout(timer: timer, sample: value)
                            }
                        }
                    }
                    .frame(maxHeight: timer.theme == .hwvh ? 114 : .infinity)
                    .frame(maxHeight: .infinity, alignment: .top)
                    if timer.kind == .duration {
                        ViewThatFits(in: .horizontal) {
                            playbackControls(sample)
                            playbackControls(sample).labelStyle(.iconOnly)
                        }
                    } else {
                        Text(timer.targetLabel() + " · " + timer.targetClock())
                            .font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                    }
                    if timer.showsProgressBar {
                        GeometryReader { space in
                            Capsule().fill(.white.opacity(0.13))
                                .overlay(alignment: .leading) {
                                    Capsule().fill(timer.theme.colors.1).frame(width: space.size.width * sample.elapsed)
                                }
                        }.frame(height: 4).accessibilityHidden(true)
                    }
                }.padding(22)
            }
            .fuseImpact(for: timer, active: sequence.photos.isEmpty && scenePhase == .active)
            .onChange(of: sample.done) { _, done in
                guard done else { return }
                if timer.kind == .date { spectacle = DateSpectacle() }
                Usage.shared.count(.finish)
            }
        }
    }

    private func playbackControls(_ sample: TimerSample) -> some View {
        HStack(spacing: 10) {
            if !sample.done {
                minuteButton(-1).disabled(sample.seconds <= 10)
                let action = timer.isPaused ? tr("Resume") : tr("Pause")
                Button(action, systemImage: timer.isPaused ? "play.fill" : "pause.fill", action: playPause)
                    .buttonStyle(DesktopAction(primary: true))
                    .help(action)
                    .accessibilityIdentifier("desktop-toggle-pause")
                minuteButton(1).disabled(sample.seconds >= Countdown.maximumMinutes * 60)
            }
            Button("Start Over", systemImage: "arrow.counterclockwise", action: restart)
                .buttonStyle(DesktopAction(primary: sample.done))
                .help(tr("Start Over"))
                .accessibilityIdentifier("desktop-reset-timer")
        }
    }

    private func minuteButton(_ delta: Int) -> some View {
        let sign = delta < 0 ? "−" : "+"
        let title = sign + Local.minutes(1, full: true)
        return Button(sign + Local.minutes(1)) { adjust(TimeInterval(delta * 60)) }
            .buttonStyle(DesktopAction())
            .help(title)
            .accessibilityLabel(title)
    }
}

struct DesktopReadout: View {
    let timer: Countdown
    let sample: TimerSample

    var body: some View {
        GeometryReader { space in
            Group {
                if timer.kind == .date {
                    HStack(spacing: 30) {
                        if sample.day > 0 { part(sample.day, label: tr("DAYS")) }
                        part(sample.hour, label: tr("HOURS"))
                        part(sample.minute, label: tr("MINUTES"))
                        part(sample.second, label: tr("SECONDS"))
                    }
                } else {
                    Text(verbatim: sample.clock).environment(\.layoutDirection, .leftToRight)
                }
            }
            .font(.system(size: 110, weight: .black, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
            .visualEffect { content, geometry in
                let glyphs = geometry.size
                let fit = CountdownReadoutFit.scale(requested: timer.textSize.scale, content: glyphs,
                                                    available: .init(width: space.size.width * 0.92,
                                                                     height: space.size.height * 0.83))
                return content.scaleEffect(fit)
            }
            .frame(width: space.size.width, height: space.size.height)
        }
        .shadow(color: .black.opacity(0.65), radius: 9, y: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: timer.kind == .date ? sample.spokenRemaining : sample.clock))
        .accessibilityIdentifier("desktop-full-readout")
    }

    private func part(_ number: Int, label: String) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: Local.digits(number, 2))
            Text(verbatim: label).font(.system(size: 18, weight: .bold, design: .rounded))
        }
    }
}

struct DesktopAction: ButtonStyle {
    var primary = false
    var selected = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded, weight: .bold))
            .foregroundStyle(primary || selected ? Color(red: 0.06, green: 0.15, blue: 0.13) : .white)
            .padding(.horizontal, 15).padding(.vertical, 9)
            .background(primary ? Color.mint : selected ? .white : .black.opacity(0.48), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1))
            .contentShape(.capsule)
            .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.72 : 1)
    }
}
