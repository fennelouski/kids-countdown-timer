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
    // Stable order within each saved landmark version. Append new designs only.
    var landmarks: [RideLandmark] {
        switch self {
        case .sandstone: [.rockArch, .windPump, .waterTower]
        case .alpine: [.chalet, .gondola, .snowman]
        case .lanterns: [.lighthouse, .sailboat, .pagoda]
        case .candy: [.sundae, .doughnut, .wrappedSweet]
        case .crystal: [.orrery, .starSpire, .crescent]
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
    // Missing preferences on existing timers mean the authored choices are pinned.
    var shuffleScenery: Bool?
    var shufflePaint: Bool?
    // Synthesized Decodable leaves this nil for unversioned records. Only a new
    // run opts into the expanded library. Loading or editing never rewrites a seed.
    private static let currentLandmarkVersion = 2
    var landmarkVersion: Int? = RideAppearance.currentLandmarkVersion
    var railTint: V4 { paint.tint ?? scenery.rails }

    static func legacy(id: UUID) -> Self {
        // Older saved timers get a repeatable first look, not a new random draw on each open.
        let bytes = withUnsafeBytes(of: id.uuid) { Array($0) }
        let seeded = bytes.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return Self(seed: seeded, landmarkVersion: nil)
    }

    var landmarkCount: Int {
        // Keep each version's divisor fixed when adding future designs.
        switch landmarkVersion {
        case 2: 3
        default: 2
        }
    }
    var approachIndex: Int {
        // Modulo two reads exactly bit eight, the original pair selector.
        Int((seed >> 8) % UInt64(landmarkCount))
    }
    var approachLandmark: RideLandmark { scenery.landmarks[approachIndex] }

    func rerolled() -> Self {
        var next = self
        next.landmarkVersion = Self.currentLandmarkVersion
        next.seed = RideRandom.mix(seed &+ 0x9e3779b97f4a7c15)
        // Advance the featured silhouette while preserving the mixed low byte
        // used for track side, world and paint. Wraparound takes at most three steps.
        let wanted = (approachIndex + 1) % next.landmarkCount
        while next.approachIndex != wanted { next.seed &+= 1 << 8 }
        if shuffleScenery == true {
            let choices = RideScenery.allCases.filter { $0 != scenery }
            next.scenery = choices[Int(next.seed % UInt64(choices.count))]
        }
        if shufflePaint == true {
            let choices = RidePaint.allCases.filter { $0 != .automatic && $0 != paint }
            let draw = RideRandom.mix(next.seed ^ 0x510e527fade682d1)
            next.paint = choices[Int(draw % UInt64(choices.count))]
        }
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

// Each landmark has one authored mesh. Orientation, placement and paint aren't variants.
enum RideLandmark: CaseIterable, Hashable {
    case rockArch, chalet, lighthouse, sundae, orrery
    case windPump, gondola, sailboat, doughnut, starSpire
    case waterTower, snowman, pagoda, wrappedSweet, crescent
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
        case .alpine: families = [.spruce,.spruce,.mesa,.spruce,.crystal]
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
    var approachGroup: Int { Int((length - 155) / 35) - 1 }

    init(layout: RideLayout) {
        self.layout = layout
        let steps = 1536
        let position = Self.spline(layout, 0)
        let derivative = (Self.spline(layout, 0.001) - Self.spline(layout, -0.001)) / 0.002
        let horizontal = V3(derivative.x, 0, derivative.z)
        // Blend into the line before the banner. Keep it flat well past both the
        // parked eye and its look-ahead target; then blend back into the next lap.
        let points = (0...steps).map { index -> V3 in
            let signedStep = index > steps / 2 ? index - steps : index
            let angle = Float(signedStep) * (2 * .pi / Float(steps))
            let along = angle * simd_length(horizontal)
            let blend = along < 0 ? (-along - 8) / 24 : (along - 44) / 26
            let t = max(0, min(1, blend))
            let w = t * t * t * (10 + t * (-15 + 6 * t))
            let line = position + horizontal * angle
            return line + (Self.spline(layout, angle) - line) * w
        }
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
        let leveling = Float(max(0, min(1, -d / 8)))
        let targetHeight = 1.92 + 1.31 * leveling * leveling * (3 - 2 * leveling)
        let eye = f.position + V3(0,1.92,0)
        var target = look + V3(0,targetHeight,0)
        // On the final approach, frame the cloth above the centered digits.
        // Pitch only; the eye still follows the measured track to the deadline.
        if d > -85 && d < -6 {
            let gate = point(at: RideTiming.bannerDistance) + V3(0,4.05,0)
            let depth = simd_length(SIMD2(gate.x-eye.x, gate.z-eye.z))
            let ahead = simd_length(SIMD2(target.x-eye.x, target.z-eye.z))
            let ceiling = eye.y + ahead * ((gate.y-eye.y) / max(1, depth) - 0.15)
            let blend = simd_smoothstep(Float(0), 1, Float(min((d+85)/40, (-d-6)/11)))
            target.y -= min(5.6, max(0, target.y-ceiling)) * blend
        }
        return WorldCamera(eye: eye, target: target, roll: lean)
    }

    /// Clear an open parking apron in the immediate foreground. Far landscape
    /// stays intact, and the driving rails remain visible through the quiet stop.
    func runoutClearance(at p: V3) -> Float {
        let f = frame(at: 0)
        let delta = p - f.position
        let along = min(49, max(0, simd_dot(delta, f.forward)))
        let nearest = f.position + f.forward * along
        return simd_length(SIMD2(p.x - nearest.x, p.z - nearest.z))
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
    let collapseItems: [CoasterCollapseItem]

    init(look: RideAppearance) {
        self.look=look
        let track=CoasterTrack(layout: look.layout)
        self.track=track
        (self.mesh, self.collapseItems) = Self.compose(track, look)
    }

    static func ground(_ x: Float,_ z: Float,_ style: RideScenery) -> Float {
        let base=sin(x*0.041+z*0.102)*1.33+cos(z*0.084-x*0.051)*1.20+sin((x-z)*0.112)*0.5
        return style == .lanterns ? -0.44 : base*0.72-1.0
    }

    private static let steel=V4(0.24,0.71,0.065,0)
    private static let cliff=V4(0.89,0.0,0.0,2)
    private static let lamp=V4(0.32,0.34,1.36,1)

    enum PropModel: Equatable {
        case scenery(SceneryVariant)
        case landmark(RideLandmark, facing: V3)
    }

    struct Prop: Equatable {
        let id: Int
        let position: V3
        let model: PropModel
        let scale: Float
        let radius: Float
        let color: V4
    }

    // Use the final existing cluster on the bend visible with 11–12 seconds left.
    // Leave the banner approach and straight braking corridor untouched.
    static func clusterDistance(_ group: Int, on course: CoasterTrack, seed: UInt64) -> Double {
        let jitter = Double(RideRandom.unit(seed, group, 105))
        if group == course.approachGroup { return course.length - 116 + 3 * jitter }
        return 60 + Double(group) * 35 + 9 * jitter
    }

    static func placements(on course: CoasterTrack, look: RideAppearance) -> [Prop] {
        let seed = look.seed
        let style = look.scenery
        let palette = style.colors
        let accent = Int(RideRandom.mix(seed ^ 0x53) & 3)
        var props: [Prop] = []
        // Cache a dense corridor once per build, including both levels of the figure eight.
        let samples = (0..<480).map { course.point(at: Double($0) * course.length / 480) }
        var groupsUntilLandmark = 0
        let designs = style.landmarks.prefix(look.landmarkCount)
        var nextIndex = look.approachIndex
        func place(_ id: Int, _ x: Float, _ z: Float, _ scale: Float, clustered: Bool,
                   approach: V3? = nil) {
            var variant = SceneryVariant.curated(style, seed: seed, slot: id)
            if clustered {
                switch style {
                case .sandstone: variant.family = .cactus
                case .alpine: variant.family = .spruce
                case .lanterns: variant.family = .lantern
                case .candy: variant.family = .confection
                case .crystal: variant.family = .crystal
                }
                variant.silhouette = 5 + variant.silhouette % 3
            }
            let radius: Float = (variant.family == .mesa ? 6.0 : 3.2) * scale
            let p = V3(x, ground(x, z, style), z)
            guard course.runoutClearance(at: p) > 22 + radius else { return }
            func overlaps(_ q: V3, _ distance: Float) -> Bool {
                let dx = x - q.x, dz = z - q.z
                return dx * dx + dz * dz < distance * distance
            }
            // Leave room for the camera's look-ahead on curves and the last approach.
            guard !samples.contains(where: { overlaps($0, radius + 8) }),
                  !props.contains(where: { overlaps($0.position, radius + $0.radius + 0.8) }) else { return }
            let index = clustered ? (accent + id / 3) % 4 : Int(RideRandom.mix(seed &+ UInt64(id)) & 3)
            var model = PropModel.scenery(variant)
            // The approach cluster is placed first. Only accepted main positions
            // advance the sequence so a rejected bend cannot consume a design.
            if let approach {
                if groupsUntilLandmark == 0 {
                    let facing = simd_normalize(V3(approach.x - x, 0, approach.z - z))
                    model = .landmark(designs[nextIndex], facing: facing)
                    nextIndex = (nextIndex + 1) % designs.count
                    if id != course.approachGroup * 3 {
                        groupsUntilLandmark = 1 + Int(RideRandom.mix(seed &+ UInt64(id) &+ 0xA93) % 3)
                    }
                } else {
                    groupsUntilLandmark -= 1
                }
            }
            props.append(Prop(id: id, position: p, model: model, scale: scale,
                              radius: radius, color: palette[index]))
        }
        // Reserve the visible side of the last bend before placing other clusters.
        // Ridge Runner banks the opposite way. Raise the silhouette on high tracks.
        let firstSide: Float = seed & 1 == 0 ? 1 : -1
        for group in [course.approachGroup] + Array(0..<course.approachGroup) {
            let side: Float
            let scale: Float
            let size = RideRandom.unit(seed, group, 106)
            if group == course.approachGroup {
                side = course.layout == .ridgeRunner ? -1 : 1
                scale = (course.layout == .cloudFigureEight ? 4.25 : 3.65) + size * 0.3
            } else {
                side = group.isMultiple(of: 2) ? firstSide : -firstSide
                scale = 2.5 + size * 1.4
            }
            let d = clusterDistance(group, on: course, seed: seed)
            let f = course.frame(at: d)
            let center = f.position + f.right * side * (12 + 3.2 * scale)
            place(group * 3, center.x, center.z, scale, clustered: true,
                  approach: course.point(at: d - 32))
            for i in 1...2 {
                let q = center + f.forward * (i == 1 ? -16 : 16) + f.right * side * 8
                place(group * 3 + i, q.x, q.z, scale * 0.46, clustered: true)
            }
        }
        // Lower-density background shapes fill gaps without swallowing the clusters.
        for i in 100..<790 {
            let angle = RideRandom.unit(seed, i, 19) * 2 * .pi
            let r = 11 + sqrt(RideRandom.unit(seed, i, 72)) * 208
            let scale = (0.62 + RideRandom.unit(seed, i, 81) * 2) * (r > 125 ? 1.5 : 1)
            place(i, cos(angle)*r, sin(angle)*r, scale, clustered: false)
        }
        return props
    }

    private static func compose(_ course: CoasterTrack,_ look: RideAppearance) -> (WorldMesh, [CoasterCollapseItem]) {
        var m=WorldMesh()
        var pieces: [CoasterCollapseItem] = []
        func collect(_ mesh: WorldMesh, from start: (indices: Int, vertices: Int), id: Int, kind: CoasterCollapseItem.Kind) {
            guard start.indices < mesh.indices.count, start.vertices < mesh.vertices.count else { return }
            var lower = V3(repeating: .greatestFiniteMagnitude)
            var upper = -lower
            for vertex in mesh.vertices[start.vertices...] {
                let p = V3(vertex.position.x, vertex.position.y, vertex.position.z)
                // The existing emissive geometry bobs. Use its full motion envelope.
                let sway = vertex.surface.w > 4.5 && vertex.surface.w < 5.5 ? V3(0.71, 0.40, 0.41) : .zero
                lower = simd_min(lower, p-sway)
                upper = simd_max(upper, p+sway)
            }
            pieces.append(.init(id: id, kind: kind, indices: start.indices..<mesh.indices.count,
                                lower: lower, upper: upper))
        }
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
        for prop in placements(on: course, look: look) {
            let start = (m.indices.count, m.vertices.count)
            switch prop.model {
            case .scenery(let variant):
                scenery(&m, variant, prop.position, prop.scale, prop.color, glow)
            case .landmark(let design, let facing):
                landmark(&m, design, at: prop.position, scale: prop.scale, facing: facing,
                         tint: prop.color, glow: glow)
            }
            collect(m, from: start, id: prop.id, kind: .scenery)
        }
        let count=max(350,Int(length/1.19))
        // Join about 12 contiguous ties and both rails per falling section.
        let railsPerPiece = 12
        var railStart = (m.indices.count, m.vertices.count)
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
            if (i+1).isMultiple(of: railsPerPiece) || i+1 == count {
                collect(m, from: railStart, id: 1_000+i/railsPerPiece, kind: .rail)
                railStart = (m.indices.count, m.vertices.count)
            }
        }
        let supports = Int(length/7.3)
        for i in 0..<supports {
            let start = (m.indices.count, m.vertices.count)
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
            collect(m, from: start, id: 2_000+i, kind: .support)
        }
        for i in 1..<19 {
            let start = (m.indices.count, m.vertices.count)
            let d=Double(i)*length/19
            let f=course.frame(at:d)
            guard d >= 58, length - d > 85, course.runoutClearance(at: f.position) > 15 else { continue }
            let radius: Float=3.5+RideRandom.unit(seed,i,601)*1.35
            let c=look.scenery.colors[(i/3 + Int(seed & 3))%4]
            for side: Float in [-1, 1] {
                let end = f.position + f.right * radius * side
                let foot = end - f.up * 0.38
                m.tube(end + f.up * 0.95, foot, 0.19, c, steel, sides: 7)
                m.tube(foot, f.position - f.up * 0.23, 0.16, dark, steel, sides: 7)
            }
            for j in 0..<15 {
                let a=Float(j)*Float.pi/15,b=Float(j+1)*Float.pi/15
                let x=f.position+f.right*cos(a)*radius+f.up*(0.95+sin(a)*radius)
                let y=f.position+f.right*cos(b)*radius+f.up*(0.95+sin(b)*radius)
                m.tube(x,y,0.19,c,steel,sides:7)
                m.tube(x-f.forward*0.15,y-f.forward*0.15,0.055,glow,lamp,sides:6)
            }
            collect(m, from: start, id: 3_000+i, kind: .arch)
        }
        let stationStart = (m.indices.count, m.vertices.count)
        station(&m, course, tint, glow)
        collect(m, from: stationStart, id: 4_000, kind: .station)
        return (m,pieces)
    }

    private static func station(_ m: inout WorldMesh,_ course: CoasterTrack,_ tint: V4,_ glow: V4) {
        let f=course.frame(at: RideTiming.bannerDistance)
        let light=V4(0.26,0.29,1.59,1), width: Float=6.2
        for side: Float in [-1,1] {
            let base=f.position+f.right*width*side
            m.tube(base-V3(0,6,0),base+V3(0,7.8,0),0.43,tint,steel,sides:10)
            m.tube(base-V3(0,6,0),f.position-f.up*0.4,0.28,tint,steel,sides:8)
            m.tube(base-f.up*0.4,f.position-f.up*0.4,0.26,tint,steel,sides:8)
            m.tube(base-f.forward*0.39,base-f.forward*0.39+V3(0,7.9,0),0.064,glow,light,sides:6)
            m.gem(base+V3(0,7.97,0),V3(0.47,0.62,0.47),glow,light,sides:8)
        }
        let top=f.position+V3(0,6.9,0)
        let bottom=f.position+V3(0,4.05,0)
        let x=f.right*width
        let pts=[top-x,top+x,bottom+x,bottom-x]
        m.banner(pts, color: tint)
        for p in [top,bottom] { m.tube(p-x,p+x,0.13,glow,steel,sides:7) }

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


/// Independently movable geometry spans. Terrain precedes them in the same GPU buffers.
struct CoasterCollapseItem {
    enum Kind: Hashable { case scenery, rail, support, arch, station }
    let id: Int
    let kind: Kind
    let indices: Range<Int>
    let lower: V3
    let upper: V3

    func intersectsFrustum(_ matrix: simd_float4x4) -> Bool {
        // Test all AABB corners against each Metal clip half-space. Reject only
        // if the entire box is outside one plane; keep partly visible pieces.
        var outcode = 0b11_1111
        for x in [lower.x, upper.x] {
            for y in [lower.y, upper.y] {
                for z in [lower.z, upper.z] {
                    let p = matrix * V4(x,y,z,1)
                    var code = 0
                    if p.x < -p.w { code |= 1 }
                    if p.x >  p.w { code |= 2 }
                    if p.y < -p.w { code |= 4 }
                    if p.y >  p.w { code |= 8 }
                    if p.z < 0    { code |= 16 }
                    if p.z > p.w  { code |= 32 }
                    outcode &= code
                    if outcode == 0 { return true }
                }
            }
        }
        return false
    }
}

struct CoasterCollapsePlan {
    static let parkedHold: Double = 10
    static let spacing: Double = 0.15
    static var startsAfterZero: Double { RideTiming.brakeSeconds + parkedHold }

    struct Drop {
        let item: CoasterCollapseItem
        let begins: Double
        let duration: Double
        let distance: Float
        var ends: Double { begins + duration }

        func displacement(at age: Double) -> Float {
            let t = Float(min(1, max(0, (age-begins)/duration)))
            return -distance * pow(t, 1.5)
        }
    }

    let meshOrdered: [Drop]
    let completesAt: Double

    init(items: [CoasterCollapseItem], camera: simd_float4x4, seed: UInt64, scenery: RideScenery) {
        let visible = items.filter { $0.intersectsFrustum(camera) }.sorted { lhs, rhs in
            let a = RideRandom.mix(seed &+ UInt64(lhs.id) &* 0x9e3779b97f4a7c15)
            let b = RideRandom.mix(seed &+ UInt64(rhs.id) &* 0x9e3779b97f4a7c15)
            return a == b ? lhs.id < rhs.id : a < b
        }
        // Terrain is never translated. Finish with every translated top below
        // the lowest possible terrain, including undulating ground and authored sway.
        let belowGround: Float = scenery == .lanterns ? -1.1 : -3.9
        let drops = visible.enumerated().map { index, item in
            Drop(item: item, begins: Self.startsAfterZero + Double(index)*Self.spacing,
                 duration: 1 + 3*Double(RideRandom.unit(seed, item.id, 0xCC01)),
                 distance: max(0.5,item.upper.y-belowGround))
        }
        completesAt = drops.map(\.ends).max() ?? Self.startsAfterZero
        meshOrdered = drops.sorted { $0.item.indices.lowerBound < $1.item.indices.lowerBound }
    }
}


/// Once per live deadline; reschedules (including pause/resume) invalidate queued UI delivery.
struct CoasterCollapseDelivery {
    private var deadline: Date?
    private var generation = 0
    private var delivered = false

    mutating func update(deadline: Date?) {
        guard deadline != self.deadline else { return }
        self.deadline = deadline
        generation += 1
        delivered = false
    }

    mutating func finish(paused: Bool, skipOutro: Bool) -> Int? {
        guard deadline != nil, !paused, !skipOutro, !delivered else { return nil }
        delivered = true
        return generation
    }

    func isCurrent(_ token: Int) -> Bool { generation == token }
}

extension CoasterWorld {
    // All designs fit the same 3.2-unit horizontal clearance envelope as the
    // cluster centers they replace. Foundations extend below sloping terrain.
    static func landmark(_ mesh: inout WorldMesh, _ design: RideLandmark, at origin: V3,
                         scale: Float, facing: V3, tint: V4, glow: V4) {
        let up = V3(0, 1, 0) * scale
        let right = simd_cross(up, facing)
        let front = facing * scale
        let dark = V4(0.13, 0.085, 0.09, 1)
        let cream = V4(0.98, 0.90, 0.73, 1)
        let red = V4(0.84, 0.09, 0.06, 1)
        let matte = V4(0.78, 0.03, 0, 0)
        let gold = V4(0.97, 0.57, 0.14, 1)
        func point(_ x: Float, _ y: Float, _ z: Float = 0) -> V3 {
            origin + right * x + up * y + front * z
        }
        // A profile revolved about the vertical axis. Adjacent bands share a rim.
        func band(_ base: Float, _ lower: Float, _ top: Float, _ upper: Float,
                  _ color: V4, _ surface: V4, sides: Int = 10) {
            func spoke(_ i: Int) -> V3 {
                let a = Float(i % sides) * 2 * Float.pi / Float(sides)
                return right * cos(a) + front * sin(a)
            }
            let a = point(0, base), b = point(0, top)
            for i in 0..<sides {
                let u = spoke(i), v = spoke(i + 1)
                mesh.quad(a + u * lower, b + u * upper, b + v * upper, a + v * lower, color, surface)
            }
        }
        switch design {
        case .rockArch:
            let sandstone = V4(0.81, 0.31, 0.13, 1)
            for side: Float in [-1, 1] {
                mesh.block(point(side * 1.98, 1.25), right * 0.85, up * 1.85, front * 1.04, sandstone, cliff)
                mesh.block(point(side * 2, 3.36), right * 0.64, up * 0.86, front * 0.87, sandstone, cliff)
                mesh.block(point(side * 2, 2.86), right * 0.92, up * 0.17, front * 1.09, gold, cliff)
            }
            // Keystone and shoulders form a continuous opening between the piers.
            for i in 0..<9 {
                let angle = (Float(i) + 0.5) * Float.pi / 9
                let radial = right * cos(angle) + up * sin(angle)
                let tangent = up * cos(angle) - right * sin(angle)
                let center = point(0, 4) + radial * 2
                mesh.block(center, tangent * 0.49, radial * (i == 4 ? 0.86 : 0.6),
                           front * (i == 4 ? 1.05 : 0.91), i == 4 ? gold : sandstone, cliff)
            }

        case .chalet:
            let wood = V4(0.45, 0.17, 0.07, 1)
            let snow = V4(0.93, 0.97, 1, 1)
            mesh.block(point(0, 0.58), right * 2, up * 1.1, front * 1.54, dark, cliff)
            mesh.block(point(0, 2.85), right * 1.91, up * 1.28, front * 1.45, wood, matte)
            for sign: Float in [-1, 1] {
                let z = sign * 1.45
                mesh.triangle(point(-1.91 * sign, 4.1, z), point(1.91 * sign, 4.1, z),
                              point(0, 6.21, z), wood, matte)
                let slope = right * sign - up * 1.08
                let normal = right * (1.08 * sign) + up
                mesh.block(point(0, 6.2) + slope * 1.1, slope * 1.15, normal * 0.13,
                           front * 1.86, snow, matte)
                for x: Float in [-1.14, 0, 1.14] {
                    mesh.block(point(x, 3, sign * 1.46), right * 0.33, up * 0.51, front * 0.04, glow, lamp)
                    mesh.block(point(x, 3, sign * 1.51), right * 0.04, up * 0.52, front * 0.03, dark, matte)
                }
                mesh.block(point(0, 2.26, sign * 1.55), right * 2.07, up * 0.09, front * 0.27, dark, matte)
                mesh.gem(point(0, 4.87, sign * 1.46), V3(repeating: 0.36 * scale), glow, lamp)
            }
            mesh.block(point(-1.1, 5.64, -0.4), right * 0.28, up * 1.02, front * 0.31, dark, cliff)
            mesh.block(point(-1.1, 6.68, -0.4), right * 0.36, up * 0.12, front * 0.39, snow, matte)

        case .lighthouse:
            band(-0.28, 1.84, 0.76, 1.62, dark, cliff)
            band(0.76, 1.62, 2.5, 1.36, cream, matte)
            band(2.5, 1.36, 4.1, 1.12, red, matte)
            band(4.1, 1.12, 5.9, 0.87, cream, matte)
            band(5.9, 0.87, 6.18, 1.47, dark, steel)
            band(6.18, 1.47, 6.21, 0.8, dark, steel)
            band(6.21, 0.8, 7.39, 0.8, glow, lamp)
            for i in 0..<6 {
                let a = Float(i) * Float.pi / 3
                let foot = point(0.84 * cos(a), 6.2, 0.84 * sin(a))
                mesh.tube(foot, foot + up * 1.2, scale * 0.065, dark, steel, sides: 5)
            }
            band(7.39, 1.2, 8.32, 0, red, matte)
            mesh.gem(point(0, 8.33), V3(repeating: 0.2 * scale), gold, steel)
            mesh.block(point(0, 4.85, 1.02), right * 0.19, up * 0.35, front * 0.05, glow, lamp)

        case .sundae:
            band(-0.42, 0.34, 3.82, 1.45, V4(0.83, 0.41, 0.13, 1), matte)
            band(3.82, 1.45, 4.07, 1.54, gold, matte)
            band(4.07, 1.54, 4.79, 1.85, tint, matte)
            band(4.79, 1.85, 5.58, 1.52, tint, matte)
            band(5.58, 1.52, 5.92, 1.06, tint, matte)
            band(5.92, 1.06, 6.31, 1.17, cream, matte)
            band(6.31, 1.17, 6.95, 0, cream, matte)
            for i in 0..<9 {
                let a = Float(i) * 2 * Float.pi / 9
                let drip = point(1.54 * cos(a), 4.35, 1.54 * sin(a))
                mesh.gem(drip, V3(0.44, i.isMultiple(of: 2) ? 0.84 : 0.52, 0.44) * scale, tint, matte)
            }
            mesh.gem(point(0, 7.08), V3(repeating: 0.49 * scale), red, matte, sides: 9)
            mesh.tube(point(0, 7.45), point(0.32, 8.02), 0.066 * scale, dark, matte, sides: 5)
            mesh.tube(point(-0.8, 5.24), point(-2.11, 7.52), scale * 0.22, gold, matte)

        case .orrery:
            band(-0.42, 1.42, 0.68, 0.92, tint, steel)
            band(0.68, 0.92, 3.1, 0.3, tint, steel)
            let core = point(0, 5.36)
            mesh.tube(point(0, 2.98), core, 0.13 * scale, gold, steel)
            mesh.gem(core, V3(0.91, 1.48, 0.91) * scale, glow, lamp, sides: 6)
            for tilt: Float in [-1, 1] {
                let axis = (right * 0.75 + up * (0.66 * tilt)) * 2.43
                let slant = up * 0.75 - right * (0.66 * tilt)
                let pole = slant * 1.1 + front * (2.16 * tilt)
                var last = core + axis
                for i in 1...24 {
                    let a = Float(i) * Float.pi / 12
                    let next = core + axis * cos(a) + pole * sin(a)
                    mesh.tube(last, next, 0.085 * scale, tilt > 0 ? gold : tint, steel, sides: 5)
                    if i == 3 || i == 16 {
                        mesh.gem(next, V3(repeating: 0.32 * scale), glow, lamp)
                    }
                    last = next
                }
            }

        case .windPump:
            // Splayed trestle with cross braces and a broad, stationary fan.
            let timber = V4(0.45, 0.19, 0.07, 1)
            for sign: Float in [-1, 1] {
                for depth: Float in [-1, 1] {
                    let base = point(1.35 * sign, -0.55, depth * 0.94)
                    let top = point(0.33 * sign, 5.9, depth * 0.31)
                    mesh.tube(base, top, scale * 0.15, timber, matte, sides: 6)
                }
                mesh.tube(point(1.18 * sign, 0.51, 0.84), point(-0.67 * sign, 3.8, 0.52),
                          0.09 * scale, dark, steel, sides: 5)
            }
            mesh.block(point(0, 5.85), right * 0.59, up * 0.37, front * 0.87, red, steel)
            let hub = point(0, 5.85, 1.04)
            for i in 0..<12 {
                let a = Float(i) * Float.pi / 6
                let radial = right * cos(a) + up * sin(a)
                let tangent = up * cos(a) - right * sin(a)
                mesh.tube(hub, hub + radial * 1.3, 0.056 * scale, dark, steel, sides: 5)
                let root = hub + radial * 1.08
                let tip = hub + radial * 2.55
                mesh.quad(root - tangent * 0.15, tip - tangent * 0.46,
                          tip + tangent * 0.46 + front * 0.17, root + tangent * 0.15,
                          i.isMultiple(of: 3) ? red : cream, matte)
            }
            mesh.gem(hub, V3(repeating: 0.48 * scale), gold, steel, sides: 10)

        case .gondola:
            // A lift station with one enclosed red cabin hung from the overhead arm.
            let glass = V4(0.12, 0.44, 0.58, 1)
            mesh.block(point(-1.95, 0.14), right * 0.71, up * 0.64, front * 0.8, dark, cliff)
            mesh.block(point(-1.95, 4), right * 0.29, up * 3.58, front * 0.36, dark, steel)
            mesh.block(point(-0.24, 7.48), right * 2.31, up * 0.24, front * 0.56, dark, steel)
            mesh.tube(point(-1.95, 5.95), point(-0.51, 7.44), 0.16 * scale, gold, steel)
            mesh.tube(point(0.56, 6.01), point(0.56, 7.46), 0.16 * scale, dark, steel)
            let center = point(0.56, 4.53)
            mesh.block(center, right * 1.73, up * 1.47, front * 1.14, red, matte)
            mesh.block(center + up * 1.53, right * 1.86, up * 0.13, front * 1.26, cream, matte)
            mesh.block(center - up * 1.42, right * 1.49, up * 0.23, front * 1.08, dark, steel)
            for sign: Float in [-1, 1] {
                mesh.block(center + right * (1.74 * sign) + up * 0.37, right * 0.034,
                           up * 0.78, front * 0.94, glass, steel)
                for pane: Float in [-1, 0, 1] {
                    let window = center + right * (1.06 * pane) + front * (1.15 * sign)
                    mesh.block(window + up * 0.37, right * 0.46, up * 0.78, front * 0.036, glass, steel)
                }
                mesh.block(center - up * 0.66 + front * (1.15 * sign), right * 1.72,
                           up * 0.086, front * 0.035, cream, matte)
            }

        case .sailboat:
            // A keel sunk into the lagoon, two asymmetric sails and a mast lantern.
            let hull = V4(0.39, 0.12, 0.055, 1)
            let teal = V4(0.08, 0.71, 0.64, 1)
            for sign: Float in [-1, 1] {
                let port = point(-2.94, 1.19)
                let bow = point(2.94, 1.19)
                let stern = point(-1.96, -0.37)
                let keel = point(1.96, -0.37)
                let a = point(-1.64, 1.19, sign * 1.07)
                let b = point(1.64, 1.19, sign * 1.07)
                mesh.triangle(port, stern, a, hull, matte)
                mesh.quad(stern, keel, b, a, hull, matte)
                mesh.triangle(keel, bow, b, hull, matte)
                mesh.quad(port, a, b, bow, cream, matte)
                mesh.tube(a, b, 0.08 * scale, gold, steel)
            }
            mesh.tube(point(-0.44, 1.1), point(-0.44, 8.04), 0.09 * scale, gold, steel)
            let head = point(-0.44, 7.64), tack = point(-0.44, 1.86)
            let clew = point(2.65, 1.86)
            let belly = point(0.51, 3.81, 0.69)
            mesh.triangle(tack, clew, belly, cream, matte)
            mesh.triangle(clew, head, belly, cream, matte)
            mesh.triangle(head, tack, belly, cream, matte)
            mesh.triangle(point(-2.66, 1.78), tack, point(-0.44, 6.19), teal, matte)
            mesh.triangle(point(-0.44, 7.52), point(-0.44, 8.04), point(-1.82, 7.78), red, matte)
            mesh.gem(point(-0.44, 8.13), V3(repeating: 0.26 * scale), glow, lamp)

        case .doughnut:
            // A real open torus with icing on the front and inset candy sprinkles.
            band(-0.44, 1.35, 0.73, 1.06, gold, matte)
            band(0.73, 1.06, 2.97, 0.36, cream, matte)
            let center = point(0, 5.16)
            let icing = V4(1, 0.22, 0.53, 1)
            func ring(_ i: Int, _ j: Int) -> V3 {
                let a = Float(i % 24) * Float.pi / 12
                let b = Float(j % 10) * Float.pi / 5
                let radial = right * cos(a) + up * sin(a)
                let radius: Float = 1.83 + cos(b) * 0.92
                let relief: Float = 0.92 * sin(b)
                return center + radial * radius + front * relief
            }
            for i in 0..<24 {
                for j in 0..<10 {
                    mesh.quad(ring(i, j), ring(i+1, j), ring(i+1, j+1), ring(i, j+1),
                              j < 5 ? icing : gold, matte)
                }
                let a = Float(i) * Float.pi / 12
                let r: Float = i.isMultiple(of: 2) ? 1.61 : 2.05
                let radial = right * cos(a) + up * sin(a)
                let sprinkle = center + radial * r + front * 0.92
                let direction = right * cos(3 * a) + up * sin(3 * a)
                mesh.tube(sprinkle - direction * 0.17, sprinkle + direction * 0.17,
                          0.071 * scale, i.isMultiple(of: 3) ? cream : tint, matte, sides: 5)
            }

        case .starSpire:
            // A two-sided faceted star on a stepped prism, flanked by crystal shards.
            band(-0.55, 1.56, 0.76, 1.08, tint, steel, sides: 6)
            band(0.76, 1.08, 3.21, 0.46, tint, steel, sides: 6)
            band(3.21, 0.46, 4.62, 0.23, gold, steel, sides: 6)
            for sign: Float in [-1, 1] {
                mesh.gem(point(sign * 1.27, 1.51), V3(0.68, 2.14, 0.73) * scale, tint, steel, sides: 5)
                mesh.gem(point(sign * 1.97, 0.97), V3(0.41, 1.28, 0.56) * scale, glow, steel, sides: 5)
            }
            let center = point(0, 5.62)
            func ray(_ i: Int) -> V3 {
                let a = Float(i % 10) * Float.pi / 5
                let r: Float = i.isMultiple(of: 2) ? 2.85 : 1.26
                return center + (up * cos(a) - right * sin(a)) * r
            }
            for i in 0..<10 {
                let a = ray(i), b = ray(i+1)
                mesh.triangle(a, b, center + front * 0.94, i.isMultiple(of: 2) ? glow : cream, lamp)
                mesh.triangle(b, a, center - front * 0.94, tint, steel)
            }

        case .waterTower:
            // Timber trestle, hooped reservoir, overhanging roof and a front ladder.
            let wood = V4(0.58, 0.24, 0.085, 1)
            for side: Float in [-1, 1] {
                for depth: Float in [-1, 1] {
                    mesh.tube(point(1.46 * side, -0.53, 1.44 * depth),
                              point(1.1 * side, 4.1, 1.1 * depth), 0.16 * scale, wood, matte)
                }
                mesh.tube(point(-1.38, 0.38, 1.37 * side), point(1.13, 3.93, 1.12 * side),
                          0.1 * scale, dark, steel)
                mesh.tube(point(1.38, 0.38, 1.37 * side), point(-1.13, 3.93, 1.12 * side),
                          0.1 * scale, dark, steel)
                mesh.tube(point(side * 0.38, 0, 1.63), point(side * 0.38, 4.45, 1.93),
                          0.07 * scale, gold, steel)
            }
            for i in 1...9 {
                let y = Float(i) * 0.46, z = 1.63 + y * 0.067
                mesh.tube(point(-0.38, y, z), point(0.38, y, z), 0.058 * scale, gold, steel)
            }
            mesh.block(point(0, 4), right * 2.02, up * 0.16, front * 2.02, dark, matte)
            band(4.16, 1.68, 7.07, 1.91, wood, matte)
            for y: Float in [4.38, 5.62, 6.83] {
                let radius = 1.72 + (y - 4.16) * 0.08
                band(y, radius, y + 0.15, radius, dark, steel)
            }
            band(7.04, 1.89, 7.06, 2.39, dark, matte)
            band(7.06, 2.39, 8.31, 0, red, matte)

        case .snowman:
            let snow = V4(0.92, 0.97, 1, 1)
            func snowball(_ y: Float, _ r: Float) {
                for j in 0..<6 {
                    let a = Float(j - 3) * Float.pi / 6
                    let b = a + Float.pi / 6
                    band(y + r * sin(a), r * cos(a), y + r * sin(b), r * cos(b), snow, matte)
                }
            }
            snowball(1.19, 1.82)
            snowball(3.55, 1.37)
            snowball(5.56, 1.12)
            for side: Float in [-1, 1] {
                mesh.tube(point(side, 3.73), point(side * 2.84, 4.94), 0.095 * scale, dark, matte)
                mesh.tube(point(side * 2.28, 4.56), point(side * 2.29, 5.22), 0.061 * scale, dark, matte)
                mesh.gem(point(side * 0.38, 5.82, 0.99), V3(repeating: 0.13 * scale), dark, matte)
            }
            band(4.46, 1.09, 4.88, 1.04, red, matte)
            mesh.block(point(-0.65, 4.05, 1.13), right * 0.23, up * 0.69, front * 0.09, red, matte)
            mesh.tube(point(0, 5.51, 0.97), point(0.39, 5.42, 1.79), 0.15 * scale, gold, matte)
            band(6.33, 1.36, 6.46, 0.93, dark, matte)
            band(6.46, 0.93, 6.77, 0.93, red, matte)
            band(6.77, 0.93, 7.68, 0.93, dark, matte)
            band(7.68, 0.93, 7.69, 0, dark, matte)

        case .pagoda:
            // Three progressively smaller lantern rooms with upturned eaves.
            let roof = V4(0.055, 0.29, 0.29, 1)
            band(-0.43, 1.95, 0.74, 1.79, dark, cliff)
            for tier in 0..<3 {
                let y = 0.7 + 2.13 * Float(tier)
                let width = 2.08 - 0.33 * Float(tier)
                let room = width * 0.53
                mesh.block(point(0, y + 0.79), right * room, up * 0.86, front * room, glow, lamp)
                for x: Float in [-1, 1] {
                    for z: Float in [-1, 1] {
                        mesh.block(point(x * room, y + 0.81, z * room), right * 0.11, up * 0.95,
                                   front * 0.11, red, matte)
                    }
                }
                let peak = point(0, y + 2.65)
                for i in 0..<4 {
                    let a = Float(i) * Float.pi / 2
                    let along = right * cos(a) + front * sin(a)
                    let across = front * cos(a) - right * sin(a)
                    let eave = point(0, y + 1.78) + along * width
                    let middle = eave - up * 0.36
                    let left = eave - across * width, rightEdge = eave + across * width
                    mesh.triangle(left, peak, middle, roof, matte)
                    mesh.triangle(middle, peak, rightEdge, roof, matte)
                    mesh.tube(left, middle, scale * 0.065, gold, steel)
                    mesh.tube(middle, rightEdge, scale * 0.065, gold, steel)
                }
            }
            mesh.gem(point(0, 7.84), V3(0.29, 0.57, 0.29) * scale, gold, steel)

        case .wrappedSweet:
            // Opposing pleated foil fans on a vertically wrapped hard candy.
            band(-0.46, 1.34, 0.52, 1.14, cream, matte)
            band(0.52, 1.14, 1.19, 0.46, red, matte)
            let center = point(0, 4.58)
            for side: Float in [-1, 1] {
                let knot = center + up * (1.89 * side)
                mesh.gem(knot, V3(0.52, 0.47, 0.52) * scale, gold, steel)
                func pleat(_ i: Int) -> V3 {
                    let a = Float(i % 16) * Float.pi / 8
                    let radius: Float = i.isMultiple(of: 2) ? 1.63 : 1.12
                    let spread = right * cos(a) + front * (0.58 * sin(a))
                    return center + up * (3.53 * side) + spread * radius
                }
                let end = center + up * (3.53 * side)
                for i in 0..<16 {
                    mesh.triangle(knot, pleat(i), pleat(i+1), i.isMultiple(of: 2) ? tint : cream, matte)
                    mesh.triangle(end, pleat(i+1), pleat(i), tint, matte)
                }
            }
            band(2.69, 0.34, 3.66, 1.92, tint, matte)
            band(3.66, 1.92, 4.26, 2.13, cream, matte)
            band(4.26, 2.13, 4.9, 2.13, red, matte)
            band(4.9, 2.13, 5.5, 1.92, cream, matte)
            band(5.5, 1.92, 6.47, 0.34, tint, matte)

        case .crescent:
            // Extruded crescent with a hanging jewel suspended from its upper tip.
            band(-0.44, 1.28, 1.3, 0.75, tint, steel, sides: 6)
            band(1.3, 0.75, 2.99, 0.3, gold, steel, sides: 6)
            let center = point(0, 5.29)
            func rim(_ i: Int) -> (outer: V3, inner: V3) {
                let t = Float(i) / 24
                let a = (0.28 + 1.44 * t) * Float.pi
                let outer = center + (right * cos(a) + up * sin(a)) * 2.72
                return (outer, outer + right * (1.55 * sin(t * Float.pi)))
            }
            let depth = front * 0.36
            for i in 0..<24 {
                let a = rim(i), b = rim(i+1)
                mesh.quad(a.outer + depth, b.outer + depth, b.inner + depth, a.inner + depth, glow, lamp)
                mesh.quad(a.inner - depth, b.inner - depth, b.outer - depth, a.outer - depth, tint, steel)
                mesh.quad(a.outer - depth, b.outer - depth, b.outer + depth, a.outer + depth, gold, steel)
                mesh.quad(a.inner + depth, b.inner + depth, b.inner - depth, a.inner - depth, gold, steel)
            }
            let tip = rim(0).outer
            mesh.tube(tip, tip - up * 1.27, 0.052 * scale, gold, steel)
            mesh.gem(tip - up * 1.99, V3(0.71, 1.11, 0.71) * scale, tint, steel, sides: 6)
        }
    }
}
