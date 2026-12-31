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
            _event = State(initialValue: editing.eventPreset ?? .custom)
            _title = State(initialValue: editing.automaticTitle == true ? "" : editing.displayTitle)
            _randomLook = State(initialValue: editing.randomLook == true)
            _durationSeconds = State(initialValue: editing.durationSeconds)
            _target = State(initialValue: editing.dueAt)
            _chosenTheme = State(initialValue: editing.theme)
            _textSize = State(initialValue: editing.textSize)
            _showProgressBar = State(initialValue: editing.showProgressBarOverride ?? true)
            _fuseMaterial = State(initialValue: editing.fuseMaterial)
            _fuseSound = State(initialValue: editing.fuseSound == true)
            _landscapeMotion = State(initialValue: editing.animatesLandscape)
            _webSlingLook = State(initialValue: editing.webSlingLook ?? .init())
            _webSlingSeed = State(initialValue: editing.activeWebSlingSeed)
            _hwvhTrack = State(initialValue: editing.hwvhTrack)
            _hwvhSeed = State(initialValue: editing.activeHWvHSeed)
            _ride = State(initialValue: editing.rideLook)
        }
    }

    @State private var previewAnchor = Date.now
    @State private var previewID = UUID()
    @State private var kind: Kind = .duration
    @State private var title = ""
    @State private var pendingSuggestion: TimerSuggestion?
    @State private var suggestionStart = ContinuousClock.now
    private let latency = SuggestionLatency(defaults: .standard)
    @State private var requestText = ""
    @FocusState private var requestFocused: Bool
    // Restore manual choices if a partial match disappears while typing.
    private struct Draft {
        let kind: Kind
        let title: String
        let durationSeconds: Int
        let event: EventPreset
        let target: Date
        let theme: Theme?
        let random: Bool
    }
    @State private var beforeDescription: Draft?
    @State private var durationSeconds = 600
    @State private var event = EventPreset.custom
    @State private var target = Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now)
    @State private var menu: TimerMenu?
    @State private var randomLook = false
    @State private var chosenTheme: Theme?
    @State private var showingLooks = false
    @State private var showingCategories = false
    @State private var textSize: CountdownTextSize = .standard
    @State private var showingSize = false
    @State private var showingMaterials = false
    @State private var showProgressBar = true
    @State private var fuseMaterial: FuseMaterial?
    @State private var fuseSound = false
    @State private var landscapeMotion = true
    @State private var webSlingLook = WebSlingLook()
    @State private var webSlingSeed = UInt32.random(in: .min ... .max)
    @State private var hwvhTrack: HWvHTrack?
    @State private var hwvhSeed = UInt32.random(in: .min ... .max)
    @State private var showingRideChoices = false
    @FocusState private var saveFocused: Bool
    @State private var ride = RideAppearance(seed: UInt64.random(in: .min ... .max), inversions: .couple)
    @FocusState private var nameFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var customName: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // Saving an unrelated change must not rename an existing timer.
        if title == editing?.displayTitle { return trimmed }
        return String(TimerName.titleCase(trimmed).prefix(70))
    }
    private var random: Bool { kind == .duration && randomLook }
    private var category: LookCategory { random ? .random : .category(for: theme) }
    private var lookName: String { random ? tr("Random") : theme == .coaster ? ride.layout.title : theme.title }
    private var generatedName: String {
        if kind == .duration { return "\(Local.duration(durationSeconds)) · \(lookName)" }
        let name = event == .custom ? "" : "\(event.name(for: target, zone: eventCalendar.timeZone)) · "
        return "\(name)\(eventDate) · \(eventTime) · \(lookName)"
    }
    private var cleanTitle: String { customName.isEmpty ? generatedName : customName }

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
        formatter.setLocalizedDateFormatFromTemplate("EEEyMMMd")
        formatter.timeZone = eventCalendar.timeZone
        return formatter.string(from: target)
    }
    private var suggested: Theme { Theme.suggest(for: customName.isEmpty && kind == .date ? event.rawValue : customName, kind: kind) }
    private var theme: Theme { chosenTheme ?? suggested }
    private var valid: Bool { !cleanTitle.isEmpty && (kind == .duration || target > .now) }

    private var presentingPicker: Bool {
        showingSize || showingCategories || showingMaterials || showingLooks || showingRideChoices
    }

    var body: some View {
        let draft = previewTimer
        GeometryReader { viewport in
            let gap = viewport.size.width * 0.035
            let formWidth = (viewport.size.width - gap) * 0.47
            HStack(alignment: .top, spacing: gap) {
                form(draft)
                    .frame(width: formWidth)
                preview(draft, height: viewport.size.height)
            }
            .frame(width: viewport.size.width, height: viewport.size.height, alignment: .top)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .foregroundStyle(.white)
        .background {
            ZStack {
                Atmosphere(theme: .dusk, ambient: false, elapsed: 0.23, complete: false)
                LinearGradient(colors: [Color(red: 0.026, green: 0.047, blue: 0.115).opacity(0.95),
                                        Color(red: 0.035, green: 0.05, blue: 0.115).opacity(0.65)],
                               startPoint: .leading, endPoint: .trailing)
                RadialGradient(colors: [draft.theme.colors.1.opacity(0.17), .clear],
                               center: UnitPoint(x: 0.78, y: 0.32), startRadius: 40, endRadius: 860)
            }.ignoresSafeArea()
        }
        // Keep the local preview and Save available while looking up a scene.
        // A manual edit always wins, including a visit to the theme picker.
        .onChange(of: title) { pendingSuggestion = nil }
        .onChange(of: durationSeconds) { pendingSuggestion = nil }
        .onChange(of: kind) { pendingSuggestion = nil }
        .onChange(of: showingCategories || showingLooks || showingSize || showingRideChoices || showingMaterials) {
            pendingSuggestion = nil
        }
        .task(id: pendingSuggestion) {
            guard let query = pendingSuggestion else { return }
            let result = await query.resolve()
            guard !Task.isCancelled, pendingSuggestion == query else { return }
            finishSuggestion(result)
        }
        .task(id: pendingSuggestion) {
            guard pendingSuggestion != nil else { return }
            do { try await Task.sleep(until: suggestionStart.advanced(by: .milliseconds(9500)), clock: .continuous) }
            catch { return }
            finishSuggestion(nil)
        }
        .fullScreenCover(isPresented: $showingRideChoices, onDismiss: {
            saveFocused = valid
        }) {
            RideOptionsScreen(ride: $ride) { showingRideChoices = false }
                .onExitCommand { showingRideChoices = false }
        }
        .fullScreenCover(isPresented: $showingSize) {
            CountdownSizePicker(timer: previewTimer) { choice in
                if let choice { textSize = choice }
                showingSize = false
            }
        }
        .fullScreenCover(isPresented: $showingMaterials) {
            FuseMaterialPicker(selected: fuseMaterial, theme: random ? .fuseDragon : theme) { value in
                fuseMaterial = value
                showingMaterials = false
            } cancel: {
                showingMaterials = false
            }
        }
        .fullScreenCover(isPresented: $showingCategories) {
            BackgroundPicker(kind: kind, selected: category) { option in
                chosenTheme = category == option ? theme : option.first
                randomLook = option == .random
                showingCategories = false
            } cancel: {
                showingCategories = false
            }
        }
        .fullScreenCover(isPresented: $showingLooks) {
            SceneLookPicker(category: category, kind: kind, chosen: theme, material: fuseMaterial) { next in
                chosenTheme = next
                showingLooks = false
            } onCancel: {
                showingLooks = false
            }
        }
        .onExitCommand {
            if menu == nil { dismiss() }
        }
        .onPlayPauseCommand {
            guard editing == nil, menu == nil, !showingLooks, !showingCategories, !showingMaterials,
                  !showingRideChoices, !showingSize else { return }
            finish()
        }
        .toggleStyle(TimerToggleStyle())
        .timerMenu($menu)
    }

    private func form(_ draft: Countdown) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: kind == .date ? 10 : 16) {
                    Text(editing == nil ? tr("New timer") : tr("Edit countdown"))
                        .font(.system(size: 54, weight: .black, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .accessibilityAddTraits(.isHeader)
                    if editing == nil { quickEntry }
                    HStack {
                        ForEach(Kind.allCases) { option in
                            Button { kind = option } label: {
                                Label(option.title, systemImage: option == .duration ? "timer" : "calendar")
                            }
                            .buttonStyle(SoftButtonStyle(active: kind == option))
                            .accessibilityAddTraits(kind == option ? [.isSelected] : [])
                            .accessibilityIdentifier("kind-\(option.rawValue)")
                        }
                        if kind == .duration {
                            Spacer(minLength: 8)
                            Text(Local.duration(durationSeconds, full: true))
                                .font(.system(size: 35, weight: .heavy, design: .rounded))
                                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                                .accessibilityIdentifier("duration-value")
                        }
                    }.focusSection()
                    if kind == .duration { durationControls } else { dateControls }
                    EditorSceneChoice(title: tr("Background"), value: category.title(for: kind),
                                      timer: draft, category: category) { showingCategories = true }
                        .accessibilityIdentifier("timer-category")
                    if category == .coasters { rideControls }
                    else if category == .webSling { webSlingOptions }
                    else if category == .hwvh { hwvhTrackButton }
                    else if category != .random {
                        EditorSceneChoice(title: tr("Theme"), value: theme.title,
                                          timer: draft) { showingLooks = true }
                            .accessibilityIdentifier("timer-theme")
                    }
                    if kind == .duration && (category == .trails || random) { fuseMaterialButton }
                    Button { showingSize = true } label: {
                        HStack {
                            Label(tr("Countdown size"), systemImage: "textformat.size")
                            Spacer()
                            Text(textSize.label).foregroundStyle(.mint)
                            Image(systemName: "chevron.forward").font(.system(size: 19, weight: .bold))
                        }
                    }.buttonStyle(SoftButtonStyle())
                        .accessibilityLabel(tr("Countdown size") + " · " + textSize.label)
                        .accessibilityIdentifier("timer-text-size")
                    // tvOS paints a white focus plate even for the plain field.
                    // Keep keyboard and accessibility native, with a separate display face.
                    TextField(generatedName, text: $title)
                        .textFieldStyle(.plain)
                        .frame(height: 64)
                        .clipShape(Capsule())
                        .overlay {
                            HStack(spacing: 15) {
                                Image(systemName: "pencil").foregroundStyle(.mint)
                                Text(customName.isEmpty ? tr("Timer name") : customName)
                                    .foregroundStyle(customName.isEmpty ? .white.opacity(0.73) : .white)
                                    .lineLimit(1).minimumScaleFactor(0.65).truncationMode(.middle)
                                Spacer(minLength: 0)
                            }
                            .font(.system(size: 26, weight: .medium))
                            .padding(.horizontal, 23).frame(height: 64)
                            .background(Color(red: 0.12, green: 0.15, blue: 0.23), in: Capsule())
                            .overlay { Capsule().strokeBorder(nameFocused ? .white : .white.opacity(0.16), lineWidth: nameFocused ? 3 : 1) }
                            .accessibilityHidden(true).allowsHitTesting(false)
                        }
                        .focusEffectDisabled()
                        .accessibilityIdentifier("timer-name").focused($nameFocused)
                        .accessibilityLabel(tr("Timer name"))
                        .accessibilityHint(tr("Clear the name to use the automatic title."))
                }.padding(8)
            }
            HStack(spacing: 20) {
                Button(tr("Back"), action: dismiss).buttonStyle(SoftButtonStyle())
                    .accessibilityIdentifier("timer-editor-back")
                Button(action: finish) {
                    Label(editing == nil ? tr("Save and start") : tr("Save changes"),
                          systemImage: editing == nil ? "playpause.fill" : "checkmark")
                        .font(.system(size: 29, weight: .heavy, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .frame(maxWidth: .infinity)
                }.buttonStyle(EditorSaveStyle())
                    .accessibilityIdentifier("timer-save").disabled(!valid).focused($saveFocused)
            }.padding(.horizontal, 10).focusSection()
        }
    }

    private func preview(_ draft: Countdown, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Label(tr("Preview"), systemImage: "tv")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundStyle(.mint)
                .frame(height: 63, alignment: .bottomLeading)
                .accessibilityAddTraits(.isHeader)
            Color.black
                .aspectRatio(16.0 / 9, contentMode: .fit)
                .overlay {
                    if !presentingPicker {
                        EditorStage(timer: draft)
                    }
                }
                .clipShape(.rect(cornerRadius: 34))
                .overlay { RoundedRectangle(cornerRadius: 34).strokeBorder(.white.opacity(0.24), lineWidth: 2) }
                .shadow(color: .black.opacity(0.34), radius: 24, y: 15)
                .frame(maxHeight: height * 0.56)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 10) {
                Text(cleanTitle)
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .lineLimit(3).minimumScaleFactor(0.7)
                    .accessibilityIdentifier("timer-title-preview")
                if random {
                    Text(tr("A different background on each new run."))
                        .font(.system(size: 23, weight: .medium)).foregroundStyle(.secondary)
                } else if !customName.isEmpty || category == .landscapes || category == .trails {
                    Text(lookName)
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.65).foregroundStyle(.mint)
                }
                if category == .landscapes || category.first.isAutoplay {
                    Toggle(tr("Animate landscape"), isOn: $landscapeMotion)
                        .font(.system(size: 23, weight: .semibold))
                        .accessibilityIdentifier("timer-landscape-motion")
                    if reduceMotion && landscapeMotion {
                        Text(tr("Reduce Motion keeps the landscape still."))
                            .font(.system(size: 21, weight: .medium))
                    }
                }
                if kind == .duration && (category == .trails || random) {
                    Toggle(tr("Fuse sound"), isOn: $fuseSound)
                        .font(.system(size: 23, weight: .semibold))
                        .accessibilityIdentifier("timer-fuse-sound")
                        .accessibilityHint(tr("Each new fuse picks a sizzle at random."))
                }
                if kind == .duration {
                    Toggle(tr("Show progress bar"), isOn: $showProgressBar)
                        .font(.system(size: 23, weight: .semibold))
                        .accessibilityIdentifier("timer-show-progress")
                }
            }
            .focusSection()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func previewDescription(_ phrase: String) {
        if !phrase.isEmpty { pendingSuggestion = nil }
        if let prior = beforeDescription {
            kind = prior.kind
            title = prior.title
            durationSeconds = prior.durationSeconds
            event = prior.event
            target = prior.target
            chosenTheme = prior.theme
            randomLook = prior.random
        }
        guard !phrase.isEmpty else { beforeDescription = nil; return }
        if beforeDescription == nil {
            beforeDescription = Draft(kind: kind, title: title, durationSeconds: durationSeconds, event: event,
                                      target: target, theme: chosenTheme, random: randomLook)
        }
        if let request = EventRequest(phrase, calendar: eventCalendar) {
            kind = .date
            event = request.preset
            target = request.target
            title = request.name
            chosenTheme = nil
            randomLook = false
        } else if let request = TimerRequest(phrase) {
            kind = .duration
            durationSeconds = request.minutes * 60
            title = request.name
            chosenTheme = nil
            randomLook = request.random
        }
    }

    private func submitDescription() {
        guard pendingSuggestion == nil, !requestText.isEmpty else { return }
        let phrase = requestText
        beforeDescription = nil
        requestText = ""
        if EventRequest(phrase, calendar: eventCalendar) != nil { return }
        guard let request = TimerRequest(phrase) else {
            // Free text can name a manually configured timer.
            if customName.isEmpty { title = phrase.trimmingCharacters(in: .whitespacesAndNewlines) }
            return
        }
        let words = Set(request.name.lowercased().split { !$0.isLetter }.map(String.init))
        if let size = TimerSuggestion.requestedSize(words) { textSize = size }
        saveFocused = true
        guard let query = TimerSuggestion(request, currentSize: textSize), !latency.shouldSkip(at: .now) else { return }
        suggestionStart = .now
        pendingSuggestion = query
    }

    private func finishSuggestion(_ result: Theme?) {
        guard pendingSuggestion != nil else { return }
        let elapsed = suggestionStart.duration(to: .now)
        latency.record(seconds: Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18, at: .now)
        if let result, elapsed < .milliseconds(9500) { chosenTheme = result }
        pendingSuggestion = nil
    }

    private var quickEntry: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(tr("Describe a timer"), text: $requestText)
                .textFieldStyle(.plain)
                .frame(height: 64)
                .clipShape(Capsule())
                .overlay {
                    HStack(spacing: 14) {
                        Image(systemName: "mic.fill").foregroundStyle(.mint)
                        Text(requestText.isEmpty ? tr("Describe a timer") : requestText)
                            .lineLimit(1).minimumScaleFactor(0.65).truncationMode(.middle)
                        Spacer(minLength: 0)
                        if pendingSuggestion != nil {
                            ProgressView().controlSize(.small)
                        } else if requestText.isEmpty && requestFocused {
                            Text(Local.minutes(18, full: true) + " · " + tr("Bedtime"))
                                .lineLimit(1).minimumScaleFactor(0.65).foregroundStyle(.secondary)
                        }
                    }
                    .font(.system(size: 25, weight: .semibold))
                    .padding(.horizontal, 23).frame(height: 64)
                    .background(Color(red: 0.12, green: 0.15, blue: 0.23), in: Capsule())
                    .overlay { Capsule().strokeBorder(requestFocused ? .white : .white.opacity(0.16), lineWidth: requestFocused ? 3 : 1) }
                    .accessibilityHidden(true).allowsHitTesting(false)
                }
                .focusEffectDisabled()
                .focused($requestFocused)
                .accessibilityIdentifier("timer-description")
                .accessibilityLabel(tr("Describe a timer"))
                .accessibilityHint(tr("Open the keyboard to dictate with the remote or type a description."))
                .onChange(of: requestText) { _, phrase in previewDescription(phrase) }
                .onSubmit { submitDescription() }
                .onChange(of: requestFocused) { _, focused in
                    if !focused { submitDescription() }
                }
            if !requestText.isEmpty && TimerRequest(requestText) == nil && EventRequest(requestText, calendar: eventCalendar) == nil {
                HStack {
                    Text(tr("Date") + " · " + Local.minutes(1, full: true) + " – " + Local.minutes(Countdown.maximumMinutes, full: true))
                        .font(.system(size: 21)).foregroundStyle(.yellow)
                    Button(tr("Clear")) { requestText = "" }.buttonStyle(SoftButtonStyle())
                }
            }
        }
    }

    private var rideControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button([tr("Track"), tr("Speed") + " " + ride.speed.label, tr("Inversions"), tr("Scenery"), tr("Texture")].joined(separator: " · "), systemImage: "paintpalette") { showingRideChoices = true }
                .buttonStyle(SoftButtonStyle())
                .accessibilityIdentifier("ride-settings")
            Text("\(ride.layout.title) · \(ride.backdrop.title) · \(ride.paint.title)")
                .font(.system(size: 22)).foregroundStyle(.white.opacity(0.75))
                .accessibilityIdentifier("ride-settings-summary")
        }
    }

    private var durationControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Button(Local.duration(30)) { durationSeconds = 30 }
                    .buttonStyle(SoftButtonStyle(active: durationSeconds == 30))
                    .accessibilityLabel(Local.duration(30, full: true))
                    .accessibilityIdentifier("seconds-30")
                ForEach([1, 5, 10, 15, 20, 30], id: \.self) { amount in
                    Button(Local.digits(amount)) { durationSeconds = amount * 60 }
                        .buttonStyle(SoftButtonStyle(active: durationSeconds == amount * 60))
                        .accessibilityLabel(Local.minutes(amount, full: true))
                        .accessibilityIdentifier("minutes-\(amount)")
                }
            }.focusSection()
            HStack(spacing: 14) {
                adjust("−" + Local.minutes(1), label: "−" + Local.unit(1, .minute), id: "minus-one", disabled: durationSeconds < 90) { durationSeconds -= 60 }
                adjust("+" + Local.minutes(1), label: "+" + Local.unit(1, .minute), id: "plus-one", disabled: durationSeconds >= Countdown.maximumMinutes * 60) { durationSeconds = min(Countdown.maximumMinutes * 60, durationSeconds + 60) }
                adjust("+" + Local.minutes(10), label: "+" + Local.unit(10, .minute), id: "plus-ten", disabled: durationSeconds >= Countdown.maximumMinutes * 60) { durationSeconds = min(Countdown.maximumMinutes * 60, durationSeconds + 600) }
            }.focusSection()
        }
    }

    private var dateControls: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 18) {
                Button {
                    let upcoming = EventPreset.newYear.date(after: .now, calendar: eventCalendar)
                    menu = TimerMenu(title: tr("Event"), choices: EventPreset.allCases.map {
                        $0.name(for: upcoming, zone: eventCalendar.timeZone)
                    }) {
                        choose(EventPreset.allCases[$0])
                    }
                } label: { Label(event.name(for: target, zone: eventCalendar.timeZone), systemImage: "calendar") }
                    .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("timer-event")
                Text(eventDate)
                    .font(.system(size: 31, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.62).accessibilityIdentifier("event-date")
            }
            HStack(spacing: 13) {
                Button(tr("Earlier")) {
                    let units: [Calendar.Component] = [.day, .weekOfYear, .month, .year]
                    menu = TimerMenu(title: tr("Earlier"), choices: ["−" + Local.unit(1, .day), "−" + Local.unit(1, .weekOfMonth), "−" + Local.unit(1, .month), "−" + Local.unit(1, .year)]) {
                        changeDate(units[$0], -1)
                    }
                }.buttonStyle(SoftButtonStyle()).accessibilityIdentifier("date-earlier")
                adjust("+" + Local.unit(1, .day), label: "+" + Local.unit(1, .day), id: "date-day", disabled: false) { changeDate(.day, 1) }
                adjust("+" + Local.unit(1, .weekOfMonth), label: "+" + Local.unit(1, .weekOfMonth), id: "date-week", disabled: false) { changeDate(.day, 7) }
                Button(tr("Later")) {
                    menu = TimerMenu(title: tr("Later"), choices: ["+" + Local.unit(1, .month), "+" + Local.unit(1, .year)]) {
                        changeDate($0 == 0 ? .month : .year, 1)
                    }
                }.buttonStyle(SoftButtonStyle()).accessibilityIdentifier("date-later")
            }.focusSection()
            HStack(spacing: 15) {
                Button {
                    let hours = (0..<24).map { Local.digits($0, 2) }
                    menu = TimerMenu(title: tr("Hour"), choices: hours, initial: eventCalendar.component(.hour, from: target), choose: setHour)
                } label: { Label(eventTime, systemImage: "clock") }
                    .buttonStyle(SoftButtonStyle())
                    .accessibilityLabel(Text(verbatim: eventTime))
                .accessibilityIdentifier("date-hour")
                adjust("−" + Local.minutes(1), label: "−" + Local.unit(1, .minute), id: "date-minute-minus", disabled: false) { changeDate(.minute, -1) }
                adjust("+" + Local.minutes(1), label: "+" + Local.unit(1, .minute), id: "date-minute-plus", disabled: false) { changeDate(.minute, 1) }
                adjust("+" + Local.minutes(15), label: "+" + Local.minutes(15, full: true), id: "date-minute-fifteen", disabled: false) { changeDate(.minute, 15) }
            }.focusSection()
            Text(eventCalendar.timeZone.localizedName(for: .generic, locale: .current) ?? eventCalendar.timeZone.identifier.replacingOccurrences(of: "_", with: " "))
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

    }

    private func changeDate(_ component: Calendar.Component, _ offset: Int) {
        guard let next = eventCalendar.date(byAdding: component, value: offset, to: target), next > .now else { return }
        target = next
        if component != .minute || event == .newYear { event = .custom }
    }

    private func setHour(_ hour: Int) {
        let minute = eventCalendar.component(.minute, from: target)
        guard let next = eventCalendar.date(bySettingHour: hour, minute: minute, second: 0, of: target),
              eventCalendar.isDate(next, inSameDayAs: target), next > .now else { return }
        target = next
        if event == .newYear { event = .custom }
    }

    private var previewTimer: Countdown {
        // This value never enters the library or the player. All previews, including
        // the size picker, share the same sample even when SwiftUI recomputes body.
        let now = previewAnchor
        var timer = Countdown(id: previewID, title: cleanTitle, theme: random ? .clockBalloonValley : theme,
                              kind: kind, minutes: durationSeconds / 60, extraSeconds: durationSeconds % 60, beganAt: now,
                              dueAt: kind == .date ? target : now.addingTimeInterval(Double(durationSeconds)),
                              targetTimeZone: eventCalendar.timeZone.identifier,
                              ride: theme == .coaster ? ride : nil,
                              showProgressBar: showProgressBar, landscapeMotion: landscapeMotion)
        timer.pausedAt = now
        timer.automaticTitle = customName.isEmpty
        timer.eventPreset = kind == .date && event != .custom ? event : nil
        timer.randomLook = random
        timer.textSizeOverride = textSize
        timer.fuseSeed = editing?.fuseRun ?? 172
        timer.fuseMaterial = fuseMaterial
        timer.webSlingLook = theme == .webSling ? webSlingLook : nil
        timer.webSlingSeed = theme == .webSling ? webSlingSeed : nil
        timer.hwvhTrack = theme == .hwvh ? hwvhTrack : nil
        timer.hwvhSeed = theme == .hwvh ? hwvhSeed : nil
        return timer
    }

    private var webSlingOptions: some View {
        HStack(spacing: 12) {
            Button {
                let values = WebSlingLook.World.allCases
                menu = TimerMenu(title: tr("World"), choices: values.map(\.title), initial: values.firstIndex(of: webSlingLook.world) ?? 0,
                                 previews: values.map(WebChoice.world)) {
                    webSlingLook.world = values[$0]
                }
            } label: {
                Text(tr("World") + " · " + webSlingLook.world.title)
            }
            .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("websling-world")
            Button {
                let values = WebSlingLook.Activity.allCases
                menu = TimerMenu(title: tr("Activity"), choices: values.map(\.title), initial: values.firstIndex(of: webSlingLook.activity) ?? 0,
                                 previews: values.map(WebChoice.activity)) {
                    webSlingLook.activity = values[$0]
                }
            } label: {
                Text(tr("Activity") + " · " + webSlingLook.activity.title)
            }
            .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("websling-activity")
        }
    }

    private var hwvhTrackButton: some View {
        Button {
            let tracks: [HWvHTrack?] = [nil] + HWvHTrack.allCases.map(Optional.some)
            menu = TimerMenu(title: tr("Track"), choices: tracks.map { $0?.title ?? tr("Random") },
                             initial: tracks.firstIndex(of: hwvhTrack) ?? 0) {
                hwvhTrack = tracks[$0]
            }
        } label: {
            Label(tr("Track") + " · " + (hwvhTrack?.title ?? tr("Random")), systemImage: Theme.hwvh.icon)
        }
        .buttonStyle(SoftButtonStyle())
        .accessibilityIdentifier("hwvh-track")
    }

    private var fuseMaterialButton: some View {
        Button {
            showingMaterials = true
        } label: {
            Label(tr("Fuse type") + " · \(fuseMaterial?.title ?? tr("Random"))", systemImage: "sparkles")
        }
        .buttonStyle(SoftButtonStyle())
        .accessibilityIdentifier("timer-fuse-material")
    }

    private func finish() {
        guard valid else { return }
        let now = Date.now
        let motion: Bool? = landscapeMotion ? nil : false
        func store(_ value: Countdown) {
            var item = value
            item.textSizeOverride = textSize == .standard ? nil : textSize
            item.webSlingLook = item.theme == .webSling && !random ? webSlingLook : nil
            item.webSlingSeed = item.theme == .webSling && !random ? webSlingSeed : nil
            item.hwvhTrack = item.theme == .hwvh && !random ? hwvhTrack : nil
            item.hwvhSeed = item.theme == .hwvh && !random ? hwvhSeed : nil
            item.fuseMaterial = fuseMaterial
            item.fuseSound = fuseSound ? true : nil
            if editing?.kind == kind && (kind == .date || editing?.durationSeconds == durationSeconds) {
                item.fuseSeed = editing?.fuseSeed
            } else if editing != nil && FuseStyle(theme: item.theme) != nil {
                item.fuseSeed = UInt32.random(in: .min ... .max)
            }
            item.automaticTitle = customName.isEmpty
            item.eventPreset = kind == .date && event != .custom ? event : nil
            item.randomLook = random ? true : nil
            if random && editing?.randomLook != true { item.ready = true }
            save(item)
        }
        if kind == .duration {
            if var copy = editing, copy.kind == kind, copy.durationSeconds == durationSeconds {
                copy.title = cleanTitle
                copy.theme = theme
                copy.showProgressBarOverride = showProgressBar
                copy.landscapeMotionOverride = motion
                if theme == .coaster { copy.ride = ride }
                store(copy)
            } else {
                store(.init(id: editing?.id ?? UUID(), title: cleanTitle, theme: theme, kind: kind,
                           minutes: durationSeconds / 60, extraSeconds: durationSeconds % 60, beganAt: now, dueAt: now.addingTimeInterval(Double(durationSeconds)),
                           ride: theme == .coaster ? ride : editing?.ride, showProgressBar: showProgressBar, landscapeMotion: motion))
            }
        } else {
            store(.init(id: editing?.id ?? UUID(), title: cleanTitle, theme: theme, kind: .date,
                       minutes: 1, beganAt: editing?.beganAt ?? now, dueAt: target,
                       targetTimeZone: eventCalendar.timeZone.identifier,
                       ride: theme == .coaster ? ride : editing?.ride, showProgressBar: showProgressBar, landscapeMotion: motion))
        }
    }
}

