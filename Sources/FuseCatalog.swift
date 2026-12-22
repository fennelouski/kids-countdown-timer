import SwiftUI
import simd

// Stable IDs shared with FuseWorld.metal. A nil preference shuffles once per run.
enum FuseMaterial: Int, Codable, CaseIterable {
    case honey = 0, glacier = 1, rose = 2, jade = 3

    var title: String {
        switch self {
        case .honey: tr("Honey Twist")
        case .glacier: tr("Glacier Braid")
        case .rose: tr("Rose Ribbon")
        case .jade: tr("Jade Scales")
        }
    }

    static func shuffled(seed: UInt32) -> Self {
        allCases[Int((seed >> 12) % UInt32(allCases.count))]
    }
}

/// One stable ID per scene. Renderer IDs follow this order; saved timers use Theme strings.
enum FuseStyle: Int, CaseIterable, Equatable {
    case pumpkin, candy, lantern, pinball, dragon, pinata, rocket, carnival, disco, moonflower, fireflyHeart, campfire, fox, northStar, paperBoat, popcorn, bubbleBath, pancakes, robotWake, goose, sockMonster, domino, marble, brickTower, jigsaw, paintSpill, snowHouse, gingerbread, springEggs, treasureChest, santaSleigh, christmasTree
    private static let themes: [Theme] = [.pumpkin, .candyCane, .lantern, .fusePinball, .fuseDragon, .fusePinata, .fuseRocket, .fuseCarnival, .fuseDisco, .fuseMoonflower, .fuseFireflyHeart, .fuseCampfire, .fuseFox, .fuseNorthStar, .fusePaperBoat, .fusePopcorn, .fuseBubbleBath, .fusePancakes, .fuseRobotWake, .fuseGoose, .fuseSockMonster, .fuseDomino, .fuseMarble, .fuseBrickTower, .fuseJigsaw, .fusePaintSpill, .fuseSnowHouse, .fuseGingerbread, .fuseSpringEggs, .fuseTreasureChest, .fuseSantaSleigh, .fuseChristmasTree]

    init?(theme: Theme) {
        guard let index = Self.themes.firstIndex(of: theme), let style = Self(rawValue: index) else { return nil }
        self = style
    }
    var theme: Theme { Self.themes[rawValue] }
    var artworkName: String { String(format: "hero-%02d", rawValue + 1) }

    private static let catalog: [(String,String,UInt32)] = [
        ("Pumpkin Glow", "flame", 0xEA6C24),
        ("Candy Cane Snow", "snowflake", 0x93E7FF),
        ("Lantern Trail", "lamp.table", 0xE2AD59),
        ("Pinball Jackpot", "circle.grid.cross", 0x9EE9FF),
        ("Dragon Parade", "lizard", 0xEE534B),
        ("Birthday Piñata", "star", 0xE87ABB),
        ("Rocket Garden", "paperplane", 0x8FBBF5),
        ("Carnival Wheel", "lightbulb", 0xF6975B),
        ("Disco Ball", "sparkles", 0xBDB0F9),
        ("Moonflower", "camera.macro", 0xE7E7D4),
        ("Firefly Heart", "heart", 0xFFE972),
        ("Campfire", "flame.fill", 0xEB773D),
        ("Fox and Dandelion", "hare", 0xE3A267),
        ("North Star", "star.fill", 0xDAD8F8),
        ("Paper Boat", "sailboat", 0x83D6FB),
        ("Popcorn Parade", "popcorn", 0xF6CA81),
        ("Bubble Bath", "bathtub", 0xF1CE55),
        ("Pancake Flip", "fork.knife", 0xD99238),
        ("Robot Wake-Up", "cpu", 0x8BE4D5),
        ("Goose Crossing", "bird", 0xF6EFD8),
        ("Sock Monster", "washer", 0xFFB4DC),
        ("Domino Rainbow", "rectangle.portrait", 0x6FBCEF),
        ("Marble Delivery", "circle.fill", 0x75E8DC),
        ("Brick Tower", "square.stack.3d.up", 0xF88162),
        ("Jigsaw Sky", "puzzlepiece", 0x8DE0AE),
        ("Paint Spill", "paintbrush", 0x9565EF),
        ("Snow Globe", "snowflake.circle", 0xB7D8F8),
        ("Gingerbread House", "house", 0xC17B52),
        ("Spring Eggs", "egg", 0x9EE1A1),
        ("Treasure Chest", "shippingbox", 0xF4B66C),
        ("Santa’s Sleigh", "gift.fill", 0xEC6347),
        ("Christmas Tree", "tree.fill", 0x85C582),
    ]
    var title: String { tr(Self.catalog[rawValue].0) }
    var icon: String { Self.catalog[rawValue].1 }
    var tint: SIMD3<Float> {
        let rgb = Self.catalog[rawValue].2
        return SIMD3(Float((rgb >> 16) & 255) / 255, Float((rgb >> 8) & 255) / 255, Float(rgb & 255) / 255)
    }
    var colors: (Color, Color) {
        let a = tint
        return (.init(red: Double(a.x)*0.19, green: Double(a.y)*0.20, blue: Double(a.z)*0.27),
                .init(red: Double(a.x), green: Double(a.y), blue: Double(a.z)))
    }
}

