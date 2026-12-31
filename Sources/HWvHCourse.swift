import Foundation
import simd

// Adapted from HWvH b9e2f31, StarterPresets, PieceCatalog and WideLoop.
// Metres, rotated about Y so the first straight runs toward −Z.
struct HWvHCourse: Sendable {
    typealias V = SIMD3<Float>

    struct Sample: Sendable {
        var point, forward, right, up: V
        var distance: Float
        var isLoop: Bool
        var jump: Float
        var isTunnel: Bool
    }

    let halfWidth: Float = 0.18  // Inside faces of the rails. The outer edges sit at ±0.20.
    let samples: [Sample]
    let loops: [ClosedRange<Float>]
    var length: Float { samples.last!.distance }

    // Rows of the seven solved blueprints, including the downhillStart replacements.
    // The two gates each use one flat piece. Each row break is a pair of 90° turns.
    private enum Piece: Equatable {
        case flat(Int), up, down, bump, ramp, loop, slalom
    }

    private static func rows(_ track: HWvHTrack) -> [[Piece]] {
        switch track {
        case .wiggleWorm:
            [[.flat(1), .down, .flat(1), .bump, .up, .flat(2)],
             [.flat(3), .bump, .flat(2)],
             [.flat(3)]]
        case .mountKaboom:
            [[.flat(1), .down, .up, .flat(1), .down, .flat(1), .bump, .up],
             [.flat(2), .up, .flat(1), .down, .flat(2)],
             [.flat(1), .bump, .flat(1), .bump, .flat(1), .bump, .flat(2)]]
        case .loopyLouie:
            [[.flat(1), .down, .flat(1), .up, .bump, .down, .flat(1), .up, .flat(1)],
             [.flat(3), .loop, .flat(4)],
             [.flat(2), .bump, .flat(2), .bump, .flat(2)],
             [.flat(4)]]
        case .jumpyJunction:
            [[.flat(1), .down, .flat(1), .up, .ramp, .flat(5)],
             [.flat(2), .up, .flat(3), .down, .flat(2)],
             [.flat(4), .ramp, .flat(4)],
             [.flat(3), .bump, .flat(4)]]
        case .loopDeLeap:
            [[.flat(1), .down, .flat(1), .up, .flat(1), .loop, .flat(6)],
             [.flat(2), .up, .flat(4), .down, .flat(2)],
             [.flat(3), .loop, .flat(6)],
             [.flat(2), .ramp, .flat(5), .bump, .flat(3)]]
        case .thunderMountain:
            [[.flat(1), .down, .flat(1), .up, .flat(2), .up, .flat(2), .down, .flat(1), .down, .flat(1)],
             [.up, .flat(3), .loop, .flat(7)],
             [.flat(2), .ramp, .flat(2), .bump, .flat(2), .bump, .flat(3)],
             [.flat(3), .up, .flat(4), .down, .flat(3)],
             [.flat(3)]]
        case .megaMega:
            [[.flat(1), .down, .flat(2), .up, .flat(1), .up, .bump, .flat(2), .down, .flat(3)],
             [.flat(5), .loop, .flat(7)],
             [.flat(2), .up, .flat(1), .up, .flat(2), .down, .flat(1), .down, .flat(3)],
             [.flat(4), .loop, .flat(8)],
             [.flat(3), .ramp, .flat(2), .bump, .flat(2), .bump, .flat(4)]]
        }
    }

