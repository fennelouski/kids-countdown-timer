import SwiftUI

extension Theme {
    var colors: (Color, Color) {
        switch self {
        case .lantern: (.init(red: 0.065, green: 0.23, blue: 0.19), .init(red: 1, green: 0.85, blue: 0.54))
        case .dusk: (.init(red: 0.10, green: 0.11, blue: 0.34), .init(red: 0.66, green: 0.79, blue: 1))
        case .beams: (.init(red: 0.21, green: 0.06, blue: 0.36), .init(red: 0.94, green: 0.63, blue: 1))
        case .coaster: (.init(red: 0.18, green: 0.15, blue: 0.38), .init(red: 1, green: 0.76, blue: 0.39))
        case .blocks: (.init(red: 0.08, green: 0.27, blue: 0.27), .init(red: 0.49, green: 0.98, blue: 0.72))
        case .candyCane, .snow: (.init(red: 0.04, green: 0.24, blue: 0.42), .init(red: 0.64, green: 0.93, blue: 1))
        case .pumpkin: (.init(red: 0.34, green: 0.13, blue: 0.15), .init(red: 1, green: 0.68, blue: 0.37))
        case .confetti: (.init(red: 0.31, green: 0.11, blue: 0.40), .init(red: 1, green: 0.73, blue: 0.88))
        case .ocean: (.init(red: 0.04, green: 0.23, blue: 0.35), .init(red: 0.36, green: 0.94, blue: 0.86))
        case .launch: (.init(red: 0.12, green: 0.16, blue: 0.43), .init(red: 0.88, green: 0.77, blue: 1))
        case .clockRedwoods: (.init(red: 0.12, green: 0.20, blue: 0.14), .init(red: 0.83, green: 0.97, blue: 0.71))
        case .clockNebula: (.init(red: 0.12, green: 0.08, blue: 0.28), .init(red: 0.85, green: 0.82, blue: 1))
        case .clockTide: (.init(red: 0.08, green: 0.22, blue: 0.29), .init(red: 0.69, green: 0.96, blue: 1))
        default: FuseStyle(theme: self)?.colors ?? (.black, .mint)
        }
    }
}

struct Atmosphere: View {
    var theme: Theme
    var ambient: Bool
    var elapsed: Double
    var complete: Bool
    var fullBleed = true
    var celebrationAge: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var epoch = Date.now