/// A paused value and the real player typography. No FullTimer, playback
/// lifecycle, library writes, audio, or screen-saver suppression in the editor.
private struct EditorClock: View {
    var timer: Countdown
    let size: CountdownTextSize

    var body: some View {
        var sample = timer
        sample.textSizeOverride = size
        return GeometryReader { proxy in
            TVCountdownFace(timer: sample, now: sample.beganAt, reduceMotion: true,
                            deadline: "", eventName: sample.playbackEventName, preview: true)
                .frame(width: 1920, height: 1080)
                .scaleEffect(proxy.size.width / 1920)
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .accessibilityHidden(true)
    }
}

private struct EditorStage: View {
    let timer: Countdown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let snapshot = timer.sample(at: timer.beganAt)
        ZStack(alignment: .bottomLeading) {
            scenery
            EditorClock(timer: timer, size: timer.textSize)
            if timer.showsProgressBar {
                Rectangle().fill(timer.theme.colors.1.opacity(0.55)).frame(height: 3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Preview"))
        .accessibilityValue(Text(verbatim: [timer.randomLook == true ? tr("Random") : timer.theme.title, timer.textSize.label,
            timer.kind == .duration ? snapshot.clock : snapshot.spokenRemaining].joined(separator: " · ")))
        .accessibilityIdentifier("timer-stage")
    }

    @ViewBuilder private var scenery: some View {
        let theme = timer.theme
        let animate = !reduceMotion && phase == .active
        if timer.isNewYear {
            NewYearWorld(state: NewYearState(timer: timer, now: timer.beganAt), motion: false, showGreeting: false)
        } else if timer.randomLook == true {
            RandomPreview(timer: timer)
        } else if theme.isAutoplay {
            TimerArtwork(timer: timer)
        } else if theme == .coaster {
            RidePreview(ride: timer.rideLook)
        } else if let illustration = timer.dateIllustration {
            CalendarScene(style: illustration, animate: animate)
        } else if let fuse = timer.burningFuse {
            FuseWorld(style: fuse, progress: 0, animate: false, completeAge: nil,
                      calm: reduceMotion, span: Double(timer.durationSeconds), seed: timer.fuseRun,
                      material: timer.activeFuseMaterial)
        } else if animate && (timer.animatesLandscape || theme.behindClockPlate == nil) {
            LiveLook(theme: theme)
        } else {
            TimerArtwork(timer: timer)
        }
    }
}

private struct EditorSceneChoice: View {
    let title: String
    let value: String
    let timer: Countdown
    var category: LookCategory?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 23) {
                Color.black
                    .frame(width: 184, height: 102)
                    .overlay {
                        if let category, !category.first.isAutoplay {
                            let examples = category.examples(for: timer.kind)
                            HStack(spacing: 2) {
                                ForEach(0..<min(3, examples.count), id: \.self) { index in
                                    let rotation = Array(examples.dropFirst(index) + examples.prefix(index))
                                    if category == .worlds, case .still(let key) = rotation[0] {
                                        Atmosphere(theme: key.theme, ambient: true, elapsed: 0.25,
                                                   complete: false, fullBleed: false)
                                            .clipped()
                                    } else {
                                        VisualCard(title: "", examples: rotation, selected: false,
                                                   slot: 0, artworkOnly: true)
                                    }
                                }
                            }.id(category.rawValue + timer.kind.rawValue)
                        } else {
                            TimerArtwork(timer: timer)
                                .overlay(alignment: .bottomTrailing) { WorldBadge(theme: timer.theme) }
                        }
                    }
                    .clipShape(.rect(cornerRadius: 18))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.mint).lineLimit(1).minimumScaleFactor(0.65)
                    Text(value).font(.system(size: 31, weight: .bold, design: .rounded))
                        .lineLimit(2).minimumScaleFactor(0.67).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 23, weight: .bold)).foregroundStyle(.secondary)
                    .padding(.trailing, 21)
            }
            .padding(6)
            .contentShape(.rect(cornerRadius: 24))
        }
        .buttonStyle(SceneChoiceStyle())
        .accessibilityLabel(title + " · " + value)
    }

    private struct SceneChoiceStyle: ButtonStyle {
        @Environment(\.isFocused) private var focused
        @Environment(\.accessibilityReduceMotion) private var reduced
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(.white.opacity(focused ? 0.15 : 0.075), in: .rect(cornerRadius: 24))
                .overlay { TimerOutline(shape: RoundedRectangle(cornerRadius: 24)) }
                .opacity(configuration.isPressed ? 0.72 : 1)
                .scaleEffect(focused && !reduced ? 1.012 : 1)
                .animation(reduced ? nil : .easeOut(duration: 0.18), value: focused)
                .focusEffectDisabled()
        }
    }
}

