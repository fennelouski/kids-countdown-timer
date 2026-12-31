import SwiftUI
import CoreText

// Shared by the tvOS player and the noninteractive iOS display.
struct TVCountdownFace: View {
    let timer: Countdown
    let now: Date
    let reduceMotion: Bool
    let deadline: String
    let eventName: String?
    var preview = false

    var body: some View {
        ZStack {
            if !timer.isNewYear {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.11), location: 0.29),
                .init(color: .black.opacity(0.32), location: 0.67),
                .init(color: .black.opacity(0.17), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            }
            if timer.isNewYear {
                NewYearReadout(timer: timer, now: now, identifier: preview ? "preview-readout" : "timer-countdown-date", reduceMotionOverride: reduceMotion || preview)
            } else if timer.readoutOpacity(at: now) > 0 {
                if let eventName {
                    GeometryReader { screen in
                        Text(verbatim: eventName)
                            .font(.system(size: 54, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(width: screen.size.width * 0.84)
                            .modifier(CountdownFade(opacity: timer.readoutOpacity(at: now)))
                            .position(x: screen.size.width * 0.5,
                                      y: screen.size.height * (timer.dateIllustration == nil ? 0.29 : 0.91))
                            .accessibilityIdentifier(preview ? "preview-event-name" : "timer-event-name")
                    }
                    .modifier(CastleReadoutFrame(isCastle: timer.theme.isCastle))
                    .ignoresSafeArea()
                }
                CountdownReadout(timer: timer, reduceMotion: reduceMotion, deadline: deadline, snapshot: preview ? now : nil)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .modifier(CastleReadoutFrame(isCastle: timer.theme.isCastle))
                    .ignoresSafeArea()
            }
        }
    }
}

/// Measure the complete, uncompressed readout and scale it into the safe area.
/// Scaling the whole group keeps all separators, units and digits visible.
struct FittedReadout<Content: View>: View {
    let requested: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { available in
            content()
                .fixedSize()
                .visualEffect { view, measured in
                    view.scaleEffect(CountdownReadoutFit.scale(
                        requested: requested, content: measured.size,
                        available: .init(width: available.size.width * 0.88,
                                         height: available.size.height * 0.70)))
                }
                .frame(width: available.size.width, height: available.size.height)
        }
    }
}

struct DateRow: View {
    let sample: TimerSample
    var body: some View {
        HStack(spacing: 76) {
            DatePart(value: sample.day, label: tr("DAYS"))
            DatePart(value: sample.hour, label: tr("HOURS"))
            DatePart(value: sample.minute, label: tr("MINUTES"))
            DatePart(value: sample.second, label: tr("SECONDS"))
        }
    }
}

struct DurationStyle: ViewModifier {
    let theme: Theme
    func body(content: Content) -> some View {
        content
            .environment(\.layoutDirection, .leftToRight)
            .font(.system(size: 150, weight: theme == .goodnight ? .bold : .black, design: .rounded))
            .foregroundStyle(theme == .goodnight ? Color(red: 1, green: 0.89, blue: 0.77) : Color.white)
            .monospacedDigit()
            .lineLimit(1)
    }
}

private struct CountdownReadout: View {
    let timer: Countdown
    let reduceMotion: Bool
    let deadline: String

    let snapshot: Date?

    private var readoutID: String {
        if snapshot != nil { return "preview-readout" }
        return timer.kind == .date ? "timer-countdown-date" : "timer-countdown-value"
    }

