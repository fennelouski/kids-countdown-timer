import Foundation
import simd

enum RideLayout: String, CaseIterable, Codable, Identifiable {
    case canyonBend, ridgeRunner, cloudFigureEight, islandRings
    var id: Self { self }
    var title: String {
        switch self {
        case .canyonBend: "Canyon Bend"
        case .ridgeRunner: "Ridge Runner"
        case .cloudFigureEight: "Cloud Figure Eight"
        case .islandRings: "Island Rings"
        }
    }
}

enum RideScenery: String, CaseIterable, Codable, Identifiable {
    case sandstone, alpine, lanterns, candy, crystal
    var id: Self { self }
    var title: String {
        switch self {
        case .sandstone: "Sandstone Sunset"
        case .alpine: "Alpine Morning"
        case .lanterns: "Lantern Lagoon"
        case .candy: "Candy Dunes"
        case .crystal: "Crystal Night"
        }
    }
    var rails: V4 {
        switch self {
        case .sandstone: V4(0.93,0.40,0.13,1)
        case .alpine: V4(0.73,0.22,0.12,1)
        case .lanterns: V4(0.16,0.68,0.61,1)
        case .candy: V4(0.91,0.27,0.55,1)
        case .crystal: V4(0.35,0.56,0.98,1)
        }
    }
    var terrain: V4 {
        switch self {
        case .sandstone: V4(0.34,0.15,0.10,1)
        case .alpine: V4(0.19,0.37,0.23,1)
        case .lanterns: V4(0.027,0.22,0.25,1)
        case .candy: V4(0.60,0.27,0.42,1)
        case .crystal: V4(0.11,0.115,0.28,1)
        }
    }
    var highlight: V4 {
        switch self {
        case .sandstone: V4(1,0.58,0.14,1)
        case .alpine: V4(0.98,0.78,0.42,1)
        case .lanterns: V4(1,0.52,0.15,1)
        case .candy: V4(1,0.76,0.91,1)
        case .crystal: V4(0.45,0.82,1,1)
        }
    }
    var colors: [V4] {
        switch self {
        case .sandstone: [V4(0.55,0.25,0.16,1),V4(0.72,0.29,0.15,1),V4(0.17,0.38,0.25,1),V4(0.87,0.44,0.25,1)]
        case .alpine: [V4(0.14,0.41,0.24,1),V4(0.40,0.67,0.26,1),V4(0.51,0.59,0.53,1),V4(0.82,0.93,0.89,1)]
        case .lanterns: [V4(0.12,0.44,0.39,1),V4(0.95,0.45,0.16,1),V4(0.43,0.29,0.68,1),V4(0.19,0.57,0.63,1)]
        case .candy: [V4(0.93,0.35,0.53,1),V4(0.29,0.87,0.76,1),V4(0.75,0.45,0.89,1),V4(1,0.75,0.27,1)]
        case .crystal: [V4(0.25,0.55,0.8,1),V4(0.68,0.41,0.91,1),V4(0.18,0.72,0.79,1),V4(0.83,0.67,0.95,1)]
        }
    }
    var skyMode: Float {
        switch self { case .sandstone: 0; case .alpine: 1; case .lanterns: 2; case .candy: 3; case .crystal: 4 }
    }
}

enum RidePaint: String, CaseIterable, Codable, Identifiable {
    case automatic, amber, mint, raspberry, icyBlue
    var id: Self { self }
    var title: String {
        switch self {
        case .automatic: "Match the scenery"
        case .amber: "Amber"
        case .mint: "Mint"
        case .raspberry: "Raspberry"
        case .icyBlue: "Icy Blue"
        }
    }
    var tint: V4? {
        switch self {
        case .automatic: nil
        case .amber: V4(1,0.51,0.15,1)
        case .mint: V4(0.19,0.92,0.63,1)
        case .raspberry: V4(0.94,0.27,0.59,1)
        case .icyBlue: V4(0.39,0.69,1,1)
        }
    }
}

struct RideAppearance: Codable, Equatable, Hashable {
    var layout: RideLayout = .canyonBend
    var scenery: RideScenery = .sandstone
    var paint: RidePaint = .automatic
    var seed: UInt64 = 0
    var railTint: V4 { paint.tint ?? scenery.rails }

