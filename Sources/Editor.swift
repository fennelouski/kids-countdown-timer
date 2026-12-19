import SwiftUI

struct EditorScreen: View {
    let dismiss: () -> Void
    let save: (Countdown) -> Void
    let editing: Countdown?

    init(editing: Countdown? = nil, dismiss: @escaping () -> Void, save: @escaping (Countdown) -> Void) {
        self.editing = editing
        self.dismiss = dismiss
        self.save = save
        if let editing {
            _kind = State(initialValue: editing.kind)
            _title = State(initialValue: editing.title)
            _minutes = State(initialValue: editing.minutes)
            _target = State(initialValue: editing.dueAt)
            _chosenTheme = State(initialValue: editing.theme)
            _ride = State(initialValue: editing.rideLook)
        }
    }

    @State private var kind: Kind = .duration
    @State private var title = ""
    @State private var minutes = 10
    @State private var event = EventPreset.custom
    @State private var target = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)
    @State private var chosenTheme: Theme?
    @State private var showingLooks = false
    @State private var showingRideChoices = false
    @FocusState private var saveFocused: Bool
    @State private var ride = RideAppearance(seed: UInt64.random(in: .min ... .max))
    @FocusState private var nameFocused: Bool

    private var cleanTitle: String {
        let custom = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(70))
        return custom.isEmpty ? (kind == .duration ? "Quick countdown" : (event == .custom ? "My big day" : event.rawValue)) : custom
    }
    private var eventCalendar: Calendar {
        var calendar = Calendar.current
        if let identifier = editing?.targetTimeZone, let zone = TimeZone(identifier: identifier) {
            calendar.timeZone = zone
        }
        return calendar
    }
    private var eventTime: String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.timeZone = eventCalendar.timeZone
        return formatter.string(from: target)
    }
    private var eventDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE, MMM d, yyyy"
        formatter.timeZone = eventCalendar.timeZone
        return formatter.string(from: target)
    }
    private var suggested: Theme { Theme.suggest(for: cleanTitle, kind: kind) }
    private var theme: Theme { chosenTheme ?? suggested }
    private var valid: Bool { !cleanTitle.isEmpty && (kind == .duration || target > .now) }

    var body: some View {
        ZStack {
            Atmosphere(theme: theme, ambient: false, elapsed: 0.23, complete: false)
            HStack(alignment: .top, spacing: 56) {
                VStack(alignment: .leading, spacing: 14) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text(editing == nil ? "Create a countdown" : "Edit countdown")
                                .font(.system(size: 55, weight: .black, design: .rounded))
                            HStack {
                                ForEach(Kind.allCases) { option in
                                    Button { kind = option } label: {
                                        Label(option.title, systemImage: option == .duration ? "timer" : "calendar")
                                    }
                                    .buttonStyle(SoftButtonStyle(active: kind == option))
                                    .accessibilityAddTraits(kind == option ? [.isSelected] : [])
                                    .accessibilityIdentifier("kind-\(option.rawValue)")
                                }
                            }.focusSection()
                            TextField(kind == .date ? "What are we counting down to?" : "Name the timer", text: $title)
                                .accessibilityIdentifier("timer-name").focused($nameFocused)
                            if kind == .duration { durationControls } else { dateControls }
                            Button {
                                showingLooks = true
                            } label: {
                                Label("Choose a look", systemImage: "paintpalette")
                            }.buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-theme")
                            if theme == .coaster { rideControls }
                        }.padding(10)
                    }
                    HStack(spacing: 20) {
                        Button("Back", action: dismiss).buttonStyle(SoftButtonStyle())
                            .accessibilityIdentifier("timer-editor-back")
                        Button(action: finish) {
                            Text(editing == nil ? "Save and start" : "Save changes")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(SoftButtonStyle(active: true))
                            .accessibilityIdentifier("timer-save").disabled(!valid).focused($saveFocused)
                    }.padding(.horizontal, 10).focusSection()
                }
                VStack(alignment: .leading, spacing: 17) {
                    Text("THE BACKGROUND").font(.system(size: 18, weight: .heavy)).tracking(4).foregroundStyle(.mint)
                    ZStack {
                        Atmosphere(theme: theme, ambient: false, elapsed: 0.23, complete: false, fullBleed: false)
                        Image(systemName: theme.icon).font(.system(size: 61, weight: .semibold))
                            .foregroundStyle(theme.colors.1)
                            .shadow(radius: 12)
                    }
                    .frame(height: 192).clipShape(.rect(cornerRadius: 26))
                    Text(theme == .coaster ? ride.layout.title : theme.title).font(.system(size: 35, weight: .heavy, design: .rounded))
                    Text(theme == .coaster ? "\(ride.scenery.title) · \(ride.paint.title)" : chosenTheme == nil ? "Suggested from the timer name. Change it anytime before saving." : "You picked this look.")
                        .font(.system(size: 22, weight: .medium)).foregroundStyle(.white.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 414, alignment: .leading)
                .padding(29)
                .background(Color.black.opacity(0.57), in: RoundedRectangle(cornerRadius: 35))
                .overlay { RoundedRectangle(cornerRadius: 35).strokeBorder(.white.opacity(0.16)) }
            }
            .padding(.horizontal, 65).padding(.vertical, 46)
            .background(Color(red: 0.03, green: 0.06, blue: 0.14).opacity(0.89))
            .disabled(showingRideChoices).accessibilityHidden(showingRideChoices)
            if showingRideChoices {
                RideOptionsScreen(ride: $ride, close: closeRideOptions).zIndex(2)
            }
        }
        .confirmationDialog("Choose a look", isPresented: $showingLooks, titleVisibility: .visible) {
            Button("Use suggestion") { chosenTheme = nil }
            ForEach(Theme.allCases) { item in Button(item.title) { chosenTheme = item } }
            Button("Cancel", role: .cancel) {}
        }
        .onExitCommand { if showingRideChoices { closeRideOptions() } else { dismiss() } }
    }

    private func closeRideOptions() {
        showingRideChoices = false
        // Re-enter the native focus system after the editor has been enabled again.
        DispatchQueue.main.async { saveFocused = valid }
    }

    private var rideControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button("Track, setting & paint", systemImage: "paintpalette") { showingRideChoices = true }
                .buttonStyle(SoftButtonStyle())
                .accessibilityIdentifier("ride-settings")
            Text("\(ride.layout.title) · \(ride.scenery.title) · \(ride.paint.title)")
                .font(.system(size: 22)).foregroundStyle(.white.opacity(0.75))
                .accessibilityIdentifier("ride-settings-summary")
        }
    }

    private var durationControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(minutes) minutes").font(.system(size: 48, weight: .black, design: .rounded))
                .monospacedDigit().accessibilityIdentifier("duration-value")
            HStack(spacing: 14) {
                ForEach([1, 5, 10, 15, 20, 30], id: \.self) { amount in
                    Button("\(amount)") { minutes = amount }
                        .buttonStyle(SoftButtonStyle(active: minutes == amount))
                        .accessibilityLabel("\(amount) minutes")
                        .accessibilityIdentifier("minutes-\(amount)")
                }
            }.focusSection()
            HStack(spacing: 14) {
                adjust("−1 min", label: "Subtract one minute", id: "minus-one", disabled: minutes <= 1) { minutes = max(1, minutes - 1) }
                adjust("+1 min", label: "Add one minute", id: "plus-one", disabled: minutes >= 1_440) { minutes = min(1_440, minutes + 1) }
                adjust("+10 min", label: "Add ten minutes", id: "plus-ten", disabled: minutes >= 1_440) { minutes = min(1_440, minutes + 10) }
            }.focusSection()
        }
    }

    private var dateControls: some View {
        VStack(alignment: .leading, spacing: 11) {
            Menu {
                ForEach(EventPreset.allCases) { value in Button(value.rawValue) { choose(value) } }
            } label: { Label(event.rawValue, systemImage: "calendar") }
                .accessibilityIdentifier("timer-event")
            Text(eventDate)
                .font(.system(size: 36, weight: .black, design: .rounded)).accessibilityIdentifier("event-date")
            HStack(spacing: 13) {
                Menu("Earlier") {
                    Button("−1 day") { changeDate(.day, -1) }
                    Button("−1 week") { changeDate(.day, -7) }
                    Button("−1 month") { changeDate(.month, -1) }
                    Button("−1 year") { changeDate(.year, -1) }
                }.accessibilityIdentifier("date-earlier")
                adjust("+1 day", label: "Add one day", id: "date-day", disabled: false) { changeDate(.day, 1) }
                adjust("+1 week", label: "Add one week", id: "date-week", disabled: false) { changeDate(.day, 7) }
                Menu("Later") {
                    Button("+1 month") { changeDate(.month, 1) }
                    Button("+1 year") { changeDate(.year, 1) }
                }.accessibilityIdentifier("date-later")
            }.focusSection()
            HStack(spacing: 15) {
                Menu {
                    ForEach(0..<24, id: \.self) { hour in
                        Button(String(format: "%02d", hour)) { setHour(hour) }
                    }
                } label: { Label(eventTime, systemImage: "clock") }
                    .accessibilityIdentifier("date-hour")
                adjust("−1 min", label: "Earlier by one minute", id: "date-minute-minus", disabled: false) { changeDate(.minute, -1) }
                adjust("+1 min", label: "Later by one minute", id: "date-minute-plus", disabled: false) { changeDate(.minute, 1) }
                adjust("+15 min", label: "Later by fifteen minutes", id: "date-minute-fifteen", disabled: false) { changeDate(.minute, 15) }
            }.focusSection()
            Text(eventCalendar.timeZone.identifier.replacingOccurrences(of: "_", with: " "))
                .font(.system(size: 19, weight: .medium)).foregroundStyle(.white.opacity(0.72))
        }
    }

    private func adjust(_ title: String, label: String, id: String, disabled: Bool,
                        action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(SoftButtonStyle())
            .accessibilityLabel(label).accessibilityIdentifier(id).disabled(disabled)
    }

    private func choose(_ preset: EventPreset) {
        event = preset
        target = preset.date(after: .now, calendar: eventCalendar)
        target = eventCalendar.startOfDay(for: target)
        if preset != .custom { title = preset.rawValue }
    }

    private func changeDate(_ component: Calendar.Component, _ offset: Int) {
        guard let next = eventCalendar.date(byAdding: component, value: offset, to: target), next > .now else { return }
        target = next
    }

    private func setHour(_ hour: Int) {
        let minute = eventCalendar.component(.minute, from: target)
        guard let next = eventCalendar.date(bySettingHour: hour, minute: minute, second: 0, of: target),
              eventCalendar.isDate(next, inSameDayAs: target), next > .now else { return }
        target = next
    }

    private func finish() {
        guard valid else { return }
        let now = Date.now
        if kind == .duration {
            if var copy = editing, copy.kind == kind, copy.minutes == minutes {
                copy.title = cleanTitle
                copy.theme = theme
                if theme == .coaster { copy.ride = ride }
                save(copy)
            } else {
                save(.init(id: editing?.id ?? UUID(), title: cleanTitle, theme: theme, kind: kind,
                           minutes: minutes, beganAt: now, dueAt: now.addingTimeInterval(Double(minutes) * 60),
                           ride: theme == .coaster ? ride : editing?.ride))
            }
        } else {
            save(.init(id: editing?.id ?? UUID(), title: cleanTitle, theme: theme, kind: .date,
                       minutes: 1, beganAt: editing?.beganAt ?? now, dueAt: target,
                       targetTimeZone: eventCalendar.timeZone.identifier, ride: theme == .coaster ? ride : editing?.ride))
        }
    }
}

