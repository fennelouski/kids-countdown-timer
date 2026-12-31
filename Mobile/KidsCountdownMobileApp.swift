import SwiftUI
import UIKit

@main
struct KidsCountdownMobileApp: App {
    @UIApplicationDelegateAdaptor(PlaybackOrientationDelegate.self) private var orientationDelegate
    @State private var library: Library

    init() {
        #if DEBUG
        if let raw = ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_SUITE"],
           let suite = UUID(uuidString: raw),
           let defaults = UserDefaults(suiteName: "KidsCountdownMobileTests-\(suite.uuidString)") {
            let testLibrary = Library(defaults: defaults)
            if ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_DISPLAY"] == "1" {
                let manifest = Bundle.main.infoDictionary?["UIApplicationSceneManifest"] as? [String: Any]
                let roles = manifest?["UISceneConfigurations"] as? [String: [[String: Any]]]
                let key = UISceneSession.Role.windowExternalDisplayNonInteractive.rawValue
                let name = roles?[key]?.first?["UISceneDelegateClassName"] as? String
                precondition(name == NSStringFromClass(CountdownDisplayDelegate.self))
            }
            if ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_WEB_ORIENTATION"] == "1" {
                testLibrary.save(.duration(title: "WebSling QA", minutes: 5, theme: .webSling, now: .now))
            }
            if ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_HOLIDAYS"] == "1" {
                for theme in [Theme.fuseChristmasTree, .fuseDisco] {
                    testLibrary.save(Countdown(title: theme == .fuseDisco ? "NYE QA" : "Christmas QA",
                                               theme: theme, kind: .date, minutes: 1, beganAt: .now,
                                               dueAt: Date.now.addingTimeInterval(300000)))
                }
            }
            if ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_SCENERY"] == "1" {
                for plate in BehindClockPlate.allCases {
                    precondition(plate.load() != nil, "Missing scenery: \(plate.imageName)")
                }
                for key in ["ClockMotionSource", "CastleStars", "AtollSky"] {
                    precondition(NSDataAsset(name: key)?.data.isEmpty == false, "Missing data: \(key)")
                }
                for (name, theme) in [("Spring", Theme.clockValley), ("Beacon", .clockBeaconBay),
                                      ("Castle", .clockMoonCastle), ("Atoll", .clockAtolls)] {
                    testLibrary.save(Countdown(title: name, theme: theme, kind: .date, minutes: 1,
                                               beganAt: .now, dueAt: Date.now.addingTimeInterval(300000)))
                }
            }
            if let scene = ProcessInfo.processInfo.environment["COUNTDOWN_CAPTURE"],
               let timer = Countdown.screenshotTimer(scene) {
                testLibrary.save(timer)
                testLibrary.remember(timer.id, at: .now)
            }
            testLibrary.refreshStarters(at: .now)
            PreviewCache.preload(testLibrary.timers)
            _library = State(initialValue: testLibrary)
            return
        }
        #endif
        let library = Library()
        library.refreshStarters(at: .now)
        PreviewCache.preload(library.timers)
        _library = State(initialValue: library)
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.environment["KIDS_COUNTDOWN_QA_DISPLAY"] == "1" {
                DisplayPreview()
            } else {
                MobileRoot(library: library).preferredColorScheme(.dark)
            }
            #else
            MobileRoot(library: library).preferredColorScheme(.dark)
            #endif
        }
    }
}

private struct DuoDeviceKey: EnvironmentKey {
    static let defaultValue = false
}

private extension EnvironmentValues {
    var duoDevice: Bool {
        get { self[DuoDeviceKey.self] }
        set { self[DuoDeviceKey.self] = newValue }
    }
}

// Remember the hardware capability, not the current angle. The window may
// occupy only one side of the inner display or switch to the cover.
private struct MobileRoot: View {
    let library: Library
    @State private var hasHinge = false

    var body: some View {
        if #available(iOS 27.1, *) {
            MobileLibrary(library: library)
                .environment(\.duoDevice, hasHinge)
                .onHingeChange(isEnabled: !hasHinge) { _, context in
                    if context.hinge != nil { hasHinge = true }
                }
        } else {
            MobileLibrary(library: library)
        }
    }
}

private extension DuoPanes {
    init?(_ proxy: GeometryProxy, expand: Bool = false) {
        guard #available(iOS 27.1, *) else { return nil }
        self.init(size: proxy.size, division: proxy.reservedRegions(kind: .division).first?.frame, expand: expand)
    }
}

private extension View {
    func inPane(_ rect: CGRect) -> some View {
        frame(width: rect.width, height: rect.height)
            .clipped().position(x: rect.midX, y: rect.midY)
    }

    @ViewBuilder func duoSheet(_ enabled: Bool) -> some View {
        if #available(iOS 27.1, *), enabled {
            self.presentationSizing(.page)
        } else {
            self
        }
    }
}

private struct DuoWorkspace<Content: View, Preview: View>: View {
    @Environment(\.duoDevice) private var duo
    var enabled = true
    @ViewBuilder let content: () -> Content
    @ViewBuilder let preview: () -> Preview

    var body: some View {
        if duo && enabled {
            GeometryReader { proxy in
                let panes = DuoPanes(proxy, expand: true)
                content().inPane(panes?.desk ?? CGRect(origin: .zero, size: proxy.size))
                if let panes {
                    preview()
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .padding(12)
                        .inPane(panes.scene)
                }
            }
        } else {
            content()
        }
    }
}

private struct DuoPreview: View {
    let timer: Countdown
    let date: Date

    var body: some View {
        let sample = timer.sample(at: date)
        ZStack {
            MobileWorld(timer: timer, sample: sample, date: date, preview: true)
                .allowsHitTesting(false)
            LinearGradient(colors: [.black.opacity(0.42), .clear, .black.opacity(0.65)],
                           startPoint: .top, endPoint: .bottom)
            MobileReadout(sample: sample, kind: timer.kind, size: timer.textSize)
            VStack {
                Label(timer.mobileTitle, systemImage: timer.mobileIcon)
                    .font(.headline).lineLimit(2)
                Spacer()
            }.padding(18)
        }
        .foregroundStyle(.white)
        .accessibilityHidden(true)
    }
}

