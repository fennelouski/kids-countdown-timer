import SwiftUI
import UIKit

let ink = Color(red: 0.075, green: 0.057, blue: 0.18)
let honey = Color(red: 1, green: 0.77, blue: 0.49)

func polygon(_ points: [(Double, Double)]) -> Path {
    var p = Path()
    for (i, a) in points.enumerated() {
        let v = CGPoint(x: a.0, y: a.1)
        if i == 0 { p.move(to: v) } else { p.addLine(to: v) }
    }
    p.closeSubpath()
    return p
}

extension GraphicsContext {
    mutating func dot(_ x: Double, _ y: Double, _ r: Double, _ color: Color = ink) {
        fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)), with: .color(color))
    }

    mutating func bar(_ x: Double, _ y: Double, _ u: Double, _ v: Double, _ width: Double, _ color: Color = ink) {
        var p = Path()
        p.move(to: CGPoint(x: x, y: y))
        p.addLine(to: CGPoint(x: u, y: v))
        stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    mutating func stage(_ size: CGSize, focusX: CGFloat = 600) {
        let s = max(size.width / 1200, size.height / 675)
        // Keep the subject inside narrow phone crops without exposing the canvas edges.
        let offset = min(0, max(size.width - 1200*s, size.width/2 - focusX*s))
        translateBy(x: size.width < size.height ? offset : (size.width - 1200*s)/2,
                    y: (size.height - 675*s)/2)
        scaleBy(x: s, y: s)
    }

    mutating func fall(_ age: Double?, _ item: Int) {
        guard let age, age > SceneryFall.start else { return }
        translateBy(x: 0, y: 1200 * SceneryFall.fraction(age: age, item: item))
    }

    mutating func birds(_ seconds: Double, period: Double, height: Double, coastal: Bool = false, fallAge: Double? = nil) {
        for (index, bird) in BirdFlight.flock(seconds, period: period, height: height).enumerated() {
            var c = self
            c.fall(fallAge, index+73)
            c.translateBy(x: bird.x, y: bird.y)
            c.scaleBy(x: bird.direction*bird.size, y: bird.size)
            c.rotate(by: .radians(bird.pitch))
            let body = coastal ? Color.white.opacity(0.94) : ink.opacity(0.88)
            let shade = coastal ? Color(red:0.26,green:0.36,blue:0.48) : ink
            let along = cos(bird.turn), depth = sin(bird.turn)
            // Project the banked wings through a shallow three-quarter view.
            // Draw the far wing behind the body and the near wing over it.
            func wing(_ side: Double, _ color: Color) {
                let arm = bird.arm + bird.bank*side, tip = bird.tip + bird.bank*side
                let edge = BirdFlight.wing.map { row -> (Double,Double,Double) in
                    let span = Double(row.span)
                    let inner = min(span,0.92), outer = max(0,span-0.92)
                    let h = inner*sin(arm)+outer*sin(tip)
                    let z = side*(inner*cos(arm)+outer*cos(tip))
                    let u = z*depth
                    return (Double(row.front)*along-u, Double(row.back)*along-u, -h+0.17*z)
                }
                let outline = edge.map { ($0.0,$0.2) } + edge.reversed().map { ($0.1,$0.2) }
                c.fill(polygon(outline),with:.color(color))
                if coastal {
                    let a = edge[4], b = edge[5]
                    c.fill(polygon([(a.0,a.2),(b.0,b.2),(b.1,b.2),(a.1,a.2)]),with:.color(shade))
                }
            }
            wing(-1, coastal ? Color(red:0.77,green:0.85,blue:0.92) : ink.opacity(0.68))
            let end = -1.18*along
            c.fill(polygon([(-0.29,-0.11),(end-0.15,-0.24),(end+0.09,0),(end,0.22),(-0.28,0.12)]),
                   with:.color(shade.opacity(0.92)))
            c.fill(Path(ellipseIn:CGRect(x:-0.74*along,y:-0.2,width:1.52*along,height:0.43)),with:.color(body))
            let head = 0.68*along
            c.dot(head,-0.11,0.215,body)
            c.fill(polygon([(head+0.12,-0.16),(head+0.52,-0.04),(head+0.12,0.005)]),
                   with:.color(coastal ? honey : ink))
            wing(1,body)
        }
    }
}

func glow(_ c: inout GraphicsContext, at p: CGPoint, radius: CGFloat, color: Color) {
    let bounds = CGRect(x: p.x-radius, y: p.y-radius, width: 2*radius, height: 2*radius)
    c.fill(Path(ellipseIn: bounds), with: .radialGradient(Gradient(colors: [color, .clear]),
                                                          center: p, startRadius: 0, endRadius: radius))
}

// The sole is a rigid capsule. Rotate both ends around the same pivot,
// keeping the lowest point at the height supplied by the walk.
struct CastleShoe {
    static let radius = 0.925
    let heel: CGPoint
    let toe: CGPoint
    let ankle: CGPoint

    init(sole: CGPoint, pitch: Double) {
        let dx = 1.08*cos(pitch), dy = 1.08*sin(pitch)
        let y = sole.y - Self.radius - abs(dy)
        heel = CGPoint(x:sole.x-dx,y:y-dy)
        toe = CGPoint(x:sole.x+dx,y:y+dy)
        ankle = CGPoint(x:sole.x-0.52*dx,y:y-0.52*dy)
    }
}

// Footprints are fixed in room coordinates. Each transfer keeps one shoe
// planted while the other clears it, with both down at either end.
struct CastleWalk {
    enum Resident: CaseIterable {
        case scout, apprentice, keeper, maker, fiddler

        // Fractions of one step. Keep the same signature across rooms,
        // independent of chapter duration and the small per-step variations.
        var timing: (release: Double, landing: Double, pass: Double, settle: Double, armLag: Double) {
            switch self {
            case .scout:      return (0.024, 0.910, 0.408, 0.610, 0.06)
            case .apprentice: return (0.035, 0.927, 0.440, 0.640, 0.09)
            case .keeper:     return (0.067, 0.900, 0.467, 0.604, 0.14)
            case .maker:      return (0.054, 0.944, 0.453, 0.628, 0.11)
            case .fiddler:    return (0.042, 0.953, 0.425, 0.671, 0.04)
            }
        }
    }

    let planted: CGPoint
    let moving: CGPoint
    let hip: CGPoint
    let swing: Double
    let kneeLift: Double
    let toePitch: Double
    private let onStairs: Bool
    private let swingPhase: Double
    private let landingX: Double

    struct Legs {
        static let length = 5.55
        let pelvis: Double
        let support: CastleShoe
        let swing: CastleShoe
        let supportKnee: CGPoint
        let swingKnee: CGPoint

        // Solve the two equal links at contact, keeping the shoe planted.
        static func knee(_ ankle: CGPoint, pelvis: Double) -> CGPoint {
            let x = ankle.x, y = ankle.y-pelvis
            let distance = hypot(x,y)
            let bend = sqrt(max(0,length*length-distance*distance/4))/max(0.001,distance)
            return CGPoint(x:x/2+y*bend,y:pelvis+y/2-x*bend)
        }
    }

