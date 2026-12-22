import SwiftUI
import CoreText

// Shared by the tvOS player and the noninteractive iOS display.
struct TVCountdownFace: View {
    let timer: Countdown
    let now: Date
    let reduceMotion: Bool
    let deadline: String
    let eventName: String?

    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.11), location: 0.29),
                .init(color: .black.opacity(0.32), location: 0.67),
                .init(color: .black.opacity(0.17), location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
            if timer.readoutOpacity(at: now) > 0 {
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
                            .accessibilityIdentifier("timer-event-name")
                    }
                    .modifier(CastleReadoutFrame(isCastle: timer.theme.isCastle))
                    .ignoresSafeArea()
                }
                CountdownReadout(timer: timer, reduceMotion: reduceMotion, deadline: deadline)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .modifier(CastleReadoutFrame(isCastle: timer.theme.isCastle))
                    .ignoresSafeArea()
            }
        }
    }
}

/// Draw the glyph by its ink bounds so the narrow 1 and round 0 share a center.
private enum FinaleArt {
    private static let glyphs: [CGPath] = {
        let base = UIFont.systemFont(ofSize: 400, weight: .black)
        let font = UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 400) as CTFont
        let digits: [CGPath] = (0...9).map { index in
            let value = Local.digits(index)
            let face = CTFontCreateForString(font, value as CFString, CFRange(location: 0, length: value.utf16.count))
            if value.utf16.count == 1, var character = value.utf16.first {
                var glyph = CGGlyph()
                if CTFontGetGlyphsForCharacters(face, &character, &glyph, 1),
                   let path = CTFontCreatePathForGlyph(face, glyph, nil) { return path }
            }
            // Keep the countdown visible if a custom numbering system lacks outlines.
            var fallback = UniChar(48 + index)
            var glyph = CGGlyph()
            CTFontGetGlyphsForCharacters(font, &fallback, &glyph, 1)
            return CTFontCreatePathForGlyph(font, glyph, nil)!
        }
        // Keep the localized glyphs on one baseline and center the whole number by ink bounds.
        return (0...FinaleDigit.start).map { number in
            if number < 10 { return digits[number] }
            let path = CGMutablePath()
            let gap = digits[0].boundingBoxOfPath.height * 0.13
            var x: CGFloat = 0
            for character in String(number) {
                let digit = digits[character.wholeNumberValue!]
                let bounds = digit.boundingBoxOfPath
                path.addPath(digit, transform: CGAffineTransform(translationX: x - bounds.minX, y: 0))
                x += bounds.width + gap
            }
            return path
        }
    }()

    static func draw(_ beat: FinaleDigit, in c: CGContext, size: CGSize) {
        let unit = min(size.width, size.height)
        let power = beat.intensity
        let t = beat.phase
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(colorSpace: space, components: [r, g, b, alpha])!
        }
        // Cool turquoise turns to sunset gold, ending on a champagne zero.
        let warm = min(1, power * 1.65)
        let accent = color(0.18 + 0.82 * warm, 0.94 - 0.46 * power, 1 - 0.9 * warm)
        let light = color(0.58 + 0.42 * warm, 1 - 0.14 * power, 1 - 0.64 * warm)
        let white = color(1, 1, 1)
        let ink = color(0.055, 0.045, 0.14)
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: size.width / 2, y: size.height / 2)
        c.scaleBy(x: unit, y: unit)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        let glow = CGGradient(colorsSpace: space, colors: [
            ink.copy(alpha: 0.79)!, ink.copy(alpha: 0.57)!, ink.copy(alpha: 0)!
        ] as CFArray, locations: [0, 0.52, 1])!
        c.drawRadialGradient(glow, startCenter: .zero, startRadius: 0, endCenter: .zero,
                             endRadius: beat.height * 0.64 + 0.16, options: [])

        if beat.burst > 0 {
            let travel = 1 - pow(1 - t, 3)
            let radius = (0.18 + 0.15 * power) * (0.67 + 0.5 * travel)
            c.saveGState()
            c.setAlpha(beat.burst)
            c.setStrokeColor(accent.copy(alpha: 0.65)!)
            c.setLineWidth(0.002 + 0.004 * (1 - travel))
            c.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: 2 * radius, height: 2 * radius))
            // Staggered shooting stars, alternating with short fine rays.
            let count = 16 + 2 * (FinaleDigit.start - beat.number)
            c.rotate(by: power * 2.4 + t * 0.16)
            for i in 0..<count {
                c.rotate(by: .pi * 2 / CGFloat(count))
                let variation = CGFloat((i * 13 + beat.number * 7) % 23) / 23
                let head = radius + (0.025 + variation * 0.14) * travel
                let length = (0.03 + 0.08 * power) * (0.35 + variation) * (1 - t)
                c.setLineWidth(i.isMultiple(of: 3) ? 0.005 : 0.002)
                c.setStrokeColor(i.isMultiple(of: 2) ? light : accent)
                c.move(to: CGPoint(x: head - length, y: 0))
                c.addLine(to: CGPoint(x: head, y: 0))
                c.strokePath()
                if i.isMultiple(of: 4) {
                    let r = (0.008 + 0.014 * power) * (0.65 + variation)
                    c.setFillColor(white)
                    for j in 0..<8 {
                        let angle = CGFloat(j) * .pi / 4
                        let d = j.isMultiple(of: 2) ? r : r * 0.28
                        let point = CGPoint(x: head + d * cos(angle), y: d * sin(angle))
                        if j == 0 { c.move(to: point) } else { c.addLine(to: point) }
                    }
                    c.fillPath()
                }
            }
            c.restoreGState()
        }

        let path = glyphs[beat.number]
        let bounds = path.boundingBoxOfPath
        let scale = beat.height / bounds.height
        c.scaleBy(x: scale, y: -scale)
        c.translateBy(x: -bounds.midX, y: -bounds.midY)
        func outline(_ width: CGFloat, _ paint: CGColor) {
            c.addPath(path)
            c.setStrokeColor(paint)
            c.setLineWidth(width * bounds.height)
            c.strokePath()
        }
        c.saveGState()
        c.translateBy(x: 0, y: -0.036 * bounds.height)
        outline(0.105, ink)
        c.restoreGState()
        outline(0.095, ink)
        outline(0.058, accent)
        outline(0.021, white)
        c.addPath(path)
        c.clip()
        let face = CGGradient(colorsSpace: space, colors: [white, white, light, accent] as CFArray,
                              locations: [0, 0.4, 0.84, 1])!
        c.drawLinearGradient(face, start: CGPoint(x: bounds.midX, y: bounds.maxY),
                             end: CGPoint(x: bounds.midX, y: bounds.minY), options: [])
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

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: timer.isPaused)) { timeline in
            let sample = timer.sample(at: timeline.date)
            let beat = timer.finalBeat(at: timeline.date)
            let growth = reduceMotion ? 0 : beat.intensity * (0.23 + 0.15 * beat.pulse)
            let remaining = timer.dueAt.timeIntervalSince(timer.pausedAt ?? timeline.date)
            if timer.theme == .goodnight && remaining <= Double(FinaleDigit.start) && timer.kind == .duration {
                // Keep the same quiet clock color through zero, without the starburst.
                FittedReadout(requested: timer.textSize.scale) {
                    Text(Local.digits(sample.seconds))
                        .font(.system(size: 162, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color(red: 1, green: 0.89, blue: 0.77))
                }
                    .accessibilityLabel(sample.clock)
                    .accessibilityIdentifier("timer-countdown-value")
                    .modifier(CountdownFade(opacity: timer.readoutOpacity(at: timeline.date)))
            } else if let digit = FinaleDigit(remaining: remaining, reduceMotion: reduceMotion) {
                Canvas { context, size in
                    context.withCGContext { FinaleArt.draw(digit, in: $0, size: size) }
                }
                .opacity(timer.isPaused ? max(0.85, digit.opacity) : digit.opacity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: timer.kind == .date ? deadline : sample.clock))
                .accessibilityValue(Text(verbatim: timer.kind == .date ? sample.spokenRemaining : ""))
                .accessibilityAddTraits(.isStaticText)
                .accessibilityIdentifier(timer.kind == .date ? "timer-countdown-date" : "timer-countdown-value")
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
                .accessibilityIdentifier("timer-countdown-date")
                .modifier(CountdownFade(opacity: timer.readoutOpacity(at: timeline.date)))
            } else {
                let prefix = timer.durationPrefix(at: timeline.date, reduceMotion: reduceMotion)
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
                .frame(maxHeight: timer.theme == .webSling ? 300 : .infinity)
                .frame(maxHeight: .infinity, alignment: timer.theme == .webSling ? .top : .center)
                .shadow(color: .black.opacity(timer.theme == .webSling ? 0.74 : 0), radius: 10, y: 4)
                .shadow(color: .yellow.opacity(beat.intensity), radius: 22 * beat.intensity)
                .shadow(color: .orange.opacity(beat.intensity * 0.9), radius: 43 * beat.intensity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(sample.clock)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityIdentifier("timer-countdown-value")
                .modifier(CountdownFade(opacity: timer.readoutOpacity(at: timeline.date)))
            }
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
