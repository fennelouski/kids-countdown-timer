import Foundation
import simd

/// Index races by the countdown, so seeking or reopening never requires
/// simulating earlier races, even for dates years into the future.
struct HWvHSeries: Equatable {
    struct Heat: Equatable {
        let track: HWvHTrack
        let number: Int
        let progress: Float
        let seed: UInt32
    }

    private let seed: UInt32
    private let duration: Double
    private let order: [HWvHTrack]
    private let cycle: Double
    private let scale: Double

    init(timer: Countdown) {
        self.init(track: timer.hwvhTrack, seed: timer.activeHWvHSeed,
                  duration: timer.kind == .duration ? Double(timer.durationSeconds) : timer.dueAt.timeIntervalSince(timer.beganAt))
    }

    init(track: HWvHTrack?, seed: UInt32, duration: Double) {
        self.seed = seed
        self.duration = max(10, duration)
        let tracks = track.map { [$0] } ?? Self.rotation(seed: seed)
        order = tracks
        let lap = tracks.reduce(0) { $0 + Self.seconds($1) }
        cycle = lap
        // Fit the nearest whole number of races. The final heat ends at zero.
        var span = floor(self.duration / lap) * lap
        for next in tracks {
            let time = Self.seconds(next)
            if span > 0 && span + time * 0.5 > self.duration { break }
            span += time
        }
        scale = span / self.duration
    }

    private static func seconds(_ track: HWvHTrack) -> Double {
        // Driving budgets include extra time for hairpins and stunts.
        switch track {
        case .wiggleWorm: 14
        case .mountKaboom: 18
        case .loopyLouie: 23
        case .jumpyJunction: 26
        case .loopDeLeap: 32
        case .thunderMountain: 39
        case .megaMega: 49
        }
    }

    static func rotation(seed: UInt32) -> [HWvHTrack] {
        var order = HWvHTrack.allCases
        var random = RacingRandom(state: seed)
        for i in (1..<order.count).reversed() {
            order.swapAt(i, Int(random.next() % UInt32(i + 1)))
        }
        return order
    }

    func heat(remaining: Double) -> Heat {
        // Extending past the original start visits earlier races.
        let time = (duration - max(0, remaining)) * scale
        let lap = floor(time / cycle)
        var offset = time - lap * cycle
        var number = Int(lap) * order.count
        if remaining <= 0 && offset < 0.00001 {
            offset = cycle
            number -= order.count
        }
        for (index, track) in order.enumerated() {
            let span = Self.seconds(track)
            if offset < span || (remaining <= 0 && offset <= span + 0.00001) || index == order.count - 1 {
                return Heat(track: track, number: number, progress: Float(min(1, max(0, offset / span))),
                            seed: seed &+ UInt32(truncatingIfNeeded: number) &* 0x9E37_79B9)
            }
            offset -= span
            number += 1
        }
        preconditionFailure("Every race series contains a track")
    }
}

struct RacingRandom {
    var state: UInt32
    mutating func next() -> UInt32 {
        state = state &* 1664525 &+ 1013904223
        return state
    }
    mutating func unit() -> Float { Float(next() >> 8) / 16777216 }
}

private typealias V = SIMD3<Float>
private func smooth(_ from: Float, _ to: Float, _ x: Float) -> Float {
    let t = max(0, min(1, (x - from) / (to - from)))
    return t * t * (3 - 2 * t)
}

/// The racers share a pace curve, trading the lead with independent
/// bursts of speed. Generate the curve once from the rails.
struct HWvHRace {
    struct Car {
        let distance: Float
        let transform: simd_float4x4
        let boost: Float
    }
    struct Shot {
        let left, right: Car
        let eye, target: SIMD3<Float>
    }

    let course: HWvHCourse
    private let times: [Float]

    init(course: HWvHCourse) {
        self.course = course
        let samples = course.samples
        var times: [Float] = [0]
        times.reserveCapacity(samples.count)
        var speed: Float = 0.42
        for i in 1..<samples.count {
            let s = samples[i]
            let step = s.distance - samples[i-1].distance
            let ahead = course.sample(at: s.distance + 0.26)
            let turn = min(1, abs(simd_dot(ahead.forward, s.right)) * 1.8)
            let target: Float = s.isLoop ? 2.25 : 1.78 - turn * 1.03 - 0.74 * s.forward.y
            speed += (target - speed) * min(1, step / 0.15)
            times.append(times[i-1] + step / speed)
        }
        self.times = times
    }