    func legs(scale: Double, facing: Double) -> Legs {
        func local(_ sole: CGPoint) -> CGPoint {
            CGPoint(x:(sole.x-hip.x)*facing/scale,y:(sole.y-hip.y)/scale)
        }
        let support = CastleShoe(sole:local(planted),pitch:0)
        let transfer = CastleShoe(sole:local(moving),pitch:toePitch)
        let length = Legs.length
        func reach(_ ankle: CGPoint) -> Double {
            ankle.y - sqrt(max(0,4*length*length-ankle.x*ankle.x))
        }
        // The longer reach sets the hip height. Ease the handoff when both
        // feet bear weight so the torso doesn't snap between supports.
        let a = reach(support.ankle), b = reach(transfer.ankle)
        let limit = (a+b+hypot(a-b,0.12))/2
        let strideHeight = onStairs ? -10.55 - 1.2*kneeLift : -11.75
        let pelvis = (limit+strideHeight+hypot(limit-strideHeight,0.26))/2
        let u = swingPhase
        // Use a smaller hip arc on short steps to keep the hanging foot
        // behind its landing point as the body catches up.
        let target = (landingX-hip.x)*facing/scale
        let fullArc = (onStairs ? 1.255 : 0.96) - 0.8*pow(u-0.52,2)
        let angle = min(fullArc,asin(min(1,max(0,(target+0.18)/length))))
        let knee = CGPoint(x:length*sin(angle),y:pelvis+length*cos(angle))
        let lag = 0.12*(1-u)
        let hanging = CGPoint(x:knee.x-length*sin(lag),y:knee.y+length*cos(lag))
        // Through mid-swing the foot hangs from the knee. Blend only
        // during release and landing, solving the same rigid links throughout.
        let delta = CGPoint(x:hanging.x-transfer.ankle.x,y:hanging.y-transfer.ankle.y)
        let origin = local(moving)
        // After the pass, let the hip travel over the shoe as it settles.
        let settle = min(1,(1-u)/0.19)
        let carry = u > 0.6 ? settle*settle*(3-2*settle) : kneeLift
        let desired = origin.x + delta.x*carry
        let limitX = (desired+target-hypot(desired-target,0.24*kneeLift))/2
        let sole = CGPoint(x:target >= origin.x ? limitX : desired,y:origin.y+delta.y*kneeLift)
        let boot = CastleShoe(sole:sole,pitch:toePitch)
        return Legs(pelvis:pelvis,support:support,swing:boot,
                    supportKnee:Legs.knee(support.ankle,pelvis:pelvis),
                    swingKnee:Legs.knee(boot.ankle,pelvis:pelvis))
    }

    // Each walk has repeatable, uneven footfalls. The landing between
    // flights is always a double-support pose, even after a pause or seek.
    static func contactTime(_ i: Int, count: Int, stairs: Bool, rhythm: Double) -> Double {
        let t = Double(i)
        guard i > 0, i < count, !(stairs && i == count/2) else { return t }
        return t + 0.067*sin(2.27*t+rhythm) + 0.037*sin(1.19*t-rhythm)
    }

    static func stairHeight(_ x: Double) -> Double {
        min(6,max(0,3+(x/7).rounded())) * 2.1
    }

    init(_ start: Double, _ end: Double, _ progress: Double, stairs: Bool = false, rhythm: Double = 0,
         resident: Resident = .apprentice) {
        let direction = end >= start ? 1.0 : -1.0
        let distance = abs(end-start)
        let count = max(2, Int((distance / (stairs ? 7 : 5.5)).rounded()))
        let stance = stairs ? 7.0 : 4.0
        func contact(_ i: Int) -> CGPoint {
            let along: Double
            if i == 0 { along = -stance/2 }
            else if i == count+1 { along = distance+stance/2 }
            else { along = stance/2 + (distance-stance)*Double(i-1)/Double(count-1) }
            let x = start + direction*along
            return CGPoint(x:x,y:stairs ? -Self.stairHeight(x) : 0)
        }
        func time(_ i: Int) -> Double {
            Self.contactTime(i,count:count,stairs:stairs,rhythm:rhythm)
        }
        let clock = min(1,max(0,progress))*Double(count)
        var index = min(count-1,Int(clock))
        if clock < time(index) { index -= 1 }
        else if index < count-1 && clock >= time(index+1) { index += 1 }
        let period = time(index+1)-time(index)
        let phase = (clock-time(index))/period
        let from = contact(index), anchor = contact(index+1), to = contact(index+2)
        planted = anchor

        // Leave a short interval of double support at each contact.
        let accent = sin(Double(index)*2.61+rhythm)
        let timing = resident.timing
        let release = timing.release + 0.015*accent
        let landing = timing.landing + 0.017*cos(rhythm+Double(index))
        let u = min(1,max(0,(phase-release)/(landing-release)))
        func ease(_ t: Double) -> Double {
            let v = min(1,max(0,t))
            return v*v*(3-2*v)
        }
        func peak(_ t: Double, at crest: Double) -> Double {
            t < crest ? ease(t/crest) : ease((1-t)/(1-crest))
        }
        landingX = to.x
        onStairs = stairs
        swingPhase = u
        // Lift the heel before accelerating the trailing foot. Starting
        // the swing with zero acceleration keeps the rear foot from snapping forward.
        let pickup = max(0,min(1,(u-0.065)/(timing.pass-0.065)))
        let lift = pickup*pickup*pickup*(10+pickup*(-15+6*pickup))
        kneeLift = lift*ease((1-u)/(1-timing.settle))
        // Contact targets for toe-off and landing. The supporting foot
        // remains fixed in room space through the entire transfer.
        let glide = u - u*pow(1-u,4)
        let trailing = ease(glide/(0.99+0.007*accent))
        let clearance = stairs
            ? 1.85*ease(u/0.22)*ease((1-u)/0.4)
            : 0.9*peak(u,at:0.50+0.025*accent)
        moving = CGPoint(x:from.x+(to.x-from.x)*trailing,
                         y:from.y+(to.y-from.y)*ease(u/0.54)-clearance)
        toePitch = 0.21*peak(u/0.64,at:0.4)-0.12*peak((u-0.55)/0.45,at:0.55)

        // Match the velocity on both sides of each change of support.
        // The hips pass over the stance leg without stopping at each shoe.
        func velocity(_ i: Int) -> CGPoint {
            guard i > 0, i < count, !(stairs && i == count/2) else { return .zero }
            let a = contact(i-1), b = contact(i), c = contact(i+1), d = contact(i+2)
            let factor = period / (2*(time(i+1)-time(i-1)))
            return CGPoint(x:((d.x-a.x)+(c.x-b.x))*factor,y:((d.y-a.y)+(c.y-b.y))*factor)
        }
        let v0 = velocity(index), v1 = velocity(index+1)
        let blend = phase*phase*(3-2*phase)
        let lead = phase*(1-phase)*(1-phase), trail = phase*phase*(phase-1)
        let dx = (to.x-from.x)*blend/2 + v0.x*lead + v1.x*trail
        let dy = (to.y-from.y)*blend/2 + v0.y*lead + v1.y*trail
        let bob = 0.26*peak(phase,at:0.53+0.025*accent) - 0.09*peak(phase/0.32,at:0.42)
        hip = CGPoint(x:(from.x+anchor.x)/2+dx,y:(from.y+anchor.y)/2+dy-bob)
        let fade = min(1,clock,Double(count)-clock)
        swing = cos(.pi*(clock-timing.armLag))*ease(fade)
    }
}

struct CastleRoom {
    enum Opening { case arch, lancet, bay, round }
    enum Interior { case library, conservatory, ballroom, observatory, workshop }
    let rect: CGRect
    let opening: Opening
    let interior: Interior

    init(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ opening: Opening, _ interior: Interior) {
        rect = CGRect(x:x-w/2,y:y-h/2,width:w,height:h)
        self.opening = opening
        self.interior = interior
    }

    // West turret, west wing, great keep, east wing and east turret.
    static let layout: [CastleRoom] = [
        .init(783,300,44,62,.lancet,.observatory),
        .init(783,378,52,52,.bay,.library),
        .init(783,452,46,65,.arch,.conservatory),

        .init(857,237,50,50,.round,.observatory),
        .init(857,306,58,56,.arch,.ballroom),
        .init(857,376,48,58,.lancet,.workshop),
        .init(857,452,62,55,.bay,.library),

        .init(957,183,68,68,.round,.observatory),
        .init(928,255,40,50,.lancet,.conservatory),
        .init(986,255,40,50,.lancet,.conservatory),
        .init(957,323,94,56,.arch,.ballroom),
        .init(928,390,42,48,.bay,.workshop),
        .init(986,390,42,48,.bay,.library),

        .init(1057,232,48,62,.lancet,.workshop),
        .init(1057,305,62,50,.bay,.library),
        .init(1057,375,56,56,.round,.observatory),
        .init(1057,452,58,64,.arch,.ballroom),

        .init(1133,289,50,56,.arch,.ballroom),
        .init(1133,365,46,66,.lancet,.conservatory),
        .init(1133,449,52,62,.bay,.workshop)
    ]

    // Cut a level floor across the bottom of a round opening. Fit the
    // stage to that chord so the outside actors can stand on it too.
    var floorDepth: CGFloat { opening == .round ? rect.height * 0.16 : 2 }
    var stageScale: CGFloat {
        let offset = 1 - 2 * floorDepth / rect.height
        let width = opening == .round ? rect.width * sqrt(1 - offset * offset) : rect.width
        return min(width / 46, (rect.height - floorDepth) / 51)
    }

