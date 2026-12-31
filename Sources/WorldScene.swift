import Foundation
import simd

typealias V3 = SIMD3<Float>
typealias V4 = SIMD4<Float>

struct WorldVertex {
    var position: V4
    var normal: V4
    var pigment: V4
    // roughness, metalness, emissive strength, procedural material
    var surface: V4
    // Rest coordinates and RideSurface ID. Zero protects authored artwork.
    var material = V4.zero
}

struct WorldMesh {
    var vertices: [WorldVertex] = []
    var indices: [UInt32] = []
    private(set) var bounds: (V3, V3) = (.zero, .zero)

    mutating func triangle(_ a: V3, _ b: V3, _ c: V3, _ color: V4, _ surface: V4) {
        let normal = simd_cross(b-a,c-a)
        guard simd_length_squared(normal) > 1e-10 else { return }
        let n = simd_normalize(normal)
        let first = UInt32(vertices.count)
        for p in [a,b,c] {
            vertices.append(.init(position: V4(p,1), normal: V4(n,0), pigment: color, surface: surface))
            bounds = (simd_min(bounds.0,p),simd_max(bounds.1,p))
        }
        indices += [first,first+1,first+2]
    }

    mutating func quad(_ a: V3, _ b: V3, _ c: V3, _ d: V3, _ color: V4, _ mat: V4) {
        triangle(a,b,c,color,mat)
        triangle(a,c,d,color,mat)
    }

    mutating func tube(_ a: V3, _ b: V3, _ radius: Float, _ color: V4, _ mat: V4, sides: Int = 8) {
        guard simd_distance_squared(a, b) > 0.000_01 else { return }
        let z = simd_normalize(b-a)
        let seed = abs(z.y) < 0.9 ? V3(0,1,0) : V3(1,0,0)
        let x = simd_normalize(simd_cross(seed,z)), y = simd_cross(z,x)
        let first = UInt32(vertices.count)
        for i in 0..<sides {
            let t = Float(i) * 2 * .pi / Float(sides)
            let n = x*cos(t)+y*sin(t)
            for p in [a,b] {
                let v = p + n*radius
                vertices.append(.init(position: V4(v,1), normal: V4(n,0), pigment: color, surface: mat))
            }
        }
        for i in 0..<sides {
            let x = first+UInt32(i*2), n = first+UInt32(((i+1)%sides)*2)
            indices += [x,n,x+1,n,n+1,x+1]
        }
    }

    mutating func block(_ p: V3, _ x: V3, _ y: V3, _ z: V3, _ color: V4, _ mat: V4) {
        let a=p-x-y-z,b=p+x-y-z,c=p+x+y-z,d=p-x+y-z
        let e=p-x-y+z,f=p+x-y+z,g=p+x+y+z,h=p-x+y+z
        quad(b,a,d,c,color,mat); quad(e,f,g,h,color,mat)
        quad(a,e,h,d,color,mat); quad(f,b,c,g,color,mat)
        quad(d,h,g,c,color,mat); quad(a,b,f,e,color,mat)
    }

    mutating func gem(_ p: V3, _ size: V3, _ color: V4, _ mat: V4, sides: Int = 7) {
        let top=p+V3(0,size.y,0), down=p-V3(0,size.y*0.85,0)
        for i in 0..<sides {
            let a=Float(i)*2 * .pi/Float(sides), b=Float(i+1)*2 * .pi/Float(sides)
            let m=p+V3(cos(a)*size.x,0,sin(a)*size.z)
            let n=p+V3(cos(b)*size.x,0,sin(b)*size.z)
            triangle(top,n,m,color,mat); triangle(down,m,n,color,mat)
        }
    }
}

struct WorldCamera {
    static func horizontal(for forward: V3) -> V3 {
        let right = simd_cross(V3(0,1,0), forward)
        return simd_length_squared(right) < 1e-12 ? V3(1,0,0) : simd_normalize(right)
    }

    var eye: V3
    var target: V3
    var roll: Float = 0
}