/// Sample the same finish clock as the particles, including when reopening a completed timer.
struct FuseFinishPose: Equatable {
    var offset = SIMD2<Float>.zero
    var scale: Float = 1
    var angle: Float = 0

    // Only burning fuses have an impact. Date illustrations retain their gentler motion.
    static func explosion(style: FuseStyle, age: Double, calm: Bool) -> Self {
        var pose = sample(style: style, age: age, calm: calm)
        guard !calm, age > 0 else { return pose }
        let echo = age >= 1.85
        let t = Float(age - (echo ? 1.85 : 0))
        guard t < 0.75 else { return pose }
        let strength: Float = echo ? 0.78 : 1
        // Compress, spring open at the release, then damp into the authored motion.
        let shock = -0.16 * sin(Float.pi * min(t / 0.09, 1))
        let kick = max(0, t - 0.09)
        let recoil = sin(16 * kick) * exp(-4.8 * kick) * (1 - simd_smoothstep(Float(0.5), 0.66, kick))
        pose.scale += strength * (shock + 0.35 * recoil)
        pose.angle -= strength * 0.08 * recoil
        pose.offset.y += strength * (shock * 0.2 + 0.09 * recoil)
        return pose
    }

    static func sample(style: FuseStyle, age: Double, calm: Bool) -> Self {
        guard !calm, age > 0, age < 3.35 else { return Self() }
        // The second particle release at 1.85s gets a smaller answering movement.
        let echo = age >= 1.85
        let t = Float(age - (echo ? 1.85 : 0))
        guard t < 1.5 else { return Self() }
        let strength: Float = echo ? 0.44 : 1
        func pulse(_ start: Float, _ end: Float) -> Float {
            guard t > start, t < end else { return 0 }
            let wave = sin(Float.pi * (t - start) / (end - start))
            return wave * wave * strength
        }
        let lift = pulse(0, 0.92)
        let bounce = pulse(0.92, 1.42)
        let sway = lift - 0.52 * pulse(0.62, 1.5)
        var pose = Self()
        switch style {
        case .lantern, .pinata, .disco:
            // Swing around a point above the illustration.
            pose.angle = 0.24 * sway
            pose.offset = SIMD2(sin(pose.angle), 1 - cos(pose.angle)) * 0.62
        case .rocket, .santaSleigh:
            let flight = pulse(0.06, 1.38)
            pose.offset = SIMD2(0.09 * sway, 0.19 * flight - 0.03 * pulse(0, 0.18))
            pose.angle = -0.07 * sway
            pose.scale += 0.07 * flight
        case .paperBoat, .bubbleBath, .marble:
            pose.angle = -0.17 * sway
            pose.offset = SIMD2(0.13 * sway, 0.08 * (lift + bounce))
        case .moonflower, .northStar, .fireflyHeart, .campfire, .paintSpill, .jigsaw:
            pose.scale += 0.18 * lift + 0.06 * bounce
            pose.angle = 0.11 * sway
        case .carnival, .snowHouse, .christmasTree, .brickTower, .domino, .treasureChest:
            // Grow from the base so grounded scenery stays planted.
            pose.scale += 0.12 * lift + 0.04 * bounce
            pose.angle = 0.055 * sway
            pose.offset = SIMD2(-pose.angle, pose.scale - 1) * 0.58
        case .pumpkin, .candy, .pinball, .dragon, .fox, .popcorn, .pancakes, .robotWake,
             .goose, .sockMonster, .gingerbread, .springEggs:
            pose.offset.y = 0.13 * lift + 0.045 * bounce
            pose.angle = 0.12 * sway
            pose.scale += 0.09 * lift
        }
        return pose
    }
}