    func distance(at progress: Float) -> Float {
        let time = times.last! * progress
        var low = 0, high = times.count - 1
        while high > low + 1 {
            let mid = (low + high) / 2
            if times[mid] <= time { low = mid } else { high = mid }
        }
        let amount = (time - times[low]) / (times[high] - times[low])
        let a = course.samples[low].distance, b = course.samples[high].distance
        return 0.24 + (a + (b - a) * amount) * (course.length - 0.4) / course.length
    }

    func shot(progress: Float, seed: UInt32, aspect: Float) -> Shot {
        let d = distance(at: progress)
        let tail = course.length - d
        let phase = Float(seed % 628) / 100
        let beat = d * 1.21 + phase
        let spread = smooth(0.25, 1.5, d) * (0.33 + 0.67 * smooth(0.18, 1.1, tail))
        let gap = (0.104 * sin(beat) + 0.045 * sin(beat * 1.77)) * spread
        let surge = cos(beat) * spread
        let left = car(distance: d + gap, lane: -0.076, boost: max(0, surge))
        let right = car(distance: d - gap, lane: 0.076, boost: max(0, -surge))

        // Keep the horizon steady over ramps. Follow the rail behind the
        // racers, looking into a bend before they reach its apex.
        let portrait = 1 - smooth(0.48, 1.35, aspect)
        let side: Float = seed & 1 == 0 ? -1 : 1
        let reach = 0.58 + portrait * 0.26
        let here = course.sample(at: d)
        let behind = course.sample(at: d - reach)
        let ahead = course.sample(at: d + 0.30)
        let height = (left.transform.columns.3.y + right.transform.columns.3.y) * 0.5
        let ground = max(height, behind.point.y)
        var eye = behind.point + behind.forward * min(0, d - reach)
        let lateral = side * 0.078 * sin(d * 0.66 + phase)
        eye += behind.right * lateral
        eye.y = ground + 0.234 + portrait * 0.18 + 0.05 * (1 + sin(d * 0.46 + phase))
        var target = here.point * 0.86 + ahead.point * 0.14
        target.y = height + 0.030

        // Swing outside the loop, following the cars around the ring
        // without turning the audience upside down.
        for loop in course.loops where d > loop.lowerBound - 1.5 && d < loop.upperBound + 1.5 {
            let a = course.sample(at: loop.lowerBound)
            let b = course.sample(at: loop.upperBound)
            let center = (a.point + b.point) * 0.5 + V(0,0.54,0)
            let blend = smooth(loop.lowerBound - 1.5, loop.lowerBound + 0.56, d)
                * (1 - smooth(loop.upperBound - 0.48, loop.upperBound + 1.5, d))
            // Look in from the entry shoulder. With the lens near the
            // ring's axis the outer guardrail can't mask the drivers.
            let focus = here.point * 0.92 + center * 0.08 + V(0,0.045,0)
            let arcStart = loop.lowerBound + 0.82
            let arcEnd = loop.upperBound - 0.82
            let leave = smooth(arcEnd - 1.05, arcEnd, d)
            let along = min(d - arcStart, 0) + max(0, d - arcEnd)
            let across = (0.89 + portrait * 0.55) * (1 - leave) + 0.08 * leave
            let offset = -a.right * across + a.forward * (along - 0.22) + V(0,0.08,0)
            eye += (center + offset - eye) * blend
            target += (focus - target) * blend
        }

        // Finish the orbit before the lens reaches the gantry, then
        // follow the leaders head-on through the middle of the arch.
        let finish = 1 - smooth(1.06, 2.78, tail)
        let end = course.sample(at: course.length)
        let angle = finish * Float.pi
        let orbit = end.right * (side * sin(angle)) - end.forward * cos(angle)
        eye += (orbit + end.forward) * reach - behind.right * (lateral * finish)
        eye.y += (height + 0.20 - eye.y) * finish + 0.09 * sin(angle)
        target += (here.point + V(0, height - here.point.y + 0.055, 0) - target) * finish
        return Shot(left: left, right: right, eye: eye, target: target)
    }

    private func car(distance d: Float, lane: Float, boost: Float) -> Car {
        func position(_ s: HWvHCourse.Sample) -> V { s.point + s.right * lane + V(0, s.jump, 0) }
        let s = course.sample(at: d)
        let nose = position(course.sample(at: d + 0.048))
        let rear = position(course.sample(at: d - 0.048))
        let forward = simd_normalize(nose - rear)
        let right = simd_normalize(simd_cross(forward, s.up))
        let up = simd_cross(right, forward)
        let point = position(s) + 0.001 * up
        return Car(distance: d, transform: simd_float4x4(
            SIMD4(right,0), SIMD4(up,0), SIMD4(-forward,0), SIMD4(point,1)
        ), boost: smooth(0.38, 1, boost))
    }
}
