import SceneKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif
// World time belongs to the timer, independent of the builder's work rate.
// Keep the same clock when the builder moves to the next lot.
final class WebSlingAmbience {
    private typealias V = SIMD3<Float>
    private typealias Brick = (Float, Float, Float, Float, Float, Float, Int)
    private let wildlife = SCNNode()
    private let sky = SCNNode()
    private let sun = SCNNode()
    private let moon = SCNNode()
    private let stars = SCNNode()
    private weak var sunbeam: SCNNode?
    private weak var key: SCNLight?
    private weak var fill: SCNLight?
    private var visitors: [Visitor] = []
    private var lastTick = -1
    private var cycling = false

    // Combine all the coloured voxels of each moving part into one draw.
    // Centres and dimensions are given in sixteenths of a world block.
    private static func shape(_ bricks: [Brick], luminous: Bool = false) -> SCNGeometry {
        var positions: [SCNVector3] = [], normals: [SCNVector3] = []
        var colors: [Float] = [], indices: [UInt32] = []
        let x = V(1,0,0), y = V(0,1,0), z = V(0,0,1)
        let faces = [(x,y,z),(-x,z,y),(y,z,x),(-y,x,z),(z,x,y),(-z,y,x)]
        for (a,b,c,w,h,d,tint) in bricks {
            let center = V(a,b,c) / 16
            let extent = V(w,h,d) / 32
            let rgb = [16,8,0].map { pow(Float((tint >> $0) & 255) / 255, 1.9) }
            for (normal,u,v) in faces {
                let i = UInt32(positions.count)
                for edge in [normal-u-v,normal+u-v,normal+u+v,normal-u+v] {
                    let p = center + edge * extent
                    positions.append(SCNVector3(p.x,p.y,p.z))
                    normals.append(SCNVector3(normal.x,normal.y,normal.z))
                    colors.append(contentsOf: rgb)
                    colors.append(1)
                }
                indices += [i,i+1,i+2,i,i+2,i+3]
            }
        }
        let palette = SCNGeometrySource(data: colors.withUnsafeBytes { Data($0) }, semantic: .color,
            vectorCount: positions.count, usesFloatComponents: true, componentsPerVector: 4,
            bytesPerComponent: 4, dataOffset: 0, dataStride: 16)
        let geo = SCNGeometry(sources: [.init(vertices: positions), .init(normals: normals), palette],
                              elements: [.init(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = luminous ? .constant : .lambert
        material.diffuse.contents = UIColor.white
        geo.materials = [material]
        return geo
    }

    private static func ease(_ n: Float) -> Float {
        let t = max(0, min(1,n))
        return t*t*(3-2*t)
    }

    private func installSky(_ scene: SCNScene, _ camera: SCNNode) {
        // Translate with the viewer but keep celestial directions in world space.
        sky.constraints = [SCNTransformConstraint.positionConstraint(inWorldSpace: true) { [weak camera] _, p in
            camera?.presentation.worldPosition ?? p
        }]
        scene.rootNode.addChildNode(sky)
        sun.geometry = Self.shape([(0,0,0,68,68,1,0xffec93),(0,0,1,54,54,1,0xfffce2)], luminous:true)
        moon.geometry = Self.shape([(0,0,0,48,48,1,0xd1e3ff),(-10,9,1,11,10,1,0xb2c8eb),
            (11,-11,1,13,9,1,0x9db6df),(-5,-14,1,6,6,1,0xb2c8eb),(5,14,1,5,5,1,0xeffaff)], luminous:true)
        var lights: [Brick] = []
        for i in 0..<192 {
            let azimuth = Float(i) * 2.399963
            let altitude = (Float(i) + 0.5) / 192
            let ring = sqrt(1-altitude*altitude)
            let size: Float = i%7 == 0 ? 1.55 : 0.92
            lights.append((400*ring*cos(azimuth),400*altitude,400*ring*sin(azimuth),
                           size,size,size,i%5 == 0 ? 0xfbe7bd : 0xe1f0ff))
        }
        stars.geometry = Self.shape(lights, luminous:true)
        for node in [sun, moon, stars] {
            // Render before opaque terrain. Never place a sky sprite in
            // front of a tower, even for a 75-block-wide harbour.
            node.renderingOrder = node === stars ? -102 : -101
            node.geometry?.firstMaterial?.writesToDepthBuffer = false
            node.geometry?.firstMaterial?.readsFromDepthBuffer = false
            sky.addChildNode(node)
        }
        for node in scene.rootNode.childNodes {
            guard let light = node.light else { continue }
            if light.type == .directional { key = light; sunbeam = node }
            if light.type == .ambient { fill = light }
        }
    }

    private func daylight(scene: SCNScene, camera: SCNNode, elapsed: Double, enabled: Bool) -> Float {
        if !enabled && !cycling { return 0 }
        if sky.parent == nil { installSky(scene, camera) }
        // 20 ticks per second. Start in morning light, with sunset at 12000,
        // darkness after twilight, and full daylight again at 24000.
        let tick = enabled ? Float(elapsed.truncatingRemainder(dividingBy: 1200)*20) : 6000
        let night = Self.ease((tick-12000)/1000) * (1-Self.ease((tick-23000)/1000))
        let bucket = Int(tick/4)
        if bucket != lastTick || cycling != enabled {
            lastTick = bucket
            cycling = enabled
            sky.isHidden = !enabled
            let sunset = 1-Self.ease(abs(tick-12450)/1170)
            let sunrise = 1-Self.ease(min(abs(tick-23550),tick+450)/1170)
            let pink = enabled ? max(sunset,sunrise) : 0
            func color(_ noon: V, _ evening: V, _ midnight: V) -> UIColor {
                let base = noon + (midnight-noon)*night
                let c = base + (evening-base)*pink
                return UIColor(red:CGFloat(c.x),green:CGFloat(c.y),blue:CGFloat(c.z),alpha:1)
            }
            scene.background.contents = color(V(0.35,0.56,0.68), V(0.88,0.47,0.38), V(0.045,0.077,0.17))
            scene.fogColor = color(V(0.37,0.57,0.69), V(0.98,0.63,0.46), V(0.085,0.13,0.235))
            key?.color = color(V(repeating:1), V(1,0.72,0.45), V(0.54,0.68,1))
            fill?.color = color(V(repeating:1), V(1,0.84,0.79), V(0.67,0.78,1))
            key?.intensity = CGFloat(820-470*night-165*pink)
            fill?.intensity = CGFloat(470-170*night)
            // Stretch daylight slightly, with the two horizon crossings
            // midway through twilight and the sun highest at tick 6000.
            let phase = tick*Float.pi/12000
            let angle = phase+0.13*cos(phase)
            let axis = V(0.68*cos(angle),sin(angle),-0.733212*cos(angle))
            if enabled {
                // At dusk blend through a soft overhead light, then let
                // moonlight pick up on the opposite faces of each block.
                let light = axis*(1-2*night)+V(0,0.32,0)
                sunbeam?.simdOrientation = simd_quatf(from: V(0,0,1), to: simd_normalize(light))
            } else {
                sunbeam?.eulerAngles = SCNVector3(-0.9,-0.4,0)
            }
            sun.simdPosition = axis*22
            moon.simdPosition = -axis*22
            sun.simdOrientation = simd_quatf(from: V(0,0,1), to: -axis)
            moon.simdOrientation = simd_quatf(from: V(0,0,1), to: axis)
            sun.isHidden = axis.y < -0.085
            moon.isHidden = axis.y > 0.07
            stars.opacity = CGFloat(night)
            stars.isHidden = night < 0.001
            stars.simdEulerAngles.y = angle*2
        }
        return night
    }

    func retireVisitors(deadline: Date) {
        for (i, visitor) in visitors.enumerated() {
            let height = visitor.root.simdPosition.y
            let drop = SCNAction.customAction(duration: SceneryFall.end) { node, _ in
                let t = SceneryFall.fraction(age: Date().timeIntervalSince(deadline), item: i)
                node.opacity = CGFloat(1 - t)
                node.simdPosition.y = height - 30 * Float(t)
            }
            visitor.root.runAction(.sequence([drop, .removeFromParentNode()]))
        }
    }

    func sunset(scene: SCNScene, camera: SCNNode, elapsed: Double, cycling: Bool, age: Double) {
        let initial = cycling ? elapsed.truncatingRemainder(dividingBy: 1200) : 300
        // Spend the approach in golden light, holding sunset long enough
        // to be visible outside before the eye enters a covered room.
        func ramp(_ from: Double, _ to: Double) -> Double {
            let t = min(1, max(0, (age - from) / (to - from)))
            return t * t * (3 - 2 * t)
        }
        let solar: Double
        if initial < 640 || initial >= 1150 {
            let day = initial >= 1150 ? initial - 1200 : initial
            let evening = max(619, day)
            solar = day + (evening - day) * ramp(0, 7)
                + (655 - evening) * ramp(7, 14) + 175 * ramp(14, 18)
        } else {
            // Keep a night finish at night, without a flash of daylight.
            solar = initial + (max(initial, 860) - initial) * ramp(0, 18)
        }
        _ = daylight(scene: scene, camera: camera, elapsed: solar < 0 ? solar + 1200 : solar, enabled: true)
    }

    private enum Kind { case fox, hare, gull, duck, prowler, bat }

    private final class Visitor {
        let root = SCNNode(), body = SCNNode(), head = SCNNode(), tail = SCNNode()
        let kind: Kind, phase: Float, origin: V, direction: V, length: Float
        var feet: [SCNNode] = []
        var wings: [SCNNode] = []

        init(_ route: WebslingTVFrame.Route, kind: Kind, phase: Float, snowy: Bool, desert: Bool) {
            self.kind = kind
            self.phase = phase
            origin = route.origin
            let delta = route.end-origin
            direction = simd_normalize(delta)
            length = simd_length(delta)
            root.addChildNode(body)
            body.addChildNode(head)
            body.addChildNode(tail)
            let dark = 0x211d2b, ivory = 0xffefd7
            let fox = snowy ? 0xe2ebff : desert ? 0xe7a464 : 0xd75e26
            let hare = snowy ? 0xf5f7ff : desert ? 0xdca86e : 0xb58d72
            let paw = snowy ? 0x8b9fbb : 0x59392d
            let signs: [Float] = [-1,1]
            var face: [Brick] = []
            switch kind {
            case .fox, .hare:
                let rabbit = kind == .hare
                let fur = rabbit ? hare : fox
                let coat = snowy ? 0xf9fbff : rabbit ? 0xc19d80 : 0xe78238
                body.geometry = shape([(0,7,0,7,6,11,fur),(0,10.3,-0.5,5,1,9,coat),
                    (0,6,4.5,5,4,3,ivory),(0,5.2,0,5,3,9,ivory)])
                head.position = SCNVector3(0,0.55,0.28)
                face = [(0,1.5,1,7.5,6,6,fur),(0,0,4,5,2.5,3,ivory),
                        (0,0.85,5.6,2,1.5,0.75,rabbit ? 0xcb7b78 : dark)]
                for s in signs {
                    let ear: Float = rabbit ? 7 : desert ? 4.5 : 3.5
                    face += [(s*2.4,4+ear/2,0,2,ear,2,fur),(s*2.4,4+ear/2,1,1,ear-1.4,0.4,0xcc8379),
                             (s*2.5,2,4,1.25,1.9,0.6,dark),(s*2.5,2.5,4.35,0.5,0.5,0.3,0xffffff)]
                }
                tail.position = SCNVector3(0,0.47,-0.3)
                tail.geometry = shape(rabbit ? [(0,0,-1,3.5,4,3,ivory)] :
                    [(0,0,-3,3,3,6,fur),(0,0,-5,4,4,4,coat),(0,0,-8,3.8,3.8,2.5,ivory)])
                for _ in 0..<4 {
                    let leg = SCNNode(geometry:shape([(0,3.5,0,2,4,2,fur),(0,1,0.4,2,2,2.8,paw)]))
                    root.addChildNode(leg)
                    feet.append(leg)
                }
            case .prowler:
                // A nocturnal, armoured beetle. Its path is unrelated to the
                // player and its luminous eyes disappear with the morning.
                body.geometry = shape([(0,5,0,11,6,12,0x352b56),(0,8,0,9,2,10,0x504075),
                    (0,9,-1,6,1,7,0x8864a9),(0,9.4,-1,1,1,9,0x39264e)])
                head.position = SCNVector3(0,0.3,0.34)
                face = [(0,0,1,8,5,5,0x291e43)]
                for s in signs {
                    face += [(s*3,3.5,3,1,5,1.5,0x876bcc),(s*2,0.6,3.6,2.5,1.1,1,0xffbd57)]
                }
                for _ in 0..<6 {
                    let foot = SCNNode(geometry:shape([(0,2,0,1.4,4,1.5,0x5a4687)]))
                    root.addChildNode(foot)
                    feet.append(foot)
                }
            case .gull, .duck, .bat:
                let bat = kind == .bat, duck = kind == .duck
                let plumage = bat ? 0x503b74 : duck ? 0x8a695c : 0xe3efff
                let crown = bat ? 0x392856 : duck ? 0x208773 : 0xffffff
                body.geometry = shape([(0,2,0,5,4,10,plumage),(0,2,-5,6,1.5,4,plumage)])
                head.position = SCNVector3(0,duck ? 0.32 : 0.19,0.24)
                face = [(0,0,0,4.5,4.5,4.5,crown)]
                if !bat { face.append((0,-0.5,3,3,1.5,3,0xef982c)) }
                for s in signs {
                    face.append((s*1.4,0.5,2.3,1,1,0.5,bat ? 0x7df4f8 : dark))
                    if bat { face.append((s*1.5,3,0,1.5,3,1.5,0x755497)) }
                    let wing = SCNNode()
                    wing.position = SCNVector3(s*0.15,0.17,0)
                    let bars: [Brick] = duck ? [(s*0.5,0,0,1.2,2.5,7,0xcda885)] :
                        [(s*4,0,0,8,1.5,5,plumage),(s*10,0,-1,5,1,4,bat ? 0x755497 : 0xb4c9df),
                         (s*14,0,-2,4,0.8,2.4,bat ? 0xb396d2 : 0x465372)]
                    wing.geometry = shape(bars)
                    body.addChildNode(wing)
                    wings.append(wing)
                }
            }
            head.geometry = shape(face,luminous:kind == .bat || kind == .prowler)
            let size: Float = kind == .hare ? 0.7 : kind == .duck ? 1.2 : 1
            root.simdScale = V(repeating:size)
            if !feet.isEmpty {
                let patch = SCNBox(width:0.57,height:0.004,length:0.72,chamferRadius:0)
                let surface = SCNMaterial()
                surface.diffuse.contents = UIColor.black
                surface.lightingModel = .constant
                surface.writesToDepthBuffer = false
                patch.materials = [surface]
                let shadow = SCNNode(geometry:patch)
                shadow.simdPosition.y = 0.01
                shadow.opacity = 0.21
                root.addChildNode(shadow)
            }
        }

        private func shape(_ parts: [Brick], luminous: Bool = false) -> SCNGeometry {
            WebSlingAmbience.shape(parts, luminous:luminous)
        }

        func move(time: Float, night: Float, eye: V) {
            let flying = kind == .gull || kind == .bat
            let aquatic = kind == .duck
            let nocturnal = kind == .prowler || kind == .bat
            let light = nocturnal ? night : 1-night
            let speed: Float = flying ? 3.8 : aquatic ? 1.15 : 0.88
            let travel = length/speed
            let pause: Float = 3.4 + 1.2*sin(phase)
            let visit = flying ? travel : travel*2+pause*3
            let cycle = visit + (flying ? 27 : 9) + 7*cos(phase*2)
            let age = (time+cycle*phase).truncatingRemainder(dividingBy:cycle)
            root.isHidden = age >= visit || light < 0.001
            guard !root.isHidden else { return }
            // Rest part way across, investigate, then turn and walk back.
            let first = travel*0.52
            let outbound = min(age,first) + max(0,min(travel-first,age-first-pause))
            let home = max(0,min(travel,age-travel-pause*2))
            let progress = flying ? age/travel : (outbound-home)/travel
            let turn = WebSlingAmbience.ease((age-travel-pause*1.25)/(pause*0.5))
            let heading = atan2(direction.x,direction.z)+(flying ? 0 : turn*Float.pi)
            let offset = time+phase*9
            let stride = (outbound+home)*speed
            let distance = length*progress
            var p = origin+direction*distance
            if flying {
                p.y += sin(offset*1.2)*0.55
            } else if aquatic {
                p.y += 0.033*sin(offset*2.7)
            }
            let fade = min(age,visit-age)*1.3
            let clearance = (simd_distance(eye,p)-1.7)*0.8
            root.opacity = CGFloat(light*WebSlingAmbience.ease(min(fade,clearance)))
            root.simdPosition = p
            root.simdEulerAngles.y = heading
            if flying {
                let beat: Float = kind == .bat ? 17 : 7.7
                let strength: Float = kind == .bat ? 1 : WebSlingAmbience.ease(sin(offset*1.8)+0.5)
                let angle = 0.17+0.65*strength*sin(beat*offset)
                wings[0].simdEulerAngles.z = -angle
                wings[1].simdEulerAngles.z = angle
                body.simdEulerAngles.z = 0.18*sin(offset*1.4)
            } else {
                let moving = (age<first || (age>first+pause && age<travel+pause) || (home>0 && home<travel))
                let sniff = WebSlingAmbience.ease(min(age-first,first+pause-age)*2)
                head.simdEulerAngles.x = sniff*(0.9+0.17*sin(offset*6)) + 0.08*sin(offset*1.5)
                head.simdEulerAngles.y = 0.44*sin(offset*1.8)
                body.simdPosition.y = 0.012*sin(offset*3) + 0.024*abs(sin(stride*9))
                tail.simdEulerAngles.y = 0.35*sin(offset*3.4)
                tail.simdEulerAngles.x = 0.25 + 0.15*sin(offset*4.3)
                let beetle = kind == .prowler
                // Stance travels backward relative to the body at exactly
                // ground speed. Lift each foot only during its return arc.
                for (i,foot) in feet.enumerated() {
                    let stagger: Float = (i + i/2)%2 == 0 ? 0 : 0.5
                    let t = (stride/(0.65*root.simdScale.x)+stagger).truncatingRemainder(dividingBy:1)
                    let swing = max(0,(t-0.6)/0.4)
                    let lift: Float = moving ? 0.082*sin(swing*Float.pi) : 0
                    let slide = t<0.6 ? 0.65*(0.3-t) : 0.39*(WebSlingAmbience.ease(swing)-0.5)
                    let x: Float = (i%2 == 0 ? 1 : -1)*(beetle ? 0.34 : 0.14)
                    let z: Float = beetle ? 0.22*Float(i/2-1) : (i<2 ? 0.2 : -0.2)
                    foot.position = SCNVector3(x,lift,z+slide)
                }
            }
        }
    }

    func update(scene: SCNScene, camera: SCNNode, frame: WebslingTVFrame,
                seed: UInt32, elapsed: TimeInterval, duration: TimeInterval) {
        let time = max(0,elapsed)
        let night = daylight(scene:scene, camera:camera, elapsed:time, enabled:duration>=1260)
        if let paths = frame.wildlife {
            if wildlife.parent == nil { scene.rootNode.addChildNode(wildlife) }
            for visitor in visitors { visitor.root.removeFromParentNode() }
            visitors.removeAll(keepingCapacity:true)
            var ground = 0
            func add(_ path:WebslingTVFrame.Route, _ kind:Kind, _ phase:Float) {
                let v = Visitor(path,kind:kind,phase:phase,snowy:frame.biome == .snowfield,desert:frame.biome == .desert)
                wildlife.addChildNode(v.root)
                visitors.append(v)
            }
            for route in paths.prefix(6) {
                let phase = Float((seed &+ UInt32(visitors.count)*37)%89)/89
                switch route.habitat {
                case .sky:
                    add(route,.gull,phase)
                    add(route,.bat,phase*0.65)
                case .water:
                    add(route,.duck,phase)
                case .ground:
                    let kind: Kind = (Int(seed)+ground)%2 == 0 ? .fox : .hare
                    // First visitor starts near the back of the first row.
                    add(route,kind,ground == 0 ? 0.09 + phase*0.11 : phase)
                    if ground==0 || ground==2 { add(route,.prowler,phase) }
                    ground += 1
                }
            }
        }
        for visitor in visitors {
            visitor.move(time:Float(time),night:night,eye:camera.simdPosition)
        }
    }
}
