import SwiftUI
import UniformTypeIdentifiers

struct DesktopEditor: View {
    private let original: Countdown?
    let photos: DesktopPhotos
    let finish: (Countdown, PhotoSlides) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var kind: Kind
    @State private var minutes: String
    @State private var halfMinute: Bool
    @State private var date: Date
    @State private var theme: Theme
    @State private var ride: RideAppearance
    @State private var material: FuseMaterial?
    @State private var random: Bool
    @State private var webLook: WebSlingLook
    @State private var hwvhTrack: HWvHTrack?
    @State private var size: CountdownTextSize
    @State private var showsProgress: Bool
    @State private var motion: Bool
    @State private var draft: PhotoSlides
    @State private var addingPhotos = false
    @State private var staged: [CountdownPhoto] = []
    @State private var pending: Task<Void, Never>?
    @State private var importError: String?
    @State private var showingBackgrounds = false
    @State private var draftID = UUID()
    @State private var preview = false
    @State private var previewStart = Date.now
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(timer: Countdown?, quick: DesktopSession.QuickTimer, photos: DesktopPhotos,
         finish: @escaping (Countdown, PhotoSlides) -> Void) {
        original = timer
        self.photos = photos
        self.finish = finish
        _draft = State(initialValue: photos.sequence(for: timer?.id))
        _title = State(initialValue: timer?.automaticTitle == true ? "" : timer?.displayTitle ?? "")
        _kind = State(initialValue: timer?.kind ?? .duration)
        _minutes = State(initialValue: Local.digits(timer?.minutes ?? quick.seconds / 60))
        _halfMinute = State(initialValue: timer.map { $0.extraSeconds == 30 } ?? (quick.seconds % 60 == 30))
        _date = State(initialValue: timer?.kind == .date ? timer?.dueAt ?? .now : .now.addingTimeInterval(86_400))
        _webLook = State(initialValue: timer?.webSlingLook ?? .init(world: .meadow, activity: .cabin))
        _hwvhTrack = State(initialValue: timer?.hwvhTrack)
        _ride = State(initialValue: timer?.rideLook ?? RideAppearance(seed: .random(in: .min ... .max), inversions: .couple))
        _material = State(initialValue: timer?.fuseMaterial)
        _random = State(initialValue: timer?.randomLook == true)
        _theme = State(initialValue: timer?.theme ?? quick.theme)
        _size = State(initialValue: timer?.textSize ?? .standard)
        _showsProgress = State(initialValue: timer?.showProgressBarOverride ?? true)
        _motion = State(initialValue: timer?.animatesLandscape ?? true)
    }

