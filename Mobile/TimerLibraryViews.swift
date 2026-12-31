import SwiftUI

extension Countdown {
    // The mobile card shows the duration or date on a separate line.
    // Resolve unnamed built-in scenes in the current language on each launch.
    var mobileTitle: String {
        if isNewYear { return displayTitle }
        guard automaticTitle == true, backgroundMedia == nil else { return displayTitle }
        if randomLook == true { return tr("Random") }
        return theme == .coaster ? rideLook.layout.title : theme.title
    }

    var mobileDetail: String {
        if kind == .duration { return Local.duration(durationSeconds) }
        if backgroundMedia != nil && title.isEmpty { return targetClock() }
        return targetLabel(compact: true)
    }

    var mobileIcon: String {
        guard let media = backgroundMedia else { return theme.icon }
        return media.isVideo ? "video.fill" : "photo.fill"
    }
}

enum CountdownPalette {
    static let ink = Color(red: 0.07, green: 0.075, blue: 0.19)
    static let sun = Color(red: 1, green: 0.82, blue: 0.31)
    static let mint = Color(red: 0.38, green: 0.93, blue: 0.84)
    static let sky = LinearGradient(
        colors: [Color(red: 0.13, green: 0.13, blue: 0.32), ink, Color(red: 0.035, green: 0.05, blue: 0.12)],
        startPoint: .top, endPoint: .bottom
    )
}

/// A small version of the stopwatch on the app icon.
private struct StopwatchFace: View {
    var body: some View {
        ZStack {
            Capsule().fill(.orange).frame(width: 14, height: 6).offset(y: -21)
            Capsule().fill(.mint).frame(width: 9, height: 5)
                .rotationEffect(.degrees(42)).offset(x: 15, y: -15)
            Circle().fill(Color(red: 1, green: 0.97, blue: 0.86))
                .overlay { Circle().strokeBorder(CountdownPalette.sun.gradient, lineWidth: 4) }
            Circle().trim(from: 0, to: 0.72)
                .stroke(Color.teal, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(6)
            HStack(spacing: 7) {
                Ellipse().frame(width: 3, height: 5)
                Ellipse().frame(width: 3, height: 5)
            }.offset(y: -1)
            Circle().trim(from: 0.08, to: 0.42)
                .stroke(style: StrokeStyle(lineWidth: 1.9, lineCap: .round))
                .frame(width: 8, height: 8).offset(y: 2)
        }
        .frame(width: 40, height: 40)
        .foregroundStyle(CountdownPalette.ink)
        .rotationEffect(.degrees(-10))
        .accessibilityHidden(true)
    }
}

struct TimerLibraryContent: View {
    let library: Library
    let featured: Countdown?
    let newTimer: () -> Void
    let feedback: () -> Void
    let open: (Countdown) -> Void
    let edit: (Countdown) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var widthClass
    @Environment(\.verticalSizeClass) private var heightClass

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 12) {
                    StopwatchFace()
                    Text(verbatim: Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? tr("Kids Countdown Timer"))
                        .font(.system(.title, design: .rounded, weight: .heavy))
                        .lineLimit(2).minimumScaleFactor(0.75)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    Button(action: feedback) {
                        Image(systemName: "bubble.left")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.09), in: Circle())
                    }
                    .accessibilityLabel(tr("Feedback"))
                    .accessibilityIdentifier("mobile-feedback")
                }
                if let featured {
                    card(featured, large: true)
                        .id(featured.id)
                }
                HStack {
                    Text("Timers")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 6)
                    Button(action: newTimer) {
                        Label("New timer", systemImage: "plus")
                            .font(.system(.headline, design: .rounded))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .foregroundStyle(CountdownPalette.ink)
                            .background(CountdownPalette.mint, in: Capsule())
                    }
                    .accessibilityIdentifier("mobile-new-timer")
                }
                let minimum: CGFloat = widthClass == .regular ? 206 : 150
                let grid = typeSize.isAccessibilitySize ? GridItem(.flexible()) : GridItem(.adaptive(minimum: minimum), spacing: 14)
                LazyVGrid(columns: [grid], spacing: 14) {
                    ForEach(library.timers.filter { $0.id != featured?.id }) { timer in
                        card(timer, large: false)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, widthClass == .regular ? 30 : 18)
            .padding(.top, 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
    }

    private func card(_ timer: Countdown, large: Bool) -> some View {
        TimerTile(timer: timer, library: library, large: large,
                  height: large ? (heightClass == .compact ? 158 : widthClass == .regular ? 310 : 228)
                                : (widthClass == .regular ? 180 : 150),
                  open: { open(timer) }, edit: { edit(timer) })
    }
}