/// A frozen sample of the actual course. No playback clock runs in the editor.
private struct RidePreview: View {
    let ride: RideAppearance

    var body: some View {
        let sample = Date(timeIntervalSinceReferenceDate: 0)
        MetalWorld(theme: .coaster, progress: 0, animate: false, completeAge: nil, calm: false,
                   ride: ride, rideDeadline: sample.addingTimeInterval(12), ridePausedAt: sample)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct RideOptionsScreen: View {
    @Binding var ride: RideAppearance
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 20) {
                Text(tr("Make it your ride")).font(.system(size: 46, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Button(tr("Remix scenery"), systemImage: "shuffle") { ride = ride.rerolled() }
                    .buttonStyle(SoftButtonStyle()).accessibilityIdentifier("ride-remix")
                Button(tr("Done"), action: close)
                    .buttonStyle(SoftButtonStyle(active: true)).accessibilityIdentifier("ride-settings-done")
            }.focusSection()
            row(tr("Track"), key: "layout", options: RideLayout.allCases, title: \.title, selection: $ride.layout)
            HStack(spacing: 16) {
                Text(tr("Speed"))
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.7).foregroundStyle(.mint)
                    .frame(width: 247, alignment: .leading)
                ForEach(RideSpeed.allCases, id: \.self) { choice in
                    let selected = ride.speed == choice
                    Button { ride.speed = choice } label: {
                        HStack {
                            if selected { Image(systemName: "checkmark") }
                            Text(choice.label)
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(active: selected))
                    .accessibilityLabel(tr("Speed") + " · " + choice.label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("ride-speed-\(choice.rawValue)")
                }
            }.focusSection()
            HStack(spacing: 16) {
                Text(tr("Inversions"))
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.7).foregroundStyle(.mint)
                    .frame(width: 247, alignment: .leading)
                ForEach(RideInversions.allCases, id: \.self) { choice in
                    let selected = ride.inversions == choice
                    let label = choice == .off ? tr("Off") : Local.digits(choice.rawValue)
                    Button { ride.inversions = choice } label: {
                        HStack(spacing: 12) {
                            if selected { Image(systemName: "checkmark.circle.fill") }
                            Text(label)
                            if choice != .off {
                                HStack(spacing: 2) {
                                    ForEach(0..<choice.rawValue, id: \.self) { _ in
                                        Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .bold))
                                    }
                                }
                            }
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButtonStyle(active: selected))
                    .accessibilityLabel(tr("Inversions") + " · " + label)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("ride-inversions-\(choice.rawValue)")
                }
            }.focusSection()
            row(tr("Scenery"), key: "scenery", options: RideBackdrop.choices, title: \.title,
                selection: $ride.backdrop, shuffle: $ride.shuffleScenery)
            row(tr("Rail paint"), key: "paint", options: RidePaint.allCases, title: \.title,
                selection: $ride.paint, shuffle: $ride.shufflePaint, swatch: { $0.tint ?? ride.scenery.rails })
            row(tr("Texture"), key: "texture", options: RideTexture.allCases, title: \.title, selection: $ride.texture)
        }
        .padding(22)
        .background(Color(red: 0.03, green: 0.07, blue: 0.14).ignoresSafeArea())
    }