    var outline: Path {
        let r = rect
        switch opening {
        case .round: return Path(ellipseIn:r)
        case .arch, .bay:
            let radius = opening == .bay ? 5.0 : min(r.width/2,r.height*0.55)
            return Path(roundedRect:r,cornerRadii:.init(topLeading:radius,topTrailing:radius))
        case .lancet:
            var p = Path()
            p.move(to:CGPoint(x:r.minX,y:r.maxY))
            p.addLine(to:CGPoint(x:r.minX,y:r.midY))
            p.addQuadCurve(to:CGPoint(x:r.midX,y:r.minY),control:CGPoint(x:r.minX,y:r.minY+12))
            p.addQuadCurve(to:CGPoint(x:r.maxX,y:r.midY),control:CGPoint(x:r.maxX,y:r.minY+12))
            p.addLine(to:CGPoint(x:r.maxX,y:r.maxY))
            p.closeSubpath()
            return p
        }
    }
}

// Sample the same travelling gust at each spire. Each free end trails its
// attachment, hanging under gravity when the wind changes direction.
struct CastleFlag: Equatable {
    enum Banner: Int { case starlight, tangledThread, music, homecoming }
    let banner: Banner
    let raised: Double
    var unfurled: Double { min(1,raised*3) }
    let wind: Double
    let flutter: Double
    let ripple: Double
    let length: Double

    init(tower: Int, x: Double, seconds: Double, progress: Double, still: Bool) {
        let index = Double(tower)
        let t = still ? 0 : seconds
        let local = t - (x-783)/215
        let gust = 0.93*cos(local*0.34) + 0.42*sin(local*0.81+1.2) + 0.26*sin(local*0.127)
        wind = tanh(2.35*gust + 0.33*sin(t*1.73+index*2.4))
        flutter = t*(5.6+0.37*index) + index*2.07 + 0.7*sin(local*1.8)
        ripple = t*(9.1-0.31*index) + index*3.7
        length = tower == 2 ? 46 : 38+2*cos(index*2)

        // Stagger changes around the four acts. Cap the whole ceremony
        // at six seconds even when a bedtime timer runs for hours.
        let span = progress > 0 ? seconds/progress : 0
        let half = span > 0 ? min(0.04,3/span) : 0.04
        let cue = progress - (index-2)*half*0.16
        let act = min(3,max(0,Int(floor(cue*4))))
        banner = Banner(rawValue:act) ?? .starlight
        let boundary = min(3,max(1,(cue*4).rounded()))/4
        let u = min(1,abs(cue-boundary)/half)
        raised = still ? 1 : u*u*(3-2*u)
    }

    func point(_ fraction: Double, edge: Double) -> CGPoint {
        let a = fraction
        let strength = abs(wind)
        let wave = sin(flutter-7*a) + 0.31*sin(ripple-12*a)
        let reach = length*(0.96+0.04*cos(flutter-3*a))
        let slack = 1-strength
        let x = a*(reach*wind + slack*(8+3*wave))
        let y = a*(slack*length*0.55 + strength*(4.6*wave+1.4))
        let halfWidth = 8.5 - (banner == .starlight ? 8 : 2.5)*a
        // Fold the cloth into the roof as the halyard descends.
        return CGPoint(x:unfurled*x,y: -26*raised + unfurled*(y+edge*halfWidth))
    }
}

// The backdrop fills the screen with a center-cropped 1200 × 675 stage.
// Position by physical coordinates so right-to-left locales keep the sky on the left.
struct CastleReadoutFrame: ViewModifier {
    let isCastle: Bool
    static let foundationLeft: CGFloat = 738

    static func skyWidth(in size: CGSize) -> CGFloat {
        let scale = max(size.width / 1200, size.height / 675)
        return min(size.width, size.width / 2 + (foundationLeft - 600) * scale)
    }

    func body(content: Content) -> some View {
        if isCastle {
            GeometryReader { screen in
                let width = Self.skyWidth(in: screen.size)
                content
                    .frame(width: width, height: screen.size.height)
                    .position(x: width / 2, y: screen.size.height / 2)
            }
        } else {
            content
        }
    }
}

struct BedtimeScene: View {
    let progress: Double
    let seconds: Double
    var seed: UInt32 = 0
    var still = false
    var finishAge: Double? = nil

    // Invert the center crop used by GraphicsContext.stage so the star
    // lands on the readout center even if the display isn't exactly 16:9.
    static func finalStar(in size: CGSize, age: Double) -> (center: CGPoint, arrival: Double) {
        let scale = max(size.width/1200,size.height/675)
        let centerX = CastleReadoutFrame.skyWidth(in:size)/2
        let targetX = 600 + (centerX-size.width/2)/scale
        let t = min(1,max(0,(age-0.45)/1.5))
        let u = t*t*(3-2*t)
        let x = 743 + (targetX-743)*u
        let y = 81 + (337.5-81)*u - 65*sin(.pi*u)
        return (CGPoint(x:x,y:y),u)
    }

    private static let stars: [(Double, Double, Double)] = {
        guard let data = NSDataAsset(name: "CastleStars")?.data else { return [] }
        return String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { line in
            guard !line.hasPrefix("#") else { return nil }
            let v = line.split(separator: ",").compactMap { Double($0) }
            return v.count == 3 ? (v[0], v[1], v[2]) : nil
        }
    }()

    private static let mountains: [Path] = (0...4).map { index in
        let level = Double(index)
        var points = [(0.0, 675.0)]
        for step in 0...400 {
            let x = Double(step)*4
            let wave = 46*sin(x/150+level*3) + 27*cos(x/76+3+level)
            let height = 288-level*55+wave+abs(x-800)*0.18 + Double(WorldScene.noise(step))*5
            points.append((x*0.75, 675-height*0.75))
        }
        points.append((1200,675))
        return polygon(points)
    }