    // Keep the original opening of each route. Add distinct, exchangeable
    // sectors with level connectors. The last straight clears the finish orbit.
    private static func extendedRows(_ track: HWvHTrack, variant: Int) -> [[Piece]] {
        let bends: [Piece] = [.flat(2), .slalom, .bump, .flat(3)]
        let ridge: [Piece] = [.flat(2), .up, .flat(1), .up, .flat(2), .down, .flat(1), .down, .flat(2)]
        let dive: [Piece] = [.flat(1), .down, .flat(2), .slalom, .up, .flat(2)]
        let flight: [Piece] = [.flat(2), .ramp, .flat(3), .bump, .flat(1), .ramp, .flat(3)]
        let crest: [Piece] = [.flat(2), .up, .flat(2), .loop, .flat(2), .down, .flat(3)]
        let weave: [Piece] = [.flat(1), .slalom, .flat(1), .up, .flat(1), .down, .flat(1)]
        let valley: [Piece] = [.flat(2), .down, .flat(3), .up, .bump, .flat(2), .up, .down, .flat(1)]
        let launch: [Piece] = [.flat(2), .ramp, .flat(3), .loop, .flat(4)]
        let sprint: [Piece] = [.flat(1), .bump, .flat(3), .up, .flat(2), .down, .flat(3)]
        var sectors: [[Piece]]
        switch track {
        case .wiggleWorm: sectors = [bends, ridge, dive, sprint, weave, flight, valley]
        case .mountKaboom: sectors = [ridge, valley, flight, dive, sprint, bends, crest, weave]
        case .loopyLouie: sectors = [crest, bends, sprint, launch, dive, ridge, weave, flight, crest]
        case .jumpyJunction: sectors = [flight, weave, ridge, sprint, dive, flight, valley, bends, launch]
        case .loopDeLeap: sectors = [launch, valley, crest, flight, bends, weave, ridge, launch, dive, sprint]
        case .thunderMountain: sectors = [dive, crest, ridge, bends, valley, launch, weave, sprint, flight, dive, ridge]
        case .megaMega: sectors = [flight, sprint, launch, weave, valley, bends, ridge, crest, dive, flight, launch, sprint]
        }
        // Alternate the middle sectors between heats even on a pinned track.
        let split = (variant * 3) % sectors.count
        sectors = Array(sectors[split...] + sectors[..<split])
        if variant % 2 != 0 { sectors.reverse() }
        return rows(track) + sectors + [[.flat(2), .up, .flat(2), .down, .flat(5)]]
    }