    private func row<Choice: RawRepresentable & Hashable>(
        _ heading: String, key: String, options: [Choice], title: KeyPath<Choice, String>,
        selection: Binding<Choice>, shuffle: Binding<Bool?>? = nil,
        swatch: ((Choice) -> V4)? = nil
    ) -> some View where Choice.RawValue == String {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Text(heading).font(.system(size: 27, weight: .heavy, design: .rounded))
                    .lineLimit(2).minimumScaleFactor(0.7).foregroundStyle(.mint)
                if key == "layout" {
                    RidePreview(ride: ride)
                        .frame(height: 122)
                        .clipShape(.rect(cornerRadius: 20))
                }
                if let shuffle {
                    let active = shuffle.wrappedValue == true
                    Button { shuffle.wrappedValue = active ? nil : true } label: {
                        Label(tr("Change each run"), systemImage: active ? "checkmark.circle.fill" : "shuffle")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(SoftButtonStyle(active: active))
                    .accessibilityLabel(heading + " · " + tr("Change each run"))
                    .accessibilityValue(active ? tr("On") : tr("Off"))
                    .accessibilityIdentifier("ride-\(key)-shuffle")
                }
            }.frame(width: 247, alignment: .leading)
            ForEach(options, id: \.self) { option in
                let selected = selection.wrappedValue == option
                let name = "ride-\(key)-\(option.rawValue)"
                let tint = (swatch?(option)).map { Color(red: Double($0.x), green: Double($0.y), blue: Double($0.z)) }
                Button {
                    selection.wrappedValue = option
                    shuffle?.wrappedValue = nil
                } label: {
                    VisualCard(title: option[keyPath: title], examples: [.asset(name+"-0"), .asset(name+"-1")],
                               selected: selected, size: 24, swatch: tint)
                }
                .buttonStyle(CardStyle())
                .accessibilityLabel(option[keyPath: title])
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("ride-\(key)-option-\(option.rawValue)")
            }
        }.focusSection()
    }
}