private struct RideOptionsScreen: View {
    @Binding var ride: RideAppearance
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            Text("Make it your ride").font(.system(size: 58, weight: .black, design: .rounded))
            Text("Pick a course, a world, and a rail color. New runs remix the scenery details.")
                .font(.title3).foregroundStyle(.white.opacity(0.77))
            HStack(alignment: .top, spacing: 35) {
                column("Track", key: "layout", options: RideLayout.allCases, title: \.title, selection: $ride.layout)
                column("Scenery", key: "scenery", options: RideScenery.allCases, title: \.title, selection: $ride.scenery)
                column("Rail paint", key: "paint", options: RidePaint.allCases, title: \.title, selection: $ride.paint)
            }
            Spacer(minLength: 0)
            HStack(spacing: 26) {
                Button("Remix scenery", systemImage: "shuffle") { ride = ride.rerolled() }
                    .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("ride-remix")
                Button(action: close) { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(SoftButtonStyle(active: true)).accessibilityIdentifier("ride-settings-done")
            }.focusSection()
        }
        .padding(.horizontal, 84).padding(.vertical, 58)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(red: 0.03, green: 0.09, blue: 0.15).ignoresSafeArea())
    }

    private func column<Choice: RawRepresentable & Hashable>(
        _ heading: String, key: String, options: [Choice], title: KeyPath<Choice, String>,
        selection: Binding<Choice>
    ) -> some View where Choice.RawValue == String {
        VStack(alignment: .leading, spacing: 14) {
            Text(heading).font(.system(size: 25, weight: .heavy)).foregroundStyle(.mint)
            ForEach(options, id: \.self) { option in
                Button { selection.wrappedValue = option } label: {
                    Text(option[keyPath: title]).frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(SoftButtonStyle(active: selection.wrappedValue == option))
                .accessibilityAddTraits(selection.wrappedValue == option ? .isSelected : [])
                .accessibilityIdentifier("ride-\(key)-option-\(option.rawValue)")
            }
        }.frame(maxWidth: .infinity, alignment: .leading).focusSection()
    }
}