    static func legacy(id: UUID) -> Self {
        // Older saved timers get a repeatable first look, not a new random draw on each open.
        let bytes = withUnsafeBytes(of: id.uuid) { Array($0) }
        let seeded = bytes.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return Self(seed: seeded)
    }

    func rerolled() -> Self {
        var next = self
        next.seed = RideRandom.mix(seed &+ 0x9e3779b97f4a7c15)
        return next
    }
}

enum RideRandom {
    static func mix(_ source: UInt64) -> UInt64 {
        var x = source
        x = (x ^ (x >> 30)) &* 0xbf58476d1ce4e5b9
        x = (x ^ (x >> 27)) &* 0x94d049bb133111eb
        return x ^ (x >> 31)
    }
    static func unit(_ seed: UInt64, _ index: Int, _ salt: UInt64 = 0) -> Float {
        let value = mix(seed &+ UInt64(index) &* 0x9e3779b97f4a7c15 &+ salt)
        return Float(value & 0xFFFF) / 65_535
    }
}

enum SceneryFamily: Int, CaseIterable {
    case mesa, spruce, crystal, cactus, lantern, confection
}
struct SceneryVariant: Hashable {
    var family: SceneryFamily
    var silhouette: Int
    var ornament: Int

    // Six authored families, each with eight profiles and eight actual model/details.
    static let catalog = SceneryFamily.allCases.flatMap { family in
        (0..<8).flatMap { profile in (0..<8).map { ornament in Self(family: family,silhouette: profile,ornament: ornament) } }
    }

    static func curated(_ style: RideScenery, seed: UInt64, slot: Int) -> Self {
        let families: [SceneryFamily]
        switch style {
        case .sandstone: families = [.mesa,.mesa,.cactus,.mesa,.crystal]
        case .alpine: families = [.spruce,.spruce,.mesa,.cactus,.crystal]
        case .lanterns: families = [.lantern,.spruce,.lantern,.mesa,.crystal]
        case .candy: families = [.confection,.confection,.crystal,.confection,.lantern]
        case .crystal: families = [.crystal,.crystal,.spruce,.lantern,.mesa]
        }
        let r=RideRandom.mix(seed &+ UInt64(slot) &* 0xe79a7732291f17)
        return Self(family: families[Int(r % UInt64(families.count))], silhouette: Int((r>>12)&7), ornament: Int((r>>19)&7))
    }
}

/// The clock is authoritative. The train is positioned from seconds to the deadline,
/// not from frame count or an assumed timer length. At zero the train reference point
/// and the authored banner plane share the same route station (arc distance zero).
struct RideTiming {
    static let cruiseMetersPerSecond: Double = 12.7
    static let brakeSeconds: Double = 4.0
    static let bannerDistance: Double = 0
    static let bannerApproachSeconds: Double = 7

    var signedSecondsRemaining: Double

    var signedDistance: Double {
        let remaining = signedSecondsRemaining
        let v = Self.cruiseMetersPerSecond
        guard remaining <= 0 else { return -remaining*v }
        let t = min(Self.brakeSeconds, max(0, -remaining))
        // Continuous position and velocity: integrates v*(1-t/T)^2.
        let stop=Self.brakeSeconds
        return v*(t-t*t/stop+t*t*t/(3*stop*stop))
    }

    var speed: Double {
        let r = signedSecondsRemaining
        guard r <= 0 else { return Self.cruiseMetersPerSecond }
        let phase = max(0,1+r/Self.brakeSeconds)
        return Self.cruiseMetersPerSecond*phase*phase
    }

    var showsBanner: Bool { signedSecondsRemaining <= Self.bannerApproachSeconds }
}

/// Converts distances to track positions through a measured route, so differing
/// layouts, different timer lengths and whole laps do not become speed ramps.
struct CoasterTrack {
    let layout: RideLayout
    private let points: [V3]
    private let distances: [Double]
    var length: Double { distances.last ?? 0 }

    init(layout: RideLayout) {
        self.layout = layout
        let steps = 1536
        let points=(0...steps).map { Self.spline(layout, Float($0)*2 * .pi/Float(steps)) }
        var distances=[0.0]
        distances.reserveCapacity(points.count)
        for i in 1..<points.count { distances.append(distances[i-1]+Double(simd_distance(points[i-1],points[i]))) }
        self.points = points
        self.distances = distances
    }