private struct EditorSaveStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(red: 0.018, green: 0.09, blue: 0.14))
            .frame(minHeight: 70)
            .background(.mint, in: Capsule())
            .overlay { Capsule().strokeBorder(focused ? Color.white : .clear, lineWidth: 3) }
            .opacity(enabled ? (configuration.isPressed ? 0.78 : 1) : 0.4)
            .focusEffectDisabled()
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
    var content: Content
    var active: Bool
    var enabled: Bool
    var pressed: Bool

    var body: some View {
        content.font(.system(size: 26, weight: .bold, design: .rounded))
            .lineLimit(1).minimumScaleFactor(0.6)
            .foregroundStyle(active ? Color.mint : .white)
            .padding(.horizontal, 22).frame(minHeight: 61)
            .background(active ? Color.mint.opacity(0.15) : .white.opacity(0.1), in: Capsule())
            .overlay { TimerOutline(shape: Capsule()) }
            .opacity(enabled ? (pressed ? 0.72 : 1) : 0.41)
    }
}

// SwiftUI can keep the outgoing player alive during a transition to another
// timer. Its disappearance must not release the incoming player's idle lock.
@MainActor
private enum PlaybackIdleTimer {
    private static var players: Set<UUID> = []

    static func update(_ player: UUID, running: Bool) {
        let wasEmpty = players.isEmpty
        if running { players.insert(player) } else { players.remove(player) }
        if players.isEmpty != wasEmpty {
            UIApplication.shared.isIdleTimerDisabled = !players.isEmpty
        }
    }
}