    var body: some View {
        Canvas { c, size in
            c.stage(size, focusX: 957)
            let frame = Path(CGRect(x: 0, y: 0, width: 1200, height: 675))
            let colors = [Color(red: 0.11, green: 0.10, blue: 0.26),
                          Color(red: 0.22, green: 0.16, blue: 0.37),
                          Color(red: 0.64, green: 0.36, blue: 0.49)]
            c.fill(frame, with: .linearGradient(Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: 0,y: 575)))
            let sky = c
            for (index, point) in Self.stars.enumerated() {
                let (x,y,m) = point
                c = sky
                c.fall(finishAge, index+31)
                let light = (0.96 - 0.11*m) * (0.91 + 0.08*sin(seconds*0.47 + x))
                if m < 2.6 { glow(&c, at: CGPoint(x:x,y:y), radius: 9, color: .white.opacity(0.28)) }
                c.dot(x,y,1.94 - 0.225*m,.white.opacity(min(light,1)))
            }
            let x = 191 + 549*(still ? 0 : progress)
            let y = 175 - 77*sin(.pi*(still ? 0 : progress))
            c = sky
            c.fall(finishAge, 14)
            c.moonDisc(x,y,82,honey)
            c = sky
            c.birds(seconds, period: 131, height: 139, fallAge:finishAge)
            for (i,path) in Self.mountains.enumerated() {
                c = sky
                c.fall(finishAge, 47+i)
                let f = Double(4-i)
                c.fill(path, with: .color(Color(red: 0.075+f*0.057, green: 0.057+f*0.031, blue: 0.18+f*0.046)))
            }
            c = sky
            c.fill(frame, with: .color(ink.opacity(0.06 + 0.37*progress)))
            c.sleepingVillage(seconds,progress:progress,fallAge:finishAge)
            let story = BedtimeLights(progress:progress,seed:seed)
            c.fall(finishAge, 7)
            castle(&c, story)
            c = sky
            if progress > 0.935 && (!still || (finishAge ?? 0) >= 1) {
                // Keep the original flight from the nineteenth window.
                // As zero fades, continue the same star into the open sky.
                let f = min(1,(progress-0.935)/0.027)
                let u = f*f*(3-2*f)
                let opening = CastleRoom.layout[story.rooms[18]].rect
                let flight = Self.finalStar(in:size,age:still ? 2 : (finishAge ?? 0))
                let arrival = flight.arrival
                let sx = opening.midX+(flight.center.x-opening.midX)*u+34*sin(.pi*u)
                let sy = opening.minY+(flight.center.y-opening.minY)*u-36*sin(.pi*u)
                let radius = 9+2*u+0.6*sin(seconds*2)*(1-arrival)+24*arrival
                c.fall(finishAge, 11)
                glow(&c,at:CGPoint(x:sx,y:sy),radius:48+64*arrival,color:honey.opacity(0.62))
                star(&c,sx,sy,radius,lit:1,spin:u*2*Double.pi)
            }
            c = sky
            fireflies(&c)
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func hillside(_ c: inout GraphicsContext, stone: Color, rim: Color) {
        var hill = Path()
        hill.move(to:CGPoint(x:310,y:690))
        hill.addCurve(to:CGPoint(x:705,y:501),control1:CGPoint(x:520,y:658),control2:CGPoint(x:576,y:501))
        hill.addQuadCurve(to:CGPoint(x:1210,y:517),control:CGPoint(x:1150,y:486))
        hill.addLine(to:CGPoint(x:1210,y:690))
        hill.closeSubpath()
        c.fill(hill,with:.linearGradient(Gradient(colors:[stone,ink]),startPoint:CGPoint(x:900,y:464),endPoint:CGPoint(x:900,y:680)))
        c.stroke(hill,with:.color(rim.opacity(0.4)),lineWidth:2)

        // Narrow at the gate, then broaden with each switchback towards the viewer.
        var road = Path()
        road.move(to:CGPoint(x:941,y:501))
        func bend(_ a: Double,_ b: Double,_ d: Double,_ e: Double,_ x: Double,_ y: Double) {
            road.addCurve(to:CGPoint(x:x,y:y),control1:CGPoint(x:a,y:b),control2:CGPoint(x:d,y:e))
        }
        bend(942,528,711,518,704,552)
        bend(696,594,966,571,963,601)
        bend(958,630,554,596,477,682)
        road.addLine(to:CGPoint(x:636,y:682))
        bend(708,636,1044,656,1040,598)
        bend(1037,547,763,570,765,550)
        bend(768,531,975,539,973,501)
        road.closeSubpath()
        c.fill(road,with:.linearGradient(Gradient(colors:[honey,rim.opacity(0.66),stone.opacity(0.56)]),
                                        startPoint:CGPoint(x:950,y:499),endPoint:CGPoint(x:950,y:675)))
        c.stroke(road,with:.color(honey.opacity(0.35)),lineWidth:2)
        for (i,post) in [(912.0,512.0),(785,521),(707,542),(769,577),(904,585),
                         (982,628),(830,653),(700,668)].enumerated() {
            let (x,y) = post
            let h = 11+(y-502)*0.15
            let lamp = CGPoint(x:x,y:y-h)
            c.bar(x,y,x,y-h,2.5,ink)
            let warmth = 0.9-0.64*progress+0.07*sin(seconds*1.8+Double(i))
            glow(&c,at:lamp,radius:h*1.4,color:honey.opacity(warmth*0.7))
            c.dot(x,y-h,h*0.21,ink)
            c.dot(x,y-h,h*0.15,honey.opacity(warmth))
        }
        var paving = c
        paving.clip(to:road)
        for i in 0..<240 {
            let x = 480+Double(i*149%575), y = 510+Double(i*83%167)
            paving.bar(x,y,x+5+(y-510)*0.09,y,1+(y-510)*0.012,ink.opacity(0.15))
        }
        for (x,y,h) in [(690.0,535.0,38.0),(667,544,55),(644,551,28),(1086,590,57),
                        (1117,603,89),(1153,607,64),(580,625,58),(546,642,89),(502,651,53),
                        (1016,696,42),(1072,694,71),(1137,703,106),(1193,707,86)] {
            for j in 0...2 {
                let tip = y-h+Double(j)*h*0.22, w = h*(0.14+0.046*Double(j))
                let base = tip+h*0.56
                c.fill(polygon([(x,tip),(x-w,base),(x+w,base)]),with:.color(ink))
                c.bar(x,tip,x-w,base,1.6,rim.opacity(0.35))
            }
        }
    }

    private func furnish(_ c: inout GraphicsContext, _ room: CastleRoom) {
        let w = room.rect.width/2, h = room.rect.height
        let shadow = ink.opacity(0.68)
        switch room.interior {
        case .library:
            for side in [-1.0,1.0] {
                let edge = side*w
                for row in 0...2 {
                    let y = -Double(row)*12-3
                    c.bar(edge,y,edge-side*10,y,2,shadow)
                    for i in 0...2 {
                        let x = edge-side*Double(2+3*i)
                        c.bar(x,y-1,x,y-Double(6+(row+i*2)%4),2,shadow)
                    }
                }
            }
        case .ballroom:
            for s in [-1.0,1.0] {
                let x = s*w
                c.fill(polygon([(0,-h),(x,-h),(x,0),(x*0.65,0),(x*0.78,-h*0.45),(x*0.48,-h*0.68)]),
                       with:.color(Color(red:0.55,green:0.13,blue:0.22).opacity(0.82)))
                c.bar(x,-h*0.45,x*0.76,-h*0.42,2,honey)
            }
        case .observatory:
            c.bar(0,-h,0,-h+11,1.6,shadow)
            c.dot(0,-h+12,5,shadow)
            c.bar(-9,-h+10,9,-h+14,1.8,shadow)
        case .conservatory:
            let x = w-7
            c.fill(polygon([(x-4,0),(x-6,-10),(x+6,-10),(x+4,0)]),with:.color(shadow))
            c.bar(x,-9,x,-30,1.5,shadow)
            for i in 0...3 {
                let d = i%2 == 0 ? -5.0 : 5.0, y = -14-Double(i)*4
                c.bar(x,y,x+d,y-5,4,shadow)
            }
        case .workshop:
            c.bar(-w,-12,10-w,-12,3,shadow)
            c.dot(6-w,-18,4.5,shadow)
            c.bar(6-w,-18,6-w,-26,3,shadow)
            c.bar(w,-32,w-9,-32,2,shadow)
            c.dot(w-5,-37,3.5,shadow)
        }
    }

    private func pennant(_ context: GraphicsContext, at x: Double, peak: Double, tower: Int) {
        let flag = CastleFlag(tower:tower,x:x,seconds:seconds,progress:progress,still:still)
        var c = context
        c.translateBy(x:x,y:peak)
        c.clip(to:Path(CGRect(x:-52,y:-46,width:104,height:46)))
        c.bar(0,0,0,-36,2,Color(red:0.76,green:0.78,blue:1))
        c.dot(0,-37,2.8,honey)
        guard flag.raised > 0 else { return }
        let cloth: Color
        switch flag.banner {
        case .starlight: cloth = honey
        case .tangledThread: cloth = Color(red:1,green:0.36,blue:0.45)
        case .music: cloth = Color(red:0.26,green:0.89,blue:0.84)
        case .homecoming: cloth = Color(red:0.69,green:0.56,blue:1)
        }
        // A continuous outline avoids bright seams between folds.
        var path = Path()
        for i in 0...20 {
            let top = flag.point(Double(i)/20,edge:-1)
            if i == 0 { path.move(to:top) } else { path.addLine(to:top) }
        }
        if flag.banner == .tangledThread || flag.banner == .music {
            path.addLine(to:flag.point(0.75,edge:0))
        }
        for i in (0...20).reversed() { path.addLine(to:flag.point(Double(i)/20,edge:1)) }
        path.closeSubpath()
        let folds = (0...12).map { i in
            let a = Double(i)/12
            return cloth.opacity(0.85+0.15*cos(flag.flutter-7*a))
        }
        c.fill(path,with:.linearGradient(Gradient(colors:folds),startPoint:flag.point(0,edge:0),endPoint:flag.point(1,edge:0)))
        c.stroke(path,with:.color(honey.opacity(0.82)),lineWidth:flag.raised)
        c.clip(to:path)
        let badge = flag.point(0.32,edge:0)
        c.translateBy(x:badge.x,y:badge.y)
        let size = flag.unfurled*abs(flag.wind)
        guard size > 0.01 else { return }
        c.scaleBy(x:size,y:size)
        switch flag.banner {
        case .starlight: star(&c,0,0,4.5,lit:0.2)
        case .tangledThread:
            for side in [-1.0,1.0] {
                c.stroke(Path(ellipseIn:CGRect(x:side*2.7-2.7,y:-3,width:5.4,height:6)),with:.color(.white),lineWidth:1.5)
            }
        case .music:
            c.dot(-2,2,2.6,ink)
            c.bar(0,2,0,-5,1.6,ink)
            c.bar(0,-5,4,-3,2,ink)
        case .homecoming: star(&c,0,0,6,lit:1)
        }
    }

    private func castle(_ c: inout GraphicsContext, _ scene: BedtimeLights) {
        let stone = Color(red:0.38,green:0.36,blue:0.62)
        let rim = Color(red:0.76,green:0.78,blue:1)
        hillside(&c,stone:stone,rim:rim)
        let towers = [(783.0,252.0,35.0,78.0),(857,196,40,88),(957,133,60,84),
                      (1057,185,40,84),(1133,244,37,74)]
        for (j,tower) in towers.enumerated() {
            let (x,y,w,h) = tower
            let masonry = Path(CGRect(x:x-w,y:y,width:2*w+1,height:506-y))
            let colors = [ink,stone,Color(red:0.22,green:0.21,blue:0.43),ink]
            c.fill(masonry,with:.linearGradient(Gradient(colors:colors),startPoint:CGPoint(x:x-w-10,y:y),endPoint:CGPoint(x:x+w+12,y:y)))
            c.bar(x-w+2,y+2,x-w+2,501,1.8,rim.opacity(0.45))
            c.bar(x+w-3,y+2,x+w-3,501,1.3,rim.opacity(0.21))
            let eave = w+8
            let roof = polygon([(x-eave,y),(x,y-h),(x+eave,y)])
            c.fill(roof,with:.linearGradient(Gradient(colors:[rim,.indigo,ink]),startPoint:CGPoint(x:x-eave,y:y),endPoint:CGPoint(x:x+eave,y:y)))
            c.fill(polygon([(x-eave,y),(x,y-h),(x-w*0.4,y)]),with:.color(.white.opacity(0.15)))
            for k in 1...3 {
                let t = Double(k)/4
                c.bar(x-eave*t,y-h+h*t,x+eave*t,y-h+h*t,2,ink.opacity(0.38))
            }
            c.bar(x-eave,y,x+eave,y,5)
            c.bar(x-w,y+5,x+w,y+5,2,rim.opacity(0.75))
            pennant(c,at:x,peak:y-h,tower:j)
        }
        c.bar(CastleReadoutFrame.foundationLeft,503,1180,503,10)
        c.bar(CastleReadoutFrame.foundationLeft,498,1180,498,2,rim.opacity(0.62))
        let gate = Path(roundedRect:CGRect(x:930,y:432,width:54,height:72),
                        cornerRadii:.init(topLeading:27,topTrailing:27))
        c.stroke(gate,with:.color(ink),lineWidth:16)
        c.stroke(gate,with:.color(rim.opacity(0.7)),lineWidth:10)
        c.fill(gate,with:.color(ink))
        var door = c
        door.clip(to:gate)
        for plank in 0..<8 {
            let x = 933+Double(plank)*7
            door.bar(x,432,x,504,5,stone.opacity(0.38))
        }
        for side in [-1.0,1.0] {
            door.dot(957+side*6,478,2.6,honey)
            for y in [461.0,491] { door.bar(957+side*27,y,957+side*14,y,4,ink) }
        }
        for step in 0...2 {
            let d = Double(step)*3
            c.bar(927-d,503+d,987+d,503+d,3,rim.opacity(0.85))
            c.bar(927-d,505+d,987+d,505+d,1,ink)
        }
        let ranks = scene.rooms.indices.filter { $0 != scene.slot } + [scene.slot]
        for rank in ranks {
            let room = scene.rooms[rank]
            let active = rank == scene.slot && !still
            let window = CastleRoom.layout[room]
            let rect = window.rect
            let x = rect.midX, y = rect.midY
            let light = scene.light(at: rank)
            var facade = c
            // Keep the stage at a fixed scale throughout the walk. The
            // lamp glow identifies the active room without resizing the cast.
            let arch = window.outline
            facade.stroke(arch,with:.color(ink),lineWidth:6)
            facade.stroke(arch,with:.color(rim.opacity(0.62)),lineWidth:1.8)
            if window.opening != .round { facade.bar(rect.minX-2,rect.maxY+1,rect.maxX+2,rect.maxY+1,4,ink) }
            facade.fill(arch,with:.color(ink))
            guard light > 0 else { continue }
            glow(&c,at:CGPoint(x:x,y:y),radius:active ? 64 : 39,color:honey.opacity(light*(active ? 0.58 : 0.13)))
            var g = facade
            g.clip(to:arch)
            let shade = active ? Color(red:1,green:0.97,blue:0.76) : honey
            g.fill(arch,with:.linearGradient(Gradient(colors:[honey.opacity(0.76),shade]),
                                           startPoint:CGPoint(x:x,y:rect.minY),endPoint:CGPoint(x:x,y:rect.maxY)))
            g.translateBy(x:x,y:rect.maxY)
            furnish(&g,window)
            if !active {
                g.bar(0,-rect.height,0,0,1.3,ink.opacity(0.26))
                g.bar(-rect.width/2,-rect.height*0.64,rect.width/2,-rect.height*0.64,1.2,ink.opacity(0.22))
            }
            g.translateBy(x:0,y:-window.floorDepth)
            let floor = CGRect(x:-rect.width/2,y:0,width:rect.width,height:window.floorDepth)
            g.fill(Path(floor),with:.color(ink))
            g.scaleBy(x:window.stageScale,y:window.stageScale)
            if active {
                theatre(&g,scene)
            } else if !still {
                neighbors(&g,room:room,rank:rank,scene:scene)
            }
            // Darken the complete scene together, including bright props.
            facade.fill(arch,with:.color(ink.opacity(1-light)))
        }
    }

    private func fireflies(_ c: inout GraphicsContext) {
        let gold = Color(red: 1, green: 0.84, blue: 0.5)
        for i in 0..<22 {
            let phase = 6.28 * Double(WorldScene.noise(i * 5 + 1))
            let depth = Double(WorldScene.noise(i * 5 + 2))
            let t = seconds * (0.085 + 0.09 * depth)
            let x = 28 + 1144 * Double(WorldScene.noise(i * 5 + 3)) + 27 * sin(t + phase)
            let y = 1200 * SceneryFall.fraction(age:finishAge,item:i+75) + 470 + 165 * depth + 16 * sin(t * 1.7 + phase) + 9 * cos(t + phase)
            let p = CGPoint(x: x, y: y)
            let r = 0.8 + depth * 1.3
            let light = (0.47 + 0.4 * sin(t * 3.1 + phase)) * (1 - 0.78 * progress)
            glow(&c, at: p, radius: r * 8, color: gold.opacity(light * 0.52))
            c.fill(Path(ellipseIn: CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)), with: .color(gold.opacity(light)))
        }
    }

