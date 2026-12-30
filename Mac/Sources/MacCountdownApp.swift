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
                    .disabled(session.editing != nil)
            }
            CommandMenu("Playback") {
                Button(session.chosen?.isPaused == true ? tr("Resume") : tr("Pause")) { session.pause() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(!session.canPause)
                Button("Start Over") { session.restart() }
                    .keyboardShortcut("r")
                    .disabled(!session.canRestart)
                Button(tr("Export video") + "…") { session.prepareExport() }
                    .keyboardShortcut("e")
                    .disabled(!session.canExport)
                Divider()
                Button("Library") { session.leavePlayback() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .disabled(session.chosen == nil || session.editing != nil)
            }
        }
    }
}

@MainActor @Observable
final class DesktopSession {
    struct Edit: Identifiable {
        var timer: Countdown?
        var id: UUID = UUID()
        static var new: Edit { Edit(timer: nil) }
    }

    let library: Library
    let photos: DesktopPhotos
    let export = DesktopExport()
    var selection: UUID?
    var editing: Edit?

    init(defaults: UserDefaults = .standard, photoDirectory: URL? = nil) {
        library = Library(defaults: defaults)
        photos = DesktopPhotos(defaults: defaults, directory: photoDirectory)
        selection = defaults.string(forKey: "desktop-selection").flatMap(UUID.init(uuidString:))
        self.defaults = defaults
    }

    private let defaults: UserDefaults
    var chosen: Countdown? { library.timers.first { $0.id == selection } }
    var canExport: Bool {
        editing == nil && !export.busy && export.setup == nil &&
            (chosen.map { $0.kind == .duration || !$0.sample(at: .now).done } ?? false)
    }

    func prepareExport() {
        guard canExport, let chosen else { return }
        export.prepare(chosen, using: photos)
    }

    var canRestart: Bool { editing == nil && chosen?.kind == .duration }
    var canPause: Bool {
        guard canRestart, let chosen else { return false }
        return !chosen.sample(at: .now).done
    }

    func leavePlayback() {
        guard editing == nil else { return }
        selection = nil
        defaults.removeObject(forKey: "desktop-selection")
    }

    func open(_ value: Countdown, now: Date = .now) {
        let timer = value.kind == .duration && value.ready == true ? value.restarted(at: now) : value
        if timer != value { library.save(timer) }
        Usage.shared.opened(timer)
        selection = timer.id
        defaults.set(timer.id.uuidString, forKey: "desktop-selection")
    }

    func save(_ value: Countdown, slides: PhotoSlides? = nil) {
        Usage.shared.count(library.timers.contains { $0.id == value.id } ? .edit : .create)
        if let slides { photos.set(slides, for: value.id) }
        library.save(value)
        open(value)
    }

    func add(_ minutes: Int, now: Date = .now) {
        var timer = Countdown.duration(title: "", minutes: minutes, theme: .dusk, now: now)
        timer.automaticTitle = true
        save(timer)
    }