struct FullTimer: View {
    let timer: Countdown
    let close: () -> Void
    let restart: () -> Void
    let togglePause: () -> Void
    let edit: () -> Void
    var adjust: (TimeInterval) -> Void = { _ in }
    var pictureChanged: (Bool) -> Void = { _ in }
    @StateObject private var picture = CountdownPicture()
    @State private var spectacle = DateSpectacle()
    @State private var controlsVisible = false
    @State private var voiceOverRunning = UIAccessibility.isVoiceOverRunning
    @State private var idleTimerOwner = UUID()
    @State private var isComplete = false
    @State private var openedAfterFinish = false
    @State private var ending: Ending = .live
    @State private var finishDeadline: Date?
    private enum Ending { case live, fading, resting }
    private let fadeSeconds: Double = 1.05
    @FocusState private var playerFocus: PlayerFocus?
    private enum PlayerFocus: Hashable { case surface, library, pause, restart, edit, picture, finish, spectacle }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var playerScenePhase

    var body: some View {
        ZStack {
            if ending != .resting { livePlayer }
            if ending != .live {
                Color.black.ignoresSafeArea()
                    .transition(.opacity)
                    .accessibilityHidden(true)
                    .zIndex(1)
            }
            if ending == .resting {
                TimerRestScreen(action: startOver)
                    .zIndex(2)
            }
        }
        .fuseImpact(for: timer, active: playerScenePhase == .active)
        .task(id: ending) {
            guard ending == .fading else { return }
            try? await Task.sleep(for: .seconds(fadeSeconds))
            guard !Task.isCancelled, ending == .fading else { return }
            ending = .resting
        }
        .onAppear {
            resetForCurrentTimer()
            PlaybackIdleTimer.update(idleTimerOwner, running: keepsDisplayAwake)
        }
        .onChange(of: keepsDisplayAwake) { _, running in
            PlaybackIdleTimer.update(idleTimerOwner, running: running)
        }
        .onChange(of: timer, initial: true) { _, updated in
            if CountdownPicture.supported {
                picture.update(updated, togglePause: togglePause)
            }
        }
        .onChange(of: picture.active) { _, active in pictureChanged(active) }
        .onDisappear {
            if picture.active { pictureChanged(false) }
            picture.stop()
            PlaybackIdleTimer.update(idleTimerOwner, running: false)
        }
        .onChange(of: timer.dueAt) { _, deadline in
            finishDeadline = deadline
            spectacle = DateSpectacle()
        }
        .onChange(of: timer.beganAt) { _, _ in resetForCurrentTimer() }
        .onChange(of: playerScenePhase) { _, phase in
            if phase == .active && timer.sample(at: .now).done && ending == .live {
                openedAfterFinish = true
                controlsVisible = false
                ending = .resting
            }
        }
        .task(id: timerEditToken) {
            isComplete = timer.sample(at: .now).done
            guard !timer.isPaused, !isComplete || ending == .live else { return }
            while !Task.isCancelled, Date.now < timer.dueAt {
                try? await Task.sleep(for: .seconds(min(86_400, max(0, timer.dueAt.timeIntervalSinceNow))))
            }
            guard !Task.isCancelled else { return }
            if !isComplete { Usage.shared.count(.finish) }
            isComplete = true
            spectacle = DateSpectacle()
            picture.stop()
            controlsVisible = false
            playerFocus = timer.isNewYear ? .finish : nil
            // The ride renderer signals completion only after its final
            // visible object clears the track. Other scenes have fixed cues.
            guard timer.theme != .coaster else { return }
            let hold = timer.isNewYear ? (reduceMotion ? NewYearState.reducedCelebrationDuration : NewYearState.celebrationDuration) : timer.theme == .webSling && sceneryMotion ? WebSlingScene.finaleDuration
                : timer.burningFuse == nil ? SceneryFall.end : FuseWorld.celebrationDuration
            let remaining = timer.dueAt.addingTimeInterval(reduceMotion && !timer.isNewYear ? 0 : hold).timeIntervalSinceNow
            if remaining > 0 { try? await Task.sleep(for: .seconds(remaining)) }
            guard !Task.isCancelled else { return }
            completeCollapse(for: timer.dueAt)
        }
        .onExitCommand {
            if controlsVisible { hidePlayerControls() }
            else { close() }
        }
    }

    private var keepsDisplayAwake: Bool {
        playerScenePhase == .active && !timer.isPaused && ((!isComplete && timer.dueAt > .now) || (timer.isNewYear && isComplete && ending == .live && !openedAfterFinish))
    }

    private var finishing: Bool { isComplete || ending != .live }

    private func resetForCurrentTimer() {
        finishDeadline = timer.dueAt
        isComplete = timer.sample(at: .now).done
        openedAfterFinish = isComplete
        ending = isComplete ? .resting : .live
        if !controlsVisible { playerFocus = finishing ? nil : .surface }
    }

    private func completeCollapse(for deadline: Date) {
        guard finishDeadline == deadline, ending == .live,
              timer.sample(at: .now).done else { return }
        controlsVisible = false
        playerFocus = nil
        if reduceMotion {
            ending = .resting
        } else {
            withAnimation(.easeInOut(duration: fadeSeconds)) { ending = .fading }
        }
    }

    private func startOver() {
        if timer.kind == .duration { restart() }
        else { edit() } // A past date needs a fresh target rather than a zero-length replay.
    }