// Each winding uses equal arc-length samples for
// both the rope ribbon and the exact position of each departing ember.
struct FuseRope {
    static let segments = 1152
    let vertices: [SIMD4<Float>] // position and unit normal in half-height units
    let length: Float

    // Precompute one approach per mirrored corner while the texture bytes
    // are already available. Coordinates use the same crop and fit as Metal.
    struct Contacts {
        static let bend = SIMD2<Float>(1.01, 0.54)
        let size: SIMD2<Float>
        private let edges: [SIMD2<Float>]

        init(size: SIMD2<Float>, alpha: (SIMD2<Float>) -> UInt8) {
            self.size = size
            edges = (0..<4).map { index in
                let signs = SIMD2<Float>(index & 1 == 0 ? 1 : -1, index & 2 == 0 ? 1 : -1)
                return Self.edge(from: Self.bend * signs, alpha: alpha)
            }
        }

        func edge(signs: SIMD2<Float>) -> SIMD2<Float> {
            edges[(signs.x < 0 ? 1 : 0) + (signs.y < 0 ? 2 : 0)]
        }

        private static func edge(from start: SIMD2<Float>, alpha: (SIMD2<Float>) -> UInt8) -> SIMD2<Float> {
            let heading = atan2(-start.y, -start.x)
            var best = SIMD2<Float>.zero
            var bestScore = -Float.infinity
            // Favor a short, nearly perpendicular entry into a solid part
            // of the silhouette. Skip halos, detached specks and narrow tips.
            for j in -16...16 {
                let angle = heading + Float(j)*0.028
                let direction = SIMD2<Float>(cos(angle),sin(angle))
                let normal = SIMD2<Float>(-direction.y,direction.x)
                for step in 50...425 {
                    let hit = start + direction * (Float(step)*0.003)
                    guard alpha(hit) >= 150 else { continue }
                    var score = -Float(step)*0.003 - abs(Float(j))*0.012
                    for offset: Float in [-0.023,0,0.023] {
                        let across = hit + normal*offset
                        if alpha(across-direction*0.024) > 64 { score -= 1 }
                        for depth: Float in [0.024,0.042,0.08] {
                            if alpha(across+direction*depth) < 235 { score -= 1 }
                        }
                    }
                    if score > bestScore { best = hit; bestScore = score }
                    break
                }
            }
            return best
        }
    }

    init(seed: UInt32, aspect: Float, contacts: Contacts? = nil, turn: Int? = nil) {
        typealias Point = SIMD2<Float>
        // Above a day, repeated coils lie directly on the same paths.
        // Keep the final approach and its unique silhouette contact separate.
        let turn = turn.map { $0 >= 240 ? 240 + $0 % 120 : $0 }
        var state = UInt64(seed)
        func draw(_ low: Float, _ high: Float) -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return low + (high-low) * Float(state >> 40) / 16_777_216
        }
        // The two neighbors of a joint agree on a point and tangent only.
        // Address each joint separately so seeking never replays earlier draws.
        func joint(_ index: Int) -> (Point,Point) {
            let key = index >= 240 ? 240 + index % 120 : index
            state = UInt64(seed) ^ (UInt64(key) &* 0xd6e8feb86659fd93)
            let sign: Float = draw(0,1) < 0.5 ? -1 : 1
            let center = Point(draw(1.02,1.38) * sign, draw(-0.47,0.47))
            let heading = draw(0,2 * .pi)
            return (center, Point(cos(heading), sin(heading)) * 0.175)
        }
        let index = turn ?? 0
        let (start, departure) = joint(index + 1)
        let (end, arrival) = joint(index)
        let final = index == 0 && contacts != nil
        // Pick a fresh set of landing points anywhere on the canvas. Only
        // the clock's clear area, screen bounds and bend radius constrain them.
        let stretch = Point(aspect/(16.0/9.0),1)
        state = UInt64(seed) ^ (UInt64(index) &* 0x9e3779b97f4a7c15) ^ 0x73f525a75fd4e163
        func landing() -> Point {
            let x = draw(-1.71,1.71)
            var y = draw(-0.93,0.93)
            if abs(x) < 0.72 { y = copysign(draw(0.46,0.93),y) }
            return Point(x,y)
        }
        var controls = [start,start + departure]
        let count = Int(draw(12,17))
        for _ in 0..<count { controls.append(landing()) }
        if final, let contacts {
            let signs = Point(start.x < 0 ? 1 : -1, draw(0,1) < 0.5 ? -1 : 1)
            let bend = Contacts.bend * signs
            let edge = contacts.edge(signs: signs) / stretch
            controls += [Point(1.42,0.71) * signs, bend, bend + (edge-bend)*0.48, edge]
        } else {
            controls += [end - arrival, end]
        }

