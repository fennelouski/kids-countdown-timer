import SwiftUI
import SceneKit
import simd
import CoreGraphics
import ImageIO

/// Original, deliberately unbranded rooftop celebration. The physical scale
/// is feet: 12.5 ft globe, 90 ft of travel, one exact wall-clock minute.
/// The city is actual depth geometry with custom procedural facade textures;
/// no artwork, logos, broadcast footage or sponsor material is reproduced.
@MainActor
final class NewYearCinematicStage {
    let scene = SCNScene()
    let camera = SCNNode()
    private let globe = SCNNode()
    private let glow = SCNNode()
    private let shellMaterial = SCNMaterial()
    private var shellWash: CGImage?
    private let globeLight = SCNLight()
    private var dayPlate: SCNNode?
    private var skyWarmPlate: SCNNode?
    private var cloudLayers: [(SCNNode,SCNMaterial)] = []
    private let skyActivity = SCNNode()
    private var birds: [SCNNode] = []
    private var aircraft: SCNNode?
    private var meteor: SCNNode?
    private var aircraftLights: [SCNNode] = []
    private let fillLight = SCNLight()
    private let yearSign = SCNNode()
    private let yearMaterial = SCNMaterial()
    private let ballMaterials: [SCNMaterial] = (0..<8).map { _ in SCNMaterial() }
    private let ambient = SCNLight()
    private let keyLight = SCNLight()
    private let world = SCNNode()
    private let cannons = SCNNode()
    private var confetti: [SCNNode] = []
    private var sparkGroups: [SCNNode] = []
    private let fireworks = SCNNode()
    private let fireworksMaterial = SCNMaterial()
    private var currentYear: Int?

    private static func v(_ x: Double,_ y: Double,_ z: Double) -> SCNVector3 { SCNVector3(Float(x),Float(y),Float(z)) }
    private static func c(_ r: CGFloat,_ g: CGFloat,_ b: CGFloat,_ a: CGFloat = 1) -> UIColor { UIColor(red:r,green:g,blue:b,alpha:a) }
    private static func random(_ n: Int) -> Double {
        let k = sin(Double(n)*127.1+311.7)*43758.5453123
        return k-floor(k)
    }
    private static func material(_ color: UIColor, metal: CGFloat = 0, rough: CGFloat = 0.65, emission: UIColor? = nil) -> SCNMaterial {
        let m=SCNMaterial();m.lightingModel = .physicallyBased;m.diffuse.contents=color
        m.metalness.contents=metal;m.roughness.contents=rough
        if let emission { m.emission.contents=emission }
        return m
    }
    private static func box(_ size: (Double,Double,Double), at: (Double,Double,Double), material: SCNMaterial, bevel: CGFloat = 0) -> SCNNode {
        let g=SCNBox(width:size.0,height:size.1,length:size.2,chamferRadius:bevel);g.materials=[material]
        let n=SCNNode(geometry:g);n.position=v(at.0,at.1,at.2);return n
    }
    private static func rod(_ a: SIMD3<Float>,_ b: SIMD3<Float>,radius: CGFloat, material: SCNMaterial) -> SCNNode {
        let dir=b-a;let g=SCNCylinder(radius:radius,height:CGFloat(simd_length(dir)));g.radialSegmentCount=8;g.materials=[material]
        let n=SCNNode(geometry:g);n.simdPosition=(a+b)/2;n.simdOrientation=simd_quatf(from:SIMD3<Float>(0,1,0),to:simd_normalize(dir));return n
    }
    init() {
        scene.rootNode.addChildNode(world)
        scene.background.contents=Self.c(0.019,0.031,0.075)
        scene.fogColor=Self.c(0.045,0.085,0.16);scene.fogStartDistance=145;scene.fogEndDistance=420
        let cam=SCNCamera();cam.fieldOfView=43;cam.zNear=0.4;cam.zFar=610;cam.wantsHDR=true
        cam.wantsExposureAdaptation=false;cam.exposureOffset=0.05;cam.bloomIntensity=0.65;cam.bloomThreshold=0.8;cam.bloomBlurRadius=6
        camera.camera=cam;scene.rootNode.addChildNode(camera)
        ambient.type = .ambient;ambient.color=Self.c(0.48,0.59,0.88);ambient.intensity=340
        let an=SCNNode();an.light=ambient;scene.rootNode.addChildNode(an)
        keyLight.type = .directional;keyLight.color=Self.c(0.70,0.82,1);keyLight.intensity=1320
        let kn=SCNNode();kn.light=keyLight;kn.eulerAngles=Self.v(-0.62,0.4,0);scene.rootNode.addChildNode(kn)
        let fill=fillLight;fill.type = .directional;fill.color=Self.c(1,0.52,0.23);fill.intensity=650
        let fn=SCNNode();fn.light=fill;fn.eulerAngles=Self.v(-0.27,-2.3,0);scene.rootNode.addChildNode(fn)
        // A procedural equirectangular studio/city light probe gives metal and
        // crystal surfaces a real reflection rather than a painted highlight.
        scene.lightingEnvironment.contents=Self.environmentTexture();scene.lightingEnvironment.intensity=1.45
        // The photographic-quality plate is original generated art. It is
        // placed on a depth plane at its native aspect ratio, so the camera
        // moves it naturally rather than stretching it behind the 3D mast.
        if !buildCityPlate() { buildCity() }
        buildTower();buildGlobe();buildCelebration();buildSkyActivity();buildFireworks()
    }