    private var duration: Int? {
        guard let amount = DesktopNumber.parse(minutes) else { return nil }
        let seconds = amount * 60 + (halfMinute ? 30 : 0)
        return (30...(Countdown.maximumMinutes * 60)).contains(seconds) ? seconds : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text(original == nil ? tr("New timer") : tr("Edit timer"))
                .font(.system(.title, design: .rounded, weight: .heavy))
            Form {
                TimerDescriptionField(title: $title, kind: $kind, target: $date, theme: $theme,
                                      size: $size, random: $random) {
                    minutes = Local.digits($0)
                    halfMinute = false
                }
                TextField("Timer name", text: $title)
                    .accessibilityIdentifier("desktop-timer-name")
                Picker("Timer", selection: $kind) {
                    Text("Minutes").tag(Kind.duration)
                    Text("Date").tag(Kind.date)
                }.pickerStyle(.segmented)
                if kind == .duration {
                    LabeledContent("Minutes") {
                        TextField("Minutes", text: $minutes)
                            .labelsHidden()
                            .frame(width: 90)
                            .accessibilityIdentifier("desktop-duration")
                        Toggle("+ " + Local.duration(30), isOn: $halfMinute)
                            .toggleStyle(.button)
                            .accessibilityIdentifier("desktop-half-minute")
                    }
                    if duration == nil {
                        Text(verbatim: Local.duration(30) + " – " + Local.minutes(Countdown.maximumMinutes))
                            .font(.caption).foregroundStyle(.orange)
                    }
                } else {
                    DatePicker("Date", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                }
                if draft.photos.isEmpty {
                    LabeledContent("Background") {
                        Button(random && kind == .duration ? tr("Random") : theme.title) { showingBackgrounds = true }
                            .accessibilityIdentifier("desktop-background")
                    }
                    SceneOptions(timer: previewTimer, ride: $ride, material: $material, webLook: $webLook,
                                 hwvhTrack: $hwvhTrack, random: $random)
                }
                let sample = previewTimer
                TimerSampleCard {
                    ZStack {
                        DesktopArtwork(timer: sample, slides: draft, photos: photos)
                        DesktopReadout(timer: sample, sample: sample.sample(at: sample.beganAt))
                    }
                }
                Picker("Countdown size", selection: $size) {
                    ForEach(CountdownTextSize.allCases, id: \.self) { option in
                        Text(option.label).tag(option)
                    }
                }.pickerStyle(.segmented)
                if kind == .duration { Toggle("Show progress bar", isOn: $showsProgress) }
                Toggle("Animate landscape", isOn: $motion)
                photoOptions
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(DesktopAction())
                    .keyboardShortcut(.cancelAction)
                Button(original == nil ? tr("Save and start") : tr("Save changes"), action: save)
                    .buttonStyle(DesktopAction(primary: true))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("desktop-save-timer")
                    .disabled(pending != nil || (kind == .duration ? duration == nil : date <= .now))
            }
        }
        .padding(26)
        .frame(width: 550, height: 625)
        .sheet(isPresented: $showingBackgrounds) {
            BackgroundGallery(timer: previewTimer, selection: Binding(get: { theme }, set: { theme = $0; random = false }))
        }
        .fileImporter(isPresented: $addingPhotos, allowedContentTypes: [.image],
                      allowsMultipleSelection: true, onCompletion: importPhotos)
        .onDisappear {
            pending?.cancel()
            photos.deleteUnreferenced(staged)
        }
    }

    private var previewTimer: Countdown {
        let now = Date.now
        let seconds = duration ?? 300
        var timer = Countdown(id: original?.id ?? draftID, title: title, theme: theme, kind: kind,
                              minutes: seconds / 60, extraSeconds: seconds % 60, beganAt: now,
                              dueAt: kind == .date ? date : now.addingTimeInterval(Double(seconds)),
                              ride: original?.ride)
        applyScene(to: &timer)
        timer.textSizeOverride = size
        return timer
    }