struct SoftButtonStyle: ButtonStyle {
    var active = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        SoftButtonSurface(content: configuration.label, active: active, enabled: enabled, pressed: configuration.isPressed)
            .focusEffectDisabled()
    }
}

private struct SoftButtonSurface<Content: View>: View {
    @Environment(\.isFocused) private var focused
    var content: Content
    var active: Bool
    var enabled: Bool
    var pressed: Bool

    var body: some View {
        content.font(.system(size: 26, weight: .bold, design: .rounded))
            .lineLimit(1)
            .foregroundStyle((focused || active) ? Color(red: 0.02, green: 0.13, blue: 0.14) : .white)
            .padding(.horizontal, 22).frame(minHeight: 61)
            .background(focused || active ? Color.mint : .white.opacity(0.12), in: Capsule())
            .overlay { Capsule().strokeBorder(focused ? .white : .white.opacity(0.16), lineWidth: focused ? 3 : 1) }
            .opacity(enabled ? (pressed ? 0.72 : 1) : 0.41)
    }
}

struct FullTimer: View {
    let timer: Countdown
    let close: () -> Void
    let restart: () -> Void
    let togglePause: () -> Void
    let remove: () -> Void
    let edit: () -> Void
    var startsUncluttered = false
    @State private var controlsVisible = true
    @State private var voiceOverRunning = UIAccessibility.isVoiceOverRunning
    @State private var confirmRemove = false
    @State private var isComplete = false
    @State private var openedAfterFinish = false
    @FocusState private var playerFocus: PlayerFocus?
    private enum PlayerFocus: Hashable { case library, pause, restart, edit, remove, hide, reveal }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var playerScenePhase

