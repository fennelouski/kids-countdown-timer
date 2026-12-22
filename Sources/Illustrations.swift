import SwiftUI

// All distances are in the 1200 × 675 painting. Objects use local coordinates
// so a sail, petal or fin can move independently of its parent.
private func paint(_ rgb: Int, _ alpha: Double = 1) -> Color {
    Color(red: Double(rgb >> 16)/255, green: Double((rgb >> 8) & 255)/255,
          blue: Double(rgb & 255)/255, opacity: alpha)
}

private func grain(_ i: Int) -> Double { Double(WorldScene.noise(i)) }
private func cycle(_ t: Double) -> Double { t - floor(t) }

private extension GraphicsContext {
    func placed(_ x: Double, _ y: Double, _ size: Double = 1, _ angle: Double = 0) -> Self {
        var g = self
        g.translateBy(x:x,y:y)
        g.scaleBy(x:size,y:size)
        g.rotate(by:.radians(angle))
        return g
    }

    func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ color: Color) {
        fill(Path(ellipseIn:CGRect(x:x-rx,y:y-ry,width:2*rx,height:2*ry)),with:.color(color))
    }

    func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ color: Color, _ r: Double = 0) {
        fill(Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r),with:.color(color))
    }

    func wash(_ path: Path, _ colors: [Color], _ x: Double, _ y: Double, _ u: Double, _ v: Double) {
        fill(path,with:.linearGradient(Gradient(colors:colors),startPoint:CGPoint(x:x,y:y),endPoint:CGPoint(x:u,y:v)))
    }

    func ground(_ top: Double, _ bottom: Double, _ colors: [Int]) {
        wash(Path(CGRect(x:0,y:top,width:1200,height:bottom-top)),colors.map { paint($0) },0,top,0,bottom)
    }

    func leaf(_ length: Double, _ width: Double, _ colors: [Color]) {
        var path = Path()
        path.move(to:.zero)
        path.addCurve(to:CGPoint(x:0,y:-length),control1:CGPoint(x:-width,y:-length*0.19),
                      control2:CGPoint(x:-width*0.5,y:-length*0.72))
        path.addCurve(to:.zero,control1:CGPoint(x:width*0.5,y:-length*0.72),
                      control2:CGPoint(x:width,y:-length*0.19))
        wash(path,colors,0,0,0,-length)
    }
}