        // A random throw can double back too abruptly. Check the curvature
        // of its actual cubic spans and rethrow only the offending points.
        func bendCost(_ a: Point, _ b: Point, _ c: Point, _ d: Point) -> Float {
            let u = b-a, v = c-b, w = d-c
            var worst: Float = 0
            var previous = (u+v)*0.5
            for k in 0...16 {
                let t = Float(k) / 16, q = 1-t
                let velocity = (u-v)*(0.5*q*q) + v + (w-v)*(0.5*t*t)
                let accel = (v-u)*q + (w-v)*t
                let speed2 = simd_length_squared(velocity)
                if speed2 < 0.001 || simd_dot(previous,velocity) <= 0 { return 1 }
                previous = velocity
                let cross = abs(velocity.x*accel.y-velocity.y*accel.x)
                let radius = speed2 * sqrt(speed2) / max(0.000001,cross)
                worst = max(worst, 0.065-radius)
            }
            return worst
        }
        func spanCost(_ i: Int) -> Float {
            let a = i == 0 ? 2*controls[0]-controls[1] : controls[i-1]
            let b = controls[i], c = controls[i+1]
            let d = i+2 == controls.count ? 2*c-b : controls[i+2]
            let line = c-b
            let near = b + line * min(1,max(0,-simd_dot(b,line)/max(0.00001,simd_length_squared(line))))
            let clearance = simd_length(near * Point(1,1.18))
            return bendCost(a,b,c,d) + (i >= count+2 && final ? 0 : max(0,0.61-clearance))
        }
        // Grow just this piece. If the last bend can't meet the next
        // tangent smoothly, back up within this piece and try a new throw.
        var i = 2
        var best = controls
        var lowestCost = Float.infinity
        for _ in 0..<2400 {
            var found = false
            for attempt in 0..<32 {
                if i == count+1 && !final && attempt < 10 {
                    let perpendicular = Point(-arrival.y,arrival.x)
                    controls[i] = end - arrival * draw(1.45,2.15) + perpendicular * draw(-1.0,1.0)
                } else if attempt.isMultiple(of: 2) {
                    let angle = draw(0,2 * .pi)
                    controls[i] = controls[i-1] + Point(cos(angle),sin(angle)) * draw(0.32,1.04)
                } else {
                    controls[i] = landing()
                }
                if abs(controls[i].x) > 1.71 || abs(controls[i].y) > 0.93 { continue }
                if spanCost(i-2) > 0 { continue }
                if i == count + 1 {
                    let cost = ((i-1)..<controls.count-1).reduce(Float.zero) { $0 + spanCost($1) }
                    if cost < lowestCost { best = controls; lowestCost = cost }
                    if cost > 0 { continue }
                }
                found = true
                break
            }
            if found {
                if i == count+1 {
                    // A spline can cut inside its control polygon. Only the
                    // final approach should enter the reserved center.
                    let minimum: Float = index == 0 ? 0.555 : 0.5
                    let tooClose = (1...(count+1)).contains { j in
                        let a = controls[j-1], b = controls[j], c = controls[j+1], d = controls[j+2]
                        for k in 0...16 {
                            let t = Float(k)/16, v = 1-t
                            let left = a*(v*v*v) + b*(4-6*t*t+3*t*t*t)
                            let right = c*(4-6*v*v+3*v*v*v) + d*(t*t*t)
                            if simd_length((left+right)/6) < minimum { return true }
                        }
                        return false
                    }
                    if !tooClose { best = controls; break }
                    i = 2
                    continue
                }
                i += 1
            } else {
                i = max(2,i - Int(draw(1,4)))
            }
        }
        controls = best
        controls = controls.map { $0 * stretch }
        // Open uniform cubic B-spline, with tangent extensions at the ends.
        controls.insert(2*controls[0]-controls[1], at: 0)
        controls.append(2*controls.last!-controls[controls.count-2])
        var curve = [Point]()
        var distances = [Float]()
        var total: Float = 0
        for j in 0..<(controls.count-3) {
            let a = controls[j], b = controls[j+1], c = controls[j+2], d = controls[j+3]
            for k in (j == 0 ? 0 : 1)...32 {
                let t = Float(k)/32, v = 1-t
                let left = a*(v*v*v) + b*(4-6*t*t+3*t*t*t)
                let right = c*(4-6*v*v+3*v*v*v) + d*(t*t*t)
                let point = (left+right)/6
                if let last = curve.last { total += simd_distance(point,last) }
                curve.append(point)
                distances.append(total)
            }
        }
        length = total
        var samples = [Point]()
        var next = 1
        for j in 0...Self.segments {
            let distance = total * (Float(j)/Float(Self.segments))
            while next < curve.count-1 && distances[next] < distance { next += 1 }
            let f = (distance-distances[next-1])/max(0.000001,distances[next]-distances[next-1])
            samples.append(curve[next-1]+(curve[next]-curve[next-1])*f)
        }
        vertices = samples.indices.map { j in
            let tangent = simd_normalize(samples[min(j+1,Self.segments)]-samples[max(0,j-1)])
            return SIMD4(samples[j].x,samples[j].y,-tangent.y,tangent.x)
        }
    }
}

