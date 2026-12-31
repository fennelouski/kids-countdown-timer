import SwiftUI
import SceneKit
import simd
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import JavaScriptCore
import Security

// Native mesh and JS bridge derived from Websling 6a672da; see
// Tools/WebSlingAutoplay/README.md and the bundled notices.

struct WebslingTVFrame: Decodable, Sendable {
    struct Fragment: Decodable, Sendable {
        let p, size: [Float]
        let id, tile: Int
        let age, life, angle: Float
    }
    let fragments: [Fragment]
    let cut: Bool
    struct Route: Decodable, Sendable {
        enum Habitat: Int, Decodable, Sendable { case ground, water, sky }
        let origin, end: SIMD3<Float>
        let habitat: Habitat

        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            let x = try values.decode(Float.self)
            let y = try values.decode(Float.self)
            let z = try values.decode(Float.self)
            origin = SIMD3(x,y,z)
            end = try SIMD3(values.decode(Float.self), y, values.decode(Float.self))
            habitat = try values.decode(Habitat.self)
            guard values.isAtEnd, origin != end else {
                throw DecodingError.dataCorruptedError(in:values, debugDescription:"Invalid wildlife route")
            }
        }
    }
    let wildlife: [Route]?
    let lotSeed: UInt32?
    struct Site: Decodable, Sendable {
        let index: Int
        let center: [Float]
        let radius, height: Float
    }
    let site: Site?
    let touring: Bool?
    let nextDesign: Int?
    let version: Int
    let position: [Float]
    let yaw: Float
    let pitch: Float
    let chunks: [WebslingTVChunk]
    let removedChunks: [String]
    let biome: WebSlingLook.World
    let activity: WebSlingLook.Activity
    let kit: BuilderKit?
    let blocksPlaced: Int
    let overview: [Float]
    let completed: Int
}
struct WebslingTVMesh: Decodable, Sendable {
    let positions: [Float]; let normals: [Float]; let uvs: [Float]
    let layers: [Float]; let colors: [Float]; let indices: [UInt32]
}
struct WebslingTVChunk: Decodable, Sendable {
    let id: String; let origin: [Float]; let opaque: WebslingTVMesh; let transparent: WebslingTVMesh
}
private struct WebslingDebris: Decodable, Sendable {
    struct Piece: Decodable, Sendable {
        let positions: [[Float]]
        let opaque, transparent: WebslingTVMesh
    }
    let pieces: [Piece]
    let chunks: [WebslingTVChunk]

    // Batch scenery by release time. Vertical stalks drop together, including their tips.
    struct Batch: Sendable {
        var positions = [Float](), normals = [Float](), uvs = [Float]()
        var layers = [Float](), colors = [Float](), indices = [UInt32]()
        mutating func append(_ mesh: WebslingTVMesh, at point: [Float]) {
            let base = UInt32(positions.count / 3)
            for (i, v) in mesh.positions.enumerated() { positions.append(v + point[i % 3]) }
            normals += mesh.normals
            uvs += mesh.uvs
            layers += mesh.layers
            colors += mesh.colors
            for index in mesh.indices { indices.append(base + index) }
        }
        var mesh: WebslingTVMesh {
            WebslingTVMesh(positions: positions, normals: normals, uvs: uvs,
                           layers: layers, colors: colors, indices: indices)
        }
    }
    func batches() async -> [(Batch, Batch)] {
        var groups = Array(repeating: (Batch(), Batch()), count: 48)
        for piece in pieces {
            for p in piece.positions where p.count == 3 {
                let hash = Int(p[0]) * 73856093 ^ Int(p[2]) * 83492791
                let i = Int(hash.magnitude % 48)
                groups[i].0.append(piece.opaque, at: p)
                groups[i].1.append(piece.transparent, at: p)
            }
        }
        return groups
    }
}

enum WebslingTVError: LocalizedError {
    case unavailable, badResponse, game(String)
    var errorDescription: String? {
        switch self {
        case .unavailable: "The bundled world engine is missing."
        case .badResponse: "The world engine returned an invalid frame."
        case .game(let message): message
        }
    }
}

/// All JavaScriptCore access is serialized; this build has no transport or store.
final class WebslingTVBridge: @unchecked Sendable {
    private let queue = DispatchQueue(label: "Websling.NativeTV.Engine", qos: .userInitiated)
    private var context: JSContext?
    private let bundle: Bundle
    init(bundle: Bundle = .main) { self.bundle = bundle }