    private var livePlayer: some View {
        // Format the fixed event instant outside the animation timelines.
        let deadline = timer.kind == .date ? "\(timer.targetLabel()), \(timer.targetClock())" : ""
        let eventName = timer.playbackEventName
        let scenery = timer.theme.isCastle || timer.theme.behindClockPlate != nil
        let smoothMotion = timer.isNewYear || isComplete || timer.theme == .coaster || (timer.theme.isCastle && sceneryMotion)
        let interval = smoothMotion ? 1.0 / 30 : (scenery && sceneryMotion ? 1.0 / 15 : 0.2)
        return ZStack(alignment: .top) {
            TimelineView(.periodic(from: .now, by: reduceMotion || timer.isPaused ? 0.2 : interval)) { clock in
                face(at: clock.date, deadline: deadline, eventName: eventName)
            }
            if timer.isNewYear && isComplete && ending == .live && !openedAfterFinish {
                Button(tr("Done"),systemImage:"checkmark.circle.fill") {
                    completeCollapse(for:timer.dueAt)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(SoftButtonStyle())
                .accessibilityIdentifier("new-year-skip-celebration")
                .focused($playerFocus,equals:.finish)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing)
                .padding(.top,34).padding(.trailing,54)
            }
            if timer.isPaused && !controlsVisible && !finishing {
                Label(tr("Paused"), systemImage: "pause.fill")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .padding(.horizontal, 22).padding(.vertical, 13)
                    .background(.black.opacity(0.72), in: Capsule())
                    .accessibilityIdentifier("timer-paused-status")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 60).padding(.top, 38)
                    .allowsHitTesting(false)
            }
            // Keep Select on the picture until the viewer navigates into the menu.
            if !finishing {
                Color.clear
                    .contentShape(Rectangle())
                    .focusable()
                    .focusEffectDisabled()
                    .focused($playerFocus, equals: .surface)
                    .onTapGesture(perform: togglePlayerControls)
                    .onMoveCommand(perform: move)
                    .accessibilityElement()
                    .accessibilityLabel(controlsVisible ? tr("Hide controls") : tr("Show controls"))
                    .accessibilityAction { togglePlayerControls() }
            }
            if controlsVisible && !finishing {
                HStack {
                    VStack(alignment: .leading, spacing: 12) {
                        if timer.kind == .duration {
                            Button(timer.isPaused ? tr("Resume") : tr("Pause"),
                                   systemImage: timer.isPaused ? "play.fill" : "pause.fill", action: togglePause)
                                .accessibilityIdentifier("timer-pause-resume")
                                .focused($playerFocus, equals: .pause).disabled(isComplete)
                            Button(tr("Restart") + " " + Local.duration(timer.durationSeconds), systemImage: "arrow.counterclockwise") {
                                hidePlayerControls()
                                restart()
                            }
                                .accessibilityIdentifier("timer-restart")
                                .focused($playerFocus, equals: .restart)
                        }
                        Button(tr("Edit timer"), systemImage: "pencil", action: edit)
                            .accessibilityIdentifier("timer-edit")
                            .focused($playerFocus, equals: .edit)
                        Button(tr("Library"), systemImage: "chevron.backward", action: close)
                            .accessibilityIdentifier("timer-library")
                            .focused($playerFocus, equals: .library)
                        if timer.kind == .date {
                            Button(tr("Light Show"), systemImage: spectacle.isPlaying ? "pause.fill" : "play.fill",
                                   action: toggleSpectacle)
                                .accessibilityIdentifier("timer-light-show")
                                .accessibilityValue(tr(spectacle.isPlaying ? "On" : "Off"))
                                .focused($playerFocus, equals: .spectacle)
                        }
                        if CountdownPicture.supported {
                            Button(action: picture.toggle) {
                                HStack {
                                    Label(tr("Picture in Picture"), systemImage: picture.active ? "pip.exit" : "pip.enter")
                                    CountdownPictureTile(picture: picture)
                                        .frame(width: 80, height: 45)
                                        .clipShape(.rect(cornerRadius: 6))
                                        .accessibilityHidden(true)
                                }
                            }
                            .accessibilityLabel(tr("Picture in Picture"))
                            .accessibilityValue(picture.active ? tr("On") : tr("Off"))
                            .accessibilityIdentifier("timer-picture")
                            .focused($playerFocus, equals: .picture)
                            .disabled(!picture.possible && !picture.active)
                        }
                        if timer.kind == .duration && !isComplete {
                            // Physical remote directions stay fixed even with RTL time units.
                            HStack(spacing: 24) {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.left")
                                    Text(verbatim: "+")
                                    Text(Local.minutes(1))
                                }.accessibilityElement(children: .combine)
                                HStack(spacing: 6) {
                                    Text(verbatim: "−")
                                    Text(Local.minutes(1))
                                    Image(systemName: "arrow.right")
                                }.accessibilityElement(children: .combine)
                            }
                            .environment(\.layoutDirection, .leftToRight)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.mint).padding(.top, 6)
                        }
                    }
                    .buttonStyle(SoftButtonStyle())
                    .padding(24)
                    .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 32))
                    .focusSection()
                    .onMoveCommand(perform: move)
                    Spacer()
                }.padding(.horizontal, 60).padding(.top, 38)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIAccessibility.voiceOverStatusDidChangeNotification)) { _ in
            voiceOverRunning = UIAccessibility.isVoiceOverRunning
        }
        .task(id: autoHideKey) {
            guard canAutoHide else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            hidePlayerControls()
        }
        .defaultFocus($playerFocus, .surface)
        .onPlayPauseCommand {
            guard !finishing else { return }
            if timer.kind == .date {
                toggleSpectacle()
            } else {
                togglePause()
                showPlayerControls()
            }
        }
    }

    private func toggleSpectacle() {
        spectacle.toggle(for: timer)
        if controlsVisible { hidePlayerControls() }
    }

    private var canAutoHide: Bool {
        controlsVisible && !timer.isPaused && !isComplete
            && !voiceOverRunning && !reduceMotion
    }

    private var autoHideKey: String {
        "\(canAutoHide)-\(playerFocus.map { String(describing: $0) } ?? "none")"
    }

    private func hidePlayerControls() {
        controlsVisible = false
        playerFocus = .surface
    }

    private func togglePlayerControls() {
        if controlsVisible { hidePlayerControls() } else { showPlayerControls() }
    }

    private func showPlayerControls() {
        guard !finishing else { return }
        controlsVisible = true
        playerFocus = .surface
    }

    private func move(_ direction: MoveCommandDirection) {
        guard !finishing else { return }
        if timer.kind == .duration && !isComplete && (direction == .left || direction == .right) {
            adjust(direction == .left ? 60 : -60)
            return
        }
        guard direction == .up || direction == .down else { return }
        controlsVisible = true
        var stops: [PlayerFocus] = [.edit, .library]
        if timer.kind == .date { stops.append(.spectacle) }
        if picture.possible || picture.active { stops.append(.picture) }
        if timer.kind == .duration { stops.insert(.restart, at: 0) }
        if timer.kind == .duration && !isComplete { stops.insert(.pause, at: 0) }
        guard let index = playerFocus.flatMap({ stops.firstIndex(of: $0) }) else {
            playerFocus = direction == .down ? stops.first : stops.last
            return
        }
        let next = index + (direction == .down ? 1 : -1)
        playerFocus = stops.indices.contains(next) ? stops[next] : .surface
    }

    private var timerEditToken: [TimeInterval] {
        [timer.beganAt.timeIntervalSinceReferenceDate, timer.dueAt.timeIntervalSinceReferenceDate, timer.pausedAt?.timeIntervalSinceReferenceDate ?? 0]
    }

    private var sceneryMotion: Bool {
        let power = ProcessInfo.processInfo
        return !reduceMotion && (timer.theme == .goodnight || timer.animatesLandscape)
            && !power.isLowPowerModeEnabled && power.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }

    @ViewBuilder private func timerWorld(at now: Date, progress: Double, complete: Bool, finishAge: Double?) -> some View {
        let fuseStyle = timer.burningFuse
        let outro = fuseStyle != nil ? FuseWorld.celebrationDuration : SceneryFall.end
        let active = playerScenePhase == .active && !timer.isPaused && !openedAfterFinish
            && (timer.theme == .coaster ? ending == .live : (!complete || (finishAge ?? 9) < outro))
        let autoplay = timer.theme.isAutoplay && sceneryMotion && playerScenePhase == .active && !timer.isPaused && !complete
        if timer.isNewYear {
            let animate = sceneryMotion && playerScenePhase == .active && !timer.isPaused
            // Both world and readout use the same sampling instant: the
            // lights/sign switch at the same midnight frame as the digits.
            NewYearWorld(state: NewYearState(timer: timer, now: now), motion: animate, showGreeting: false)
        } else if timer.theme == .webSling {
            WebSlingAutoplayView(seed: timer.activeWebSlingSeed, look: timer.webSlingLook ?? .init(),
                                animate: autoplay,
                                finished: complete, pullBack: sceneryMotion && !openedAfterFinish,
                                finishDeadline: openedAfterFinish || reduceMotion ? nil : timer.dueAt,
                                buildSeconds: timer.kind == .duration ? timer.dueAt.timeIntervalSince(timer.pausedAt ?? Date()) : nil,
                                buildDeadline: timer.kind == .duration ? timer.dueAt : nil,
                                runDuration: timer.kind == .duration ? TimeInterval(timer.durationSeconds) : 0)
                .id(timer.activeWebSlingSeed)
        } else if timer.theme == .hwvh {
            HWvHAutoplayView(timer: timer, now: now, animate: autoplay)
                .id(timer.activeHWvHSeed)
        } else if timer.theme.isCastle {
            let span = timer.dueAt.timeIntervalSince(timer.beganAt)
            let moving = sceneryMotion
            BedtimeScene(progress: progress, seconds: moving ? progress * span : 0,
                         seed: timer.storySeed ?? timer.fuseRun, still: !moving,
                         finishAge: complete && openedAfterFinish ? 3.4 : finishAge)
        } else if let style = timer.dateIllustration {
            CalendarScene(style: style, animate: playerScenePhase == .active && !reduceMotion,
                          finishAge: openedAfterFinish ? nil : finishAge)
        } else if let style = fuseStyle {
            FuseWorld(style: style, progress: progress, animate: active, completeAge: openedAfterFinish && complete ? 9 : finishAge,
                      calm: reduceMotion, span: timer.dueAt.timeIntervalSince(timer.beganAt),
                      seed: timer.fuseRun, soundName: timer.fuseSound == true ? timer.fuseSoundName : nil,
                      deadline: timer.dueAt, material: timer.activeFuseMaterial)
        } else if let plate = timer.theme.behindClockPlate {
            let motion = sceneryMotion
            let elapsed = progress * timer.dueAt.timeIntervalSince(timer.beganAt)
            if motion && !plate.supportsMotion {
                SceneryVignette(plate: plate, seconds: elapsed, finishAge: finishAge)
            } else {
                BehindClockBackdrop(plate: plate, animate: motion && active, finishAge: finishAge)
                    .overlay {
                        if motion { SceneryVignette(plate: plate, seconds: elapsed, finishAge: finishAge) }
                    }
            }
        } else {
            MetalWorld(theme: timer.theme, progress: progress, animate: active,
                       completeAge: openedAfterFinish ? nil : finishAge,
                       calm: timer.theme == .beams ? !sceneryMotion : reduceMotion,
                       span: timer.dueAt.timeIntervalSince(timer.beganAt),
                       ride: timer.theme == .coaster ? timer.rideLook : nil,
                       rideDeadline: timer.dueAt, ridePausedAt: timer.pausedAt,
                       rideSkipOutro: openedAfterFinish,
                       onRideCollapseFinished: { completeCollapse(for: timer.dueAt) })
        }
    }

    private func face(at now: Date, deadline: String, eventName: String?) -> some View {
        let sample = timer.sample(at: now)
        return ZStack {
            let finishAge = sample.done ? now.timeIntervalSince(timer.dueAt) : nil
            timerWorld(at: now, progress: sample.elapsed, complete: sample.done, finishAge: finishAge)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            DateSpectacleLayer(show: spectacle, timer: timer, now: now)
                .ignoresSafeArea()
            TVCountdownFace(timer: timer, now: now, reduceMotion: reduceMotion,
                            deadline: deadline, eventName: eventName)
            if timer.showsProgressBar && !sample.done {
                GeometryReader { edge in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(.black.opacity(0.42))
                        Rectangle().fill(timer.theme.colors.1)
                            .frame(width: edge.size.width * sample.elapsed)
                    }
                    .frame(width: edge.size.width, height: 5)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .compositingGroup()
                .opacity(0.2)
                .ignoresSafeArea()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(tr("Progress"))
                .accessibilityValue(sample.elapsed.formatted(.percent.precision(.fractionLength(0))))
                .accessibilityIdentifier("timer-edge-progress")
            }
        }.allowsHitTesting(false)
    }
}