extension GraphicsContext {
    mutating func illustration(_ plate: BehindClockPlate, _ t: Double, fallAge: Double? = nil) {
        if plate == .coralGarden || plate == .jellyfishDrift {
            reef(t, jelly: plate == .jellyfishDrift, fallAge:fallAge)
            return
        }
        let day = plate == .windmillHills || plate == .paperFleet || plate == .balloonValley
        let pond = plate == .lotusPond
        let gold = plate == .skyLanterns
        let horizon = 442.0
        let moonX: Double = [.paperFleet,.midnightExpress].contains(plate) ? 198 : plate == .windmillHills ? 843 : 989
        let moonY = 151 + 12*sin(t/95)
        let colors: [Int]
        switch plate {
        case .balloonValley: colors = [0x233569,0xb16a83,0xffb879,0xffe4ab]
        case .windmillHills: colors = [0x235683,0x68b4bc,0xffda89,0xffbe76]
        case .paperFleet: colors = [0x183660,0x528bb0,0xf5b69a,0xffddad]
        case .fireflyMeadow, .lotusPond: colors = [0x091b3f,0x214766,0x438789,0xffb994]
        case .skyLanterns: colors = [0x140f3b,0x472456,0xbe5966,0xffad82]
        default: colors = [0x090e2c,0x242251,0x624876,0xe89487]
        }
        ground(0,675,colors)
        if !day {
            for i in 0..<148 {
                let parent = self
                defer { self = parent }
                fall(fallAge, 72 + i)
                let x = grain(i)*1200, y = 362*grain(i+201)
                let r = 0.48+grain(i+504)*1.02
                let light = (0.65+0.24*sin(t*0.83+Double(i)))*(1-y/460)
                dot(x,y,r,.white.opacity(light))
                if i%19 == 0 { glow(&self,at:CGPoint(x:x,y:y),radius:9,color:.white.opacity(light*0.37)) }
            }
        }
        if !gold {
            let tint = pond ? paint(0xffadb8) : plate == .starObservatory ? paint(0x92efff) : honey
            let sky = self
            defer { self = sky }
            fall(fallAge, 14)
            moonDisc(moonX,moonY,day ? 58 : 52,tint)
        }
        if day || plate == .beaconBay {
            for i in 0..<12 {
                let parent = self
                defer { self = parent }
                fall(fallAge, 85 + i)
                let k = Double(i)
                let x = 1680*cycle(t/(205+k*20)+grain(i+28))-240
                let y = 46+grain(50+i)*216
                let g = placed(x,y,0.54+grain(32+i))
                for j in 0..<6 {
                    let u = Double(j)
                    let radius = 7+19*grain(90+i*6+j)
                    g.oval((u-3)*26,5-radius*0.3,34+radius,radius*0.48,paint(0xffdcc4,0.045))
                }
                g.oval(0,6,131,2,paint(0xffdfb3,0.18))
            }
        }
        if plate == .starObservatory { meteor(t,period:19, fallAge:fallAge) }
        if plate == .windmillHills { birds(t+7,period:83,height:112, fallAge:fallAge) }
        for i in 0..<4 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 100 + i)
            let k = Double(i)
            var ridge = [(0.0,675.0)]
            let water = [.beaconBay,.paperFleet,.lotusPond,.skyLanterns].contains(plate)
            for n in 0...120 {
                let x = Double(n)*10
                let h = 337+36*k+35*sin(x/151+2*k)+20*cos(x/61-k)
                let gap = water ? 131*sin(x/1200 * .pi) : 0
                ridge.append((x,h+gap+grain(n+160*i)*6))
            }
            ridge.append((1200,675))
            let color = day ? paint(0x142b4a) : paint(0x0a1230)
            fill(polygon(ridge),with:.color(color.opacity(0.25+k*0.13)))
        }
        switch plate {
        case .balloonValley: balloons(t, fallAge:fallAge)
        case .windmillHills: hillside(t, mill:true, fallAge:fallAge)
        case .fireflyMeadow: hillside(t, mill:false, fallAge:fallAge); fireflyLights(t, fallAge:fallAge)
        case .midnightExpress: railway(t, fallAge:fallAge)
        case .starObservatory: telescope(t, fallAge:fallAge)
        case .beaconBay, .paperFleet, .lotusPond, .skyLanterns:
            sea(t, horizon, moonX, plate)
            if pond { lotus(t, fallAge:fallAge) }
            else if gold { lanterns(t, fallAge:fallAge) }
            else if plate == .beaconBay { fall(fallAge, 12); lighthouse(t) }
            else { boats(t, fallAge:fallAge) }
        default: break
        }
    }

    mutating func moonDisc(_ x: Double, _ y: Double, _ r: Double, _ color: Color) {
        let p = CGPoint(x:x,y:y)
        glow(&self,at:p,radius:r*4.7,color:color.opacity(0.39))
        glow(&self,at:p,radius:r*1.6,color:color.opacity(0.48))
        let disc = Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
        wash(disc,[.white.opacity(0.93),color],x-r,y-r,x+r*0.3,y+r)
        for i in 0..<16 {
            let a = Double(i)*2.39, d = grain(i+198)*r*0.8
            dot(x+sin(a)*d,y+cos(a)*d,r*(0.03+0.13*grain(i)),ink.opacity(0.045))
        }
    }

    mutating func meteor(_ t: Double, period: Double, fallAge: Double? = nil) {
        for i in 0..<3 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 143 + i)
            let k = Double(i)
            let age = t.truncatingRemainder(dividingBy:period)-k*1.29
            guard age >= 0, age < 1.95 else { continue }
            let a = age/1.95
            let x = 1080-222*k-(507-54*k)*a, y = 24+63*k+172*a
            let light = sin(a * .pi)
            let length = 123*light
            let g = placed(x,y,1,-atan2(172,507-54*k))
            let trail = polygon([(0,-1.8),(length,0),(0,1.8)])
            g.wash(trail,[.white.opacity(light),.cyan.opacity(0)],0,0,length,0)
            glow(&self,at:CGPoint(x:x,y:y),radius:19,color:.cyan.opacity(light*0.64))
            dot(x,y,2.6,.white.opacity(light))
        }
    }

    mutating func fireflyLights(_ t: Double, fallAge: Double? = nil) {
        for i in 0..<48 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 160 + i)
            let k = Double(i), depth = grain(i+201)
            let a = t*(0.23+0.23*depth)+k*1.9
            let x = 40+1120*grain(i+402)+31*cos(a)+12*sin(2.8*a)
            let y = 366+265*depth+31*sin(a*0.84)+8*cos(2.1*a)
            let light = pow(max(0,0.5+0.5*sin(t*(0.9+grain(i))+k*3.7)),3)
            let r = 1.1+2.3*depth
            glow(&self,at:CGPoint(x:x,y:y),radius:r*9,color:paint(0xe1ff65,0.51*light))
            oval(x,y,r,r*0.81,paint(0xfff5ad,0.14+0.86*light))
            if depth > 0.72 {
                let w = 2+1.7*sin(t*18+k)
                oval(x-w*0.8,y-3,w,1.4,.white.opacity(0.38*light))
                oval(x+w*0.8,y-3,w,1.4,.white.opacity(0.38*light))
            }
        }
    }
}