enum WorldScene: Float {
    // Corresponds to tintScene.w in CountdownWorld.metal.
    case lightShow = -1, coaster = 0, garden = 1

    static func scene(for theme: Theme) -> Self {
        switch theme {
        case .beams: .lightShow
        case .coaster: .coaster
        default: .garden
        }
    }

    static func rail(_ z: Float) -> V3 {
        let x = 9.5 * sin(z*0.046) + 4.4 * sin(z*0.083 + 0.3)
        let hill = 4.0 * sin(z*0.062) + 2.0 * cos(z*0.121)
        return V3(x,12.2+hill,z)
    }

    static func trackSide(_ z: Float) -> V3 {
        let forward = simd_normalize(rail(z+0.35)-rail(z-0.35))
        return simd_normalize(simd_cross(V3(0,1,0),forward))
    }

    func camera(progress: Float, seconds: Float, reduced: Bool) -> WorldCamera {
        switch self {
        case .lightShow:
            return WorldCamera(eye: .zero, target: V3(0,0,1))
        case .coaster:
            let z = 18 + progress*715 + (reduced ? 0 : sin(seconds*0.33)*0.6)
            let eye = Self.rail(z) + V3(0,2.05,0)
            let ahead = Self.rail(z+14)
            return WorldCamera(eye: eye, target: ahead + V3(0,3.1,0), roll: reduced ? 0 : 0.045*sin(z*0.063))
        case .garden:
            let staticAngle: Float = -0.53
            let angle = staticAngle + progress*0.42 + (reduced ? 0 : sin(seconds*0.115)*0.065)
            // The viewer stays inside the lake ring; the nearest rocky silhouettes begin beyond this orbit.
            let eye=V3(sin(angle)*23,7.0+(reduced ? 0 : sin(seconds*0.24)*0.18),-cos(angle)*26)
            return WorldCamera(eye: eye,target: V3(0,3.7,5))
        }
    }

    func geometry() -> WorldMesh {
        switch self {
        case .lightShow: Self.starLights()
        case .coaster: Self.canyon()
        case .garden: Self.moonGarden()
        }
    }

    // Five beveled, faceted stars. Keep the vertices in local space so the
    // shader can turn each star about its own center and frame the row on phones.
    private static func starLights() -> WorldMesh {
        var mesh = WorldMesh()
        func corner(_ i: Int) -> V3 {
            let a = Float(i % 10) * .pi / 5
            return V3(sin(a), cos(a), 0) * (i.isMultiple(of: 2) ? 1 : 0.49)
        }
        for star in 0..<5 {
            let face = V4(Float(star), 0, 0, 0)
            let rim = V4(Float(star), 1, 0, 0)
            for i in 0..<10 {
                let a = corner(i), b = corner(i+1)
                let bevel = V3(0,0,0.07)
                let innerA = a * 0.87 - bevel, innerB = b * 0.87 - bevel
                mesh.triangle(V3(0,0,-0.34), innerA, innerB, .one, face)
                mesh.quad(innerA, a, b, innerB, .one, rim)
                mesh.triangle(V3(0,0,0.34), b, a, .one, face)
            }
        }
        return mesh
    }

    static func noise(_ i: Int) -> Float {
        var n = UInt32(truncatingIfNeeded: i) &+ 0x9e3779b9
        n = (n ^ (n >> 16)) &* 0x85ebca6b
        n = (n ^ (n >> 13)) &* 0xc2b2ae35
        return Float((n ^ (n >> 16)) & 0xFFFF) / 65_535
    }

    private static let paint = V4(0.53,0.18,0.09,1)
    private static let steel = V4(0.79,0.32,0.115,1)
    private static let highlight = V4(1.0,0.47,0.11,1)
    private static let chassis = V4(0.20,0.105,0.086,1)
    private static let rock = V4(0.39,0.18,0.13,1)
    private static let rough = V4(0.87,0.0,0,0)
    private static let gloss = V4(0.26,0.77,0.06,0)
    private static let light = V4(0.31,0.34,1.75,1)