    private var photoOptions: some View {
        Section("Photos") {
            HStack {
                Button(tr("Add photos") + "…", systemImage: "photo.badge.plus") { addingPhotos = true }
                    .accessibilityIdentifier("desktop-add-photos")
                    .disabled(pending != nil || draft.photos.count >= PhotoSlides.maximumPhotos)
                if pending != nil { ProgressView().controlSize(.small) }
                Spacer()
                Text(verbatim: "\(Local.digits(draft.photos.count)) / \(Local.digits(PhotoSlides.maximumPhotos))")
                    .environment(\.layoutDirection, .leftToRight)
                    .foregroundStyle(.secondary)
            }
            if let importError { Text(importError).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            if !draft.photos.isEmpty {
                HStack(spacing: 12) {
                    TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !preview)) { timeline in
                        DesktopSlides(sequence: draft, photos: photos,
                                      seconds: preview ? timeline.date.timeIntervalSince(previewStart) : 0,
                                      reduceMotion: reduceMotion)
                    }
                    .background(.black)
                    .frame(width: 155, height: 88)
                    .clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 9) {
                        Button(preview ? tr("Stop") : tr("Preview"), systemImage: preview ? "stop" : "play") {
                            previewStart = .now
                            preview.toggle()
                        }.disabled(draft.photos.count < 2)
                        Picker("Transition", selection: $draft.transition) {
                            ForEach(PhotoTransition.allCases) { value in Text(value.name).tag(value) }
                        }
                        Stepper(value: $draft.secondsPerSlide, in: 2...60, step: 1) {
                            Text(tr("Seconds per slide") + " · " + Local.digits(Int(draft.secondsPerSlide)))
                        }
                    }
                }
                ForEach(Array(draft.photos.enumerated()), id: \.element.id) { index, photo in
                    HStack {
                        Text(verbatim: Local.digits(index + 1)).monospacedDigit().foregroundStyle(.secondary)
                        if let image = photos.image(photo) {
                            Image(nsImage: image).resizable().scaledToFill()
                                .frame(width: 35, height: 23).clipped().accessibilityHidden(true)
                        }
                        Text(photo.name).lineLimit(1)
                        Spacer()
                        Button { draft.photos.swapAt(index, index - 1) } label: { Image(systemName: "arrow.up") }
                            .accessibilityLabel(Text(tr("Earlier") + " · " + photo.name))
                            .disabled(index == 0)
                        Button { draft.photos.swapAt(index, index + 1) } label: { Image(systemName: "arrow.down") }
                            .accessibilityLabel(Text(tr("Later") + " · " + photo.name))
                            .disabled(index == draft.photos.count - 1)
                        Button(role: .destructive) { draft.photos.removeAll { $0.id == photo.id } } label: {
                            Image(systemName: "minus.circle")
                        }.accessibilityLabel(Text(tr("Remove") + " · " + photo.name))
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }

    private func importPhotos(_ result: Result<[URL], Error>) {
        do {
            let urls = try result.get()
            let remaining = PhotoSlides.maximumPhotos - draft.photos.count
            let directory = photos.directory
            importError = nil
            pending = Task {
                let report = await Task.detached(priority: .userInitiated) {
                    var copied: [CountdownPhoto] = []
                    var failures: [String] = []
                    for url in urls.prefix(max(0, remaining)) {
                        do { copied.append(try DesktopPhotoImport.copy(from: url, into: directory)) }
                        catch { failures.append(error.localizedDescription) }
                    }
                    return (copied, failures)
                }.value
                guard !Task.isCancelled else {
                    photos.deleteUnreferenced(report.0)
                    return
                }
                staged.append(contentsOf: report.0)
                draft.photos.append(contentsOf: report.0)
                previewStart = .now
                if let first = report.1.first { importError = first }
                else if urls.count > remaining { importError = tr("Photo limit reached.") }
                pending = nil
            }
        } catch {
            importError = error.localizedDescription
        }
    }

    private func applyScene(to timer: inout Countdown) {
        timer.randomLook = kind == .duration && draft.photos.isEmpty && random ? true : nil
        timer.fuseMaterial = material
        if theme == .coaster { timer.ride = ride }
        if theme == .webSling {
            timer.webSlingLook = webLook
            timer.webSlingSeed = original?.webSlingSeed
        }
        timer.hwvhTrack = theme == .hwvh && timer.randomLook != true ? hwvhTrack : nil
        timer.hwvhSeed = theme == .hwvh && timer.randomLook != true ? (original?.hwvhSeed ?? timer.activeHWvHSeed) : nil
    }

    private func save() {
        let now = Date.now
        let name = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        var timer: Countdown
        switch kind {
        case .duration:
            guard let duration else { return }
            if let original, original.kind == .duration, original.durationSeconds == duration {
                timer = original
            } else {
                timer = Countdown(id: original?.id ?? draftID, title: name, theme: theme,
                                  kind: kind, minutes: duration / 60, extraSeconds: duration % 60, beganAt: now,
                                  dueAt: now.addingTimeInterval(Double(duration)))
            }
        case .date:
            guard date > now else { return }
            if let original, original.kind == .date, original.dueAt == date {
                timer = original
            } else {
                timer = Countdown(id: original?.id ?? draftID, title: name, theme: theme, kind: kind,
                                  minutes: 1, beganAt: now, dueAt: date, targetTimeZone: TimeZone.current.identifier)
            }
        }
        timer.title = name
        timer.theme = theme
        timer.automaticTitle = name.isEmpty
        timer.starterKey = nil
        timer.recognizeNewYearPreset()
        timer.textSizeOverride = size == .standard ? nil : size
        timer.showProgressBarOverride = showsProgress
        timer.landscapeMotionOverride = motion
        applyScene(to: &timer)
        if timer.randomLook == true && original?.randomLook != true { timer = timer.restarted(at: now) }
        finish(timer, draft)
        dismiss()
    }
}
