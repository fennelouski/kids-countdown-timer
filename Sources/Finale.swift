import SwiftUI
import CoreText

/// Draw the glyph by its ink bounds so the narrow 1 and round 0 share a center.
enum FinaleArt {
    private static let glyphs: [CGPath] = {
        #if os(macOS)
        let base = NSFont.systemFont(ofSize: 400, weight: .black)
        let font = (NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 400) ?? base) as CTFont
        #else
        let base = UIFont.systemFont(ofSize: 400, weight: .black)
        let font = UIFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 400) as CTFont
        #endif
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

#if !os(tvOS)
/// Keep each platform's layout and switch to the TV artwork on the exact beat.
struct LiveReadout<Clock: View>: View {
    let timer: Countdown
    let now: Date
    @ViewBuilder let clock: (TimerSample) -> Clock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let remaining = timer.dueAt.timeIntervalSince(timer.pausedAt ?? now)
        if timer.isNewYear {
            NewYearReadout(timer: timer, now: now, identifier: "new-year-readout")
        } else if remaining > Double(FinaleDigit.start + 1) {
            clock(timer.sample(at: now))
        } else if remaining > -1 {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: timer.isPaused)) { tick in
                let left = timer.dueAt.timeIntervalSince(timer.pausedAt ?? tick.date)
                let sample = timer.sample(at: tick.date)
                if let digit = FinaleDigit(remaining: left, reduceMotion: reduceMotion),
                   timer.theme != .goodnight || timer.kind != .duration {
                    Canvas { context, size in
                        context.withCGContext { FinaleArt.draw(digit, in: $0, size: size) }
                    }
                    .opacity(timer.isPaused ? max(0.85, digit.opacity) : digit.opacity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: timer.kind == .date ? sample.spokenRemaining : sample.clock))
                    #if os(macOS)
                    .accessibilityIdentifier("desktop-full-readout")
                    #else
                    .accessibilityIdentifier("mobile-readout")
                    #endif
                } else if left > -1 {
                    Group {
                        if left <= Double(FinaleDigit.start) {
                            Text(Local.digits(sample.seconds))
                                .font(.system(size: 110, weight: .bold, design: .rounded))
                                .foregroundStyle(Color(red: 1, green: 0.89, blue: 0.77))
                                .minimumScaleFactor(0.3).lineLimit(1)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .accessibilityLabel(sample.clock)
                                .opacity(timer.readoutOpacity(at: tick.date))
                                #if os(iOS)
                                .accessibilityIdentifier("mobile-readout")
                                #endif
                        } else {
                            clock(sample)
                        }
                    }
                }
            }
        } else {
            Color.clear
        }
    }
}
#endif
