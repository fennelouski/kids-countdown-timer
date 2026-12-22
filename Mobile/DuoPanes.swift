import CoreGraphics

// Rectangles are local to the actual window. Never infer a fold from a
// screen ratio, since Split View can put the app entirely on one side.
struct DuoPanes {
    let scene: CGRect
    let desk: CGRect

    init?(size: CGSize, division: CGRect?, expand: Bool) {
        let bounds = CGRect(origin: .zero, size: size)
        if let division, division.intersects(bounds) {
            if division.height > division.width {
                scene = CGRect(x: 0, y: 0, width: division.minX, height: size.height)
                desk = CGRect(x: division.maxX, y: 0, width: size.width - division.maxX, height: size.height)
            } else {
                scene = CGRect(x: 0, y: 0, width: size.width, height: division.minY)
                desk = CGRect(x: 0, y: division.maxY, width: size.width, height: size.height - division.maxY)
            }
            guard min(scene.width, desk.width) >= 140, min(scene.height, desk.height) >= 110 else { return nil }
        } else if expand && size.width >= 650 && size.height >= 335 {
            let edge = (size.width * 0.46).rounded()
            scene = CGRect(x: 0, y: 0, width: edge, height: size.height)
            desk = CGRect(x: edge, y: 0, width: size.width - edge, height: size.height)
        } else if expand && size.width >= 370 && size.height >= 670 {
            let edge = (size.height * 0.37).rounded()
            scene = CGRect(x: 0, y: 0, width: size.width, height: edge)
            desk = CGRect(x: 0, y: edge, width: size.width, height: size.height - edge)
        } else {
            return nil
        }
    }
}