private struct MobileLibrary: View {
    @Environment(\.duoDevice) private var duo
    @State private var feedback = false
    @State private var featuredID: UUID?
    private var featured: Countdown? {
        let id = featuredID ?? library.lastPlayedID
        return library.timers.first { $0.id == id } ?? library.timers.first
    }
    let library: Library
    @State private var editor: EditorRoute?
    @State private var playing: Countdown?
    @State private var openAfterEditing: Countdown?
    @Environment(\.scenePhase) private var scenePhase

    private struct EditorRoute: Identifiable {
        let id = UUID()
        var original: Countdown?
    }

    var body: some View {
        NavigationStack {
            DuoWorkspace(enabled: featured != nil) {
                TimerLibraryContent(library: library, featured: featured,
                                    newTimer: newTimer, feedback: { feedback = true },
                                    open: open, edit: { editor = EditorRoute(original: $0) })
            } preview: {
                if let featured, playing == nil, editor == nil {
                    Button {
                        open(featured)
                    } label: {
                        TimelineView(.periodic(from: .now, by: 1)) { tick in
                            let reset = featured.kind == .duration && !library.canResume(featured, at: tick.date)
                            DuoPreview(timer: featured, date: reset ? featured.beganAt : tick.date)
                        }
                        .overlay(alignment: .bottom) {
                            Image(systemName: "play.fill").font(.title3)
                                .padding(15).background(.ultraThinMaterial, in: Circle()).padding(14)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(featured.mobileTitle)
                    .accessibilityIdentifier("mobile-featured-timer")
                }
            }
            .background(CountdownPalette.sky.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .background {
                MobileShortcuts(enabled: scenePhase == .active && editor == nil && playing == nil && !feedback,
                                       perform: newTimer)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
            }
            .modifier(FeedbackPrompt(active: editor == nil && playing == nil && !feedback))
            .sheet(isPresented: $feedback) { FamilyFeedback() }
            .task { Usage.shared.launched() }
            .modifier(StarterRefresh { library.refreshStarters(at: .now) })
            .sheet(item: $editor, onDismiss: {
                playing = openAfterEditing
                openAfterEditing = nil
            }) { route in
                MobileEditor(original: route.original,
                             preservingRun: route.original.map { library.canResume($0, at: .now) } ?? false,
                             onSave: saveAndOpen).duoSheet(duo)
            }
            .fullScreenCover(item: $playing, onDismiss: {
                UIApplication.shared.isIdleTimerDisabled = false
                library.refreshStarters(at: .now)
            }) { timer in
                MobilePlayer(timer: timer, library: library)
                    .onAppear { featuredID = timer.id }
            }
        }
    }

    private func open(_ timer: Countdown) {
        guard editor == nil, playing == nil else { return }
        Usage.shared.opened(timer)
        playing = library.open(timer, at: .now)
    }

    private func newTimer() {
        guard scenePhase == .active, editor == nil, playing == nil, !feedback else { return }
        editor = EditorRoute()
    }

    private func saveAndOpen(_ timer: Countdown) {
        Usage.shared.count(editor?.original == nil ? .create : .edit)
        Usage.shared.opened(timer)
        library.saveOnPhone(timer)
        library.remember(timer.id, at: .now)
        openAfterEditing = timer
    }
}

/// Scope keyboard input to the active screen without adding hidden controls.
private struct MobileShortcuts: UIViewRepresentable {
    let enabled: Bool
    let perform: () -> Void
    var restart: (() -> Void)? = nil
    var pauseTitle: String? = nil

    func makeUIView(context: Context) -> Receiver { Receiver() }

    func updateUIView(_ view: Receiver, context: Context) {
        view.perform = perform
        view.restart = restart
        view.pauseTitle = pauseTitle
        if view.enabled != enabled {
            view.enabled = enabled
            view.refreshFocus()
        }
    }

    static func dismantleUIView(_ view: Receiver, coordinator: Void) {
        view.enabled = false
        view.refreshFocus()
    }

    final class Receiver: UIView {
        var enabled = false
        var perform: (() -> Void)?
        var restart: (() -> Void)?
        var pauseTitle: String?
        override var canBecomeFirstResponder: Bool { enabled }

        override var keyCommands: [UIKeyCommand]? {
            guard enabled else { return [] }
            var commands: [UIKeyCommand] = []
            if let pauseTitle {
                let pause = UIKeyCommand(input: " ", modifierFlags: [], action: #selector(runCommand))
                pause.discoverabilityTitle = pauseTitle
                pause.wantsPriorityOverSystemBehavior = true
                commands.append(pause)
            }
            if restart != nil {
                let startOver = UIKeyCommand(input: "r", modifierFlags: .command, action: #selector(restartTimer))
                startOver.discoverabilityTitle = tr("Start Over")
                commands.append(startOver)
            }
            if !commands.isEmpty { return commands }
            let command = UIKeyCommand(input: "n", modifierFlags: .command, action: #selector(runCommand))
            command.discoverabilityTitle = tr("New timer")
            command.wantsPriorityOverSystemBehavior = true
            return [command]
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            refreshFocus()
        }

        func refreshFocus() {
            if !enabled {
                if isFirstResponder { resignFirstResponder() }
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.enabled, self.window?.isKeyWindow == true, !self.isFirstResponder else { return }
                self.becomeFirstResponder()
            }
        }

        @objc private func restartTimer() {
            if enabled { restart?() }
        }

        @objc private func runCommand() {
            if enabled { perform?() }
        }
    }
}

private struct MobileEditor: View {
    let original: Countdown?
    let preservingRun: Bool
    let onSave: (Countdown) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var durationSeconds: Int
    @State private var showingMinuteEntry = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var kind: Kind
    @State private var target: Date
    @State private var theme: Theme
    @State private var ride: RideAppearance
    @State private var material: FuseMaterial?
    @State private var random: Bool
    @State private var webLook: WebSlingLook
    @State private var hwvhTrack: HWvHTrack?
    @State private var textSize: CountdownTextSize
    @State private var motion: Bool
    @State private var media: BackgroundMedia?
    @State private var pendingImport: ImportedBackground?
    @State private var request: BackgroundSource?
    @State private var importFailed = false
    @State private var showingBackgrounds = false
    @State private var draftID = UUID()
    @State private var draftSeed = UInt32.random(in: .min ... .max)

    init(original: Countdown?, preservingRun: Bool, onSave: @escaping (Countdown) -> Void) {
        self.original = original
        self.preservingRun = preservingRun
        self.onSave = onSave
        _name = State(initialValue: original?.automaticTitle == true ? "" :
                        original?.starterKey == nil ? original?.title ?? "" : original?.displayTitle ?? "")
        _media = State(initialValue: original?.backgroundMedia)
        _durationSeconds = State(initialValue: original.flatMap { $0.kind == .duration ? $0.durationSeconds : nil } ?? 300)
        _kind = State(initialValue: original?.kind ?? .duration)
        if let original, original.kind == .date, original.dueAt > .now {
            _target = State(initialValue: original.dueAt)
        } else {
            _target = State(initialValue: Date.now.addingTimeInterval(3600))
        }
        _ride = State(initialValue: original?.rideLook ?? RideAppearance(seed: .random(in: .min ... .max), inversions: .couple))
        _material = State(initialValue: original?.fuseMaterial)
        _random = State(initialValue: original?.randomLook == true)
        _theme = State(initialValue: original?.theme ?? .beams)
        _webLook = State(initialValue: original?.webSlingLook ?? .init(world: .meadow, activity: .cabin))
        _hwvhTrack = State(initialValue: original?.hwvhTrack)
        _textSize = State(initialValue: original?.textSize ?? .standard)
        _motion = State(initialValue: original?.animatesLandscape ?? true)
    }

    var body: some View {
        NavigationStack {
            DuoWorkspace {
                Form {
                    let timer = draft(at: .now)
                    Section {
                        previewCard(timer)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                    Section {
                        Picker("Timer", selection: $kind) {
                            Text("Timer").tag(Kind.duration)
                            Text("Date").tag(Kind.date)
                        }
                        .pickerStyle(.segmented)
                        if kind == .duration {
                            durationChoices
                        } else {
                            DatePicker("Date", selection: $target, in: Date.now...)
                        }
                        TextField("Timer name", text: $name)
                            .accessibilityIdentifier("mobile-name")
                            .submitLabel(.done)
                        TimerDescriptionField(title: $name, kind: $kind, target: $target, theme: $theme,
                                              size: $textSize, random: $random) { durationSeconds = $0 * 60 }
                    }
                    if media == nil {
                        Section {
                            SceneOptions(timer: timer, ride: $ride, material: $material, webLook: $webLook,
                                         hwvhTrack: $hwvhTrack, random: $random)
                        }
                    }
                    Section {
                        Picker("Countdown size", selection: $textSize) {
                            ForEach(CountdownTextSize.allCases, id: \.self) { size in Text(size.label).tag(size) }
                        }
                        if media?.isVideo != false {
                            Toggle("Animated", isOn: $motion)
                        }
                    }
                    BackgroundChoices(selection: $media, pending: $pendingImport,
                                      request: $request, failed: $importFailed)
                }
                .tint(CountdownPalette.mint)
                .scrollDismissesKeyboard(.interactively)
                .scrollContentBackground(.hidden)
                .background(CountdownPalette.sky.ignoresSafeArea())
                .listSectionSpacing(16)
                .safeAreaInset(edge: .bottom, spacing: 0) { startButton }
            } preview: {
                TimelineView(.periodic(from: .now, by: 1)) { tick in
                    DuoPreview(timer: draft(at: tick.date), date: tick.date)
                        .id(webLook)
                }
            }
            .modifier(FeedbackPrompt(active: !showingMinuteEntry && request == nil))
            .navigationTitle(tr(original == nil ? "New timer" : "Edit timer"))
            .navigationBarTitleDisplayMode(.inline)
            .task(id: request) {
                guard let importing = request else { return }
                do {
                    let loaded = try await importing.imported()
                    try Task.checkCancellation()
                    pendingImport = loaded
                    media = loaded.media
                } catch {
                    if !Task.isCancelled { importFailed = true }
                }
                if request == importing { request = nil }
            }
            .alert("Couldn’t open this photo or video.", isPresented: $importFailed) {
                Button("Done", role: .cancel) {}
            }
            .sheet(isPresented: $showingBackgrounds) {
                BackgroundGallery(timer: draft(at: .now), selection: Binding(get: { theme }, set: { theme = $0; random = false }))
            }
            .sheet(isPresented: $showingMinuteEntry) {
                MobileMinuteEntry(initial: durationSeconds < 60 ? "" : String(durationSeconds / 60)) { value in
                    durationSeconds = value * 60
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction) }
            }
        }
    }

    @ViewBuilder private func previewCard(_ timer: Countdown) -> some View {
        let preview = TimerSampleCard {
            ZStack {
                if let media {
                    BackdropPoster(media: media, maxPixels: 844)
                } else {
                    LibraryArtwork(timer: timer)
                }
                MobileReadout(sample: timer.sample(at: timer.beganAt), kind: kind, size: textSize)
            }
        }
        if media == nil {
            let title = random && kind == .duration ? tr("Random") : theme.title
            Button { showingBackgrounds = true } label: {
                preview.overlay(alignment: .bottomLeading) {
                    Label(title, systemImage: "photo.on.rectangle")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(.black.opacity(0.64), in: Capsule())
                        .padding(10)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Background")
            .accessibilityValue(title)
            .accessibilityIdentifier("mobile-background")
        } else {
            preview
        }
    }

    private var durationChoices: some View {
        let choices = [30, 60, 300, 600, 900, 1200, 1800]
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: typeSize.isAccessibilitySize ? 2 : 4)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(choices, id: \.self) { seconds in
                let selected = durationSeconds == seconds
                Button { durationSeconds = seconds } label: {
                    Text(Local.duration(seconds))
                        .lineLimit(1).minimumScaleFactor(0.64)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selected ? CountdownPalette.ink : .white)
                        .background(selected ? CountdownPalette.mint : .white.opacity(0.10), in: Capsule())
                }
                .accessibilityLabel(Local.duration(seconds, full: true))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(seconds == 30 ? "mobile-seconds-30" : "mobile-duration-\(seconds / 60)")
            }
            let custom = !choices.contains(durationSeconds)
            Button { showingMinuteEntry = true } label: {
                Image(systemName: "keyboard")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(custom ? CountdownPalette.ink : CountdownPalette.mint)
                    .background(custom ? CountdownPalette.mint : .white.opacity(0.10), in: Capsule())
            }
            .accessibilityLabel("Minutes")
            .accessibilityValue(Local.duration(durationSeconds, full: true))
            .accessibilityAddTraits(custom ? .isSelected : [])
            .accessibilityIdentifier("mobile-minutes")
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold))
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: durationSeconds)
    }

    private var preservesDuration: Bool {
        preservingRun && kind == .duration && kind == original?.kind && durationSeconds == original?.durationSeconds
    }

    private var startButton: some View {
        let save = original != nil && (kind == .date || preservesDuration)
        let disabled = request != nil || (kind == .date && target <= .now)
        return Button(action: start) {
            Label(tr(save ? "Save changes" : "Start"), systemImage: save ? "checkmark" : "play.fill")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(CountdownPalette.ink)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(CountdownPalette.sun.gradient, in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .accessibilityIdentifier("mobile-start")
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func draft(at now: Date) -> Countdown {
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let limit = kind == .duration ? durationSeconds : 60
        // A custom scene has no coaster, fuse or game-specific behaviors.
        let builtIn = media == nil ? theme : Theme.beams
        var timer = Countdown(id: original?.id ?? draftID, title: label,
                              theme: builtIn, kind: kind, minutes: limit / 60, extraSeconds: limit % 60, beganAt: now,
                              dueAt: kind == .duration ? now.addingTimeInterval(Double(limit)) : target,
                              targetTimeZone: kind == .date ? TimeZone.current.identifier : nil,
                              ride: builtIn == .coaster ? ride : original?.ride, landscapeMotion: motion)
        timer.fuseMaterial = material
        timer.showProgressBarOverride = original?.showProgressBarOverride
        timer.fuseSound = original?.fuseSound
        timer.randomLook = kind == .duration && media == nil && random ? true : nil
        timer.backgroundMedia = media
        timer.automaticTitle = label.isEmpty
        if builtIn == .webSling {
            timer.webSlingLook = webLook
            timer.webSlingSeed = original?.webSlingSeed ?? draftSeed
        } else if builtIn == .hwvh && timer.randomLook != true {
            timer.hwvhTrack = hwvhTrack
            timer.hwvhSeed = original?.hwvhSeed ?? timer.activeHWvHSeed
        }
        timer.textSizeOverride = textSize
        if let original, original.isNewYear, kind == .date, target == original.dueAt, media == nil {
            timer.eventPreset = .newYear
            timer.targetTimeZone = original.targetTimeZone
        } else { timer.recognizeNewYearPreset() }
        return timer
    }

    private func start() {
        let now = Date.now
        guard request == nil, kind != .date || target > now else { return }
        var timer = draft(at: now)
        // Cosmetic edits must not rewind a running clock, unpause it, or
        // change a calendar event's original time zone.
        if let original, original.kind == .date, kind == .date, target == original.dueAt {
            timer.beganAt = original.beganAt
            timer.targetTimeZone = original.targetTimeZone
            timer.eventPreset = timer.backgroundMedia == nil ? original.eventPreset : nil
        } else if let original, preservesDuration, !original.sample(at: now).done {
            timer.beganAt = original.beganAt
            timer.dueAt = original.dueAt
            timer.pausedAt = original.pausedAt
            timer.storySeed = original.storySeed
            timer.fuseSeed = original.fuseSeed
        } else if timer.randomLook == true {
            timer = timer.restarted(at: now)
        }
        pendingImport?.keep()
        dismiss()
        onSave(timer)
    }
}

private enum MobileMinuteValue {
    static func parse(_ draft: String) -> Int? {
        // Reject oversized or partial drafts; never fall back to a previous value.
        guard !draft.isEmpty, draft.count <= String(Countdown.maximumMinutes).count,
              draft.allSatisfy({ $0.isNumber && $0.wholeNumberValue.map { (0...9).contains($0) } == true }),
              let value = Int(draft.compactMap(\.wholeNumberValue).map(String.init).joined()),
              (1...Countdown.maximumMinutes).contains(value) else { return nil }
        return value
    }
}

/// Keeping the keypad in this sheet makes Clear, Delete and Apply reachable
/// on both devices, independent of a system number pad obscuring the form.
private struct MobileMinuteEntry: View {
    let onApply: (Int) -> Void
    @State private var draft: String
    @State private var replaceOnDigit = true
    @FocusState private var keypadFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(initial: String, onApply: @escaping (Int) -> Void) {
        _draft = State(initialValue: initial)
        self.onApply = onApply
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Text(draft.isEmpty ? "—" : localizedDigits(draft))
                    .font(.system(size: 52, weight: .heavy, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .accessibilityIdentifier("mobile-minute-draft")
                Text(Local.digits(1) + "–" + Local.minutes(Countdown.maximumMinutes, full: true))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                    ForEach(["1", "2", "3", "4", "5", "6", "7", "8", "9", "clear", "0", "delete"], id: \.self) { key in
                        Button {
                            if key == "clear" { draft = ""; replaceOnDigit = false }
                            else if key == "delete" { eraseDigit() }
                            else { append(key) }
                        } label: {
                            Group {
                                if key == "delete" { Image(systemName: "delete.backward") }
                                else if key == "clear" { Text("Clear").font(.callout.bold()) }
                                else { Text(localizedDigits(key)).font(.title2.monospacedDigit().bold()) }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(key == "delete" ? tr("Delete") : key == "clear" ? tr("Clear") : localizedDigits(key))
                        .accessibilityIdentifier("mobile-minute-key-\(key)")
                    }
                }
                .frame(maxWidth: 400)
                // Keep numeric keypad order independent of the surrounding text direction.
                .environment(\.layoutDirection, .leftToRight)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .focusable()
            .focused($keypadFocused)
            .onKeyPress(characters: .decimalDigits) { press in
                append(press.characters)
                return .handled
            }
            .onKeyPress(.delete) {
                eraseDigit()
                return .handled
            }
            .task { keypadFocused = true }
            .navigationTitle("Minutes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        guard let value = MobileMinuteValue.parse(draft) else { return }
                        onApply(value)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(MobileMinuteValue.parse(draft) == nil)
                    .accessibilityIdentifier("mobile-apply-minutes")
                }
            }
        }
    }

    private func localizedDigits(_ raw: String) -> String {
        raw.compactMap { $0.wholeNumberValue.map { Local.digits($0) } }.joined()
    }

    private func append(_ digits: String) {
        guard !digits.isEmpty, digits.allSatisfy({ $0.isNumber }) else { return }
        if replaceOnDigit { draft = ""; replaceOnDigit = false }
        // Leave room for one overflow digit so an invalid entry stays visibly invalid.
        let draftLimit = String(Countdown.maximumMinutes).count + 1
        draft = String((draft + digits).prefix(draftLimit))
    }

    private func eraseDigit() {
        replaceOnDigit = false
        if !draft.isEmpty { draft.removeLast() }
    }
}

// Restrict only the window hosting a phone's full-screen autoplay scene.
// External displays and tablets retain their usual orientation support.
@MainActor
private final class PlaybackOrientationDelegate: NSObject, UIApplicationDelegate {
    static weak var landscapeWindow: UIWindow?

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return .all }
        if let window, window === Self.landscapeWindow { return .landscape }
        return .allButUpsideDown
    }
}

private struct PhoneLandscapePlayback: UIViewControllerRepresentable {
    final class Controller: UIViewController {
        private weak var playbackWindow: UIWindow?
        private var enteredInPortrait = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard let window = view.window, let scene = window.windowScene else { return }
            if playbackWindow == nil {
                enteredInPortrait = window.bounds.height > window.bounds.width
                playbackWindow = window
            }
            PlaybackOrientationDelegate.landscapeWindow = window
            invalidateOrientations(window)
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
        }

        func releaseOrientation() {
            guard let window = playbackWindow,
                  window === PlaybackOrientationDelegate.landscapeWindow else { return }
            PlaybackOrientationDelegate.landscapeWindow = nil
            playbackWindow = nil
            invalidateOrientations(window)
            if enteredInPortrait && !UIDevice.current.orientation.isLandscape {
                window.windowScene?.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
            }
        }

        private func invalidateOrientations(_ window: UIWindow) {
            var current = window.rootViewController
            while let controller = current {
                controller.setNeedsUpdateOfSupportedInterfaceOrientations()
                current = controller.presentedViewController
            }
        }
    }

    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}
    static func dismantleUIViewController(_ controller: Controller, coordinator: ()) {
        controller.releaseOrientation()
    }
}

private struct MobilePlayer: View {
    @Environment(\.duoDevice) private var duo
    @State private var timer: Countdown
    let library: Library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var controlsVisible = false
    @State private var selection: PlaybackControl?
    @State private var showingEditor = false
    @State private var display = TimerDisplaySession()

    init(timer: Countdown, library: Library) {
        _timer = State(initialValue: timer)
        self.library = library
    }

    private var landscapeOnly: Bool {
        !duo && timer.theme.isAutoplay && UIDevice.current.userInterfaceIdiom == .phone
    }

    private enum PlaybackControl: Hashable { case pause, restart, edit }

    var body: some View {
        TimelineView(.periodic(from: .now, by: timer.isNewYear && !reduceMotion && !timer.isPaused ? 1.0/30 : 1)) { context in
            let sample = timer.sample(at: context.date)
            ZStack {
                if duo && !timer.isNewYear {
                    duoPlayback(sample: sample, date: context.date)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("mobile-duo-playback")
                } else {
                    standardPlayback(sample: sample, date: context.date)
                }
                if timer.showsProgressBar {
                    Rectangle()
                        .fill(.black.opacity(0.42))
                        .overlay(alignment: .leading) {
                            GeometryReader { edge in
                                Rectangle().fill(timer.theme.colors.1)
                                    .frame(width: edge.size.width * sample.elapsed)
                            }
                        }
                        .frame(height: 5)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier("mobile-edge-progress")
                        .accessibilityLabel("Progress")
                        .accessibilityValue(sample.elapsed.formatted(.percent.precision(.fractionLength(0))))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
            }
            .background {
                if timer.kind == .duration || !sample.done {
                    let title = timer.kind == .date ? "Light Show" : (timer.isPaused ? "Resume" : "Pause")
                    MobileShortcuts(enabled: scenePhase == .active && !showingEditor, perform: playPause,
                                    restart: timer.kind == .duration ? { activate(.restart) } : nil,
                                    pauseTitle: sample.done ? nil : tr(title))
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: sample.done) { _, done in
                if done {
                    selection = nil
                    if timer.kind == .date { display.spectacle = DateSpectacle() }
                    Usage.shared.count(.finish)
                }
            }
            .onChange(of: sample.done, initial: true) { _, done in updateDisplay(complete: done) }
            .onChange(of: timer.isNewYear && sample.done && context.date.timeIntervalSince(timer.dueAt) < (reduceMotion ? NewYearState.reducedCelebrationDuration : NewYearState.celebrationDuration)) { _, _ in updateDisplay(complete:sample.done) }
            .onChange(of: timer.isPaused) { _, _ in updateDisplay(complete: sample.done) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { library.remember(timer.id, at: .now) }
                updateDisplay(complete: sample.done)
            }
        }
        .background {
            if landscapeOnly {
                PhoneLandscapePlayback().frame(width: 0, height: 0)
            }
        }
        .modifier(FeedbackPrompt(active: !showingEditor))
        .onChange(of: display.presenting) { _, active in if active { Usage.shared.count(.airplay) } }
        .modifier(TimerDisplayConnection(session: display, timer: timer))
        .fuseImpact(for: timer, active: scenePhase == .active && !showingEditor)
        .sheet(isPresented: $showingEditor) {
            MobileEditor(original: timer, preservingRun: true) { updated in
                hideControls()
                Usage.shared.count(.edit)
                save(updated)
            }.duoSheet(duo)
        }
        .onDisappear {
            library.remember(timer.id, at: .now)
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func standardPlayback(sample: TimerSample, date: Date) -> some View {
        ZStack {
            if display.presenting {
                // Keep only one live renderer on the device.
                timer.theme.colors.0.ignoresSafeArea()
            } else if landscapeOnly {
                // Keep the portrait frame clear while UIKit rotates or if rotation is unavailable.
                GeometryReader { screen in
                    if screen.size.width > screen.size.height {
                        MobileWorld(timer: timer, sample: sample, date: date)
                    } else {
                        timer.theme.colors.0.overlay(alignment: .bottom) {
                            Image(systemName: "rotate.right")
                                .font(.largeTitle).padding(.bottom, 72)
                        }
                    }
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            } else {
                MobileWorld(timer: timer, sample: sample, date: date)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            if !timer.isNewYear {
                LinearGradient(colors: [.black.opacity(0.56), .black.opacity(0.15), .black.opacity(0.5)],
                               startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                    .opacity(timer.theme == .beams && timer.backgroundMedia == nil && timer.kind == .duration ? 0.42 : 1)
            }
            if !display.presenting {
                DateSpectacleLayer(show: display.spectacle, timer: timer, now: date)
                    .ignoresSafeArea()
            }
            let readout = LiveReadout(timer: timer, now: date) { value in
                MobileReadout(sample: value, kind: timer.kind, size: timer.textSize)
            }
                .allowsHitTesting(false)
            if timer.isNewYear || timer.dueAt.timeIntervalSince(timer.pausedAt ?? date) <= Double(FinaleDigit.start + 1) {
                readout.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if timer.kind == .date {
                GeometryReader { screen in
                    // Center the whole row in the bottom third of the physical display.
                    // Leave equal room above and below it, clear of the home indicator.
                    let insets = screen.safeAreaInsets
                    let height = screen.size.height + insets.top + insets.bottom
                    let center = height * 5 / 6 - insets.top
                    readout
                        .frame(width: screen.size.width, height: max(0, 2 * (screen.size.height - center)))
                        .position(x: screen.size.width / 2, y: center)
                }
            } else {
                VStack(spacing: 0) {
                    if timer.theme.isAutoplay {
                        // Keep the clock between the corner buttons, above the cars.
                        Color.clear.frame(height: timer.theme == .hwvh && !controlsVisible ? 4 : 54)
                    } else { Spacer(minLength: 12) }
                    readout.frame(maxHeight: timer.theme.isAutoplay ? (landscapeOnly && timer.theme == .hwvh ? 78 : 100) : 330)
                    Spacer(minLength: 12)
                }
                .allowsHitTesting(false)
            }
            Color.clear
                .contentShape(Rectangle())
                .gesture(playbackGesture(at: date))
                .accessibilityHidden(true)
                .accessibilityIdentifier("mobile-playback-surface")
            VStack {
                HStack {
                    Button("Library", systemImage: "chevron.backward") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(MobilePlayerButton())
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("mobile-player-library")
                    Spacer(minLength: 8)
                    if !timer.isNewYear && (timer.kind == .date || controlsVisible) {
                        Text(timer.playbackEventName ?? timer.mobileTitle)
                            .font(.system(.headline, design: .rounded))
                            .multilineTextAlignment(.center).lineLimit(2).shadow(radius: 5)
                    }
                    Spacer(minLength: 8)
                    Button(tr(controlsVisible ? "Hide controls" : "Show controls"),
                           systemImage: controlsVisible ? "xmark" : "slider.horizontal.3") {
                        toggleControls()
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(MobilePlayerButton())
                    .accessibilityIdentifier("mobile-player-options")
                }.padding(.horizontal, 18).padding(.top, 8)
                if timer.kind == .date, controlsVisible, !sample.done {
                    dateControls
                }
                Spacer(minLength: 0)
                if timer.kind == .duration || sample.done {
                    playerActions(sample: sample, date: date)
                        .padding(.bottom, 16)
                }
            }
        }
    }

    private func duoPlayback(sample: TimerSample, date: Date) -> some View {
        GeometryReader { proxy in
            let panes = DuoPanes(proxy)
            let size = proxy.size
            let full = CGRect(origin: .zero, size: size)
            let safe = proxy.safeAreaInsets
            let desk = panes?.desk ?? full
            let world = panes?.scene ?? full
            // Only the scene bleeds underneath system bars. The desk uses
            // the safe proposal, including side-mounted controls on Duo.
            let canvas = CGRect(x: -safe.leading, y: -safe.top,
                                width: world.width + safe.leading + (world.width == size.width ? safe.trailing : 0),
                                height: world.height + safe.top + (world.height == size.height ? safe.bottom : 0))
            let folded = panes != nil
            let tall = desk.height > desk.width * 1.25
            let edge = max(8, min(24, desk.width * 0.035))
            ZStack {
                LinearGradient(colors: [timer.theme.colors.0, .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                if !display.presenting {
                    // Keep a single renderer alive across cover, flat and folded layouts.
                    MobileWorld(timer: timer, sample: sample, date: date)
                        .overlay {
                            if !folded {
                                LinearGradient(colors: [.black.opacity(0.48), .black.opacity(0.09), .black.opacity(0.55)],
                                               startPoint: .top, endPoint: .bottom)
                            }
                            DateSpectacleLayer(show: display.spectacle, timer: timer, now: date)
                        }
                        .inPane(canvas)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                Color.clear.contentShape(Rectangle())
                    .gesture(playbackGesture(at: date))
                    .accessibilityHidden(true)
                    .accessibilityIdentifier("mobile-playback-surface")
                VStack(spacing: 8) {
                    if folded || timer.kind == .date || controlsVisible {
                        Text(timer.playbackEventName ?? timer.mobileTitle).font(.system(.headline, design: .rounded))
                            .multilineTextAlignment(.center).lineLimit(2)
                            .shadow(radius: 5)
                    }
                    if !folded && (timer.kind == .date || !timer.theme.isAutoplay) {
                        Spacer(minLength: 0)
                    }
                    LiveReadout(timer: timer, now: date) { value in
                        MobileReadout(sample: value, kind: timer.kind, size: timer.textSize,
                                      expanded: folded || min(size.width, size.height) > 500)
                    }
                        .frame(maxHeight: folded || timer.isNewYear || sample.seconds <= FinaleDigit.start + 1 ? .infinity : desk.height * (timer.theme.isAutoplay ? 0.23 : 0.32))
                    if !folded && timer.kind != .date { Spacer(minLength: 0) }
                }
                .padding(.vertical, edge)
                .padding(.horizontal, tall ? 8 : 12)
                .padding(.top, tall ? 52 : 0)
                .padding(.horizontal, tall ? 0 : min(54, desk.width * 0.12))
                .padding(.bottom, controlsVisible ? 64 : 0)
                .allowsHitTesting(false)
                .inPane(desk)
                VStack(spacing: 0) {
                    let rail = tall ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 8))
                    rail {
                        Button("Library", systemImage: "chevron.backward") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("mobile-player-library")
                        if tall { Spacer() }
                        Button(tr(controlsVisible ? "Hide controls" : "Show controls"),
                               systemImage: controlsVisible ? "xmark" : "slider.horizontal.3", action: toggleControls)
                            .accessibilityIdentifier("mobile-player-options")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(MobilePlayerButton())
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    Spacer(minLength: 0)
                    ScrollView(.horizontal) {
                        playerActions(sample: sample, date: date)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                    .defaultScrollAnchor(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: desk.width - 20)
                }
                .padding(10)
                .inPane(desk)
            }
        }
    }

    private var dateControls: some View {
        HStack {
            control(.pause, "Light Show", icon: display.spectacle.isPlaying ? "pause.fill" : "play.fill")
                .accessibilityValue(tr(display.spectacle.isPlaying ? "On" : "Off"))
            control(.edit, "Edit timer", icon: "pencil")
                .labelStyle(.iconOnly)
        }
    }

    @ViewBuilder private func playerActions(sample: TimerSample, date: Date) -> some View {
        if timer.isNewYear && sample.done {
            Button("Done",systemImage:"checkmark.circle.fill") { dismiss() }
                .labelStyle(.iconOnly).buttonStyle(MobilePlayerButton())
                .accessibilityIdentifier("new-year-skip-celebration")
                .frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,18)
        } else if controlsVisible && !sample.done {
            if timer.kind == .duration {
                HStack(spacing: 6) {
                    control(.restart, "Start Over", icon: "arrow.counterclockwise")
                    minuteAdjustment(-1)
                        .disabled(sample.seconds <= 10)
                    control(.pause, timer.isPaused ? "Resume" : "Pause", icon: timer.isPaused ? "play.fill" : "pause.fill")
                    minuteAdjustment(1)
                        .disabled(sample.seconds >= Countdown.maximumMinutes * 60)
                    control(.edit, "Edit timer", icon: "pencil")
                }
                .labelStyle(.iconOnly)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .padding(8)
                .background(.black.opacity(0.60), in: Capsule())
            } else {
                dateControls
            }
        } else if sample.done, controlsVisible || date.timeIntervalSince(timer.dueAt) >= 1 {
            VStack(spacing: 12) {
                Label("Finished", systemImage: "checkmark.circle.fill")
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .foregroundStyle(.white).shadow(color: .black, radius: 5)
                    .accessibilityIdentifier("mobile-finished")
                HStack {
                    if timer.kind == .duration {
                        control(.restart, "Start Over", icon: "arrow.counterclockwise")
                    }
                    if controlsVisible || timer.kind == .date {
                        control(.edit, "Edit timer", icon: "pencil").labelStyle(.iconOnly)
                    }
                }
            }
            .padding(12)
            .background(.black.opacity(0.58), in: .rect(cornerRadius: 30))
        } else if timer.isPaused {
            control(.pause, "Resume", icon: "play.fill")
        }
    }

    private func minuteAdjustment(_ minutes: Int) -> some View {
        let sign = minutes > 0 ? "+" : "−"
        return Button(sign + Local.digits(1)) { adjust(minutes) }
            .buttonStyle(MobilePlayerButton())
            .accessibilityLabel(sign + Local.minutes(1, full: true))
            .accessibilityIdentifier(minutes > 0 ? "mobile-player-add" : "mobile-player-subtract")
    }

    private func adjust(_ minutes: Int) {
        let next = timer.adjustingRemaining(by: Double(minutes * 60), at: .now)
        guard timer != next else { return }
        Usage.shared.count(.adjust)
        save(next)
    }

    private func playbackGesture(at date: Date) -> some Gesture {
        DragGesture(minimumDistance: 28)
            .exclusively(before: LongPressGesture(minimumDuration: 0.55, maximumDistance: 18)
                .exclusively(before: TapGesture(count: 2).exclusively(before: TapGesture(count: 1))))
            .onEnded { event in
                switch event {
                case .first(let drag): move(by: drag.translation, at: date)
                case .second(.first), .second(.second(.first)): select()
                case .second(.second(.second)): toggleControls()
                }
            }
    }

    private func move(by delta: CGSize, at date: Date) {
        let isComplete = timer.sample(at: date).done
        if abs(delta.width) > abs(delta.height) {
            guard timer.kind == .duration, !isComplete else { return }
            // Match physical remote gestures in both language directions.
            adjust(delta.width < 0 ? 1 : -1)
        } else if controlsVisible {
            var choices: [PlaybackControl] = isComplete ? [] : [.pause]
            if timer.kind == .duration { choices.append(.restart) }
            choices.append(.edit)
            let step = delta.height > 0 ? 1 : -1
            guard let selection, let index = choices.firstIndex(of: selection) else {
                selection = step > 0 ? choices.first : choices.last
                return
            }
            let next = index + step
            self.selection = choices.indices.contains(next) ? choices[next] : nil
        }
    }

    private func select() {
        if controlsVisible, let selection { activate(selection) }
        else { toggleControls() }
    }

    private func toggleControls() {
        controlsVisible.toggle()
        selection = nil
    }

    private func hideControls() {
        controlsVisible = false
        selection = nil
    }

    private func playPause() {
        if timer.kind == .date {
            display.spectacle.toggle(for: timer)
            return
        }
        if !timer.sample(at: .now).done {
            Usage.shared.count(timer.isPaused ? .resume : .pause)
            save(timer.toggledPause(at: .now))
        }
        controlsVisible = true
        selection = nil
    }

    private func activate(_ control: PlaybackControl) {
        switch control {
        case .pause: playPause()
        case .restart:
            hideControls()
            Usage.shared.count(.restart)
            save(timer.restarted(at: .now))
        case .edit: showingEditor = true
        }
    }

    @ViewBuilder private func control(_ item: PlaybackControl, _ label: String, icon: String) -> some View {
        let button = Button(tr(label), systemImage: icon) { activate(item) }
            .buttonStyle(MobilePlayerButton(selected: selection == item, prominent: item == .pause))
            .accessibilityAddTraits(selection == item ? [.isSelected] : [])
        switch item {
        case .pause: button.accessibilityIdentifier(timer.kind == .date ? "mobile-player-light-show" : "mobile-player-pause")
        case .restart: button.accessibilityIdentifier("mobile-player-restart")
        case .edit: button.accessibilityIdentifier("mobile-player-edit")
        }
    }

    private func save(_ next: Countdown) {
        timer = next
        library.saveOnPhone(next)
        library.remember(next.id, at: .now)
    }

    private func updateDisplay(complete: Bool) {
        let celebrating=timer.isNewYear && complete && Date.now.timeIntervalSince(timer.dueAt)<(reduceMotion ? NewYearState.reducedCelebrationDuration:NewYearState.celebrationDuration)
        UIApplication.shared.isIdleTimerDisabled = scenePhase == .active && (!complete || celebrating) && !timer.isPaused
    }
}

private struct MobileReadout: View {
    let sample: TimerSample
    let kind: Kind
    let size: CountdownTextSize
    var expanded = false

    var body: some View {
        GeometryReader { available in
            Group {
                if kind == .date {
                    HStack(spacing: 16) {
                        unit(sample.day, "DAYS")
                        unit(sample.hour, "HOURS")
                        unit(sample.minute, "MINUTES")
                        unit(sample.second, "SECONDS")
                    }
                } else {
                    Text(sample.clock)
                        .environment(\.layoutDirection, .leftToRight)
                        .font(.system(size: 102, weight: .black, design: .rounded).monospacedDigit())
                }
            }
            .fixedSize()
            .visualEffect { view, measured in
                view.scaleEffect(CountdownReadoutFit.scale(
                    requested: size.scale * (expanded ? 1.5 : 1), content: measured.size,
                    available: CGSize(width: available.size.width * 0.90, height: available.size.height * 0.92)))
            }
            .frame(width: available.size.width, height: available.size.height)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.64), radius: 3, y: 2)
        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: kind == .date ? sample.spokenRemaining : sample.clock))
        .accessibilityIdentifier("mobile-readout")
    }

    private func unit(_ value: Int, _ name: String) -> some View {
        VStack(spacing: 4) {
            Text(Local.digits(value)).font(.system(size: 70, weight: .black, design: .rounded).monospacedDigit())
            Text(tr(name)).font(.system(size: 16, weight: .bold))
        }
    }
}

private struct MobilePlayerButton: ButtonStyle {
    var selected = false
    var prominent = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let size: CGFloat = prominent ? 56 : 44
        configuration.label
            .font(.system(.callout, design: .rounded, weight: .bold))
            .padding(.horizontal, 10)
            .frame(minWidth: size, minHeight: size)
            .background(prominent ? CountdownPalette.sun : .black.opacity(0.48), in: Capsule())
            .overlay { Capsule().strokeBorder(.white.opacity(selected ? 1 : 0.20), lineWidth: selected ? 3 : 1) }
            .foregroundStyle(prominent ? CountdownPalette.ink : .white)
            .opacity(!enabled ? 0.42 : configuration.isPressed ? 0.75 : 1)
    }
}

struct MobileWorld: View {
    let timer: Countdown
    let sample: TimerSample
    let date: Date
    var preview = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let motion = !preview && timer.animatesLandscape && !reduceMotion && scenePhase == .active && !timer.isPaused && !sample.done
        let span = timer.dueAt.timeIntervalSince(timer.beganAt)
        let age = !preview && sample.done ? date.timeIntervalSince(timer.dueAt) : nil
        if timer.isNewYear {
            NewYearWorld(state: NewYearState(timer: timer, now: date), motion: !preview && !reduceMotion && scenePhase == .active && !timer.isPaused, showGreeting: false)
        } else if let media = timer.backgroundMedia {
            MediaBackdrop(media: media, timer: timer, done: sample.done, preview: preview)
        } else if timer.theme == .webSling {
            WebSlingAutoplayView(seed: timer.activeWebSlingSeed, look: timer.webSlingLook ?? .init(),
                                 animate: motion, finished: sample.done,
                                 pullBack: !preview && timer.animatesLandscape && !reduceMotion && scenePhase == .active,
                                buildSeconds: timer.kind == .duration ? timer.dueAt.timeIntervalSince(timer.pausedAt ?? (preview ? date : Date())) : nil,
                                buildDeadline: timer.kind == .duration && !preview ? timer.dueAt : nil,
                                runDuration: timer.kind == .duration ? TimeInterval(timer.durationSeconds) : 0)
                .id(timer.activeWebSlingSeed)
        } else if timer.theme == .hwvh {
            if preview {
                HWvHStill(track: timer.hwvhTrack, seed: timer.activeHWvHSeed)
            } else {
                HWvHAutoplayView(timer: timer, now: date, animate: motion)
                    .id(timer.activeHWvHSeed)
            }
        } else if let style = timer.dateIllustration {
            CalendarScene(style: style, animate: motion, finishAge: age)
        } else if let style = timer.burningFuse {
            FuseWorld(style: style, progress: sample.elapsed, animate: motion || (age ?? 9) < 7 && !reduceMotion && scenePhase == .active,
                      completeAge: age, calm: !motion && !sample.done || reduceMotion, span: span,
                      seed: timer.fuseRun, deadline: timer.dueAt, material: timer.activeFuseMaterial)
        } else if timer.theme.isCastle {
            let moving = timer.animatesLandscape && !reduceMotion
            TimelineView(.animation(minimumInterval: 1.0/15, paused: !motion)) { tick in
                let progress = motion ? timer.sample(at: tick.date).elapsed : sample.elapsed
                BedtimeScene(progress: progress, seconds: moving ? progress * span : 0,
                             seed: timer.storySeed ?? timer.fuseRun, still: !moving)
            }
        } else if let plate = timer.theme.behindClockPlate {
            let animated = timer.animatesLandscape && !reduceMotion
            ZStack {
                if plate.supportsMotion || !animated {
                    BehindClockBackdrop(plate: plate, animate: motion, finishAge: age)
                }
                if animated && plate != .valley {
                    TimelineView(.animation(minimumInterval: 1.0/24, paused: !motion)) { tick in
                        let progress = motion ? timer.sample(at: tick.date).elapsed : sample.elapsed
                        SceneryVignette(plate: plate, seconds: progress * span, finishAge: age)
                    }
                }
            }
        } else {
            let show = timer.theme == .beams
            let showCalm = preview || reduceMotion || !timer.animatesLandscape
            let fireworks = show && !showCalm && scenePhase == .active && !timer.isPaused && (age ?? 9) < SceneryFall.start
            MetalWorld(theme: timer.theme, progress: sample.elapsed, animate: motion || fireworks,
                       completeAge: age, calm: show ? showCalm : !motion, span: span,
                       ride: timer.theme == .coaster ? timer.rideLook : nil,
                       rideDeadline: timer.dueAt, ridePausedAt: timer.pausedAt)
        }
    }
}