private struct TimerTile: View {
    let timer: Countdown
    let library: Library
    let large: Bool
    let height: CGFloat
    let open: () -> Void
    let edit: () -> Void
    @State private var confirmingDelete = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: large ? 28 : 22, style: .continuous)
        Button(action: open) {
            Group {
                if large {
                    TimelineView(.periodic(from: .now, by: 1)) { tick in
                        feature(at: tick.date)
                    }
                } else {
                    summary
                }
            }
            .padding(large ? 20 : 14)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
            .background(LinearGradient(colors: [.clear, .black.opacity(0.08), .black.opacity(0.84)],
                                       startPoint: .top, endPoint: .bottom))
            .background {
                if let media = timer.backgroundMedia {
                    BackdropPoster(media: media, maxPixels: large ? 1280 : 640)
                } else if large && timer.theme == .clockBalloonValley && timer.randomLook != true {
                    // Keep the balloons in the frame even in a wide, short window.
                    GeometryReader { space in
                        TimerArtwork(timer: timer)
                            .aspectRatio(16.0 / 9.0, contentMode: .fill)
                            .frame(width: space.size.width, height: space.size.height, alignment: .top)
                    }
                } else {
                    LibraryArtwork(timer: timer)
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(0.16)) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mobile-preset")
        .contextMenu { actions }
        .overlay(alignment: .topTrailing) {
            Menu { actions } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.black.opacity(0.48), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel(tr("Edit timer") + " · " + timer.mobileTitle)
            .accessibilityIdentifier("mobile-preset-actions")
            .padding(large ? 6 : 3)
        }
        .confirmationDialog("Delete timer", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                Usage.shared.count(.delete)
                library.removeOnPhone(timer.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(timer.mobileTitle)
        }
    }

    @ViewBuilder private var actions: some View {
        Button("Edit", systemImage: "pencil", action: edit)
        Button("Delete", systemImage: "trash", role: .destructive) { confirmingDelete = true }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 5) {
            Spacer(minLength: 40)
            Text(timer.mobileTitle)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
            Label(timer.mobileDetail, systemImage: timer.kind == .date ? "calendar" : "play.fill")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(2).minimumScaleFactor(0.8)
        }
        .shadow(color: .black.opacity(0.65), radius: 4, y: 1)
    }

    private func feature(at now: Date) -> some View {
        let active = library.canResume(timer, at: now)
        let sample = active ? timer.sample(at: now) : TimerSample(seconds: timer.durationSeconds, elapsed: 0)
        let action = timer.kind == .date ? tr(timer.dueAt <= now ? "Finished" : "Upcoming")
            : tr(active ? (timer.isPaused ? "Paused" : "Resume") : "Start")
        return VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 46)
            Text(timer.mobileTitle)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.85).multilineTextAlignment(.leading)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    value(sample).fixedSize()
                    Spacer(minLength: 0)
                    play(action).fixedSize()
                }
                VStack(alignment: .leading, spacing: 10) {
                    value(sample)
                    play(action)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([timer.mobileTitle, active ? sample.spokenRemaining : timer.mobileDetail, action].joined(separator: ", "))
    }

    @ViewBuilder private func value(_ sample: TimerSample) -> some View {
        if timer.kind == .date {
            Text(timer.mobileDetail).font(.system(.title2, design: .rounded, weight: .heavy))
        } else {
            Text(sample.clock)
                .environment(\.layoutDirection, .leftToRight)
                .font(.system(.largeTitle, design: .rounded, weight: .black).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.45)
        }
    }

    private func play(_ title: String) -> some View {
        Label(title, systemImage: timer.kind == .date ? "calendar" : "play.fill")
            .font(.system(.headline, design: .rounded, weight: .bold))
            .foregroundStyle(CountdownPalette.ink)
            .padding(.horizontal, 22)
            .frame(minHeight: 50)
            .background(CountdownPalette.sun.gradient, in: Capsule())
    }
}