    private typealias Resident = CastleWalk.Resident

    private func person(_ c: inout GraphicsContext, _ who: Resident, _ x: Double,
                        facing: Double = 1, reach: Double = 0, bow: Double = 0) {
        person(&c,who,CastleWalk(x,x,0,resident:who),facing:facing,reach:reach,bow:bow)
    }

    private func person(_ c: inout GraphicsContext, _ who: Resident, _ pose: CastleWalk,
                        facing: Double = 1, reach: Double = 0, bow: Double = 0) {
        let grown = who == .keeper || who == .maker || who == .fiddler
        let scale = grown ? 1.12 : 0.91
        let x = pose.hip.x
        var g = c
        g.translateBy(x:x,y:pose.hip.y)
        g.scaleBy(x:scale*facing,y:scale)
        let legs = pose.legs(scale:scale,facing:facing)
        let hip = legs.pelvis
        func leg(_ boot: CastleShoe, knee: CGPoint) {
            let dx = boot.ankle.x, dy = boot.ankle.y-hip
            let normal = max(0.01,hypot(dx,dy))
            let top = CGPoint(x:0,y:hip)
            // Offset each edge perpendicular to its own segment. A
            // horizontal offset pinches the ankle when the shin swings back.
            func perpendicular(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
                let dx = b.x-a.x, dy = b.y-a.y
                let length = max(0.001,hypot(dx,dy))
                return CGPoint(x:dy/length,y:-dx/length)
            }
            let upper = perpendicular(top,knee)
            let lower = perpendicular(knee,boot.ankle)
            func offset(_ point: CGPoint, _ axis: CGPoint, _ width: Double) -> CGPoint {
                CGPoint(x:point.x+axis.x*width,y:point.y+axis.y*width)
            }
            var limb = Path()
            for side in [-1.0,1.0] {
                let thigh = offset(top,upper,side*1.48)
                let shin = offset(boot.ankle,lower,side*0.9)
                let start = side < 0 ? thigh : shin
                let end = side < 0 ? shin : thigh
                let joint = offset(knee,CGPoint(x:dy/normal,y:-dx/normal),side*1.15)
                if side < 0 { limb.move(to:start) } else { limb.addLine(to:start) }
                limb.addLine(to:CGPoint(x:(start.x+3*joint.x)/4,y:(start.y+3*joint.y)/4))
                limb.addQuadCurve(to:CGPoint(x:(end.x+3*joint.x)/4,y:(end.y+3*joint.y)/4),control:joint)
                limb.addLine(to:end)
            }
            limb.closeSubpath()
            g.fill(limb,with:.color(ink))
            g.bar(boot.heel.x,boot.heel.y,boot.toe.x,boot.toe.y,2*CastleShoe.radius)
        }
        leg(legs.support,knee:legs.supportKnee)
        leg(legs.swing,knee:legs.swingKnee)
        let stride = pose.swing
        g.translateBy(x:0,y:hip)
        g.rotate(by:.radians(bow+0.034*sin(seconds*1.9+x*0.02)))
        let hem = who == .scout || who == .maker || who == .apprentice ? 7.0 : 4.2
        g.fill(polygon([(-hem,1),(-3.3,-10),(2.7,-10),(hem,1)]),with:.color(ink))
        g.dot(0,-9,3.5)
        g.bar(0,-9,0,-14,3.6)
        g.dot(0,-16,4.9)
        g.dot(4.6,-15.5,1.16)
        switch who {
        case .scout:
            g.dot(-4.4,-19,2.8)
            g.bar(-5,-19,-8,-15+stride*2,3.6)
        case .apprentice:
            g.fill(polygon([(-7,-19),(-2,-26),(-5,-30),(3,-26),(6,-19)]),with:.color(ink))
            g.bar(-7,-19,7,-19,2.1)
            g.dot(0,-22,1.25,honey)
        case .keeper:
            g.fill(polygon([(0,-14),(5,-15),(4,-7)]),with:.color(ink))
            g.bar(-5,-20,5,-20,2)
        case .maker:
            g.dot(-2.3,-21,3.3)
            g.dot(-4.3,-16,2.4)
        case .fiddler:
            g.bar(-4,-21,5,-19,3)
            g.bar(-3,-21,-6,-25,1.5)
        }
        let elbow = 5.7+reach*0.22
        g.bar(0,-9,5.5,-4-reach*0.56,2.8)
        g.bar(5.5,-4-reach*0.56,elbow+3,-5-reach,2.4)
        g.dot(elbow+3,-5-reach,1.6)
        g.bar(-2,-8,-5-3*stride,-2+0.18*reach,2.6)
    }

