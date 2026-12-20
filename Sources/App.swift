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
                              togglePause: {}, remove: {}, edit: {}, startsUncluttered: true)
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
            return defaults
        }
        #endif
        return .standard
    }
    @State private var showingEditor = false
    @State private var selected: Countdown?
    @State private var editing: Countdown?
    @FocusState private var focus: UUID?
    @State private var lastOpened: UUID?
    private let plus = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var body: some View {
        ZStack {
            Atmosphere(theme: .dusk, ambient: false, elapsed: 0, complete: false)
            ScrollView {
                VStack(alignment: .leading, spacing: 29) {
                    HStack(spacing: 19) {
                        Image(systemName: "hourglass").font(.system(size: 37, weight: .bold)).foregroundStyle(.mint)
                        Text("THE TIMER ROOM").font(.system(size: 25, weight: .heavy)).tracking(6).foregroundStyle(.mint)
                    }
                    Text("Kids Countdown Timer")
                        .font(.system(size: 68, weight: .black, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    Text("Little waits. Big days. Pick a countdown to put on the TV.")
                        .font(.system(size: 29, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.74))
                        .padding(.bottom, 12)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 24), count: 3), alignment: .leading, spacing: 22) {
                        Button { editing = nil; showingEditor = true } label: {
                            LibraryCard(title: "New timer", detail: "Minutes or a date", theme: nil)
                        }.buttonStyle(.plain).focusEffectDisabled().focused($focus, equals: plus)
                            .accessibilityIdentifier("timer-add")
                        ForEach(library.timers) { item in
                            Button { open(item) } label: {
                                TimelineView(.periodic(from: .now, by: 1)) { tick in
                                    let state = item.sample(at: tick.date)
                                    LibraryCard(title: item.title, detail: item.kind == .date
                                                ? item.targetLabel(compact: true) : "\(item.minutes) min",
                                                theme: item.theme, status: state.done ? "Finished"
                                                : item.isPaused ? "Paused" : item.kind == .date ? "Upcoming" : "Running")
                                }
                            }.buttonStyle(.plain).focusEffectDisabled().focused($focus, equals: item.id)
                                .accessibilityIdentifier("timer-\(item.id)")
                        }
                    }.focusSection()
                }.padding(.horizontal, 74).padding(.vertical, 56)
            }
            .defaultFocus($focus, plus)
            .disabled(showingEditor || selected != nil)
            .accessibilityHidden(showingEditor || selected != nil)
            if showingEditor {
                EditorScreen(editing: editing) {
                    showingEditor = false
                    if let editing { selected = editing }
                    else { focus = lastOpened ?? plus }
                    editing = nil
                } save: { item in
                    library.save(item)
                    showingEditor = false
                    editing = nil
                    lastOpened = item.id
                    selected = item
                }
                .transition(reduceMotion ? .identity : .opacity)
                .zIndex(1)
            }
            if let item = selected {
                FullTimer(timer: item) {
                    lastOpened = item.id
                    selected = nil
                    focus = item.id
                } restart: {
                    let next = item.restarted(at: .now)
                    library.save(next)
                    selected = next
                } togglePause: {
                    let next = item.toggledPause(at: .now)
                    library.save(next)
                    selected = next
                } remove: {
                    library.remove(item.id)
                    selected = nil
                    focus = plus
                } edit: {
                    editing = item
                    selected = nil
                    showingEditor = true
                }.transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98))).zIndex(2)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: showingEditor)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.29), value: selected?.id)
    }

    private func open(_ item: Countdown) {
        lastOpened = item.id
        if item.theme != .coaster && item.kind == .duration && item.sample(at: .now).done {
            let next = item.restarted(at: .now)
            library.save(next)
            selected = next
        } else {
            selected = item
        }
    }
}

private struct LibraryCard: View {
    @Environment(\.isFocused) private var isFocused
    var title: String
    var detail: String
    var theme: Theme?
    var status: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: theme?.icon ?? "plus")
                    .font(.system(size: 44, weight: .semibold)).foregroundStyle(swatches.1)
                    .frame(height: 52).accessibilityHidden(true)
                Spacer(minLength: 15)
                if let status {
                    Text(status).font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(swatches.1).padding(.horizontal, 14).padding(.vertical, 8)
                        .background(swatches.1.opacity(0.12), in: Capsule())
                }
            }
            Text(title).foregroundStyle(.white).font(.system(size: 38, weight: .heavy, design: .rounded)).lineLimit(2)
            Text(detail).font(.system(size: 23, weight: .medium)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 184, alignment: .leading)
        .padding(24)
        .background {
            RoundedRectangle(cornerRadius: 30)
                .fill(LinearGradient(colors: [swatches.0, Color(red: 0.04, green: 0.06, blue: 0.14)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay { RoundedRectangle(cornerRadius: 30).strokeBorder(isFocused ? .mint : .white.opacity(0.14), lineWidth: isFocused ? 4 : 1) }
        .accessibilityElement(children: .combine)
    }

    private var swatches: (Color, Color) { (theme ?? .ocean).colors }
}


#if DEBUG
/// The preview only supplies a short, synthetic timer. Every visible frame uses
/// the same native timer/player, Metal shaders and progression as the live app.
private enum MetalPreviewFixture {
    static let fromEnvironment: Countdown? = {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["KIDS_METAL_PREVIEW"] else { return nil }
        let theme = mode == "candy" ? .candyCane : (Theme(rawValue: mode) ?? .dusk)
        let now = Date.now
        let seconds = min(180, max(12, Double(env["KIDS_METAL_PREVIEW_SECONDS"] ?? "23") ?? 23))
        let offset = min(seconds + FuseWorld.celebrationDuration + 1, max(0, Double(env["KIDS_METAL_PREVIEW_ELAPSED"] ?? "0") ?? 0))
        let began = now.addingTimeInterval(-offset)
        let look = RideAppearance(layout: env["KIDS_METAL_RIDE_LAYOUT"].flatMap(RideLayout.init(rawValue:)) ?? .canyonBend,
                                  scenery: env["KIDS_METAL_RIDE_SCENERY"].flatMap(RideScenery.init(rawValue:)) ?? .sandstone,
                                  paint: env["KIDS_METAL_RIDE_PAINT"].flatMap(RidePaint.init(rawValue:)) ?? .automatic,
                                  seed: env["KIDS_METAL_RIDE_SEED"].flatMap(UInt64.init) ?? 819545)
        return Countdown(title: theme == .coaster ? look.layout.title : theme.title, theme: theme,
                         kind: .duration, minutes: 1, beganAt: began, dueAt: began.addingTimeInterval(seconds),
                         ride: theme == .coaster ? look : nil, showProgressBar: env["KIDS_METAL_PREVIEW_PROGRESS"] != "off")
    }()
}
#endif