    var body: some View {
        ZStack(alignment: .top) {
            TimelineView(.periodic(from: .now, by: timer.theme == .coaster && !reduceMotion ? 1.0 / 30.0 : 0.2)) { clock in
                face(at: clock.date)
            }
            if controlsVisible {
            HStack {
                Button("Library", systemImage: "chevron.left", action: close)
                    .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-library")
                    .focused($playerFocus, equals: .library)
                if timer.kind == .duration {
                    Button(timer.isPaused ? "Resume" : "Pause",
                           systemImage: timer.isPaused ? "play.fill" : "pause.fill", action: togglePause)
                        .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-pause-resume")
                        .focused($playerFocus, equals: .pause).disabled(isComplete)
                    Button("Restart \(timer.minutes) min", systemImage: "arrow.counterclockwise", action: restart)
                        .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-restart")
                        .focused($playerFocus, equals: .restart)
                }
                Spacer(minLength: 20)
                Button("Hide controls", systemImage: "arrow.up.left.and.arrow.down.right") {
                    hidePlayerControls()
                }
                .labelStyle(.iconOnly).buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-hide-controls")
                .focused($playerFocus, equals: .hide)
                Button("Edit timer", systemImage: "pencil", action: edit)
                    .labelStyle(.iconOnly).buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-edit")
                    .focused($playerFocus, equals: .edit)
                Button("Remove timer", systemImage: "trash") { confirmRemove = true }
                    .labelStyle(.iconOnly).buttonStyle(SoftButtonStyle())
                    .focused($playerFocus, equals: .remove)
            }
            .padding(.horizontal, 64).padding(.top, 37)
            .focusSection()
            } else if !startsUncluttered {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Button(action: showPlayerControls) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 26, weight: .medium))
                                .frame(width: 70, height: 66)
                        }
                        .buttonStyle(CinemaRevealStyle()).accessibilityIdentifier("timer-show-controls")
                        .accessibilityLabel("Show controls")
                        .focused($playerFocus, equals: .reveal)
                        .onMoveCommand { _ in showPlayerControls() }
                    }
                }.padding(.horizontal, 64).padding(.bottom, 32)
            }
        }
        .onAppear {
            openedAfterFinish = timer.sample(at: .now).done
            if startsUncluttered { controlsVisible = false }
        }
        .onChange(of: timer.beganAt) { _, _ in
            openedAfterFinish = timer.sample(at: .now).done
        }
        .onChange(of: playerScenePhase) { _, phase in
            if phase == .active && timer.sample(at: .now).done { openedAfterFinish = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
            voiceOverRunning = UIAccessibility.isVoiceOverRunning
            if voiceOverRunning && !startsUncluttered { showPlayerControls() }
        }
        .task(id: autoHideKey) {
            guard canAutoHide else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            hidePlayerControls()
        }
        .onChange(of: isComplete) { _, complete in
            if complete && !startsUncluttered { showPlayerControls() }
        }
        .onChange(of: timer.isPaused) { _, paused in
            if paused && !startsUncluttered { showPlayerControls() }
        }
        .task(id: timerEditToken) {
            isComplete = timer.sample(at: .now).done
            guard !isComplete, !timer.isPaused else { return }
            let remaining = max(0, timer.dueAt.timeIntervalSinceNow)
            // Return periodically for very distant events rather than schedule an enormous delay.
            if remaining <= 86_400 {
                try? await Task.sleep(for: .seconds(remaining))
                guard !Task.isCancelled else { return }
                isComplete = timer.sample(at: .now).done
            }
        }
        .defaultFocus($playerFocus, .library)
        .task(id: timer.id) {
            // Transfer focus after the old library/editor surface leaves the focus system.
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, playerFocus == nil else { return }
            playerFocus = timer.kind == .duration && !timer.sample(at: .now).done ? .pause : .library
        }
        .confirmationDialog("Remove \(timer.title)?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove timer", role: .destructive, action: remove)
            Button("Keep timer", role: .cancel) {}
        }
        .onPlayPauseCommand {
            if !controlsVisible { showPlayerControls() }
            else if timer.kind == .duration && !isComplete { togglePause() }
        }
        .onExitCommand(perform: close)
    }

    private var canAutoHide: Bool {
        controlsVisible && !startsUncluttered && !timer.isPaused && !isComplete
            && !voiceOverRunning && !reduceMotion && !confirmRemove
    }

    private var autoHideKey: String {
        "\(canAutoHide)-\(playerFocus.map { String(describing: $0) } ?? "none")"
    }

    private func hidePlayerControls() {
        controlsVisible = false
        playerFocus = .reveal
    }

    private func showPlayerControls() {
        controlsVisible = true
        playerFocus = .library
    }

    private var timerEditToken: [TimeInterval] {
        [timer.dueAt.timeIntervalSinceReferenceDate, timer.pausedAt?.timeIntervalSinceReferenceDate ?? 0]
    }

    private func face(at now: Date) -> some View {
        let sample = timer.sample(at: now)
        return ZStack {
            let finishAge = sample.done ? now.timeIntervalSince(timer.dueAt) : nil
            let outro = timer.theme == .coaster ? RideTiming.brakeSeconds + 0.15 : 3.4
            MetalWorld(theme: timer.theme, progress: sample.elapsed,
                       animate: playerScenePhase == .active && !timer.isPaused && !openedAfterFinish
                           && (!sample.done || (finishAge ?? 9) < outro),
                       completeAge: openedAfterFinish ? nil : finishAge,
                       calm: reduceMotion, span: timer.dueAt.timeIntervalSince(timer.beganAt),
                       ride: timer.theme == .coaster ? timer.rideLook : nil,
                       rideDeadline: timer.dueAt, ridePausedAt: timer.pausedAt,
                       rideSkipOutro: openedAfterFinish)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.11), location: 0.29),
                .init(color: .black.opacity(0.32), location: 0.67),
                .init(color: .black.opacity(0.17), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            VStack(spacing: 22) {
                Spacer(minLength: 70)
                VStack(spacing: 17) {
                    HStack(spacing: 12) {
                        Image(systemName: timer.theme.icon).accessibilityHidden(true)
                        Text(sample.done ? (timer.kind == .date ? "IT’S HERE!" : "TIME’S UP!") :
                                timer.isPaused ? "PAUSED" : timer.kind == .date ? "THE BIG DAY" : "TIME LEFT")
                    }.font(.system(size: 26, weight: .black)).tracking(5).foregroundStyle(timer.theme.colors.1)
                    Text(timer.title).font(.system(size: 62, weight: .heavy, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.55).multilineTextAlignment(.center)
                        .accessibilityIdentifier("timer-running-title")
                    if sample.done {
                        Label(timer.kind == .date ? "Today is the day" : "You did it!", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 94, weight: .black, design: .rounded))
                            .accessibilityIdentifier("timer-completed")
                    } else if timer.kind == .date {
                        HStack(spacing: 31) {
                            DatePart(value: sample.day, label: "DAYS")
                            DatePart(value: sample.hour, label: "HOURS")
                            DatePart(value: sample.minute, label: "MINUTES")
                            DatePart(value: sample.second, label: "SECONDS")
                        }.accessibilityIdentifier("timer-countdown-date")
                    } else {
                        Text(sample.clock).font(.system(size: 174, weight: .black, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                            .accessibilityIdentifier("timer-countdown-value")
                    }
                    ProgressView(value: sample.elapsed)
                        .tint(timer.theme.colors.1).frame(maxWidth: 470)
                        .accessibilityLabel("Time passed")
                }
                .padding(.horizontal, 54).padding(.vertical, 31).frame(maxWidth: 1170)
                .shadow(color: .black.opacity(0.95), radius: 15, x: 0, y: 4)
                .shadow(color: .black.opacity(0.72), radius: 3, x: 0, y: 2)
                if timer.kind == .date {
                    Text("\(timer.targetLabel()) · \(timer.targetClock())")
                        .font(.system(size: 26, weight: .semibold)).foregroundStyle(.white.opacity(0.82))
                }
                Spacer(minLength: 40)
            }.padding(.vertical, 48).padding(.horizontal, 64)
        }.allowsHitTesting(false)
    }
}

private struct CinemaRevealStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white.opacity(0.64))
            .background(Color.black.opacity(0.45), in: Circle())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .focusEffectDisabled()
    }
}

private struct DatePart: View {
    var value: Int
    var label: String
    var body: some View {
        VStack(spacing: 4) {
            Text(value.formatted()).font(.system(size: 74, weight: .black, design: .rounded)).monospacedDigit().lineLimit(1)
            Text(label).font(.system(size: 16, weight: .heavy)).tracking(2).foregroundStyle(.white.opacity(0.7))
        }.accessibilityElement(children: .combine)
    }
}
