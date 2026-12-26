#if os(macOS)
import AppKit
#else
import UIKit
#endif

// Original 16-texel material library. These small, repeatable patterns are
// shared by scenery, the in-hand block, inventory and break fragments.
enum WebSlingMaterials {
    // Oak, spruce, birch, jungle, acacia, dark oak, mangrove and cherry.
    private static let lumber = [0xc79253,0x95643a,0xe2c791,0xae704a,0xd37a40,0x684331,0x9b5141,0xe3b0a0]
    private static let bark = [0x745238,0x533b2a,0xe4dccb,0x665135,0x675c53,0x47322d,0x593f37,0x613644]
    private static let canopy = [0x43752b,0x29533a,0x69a240,0x47892a,0x839640,0x345f27,0x487040,0xd08b99]
    private static let tiles: [Int: UIImage] = {
        var result = [Int: UIImage]()
        for id in [1,2,3,5,6,7,9,10,22,24,47,48,49,50,51,52,67,71,84,86,90,91,
                   93,94,150,154,193,194,238,335,357] + Array(100...135) {
            var pixels = [UInt8]()
            for y in 0..<16 {
                for x in 0..<16 {
                    let (rgb,alpha) = surface(id,x,y)
                    for shift in [16,8,0] {
                        pixels.append(UInt8(((rgb >> shift) & 255)*alpha/255))
                    }
                    pixels.append(UInt8(alpha))
                }
            }
            guard let provider = CGDataProvider(data: Data(pixels) as CFData),
                  let cg = CGImage(width:16,height:16,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:64,
                                   space:CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),
                                   provider:provider, decode:nil, shouldInterpolate:false,intent:.defaultIntent)
            else { continue }
            result[id] = UIImage(cgImage:cg)
        }
        return result
    }()

    static func texture(_ id: Int) -> UIImage? { tiles[id] }

    private static func surface(_ tile: Int,_ x: Int,_ y: Int) -> (Int,Int) {
        func noise(_ a:Int,_ b:Int,_ salt:Int = 0) -> Int {
            var seed = UInt32(truncatingIfNeeded:a &* 3593 &+ b &* 19391 &+ salt &* 7919)
            seed = (seed ^ (seed >> 16)) &* 0x7feb352d
            seed = (seed ^ (seed >> 15)) &* 0x846ca68b
            return Int((seed ^ (seed >> 16)) & 255)
        }
        func shade(_ rgb:Int,_ delta:Int) -> (Int,Int) {
            func channel(_ shift:Int) -> Int { min(255,max(0,((rgb >> shift)&255)+delta)) << shift }
            return (channel(16) | channel(8) | channel(0),255)
        }
        let grain = noise(x,y,tile)/16-8
        let patch = noise((x+y%2)/3,y/2,tile)/10-13
        let rim = min(x,15-x,y,15-y)
        if tile == 1 || (tile == 47 && y<=2+noise(x,0,63)%3) {
            let tuft = noise(x/2,(y+x%2)/2,1)
            return shade(tuft>213 ? 0x94bd54 : (tuft<49 ? 0x609239 : 0x79aa46),grain)
        }
        // Each variant has a plank, a trunk, cut end and leaf tile. The
        // eight stripped logs follow that sequence as one contiguous set.
        if (100...135).contains(tile) {
            let species = tile >= 128 ? tile-128 : 1+(tile-100)/4
            let wood = lumber[species]
            let type = tile >= 128 ? 4 : tile%4
            switch type {
            case 0:
                let joint = (x+(y/4)*7)%16
                if y%4==3 || joint==0 { return shade(wood,grain-43) }
                return shade(wood,grain+noise(x/5,y)/13-10+(y%4==0 ? 13 : -2))
            case 1:
                if species == 2 && noise(x/4,y,67)%12==0 { return shade(0x54463e,grain) }
                let flute = noise(x,0,tile)/5-25
                return shade(bark[species],flute+grain+(noise(x,y/4,tile)%6==0 ? -28 : 0))
            case 2:
                let r = max(abs(x-7),abs(y-8))
                if rim==0 { return shade(bark[species],grain) }
                return shade(wood,grain+(r%3==1 ? -29 : 6))
            case 3:
                let leaf = noise((x+y%2)/2,(y+x%3)/3,tile)
                return shade(canopy[species],grain+(leaf<56 ? -30 : (leaf>178 ? 29 : 0)))
            default:
                let streak = noise(x,0,tile)/11-11
                return shade(wood,grain+streak+noise(x,y/6)/16-8)
            }
        }
        switch tile {
        case 154:
            let rib = (x+1)%4
            let thorn = (y+(x/4)*5)%8
            if rib==1 && thorn==0 { return shade(0xd3d887,grain) }
            if rib==1 && thorn==1 { return shade(0x37572b,grain) }
            let stalk = [0x3f732b,0x649633,0x569037,0x4d8132]
            return shade(stalk[rib],grain+patch/2)
        case 357:
            let dx = abs(2*x-15), dz = abs(2*y-15)
            let r = max(dx,dz)+min(dx,dz)/3
            if r<5 { return shade(0xdce29a,grain) }
            if rim==0 || r>15 { return shade(0x417329,grain) }
            if dx==dz || min(dx,dz)==1 { return shade(0x709739,grain) }
            return shade(r<11 ? 0xb0cb61 : 0x89b347,grain)

        case 2,47:
            if noise(x,y,2)%17==0 { return shade(0xa2876b,grain) }
            return shade(noise(x,y/2,2)>174 ? 0x735038 : 0x946445,patch+grain)
        case 3,93,94:
            let base = tile==3 ? 0x858487 : (tile==93 ? 0xe2ded6 : 0x494858)
            let strata = tile==94 ? noise(x,y/6) : noise((x+y/4)%16/4,y/2)
            return shade(base,grain+strata/10-13)
        case 5,22:
            let dark = tile==5
            let groove = noise(x,0,5)/6-21
            let nick = noise(x,y/5,18)%7==0
            let base = dark ? 0x745238 : 0x926539
            return shade(base,grain+groove+(nick ? -22 : 0)+(dark ? groove/2 : 0))
        case 48,67:
            let ring = max(abs(x-7),abs(y-8))
            if rim==0 { return shade(0x64432d,grain) }
            return shade(ring%3==1 ? 0x98673e : 0xc7985c,grain+patch/2)
        case 6,49,50,193,194:
            let wood = tile==193 ? 0x348182 : (tile==194 ? 0x893e5f : 0xc79253)
            let join = (x + (y/4)*7)%16
            if (tile==49 || tile==50) && rim<2 { return shade(0x633e29,grain) }
            if join==0 || y%4==3 { return shade(wood,grain-46) }
            let streak = noise(x/4,y,12)/10-13
            return shade(wood,streak+grain/2+(y%4==0 ? 16 : -2))
        case 7,335:
            if rim==0 { return (0xc7e2e8,193) }
            let stripe = x+y
            if (stripe==7 && x>1 && x<6) || (stripe==10 && x>2 && x<5)
                || (stripe==23 && x<14 && x>9) { return (0xf3feff,149) }
            return (0x90e4fd,23)
        case 9:
            let foliage = noise((x+y%2)/2,(y+x%3)/3,31)
            return shade(foliage>175 ? 0x638e39 : (foliage<55 ? 0x2a581f : 0x43752b),grain*2)
        case 10,84,150:
            let base = tile==150 ? 0xe8f4fe : (tile==10 ? 0xf1d392 : 0xc56431)
            return shade(base,(patch+grain)/(tile==150 ? 3 : 2))
        case 24,51,52,238:
            let seam = (x+y)%8==0 || (16+x-y)%8==0
            let quilt = tile==238 ? 0xe8e1cf : (tile==24 ? 0xe15142 : 0xab3835)
            return shade(quilt,grain/2+(seam ? -14 : 0))
        default:
            let h = tile==71 ? 8 : 4
            let w = tile==86 || tile==91 ? 8 : 16
            let column = x+(y/h)*(w/2)
            let base = tile==86 ? 0xb85d42 : (tile==71 ? 0x929092 : (tile==91 ? 0x3d414f : 0x535666))
            if column%w==0 || y%h==h-1 {
                return tile==86 ? shade(0xd7ba99,grain) : shade(base,grain-39)
            }
            let edge = y%h==0 || column%w==1 ? 15 : -3
            return shade(base,edge+noise(column/w,y/h,tile)/12-10+grain)
        }
    }
}