private extension GraphicsContext {
    mutating func reef(_ t: Double, jelly: Bool, fallAge: Double? = nil) {
        ground(0,675,jelly ? [0x284a85,0x28275d,0x101539,0x050b21] : [0x1bafb5,0x096385,0x09345f,0x081936])
        for i in 0..<13 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 181 + i)
            let k = Double(i), x = grain(i+28)*1550
            let bend = 35*cos(t/7+k)
            let w = 18+grain(i+59)*72
            let beam = polygon([(x,0),(x+w,0),(x-213+bend,566),(x-345+bend,566)])
            wash(beam,[.cyan.opacity(0.09),.clear],x,0,x-265,520)
        }
        for i in 0..<88 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 188 + i)
            let k = Double(i)
            let x = 1200*grain(i+7)+12*sin(t/4+k)
            let y = 690-710*cycle(t/(26+grain(i)*75)+grain(i+19))
            let r = 0.7+grain(297+i)*2
            oval(x,y,r,r,paint(0xacfaff,0.16+0.12*sin(k+t)))
        }
        for i in 0..<3 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 195 + i)
            let k = Double(i)
            var reef = [(0.0,675.0)]
            for j in 0...60 {
                let x = Double(j)*20
                reef.append((x,441+80*k+51*sin(x/112+k*3.3)+17*grain(j+i*70)))
            }
            reef.append((1200,675))
            fill(polygon(reef),with:.color(paint(0x060d29,0.24+0.19*k)))
        }
        for i in 0..<24 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 205 + i)
            let k = Double(i), r = 1.8+6.6*grain(i+29)
            let x = (i%2 == 0 ? 145.0 : 1040.0)+96*sin(k*7)+16*sin(t*0.9+k)
            let y = 708-750*cycle(t/(19+k)+grain(i+108))
            let bubble = Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
            stroke(bubble,with:.color(.cyan.opacity(0.31)),lineWidth:0.92)
            dot(x-r*0.38,y-r*0.51,r*0.23,.white.opacity(0.77))
        }
        if jelly {
            for i in 0..<7 {
                let parent = self
                defer { self = parent }
                fall(fallAge, 214 + i)
                let k = Double(i), left = i%2 == 0
                let pulse = t*(1.9+0.39*grain(i))+2.3*k
                let scale = [1.12,0.85,0.42,0.52,0.32,0.31,0.25][i]
                let x = (left ? 153.0 : 1047.0) + 111*sin(k*3.7+t/11)+17*sin(pulse*0.47)
                let y = 930-1150*cycle(0.61-k*0.31+(t-0.34*sin(pulse))/(78+k*9))
                var g = placed(x,y,scale,0.15*sin(t/5+k))
                g.medusa(t,pulse,i%3 == 1)
            }
        } else {
            for i in 0..<18 {
                let parent = self
                defer { self = parent }
                fall(fallAge, 224 + i)
                let k = Double(i), near = i < 8
                let j = Double(near ? i : i-8)
                let age = t-j*2.46
                let along = 1880*cycle(age/(near ? 64 : 86)+(near ? 0.36 : 0.29))-290
                let x = near ? along : 1200-along
                let y = (near ? 307.0 : 142.0)+45*sin(age/4)+74*cos(k*2.45)+9*sin(t+k)
                let angle = 0.24*cos(age/4)+0.13*cos(t+k)
                var g = placed(x,y,(near ? 1.04 : 0.68)*(0.79+grain(i)*0.52))
                if !near { g.scaleBy(x:-1,y:1) }
                g.rotate(by:.radians(angle))
                g.fish(t*6.9+k*2.7,i%3)
            }
        }
        for side in [-1.0,1.0] {
            let x = side < 0 ? 123.0 : 1081.0
            for i in 0..<17 {
                let parent = self
                defer { self = parent }
                fall(fallAge, 240 + i)
                let k = Double(i), h = 79+grain(i+91)*186
                let angle = 0.54*sin(k*2.74)+0.13*sin(t*0.74+k)
                let g = placed(x+156*cos(k*2.7),690,1,angle)
                g.leaf(h,14+13*grain(i),[paint(0x04162c),paint(jelly ? 0x514493 : 0x149a94)])
            }
            if !jelly {
                let base = self
                defer { self = base }
                fall(fallAge, side < 0 ? 9 : 10)
                let fan = placed(x-side*116,679,0.66,-side*0.18)
                fan.branch(86,5,-side,0)
                let coral = placed(x,665,1,side*0.22)
                coral.branch(86,5,side,0)
            }
        }
    }

    func branch(_ size: Double, _ level: Int, _ side: Double, _ angle: Double) {
        let g = placed(0,0,1,angle)
        let color = level < 3 ? paint(0xff9780) : paint(0xd24a68)
        var arm = g
        arm.bar(0,0,0,-size,size*0.16,color)
        guard level > 1 else { arm.dot(0,-size,3.3,paint(0xffcd9a)); return }
        let tip = g.placed(0,-size)
        tip.branch(size*0.72,level-1,side,-0.46+0.09*side)
        tip.branch(size*0.79,level-1,-side,0.57)
    }

    mutating func fish(_ phase: Double, _ style: Int) {
        let colors = [[0xffda60,0xfa7328,0xa32950],[0x9dfff3,0x1ecbbc,0x1764a0],[0xffca9e,0xff6676,0x9a3665]][style]
        let tail = placed(-20,0,1,0.29*sin(phase))
        let tip = -17+5*cos(phase-0.6)
        tail.wash(polygon([(2,-2),(tip,-15),(tip+4,0),(tip,14),(2,2)]),[paint(colors[1]),paint(colors[0])],0,0,tip,0)
        fill(polygon([(-14,-8),(1,-19),(9,-9)]),with:.color(paint(colors[1])))
        let body = Path(ellipseIn:CGRect(x:-24,y:-12,width:48,height:25))
        wash(body,[paint(colors[2]),paint(colors[1]),paint(colors[0])],0,-11,0,12)
        var scales = self
        scales.clip(to:body)
        for i in -2...0 {
            let x = Double(i)*8
            scales.bar(x,-13,x-6,12,3.7,.white.opacity(0.6))
        }
        scales.oval(4,-8,13,1.35,.white.opacity(0.43))
        for j in 0..<3 { scales.dot(-8+Double(j)*5,5,1.2,.white.opacity(0.62)) }
        oval(13,-3,4.4,4.4,.white)
        oval(14,-3,3,3,ink)
        oval(15,-4,1,1,.white)
        placed(5,2,1,-1.93+0.31*sin(phase-0.6)).leaf(15,5,[paint(colors[2]),paint(colors[0])])
    }

    mutating func medusa(_ t: Double, _ pulse: Double, _ blue: Bool) {
        let tint = blue ? paint(0x6aeaff) : paint(0xff81dc)
        let w = 84+13*cos(pulse), h = 72-8*cos(pulse)
        glow(&self,at:CGPoint(x:0,y:-24),radius:148,color:tint.opacity(0.24))
        for i in -5...5 {
            let k = Double(i)
            var line = Path()
            line.move(to:CGPoint(x:k*w*0.14,y:0))
            for j in 1...23 {
                let a = Double(j)/23
                let sway = 29*sin(a*7-2*t+k*0.72)+18*sin(a*4-t*0.71)
                let x = k*w*0.14*(1-0.55*a)+a*sway
                line.addLine(to:CGPoint(x:x,y:a*(113+83*grain(i+16))))
            }
            stroke(line,with:.linearGradient(Gradient(colors:[tint,.clear]),startPoint:.zero,endPoint:CGPoint(x:0,y:206)),lineWidth:i%3 == 0 ? 4.5 : 1.9)
        }
        var dome = Path()
        dome.move(to:CGPoint(x:-w,y:0))
        dome.addCurve(to:CGPoint(x:w,y:0),control1:CGPoint(x:-w,y:-h*1.34),control2:CGPoint(x:w,y:-h*1.34))
        dome.closeSubpath()
        wash(dome,[.white.opacity(0.88),tint.opacity(0.64),tint.opacity(0.18)],0,-h,0,0)
        for i in -3...3 {
            let k = Double(i)
            var rib = Path()
            rib.move(to:CGPoint(x:0,y:-h))
            rib.addQuadCurve(to:CGPoint(x:k*w/3,y:0),control:CGPoint(x:k*w/3,y:-h))
            stroke(rib,with:.color(.white.opacity(0.21)),lineWidth:1.6)
        }
        for j in -6...6 {
            let a = Double(j)/6
            oval(w*a*0.92,5-4*a*a,w*0.082,5+2*cos(pulse+a),tint.opacity(0.72))
        }
        oval(0,0,w,9,tint.opacity(0.84))
        oval(0,-2,w*0.94,4,.white.opacity(0.75))
    }
}

