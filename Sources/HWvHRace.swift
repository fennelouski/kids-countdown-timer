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
        var opacity: Float = 1
        var variant: Int { Int(number.magnitude % 3) }
    }

    private let seed: UInt32
    private let duration: Double
    private let order: [HWvHTrack]
    private let cycle: Double
    private let startOffset: Double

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
        // Align the finish flag to zero without ever time-compressing a
        // course. A short countdown joins a race in progress. Long timers
        // include as many full heats as fit after that opening shot.
        let remainder = self.duration.truncatingRemainder(dividingBy: lap)
        var span = 0.0
        for track in tracks where span < remainder { span += Self.seconds(track) }
        startOffset = span - remainder
    }

    static func seconds(_ track: HWvHTrack) -> Double {
        // Rounded integrated driving times plus a brief finish hold.
        [72, 84, 98, 98, 113, 125, 139][track.id]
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
        let time = startOffset + duration - max(0, remaining)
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
                let another = remaining > span - offset + 0.00001
                let fromStart = min(1, max(0, offset / 0.56))
                let toEnd = min(1, max(0, (span - offset) / 0.48))
                let fade = min(number == 0 ? 1 : fromStart, another ? toEnd : 1)
                let progress = min(1, max(0, offset / (span - (another ? 0.82 : 0))))
                return Heat(track: track, number: number, progress: Float(progress),
                            seed: seed &+ UInt32(truncatingIfNeeded: number) &* 0x9E37_79B9,
                            opacity: smooth(0, 1, Float(fade)))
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
    private let times: [Double]
    private let speeds: [Float]
    private let startTime: Double
    let travelTime: Double

    init(course: HWvHCourse) {
        self.course = course
        let samples = course.samples
        // Plan velocity squared over measured arc length. The lateral
        // acceleration cap increases slightly as the road banks inward.
        var limits = samples.map { point -> Float in
            let cruise: Float = 1.89 - 0.32 * point.forward.y
            return cruise * cruise
        }
        for i in 1..<(samples.count - 1) {
            let a = samples[i - 1], b = samples[i + 1], s = samples[i]
            if s.isLoop { continue }
            let curvature = abs(simd_dot(b.forward - a.forward, s.right)) / (b.distance - a.distance)
            let grip = 2.40 + 2.5 * abs(s.right.y)
            limits[i] = min(limits[i], grip / max(0.01, curvature))
        }

        // Store kinetic energy on the approach, exchange it for height
        // through the ring, and recover it on the descent. Leave enough
        // speed at the crown for contact even without a retaining rail.
        for loop in course.loops {
            let base = course.sample(at: loop.lowerBound).point.y
            for i in samples.indices {
                let s = samples[i]
                let gap = max(0, loop.lowerBound - s.distance, s.distance - loop.upperBound)
                if gap > 1.55 { continue }
                if gap == 0 {
                    limits[i] = max(3.35, 10.24 - 6 * (s.point.y - base))
                } else {
                    let weight = 1 - smooth(0, 1.55, gap)
                    limits[i] += (10.24 - limits[i]) * weight
                }
            }
        }

        // A forward traction pass limits exit acceleration. A reverse pass
        // finds where to begin braking, even before a blind hairpin.
        for i in samples.indices where samples[i].distance < 0.24 { limits[i] = 0.18 }
        for i in 1..<samples.count {
            let step = samples[i].distance - samples[i - 1].distance
            let acceleration: Float = samples[i].isLoop ? 3.1 : 2.45
            limits[i] = min(limits[i], limits[i - 1] + 2 * acceleration * step)
        }
        for i in stride(from: samples.count - 2, through: 0, by: -1) {
            let step = samples[i + 1].distance - samples[i].distance
            limits[i] = min(limits[i], limits[i + 1] + 6.4 * step)
        }

        // A compact raised-cosine window eases the change in acceleration.
        let speeds = limits.indices.map { i -> Float in
            var energy: Float = 0, weight: Float = 0
            for j in max(0, i - 10)...min(limits.count - 1, i + 10) {
                let x = min(1, abs(samples[j].distance - samples[i].distance) / 0.16)
                let w = 1 + cos(Float.pi * x)
                energy += w * limits[j]
                weight += w
            }
            return sqrt(energy / weight)
        }
        var times: [Double] = [0]
        times.reserveCapacity(samples.count)
        for i in 1..<samples.count {
            let step = samples[i].distance - samples[i - 1].distance
            times.append(times[i - 1] + 2 * Double(step) / Double(speeds[i] + speeds[i - 1]))
        }
        func time(at d: Float) -> Double {
            let i = samples.firstIndex { $0.distance >= d }!
            let f = (d - samples[i - 1].distance) / (samples[i].distance - samples[i - 1].distance)
            return times[i - 1] + Double(f) * (times[i] - times[i - 1])
        }
        self.times = times
        self.speeds = speeds
        startTime = time(at: 0.24)
        travelTime = time(at: course.length - 0.16) - startTime
    }

    func distance(at progress: Float) -> Float {
        let time = startTime + travelTime * Double(min(1, max(0, progress)))
        var low = 0, high = times.count - 1
        while high > low + 1 {
            let mid = (low + high) / 2
            if times[mid] <= time { low = mid } else { high = mid }
        }
        // Integrate the linear velocity across this station. Unlike a
        // linear position interpolation, both sides share the join speed.
        let dt = Float(time - times[low])
        let u = dt / Float(times[high] - times[low])
        return course.samples[low].distance + dt * (speeds[low] + 0.5 * u * (speeds[high] - speeds[low]))
    }

    func shot(progress: Float, seed: UInt32, aspect: Float) -> Shot {
        let d = distance(at: progress)
        let tail = course.length - d
        let phase = Float(seed % 628) / 100
        let beat = d * 0.64 + phase
        let spread = smooth(0.25, 1.5, d) * (0.33 + 0.67 * smooth(0.18, 1.1, tail))
        let gap = (0.104 * sin(beat) + 0.045 * sin(beat * 1.77)) * spread
        let surge = cos(beat) * spread
        let left = car(distance: d + gap, lane: -0.076, boost: max(0, surge))
        let right = car(distance: d - gap, lane: 0.076, boost: max(0, -surge))

        // Keep the horizon steady over ramps. Follow the rail behind the
        // racers, looking into a bend before they reach its apex.
        let portrait = 1 - smooth(0.48, 1.35, aspect)
        let side: Float = seed & 1 == 0 ? -1 : 1
        let reach = 0.64 + portrait * 0.26
        let here = course.sample(at: d)
        let behind = course.sample(at: d - reach)
        let ahead = course.sample(at: d + 0.30)
        let height = (left.transform.columns.3.y + right.transform.columns.3.y) * 0.5
        let delta = height - behind.point.y
        let ground = 0.5 * (height + behind.point.y + sqrt(delta * delta + 0.0025))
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
            let along = min(d - arcStart, 0) * (1 - smooth(arcStart - 0.6, arcStart, d))
                + max(0, d - arcEnd) * smooth(arcEnd, arcEnd + 0.6, d)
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
        // Fit the tire contact plane to the two axles. Using just the rail
        // center sinks the tires at the foot of a loop and lifts them on crests.
        let contact = simd_dot((nose + rear) * 0.5 - position(s), up)
        let point = position(s) + (contact + 0.0008) * up
        return Car(distance: d, transform: simd_float4x4(
            SIMD4(right,0), SIMD4(up,0), SIMD4(-forward,0), SIMD4(point,1)
        ), boost: smooth(0.38, 1, boost))
    }
}