    // A short takeoff and landing separated by a grounded pause. Advance
    // only during the airborne part, including when reversing direction.
    private func bound(_ position: Double) -> (travel: Double, lift: Double) {
        let u = min(1,max(0,(position-0.28)/0.62))
        return (u,4*u*(1-u))
    }

    private func chase(_ time: Double, radius: Double, rabbit: Bool = false,
                       in c: inout GraphicsContext) -> (x: Double, height: Double) {
        let cycle = (time/0.58).truncatingRemainder(dividingBy:8)
        let direction = cycle < 4 ? 1.0 : -1.0
        let leg = cycle.truncatingRemainder(dividingBy:4)
        let hop = bound(leg-floor(leg))
        let x = direction*radius*((floor(leg)+hop.travel)/2-1)
        let height = (rabbit ? 4.2 : 2.2)*hop.lift
        pet(&c,x,rabbit:rabbit,facing:direction,lift:height,run:hop.lift)
        return (x,height)
    }

    private func pet(_ c: inout GraphicsContext, _ x: Double, rabbit: Bool = false,
                     facing: Double = 1, lift: Double = 0, run: Double = 0) {
        var g = c
        g.translateBy(x:x,y:-lift)
        g.scaleBy(x:facing,y:1)
        g.bar(-3,-5,3,-5,7)
        if rabbit {
            g.dot(4,-9,3.8)
        } else {
            // The forehead, ear tips and cheeks share one closed silhouette.
            var head = Path()
            head.move(to:CGPoint(x:0.2,y:-9))
            head.addQuadCurve(to:CGPoint(x:0.65,y:-11.1),control:CGPoint(x:0.05,y:-10.2))
            head.addLine(to:CGPoint(x:0.8,y:-14.7))
            head.addLine(to:CGPoint(x:3.1,y:-12.2))
            head.addQuadCurve(to:CGPoint(x:4.9,y:-12.2),control:CGPoint(x:4,y:-12.5))
            head.addLine(to:CGPoint(x:7.2,y:-14.7))
            head.addLine(to:CGPoint(x:7.35,y:-11.1))
            head.addQuadCurve(to:CGPoint(x:7.8,y:-9),control:CGPoint(x:7.95,y:-10.2))
            head.addCurve(to:CGPoint(x:0.2,y:-9),control1:CGPoint(x:7.8,y:-3.6),
                          control2:CGPoint(x:0.2,y:-3.6))
            head.closeSubpath()
            g.fill(head,with:.color(ink))
        }
        for s in [-1.0,1.0] {
            let ear = 4+2.1*s
            if rabbit { g.bar(ear,-11,ear+s*1.6-1.7*run,-17,2.5) }
            g.bar(s*3,-4,s*(3+run*2),0,2.4)
        }
        if rabbit { g.dot(-7,-6,2.2) }
        else {
            var tail = Path()
            tail.move(to:CGPoint(x:-5,y:-5))
            tail.addCurve(to:CGPoint(x:-9+2*sin(seconds*2),y:-14),
                          control1:CGPoint(x:-14,y:-6),control2:CGPoint(x:-6,y:-12))
            g.stroke(tail,with:.color(ink),lineWidth:2.1)
        }
    }

    private func owl(_ c: inout GraphicsContext, _ x: Double, _ y: Double, flap: Double) {
        c.dot(x,y,5.2)
        c.dot(x,y+4,4.6)
        for s in [-1.0,1.0] {
            c.bar(x+s*3,y,x+s*8,y-3*flap,3.6)
            c.bar(x+s*8,y-3*flap,x+s*13,y-8*flap,2.1)
            c.dot(x+s*2,y-0.3,1.6,honey)
            c.dot(x+s*2,y,0.77)
        }
    }

    private func star(_ c: inout GraphicsContext, _ x: Double, _ y: Double, _ r: Double,
                      lit: Double, spin: Double = 0) {
        var points: [(Double,Double)] = []
        for i in 0..<10 {
            let a = Double(i)*Double.pi/5+spin
            let size = i%2 == 0 ? r : 0.47*r
            points.append((x+size*sin(a),y-size*cos(a)))
        }
        let path = polygon(points)
        c.fill(path,with:.color(ink))
        c.fill(path,with:.color(.white.opacity(lit)))
        c.stroke(path,with:.color(ink),lineWidth:1.1)
    }