    init(track: HWvHTrack, variant: Int = 0) {
        let vertical = V(0, 1, 0)
        var points = [Sample(point: .zero, forward: [0, 0, -1], right: [1, 0, 0], up: vertical,
                             distance: 0, isLoop: false, jump: 0, isTunnel: false)]
        var rings: [ClosedRange<Float>] = []
        var launches: [(index: Int, ramp: Bool)] = []
        var distance = 0.0
        var buried = false

        func append(_ point: V, _ tangent: V, normal: V = [0, 1, 0], loop: Bool = false) {
            distance += Double(simd_distance(points.last!.point, point))
            let forward = simd_normalize(tangent)
            let right = simd_normalize(simd_cross(forward, normal))
            points.append(Sample(point: point, forward: forward, right: right, up: simd_cross(right, forward),
                                 distance: Float(distance), isLoop: loop, jump: 0, isTunnel: buried))
        }

        for (rowIndex, row) in Self.extendedRows(track, variant: variant).enumerated() {
            let heading = V(0, 0, rowIndex.isMultiple(of: 2) ? -1 : 1)
            let right = simd_cross(heading, vertical)
            if rowIndex > 0 {
                let start = points.last!.point
                buried = start.y < 0
                // Ease curvature and camber from zero at both connections.
                // Integrate unit tangents by arc length so lane width stays fixed.
                let span = 3.04 + Float((rowIndex + track.id + variant) % 3) * 0.30
                let count = 160
                let step = span / Float(count)
                var point = start
                func yaw(_ t: Float) -> Float { .pi * t - 0.5 * sin(2 * .pi * t) }
                func tangent(_ a: Float) -> V { V(sin(a), 0, 0) - heading * cos(a) }
                for i in 1...count {
                    let t = Float(i) / Float(count)
                    point += tangent(yaw(t - 0.5 / Float(count))) * step
                    let a = yaw(t)
                    let inside = V(cos(a), 0, 0) + heading * sin(a)
                    let bank: Float = 0.105 * (1 - cos(2 * .pi * t))
                    append(point, tangent(a), normal: vertical + inside * bank)
                }
            }

            for piece in row {
                let start = points.last!.point
                buried = start.y < 0 || (piece == .down && start.y == 0)
                if buried { points[points.count - 1].isTunnel = true }
                switch piece {
                case .flat(let count):
                    for i in 1...(40 * count) {
                        append(start + heading * (Float(i) / 50), heading)
                    }
                case .slalom:
                    // A pair of linked sweepers across six track pieces.
                    let width: Float = (rowIndex + variant).isMultiple(of: 2) ? 0.39 : -0.39
                    for i in 1...240 {
                        let a = Float(i) * .pi / 120
                        let side = width * sin(a) * sin(a) * sin(a)
                        let slope = 3 * width * sin(a) * sin(a) * cos(a) * (.pi / 2.4)
                        let point = start + heading * (Float(i) / 50) + right * side
                        append(point, heading + right * slope, normal: vertical - right * (side * 0.32))
                    }
                case .up, .down:
                    // Quintic profile joins both level connectors at zero slope and curvature.
                    let rise: Float = piece == .up ? 0.2 : -0.2
                    for i in 1...40 {
                        let t = Float(i) / 40
                        let y = rise * t * t * t * (t * (t * 6 - 15) + 10)
                        let slope = rise * 30 * t * t * (1 - t) * (1 - t)
                        append(start + heading * (0.8 * t) + vertical * y, heading * 0.8 + vertical * slope)
                    }
                case .bump, .ramp:
                    // Both use the same raised-cosine bed. Only the ramp has a booster.
                    for i in 1...40 {
                        let a = Float(i) * .pi / 20
                        let point = start + heading * (Float(i) / 50) + vertical * (0.05 * (1 - cos(a)))
                        append(point, heading * 0.8 + vertical * (0.1 * .pi * sin(a)))
                        if i == 15 { launches.append((points.count - 1, piece == .ramp)) }
                    }
                case .loop:
                    // Splay the ports so both lanes clear the foot. Sweep sideways
                    // only above the shoulders. The radial normal stays defined
                    // at both vertical tangents and points down at the crown.
                    let entry = Float(distance)
                    points[points.count - 1].isLoop = true
                    let flare: Float = 0.19, shift: Float = 0.20, radius: Float = 0.54
                    func adapter(x: Float, z: Float) {
                        for i in 1...48 {
                            let t = Float(i) / 48
                            let point = start + heading * (z + 0.8 * t) + right * (x - flare * Self.smooth(t))
                            append(point, heading * 0.8 - right * (flare * Self.slope(t)), loop: true)
                        }
                    }
                    adapter(x: 0, z: 0)
                    for i in 1...192 {
                        let t = Float(i) / 192, a = 2 * Float.pi * t
                        let u = min(1, max(0, 2 * t - 0.5))
                        let x = (shift + 2 * flare) * Self.smooth(u) - flare
                        let dx = (shift + 2 * flare) * Self.slope(u) / (.pi * radius)
                        let normal = vertical * cos(a) - heading * sin(a)
                        let point = start + heading * 0.8 + right * x + (vertical - normal) * radius
                        append(point, heading * cos(a) + vertical * sin(a) + right * dx, normal: normal, loop: true)
                    }
                    adapter(x: shift + flare, z: 0.8)
                    rings.append(entry...Float(distance))
                }
            }
        }

        // Evaluate the rail follower's ballistic arc by distance. Fixed launch
        // speeds keep flight and touchdown identical after any countdown seek.
        for launch in launches {
            let lip = points[launch.index]
            let speed: Float = launch.ramp ? 2.30 : 1.84
            let lift = speed * lip.forward.y * (launch.ramp ? 3 : 1.5)
            for i in (launch.index + 1)..<points.count {
                let time = (points[i].distance - lip.distance) / speed
                let height = lip.point.y + lift * time - 0.5 * (9.81 * 0.8) * time * time
                guard height > points[i].point.y, !points[i].isLoop else { break }
                points[i].jump = height - points[i].point.y
            }
        }
        samples = points
        loops = rings
    }

    private static func smooth(_ t: Float) -> Float { t * t * (3 - 2 * t) }
    private static func slope(_ t: Float) -> Float { 6 * t * (1 - t) }

    func sample(at distance: Float) -> Sample {
        guard distance > 0 else { return samples[0] }
        guard distance < length else { return samples.last! }
        var lo = 0, hi = samples.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if samples[mid].distance <= distance { lo = mid } else { hi = mid }
        }
        let a = samples[lo], b = samples[hi]
        if distance == a.distance { return a }
        let span = b.distance - a.distance
        let t = (distance - a.distance) / span
        // Cubic Hermite interpolation preserves the measured tangents at joins.
        let correction = (a.forward * (1 - t) - b.forward * t) * (span * t * (1 - t))
        let point = a.point + (b.point - a.point) * Self.smooth(t) + correction
        let forward = simd_normalize(a.forward + (b.forward - a.forward) * t)
        let normal = a.up + (b.up - a.up) * t
        let right = simd_normalize(simd_cross(forward, normal))
        return Sample(point: point, forward: forward, right: right, up: simd_cross(right, forward),
                      distance: distance, isLoop: a.isLoop && b.isLoop,
                      jump: a.jump + (b.jump - a.jump) * t, isTunnel: a.isTunnel && b.isTunnel)
    }
}
