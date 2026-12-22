#!/usr/bin/env swift
// Run from the project root with swift Tools/TVArt.swift.
import AppKit
let catalog = "Sources/TV.xcassets"
let brand = catalog + "/App Icon & Top Shelf Image.brandassets"
func metadata(_ path:String, _ key:String = "images", _ values:[[String:String]] = []) throws {
    try FileManager.default.createDirectory(atPath:path,withIntermediateDirectories:true)
    var json:[String:Any] = ["info":["author":"xcode","version":1]]
    if !values.isEmpty { json[key] = values }
    try JSONSerialization.data(withJSONObject:json,options:[.prettyPrinted,.sortedKeys]).write(to:URL(fileURLWithPath:path+"/Contents.json"))
}
let space = CGColorSpace(name:CGColorSpace.sRGB)!
func color(_ n:Int) -> CGColor {
    CGColor(colorSpace:space,components:[CGFloat(n>>16)/255,CGFloat(n>>8&255)/255,CGFloat(n&255)/255,1])!
}
typealias P = CGPoint
let pi = CGFloat.pi
func render(_ file:String, _ width:Int, _ height:Int, _ layer:String) throws {
    let opaque = ["Sky","Shelf"].contains(layer)
    let c = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(height)/720
    c.translateBy(x:CGFloat(width)/2,y:CGFloat(height)/2)
    c.scaleBy(x:scale,y:-scale)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    func gradient(_ colors:[Int])->CGGradient { CGGradient(colorsSpace:space,colors:colors.map(color) as CFArray,locations:nil)! }
    func wash(_ colors:[Int],_ a:CGFloat,_ b:CGFloat) {
        c.drawLinearGradient(gradient(colors),start:P(x:0,y:a),end:P(x:0,y:b),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func oval(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ h:CGFloat,_ colors:Int...) {
        let rect = CGRect(x:x-r,y:y-h,width:2*r,height:2*h)
        if colors.count == 1 { c.setFillColor(color(colors[0])); c.fillEllipse(in:rect); return }
        c.saveGState(); c.addEllipse(in:rect); c.clip(); wash(colors,y-h,y+h); c.restoreGState()
    }
    func stroke(_ path:CGPath,_ w:CGFloat,_ ink:Int) {
        c.addPath(path); c.setStrokeColor(color(ink)); c.setLineWidth(w); c.strokePath()
    }
    func line(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ w:CGFloat,_ ink:Int) {
        let p = CGMutablePath(); p.move(to:P(x:x,y:y)); p.addLine(to:P(x:a,y:b)); stroke(p,w,ink)
    }
    func star(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ ink:Int,_ tilt:CGFloat = 0) {
        let p = CGMutablePath()
        for i in 0..<10 {
            let a = CGFloat(i)*pi/5 - pi/2 + tilt
            let d = r * (i%2 == 0 ? 1 : 0.54)
            let q = P(x:x+d*cos(a),y:y+d*sin(a))
            if i == 0 { p.move(to:q) } else { p.addLine(to:q) }
        }
        p.closeSubpath(); stroke(p,r*0.18,ink); c.addPath(p); c.setFillColor(color(ink)); c.fillPath()
    }
    let navy = 0x202052
    if opaque {
        c.drawRadialGradient(gradient([0x51dded,0x2973db,0x382781,0x171545]),startCenter:P(x:0,y:180),startRadius:0,endCenter:P(x:0,y:180),endRadius:layer == "Shelf" ? 1020:820,options:.drawsAfterEndLocation)
        for i in 0..<110 {
            let x = CGFloat(i*797%2320-1160), y = CGFloat(i*i*31%720-360)
            let r = CGFloat(i%4+1)
            oval(x,y,r,r,0xbbfaff)
        }
        if layer == "Shelf" {
            for side:CGFloat in [-1,1] {
                c.saveGState(); c.scaleBy(x:side,y:1)
                for i in 0..<8 {
                    let x = CGFloat(i*175+80)
                    oval(x,415,230,CGFloat(190+(i*61+(side>0 ? 38:0))%147),0x6763c9,0x323592)
                }
                func rail(_ x:CGFloat)->CGFloat { 57 + 146*cos((x-300)/125 + side*0.53) }
                let track = CGMutablePath()
                for x:CGFloat in stride(from:0,through:1200,by:4) {
                    let q = P(x:x,y:rail(x))
                    if x == 0 { track.move(to:q) } else { track.addLine(to:q) }
                    if Int(x)%80 == 0 {
                        line(x,q.y,x,400,15,navy)
                        line(x,q.y+30,x+80,q.y+190,9,navy)
                    }
                }
                stroke(track,38,navy); stroke(track,22,0xff624a); stroke(track,5,0xffda73)
                for i in 0..<30 {
                    let x = CGFloat(i*40)
                    oval(x,rail(x),5,5,0xfff5af)
                }
                for i in 0..<11 {
                    oval(CGFloat(i*120),418,175,CGFloat(95+i*43%95),0x24469a,0x151543)
                }
                star(728,-202,32,0xffcd51,0.3); star(946,-60,15,0x93fff2)
                c.restoreGState()
            }
        }
    }
    if layer == "Shelf" { c.scaleBy(x:0.89,y:0.89) }
    if ["Shelf","Timer"].contains(layer) {
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:-16),blur:23*scale,color:color(0x1d1553).copy(alpha:0.45))
        line(0,-192,0,-242,60,navy)
        line(-40,-251,40,-251,55,navy)
        line(142,-130,179,-177,48,navy)
        oval(0,29,231,231,navy)
        c.restoreGState()
        line(-40,-254,40,-254,36,0xff9d2e); line(-37,-262,37,-262,10,0xffea89)
        line(162,-194,195,-161,39,navy); line(162,-194,195,-161,21,0x55f3db)
        oval(0,28,221,221,0xffec76,0xff9e21,0xff5743)
        oval(0,21,213,213,0xfffbab,0xffcd37,0xff9723)
        oval(0,25,184,184,0xba512c,0xffed85)
        oval(0,28,176,176,0xfffef0,0xfff0cc)
        func arc(_ start:CGFloat,_ end:CGFloat,_ ink:Int) {
            let path = CGMutablePath()
            path.addArc(center:P(x:0,y:28),radius:147,startAngle:start*pi,endAngle:end*pi,clockwise:false)
            stroke(path,27,ink)
        }
        arc(-0.5,1.5,0xffdbac); arc(-0.5,0.97,0x07bfb8)
        star(0,-119,28,navy,0.1)
        for x:CGFloat in [-1,1] {
            oval(x*60,21,18,28,navy); oval(x*60-5,11,6,7,0xffffff)
            oval(x*88,57,21,12,0xff9184)
        }
        let smile = CGMutablePath()
        smile.move(to:P(x:-34,y:59)); smile.addCurve(to:P(x:34,y:59),control1:P(x:-21,y:96),control2:P(x:21,y:96))
        stroke(smile,15,navy)
    }
    if ["Shelf","Sparks"].contains(layer) {
        star(-332,-113,53,0xffcd43,-0.31); star(337,89,46,0xffe16a,0.28)
        star(-286,156,22,0xfff7d9,0.2); star(295,-144,20,0xfaffff)
        line(371,-64,409,-88,22,0xff7d7d); line(-396,73,-362,90,20,0x4af1d1)
        oval(-243,-208,13,13,0xff8e85); oval(268,187,12,12,0x67ffe2)
    }
    let rep = NSBitmapImageRep(cgImage:c.makeImage()!)
    if opaque { rep.hasAlpha = false }
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
}
try metadata(catalog)
var entries = [[String:String]]()
for (name,w,h,role) in [("Timer",400,240,"primary-app-icon"),("Large",1280,768,"primary-app-icon"),("Panorama",1920,720,"top-shelf-image"),("Wide",2320,720,"top-shelf-image-wide")] {
    let icon = role == "primary-app-icon"
    let dir = name + (icon ? ".imagestack":".imageset")
    let root = brand+"/"+dir
    entries.append(["filename":dir,"idiom":"tv","role":role,"size":"\(w)x\(h)"])
    let layers = icon ? ["Sparks","Timer","Sky"]:["Shelf"]
    if icon { try metadata(root,"layers",layers.map { ["filename":$0+".imagestacklayer"] }) }
    for layer in layers {
        var path = root
        if icon {
            path += "/"+layer+".imagestacklayer"
            try metadata(path,"images",[["filename":"Content.imageset","idiom":"tv"]])
            path += "/Content.imageset"
        }
        let scales = w == 1280 ? [1]:[1,2]
        try metadata(path,"images",scales.map { ["filename":"art@\($0)x.png","idiom":"tv","scale":"\($0)x"] })
        for n in scales { try autoreleasepool { try render(path+"/art@\(n)x.png",w*n,h*n,layer) } }
    }
}
try metadata(brand,"assets",entries)