    static func height(_ x: Float,_ z: Float) -> Float {
        let wall = max(0,abs(x)-15)
        let basin = sin(z*0.051+x*0.12)*1.7 + cos(z*0.13-x*0.46)*0.70
        let dunes = sin(x*0.19+z*0.049)*2.7+cos(x*0.07-z*0.13)*2.2
        return basin + min(13,wall*0.15) + min(1,wall/12)*dunes - 1.5
    }

    private static func canyon() -> WorldMesh {
        var m = WorldMesh()
        for zi in -4..<127 {
            for xi in -27..<27 {
                let x=Float(xi)*5,z=Float(zi)*6.5
                let a=V3(x,height(x,z),z), b=V3(x+5,height(x+5,z),z)
                let c=V3(x+5,height(x+5,z+6.5),z+6.5), d=V3(x,height(x,z+6.5),z+6.5)
                let n=noise(zi*375+xi*199)*0.12
                let fill=V4(0.26+n,0.116+n*0.56,0.098+n*0.42,1)
                m.quad(a,d,c,b,fill,V4(0.94,0,0,2))
            }
        }
        // Scenic mesas and stone needles behind the steel lattice.
        for i in 0..<244 {
            let z=Float(i/2)*6.8 + noise(i*19)*11
            let side: Float=i%2==0 ? -1 : 1
            let x=side*(20+noise(i*97)*57) + rail(z).x*0.40
            let w=2.5+noise(i*37)*11
            let h=2+pow(noise(i*59),1.5)*24
            let ground=height(x,z)-0.6
            mesa(&m, V3(x,ground,z),w,h,0.65+noise(i*93)*0.8,i)
            if i%3==0 {
                m.gem(V3(x*0.67, height(x*0.67,z+2.6)+0.42,z+2.6),
                      V3(0.5+noise(i)*1.35,0.51+noise(i+4)*1.15,1.07), rock*V4(0.95,0.86,0.96,1),rough)
            }
        }
        for i in 0..<153 {
            let z=Float(i)*5.2
            let p=rail(z), x=trackSide(z)
            let a=p+x*1.28-V3(0,0.12,0), b=p-x*1.28-V3(0,0.12,0)
            if i%2==0 {
                let footingA=V3(a.x,height(a.x,z)-0.4,z)
                let footingB=V3(b.x,height(b.x,z)-0.4,z)
                m.tube(footingA,a,0.24,paint,gloss,sides:6)
                m.tube(footingB,b,0.24,paint,gloss,sides:6)
                m.tube(footingA,b,0.13,chassis,gloss,sides:5)
                m.tube(footingB,a,0.13,chassis,gloss,sides:5)
                m.block((a+b)*0.5,x*1.63,V3(0,0.21,0),V3(0,0,0.36),paint,gloss)
            }
        }
        for i in 0..<637 {
            let z=Float(i)*1.24, next=Float(i+1)*1.24
            let p=rail(z), q=rail(next), x=trackSide(z), xx=trackSide(next)
            for side: Float in [-1,1] {
                let a=p+x*side*1.05, b=q+xx*side*1.05
                m.tube(a,b,0.143,steel,gloss)
                m.tube(a-V3(0,0.25,0),b-V3(0,0.25,0),0.069,highlight,light,sides:5)
            }
            let along=simd_normalize(q-p)
            m.block(p-V3(0,0.24,0),x*1.22,V3(0,0.08,0),along*0.16,chassis,gloss)
        }
        for i in 0..<26 {
            let z=21+Float(i)*29
            let p=rail(z), x=trackSide(z)
            let warm=i%3 != 2
            gate(&m, p, x, radius: 3.3+noise(i*41)*1.3, warm: warm, finish: i>=24)
        }
        let arrival = rail(754)
        let side = trackSide(754)
        gate(&m, arrival, side, radius: 5.4, warm: true, finish: true)
        gate(&m, rail(758), trackSide(758), radius: 5.4, warm: true, finish: true)
        // Help the final checkpoint read as a destination instead of another repeat.
        for i in 0..<9 {
            let d=Float(i-4)
            let pedestal = arrival + side*d*1.05 + V3(0,7.8+2.15*cos(d*0.22),0)
            m.gem(pedestal,V3(0.33,0.68,0.37),V4(1.0,0.73,0.23,1),V4(0.27,0.58,1.85,1),sides:7)
        }
        return m
    }

