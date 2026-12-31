import SwiftUI

extension Theme {
    var colors: (Color, Color) {
        switch self {
        case .lantern: (.init(red: 0.065, green: 0.23, blue: 0.19), .init(red: 1, green: 0.85, blue: 0.54))
        case .goodnight, .dusk: (.init(red: 0.10, green: 0.11, blue: 0.34), .init(red: 0.66, green: 0.79, blue: 1))
        case .beams: (.init(red: 0.21, green: 0.06, blue: 0.36), .init(red: 0.94, green: 0.63, blue: 1))
        case .coaster: (.init(red: 0.18, green: 0.15, blue: 0.38), .init(red: 1, green: 0.76, blue: 0.39))
        case .blocks: (.init(red: 0.08, green: 0.27, blue: 0.27), .init(red: 0.49, green: 0.98, blue: 0.72))
        case .candyCane, .snow: (.init(red: 0.04, green: 0.24, blue: 0.42), .init(red: 0.64, green: 0.93, blue: 1))
        case .pumpkin: (.init(red: 0.34, green: 0.13, blue: 0.15), .init(red: 1, green: 0.68, blue: 0.37))
        case .confetti: (.init(red: 0.31, green: 0.11, blue: 0.40), .init(red: 1, green: 0.73, blue: 0.88))
        case .ocean: (.init(red: 0.04, green: 0.23, blue: 0.35), .init(red: 0.36, green: 0.94, blue: 0.86))
        case .launch: (.init(red: 0.12, green: 0.16, blue: 0.43), .init(red: 0.88, green: 0.77, blue: 1))
        case .clockValley, .clockBalloonValley, .clockWindmillHills, .clockBeaconBay, .clockPaperFleet: (.init(red: 0.23, green: 0.17, blue: 0.08), .init(red: 1, green: 0.86, blue: 0.51))
        case .clockAtolls: (.init(red: 0.04, green: 0.23, blue: 0.25), .init(red: 0.56, green: 1, blue: 0.86))
        case .clockGlacier: (.init(red: 0.09, green: 0.15, blue: 0.3), .init(red: 0.72, green: 0.92, blue: 1))
        case .clockRedwoods, .clockFireflyMeadow, .clockLotusPond: (.init(red: 0.12, green: 0.20, blue: 0.14), .init(red: 0.83, green: 0.97, blue: 0.71))
        case .clockNebula, .clockMoonCastle, .clockStarObservatory, .clockMidnightExpress, .clockSkyLanterns: (.init(red: 0.12, green: 0.08, blue: 0.28), .init(red: 0.85, green: 0.82, blue: 1))
        case .clockSolstice: (.init(red: 0.11, green: 0.16, blue: 0.33), .init(red: 1, green: 0.82, blue: 0.67))
        case .clockTide, .clockCoralGarden, .clockJellyfishDrift: (.init(red: 0.08, green: 0.22, blue: 0.29), .init(red: 0.69, green: 0.96, blue: 1))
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
            case .goodnight, .dusk, .ocean: waves(ctx, size, t, tint, ocean: theme == .ocean)
            case .beams: beams(ctx, size, t, tint)
            case .coaster: coaster(ctx, size, t, tint)
            case .blocks: blocks(ctx, size, t, tint)
            case .clockRedwoods, .clockNebula, .clockTide, .clockSolstice, .clockValley, .clockAtolls, .clockGlacier,
             .clockBalloonValley, .clockWindmillHills, .clockFireflyMeadow,
             .clockMoonCastle, .clockBeaconBay, .clockPaperFleet,
             .clockLotusPond, .clockCoralGarden, .clockJellyfishDrift,
             .clockStarObservatory, .clockMidnightExpress, .clockSkyLanterns: break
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

/// Date scenes have no progress coordinate. Motion depends only on ambient time.
struct CalendarScene: View {
    let style: FuseStyle
    let animate: Bool
    var thumbnail = false
    var finishAge: Double? = nil
    @State private var epoch = Date.now
    @State private var visitorSeed = Int.random(in: 0...65535)

    private var winter: Bool {
        [.christmasTree, .santaSleigh, .snowHouse, .gingerbread, .candy].contains(style)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let h = size.height
            let centeredTree = style == .christmasTree && !thumbnail
            let center = CGPoint(x: size.width / 2, y: h * (centeredTree ? 0.5 : thumbnail ? 0.51 : 0.333))
            let pose = FuseFinishPose.sample(style: style, age: finishAge ?? -1, calm: !animate)
            let drop = h * 1.6 * SceneryFall.fraction(age: finishAge, item: 3)
            let artworkCenter = CGPoint(x: center.x + CGFloat(pose.offset.x) * h * 0.26,
                                        y: center.y + drop - CGFloat(pose.offset.y) * h * 0.26)
            let artworkSize = CGSize(width: size.width * 0.64, height: h * (centeredTree ? 0.78 : thumbnail ? 0.76 : 0.42))
            ZStack {
                RadialGradient(colors: [winter ? Color(red: 0.07, green: 0.32, blue: 0.43) : style.colors.0,
                                        Color(red: 0.028, green: 0.045, blue: 0.13)],
                               center: UnitPoint(x: 0.5, y: 0.29), startRadius: 0, endRadius: h * 0.84)
                if winter {
                    Canvas { context, size in forest(&context, size) }
                }
                TimelineView(.animation(minimumInterval: 1 / 24, paused: !animate)) { tick in
                    let time = animate ? tick.date.timeIntervalSince(epoch) : 0
                    Canvas { context, size in
                        if style == .christmasTree {
                            var visitor = context
                            visitor.translateBy(x:0,y:h * SceneryFall.fraction(age:finishAge,item:12))
                            ChristmasVisitor.draw(&visitor, size: size, seconds: time,
                                                  seed: thumbnail ? 0 : visitorSeed, still: !animate)
                        }
                        particles(&context, size, time)
                        if winter { garland(&context, size, time) }
                    }
                }
                if style == .disco {
                    Canvas { context, _ in
                        // The top of the hanging ring is 6% down the square artwork.
                        // Follow the same scale and rotation as the ball during its swing.
                        let side = min(artworkSize.width, artworkSize.height) * CGFloat(pose.scale)
                        let radius = side * 0.43
                        let angle = CGFloat(pose.angle)
                        let ring = CGPoint(x: artworkCenter.x - radius * sin(angle),
                                           y: artworkCenter.y - radius * cos(angle))
                        var cord = Path()
                        cord.move(to: CGPoint(x: center.x, y: drop))
                        cord.addLine(to: ring)
                        let width = max(1.5, side * 0.009)
                        context.stroke(cord, with: .color(.black.opacity(0.65)), lineWidth: width * 1.5)
                        context.stroke(cord, with: .color(.white.opacity(0.78)), lineWidth: width)
                    }
                }
                Image(style.artworkName)
                    .resizable().scaledToFit()
                    .frame(width: artworkSize.width, height: artworkSize.height)
                    .shadow(color: .black.opacity(0.38), radius: h * 0.018, y: h * 0.009)
                    .scaleEffect(CGFloat(pose.scale))
                    .rotationEffect(.radians(-Double(pose.angle)))
                    .position(artworkCenter)
            }
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .accessibilityIdentifier("calendar-scene")
    }

    private func noise(_ i: Int) -> Double { Double(WorldScene.noise(i)) }

    private func forest(_ c: inout GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        for layer in 0...2 {
            let y = h * (0.885 + Double(layer) * 0.056)
            var trees = Path()
            for i in 0...62 {
                let x = (Double(i) + noise(i + layer)) / 62 * w
                let edge = pow(abs(x / w - 0.5) * 2, 3)
                let fall = h * SceneryFall.fraction(age:finishAge,item:layer*63+i)
                let height = h * (0.035 + noise(i * 7 + layer) * 0.12 + edge * 0.28)
                for branch in 0..<4 {
                    let span = height * (0.095 + Double(branch) * 0.035)
                    let tip = y + fall - height * (1 - Double(branch) * 0.19)
                    let base = tip + 0.44 * height
                    trees.move(to: CGPoint(x: x, y: tip))
                    trees.addLine(to: CGPoint(x: x + span, y: base))
                    trees.addQuadCurve(to: CGPoint(x: x - span, y: base), control: CGPoint(x: x, y: base - span * 0.6))
                    trees.closeSubpath()
                }
            }
            trees.addRect(CGRect(x: 0, y: y, width: w, height: h-y))
            let shade = 1 - Double(layer) * 0.36
            c.fill(trees, with: .color(Color(red: 0.045 * shade, green: 0.16 * shade, blue: 0.26 * shade)))
        }
    }

    private func garland(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let h = size.height, w = size.width
        let bulbs: [Color] = [.red, .orange, .mint, .yellow, .cyan, .pink]
        var wire = Path()
        for i in 0...144 {
            let f = Double(i) / 144
            let point = CGPoint(x: f * w, y: h * (0.022 + 0.055 * abs(sin(f * .pi * 4))))
            if i == 0 { wire.move(to: point) } else { wire.addLine(to: point) }
        }
        var cable = c
        cable.translateBy(x:0,y:h*1.3*SceneryFall.fraction(age:finishAge,item:7))
        cable.stroke(wire, with: .color(.black.opacity(0.72)), lineWidth: h * 0.003)
        for i in 0..<36 {
            let f = (Double(i) + 0.5) / 36
            let x = f * w, y = h * (0.022 + 0.055 * abs(sin(f * .pi * 4)))
            let original = c
            defer { c = original }
            c.translateBy(x:0,y:h*1.3*SceneryFall.fraction(age:finishAge,item:i+8))
            let color = bulbs[i % bulbs.count]
            let brightness = 0.7 + 0.29 * sin(t * (1.1 + noise(i)) + 15 * noise(i+101))
            let bulb = CGPoint(x: x, y: y + h * 0.018)
            let glow = h * 0.043
            c.fill(Path(ellipseIn: CGRect(x: x-glow, y: bulb.y-glow, width: glow*2, height: glow*2)),
                   with: .radialGradient(Gradient(colors: [color.opacity(brightness * 0.69), .clear]),
                                         center: bulb, startRadius: 0, endRadius: glow))
            c.fill(Path(CGRect(x: x-h*0.004, y: y, width: h*0.008, height: h*0.012)), with: .color(.black.opacity(0.75)))
            c.fill(Path(ellipseIn: CGRect(x: x-h*0.007, y: y+h*0.01, width: h*0.014, height: h*0.02)),
                   with: .color(color.opacity(brightness)))
            c.fill(Path(ellipseIn: CGRect(x: x-h*0.003, y: y+h*0.013, width: h*0.006, height: h*0.01)),
                   with: .color(.white.opacity(brightness * 0.86)))
        }
    }

    private func particles(_ c: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let h = size.height, w = size.width
        let party = style == .disco || style == .pinata || style == .carnival
        let colors: [Color] = [.mint, .yellow, .pink, .cyan, .orange]
        for i in 0..<(winter ? 180 : 68) {
            let depth = noise(i * 7 + 1)
            let phase = 6.28 * noise(i * 7 + 2)
            let speed = (winter || party ? 0.023 : -0.014) * (0.5 + depth)
            let y = noise(i * 7 + 3) + t * speed
            let v = y - floor(y)
            let u = noise(i * 7 + 4) + 0.014 * sin(phase + t * 0.72)
            let r = h * (0.001 + 0.003 * depth)
            var speck = c
            speck.translateBy(x: w * u, y: h * (v + 1.2 * SceneryFall.fraction(age:finishAge,item:i+45)))
            let quiet = !thumbnail && abs(v - 0.67) < 0.14 && abs(u - 0.5) < 0.38
            speck.opacity = (quiet ? 0.14 : 0.74) * (0.71 + 0.28 * sin(t + phase)) * min(1, v*20, (1-v)*20)
            if party {
                speck.rotate(by: .radians(t * 0.85 + phase))
                speck.fill(Path(roundedRect: CGRect(x: -r, y: -2*r, width: 2*r, height: 4*r), cornerRadius: r*0.5),
                           with: .color(colors[i % colors.count]))
            } else if style == .fireflyHeart || style == .springEggs {
                let symbol = style == .fireflyHeart ? "heart.fill" : "camera.macro"
                speck.draw(Image(systemName: symbol), in: CGRect(x: -3*r, y: -3*r, width: 6*r, height: 6*r))
            } else {
                speck.fill(Path(ellipseIn: CGRect(x: -r, y: -r, width: 2*r, height: 2*r)),
                           with: .color(winter ? .white : style.colors.1))
            }
        }
    }
}

// Each outing begins and ends behind the drift below the tree. Destinations,
// pace and gestures vary by outing, independently of the countdown deadline.
struct GingerbreadWalk {
    let x, feet, height, stride, walking, facing, wave, watch, flake: Double

    static func sample(seconds: Double, seed: Int) -> Self {
        let elapsed = max(0, seconds) + 5
        let visit = Int(elapsed / 28)
        let t = elapsed - 28 * Double(visit)
        func draw(_ i: Int) -> Double { Double(WorldScene.noise(seed &+ (visit &* 17) &+ i)) }
        let left = (visit + (seed & 1)).isMultiple(of: 2)
        let far = 0.095 + draw(0)*0.053
        let middle = 0.205 + draw(1)*0.038
        let near = 0.295 + draw(2)*0.026
        let first = 6.3 + draw(3)
        let second = 13.4 + draw(4)
        let third = 20.2 + draw(5)
        let stops = [0.50, far, near, middle-0.055*draw(6), 0.50]
        let starts = [0.0, first+3.5, second+3.6, third+2.5]
        let ends = [first,second,third,28.0]
        let i = t < starts[1] ? 0 : t < starts[2] ? 1 : t < starts[3] ? 2 : 3
        func smooth(_ u: Double) -> Double {
            let v = max(0,min(1,u))
            return v*v*(3-2*v)
        }
        let span = ends[i]-starts[i]
        let u = min(1,(t-starts[i])/span)
        // Cruise through most of the leg, easing into each planted stop.
        let ramp = 0.12
        let d = min(u,1-u)
        let progress = (d < ramp ? d*d/(2*ramp) : d-ramp/2)/(1-ramp)
        let p = u < 0.5 ? progress : 1-progress
        let offset = stops[i+1]-stops[i]
        let local = stops[i]+offset*p
        let rest = t-ends[i]
        let moving = smooth(d/ramp)
        let steps = (abs(offset)/0.032).rounded()
        let sign = (left ? 1.0 : -1.0) * (offset > 0 ? 1.0 : -1.0)
        let turn = i == 3 ? 0 : smooth((rest-1.9)/0.56)
        let gesture = smooth(rest/0.42)*(1-smooth((rest-2.45)/0.65))
        let flake = i == 0 || (i == 1 && draw(7) > 0.55)
        let depth = smooth((local-0.14)/0.30)
        return Self(x: left ? local : 1-local, feet: 0.946+0.045*depth,
                    height: 0.138-0.051*depth, stride: p*steps*Double.pi, walking: moving,
                    facing: sign*(1-2*turn), wave: flake ? 0 : gesture,
                    watch: flake ? gesture : 0, flake: max(0,rest)/3)
    }
}

private enum ChristmasVisitor {
    static func draw(_ context: inout GraphicsContext, size: CGSize, seconds: Double, seed: Int, still: Bool) {
        let w = size.width, h = size.height
        let seconds = max(0, seconds)
        let pose = GingerbreadWalk.sample(seconds: still ? 2.65 : seconds, seed: seed)
        func drift(_ front: Bool) {
            var path = Path()
            path.move(to: CGPoint(x: 0,y: h))
            for i in 0...100 {
                let x = Double(i)/100
                let rise = exp(-pow((x-0.50)/0.16, 4))
                let y = (front ? 0.987 : 0.904) - (front ? 0.139 : 0.064)*rise
                    + 0.009*sin(15*x+(front ? 0 : 1))
                path.addLine(to: CGPoint(x: w*x,y: h*y))
            }
            path.addLine(to: CGPoint(x: w,y: h))
            path.closeSubpath()
            let top = Color(red: 0.52,green: 0.76,blue: 0.95)
            let deep = Color(red: 0.065,green: 0.18,blue: 0.36)
            context.fill(path,with: .linearGradient(Gradient(colors: [top,deep]),startPoint: CGPoint(x:0,y:h*0.86),endPoint: CGPoint(x:0,y:h)))
            context.stroke(path,with: .color(.white.opacity(0.37)),lineWidth: h*0.0018)
        }
        drift(false)
        if !still {
            // Sample past footfalls from the same motion, never a growing history.
            let beat = Int(seconds/0.35)
            for i in max(0,beat-9)...beat {
                let t = Double(i)*0.35
                guard seconds-t > 0.12 else { continue }
                let past = GingerbreadWalk.sample(seconds: t, seed: seed)
                guard past.walking > 0.6 else { continue }
                let foot = CGPoint(x: past.x*w,y: past.feet*h+(i.isMultiple(of: 2) ? 1 : -1)*h*0.003)
                let r = h*past.height*0.064
                let mark = CGRect(x:foot.x-r,y:foot.y-r*0.32,width:r*2,height:r*0.64)
                context.fill(Path(ellipseIn:mark),with:.color(.indigo.opacity(max(0,0.35-(seconds-t)*0.11))))
            }
        }
        var c = context
        c.translateBy(x: pose.x*w,y:pose.feet*h)
        let scale = h*pose.height/100
        c.scaleBy(x:scale,y:scale)
        let gait = sin(pose.stride)*pose.walking
        let bounce = abs(gait)*3.6
        let sway = still ? 0 : sin(seconds*2.7)
        let icing = Color(red:1,green:0.975,blue:0.84)
        let edge = Color(red:0.36,green:0.123,blue:0.035)
        let sugar = Color(red:1,green:0.73,blue:0.32)
        let dough = Color(red:0.81,green:0.37,blue:0.093)
        let red = Color(red:0.91,green:0.055,blue:0.12)
        let ink = Color(red:0.155,green:0.052,blue:0.035)
        func dot(_ g: inout GraphicsContext,_ x: Double,_ y: Double,_ rx: Double,_ ry: Double,_ color: Color) {
            g.fill(Path(ellipseIn:CGRect(x:x-rx,y:y-ry,width:2*rx,height:2*ry)),with:.color(color))
        }
        func line(_ g: inout GraphicsContext, _ p: Path, _ width: Double, _ color: Color) {
            g.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
        }
        func bake(_ g: inout GraphicsContext,_ path: Path) {
            let b = path.boundingRect
            line(&g,path,4.8,edge)
            g.fill(path,with:.radialGradient(Gradient(colors:[sugar,dough,edge]),
                      center:CGPoint(x:b.midX-3,y:b.midY-6),startRadius:0,endRadius:max(b.width,b.height)*0.78))
            line(&g,path,1.35,sugar)
        }
        dot(&c,0,0,32,4.7,.black.opacity(0.22))
        dot(&c,0,0,20,2.5,.indigo.opacity(0.45))
        for sign: Double in [-1,1] {
            var leg = c
            leg.translateBy(x:sign*9,y:-25-bounce)
            leg.rotate(by:.radians(-sign*0.29-gait*0.40))
            let lift = max(0,sign*gait)*5
            let end = 26+bounce-lift
            bake(&leg,Path(roundedRect:CGRect(x:-8,y:-5,width:16,height:end+5),cornerRadius:8))
            var cuff = Path()
            cuff.move(to:CGPoint(x:-7,y:end-10))
            cuff.addCurve(to:CGPoint(x:7,y:end-10),control1:CGPoint(x:-2,y:end-17),control2:CGPoint(x:2,y:end-3))
            line(&leg,cuff,3.6,icing)
        }
        c.translateBy(x:0,y:-26-bounce)
        c.rotate(by:.radians(0.07*gait+0.027*sway))
        for sign: Double in [-1,1] {
            var arm = c
            arm.translateBy(x:sign*13,y:-24)
            arm.scaleBy(x:sign,y:1)
            let wave = sign > 0 ? pose.wave*(1.16+0.32*sin(seconds*9)) : 0
            arm.rotate(by:.radians(0.36-sign*gait*0.49-wave-0.38*pose.watch))
            bake(&arm,Path(roundedRect:CGRect(x:-6,y:-7.6,width:32,height:15.2),cornerRadius:7.6))
            var piping=Path()
            piping.move(to:CGPoint(x:14,y:-7))
            piping.addCurve(to:CGPoint(x:14,y:7),control1:CGPoint(x:7,y:-2),control2:CGPoint(x:21,y:2))
            line(&arm,piping,3.6,icing)
        }
        bake(&c,Path(roundedRect:CGRect(x:-16,y:-34,width:32,height:40),cornerRadius:13))
        for i in 0..<32 {
            let x = Double(WorldScene.noise(i+53))*26-13
            let y = Double(WorldScene.noise(i+101))*26-23
            dot(&c,x,y,0.85,0.76,i.isMultiple(of: 2) ? edge.opacity(0.5) : sugar)
        }
        for i in 0...1 {
            let y = -14.0+11*Double(i)
            dot(&c,0,y+1,4.5,4.5,edge)
            dot(&c,0,y,4,4,i == 0 ? .mint : red)
            dot(&c,-1.3,y-1.2,1.4,1.4,.white)
        }
        var head = c
        head.translateBy(x:pose.facing*1.6,y:-51+sway*0.65)
        head.rotate(by:.radians(-0.21*pose.facing*pose.watch+0.09*sway))
        bake(&head,Path(ellipseIn:CGRect(x:-24,y:-23,width:48,height:46)))
        line(&head,Path(ellipseIn:CGRect(x:-21,y:-20,width:42,height:40)),2.65,icing)
        var curl = Path()
        curl.move(to:CGPoint(x:-11,y:-16))
        curl.addCurve(to:CGPoint(x:7,y:-17),control1:CGPoint(x:-5,y:-5),control2:CGPoint(x:1,y:-19))
        line(&head,curl,3,icing)
        head.translateBy(x:pose.facing*3.1,y:-pose.watch*3)
        let blink = !still && seconds.truncatingRemainder(dividingBy:4.63) > 4.48
        for sign: Double in [-1,1] {
            dot(&head,sign*12,5,4.2,2.9,red.opacity(0.63))
            dot(&head,sign*8,-2,3.2,blink ? 0.75 : 4.1,ink)
            if !blink { dot(&head,sign*8-0.9,-3.4,1.12,1.12,.white) }
        }
        var smile=Path()
        smile.move(to:CGPoint(x:-8,y:6))
        smile.addQuadCurve(to:CGPoint(x:8,y:6),control:CGPoint(x:0,y:16))
        line(&head,smile,4.2,edge)
        line(&head,smile,2.75,icing)
        // Piped red bow at the collar.
        for sign: Double in [-1,1] {
            dot(&c,sign*7,-26,6.6,5.8,red)
            dot(&c,sign*8,-28,2.7,1.2,.pink)
        }
        dot(&c,0,-26,4.1,4.1,.yellow)
        if pose.watch > 0 {
            var snow = c
            snow.opacity = pose.watch
            snow.translateBy(x:pose.facing*(23+6*sin(pose.flake*6)),y:-89+37*pose.flake)
            snow.rotate(by:.radians(pose.flake*2))
            for _ in 0..<6 {
                var ray=Path()
                ray.move(to:.zero); ray.addLine(to:CGPoint(x:0,y:-7))
                ray.move(to:CGPoint(x:-2.5,y:-6)); ray.addLine(to:CGPoint(x:0,y:-3))
                ray.addLine(to:CGPoint(x:2.5,y:-6))
                line(&snow,ray,1.5,.white)
                snow.rotate(by:.degrees(60))
            }
        }
        drift(true)
    }
}

/// A hand-authored, dimensionally shaded city celebration, native Canvas artwork.
/// The same scene backs the starter tile, player and desktop/phone external displays.
/// Its only changing input is the deadline-relative clock; no accumulating particles
/// or timers, so suspension, edits and dropped rendering frames cannot alter the drop.
struct NewYearWorld: View {
    let state: NewYearState
    let motion: Bool
    var showGreeting = true
    private let gold = Color(red: 1, green: 0.73, blue: 0.33)
    private let ivory = Color(red: 1, green: 0.93, blue: 0.73)
    private let teal = Color(red: 0.30, green: 0.83, blue: 0.87)
    private let rose = Color(red: 0.99, green: 0.46, blue: 0.62)
    private let navy = Color(red: 0.025, green: 0.045, blue: 0.14)

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                paint(context, size: size)
            }
            .accessibilityHidden(true)
            if showGreeting, state.remaining <= 0 {
                VStack(spacing: 2) {
                    Text(verbatim: Local.digits(state.year, 4))
                        .font(.system(size: min(proxy.size.width * 0.115, proxy.size.height * 0.19), weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [ivory, gold], startPoint: .top, endPoint: .bottom))
                    Text(tr("Happy New Year!"))
                        .font(.system(size: min(proxy.size.width * 0.064, proxy.size.height * 0.105), weight: .heavy, design: .rounded))
                        .foregroundStyle(ivory).minimumScaleFactor(0.35).lineLimit(1)
                }
                .shadow(color: navy, radius: 10, y: 4)
                .frame(width: proxy.size.width * 0.89)
                .position(x: proxy.size.width * 0.5, y: proxy.size.height * 0.72)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("new-year-greeting")
            }
        }
        .allowsHitTesting(false)
        .clipped()
    }