    var body: some View {
        if let snapshot {
            readout(at: snapshot)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: timer.isPaused)) { timeline in
                readout(at: timeline.date)
            }
        }
    }

    @ViewBuilder private func readout(at now: Date) -> some View {
        let sample = timer.sample(at: now)
        let beat = timer.finalBeat(at: now)
        let growth = reduceMotion ? 0 : beat.intensity * (0.23 + 0.15 * beat.pulse)
        let remaining = timer.dueAt.timeIntervalSince(timer.pausedAt ?? now)
        if timer.theme == .goodnight && remaining <= Double(FinaleDigit.start) && timer.kind == .duration {
            // Keep the same quiet clock color through zero, without the starburst.
            FittedReadout(requested: timer.textSize.scale) {
                Text(Local.digits(sample.seconds))
                    .font(.system(size: 162, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color(red: 1, green: 0.89, blue: 0.77))
            }
                .accessibilityLabel(sample.clock)
                .accessibilityIdentifier(readoutID)
                .modifier(CountdownFade(opacity: timer.readoutOpacity(at: now)))
        } else if let digit = FinaleDigit(remaining: remaining, reduceMotion: reduceMotion) {
            Canvas { context, size in
                context.withCGContext { FinaleArt.draw(digit, in: $0, size: size) }
            }
            .opacity(timer.isPaused ? max(0.85, digit.opacity) : digit.opacity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: timer.kind == .date ? deadline : sample.clock))
            .accessibilityValue(Text(verbatim: timer.kind == .date ? sample.spokenRemaining : ""))
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier(readoutID)
        } else if timer.kind == .date {
            FittedReadout(requested: timer.textSize.scale * (1 + growth * 0.32)) {
                DateRow(sample: sample)
            }
            .padding(.top, timer.dateIllustration == nil ? 0 : 370)
            .shadow(color: .yellow.opacity(0.8 * beat.intensity), radius: 24 * beat.intensity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: deadline))
            .accessibilityValue(Text(verbatim: sample.spokenRemaining))
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier(readoutID)
            .modifier(CountdownFade(opacity: timer.readoutOpacity(at: now)))
        } else {
            let prefix = timer.durationPrefix(at: now, reduceMotion: reduceMotion)
            FittedReadout(requested: timer.textSize.scale * (1 + growth)) {
                Group {
                    if sample.seconds < 60 {
                        HStack(spacing: 0) {
                            FadingPrefixGlyph(presence: prefix.zero) {
                                Text(Local.digits(0)).opacity(prefix.zero).accessibilityHidden(true)
                            }
                            FadingPrefixGlyph(presence: prefix.colon) {
                                Text(":").opacity(prefix.colon).accessibilityHidden(true)
                            }
                            Text(Local.digits(sample.second, 2))
                        }
                    } else {
                        Text(sample.clock)
                    }
                }
                .modifier(DurationStyle(theme: timer.theme))
            }
            .frame(maxHeight: timer.theme.isAutoplay ? 300 : .infinity)
            .frame(maxHeight: .infinity, alignment: timer.theme.isAutoplay ? .top : .center)
            .shadow(color: .black.opacity(timer.theme.isAutoplay ? 0.74 : 0), radius: 10, y: 4)
            .shadow(color: .yellow.opacity(beat.intensity), radius: 22 * beat.intensity)
            .shadow(color: .orange.opacity(beat.intensity * 0.9), radius: 43 * beat.intensity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(sample.clock)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityIdentifier(readoutID)
            .modifier(CountdownFade(opacity: timer.readoutOpacity(at: now)))
        }
    }
}

struct CountdownFade: ViewModifier {
    let opacity: Double

    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(0.85), radius: 11, x: 0, y: 3)
            .compositingGroup()
            .opacity(opacity)
            .accessibilityHidden(opacity == 0)
    }
}

/// Reserve only the visible fraction of each glyph's width so the remaining digits
/// move smoothly toward center while the prefix fades, without clipping the glyph.
private struct FadingPrefixGlyph: Layout {
    let presence: Double
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let natural = text.sizeThatFits(.unspecified)
        return CGSize(width: natural.width * presence, height: natural.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
    }
}

private struct DatePart: View {
    var value: Int
    var label: String
    var body: some View {
        VStack(spacing: 4) {
            // Reserve two localized digits so the row stays still at 10 → 9.
            // A longer day count can still expand its own column.
            ZStack {
                Text(88.formatted()).hidden().accessibilityHidden(true)
                Text(value.formatted())
            }
            .font(.system(size: 146, weight: .black, design: .rounded))
            .monospacedDigit()
            .tracking(3)
            .fixedSize()
            .frame(height: 172)
            Text(label).fixedSize().font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
        }
        .accessibilityElement(children: .combine)
    }
}
