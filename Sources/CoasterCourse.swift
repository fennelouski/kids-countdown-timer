import Foundation
import simd

enum RideLayout: String, CaseIterable, Codable, Identifiable {
    case canyonBend, ridgeRunner, cloudFigureEight, islandRings
    var id: Self { self }
    var title: String {
        switch self {
        case .canyonBend: tr("Canyon Bend")
        case .ridgeRunner: tr("Ridge Runner")
        case .cloudFigureEight: tr("Cloud Figure Eight")
        case .islandRings: tr("Island Rings")
        }
    }
}

enum RideScenery: String, CaseIterable, Codable, Identifiable {
    case sandstone, alpine, lanterns, candy, crystal
    var id: Self { self }
    var title: String {
        switch self {
        case .sandstone: tr("Sandstone Sunset")
        case .alpine: tr("Alpine Morning")
        case .lanterns: tr("Lantern Lagoon")
        case .candy: tr("Candy Dunes")
        case .crystal: tr("Crystal Night")
        }
    }
    // Stable order within each saved landmark version. Append new designs only.
    var landmarks: [RideLandmark] {
        switch self {
        case .sandstone: [.rockArch, .windPump, .waterTower, .balloon]
        case .alpine: [.chalet, .gondola, .snowman, .crossedSkis]
        case .lanterns: [.lighthouse, .sailboat, .pagoda, .lanternGate]
        case .candy: [.sundae, .doughnut, .wrappedSweet, .birthdayCake]
        case .crystal: [.orrery, .starSpire, .crescent, .hourglass]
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
    var hasDaylightClouds: Bool {
        switch self {
        case .sandstone, .alpine, .candy: true
        case .lanterns, .crystal: false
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
        case .automatic: tr("Match the scenery")
        case .amber: tr("Amber")
        case .mint: tr("Mint")
        case .raspberry: tr("Raspberry")
        case .icyBlue: tr("Icy Blue")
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

enum RideTexture: String, CaseIterable {
    case original, frost, glaze, wood, alloy

    var title: String {
        switch self {
        case .original: tr("Original")
        case .frost: tr("Frosted Stone")
        case .glaze: tr("Candy Glaze")
        case .wood: tr("Storybook Wood")
        case .alloy: tr("Neon Alloy")
        }
    }

    // Matches applyRideTexture in CountdownWorld.metal.
    var shaderID: Float {
        switch self {
        case .original: 0
        case .frost: 1
        case .glaze: 2
        case .wood: 3
        case .alloy: 4
        }
    }
}

enum RideSpeed: Int, CaseIterable, Codable {
    case half = 50, relaxed = 75, standard = 100, brisk = 125, fast = 150

    var multiplier: Double { Double(rawValue) / 100 }
    var label: String { multiplier.formatted(.number.precision(.fractionLength(0...2))) + "×" }
}

enum RideInversions: Int, CaseIterable, Codable {
    case off = 0, couple = 2, few = 4, lots = 8
}

struct RideRoll {
    enum Style: Int, CaseIterable { case heartline, corkscrew, hangTime, cutback, verticalLoop }
    let center: Double  // signed, unwrapped station
    let span: Double
    let style: Style
    let direction: Float

    func angle(_ d: Double) -> Float {
        let t = (d - center) / span + 0.5
        guard t > 0, t < 1 else { return 0 }
        func smooth(_ x: Double) -> Double { x*x*(3-2*x) }
        let turns: Double
        switch style {
        case .verticalLoop: return 0 // Pitch comes from the rail path.
        case .heartline, .corkscrew: turns = smooth(t)
        case .hangTime:
            // Dwell upside down through the middle fifth.
            turns = t < 0.5 ? smooth(min(1, t/0.4))/2 : 1 - smooth(min(1, (1-t)/0.4))/2
        case .cutback:
            // Half twist in, then unwind along the opposite bank.
            turns = smooth(2 * min(t, 1-t))/2
        }
        return direction * 2 * .pi * Float(turns)
    }
}

struct RideAppearance: Codable, Equatable, Hashable {
    var layout: RideLayout = .canyonBend
    var scenery: RideScenery = .sandstone
    var christmasVillage: Bool?
    var backdrop: RideBackdrop {
        get { christmasVillage == true && scenery == .alpine ? .christmas : RideBackdrop(rawValue: scenery.rawValue) }
        set {
            christmasVillage = newValue == .christmas ? true : nil
            scenery = RideScenery(rawValue: newValue.rawValue) ?? .alpine
        }
    }
    var paint: RidePaint = .automatic
    var seed: UInt64 = 0
    // Missing preferences on existing timers mean the authored choices are pinned.
    var shuffleScenery: Bool?
    var shufflePaint: Bool?
    // Synthesized Decodable leaves this nil for unversioned records. Only a new
    // run opts into the expanded library. Loading or editing never rewrites a seed.
    private static let currentLandmarkVersion = 3
    var landmarkVersion: Int? = RideAppearance.currentLandmarkVersion
    // Keep unknown IDs intact when an older app edits another field.
    var texturePack: String?
    // Missing in all earlier saves, including rides with four landmarks.
    // Independent of the landmark divisor so a saved approach never changes.
    var quayVersion: Int? = 1
    // Missing on saved rides. Only a fresh ride or explicit reroll upgrades the props.
    static let currentPropVersion = 2
    var propVersion: Int? = RideAppearance.currentPropVersion
    var arcadeVersion: Int? = 1
    static let currentGroveVersion = 2
    var groveVersion: Int? = RideAppearance.currentGroveVersion
    var speedOverride: RideSpeed?
    var speed: RideSpeed {
        get { speedOverride ?? .standard }
        set { speedOverride = newValue == .standard ? nil : newValue }
    }
    var inversions: RideInversions? // nil preserves the original layout-specific rolls
    var texture: RideTexture {
        get { texturePack.flatMap(RideTexture.init(rawValue:)) ?? .original }
        set { texturePack = newValue == .original ? nil : newValue.rawValue }
    }
    var railTint: V4 { paint.tint ?? scenery.rails }

    static func legacy(id: UUID) -> Self {
        // Older saved timers get a repeatable first look, not a new random draw on each open.
        let bytes = withUnsafeBytes(of: id.uuid) { Array($0) }
        let seeded = bytes.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return Self(seed: seeded, landmarkVersion: nil, quayVersion: nil, propVersion: nil, arcadeVersion: nil, groveVersion: nil)
    }

    var landmarkCount: Int {
        // Keep each version's divisor fixed when adding future designs.
        switch landmarkVersion {
        case 3: 4
        case 2: 3
        default: 2
        }
    }
    var approachIndex: Int {
        // Modulo two reads exactly bit eight, the original pair selector.
        Int((seed >> 8) % UInt64(landmarkCount))
    }
    var approachLandmark: RideLandmark { scenery.landmarks[approachIndex] }

    // Wide silhouettes share the same approach station for their viewing angle.
    var usesWideApproach: Bool {
        if approachIndex == 3 { return true }
        guard propVersion == 2 else { return false }
        switch approachLandmark {
        case .rockArch, .chalet, .lighthouse, .sundae, .orrery, .gondola: return true
        default: return false
        }
    }

    func rerolled() -> Self {
        var next = self
        next.landmarkVersion = Self.currentLandmarkVersion
        next.quayVersion = 1
        next.arcadeVersion = 1
        next.groveVersion = Self.currentGroveVersion
        next.propVersion = Self.currentPropVersion
        next.seed = RideRandom.mix(seed &+ 0x9e3779b97f4a7c15)
        // Advance the featured silhouette while preserving the mixed low byte
        // used for track side, world and paint. Wraparound takes at most three steps.
        let wanted = (approachIndex + 1) % next.landmarkCount
        while next.approachIndex != wanted { next.seed &+= 1 << 8 }
        if shuffleScenery == true {
            next.christmasVillage = nil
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
    case balloon, crossedSkis, lanternGate, birthdayCake, hourglass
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
    static let bannerBottom: Float = 13.5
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

    // Integrate the pace backwards from zero so seeking or pausing needs no
    // accumulated frame time. Faster rides ease to normal over the approach.
    func distance(at pace: RideSpeed) -> Double {
        guard pace.multiplier > 1 else { return signedDistance * pace.multiplier }
        let r = signedSecondsRemaining
        let t = min(1, max(0, (r - 3) / 6))
        // Integral of smoothstep from 3 to 9 seconds remaining.
        let extra = 6 * t * t * t * (1 - t / 2) + max(0, r - 9)
        return signedDistance - (pace.multiplier - 1) * Self.cruiseMetersPerSecond * extra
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
    let speed: RideSpeed
    let layout: RideLayout
    private let points: [V3]
    private let distances: [Double]
    private let travel: [Double]
    static let backgroundStart = 400
    var length: Double { distances.last ?? 0 }
    var lapTravel: Double { travel[travel.count - 1] }
    var approachGroup: Int { Int((length - 155) / 35) - 1 }

    // A vertical loop replaces a scheduled roll within the same time slot.
    // Keep point(at:) as the unmodified terrain survey for scenery placement.
    private struct VerticalLoop {
        let slot: RideRoll
        let positions: [V3]
        let axes: [V3]
        let times: [Double]

        init(_ slot: RideRoll, track: CoasterTrack) {
            self.slot = slot
            var path = [V3](), sides = [V3](), times = [0.0]
            let steps = 256
            for i in 0...steps {
                let u = Double(i)/Double(steps) - 0.5
                let a = 2 * Double.pi * u
                let envelope = (1 + cos(a)) / 2
                // Zero displacement and matching tangents at both joins.
                // Through the crown the train travels back toward the entry.
                let along = slot.center + slot.span * (u - 0.40 * sin(a) * envelope)
                let chord = track.point(at: along + 0.75) - track.point(at: along - 0.75)
                let side = simd_normalize(simd_cross(V3(0,1,0), chord))
                let height = envelope * envelope
                let lift = Float(slot.span * 0.32 * height)
                // Separate the two passes at the crossing, with no sideways
                // velocity at the apex. Keep the rider inside the loop.
                let offset = slot.direction * Float(7.4 * pow(sin(a), 3) * envelope)
                let p = track.point(at: along) + V3(0,lift,0) + side * offset
                if let previous = path.last {
                    // Measured arc length with extra time high on the loop.
                    // Ease from normal rail speed at both splice points.
                    let weight = 1 + 0.65 * height + 1.45 * pow(2*u, 8)
                    times.append(times[i-1] + Double(simd_distance(previous,p)) * weight)
                }
                path.append(p)
                sides.append(side)
            }
            // Anchor the crown to the scheduled midpoint even on sloped ground.
            let mid = steps/2
            let first = times[mid], second = times[steps] - first
            for i in times.indices {
                let phase = i <= mid ? times[i]/first - 1 : (times[i]-first)/second
                times[i] = phase * slot.span/2
            }
            self.positions = path
            self.axes = sides
            self.times = times
        }

        func frame(_ offset: Double) -> (position: V3, forward: V3, right: V3, up: V3) {
            var lo = 0, hi = times.count-1
            while hi-lo > 1 {
                let mid = (lo+hi)/2
                if times[mid] <= offset { lo = mid } else { hi = mid }
            }
            let t = Float((offset-times[lo])/(times[hi]-times[lo]))
            let p = positions[lo] + (positions[hi]-positions[lo])*t
            func tangent(_ i: Int) -> V3 {
                positions[min(i+1,positions.count-1)] - positions[max(i-1,0)]
            }
            let forward = simd_normalize(tangent(lo)*(1-t)+tangent(hi)*t)
            // Carry the track's lateral axis through vertical rather than
            // taking a cross product with world-up at the two poles.
            let side = axes[lo]*(1-t) + axes[hi]*t
            let up = simd_normalize(simd_cross(forward,side))
            return (p, forward, simd_cross(up,forward), up)
        }
    }

    private var loop: VerticalLoop?

    private func loopOffset(_ d: Double) -> Double? {
        guard let loop else { return nil }
        let delta = d-loop.slot.center
        let local = rolls == nil ? delta.remainder(dividingBy: length) : delta
        return abs(local) < loop.slot.span/2 ? local : nil
    }

    private(set) var rolls: [RideRoll]?
    init(layout: RideLayout) {
        self.init(layout: layout, inversions: nil)
    }

    init(layout: RideLayout, inversions: RideInversions?, seconds: Double = 60, seed: UInt64 = 0, speed: RideSpeed = .standard) {
        self.speed = speed
        self.layout = layout
        let steps = 8192
        // Expand the footprint, then author shorter bends and hills by distance
        // so the larger loops still feel lively at the same average speed.
        func base(_ angle: Float) -> V3 { Self.spline(layout, angle) * V3(5, 1, 5) }
        let position = base(0)
        let derivative = (base(0.001) - base(-0.001)) / 0.002
        let horizontal = V3(derivative.x, 0, derivative.z)
        let stride = 2 * Float.pi / Float(steps)
        var points = (0...steps).map { base(Float($0 > steps/2 ? $0-steps : $0) * stride) }
        func measured(_ path: [V3]) -> [Double] {
            var result = [0.0]
            result.reserveCapacity(path.count)
            for i in 1..<path.count {
                result.append(result[i-1] + Double(simd_distance(path[i-1], path[i])))
            }
            return result
        }
        let stations = measured(points)
        let perimeter = stations[steps]
        for i in 0...steps {
            let angle = Float(i > steps/2 ? i-steps : i) * stride
            let d = Float(stations[i])
            let back = Float(perimeter - stations[i])
            let along = angle * simd_length(horizontal)
            let line = position + horizontal * angle
            let blend = simd_smoothstep(Float(0), 1, along < 0 ? (-along-8)/24 : (along-44)/100)
            var q = line + (points[i] - line) * blend
            let hills = min(simd_smoothstep(Float(68), 202, d), simd_smoothstep(Float(160), 320, back))
            let phase = d * 0.038 + 1.35 * sin(d * 0.013)
            let crossing: Float = layout == .cloudFigureEight ? simd_smoothstep(Float(15), 95, abs(q.x)) : 1
            let rise = 7.2 * sin(phase) + 2.6 * sin(d * 0.067)
            q.y = position.y + hills * (q.y - position.y + crossing * (6 + rise))
            q.x += hills * crossing * 11 * sin(d * 0.021)
            q.z += hills * crossing * 9 * sin(d * 0.027)
            points[i] = q
        }
        // Accumulate lap time in cruise-distance units. Climbs and flats
        // hold the selected pace. Only downhill sections shorten the lap.
        let distances = measured(points)
        var travel = [0.0]
        travel.reserveCapacity(distances.count)
        for i in 1...steps {
            let ds = distances[i] - distances[i-1]
            let descent = Double(points[i-1].y - points[i].y) / ds
            let rate = 1 + 0.40 * max(0, min(1, descent / 0.32))
            travel.append(travel[i-1] + ds / rate)
        }
        self.points = points
        self.distances = distances
        self.travel = travel
        if let inversions {
            var slots = schedule(count: inversions.rawValue, seconds: seconds, seed: seed)
            if slots.count >= 2 {
                // Prefer an open stretch away from the figure-eight crossing.
                var index = Int(seed % UInt64(slots.count))
                if layout == .cloudFigureEight {
                    for i in slots.indices where abs(point(at: slots[i].center).x) > abs(point(at: slots[index].center).x) {
                        index = i
                    }
                }
                let old = slots[index]
                let slot = RideRoll(center: old.center, span: old.span, style: .verticalLoop, direction: old.direction)
                slots[index] = slot
                loop = VerticalLoop(slot, track: self)
            }
            rolls = slots
        } else if layout == .cloudFigureEight || layout == .ridgeRunner {
            // Older timers repeat authored inversions once per lap.
            let eight = layout == .cloudFigureEight
            let second = eight ? 0.71 * length : length + 364
            if -station(for: .init(signedSecondsRemaining: seconds)) >= second {
                let slot = RideRoll(center: eight ? -283 : -364, span: eight ? 82 : 86,
                                    style: .verticalLoop, direction: 1)
                loop = VerticalLoop(slot, track: self)
            }
        }
    }

    private func schedule(count: Int, seconds: Double, seed: UInt64) -> [RideRoll] {
        guard count > 0, seconds.isFinite else { return [] }
        let start = station(for: RideTiming(signedSecondsRemaining: seconds))
        let clearance = max(130, -station(for: .init(signedSecondsRemaining: 10)) + 3)
        let available = -start - (20 + clearance)
        let minimumPitch = speed.multiplier < 1 ? 54 * speed.multiplier : 68
        let n = min(count, Int(max(0, available)/minimumPitch))
        guard n > 0 else { return [] }
        let pitch = available / Double(n)
        let span = min(96 * min(1, speed.multiplier), pitch - 6)
        var result = [RideRoll]()
        // Keep disjoint physical sections so each can switch between straight
        // and twisted rails while the rider is on the far side of the course.
        for i in 0..<n {
            let ideal = start + 20 + (Double(i)+0.5)*pitch
            for step in 0...Int(length) {
                let d = ideal + Double((step+1)/2) * (step.isMultiple(of: 2) ? 2 : -2)
                guard d >= start+20+span/2, d <= -clearance-span/2 else { continue }
                let phase = (-d).truncatingRemainder(dividingBy: length)
                guard phase > 125+span/2, phase < length-12-span/2,
                      !result.contains(where: { abs(($0.center-d).remainder(dividingBy: length)) < span+4 }) else { continue }
                let twists: [RideRoll.Style] = [.heartline, .corkscrew, .hangTime, .cutback]
                let style = twists[(i + Int(seed % UInt64(twists.count))) % twists.count]
                let sign: Float = (i + Int((seed >> 4) & 1)).isMultiple(of: 2) ? 1 : -1
                result.append(RideRoll(center: d, span: span, style: style, direction: sign))
                break
            }
        }
        return result
    }

    func reserved(_ d: Double, margin: Double = 0) -> Bool {
        rolls?.contains { abs((d-$0.center).remainder(dividingBy: length)) <= $0.span/2 + margin } ?? false
    }

    func station(for timing: RideTiming) -> Double {
        station(nominal: timing.distance(at: speed))
    }

    private func station(nominal: Double) -> Double {
        guard nominal < 0 else { return nominal }
        // Work backward from the banner. A full lap consumes lapTravel
        // cruise metres but advances the train by the entire track length.
        let laps = floor(-nominal / lapTravel)
        let phase = min(lapTravel, max(0, (nominal + laps * lapTravel) + lapTravel))
        var lo = 0, hi = travel.count - 1
        while hi-lo > 1 {
            let mid = (lo+hi)/2
            if travel[mid] <= phase { lo = mid } else { hi = mid }
        }
        let fraction = (phase - travel[lo]) / (travel[hi] - travel[lo])
        return distances[lo] + fraction * (distances[hi] - distances[lo]) - (laps + 1) * length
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

    // Heartline rolls. The two rails rotate around the rider, leaving the
    // eye on a continuous path instead of spinning the camera on upright rails.
    func inversion(at d: Double) -> Float {
        if let rolls {
            return rolls.first { abs(d-$0.center) < $0.span/2 }?.angle(d) ?? 0
        }
        let back = (-d).truncatingRemainder(dividingBy: length)
        let remaining = back < 0 ? back + length : back
        func roll(_ center: Double, _ span: Double) -> Float {
            let t = (center - remaining) / span + 0.5
            guard t > 0 && t < 1 else { return 0 }
            return 2 * .pi * Float(t*t*(3-2*t))
        }
        switch layout {
        case .ridgeRunner: return roll(364, 86)
        case .cloudFigureEight: return -roll(283, 82) + roll(0.71 * length, 94)
        default: return 0
        }
    }

    func frame(at d: Double) -> (position:V3, forward:V3, right:V3, up:V3) {
        if let loop, let offset = loopOffset(d) { return loop.frame(offset) }
        let forward=simd_normalize(point(at:d+0.75)-point(at:d-0.75))
        let horizontal=simd_normalize(simd_cross(V3(0,1,0),forward))
        let vertical = simd_cross(forward, horizontal)
        let angle = inversion(at: d)
        let right = horizontal * cos(angle) + vertical * sin(angle)
        let up = simd_cross(forward, right)
        let orbit = angle != 0 && rolls?.contains { $0.style == .corkscrew && abs(d-$0.center) < $0.span/2 } == true
        let radius: Float = orbit ? 3.25 : 1.92
        return (point(at:d) + (vertical-up)*radius, forward, right, up)
    }

    func camera(timing: RideTiming, reduced: Bool) -> WorldCamera {
        let d = station(for: timing)
        let f = frame(at:d)
        if reduced {
            // No simulated high-speed movement. Show a fixed overview until the time
            // is up, then a fixed station view with no moving finish particles.
            if timing.showsBanner && timing.signedSecondsRemaining <= 0 {
                return WorldCamera(eye: f.position-f.forward*8+f.right*12+V3(0,6,0),target: point(at:0)+V3(0,3,0))
            }
            let p=frame(at:-42)
            return WorldCamera(eye:p.position+p.right*15+V3(0,8,0),target:point(at:-25)+V3(0,3.8,0))
        }
        return camera(at: d)
    }

    fileprivate func camera(at d: Double) -> WorldCamera {
        let f = frame(at: d)
        if let loop, let offset = loopOffset(d) {
            let eye = f.position + f.up * 1.92
            let edge = simd_smoothstep(Float(0), 4, Float(loop.slot.span/2 - abs(offset)))
            let chord = simd_normalize(point(at:d+3.5)-point(at:d-1.5))
            let direction = simd_normalize(chord*(1-edge) + f.forward*edge + f.up*(1.31/15))
            let horizontal = WorldCamera.horizontal(for: direction)
            let vertical = simd_cross(direction,horizontal)
            let bank = atan2(simd_dot(f.right,vertical),simd_dot(f.right,horizontal))
            return WorldCamera(eye: eye, target: eye + direction*15, roll: bank)
        }
        let turn = frame(at:d+1.8).forward - frame(at:d-1.8).forward
        let horizontal = simd_normalize(simd_cross(V3(0,1,0), f.forward))
        let lean: Float = d >= 0 ? 0 : max(-0.11,min(0.11,simd_dot(turn,horizontal)*0.76))
        let leveling = Float(max(0, min(1, -d / 8)))
        let eye = f.position + f.up * 1.92
        // A short chord damps sampling noise without anticipating the next hill.
        let direction = simd_normalize(point(at:d+3.5) - point(at:d-1.5))
        var target = eye + direction * 15 + f.up * (1.31 * leveling * leveling * (3 - 2 * leveling))
        // On the final approach, frame the cloth above the centered digits.
        // Pitch only; the eye still follows the measured track to the deadline.
        if d > -85 && d < -6 {
            let gate = point(at: RideTiming.bannerDistance) + V3(0,4.05,0) // Fixed sightline on the posts.
            let depth = simd_length(SIMD2(gate.x-eye.x, gate.z-eye.z))
            let ahead = simd_length(SIMD2(target.x-eye.x, target.z-eye.z))
            let ceiling = eye.y + ahead * ((gate.y-eye.y) / max(1, depth) - 0.15)
            let blend = simd_smoothstep(Float(0), 1, Float(min((d+85)/40, (-d-6)/11)))
            target.y -= min(5.6, max(0, target.y-ceiling)) * blend
        }
        return WorldCamera(eye: eye, target: target, roll: inversion(at: d) + lean)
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

// Stable IDs shared with RideSurface in CountdownWorld.metal.
enum RideSurface: Int, CaseIterable {
    case protected = 0, ground, rock, snow, foliage, trunk, rail, tie, brace, column, cloth, wicker
}

private extension WorldMesh {
    // Encode coordinates once, before animation. Unit axes yield metres;
    // scaled orthogonal axes recover the original model coordinates.
    mutating func mapSurface(_ role: RideSurface, from first: Int, origin: V3 = .zero,
                             x: V3 = V3(1,0,0), y: V3 = V3(0,1,0), z: V3 = V3(0,0,1)) {
        let a = x / simd_length_squared(x), b = y / simd_length_squared(y), c = z / simd_length_squared(z)
        for i in first..<vertices.count {
            let v = vertices[i].position
            let d = V3(v.x,v.y,v.z) - origin
            vertices[i].material = V4(simd_dot(d,a),simd_dot(d,b),simd_dot(d,c),Float(role.rawValue))
        }
    }
}

struct CoasterWorld {
    let look: RideAppearance
    let track: CoasterTrack
    let mesh: WorldMesh
    let collapseItems: [CoasterCollapseItem]

    struct RailSwap {
        let center: Double
        let finalLap: Bool
        let original: Range<Int>
        let alternate: Range<Int>

        func useAlternate(at d: Double, length: Double) -> Bool {
            finalLap ? d < center-length/2 : abs(d-center) < length/2
        }
    }
    let swaps: [RailSwap]
    let baseCount: Int

    init(look: RideAppearance, seconds: Double = 60) {
        self.look=look
        let track=CoasterTrack(layout: look.layout, inversions: look.inversions, seconds: seconds, seed: look.seed, speed: look.speed)
        self.track=track
        (mesh, collapseItems, swaps, baseCount) = Self.compose(track, look, seconds)
    }

    private static let tile: Float = 7
    static let terrainCells = 252

    // Match the two triangles of each terrain quad, including at negative coordinates.
    static func ground(_ x: Float,_ z: Float,_ style: RideScenery) -> Float {
        if style == .lanterns { return -0.44 }
        func plain(_ x: Float,_ z: Float) -> Float {
            let base=sin(x*0.041+z*0.102)*1.33+cos(z*0.084-x*0.051)*1.20+sin((x-z)*0.112)*0.5
            return base*0.72-1
        }
        func height(_ x: Float, _ z: Float) -> Float {
            // Beyond the ride corridor the same terrain grid rises into a
            // broken skyline. World-space ridges retain parallax on banked turns.
            let distance = simd_length(SIMD2(x,z))
            // Keep every footing on the original 21 m triangle planes.
            let a0=floor(x/21)*21, b0=floor(z/21)*21
            let u=(x-a0)/21, v=(z-b0)/21
            let side = u > v ? plain(a0+21,b0) : plain(a0,b0+21)
            let floorY = plain(a0,b0)*(1-max(u,v)) + side*abs(u-v) + plain(a0+21,b0+21)*min(u,v)
            guard distance > 650 else { return floorY }
            let a = atan2(z,x)
            let fold = 0.5 + 0.23*sin(11*a) + 0.17*sin(23*a+0.7) + 0.10*cos(37*a)
            let ridge = 1 - min(1, abs(distance - 794 - 37*sin(13*a)) / 108)
            let height: Float = style == .alpine ? 206 : style == .candy ? 96 : 141
            let crags = 0.054*sin(x*0.14+z*0.08) + 0.029*cos(z*0.19-x*0.15)
            let summit = height*(0.24+fold)*(0.90+crags)
            let slope = style == .sandstone ? min(1,ridge*1.63) : ridge
            return floorY + summit*slope
        }
        let a = floor(x/tile)*tile, b = floor(z/tile)*tile
        let u = (x-a)/tile, v = (z-b)/tile
        let corner = height(a,b)
        if u == 0 && v == 0 { return corner }
        let edge = u > v ? height(a+tile,b) : height(a,b+tile)
        return corner*(1-max(u,v)) + edge*abs(u-v) + height(a+tile,b+tile)*min(u,v)
    }

    private static let steel=V4(0.24,0.71,0.065,0)
    private static let cliff=V4(0.89,0.0,0.0,2)
    private static let lamp=V4(0.32,0.34,1.36,1)

    enum Quay: Int, CaseIterable { case stiltHouse, waterwheel }

    enum PropModel: Equatable {
        case quay(Quay, facing: V3)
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
    static func clusterDistance(_ group: Int, on course: CoasterTrack, look: RideAppearance) -> Double {
        // Pin the wide profiles to the bend's midpoint. At the edges of the
        // original jitter range the wide gate can cross the 12-second readout.
        if group == course.approachGroup && look.usesWideApproach { return course.length - 114.5 }
        let jitter = Double(RideRandom.unit(look.seed, group, 105))
        if group == course.approachGroup { return course.length - 116 + 3 * jitter }
        return 60 + Double(group) * 35 + 9 * jitter
    }

    // Check a short sequence of actual camera poses before committing to a
    // quay. Tight bends and the upper crossing can hide a low waterfront.
    // Use the same 16:9 projection and bank as the full-screen Metal view.
    static func quayFacing(at p: V3, scale: Float, distance: Double, on course: CoasterTrack) -> V3? {
        let center = p + V3(0, scale * 2.3, 0)
        for offset in stride(from: 26, through: 62, by: 4) {
            let camera = course.camera(at: distance - course.length - Double(offset))
            let forward = simd_normalize(camera.target - camera.eye)
            let horizontal = WorldCamera.horizontal(for: forward)
            let vertical = simd_cross(forward, horizontal)
            let right = horizontal * cos(camera.roll) + vertical * sin(camera.roll)
            let up = vertical * cos(camera.roll) - horizontal * sin(camera.roll)
            let delta = center - camera.eye
            let halfHeight = simd_dot(forward, delta) * 0.66
            guard halfHeight > 0 else { continue }
            let x = abs(simd_dot(right, delta)) / (halfHeight * (16.0 / 9.0))
            let y = abs(simd_dot(up, delta)) / halfHeight
            if (0.32...0.81).contains(x), y < 0.76 {
                return simd_normalize(V3(-delta.x, 0, -delta.z))
            }
        }
        return nil
    }

    static func placements(on course: CoasterTrack, look: RideAppearance) -> [Prop] {
        let seed = look.seed
        let style = look.scenery
        let palette = style.colors
        let accent = Int(RideRandom.mix(seed ^ 0x53) & 3)
        var props: [Prop] = []
        // Cache a dense corridor once per build, including both levels of the figure eight.
        let samples = (0..<2048).map { course.point(at: Double($0) * course.length / 2048) }
        var groupsUntilLandmark = 0
        var lastQuayGroup = -2
        var quayCount = 0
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
                    // Only replace accepted main posts between landmarks. Retain
                    // both lantern escorts, all clearance radii and collapse IDs.
                    let group = id / 3
                    if style == .lanterns, look.quayVersion == 1, group < course.approachGroup,
                       group - lastQuayGroup >= 2, quayCount < 2,
                       let facing = quayFacing(at: p, scale: scale,
                                               distance: clusterDistance(group, on: course, look: look), on: course) {
                        let firstWheel = RideRandom.mix(seed ^ 0xB47A) & 1 == 1
                        let shape: Quay = firstWheel == (quayCount == 0) ? .waterwheel : .stiltHouse
                        model = .quay(shape, facing: facing)
                        lastQuayGroup = group
                        quayCount += 1
                    }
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
            let d = clusterDistance(group, on: course, look: look)
            let f = course.frame(at: d)
            let shoulder = simd_normalize(simd_cross(V3(0,1,0), f.forward))
            var center = course.point(at: d) + shoulder * side * (12 + 3.2 * scale)
            if group == course.approachGroup {
                // Place the landmark in the shoulder of the 12-second sightline.
                let entry = course.frame(at: -12 * RideTiming.cruiseMetersPerSecond)
                center = entry.position + entry.forward * 56 + entry.right * (side * 34)
            }
            place(group * 3, center.x, center.z, scale, clustered: true,
                  approach: course.point(at: d - 32))
            for i in 1...2 {
                let q = center + f.forward * (i == 1 ? -16 : 16) + shoulder * side * 8
                place(group * 3 + i, q.x, q.z, scale * 0.46, clustered: true)
            }
        }
        // Lower-density background shapes fill gaps without swallowing the clusters.
        for i in CoasterTrack.backgroundStart..<990 {
            let angle = RideRandom.unit(seed, i, 19) * 2 * .pi
            let r = 11 + sqrt(RideRandom.unit(seed, i, 72)) * 670
            let scale = (0.62 + RideRandom.unit(seed, i, 81) * 2) * (r > 125 ? 1.5 : 1)
            if i.isMultiple(of: 3) {
                place(i, cos(angle)*r, sin(angle)*r, scale, clustered: false)
            } else {
                // Concentrate detail near the longer route without multiplying the mesh budget.
                let d = course.length * Double(RideRandom.unit(seed, i, 31))
                let offset = 26 + RideRandom.unit(seed, i, 72) * 84
                let center = course.point(at: d)
                place(i, center.x + cos(angle)*offset, center.z + sin(angle)*offset, scale, clustered: false)
            }
        }
        return props
    }

    // Replace a hoop in each stretch. Keep the entire arcade off rolls,
    // the figure-eight crossing and the final approach.
    static func arcadeSlots(on course: CoasterTrack, look: RideAppearance) -> Set<Int> {
        guard look.arcadeVersion == 1 else { return [] }
        var slots = Set<Int>()
        for stretch in [2...5, 8...11, 15...17] {
            let eligible = stretch.filter { i in
                let d = Double(i) * course.length / 19
                return [-12.0, 0, 12].allSatisfy { offset in
                    let p = course.point(at: d + offset)
                    return !course.reserved(d, margin: 14) && course.inversion(at: d + offset) == 0 &&
                        course.runoutClearance(at: p) > 30 &&
                        (course.layout != .cloudFigureEight || abs(p.x) > 24 || abs(p.z - 22.5) > 32)
                }
            }
            if !eligible.isEmpty {
                let draw = RideRandom.mix(look.seed ^ UInt64(stretch.lowerBound))
                slots.insert(eligible[Int(draw % UInt64(eligible.count))])
            }
        }
        return slots
    }

    // Three illuminated ribs follow the track independently. Open sides and
    // skylights between roof panels let daylight pass over the rider.
    static func arcade(_ m: inout WorldMesh, on course: CoasterTrack, at d: Double, look: RideAppearance) {
        let stone = look.scenery == .sandstone || look.scenery == .alpine
        let tint = look.scenery == .alpine ? V4(0.48,0.46,0.40,1) : look.scenery.colors[1]
        let trim = look.scenery.highlight
        let shade = tint * V4(0.45, 0.48, 0.56, 1)
        let segments = look.scenery == .crystal ? 7 : 15
        let radius: Float = 3.85
        var previous: [V3] = []
        for offset in [-8.0, 0, 8] {
            let f = course.frame(at: d + offset)
            let x = f.right, y = f.up, z = f.forward
            let center = f.position + y * 1.45
            for side: Float in [-1, 1] {
                let base = f.position + x * (side * (radius + 0.48))
                let column = m.vertices.count
                m.block(base + y * 0.53, x * 0.48, y * 0.92, z * 0.76, tint, stone ? cliff : steel)
                m.mapSurface(stone ? .rock : .column, from: column, origin: base, x: x, y: y, z: z)
                m.block(base - y * 0.30, x * 0.67, y * 0.25, z * 0.94, shade, steel)
                m.block(base + y * 1.44, x * 0.63, y * 0.16, z * 0.9, shade, steel)
                m.block(base + y * 0.65 - z * 0.77, x * 0.10, y * 0.50, z * 0.04, trim, lamp)
            }
            m.block(f.position - y * 0.47, x * 4.9, y * 0.21, z * 0.72, shade, steel)
            let first = m.vertices.count
            let arc = (0...segments).map { i -> V3 in
                let angle = Float(i) * .pi / Float(segments)
                return x * cos(angle) + y * sin(angle)
            }
            let rim = arc.map { center + $0 * radius }
            for j in 0..<segments {
                let key = j == segments / 2
                let depth = z * (key ? 1.01 : 0.76)
                let thickness: Float = key ? 1.38 : 0.96
                let a = rim[j], b = rim[j+1]
                let c = b + arc[j+1] * thickness, e = a + arc[j] * thickness
                let color = key ? trim : (j.isMultiple(of: 2) ? tint : look.scenery.colors[2])
                let surface = stone ? cliff : steel
                m.quad(a-depth,b-depth,c-depth,e-depth,color,surface)
                m.quad(e+depth,c+depth,b+depth,a+depth,color,surface)
                m.quad(a+depth,b+depth,b-depth,a-depth,shade,surface)
                m.quad(e-depth,c-depth,c+depth,e+depth,color,surface)
                if key {
                    m.quad(a-depth,e-depth,e+depth,a+depth,color,surface)
                    m.quad(b+depth,c+depth,c-depth,b-depth,color,surface)
                }
            }
            m.mapSurface(stone ? .rock : .brace, from: first, origin: center, x: x, y: y, z: z)
            for j in 0..<segments {
                if !previous.isEmpty && (j.isMultiple(of: 2) || j == segments / 2) {
                    m.quad(previous[j], rim[j], rim[j+1], previous[j+1], shade, steel)
                }
                m.tube(rim[j]-z*0.8, rim[j+1]-z*0.8, 0.085, trim, lamp, sides: 5)
            }
            previous = rim
        }
    }

    private static func compose(_ course: CoasterTrack,_ look: RideAppearance, _ seconds: Double) -> (WorldMesh, [CoasterCollapseItem], [RailSwap], Int) {
        var m=WorldMesh()
        var pieces: [CoasterCollapseItem] = []
        func collect(_ mesh: WorldMesh, from start: (indices: Int, vertices: Int), id: Int, kind: CoasterCollapseItem.Kind) {
            guard start.indices < mesh.indices.count, start.vertices < mesh.vertices.count else { return }
            var lower = V3(repeating: .greatestFiniteMagnitude)
            var upper = -lower
            for vertex in mesh.vertices[start.vertices...] {
                let p = V3(vertex.position.x, vertex.position.y, vertex.position.z)
                // The existing emissive geometry bobs. Use its full motion envelope.
                let sway: V3 = vertex.surface.w >= 10 ? V3(4,3,4) :
                    vertex.surface.w == 9 ? V3(12,4,12) :
                    vertex.surface.w == 8 ? V3(3.5,1.6,3.5) :
                    vertex.surface.w == 5 ? V3(0.71, 0.40, 0.41) : .zero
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
        // Shared vertices let the skyline use finer contours without
        // duplicating six large vertex records per cell.
        let cells = terrainCells, stride = cells + 1
        let water = look.scenery == .lanterns
        let surface = water ? V4(0.19,0.25,0,3) : cliff
        var terrainColor = look.scenery.terrain
        // The opaque ground uses its spare alpha channel for holiday snow cover.
        if look.backdrop == .christmas { terrainColor.w = 0 }
        let terrainRole: RideSurface = water ? .protected : look.scenery == .alpine ? .snow : .ground
        for j in 0...cells {
            for i in 0...cells {
                let x = Float(i-cells/2)*tile, z = Float(j-cells/2)*tile
                let p = V3(x,ground(x,z,look.scenery),z)
                m.vertices.append(.init(position: V4(p,1),normal: V4(0,1,0,0),
                                        pigment: terrainColor, surface: surface,
                                        material: water ? .zero : V4(p,Float(terrainRole.rawValue))))
                guard i < cells, j < cells else { continue }
                let a = UInt32(j*stride+i), b = a+UInt32(stride)
                m.indices += [a,b,b+1,a,b+1,a+1]
            }
        }
        if !water {
            for j in 1..<cells {
                for i in 1..<cells {
                    let k = j*stride+i
                    let dx = m.vertices[k-1].position.y-m.vertices[k+1].position.y
                    let dz = m.vertices[k-stride].position.y-m.vertices[k+stride].position.y
                    m.vertices[k].normal = V4(simd_normalize(V3(dx,2*tile,dz)),0)
                }
            }
        }
        let stops = cookieStops(on: course, look: look)
        for (index,stop) in stops.enumerated() {
            let start = (m.indices.count, m.vertices.count)
            cookiePorch(&m,stop)
            collect(m, from: start, id: 5_000+index, kind: .scenery)
        }
        let props = placements(on: course, look: look)
        for (index,site) in groves(on: course, look: look, props: props, stops: stops).enumerated() {
            let start = (m.indices.count, m.vertices.count)
            grove(&m,site,look: look)
            collect(m, from: start, id: 6_000+index, kind: .scenery)
        }
        for prop in props {
            if stops.contains(where: { stop in
                let delta = stop.center - prop.position
                return simd_length(SIMD2(delta.x, delta.z)) < prop.radius + 6
            }) { continue }
            let start = (m.indices.count, m.vertices.count)
            switch prop.model {
            case .quay(let shape, let facing):
                quay(&m, shape, at: prop.position, scale: prop.scale, facing: facing, glow: glow)
            case .scenery(let variant):
                if look.propVersion == 1 || look.propVersion == 2 {
                    sculpt(&m, variant, at: prop.position, scale: prop.scale, tint: prop.color, glow: glow)
                } else {
                    scenery(&m, variant, prop.position, prop.scale, prop.color, glow)
                }
            case .landmark(let design, let facing):
                landmark(&m, design, at: prop.position, scale: prop.scale, facing: facing,
                         tint: prop.color, glow: glow, detailed: look.propVersion == 2)
            }
            collect(m, from: start, id: prop.id, kind: .scenery)
        }
        let count=max(350,Int(length/1.19))
        // Join about 12 contiguous ties and both rails per falling section.
        let railsPerPiece = 12
        var railStart = (m.indices.count, m.vertices.count)
        func rail(_ i: Int, offset: Double) {
            let d=Double(i)*length/Double(count)+offset, e=Double(i+1)*length/Double(count)+offset
            let a=course.frame(at:d),b=course.frame(at:e)
            for side: Float in [-1,1] {
                let rail=a.position+a.right*side*1.07
                let forwardRail=b.position+b.right*side*1.07
                let railFirst = m.vertices.count
                // Adjacent segments use the very same end ring, including
                // through inversions. The steel crown follows the local up axis.
                let sides = 12
                for j in 0..<sides {
                    let theta = Float(j) * (2 * .pi / Float(sides))
                    let x = cos(theta), y = sin(theta)
                    let n0 = a.right*x + a.up*y, n1 = b.right*x + b.up*y
                    let section = V4(x*0.139,y*0.139,0,Float(RideSurface.rail.rawValue))
                    m.vertices.append(.init(position: V4(rail+n0*0.139,1), normal: V4(n0,0),
                                            pigment: tint, surface: steel, material: section))
                    m.vertices.append(.init(position: V4(forwardRail+n1*0.139,1), normal: V4(n1,0),
                                            pigment: tint, surface: steel, material: section))
                    let k = UInt32(railFirst + 2*j), next = UInt32(railFirst + 2*((j+1)%sides))
                    m.indices += [k,next,k+1,next,next+1,k+1]
                }
                m.tube(rail-a.up*0.218,forwardRail-b.up*0.218,0.059,glow,lamp,sides:5)
            }
            if course.reserved(d) || course.inversion(at: d) != 0 || course.inversion(at: e) != 0 {
                // A continuous spine carries the ties where vertical supports would hit the rider.
                let spine = m.vertices.count
                m.tube(a.position-a.up*0.52, b.position-b.up*0.52, 0.26, dark, steel, sides: 8)
                m.mapSurface(.brace, from: spine, origin: a.position, x: a.right, y: a.up, z: a.forward)
            }
            let tieFirst = m.vertices.count
            // A steel flange over a recessed web.
            m.block(a.position-a.up*0.27,a.right*1.31,a.up*0.075,a.forward*0.103,dark,steel)
            m.block(a.position-a.up*0.169,a.right*1.34,a.up*0.026,a.forward*0.159,tint,steel)
            m.mapSurface(.tie, from: tieFirst, origin: a.position-a.up*0.195, x: a.right, y: a.up, z: a.forward)
            // Paired beveled mounting lugs with bright hex bolt heads.
            for side: Float in [-1,1] {
                let base = a.position+a.right*(side*0.834)-a.up*0.144
                let top = base+a.up*0.078
                let plate = V4(0.17,0.22,0.28,1)
                let zinc = V4(0.71,0.72,0.64,1)
                let fastener = V4(0.27,0.64,0,0)
                let start = UInt32(m.vertices.count)
                for j in 0..<6 {
                    let angle=Float(j)*Float.pi/3
                    let radial=a.right*cos(angle)+a.forward*sin(angle)
                    let bevel=simd_normalize(radial+a.up*0.52)
                    let rim=V4(top+radial*0.087,1)
                    m.vertices.append(.init(position:V4(base+radial*0.128,1),normal:V4(bevel,0),pigment:plate,surface:fastener))
                    m.vertices.append(.init(position:rim,normal:V4(bevel,0),pigment:plate,surface:fastener))
                    m.vertices.append(.init(position:rim,normal:V4(a.up,0),pigment:zinc,surface:fastener))
                    let k=start+UInt32(j*3), next=start+UInt32((j+1)%6*3)
                    m.indices += [k,k+1,next+1,k,next+1,next]
                    if j>0 && j<5 { m.indices += [start+2,next+2,k+2] }
                }
            }
        }
        let startStation = course.station(for: RideTiming(signedSecondsRemaining: seconds))
        var variants: [(roll: RideRoll, steps: Range<Int>, offset: Double)] = []
        for roll in course.rolls ?? [] {
            let lap = floor(roll.center/length)*length
            if lap == -length && startStation >= roll.center-length/2 { continue }
            let local = roll.center-lap
            let scale = Double(count)/length
            let steps = Int(floor((local-roll.span/2)*scale))..<Int(ceil((local+roll.span/2)*scale))
            variants.append((roll, steps, lap == -length ? 0 : lap))
        }
        var boundaries = [Int]()
        for i in 0..<count {
            boundaries.append(m.indices.count)
            rail(i, offset: course.rolls == nil ? 0 : -length)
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
            guard !course.reserved(d, margin: 1), course.inversion(at: d) == 0 else { continue }
            let topA=f.position+f.right*1.24,topB=f.position-f.right*1.24
            let baseA=topA+f.right*0.32,baseB=topB-f.right*0.32
            // At the only deliberate rail crossover the faster upper track is
            // suspended over the lower one rather than driving piles through it.
            if look.layout == .cloudFigureEight && abs(f.position.x)<10 && abs(f.position.z-22.5)<18 && f.position.y>21 {
                continue
            }
            let a=V3(baseA.x,ground(baseA.x,baseA.z,look.scenery)-0.2,baseA.z)
            let b=V3(baseB.x,ground(baseB.x,baseB.z,look.scenery)-0.2,baseB.z)
            m.tube(a,topA,0.25,dark,steel,sides:7)
            m.tube(b,topB,0.25,dark,steel,sides:7)
            m.mapSurface(.column, from: start.1, origin: f.position)
            let braceFirst = m.vertices.count
            m.tube(a,topB,0.11,dark,steel,sides:5)
            m.tube(b,topA,0.11,dark,steel,sides:5)
            m.block(f.position-f.up*0.31,f.right*1.53,f.up*0.16,f.forward*0.25,tint,steel)
            m.mapSurface(.brace, from: braceFirst, origin: f.position, x: f.right, y: f.up, z: f.forward)
            collect(m, from: start, id: 2_000+i, kind: .support)
        }
        let arcades = arcadeSlots(on: course, look: look)
        for i in 1..<19 {
            let start = (m.indices.count, m.vertices.count)
            let d=Double(i)*length/19
            let f=course.frame(at:d)
            guard !course.reserved(d, margin: 3), d >= 58, length - d > 85, course.runoutClearance(at: f.position) > 15 else { continue }
            if arcades.contains(i) {
                arcade(&m, on: course, at: d, look: look)
                collect(m, from: start, id: 3_000+i, kind: .arch)
                continue
            }
            let radius: Float=3.5+RideRandom.unit(seed,i,601)*1.35
            let c=look.scenery.colors[(i/3 + Int(seed & 3))%4]
            for side: Float in [-1, 1] {
                let end = f.position + f.right * radius * side
                let foot = end - f.up * 0.38
                let footFirst = m.vertices.count
                m.tube(end + f.up * 0.95, foot, 0.19, c, steel, sides: 7)
                m.tube(foot, f.position - f.up * 0.23, 0.16, dark, steel, sides: 7)
                m.mapSurface(.brace, from: footFirst, origin: foot)
            }
            for j in 0..<15 {
                let a=Float(j)*Float.pi/15,b=Float(j+1)*Float.pi/15
                let x=f.position+f.right*cos(a)*radius+f.up*(0.95+sin(a)*radius)
                let y=f.position+f.right*cos(b)*radius+f.up*(0.95+sin(b)*radius)
                let archFirst = m.vertices.count
                m.tube(x,y,0.19,c,steel,sides:7)
                m.mapSurface(.brace, from: archFirst, origin: f.position)
                m.tube(x-f.forward*0.15,y-f.forward*0.15,0.055,glow,lamp,sides:6)
            }
            collect(m, from: start, id: 3_000+i, kind: .arch)
        }
        let stationStart = (m.indices.count, m.vertices.count)
        station(&m, course, tint, glow)
        collect(m, from: stationStart, id: 4_000, kind: .station)
        // The original index ranges always describe the final lap, including
        // its collapse pieces. Append only the rail stretches used on other laps.
        let baseCount = m.indices.count
        var swaps = [RailSwap]()
        for variant in variants.sorted(by: { $0.steps.lowerBound < $1.steps.lowerBound }) {
            let first = m.indices.count
            for i in variant.steps { rail(i, offset: variant.offset) }
            let source = boundaries[variant.steps.lowerBound]..<boundaries[variant.steps.upperBound]
            swaps.append(RailSwap(center: variant.roll.center, finalLap: variant.offset == 0,
                                  original: source, alternate: first..<m.indices.count))
        }
        return (m,pieces,swaps,baseCount)
    }

    private static func station(_ m: inout WorldMesh,_ course: CoasterTrack,_ tint: V4,_ glow: V4) {
        let f=course.frame(at: RideTiming.bannerDistance)
        let light=V4(0.26,0.29,1.59,1), width: Float=10.5
        // Put the cloth above the animated numbers without pitching the camera farther down.
        let height = RideTiming.bannerBottom + 4.8
        for side: Float in [-1,1] {
            let base=f.position+f.right*width*side
            m.tube(base-V3(0,6,0),base+V3(0,height+0.9,0),0.43,tint,steel,sides:10)
            m.tube(base-V3(0,6,0),f.position-f.up*0.4,0.28,tint,steel,sides:8)
            m.tube(base-f.up*0.4,f.position-f.up*0.4,0.26,tint,steel,sides:8)
            m.tube(base-f.forward*0.39,base-f.forward*0.39+V3(0,height+1,0),0.064,glow,light,sides:6)
            m.gem(base+V3(0,height+1.07,0),V3(0.47,0.62,0.47),glow,light,sides:8)
        }
        let top=f.position+V3(0,height,0)
        let bottom=f.position+V3(0,RideTiming.bannerBottom,0)
        let x=f.right*width
        let pts=[top-x,top+x,bottom+x,bottom-x]
        m.banner(pts, color: tint)
        for p in [top,bottom] { m.tube(p-x,p+x,0.13,glow,steel,sides:7) }

    }

    // One local frame and one collapse range per waterfront stop. The
    // water plane is y = 0 here. Sink the round pilings below the ripples.
    static func quay(_ mesh: inout WorldMesh, _ shape: Quay, at origin: V3,
                     scale: Float, facing: V3, glow: V4) {
        let up = V3(0, scale, 0), front = facing * scale
        let right = simd_cross(up, facing)
        func point(_ x: Float, _ y: Float, _ z: Float) -> V3 {
            origin + right * x + up * y + front * z
        }
        let timber = V4(0.33, 0.16, 0.07, 1), red = V4(0.83, 0.14, 0.07, 1)
        let jade = V4(0.05, 0.49, 0.45, 1), bronze = V4(0.95, 0.58, 0.19, 1)
        let matte = V4(0.86, 0, 0, 0), lacquer = V4(0.37, 0.08, 0, 0)
        let first = mesh.vertices.count
        for side: Float in [-1, 1] {
            for end: Float in [-1, 1] {
                let x = side * 1.67, z = end * 0.92
                mesh.tube(point(x, -0.45, z), point(x, 1.18, z), scale * 0.16, timber, matte, sides: 7)
            }
        }
        // Only the raw log piles receive bark. Lacquer, glass and brass keep their finishes.
        mesh.mapSurface(.trunk, from: first, origin: origin, x: right, y: up, z: front)
        mesh.block(point(0, 1.24, 0), right * 2.1, up * 0.13, front * 1.28, red, lacquer)
        switch shape {
        case .stiltHouse:
            let plaster = V4(0.99, 0.76, 0.47, 1)
            mesh.block(point(0, 2.39, 0), right * 1.68, up * 1.02, front, plaster, matte)
            for side: Float in [-1, 1] {
                let z = side * 1.01
                mesh.triangle(point(-1.7, 3.4, z), point(1.7, 3.4, z), point(0, 4.73, z), plaster, matte)
                mesh.block(point(0, 2.43, z), right * 1.42, up * 0.67, front * 0.04, timber, matte)
                for pane in -2...2 {
                    mesh.block(point(Float(pane) * 0.54, 2.43, z * 1.06),
                               right * 0.21, up * 0.54, front * 0.025, glow, lamp)
                }
                let slope = right * (side * 1.11) - up * 0.86
                let normal = simd_normalize(right * (side * 0.86) + up * 1.11)
                mesh.block(point(side * 1.11, 3.88, 0), slope, normal * (0.12 * scale), front * 1.46, jade, lacquer)
                mesh.tube(point(side * 2.22, 3.02, -1.46), point(side * 2.22, 3.02, 1.46),
                          scale * 0.12, red, lacquer)
            }
            mesh.tube(point(0, 4.77, -1.56), point(0, 4.77, 1.56), scale * 0.15, bronze, steel)
        case .waterwheel:
            // Keep the rim outside the platform, with blades dipping into the water.
            let hub = point(0, 2.14, 1.67)
            for side: Float in [-1, 1] {
                mesh.tube(point(side * 0.92, 1.3, 0), point(0, 2.14, 0), scale * 0.17, timber, matte)
            }
            mesh.tube(point(0, 2.14, -0.37), hub + front * 0.23, scale * 0.26, bronze, steel)
            for i in 0..<12 {
                let a = Float(i) * .pi / 6
                let radial = right * cos(a) + up * sin(a)
                let tangent = up * cos(a) - right * sin(a)
                if i.isMultiple(of: 2) {
                    mesh.block(hub + radial, radial, tangent * 0.085, front * 0.09, red, lacquer)
                }
                mesh.block(hub + radial * 1.93, radial * 0.13, tangent * 0.54, front * 0.13, red, lacquer)
                mesh.block(hub + radial * 2.12, radial * 0.18, tangent * 0.095, front * 0.29, jade, lacquer)
            }
            mesh.gem(hub + front * 0.23, V3(repeating: scale * 0.32), glow, lamp)
        }
    }

    static func model(for variant: SceneryVariant) -> WorldMesh {
        var mesh=WorldMesh()
        sculpt(&mesh, variant, at: .zero, scale: 1, tint: V4(0.65,0.42,0.74,1), glow: V4(1,0.59,0.23,1))
        return mesh
    }

    // Profiles are in prop-local metres. Keep each prop in one contiguous
    // range so collapse moves its trim, lights and body together.
    static func sculpt(_ mesh: inout WorldMesh, _ shape: SceneryVariant, at origin: V3,
                       scale: Float, tint: V4, glow: V4) {
        let n = shape.silhouette, o = shape.ornament
        let t = Float(n) / 7, detail = Float(o) / 7
        let yaw = Float(o) * 0.76 + Float(n) * 0.18
        let x = V3(cos(yaw), 0, sin(yaw)) * scale
        let z = V3(-sin(yaw), 0, cos(yaw)) * scale
        let up = V3(0, scale, 0)
        let cream = V4(1, 0.91, 0.71, 1), gold = V4(0.98, 0.54, 0.13, 1)
        let enamel = V4(0.26, 0.09, 0, 0), matte = V4(0.78, 0, 0, 0)
        func mix(_ a: V4, _ b: V4, _ f: Float) -> V4 { a + (b-a) * f }
        func ray(_ angle: Float) -> V3 { x * cos(angle) + z * sin(angle) }
        func surface(_ role: RideSurface, since first: Int, in m: inout WorldMesh) {
            m.mapSurface(role, from: first, origin: origin, x: x, y: up, z: z)
        }
        // Adjacent rings can shift, flare or taper to a point. A shared
        // outline keeps the strata joined even on asymmetric rock faces.
        func band(_ m: inout WorldMesh, _ a: V3, _ r: Float, _ b: V3, _ R: Float,
                  _ color: V4, _ finish: V4, sides: Int = 8, irregular: Bool = false) {
            func edge(_ i: Int) -> V3 {
                let angle = 2 * Float.pi * Float(i % sides) / Float(sides)
                let v = ray(angle)
                return irregular ? v * (0.92 + 0.08 * sin(3 * angle + yaw)) : v
            }
            for i in 0..<sides {
                let u = edge(i), v = edge(i+1)
                m.quad(a+u*r, b+u*R, b+v*R, a+v*r, color, finish)
            }
        }
        let first = mesh.vertices.count
        switch shape.family {
        case .mesa:
            let h = 4 + 6.2*t, w = 3.2 + 1.8*detail
            let clay = mix(tint, V4(0.72,0.31,0.16,1), 0.24)
            let shadow = clay * V4(0.59,0.48,0.48,1)
            let sandstone = mix(clay, cream, 0.36)
            // Talus, incised ledges and an overhanging capstone.
            let waist = 0.41 + 0.18*detail
            let profile: [(Float,Float,V4)] = [
                (0,1,clay), (0.24,0.74,clay), (0.32,0.68,sandstone),
                (0.36,waist,shadow), (0.63,waist-0.05,clay),
                (0.67,waist-0.07,sandstone), (0.84,waist-0.12,shadow),
                (0.88,waist+0.04,shadow), (0.97,waist+0.02,clay),
                (1,waist-0.06,sandstone), (1,0,sandstone)
            ]
            func center(_ y: Float) -> V3 { origin + up*(h*y) + x*(0.13*w*y) }
            for (a,b) in zip(profile,profile.dropFirst()) {
                band(&mesh, center(a.0), w*a.1, center(b.0), w*b.1, b.2, cliff,
                     sides: 8 + o%3, irregular: true)
            }
            surface(.rock, since: first, in: &mesh)
        case .spruce:
            let h = 3.4 + 6.3*t, w = 1.45 + 0.98*detail
            band(&mesh, origin, w*0.14, origin+up*(h*0.84), 0.08, V4(0.38,0.16,0.07,1), matte)
            surface(.trunk, since: first, in: &mesh)
            let fir = mix(tint, V4(0.03,0.32,0.22,1), 0.62)
            let tiers = 3 + n%3
            for j in 0..<tiers {
                let f = Float(j)/Float(tiers)
                let base = origin + up*(h*(0.19+0.71*f))
                let peak = j == tiers-1 ? origin+up*h : base+up*(1.01*h/Float(tiers))
                let width = w*(1-0.78*f)
                let count = 12+2*(o%3)
                func bough(_ i: Int) -> V3 {
                    let angle = 2 * Float.pi * Float(i % count)/Float(count) + Float(j)*0.54
                    let long = i.isMultiple(of: 2)
                    return base + ray(angle)*(long ? width : width*0.62) - up*(long ? 0.048*h : 0)
                }
                func snowLine(_ a: V3) -> V3 {
                    let edge: Float = j == tiers-1 ? 0.36 : 0.48
                    return a+(peak-a)*edge
                }
                let needles = mesh.vertices.count
                let green = mix(fir, cream, f*0.19)
                for i in 0..<count {
                    let a = bough(i), b = bough(i+1)
                    mesh.triangle(base,a,b,fir*V4(0.53,0.58,0.61,1),matte)
                    mesh.quad(a,snowLine(a),snowLine(b),b,green,matte)
                }
                surface(.foliage, since: needles, in: &mesh)
                let snow = mesh.vertices.count
                for i in 0..<count {
                    let a = bough(i), b = bough(i+1)
                    mesh.triangle(snowLine(a),peak,snowLine(b),V4(0.83,0.94,1,1), matte)
                }
                surface(.snow, since: snow, in: &mesh)
            }
        case .crystal:
            let count = 4 + o%3
            let glass = V4(0.16,0.42,0.19,0)
            for i in 0..<count {
                let dir = ray(Float(i)*2.4)
                let center = i == 0
                let h = (3.1+4.6*t) * (center ? 1 : 0.36+0.09*Float(i))
                let w: Float = center ? 0.7+0.18*detail : 0.38+0.12*detail
                let foot = center ? origin : origin+dir*0.81
                let lean: Float = center ? 0.12 : 0.66 + 0.18*Float(i%3)
                let neck = foot + up*(0.74*h) + dir*lean
                let tip = foot + up*h + dir*(1.32*lean)
                let ice = mix(tint,glow,Float(i)*0.09)
                band(&mesh,foot,w*0.74,neck,w,ice,glass,sides:6)
                band(&mesh,neck,w,neck+up*(0.04*h),w*0.94,glow,lamp,sides:6)
                band(&mesh,neck+up*(0.04*h),w*0.94,tip,0,mix(ice,cream,0.4),glass,sides:6)
            }
        case .cactus:
            let h = 2.1+3.2*t, r = 0.35+0.24*detail
            let jade = mix(tint,V4(0.08,0.51,0.29,1),0.83)
            func stem(_ m: inout WorldMesh, _ bottom: V3, _ top: V3, _ radius: Float) {
                let start = m.vertices.count
                let shoulder = top-up*(radius*0.55)
                band(&m,bottom,radius*0.87,shoulder,radius,jade,matte,sides:10)
                band(&m,shoulder,radius,top,radius*0.61,jade,matte,sides:10)
                band(&m,top,radius*0.61,top+up*(radius*0.17),0,jade,matte,sides:10)
                surface(.foliage, since: start, in: &m)
                for j in 0..<5 {
                    let dir = ray(2*Float.pi*Float(j)/5)
                    m.tube(bottom+up*(radius*0.07)+dir*(radius*0.87),shoulder+dir*radius,
                           radius*0.064*scale,mix(jade,cream,0.36),matte,sides:4)
                }
            }
            stem(&mesh,origin,origin+up*h,r)
            for i in 0..<(2+o%2) {
                let dir = ray(Float(i)*2.72)
                let elbow = origin+up*(h*(0.29+0.14*Float(i)))
                let bend = elbow+dir*(0.89+r)
                let tip = bend+up*(h*0.37)
                let start = mesh.vertices.count
                mesh.tube(elbow,bend,r*scale*0.62,jade,matte)
                mesh.gem(bend,V3(repeating:r*scale*0.72),jade,matte)
                surface(.foliage, since: start, in: &mesh)
                stem(&mesh,bend,tip,r*0.69)
            }
            let bud = origin+up*(h+0.12*r)
            for j in 0..<6 {
                let petal = bud+ray(Float(j)*Float.pi/3)*(r*0.51)+up*(r*0.16)
                mesh.gem(petal,V3(0.37,0.59,0.37)*(r*scale),V4(1,0.11,0.27,1),enamel,sides:5)
            }
            mesh.gem(bud+up*(0.4*r),V3(repeating:r*scale*0.46),gold,enamel)
        case .lantern:
            let h = 3.1+3.2*t, reach = 1.02+0.48*detail
            let ink = V4(0.13,0.21,0.29,1)
            let top = origin+up*h
            band(&mesh,origin,0.36,origin+up*0.49,0.24,ink,steel)
            band(&mesh,origin+up*0.49,0.24,origin+up*0.58,0.24,gold,steel)
            band(&mesh,origin+up*0.58,0.24,top,0.13,ink,steel)
            band(&mesh,top,0.13,top,0.35,ink,steel)
            band(&mesh,top,0.35,top+up*0.32,0,tint,enamel)
            mesh.gem(top+up*0.32,V3(repeating:0.14*scale),gold,steel)
            for side: Float in [-1,1] {
                let joint = top-up*(side < 0 ? 0.22 : 0.49)
                let hook = joint+x*(reach*side)
                mesh.tube(joint,hook,0.084*scale,ink,steel)
                mesh.tube(joint-up*0.49,joint+x*(side*0.62),0.056*scale,gold,steel,sides:5)
                let roof = hook-up*0.31
                mesh.tube(hook,roof,0.039*scale,gold,steel,sides:5)
                band(&mesh,roof,0,roof,0.12,gold,steel)
                band(&mesh,roof,0.12,roof-up*0.23,0.57,ink,steel)
                band(&mesh,roof-up*0.23,0.57,roof-up*0.29,0.57,gold,steel)
                band(&mesh,roof-up*0.29,0.57,roof-up*0.29,0.39,ink,steel)
                let end = roof-up*(1.12+0.24*t)
                band(&mesh,roof-up*0.29,0.39,end,0.32,glow,lamp)
                for i in 0..<4 {
                    let dir = ray(Float(i)*Float.pi/2)
                    mesh.tube(roof-up*0.29+dir*0.39,end+dir*0.32,scale*0.04,tint,enamel,sides:4)
                }
                band(&mesh,end,0.32,end,0.42,gold,steel)
                band(&mesh,end,0.42,end-up*0.18,0.13,ink,steel)
                mesh.gem(end-up*0.29,V3(0.12,0.24,0.12)*scale,gold,steel)
            }
        case .confection:
            let h = 2.3+2.81*t, radius = 0.86+0.86*detail
            let crown = origin+up*h
            mesh.tube(origin,crown,0.13*scale,cream,enamel)
            let knot = crown-up*(radius+0.16)
            for side: Float in [-1,1] {
                let ribbon = V4(0.94,0.09,0.3,1)
                let wing = knot+x*(side*0.42)
                mesh.gem(wing,V3(0.42,0.31,0.25)*scale,ribbon,enamel)
                let tail = knot+x*(side*0.33)-up*min(0.51, h-radius-0.28)
                let fold = tail+up*0.12
                mesh.triangle(knot,tail-x*0.16,fold,ribbon,enamel)
                mesh.triangle(knot,fold,tail+x*0.16,ribbon,enamel)
            }
            mesh.gem(knot,V3(repeating:0.21*scale),gold,enamel)
            // Twist contrasting ribbons continuously over a rounded candy disc.
            let stripes = 8+2*(o%3)
            let berry = mix(tint,V4(0.91,0.05,0.29,1),0.36)
            func swirl(_ i: Int, _ j: Int) -> V3 {
                if j == 0 { return crown+z*(0.49*radius) }
                if j == 12 { return crown-z*(0.49*radius) }
                let angle = Float(j)*Float.pi/12
                let a = 2*Float.pi*Float(i%stripes)/Float(stripes) + sin(angle)*(1.3+t)
                let radial = x*cos(a)+up*sin(a)
                return crown + radial*(radius*sin(angle)) + z*(0.49*radius*cos(angle))
            }
            let shell = mesh.vertices.count
            for i in 0..<stripes {
                let stripe = i.isMultiple(of:2) ? berry : cream
                for j in 0..<12 {
                    mesh.quad(swirl(i,j),swirl(i,j+1),swirl(i+1,j+1),swirl(i+1,j),stripe,enamel)
                }
            }
            for i in shell..<mesh.vertices.count {
                let v=mesh.vertices[i].position
                let d=V3(v.x,v.y,v.z)-crown
                let gradient=d+z*(simd_dot(d,z)*3.165/(scale*scale))
                mesh.vertices[i].normal=V4(simd_normalize(gradient),0)
            }
        }
    }

    private static func scenery(_ m: inout WorldMesh,_ shape: SceneryVariant,_ p: V3,_ s: Float,_ color: V4,_ glow: V4) {
        let n=shape.silhouette,o=shape.ornament
        let variation=Float(n)/7
        let spin=Float(o)*0.76+Float(n)*0.18
        let sides=5+o%4
        let x=V3(cos(spin),0,sin(spin))
        let z=V3(-sin(spin),0,cos(spin))
        let warm=V4(0.74,0.34,0.14,1)
        let first = m.vertices.count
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
            m.mapSurface(.rock, from: first, origin: p)
        case .spruce:
            let h=(3.4+variation*6.3)*s
            let base=(1.45+Float(o)*0.14)*s
            m.tube(p,p+V3(0,h*0.80,0),base*0.14,warm,cliff,sides:5)
            m.mapSurface(.trunk, from: first, origin: p)
            let crownFirst = m.vertices.count
            for j in 0..<(2+n%3) {
                let tier=Float(j)
                m.gem(p+V3(0,h*(0.35+tier*0.15),0),
                      V3(base*(1-tier*0.16),h*0.28,base*(0.86-tier*0.12)),
                      color*V4(0.82+tier*0.12,0.94+tier*0.097,0.80+tier*0.15,1),cliff,sides:sides)
            }
            m.mapSurface(.foliage, from: crownFirst, origin: p)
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
            m.mapSurface(.foliage, from: first, origin: p)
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
    // Build all detailing into the same mesh range as the landmark. The
    // placement frame faces the approaching car and scales with the cluster.
    static func landmark(_ mesh: inout WorldMesh, _ design: RideLandmark, at origin: V3,
                         scale: Float, facing: V3, tint: V4, glow: V4, detailed: Bool = true) {
        switch (detailed, design) {
        case (true, .rockArch), (true, .sundae), (true, .orrery), (true, .gondola): break
        default:
            originalLandmark(&mesh, design, at: origin, scale: scale, facing: facing, tint: tint, glow: glow)
            guard detailed else { return }
        }
        let up = V3(0,scale,0), x = simd_cross(up,facing), z = facing*scale
        let brass = V4(1,0.59,0.12,1), ivory = V4(1,0.91,0.69,1)
        let navy = V4(0.035,0.095,0.17,1), cherry = V4(0.97,0.035,0.08,1)
        let glaze = V4(0.19,0.08,0,0), satin = V4(0.59,0.02,0,0)
        func p(_ a: Float, _ b: Float, _ c: Float = 0) -> V3 { origin + x*a + up*b + z*c }
        func radial(_ a: Float) -> V3 { x*cos(a) + z*sin(a) }
        func rod(_ a: V3, _ b: V3, _ r: Float, _ color: V4, _ material: V4 = steel) {
            mesh.tube(a,b,r*scale,color,material,sides:6)
        }
        func box(_ center: V3, _ a: Float, _ b: Float, _ c: Float, _ color: V4, _ material: V4 = satin) {
            mesh.block(center,x*a,up*b,z*c,color,material)
        }
        func ring(_ center: V3, _ a: V3, _ b: V3, _ radius: Float, _ color: V4, segments: Int = 24) {
            func rim(_ j: Int) -> V3 {
                let angle = Float(j % segments)*2*Float.pi/Float(segments)
                return center + a*cos(angle) + b*sin(angle)
            }
            for j in 0..<segments { rod(rim(j),rim(j+1),radius,color) }
        }
        // Seam-closed parallels for scoops, planets and turned pedestals.
        func band(_ center: V3, _ low: Float, _ r: Float, _ high: Float, _ R: Float,
                  _ color: V4, _ surface: V4, sides: Int = 16) {
            for j in 0..<sides {
                let a = radial(Float(j)*2*Float.pi/Float(sides))
                let b = radial(Float((j+1)%sides)*2*Float.pi/Float(sides))
                let bottom = center + up*low, top = center + up*high
                mesh.quad(bottom+a*r,top+a*R,top+b*R,bottom+b*r,color,surface)
            }
        }
        func sphere(_ center: V3, _ radius: Float, _ color: V4, _ surface: V4, sides: Int = 10) {
            let rows = sides/2
            for j in 0..<rows {
                let a = Float(j)*Float.pi/Float(rows), b = Float(j+1)*Float.pi/Float(rows)
                band(center,-radius*cos(a),j == 0 ? 0 : radius*sin(a),
                     -radius*cos(b),j == rows-1 ? 0 : radius*sin(b),color,surface,sides:sides)
            }
        }
        switch design {
        case .rockArch:
            // Split sandstone with an eroded opening, tilted strata and
            // individually cut voussoirs around the crown.
            let first = mesh.vertices.count
            let rust = V4(0.81,0.26,0.085,1), sand = V4(1,0.61,0.27,1)
            let umber = V4(0.47,0.115,0.06,1)
            for sign: Float in [-1,1] {
                let layers: [(Float,Float,Float,V4)] = [
                    (-0.62,0.97,1.22,rust),(0.85,0.79,1.13,rust),(1,0.76,1.1,sand),
                    (1.92,0.62,0.97,umber),(2.18,0.71,1.02,rust),(2.31,0.72,1.03,sand),
                    (2.55,0.58,0.93,umber),(3.56,0.71,1.01,rust),(3.74,0.84,1.07,sand),
                    (4.07,0.74,1.02,rust)
                ]
                func rim(_ j: Int, _ layer: (Float,Float,Float,V4)) -> V3 {
                    let a = Float(j%9)*2*Float.pi/9
                    let shift = 0.09*sin(layer.0*1.6+sign)
                    return p(sign*(1.97+shift)+layer.1*cos(a),layer.0+0.095*cos(a+sign),layer.2*sin(a))
                }
                for (a,b) in zip(layers,layers.dropFirst()) {
                    for j in 0..<9 { mesh.quad(rim(j,a),rim(j,b),rim(j+1,b),rim(j+1,a),b.3,cliff) }
                }
            }
            for j in 0..<13 {
                let a = Float(j)*Float.pi/13, b = Float(j+1)*Float.pi/13
                let key = j == 6
                func corner(_ angle: Float,_ outer: Bool,_ side: Float) -> V3 {
                    let radius: Float = outer ? (key ? 2.94 : 2.66+0.11*cos(angle*7)) : (key ? 1.12 : 1.39)
                    return p(radius*cos(angle),3.87+radius*sin(angle),side*(key ? 1.14 : 0.98))
                }
                let color = key ? sand : (j.isMultiple(of:2) ? rust : V4(0.94,0.39,0.14,1))
                for side: Float in [-1,1] {
                    mesh.quad(corner(a,false,side),corner(a,true,side),corner(b,true,side),corner(b,false,side),color,cliff)
                }
                for outer in [false,true] {
                    mesh.quad(corner(a,outer,1),corner(b,outer,1),corner(b,outer,-1),corner(a,outer,-1),
                              outer ? sand : umber,cliff)
                }
                if key {
                    for angle in [a,b] {
                        mesh.quad(corner(angle,false,1),corner(angle,true,1),corner(angle,true,-1),corner(angle,false,-1),rust,cliff)
                    }
                }
            }
            mesh.mapSurface(.rock,from:first,origin:origin,x:x,y:up,z:z)
        case .chalet:
            let cedar = V4(0.33,0.105,0.035,1), pine = V4(0.035,0.31,0.19,1)
            for side: Float in [-1,1] {
                for depth: Float in [-0.65,0.65] {
                    box(p(side*1.93,3,depth),0.053,0.46,0.32,glow,lamp)
                    box(p(side*2,3,depth),0.038,0.46,0.041,cedar)
                    box(p(side*2,3,depth),0.038,0.04,0.32,cedar)
                }
                let face = side*1.56
                box(p(0,0.84,face),0.44,0.84,0.06,cedar)
                box(p(0,1.18,side*1.64),0.23,0.23,0.04,glow,lamp)
                for a: Float in [-1.14,0,1.14] {
                    box(p(a,3,face),0.36,0.042,0.05,cedar)
                    for s: Float in [-1,1] {
                        box(p(a+s*0.445,3,face),0.092,0.53,0.05,pine)
                    }
                }
                for s: Float in [-1,1] {
                    box(p(s*1.12,1.1,face),0.29,0.35,0.06,glow,lamp)
                    box(p(s*1.12,1.1,side*1.64),0.035,0.37,0.03,cedar)
                    rod(p(0,6.11,side*1.83),p(s*2.21,3.71,side*1.83),0.105,cedar,satin)
                    rod(p(s*1.64,1.58,side*1.46),p(s*1.64,2.22,side*1.98),0.09,cedar,satin)
                }
                box(p(0,2.21,side*1.81),1.97,0.09,0.32,cedar)
                for k in -6...6 { box(p(Float(k)*0.31,2.48,side*2.03),0.055,0.28,0.055,cedar) }
                box(p(0,2.77,side*2.03),1.98,0.065,0.08,ivory)
                for k in -5...5 {
                    let a = Float(k)*0.39
                    let b = 6.04-abs(a)*1.08
                    sphere(p(a,b,side*1.92),0.115,k.isMultiple(of:2) ? glow : cherry,lamp,sides:6)
                }
            }
        case .lighthouse:
            ring(p(0,6.83),x*1.39,z*1.39,0.057,navy,segments:16)
            ring(p(0,6.49),x*1.39,z*1.39,0.034,brass,segments:16)
            for j in 0..<16 {
                let d = radial(Float(j)*Float.pi/8)*1.39
                rod(p(0,6.16)+d,p(0,6.83)+d,0.043,navy)
            }
            for j in 0..<4 {
                let a = Float(j)*Float.pi/2, d = radial(a), tangent = radial(a+Float.pi/2)
                let center = p(0,3.25)+d*1.25
                ring(center,tangent*0.26,up*0.26,0.069,brass,segments:12)
                sphere(center,0.237,navy,glaze,sides:8)
            }
            box(p(0,1.42,1.54),0.35,0.71,0.1,navy)
            box(p(0,1.66,1.66),0.19,0.21,0.03,glow,lamp)
            ring(p(0,7.4),x*1.19,z*1.19,0.064,brass,segments:16)
            rod(p(0,8.23),p(0,9.18),0.043,navy)
            mesh.triangle(p(0,9.18),p(1.02,8.92,0.14),p(0,8.69),cherry,satin)
        case .sundae:
            let wafer = V4(0.77,0.32,0.085,1), honey = V4(1,0.65,0.24,1)
            let fudge = V4(0.26,0.055,0.035,1)
            let scoop = tint*0.56 + V4(1,0.57,0.69,1)*0.44
            band(origin,-0.42,0.31,3.83,1.43,wafer,satin,sides:24)
            for j in 0..<9 {
                for sign: Float in [-1,1] {
                    func lattice(_ k: Int) -> V3 {
                        let t = Float(k)/10
                        let angle = Float(j)*2*Float.pi/9 + sign*log(1+3.6*t)*1.2
                        return p(0,-0.42+4.25*t)+radial(angle)*(0.33+1.12*t)
                    }
                    for k in 0..<10 { rod(lattice(k),lattice(k+1),0.043,honey,satin) }
                }
            }
            ring(p(0,3.8),x*1.44,z*1.44,0.135,honey)
            sphere(p(0,5.03),1.78,scoop,satin,sides:18)
            for j in 0..<12 {
                let d = radial(Float(j)*Float.pi/6)
                sphere(p(0,4.22)+d*1.51,0.39,scoop,satin,sides:8)
                let center = p(0,5.33)+d*1.75
                let tangent = simd_cross(V3(0,1,0),d)
                let slope: Float = j.isMultiple(of:2) ? 0.12 : -0.12
                rod(center-tangent*0.13-up*slope,center+tangent*0.13+up*slope,0.061,
                    [cherry,ivory,V4(0.04,0.76,0.69,1)][j%3],glaze)
            }
            band(origin,5.95,1.57,6.43,1.18,fudge,glaze)
            band(origin,6.43,1.18,6.86,0,fudge,glaze)
            for j in 0..<8 {
                let d = radial(Float(j)*Float.pi/4)
                let length: Float = j.isMultiple(of:2) ? 0.46 : 0.24
                let tip = p(0,5.99-length)+d*(1.55+length*0.42)
                rod(p(0,6.03)+d*1.46,tip,0.15,fudge,glaze)
                sphere(tip,0.15,fudge,glaze,sides:6)
            }
            for j in 0..<3 {
                let w = 0.91-Float(j)*0.21, h = 6.48+Float(j)*0.29
                band(origin,h,w*0.85,h+0.17,w,ivory,satin)
                band(origin,h+0.17,w,h+0.36,w*0.55,ivory,satin)
            }
            sphere(p(0,7.65),0.49,cherry,glaze,sides:12)
            rod(p(0,8),p(0.28,8.6),0.057,fudge,satin)
            mesh.gem(p(0.49,8.4),V3(0.4,0.15,0.19)*scale,V4(0.12,0.62,0.18,1),satin)
            for k in 0..<10 {
                let a = p(-0.83,5.81,-0.31), step = up*0.205-x*0.117
                rod(a+step*Float(k),a+step*Float(k+1),0.2,k.isMultiple(of:2) ? ivory : cherry,satin)
            }
        case .orrery:
            let core = p(0,5.4)
            band(origin,-0.42,1.47,0.61,1.28,navy,steel)
            band(origin,0.61,1.28,0.84,1.35,brass,steel)
            band(origin,0.84,1.35,1.3,0.56,tint,steel)
            band(origin,1.3,0.56,3.12,0.26,navy,steel)
            for j in 0..<10 {
                let d = radial(Float(j)*Float.pi/5)
                rod(p(0,1.28)+d*0.55,p(0,3.14)+d*0.25,0.063,brass)
            }
            sphere(p(0,3.12),0.39,brass,steel)
            rod(p(0,3.12),core,0.132,brass)
            sphere(core,0.97,glow,lamp,sides:16)
            for j in 0..<16 {
                let a = Float(j)*Float.pi/8
                let ray = x*cos(a)+up*sin(a), tangent = up*cos(a)-x*sin(a)
                let tip: Float = j.isMultiple(of:2) ? 1.51 : 1.24
                mesh.triangle(core+ray*0.88-tangent*0.14,core+ray*tip,core+ray*0.88+tangent*0.14,brass,steel)
            }
            for sign: Float in [-1,1] {
                let a = (x*0.79+up*(0.61*sign))*2.41
                let b = (up*0.79-x*(0.61*sign))*0.96+z*(2.2*sign)
                ring(core,a,b,0.073,sign>0 ? brass : ivory,segments:32)
                let planet = core+a*sign
                sphere(planet,0.49,sign>0 ? V4(0.19,0.77,0.96,1) : cherry,glaze,sides:12)
                if sign > 0 { ring(planet,x*0.71-up*0.19,z*0.73,0.067,brass,segments:16) }
                sphere(core-a*sign,0.29,tint,glaze)
                sphere(core+b,0.21,glow,lamp,sides:8)
            }
        case .gondola:
            box(p(-1.95,0.14),0.71,0.64,0.8,navy,cliff)
            box(p(-1.95,0.77),0.74,0.09,0.82,brass,steel)
            box(p(-0.24,7.48),2.31,0.24,0.56,navy,steel)
            for sign: Float in [-1,1] {
                let d = sign*0.33
                for j in 0..<5 {
                    let h = 0.82+1.3*Float(j)
                    rod(p(-2.38,h,d),p(-1.52,h+1.3,d),0.076,brass)
                    rod(p(-1.52,h,d),p(-2.38,h+1.3,d),0.076,brass)
                }
                for a: Float in [-2.38,-1.52] { rod(p(a,0.74,d),p(a,7.46,d),0.108,navy) }
                rod(p(-1.52,6.1,d),p(-0.48,7.42,d),0.113,navy)
            }
            let center = p(0.56,4.53)
            let glass = V4(0.08,0.41,0.58,1)
            // Wrap the glazing around the bevels of the suspended cabin.
            let outline: [(Float,Float)] = [(1.51,1.18),(-1.51,1.18),(-1.79,0.82),(-1.79,-0.82),
                                           (-1.51,-1.18),(1.51,-1.18),(1.79,-0.82),(1.79,0.82)]
            let shell: [(Float,Float,V4)] = [
                (-1.65,0,navy),(-1.65,0.74,navy),(-1.41,0.92,navy),(-1.14,1,cherry),
                (-0.73,1,cherry),(-0.55,1,ivory),(-0.43,1,cherry),(1.08,1,glass),
                (1.26,1,cherry),(1.42,1.04,ivory),(1.65,0.79,ivory),(1.65,0,ivory)
            ]
            for (a,b) in zip(shell,shell.dropFirst()) {
                func corner(_ j: Int,_ row: (Float,Float,V4)) -> V3 {
                    let (dx,dz) = outline[j%outline.count]
                    return center+up*row.0+(x*dx+z*dz)*row.1
                }
                for j in outline.indices {
                    mesh.quad(corner(j,a),corner(j,b),corner(j+1,b),corner(j+1,a),b.2,b.2 == glass ? glaze : satin)
                }
            }
            for (dx,dz) in outline {
                let post = center+x*dx+z*dz
                rod(post-up*0.45,post+up*1.15,0.051,navy)
            }
            for sign: Float in [-1,1] {
                let pane = center+z*(1.2*sign)
                for j: Float in [-1,0,1] {
                    let middle = pane+x*(1.06*j)
                    box(middle+up*0.94,0.46,0.052,0.03,ivory)
                    for shift: Float in [-0.16,0.03] {
                        let glint = middle+x*shift+up*0.27
                        rod(glint-up*0.34-x*0.14,glint+up*0.34+x*0.14,0.036,V4(0.5,0.91,1,1),glaze)
                    }
                }
                for side: Float in [-1,1] {
                    box(pane+x*(side*0.535),0.046,1.14,0.04,navy)
                    sphere(pane+x*(side*1.42)-up*1.02,0.14,glow,lamp,sides:8)
                    let axle = p(0.56+side*0.65,7.45,sign*0.6)
                    ring(axle,x*0.34,up*0.34,0.095,navy,segments:12)
                    sphere(axle,0.22,brass,steel,sides:8)
                    rod(axle,p(0.56,6.19,sign*0.6),0.074,navy)
                }
                box(pane-up*1.04,0.26,0.064,0.048,brass)
            }
        default: break
        }
    }

    private static func originalLandmark(_ mesh: inout WorldMesh, _ design: RideLandmark, at origin: V3,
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
        let first = mesh.vertices.count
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

            mesh.mapSurface(.rock, from: first, origin: origin)
        case .chalet:
            let wood = V4(0.45, 0.17, 0.07, 1)
            let snow = V4(0.93, 0.97, 1, 1)
            mesh.block(point(0, 0.58), right * 2, up * 1.1, front * 1.54, dark, cliff)
            mesh.block(point(0, 2.85), right * 1.91, up * 1.28, front * 1.45, wood, matte)
            // Miter both slopes on the same ridge. Overlapping angled boxes
            // put two coplanar end faces on each gable and fight for depth.
            let roof = mesh.vertices.count
            let pitch: Float = 1.08, thickness: Float = 0.13, run: Float = 2.25
            let rise = thickness * (1 + pitch * pitch)
            let ridge = point(0, 6.2 + rise), soffit = point(0, 6.2 - rise)
            for sign: Float in [-1, 1] {
                let eave = point(sign * run, 6.2 - run * pitch)
                let normal = (right * (sign * pitch) + up) * thickness
                let top = eave + normal, bottom = eave - normal
                let z = front * (sign * 1.86)
                // The center seam is shared, with no internal closing faces.
                mesh.quad(ridge+z, top+z, top-z, ridge-z, snow, matte)
                mesh.quad(soffit-z, bottom-z, bottom+z, soffit+z, snow, matte)
                mesh.quad(bottom+z, bottom-z, top-z, top+z, snow, matte)
                mesh.quad(soffit+z, bottom+z, top+z, ridge+z, snow, matte)
                mesh.quad(ridge-z, top-z, bottom-z, soffit-z, snow, matte)
            }
            mesh.mapSurface(.snow, from: roof, origin: origin)
            for sign: Float in [-1, 1] {
                let z = sign * 1.45
                mesh.triangle(point(-1.91 * sign, 4.13, z), point(1.91 * sign, 4.13, z),
                              point(0, 6.21, z), wood, matte)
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
            let reservoir = mesh.vertices.count
            band(4.16, 1.68, 7.07, 1.91, wood, matte, sides: 32)
            mesh.mapSurface(.trunk, from: reservoir, origin: origin, x: right, y: up, z: front)
            for y: Float in [4.38, 5.62, 6.83] {
                let radius = 1.72 + (y - 4.16) * 0.08
                band(y, radius, y + 0.15, radius, dark, steel, sides: 32)
            }
            band(7.04, 1.89, 7.06, 2.39, dark, matte)
            band(7.06, 2.39, 8.31, 0, red, steel, sides: 24)
            for i in 0..<12 {
                let theta = Float(i)*Float.pi/6
                let dir = right*cos(theta)+front*sin(theta)
                mesh.tube(point(0,7.06)+dir*2.39, point(0,8.31),0.027*scale,dark,steel,sides:5)
                for y: Float in [4.45,5.69,6.90] {
                    mesh.gem(point(0,y)+dir*(1.72+(y-4.23)*0.08), V3(repeating:scale*0.05),gold,steel,sides:5)
                }
            }

        case .snowman:
            let snow = V4(0.92, 0.97, 1, 1)
            func snowball(_ y: Float, _ r: Float) {
                let first = mesh.vertices.count
                let center = point(0,y)
                for j in 0..<12 {
                    let a = Float(j-6) * Float.pi/12, b = a + Float.pi/12
                    band(y+r*sin(a), max(0,r*cos(a)), y+r*sin(b), max(0,r*cos(b)), snow,matte,sides:20)
                }
                for i in first..<mesh.vertices.count {
                    let v = mesh.vertices[i].position
                    mesh.vertices[i].normal = V4(simd_normalize(V3(v.x,v.y,v.z)-center),0)
                }
                mesh.mapSurface(.snow, from: first, origin: center, x: right, y: up, z: front)
            }
            snowball(1.19, 1.82)
            snowball(3.55, 1.37)
            snowball(5.56, 1.12)
            for side: Float in [-1, 1] {
                mesh.tube(point(side, 3.73), point(side * 2.84, 4.94), 0.095 * scale, dark, matte)
                mesh.tube(point(side * 2.28, 4.56), point(side * 2.29, 5.22), 0.061 * scale, dark, matte)
                mesh.gem(point(side * 0.38, 5.82, 0.99), V3(repeating: 0.13 * scale), dark, matte)
            }
            for y: Float in [3.06,3.61,4.16] {
                let depth = sqrt(1.37*1.37-(y-3.55)*(y-3.55))
                mesh.gem(point(0,y,depth),V3(repeating:scale*0.115),dark,steel)
            }
            for i in -3...3 {
                let x = Float(i)*0.145, y = 5.16+x*x*0.65
                let depth = sqrt(1.12*1.12-x*x-(y-5.56)*(y-5.56))
                mesh.gem(point(x,y,depth),V3(repeating:scale*0.062),dark,matte)
            }
            band(4.46, 1.09, 4.88, 1.04, red, matte,sides:20)
            mesh.block(point(-0.65, 4.05, 1.13), right * 0.23, up * 0.69, front * 0.09, red, matte)
            mesh.tube(point(0, 5.51, 0.97), point(0.39, 5.42, 1.79), 0.15 * scale, gold, matte)
            band(6.33, 1.36, 6.46, 0.93, dark, matte, sides:24)
            band(6.46, 0.93, 6.77, 0.93, red, matte, sides:24)
            band(6.77, 0.93, 7.68, 0.93, dark, matte, sides:24)
            band(7.68, 0.93, 7.69, 0, dark, matte, sides:24)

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

        case .balloon:
            // A grounded wicker basket and four taut lines under a striped envelope.
            let ochre = V4(0.64, 0.29, 0.08, 1)
            mesh.block(point(0, 0.36), right * 0.82, up * 0.95, front * 0.68, ochre, matte)
            mesh.block(point(0, 1.22), right * 0.93, up * 0.12, front * 0.76, gold, matte)
            mesh.mapSurface(.wicker, from: first, origin: origin, x: right, y: up, z: front)
            for x: Float in [-1, 1] {
                for z: Float in [-1, 1] {
                    mesh.tube(point(x * 0.79, 1.28, z * 0.6), point(x * 0.55, 2.72, z * 0.45),
                              scale * 0.055, dark, matte, sides: 5)
                }
            }
            mesh.gem(point(0, 2.29), V3(0.31, 0.59, 0.31) * scale, gold, lamp)
            let envelope = mesh.vertices.count
            let profile: [(y: Float, radius: Float)] = [
                (2.58, 0.77), (3.32, 1.25), (4.87, 2.4), (5.97, 2.71),
                (7.02, 2.4), (7.85, 1.61), (8.25, 0.65), (8.31, 0)
            ]
            func panel(_ i: Int, _ j: Int) -> V3 {
                let angle = Float(i % 16) * Float.pi / 8
                let ring = profile[j]
                return point(ring.radius * cos(angle), ring.y, ring.radius * sin(angle))
            }
            for i in 0..<16 {
                let fabric = [red, cream, gold, cream][i % 4]
                for j in 0..<(profile.count - 1) {
                    mesh.quad(panel(i, j), panel(i, j+1), panel(i+1, j+1), panel(i+1, j),
                              j == 0 ? ochre : fabric, matte)
                }
            }

            mesh.mapSurface(.cloth, from: envelope, origin: origin, x: right, y: up, z: front)
        case .crossedSkis:
            // The skis cross at separate depths. Turned tips and bindings face the rider.
            let snow = V4(0.92, 0.98, 1, 1)
            band(-0.64, 2.75, 0.54, 2.46, snow, matte)
            band(0.54, 2.46, 1.16, 0, snow, matte)
            mesh.mapSurface(.snow, from: first, origin: origin)
            for sign: Float in [-1, 1] {
                let center = point(0, 3.82, sign * 0.26)
                let along = up * 0.868 + right * (sign * 0.496)
                let across = right * 0.868 - up * (sign * 0.496)
                let lacquer = sign > 0 ? red : V4(0.04, 0.36, 0.68, 1)
                mesh.block(center, across * 0.43, along * 4.25, front * 0.115, lacquer, matte)
                for y: Float in [-3.2, 3.21, 3.61] {
                    mesh.block(center + along * y, across * 0.44, along * 0.105, front * 0.13, snow, matte)
                }
                for y: Float in [-2.06, -1.35] {
                    mesh.block(center + along * y + front * 0.24, across * 0.37,
                               along * 0.16, front * 0.19, dark, steel)
                }
                let bend = along + front * 0.74
                let tip = center + along * 4.2 + bend * 0.36
                mesh.block(tip, across * 0.43, bend * 0.4, (front - along * 0.74) * 0.1, lacquer, matte)
                mesh.triangle(tip + bend * 0.39 - across * 0.43, tip + bend * 0.39 + across * 0.43,
                              tip + bend * 0.79, lacquer, matte)
            }

        case .lanternGate:
            // Twin vermilion piles, an open lintel and a suspended ribbed lantern.
            let lacquer = V4(0.77, 0.11, 0.045, 1)
            for side: Float in [-1, 1] {
                let x = side * 1.93
                mesh.block(point(x, 0.33), right * 0.52, up * 0.94, front * 0.53, dark, cliff)
                mesh.block(point(x, 3.93), right * 0.31, up * 3.05, front * 0.37, lacquer, matte)
                for y: Float in [1.34, 6.65] {
                    mesh.block(point(x, y), right * 0.4, up * 0.14, front * 0.44, gold, steel)
                }
                mesh.block(point(side * 2.4, 7.41), right * 0.62 + up * (0.21 * side),
                           up * 0.22, front * 0.61, dark, matte)
            }
            mesh.block(point(0, 7.19), right * 1.82, up * 0.22, front * 0.61, dark, matte)
            mesh.block(point(0, 6.91), right * 2.72, up * 0.14, front * 0.47, lacquer, matte)
            mesh.block(point(0, 5.88), right * 2.61, up * 0.18, front * 0.29, lacquer, matte)
            mesh.block(point(0, 6.36), right * 0.26, up * 0.54, front * 0.31, gold, steel)
            mesh.tube(point(0, 4.92), point(0, 5.8), 0.08 * scale, dark, steel)
            band(4.75, 0.51, 5, 0.51, dark, matte)
            band(4.32, 1.02, 4.75, 0.51, glow, lamp)
            band(3.22, 1.02, 4.32, 1.02, glow, lamp)
            for y: Float in [3.23, 3.75, 4.27] { band(y, 1.04, y + 0.06, 1.04, red, matte) }
            band(2.79, 0.51, 3.22, 1.02, glow, lamp)
            band(2.6, 0.51, 2.79, 0.51, dark, matte)
            band(1.63, 0.24, 2.61, 0.07, red, matte)

        case .birthdayCake:
            // Two tiers with a scalloped icing edge and three striped candles.
            let berry = V4(0.91, 0.12, 0.34, 1)
            let mint = V4(0.15, 0.79, 0.69, 1)
            band(-0.64, 2.72, 0.62, 2.88, gold, steel, sides: 16)
            band(0.62, 2.88, 0.71, 2.44, cream, matte, sides: 16)
            for tier in 0..<2 {
                let base: Float = tier == 0 ? 0.7 : 3.06
                let r: Float = tier == 0 ? 2.44 : 1.58
                let icing = tier == 0 ? berry : mint
                band(base, r, base + 0.92, r, icing, matte, sides: 16)
                band(base + 0.92, r, base + 1.22, r, cream, matte, sides: 16)
                band(base + 1.22, r, base + 2.02, r, icing, matte, sides: 16)
                band(base + 2.02, r, base + 2.36, r + 0.09, cream, matte, sides: 16)
                band(base + 2.36, r + 0.09, base + 2.36, 0, cream, matte, sides: 16)
                for i in 0..<16 {
                    let a = Float(i) * Float.pi / 8
                    let drop = point(r * cos(a), base + 2.04, r * sin(a))
                    mesh.gem(drop, V3(0.24, i.isMultiple(of: 2) ? 0.69 : 0.43, 0.24) * scale, cream, matte)
                }
            }
            for x: Float in [-0.99, 0, 0.99] {
                let stem = point(x, 5.37)
                let height: Float = x == 0 ? 2.02 : 1.36
                let tip = stem + up * height
                mesh.tube(stem, tip, 0.21 * scale, berry, matte)
                for i in 1...3 {
                    let stripe = stem + up * (height * Float(i) / 4)
                    mesh.tube(stripe, stripe + up * 0.14, 0.22 * scale, cream, matte)
                }
                mesh.tube(tip, tip + up * 0.28, 0.055 * scale, dark, matte, sides: 5)
                mesh.gem(tip + up * 0.51, V3(0.31, 0.59, 0.31) * scale, gold, lamp)
            }

        case .hourglass:
            // Two faceted bulbs linked by a filament, framed by four gold stays.
            let violet = V4(0.34, 0.13, 0.65, 1)
            band(-0.64, 2.45, 0.66, 2.66, violet, cliff, sides: 8)
            band(0.66, 2.66, 1, 2.46, gold, steel, sides: 8)
            band(1, 2.46, 1, 0, violet, steel, sides: 8)
            for side: Float in [-1, 1] {
                for z: Float in [-0.69, 0.69] {
                    let x = 2.09 * side
                    mesh.tube(point(x, 0.91, z), point(x, 7.48, z), 0.097 * scale, gold, steel, sides: 6)
                    mesh.gem(point(x, 4.2, z), V3(0.26, 0.56, 0.26) * scale, glow, lamp, sides: 6)
                }
            }
            for sign: Float in [-1, 1] {
                func level(_ h: Float) -> Float { 4.2 + h * sign }
                band(level(0.32), 0.2, level(2.21), 1.72, tint, steel, sides: 8)
                band(level(2.21), 1.72, level(2.77), 1.72, glow, lamp, sides: 8)
                band(level(2.77), 1.72, level(3.2), 1.28, tint, steel, sides: 8)
                band(level(0.32), 0.2, level(0.32), 0, gold, steel, sides: 8)
            }
            band(3.85, 0.085, 4.55, 0.085, glow, lamp, sides: 6)
            band(7.4, 0, 7.4, 2.46, violet, steel, sides: 8)
            band(7.4, 2.46, 7.74, 2.66, gold, steel, sides: 8)
            band(7.74, 2.66, 8.22, 0, violet, steel, sides: 8)
        }
    }
}


// A separate choice keeps the original five random draws and all old seeds stable.
struct RideBackdrop: RawRepresentable, Hashable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }
    static let christmas = Self(rawValue: "christmas")
    static let choices = RideScenery.allCases.map { Self(rawValue: $0.rawValue) } + [.christmas]
    var title: String { RideScenery(rawValue: rawValue)?.title ?? tr("Christmas") }
}

extension CoasterWorld {
    struct CookieStop {
        let station: Double
        let center, facing: V3
        let phase: Float
    }

    static func cookieStops(on track: CoasterTrack, look: RideAppearance) -> [CookieStop] {
        guard look.backdrop == .christmas else { return [] }
        var stops = [CookieStop]()
        for slot in 0..<Int(track.length / 175) {
            let start = -170.0 - Double(slot) * 175
            let sign: Float = RideRandom.unit(look.seed, slot, 612) < 0.5 ? -1 : 1
            for step in 0..<12 {
                let d = start - Double(step / 2) * 14
                guard d > -track.length + 90, !track.reserved(d, margin: 25),
                      track.inversion(at: d) == 0 else { continue }
                let f = track.frame(at: d)
                let side = simd_normalize(simd_cross(V3(0,1,0), f.forward))
                let p = f.position + side * (step.isMultiple(of: 2) ? sign * 11 : -sign * 11)
                let eye = track.point(at: d - 18)
                let center = V3(p.x, max(ground(p.x,p.z,.alpine)+1, eye.y-0.65), p.z)
                // Entire snowy porch, including its lights, fits a 5.8 m disc.
                guard track.minimumClearance(at: center, count: 2048) > 10,
                      track.runoutClearance(at: center) > 28 else { continue }
                let face = simd_normalize(V3(eye.x-p.x,0,eye.z-p.z))
                let phase = RideRandom.unit(look.seed, slot, 613) * 15
                stops.append(.init(station: d, center: center, facing: face, phase: phase))
                break
            }
        }
        return stops
    }

    private static func cookiePorch(_ mesh: inout WorldMesh, _ stop: CookieStop) {
        let up = V3(0,1,0), z = stop.facing, x = simd_cross(up,z)
        func point(_ a: Float, _ b: Float, _ c: Float) -> V3 { stop.center + x*a + up*b + z*c }
        let red = V4(0.84,0.025,0.032,1), green = V4(0.018,0.32,0.135,1)
        let sugar = V4(1,0.94,0.79,1), gold = V4(1,0.56,0.06,1)
        let timber = V4(0.28,0.078,0.032,1), matte = V4(0.84,0,0.03,0)
        for side: Float in [-1,1] {
            for depth: Float in [-1,1] {
                let p = point(side*4,-0.44,depth*1.65)
                let foot = V3(p.x,ground(p.x,p.z,.alpine)-0.4,p.z)
                mesh.tube(foot,p,0.30,timber,matte)
            }
        }
        mesh.block(point(0,-0.53,0),x*5,up*0.42,z*2.6,red,matte)
        let snowStart = mesh.vertices.count
        mesh.block(point(0,-0.14,0),x*5.1,up*0.14,z*2.68,sugar,matte)
        for i in snowStart..<mesh.vertices.count {
            let v = mesh.vertices[i]
            let d = V3(v.position.x,v.position.y,v.position.z) - stop.center
            mesh.vertices[i].material = V4(simd_dot(d,x),simd_dot(d,z),stop.phase,-1)
        }
        for sign: Float in [-1,1] {
            mesh.tube(point(sign*4,-4.4,1.65),point(0,-0.78,1.65),0.15,timber,matte)
            mesh.tube(point(sign*4,-4.4,-1.65),point(0,-0.78,-1.65),0.15,timber,matte)
        }
        for j in -10...10 {
            let a = Float(j)*0.47
            let b = -0.38 - 0.25*abs(sin(a*1.34))
            mesh.gem(point(a,b,2.68), V3(repeating: 0.13), [gold,green,red][(j+10)%3], lamp)
        }
        // Frosted fir and wrapped presents mark the two ends of his walk.
        mesh.tube(point(-4,0,-0.74),point(-4,2.1,-0.74),0.19,timber,matte)
        for i in 0..<3 {
            let y = Float(i)*0.89
            let r = 1.06 - Float(i)*0.17
            for j in 0..<12 {
                let a = Float(j)*Float.pi/6, b = Float(j+1)*Float.pi/6
                let top = point(-4,y+1.98,-0.74)
                let l = point(-4+cos(a)*r,y+0.25,-0.74+sin(a)*r)
                let h = point(-4+cos(b)*r,y+0.25,-0.74+sin(b)*r)
                mesh.triangle(h,l,top,green,matte)
                let cap = point(-4,y+2.04,-0.74)
                let a1 = simd_mix(l,top,V3(repeating: j.isMultiple(of: 2) ? 0.38 : 0.53))
                let b1 = simd_mix(h,top,V3(repeating: j.isMultiple(of: 2) ? 0.53 : 0.38))
                mesh.triangle(b1+up*0.065,a1+up*0.065,cap,sugar,matte)
                if j.isMultiple(of: 2) { mesh.gem(l,V3(repeating: 0.12), i==1 ? red : gold,lamp) }
            }
        }
        mesh.gem(point(-4,3.85,-0.74),V3(0.29,0.42,0.29),gold,lamp)
        for i in 0...1 {
            let p = point(4,i == 0 ? 0.62 : 0.43,i == 0 ? -0.76 : 0.52)
            let s: Float = i == 0 ? 0.62 : 0.43
            mesh.block(p,x*s,up*s,z*s,i == 0 ? green : red,matte)
            mesh.block(p,x*0.105,up*(s+0.02),z*(s+0.02),gold,matte)
            mesh.block(p,x*(s+0.02),up*0.095,z*(s+0.02),gold,matte)
        }

        // The shader animates this small articulated mesh in porch coordinates.
        // Store rest position, joint, heading and time offset in unused channels.
        let dough = V4(0.72,0.265,0.067,1), cocoa = V4(0.046,0.012,0.006,1)
        var joint: Float = 0
        func oval(_ p: V3, _ radius: V3, _ color: V4, _ n: Int = 8) {
            let base = UInt32(mesh.vertices.count)
            for i in 0...n/2 {
                let a = Float(i)*2*Float.pi/Float(n)
                for j in 0..<n {
                    let b = Float(j)*2*Float.pi/Float(n)
                    let v = V3(cos(b)*sin(a),cos(a),sin(b)*sin(a))
                    let q = p + radius*v
                    let normal = simd_normalize(v/radius)
                    let world = point(q.x,q.y,q.z)
                    mesh.vertices.append(.init(position: V4(world,stop.phase), normal: V4(normal,atan2(z.x,z.z)),
                        pigment: color, surface: V4(0.73,0,0.12,8), material: V4(q,joint)))
                    if i == 0 { continue }
                    let l = base + UInt32((i-1)*n+j), r = base + UInt32((i-1)*n+(j+1)%n)
                    let row = UInt32(n)
                    mesh.indices += [l,r,l+row,r,r+row,l+row]
                }
            }
        }
        oval(V3(0,1.78,0),V3(0.84,1.04,0.39),dough,16)
        for i in 0..<3 { oval(V3(0,1.38+Float(i)*0.39,0.38),V3(repeating: 0.125),[green,gold,red][i]) }
        for side: Float in [-1,1] {
            joint = side
            oval(V3(side*0.52,0.83,0),V3(0.405,0.78,0.34),dough,12)
            oval(V3(side*0.56,0.23,0.09),V3(0.43,0.23,0.40),dough)
            oval(V3(side*0.53,0.48,0),V3(0.395,0.09,0.34),sugar)
            joint = 2*side
            oval(V3(side*1.03,2.13,0),V3(0.82,0.35,0.31),dough,12)
            oval(V3(side*1.38,2.13,0),V3(0.095,0.34,0.305),sugar)
        }
        joint = 3
        oval(V3(0,3.24,0),V3(1.015,0.985,0.43),dough,24)
        for side: Float in [-1,1] {
            oval(V3(side*0.36,3.37,0.415),V3(0.105,0.145,0.065),cocoa)
            oval(V3(side*0.36-0.025,3.42,0.474),V3(repeating: 0.032),sugar)
            oval(V3(side*0.62,3.07,0.33),V3(0.155,0.10,0.048),V4(1,0.16,0.095,1))
        }
        for i in -7...7 {
            let a = Float(i)*0.053
            oval(V3(a,2.85+1.22*a*a,0.40),V3(repeating: 0.054),sugar,6)
        }
        oval(V3(0,4.04,0),V3(0.85,0.52,0.395),red,16)
        oval(V3(0,3.84,0),V3(0.91,0.145,0.405),sugar,16)
        oval(V3(0.68,4.32,0),V3(repeating: 0.25),sugar,12)
        oval(V3(0,2.47,0),V3(0.78,0.17,0.425),red,12)
        oval(V3(0.54,2.14,0.37),V3(0.16,0.41,0.09),red)
    }
}


extension CoasterWorld {
    enum Tree: CaseIterable { case palm, acacia, birch, cedar, willow, blossom, cypress, umbrella }
    enum Animal: CaseIterable { case fox, rabbit, deer, bear, crane, duck }
    // Stable animation IDs shared with visitorPose in CountdownWorld.metal.
    enum Visitor: Int, CaseIterable {
        case snowman = 10, cupid, pumpkin, yeti, sasquatch, leprechaun, turkey, reindeer, car, elf

        static func cast(for look: RideAppearance) -> [Visitor] {
            switch look.scenery {
            case .sandstone: return [.car, .turkey]
            case .alpine: return look.backdrop == .christmas ? [.elf, .reindeer, .snowman] : [.yeti, .sasquatch]
            case .lanterns: return [.leprechaun, .turkey]
            case .candy: return [.cupid, .car]
            case .crystal: return [.pumpkin, .yeti]
            }
        }
    }

    struct Grove: Equatable {
        let visitor: Visitor?
        let center: V3
        let facing: V3
        let station: Double
        let seed: UInt64
        let tree: Tree
        let animal: Animal
        let falls: Bool
        let pool: Bool
        let groundY: Float
    }

    // Search both shoulders, reserving a whole hillside at once. Existing
    // landmarks, portals, cookie porches and the finish retain priority.
    static func groves(on track: CoasterTrack, look: RideAppearance, props: [Prop], stops: [CookieStop]) -> [Grove] {
        guard look.groveVersion == 1 || look.groveVersion == 2 else { return [] }
        let trees: [Tree], animals: [Animal]
        switch look.scenery {
        case .sandstone: trees = [.palm,.acacia,.palm]; animals = [.fox,.rabbit,.crane]
        case .alpine:
            trees = look.backdrop == .christmas ? [.cedar,.birch,.cedar] : [.birch,.cedar,.willow]
            animals = look.backdrop == .christmas ? [.deer,.rabbit,.fox] : [.bear,.deer,.duck]
        case .lanterns: trees = [.willow,.blossom,.cypress]; animals = [.crane,.duck,.deer]
        case .candy: trees = [.umbrella,.blossom,.palm]; animals = [.rabbit,.bear,.duck]
        case .crystal: trees = [.cypress,.umbrella,.willow]; animals = [.fox,.deer,.crane]
        }
        let path = (0..<2048).map { track.point(at: Double($0) * track.length / 2048) }
        let cast = Visitor.cast(for: look)
        var sites = [Grove]()
        for slot in 0..<Int((track.length-270)/62) {
            let seed = RideRandom.mix(look.seed &+ UInt64(slot) &* 313 &+ 0x1A91)
            for attempt in 0..<16 {
                let d = -195 - Double(slot)*62 + Double((attempt/4)*13-19)
                let side: Float = (attempt + Int(seed & 1)).isMultiple(of: 2) ? 1 : -1
                let f = track.frame(at: d)
                let right = simd_normalize(simd_cross(V3(0,1,0),f.forward))
                let p = f.position + right*side*(attempt%4 < 2 ? 18 : 26)
                func near(_ q: V3, _ r: Float) -> Bool {
                    let delta = SIMD2(p.x-q.x,p.z-q.z)
                    return simd_length_squared(delta) < r*r
                }
                guard track.runoutClearance(at: p) > 35,
                      !props.contains(where: { near($0.position, $0.radius+12) }),
                      !stops.contains(where: { near($0.center, 18) }),
                      !sites.contains(where: { near($0.center, 25) }),
                      !path.contains(where: { near($0,17) }) else { continue }
                let groundY = ground(p.x,p.z,look.scenery)
                let eye = track.point(at: d-26)
                let facing = simd_normalize(V3(eye.x-p.x,0,eye.z-p.z))
                let i = sites.count
                let falls = i%4 == 0
                let height = min(16,max(4,eye.y-groundY-3))
                // Keep every fourth dry clearing for ordinary wildlife.
                let stop = i/4
                let hosted = look.groveVersion == 2 && i%4 == 2 && stop%4 != 3
                let visit = stop - stop/4
                let offset = look.backdrop == .christmas ? 0 : Int(look.seed%UInt64(cast.count))
                let visitor = hosted ? cast[(visit + offset)%cast.count] : nil
                let tall = hosted || falls || (i%3 == 1 && i%2 == 0)
                var y = groundY + (tall ? height : 1.0 + min(6,height)*RideRandom.unit(seed,0,3)*0.72)
                if hosted {
                    // Frame the visitor from an approaching train on grades, too.
                    let camera = track.camera(at: d-31)
                    let view = camera.target-camera.eye
                    let forward = simd_normalize(SIMD2(view.x,view.z))
                    let distance = simd_dot(SIMD2(p.x-camera.eye.x,p.z-camera.eye.z),forward)
                    let pitch = view.y / max(1,simd_length(SIMD2(view.x,view.z)))
                    let level = camera.eye.y + distance*pitch - 4
                    y = min(groundY+19,max(groundY+2,level))
                }
                let tree = trees[(i+Int(look.seed%3))%trees.count]
                let animal = animals[(i/3 + i + Int((look.seed >> 4)%3))%animals.count]
                sites.append(Grove(visitor: visitor, center: V3(p.x,y,p.z), facing: facing, station: d, seed: seed,
                                   tree: tree, animal: animal, falls: falls, pool: falls || i%2 == 1, groundY: groundY))
                break
            }
        }
        return sites
    }

    // All geometry lives in a local frame aimed toward the approaching train.
    // Indexed ellipsoids share normals along the seams, including at the poles.
    private static func grove(_ mesh: inout WorldMesh, _ site: Grove, look: RideAppearance) {
        let y = V3(0,1,0), z = site.facing, x = simd_cross(y,z)
        let winter = look.backdrop == .christmas
        let style = look.scenery
        let night = style == .crystal || style == .lanterns
        let matte = V4(0.81,0,0.025,0), rock = V4(0.91,0,0,2), water = V4(0.16,0.22,0.16,3)
        let snow = V4(0.95,1,1,1), bark = V4(0.24,0.095,0.045,1)
        let amber = V4(1,0.54,0.045,1), rose = V4(1,0.11,0.29,1)
        let soil, turf, leaf, blossom, lake: V4
        switch style {
        case .sandstone:
            soil = V4(0.59,0.18,0.065,1); turf = V4(0.89,0.48,0.17,1)
            leaf = V4(0.17,0.43,0.105,1); blossom = rose; lake = V4(0.02,0.49,0.51,1)
        case .alpine:
            soil = V4(0.32,0.30,0.28,1); turf = winter ? snow : V4(0.28,0.52,0.115,1)
            leaf = V4(0.045,0.32,0.14,1); blossom = winter ? rose : V4(0.61,0.29,1,1)
            lake = V4(0.03,0.37,0.68,1)
        case .lanterns:
            soil = V4(0.19,0.20,0.31,1); turf = V4(0.04,0.36,0.3,1)
            leaf = V4(0.04,0.48,0.37,1); blossom = V4(1,0.36,0.54,1); lake = V4(0.015,0.24,0.42,1)
        case .candy:
            soil = V4(0.59,0.21,0.29,1); turf = V4(1,0.58,0.72,1)
            leaf = V4(0.11,0.72,0.49,1); blossom = V4(0.98,0.17,0.52,1); lake = V4(0.13,0.69,0.8,1)
        case .crystal:
            soil = V4(0.19,0.11,0.32,1); turf = V4(0.31,0.18,0.51,1)
            leaf = V4(0.055,0.49,0.58,1); blossom = V4(0.89,0.24,1,1); lake = V4(0.08,0.19,0.65,1)
        }
        let luminous = V4(0.53,0,night ? 0.95 : 0.16,0)
        func rand(_ i: Int) -> Float { RideRandom.unit(site.seed,i,967) }
        func point(_ a: Float, _ b: Float, _ c: Float) -> V3 { site.center+x*a+y*b+z*c }
        func shade(_ color: V4, _ k: Float) -> V4 { color*V4(k,k,k,1) }
        func oval(_ p: V3, _ r: V3, _ color: V4, _ surface: V4, _ n: Int = 6) {
            mesh.ellipsoid(x,z,p,r,color,surface,n)
        }

        // Irregular contour bands form a rounded knoll, terraced bluff or island.
        let depth = site.center.y - site.groundY
        let terraces = site.falls || depth > 6
        let rings: [(Float,Float)]
        if terraces {
            rings = [(1,-depth-3),(0.86,-depth*0.55),(0.81,-depth*0.53),(0.74,-0.58),(0.68,0)]
        } else {
            rings = [(1,-depth-1),(0.96,-depth*0.72),(0.85,-depth*0.32),(0.74,-depth*0.08),(0.64,0)]
        }
        func edge(_ i: Int, _ j: Int) -> V3 {
            let a = Float(i%24)*Float.pi/12
            let radius = (10.15+rand(i%24)*1.4)*rings[j].0
            let ripple = sin(3*a+rand(12)*6) * min(depth,5) * 0.068
            let rise = j == 4 ? 0 : ripple
            return point(cos(a)*radius,rings[j].1+rise,sin(a)*radius)
        }
        for i in 0..<24 {
            for j in 0..<4 {
                let green = j==3 || (!terraces && j>0)
                let base = green ? turf : soil
                mesh.quad(edge(i,j),edge(i,j+1),edge(i+1,j+1),edge(i+1,j),
                          shade(base,0.84+rand(i+j)*0.19),green ? matte : rock)
            }
            mesh.triangle(site.center, edge(i+1,4),edge(i,4),turf,matte)
        }
        if site.pool {
            oval(point(0,0.025,1.5),V3(3.2,0.085,2.65),lake,water,16)
            for i in 0..<14 {
                let a = Float(i)*Float.pi/7
                if site.falls && abs(cos(a)) < 0.47 && sin(a)>0 { continue }
                let p = point(3.15*cos(a),0.06,1.5+2.62*sin(a))
                oval(p,V3(0.59,0.21+0.31*rand(i),0.46),shade(soil,1.32),rock)
            }
        }
        if site.falls {
            // A continuous spillway with a foamy lip and a plunge pool.
            let bottom = point(0,-depth,10)
            let foot = V3(bottom.x,ground(bottom.x,bottom.z,style)+0.13,bottom.z)
            let landing = foot.y - site.center.y
            let path: [(Float,Float)] = [(2.6,0.09),(7.8,0.13),(8.55,-0.22),(9.75,landing*0.49),(10.35,landing)]
            for sign: Float in [-1,1] {
                for i in 0..<4 {
                    let t = Float(i)/4
                    let p = point(sign*(2.9+rand(i)),landing*t-1.4,6.4+2*t)
                    oval(p,V3(1.6+rand(i),1.63,1.7),shade(soil,1.1+rand(i)*0.4),rock,8)
                }
                oval(foot+x*sign*2.64,V3(1.24,0.86,1.35),soil,rock,8)
            }
            for i in 0..<8 {
                let a = Float(i-4)*0.34
                for j in 0..<path.count-1 {
                    func bank(_ k: Int, _ x: Float) -> V3 { point(x,path[k].1,path[k].0) }
                    let start = mesh.vertices.count
                    let c = i == 0 || i == 7 ? snow : shade(lake,1.1+rand(i)*0.55)
                    mesh.quad(bank(j,a),bank(j+1,a),bank(j+1,a+0.34),bank(j,a+0.34),c,water)
                    for k in start..<mesh.vertices.count { mesh.vertices[k].material.z = -3 }
                }
            }
            oval(foot,V3(3.2,0.32,1.54),lake,water,12)
            for j in -3...3 { oval(foot+x*Float(j)*0.47,V3(0.5,0.45,0.54),snow,water) }
        }

        // Vary branching, crown shape and leaf habit independently of trunk height.
        func tree(_ base: V3, _ scale: Float) {
            let type = site.tree
            let trunk = type == .birch ? snow : bark
            let bend = type == .palm ? x*1.12 : x*0.23
            let elbow = base + (y*3.7-bend*0.36)*scale
            let top = base + (y*6.9+bend)*scale
            mesh.tube(base-y*0.22,elbow,0.43*scale,trunk,matte,sides:7)
            mesh.tube(elbow,top,0.31*scale,trunk,matte,sides:7)
            let crown = type == .blossom ? blossom : leaf
            switch type {
            case .cedar, .cypress:
                let wide = type == .cedar
                for j in 0..<4 {
                    let r = (wide ? 3.1 : 1.72) - Float(j)*(wide ? 0.55 : 0.28)
                    let origin = base + y*(1.4+Float(j)*1.85)*scale
                    let peak = origin+y*4.25*scale
                    for i in 0..<12 {
                        func rim(_ k: Int) -> V3 {
                            let a = Float(k)*Float.pi/6+Float(j)*0.34
                            return origin+(x*cos(a)*r+z*sin(a)*r+y*(k.isMultiple(of: 2) ? 0 : 0.53))*scale
                        }
                        let a = rim(i), b = rim(i+1)
                        mesh.triangle(a,peak,b,shade(leaf,0.63+Float(j)*0.12+rand(i)*0.24),matte)
                        if winter || style == .alpine {
                            let cap = peak + y*0.12
                            mesh.triangle((a+cap)*0.5+y*0.04,cap,(b+cap)*0.5+y*0.04,snow,matte)
                        }
                    }
                }
            case .palm:
                for j in 0..<10 {
                    let a = Float(j)*Float.pi/5
                    let direction = x*cos(a)+z*sin(a), side = x*sin(a)-z*cos(a)
                    let lift = 0.9 + rand(j)*1.8
                    func frond(_ i: Int, _ edge: Float) -> V3 {
                        let t = Float(i)/6
                        let height = lift*sin(t*Float.pi)-2.1*t*t
                        let s = sin(t*Float.pi)*edge
                        return top + (direction*t*4.35 + y*(height-abs(s)*0.32) + side*s*0.84)*scale
                    }
                    for k in 0..<6 {
                        for sign: Float in [-1,1] {
                            mesh.quad(frond(k,0),frond(k+1,0),frond(k+1,sign),frond(k,sign),
                                      shade(leaf,0.87+rand(j+k)*0.53),matte)
                        }
                    }
                }
                for i in -1...1 { oval(top+(x*Float(i)*0.51-y*0.47+z*0.34)*scale,V3(repeating:0.38*scale),amber,matte) }
            case .willow, .birch, .blossom, .umbrella, .acacia:
                let flat = type == .acacia || type == .umbrella
                let wide = type == .willow
                for j in 0..<7 {
                    let a = Float(j)*2*Float.pi/7
                    let radial = x*cos(a)+z*sin(a)
                    let reach: Float = flat ? 2.85 : wide ? 2.3 : 1.61
                    let rise: Float = flat ? rand(j) : Float(j)*0.55-1.16
                    let tip = top + (radial*reach+y*rise)*scale
                    mesh.tube(elbow,tip,0.17*scale,trunk,matte,sides:5)
                    let radius = V3(2.0,flat ? 1.0 : 2.22,1.86)*scale
                    oval(tip,radius,shade(crown,0.68+0.65*rand(j+1)),matte,8)
                    if winter { oval(tip+y*1.42*scale,radius*V3(0.91,0.48,0.91),snow,matte) }
                    if wide {
                        for k in -1...1 {
                            let drape = tip + (radial*1.27 + simd_cross(y,radial)*Float(k)*0.6-y*1.62)*scale
                            oval(drape,V3(0.48,2.1+rand(j+k+1),0.47)*scale,shade(leaf,0.67+0.5*rand(j)),matte)
                        }
                    }
                }
                if flat { oval(top+y*0.79*scale,V3(2.96,1.36,2.84)*scale,crown,matte,10) }
            }
        }
        tree(point(-3.32,0,-2.78),1.02+rand(8)*0.23)
        if rand(2) > 0.36 { tree(point(3.41,0,-3.43),0.58+rand(10)*0.24) }

        // Berry thickets, banks of daisies and reeds. Individual petal fans
        // face the incoming rider instead of lying flat against the hillside.
        for i in 0..<4 {
            let sign: Float = i.isMultiple(of: 2) ? -1 : 1
            let p = point(sign*4.78,0,Float(i/2)*4-1.1)
            for j in 0..<4 {
                let r = 0.51 + rand(i*4+j)*0.64
                let q = p + x*Float(j-2)*0.57 + y*r*0.53
                oval(q,V3(r,r*0.84,r),shade(leaf,0.68+rand(i+j)*0.74),matte,8)
                if winter { oval(q+y*r*0.56,V3(r*0.9,r*0.39,r*0.91),snow,matte) }
                if i%2==0 { oval(q+z*r,V3(repeating:0.17),rose,luminous) }
            }
            for j in 0..<5 {
                let root = p+x*Float(j-2)*0.56+z*(0.92+rand(i+j)*0.52)
                let head = root+y*(0.64+rand(i*9+j)*0.82)+x*(rand(j)-0.5)
                mesh.tube(root,head,0.048,leaf,matte,sides:4)
                if style == .lanterns && j%2==0 {
                    oval(head,V3(0.12,0.43,0.12),amber,luminous)
                } else {
                    let tint = [blossom,amber,snow][(j+i)%3]
                    for k in 0..<6 {
                        let a = Float(k)*Float.pi/3
                        let v = x*cos(a)+y*sin(a), side = y*cos(a)-x*sin(a)
                        let mid = head+v*0.22
                        mesh.quad(head,mid-side*0.13,head+v*0.39+z*0.095,mid+side*0.13,tint,luminous)
                    }
                    mesh.gem(head+z*0.065,V3(repeating:0.125),amber,luminous,sides:5)
                }
            }
        }

        let animal = site.animal
        let fur: V4
        switch animal {
        case .fox: fur = V4(0.95,0.24,0.038,1)
        case .deer: fur = V4(0.63,0.28,0.11,1)
        case .bear: fur = winter ? snow : V4(0.33,0.13,0.047,1)
        case .rabbit: fur = style == .candy ? V4(1,0.69,0.71,1) : snow
        case .duck, .crane: fur = snow
        }
        let dark = V4(0.032,0.018,0.035,1)
        let spot = site.pool ? point(2.67,0,-0.91) : point(0,0,1.48)
        if let visitor = site.visitor {
            addVisitor(&mesh, visitor, origin: spot, facing: z, phase: rand(91)*16)
        } else if animal == .duck || animal == .crane {
            let tall = animal == .crane
            let p = site.pool ? point(0,0.14,1.25) : spot
            let body = p + y*(tall ? 1.7 : 0.50)
            let head = body + x*0.79 + y*(tall ? 1.83 : 0.71)
            for sign: Float in [-1,1] {
                if tall || !site.pool {
                    let foot = p + z*sign*0.30
                    mesh.tube(foot,body+sign*z*0.31,0.069,amber,matte,sides:5)
                    mesh.tube(foot,foot+x*0.39,0.085,amber,matte,sides:5)
                }
                oval(body+z*sign*0.41,V3(0.95,0.38,0.21),tall ? dark : bark,matte,8)
            }
            oval(body,V3(1.05,0.61,0.55),fur,matte,10)
            let bend = body+x*0.35+y*(tall ? 1.1 : 0.42)
            mesh.tube(body+x*0.62,bend,0.21,snow,matte)
            mesh.tube(bend,head,0.185,snow,matte)
            oval(head,V3(0.46,0.44,0.43),tall ? snow : V4(0.02,0.32,0.19,1),matte,10)
            if tall { oval(head+y*0.32,V3(0.33,0.18,0.27),rose,matte) }
            oval(head+x*(tall ? 0.8 : 0.53),V3(tall ? 0.62 : 0.39,0.105,0.22),amber,luminous,8)
            for sign: Float in [-1,1] { oval(head+z*sign*0.41+x*0.10,V3(repeating:0.092),dark,matte) }
        } else {
            let deer = animal == .deer, bunny = animal == .rabbit, bear = animal == .bear
            let body = spot+y*(deer ? 1.81 : bear ? 1.39 : 1.03)
            let head = body+x*(bunny ? 0.51 : 0.93)+y*(deer ? 1.29 : 0.74)+z*0.38
            for a: Float in [-1,1] {
                for b: Float in [-1,1] {
                    let leg = x*a*(bunny ? 0.42 : 0.71)+z*b*0.39
                    let foot = spot+leg+y*0.15
                    mesh.tube(foot,body+leg,deer ? 0.135 : 0.24,fur,matte)
                    oval(foot,V3(0.29,0.19,0.25),bunny ? snow : dark,matte)
                }
            }
            oval(body,V3(bunny ? 0.95 : 1.41,bear ? 1.03 : 0.76,0.77),fur,matte,12)
            mesh.tube(body+x*0.6,head,0.46,fur,matte)
            oval(head,V3(0.85,0.80,0.73),fur,matte,12)
            let nose = head+z*0.62-y*0.18
            oval(nose,V3(0.51,0.32,0.33),bear ? V4(0.77,0.51,0.28,1) : snow,matte,10)
            oval(nose+z*0.31+y*0.10,V3(0.17,0.135,0.1),winter && deer ? rose : dark,luminous,8)
            for sign: Float in [-1,1] {
                let eye = head+x*sign*0.34+y*0.12+z*0.67
                oval(eye,V3(repeating:0.117),dark,matte,8)
                oval(eye+z*0.098+y*0.045,V3(repeating:0.04),snow,luminous)
                let ear = head+x*sign*0.53+y*(bunny ? 1.17 : 0.62)
                if animal == .fox {
                    mesh.gem(ear,V3(0.39,0.67,0.29),fur,matte)
                    mesh.gem(ear+z*0.14,V3(0.25,0.49,0.17),bark,matte)
                } else {
                    let size = V3(0.31,bunny ? 0.98 : 0.32,0.24)
                    oval(ear,size,fur,matte,8)
                    oval(ear+z*0.15,size*0.7,bunny ? V4(1,0.35,0.42,1) : bark,matte)
                }
                if deer {
                    let start = head+x*sign*0.28+y*0.61
                    let tip = start+x*sign*0.84+y*0.86
                    mesh.tube(start,tip,0.113,bark,matte)
                    for i in 1...3 {
                        let q = start+(tip-start)*Float(i)/3
                        mesh.tube(q,q+y*0.52,0.076,bark,matte,sides:5)
                    }
                }
            }
            if animal == .fox {
                oval(body-x*1.44+y*0.37,V3(0.85,0.49,0.42),fur,matte,10)
                oval(body-x*2.12+y*0.54,V3(0.47,0.42,0.35),snow,matte,8)
            } else if !bear {
                oval(body-x*(bunny ? 0.92 : 1.35)+y*0.25,V3(repeating:0.32),snow,matte)
            }
        }

        // Each bird carries its rest coordinates into the shader. The body,
        // beak and tail bank together while the two wing sections flex.
        for i in 0..<2 {
            let p = point(0,13.8+Float(i)*2.3,0)
            let phase = 6.28*rand(29)+Float(i)*1.14
            let start = mesh.vertices.count
            let plumage = night ? snow : V4(0.14,0.18,0.25,1)
            let tips = night ? V4(0.49,0.74,0.96,1) : dark
            let breast = night ? snow : V4(0.59,0.64,0.71,1)
            oval(p,V3(0.73,0.21,0.24),plumage,matte,8)
            oval(p-y*0.07+x*0.14,V3(0.52,0.16,0.21),breast,matte)
            let head = p+x*0.63+y*0.095
            oval(head,V3(0.26,0.21,0.21),breast,matte,8)
            oval(head+x*0.292-y*0.039,V3(0.218,0.065,0.081),amber,matte)
            for s: Float in [-1,1] {
                oval(head+z*s*0.19+x*0.058,V3(repeating:0.047),dark,matte)
                let root = p-x*0.4, end = p-x*1.12+y*0.06
                mesh.quad(root,root+z*s*0.14,end+z*s*0.36,end+x*0.15,tips,matte)
            }
            let wings = mesh.vertices.count
            for s: Float in [-1,1] {
                for (a,b) in zip(BirdFlight.wing, BirdFlight.wing.dropFirst()) {
                    let u = p+z*s*a.span, v = p+z*s*b.span
                    let color = b.span > 1.7 ? tips : plumage
                    let front = u+x*a.front, back = u+x*a.back
                    let nextFront = v+x*b.front, nextBack = v+x*b.back
                    if s < 0 { mesh.quad(front,nextFront,nextBack,back,color,matte) }
                    else { mesh.quad(back,nextBack,nextFront,front,color,matte) }
                }
            }
            for k in start..<mesh.vertices.count {
                let v = mesh.vertices[k].position
                let d = V3(v.x,v.y,v.z)-p
                mesh.vertices[k].surface.w = 9
                mesh.vertices[k].surface.y = k >= wings ? 1 : 0
                mesh.vertices[k].position.w = phase
                mesh.vertices[k].normal.w = atan2(z.x,z.z)
                mesh.vertices[k].material = V4(simd_dot(d,x),d.y,simd_dot(d,z),0)
            }
        }
    }
}

private extension WorldMesh {
    mutating func ellipsoid(_ x: V3, _ z: V3, _ p: V3, _ r: V3, _ color: V4, _ surface: V4, _ n: Int = 6) {
        let y = V3(0,1,0)
        let base = UInt32(vertices.count), row = UInt32(n)
        for j in 0...n/2 {
            let a = Float(j)*2*Float.pi/Float(n)
            for i in 0..<n {
                let b = Float(i)*2*Float.pi/Float(n)
                let v = V3(cos(b)*sin(a),cos(a),sin(b)*sin(a))
                let t = v*r, u = v/r
                let pos = p+x*t.x+y*t.y+z*t.z
                let normal = simd_normalize(x*u.x+y*u.y+z*u.z)
                vertices.append(.init(position: V4(pos,1), normal: V4(normal,0), pigment: color, surface: surface))
                if j == 0 { continue }
                let l = base+UInt32((j-1)*n+i), h = base+UInt32((j-1)*n+(i+1)%n)
                if j > 1 { indices += [l,h,l+row] }
                if j < n/2 { indices += [h,h+row,l+row] }
            }
        }
    }
}

extension CoasterWorld {
    // Model in the clearing's local frame. Joint IDs are temporary values in
    // the metallic channel, cleared by visitorPose before surface lighting.
    static func addVisitor(_ mesh: inout WorldMesh, _ role: Visitor, origin: V3, facing z: V3, phase: Float) {
        let y = V3(0,1,0), x = simd_cross(y,z)
        let first = mesh.vertices.count
        let white = V4(1,0.97,0.9,1), ink = V4(0.024,0.018,0.046,1)
        let red = V4(0.98,0.035,0.055,1), gold = V4(1,0.62,0.032,1)
        let ginger = V4(0.94,0.28,0.024,1), cocoa = V4(0.29,0.092,0.034,1)
        let green = V4(0.015,0.55,0.19,1), cream = V4(1,0.65,0.39,1)
        let ice = V4(0.32,0.78,1,1), pink = V4(1,0.16,0.39,1)
        let sides: [Float] = [-1,1]
        var joint: Float = 0
        func surface(_ glow: Float) -> V4 { V4(0.68,joint,glow,Float(role.rawValue)) }
        func point(_ p: V3) -> V3 { origin+x*p.x+y*p.y+z*p.z }
        func oval(_ p: V3, _ r: V3, _ color: V4, _ glow: Float = 0.19, _ n: Int = 10) {
            mesh.ellipsoid(x,z,point(p),r,color,surface(glow),n)
        }
        func rod(_ a: V3, _ b: V3, _ r: Float, _ c: V4) {
            mesh.tube(point(a),point(b),r,c,surface(0.2))
        }
        func box(_ p: V3, _ r: V3, _ c: V4) {
            mesh.block(point(p),x*r.x,y*r.y,z*r.z,c,surface(0.2))
        }
        func eyes(_ h: V3, _ space: Float) {
            for s in sides {
                let e = h + V3(space*s,0,0)
                oval(e,V3(0.13,0.175,0.095),ink)
                oval(e+V3(-0.03,0.055,0.08),V3(repeating:0.044),white,0.7,6)
            }
        }
        func hat(_ h: V3, _ c: V4) {
            oval(h,V3(1.19,0.105,1.04),c)
            rod(h,h+y*0.95,0.78,c)
            oval(h+y*0.95,V3(0.8,0.105,0.8),c)
            rod(h+y*0.12,h+y*0.38,0.81,c == green ? ink : red)
            box(h+V3(0,0.25,0.81),V3(0.21,0.16,0.04),gold)
            box(h+V3(0,0.25,0.86),V3(0.1,0.075,0.02),ink)
        }
        switch role {
        case .elf:
            for s in sides {
                joint = s
                let ankle = V3(s*0.43,0.28,0)
                rod(ankle,ankle+y*1.28,0.23,white)
                for i in 0..<4 {
                    let start = ankle+y*Float(i)*0.29
                    rod(start,start+y*0.15,0.243,red)
                }
                oval(ankle+V3(0,0,0.16),V3(0.4,0.29,0.6),green)
                oval(ankle+V3(0,0.12,0.59),V3(0.24,0.23,0.29),green)
                oval(ankle+V3(0,0.32,0.71),V3(repeating:0.11),gold)
            }
            joint = 0
            oval(V3(0,1.94,0),V3(0.91,1.07,0.75),green,0.23,14)
            oval(V3(0,1.29,0),V3(0.93,0.2,0.78),red)
            oval(V3(0,2.75,0),V3(0.82,0.23,0.78),white)
            for s in sides {
                let elbow = V3(s*1.05,1.83,0.62)
                rod(V3(s*0.67,2.43,0),elbow,0.29,green)
                oval(elbow,V3(repeating:0.29),green)
                rod(elbow,V3(s*0.87,1.76,1.11),0.27,white)
                oval(V3(s*0.81,1.8,1.19),V3(0.26,0.29,0.34),red)
            }
            box(V3(0,1.95,1.13),V3(0.68,0.55,0.48),red)
            box(V3(0,1.95,1.13),V3(0.117,0.57,0.5),gold)
            box(V3(0,1.95,1.13),V3(0.69,0.105,0.5),gold)
            for s in sides { oval(V3(s*0.22,2.55,1.13),V3(0.24,0.14,0.13),gold) }
            joint = 3
            oval(V3(0,3.5,0),V3(1.04,0.91,0.91),cream,0.21,16)
            for s in sides {
                for k in 0...4 {
                    let a = Float(k)*0.12
                    oval(V3(s*(0.93+a),3.5+a*0.69,0),V3(repeating:0.31-a*0.47),cream)
                }
                oval(V3(s*0.62,3.31,0.7),V3(0.18,0.108,0.089),pink)
                oval(V3(s*0.71,3.94,0.51),V3(0.3,0.27,0.25),cocoa)
            }
            eyes(V3(0,3.56,0.85),0.37)
            for k in -3...3 {
                let a = Float(k)*0.095
                oval(V3(a,3.13+a*a,0.85),V3(repeating:0.057),ink,0.16,6)
            }
            for i in 0...9 {
                let t = Float(i)/9
                let r = 1.04-0.92*t
                oval(V3(1.31*t*t,4.14+1.26*sin(t*2.25),0),V3(r,0.41-0.21*t,r),green)
            }
            oval(V3(0,4.1,0),V3(1.18,0.21,1.03),red)
            oval(V3(1.35,4.91,0),V3(repeating:0.31),white)
        case .snowman:
            oval(V3(0,1,0),V3(1.4,1.12,1.27),white,0.18,16)
            oval(V3(0,2.29,0),V3(1.1,1,1),white,0.18,16)
            for i in -1...1 { oval(V3(0,2.2+Float(i)*0.37,0.98),V3(repeating:0.12),ink) }
            for s in sides {
                joint = s
                rod(V3(s*0.8,2.4,0),V3(s*2.05,2.97,0),0.087,cocoa)
                rod(V3(s*1.74,2.82,0),V3(s*1.79,3.19,0),0.072,cocoa)
            }
            joint = 0
            oval(V3(0,2.98,0),V3(1.02,0.23,1),red)
            oval(V3(0.62,2.57,0.84),V3(0.22,0.65,0.15),red)
            joint = 3
            oval(V3(0,3.73,0),V3(0.93,0.9,0.9),white,0.15,16)
            eyes(V3(0,3.89,0.82),0.32)
            for k in -2...2 {
                let a = Float(k)*0.19
                oval(V3(a,3.36+a*a,0.8),V3(repeating:0.071),ink)
            }
            for k in 0..<6 {
                let a = Float(k)*0.13
                oval(V3(a*0.51,3.65,0.88+a),V3(repeating:0.19-0.2*a),ginger)
            }
            hat(V3(0,4.34,0),ink)
        case .pumpkin:
            for i in 0..<10 {
                let a = Float(i)*Float.pi/5
                oval(V3(sin(a)*1.03,1.32,cos(a)*1.03),V3(0.67,1.36,0.67),i%2 == 0 ? ginger : V4(1,0.18,0.018,1))
            }
            rod(V3(0,2.13,0),V3(0.28,3.14,0),0.23,cocoa)
            oval(V3(-0.42,2.66,0),V3(0.69,0.14,0.35),green)
            for s in sides {
                let a = V3(s*0.61,1.77,1.61)
                mesh.triangle(point(a+V3(-0.33,-0.24,0)),point(a+V3(0.33,-0.24,0)),point(a+y*0.39),gold,surface(1.7))
            }
            for i in -4...4 {
                let a = Float(i)*0.25
                oval(V3(a,0.82+a*a*0.39,1.67-a*a*0.26),V3(0.18,i%3 == 0 ? 0.09 : 0.21,0.11),gold,1.6)
            }
        case .yeti, .sasquatch, .leprechaun, .cupid:
            let cupid = role == .cupid, elf = role == .leprechaun
            let fluffy = !elf && !cupid
            let coat = cupid ? pink : elf ? green : role == .yeti ? white : cocoa
            let skin = role == .yeti ? ice : cream
            for s in sides {
                joint = s
                rod(V3(s*0.42,1.51,0),V3(s*0.51,0.32,0),0.31,coat)
                oval(V3(s*0.51,0.27,0.16),V3(0.49,0.29,0.63),elf ? ink : skin)
                joint = s*2
                rod(V3(s*0.76,2.48,0),V3(s*1.36,1.39,0.17),fluffy ? 0.45 : 0.27,coat)
                oval(V3(s*1.38,1.31,0.19),V3(repeating:fluffy ? 0.43 : 0.31),skin)
                if cupid {
                    joint = s*4
                    for i in 0..<5 {
                        let t = Float(i)*0.31
                        let tip = V3(s*(2.59-t*0.62),3.56-t*1.33,-0.72)
                        rod(V3(s*0.54,2.15,-0.45),tip,0.235,white)
                        oval(tip,V3(repeating:0.24),white)
                    }
                }
            }
            joint = 0
            oval(V3(0,1.98,0),V3(fluffy ? 1.17 : 0.94,1.18,0.83),coat,0.18,14)
            if elf {
                oval(V3(0,1.61,0),V3(0.95,0.19,0.83),ink)
                box(V3(0,1.61,0.83),V3(0.23,0.18,0.07),gold)
            } else if cupid {
                for s in sides { oval(V3(s*0.19,2.24,0.81),V3(0.27,0.26,0.15),red) }
                mesh.triangle(point(V3(-0.44,2.24,0.91)),point(V3(0,1.68,0.91)),point(V3(0.44,2.24,0.91)),red,surface(0.24))
            } else {
                oval(V3(0,1.92,0.5),V3(0.78,0.84,0.4),skin)
            }
            joint = 3
            oval(V3(0,3.46,0),V3(1.11,1.06,0.93),fluffy ? coat : skin,0.21,14)
            for k in -4...4 {
                let a = Float(k)*0.42
                let h = elf ? 3.48-cos(a)*0.71 : 3.61+cos(a)*0.75
                oval(V3(sin(a)*0.91,h,0.49),V3(0.32,0.39,0.36),elf ? ginger : cupid ? gold : coat)
            }
            if fluffy { oval(V3(0,3.51,0.63),V3(0.86,0.69,0.41),skin) }
            eyes(V3(0,3.59,fluffy ? 1 : 0.88),0.38)
            oval(V3(0,3.31,1.02),V3(0.22,0.16,0.14),fluffy ? ink : pink)
            for i in -2...2 {
                let a = Float(i)*0.13
                oval(V3(a,3.08+a*a,0.96),V3(repeating:0.079),ink)
            }
            if elf { hat(V3(0,4.15,0),green) }
            if role == .yeti {
                for s in sides { rod(V3(s*0.76,4,0),V3(s*1.16,4.76,0),0.17,ice) }
            }
        case .turkey:
            for s in sides {
                joint = s
                rod(V3(0.36*s,0.92,0),V3(0.36*s,0.1,0),0.115,gold)
                oval(V3(0.36*s,0.12,0.14),V3(0.3,0.13,0.4),gold)
            }
            joint = 4
            for i in -5...5 {
                let a = Float(i)*0.29
                let dir = V3(sin(a),cos(a),0)
                let p = V3(0,1.31,-0.89)
                rod(p,p+dir*2.34,0.36,i%2 == 0 ? ginger : red)
                oval(p+dir*2.32,V3(0.41,0.41,0.26),gold)
                oval(p+dir*2.29,V3(0.25,0.25,0.31),cocoa)
            }
            joint = 0
            oval(V3(0,1.45,0),V3(1.22,1.07,1),cocoa,0.23,14)
            for s in sides { oval(V3(s*1.04,1.42,0.25),V3(0.41,0.68,0.57),ginger) }
            joint = 3
            oval(V3(0,2.51,0.83),V3(0.69,0.76,0.65),ice)
            eyes(V3(0,2.66,1.41),0.27)
            oval(V3(0.21,2.08,1.52),V3(0.17,0.39,0.17),red)
            oval(V3(0,2.4,1.52),V3(0.33,0.16,0.37),gold)
        case .reindeer:
            for s in sides {
                for a in sides {
                    joint = s*a
                    let hip = V3(s*0.53,1.68,a*0.84)
                    rod(hip,hip-y*1.46,0.18,cocoa)
                    oval(hip-y*1.48,V3(0.24,0.21,0.34),ink)
                }
            }
            joint = 0
            oval(V3(0,1.86,0),V3(0.91,0.89,1.46),cocoa,0.21,14)
            oval(V3(0,2.14,-1.36),V3(0.31,0.46,0.31),white)
            rod(V3(0,1.93,0.77),V3(0,3.14,1.16),0.57,cocoa)
            oval(V3(0,2.68,1.04),V3(0.68,0.16,0.69),red)
            oval(V3(0,2.58,1.68),V3(repeating:0.19),gold)
            joint = 3
            oval(V3(0,3.45,1.23),V3(0.87,0.87,0.79),cocoa,0.24,14)
            eyes(V3(0,3.56,1.96),0.37)
            oval(V3(0,3.18,2.01),V3(0.63,0.41,0.49),cream)
            oval(V3(0,3.27,2.43),V3(repeating:0.29),red,1.3)
            for s in sides {
                oval(V3(s*0.85,3.79,1.15),V3(0.49,0.26,0.21),cocoa)
                let root = V3(s*0.47,3.97,1.18)
                let branch = V3(s*1.06,0.88,-0.27)
                rod(root,root+branch,0.105,cream)
                for i in 1...3 {
                    let q = root+branch*Float(i)/4
                    rod(q,q+y*0.52,0.092,cream)
                }
            }
        case .car:
            oval(V3(0,1.01,0),V3(1.29,0.69,2.16),red,0.21,16)
            oval(V3(0,1.49,-0.21),V3(1.08,0.99,1.31),ink,0.2,16)
            oval(V3(0,2.16,-0.21),V3(0.97,0.4,1.04),red)
            box(V3(0,0.68,1.96),V3(1.05,0.13,0.16),white)
            for s in sides {
                oval(V3(0.72*s,1.16,1.74),V3(0.27,0.26,0.22),gold,1.5)
                oval(V3(0.41*s,1.8,0.94),V3(0.19,0.24,0.12),white)
                oval(V3(0.41*s,1.8,1.03),V3(0.093,0.14,0.07),ink)
                for a in sides {
                    joint = a*5
                    let hub = V3(s*1.09,0.51,a*1.17)
                    oval(hub,V3(0.34,0.53,0.53),ink,0.1,14)
                    oval(hub+V3(s*0.29,0,0),V3(0.11,0.32,0.32),white)
                    for i in 0..<3 {
                        let t = Float(i)*2.094
                        oval(hub+V3(s*0.39,sin(t)*0.18,cos(t)*0.18),V3(repeating:0.064),red)
                    }
                }
                joint = 0
            }
        }
        for i in first..<mesh.vertices.count {
            let v = mesh.vertices[i].position
            let p = V3(v.x,v.y,v.z)-origin
            mesh.vertices[i].material = V4(simd_dot(p,x),p.y,simd_dot(p,z),0)
            mesh.vertices[i].normal.w = atan2(z.x,z.z)
            mesh.vertices[i].position.w = phase
        }
    }
}

// Long axis +x, up +y, wings along ±z. Both the 3D mesh and the painted
// scenes use these same leading and trailing edges, in shoulder coordinates.
enum BirdFlight {
    static let wing: [(span: Float, front: Float, back: Float)] = [
        (0,0.34,-0.38), (0.48,0.41,-0.36), (0.92,0.36,-0.32),
        (1.36,0.17,-0.39), (1.74,-0.11,-0.52), (2.08,-0.54,-0.65)
    ]

    struct Pass: Equatable {
        let x, y, size, direction, pitch, bank, turn, arm, tip: Double
    }

    static func flock(_ seconds: Double, period: Double, height: Double) -> [Pass] {
        guard seconds.isFinite, seconds >= 0, period >= 24 else { return [] }
        let t = seconds.truncatingRemainder(dividingBy: period)
        guard t < 24 else { return [] }
        let cycle = floor(seconds / period)
        let direction: Double = cycle.truncatingRemainder(dividingBy: 2) == 0 ? 1 : -1
        let count = 1 + Int(cycle.truncatingRemainder(dividingBy: 3))
        let wind = cycle * 2.4 + height * 0.04
        var birds: [Pass] = []
        for i in 0..<count {
            let k = Double(i)
            let seed = wind + 2.13*k
            let age = t - k*0.84
            let bend = age*0.38 + wind
            let drift = 0.73*age + seed
            let along = 69*age - 54 + 13*sin(bend)
            let x = direction > 0 ? along : 1200-along
            guard (-40...1240).contains(x) else { continue }
            // A staggered echelon follows the lead bird through the same updraft.
            let lane: Double = i == 0 ? 0 : (i == 1 ? 19 : -14)
            let y = height + lane + 23*sin(bend) + 5*sin(drift)
            let slope = (8.74*cos(bend) + 3.65*cos(drift))/(69 + 4.94*cos(bend))
            let turn = 0.56 + 0.37*cos(bend) + 0.12*sin(drift)
            let bank = 0.34*sin(bend) + 0.13*sin(drift)
            let size = (9.8-1.05*k)*(1+0.17*sin(bend))
            // Smoothly settle into a glide between short runs of strokes.
            let activity = min(1,max(0,0.46+1.45*sin(1.37*t+seed)+0.35*sin(drift)))
            let stroke = activity*activity*(3-2*activity)
            let beat = t*(10.3+0.53*cos(seed))+seed+0.29*sin(drift)
            let arm = 0.16+0.61*stroke*sin(beat)
            let tip = -0.12+stroke*(0.87*sin(beat-0.68)-0.13)
            birds.append(Pass(x:x,y:y+0.86*stroke*sin(beat-0.8),size:size,direction:direction,
                              pitch:atan(slope),bank:bank,turn:turn,arm:arm,tip:tip))
        }
        return birds
    }
}