    private func noise(_ n: Int) -> Double {
        let x = sin(Double(n) * 17.413 + 2.91) * 43758.5453
        return x - floor(x)
    }

    private func paint(_ original: GraphicsContext, size: CGSize) {
        // Fit independently in every aspect ratio. Main tower is central, the
        // ornament remains circular, and the bottom quarter is kept for readout.
        let unit = min(size.width / 1200, size.height / 675)
        let W = size.width / unit, H = size.height / unit
        let center = W * 0.5
        var g = original; g.scaleBy(x: unit, y: unit)
        let horizon = H * 0.64
        let day = state.dayProgress
        let lit = state.finalDay ? day : 0.15
        let evening = min(1, max(0, (lit - 0.45) * 2.0))
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Path {
            Path(CGRect(x: x,y: y,width: w,height: h))
        }
        func ellipse(_ x: Double,_ y: Double,_ w: Double,_ h: Double) -> Path {
            Path(ellipseIn: CGRect(x: x,y: y,width: w,height: h))
        }
        func polygon(_ points: [CGPoint]) -> Path {
            Path { p in if let first=points.first { p.move(to:first); for v in points.dropFirst() { p.addLine(to:v) }; p.closeSubpath() } }
        }
        let skyTop = Color(red: 0.045 + 0.05 * (1-evening), green: 0.075 + 0.04 * (1-evening), blue: 0.20 + 0.12 * (1-evening))
        let horizonColor = Color(red: 0.27 - 0.13*evening, green: 0.12 - 0.06*evening, blue: 0.29)
        g.fill(rect(0,0,W,H), with: .linearGradient(.init(colors:[skyTop, horizonColor, navy]), startPoint:.zero,endPoint:.init(x:0,y:H)))
        let glow = ellipse(center-W*0.35,horizon-H*0.55,W*0.7,H*0.90)
        g.fill(glow, with: .radialGradient(.init(colors:[gold.opacity(0.14+0.11*lit),.clear]), center:.init(x:center,y:horizon*0.7),startRadius:0,endRadius:W*0.35))
        // Stars and warm glints emerge progressively throughout December 31.
        for i in 0..<120 {
            let x = noise(i*5+1)*W, y = noise(i*5+2)*horizon*0.91
            let visibility = 0.12+0.60*max(0,lit-noise(i*5+3)*0.65)
            let twinkle = motion ? 0.82+0.18*sin(state.remaining*0.25+Double(i)) : 0.86
            let r = 0.8+noise(i*5+4)*1.8
            g.fill(ellipse(x-r,y-r,2*r,2*r),with:.color(ivory.opacity(visibility*twinkle)))
        }
        // Three parallax-like architectural planes, lit window facets and roof caps.
        for layer in 0..<3 {
            let base = horizon+Double(layer)*H*0.045
            let spacing = 44.0+Double(layer)*25
            let count = Int(W/spacing)+3
            for i in 0..<count {
                let n = i+layer*91, x = Double(i-1)*spacing
                let w=spacing*(0.69+0.24*noise(n*7+1)), h=H*(0.10+noise(n*7+2)*0.19+Double(layer)*0.027)
                let y=base-h
                let front=Color(red:0.09+Double(layer)*0.028,green:0.10+Double(layer)*0.03,blue:0.23+Double(layer)*0.027)
                let side=Color(red:0.047,green:0.064,blue:0.13)
                g.fill(rect(x,y,w,h),with:.linearGradient(.init(colors:[front,navy]),startPoint:.init(x:x,y:y),endPoint:.init(x:x+w,y:base)))
                g.fill(polygon([.init(x:x+w,y:y),.init(x:x+w+9,y:y+7),.init(x:x+w+9,y:base),.init(x:x+w,y:base)]),with:.color(side))
                g.fill(polygon([.init(x:x,y:y),.init(x:x+8,y:y-7),.init(x:x+w+9,y:y-7),.init(x:x+w,y:y)]),with:.color(front.opacity(0.9)))
                let rows = Int(h/15), cols = max(1,Int(w/12))
                for row in 1..<max(2,rows) {
                    for col in 0..<cols {
                        let q = n*127+row*17+col
                        let visible = noise(q) < 0.20+0.70*lit
                        if visible {
                            g.fill(rect(x+5+Double(col)*11,y+Double(row)*14,3.5,6.5),with:.color((noise(q+91)>0.25 ? gold:teal).opacity(0.25+Double(layer)*0.16)))
                        }
                    }
                }
            }
        }
        // Foreground plaza, golden rail and side lanterns; no invented photographic assets.
        g.fill(rect(0,H*0.70,W,H*0.30),with:.linearGradient(.init(colors:[Color(red:0.09,green:0.12,blue:0.23),navy]),startPoint:.init(x:0,y:H*0.70),endPoint:.init(x:0,y:H)))
        for i in -9...9 {
            let x=center+Double(i)*W*0.09
            g.fill(polygon([.init(x:center+Double(i)*5,y:H*0.7),.init(x:x,y:H),.init(x:x+W*0.035,y:H)]),with:.color(teal.opacity(0.035)))
        }
        // The physical drop tower: box-bevel silhouette, translucent shaft, ranked
        // lanterns and lit ring at the base. It occupies upper half, never clock space.
        let top=H*0.11, bottom=H*0.60, shaftWidth=min(W*0.13,112.0), left=center-shaftWidth/2
        g.fill(ellipse(center-108,bottom-9,216,31),with:.radialGradient(.init(colors:[gold.opacity(0.46),.clear]),center:.init(x:center,y:bottom),startRadius:8,endRadius:108))
        g.fill(rect(left,top,shaftWidth,bottom-top),with:.linearGradient(.init(colors:[navy,Color(red:0.22,green:0.29,blue:0.41),navy]),startPoint:.init(x:left,y:top),endPoint:.init(x:left+shaftWidth,y:top)))
        g.fill(rect(left-4,top-2,8,bottom-top+4),with:.linearGradient(.init(colors:[ivory,gold.opacity(0.38),navy]),startPoint:.init(x:left,y:top),endPoint:.init(x:left,y:bottom)))
        g.fill(rect(left+shaftWidth-4,top-2,8,bottom-top+4),with:.linearGradient(.init(colors:[ivory,gold.opacity(0.36),navy]),startPoint:.init(x:left+shaftWidth,y:top),endPoint:.init(x:left+shaftWidth,y:bottom)))
        for i in 0..<11 {
            let y=top+Double(i)*(bottom-top)/10
            let bright = state.ballProgress >= Double(i)/10 && state.remaining <= 60
            g.fill(rect(left+6,y,shaftWidth-12,2.4),with:.color((bright ? gold:teal).opacity(bright ? 0.82:0.16)))
        }
        let ballR=min(55.0,H*0.073,W*0.08)
        let ballY=top+ballR+(bottom-top-2*ballR)*state.ballProgress
        // Jewel ornament: illuminated sphere with depth, facets and specular highlight.
        g.fill(ellipse(center-ballR*1.8,ballY-ballR*1.8,ballR*3.6,ballR*3.6),with:.radialGradient(.init(colors:[gold.opacity(0.24),.clear]),center:.init(x:center,y:ballY),startRadius:ballR*0.5,endRadius:ballR*1.8))
        g.fill(ellipse(center-ballR,ballY-ballR,ballR*2,ballR*2),with:.radialGradient(.init(colors:[ivory,gold,Color(red:0.52,green:0.25,blue:0.15),navy]),center:.init(x:center-ballR*0.36,y:ballY-ballR*0.48),startRadius:0,endRadius:ballR*1.75))
        var facet=g; facet.clip(to:ellipse(center-ballR,ballY-ballR,ballR*2,ballR*2))
        for row in -3...3 { for col in -4...4 {
            let y=ballY+Double(row)*ballR*0.31, x=center+(Double(col)+Double(row%2)*0.5)*ballR*0.30
            let q=(row+4)*11+col+5, r=ballR*0.19
            facet.fill(polygon([.init(x:x-r,y:y),.init(x:x,y:y-r),.init(x:x+r,y:y),.init(x:x,y:y+r)]),with:.color((noise(q)>0.5 ? ivory:teal).opacity(0.12+0.33*noise(q+35))))
        } }
        g.fill(ellipse(center-ballR*0.55,ballY-ballR*0.66,ballR*0.35,ballR*0.17),with:.color(.white.opacity(0.66)))
        // Event cues: lanterns light by hour, tiny pinwheels after dusk. Never strobe.
        for i in 0..<10 {
            let x=center+(i<5 ? -1.0:1.0)*(shaftWidth*0.85+Double(i%5)*W*0.064)
            let y=H*0.66+Double(i%2)*10
            let on=lit>Double(i)*0.085
            g.fill(rect(x-3,y-48,6,48),with:.color(navy))
            g.fill(ellipse(x-12,y-58,24,17),with:.radialGradient(.init(colors:[on ? ivory:teal.opacity(0.3),on ? gold:navy]),center:.init(x:x-3,y:y-53),startRadius:1,endRadius:15))
        }
        // Rounded party-pop tubes flank the stage, their open rims oriented inward.
        for side in [-1.0, 1.0] {
            let x = center + side * W * 0.39, y = H * 0.71
            var tube = g
            tube.translateBy(x:x,y:y)
            tube.rotate(by:.degrees(-side*24))
            tube.fill(ellipse(-25,10,50,17),with:.color(.black.opacity(0.5)))
            tube.fill(ellipse(-15,-5,30,29),with:.color(navy))
            tube.fill(rect(-14,-40,28,53),with:.linearGradient(.init(colors:[navy,teal,gold,navy]),startPoint:.init(x:-14,y:0),endPoint:.init(x:14,y:0)))
            tube.fill(ellipse(-17,-48,34,16),with:.color(gold))
            tube.fill(ellipse(-12,-44,24,8),with:.color(navy))
            tube.fill(rect(-14,-13,28,5),with:.color(ivory.opacity(0.66)))
        }
        // Midnight: functional cannons launch deterministic confetti with gravity;
        // fireworks are sparse, soft fades, no full-screen flashes. Reduced Motion
        // retains a static illuminated finale, without travel or particle flight.
        if let age=state.celebrationAge {
            if motion {
                for burst in 0..<4 {
                    let t=age-Double(burst)*0.85
                    if t>0 && t<4.7 {
                        let x=W*(burst%2==0 ? 0.19:0.81), y=H*(0.12+Double(burst/2)*0.13)
                        for i in 0..<44 {
                            let a=Double(i)/44*2*Double.pi, speed=24+noise(i+burst*101)*40
                            let radius=speed*t, dx=cos(a)*radius,dy=sin(a)*radius+t*t*6
                            let alpha=max(0,1-t/4.7)
                            g.fill(ellipse(x+dx-2,y+dy-2,4,4),with:.color([gold,ivory,teal,rose][burst].opacity(alpha*0.85)))
                        }
                    }
                }
                for i in 0..<140 {
                    let t=age-noise(i+191)*2.0
                    if t>0 && t<7.2 {
                        let side=i%2==0 ? -1.0:1.0
                        let x=center+side*W*0.39-side*(40+noise(i+1)*80)*t
                        let y=H*0.66-(96+noise(i+4)*145)*t+28*t*t
                        let w=4+noise(i+6)*6, h=3+noise(i+5)*7
                        var piece=g;piece.translateBy(x:x,y:y);piece.rotate(by:.radians(Double(i)+t*2.4))
                        piece.fill(rect(-w/2,-h/2,w,h),with:.color([gold,ivory,teal,rose][i%4].opacity(max(0,1-t/7.2))))
                    }
                }
            } else {
                for i in 0..<60 {
                    let x=noise(i*3)*W, y=noise(i*3+1)*H*0.55
                    g.fill(ellipse(x,y,3.2,3.2),with:.color([gold,teal,rose][i%3].opacity(0.55)))
                }
            }
        }
    }
}