    // Quiet parallel stories in the rooms that have not yet gone dark.
    private func neighbors(_ c: inout GraphicsContext, room: Int, rank: Int, scene: BedtimeLights) {
        let distance = rank-scene.slot
        guard (1...5).contains(distance) else { return }
        let t = seconds+Double(room)*8.1
        let wave = sin(t*1.6)
        let travel = sin(t*0.41)
        let fadeIn = distance == 5 && scene.slot > 0 ? min(1,scene.phase*8) : 1
        let fade = distance == 1 ? min(1,(1-scene.phase)*8) : fadeIn
        c.opacity = (distance == 1 ? 0.82 : 0.62)*max(0,fade)
        switch rank%5 {
        case 0: // A gardener tends a sprout that eventually flowers.
            let height = 5+scene.progress*21
            c.bar(8,-1,8,-height,1.7)
            for s in [-1.0,1.0] { c.bar(8,-height*0.51,8+6*s,-height*0.51-4,3) }
            if scene.progress > 0.36 {
                for i in 0..<5 {
                    let a = Double(i)*1.257+t*0.28
                    c.dot(8+3*cos(a),-height+3*sin(a),2.4)
                }
            }
            person(&c,.maker,-12,reach:wave*4,bow:0.25+0.18*wave)
            for i in 0..<3 { c.dot(2,-13+11*((t+Double(i)/3).truncatingRemainder(dividingBy:1)),0.9) }
        case 1:
            _ = chase(t,radius:12,rabbit:true,in:&c)
            c.dot(-11+4*wave,-20+5*cos(t*2),2)
        case 2:
            let crossing = (t/(3.8+0.22*sin(Double(room)))).truncatingRemainder(dividingBy:2)
            let sign = crossing < 1 ? 1.0 : -1.0
            let walk = CastleWalk(-13*sign,13*sign,min(1,crossing.truncatingRemainder(dividingBy:1)*1.4),rhythm:Double(room),resident:.keeper)
            person(&c,.keeper,walk,facing:sign,reach:2+2*wave)
        case 3:
            person(&c,.fiddler,-9,reach:7+3*wave,bow:0.14*wave)
            c.bar(-6,-25,7,-21,4)
            c.bar(2+wave*3,-15,7+wave*3,-31,1.5)
            pet(&c,13,facing:-1)
        default:
            owl(&c,9*travel,-21+6*cos(t*1.2),flap:sin(t*4))
        }
    }

    // Four acts. Each arch gets one twentieth of the timer, including the
    // approach and handoff. Smaller gestures use real seconds at any duration.
    private func theatre(_ c: inout GraphicsContext, _ scene: BedtimeLights) {
        let t = scene.phase
        func ease(_ a: Double, _ b: Double) -> Double {
            let u = min(1,max(0,(t-a)/(b-a)))
            return u*u*(3-2*u)
        }
        let first = ease(0.13,0.36), next = ease(0.36,0.62), last = ease(0.61,0.82)
        let beat = sin(seconds*2.7), sway = sin(seconds*1.4)
        let skip = abs(sin(seconds*2.3))
        let dance = seconds.truncatingRemainder(dividingBy:1)
        // Long chapters have time to linger between actions. Keep each
        // walk at a human cadence rather than stretching a step for minutes.
        let duration = scene.progress > 0 ? seconds/scene.progress/Double(BedtimeLights.count) : 0
        func cue(_ start: Double, _ end: Double, _ length: Double, delay: Double = 0) -> Double {
            let offset = duration > 0 ? min((end-start)*0.18,delay/duration) : 0
            let width = duration > 0 ? min(end-start-offset,length/duration) : end-start
            return min(1,max(0,(t-start-offset)/width))
        }
        let rhythm = Double(scene.chapter)*1.73
        func left(_ role: Resident) -> CastleWalk {
            t < 0.76
                ? CastleWalk(-29,-13,cue(0,0.17,1.48),rhythm:rhythm,resident:role)
                : CastleWalk(-13,28,cue(0.76,0.96,3.35,delay:0.29),rhythm:rhythm,resident:role)
        }
        func right(_ role: Resident) -> CastleWalk {
            t < 0.76
                ? CastleWalk(29,13,cue(0,0.17,1.72,delay:0.24+0.07*sin(rhythm)),rhythm:rhythm+2.4,resident:role)
                : CastleWalk(13,30,cue(0.76,0.96,1.62),rhythm:rhythm+2.4,resident:role)
        }
        let drift = 0.8*sin(seconds*1.9)
        let effort = sin(.pi*next)
        func friend(_ role: Resident, _ reach: Double, _ bend: Double = 0) {
            person(&c,role,right(role),facing:t < 0.76 ? -1 : 1,reach:reach,bow:bend)
        }
        func scout(_ reach: Double, _ bend: Double = 0) {
            person(&c,.scout,left(.scout),reach:reach,bow:bend)
        }
        func bench() {
            c.bar(-9,-12,9,-12,2)
            for s in [-1.0,1.0] { c.bar(7*s,-12,7*s,0,2) }
        }
        func notes() {
            for i in 0..<3 {
                let a = (seconds*0.31+Double(i)/3).truncatingRemainder(dividingBy:1)
                let x = -1+9*sin(a*5), y = -20-29*a
                c.dot(x,y,1.8)
                c.bar(x+1.3,y,x+1.3,y-6,1.2)
                c.bar(x+1.3,y-6,x+4,y-5,1.2)
            }
        }

        switch scene.chapter {
        // A stargazer and her cat catch a star. The apprentice tries a
        // spell, loses its light, and backs away until the scout returns.
        case 0:
            let angle = -8+6*sway+14*next
            c.bar(-5,-19,10,-24+angle,4.4)
            c.bar(0,-20,-4,0,1.8)
            c.bar(0,-20,6,0,1.8)
            scout(6+2*beat,0.21)
            star(&c,13-9*next,-39+30*next+drift,4.6,lit:1,spin:next*4)
        case 1:
            let cat = chase(seconds,radius:13,in:&c)
            star(&c,cat.x+4*beat,-21-2*cat.height+10*last,5,lit:1,spin:sway)
        case 2:
            scout(3+9*first+beat)
            // Finish the retreat with both shoes down during the long pause.
            let apprentice: CastleWalk
            if t < 0.61 { apprentice = right(.apprentice) }
            else if t < 0.76 { apprentice = CastleWalk(13,19,cue(0.61,0.76,0.95),rhythm:2.4) }
            else { apprentice = CastleWalk(19,30,cue(0.76,0.96,1.2),rhythm:2.4) }
            person(&c,.apprentice,apprentice,facing:t < 0.61 ? -1 : 1,reach:9+5*beat-12*last,bow:0.17-0.49*last)
            c.bar(apprentice.hip.x-7,-21,apprentice.hip.x-12,-28+beat*4,1.6)
            star(&c,0,-16-12*first+22*next,6,lit:1-next,spin:2*next)
        case 3:
            person(&c,.apprentice,CastleWalk(13,8,cue(0.36,0.62,0.65)),facing:-1,reach:-3+7*next,bow:0.54*(1-next))
            let visit = t < 0.76 ? CastleWalk(-26,-6,cue(0.13,0.36,2),resident:.scout) : CastleWalk(-6,-27,cue(0.76,0.96,2),resident:.scout)
            person(&c,.scout,visit,facing:t < 0.76 ? 1 : -1,reach:5+2*sway)
            let pounce = bound(cue(0.36,0.62,0.72))
            pet(&c,-9+10*pounce.travel,lift:3*pounce.lift,run:pounce.lift)
        case 4:
            bench()
            scout(3+beat,0.23)
            friend(.keeper,1+3*sway,0.17)
            let width = 2+8*first
            c.fill(polygon([(-width,-20),(0,-16),(width,-20),(width,-14),(0,-12),(-width,-14)]),with:.color(ink))
            owl(&c,5*sway,-40+10*next+drift,flap:beat)
        // The makers try to build a mechanical lamp. The cat tangles the
        // thread. The children untie it together but the star stays dark.
        case 5:
            bench()
            friend(.maker,1+beat*3,0.28)
            scout(4*sway)
            for s in [-1.0,1.0] {
                let x = s*(12-7*first)
                c.dot(x,-18,4.5)
                for i in 0..<6 {
                    let a = seconds*s*1.9+Double(i)*Double.pi/3
                    c.dot(x+4.5*cos(a),-18+4.5*sin(a),1.5)
                }
                c.dot(x,-18,1.7,honey)
            }
        case 6:
            let cat = chase(seconds,radius:11,in:&c)
            let x = cat.x
            c.dot(-x,-6,6)
            c.bar(-x,-6,-x+4*beat,-6+4*cos(seconds*2.7),1.3,honey)
            c.bar(-x,-5,x,-5-cat.height,1.3)
            for i in 0..<4 {
                let a = Double(i)
                let w = 5+a*first*3
                c.stroke(Path(ellipseIn:CGRect(x:-w+a*2,y:-12-a*4,width:w*2,height:12+a*2)),with:.color(ink),lineWidth:1.1)
            }
        case 7:
            scout(2+10*next+2*beat,0.35*(1-next))
            friend(.apprentice,2+10*next-2*beat,0.35*(1-next))
            for i in -2...2 {
                let a = Double(i)
                c.bar(-6,-14-9*next+beat,a*3*(1-next),-3-18*next,1)
                c.bar(a*3*(1-next),-3-18*next,6,-14-9*next-beat,1)
            }
        case 8:
            let h = -10-21*first+drift
            c.bar(0,-51,0,h,1.2)
            c.bar(0,-44,7,-15-6*beat,1.2)
            friend(.maker,beat*5,0.15)
            scout(8*first+2*sway)
            star(&c,0,h,7,lit:0,spin:0.28*sway)
        case 9:
            person(&c,.apprentice,-9,reach:7+4*beat,bow:0.4*last)
            c.bar(5,-51,5,-27,1.2)
            star(&c,5+2*sway,-27+drift,7,lit:effort*skip)
            pet(&c,13,facing:-1)
        // A fiddler starts a tune. A timid apprentice finds the rhythm,
        // leads the animals, and wakes the star with a chorus of fireflies.
        case 10:
            let player = left(.fiddler)
            person(&c,.fiddler,player,reach:7+5*beat,bow:0.13*sway)
            let violin = player.hip.x+3
            c.bar(violin,-25,violin+14,-22,4)
            c.bar(violin+6+4*beat,-14,violin+13+4*beat,-32,1.4)
            friend(.apprentice,3*beat*next,0.46*(1-first))
            notes()
        case 11:
            person(&c,.apprentice,-5,reach:4+8*beat,bow:0.23*sway)
            c.bar(2+2*sway,-17-6*beat,12+3*sway,-22-11*beat,1.6)
            let hop = bound(dance).lift*next
            pet(&c,14,rabbit:true,facing:-1,lift:5*hop,run:hop)
        case 12:
            let cat = bound(dance).lift
            let rabbit = bound((dance+0.5).truncatingRemainder(dividingBy:1)).lift
            pet(&c,-10,lift:3*cat,run:cat)
            pet(&c,10,rabbit:true,facing:-1,lift:5*rabbit,run:rabbit)
            owl(&c,5*beat,-32+3*sway,flap:sin(seconds*5))
        case 13:
            scout(6+4*sway)
            friend(.apprentice,6-4*sway)
            for i in 0..<9 {
                let a = Double(i)*2.4+seconds
                let radius = (17+3*sin(3*a))*(1-0.81*next)
                c.dot(radius*cos(a),-28+radius*sin(a),1.65)
                c.dot(radius*cos(a),-28+radius*sin(a),1,.white)
            }
        case 14:
            person(&c,.apprentice,-10,reach:7+5*next+beat,bow:0.12*sway)
            notes()
            star(&c,7,-15-17*first+drift,6+2*next,lit:first,spin:sway*0.3)
            for i in 0..<8 {
                let a = Double(i)*Double.pi/4
                c.bar(7+10*cos(a),-32+10*sin(a),7+(13+beat)*cos(a),-32+(13+beat)*sin(a),1.2)
            }
        // The apprentice takes the lead up the tower. An owl catches the
        // windblown star and helps the children send it back to the sky.
        case 15:
            for i in 1...6 {
                let center = Double(i)*7-21
                let height = CastleWalk.stairHeight(center)
                let tread = CGRect(x:center-3.5,y:-height,width:i == 6 ? 40 : 7.5,height:height+1)
                c.fill(Path(tread),with:.color(ink))
            }
            // Pause on the landing for the scout to catch up. Both paths
            // use centers at multiples of seven, exactly like the treads.
            let approach = cue(0.06,0.42,3.4)
            let depart = cue(0.54,0.94,3.4)
            let climb = (approach+depart)/2
            let leader = CastleWalk(-31.5,38.5,climb,stairs:true,rhythm:1.2)
            let follow = cue(0.06,0.42,3.19,delay:0.39)
            let resume = cue(0.54,0.94,3.54,delay:0.22)
            let scoutPose = CastleWalk(-45.5,24.5,(follow+resume)/2,stairs:true,rhythm:3.8,resident:.scout)
            person(&c,.apprentice,leader,reach:5)
            person(&c,.scout,scoutPose,reach:3)
            star(&c,leader.hip.x+7,leader.hip.y-19+drift,5,lit:1)
        case 16:
            scout(10+3*beat)
            friend(.apprentice,9+2*sway)
            star(&c,11*sway+33*last,-28+5*beat-10*next,5,lit:1,spin:seconds*0.88)
        case 17:
            let x = 13*sin(seconds*0.61)
            let h = -21+8*sin(seconds*1.22)
            owl(&c,x,h,flap:sin(seconds*5.4))
            star(&c,x+5*(1-first),h-10-7*(1-first),5,lit:1,spin:0.36*sway)
        case 18:
            let lift = ease(0.22,0.78)
            scout(4+10*lift+beat)
            friend(.apprentice,4+11*lift+beat)
            if t < 0.70 { star(&c,3*sway,-17-36*lift,7,lit:1,spin:lift*5) }
            pet(&c,1)
        default:
            c.bar(-20,-5,7,-5,6)
            c.bar(-19,-16,-19,0,3)
            c.bar(6,-7,6,0,3)
            c.dot(-12,-12+0.4*sway,4.6)
            c.bar(-7,-10,2,-9,6+3*first)
            person(&c,.keeper,CastleWalk(12,33,cue(0.61,0.82,2.4),resident:.keeper),facing:last > 0 ? 1 : -1,reach:-2,bow:0.51*effort)
            let leap = bound(cue(0.61,0.82,0.88))
            pet(&c,14-11*leap.travel,facing:-1,lift:8*leap.travel+5*leap.lift,run:leap.lift)
            star(&c,-9,-34,4+0.35*sway,lit:1)
        }
    }

}

