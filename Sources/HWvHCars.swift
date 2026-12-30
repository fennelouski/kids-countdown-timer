import CoreGraphics
import SceneKit

/// Kenney's Car Kit 3.1 and Toy Car Kit 1.2 (CC0), adapted from HWvH.
/// The four models share the same axes, one unit of width and a tire
/// contact plane at y = 0. Each wheel's origin is the center of its axle.
@MainActor
enum HWvHCars {
    private static let names = ["race", "race-future", "vehicle-racer-low", "vehicle-racer"]
    private static var models: [Int: SCNNode] = [:]

    static func make(index: Int, width: Float) -> SCNNode {
        let car = SCNNode()
        let model: SCNNode
        if let cached = models[index] {
            model = cached
        } else {
            guard let url = Bundle.main.url(forResource: names[index], withExtension: "usdz",
                                            subdirectory: "native-tv/hwvh"),
                  let scene = try? SCNScene(url: url),
                  let root = scene.rootNode.childNode(withName: "Car", recursively: false) else {
                assertionFailure("Missing HWvH car \(names[index])")
                return car
            }
            model = root
            for part in model.childNodes {
                guard let paint = part.geometry?.firstMaterial else { continue }
                paint.lightingModel = .blinn
                paint.specular.contents = CGColor(gray: 0.45, alpha: 1)
                paint.shininess = 0.48
                paint.diffuse.mipFilter = .linear
            }
            models[index] = model
        }

        // Scale the individual meshes, leaving the parent free to bank and
        // pitch through loops without losing the requested track dimensions.
        for part in model.childNodes {
            let copy = part.clone()
            copy.simdScale *= width
            copy.simdPosition *= width
            car.addChildNode(copy)
        }

        let length = car.boundingBox.max.z - car.boundingBox.min.z
        let shadow = SCNPlane(width: CGFloat(width), height: CGFloat(length))
        shadow.firstMaterial = contactShadow
        let patch = SCNNode(geometry: shadow)
        patch.simdEulerAngles.x = -.pi / 2
        patch.simdPosition.y = width * 0.01
        patch.castsShadow = false
        car.addChildNode(patch)
        return car
    }

    /// Absolute travel keeps the rims aligned on pause, restart and time jumps.
    static func roll(_ car: SCNNode, distance: Float) {
        for wheel in car.childNodes where wheel.name?.hasPrefix("wheel_") == true {
            let radius = wheel.simdPosition.y
            wheel.simdEulerAngles.x = -(distance / radius).truncatingRemainder(dividingBy: 2 * .pi)
        }
    }

    private static let contactShadow: SCNMaterial = {
        let shadow = SCNMaterial()
        shadow.lightingModel = .constant
        shadow.writesToDepthBuffer = false
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [CGColor(red: 0.06, green: 0.04, blue: 0.10, alpha: 0.50),
                      CGColor(red: 0.06, green: 0.04, blue: 0.10, alpha: 0.00)]
        let center = CGPoint(x: 32, y: 32)
        let bitmap = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                               space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        bitmap.drawRadialGradient(gradient, startCenter: center, startRadius: 17, endCenter: center,
                                  endRadius: 32, options: .drawsBeforeStartLocation)
        shadow.diffuse.contents = bitmap.makeImage()
        return shadow
    }()
}