    func pause(now: Date = .now) {
        guard editing == nil, let chosen, chosen.kind == .duration else { return }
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
    @State private var feedback = false
    @Bindable var session: DesktopSession
    @State private var hoveredTimer: UUID?
    private static let quickTimer = Countdown.duration(title: "", minutes: 5, theme: .dusk, now: .now)

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Timers").font(.title2.bold())
                    Spacer()
                    Button { feedback = true } label: { Image(systemName: "bubble.left") }
                        .buttonStyle(.plain).accessibilityLabel(Text(tr("Feedback")))
                    Button { session.editing = .new } label: {
                        Image(systemName: "plus.circle.fill").font(.title3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New timer")
                    .accessibilityIdentifier("desktop-new-timer")
                }
                .padding(.horizontal, 18).padding(.top, 16)
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(session.library.timers) { timer in
                            Button { session.open(timer) } label: {
                                HStack(spacing: 10) {
                                    Text(timer.displayTitle).font(.headline).lineLimit(2)
                                    Spacer(minLength: 0)
                                    if session.selection == timer.id { Image(systemName: "chevron.forward").font(.caption2.bold()) }
                                }
                                .foregroundStyle(.white)
                                .padding(11)
                                .frame(height: 108, alignment: .bottom)
                                .background(LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .center, endPoint: .bottom))
                                .background {
                                    DesktopArtwork(timer: timer, slides: session.photos.sequence(for: timer.id), photos: session.photos)
                                }
                                .clipShape(.rect(cornerRadius: 10))
                                .overlay {
                                    if session.selection == timer.id {
                                        RoundedRectangle(cornerRadius: 10).strokeBorder(.mint, lineWidth: 2)
                                    }
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .onHover { inside in
                                if inside { hoveredTimer = timer.id }
                                else if hoveredTimer == timer.id { hoveredTimer = nil }
                            }
                            .accessibilityAddTraits(session.selection == timer.id ? [.isSelected] : [])
                            .contextMenu {
                                Button(tr("Edit") + "…") { session.editing = .init(timer: timer) }
                                Button("Delete", role: .destructive) { session.delete(timer) }
                            }
                        }
                    }.padding(.horizontal, 7)
                }
            }
            .frame(width: 218)
            .background(Color(red: 0.075, green: 0.09, blue: 0.14))
            Rectangle().fill(.white.opacity(0.09)).frame(width: 1)
            Group {
                if let timer = session.chosen {
                    DesktopPlayer(timer: timer, sequence: session.photos.sequence(for: timer.id), photos: session.photos,
                                  pause: { session.pause() }, restart: { session.restart() },
                                  edit: { session.editing = .init(timer: timer) },
                                  back: { session.leavePlayback() },
                                  export: { session.prepareExport() }, canExport: session.canExport)
                    .id(timer.id)
                } else {
                    empty
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { Usage.shared.launched() }
        .sheet(isPresented: $feedback) { FamilyFeedback() }
        .sheet(item: $session.editing) { draft in
            DesktopEditor(timer: draft.timer, photos: session.photos) { session.save($0, slides: $1) }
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

    private var empty: some View {
        ZStack {
            let featured = session.library.timers.first { $0.id == hoveredTimer } ?? session.library.timers.first ?? Self.quickTimer
            DesktopArtwork(timer: featured, slides: session.photos.sequence(for: featured.id), photos: session.photos)
                .overlay(.black.opacity(0.48))
            VStack(spacing: 18) {
                Image(systemName: "timer").font(.system(size: 58, weight: .light))
                    .foregroundStyle(.mint)
                Text("Ready").font(.system(size: 38, weight: .heavy, design: .rounded))
                HStack(spacing: 12) {
                    ForEach([1, 5, 10, 20], id: \.self) { amount in
                        Button(Local.minutes(amount)) { session.add(amount) }
                            .buttonStyle(DesktopAction())
                            .accessibilityIdentifier("desktop-quick-\(amount)")
                    }
                }
                Button("Create a countdown") { session.editing = .new }
                    .buttonStyle(DesktopAction(primary: true))
            }
            .padding(24)
        }
    }
}

private struct DesktopPlayer: View {
    let timer: Countdown
    let sequence: PhotoSlides
    let photos: DesktopPhotos
    let pause: () -> Void
    let restart: () -> Void
    let edit: () -> Void
    let back: () -> Void
    let export: () -> Void
    let canExport: Bool
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.scenePhase) private var scenePhase

    private var toolbar: some View {
        HStack {
            Button("Timers", systemImage: "chevron.backward", action: back)
                .buttonStyle(DesktopAction())
                .accessibilityIdentifier("desktop-back-to-timers")
            Text(timer.displayTitle)
                .font(.headline).lineLimit(2)
            Spacer()
            Button("Export video", systemImage: "film", action: export)
                .buttonStyle(DesktopAction())
                .accessibilityLabel("Export video")
                .accessibilityIdentifier("desktop-export-video")
                .disabled(!canExport)
            Button("Edit", systemImage: "slider.horizontal.3", action: edit)
                .buttonStyle(DesktopAction())
                .accessibilityIdentifier("desktop-edit-timer")
        }
    }

    var body: some View {
        TimelineView(.periodic(from: timer.beganAt, by: 1)) { timeline in
            let sample = timer.sample(at: timeline.date)
            ZStack {
                let animated = scenePhase == .active && timer.animatesLandscape && !timer.isPaused && !sample.done && !reducedMotion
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
                VStack(spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        toolbar
                        toolbar.labelStyle(.iconOnly)
                    }
                    LiveReadout(timer: timer, now: timeline.date) { value in
                        DesktopReadout(timer: timer, sample: value)
                    }
                    .frame(maxHeight: timer.theme == .hwvh ? 114 : .infinity)
                    .frame(maxHeight: .infinity, alignment: .top)
                    if timer.kind == .duration {
                        HStack(spacing: 14) {
                            if !sample.done {
                                Button(timer.isPaused ? tr("Resume") : tr("Pause"),
                                       systemImage: timer.isPaused ? "play.fill" : "pause.fill", action: pause)
                                    .buttonStyle(DesktopAction(primary: true))
                                    .accessibilityIdentifier("desktop-toggle-pause")
                            }
                            Button("Start Over", systemImage: "arrow.counterclockwise", action: restart)
                                .buttonStyle(DesktopAction(primary: sample.done))
                                .accessibilityIdentifier("desktop-reset-timer")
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
            .onChange(of: sample.done) { _, done in if done { Usage.shared.count(.finish) } }
        }
    }
}

struct DesktopReadout: View {
    let timer: Countdown
    let sample: TimerSample

    var body: some View {
        GeometryReader { space in
            Group {
                if timer.kind == .date {
                    VStack(spacing: 7) {
                        Text(verbatim: sample.clock).environment(\.layoutDirection, .leftToRight)
                        Text(sample.spokenRemaining).font(.system(size: 20, weight: .semibold))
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
}

struct DesktopAction: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.body, design: .rounded, weight: .bold))
            .foregroundStyle(primary ? Color(red: 0.06, green: 0.15, blue: 0.13) : .white)
            .padding(.horizontal, 15).padding(.vertical, 9)
            .background(primary ? Color.mint : Color.white.opacity(0.12), in: .capsule)
            .overlay(Capsule().strokeBorder(.white.opacity(0.13), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