/// Independent foreground and sky elements. Positions use the same aspect fill
/// as the paintings, with all moving objects driven by the paused timer clock.
struct SceneryVignette: View {
    let plate: BehindClockPlate
    let seconds: Double
    var finishAge: Double? = nil

    var body: some View {
        Canvas { c, size in
            switch plate {
            case .beaconBay, .windmillHills: c.stage(size, focusX: 195)
            case .starObservatory: c.stage(size, focusX: 235)
            case .fireflyMeadow: c.stage(size, focusX: 919)
            case .lotusPond: c.stage(size, focusX: 933)
            case .jellyfishDrift: c.stage(size, focusX: 201)
            case .coralGarden: c.stage(size, focusX: 910)
            case .skyLanterns, .balloonValley, .paperFleet: c.stage(size, focusX: 218)
            default: c.stage(size)
            }
            let t = seconds
            switch plate {
            case .moonCastle: break // Drawn in BedtimeScene.
            case .glacier:
                // Clip the distant flight to the cave opening in the same
                // 1200 × 675 coordinates as the aspect-filled painting.
                c.clip(to: polygon([(103,327),(124,274),(147,226),(217,219),(266,191),
                                    (342,164),(500,165),(670,130),(810,41),(1200,87),
                                    (1200,420),(159,420),(137,387)]))
                c.birds(t+7, period: 83, height: 249, fallAge:finishAge)
            case .atolls, .tide:
                c.birds(t+7, period: 49, height: 169, coastal: true, fallAge:finishAge)
            case .valley: break // SpringMeadow renders the flowers, grass and breeze.
            case .redwoods: c.fireflyLights(t, fallAge:finishAge)
            case .nebula, .solstice: c.meteor(t, period: 57, fallAge:finishAge)
            case .windmillHills, .balloonValley, .beaconBay, .coralGarden, .jellyfishDrift,
                 .midnightExpress, .paperFleet, .lotusPond, .fireflyMeadow, .starObservatory, .skyLanterns:
                c.illustration(plate, t, fallAge:finishAge)
            }
        }
        .clipped()
        .allowsHitTesting(false)
    }
}