private extension GraphicsContext {
    mutating func sea(_ t: Double, _ horizon: Double, _ x: Double, _ plate: BehindClockPlate) {
        let pond = plate == .lotusPond
        let tint = pond ? paint(0xffadbd) : honey
        ground(horizon,675,pond ? [0x20657b,0x0b364f,0x07172e] : [0x364776,0x122b4f,0x0d1230])
        for i in 0..<118 {
            let k = Double(i), d = grain(i+54)
            let u = 1200*grain(i+320)+12*sin(t*0.75+k)
            let v = horizon+232*d
            oval(u,v,6+51*d*grain(i),0.57+1.35*d,paint(0x91c5eb,0.06+0.11*grain(i+91)))
        }
        // Small crossing wavelets travel separately from the moon path.
        for i in 0..<22 {
            let k = Double(i), d = grain(i+47)
            let u = 1500*cycle(grain(i+118)+t*(0.003+0.007*d))-172
            let v = 450+208*d+2*sin(k+t)
            let light = pow(0.5+0.5*cos(1.4*t+k),2)
            let curve = placed(u,v,0.41+d)
            var crest = Path()
            crest.move(to:.zero)
            crest.addQuadCurve(to:CGPoint(x:62,y:1),control:CGPoint(x:26,y:-5))
            curve.stroke(crest,with:.color(.white.opacity(0.27*light)),lineWidth:1.6)
        }
        for i in 0..<45 {
            let k = Double(i), d = k/45
            let u = x+(26+d*88)*cos(k*17)+16*sin(t*1.43+k)
            let light = 0.19+0.14*sin(t*1.27+k)
            oval(u,horizon+4+217*d,8+42*grain(i),1.4+d*1.6,tint.opacity(light))
        }
    }