    static func spline(_ layout: RideLayout,_ a: Float) -> V3 {
        let t=sin(a), c=cos(a), s2=sin(a*2), c2=cos(a*2)
        switch layout {
        case .canyonBend:
            let r: Float = 82+13*cos(a*3)+6*sin(a*5)
            return V3(t*r,13+5.4*sin(a*2)+2.8*sin(a*5),c*r)
        case .ridgeRunner:
            let r: Float = 81+9*cos(a*4)+7*sin(a*3)
            return V3(t*r*0.78,19+8.0*sin(a*3)+4.1*sin(a*6),c*r*1.19)
        case .cloudFigureEight:
            // Cross vertically rather than allowing trains/rails to overlap at the crossover.
            return V3(t*101,21+11.4*c+3.0*sin(a*3),s2*49+4.5*c2)
        case .islandRings:
            let r: Float = 73+19*cos(a*2)+9*cos(a*3+0.92)
            return V3(t*r,13+3.9*sin(a*3)+3.0*sin(a*5),c*r)
        }
    }

    func point(at signedDistance: Double) -> V3 {
        let length = self.length
        guard signedDistance.isFinite && length>1 else { return points[0] }
        let raw = signedDistance.truncatingRemainder(dividingBy:length)
        let d=raw<0 ? raw+length : raw
        var lo=0, hi=distances.count-1
        while hi-lo>1 {
            let mid=(lo+hi)/2
            if distances[mid] <= d { lo=mid } else { hi=mid }
        }
        let phase = Float((d-distances[lo])/max(0.0000001,distances[hi]-distances[lo]))
        return points[lo]+(points[hi]-points[lo])*phase
    }

    func frame(at d: Double) -> (position:V3, forward:V3, right:V3, up:V3) {
        let point=point(at:d)
        let forward=simd_normalize(self.point(at:d+0.75)-self.point(at:d-0.75))
        let right=simd_normalize(simd_cross(V3(0,1,0),forward))
        return (point,forward,right,simd_cross(forward,right))
    }

    func camera(timing: RideTiming, reduced: Bool) -> WorldCamera {
        let d = timing.signedDistance
        let f=frame(at:d), look=point(at:d+15)
        if reduced {
            // No simulated high-speed movement. Show a fixed overview until the time
            // is up, then a fixed station view with no moving finish particles.
            if timing.showsBanner && timing.signedSecondsRemaining <= 0 {
                return WorldCamera(eye: f.position-f.forward*8+f.right*12+V3(0,6,0),target: point(at:0)+V3(0,3,0))
            }
            let p=frame(at:-42)
            return WorldCamera(eye:p.position+p.right*15+V3(0,8,0),target:point(at:-25)+V3(0,3.8,0))
        }
        let next=frame(at:d+3.7).forward
        let lean=max(-0.11,min(0.11,simd_dot(next,f.right)*0.76))
        return WorldCamera(eye:f.position+V3(0,1.92,0),target:look+V3(0,3.23,0),roll:lean)
    }

    func minimumClearance(at p: V3, count: Int = 220) -> Float {
        var answer = Float.greatestFiniteMagnitude
        for i in 0..<count {
            let q = point(at: Double(i)/Double(count)*length)
            answer = min(answer, simd_length(SIMD2<Float>(q.x-p.x,q.z-p.z)))
        }
        return answer
    }
}

struct CoasterWorld {
    let look: RideAppearance
    let track: CoasterTrack
    let mesh: WorldMesh

    init(look: RideAppearance) {
        self.look=look
        let track=CoasterTrack(layout: look.layout)
        self.track=track
        self.mesh=Self.compose(track,look)
    }

    static func ground(_ x: Float,_ z: Float,_ style: RideScenery) -> Float {
        let base=sin(x*0.041+z*0.102)*1.33+cos(z*0.084-x*0.051)*1.20+sin((x-z)*0.112)*0.5
        return style == .lanterns ? -0.44 : base*0.72-1.0
    }

    private static let steel=V4(0.24,0.71,0.065,0)
    private static let cliff=V4(0.89,0.0,0.0,2)
    private static let lamp=V4(0.32,0.34,1.36,1)