/// Reserved bottom third, independent from decorative animation. Time and
/// greeting are exposed to VoiceOver, and digits remain steady in Reduce Motion.
struct NewYearReadout: View {
    let timer: Countdown
    let now: Date
    let identifier: String
    var body: some View {
        let state = NewYearState(timer: timer, now: now)
        return GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            VStack(spacing: max(2, height * 0.008)) {
                if state.remaining <= 0 {
                    Text(verbatim: Local.digits(state.year, 4))
                        .font(.system(size: min(width * 0.115, height * 0.145), weight: .black, design: .rounded))
                    Text(tr("Happy New Year!"))
                        .font(.system(size: min(width * 0.064, height * 0.085), weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.30).lineLimit(1)
                } else {
                    Text(verbatim: timer.playbackEventName ?? tr("New Year’s Eve"))
                        .font(.system(size: min(width * 0.036, height * 0.045), weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.45)
                    if state.finalDay {
                        Text(verbatim: state.clock)
                            .font(.system(size: min(width * 0.112, height * 0.135) * min(timer.textSize.scale, 1.3), weight: .black, design: .rounded).monospacedDigit())
                            .environment(\.layoutDirection, .leftToRight).minimumScaleFactor(0.35).lineLimit(1)
                    } else {
                        HStack(spacing: width * 0.027) {
                            let sample = timer.sample(at: now)
                            ForEach(["DAYS","HOURS","MINUTES","SECONDS"],id: \.self) { label in
                                let value = label == "DAYS" ? sample.day : label == "HOURS" ? sample.hour : label == "MINUTES" ? sample.minute : sample.second
                                VStack(spacing: 2) {
                                    Text(verbatim: Local.digits(value,2))
                                        .font(.system(size:min(width*0.08,height*0.105),weight:.black,design:.rounded).monospacedDigit())
                                    Text(tr(label)).font(.system(size:min(width*0.019,height*0.027),weight:.bold,design:.rounded))
                                }
                            }
                        }
                    }
                }
            }
            .foregroundStyle(Color(red:1,green:0.94,blue:0.77))
            .shadow(color:.black.opacity(0.9),radius:6,y:3)
            .frame(width:width*0.91,height:height*0.28)
            .position(x:width/2,y:height*0.835)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel(Text(verbatim: state.remaining > 0 ? timer.sample(at:now).spokenRemaining : tr("Happy New Year!") + " " + Local.digits(state.year,4)))
            .accessibilityIdentifier(identifier)
        }
        .allowsHitTesting(false)
    }
}