    mutating func lighthouse(_ t: Double) {
        let beam = 0.5+0.5*cos(t*0.69)
        let light = 0.25+0.72*pow(beam,4)
        fill(polygon([(0,401),(112,394),(238,412),(310,458),(402,509),(509,675),(0,675)]),with:.color(ink))
        for i in 0..<27 {
            let k = Double(i)
            oval(284+8*k,466+6*k+16*sin(3*k),12+38*grain(i),9+24*grain(i+1),paint(0x151e39))
        }
        var g = placed(172,409)
        let wall = polygon([(-56,0),(-31,-210),(31,-210),(56,0)])
        g.wash(wall,[paint(0x726780),paint(0xfbf0dc),paint(0xffcf98)],-44,0,44,0)
        var bands = g
        bands.clip(to:wall)
        for h in [-187.0,-99] {
            bands.lighthouseBand(h)
            bands.box(-7,h+9,14,23,ink,6)
        }
        g.box(-13,-42,26,42,ink,11)
        g.box(-47,-218,94,11,ink,3)
        g.box(-30,-265,60,47,honey)
        for i in -2...2 { g.bar(15*Double(i),-266,15*Double(i),-219,3,ink) }
        g.fill(polygon([(-44,-264),(0,-302),(44,-264)]),with:.color(ink))
        g.bar(0,-302,0,-320,3)
        g.dot(0,-321,5,honey)
        let ray = g.placed(0,-240,1,0.11*sin(t*0.69))
        ray.wash(polygon([(0,-10),(1100,-152),(1100,152),(0,10)]),[honey.opacity(light*0.66),.clear],0,0,1100,0)
        glow(&g,at:CGPoint(x:0,y:-240),radius:118,color:honey.opacity(light))
        g.dot(0,-240,14,.white.opacity(light))
        for i in 0..<13 {
            let k = Double(i)
            oval(504+15*k+24*cos(k+t),502+k*9,22,1.9,honey.opacity(light*0.44))
        }
    }

    func lighthouseBand(_ y: Double) {
        wash(Path(CGRect(x:-60,y:y,width:120,height:43)),[paint(0x7f2840),paint(0xed4242),paint(0xff8552)],-42,0,42,0)
    }