    private static func compose(_ course: CoasterTrack,_ look: RideAppearance) -> WorldMesh {
        var m=WorldMesh()
        let tint=look.railTint
        let glow=look.scenery.highlight
        let dark=tint*V4(0.34,0.31,0.40,1)
        let length=course.length
        let seed=look.seed
        for j in -42..<42 {
            for i in -42..<42 {
                let x=Float(i)*7,z=Float(j)*7
                func p(_ x: Float,_ z: Float)->V3 { V3(x,ground(x,z,look.scenery),z) }
                let shift=0.84+RideRandom.unit(seed, (j+42)*84+i+42, 0x5D)*0.30
                let color=look.scenery.terrain*V4(shift,shift,shift,1)
                let material: V4 = look.scenery == .lanterns ? V4(0.19,0.25,0,3) : cliff
                m.quad(p(x,z),p(x,z+7),p(x+7,z+7),p(x+7,z),color,material)
            }
        }
        // Shape placement is deterministic but varies by seed. Clearance reserves both rails,
        // trains, supports and the visible banking envelope, even at the two-level crossover.
        for i in 0..<690 {
            let g=RideRandom.unit(seed,i,19)*2 * .pi
            let r=11+sqrt(RideRandom.unit(seed,i,72))*208
            let x=cos(g)*r, z=sin(g)*r
            let scale=(0.62+RideRandom.unit(seed,i,81)*2.0)*(r>125 ? 1.50 : 1)
            let p=V3(x,ground(x,z,look.scenery),z)
            let variant=SceneryVariant.curated(look.scenery,seed:seed,slot:i)
            let clearance=course.minimumClearance(at:p)
            let envelope: Float=variant.family == .mesa ? (7.2*scale+6.5) : (3.7*scale+6.5)
            guard clearance>envelope else { continue }
            let palette=look.scenery.colors
            let c=palette[Int(RideRandom.mix(seed&+UInt64(i))&3)]
            scenery(&m, variant, p, scale, c, glow)
        }
        let count=max(350,Int(length/1.19))
        for i in 0..<count {
            let d=Double(i)*length/Double(count), e=Double(i+1)*length/Double(count)
            let a=course.frame(at:d),b=course.frame(at:e)
            for side: Float in [-1,1] {
                let rail=a.position+a.right*side*1.07
                let forwardRail=b.position+b.right*side*1.07
                m.tube(rail,forwardRail,0.139,tint,steel,sides:8)
                m.tube(rail-a.up*0.218,forwardRail-b.up*0.218,0.059,glow,lamp,sides:5)
            }
            m.block(a.position-a.up*0.23,a.right*1.25,a.up*0.085,a.forward*0.13,dark,steel)
        }
        let supports = Int(length/7.3)
        for i in 0..<supports {
            let d=Double(i)*length/Double(supports)
            let f=course.frame(at:d)
            let topA=f.position+f.right*1.24,topB=f.position-f.right*1.24
            let baseA=topA+f.right*0.32,baseB=topB-f.right*0.32
            // At the only deliberate rail crossover the faster upper track is
            // suspended over the lower one rather than driving piles through it.
            if look.layout == .cloudFigureEight && abs(f.position.x)<10 && abs(f.position.z)<18 && f.position.y>21 {
                continue
            }
            let a=V3(baseA.x,ground(baseA.x,baseA.z,look.scenery)-0.2,baseA.z)
            let b=V3(baseB.x,ground(baseB.x,baseB.z,look.scenery)-0.2,baseB.z)
            m.tube(a,topA,0.25,dark,steel,sides:7)
            m.tube(b,topB,0.25,dark,steel,sides:7)
            m.tube(a,topB,0.11,dark,steel,sides:5)
            m.tube(b,topA,0.11,dark,steel,sides:5)
            m.block(f.position-f.up*0.31,f.right*1.53,f.up*0.16,f.forward*0.25,tint,steel)
        }
        for i in 1..<19 {
            let d=Double(i)*length/19
            let f=course.frame(at:d)
            let radius: Float=3.5+RideRandom.unit(seed,i,601)*1.35
            let c=look.scenery.colors[(i/3)%4]
            for j in 0..<15 {
                let a=Float(j)*Float.pi/15,b=Float(j+1)*Float.pi/15
                let x=f.position+f.right*cos(a)*radius+f.up*(0.95+sin(a)*radius)
                let y=f.position+f.right*cos(b)*radius+f.up*(0.95+sin(b)*radius)
                m.tube(x,y,0.19,c,steel,sides:7)
                m.tube(x-f.forward*0.15,y-f.forward*0.15,0.055,glow,lamp,sides:6)
            }
        }
        station(&m, course, tint, glow)
        return m
    }

