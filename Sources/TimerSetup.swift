import SwiftUI

/// Keep a library that's left open overnight in sync with a fresh launch.
/// Calendar changes also reschedule the wake-up for the local time zone.
struct StarterRefresh: ViewModifier {
    let refresh: () -> Void
    @Environment(\.scenePhase) private var phase
    @State private var calendarChange = 0

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in calendarChange += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in calendarChange += 1 }
            .task(id: phase == .active ? calendarChange : nil) {
                guard phase == .active else { return }
                while !Task.isCancelled {
                    refresh()
                    let next = StarterTimers.nextRefresh(after: .now, zone: .current)
                    do { try await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow))) }
                    catch { return }
                }
            }
    }
}

#if DEBUG && !os(tvOS)
extension Countdown {
    static func screenshotTimer(_ scene: String) -> Countdown? {
        guard let theme = Theme(rawValue: scene) else { return nil }
        let now = Date.now
        var timer = Countdown.duration(title: theme.title, minutes: 5, theme: theme, now: now.addingTimeInterval(-96))
        timer.pausedAt = now
        timer.fuseSeed = 513
        timer.ride = RideAppearance(seed: 472)
        if theme == .confetti {
            timer.pausedAt = timer.dueAt.addingTimeInterval(-3.77)
        }
        return timer
    }
}
#endif

enum LookCategory: String, CaseIterable, Identifiable {
    case worlds = "Animated worlds"
    case webSling = "WebSling Autoplay"
    case hwvh = "HWvH Autoplay"
    case coasters = "Roller coasters"
    case landscapes = "Scenery"
    case trails = "Fuses"
    case random = "Random each start"
    var id: Self { self }

    func title(for kind: Kind) -> String {
        if self == .hwvh { return Theme.hwvh.title }
        return self == .trails && kind == .date ? tr("Illustrations") : tr(rawValue)
    }

    static func category(for theme: Theme) -> Self {
        if theme == .webSling { return .webSling }
        if theme == .hwvh { return .hwvh }
        if theme == .coaster { return .coasters }
        if theme.rawValue.hasPrefix("clock") { return .landscapes }
        if FuseStyle(theme: theme) != nil { return .trails }
        return .worlds
    }

    var first: Theme {
        switch self {
        case .webSling: .webSling
        case .hwvh: .hwvh
        case .coasters: .coaster
        case .landscapes: .clockRedwoods
        case .trails: .pumpkin
        case .worlds, .random: .beams
        }
    }
}

// Only controlled vocabulary leaves the editor. The local parser owns names and timing.
struct TimerSuggestion: Encodable, Equatable {
    let seconds: Int
    let cues: [String]
    let size: Int

    init?(_ request: TimerRequest, currentSize: CountdownTextSize) {
        guard !request.random else { return nil }
        let words = Set(request.name.lowercased().split { !$0.isLetter }.map(String.init))
        let rules = [
            ("dragon", "dragon dragons"), ("coaster", "coaster coasters rollercoaster"),
            ("castle", "castle"), ("balloon", "balloons balloon"), ("lantern", "lanterns lantern"),
            ("valley", "meadow valley spring"), ("ocean", "ocean coral aquarium fish underwater sea beach swim"),
            ("space", "space stars planets"), ("party", "party celebration birthday"), ("bath", "bath bathtime"),
            ("sleep", "bed bedtime sleep pajamas pyjamas sleepy goodnight nap"), ("clean", "cleanup tidy cleaning clean toys chores"),
            ("read", "read reading story stories storytime books book"), ("focus", "study studying homework practice focus pomodoro"),
            ("relax", "breathe breathing rest calm meditate quiet yoga"), ("play", "play playtime recess games break")
        ]
        cues = rules.compactMap { cue, terms in
            words.isDisjoint(with: terms.components(separatedBy: " ")) ? nil : cue
        }
        guard !cues.isEmpty else { return nil }
        guard request.minutes <= 1_440 else { return nil } // Keep the public suggestion API contract unchanged.
        seconds = request.minutes * 60
        size = (Self.requestedSize(words) ?? currentSize).suggestionSize
    }