    mutating func boats(_ t: Double, fallAge: Double? = nil) {
        for i in 0..<5 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 395 + i)
            let k = Double(i), scale = [0.46,0.61,0.88,1.28,1.54][i]
            let x = 1550*cycle(t/(178-19*k)+[0.67,0.24,0.85,0.73,0.19][i])-175
            let wave = t*1.4+k*2.6
            let y = 427+116*scale+4*scale*sin(wave)
            let g = placed(x,y,scale,0.063*cos(wave))
            g.oval(-8,5,84,6,ink.opacity(0.63))
            for j in 0..<7 {
                let v = Double(j)
                g.oval(5*sin(v*3.3+t)-v*2,9+v*5,53-v*5,1.9,honey.opacity(0.25-v*0.03))
            }
            g.wash(polygon([(-89,-49),(0,-15),(-48,0)]),[paint(0xff8f70),paint(0xbb394b)],-82,-48,0,-5)
            g.wash(polygon([(-50,-30),(-8,-95),(23,-20)]),[.white,honey],-8,-85,0,-17)
            g.fill(polygon([(-8,-95),(35,-40),(-8,-18)]),with:.color(paint(0xdb805d)))
            g.fill(polygon([(-89,-49),(50,0),(-48,0)]),with:.color(paint(0xff795a)))
            g.wash(polygon([(1,-17),(89,-52),(50,0)]),[.white,paint(0xffcd8d)],61,-42,42,0)
            var wake = g
            wake.bar(-49,1,48,1,1.7,.white.opacity(0.7))
            for j in 0..<6 {
                let a = cycle(t*0.33+Double(j)/6)
                g.oval(-49-125*a,4+9*a,4+15*a,1.2,.white.opacity(0.48*(1-a)))
            }
        }
    }

    mutating func lotus(_ t: Double, fallAge: Double? = nil) {
        for i in 0..<26 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 421 + i)
            let k = Double(i), d = k/26
            let x = 1200*grain(i+99)+6*sin(t/4+k)
            let g = placed(x,464+d*213+2*cos(t+k),0.38+0.89*d)
            if i%4 == 1 {
                let ripple = cycle(t/5+k*0.37)
                let r = 73+41*ripple
                let ring = Path(ellipseIn:CGRect(x:-r,y:-r*0.23,width:2*r,height:r*0.46))
                g.stroke(ring,with:.color(.cyan.opacity(0.39*sin(ripple * .pi))),lineWidth:1.4)
            }
            g.oval(0,5,68,14,ink.opacity(0.55))
            g.oval(0,0,65,13,paint(i%3 == 0 ? 0x369481 : 0x21696c))
            g.oval(0,-4,58,8,paint(0x72b78f,0.29))
            if i%4 == 1 || i == 20 {
                let open = 0.15*sin(t/7+k)
                for p in -4...4 {
                    let a = Double(p)
                    let angle = a*(0.33+open*0.17)
                    g.placed(0,-5,1,angle).leaf(49-abs(a)*3,17,[paint(0xbf3867),paint(0xff9fb6),.white])
                }
                g.oval(0,-13,13,6,honey)
                for p in -2...2 {
                    g.placed(0,-4,1,Double(p)*0.62).leaf(21,12,[paint(0xff8aa7),.white])
                }
            }
        }
        for i in 0..<3 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 447 + i)
            let k = Double(i)
            let a = t*0.53+3*k
            let x = (i == 0 ? 948.0 : 202.0)+121*cos(a)+22*sin(1.7*a)
            let y = 418+57*k+32*sin(a*1.28)+3*cos(7*a)
            let g = placed(x,y,1-0.14*k,atan2(-64*sin(a)+37*cos(1.7*a),-22*cos(a*1.28)))
            for s in [-1.0,1.0] {
                for j in [0.0,1.0] {
                    let wing = g.placed(0,j*4,1,s*(1.04+0.81*j+0.16*sin(t*14+k)))
                    let span = (31-6*j)*(0.75+0.25*cos(t*17+k+j))
                    wing.leaf(span,6,[.cyan.opacity(0.45),.white.opacity(0.81)])
                }
            }
            g.box(-2,-6,4,28,ink,2)
            g.oval(0,-6,4,5,paint(0x59fff1))
            for j in 0...4 { g.oval(0,Double(j)*4,2,1,.mint) }
        }
    }

    mutating func lanterns(_ t: Double, fallAge: Double? = nil) {
        for i in 0..<29 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 467 + i)
            let k = Double(i), s = 0.36+1.07*grain(i)
            let x = (i%2 == 0 ? 188.0 : 1005.0)+183*cos(k*6.74)+40*sin(t/11+k)
            let y = 438-563*cycle(t*s/79+k*0.371)
            let strength = (0.88+0.1*sin(t*3+k))*min(1,max(0,(432-y)/96))
            var g = placed(x,y,s,0.11*sin(t/3+k))
            g.opacity = strength
            glow(&g,at:.zero,radius:82,color:.orange.opacity(0.55))
            let paper = Path(roundedRect:CGRect(x:-18,y:-27,width:36,height:54),cornerRadius:10)
            g.wash(paper,[paint(0xa52f3e),paint(0xff7e35),honey,paint(0xff8730)],0,-27,0,27)
            for s in [-1.0,1.0] { g.bar(13*s,-22,12*s,21,1.4,honey.opacity(0.6)) }
            g.oval(0,24,14,3,paint(0xb33430))
            g.oval(0,21,9,5,honey)
            g.placed(0,20,1,0.07*sin(t*7)).leaf(15+3*sin(t*5+k),7,[.white,honey])
        }
    }
}