    private static func station(_ m: inout WorldMesh,_ course: CoasterTrack,_ tint: V4,_ glow: V4) {
        let f=course.frame(at: RideTiming.bannerDistance)
        let light=V4(0.26,0.29,1.59,1), width: Float=6.2
        for side: Float in [-1,1] {
            let base=f.position+f.right*width*side
            m.tube(base-V3(0,6,0),base+V3(0,7.8,0),0.43,tint,steel,sides:10)
            m.tube(base-f.forward*0.39,base-f.forward*0.39+V3(0,7.9,0),0.064,glow,light,sides:6)
            m.gem(base+V3(0,7.97,0),V3(0.47,0.62,0.47),glow,light,sides:8)
        }
        let top=f.position+V3(0,6.9,0)
        let bottom=f.position+V3(0,4.05,0)
        let x=f.right*width
        let pts=[top-x,top+x,bottom+x,bottom-x]
        m.banner(pts, color: tint)
        for p in [top,bottom] { m.tube(p-x,p+x,0.13,glow,steel,sides:7) }
        // Slow-down launch rails and markers through the stopping zone.
        for i in 0..<10 {
            let d=Double(i)*2.25+0.9
            let p=course.frame(at:d)
            for side: Float in [-1,1] {
                m.block(p.position+p.right*side*1.65-p.up*0.20,p.right*0.12,p.up*0.055,p.forward*0.57,glow,light)
            }
        }
    }

    static func model(for variant: SceneryVariant) -> WorldMesh {
        var mesh=WorldMesh()
        scenery(&mesh,variant,.zero,1,V4(0.65,0.42,0.74,1),V4(1,0.59,0.23,1))
        return mesh
    }