    private static func makeImage(width:Int,height:Int,_ draw:(CGContext)->Void) -> CGImage {
        let ctx=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                          space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(ctx);return ctx.makeImage()!
    }
    private static func environmentTexture() -> CGImage {
        makeImage(width:512,height:256) { g in
            g.setFillColor(c(0.035,0.06,0.13).cgColor);g.fill(CGRect(x:0,y:0,width:512,height:256))
            for i in 0..<12 {
                let x=Double(i)*43.0,y=92.0+random(i+91)*90
                let colors=[c(0.22,0.42,0.67),c(0.85,0.57,0.28),c(0.63,0.78,0.93)]
                g.setFillColor(colors[i%3].cgColor);g.fill(CGRect(x:x,y:y,width:8+random(i)*37,height:12+random(i+9)*100))
            }
            let grad=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[c(1,0.93,0.70).cgColor,c(0.08,0.14,0.30,0).cgColor] as CFArray,locations:[0,1])!
            g.drawRadialGradient(grad,startCenter:CGPoint(x:126,y:190),startRadius:1,endCenter:CGPoint(x:126,y:190),endRadius:120,options:[])
        }
    }
    private static func facade(_ seed:Int, width:Int, height:Int, warm:Bool) -> (CGImage,CGImage) {
        let w=512,h=1024, cols=max(4,min(16,width/7)), rows=max(8,min(36,height/8))
        func paint(_ emissive:Bool) -> CGImage {
            makeImage(width:w,height:h) { g in
                let rect=CGRect(x:0,y:0,width:w,height:h)
                g.setFillColor((emissive ? c(0,0,0) : c(0.12,0.16,0.22)).cgColor);g.fill(rect)
                let dx=Double(w)/Double(cols),dy=Double(h)/Double(rows)
                for y in 0..<rows { for x in 0..<cols {
                    let k=seed*191+x*47+y*53, n=random(k), on=n>0.35
                    let r=CGRect(x:Double(x)*dx+3,y:Double(y)*dy+3,width:dx-6,height:dy-6)
                    let color: UIColor = on ? (warm || random(k+2)>0.45 ? c(0.72,0.49,0.23) : c(0.30,0.53,0.77)) : c(0.026,0.039,0.063)
                    if emissive {
                        g.setFillColor((on ? color : c(0,0,0)).cgColor);g.fill(r.insetBy(dx:2,dy:2))
                    } else {
                        g.setFillColor(c(0.028,0.045,0.07).cgColor);g.fill(r)
                        let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[color.cgColor,c(0.045,0.07,0.13).cgColor] as CFArray,locations:[0,1])!
                        g.saveGState();g.clip(to:r.insetBy(dx:1,dy:1));g.drawLinearGradient(gradient,start:CGPoint(x:r.minX,y:r.maxY),end:CGPoint(x:r.maxX,y:r.minY),options:[]);g.restoreGState()
                        g.setFillColor(c(0.025,0.035,0.052).cgColor);g.fill(CGRect(x:r.midX-1,y:r.minY,width:2,height:r.height))
                    }
                }}
            }
        }
        return (paint(false),paint(true))
    }
    private static func billboardTexture(_ seed:Int) -> CGImage {
        makeImage(width:512,height:256) { g in
            let palettes:[[UIColor]]=[[c(0.04,0.14,0.28),c(0.06,0.69,0.73),c(0.86,0.92,0.83)],
                                       [c(0.13,0.06,0.20),c(0.71,0.11,0.33),c(1,0.62,0.25)],
                                       [c(0.02,0.06,0.16),c(0.18,0.34,0.80),c(0.91,0.64,0.63)]]
            let palette=palettes[seed%palettes.count]
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:palette.map(\.cgColor) as CFArray,locations:[0,0.6,1])!
            g.drawLinearGradient(gradient,start:.zero,end:CGPoint(x:512,y:256),options:[])
            for j in 0..<11 {
                let x=Double(j)*58-60
                g.setFillColor(c(1,1,1,0.05+CGFloat(random(j+seed))*0.10).cgColor)
                g.beginPath();g.move(to:CGPoint(x:x,y:0));g.addLine(to:CGPoint(x:x+140,y:256));g.addLine(to:CGPoint(x:x+157,y:256));g.addLine(to:CGPoint(x:x+20,y:0));g.closePath();g.fillPath()
            }
            // Fine LED matrix, not text, trademark, or borrowed sign.
            g.setFillColor(c(0.015,0.024,0.04,0.14).cgColor)
            for y in stride(from:0,to:256,by:4) {g.fill(CGRect(x:0,y:y,width:512,height:1))}
        }
    }

    private func buildCityPlate() -> Bool {
        guard let url=Bundle.main.url(forResource:"city-midnight",withExtension:"jpg",subdirectory:"native-tv/newyear"),
              let source=CGImageSourceCreateWithURL(url as CFURL,nil),
              let image=CGImageSourceCreateImageAtIndex(source,0,nil) else { return false }
        let height:CGFloat=196, ratio=CGFloat(image.width)/CGFloat(image.height)
        let g=SCNPlane(width:height*ratio,height:height)
        let m=SCNMaterial();m.lightingModel = .constant;m.diffuse.contents=image;m.isDoubleSided=false
        g.materials=[m];let node=SCNNode(geometry:g)
        node.position=Self.v(-2.2,69.5,-24);world.addChildNode(node)
        if let dayURL=Bundle.main.url(forResource:"city-day",withExtension:"jpg",subdirectory:"native-tv/newyear"),
           let daySource=CGImageSourceCreateWithURL(dayURL as CFURL,nil),
           let dayImage=CGImageSourceCreateImageAtIndex(daySource,0,nil),
           dayImage.width==image.width,dayImage.height==image.height {
            let dayGeometry=SCNPlane(width:height*ratio,height:height)
            let dayMaterial=SCNMaterial();dayMaterial.lightingModel = .constant;dayMaterial.diffuse.contents=dayImage
            dayMaterial.blendMode = .alpha;dayMaterial.writesToDepthBuffer=false
            dayGeometry.materials=[dayMaterial];let plate=SCNNode(geometry:dayGeometry)
            plate.position=Self.v(-2.2,69.5,-23.98);plate.renderingOrder = -1;node.renderingOrder = -2
            world.addChildNode(plate);dayPlate=plate
        }
        buildSkyLayers(width:height*ratio,height:height)
        // A tangible foreground deck and parapet in the same photographic
        // perspective. The background plate contains the underlying building.
        let metal=Self.material(Self.c(0.28,0.31,0.36),metal:0.75,rough:0.37)
        let dark=Self.material(Self.c(0.12,0.15,0.19),metal:0.48,rough:0.44)
        world.addChildNode(Self.box((29,1.2,19),at:(0,-0.7,-1),material:dark,bevel:0.1))
        world.addChildNode(Self.box((27,0.20,17),at:(0,0,-1),material:metal,bevel:0.04))
        for side in [-1.0,1.0] {
            for i in 0..<7 {
                let z = -9.0+Double(i)*2.7
                world.addChildNode(Self.box((0.14,1.4,0.14),at:(side*13.1,0.8,z),material:metal))
            }
            world.addChildNode(Self.rod(SIMD3(Float(side*13.1),1.6,-9),SIMD3(Float(side*13.1),1.6,7.2),radius:0.09,material:metal))
        }
        return true
    }

    /// A very soft sky-only density curtain leaves the photographic skyline
    /// untouched. Avoid hard vector edges: mist naturally disappears before
    /// reaching foreground towers and the low horizon.
    private static func skyMask() -> CGImage {
        let w=256,h=144
        var pixels=[UInt8](repeating:0,count:w*h*4)
        func smooth(_ value:Double)->Double{let t=max(0,min(1,value));return t*t*(3-2*t)}
        for y in 0..<h { for x in 0..<w {
            let u=Double(x)/Double(w-1), v=Double(y)/Double(h-1)
            // CGImage row 0 is the top of the image. Motion comes from the
            // independent texture transform; this alpha curtain is static.
            let taper=smooth((v-0.46)/0.38)
            let left=0.14+0.15*taper,right=0.94-0.15*taper
            let alpha=smooth((u-left)/0.12)*smooth((right-u)/0.12)*(1-smooth((v-0.62)/0.22))
            let n=UInt8(255*alpha);let i=(y*w+x)*4
            pixels[i]=n;pixels[i+1]=n;pixels[i+2]=n;pixels[i+3]=n
        }}
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
    }
    private static let cloudTextures = [cloudTexture(layer:0),cloudTexture(layer:1)]
    private static func cloudTexture(layer:Int) -> CGImage {
        // Seamless, multi-octave, original cloud density. The finer octave is
        // deliberately weak; outlines stay wispy instead of noisy or tiled.
        let w=1024,h=512
        var pixels=[UInt8](repeating:0,count:w*h*4)
        func noise(_ x:Double,_ y:Double,_ gx:Int,_ gy:Int,_ seed:Int) -> Double {
            let fx=x*Double(gx),fy=y*Double(gy),ix=Int(floor(fx)),iy=Int(floor(fy))
            let xf=fx-floor(fx),yf=fy-floor(fy),u=xf*xf*(3-2*xf),v=yf*yf*(3-2*yf)
            func n(_ a:Int,_ b:Int)->Double { random((a%gx+gx)%gx*7919+(b%gy+gy)%gy*104729+seed) }
            let a=n(ix,iy)*(1-u)+n(ix+1,iy)*u,b=n(ix,iy+1)*(1-u)+n(ix+1,iy+1)*u
            return a*(1-v)+b*v
        }
        for y in 0..<h { for x in 0..<w {
            let u=Double(x)/Double(w), v=Double(y)/Double(h)
            let seed=141+layer*811
            let base=0.57*noise(u,v,5,9,seed)+0.26*noise(u,v,11,18,seed+33)+0.12*noise(u,v,23,39,seed+74)+0.05*noise(u,v,47,77,seed+97)
            let density=max(0,min(1,(base-(layer==0 ? 0.46 : 0.51))*3.7))
            let opacity=density*density*(layer==0 ? 0.71 : 0.84)
            let light=max(0.68,min(1,0.87+0.22*(base-0.5)+0.12*noise(u,v,6,10,seed+99)))
            let i=(y*w+x)*4
            pixels[i]=UInt8(255*light*opacity);pixels[i+1]=UInt8(255*light*opacity);pixels[i+2]=UInt8(255*min(1,light*1.025)*opacity);pixels[i+3]=UInt8(255*opacity)
        }}
        let provider=CGDataProvider(data:Data(pixels) as CFData)!
        return CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
    }
    private func buildSkyLayers(width:CGFloat,height:CGFloat) {
        let mask=Self.skyMask()
        func layer(_ order:Int,_ texture:CGImage,masked:Bool=true) -> (SCNNode,SCNMaterial) {
            let g=SCNPlane(width:width,height:height);let m=SCNMaterial()
            m.lightingModel = .constant;m.diffuse.contents=texture
            if masked {m.transparent.contents=mask}
            m.transparencyMode = .aOne;m.blendMode = .alpha;m.writesToDepthBuffer=false
            m.diffuse.wrapS = .repeat;m.diffuse.wrapT = .repeat
            g.materials=[m];let n=SCNNode(geometry:g);n.position=Self.v(-2.2,69.5,-23.96+Double(order)*0.005)
            n.renderingOrder=order;world.addChildNode(n);return (n,m)
        }
        let warm=Self.makeImage(width:64,height:256) { g in
            let palette=[Self.c(1,0.55,0.26,0.36),Self.c(0.98,0.52,0.35,0.35),Self.c(0.60,0.29,0.48,0.19),Self.c(0.21,0.27,0.56,0.035)]
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:palette.map(\.cgColor) as CFArray,locations:[0.0,0.33,0.72,1.0])!
            g.drawLinearGradient(gradient,start:CGPoint(x:0,y:0),end:CGPoint(x:0,y:256),options:[])
        }
        skyWarmPlate=layer(0,warm,masked:false).0
        for i in 0..<2 {cloudLayers.append(layer(i+1,Self.cloudTextures[i]))}
    }
    private func buildSkyActivity() {
        world.addChildNode(skyActivity)
        // Small, distant silhouettes are original simple geometry, not icon
        // overlays. They are composited beyond the mast and never over text.
        let silhouette=SCNMaterial();silhouette.lightingModel = .constant;silhouette.diffuse.contents=Self.c(0.11,0.15,0.21);silhouette.isDoubleSided=true
        for i in 0..<5 {
            let bird=SCNNode()
            for side in [-1.0,1.0] {
                let wingGeo=SCNGeometry(sources:[SCNGeometrySource(vertices:[Self.v(0,0,0),Self.v(side*0.48,0.15,0),Self.v(side*1.25,-0.17,0),Self.v(side*0.55,-0.09,0)])],elements:[SCNGeometryElement(indices:[UInt32(0),1,2,0,2,3],primitiveType:.triangles)])
                wingGeo.materials=[silhouette];bird.addChildNode(SCNNode(geometry:wingGeo))
            }
            bird.position=Self.v(Double(i)*2,Double(i%2)*0.7,0);skyActivity.addChildNode(bird);birds.append(bird)
        }
        let plane=SCNNode();aircraft=plane;skyActivity.addChildNode(plane)
        let body=SCNCapsule(capRadius:0.16,height:2.7);body.materials=[silhouette];let fuselage=SCNNode(geometry:body);fuselage.eulerAngles.z = -.pi/2;plane.addChildNode(fuselage)
        let wings=SCNGeometry(sources:[SCNGeometrySource(vertices:[Self.v(-0.45,0,0),Self.v(0.35,1.1,0),Self.v(0.66,1.1,0),Self.v(0.4,0,0),Self.v(0.35,-1.1,0),Self.v(0.66,-1.1,0)])],elements:[SCNGeometryElement(indices:[UInt32(0),1,2,0,2,3,0,4,5,0,5,3],primitiveType:.triangles)]);wings.materials=[silhouette];plane.addChildNode(SCNNode(geometry:wings))
        for (y,color) in [(1.1,Self.c(0.2,1,0.71)),(-1.1,Self.c(1,0.22,0.17)),(0,Self.c(1,0.93,0.77))] {
            let geo=SCNSphere(radius:0.10);geo.segmentCount=8;let m=SCNMaterial();m.lightingModel = .constant;m.diffuse.contents=color;geo.materials=[m]
            let n=SCNNode(geometry:geo);n.position=Self.v(0.4,y,0.08);plane.addChildNode(n);aircraftLights.append(n)
        }
        let trailImage=Self.makeImage(width:128,height:8) { g in
            let grad=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[Self.c(0.65,0.82,1,0).cgColor,Self.c(0.77,0.88,1,0.28).cgColor,Self.c(1,0.98,0.88,0.94).cgColor] as CFArray,locations:[0,0.8,1])!
            g.drawLinearGradient(grad,start:.zero,end:CGPoint(x:128,y:0),options:[])
        }
        let g=SCNPlane(width:12,height:0.24);let m=SCNMaterial();m.lightingModel = .constant;m.diffuse.contents=trailImage;m.blendMode = .alpha;m.writesToDepthBuffer=false;g.materials=[m]
        let star=SCNNode(geometry:g);star.eulerAngles.z = -.pi/7;skyActivity.addChildNode(star);meteor=star
    }
    private func displaySky(_ sky:NewYearSkyState,motion:Bool,celebrating:Bool,finalMinute:Bool) {
        let day=sky.daylight,night=1-day
        dayPlate?.opacity=CGFloat(day);dayPlate?.isHidden=day<0.001
        skyWarmPlate?.opacity=CGFloat(0.70*sky.warmth+0.26*sky.twilight)
        skyWarmPlate?.isHidden=(sky.warmth+sky.twilight)<0.001
        for (i,pair) in cloudLayers.enumerated() {
            let offset=sky.cloudOffset(layer:i,motion:motion)
            let transform=SCNMatrix4Mult(SCNMatrix4MakeScale(i == 0 ? 1.15 : 0.87,i == 0 ? 1.1 : 0.88,1),SCNMatrix4MakeTranslation(.init(offset),.init(0.09*Double(i)),0))
            pair.1.diffuse.contentsTransform=transform
            pair.0.opacity=CGFloat((i==0 ? 0.60 : 0.44)*(0.16+0.84*day));pair.1.multiply.contents=Self.c(CGFloat(0.52+0.45*day+0.02*sky.warmth),CGFloat(0.65+0.30*day-0.11*sky.warmth),CGFloat(0.83+0.15*day-0.26*sky.warmth))
        }
        ambient.color=Self.c(CGFloat(0.48+0.35*day+0.15*sky.warmth),CGFloat(0.59+0.29*day),CGFloat(0.88+0.08*day-0.21*sky.warmth))
        keyLight.color=Self.c(CGFloat(0.70+0.28*day),CGFloat(0.82+0.14*day-0.18*sky.warmth),CGFloat(1-0.28*sky.warmth))
        fillLight.intensity=CGFloat(650+370*sky.warmth);ambient.intensity=CGFloat(300+day*370);keyLight.intensity=CGFloat(1060+day*800)
        birds.forEach{$0.isHidden=true};aircraft?.isHidden=true;meteor?.isHidden=true
        // No fly-throughs compete with the final minute or celebration.
        guard motion,!celebrating,!finalMinute,let event=sky.event else{return}
        let p=event.progress, d=event.direction, x=d*(-62+124*p),y=72+event.altitude*45
        let alpha=CGFloat(min(1,p*10,(1-p)*10))
        switch event.type {
        case .birds:
            for (i,n) in birds.enumerated() {
                n.isHidden=false;n.opacity=alpha*0.76;n.position=Self.v(x+d*Double(i)*1.8,y+Double(i%3)*1.7+0.5*sin(p*25+Double(i)), -23.85)
                n.eulerAngles.z = .init(d*0.1*sin(p*6+Double(i)))
                for (j,wing) in n.childNodes.enumerated() { wing.eulerAngles.y = .init(sin(p*120+Double(i)*0.8)*(j==0 ? 0.7 : -0.7)) }
            }
        case .aircraft:
            aircraft?.isHidden=false;aircraft?.position=Self.v(x,y-10+p*6,-23.85);aircraft?.opacity=alpha*0.82;aircraft?.eulerAngles.z = .init(d*0.07);aircraft?.scale=Self.v(-d,1,1)
            for (i,n) in aircraftLights.enumerated(){n.opacity=CGFloat(i==2 ? 0.18+0.82*pow(max(0,sin(p*28*Double.pi)),12) : 0.45+0.55*night)}
        case .meteor:
            meteor?.isHidden=false;meteor?.position=Self.v(d*(-42+85*p),y+25-33*p,-23.85);meteor?.opacity=alpha*0.70;meteor?.eulerAngles.z = .init(-d*0.37);meteor?.scale=Self.v(d,1,1)
        }
    }

    private func buildCity() {
        let roof=Self.material(Self.c(0.16,0.19,0.24),metal:0.18,rough:0.67)
        let steel=Self.material(Self.c(0.25,0.29,0.33),metal:0.82,rough:0.35)
        let dark=Self.material(Self.c(0.025,0.035,0.055),metal:0.4)
        // Multiple streets/blocks, separated in Z, not a flat skyline.
        for layer in 0..<4 {
            for i in -7...7 where !(abs(i)<1 && layer<2) {
                let n=layer*50+i+18
                let width=14+Self.random(n)*26, depth=18+Self.random(n+16)*32
                let z = -Double(layer)*55-31-Self.random(n+19)*22
                let x=Double(i)*38+Self.random(n+30)*16
                let top = -35+Self.random(n+44)*100 + Double(layer)*10
                let height=top+116
                let (surface,windows)=Self.facade(n,width:Int(width),height:Int(height),warm:n%3==0)
                let m=Self.material(Self.c(0.15,0.18,0.24),metal:0.38,rough:0.43)
                m.diffuse.contents=surface;m.emission.contents=windows;m.emission.intensity=0.48
                let b=Self.box((width,height,depth),at:(x,top-height/2,z),material:m,bevel:0.20)
                world.addChildNode(b)
                world.addChildNode(Self.box((width+0.5,1.8,depth+0.5),at:(x,top+0.8,z),material:roof,bevel:0.14))
                world.addChildNode(Self.box((width*0.55,5,depth*0.5),at:(x+width*0.08,top+3,z),material:steel,bevel:0.18))
                if layer<2 && abs(i)>0 && abs(i)<5 {
                    for j in 0..<2 {
                        let sign=Self.material(Self.c(1,1,1),rough:0.35)
                        let texture=Self.billboardTexture(n+j);sign.diffuse.contents=texture;sign.emission.contents=texture;sign.emission.intensity=0.82
                        let bh=10+Self.random(n+j*7)*11,bw=width*0.91
                        world.addChildNode(Self.box((bw+0.55,bh+0.55,0.55),at:(x,top-12-Double(j)*23,z+depth/2+0.25),material:dark))
                        world.addChildNode(Self.box((bw,bh,0.4),at:(x,top-12-Double(j)*23,z+depth/2+0.57),material:sign,bevel:0.08))
                    }
                }
            }
        }
        // The narrow roof of the central tower, with glazing, stepped deck,
        // parapets and the high sign scaffold above the surrounding square.
        let (front,window)=Self.facade(173,width:36,height:96,warm:true)
        let glass=Self.material(Self.c(0.1,0.13,0.19),metal:0.46,rough:0.32)
        glass.diffuse.contents=front;glass.emission.contents=window;glass.emission.intensity=0.54
        world.addChildNode(Self.box((36,112,24),at:(0,-59,-5),material:glass,bevel:0.5))
        world.addChildNode(Self.box((39,1.5,28),at:(0,-2.5,-5),material:roof,bevel:0.12))
        world.addChildNode(Self.box((29,2.6,20),at:(0,-0.7,-5),material:dark,bevel:0.1))
        for side in [-1.0,1.0] {
            world.addChildNode(Self.box((0.45,3,28),at:(side*18.5,0,-5),material:steel,bevel:0.08))
            for k in 0..<5 {
                let x=side*(10.0+Double(k)*1.65)
                world.addChildNode(Self.box((0.22,2.6,0.24),at:(x,0.3,8.8),material:steel))
            }
            world.addChildNode(Self.rod(SIMD3(Float(side*10),1.6,8.8),SIMD3(Float(side*18.5),1.6,8.8),radius:0.10,material:steel))
        }
        // Street crowd far below: warm practical light and thousands of
        // distant silhouettes, represented as a single low-cost point mesh.
        var vertices:[SCNVector3]=[]
        for i in 0..<950 {
            let side = i%2 == 0 ? -1.0 : 1.0
            vertices.append(Self.v(side*(26+Self.random(i*3)*37),-35+Self.random(i*3+1)*6,-8+Self.random(i*3+2)*80))
        }
        let source=SCNGeometrySource(vertices:vertices);let indices=(0..<vertices.count).map(UInt32.init)
        let elem=SCNGeometryElement(indices:indices,primitiveType:.point);elem.pointSize=0.12;elem.minimumPointScreenSpaceRadius=0.7;elem.maximumPointScreenSpaceRadius=2.2
        let geo=SCNGeometry(sources:[source],elements:[elem]);geo.materials=[Self.material(Self.c(0.99,0.66,0.32),emission:Self.c(0.19,0.10,0.045))]
        world.addChildNode(SCNNode(geometry:geo))
    }

    private func buildTower() {
        let steel=Self.material(Self.c(0.43,0.48,0.54),metal:0.9,rough:0.24)
        let black=Self.material(Self.c(0.065,0.08,0.11),metal:0.75,rough:0.28)
        let chrome=Self.material(Self.c(0.74,0.78,0.82),metal:0.9,rough:0.19)
        let framework=SCNNode();world.addChildNode(framework)
        // A slender stainless mast, paired vertical guide rails and the
        // diagonal rooftop support structure; 90' travel along its centre.
        for x in [-0.78,0.78] {
            framework.addChildNode(Self.rod(SIMD3(Float(x),4,-0.7),SIMD3(Float(x),111,-0.7),radius:0.22,material:chrome))
        }
        for x in [-1.45,1.45] {
            for z in [-1.9,-0.65] {
                framework.addChildNode(Self.rod(SIMD3(Float(x),4,Float(z)),SIMD3(Float(x),110,Float(z)),radius:0.15,material:steel))
            }
        }
        for i in 0..<15 {
            let y=Float(4+i*7)
            for sign:Float in [-1,1] {
                let x=sign*1.45
                framework.addChildNode(Self.rod(SIMD3(x,y,-1.9),SIMD3(-x,y+7,-1.9),radius:0.085,material:steel))
                framework.addChildNode(Self.rod(SIMD3(x,y,-1.9),SIMD3(x,y+7,-0.65),radius:0.06,material:steel))
            }
            framework.addChildNode(Self.rod(SIMD3(-1.45,y,-1.9),SIMD3(1.45,y,-1.9),radius:0.09,material:steel))
        }
        for s:Float in [-1,1] {
            framework.addChildNode(Self.rod(SIMD3(s*10,0,-4.5),SIMD3(s*1.45,14,-1.9),radius:0.42,material:steel))
            framework.addChildNode(Self.rod(SIMD3(s*10,0,4.0),SIMD3(s*1.45,14,-0.65),radius:0.42,material:steel))
        }
        let deck=SCNCylinder(radius:8,height:0.8);deck.radialSegmentCount=72;deck.materials=[black]
        let base=SCNNode(geometry:deck);base.position=Self.v(0,3,0);world.addChildNode(base)
        let collar=SCNTorus(ringRadius:6.7,pipeRadius:0.16);collar.ringSegmentCount=80;collar.materials=[chrome]
        let ring=SCNNode(geometry:collar);ring.position=Self.v(0,3.55,0);world.addChildNode(ring)
        // Gold-tinted filament numerals on a metal mesh sign frame.
        yearSign.position=Self.v(0,1.6,7.8);world.addChildNode(yearSign)
        yearMaterial.lightingModel = .physicallyBased;yearMaterial.diffuse.contents=Self.c(0.12,0.14,0.17);yearMaterial.metalness.contents=0.45;yearMaterial.roughness.contents=0.33
        for side in [-1.0,1.0] {
            world.addChildNode(Self.rod(SIMD3(Float(side*13),0,7.7),SIMD3(Float(side*13),7.7,7.7),radius:0.16,material:steel))
        }
    }

    private func buildGlobe() {
        globe.position=Self.v(0,104,0);world.addChildNode(globe)
        let radius=6.25
        let shell=SCNSphere(radius:radius-0.06);shell.segmentCount=96
        shellMaterial.lightingModel = .physicallyBased
        shellMaterial.diffuse.contents=Self.c(0.23,0.30,0.40)
        shellMaterial.metalness.contents=0.52;shellMaterial.roughness.contents=0.24
        // The actual crystal apertures sit over an internally lit reflective
        // cage. A smooth spherical LED wash fills the dark gaps between pucks
        // while the physical circles retain individual facet highlights.
        shellWash=Self.makeImage(width:512,height:256) { g in
            let grad=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
                colors:[Self.c(0.43,0.70,0.92).cgColor,Self.c(0.90,0.92,0.89).cgColor,Self.c(0.66,0.82,0.97).cgColor,Self.c(0.86,0.69,0.48).cgColor,Self.c(0.43,0.70,0.92).cgColor] as CFArray,
                locations:[0,0.27,0.52,0.76,1])!
            g.drawLinearGradient(grad,start:CGPoint(x:0,y:120),end:CGPoint(x:512,y:130),options:[])
        }
        shell.materials=[shellMaterial]
        globe.addChildNode(SCNNode(geometry:shell))
        globeLight.type = .omni;globeLight.color=Self.c(0.78,0.88,1);globeLight.intensity=350
        globeLight.attenuationStartDistance=6;globeLight.attenuationEndDistance=34
        let internalLight=SCNNode();internalLight.light=globeLight;globe.addChildNode(internalLight)
        // Soft scattering around the real crystal mesh, not a painted ball.
        let halo=Self.makeImage(width:256,height:256) { g in
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[Self.c(0.64,0.82,1,0.03).cgColor,Self.c(0.63,0.81,1,0.19).cgColor,Self.c(0.43,0.65,1,0.04).cgColor,Self.c(0.43,0.65,1,0).cgColor] as CFArray,locations:[0,0.45,0.73,1])!
            let center=CGPoint(x:128,y:128);g.drawRadialGradient(gradient,startCenter:center,startRadius:0,endCenter:center,endRadius:128,options:[.drawsAfterEndLocation])
        }
        let haloGeometry=SCNPlane(width:26,height:26)
        let haloMaterial=SCNMaterial();haloMaterial.lightingModel = .constant;haloMaterial.diffuse.contents=halo
        haloMaterial.blendMode = .add;haloMaterial.writesToDepthBuffer=false
        haloGeometry.materials=[haloMaterial];glow.geometry=haloGeometry
        let billboard=SCNBillboardConstraint();billboard.freeAxes = .all;glow.constraints=[billboard]
        glow.position=Self.v(0,0,-1.3);globe.addChildNode(glow)
        // 5,280 distinct circular pucks, evenly distributed using a Fibonacci
        // sphere. Each is a small beveled radial crystal mesh, three sizes
        // proportional to 1.5", 3", 4". Shared eight materials keep draw count
        // low; we use original abstract radial facets, not a copied design.
        let count=5280, sides=10
        var vertices = Array(repeating:[SCNVector3](),count:8)
        var normals = Array(repeating:[SCNVector3](),count:8)
        var indices = Array(repeating:[UInt32](),count:8)
        func sv(_ a:SIMD3<Float>)->SCNVector3 { SCNVector3(a.x,a.y,a.z) }
        for i in 0..<count {
            let y=Float(1-2*(Double(i)+0.5)/Double(count))
            let phi=Float(Double(i)*Double.pi*(3-sqrt(5.0)))
            let rr=sqrt(max(0,1-y*y)),n=SIMD3<Float>(rr*cos(phi),y,rr*sin(phi))
            let up=abs(y)>0.93 ? SIMD3<Float>(1,0,0) : SIMD3<Float>(0,1,0)
            let u=simd_normalize(simd_cross(up,n)),v=simd_cross(n,u)
            let random=Self.random(i*17+12), r:Float = random<0.20 ? 0.0625 : random<0.70 ? 0.125 : 0.1667
            let shade=0.50+0.27*sin(Double(y)*2.6+atan2(Double(n.z),Double(n.x))*1.1)+0.12*Self.random(i*19)
            let group=max(0,min(7,Int(shade*8)))
            let center=n*Float(radius),start=UInt32(vertices[group].count)
            vertices[group].append(sv(center+n*0.085)); normals[group].append(sv(n))
            for j in 0..<sides {
                let a=Float(j)*2*Float.pi/Float(sides)
                let tang=u*cos(a)+v*sin(a)
                vertices[group].append(sv(center+tang*r*0.72+n*0.070));normals[group].append(sv(simd_normalize(n+tang*0.27)))
            }
            for j in 0..<sides {
                let a=Float(j)*2*Float.pi/Float(sides)
                let tang=u*cos(a)+v*sin(a)
                vertices[group].append(sv(center+tang*r+n*0.018));normals[group].append(sv(simd_normalize(n+tang*0.78)))
            }
            for j in 0..<sides {
                let a=start+1+UInt32(j),b=start+1+UInt32((j+1)%sides)
                let c=a+UInt32(sides),d=b+UInt32(sides)
                indices[group] += [start,a,b,a,c,b,b,c,d]
            }
        }
        for i in 0..<8 {
            let geo=SCNGeometry(sources:[SCNGeometrySource(vertices:vertices[i]),SCNGeometrySource(normals:normals[i])],
                                elements:[SCNGeometryElement(indices:indices[i],primitiveType:.triangles)])
            let m=ballMaterials[i];m.lightingModel = .physicallyBased
            m.diffuse.contents=Self.c(0.78,0.87,0.97);m.metalness.contents=0.38;m.roughness.contents=0.19
            m.specular.contents=Self.c(1,0.96,0.88);m.fresnelExponent=1.4
            m.isDoubleSided=true;geo.materials=[m];globe.addChildNode(SCNNode(geometry:geo))
        }
        let frame=Self.material(Self.c(0.58,0.62,0.68),metal:0.95,rough:0.23)
        for side in [-1.0,1.0] {
            let g=SCNTorus(ringRadius:1.2,pipeRadius:0.12);g.ringSegmentCount=40;g.materials=[frame]
            let n=SCNNode(geometry:g);n.position=Self.v(0,side*6.13,0);globe.addChildNode(n)
        }
    }

    private func buildCelebration() {
        let steel=Self.material(Self.c(0.23,0.28,0.34),metal:0.86,rough:0.32)
        let black=Self.material(Self.c(0.035,0.045,0.06),metal:0.5,rough:0.45)
        world.addChildNode(cannons)
        for side in [-1.0,1.0] {
            for index in 0..<3 {
                let x=side*(10+Double(index)*3.8),z=5.2-Double(index)*2.1
                cannons.addChildNode(Self.box((2.1,0.7,2.2),at:(x,-0.05,z),material:black,bevel:0.12))
                let tube=SCNCylinder(radius:0.45,height:2.8);tube.radialSegmentCount=24;tube.materials=[steel]
                let n=SCNNode(geometry:tube);n.position=Self.v(x,1.4,z);n.eulerAngles=Self.v(0,0,-side*0.48);cannons.addChildNode(n)
                let rim=SCNTorus(ringRadius:0.43,pipeRadius:0.06);rim.ringSegmentCount=24;rim.materials=[black]
                let m=SCNNode(geometry:rim);m.position=Self.v(x+side*0.62,2.63,z);m.eulerAngles=Self.v(0,0,-side*0.48);cannons.addChildNode(m)
            }
        }
        let palette=[Self.c(0.98,0.80,0.36),Self.c(0.96,0.93,0.82),Self.c(0.47,0.83,0.94),Self.c(0.86,0.31,0.40),Self.c(0.64,0.38,0.88)]
        for i in 0..<620 {
            let g=SCNPlane(width:0.36+Self.random(i+3)*0.44,height:0.52+Self.random(i+9)*0.65)
            let m=Self.material(palette[i%palette.count],metal:0.60,rough:0.36,emission:Self.c(0.05,0.04,0.02));m.isDoubleSided=true;g.materials=[m]
            let n=SCNNode(geometry:g);n.isHidden=true;world.addChildNode(n);confetti.append(n)
        }
        for i in 0..<192 {
            let g=SCNCylinder(radius:0.055+Self.random(i+9)*0.045,height:0.72);g.radialSegmentCount=6
            g.materials=[Self.material(Self.c(1,0.87,0.56),emission:Self.c(1,0.79,0.39))]
            let n=SCNNode(geometry:g);n.isHidden=true;world.addChildNode(n);sparkGroups.append(n)
        }
    }
    private func buildFireworks() {
        let texture=Self.makeImage(width:64,height:64) { g in
            let colors=[Self.c(1,1,1).cgColor,Self.c(1,1,1,0.95).cgColor,Self.c(1,1,1,0.34).cgColor,Self.c(1,1,1,0).cgColor]
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,locations:[0,0.19,0.59,1])!
            g.drawRadialGradient(gradient,startCenter:CGPoint(x:32,y:32),startRadius:0,endCenter:CGPoint(x:32,y:32),endRadius:32,options:[])
        }
        fireworksMaterial.lightingModel = .constant;fireworksMaterial.diffuse.contents=texture
        fireworksMaterial.blendMode = .add;fireworksMaterial.isDoubleSided=true;fireworksMaterial.writesToDepthBuffer=false
        fireworksMaterial.diffuse.minificationFilter = .linear;fireworksMaterial.diffuse.magnificationFilter = .linear;fireworksMaterial.diffuse.intensity=1.40
        fireworks.renderingOrder=10;fireworks.isHidden=true;world.addChildNode(fireworks)
    }

    /// One batched translucent 3D mesh per display frame. Each sprite is a
    /// soft luminous lens/ember rather than a line; its visible tail is sampled
    /// from the actual decelerating ballistic trajectory, so seeking is exact.
    private func displayFireworks(_ age:Double,motion:Bool,aspect:CGFloat) {
        guard motion,age>=0,age<NewYearState.celebrationDuration else {fireworks.isHidden=true;fireworks.geometry=nil;return}
        let cues=NewYearFireworkShow.active(at:age),fountain=NewYearFireworkShow.fountains(at:age)
        let horizontalFit=max(0.36,min(1,Double(aspect)/1.6))
        guard !cues.isEmpty || fountain>0 else{fireworks.isHidden=true;fireworks.geometry=nil;return}
        var vertices:[SCNVector3]=[],uvs:[CGPoint]=[],colors:[Float]=[],indices:[UInt32]=[]
        vertices.reserveCapacity(18000);uvs.reserveCapacity(18000);colors.reserveCapacity(72000);indices.reserveCapacity(27000)
        typealias RGB = (Float,Float,Float)
        let palettes:[(RGB, RGB)] = [((1,0.69,0.22),(1,0.92,0.66)),((1,0.29,0.36),(1,0.74,0.52)),((0.27,0.66,1),(0.72,0.94,1)),((0.69,0.35,1),(0.97,0.64,1)),((0.10,0.91,0.56),(0.73,1,0.59)),((1,0.43,0.18),(1,0.89,0.54))]
        func particle(_ x:Double,_ y:Double,_ z:Double,_ radius:Double,_ rgb:RGB,_ alpha:Double) {
            guard alpha>0.012,radius>0.03,vertices.count<24_000 else{return}
            let i=UInt32(vertices.count)
            vertices += [Self.v(x-radius,y-radius,z),Self.v(x+radius,y-radius,z),Self.v(x-radius,y+radius,z),Self.v(x+radius,y+radius,z)]
            uvs += [CGPoint(x:0,y:0),CGPoint(x:1,y:0),CGPoint(x:0,y:1),CGPoint(x:1,y:1)]
            let a=Float(min(1,alpha));for _ in 0..<4 { colors += [rgb.0,rgb.1,rgb.2,a] }
            indices += [i,i+1,i+2,i+1,i+3,i+2]
        }
        func streak(_ head:(Double,Double,Double),_ tail:(Double,Double,Double),width:Double,rgb:RGB,alpha:Double) {
            let dx=head.0-tail.0,dy=head.1-tail.1,len=hypot(dx,dy)
            guard alpha>0.015,len>0.02,vertices.count<24_000 else{return}
            let nx = -dy/len*width,ny=dx/len*width
            let i=UInt32(vertices.count)
            vertices += [Self.v(tail.0+nx,tail.1+ny,tail.2),Self.v(tail.0-nx,tail.1-ny,tail.2),Self.v(head.0+nx,head.1+ny,head.2),Self.v(head.0-nx,head.1-ny,head.2)]
            uvs += [CGPoint(x:0,y:0),CGPoint(x:1,y:0),CGPoint(x:0,y:1),CGPoint(x:1,y:1)]
            let a=Float(min(1,alpha));for _ in 0..<4 { colors += [rgb.0,rgb.1,rgb.2,a] }
            indices += [i,i+1,i+2,i+1,i+3,i+2]
        }
        func burstPosition(_ cue:NewYearFireworkShow.Cue,i:Int,count:Int,t:Double)->(Double,Double,Double) {
            let k=cue.seed+i*137,azimuth=Double(i)*2.399963229728653+Self.random(cue.seed)*6.28
            let u=2*(Double(i)+0.5)/Double(count)-1
            let ring=cue.style == .ring
            let spread:Double = ring ? 1 : sqrt(max(0,1-u*u))
            let dirX=cos(azimuth)*spread,dirY=sin(azimuth)*spread,dirZ=ring ? 0.20*sin(azimuth*2) : u
            let speed=(cue.style == .palm ? 16.0 : cue.style == .willow ? 19.0 : 23.0)+Self.random(k)*10
            let drag=cue.style == .willow ? 0.47 : 0.72
            let radius=speed*(1-exp(-drag*t))/drag
            let gravity=cue.style == .willow ? 2.5 : 1.85
            let drift=0.8*t+sin(t*1.7+Double(i))*0.14
            return((cue.x+dirX*radius+drift)*horizontalFit,cue.y+dirY*radius-gravity*t*t,cue.z+dirZ*radius*0.25)
        }
        var softLight=0.0
        for cue in cues {
            let ageFromLaunch=age-cue.launch, palette=palettes[cue.palette%palettes.count]
            if ageFromLaunch<cue.flight {
                // Lift charge has a physical rising tail. It disappears when
                // the shell detonates, rather than teleporting into a burst.
                for j in 0..<11 {
                    let p=max(0,(ageFromLaunch-Double(j)*0.035)/cue.flight)
                    let y=2.6+(cue.y-2.6)*(1-pow(1-p,1.45));let side=cue.x<0 ? -1.0:1.0
                    let x=side*15+(cue.x*horizontalFit-side*15)*p;let z=5+(cue.z-5)*p
                    particle(x,y,z,j==0 ? 0.90 : 0.43,palette.1,max(0.06,0.95-Double(j)*0.076))
                }
                continue
            }
            let t=age-cue.burst,fade=max(0,1-t/cue.life)
            let count=cue.style == .palm ? 42 : cue.style == .willow ? 58 : cue.style == .finale ? 82 : 72
            // The expanding hot gases and smoke scatter the colored light;
            // a restrained local halo gives the aerial bloom real presence.
            let cloudAlpha=0.11*min(1,t/0.30)*pow(fade,2)
            particle(cue.x*horizontalFit,cue.y-1.1*t*t,cue.z-0.6,7+6*t,palette.0,cloudAlpha)
            softLight=max(softLight, min(1,t/0.18)*pow(fade,2))
            for i in 0..<count {
                let jitter=Self.random(cue.seed+i*79),twinkle=0.75+0.25*sin(t*4+Double(i)*2.3)
                let color = i%4==0 ? palette.1:palette.0
                let trailCount=cue.style == .willow || cue.style == .palm ? 6:4
                for j in (0...trailCount).reversed() {
                    let lag=Double(j)*(cue.style == .willow ? 0.12 : 0.078)
                    let pt=t-lag;if pt<0 {continue}
                    let (x,y,z)=burstPosition(cue,i:i,count:count,t:pt)
                    let falloff=pow(fade,0.55)*(j==0 ? 0.99 : 0.68*pow(0.78,Double(j-1)))
                    let radius=(j==0 ? 0.79+0.44*jitter : 0.42+0.16*jitter)*(0.76+0.24*fade)
                    if j==0 {
                        particle(x,y,z,radius,color,falloff*twinkle)
                        particle(x,y,z,0.34+0.21*jitter,palette.1,falloff*0.99)
                    } else {
                        let next=burstPosition(cue,i:i,count:count,t:max(0,pt-(cue.style == .willow ? 0.155 : 0.115)))
                        streak((x,y,z),next,width:radius,rgb:color,alpha:falloff*twinkle)
                    }
                }
            }
        }
        // Six real rooftop positions feed sustained golden sparkling fountains,
        // first through the celebration and with a strong continuous final fan.
        if fountain>0.01 {
            for source in 0..<6 { for i in 0..<26 {
                let side=source<3 ? -1.0:1.0,k=source*331+i*37
                let duration=1.45+Self.random(k+4)*0.8
                let phase=(age+Self.random(k)*duration).truncatingRemainder(dividingBy:duration)
                let speed=19+Self.random(k+1)*18,drift=(Self.random(k+2)-0.5)*12+side*8
                for j in 0..<4 {
                    let t=phase-Double(j)*0.058;if t<0{continue}
                    let x=side*(10+Double(source%3)*3.8)+drift*t*horizontalFit
                    let y=2.6+speed*t-7.8*t*t,z=5.2-Double(source%3)*2.1+(Self.random(k+3)-0.5)*t*7
                    if y<1 {continue}
                    particle(x,y,z,j==0 ? 0.68:0.39,palettes[0].1,fountain*max(0,1-t/duration)*(j==0 ? 0.99:0.47))
                }
            }}
        }
        guard !vertices.isEmpty else{fireworks.isHidden=true;fireworks.geometry=nil;return}
        let colorData=colors.withUnsafeBytes { Data($0) }
        let colorSource=SCNGeometrySource(data:colorData,semantic:.color,vectorCount:vertices.count,usesFloatComponents:true,componentsPerVector:4,bytesPerComponent:MemoryLayout<Float>.size,dataOffset:0,dataStride:MemoryLayout<Float>.size*4)
        let geometry=SCNGeometry(sources:[SCNGeometrySource(vertices:vertices),SCNGeometrySource(textureCoordinates:uvs),colorSource],elements:[SCNGeometryElement(indices:indices,primitiveType:.triangles)])
        geometry.materials=[fireworksMaterial];fireworks.geometry=geometry;fireworks.isHidden=false
        // A small, smoothly decaying reflected rooftop light. No full-screen
        // flash or rapid exposure changes, even in the grand finale.
        fillLight.intensity += CGFloat(190*softLight+90*fountain)
    }

    private func setYear(_ year:Int) {
        guard currentYear != year else { return }
        currentYear=year
        yearSign.childNodes.forEach { $0.removeFromParentNode() }
        let text=SCNText(string:Local.digits(year,4),extrusionDepth:0.70)
        text.font=UIFont(name:"HelveticaNeue-Bold",size:10) ?? UIFont.systemFont(ofSize:10,weight:.heavy);text.flatness=0.18;text.chamferRadius=0.08;text.materials=Array(repeating:yearMaterial,count:5)
        let n=SCNNode(geometry:text);let bounds=n.boundingBox
        let w=max(1,bounds.max.x-bounds.min.x),h=max(1,bounds.max.y-bounds.min.y)
        let scale=min(25/w,6.4/h);n.scale=SCNVector3(scale,scale,scale)
        n.position=SCNVector3(-(bounds.min.x+bounds.max.x)*scale/2,-bounds.min.y*scale,0)
        yearSign.addChildNode(n)
    }
    func display(_ state:NewYearState, motion:Bool, aspect:CGFloat) {
        setYear(state.year)
        let drop=state.ballProgress, age=state.celebrationAge ?? -1
        let midnight=state.remaining<=0
        // The ball traverses the full 90 feet linearly. Camera framing alone
        // eases closer for the last seconds, never changes travel physics.
        globe.position=Self.v(0,104-90*drop,0)
        let night=1-state.sky.daylight
        displaySky(state.sky,motion:motion,celebrating:midnight,finalMinute:state.remaining<=60)
        glow.isHidden=midnight
        glow.opacity=CGFloat(0.25+0.75*night)
        let settle=max(0,min(1,(drop-0.10)/0.90))
        // Reduced Motion holds a wide, stationary view while counting,
        // then switches once to a readable stationary celebration composition.
        let track=motion ? settle*settle*(3-2*settle) : (midnight ? 1 : 0)
        let finaleWide = motion && midnight ? NewYearFireworkShow.pullback(at:age) : 0
        let distance = 182.0-86.0*track+78*finaleWide + (aspect<0.8 ? 17*(1-finaleWide) : 0)
        let targetY=(motion || midnight ? 61-38*drop : 61)+27*finaleWide
        // Camera and all label centers share world x=0. The city remains a
        // naturally asymmetric original plate, but the mast never wanders off-axis.
        camera.position=Self.v(0,targetY+8,distance)
        camera.look(at:Self.v(0,targetY,-3))
        // Quiet, continuous multi-colored LED wash, no strobe.
        let time=motion ? state.remaining : 18
        let palette=[Self.c(1,0.91,0.68),Self.c(0.94,0.95,1),Self.c(0.79,0.91,1),Self.c(0.68,0.84,1),
                     Self.c(0.84,0.92,1),Self.c(0.96,0.96,0.87),Self.c(1,0.91,0.69),Self.c(1,0.83,0.55)]
        shellMaterial.emission.contents=midnight ? Self.c(0,0,0) as Any : (shellWash.map { $0 as Any } ?? Self.c(0.78,0.89,1))
        shellMaterial.emission.intensity=midnight ? 0 : CGFloat(0.20+0.33*night)
        globeLight.intensity=midnight ? 0 : CGFloat(130+night*290)
        for (i,m) in ballMaterials.enumerated() {
            m.emission.contents=midnight ? Self.c(0,0,0) : palette[i]
            let pulse=0.84+0.16*sin(time*0.20+Double(i)*0.8)
            m.emission.intensity=midnight ? 0 : CGFloat(pulse*(0.40+0.57*night))
        }
        yearMaterial.lightingModel = midnight ? .constant : .physicallyBased
        yearMaterial.diffuse.contents=midnight ? Self.c(1,0.96,0.80) : Self.c(0.11,0.14,0.19)
        yearSign.opacity = midnight ? 1 : 0.32
        yearMaterial.emission.contents=midnight ? Self.c(1,0.93,0.70) : Self.c(0,0,0)
        yearMaterial.emission.intensity=midnight ? 2.1 : 0
        for (i,n) in confetti.enumerated() {
            let wave = i < 430 ? 0.0 : 2.3
            let t=age-wave-Self.random(i*11)*2.4,active=motion && t>=0 && t<8.8
            n.isHidden = !active
            if active {
                let side=i%2==0 ? -1.0:1.0
                let x=side*(12+Self.random(i*7)*7) + side*(4+Self.random(i*12)*9)*t + sin(t*1.4+Double(i))*2 + t*1.2
                let y=2.6+(13+Self.random(i+24)*28)*t-5.9*t*t + sin(t*2+Double(i))*0.7
                let z=4+Self.random(i+51)*4+(Self.random(i+79)-0.38)*t*10
                n.position=Self.v(x,y,z);n.eulerAngles=Self.v(Double(i)*0.7+t*2.2,Double(i)*0.4+t*3.1,t*1.2)
                n.opacity=CGFloat(max(0,min(1,(8.8-t)/1.2)))
            }
        }
        for (i,n) in sparkGroups.enumerated() {
            let burst=i/64, t=age-Double(burst)*0.65, active=motion && t>=0 && t<3.5
            n.isHidden = !active
            if active {
                let phase=Double(i%64)*Double.pi*2/64, speed=10+Self.random(i*5)*18,radius=speed*t
                let side=burst%2==0 ? -1.0:1.0
                n.position=Self.v(side*25+cos(phase)*radius,21+Double(burst)*5+sin(phase)*radius-2.9*t*t,-10+Self.random(i)*9)
                let velocity=SIMD3<Float>(Float(cos(phase)*speed),Float(sin(phase)*speed-5.8*t),0.1)
                n.simdOrientation=simd_quatf(from:SIMD3<Float>(0,1,0),to:simd_normalize(velocity))
                n.scale=Self.v(1,0.75+Self.random(i+3)*1.3,1)
                n.opacity=CGFloat(max(0,1-t/3.5))
            }
        }
        displayFireworks(age,motion:motion,aspect:aspect)
    }
}

struct NewYearCinematicSurface: UIViewRepresentable {
    #if os(macOS)
    typealias NSViewType = SCNView
    #endif
    let state:NewYearState
    let motion:Bool
    func makeCoordinator() -> NewYearCinematicStage { NewYearCinematicStage() }
    func makeUIView(context:Context) -> SCNView {
        let view=SCNView();let s=context.coordinator
        view.scene=s.scene;view.pointOfView=s.camera;view.allowsCameraControl=false
        view.antialiasingMode = .multisampling4X;view.preferredFramesPerSecond=30
        view.isPlaying=motion
        #if !os(macOS)
        view.isUserInteractionEnabled=false;view.accessibilityElementsHidden=true
        #endif
        s.display(state,motion:motion,aspect:16/9)
        return view
    }
    func updateUIView(_ view:SCNView,context:Context) {
        let s=context.coordinator
        let size=view.bounds.size
        s.display(state,motion:motion,aspect:size.height>0 ? size.width/size.height : 16/9)
        view.isPlaying=motion
        if !motion {view.setNeedsDisplay()}
    }
    static func dismantleUIView(_ view:SCNView,coordinator:NewYearCinematicStage) {view.isPlaying=false;view.scene=nil}
}