/// Work backward from the deadline. Each complete turn takes three minutes,
/// so a partial turn at the start never changes the final approach to the art.
struct FuseSpool {
    static let secondsPerTurn: TimeInterval = 180
    let first: Int
    let extended: Bool
    var cacheKey: Int { extended ? first : -1 }
    let count: Int
    let progress: Float
    let rate: Float
    var segments: Int { count * FuseRope.segments }

    init(span: TimeInterval, progress: Double) {
        let duration = max(1, span)
        let remaining = duration * (1 - min(1, max(0, progress)))
        extended = duration > Self.secondsPerTurn
        let period = min(duration, Self.secondsPerTurn)
        // Keep one immutable path for the full run, including the partial
        // first turn. The last knot always touches the illustration.
        let total = Int(ceil(duration / period))
        count = min(480, total)
        first = count - 1
        // Reuse the same overlapping turns in groups of 120. At the
        // wrap the next bend and the layers beneath it already coincide.
        var turns = remaining / period
        if turns > 480 {
            turns -= ceil((turns - 480) / 120) * 120
        }
        self.progress = Float(1 - turns / Double(count))
        rate = Float(1 / (period * Double(count)))
    }

    // Keep the burning bend and at least one turn ahead live for the glow.
    // All later turns are drawn at full strength into a reusable underlay.
    var liveEnd: Int {
        min(count, (Int(progress * Float(count)) / 4 + 1) * 4 + 1)
    }

    func path(seed: UInt32, aspect: Float, contacts: FuseRope.Contacts?) -> [SIMD4<Float>] {
        var result = [SIMD4<Float>]()
        result.reserveCapacity(segments + 1)
        for turn in stride(from: first, through: first - count + 1, by: -1) {
            let rope = FuseRope(seed: seed, aspect: aspect, contacts: contacts, turn: extended ? turn : nil)
            if !result.isEmpty { result.removeLast() }
            result.append(contentsOf: rope.vertices)
        }
        return result
    }
}