    private static func scenery(_ m: inout WorldMesh,_ shape: SceneryVariant,_ p: V3,_ s: Float,_ color: V4,_ glow: V4) {
        let n=shape.silhouette,o=shape.ornament
        let variation=Float(n)/7
        let spin=Float(o)*0.76+Float(n)*0.18
        let sides=5+o%4
        let x=V3(cos(spin),0,sin(spin))
        let z=V3(-sin(spin),0,cos(spin))
        let warm=V4(0.74,0.34,0.14,1)
        switch shape.family {
        case .mesa:
            let h=(4.0+6.2*variation)*s
            let w=(3.2 + Float(o)*0.26)*s
            for j in 0..<sides {
                let a=Float(j)*2 * .pi/Float(sides)+spin,b=Float(j+1)*2 * .pi/Float(sides)+spin
                let x=V3(cos(a)*w,0,sin(a)*w*(0.58+variation*0.58))
                let y=V3(cos(b)*w,0,sin(b)*w*(0.58+variation*0.58))
                let shoulder=p+V3(0,h*0.46,0)
                let cap=p+V3(w*0.15,h,0)
                let ratio=0.42+Float(o%5)*0.083
                m.quad(p+x,shoulder+x*0.87,shoulder+y*0.87,p+y,color,cliff)
                m.quad(shoulder+x*0.87,cap+x*ratio,cap+y*ratio,shoulder+y*0.87,color*V4(1.16,1.07,0.93,1),cliff)
                m.triangle(cap,cap+y*ratio,cap+x*ratio,color,cliff)
            }
        case .spruce:
            let h=(3.4+variation*6.3)*s
            let base=(1.45+Float(o)*0.14)*s
            m.tube(p,p+V3(0,h*0.80,0),base*0.14,warm,cliff,sides:5)
            for j in 0..<(2+n%3) {
                let tier=Float(j)
                m.gem(p+V3(0,h*(0.35+tier*0.15),0),
                      V3(base*(1-tier*0.16),h*0.28,base*(0.86-tier*0.12)),
                      color*V4(0.82+tier*0.12,0.94+tier*0.097,0.80+tier*0.15,1),cliff,sides:sides)
            }
        case .crystal:
            for i in 0..<(2+n%5) {
                let a=Float(i)*2.4+spin
                let r=(Float(i)*0.38+0.17)*s
                let base = p+V3(cos(a)*r,0,sin(a)*r)
                let h = (0.91+1.85*variation+Float(i)*0.34)*s
                let tip = base+V3(0,h*0.85,0)
                m.gem(tip,V3(s*(0.34+Float(o)*0.051),h,s*(0.31+Float(o)*0.04)),
                      color*V4(0.87+Float(i)*0.08,0.86+Float(i)*0.07,1,1),V4(0.31,0.46,0.32,1),sides:sides)
            }
        case .cactus:
            let h=(2.1+variation*3.2)*s
            let r=(0.32+Float(o)*0.044)*s
            m.tube(p,p+V3(0,h,0),r,color,cliff,sides:sides)
            m.gem(p+V3(0,h,0),V3(r,r*1.36,r),color,cliff,sides:sides)
            for i in 0..<(1+o%3) {
                let side: Float=i%2==0 ? -1:1
                let start=p+V3(0,h*(0.35+Float(i)*0.18),0)
                let bend=start+x*side*s*(0.78+variation*0.55)+z*Float(i)*0.31
                let tip=bend+V3(0,(0.68+variation*0.51)*s,0)
                m.tube(start,bend,r*0.76,color,cliff,sides:sides)
                m.tube(bend,tip,r*0.76,color,cliff,sides:sides)
                m.gem(tip,V3(repeating:r*0.88),color,cliff,sides:sides)
            }
        case .lantern:
            let h=(3.1+variation*3.2)*s
            m.tube(p,p+V3(0,h,0),s*0.18,color,steel,sides:7)
            for i in 0..<(1+o%3) {
                let side: Float=i%2==0 ? -1:1
                let hook=p+V3(0,h-Float(i)*0.85*s,0)
                let bulb=hook+x*side*s*(0.51+0.10*Float(o))-V3(0,0.48*s,0)
                m.tube(hook,bulb,s*0.062,color,steel,sides:6)
                m.gem(bulb,V3(0.27*s,0.43*s,0.27*s),glow,lamp,sides:sides)
            }
        case .confection:
            let h=(2.3+variation*2.81)*s
            let crown=p+V3(0,h,0)
            m.tube(p,crown,s*(0.10+Float(o)*0.017),V4(0.76,0.73,0.59,1),steel,sides:6)
            let r=(0.67+0.117*Float(o))*s
            m.gem(crown,V3(r,r*(0.72+variation*0.41),r*0.64),color,V4(0.32,0.53,0.19,1),sides:sides)
            for j in 0..<(2+o%4) {
                let a=Float(j)*Float.pi*2/Float(2+o%4)+spin
                let pos=crown+V3(cos(a)*r*0.67, sin(a)*r*0.7,-0.51*r)
                m.gem(pos,V3(repeating:r*0.16),glow,lamp,sides:6)
            }
        }
    }
}

extension WorldMesh {
    /// UVs are carried in the surface channels reserved for the banner material.
    mutating func banner(_ points: [V3], color: V4) {
        guard points.count == 4 else { return }
        let normal=simd_normalize(simd_cross(points[1]-points[0],points[2]-points[0]))
        let first=UInt32(vertices.count)
        let uv: [SIMD2<Float>]=[.init(0,0),.init(1,0),.init(1,1),.init(0,1)]
        for i in 0..<4 {
            vertices.append(WorldVertex(position:V4(points[i],1),normal:V4(normal,0),
                                        pigment:color,surface:V4(uv[i].x,uv[i].y,0,6)))
        }
        indices += [first,first+1,first+2,first,first+2,first+3]
    }
}

struct RideClockAnchor {
    private(set) var wall: Date
    private(set) var monotonic: TimeInterval

    mutating func reconcile(wall observed: Date, monotonic tick: TimeInterval) {
        let estimate = wall.addingTimeInterval(tick-monotonic)
        if abs(estimate.timeIntervalSince(observed)) > 0.035 {
            wall=observed
            monotonic=tick
        }
    }

    func remaining(deadline: Date, pausedAt: Date?, tick: TimeInterval, skipOutro: Bool) -> Double {
        if let pausedAt { return deadline.timeIntervalSince(pausedAt) }
        let r=deadline.timeIntervalSince(wall)-(tick-monotonic)
        return skipOutro && r<=0 ? min(-RideTiming.brakeSeconds,r) : r
    }
}