    private static func mesa(_ m: inout WorldMesh,_ p: V3,_ w: Float,_ h: Float,_ scale: Float,_ seed: Int) {
        let n=7
        for i in 0..<n {
            let a=Float(i)*2 * .pi/Float(n), b=Float(i+1)*2 * .pi/Float(n)
            let A=V3(cos(a)*w,0,sin(a)*w*scale), B=V3(cos(b)*w,0,sin(b)*w*scale)
            let na=0.7+noise(seed+i*91)*0.20, nb=0.7+noise(seed+((i+1)%n)*91)*0.20
            let sub=p+V3(0,h*0.46,0), summit=p+V3(w*0.21,h,0)
            let band=noise(seed*39+i)*0.19
            let color=V4(0.29+band,0.15+band*0.48,0.14+band*0.19,1)
            m.quad(p+A,sub+A*na,sub+B*nb,p+B,color,V4(0.93,0,0,2))
            m.quad(sub+A*na,summit+A*0.45,summit+B*0.45,sub+B*nb,color*V4(1.12,1.05,0.94,1),V4(0.93,0,0,2))
            m.triangle(summit,summit+B*0.45,summit+A*0.45,color,rough)
        }
    }

    private static func gate(_ m: inout WorldMesh,_ p: V3,_ x: V3,radius r: Float,warm: Bool,finish: Bool) {
        let metal=warm ? V4(0.64,0.26,0.127,1) : V4(0.11,0.34,0.44,1)
        let glow=warm ? V4(1,0.35,0.10,1) : V4(0.08,0.66,1,1)
        let dots=finish ? V4(0.90,0.58,0.20,1) : glow
        for i in 0..<14 {
            let a=Float(i)*Float.pi/14, b=Float(i+1)*Float.pi/14
            let origin = p+V3(0,1.3,0)
            let q=origin+x*cos(a)*r+V3(0,sin(a)*r,0)
            let s=origin+x*cos(b)*r+V3(0,sin(b)*r,0)
            m.tube(q,s,0.31,metal,gloss)
            let offset=V3(0,0,0.27)
            m.tube(q-offset,s-offset,0.065,glow,V4(0.4,0.14,2.3,1),sides:5)
            if i%2==0 { m.gem(q-offset,V3(0.16,0.16,0.17),dots,light) }
        }
        for side: Float in [-1,1] {
            let a=p+x*side*r
            m.tube(a-V3(0,2.3,0),a+V3(0,1.4,0),0.31,metal,gloss)
        }
    }

