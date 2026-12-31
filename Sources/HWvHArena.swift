import SceneKit
import simd

// Batch the static arena off the display thread, using the same framing
// samples as the two moving cars.
private typealias V = SIMD3<Float>

struct HWvHArena: Sendable {
    let track: HWvHTrack
    let variant: Int
    let race: HWvHRace
    private let mesh: RacingMesh

    init(track: HWvHTrack, variant: Int = 0) {
        self.variant = variant
        self.track = track
        let course = HWvHCourse(track: track, variant: variant)
        race = HWvHRace(course: course)
        var batch = RacingMesh()
        batch.landscape(course, track: track)
        batch.road(course, track: track)
        mesh = batch
    }

    @MainActor func node() -> SCNNode { mesh.node() }
}

private struct RacingMesh: Sendable {
    private let vertical = V(0, 1, 0)
    private let ink = 0x182848, cream = 0xfff6df, gold = 0xffcd32
    private let floorY: Float = -0.26
    private struct Vertex: Sendable {
        let point, normal: V
        let tint: SIMD4<Float>
    }
    private var vertices: [Vertex] = []
    private var indices: [UInt32] = []
    private var colors: [Int: SIMD4<Float>] = [:]

    @MainActor func node() -> SCNNode {
        let data = vertices.withUnsafeBytes { Data($0) }
        func source(_ kind: SCNGeometrySource.Semantic, _ offset: Int, _ n: Int) -> SCNGeometrySource {
            SCNGeometrySource(data: data, semantic: kind, vectorCount: vertices.count, usesFloatComponents: true,
                              componentsPerVector: n, bytesPerComponent: 4, dataOffset: offset,
                              dataStride: MemoryLayout<Vertex>.stride)
        }
        let geometry = SCNGeometry(sources: [source(.vertex, 0, 3), source(.normal, 16, 3), source(.color, 32, 4)],
                                  elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.isDoubleSided = true
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    private mutating func quad(_ a: V, _ b: V, _ c: V, _ d: V, _ color: Int) {
        let i = UInt32(vertices.count)
        let normal = simd_normalize(simd_cross(b - a, d - a))
        if colors[color] == nil {
            func channel(_ shift: Int) -> Float { pow(Float(color >> shift & 255) / 255, 2.2) }
            colors[color] = [channel(16), channel(8), channel(0), 1]
        }
        let tint = colors[color]!
        for p in [a,b,c,d] { vertices.append(Vertex(point: p, normal: normal, tint: tint)) }
        indices += [i,i+1,i+2,i,i+2,i+3]
    }

    private mutating func box(_ center: V, _ size: V, _ color: Int) {
        let a = center - size * 0.5, b = center + size * 0.5
        let x = V(size.x,0,0), y = V(0,size.y,0), z = V(0,0,size.z)
        quad(a, a+y, b-z, a+x, color)
        quad(a, a+z, b-x, a+y, color)
        quad(a, a+x, b-y, a+z, color)
        quad(b, b-x, a+z, b-y, color)
        quad(b, b-y, a+x, b-z, color)
        quad(b, b-z, a+y, b-x, color)
    }

    private mutating func cone(_ base: V, _ radius: Float, _ top: Float, _ height: Float, _ color: Int) {
        let cap = base + vertical * height
        var r = V(1,0,0)
        for j in 1...8 {
            let angle = Float(j) * .pi / 4
            let next = V(cos(angle), 0, sin(angle))
            quad(base + r * radius, cap + r * top, cap + next * top, base + next * radius, color)
            if top > 0 { quad(cap, cap + next * top, cap + r * top, cap + r * top, color) }
            r = next
        }
    }

    mutating func road(_ course: HWvHCourse, track: HWvHTrack) {
        // HWvH WideLoop.section, relative to the top of the driving surface.
        let rail = [0x155cb1,0xb22f4d,0x2056bb,0x084c72,0x5925b0,0x2056bb,0x163767][track.rawValue]
        let bed = [0xff7221,0xffc329,0xff6412,0x1ebdb8,0xfe6915,0xe94749,0xff7620][track.rawValue]
        let w = course.halfWidth, outer = w + 0.02
        let section: [(Float,Float,Int)] = [
            (-outer,-0.02,rail), (-outer,0.04,cream), (-w,0.04,rail), (-w,0,bed),
            (-0.155,0,cream), (-0.148,0,bed), (0.148,0,cream), (0.155,0,bed),
            (w,0,rail), (w,0.04,cream), (outer,0.04,rail), (outer,-0.02,ink), (-outer,-0.02,ink)
        ]
        var previous = course.samples[0]
        var edge = section.map { previous.point + previous.right * $0.0 + previous.up * $0.1 }
        for s in course.samples.dropFirst() {
            // Coalesce coplanar stations on the long straights.
            if s.distance < course.length && s.distance - previous.distance < 0.075 &&
                simd_dot(s.forward, previous.forward) > 0.99999 && simd_dot(s.up, previous.up) > 0.99999 && !s.isLoop { continue }
            let next = section.map { s.point + s.right * $0.0 + s.up * $0.1 }
            let stripe = Int(s.distance * 5).isMultiple(of: 2)
            for j in 0..<(section.count - 1) {
                var color = section[j].2
                if j == 1 || j == 9 { color = stripe ? cream : 0xf1323d }
                if j == 5 && s.isTunnel { color = 0x2b4160 }
                quad(edge[j], edge[j+1], next[j+1], next[j], color)
            }
            func mark(_ l: Float, _ r: Float, _ color: Int) {
                let p = previous.point + previous.up * 0.0008, q = s.point + s.up * 0.0008
                quad(p + previous.right*l, p + previous.right*r, q + s.right*r, q + s.right*l, color)
            }
            if Int(s.distance / 0.14).isMultiple(of: 2) { mark(-0.004, 0.004, cream) }
            if s.isTunnel {
                for x: Float in [-0.136,0.136] { mark(x - 0.004, x + 0.004, 0x2deafa) }
            }
            edge = next
            previous = s
        }
        // A short run-off beyond the playable track fills the foreground
        // of the finish shot without moving the flag or the timing line.
        let runOff = previous.forward * 0.50
        for j in 0..<(section.count - 1) {
            quad(edge[j], edge[j+1], edge[j+1] + runOff, edge[j] + runOff, section[j].2)
        }
        for d in stride(from: Float(0.15), to: course.length, by: 0.6) {
            let s = course.sample(at: d)
            guard !s.isLoop else { continue }
            let height = s.point.y - floorY - 0.025
            for side: Float in [-1,1] {
                let p = s.point + s.right * (side * 0.155)
                box(V(p.x, floorY + height * 0.5, p.z), [0.046, height, 0.046], rail)
                box(V(p.x, floorY + 0.014, p.z), [0.085,0.028,0.085], ink)
                if s.isTunnel {
                    let lamp = s.point + s.right * (side * 0.218)
                    box(lamp + [0,0.045,0], [0.035,0.14,0.035], ink)
                    box(lamp + [0,0.122,0], [0.046,0.035,0.046], 0x72f9ff)
                }
            }
        }
        for d in stride(from: Float(1.1), to: course.length-0.9, by: 2.8) {
            for gap: Float in [0,0.10,0.20] {
                let s = course.sample(at: d + gap)
                let p = s.point + s.up * 0.002
                for side: Float in [-1,1] {
                    let span = s.right * (side * 0.10) - s.forward * 0.055
                    quad(p, p + span, p + span + s.forward*0.034, p + s.forward*0.034, gold)
                }
            }
        }
        gate(course.sample(at: 0.10), finish: false)
        gate(course.sample(at: course.length - 0.32), finish: true)
    }

    private mutating func gate(_ s: HWvHCourse.Sample, finish: Bool) {
        // All seven preset gates face along Z.
        let p = s.point
        for i in 0..<12 {
            for j in 0..<3 {
                let offset = V(Float(i)*0.03-0.165,0.002,Float(j-1)*0.03)
                box(p + offset, [0.0301,0.003,0.0301], (i+j).isMultiple(of: 2) ? ink : cream)
            }
        }
        for sign: Float in [-1,1] {
            let foot = p + V(sign*0.24,0,0)
            box(foot + [0,0.12,0], [0.032,0.66,0.035], ink)
            box(foot + [0,0.05,0], [0.049,0.24,0.051], 0xe13245)
            box(foot + [0,0.46,0], [0.040,0.024,0.041], gold)
            for i in 0..<5 {
                for j in 0..<3 {
                    let center = foot + V(sign*(0.031+Float(i)*0.03),0.36+Float(j)*0.03,0)
                    box(center, [0.03,0.03,0.006], (i+j).isMultiple(of: 2) ? ink : cream)
                }
            }
        }
        guard finish else { return }
        box(p + [0,0.395,0],[0.49,0.085,0.035],ink)
        for i in 0..<14 {
            for j in 0..<2 where (i+j).isMultiple(of: 2) {
                box(p + V(Float(i)*0.032-0.208,0.379+Float(j)*0.032,0),[0.032,0.032,0.037],cream)
            }
        }
    }

    mutating func landscape(_ course: HWvHCourse, track: HWvHTrack) {
        let alpine = track == .thunderMountain
        let sand = track == .mountKaboom || track == .jumpyJunction
        var random = RacingRandom(state: UInt32(track.rawValue) + 718)
        let lo = course.samples.reduce(V.zero) { simd_min($0, $1.point) }
        let hi = course.samples.reduce(V.zero) { simd_max($0, $1.point) }
        let center = V((lo.x + hi.x)/2, floorY, (lo.z + hi.z)/2)
        let grass = alpine ? 0xc3e6f6 : sand ? 0xffce83 : 0x90ce67
        let forest = alpine ? 0x31878a : sand ? 0xe5773b : 0x14876e
        let ridge = alpine ? 0x709acf : sand ? 0xc85334 : 0x487f9c
        let extent = (hi - lo) * 0.5
        let radius = simd_length(SIMD2(extent.x, extent.z)) + 4.6
        box(center - [0,0.05,0], [radius * 3,0.1,radius * 3], grass)
        // Two rings of distant hills behind the trackside trees.
        for i in 0..<54 {
            let a = Float(i) * 2.4
            let direction = V(cos(a),0,sin(a))
            let p = center + direction * (radius + random.unit()*6)
            let h = 1.8 + random.unit()*4.6
            let r = 1.7 + random.unit()*1.7
            cone(p, r, r*0.28, h*0.72, ridge)
            cone(p + vertical*(h*0.72), r*0.28, sand ? r*0.24 : 0.0, h*0.28, sand ? 0xff9851 : 0xf7faff)
            cone(center + direction*(radius - 1.4), 1.6, 0.45, 0.75+random.unit()*1.2, forest)
        }
        for i in 0..<420 {
            let p = center + V((random.unit()-0.5)*(hi.x-lo.x+10),0,(random.unit()-0.5)*(hi.z-lo.z+10))
            if lo.x-1.05 < p.x && p.x < hi.x+1.05 && lo.z-1.0 < p.z && p.z < hi.z+1.0 { continue }
            let h = 0.46 + random.unit()*1.35
            cone(p, h*0.23, h*0.23, 0.002, alpine ? 0x8cb8cd : sand ? 0xdc9148 : 0x5bab67)
            if sand && i % 3 == 0 {
                cone(p,h*0.29,h*0.21,h*0.61,0xd95d41)
                cone(p+vertical*(h*0.61),h*0.24,h*0.19,h*0.08,0xff9654)
            } else {
                box(p + vertical*(h*0.18), [0.06,h*0.36,0.06],0x723c37)
                cone(p + vertical*(h*0.20), h*0.23, 0, h*0.55, 0x187262)
                cone(p + vertical*(h*0.38), h*0.20, 0, h*0.52, forest)
                cone(p + vertical*(h*0.55), h*0.15, 0, h*0.45, alpine ? cream : sand ? 0xffac32 : 0x4db75b)
            }
        }
        for sign: Float in [-1,1] {
            let x = sign < 0 ? lo.x - 0.92 : hi.x + 0.92
            for i in -2...2 {
                let p = V(x, floorY, center.z + Float(i)*1.42)
                stand(p, facing: -sign, random: &random)
            }
        }
        for sign: Float in [-1,1] {
            let z = sign < 0 ? lo.z - 0.81 : hi.z + 0.81
            for i in 0...10 {
                let p = V(center.x + Float(i-5)*0.52, floorY, z)
                box(p + [0,0.26,0], [0.018,0.52,0.018],ink)
                let tint = [0xff3652,0x2357ba,gold][i%3]
                let tip = p + [0,0.62,0]
                quad(tip, tip+[0.18,-0.07,0], tip+[0.18,-0.07,0], tip-[0,0.14,0],tint)
            }
        }
    }

    private mutating func stand(_ p: V, facing: Float, random: inout RacingRandom) {
        let fans = [0xff4562,0xff8d11,0x1cdabe,cream,0x4f87ff,gold]
        for i in 0..<3 {
            let row = p + V(-Float(i)*0.115*facing,0.17+Float(i)*0.085,0)
            box(row,[0.13,0.15,1.27],i == 0 ? 0x2458aa : ink)
            for j in 0..<12 {
                let fan = row + V(0,0.12,Float(j)*0.10-0.55)
                box(fan,[0.065,0.10,0.073],fans[Int(random.next() % 6)])
                box(fan+[0,0.06,0],[0.055,0.055,0.055],j%3 == 0 ? 0xad6745 : 0xffcc87)
            }
        }
        for side: Float in [-1,1] {
            box(p + V(-facing*0.30,0.36,side*0.57),[0.038,0.72,0.038],ink)
        }
        box(p + V(-facing*0.12,0.72,0),[0.51,0.035,1.36],cream)
        box(p + V(facing*0.138,0.70,0),[0.03,0.06,1.36],0xff4058)
    }
}