    func invoke<T: Decodable & Sendable>(_ method: String, arguments: [String], as type: T.Type) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                do {
                    let context = try ensureContext()
                    guard let api = context.objectForKeyedSubscript("WebslingTV"),
                          let function = api.objectForKeyedSubscript(method), !function.isUndefined else { throw WebslingTVError.unavailable }
                    context.exception = nil
                    let result = function.call(withArguments: arguments)
                    if let exception = context.exception { throw WebslingTVError.game(exception.toString() ?? "World engine failed.") }
                    // A timed step can cross a lot boundary or remesh a whole building on a seek.
                    let responseLimit = (method == "step" && arguments.count == 1 ? 4 : 24) * 1024 * 1024
                    guard let json = result?.toString(), let bytes = json.data(using: .utf8), bytes.count <= responseLimit else { throw WebslingTVError.badResponse }
                    let envelope = try JSONDecoder().decode(Response<T>.self, from: bytes)
                    guard envelope.ok, let value = envelope.value else { throw WebslingTVError.game(envelope.error ?? "World action failed.") }
                    continuation.resume(returning: value)
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
    private struct Response<T: Decodable>: Decodable { let ok: Bool; let value: T?; let error: String? }
    private func ensureContext() throws -> JSContext {
        if let context { return context }
        guard let url = bundle.url(forResource: "websling-tv", withExtension: "js", subdirectory: "native-tv") ??
                bundle.url(forResource: "websling-tv", withExtension: "js"),
              let context = JSContext(), let source = try? String(contentsOf: url, encoding: .utf8) else { throw WebslingTVError.unavailable }
        let random: @convention(block) (Int32) -> NSArray = { length in
            guard length > 0, length <= 65536 else { return [] }
            var bytes = [UInt8](repeating: 0, count: Int(length))
            let status = bytes.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, $0.count, $0.baseAddress!) }
            guard status == errSecSuccess else { return [] }
            return bytes.map { NSNumber(value: $0) } as NSArray
        }
        context.setObject(random, forKeyedSubscript: "__tvRandom" as NSString)
        context.evaluateScript(Self.polyfills)
        guard context.exception == nil else { throw WebslingTVError.unavailable }
        context.evaluateScript(source, withSourceURL: url)
        guard context.exception == nil else { throw WebslingTVError.unavailable }
        self.context = context
        return context
    }
    private static let polyfills = #"""
    globalThis.crypto = { getRandomValues(a) {
      const bytes = __tvRandom(a.byteLength);
      if (bytes.length !== a.byteLength) throw new Error('Random source unavailable');
      new Uint8Array(a.buffer, a.byteOffset, a.byteLength).set(bytes); return a;
    }};
    globalThis.performance = { now: () => Date.now() };
    globalThis.console = { log() {}, warn() {}, error() {} };
    globalThis.TextEncoder = class { encode(s) { return Uint8Array.from(unescape(encodeURIComponent(s)), c=>c.charCodeAt(0)); } };
    globalThis.TextDecoder = class { decode(a=new Uint8Array()) { let s=''; for(const b of a)s+=String.fromCharCode(b); return decodeURIComponent(escape(s)); } };
    const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    globalThis.btoa = s => { let out=''; for(let i=0;i<s.length;i+=3){
      const a=s.charCodeAt(i),b=s.charCodeAt(i+1),c=s.charCodeAt(i+2);
      if(a>255 || b>255 || c>255)throw new Error('Invalid base64 input');
      const n=(a<<16)|((b||0)<<8)|(c||0);
      out+=alphabet[(n>>>18)&63]+alphabet[(n>>>12)&63]+(i+1<s.length?alphabet[(n>>>6)&63]:'=')+(i+2<s.length?alphabet[n&63]:'=');
    } return out; };
    globalThis.atob = s => { if(!/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(s))throw new Error('Invalid base64');
      let out='';for(let i=0;i<s.length;i+=4){ const n=(alphabet.indexOf(s[i])<<18)|(alphabet.indexOf(s[i+1])<<12)|((alphabet.indexOf(s[i+2])&63)<<6)|(alphabet.indexOf(s[i+3])&63);
      out+=String.fromCharCode((n>>>16)&255);if(s[i+2]!='=')out+=String.fromCharCode((n>>>8)&255);if(s[i+3]!='=')out+=String.fromCharCode(n&255); } return out; };
    let timerID=0,timerClock=0;const timers=new Map();
    globalThis.setTimeout=(fn,ms=0,...args)=>{const id=++timerID;timers.set(id,{fn,args,due:timerClock+Math.max(0,ms),repeat:0});return id};
    globalThis.setInterval=(fn,ms=1,...args)=>{const id=++timerID;timers.set(id,{fn,args,due:timerClock+Math.max(1,ms),repeat:Math.max(1,ms)});return id};
    globalThis.clearTimeout=globalThis.clearInterval=id=>timers.delete(id);
    globalThis.__tvPump=seconds=>{timerClock+=seconds*1000;let count=0;for(const[id,t]of timers){if(t.due>timerClock)continue;
      if(++count>128)break;if(t.repeat)t.due=timerClock+t.repeat;else timers.delete(id);t.fn(...t.args);}};
    """#
}
@MainActor
final class WebslingTVMeshBuilder {
    private let bundle: Bundle
    private var materials: [String: SCNMaterial] = [:]
    init(bundle: Bundle = .main) { self.bundle = bundle }
    func node(_ mesh: WebslingTVMesh, blended: Bool) throws -> SCNNode {
        let count = mesh.positions.count / 3
        guard mesh.positions.count.isMultiple(of: 3), count <= 250_000,
              mesh.normals.count == count * 3, mesh.colors.count == count * 3,
              mesh.uvs.count == count * 2, mesh.layers.count == count,
              mesh.indices.count.isMultiple(of: 3), mesh.indices.count <= 1_500_000,
              mesh.indices.allSatisfy({ Int($0) < count }),
              [mesh.positions, mesh.normals, mesh.colors, mesh.uvs, mesh.layers].allSatisfy({ $0.allSatisfy(\.isFinite) }) else { throw WebslingTVError.badResponse }
        if count == 0 { return SCNNode() }
        // Preserve the original RGB/AO values with an explicit opaque alpha component for SceneKit.
        var rgba: [Float] = []; rgba.reserveCapacity(count * 4)
        for index in stride(from: 0, to: mesh.colors.count, by: 3) {
            rgba.append(contentsOf: mesh.colors[index..<(index + 3)]); rgba.append(1)
        }
        let sources = [source(mesh.positions, .vertex, components: 3), source(mesh.normals, .normal, components: 3),
                       source(mesh.uvs, .texcoord, components: 2), source(rgba, .color, components: 4)]
        var grouped: [Int: [UInt32]] = [:]
        var i = 0
        while i < mesh.indices.count {
            let paired = isCrossedPlantPair(mesh, at: i)
            // SceneKit draws both sides. Keep only the quad with V=0 at the top.
            let faces = paired ? mesh.indices[(i + 6)..<(i + 12)] : mesh.indices[i..<(i + 3)]
            i += paired ? 12 : 3
            let tile = Int(mesh.layers[Int(faces[faces.startIndex])])
            guard tile >= 0, tile <= 8192, faces.allSatisfy({ mesh.layers[Int($0)] == Float(tile) }) else { throw WebslingTVError.badResponse }
            grouped[tile, default: []].append(contentsOf: faces)
        }
        var elements: [SCNGeometryElement] = [], selected: [SCNMaterial] = []
        for tile in grouped.keys.sorted() {
            let indices = grouped[tile]!
            let data = indices.withUnsafeBytes { Data($0) }
            elements.append(SCNGeometryElement(data: data, primitiveType: .triangles,
                primitiveCount: indices.count / 3, bytesPerIndex: MemoryLayout<UInt32>.stride))
            selected.append(try material(tile: tile, blended: blended))
        }
        let geometry = SCNGeometry(sources: sources, elements: elements); geometry.materials = selected
        return SCNNode(geometry: geometry)
    }
    // WebSling emits each diagonal of a plant twice, reversing corners but
    // repeating UVs. Drawing both copies makes mirrored cutouts fight for depth.
    private func isCrossedPlantPair(_ mesh: WebslingTVMesh, at i: Int) -> Bool {
        let base = Int(mesh.indices[i])
        guard mesh.normals[base * 3] != 0, mesh.normals[base * 3 + 2] != 0,
              mesh.normals[base * 3 + 1] == 0, base + 8 <= mesh.layers.count,
              i + 12 <= mesh.indices.count, mesh.positions[base * 3 + 1] < mesh.positions[(base + 3) * 3 + 1]
        else { return false }
        for (offset, vertex) in [0,1,2,0,2,3,4,5,6,4,6,7].enumerated() {
            guard Int(mesh.indices[i + offset]) == base + vertex else { return false }
        }
        for j in 0..<4 {
            let a = base + j, b = base + 7 - j
            guard mesh.layers[a] == mesh.layers[b],
                  mesh.uvs[a * 2] == mesh.uvs[(a + 4) * 2],
                  mesh.uvs[a * 2 + 1] == mesh.uvs[(a + 4) * 2 + 1] else { return false }
            for axis in 0..<3 {
                guard mesh.positions[a * 3 + axis] == mesh.positions[b * 3 + axis],
                      mesh.normals[a * 3 + axis] == -mesh.normals[b * 3 + axis] else { return false }
            }
        }
        return true
    }

    private func source(_ values: [Float], _ semantic: SCNGeometrySource.Semantic, components: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: values.withUnsafeBytes { Data($0) }, semantic: semantic,
            vectorCount: values.count / components, usesFloatComponents: true, componentsPerVector: components,
            bytesPerComponent: MemoryLayout<Float>.stride, dataOffset: 0, dataStride: MemoryLayout<Float>.stride * components)
    }
    static func texture(_ tile: Int, bundle: Bundle = .main) -> UIImage? {
        if let image = WebSlingMaterials.texture(tile) { return image }
        let name = "tile-\(tile)"
        guard let url = bundle.url(forResource: name, withExtension: "png", subdirectory: "native-tv/textures/blocks") ??
                bundle.url(forResource: name, withExtension: "png", subdirectory: "textures/blocks") ??
                bundle.url(forResource: name, withExtension: "png") else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    // A lower water surface continues beyond the loaded harbour chunks.
    // Mip filtering keeps the ripples steady out to the fog line.
    static func harbourWater(at center: [Float]) -> SCNNode {
        let plane = SCNPlane(width: 460, height: 460)
        let water = SCNMaterial()
        water.lightingModel = .lambert
        water.diffuse.contents = texture(8)
        water.diffuse.wrapS = .repeat
        water.diffuse.wrapT = .repeat
        water.diffuse.contentsTransform = SCNMatrix4MakeScale(330,330,1)
        water.diffuse.mipFilter = .linear
        water.diffuse.minificationFilter = .linear
        plane.materials = [water]
        let node = SCNNode(geometry: plane)
        node.eulerAngles.x = -.pi/2
        node.position = SCNVector3(center[0], center[1] - 19.5, center[2])
        return node
    }

    private func material(tile: Int, blended: Bool) throws -> SCNMaterial {
        let key = "\(tile)-\(blended)"
        if let material = materials[key] { return material }
        let name = "tile-\(tile)"
        guard let image = Self.texture(tile, bundle: bundle) else {
            throw WebslingTVError.game("A bundled block texture is missing.")
        }
        let material = SCNMaterial(); material.lightingModel = .lambert
        material.diffuse.contents = image
        material.diffuse.wrapS = .repeat; material.diffuse.wrapT = .repeat
        material.diffuse.magnificationFilter = .nearest; material.diffuse.minificationFilter = .linear
        material.diffuse.mipFilter = .linear; material.diffuse.maxAnisotropy = 4
        material.isDoubleSided = true
        if tile == 47 { material.diffuse.contentsTransform = SCNMatrix4MakeScale(1,-1,1) }
        material.writesToDepthBuffer = !blended
        if blended { material.blendMode = .alpha; material.transparencyMode = .aOne }
        else { material.shaderModifiers = [.fragment: "if (_output.color.a < 0.5) discard_fragment();"] }
        let emissiveURL = bundle.url(forResource: name + "_e", withExtension: "png", subdirectory: "native-tv/textures/blocks") ??
            bundle.url(forResource: name + "_e", withExtension: "png", subdirectory: "textures/blocks")
        if let emissiveURL { material.emission.contents = UIImage(contentsOfFile: emissiveURL.path) }
        materials[key] = material
        return material
    }
}

@MainActor
final class WebSlingScene: ObservableObject {
    let scene = SCNScene()
    let camera = SCNNode()
    let bridge = WebslingTVBridge()
    private let mesher = WebslingTVMeshBuilder()
    private var chunks: [String: SCNNode] = [:]
    @Published private(set) var kit: BuilderKit?
    private(set) var cameraCut = 0
    @Published private(set) var ready = false
    private var shown = false
    private var inFlight = false
    private var pendingFrame: WebslingTVFrame?
    private var needsStart = true
    private(set) var frameCount = 0
    private(set) var blocksPlaced = 0
    private var completedSites = 0
    private var site: WebslingTVFrame.Site?
    private var sea: SCNNode?
    private var nextLot: [String]?
    private var lotSeed: UInt32 = 0
    private struct Reveal: Decodable, Sendable {
        let start: [Float]?
        let end: [Float]
        let yaw, pitch: Float
        struct Tour: Decodable, Sendable {
            let porch, room: [Float]
            let heading: Float
        }
        let tour: Tour?
        let detail: [Float]?
    }
    private var finishPose: Reveal?
    // Track each chip for its full life, even after shorter-lived neighbours
    // expire and the engine compacts the fragment array.
    private var chips: [Int: SCNNode] = [:]
    private var retiredChips: [SCNNode] = []
    private var chipMaterials: [Int: SCNMaterial] = [:]

    private func poseChip(_ node: SCNNode, _ chip: WebslingTVFrame.Fragment) {
        node.position = SCNVector3(chip.p[0], chip.p[1], chip.p[2])
        // Integrate angular velocity in the engine so ground friction can
        // slow rotation without rewinding it. Keep the same pivot throughout.
        node.eulerAngles = SCNVector3(chip.angle, chip.angle * 0.6, chip.angle * 0.3)
        let alpha = min(1, max(0, (1 - chip.age/chip.life) * 2.5))
        node.opacity = CGFloat(alpha * alpha * (3 - 2 * alpha))
    }

    private func updateChips(_ fragments: [WebslingTVFrame.Fragment]) {
        guard !fragments.isEmpty || !chips.isEmpty else { return }
        let live = Set(fragments.map(\.id))
        for id in chips.keys.filter({ !live.contains($0) }) {
            guard let node = chips.removeValue(forKey: id) else { continue }
            node.isHidden = true
            node.removeAllActions()
            node.removeAllAnimations()
            retiredChips.append(node)
        }
        // The outer transaction has zero duration. Never animate from the
        // last position or opacity of a recycled node to a new chip.
        for chip in fragments where chips[chip.id] == nil {
            let node: SCNNode
            if let recycled = retiredChips.popLast() {
                node = recycled
            } else {
                node = SCNNode(geometry: SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0))
                scene.rootNode.addChildNode(node)
            }
            if chipMaterials[chip.tile] == nil {
                let surface = SCNMaterial()
                surface.diffuse.contents = WebslingTVMeshBuilder.texture(chip.tile)
                surface.diffuse.magnificationFilter = .nearest
                surface.diffuse.minificationFilter = .linear
                surface.lightingModel = .lambert
                chipMaterials[chip.tile] = surface
            }
            node.geometry?.firstMaterial = chipMaterials[chip.tile]
            node.scale = SCNVector3(chip.size[0], chip.size[1], chip.size[2])
            poseChip(node, chip)
            node.isHidden = false
            chips[chip.id] = node
        }
        // Match the camera's interpolation between the 20 Hz simulation
        // samples. No independent action clock continues while paused.
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.049
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .linear)
        for chip in fragments where chip.age > 0 {
            if let node = chips[chip.id] { poseChip(node, chip) }
        }
        SCNTransaction.commit()
    }

    func reveal(animated: Bool) async {
        guard (try? await waitForLatestRequest()) != nil, ready else { return }
        if let deferred = pendingFrame {
            pendingFrame = nil
            try? apply(deferred)
        }
        for chip in chips.values { chip.runAction(.fadeOut(duration: 0.24), completionHandler: nil) }
        guard let pose = try? await bridge.invoke("reveal", arguments: [], as: Reveal.self),
              pose.end.count == 3, pose.end.allSatisfy(\.isFinite), pose.yaw.isFinite, pose.pitch.isFinite
        else { return }
        finishPose = pose
        camera.removeAllAnimations()
        if let start = pose.start, start.count == 3 {
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            camera.position = SCNVector3(start[0], start[1], start[2])
            camera.eulerAngles = SCNVector3(pose.pitch, pose.yaw, 0)
            SCNTransaction.commit()
            SCNTransaction.flush()
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 2.4 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        camera.position = SCNVector3(pose.end[0], pose.end[1], pose.end[2])
        camera.eulerAngles = SCNVector3(pose.pitch, pose.yaw, 0)
        SCNTransaction.commit()
    }

    init() {
        scene.background.contents = UIColor(red: 0.35, green: 0.56, blue: 0.68, alpha: 1)
        scene.fogColor = UIColor(red: 0.37, green: 0.57, blue: 0.69, alpha: 1)
        scene.fogStartDistance = 29
        scene.fogEndDistance = 66
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 63
        camera.camera?.zNear = 0.05
        camera.camera?.zFar = 76
        scene.rootNode.addChildNode(camera)
        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 820
        sun.eulerAngles = SCNVector3(-0.9, -0.4, 0)
        scene.rootNode.addChildNode(sun)
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 470
        scene.rootNode.addChildNode(ambient)
    }

    private let ambience = WebSlingAmbience()
    private var elapsed: TimeInterval = 0
    var runDuration: TimeInterval = 0
    var countdownDeadline: Date?

    func show(seed: UInt32, look: WebSlingLook, animate: Bool, buildSeconds: TimeInterval? = nil) async {
        var retryDelay = 250
        let fallbackDeadline = buildSeconds.map { Date().addingTimeInterval($0) }
        while !Task.isCancelled {
            do {
                let start = ContinuousClock.now
                try await waitForLatestRequest()
                if !needsStart && !animate && buildSeconds == nil { return }
                if let deferred = pendingFrame {
                    pendingFrame = nil
                    try apply(deferred)
                }
                // Paused timers use their frozen clock, even if the wall-clock deadline
                // has passed. Keep the original project budget through every edit.
                let clock = animate ? (countdownDeadline ?? fallbackDeadline)?.timeIntervalSinceNow : buildSeconds
                let remaining = clock.map { max(0, $0) }
                let frame: WebslingTVFrame
                if needsStart {
                    lotSeed = seed
                    var arguments = [String(seed), look.world.rawValue, look.activity.rawValue, "builder"]
                    if let remaining {
                        if runDuration <= 0 { runDuration = max(1, remaining) }
                        arguments += ["", String(runDuration), String(remaining)]
                    }
                    frame = try await request("start", arguments: arguments)
                } else if let nextLot {
                    // Only date timers still rotate designs from the native side.
                    frame = try await request("start", arguments: nextLot)
                } else {
                    var tick = [animate ? "0.05" : "0"]
                    if let remaining { tick.append(String(remaining)) }
                    frame = try await request("step", arguments: tick)
                }
                if Task.isCancelled && remaining != nil {
                    // A cancelled delta may contain the only copy of changed chunks.
                    // Timed runs can reconstruct all of them at the latest clock.
                    needsStart = true
                    return
                }
                if Task.isCancelled && !needsStart {
                    pendingFrame = frame
                    return
                }
                try apply(frame, remaining: remaining, still: !animate)
                needsStart = false
                if !ready { ready = true }
                guard animate else { return }
                retryDelay = 250
                try await Task.sleep(until: start.advanced(by: .milliseconds(50)), clock: .continuous)
            } catch is CancellationError { return }
            catch {
                // Keep the last good scene visible while rebuilding at the current clock.
                #if DEBUG
                NSLog("WebSling Autoplay: %@", error.localizedDescription)
                #endif
                guard buildSeconds != nil else { return }
                needsStart = true
                guard animate || retryDelay == 250 else { return }
                try? await Task.sleep(for: .milliseconds(retryDelay))
                retryDelay = min(4000, retryDelay * 2)
            }
        }
    }

    private func waitForLatestRequest() async throws {
        while inFlight { try await Task.sleep(for: .milliseconds(10)) }
        try Task.checkCancellation()
    }

    private func request(_ method: String, arguments: [String]) async throws -> WebslingTVFrame {
        inFlight = true
        defer { inFlight = false }
        return try await bridge.invoke(method, arguments: arguments, as: WebslingTVFrame.self)
    }

    private func nodes(for changes: [WebslingTVChunk]) throws -> [(String, SCNNode)] {
        try changes.map { chunk -> (String, SCNNode) in
            guard chunk.origin.count == 3, chunk.origin.allSatisfy(\.isFinite) else { throw WebslingTVError.badResponse }
            let node = SCNNode()
            node.position = SCNVector3(chunk.origin[0], chunk.origin[1], chunk.origin[2])
            node.addChildNode(try mesher.node(chunk.opaque, blended: false))
            node.addChildNode(try mesher.node(chunk.transparent, blended: true))
            return (chunk.id, node)
        }
    }

    /// Completion has a separate, deadline-relative clock. Never advance the
    /// builder, its inventory, the wildlife simulation or the user's timer.
    static let finaleDuration: TimeInterval = 18.5

    func sunset(deadline: Date) async throws {
        guard let pose = finishPose else { return }
        let exterior = camera.simdPosition
        let original = camera.simdOrientation
        let route = pose.tour.flatMap { visit -> (SIMD3<Float>, SIMD3<Float>, Float)? in
            guard visit.room.count == 3, visit.porch.count == 3, visit.heading.isFinite,
                  visit.room.allSatisfy(\.isFinite), visit.porch.allSatisfy(\.isFinite) else { return nil }
            return (SIMD3(visit.porch[0],visit.porch[1],visit.porch[2]),
                    SIMD3(visit.room[0],visit.room[1],visit.room[2]), visit.heading)
        }
        ambience.retireVisitors(deadline: deadline)
        try await dropScenery(deadline: deadline)
        try Task.checkCancellation()
        while !Task.isCancelled {
            let age = Date().timeIntervalSince(deadline)
            func ease(_ from: Double, _ to: Double) -> Float {
                let t = Float(min(1, max(0, (age - from) / (to - from))))
                return t * t * (3 - 2 * t)
            }
            SCNTransaction.begin()
            SCNTransaction.disableActions = true
            // Fade from the current solar phase rather than snapping a long
            // nighttime countdown back to noon at the instant of zero.
            ambience.sunset(scene: scene, camera: camera, elapsed: elapsed,
                            cycling: runDuration >= 1260, age: age)
            if age >= SceneryFall.end {
                if let (porch, room, heading) = route {
                    // Independent eased legs keep the eye on the exact
                    // collision-tested segments. Do not spline across walls.
                    let approach = ease(5.5, 8.5) - ease(14.5, 17.6)
                    let enter = ease(8.5, 10.8) - ease(12.4, 14.5)
                    let pan = 0.36 * (ease(9.8, 11.6) - ease(11.6, 13.4))
                    let gaze = simd_quatf(angle: heading + pan, axis: [0,1,0])
                        * simd_quatf(angle: -0.11, axis: [1,0,0])
                    camera.simdPosition = exterior + (porch-exterior) * approach + (room-porch) * enter
                    camera.simdOrientation = simd_slerp(original, gaze, approach)
                } else {
                    // Closed doors and solid monuments keep their exterior.
                    // The bridge has checked the entire detail segment.
                    let close = ease(5.5, 10.8) - ease(11.8, 17.6)
                    if let detail = pose.detail, detail.count == 3, detail.allSatisfy(\.isFinite) {
                        camera.simdPosition = exterior + (SIMD3(detail[0],detail[1],detail[2])-exterior) * close
                    }
                }
            }
            SCNTransaction.commit()
            if age >= Self.finaleDuration { break }
            try await Task.sleep(for: .milliseconds(33))
        }
    }

    private func dropScenery(deadline: Date) async throws {
        guard ready else { return }
        let debris = try await bridge.invoke("dismantle", arguments: [], as: WebslingDebris.self)
        let groups = await debris.batches()
        try Task.checkCancellation()
        let updates = try nodes(for: debris.chunks)
        var falling = [SCNNode]()
        for (i, group) in groups.enumerated() {
            guard !group.0.indices.isEmpty || !group.1.indices.isEmpty else { continue }
            let node = SCNNode()
            node.addChildNode(try mesher.node(group.0.mesh, blended: false))
            node.addChildNode(try mesher.node(group.1.mesh, blended: true))
            let drop = SCNAction.customAction(duration: SceneryFall.end) { object, _ in
                let fraction = SceneryFall.fraction(age: Date().timeIntervalSince(deadline), item: i)
                object.simdPosition.y = -120 * Float(fraction)
            }
            node.runAction(.sequence([drop, .removeFromParentNode()]), completionHandler: nil)
            falling.append(node)
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0
        for (id, node) in updates {
            chunks.removeValue(forKey: id)?.removeFromParentNode()
            chunks[id] = node
            scene.rootNode.addChildNode(node)
        }
        for node in falling { scene.rootNode.addChildNode(node) }
        SCNTransaction.commit()
    }

    private func apply(_ frame: WebslingTVFrame, remaining: TimeInterval? = nil, still: Bool = false) throws {
        guard frame.version == 1, frame.position.count == 3, frame.position.allSatisfy(\.isFinite),
              frame.yaw.isFinite, frame.pitch.isFinite else { throw WebslingTVError.badResponse }
        guard frame.overview.count == 3, frame.overview.allSatisfy(\.isFinite) else { throw WebslingTVError.badResponse }
        guard frame.fragments.count <= 72, frame.fragments.allSatisfy({
            $0.p.count == 3 && $0.size.count == 3 && $0.life > 0 && $0.age >= 0 &&
            $0.p.allSatisfy(\.isFinite) && $0.size.allSatisfy { $0.isFinite && $0 > 0 } && $0.angle.isFinite
        }) else { throw WebslingTVError.badResponse }
        guard let nextKit = frame.kit, (1...9).contains(nextKit.slots.count),
              nextKit.slots.indices.contains(nextKit.selected), (0...1).contains(nextKit.swing),
              (-1...1).contains(nextKit.stride ?? 0),
              (0...10).contains(nextKit.health), (0...10).contains(nextKit.food)
        else { throw WebslingTVError.badResponse }
        if let lot = frame.site {
            guard lot.center.count == 3, lot.center.allSatisfy(\.isFinite),
                  (1...46).contains(lot.radius), (1...44).contains(lot.height)
            else { throw WebslingTVError.badResponse }
        }
        let updates = try nodes(for: frame.chunks)
        blocksPlaced = frame.blocksPlaced
        SCNTransaction.begin()
        defer { SCNTransaction.commit() }
        SCNTransaction.animationDuration = 0
        if frame.wildlife != nil {
            // A new world may reuse the previous design index, chunk IDs and chip IDs.
            if let seed = frame.lotSeed { lotSeed = seed }
            for chunk in chunks.values { chunk.removeFromParentNode() }
            chunks.removeAll()
            updateChips([])
            shown = false
            nextLot = nil
        }
        let harbour = frame.site?.index == 29
        if frame.wildlife != nil || site?.index != frame.site?.index {
            sea?.removeFromParentNode()
            sea = nil
            if harbour, let center = frame.site?.center {
                let water = WebslingTVMeshBuilder.harbourWater(at: center)
                scene.rootNode.addChildNode(water)
                sea = water
            }
        }
        site = frame.site
        camera.camera?.zFar = harbour ? 190 : 76
        scene.fogStartDistance = harbour ? 115 : site == nil ? 29 : 43
        scene.fogEndDistance = harbour ? 170 : site == nil ? 66 : 72
        if let next = frame.nextDesign {
            lotSeed &+= 31
            nextLot = [String(lotSeed), frame.biome.rawValue, frame.activity.rawValue, "builder", String(next)]
        }
        for id in frame.removedChunks { chunks.removeValue(forKey: id)?.removeFromParentNode() }
        for (id, node) in updates {
            chunks.removeValue(forKey: id)?.removeFromParentNode()
            chunks[id] = node
            scene.rootNode.addChildNode(node)
        }
        updateChips(frame.fragments)
        let cut = !shown || frame.cut || still || completedSites != frame.completed
        if cut {
            camera.removeAllAnimations()
            cameraCut &+= 1
        }
        // Interpolate gaze within a site. Cut between sites to avoid crossing walls.
        SCNTransaction.animationDuration = cut ? 0 : 0.049
        completedSites = frame.completed
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .linear)
        camera.position = SCNVector3(frame.position[0], frame.position[1] + 1.6, frame.position[2])
        // Equivalent quaternions have opposite signs. Pick the nearest one
        // when a continuous turn crosses ±π, without accumulating yaw.
        let yaw = simd_quatf(angle: frame.yaw, axis: [0, 1, 0])
        let pitch = simd_quatf(angle: frame.pitch, axis: [1, 0, 0])
        let gaze = yaw * pitch
        let flip = !cut && simd_dot(camera.simdOrientation.vector, gaze.vector) < 0
        camera.simdOrientation = flip ? simd_quatf(vector: -gaze.vector) : gaze
        if let remaining {
            elapsed = runDuration - remaining
            // Added time before the original opening belongs to the preceding
            // solar cycle. Wildlife keeps moving throughout those earlier lots.
            if elapsed < 0 { elapsed += ceil(-elapsed / 1200) * 1200 }
        } else if shown { elapsed += 0.05 }
        ambience.update(scene: scene, camera: camera, frame: frame, seed: lotSeed,
                        elapsed: elapsed, duration: runDuration)
        let visibleKit = frame.touring == true ? nil : nextKit
        if kit != visibleKit { kit = visibleKit }
        else if cut && ready { objectWillChange.send() }
        shown = true
        frameCount += 1
    }
}

struct BuilderKit: Decodable, Equatable, Sendable {
    struct Block: Decodable, Equatable, Sendable {
        let id, side, top, count: Int
    }
    enum Tool: String, Decodable, Sendable { case shovel, pickaxe, hoe, shears, axe }
    let tool: Tool
    let slots: [Block?]
    let selected, health, food: Int
    let swing, actionProgress: CGFloat
    let recovering: Bool
    let snack: String?
    let incoming: Block?
    let reserve: [Block]
    let pantry: [String]
    var stride: CGFloat? = nil
}

@MainActor
private struct BuilderOverlay: UIViewRepresentable {
    #if os(macOS)
    typealias NSViewType = BuilderPanel
    #endif
    let kit: BuilderKit
    let cameraCut: Int
    func makeUIView(context: Context) -> BuilderPanel { BuilderPanel() }
    func updateUIView(_ view: BuilderPanel, context: Context) {
        view.kit = kit
        view.cameraCut = cameraCut
    }
}

@MainActor
final class BuilderPanel: UIView {
    var cameraCut = 0 {
        didSet {
            guard oldValue != cameraCut else { return }
            // Even a seek to the same slot must discard the old swing.
            began = 0
            display?.isPaused = true
            setNeedsDisplay()
        }
    }
    var kit: BuilderKit? {
        didSet {
            guard oldValue != kit else { return }
            let moving = oldValue?.selected == kit?.selected && oldValue?.snack == kit?.snack
                && oldValue?.incoming?.id == kit?.incoming?.id && window != nil
            priorSwing = moving ? priorSwing + ((oldValue?.swing ?? 0)-priorSwing)*mix : (kit?.swing ?? 0)
            priorProgress = moving ? priorProgress + ((oldValue?.actionProgress ?? 0)-priorProgress)*mix : (kit?.actionProgress ?? 0)
            priorStride = moving ? priorStride + ((oldValue?.stride ?? 0)-priorStride)*mix : (kit?.stride ?? 0)
            began = CACurrentMediaTime()
            display?.isPaused = !moving
            setNeedsDisplay()
        }
    }
    private var priorSwing: CGFloat = 0, priorProgress: CGFloat = 0, priorStride: CGFloat = 0
    private var began: CFTimeInterval = 0
    private var display: CADisplayLink?
    private var mix: CGFloat { window == nil ? 1 : min(1, (CACurrentMediaTime()-began)/0.05) }
    private var displayedSwing: CGFloat { priorSwing + ((kit?.swing ?? 0)-priorSwing)*mix }
    private var displayedProgress: CGFloat { priorProgress + ((kit?.actionProgress ?? 0)-priorProgress)*mix }
    private var displayedStride: CGFloat { priorStride + ((kit?.stride ?? 0)-priorStride)*mix }
    #if os(macOS)
    override var isFlipped: Bool { true }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); resetDisplay() }
    #else
    override func didMoveToWindow() { super.didMoveToWindow(); resetDisplay() }
    #endif
    private func resetDisplay() {
        display?.invalidate()
        display = nil
        guard window != nil else { return }
        #if os(macOS)
        let link = displayLink(target: self, selector: #selector(refreshMotion))
        #else
        let link = CADisplayLink(target:self, selector:#selector(refreshMotion))
        #endif
        link.isPaused = true
        link.add(to:.main, forMode:.common)
        display = link
    }
    @objc private func refreshMotion() {
        setNeedsDisplay()
        if mix >= 1 { display?.isPaused = true }
    }
    private var tiles: [Int: UIImage] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        #if !os(macOS)
        isOpaque = false
        isUserInteractionEnabled = false
        contentMode = .redraw
        #endif
    }
    required init?(coder: NSCoder) { nil }

    override func draw(_ rect: CGRect) {
        guard let kit, let ctx = UIGraphicsGetCurrentContext() else { return }
        let scale = min(bounds.width / 960, bounds.height / 480)
        ctx.translateBy(x: bounds.midX, y: bounds.maxY)
        ctx.scaleBy(x: scale, y: scale)
        ctx.interpolationQuality = .none
        let ink = 0x101721
        func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
            UIColor(red: CGFloat(hex >> 16)/255, green: CGFloat((hex >> 8) & 255)/255,
                    blue: CGFloat(hex & 255)/255, alpha: alpha).cgColor
        }
        func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: Int, _ alpha: CGFloat = 1) {
            ctx.setFillColor(color(hex, alpha))
            ctx.fill(CGRect(x: x, y: y, width: w, height: h))
        }
        func polygon(_ points: [CGPoint], _ hex: Int) {
            ctx.addLines(between: points)
            ctx.closePath()
            ctx.setFillColor(color(hex))
            ctx.fillPath()
        }
        func sprite(_ rows: [String], _ palette: [Character: Int], x: CGFloat, y: CGFloat, unit: CGFloat) {
            for (j, row) in rows.enumerated() {
                for (i, key) in row.enumerated() {
                    if let tint = palette[key] {
                        box(x + CGFloat(i)*unit, y + CGFloat(j)*unit, unit + 0.2, unit + 0.2, tint)
                    }
                }
            }
        }
        func item(_ block: BuilderKit.Block?, x: CGFloat, y: CGFloat, size: CGFloat, tool: BuilderKit.Tool? = nil) {
            ctx.saveGState()
            defer { ctx.restoreGState() }
            ctx.translateBy(x: x, y: y)
            ctx.scaleBy(x: size/16, y: size/16)
            guard let block else {
                let steel: [String]
                switch tool ?? kit.tool {
                case .pickaxe:
                    steel = ["..######........",".#WWWWSS##......","..##SSBBSS##....","....##BBBGGG#...",
                             "......##GWRGS#..",".......#RGGBS#..","......#HT#BBSW#.",".....#HT#.#BSW#.",
                             "....#GT#...#BS#.","...#HT#....#BS#.","..#HT#......#S#.",".#RR#.......#S#.",
                             "#HG#.........#..","#RT#............",".##............."]
                case .axe:
                    steel = [".......####.....","......#WWWG#....",".....#WSSGTH#...","....#WSBGG##....",
                             "....#WSBRG#.....",".....#WSTBS#....",".....#WHT#B#....","......#GT###...."]
                case .hoe:
                    steel = ["................","......#####.....",".....#WWWST#....","....#WBSGGT#....",
                             "....#B##RG#.....","....##..#T#.....",".......#HT#.....","......#GT#......"]
                case .shovel:
                    steel = ["..........####..",".........#WWWS#.","........#WSSSB#.","........#WSSBB#.",
                             "........#BSBB#..",".......#GG###...",".......#HT#.....","......#GT#......"]
                case .shears:
                    steel = ["................","................","................","................",
                             "................","................","......###.......",".....#GRG#......",
                             "..####RG##......",".#RRRH##R#......","#RH##R##HR#.....","#R#.#H##.R#.....",
                             "#H##R##.#R#.....",".#RR#.#RH#......","..##...##......."]
                }
                let grip = [".....#HT#.......","....#HT#........","...#GT#.........","..#HT#..........",
                            ".#RR#...........","#HG#............",".#R#............"]
                let pixels = steel.count == 8 ? steel + grip : steel
                if (tool ?? kit.tool) == .shears {
                    // Rotate both blades around the brass hinge. Keep the bar icon still.
                    let opening: CGFloat = size > 40 ? 0.47*(1-displayedSwing) : 0.28
                    for sign: CGFloat in [-1,1] {
                        ctx.saveGState()
                        ctx.translateBy(x:7.5,y:8)
                        ctx.rotate(by:sign*opening)
                        sprite([".....##","....#W#","...#WS#","..#WB#.",".#WB#..","#WB#...","#B#...."],
                               ["#":ink,"W":0xf1ffff,"S":0x92cfdf,"B":0x4a8097],x:-1,y:-7,unit:1)
                        ctx.restoreGState()
                    }
                }
                let palette: [Character:Int] = ["#":ink,"S":0x93bfd5,"W":0xe4f7ff,"B":0x446782,
                                                "G":0xfeb548,"R":0x914131,"H":0xe9a05a,"T":0x6d371f]
                let bevel: [Character:Int] = ["#":0x131c28,"S":0x395976,"W":0x4f7887,
                    "B":0x213549,"G":0x8c4829,"R":0x622c20,"H":0x70452c,"T":0x462921]
                if size>40 {
                    // Keep the thickness of the forged edge visible even when
                    // the broad face is foreshortened almost to a sliver.
                    let depth = 0.70 + 1.85*displayedSwing
                    let faces = pixels.map(Array.init)
                    func edge(_ x:CGFloat, _ y:CGFloat, _ dx:CGFloat, _ dy:CGFloat, _ tint:Int) {
                        let a = CGPoint(x:x,y:y)
                        let b = CGPoint(x:x+dx,y:y+dy)
                        let c = CGPoint(x:b.x+depth,y:b.y+depth+0.1)
                        let d = CGPoint(x:a.x+depth,y:a.y+depth+0.1)
                        ctx.addLines(between:[a,b,c,d])
                        ctx.closePath()
                        ctx.setLineWidth(0.05)
                        ctx.setStrokeColor(color(tint))
                        ctx.setFillColor(color(tint))
                        ctx.drawPath(using:.fillStroke)
                    }
                    // Draw each exposed voxel edge once, from back to front.
                    // Stacking offset outlines instead leaves scallops during rotation.
                    for j in faces.indices.reversed() {
                        for i in faces[j].indices.reversed() where faces[j][i] != "." {
                            let x = CGFloat(i), y = CGFloat(j)
                            if i+1 == faces[j].count || faces[j][i+1] == "." {
                                edge(x+1,y,0,1,0x243447)
                            }
                            if j+1 == faces.count || i>=faces[j+1].count || faces[j+1][i] == "." {
                                edge(x,y+1,1,0,0x101926)
                            }
                        }
                    }
                } else { sprite(pixels, bevel, x:0.4,y:0.6,unit:1) }
                sprite(pixels, palette, x:0,y:0,unit:1)
                return
            }
            func face(_ tile: Int, _ transform: CGAffineTransform, shade: CGFloat) {
                if tiles[tile] == nil {
                    tiles[tile] = WebslingTVMeshBuilder.texture(tile)
                }
                ctx.saveGState()
                ctx.concatenate(transform)
                let area = CGRect(x: 0, y: 0, width: 1, height: 1)
                tiles[tile]?.draw(in: area)
                ctx.setBlendMode(.sourceAtop)
                box(0, 0, 1, 1, 0, shade)
                ctx.restoreGState()
            }
            face(block.top, .init(a: 8, b: 3.5, c: -8, d: 3.5, tx: 8, ty: 0), shade: 0)
            face(block.side, .init(a: 8, b: 3.5, c: 0, d: 9, tx: 0, ty: 3.5), shade: 0.12)
            face(block.side, .init(a: 8, b: -3.5, c: 0, d: 9, tx: 8, ty: 7), shade: 0.35)
        }

        // Small original silhouettes share their palettes between the pack and hand.
        func snackIcon(_ name: String, x: CGFloat, y: CGFloat, size: CGFloat) {
            var fill = 0xd88537, dark = 0x853e25, trim = 0xffce75
            var rows = ["....#gg.","..##g#..",".#wwaa#.","#waaaab#","#aaaabb#",".#aabb#.","..#bb#..","...##..."]
            switch name {
            case "apple", "goldenApple", "enchantedGoldenApple":
                rows = ["....#gg.",".###g##.","#wwaaat#","#waaaab#","#aaaabb#","#aaaabb#",".#abbb#.","..##.#.."]
                fill = name == "apple" ? 0xf33745 : 0xffca21
                dark = name == "apple" ? 0x9b1433 : 0xbb6913
                trim = name == "enchantedGoldenApple" ? 0xf183ff : fill
                if name == "enchantedGoldenApple" { rows[4] = "#attttb#" }
            case "goldenCarrot", "carrot":
                fill = name == "carrot" ? 0xff7816 : 0xffdf25
                rows = [".....g.g","...##ggg","..#wat#g","..#aab#.",".#atbb#.",".#ab##..","#ab#....","###....."]
            case "sweetBerries", "glowBerries", "chorusFruit":
                fill = name == "chorusFruit" ? 0xad68da : (name == "glowBerries" ? 0xffbc22 : 0xf0284f)
                dark = name == "glowBerries" ? 0xe36219 : 0x662151
                rows = ["..gg.ggg",".#gggg#.","#wa##wa#","#ab##ab#",".##wa##.","..#aa#..","..#bb#..","...##..."]
            case "beetroot": fill = 0xc42b63; dark = 0x711b43
            case "potato", "bakedPotato", "poisonousPotato", "cookie":
                rows = ["..####..",".#wwaa#.","#watata#","#aaaaab#","#ataatb#",".#aabb#.","..####.."]
                fill = name == "poisonousPotato" ? 0xa5bd54 : (name == "potato" ? 0xe7b869 : 0xd88e41)
                trim = name == "cookie" ? 0x542412 : dark
                if name == "bakedPotato" { rows[3] = "#bwwwtb#" }
            case "bread":
                rows = ["....###.","...#waa#","..#wbab#",".#waab#.","#atbb#..","#aab#...",".###...."]
            case "melonSlice":
                fill = 0xf2344b
                rows = [".......g","......ag",".....a#g","....aaug","...a#aug","..aaaaug",".#uuuug.","gggggg.."]
            case "driedKelp":
                fill = 0x526e37; dark = 0x213a30
                rows = [".######.",".#aaba#.",".#bgaa#.",".#abab#.",".#aagb#.",".#abbb#.",".######."]
            case "milkBucket", "honeyBottle":
                fill = name == "milkBucket" ? 0x98b6ca : 0xffaf0e
                dark = name == "milkBucket" ? 0x435677 : 0xb65822
                rows = name == "milkBucket"
                    ? ["........","########","#wwwwww#","#baaaab#",".#waab#.",".#waab#.",".#bbbb#.","..####.."]
                    : ["..####..","..#tt#..","..#ww#..",".#waaa#.",".#waab#.",".#aaab#.",".#bbbb#.","..####.."]
            case "mushroomStew", "rabbitStew", "beetrootSoup", "suspiciousStew":
                fill = ["mushroomStew":0xc9a16e,"rabbitStew":0xef8135,"beetrootSoup":0xe42e53][name] ?? 0x965db0
                rows = ["..w..w..","...w....",".######.","#agaatw#","#tttttt#",".#bbbb#.","..#bb#..","...##..."]
            case "cake", "pumpkinPie":
                trim = name == "cake" ? 0xff3951 : 0xd46714
                rows = ["...##...","..#wt##.",".#twwwt#","#wwttww#","#aaaaab#","#tttttb#",".######."]
                if name == "pumpkinPie" { rows[3] = "#tttttt#" }
            case "rawCod", "cookedCod", "rawSalmon", "cookedSalmon", "tropicalFish", "pufferfish":
                fill = ["rawCod":0x85b9aa,"cookedCod":0xc79455,"rawSalmon":0xff6462,"cookedSalmon":0xec9755,"tropicalFish":0xff871a][name] ?? 0xf8d738
                trim = name == "tropicalFish" ? 0xfff2cf : 0x558798
                rows = ["....t...","#..####.","#t#aatw#",".#baat##","#t#bbaw#","#..####.","....t..."]
                if name == "pufferfish" { rows = ["...#.#..","#.#aaa#.","#tawa#a#",".#aaaaw#","#tabbbb#","..#aaa#.","...#.#.."] }
            case "spiderEye":
                fill = 0xbb154c
                rows = ["..####..",".#aaaa#.","#aawwba#","#ab##ba#","#ab##ba#",".#bbbb#.","..####.."]
            default:
                if name.hasPrefix("raw") { fill = 0xf08681; dark = 0xa33a52 }
                if name == "rottenFlesh" { fill = 0x857445; trim = 0x68a637 }
                if name == "steak" { fill = 0xa94a27 }
                if name.hasSuffix("Chicken") || name.hasSuffix("Rabbit") {
                    rows = ["....###.","...#waa#","..#waab#","..#aabb#","..#bbb#.",".w####..","www.....",".w......"]
                    if name.hasSuffix("Rabbit") { rows[1] = "..#wwaa#" }
                } else {
                    rows = ["...###..","..#waa#.",".#waatb#","#waataa#","#aatabb#","#bbbb##.",".####..."]
                    if name.hasSuffix("Porkchop") { rows[4] = "#wwwwbb#" }
                    if name.hasSuffix("Mutton") { rows[3] = "#wa##wa#" }
                }
            }
            sprite(rows, ["#":ink,"a":fill,"b":dark,"t":trim,"w":0xfff4d8,"g":0x5fac39,"u":0xb6ed7a],
                   x:x, y:y, unit:size/8)
        }
        // The grip sits below the frame. Project the blade's width and
        // thickness separately as the wrist turns through the strike.
        let progress = displayedProgress
        let packing = kit.incoming != nil
        let picking = kit.snack != nil && progress < 0.43
        let eating = kit.snack != nil && !picking
        let reach = displayedSwing
        let halfWidth = bounds.width / (2*scale)
        let height = bounds.height / scale
        func eased(_ x: CGFloat) -> CGFloat {
            let t = min(1, max(0, x))
            return t*t*(3-2*t)
        }
        func stack(_ block: BuilderKit.Block?, _ x: CGFloat, _ y: CGFloat, _ side: CGFloat) {
            item(block, x:x-side/2, y:y-side/2, size:side)
            guard let count = block?.count, count>1 else { return }
            let digits = Local.digits(count) as NSString
            let font = UIFont.monospacedDigitSystemFont(ofSize: side*0.45, weight:.bold)
            let bounds = digits.size(withAttributes:[.font:font])
            let pt = CGPoint(x:x+side*0.56-bounds.width,y:y+side*0.62-bounds.height)
            digits.draw(at:CGPoint(x:pt.x+1,y:pt.y+1.5), withAttributes:[.font:font,.foregroundColor:UIColor.black])
            digits.draw(at:pt, withAttributes:[.font:font,.foregroundColor:UIColor.white])
        }
        if packing || picking {
            // First pick up the source stack. Drop it in the active slot,
            // then carry the displaced stack back to the empty inventory cell.
            // The other cells never move, including between successive swaps.
            let phase = picking ? progress/0.43 : progress
            let page = picking ? kit.pantry : []
            let snackIndex = page.firstIndex(of:kit.snack ?? "") ?? 0
            let snackPage = snackIndex/27*27
            let source = picking ? snackIndex%27 : (kit.reserve.firstIndex { $0 == kit.incoming } ?? 0)
            let pickup: CGFloat = 0.19, drop: CGFloat = 0.54, replace: CGFloat = 0.85
            let going = eased((phase-pickup)/0.31)
            let returning = eased((phase-drop)/0.27)
            let sourceX = CGFloat(source%9)*34+32
            let sourceY = CGFloat(source/9)*34+9
            let targetX = CGFloat(kit.selected)*34+32
            let targetY: CGFloat = 121
            let travel = going-returning
            let iconX = sourceX+(targetX-sourceX)*travel
            let iconY = sourceY+(targetY-sourceY)*travel
            let take = phase >= pickup && phase < drop
            let sendBack = phase >= drop && phase < replace
            let outgoing = kit.slots[kit.selected]
            func supply(_ x:CGFloat,_ y:CGFloat) {
                if let snack = kit.snack { snackIcon(snack,x:x-14,y:y-14,size:28) }
                else if let incoming = kit.incoming { stack(incoming,x,y,27) }
            }
            func bevel(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ fill:Int) {
                box(x-2,y-2,w+4,h+4,ink)
                box(x,y,w,h,0xf0f5ec)
                box(x+3,y+3,w-3,h-3,0x677884)
                box(x+3,y+3,w-6,h-6,fill)
            }
            func cell(_ x:CGFloat,_ y:CGFloat, _ active:Bool = false) {
                box(x-17,y-17,34,34,0xe7ede7)
                box(x-17,y-17,32,32,0x42515a)
                box(x-15,y-15,30,30,active ? 0x248c67 : 0x78838b)
                if active {
                    ctx.setStrokeColor(color(0xc3ffbc))
                    ctx.setLineWidth(2.4)
                    ctx.stroke(CGRect(x:x-16,y:y-16,width:32,height:32))
                }
            }
            ctx.saveGState()
            ctx.setAlpha(min(eased(phase/0.075),eased((1-phase)/0.08)))
            ctx.beginTransparencyLayer(auxiliaryInfo:nil)
            box(-halfWidth,-height,halfWidth*2,height,0x081422,0.52)
            ctx.translateBy(x:0,y:-height/2)
            // Keep the central countdown legible by leaving an open strip between panels.
            let gap: CGFloat = 130
            ctx.saveGState()
            ctx.translateBy(x:-gap-18,y:0)
            bevel(-303,-142,304,292,0x9eb6bb)
            for (i,tool) in [BuilderKit.Tool.pickaxe,.axe,.hoe,.shears,.shovel].enumerated() {
                let x = CGFloat(i)*46-288
                bevel(x,-170,40,34,i==0 ? 0xf4c277 : 0xacc0c1)
                item(nil,x:x+6,y:-167,size:28,tool:tool)
            }
            // Material palette from the actual project, in a separate catalogue.
            box(-292,-128,282,266,0x33414b)
            let project=kit.slots.compactMap { $0 } + kit.reserve
            for i in 0..<48 {
                let x=CGFloat(i%8)*34-270, y=CGFloat(i/8)*34-106
                cell(x,y)
                if i<project.count { item(project[i],x:x-13,y:y-13,size:26) }
            }
            for (i,food) in ["bread","apple","carrot","cookedSalmon","cookie","honeyBottle"].enumerated() {
                snackIcon(food,x:CGFloat(i)*43-272,y:94,size:27)
            }
            ctx.restoreGState()
            ctx.translateBy(x:gap,y:0)
            bevel(0,-142,337,292,0xb8c6c9)
            box(16,-128,119,110,0x223443)
            // A little builder leans toward the live cursor.
            let lean = (iconX-155)*0.025
            box(49,-29,57,6,ink,0.6)
            sprite(["..hhhhhh..",".hwwhhhhh.","hyyyyyyyyh","..dssssd..","..swssws..","..ssssss..","...sdds..."],
                   ["h":0xf3af35,"w":0xffeb93,"y":0xd68023,"s":0xf6bd87,"d":ink],
                   x:54+lean,y:-122,unit:4.6)
            sprite(["..twwt..","tttttttt","ttabbaat","staaaass","ssaaabss","..bbbb..","..abaa..","..abaa..","..abaa..",".ddbdd.."],
                   ["w":0xffdb94,"s":0xdf915e,"t":0x3fcdc2,"a":0x30718d,"b":0x214664,"d":ink],
                   x:54,y:-90,unit:6.2)
            item(outgoing,x:88,y:-76,size:26)
            for i in 0..<4 { cell(174+CGFloat(i%2)*34,-91+CGFloat(i/2)*34) }
            box(240,-77,21,7,0x677884)
            polygon([CGPoint(x:255,y:-85),CGPoint(x:267,y:-74),CGPoint(x:255,y:-63)],0x677884)
            cell(294,-74)
            for i in 0..<27 {
                let x = CGFloat(i%9)*34+32, y=CGFloat(i/9)*34+9
                cell(x,y,i==source && (phase<pickup || phase>0.79))
                if i==source {
                    if phase<pickup { supply(x,y) }
                    else if phase>=replace, let outgoing { stack(outgoing,x,y,27) }
                } else if picking {
                    let j=snackPage+i
                    if j<page.count { snackIcon(page[j],x:x-13,y:y-13,size:26) }
                } else if i<kit.reserve.count { stack(kit.reserve[i],x,y,27) }
            }
            for i in 0..<9 {
                let x=CGFloat(i)*34+32
                cell(x,targetY,i==kit.selected && phase>0.44 && phase<0.65)
                if i==kit.selected && phase>=drop { supply(x,targetY) }
                else if i<kit.slots.count { stack(kit.slots[i],x,targetY,27) }
            }
            if take { supply(iconX,iconY) }
            if sendBack, let outgoing { stack(outgoing,iconX,iconY,27) }
            let pointerX = iconX.rounded(), pointerY = iconY.rounded()
            for (w,tint) in [(CGFloat(4),ink),(CGFloat(1.7),0xfff9dc)] {
                box(pointerX-8,pointerY-w/2,16,w,tint)
                box(pointerX-w/2,pointerY-8,w,16,tint)
            }
            ctx.endTransparencyLayer()
            ctx.restoreGState()
            return
        }

        // The teal work shirt matches the little builder in the pack. Draw
        // the grip before the object so its texture and working edge stay clear.
        func grip(_ x: CGFloat, _ y: CGFloat) {
            ctx.saveGState()
            ctx.translateBy(x:x, y:y)
            ctx.rotate(by:-0.65)
            box(-32,16,69,420,ink)
            box(-29,20,42,420,0x30718d)
            box(-29,20,8,420,0x3fcdc2)
            box(13,20,21,420,0x214664)
            box(-33,24,71,16,ink)
            box(-30,26,44,11,0x3fcdc2)
            box(14,26,21,11,0x2b8893)
            box(-29,-21,61,48,ink)
            box(-26,-18,40,42,0xf6bd87)
            box(-26,-18,40,8,0xffd4a3)
            box(14,-18,15,42,0xc87546)
            box(-35,-12,22,29,ink)
            box(-32,-9,16,23,0xdf915e)
            box(-32,-9,16,7,0xffd4a3)
            ctx.restoreGState()
        }

        ctx.saveGState()
        let stride = displayedStride * (1 - reach)
        ctx.translateBy(x: 5 * stride, y: -4 * stride * stride)
        if eating, let snack=kit.snack {
            let time = (progress-0.43)/0.57
            let bite = pow(sin(.pi*time*3),2)
            let drift = (time*3).truncatingRemainder(dividingBy:1)
            let lost = floor(time*3)*24
            ctx.translateBy(x:halfWidth*(0.68-0.51*bite),y:-66-51*bite)
            ctx.rotate(by:-0.18-0.32*bite)
            grip(45,-5)
            ctx.saveGState()
            ctx.clip(to:CGRect(x:-75,y:-125+lost,width:150,height:152-lost))
            snackIcon(snack,x:-75,y:-125,size:150)
            ctx.restoreGState()
            if drift>0.5 {
                for i in 0..<5 {
                    let t = (drift-0.5)*2
                    box(CGFloat(i-2)*35*t,-125+lost+113*t*t,8,8,i%2==0 ? 0xffcc74 : 0xbd7432,1-t)
                }
            }
        } else if let held = kit.slots[kit.selected] {
            let lift = sin(.pi*reach) * (kit.recovering ? 8 : 35)
            ctx.translateBy(x:halfWidth*(0.70-0.37*reach),y:-88-20*reach-lift)
            ctx.rotate(by:0.07-0.43*reach)
            grip(83,33)
            item(held,x:-88,y:-88,size:176)
        } else {
            let motion: (lift:CGFloat, pitch:CGFloat, sweep:CGFloat, edge:CGFloat)
            switch kit.tool {
            case .pickaxe: motion=(51,0.39,0.88,0.16)
            case .shovel: motion=(18,0.25,0.79,0.32)
            case .axe: motion=(61,0.50,0.86,0.23)
            case .hoe: motion=(32,0.35,0.78,0.21)
            case .shears: motion=(16,0.20,0.59,0.67)
            }
            let arc = sin(.pi*reach)
            let sweep = reach*motion.sweep
            let lift = arc*(kit.recovering ? -14 : motion.lift)
            let pivot = halfWidth*(0.94-sweep) + 14*reach - 36*(1-reach)
            ctx.translateBy(x:pivot,y:24+65*reach-lift)
            ctx.rotate(by:-0.22*reach)
            let edge = 1-(1-motion.edge)*reach
            let tilt = -0.85-motion.pitch*reach
            // Follow the handle without flattening the wrist as the tool turns.
            let handle = CGPoint(x:53,y:-72).applying(CGAffineTransform(rotationAngle:tilt))
            grip(handle.x*edge,handle.y)
            ctx.scaleBy(x:edge,y:1)
            ctx.rotate(by:tilt)
            item(nil,x:-38,y:-289,size:331)
        }
        ctx.restoreGState()

        box(-174,-57,348,43,ink,0.9)
        for i in 0..<9 {
            let x = CGFloat(i-4)*38
            let active = kit.selected == i
            box(x-18,-54,36,37,0x718089)
            box(x-16,-52,32,33,active ? 0x486174 : 0x232d36)
            if active {
                ctx.setStrokeColor(color(0xfff5d2))
                ctx.setLineWidth(3)
                ctx.stroke(CGRect(x:x-19,y:-55,width:38,height:39))
            }
            if active, let snack=kit.snack { snackIcon(snack,x:x-14,y:-49,size:28) }
            else if i<kit.slots.count { stack(kit.slots[i],x,-36,29) }
        }
        let heart = [".###.###.","#rrr#rrr#","#rwrrrrr#","#rrrrrrr#",".#rrrrr#.","..#rrr#..","...#r#...","....#...."]
        let food = ["....####.","...#gggg#","..#gwygg#","..#gyygg#","..#gggg#.",".#w###...","#ww#.....",".##......"]
        for i in 0..<10 {
            let x = CGFloat(i)*17.5
            sprite(heart, ["#":ink,"r":i < kit.health ? 0xff455c : 0x47505b,"w":0xffbdba],
                   x:-180+x, y:-78, unit:1.8)
            sprite(food, ["#":ink,"g":i < kit.food ? 0xd66b22 : 0x47505b,
                          "y":i < kit.food ? 0xffbd4b : 0x47505b,"w":0xffebbd],
                   x:163-x, y:-78, unit:1.8)
        }
    }
}

/// Mirror the bundled world's seed selection for Surprise Me. Cards have a
/// packaged view even before the first run or after the OS clears Caches.
extension WebSlingLook {
    func artwork(seed: UInt32, offset: Int = 0) -> String {
        let worlds: [World] = [.meadow, .snowfield, .desert]
        let activities: [Activity] = [.explore, .cabin, .tower, .barter]
        let place = world == .surprise ? worlds[(Int(seed) + offset) % worlds.count] : world
        let action = activity == .surprise ? activities[(Int(seed / 7) + offset) % activities.count] : activity
        return "web-\(place.rawValue)-\(action.rawValue)"
    }

    func previewID(seed: UInt32) -> String {
        "\(artwork(seed: seed))-\(seed)"
    }
}

struct WebSlingStill: View {
    let seed: UInt32
    let look: WebSlingLook
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var image: CGImage?
    @State private var offset = 0

    var body: some View {
        let id = look.previewID(seed: seed)
        let cycle = (look.world == .surprise || look.activity == .surprise) && !reduceMotion && phase == .active
        Color.black.overlay {
            if let image = image ?? PreviewCache.shared.resident(id) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(look.artwork(seed: seed, offset: offset)).resizable().scaledToFill()
                    .id(offset).transition(.opacity)
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .task(id: id) {
            image = nil
            offset = 0
            let saved = await PreviewCache.shared.image(id)
            if !Task.isCancelled { image = saved }
        }
        .task(id: cycle && image == nil) {
            guard cycle, image == nil else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                withAnimation(.easeInOut(duration: 0.8)) { offset = (offset + 1) % 12 }
            }
        }
    }
}

enum WebChoice {
    case world(WebSlingLook.World)
    case activity(WebSlingLook.Activity)

    var title: String {
        switch self {
        case .world(let world): world.title
        case .activity(let activity): activity.title
        }
    }

    var preview: some View {
        ZStack {
            switch self {
            case .world(.surprise), .activity(.surprise):
                Rectangle().fill(Color.indigo.gradient)
                Image(systemName: "shuffle").font(.title)
            case .world(let world):
                WebSlingStill(seed: 172, look: .init(world: world, activity: .explore))
            case .activity(let activity):
                WebSlingStill(seed: 172, look: .init(world: .meadow, activity: activity))
                Image(systemName: activityIcon(activity))
                    .font(.title3).padding(6).background(.black.opacity(0.65), in: Circle())
            }
        }.foregroundStyle(.white).accessibilityHidden(true)
    }

    private func activityIcon(_ activity: WebSlingLook.Activity) -> String {
        switch activity {
        case .explore: "map.fill"
        case .cabin: "house.fill"
        case .tower: "building.2.fill"
        case .barter: "arrow.left.arrow.right"
        case .surprise: "shuffle"
        }
    }
}

struct WebSlingAutoplayView: View {
    var seed: UInt32
    var look: WebSlingLook
    var animate: Bool
    var finished = false
    var pullBack = true
    var finishDeadline: Date? = nil
    var buildSeconds: TimeInterval? = nil
    var buildDeadline: Date? = nil
    var runDuration: TimeInterval = 0
    @State private var revealing = false
    @State private var capturedTour = false
    @StateObject private var model = WebSlingScene()
    private enum Playback: Equatable { case running, still(Date?), finished }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.24, green: 0.44, blue: 0.57),
                                    Color(red: 0.07, green: 0.15, blue: 0.18)],
                           startPoint: .top, endPoint: .bottom)
            if model.ready {
                Surface(scene: model.scene, camera: model.camera, playing: animate || revealing)
                    .overlay(.black.opacity(0.16))
                if !finished, let kit = model.kit {
                    BuilderOverlay(kit: kit, cameraCut: model.cameraCut)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        // Only an actual completed building tour replaces the packaged image.
        // Wait until the camera has pulled clear of the last block.
        .task(id: model.ready && model.kit == nil && animate && !finished) {
            guard model.ready, model.kit == nil, animate, !finished, !capturedTour else { return }
            do { try await Task.sleep(for: .milliseconds(900)) } catch { return }
            guard !Task.isCancelled, model.kit == nil else { return }
            let renderer = SCNRenderer(device: nil, options: nil)
            renderer.scene = model.scene
            renderer.pointOfView = model.camera
            let frame = renderer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: 640, height: 360),
                                          antialiasingMode: .none)
            guard let image = frame.cgImage else { return }
            capturedTour = true
            await PreviewCache.shared.store(image, as: look.previewID(seed: seed))
        }
        .onChange(of: buildDeadline) { _, value in model.countdownDeadline = value }
        // A minute button changes the deadline even while paused. The time sample
        // itself changes every render and must never restart the playback loop.
        .task(id: finished ? Playback.finished : animate ? .running : .still(buildDeadline)) {
            revealing = finished && (pullBack || finishDeadline != nil)
            model.countdownDeadline = buildDeadline
            model.runDuration = runDuration
            await model.show(seed: seed, look: look, animate: animate, buildSeconds: buildSeconds)
            if finished && !Task.isCancelled {
                await model.reveal(animated: pullBack)
                if let finishDeadline, pullBack {
                    try? await model.sunset(deadline: finishDeadline)
                } else if pullBack { try? await Task.sleep(for: .milliseconds(2550)) }
                revealing = false
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private struct Surface: UIViewRepresentable {
        #if os(macOS)
        typealias NSViewType = SCNView
        #endif
        let scene: SCNScene
        let camera: SCNNode
        let playing: Bool

        func makeUIView(context: Context) -> SCNView {
            let view = SCNView()
            view.scene = scene
            view.pointOfView = camera
            view.preferredFramesPerSecond = 40
            view.antialiasingMode = .multisampling2X
            view.allowsCameraControl = false
            #if !os(macOS)
        view.isUserInteractionEnabled = false
            view.accessibilityElementsHidden = true
            #endif
            view.isPlaying = playing
            return view
        }

        func updateUIView(_ view: SCNView, context: Context) {
            if view.isPlaying != playing { view.isPlaying = playing }
            if !playing { view.setNeedsDisplay() }
        }

        static func dismantleUIView(_ view: SCNView, coordinator: Void) { view.isPlaying = false }
    }
}