private struct TimerRestScreen: View {
    let action: () -> Void
    @FocusState private var restartFocused: Bool

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                VStack {
                    HStack {
                        Text(tick.date, format: .dateTime.hour().minute().second())
                            .accessibilityIdentifier("coaster-clock")
                        Spacer()
                        Text(tick.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                            .accessibilityIdentifier("coaster-date")
                    }
                    .font(.system(size: 32, weight: .medium, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.64))
                    Spacer()
                }
                .padding(.horizontal, 64)
                .padding(.top, 38)
            }.allowsHitTesting(false)
            GeometryReader { viewport in
                Button(tr("Start Over"), action: action)
                    .buttonStyle(TimerRestartStyle())
                    .focusEffectDisabled()
                    .focused($restartFocused)
                    .accessibilityIdentifier("coaster-start-over")
                    .position(x: viewport.size.width / 2, y: viewport.size.height * 0.92)
            }.ignoresSafeArea()
        }
        .defaultFocus($restartFocused, true)
        .task { restartFocused = true }
    }
}

private struct TimerRestartStyle: ButtonStyle {
    @Environment(\.isFocused) var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 26, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .padding(.vertical, 12)
            .overlay {
                if focused {
                    Capsule().strokeBorder(.white, lineWidth: configuration.isPressed ? 2 : 1)
                }
            }
            .contentShape(Capsule())
            .compositingGroup()
            .opacity(0.6)
    }
}

private struct CountdownSizePicker: View {
    let timer: Countdown
    let finish: (CountdownTextSize?) -> Void

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Text(tr("Countdown size")).font(.title.bold())
                Spacer()
                Button(tr("Cancel")) { finish(nil) }.buttonStyle(SoftButtonStyle())
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28), count: 3), spacing: 24) {
                ForEach(CountdownTextSize.allCases, id: \.self) { size in
                    Button { finish(size) } label: {
                        Color.black.aspectRatio(16.0 / 9, contentMode: .fit)
                            .overlay {
                                TimerArtwork(timer: timer)
                            }
                            .overlay {
                                EditorClock(timer: timer, size: size)
                            }
                            .overlay(alignment: .topLeading) {
                                HStack {
                                    Text(size.label)
                                    if timer.textSize == size {
                                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.mint)
                                    }
                                }
                                .font(.system(size: 30, weight: .bold, design: .rounded))
                                .padding(.horizontal, 18).padding(.vertical, 9)
                                .background(.black.opacity(0.72), in: Capsule()).padding(20)
                            }
                            .clipShape(.rect(cornerRadius: 30))
                    }
                    .buttonStyle(CardStyle())
                    .accessibilityLabel(size.label)
                    .accessibilityAddTraits(timer.textSize == size ? .isSelected : [])
                    .accessibilityIdentifier("size-\(size.rawValue)")
                }
            }
        }
        .frame(width: 1400)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.03, green: 0.06, blue: 0.14).ignoresSafeArea())
        .onExitCommand { finish(nil) }
    }
}