private extension GraphicsContext {
    mutating func balloons(_ t: Double, fallAge: Double? = nil) {
        for i in 0..<6 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 487 + i)
            let k = Double(i), size = [0.32,0.49,0.65,0.88,1.03,1.54][i]
            let x = 1570*cycle(t/(251-28*k)+[0.41,0.59,0.833,0.31,0.68,0.215][i])-185
            let y = 297-64*size+47*sin(k*4.7+t/13)
            var g = placed(x,y,size,0.043*sin(t*0.5+k))
            for a in [-1.0,1.0] {
                g.bar(a*19,64,a*12,99,1.6)
                g.bar(a*8,64,a*7,99,1.2)
            }
            let colors = [0x408299,0xed9249,0xf65c50,0x348f97,0x974881,0xeb4946]
            for j in 0..<9 {
                let a = Double(j)*Double.pi/9
                let b = Double(j+1)*Double.pi/9
                var panel = Path()
                panel.move(to:CGPoint(x:0,y:-73))
                panel.addCurve(to:CGPoint(x:20*cos(a),y:70),control1:CGPoint(x:85*cos(a),y:-73),control2:CGPoint(x:87*cos(a),y:9))
                panel.addLine(to:CGPoint(x:20*cos(b),y:70))
                panel.addCurve(to:CGPoint(x:0,y:-73),control1:CGPoint(x:87*cos(b),y:9),control2:CGPoint(x:85*cos(b),y:-73))
                let color = j%2 == 0 ? paint(colors[i]) : paint(0xffdda0)
                g.wash(panel,[color,color,paint(0x6d364a)],0,-73,0,83)
                g.stroke(panel,with:.color(ink.opacity(0.13)),lineWidth:0.94)
            }
            glow(&g,at:CGPoint(x:12,y:-27),radius:56,color:honey.opacity(0.31))
            g.box(-20,67,40,6,ink,3)
            g.box(-14,98,28,17,paint(0x442837),4)
            g.bar(-14,99,14,99,4,paint(0xbc7656))
            for j in -2...2 { g.box(Double(j)*5,102,1,10,honey.opacity(0.43)) }
            let flame = max(0,sin(0.88*t+k*3))
            glow(&g,at:CGPoint(x:0,y:73),radius:48,color:.orange.opacity(flame*0.85))
            g.oval(0,85,3.5,9*flame,honey)
        }
    }

    func fir(_ x: Double, _ y: Double, _ height: Double, _ color: Color) {
        let g = placed(x,y,height/100)
        g.box(-2,-70,4,70,color)
        for i in 0..<5 {
            let k = Double(i), w = 10+4.1*k, top = -100+12*k
            g.fill(polygon([(0,top),(-w,top+29+k*3),(-3,top+24+k*3),
                            (0,top+28+k*3),(w,top+29+k*3)]),with:.color(color))
        }
    }

    mutating func hillside(_ t: Double, mill: Bool, fallAge: Double? = nil) {
        for i in 0..<4 {
            let k = Double(i)
            let top = 456+57*k
            var points = [(0.0,675.0)]
            for j in 0...60 {
                let x = Double(j)*20
                points.append((x,top+37*sin(x/248+k*4)-21*cos(x/132+k)))
            }
            points.append((1200,675))
            let color = mill ? [0x8fa452,0x498659,0x397460,0x18434a][i] : [0x275060,0x143955,0x132f42,0x08192e][i]
            wash(polygon(points),[paint(color),paint(0x0b2235)],0,top-30,0,top+148)
            if i == 1 || i == 2 {
                for j in 0..<25 {
                    let x = 1200*grain(j+53*i)
                    let y = top+37*sin(x/248+k*4)-21*cos(x/132+k)+7
                    let h = 26+grain(j+211)*k*32
                    let tree = self
                    defer { self = tree }
                    fall(fallAge, i*31+j)
                    fir(x,y,h,paint(mill ? 0x19444a : 0x0b2538,0.81))
                }
            }
            if i == 0 && mill {
                for j in 0..<3 {
                    let parent = self
                    defer { self = parent }
                    fall(fallAge, 551 + j)
                    let x = [187.0,918,1076][j]
                    let y = top+37*sin(x/248)-21*cos(x/132)+13
                    let g = placed(x,y,[1.13,0.51,0.3][j])
                    g.windmill(t*0.29+Double(j)*1.9)
                }
            }
        }
        for i in 0..<139 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 559 + i)
            let k = Double(i), h = 22+92*grain(i)
            let x = k*8.7
            let g = placed(x,687,1,0.34*sin(k*7)+0.19*sin(t*1.55-k/11))
            g.leaf(h,5+grain(i)*6,[paint(0x091b30),paint(mill ? 0x9eaa55 : 0x237566)])
            if i%5 == 0 {
                for j in 0..<5 {
                    g.placed(0,-h,1,Double(j)*1.257).oval(0,-4,2.5,5,paint(mill ? 0xffb64d : 0x5897ba))
                }
                g.oval(0,-h,3,3,honey)
            }
        }
    }

    func windmill(_ angle: Double) {
        let tower = polygon([(-62,0),(-36,-202),(36,-202),(62,0)])
        wash(tower,[paint(0x864b45),paint(0xf2b576),paint(0xffe5aa)],-57,0,52,0)
        fill(polygon([(-53,-198),(0,-255),(53,-198)]),with:.color(paint(0x753449)))
        box(-14,-45,28,46,ink,10)
        box(-34,-98,16,27,ink,6)
        box(17,-98,16,27,ink,6)
        var base = self
        base.bar(-53,-115,53,-115,6,ink)
        for i in 0..<4 {
            var g = placed(0,-181,1,Double(i)*Double.pi/2+angle)
            g.wash(polygon([(0,-31),(0,-144),(28,-144),(19,-36)]),[.white,honey],0,-141,0,-28)
            g.bar(0,0,0,-146,5,ink)
            for j in 0...5 {
                let h = -39-Double(j)*20
                g.bar(0,h,20+Double(j)*1.45,h,1.5,ink.opacity(0.51))
            }
        }
        oval(0,-181,13,13,ink)
        oval(0,-181,7,7,honey)
    }

    mutating func railway(_ t: Double, fallAge: Double? = nil) {
        for i in 0..<10 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 596 + i)
            let g = placed(Double(i)*133-26,542)
            let pier = Path(roundedRect:CGRect(x:-67,y:0,width:134,height:219),cornerRadius:60)
            g.stroke(pier,with:.color(ink),lineWidth:19)
        }
        for i in 0..<23 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 601 + i)
            let x = grain(i+59)*1200
            fir(x,545,48+grain(i+183)*94,paint(0x171732))
        }
        let track = self
        fall(fallAge, 41)
        box(0,519,1200,28,ink)
        box(0,517,1200,4,paint(0x9e7490))
        self = track
        // The smoke retains the position where it left the moving chimney.
        let x = 3260*cycle(t/67+0.26)-362
        let speed = 3260.0/67
        for i in 0..<21 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 610 + i)
            let a = cycle(t/9+Double(i)/21)
            let u = x-41-speed*9*a-59*a
            let v = 390-179*a+12*a*sin(15*a+t*0.63)
            let radius = 15+73*a
            let puff = Double(i)*2.4+t*0.54
            glow(&self,at:CGPoint(x:u,y:v),radius:radius,color:paint(0xeddaff,0.53*(1-a)))
            glow(&self,at:CGPoint(x:u+radius*0.4*cos(puff),y:v+radius*0.41*sin(puff)),
                 radius:radius*0.67,color:paint(0xffecdc,0.3*(1-a)))
        }
        var g = placed(x,516)
        for i in 1...9 {
            let car = g.placed(-156-Double(i)*159,1200 * SceneryFall.fraction(age:fallAge,item:i+8))
            car.box(-8,-32,173,7,ink)
            car.box(0,-94,152,75,paint(0x922f49),8)
            car.box(-3,-102,158,14,ink,6)
            car.box(0,-47,152,4,honey)
            for j in 0..<6 {
                let u = Double(j)*23+9
                car.box(u,-85,18,29,honey.opacity(0.49+0.49*grain(i*8+j)),4)
                car.box(u,-78,18,1.4,ink.opacity(0.52))
                if j%3 == i%3 {
                    let dx = 1.6*sin(t*1.45+Double(i+j))
                    car.oval(u+10+dx,-67,4.6,5.1,ink)
                    car.oval(u+10,-59,7,4.8,ink)
                }
            }
            for dx in [19.0,47,104,132] {
                car.oval(dx,-13,13,13,ink)
                car.oval(dx,-13,4,4,paint(0x92778e))
            }
        }
        g.fall(fallAge, 8)
        g.box(-157,-110,59,89,ink,4)
        g.box(-166,-118,78,12,paint(0x953348),5)
        g.box(-147,-100,36,31,honey,5)
        let boiler = Path(roundedRect:CGRect(x:-104,y:-83,width:102,height:62),cornerRadius:19)
        g.wash(boiler,[paint(0x171732),paint(0x565178),paint(0x11152b)],0,-84,0,-31)
        g.box(-3,-77,15,52,ink,3)
        g.box(-152,-36,166,11,paint(0xd04b46))
        g.box(-54,-119,25,49,ink,4)
        g.box(-61,-127,39,13,ink,4)
        for dx in [-81.0,-63,-23] { g.box(dx,-81,5,42,paint(0xb76b49)) }
        let angle = x/22
        for u in [-131.0,-80,-29] {
            var wheel = g.placed(u,-22,1,angle)
            wheel.dot(0,0,22,ink)
            for i in 0..<6 {
                let a = Double(i)*Double.pi/3
                wheel.bar(0,0,18*cos(a),18*sin(a),3,paint(0x98748a))
            }
            wheel.stroke(Path(ellipseIn:CGRect(x:-20,y:-20,width:40,height:40)),with:.color(honey),lineWidth:2)
        }
        let y = -22+11*sin(angle)
        g.bar(-131+11*cos(angle),y,-29+11*cos(angle),y,5,paint(0xe3a07d))
        g.wash(polygon([(11,-64),(336,-84),(336,0),(11,-54)]),[honey.opacity(0.58),.clear],11,0,319,0)
        glow(&g,at:CGPoint(x:11,y:-58),radius:51,color:honey.opacity(0.81))
        g.dot(11,-58,9,.white)
    }

    mutating func telescope(_ t: Double, fallAge: Double? = nil) {
        fill(polygon([(0,452),(110,427),(339,460),(463,512),(706,675),(0,675)]),with:.color(ink))
        for i in 0..<22 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 671 + i)
            let x = 399+grain(i+15)*740
            fir(x,533+(x-399)*0.37,56+grain(i+37)*71,ink)
        }
        fall(fallAge, 15)
        box(79,343,274,129,ink)
        let dome = Path(ellipseIn:CGRect(x:81,y:224,width:269,height:266))
        wash(dome,[paint(0x101432),paint(0x403e72),paint(0x79658d)],90,300,355,230)
        box(77,358,278,127,ink)
        box(62,348,306,13,paint(0x191936),6)
        box(63,345,305,4,paint(0x72daf4))
        for i in 0..<9 {
            let x = 100+Double(i)*29
            box(x,384,12,32,paint(0xaadfff,0.55+grain(i)*0.43),5)
        }
        var barrel = placed(231,293,1,-0.49+0.16*sin(t/11))
        barrel.box(-11,-27,181,54,ink,8)
        barrel.box(164,-35,23,70,paint(0x686593),5)
        barrel.box(186,-29,6,58,.cyan,3)
        barrel.bar(27,-13,148,-13,4,paint(0x42476b))
        for x in [67.0,143] { barrel.box(x,-29,10,58,paint(0x302b55)) }
        barrel.dot(0,0,42,paint(0x27254d))
        barrel.dot(0,0,22,ink)
    }
}