    private static func moonGarden() -> WorldMesh {
        var m=WorldMesh()
        // normal.w is unused by lighting. Stamp one release time on all
        // triangles of each authored object, including its decorative trim.
        var piece = 0
        func release(_ first: Int) {
            #if os(tvOS)
            let time = Float(SceneryFall.start) + noise(piece)*Float(SceneryFall.stagger)
            for i in first..<m.vertices.count { m.vertices[i].normal.w = time }
            piece += 1
            #endif
        }
        let dark=V4(0.049,0.13,0.11,1)
        let sea=V4(0.04,0.19,0.24,1)
        let aqua=V4(0.24,0.84,0.82,1)
        for xi in -19..<19 {
            for zi in -12..<26 {
                let x=Float(xi)*3.4,z=Float(zi)*3.4
                let a=V3(x,-0.24,z),b=a+V3(0,0,3.4),c=a+V3(3.4,0,3.4),d=a+V3(3.4,0,0)
                m.quad(a,b,c,d,sea,V4(0.24,0.28,0,3))
            }
        }
        for i in 0..<124 {
            let angle=Float(i)*2 * .pi/124
            let r=41+noise(i*61)*18
            let p=V3(cos(angle)*r,0,sin(angle)*r)
            let w=1.4+noise(i*103)*4.9
            let high=3.0+noise(i*28)*15.8
            let ridge = m.vertices.count
            mesa(&m,p,w,high,0.72,i+385)
            release(ridge)
            if i%2==0 {
                let trunk = m.vertices.count
                let q=p*0.96
                tree(&m,q,high*0.85,noise(i*2)*2.1+0.82,dark)
                release(trunk)
            }
        }
        // Glowing glass arch aligned with the camera and backed by tall mountains.
        for i in 0..<13 {
            let first = m.vertices.count
            defer { release(first) }
            let p=V3(sin(Float(i)*0.50)*8,0,Float(i)*3.3-14)
            let radius=2.20+noise(i+12)*1.1
            for j in 0..<18 {
                let a=Float(j)*Float.pi/18, b=Float(j+1)*Float.pi/18
                let x=p+V3(cos(a)*radius,sin(a)*radius+0.9,0)
                let y=p+V3(cos(b)*radius,sin(b)*radius+0.9,0)
                m.tube(x,y,0.17,V4(0.11,0.31,0.31,1),gloss,sides:8)
                m.tube(x-V3(0,0,0.14),y-V3(0,0,0.14),0.033,aqua,V4(0.4,0.14,1.72,1),sides:6)
            }
        }
        // The spark travels around the mirror lake and eventually climbs the central light.
        let center = V3(0,0,5)
        for i in 0..<2 {
            let first = m.vertices.count
            defer { release(first) }
            let r: Float = i == 0 ? 2.7 : 1.89
            let y: Float = i == 0 ? 0.28 : 0.69
            for j in 0..<12 {
                let a=Float(j)*2 * .pi/12,b=Float(j+1)*2 * .pi/12
                let v=V3(cos(a)*r, y, sin(a)*r)+center
                let w=V3(cos(b)*r, y, sin(b)*r)+center
                m.triangle(center+V3(0,y,0),w,v,V4(0.10,0.28,0.30,1),gloss)
                m.tube(v,w,0.07,aqua,V4(0.38,0.24,0.94,1),sides:6)
            }
        }
        let crystal = m.vertices.count
        m.gem(center+V3(0,2.21,0),V3(0.85,1.31,0.85),aqua,V4(0.22,0.55,0.86,1),sides:8)
        release(crystal)
        for i in 0..<180 {
            let first = m.vertices.count
            defer { release(first) }
            let path=Float(i)/179
            let a = path*5.8*Float.pi
            let r = 16 * pow(1-path,0.72)
            let p=V3(cos(a)*r,0.64+sin(a*0.2)*0.55+path*3.3,sin(a)*r+5)
            let s=0.039+noise(i*39)*0.066
            m.gem(p,V3(repeating:s),aqua,V4(path,0.0,1.45,4),sides:5)
        }
        for i in 0..<94 {
            let first = m.vertices.count
            defer { release(first) }
            let p=V3((noise(i*832)-0.5)*68,1.5+noise(i*77)*14,(noise(i*613)-0.45)*51)
            let s=0.027+noise(i*84)*0.062
            let c=i%3==0 ? V4(1.0,0.51,0.27,1) : aqua
            m.gem(p,V3(repeating:s),c,V4(0.55,0.0,1.1,5),sides:5)
        }
        for i in 0..<18 {
            let first = m.vertices.count
            defer { release(first) }
            let a = Float(i) * .pi/9
            let p=V3(cos(a)*12.5,0,sin(a)*11.7)
            m.gem(p+V3(0,0.65,0),V3(0.39,0.96+noise(i*99)*1.8,0.39),aqua,V4(0.4,0.57,0.27,1))
        }
        return m
    }

    private static func tree(_ m: inout WorldMesh,_ p: V3,_ h: Float,_ w: Float,_ color: V4) {
        for i in 0..<3 {
            let q = p+V3(0,1.8+Float(i)*h*0.24,0)
            let scale=1.0-Float(i)*0.18
            m.gem(q,V3(w*scale,h*0.45,w*scale),color*V4(1.10+Float(i)*0.12,1,0.90,1),rough,sides:6)
        }
    }
}