    var body: some View {
        let wins = celebrationAge.map { $0 >= 0 && $0 < 3.5 } ?? false
        ZStack {
            LinearGradient(colors: [theme.colors.0, Color(red: 0.025, green: 0.036, blue: 0.11)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if ambient && !reduced && (!complete || wins) {
                TimelineView(.animation(minimumInterval: 1 / 25)) { clock in
                    art(time: clock.date.timeIntervalSince(epoch), age: celebrationAge)
                }
            } else {
                art(time: 0, age: nil)
            }
        }.modifier(Bleed(enabled: fullBleed))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private func art(time: Double, age: Double?) -> some View {
        Canvas(opaque: false, rendersAsynchronously: true) { ctx, size in
            let w = size.width, h = size.height
            let tint = theme.colors.1
            let t = CGFloat(time)
            let center = CGPoint(x: w * 0.52 + sin(t * 0.15) * w * 0.11,
                                 y: h * 0.42 + cos(t * 0.12) * h * 0.09)
            let field = Path(CGRect(origin: .zero, size: size))
            ctx.fill(field, with: .radialGradient(.init(colors: [tint.opacity(0.24), .clear]),
                                                  center: center, startRadius: 0, endRadius: max(w, h) * 0.57))
            speckles(ctx, size, t, tint)
            switch theme {
            case .dusk, .ocean: waves(ctx, size, t, tint, ocean: theme == .ocean)
            case .beams: beams(ctx, size, t, tint)
            case .coaster: coaster(ctx, size, t, tint)
            case .blocks: blocks(ctx, size, t, tint)
            case .clockRedwoods, .clockNebula, .clockTide: break
            default:
                trail(ctx, size, t, tint)
                emblem(ctx, size, t, tint)
            }
            if let age, age >= 0 && age < 3.5 { celebration(ctx, size, age, tint) }
        }
    }

    private func speckles(_ ctx: GraphicsContext, _ size: CGSize, _ t: CGFloat, _ tint: Color) {
        for i in 0..<255 {
            let x = random(i * 5) * size.width
            let speed = theme == .snow || theme == .ocean ? 7 + 12 * random(i * 7 + 31) : 0
            let base = random(i * 7 + 17) * size.height
            let y = (base + t * speed).truncatingRemainder(dividingBy: max(1, size.height))
            let r = 0.6 + random(i + 29) * (theme == .snow ? 2.1 : 1.4)
            let rect = CGRect(x: x, y: y, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(tint.opacity(0.09 + Double(random(i + 37)) * 0.37)))
        }
    }

    private func waves(_ ctx: GraphicsContext, _ s: CGSize, _ t: CGFloat, _ tint: Color, ocean: Bool) {
        for band in 0..<4 {
            let crest = s.height * (0.63 + CGFloat(band) * 0.09)
            var curve = Path()
            curve.move(to: CGPoint(x: 0, y: s.height))
            for k in 0...38 {
                let x = CGFloat(k) / 38 * s.width
                let y = crest + sin(x / max(s.width, 1) * 6 + t * 0.34 + CGFloat(band)) * s.height * (ocean ? 0.042 : 0.025)
                curve.addLine(to: CGPoint(x: x, y: y))
            }
            curve.addLine(to: CGPoint(x: s.width, y: s.height))
            curve.closeSubpath()
            ctx.fill(curve, with: .color(tint.opacity(0.028 + Double(band) * 0.028)))
        }
    }

    private func beams(_ ctx: GraphicsContext, _ s: CGSize, _ t: CGFloat, _ tint: Color) {
        let origin = CGPoint(x: s.width * 0.5, y: s.height * 0.83)
        for n in 0..<9 {
            let phase = CGFloat(n - 4) * 0.21 + sin(t * 0.34 + CGFloat(n) * 0.27) * 0.18
            let endpoint = CGPoint(x: s.width * (0.5 + phase), y: -s.height * 0.14)
            var line = Path()
            line.move(to: origin)
            line.addLine(to: endpoint)
            let color = n % 3 == 0 ? Color.cyan : tint
            ctx.stroke(line, with: .color(color.opacity(0.07)), style: .init(lineWidth: 22, lineCap: .round))
            ctx.stroke(line, with: .color(color.opacity(0.29)), style: .init(lineWidth: 2.2, lineCap: .round))
        }
    }

    private func coaster(_ ctx: GraphicsContext, _ s: CGSize, _ t: CGFloat, _ tint: Color) {
        let horizon = s.height * 0.39
        func anchor(_ depth: CGFloat) -> CGPoint {
            let swell = sin(t * 0.52 + depth * 4.6) * depth * s.width * 0.19
            return CGPoint(x: s.width / 2 + swell, y: horizon + pow(depth, 1.55) * s.height * 0.78)
        }
        for side in [-1.0, 1.0] {
            var rail = Path()
            for n in 0...42 {
                let depth = CGFloat(n) / 42
                let a = anchor(depth)
                let p = CGPoint(x: a.x + side * s.width * (0.011 + 0.29 * depth * depth), y: a.y)
                if n == 0 { rail.move(to: p) } else { rail.addLine(to: p) }
            }
            ctx.stroke(rail, with: .color(tint.opacity(0.47)), style: .init(lineWidth: 5, lineCap: .round))
        }
        let offset = (t * 0.24).truncatingRemainder(dividingBy: 1)
        for n in 0..<16 {
            let depth = (CGFloat(n) / 16 + offset).truncatingRemainder(dividingBy: 1)
            let a = anchor(depth), width = s.width * (0.011 + 0.29 * depth * depth)
            var rung = Path()
            rung.move(to: CGPoint(x: a.x - width, y: a.y))
            rung.addLine(to: CGPoint(x: a.x + width, y: a.y))
            ctx.stroke(rung, with: .color(tint.opacity(Double(depth) * 0.34)), lineWidth: 1 + 6 * depth)
        }
    }

    private func blocks(_ ctx: GraphicsContext, _ s: CGSize, _ t: CGFloat, _ tint: Color) {
        let greens: [Color] = [tint, .cyan, .mint, .yellow]
        for i in 0..<36 {
            let index = CGFloat(i) / 36
            let threshold = (CGFloat(elapsed) - index) * 13
            let opacity = Double(min(1, max(0, threshold)))
            let side = s.height * (0.037 + 0.075 * random(i + 16))
            let sway = sin(t * 0.32 + CGFloat(i)) * s.width * 0.014
            let x = random(i * 3 + 9) * s.width + sway
            let y = s.height * (0.19 + random(i * 9 + 50) * 0.71)
            let block = RoundedRectangle(cornerRadius: side * 0.24).path(in: CGRect(x: x, y: y, width: side, height: side))
            let color = greens[i % greens.count]
            ctx.fill(block, with: .color(color.opacity(0.032 + opacity * 0.20)))
            ctx.stroke(block, with: .color(color.opacity(0.065 + opacity * 0.35)), lineWidth: 2)
        }
    }

    private func trail(_ ctx: GraphicsContext, _ s: CGSize, _ t: CGFloat, _ tint: Color) {
        func point(_ v: CGFloat) -> CGPoint {
            let angle = v * .pi * 4.4 - .pi * 0.36
            let shrink = 1 - v * 0.53
            return CGPoint(x: s.width * (0.5 + cos(angle) * 0.44 * shrink),
                           y: s.height * (0.5 + sin(angle) * 0.41 * shrink))
        }
        let cursor = CGFloat(elapsed)
        var ahead = Path(), behind = Path()
        for n in 0...155 {
            let v = CGFloat(n) / 155
            let p = point(v)
            if n == 0 { behind.move(to: p) }
            if v <= cursor { behind.addLine(to: p) }
            else if ahead.isEmpty { ahead.move(to: p) }
            else { ahead.addLine(to: p) }
        }
        ctx.stroke(ahead, with: .color(tint.opacity(0.27)), style: .init(lineWidth: 3, lineCap: .round, dash: [5, 13]))
        ctx.stroke(behind, with: .color(tint.opacity(0.52)), style: .init(lineWidth: 3, lineCap: .round))
        if !complete {
            let p = point(cursor), pulse = 8 + 3 * sin(t * 2)
            let glint = Path(ellipseIn: CGRect(x: p.x - pulse / 2, y: p.y - pulse / 2, width: pulse, height: pulse))
            ctx.fill(glint, with: .color(.white))
        }
    }

    private func emblem(_ ctx: GraphicsContext, _ s: CGSize, _ t: CGFloat, _ tint: Color) {
        let size = min(s.width, s.height) * 0.121
        let center = CGPoint(x: s.width * 0.15, y: s.height * (0.64 + sin(t * 0.58) * 0.012))
        let icon: String
        switch theme {
        case .snow, .candyCane: icon = "snowflake"
        case .lantern: icon = "lamp.table.fill"
        case .pumpkin: icon = "moon.stars"
        case .confetti: icon = "gift.fill"
        case .launch: icon = "paperplane.fill"
        default: icon = theme.icon
        }
        let halo = Path(ellipseIn: CGRect(x: center.x-size*0.8, y: center.y-size*0.8,
                                          width: size*1.6, height: size*1.6))
        ctx.fill(halo, with: .radialGradient(.init(colors: [tint.opacity(0.29), .clear]),
                                            center: center, startRadius: 0, endRadius: size * 0.8))
        if theme == .pumpkin {
            for i in -1...1 {
                let width = size * 0.42, dx = CGFloat(i) * size * 0.20
                let lobe = Path(ellipseIn: CGRect(x: center.x + dx - width / 2, y: center.y - size * 0.24,
                                                  width: width, height: size * 0.53))
                ctx.fill(lobe, with: .color(tint.opacity(i == 0 ? 0.68 : 0.46)))
                ctx.stroke(lobe, with: .color(.black.opacity(0.19)), lineWidth: size * 0.018)
            }
            let stem = CGRect(x: center.x - size * 0.05, y: center.y - size * 0.34, width: size * 0.10, height: size * 0.14)
            ctx.fill(RoundedRectangle(cornerRadius: size * 0.025).path(in: stem), with: .color(.mint.opacity(0.63)))
        } else {
            let glyph = Text(Image(systemName: icon))
                .font(.system(size: size * 0.62, weight: .medium))
                .foregroundStyle(tint.opacity(0.72))
            ctx.draw(glyph, at: center)
        }
    }

    private func celebration(_ ctx: GraphicsContext, _ s: CGSize, _ age: Double, _ tint: Color) {
        for i in 0..<98 {
            let angle = random(i * 8 + 91) * .pi * 2, reach = 0.36 + random(i * 11 + 2) * 0.57
            let radius = CGFloat(1 - exp(-age * 2.5)) * reach
            let x = s.width * (0.5 + cos(angle) * radius * 0.57)
            let y = s.height * (0.49 + sin(angle) * radius * 0.54 + CGFloat(age * age) * 0.014)
            let side = 3 + random(i * 11 + 77) * 7
            let shape = RoundedRectangle(cornerRadius: theme == .snow ? side / 2 : 2)
                .path(in: CGRect(x: x, y: y, width: side, height: side * 1.1))
            ctx.fill(shape, with: .color((i % 3 == 0 ? Color.white : tint).opacity(max(0, 1 - age / 3.5))))
        }
    }

    private func random(_ i: Int) -> CGFloat {
        var v = UInt64(i) &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        v ^= v >> 21
        v = v &* 2_685_821_657_736_338_717
        return CGFloat((v >> 29) & 65_535) / 65_535
    }
}

private struct Bleed: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.ignoresSafeArea() } else { content }
    }
}