    static func requestedSize(_ words: Set<String>) -> CountdownTextSize? {
        guard !words.isDisjoint(with: ["digits", "text", "numbers", "font"]) else { return nil }
        if words.contains("huge") || words.contains("giant") { return .huge }
        if words.isSuperset(of: ["extra","large"]) { return .extraLarge }
        if words.contains("big") || words.contains("large") { return .large }
        return words.contains("small") ? .small : nil
    }

    struct Result: Decodable {
        let mode: String
        let theme: Theme
        let seconds: Int
        let size: Int
    }

    func resolve() async -> Theme? {
        let url = URL(string: "https://countdown.nathanfennel.com/api/timer")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 9)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONEncoder().encode(self)
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, response.url == url, data.count <= 2048,
              let result = try? JSONDecoder().decode(Result.self, from: data),
              result.mode == "duration", result.seconds == seconds, result.size == size,
              !result.theme.isAutoplay else { return nil }
        return result.theme
    }
}

struct SuggestionLatency {
    let defaults: UserDefaults
    private let key = "timer-suggestion-latency"
    func shouldSkip(at now: Date) -> Bool {
        defaults.double(forKey: key + "-until") > now.timeIntervalSince1970
    }
    func record(seconds: Double, at now: Date) {
        var samples = defaults.array(forKey: key) as? [Double] ?? []
        samples = Array(samples.suffix(4)) + [seconds]
        if samples.count == 5 && samples.reduce(0, +) > 25 {
            defaults.set(now.timeIntervalSince1970 + 1800, forKey: key + "-until")
            samples.removeAll()
        }
        defaults.set(samples, forKey: key)
    }
}

#if !os(tvOS)
struct TimerDescriptionField: View {
    @Binding var title: String
    @Binding var kind: Kind
    @Binding var target: Date
    @Binding var theme: Theme
    @Binding var size: CountdownTextSize
    @Binding var random: Bool
    let setMinutes: (Int) -> Void
    @State private var phrase = ""
    @State private var pending: TimerSuggestion?
    private let latency = SuggestionLatency(defaults: .standard)

    var body: some View {
        HStack {
            TextField(tr("Describe a timer"), text: $phrase)
                .accessibilityIdentifier("timer-description")
                .onSubmit(apply)
                .disabled(pending != nil)
            if pending != nil {
                ProgressView().controlSize(.small)
                Button("Cancel") { pending = nil }
            } else {
                Button(action: apply) {
                    Image(systemName: "sparkles").padding(6)
                }
                .accessibilityLabel(tr("Describe a timer"))
                .accessibilityIdentifier("timer-suggest")
                .disabled(phrase.isEmpty)
            }
        }
        .buttonStyle(.borderless)
        .task(id: pending) {
            guard let query = pending else { return }
            let start = ContinuousClock.now
            let result = await query.resolve()
            guard !Task.isCancelled, pending == query else { return }
            let elapsed = start.duration(to: .now)
            latency.record(seconds: Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18, at: .now)
            pending = nil
            if let result, elapsed < .milliseconds(9500) { theme = result }
        }
        .task(id: pending) {
            guard pending != nil else { return }
            do { try await Task.sleep(for: .milliseconds(9500)) } catch { return }
            latency.record(seconds: 9.5, at: .now)
            pending = nil
        }
        .onChange(of: theme) {
            if theme != Theme.suggest(for: title, kind: kind) { pending = nil }
        }
        .onChange(of: random) { if random { pending = nil } }
        .onChange(of: kind) { if kind == .date { pending = nil } }
    }

    private func apply() {
        let input = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, pending == nil else { return }
        phrase = ""
        if let event = EventRequest(input) {
            kind = .date
            target = event.target
            title = event.name
            theme = Theme.suggest(for: event.name.isEmpty ? event.preset.rawValue : event.name, kind: .date)
            random = false
        } else if let request = TimerRequest(input) {
            kind = .duration
            setMinutes(request.minutes)
            title = request.name
            random = request.random
            theme = request.random ? Theme.allCases.filter { !$0.isAutoplay }.randomElement() ?? .beams : request.theme
            let words = Set(request.name.lowercased().split { !$0.isLetter }.map(String.init))
            if let requested = TimerSuggestion.requestedSize(words) { size = requested }
            if !latency.shouldSkip(at: .now) { pending = TimerSuggestion(request, currentSize: size) }
        } else {
            title = String(input.prefix(120))
            theme = Theme.suggest(for: title, kind: kind)
        }
    }
}

struct SceneOptions: View {
    let timer: Countdown
    @Binding var ride: RideAppearance
    @Binding var material: FuseMaterial?
    @Binding var webLook: WebSlingLook
    @Binding var hwvhTrack: HWvHTrack?
    @Binding var random: Bool

    var body: some View {
        if timer.kind == .duration {
            Toggle(tr("Random each start"), isOn: $random)
        }
        if timer.randomLook != true && timer.theme == .webSling {
            webChoices(tr("World"), WebSlingLook.World.allCases, $webLook.world, WebChoice.world)
            webChoices(tr("Activity"), WebSlingLook.Activity.allCases, $webLook.activity, WebChoice.activity)
        }
        if timer.randomLook != true && timer.theme == .hwvh {
            Picker(tr("Track"), selection: $hwvhTrack) {
                Text(tr("Random")).tag(HWvHTrack?.none)
                ForEach(HWvHTrack.allCases) { Text($0.title).tag(Optional($0)) }
            }
            .accessibilityIdentifier("hwvh-track")
        }
        if timer.randomLook != true && timer.theme == .coaster {
            Picker(tr("Track"), selection: $ride.layout) {
                ForEach(RideLayout.allCases) { Text($0.title).tag($0) }
            }
            Picker(tr("Speed"), selection: $ride.speed) {
                ForEach(RideSpeed.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            Picker(tr("Inversions"), selection: $ride.inversions) {
                if ride.inversions == nil { Text("—").tag(RideInversions?.none) }
                ForEach(RideInversions.allCases, id: \.self) { Text(Local.digits($0.rawValue)).tag(Optional($0)) }
            }
            Picker(tr("Scenery"), selection: $ride.backdrop) {
                ForEach(RideBackdrop.choices, id: \.self) { Text($0.title).tag($0) }
            }.onChange(of: ride.backdrop) { ride.shuffleScenery = false }
            Picker(tr("Texture"), selection: $ride.texture) {
                ForEach(RideTexture.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker(tr("Rail paint"), selection: $ride.paint) {
                ForEach(RidePaint.allCases) { Text($0.title).tag($0) }
            }.onChange(of: ride.paint) { ride.shufflePaint = false }
        }
        if timer.burningFuse != nil || timer.randomLook == true {
            Picker(tr("Fuse type"), selection: $material) {
                Text(tr("Random")).tag(FuseMaterial?.none)
                ForEach(FuseMaterial.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            }
        }
    }

    private func webChoices<Value: Hashable>(_ title: String, _ values: [Value],
                                             _ selection: Binding<Value>, _ choice: @escaping (Value) -> WebChoice) -> some View {
        VStack(alignment: .leading) {
            Text(title)
            ScrollView(.horizontal) {
                HStack(alignment: .top) {
                    ForEach(values, id: \.self) { value in
                        let item = choice(value)
                        let selected = value == selection.wrappedValue
                        Button { selection.wrappedValue = value } label: {
                            VStack {
                                item.preview.frame(width: 112, height: 63)
                                    .clipShape(.rect(cornerRadius: 9))
                                    .overlay {
                                        if selected { RoundedRectangle(cornerRadius: 9).strokeBorder(.mint, lineWidth: 3) }
                                    }
                                Text(item.title).font(.caption.bold())
                            }.frame(width: 112)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }
}
#endif
