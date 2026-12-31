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
        if plate == .starObservatory { deepSky(t,fallAge) }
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
        if plate == .paperFleet { paperCranes(t,fallAge) }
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
            else if plate == .beaconBay {
                fishingLaunch(t,fallAge)
                fall(fallAge,12)
                lighthouse(t)
            }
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
            // A distant shoal rises through the gap between the two ridges.
            for j in 0..<14 {
                let k = Double(j)
                let x = 102+grain(j+639)*986+54*sin(k+t*0.11)
                let y = 695-384*cycle(k*0.38+t/(44+k))
                var bell = self
                bell.fall(fallAge,979+j)
                bell = bell.placed(x,y,0.29+0.65*grain(j+185))
                let tint = paint(j%2 == 0 ? 0x3abde8 : 0xab82ff)
                bell.opacity = 0.55*min(1,max(0,(y-316)/133))
                let r = 14+3*sin(t*1.5+k)
                glow(&bell,at:.zero,radius:55,color:tint.opacity(0.51))
                bell.oval(0,0,r,12,tint.opacity(0.45))
                for o in [-5.0,0,5] {
                    bell.bar(o,7,o+3*cos(t+k),34+o,1.6,tint.opacity(0.54))
                }
            }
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
        if !jelly { turtleReef(t,fallAge) }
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
            for i in 0..<7 {
                var rock = self
                rock.fall(fallAge,1100+i+(side>0 ? 7 : 0))
                let base = 600+side*(151+69*Double(i))
                let height = 29+grain(i+5)*68
                rock = rock.placed(base,697)
                let mound = Path(ellipseIn:CGRect(x:-69,y:-height,width:138,height:height*2))
                rock.wash(mound,[paint(jelly ? 0x443578 : 0x1d6680),paint(0x080d28)],0,-height,0,0)
                for j in 0..<10 {
                    let u = Double(j)*11-50
                    let v = -height*sqrt(1-u*u/4761)
                    let light = 0.47+0.38*sin(1.4*t+u*0.13+Double(i))
                    let tip = CGPoint(x:u+4*cos(u+t),y:v-6-11*grain(i*10+j))
                    let color = paint(jelly ? 0x84d9fe : 0xffba51)
                    rock.bar(u,v+2,tip.x,tip.y,1.7,color.opacity(0.42))
                    rock.dot(tip.x,tip.y,2.4,color.opacity(light))
                    if j%3==1 { glow(&rock,at:tip,radius:11,color:color.opacity(light*0.5)) }
                }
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
        // Translucent oral arms ripple behind the bell. Each fold trails
        // the previous contraction, with no offsets at the attachment.
        for j in -1...1 {
            let side = Double(j)
            var ribbon = Path()
            for edge in [1.0,-1.0] {
                for step in 0...34 {
                    let d = Double(edge>0 ? step : 34-step)/34
                    let wave = pulse-8*d-1.4*side
                    let u = side*w*0.32+21*d*sin(wave*0.69)+d*10*sin(wave*1.8)
                    let r = (1-d*d)*(8+3*sin(wave*4))
                    let v = d*(112+13*side+7*sin(pulse-2))
                    let point = CGPoint(x:u+edge*r,y:v)
                    if edge>0 && step==0 { ribbon.move(to:point) } else { ribbon.addLine(to:point) }
                }
            }
            ribbon.closeSubpath()
            wash(ribbon,[.white.opacity(0.77),tint.opacity(0.54),tint.opacity(0.04)],0,0,0,133)
            stroke(ribbon,with:.color(tint.opacity(0.41)),lineWidth:1.2)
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
        var luminous = self
        luminous.clip(to:dome)
        luminous.blendMode = .plusLighter
        for j in 0..<33 {
            let k = Double(j)
            let u = w*1.82*(grain(j+23)-0.5), v = -h*grain(j+59)
            let r = 0.8+1.8*grain(j+93)
            let glint = 0.36+0.31*cos(k+pulse*0.7)
            luminous.oval(u,v,r,r*0.88,.white.opacity(glint))
        }
        for j in -2...2 {
            let a = Double(j)
            let u = w*0.29*a
            let v = -h*(0.54-0.047*a*a)
            let organ = Path(ellipseIn:CGRect(x:u-w*0.06,y:v-8,width:w*0.12,height:15+3*cos(pulse)))
            luminous.stroke(organ,with:.color(tint.opacity(0.33)),lineWidth:2.6)
            glow(&luminous,at:CGPoint(x:u,y:v),radius:21,color:tint.opacity(0.31))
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
        for i in 0..<15 {
            let k = Double(i), x = 246+15*k, y = 442+10*k+21*cos(k*4.7)
            let rock = placed(x,y,0.41+grain(i)*0.97,0.69*sin(k*2.2))
            let ledge = polygon([(-42,-3),(-13,-22),(26,-13),(44,23),(-17,28)])
            rock.wash(ledge,[paint(0x544069),paint(0x111834)],-22,-17,0,26)
            rock.fill(polygon([(-42,-3),(-13,-22),(26,-13),(-9,-10)]),with:.color(paint(0xb87882,0.55)))
            let tide = 0.5+0.5*sin(t*1.1-0.6*k)
            if i>2 { oval(x+39+8*tide,y+27,18+17*tide,2.5,paint(0x88dfef,0.16+0.41*tide)) }
        }
        // Grassy headland with a switchback up to the keeper's door.
        let meadow = polygon([(0,392),(114,387),(230,406),(287,453),(204,437),
                              (260,491),(338,535),(438,675),(0,675)])
        wash(meadow,[paint(0x39636b),paint(0x182d4a),paint(0x0e1c36)],0,383,0,647)
        var trail = Path()
        trail.move(to:CGPoint(x:64,y:395))
        trail.addCurve(to:CGPoint(x:48,y:514),control1:CGPoint(x:398,y:452),control2:CGPoint(x:30,y:442))
        trail.addCurve(to:CGPoint(x:276,y:690),control1:CGPoint(x:69,y:584),control2:CGPoint(x:278,y:563))
        trail.addLine(to:CGPoint(x:337,y:690))
        trail.addCurve(to:CGPoint(x:78,y:514),control1:CGPoint(x:307,y:553),control2:CGPoint(x:84,y:569))
        trail.addCurve(to:CGPoint(x:70,y:395),control1:CGPoint(x:62,y:455),control2:CGPoint(x:422,y:451))
        wash(trail,[paint(0xe89171),paint(0x915a66),paint(0x473353)],0,394,0,671)
        for j in 0..<37 {
            let x = grain(j+92)*237, y = 546+124*grain(j+117)
            let sprig = placed(x,y,0.7+0.7*grain(j+401),0.18*sin(t*0.9+Double(j)*0.48))
            sprig.leaf(34,5,[paint(0x0d1830),paint(0x497478)])
            sprig.oval(0,-34,3,6,paint(0xb286bf))
        }
        // Keeper's cottage, sheltered on the landward side.
        var home = placed(62,397)
        home.box(-46,-50,97,52,paint(0xcc795e))
        home.box(-46,-50,42,52,paint(0xffc289))
        home.box(16,-78,13,30,ink)
        home.fill(polygon([(-57,-48),(-26,-84),(25,-84),(61,-48)]),with:.color(paint(0x952f4a)))
        home.fill(polygon([(-50,-48),(-26,-78),(-1,-48)]),with:.color(paint(0xf9b776)))
        home.bar(-56,-48,-26,-84,5)
        home.bar(-26,-84,3,-48,5)
        home.bar(3,-48,59,-48,5)
        home.box(-34,-34,17,34,ink,3)
        home.dot(-20,-14,1.5,honey)
        for x in [11.0,33] {
            home.box(x-8,-38,15,21,honey,3)
            home.bar(x,-38,x,-16,2)
            home.bar(x-8,-31,x+7,-31,2)
            glow(&home,at:CGPoint(x:x,y:-28),radius:28,color:honey.opacity(0.41))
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
        for x in stride(from:-44.0,through:44,by:11) { g.bar(x,-217,x,-238,2.4) }
        g.bar(-45,-238,45,-238,3)
        g.box(-47,-218,94,11,ink,3)
        g.bar(-43,-212,43,-212,1.5,paint(0x9c82a2))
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
            let cover = [0xed7262,0x5094bc,0x4bb6b3,0xe65b60,0x377e9e][i]
            let crease = [0x923a53,0x354076,0x25526c,0x9a3549,0x2a416b][i]
            g.wash(polygon([(-89,-49),(0,-15),(-48,0)]),[paint(cover),paint(crease)],-82,-48,0,-5)
            g.wash(polygon([(-50,-30),(-8,-95),(23,-20)]),[.white,honey],-8,-85,0,-17)
            g.fill(polygon([(-8,-95),(35,-40),(-8,-18)]),with:.color(paint(0xdb805d)))
            g.wash(polygon([(-89,-49),(50,0),(-48,0)]),[paint(cover),paint(crease)],-28,-39,-40,7)
            g.fill(polygon([(-89,-49),(-35,-21),(-48,0)]),with:.color(.white.opacity(0.18)))
            g.fill(polygon([(-89,-49),(-40,-26),(50,0)]),with:.color(honey.opacity(0.61)))
            g.wash(polygon([(1,-17),(89,-52),(50,0)]),[.white,paint(0xffcd8d)],61,-42,42,0)
            var wake = g
            wake.bar(1,-17,89,-52,1.25,.white.opacity(0.69))
            wake.bar(-8,-94,-8,-24,1.2,paint(0xfffcda))
            if i>=2 {
                wake.bar(-8,-93,-8,-127,1.7,paint(0x52314a))
                let end = -122+3*sin(wave*1.61)
                wake.fill(polygon([(-8,-127),(-25,-127),(-45,end),(-24,-117),(-8,-113)]),
                          with:.color(paint(cover)))
                wake.fill(polygon([(-8,-127),(-24,-117),(-8,-113)]),with:.color(paint(crease)))
            }
            wake.bar(-49,1,48,1,1.7,.white.opacity(0.7))
            for j in 0..<6 {
                let a = cycle(t*0.33+Double(j)/6)
                g.oval(-49-125*a,4+9*a,4+15*a,1.2,.white.opacity(0.48*(1-a)))
            }
        }
    }

    mutating func lotus(_ t: Double, fallAge: Double? = nil) {
        pondLife(t,fallAge)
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
            var ribs = g
            for j in 0..<9 {
                let a = Double(j)*0.698+0.1*k
                ribs.bar(0,0,57*cos(a),10*sin(a),0.93,paint(0xaefabc,0.28))
            }
            g.fill(polygon([(0,0),(52,9),(61,5)]),with:.color(paint(0x082742)))
            g.oval(-27,-5,5,1.8,.white.opacity(0.52))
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
        lanternHarbor(t,fallAge)
        for i in 0..<29 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 467 + i)
            let k = Double(i), s = 0.36+1.07*grain(i)
            let x = (i%2 == 0 ? 188.0 : 1005.0)+183*cos(k*6.74)+40*sin(t/11+k)
            let y = 438-589*cycle(t*s/79+k*0.371)
            let strength = (0.88+0.1*sin(t*3+k))*min(1,max(0,(432-y)/96))
            var g = placed(x,y,s,0.11*sin(t/3+k))
            g.opacity = strength
            glow(&g,at:.zero,radius:82,color:.orange.opacity(0.55))
            let paper = Path(roundedRect:CGRect(x:-18,y:-27,width:36,height:54),cornerRadius:10)
            g.wash(paper,[paint(0xa52f3e),paint(0xff7e35),honey,paint(0xff8730)],0,-27,0,27)
            let trim = paint([0xa82d3d,0x90304c,0xba5137][i%3])
            for s in [-1.0,1.0] { g.bar(13*s,-22,12*s,21,1.4,honey.opacity(0.6)) }
            g.oval(0,-24,15,3,trim)
            g.oval(0,-25,12,1.6,honey.opacity(0.79))
            for j in 0..<7 {
                let offset = Double(j)*5.7-17
                g.oval(0,offset,17.8,0.87,trim.opacity(0.32))
            }
            let badge = g.placed(0,0,1,Double.pi/4)
            badge.box(-7,-7,14,14,trim,1.4)
            if i%2 == 0 {
                for n in 0..<4 {
                    badge.placed(0,0,1,Double(n)*Double.pi/2).oval(0,-3,1.7,2.9,honey)
                }
            } else { badge.box(-3,-3,6,6,honey) }
            g.oval(0,24,14,3,paint(0xb33430))
            g.oval(0,21,9,5,honey)
            g.placed(0,20,1,0.07*sin(t*7)).leaf(15+3*sin(t*5+k),7,[.white,honey])
        }
    }
}

private extension GraphicsContext {
    mutating func balloons(_ t: Double, fallAge: Double? = nil) {
        valleyRiver(t, fallAge)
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
            // The woven band follows the balloon's curvature, like the panel seams.
            for j in 0..<9 {
                let a = Double(j) * .pi / 9, b = a + .pi / 9
                let x0 = 64 * cos(a), x1 = 64 * cos(b)
                let mid = (x0+x1)/2, y = -23 + 12*sin(a + .pi/18)
                g.fill(polygon([(x0,y),(mid,y-12),(x1,y),(mid,y+13)]),
                       with:.color(paint(j%2 == 0 ? 0xffcc65 : 0x533252,0.89)))
                g.dot(mid,y,1.9,paint(0xfff5c5))
            }
            glow(&g,at:CGPoint(x:16,y:-35),radius:68,color:honey.opacity(0.37))
            for side in [-1.0,1.0] {
                let origin = side*14
                var pennant = g.placed(origin,97,1,0.14*sin(t*1.7+k))
                pennant.bar(0,0,0,-20,1.4)
                let tip = -21+3*sin(3*t+k)
                pennant.fill(polygon([(0,-20),(-13,tip-2),(-23,tip+1),(-12,tip+4),(0,-13)]),
                             with:.color(paint(colors[i])))
            }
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
            if i == 1 && mill {
                for (j,x) in [77.0,145,253,345,408].enumerated() {
                    let y = top+37*sin(x/248+k*4)-21*cos(x/132+k)+15+11*grain(j)
                    var sheep = self
                    sheep.fall(fallAge,830+j)
                    sheep.placed(x,y,0.63+0.54*grain(83+j)).graze(t,j)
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
                    g.windmill(t*(0.26+Double(j)*0.021)+0.13*sin(t*0.46+Double(j))+Double(j)*1.9)
                }
            }
        }
        if !mill { meadowDen(t,fallAge) }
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
        for x in [-26.0,25] {
            base.box(x-6,-94,12,19,paint(0xf89e55),3)
            base.bar(x,-94,x,-74,2)
            base.bar(x-6,-85,x+6,-85,2)
        }
        for x in stride(from:-65.0,through:65,by:13) {
            base.bar(x,-115,x,-136,2.8,paint(0x552c38))
        }
        for side in [-1.0,1.0] {
            base.bar(63*side,-113,48*side,-97,4,ink)
            base.bar(side*11,-4,side*11,-36,1.6,honey.opacity(0.6))
        }
        base.bar(-67,-116,67,-116,8,ink)
        base.bar(-67,-118,67,-118,2,paint(0xf59968))
        base.bar(-67,-136,67,-136,3,ink)
        base.bar(-51,-198,51,-198,6,ink)
        base.fill(polygon([(-44,-202),(0,-255),(-12,-202)]),with:.color(paint(0x421e40)))
        base.dot(0,-256,5,paint(0xe6ac56))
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
        railTown(t,fallAge)
        for i in 0..<10 {
            let parent = self
            defer { self = parent }
            fall(fallAge, 596 + i)
            let g = placed(Double(i)*133-26,542)
            let pier = Path(roundedRect:CGRect(x:-67,y:0,width:134,height:219),cornerRadius:60)
            g.stroke(pier,with:.color(ink),lineWidth:19)
            for n in 0..<11 {
                let a = Double(n)*Double.pi/11, b = a+0.265
                func point(_ angle: Double, _ r: Double) -> (Double,Double) {
                    (r*cos(angle),65-r*sin(angle))
                }
                let brick = polygon([point(a,56),point(a,72),point(b,72),point(b,56)])
                g.wash(brick,[paint(0x62466a),paint(0x272040)],0,0,0,61)
            }
            g.box(55,61,24,7,paint(0x594366),2)
            g.box(59,68,9,74,paint(0x2e2444))
            g.box(57,3,20,49,paint(0x493857))
            g.box(59,6,14,38,ink,6)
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
        for n in 0..<36 {
            box(Double(n)*34,524,31,12,paint(0x412d4a),2)
        }
        box(0,540,1200,3,paint(0x98606e))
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
            let left = -156-Double(i)*159
            guard x+left > -176 && x+left < 1210 else { continue }
            var car = g.placed(left,1200 * SceneryFall.fraction(age:fallAge,item:i+8))
            car.box(-8,-32,173,7,ink)
            let coach = Path(roundedRect:CGRect(x:0,y:-94,width:152,height:75),cornerRadius:8)
            let enamel = [0x9b3049,0x256676,0x523e80][(i-1)%3]
            car.wash(coach,[paint(enamel),paint(enamel),ink],50,-90,50,-18)
            car.box(6,-40,140,2,honey.opacity(0.54))
            car.box(6,-28,140,2,honey.opacity(0.54))
            car.box(-3,-102,158,14,ink,6)
            car.box(0,-47,152,4,honey)
            for j in 0..<6 {
                let u = Double(j)*23+9
                car.box(u,-85,18,29,honey.opacity(0.49+0.49*grain(i*8+j)),4)
                car.box(u,-78,18,1.4,ink.opacity(0.52))
                glow(&car,at:CGPoint(x:u+9,y:-73),radius:19,color:honey.opacity(0.23))
                car.fill(polygon([(u,-84),(u+7,-84),(u+2,-61)]),with:.color(paint(0x9e3541)))
                car.dot(u+10,-34,1.6,honey)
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
        g.box(-58,-115,33,4,honey,1)
        g.box(-56,-93,29,5,paint(0xdf954e),2)
        g.box(-95,-95,25,20,paint(0xbb7451),8)
        g.bar(-149,-87,-115,-87,2)
        g.dot(-130,-81,7)
        g.bar(-138,-86,-117,-86,3)
        g.fill(polygon([(9,-27),(34,-4),(9,-4)]),with:.color(paint(0xbe4343)))
        for i in 0..<6 { g.dot(Double(i)*14-91,-56,1.6,honey) }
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
        // The second instrument tracks across the far ridge at a slower rate.
        var ridge = self
        ridge.fall(fallAge,1064)
        let bluff = polygon([(690,675),(867,542),(921,523),(964,490),(1124,475),(1200,486),(1200,675)])
        ridge.wash(bluff,[paint(0x282448),ink],0,471,0,647)
        for i in 0..<27 {
            let x = 697+18.8*Double(i)
            let base = max(492,684-(x-690)*0.68)
            var pine = self
            pine.fall(fallAge,1065+i)
            pine.fir(x,base,19+42*grain(112+i),paint(0x181431))
        }
        var base = self
        base.fall(fallAge,1094)
        base = base.placed(1051,497)
        base.box(-66,-23,132,24,ink,4)
        for x in stride(from:-51.0,through:51,by:17) {
            base.box(x,-18,6,9,paint(0xffbd80),1)
        }
        for side in [-1.0,1.0] {
            base.bar(38*side,-22,0,-93,10,ink)
            base.bar(38*side-3,-22,-3,-93,2.5,paint(0x9988ac))
        }
        base.bar(-35,-41,35,-41,5,paint(0x625179))
        base.bar(-70,-24,70,-24,3.5,paint(0x716591))
        var dish = base.placed(0,-93,1,-0.56+0.22*cos(t/14))
        var bowl = Path()
        bowl.move(to:CGPoint(x:-80,y:-36))
        bowl.addQuadCurve(to:CGPoint(x:80,y:-36),control:CGPoint(x:0,y:59))
        bowl.closeSubpath()
        dish.wash(bowl,[paint(0xa2bfea),paint(0x39487b),ink],-72,-46,40,10)
        dish.oval(0,-36,80,12,paint(0x29294d))
        for x in [-62.0,0,62] { dish.bar(x,-36,0,-92,2,paint(0x8786ac)) }
        dish.dot(0,-92,6,paint(0xff8a73))
        glow(&dish,at:CGPoint(x:0,y:-92),radius:23,color:paint(0xff7853,0.46+0.24*sin(1.5*t)))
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
        var ribs = self
        ribs.clip(to:dome)
        for i in -4...4 {
            let a = Double(i)
            var line = Path()
            line.move(to:CGPoint(x:214,y:224))
            line.addQuadCurve(to:CGPoint(x:214+34*a,y:363),control:CGPoint(x:214+31*a,y:226))
            ribs.stroke(line,with:.color(paint(0xa8c7ff,0.39)),lineWidth:1.9)
        }
        let facade = Path(CGRect(x:77,y:358,width:278,height:127))
        wash(facade,[ink,paint(0x323355),ink],77,400,355,400)
        box(74,433,284,7,paint(0x575582),2)
        for x in stride(from:76.0,through:356,by:14) { bar(x,333,x,346,2.2) }
        bar(73,332,357,332,3.5)
        box(62,348,306,13,paint(0x191936),6)
        box(63,345,305,4,paint(0x72daf4))
        for i in 0..<9 {
            let x = 100+Double(i)*29
            box(x-4,379,20,42,ink,8)
            box(x,384,12,32,paint(0xaadfff,0.55+grain(i)*0.43),5)
            bar(x,398,x+12,398,1.4)
            glow(&self,at:CGPoint(x:x+6,y:400),radius:24,color:.cyan.opacity(0.23))
        }
        var barrel = placed(231,293,1,-0.49+0.16*sin(t/11))
        let tube = Path(roundedRect:CGRect(x:-11,y:-27,width:181,height:54),cornerRadius:8)
        barrel.wash(tube,[paint(0x9284bc),paint(0x45436f),ink,paint(0x29294b)],45,-27,45,27)
        barrel.box(164,-35,23,70,paint(0x686593),5)
        barrel.box(186,-29,6,58,.cyan,3)
        barrel.bar(27,-13,148,-13,4,paint(0x42476b))
        for x in [67.0,143] { barrel.box(x,-29,10,58,paint(0x302b55)) }
        barrel.dot(0,0,42,paint(0x27254d))
        barrel.dot(0,0,22,ink)
        for i in 0..<14 {
            let a = Double(i)*Double.pi/7
            barrel.bar(29*cos(a),29*sin(a),35*cos(a),35*sin(a),2,honey.opacity(0.75))
        }
        for u in [36.0,81,152,175] {
            barrel.box(u,-28,5,56,paint(0xcb8e66),2)
            barrel.box(u,-26,3,19,honey,1)
        }
        barrel.dot(0,0,11,paint(0xc89865))
        barrel.dot(0,0,5,honey)
        glow(&barrel,at:CGPoint(x:193,y:0),radius:51,color:.cyan.opacity(0.54))
    }
}

private extension GraphicsContext {
    // Switchbacks narrow toward the distant pass. The current follows the
    // centreline, so the glints never slide off the water into the foothills.
    mutating func valleyRiver(_ t: Double, _ age: Double?) {
        let pass = polygon([(0,414),(202,432),(473,462),(610,476),(748,452),
                            (860,437),(1109,432),(1200,429),(1200,675),(0,675)])
        wash(pass,[paint(0x73546b),paint(0x423951),paint(0x172949)],0,416,0,675)
        func channel(_ d: Double) -> Double {
            648 + 219 * sin(12*d-0.5) * (0.21+0.79*d)
        }
        var east = [(Double,Double)](), west = [(Double,Double)]()
        for j in 0...88 {
            let d = Double(j)/88, x = channel(d), y = 477+201*d
            let w = 4+90*d*d
            east.append((x+w,y))
            west.append((x-w,y))
        }
        wash(polygon(west+east.reversed()),[paint(0xffdda3),paint(0xe29e92),paint(0x536397)],650,477,560,675)
        for j in 0..<34 {
            let d = cycle(grain(382+j)+t/78)
            oval(channel(d)+(grain(j)-0.5)*74*d*d,477+201*d,2+11*d,0.8,honey.opacity(0.48))
        }
        for i in 0..<6 {
            let s = i%2 == 0 ? 1.0 : -1.0, n = Double(i/2)
            let root = placed(s>0 ? 0 : 1200,488+58*n)
            var hill = root
            hill.scaleBy(x:s,y:1)
            let reach = 502-59*n
            let path = polygon([(0,-62),(105,-43),(205,-51),(reach-125,0),(reach,18),(0,235)])
            hill.wash(path,[paint(0x443752),paint(0x102543)],0,-50,0,85)
            hill.bar(reach-125,0,reach,18,1.4,honey.opacity(0.34))
            for j in 0..<14 {
                let d = grain(i*21+j), x = 202+(reach-205)*d
                var tree = hill
                tree.fall(age,706+i*14+j)
                let shoulder = reach-125
                let base = x<shoulder ? -51*(shoulder-x)/(shoulder-205) : 18*(x-shoulder)/125
                tree.fir(x,base+4,7+grain(j+98)*20,paint(0x252647))
            }
        }
        for j in 0..<20 {
            let side = j%2 == 0 ? 1.0 : -1.0
            var p = placed(600+side*(332+264*grain(j+84)),711)
            p.fall(age,801+j)
            p.fir(0,0,65+125*grain(j+252),paint(0x0f2039))
        }
    }
}

private extension GraphicsContext {
    func graze(_ t: Double, _ index: Int) {
        var g = self
        if index%3 == 0 { g.scaleBy(x:-1,y:1) }
        let phase = t*(0.53+grain(28+index)*0.34)+Double(index)*2.8
        let lift = pow(0.5+0.5*sin(phase),3)
        g.oval(0,1,25,4,ink.opacity(0.36))
        for x in [-13.0,-8,9,14] { g.bar(x,-10,x,0,3,ink) }
        g.oval(0,-16,19,12,paint(0xd6a584))
        for i in 0..<7 {
            let a = Double(i)*0.8
            g.oval(14*cos(a),-17-6*sin(a),7,7,paint(i>4 ? 0xf4c999 : 0xffefcd))
        }
        var neck = g.placed(13,-15,1,0.93-1.14*lift+0.04*sin(phase*8))
        neck.oval(6,-1,10,7,ink)
        neck.oval(14,1,6,5,ink)
        neck.bar(5,-5,0,-12,4)
        neck.dot(10,-3,1.3,.white)
        neck.oval(5,-7,5,3,paint(0xffe5bd))
    }
}

private extension GraphicsContext {
    func meadowDen(_ t: Double, _ age: Double?) {
        // A kit follows one firefly. The ears turn first, then the head.
        let phase = t*0.61, turn = sin(phase)
        var fox = self
        fox.fall(age,841)
        fox = fox.placed(939,565,1.12)
        let rust = paint(0xb6443c), coral = paint(0xf07640), cream = paint(0xffe7bb)
        fox.oval(16,11,106,14,ink.opacity(0.58))
        fox.oval(20,-22,73,44+1.8*sin(2.4*t),rust)
        var tail = Path()
        tail.move(to:CGPoint(x:83,y:-46))
        tail.addCurve(to:CGPoint(x:-71,y:-9),control1:CGPoint(x:121,y:31),control2:CGPoint(x:-50,y:40))
        tail.addCurve(to:CGPoint(x:83,y:-46),control1:CGPoint(x:-17,y:-5),control2:CGPoint(x:59,y:-67))
        fox.wash(tail,[coral,rust,paint(0x642340)],22,-25,25,20)
        var tuft = fox
        tuft.clip(to:tail)
        tuft.fill(polygon([(-75,-18),(-3,-16),(-18,-1),(-8,1),(-21,8),(-15,22),(-77,22)]),with:.color(cream))
        let head = fox.placed(-36,-47+4*turn,1,0.12*turn)
        for side in [-1.0,1.0] {
            let ear = head.placed(side*24,-25,1,side*(0.14+0.17*pow(max(0,sin(phase*3+side)),9)))
            ear.fill(polygon([(-17,5),(side*10,-38),(18,12)]),with:.color(coral))
            ear.fill(polygon([(-10,4),(side*9,-27),(12,8)]),with:.color(ink))
        }
        head.oval(0,-4,42,35,coral)
        for side in [-1.0,1.0] {
            var cheek = head
            cheek.scaleBy(x:side,y:1)
            cheek.fill(polygon([(0,32),(-6,16),(16,6),(46,-4),(40,5),(49,6),(32,19)]),with:.color(cream))
            let eye = 0.55+4.2*min(1,10*(1+cos(t*1.07)))
            cheek.oval(18-side*3,-1,3.6,eye,ink)
            if eye>3 { cheek.dot(17-side*3,-2,1.1,.white) }
        }
        head.oval(-3,15,6,4,ink)
        var light = self
        light.fall(age,842)
        let p = CGPoint(x:819+35*sin(phase+1.1),y:481+24*sin(phase*1.6))
        glow(&light,at:p,radius:53,color:paint(0xc5fc46,0.74+0.18*cos(t*3)))
        light.dot(p.x,p.y,3.8,.white)
        for i in 0..<12 {
            let side = i%2 == 0 ? 1.0 : -1.0
            var stem = self
            stem.fall(age,i+843)
            stem = stem.placed(600+side*(388+199*grain(12+i)),682,0.41+grain(88+i),0.18*side+0.09*sin(0.97*t+Double(i)))
            stem.bar(0,0,0,-140,3,paint(0x207572))
            for j in 0..<5 {
                let s = j%2 == 0 ? 1.0 : -1.0
                let y = -139.0+Double(j)*14
                let petal = stem.placed(0,y,0.64+Double(j)*0.13,2.36*s)
                petal.leaf(26,14,[paint(0x433679),paint(0x9685f5),paint(0x91edff)])
            }
        }
    }
}

extension GraphicsContext {
    // The valley settles down from the far ridge toward the foot of the hill.
    // These lights are separate from the twenty story windows.
    func sleepingVillage(_ t: Double, progress: Double, fallAge: Double?) {
        for i in 0..<3 {
            let d = Double(i)
            var hill = self
            hill.fall(fallAge,856+i)
            let y = 546+54*d
            func elevation(_ x: Double) -> Double {
                y-14+11*sin(x/79+d*2.3)+max(0,x-410)*0.12
            }
            var ridge = stride(from:0.0,through:790,by:10).map { ($0,elevation($0)) }
            ridge += [(790,680),(0,680)]
            let slope = polygon(ridge)
            hill.wash(slope,[paint(0x413263),ink],0,y-25,0,y+58)
            for j in 0..<11 {
                let id = 11*i+j
                let x = 8+Double(j)*51+grain(id+12)*31
                if i>0 && x>430 { continue }
                let base = elevation(x)+3+grain(id+86)*6
                var house = self
                house.fall(fallAge,860+id)
                house = house.placed(x,base,0.49+d*0.29+grain(id)*0.21)
                let warm = min(1,max(0.05,(0.36+0.31*d+grain(id+254)*0.35-progress)*10))
                house.oval(0,7,23,4,ink.opacity(0.54))
                let rise = (j+i*2)%6 == 1 ? 19.0 : 0
                house.box(-16,-27-rise,32,34+rise,paint(0x191634))
                house.box(4,-27-rise,12,30+rise,paint(0x292044))
                house.box(8,-41-rise,5,19,ink)
                let peak = -44-rise*1.5
                house.fill(polygon([(-21,-26),(2,peak),(21,-26)]),with:.color(paint(0x18142f)))
                house.bar(-21,-26,2,peak,1.25,paint(0x9984c2))
                for side in [-8.0,8] {
                    house.box(side-2.5,-18-rise,5,9,honey.opacity(warm),2)
                }
                glow(&house,at:CGPoint(x:0,y:-12-rise),radius:24,color:honey.opacity(0.27*warm))
                if j%4 == 0 {
                    for k in 0..<4 {
                        let a = cycle(t/11+Double(k)/4+grain(id))
                        let puff = CGPoint(x:10+29*a+5*sin(6*a+t/4),y:-41-46*a)
                        glow(&house,at:puff,radius:6+17*a,color:.white.opacity(0.26*(1-a)*warm))
                    }
                }
            }
        }
    }
}

private extension GraphicsContext {
    func fishingLaunch(_ t: Double, _ age: Double?) {
        let x = 1590*cycle(0.663+t/111)-130
        var vessel = self
        vessel.fall(age,899)
        vessel = vessel.placed(x,536+4*sin(1.26*t),0.89,0.047*cos(1.26*t))
        let deck = polygon([(-87,-24),(-42,-20),(48,-20),(99,-34),(70,-4),(43,2),(-66,2)])
        vessel.wash(deck,[paint(0xe4584c),paint(0x9d3544),ink],0,-26,0,2)
        vessel.bar(-83,-23,49,-21,3,honey)
        vessel.bar(49,-21,98,-34,3,honey)
        vessel.box(-42,-51,75,30,paint(0xe38d5c),4)
        vessel.box(-48,-58,85,9,ink,4)
        for i in 0..<4 { vessel.box(-35+17*Double(i),-47,12,16,honey,2) }
        vessel.bar(0,-57,0,-111,4)
        vessel.bar(0,-102,-76,-24,1.5)
        vessel.bar(0,-102,76,-29,1.5)
        vessel.bar(-17,-86,14,-86,3)
        vessel.fill(polygon([(0,-109),(-30,-107+4*cos(t*2)),(0,-97)]),with:.color(paint(0xf96555)))
        for point in [CGPoint(x:0,y:-111),CGPoint(x:68,y:-31)] {
            glow(&vessel,at:point,radius:29,color:honey.opacity(0.79))
            vessel.dot(point.x,point.y,3,.white)
        }
        for i in 0..<17 {
            let k = Double(i), a = cycle(k/17+t/4)
            vessel.oval(-46-119*a,5+8*a+2*cos(k),7+12*a,1.6,.white.opacity(0.5*(1-a)))
            vessel.oval(33*sin(7*k+t),8+4*k,6+grain(i)*21,1.6,honey.opacity(0.48*(1-k/17)))
        }
    }
}

private extension GraphicsContext {
    func paperCranes(_ t: Double, _ age: Double?) {
        // Two crisp paper wings turn about different mountain folds.
        for i in 0..<5 {
            let k = Double(i), speed = 71+9*k
            let x = 1620*cycle(t/speed+[0.293,0.37,0.71,0.79,0.87][i])-210
            let a = k*2.35+t*(1.4+0.11*k)
            let y = 157+66*cos(k*2.08)+22*sin(t/5+k)-5*cos(a)
            var bird = self
            bird.fall(age,908+i)
            bird = bird.placed(x,y,[0.94,0.63,0.55,0.78,0.41][i],0.07*sin(a-0.41))
            let light = paint(0xfff6db), warm = paint(0xffb98f), shade = paint(0xaf586a)
            let back = 55+40*sin(a-0.43)
            bird.wash(polygon([(-18,0),(13,-13),(68,-back),(22,4)]),[warm,shade],45,-back,21,1)
            bird.fill(polygon([(-21,12),(-79,-35),(-5,-2),(38,0)]),with:.color(light))
            bird.fill(polygon([(2,12),(38,-44),(52,-39),(41,-31),(20,9)]),with:.color(warm))
            bird.fill(polygon([(38,-44),(63,-28),(42,-35)]),with:.color(ink))
            bird.wash(polygon([(-49,-8),(38,-1),(14,15),(-17,13)]),[warm,shade],-20,-13,0,12)
            let tip = -21-61*sin(a), fold = -17-18*cos(a)
            bird.fill(polygon([(-9,11),(-53,tip),(fold,-12),(14,9)]),with:.color(warm))
            bird.fill(polygon([(-53,tip),(-9,11),(-31,0)]),with:.color(shade))
            bird.wash(polygon([(-53,tip),(15,7),(12,-17)]),[light,warm],-32,tip,12,12)
        }
    }
}

private extension GraphicsContext {
    func pondLife(_ t: Double, _ age: Double?) {
        for i in 0..<3 {
            let k = Double(i)
            // The fish follows the tangent of its ellipse. Tail beats lag the hips.
            let a = t*(0.13+0.022*k)+2.1*k
            let x = 585+352*cos(a), y = 556+73*sin(a)
            var fish = self
            fish.fall(age,917+i)
            fish = fish.placed(x,y,1.16-k*0.2,atan2(73*cos(a),-352*sin(a)))
            fish.opacity = 0.81
            let wave = t*3.14+3*k
            let body = Path(ellipseIn:CGRect(x:-43,y:-16,width:93,height:32))
            let ivory = paint(0xffefca), red = paint(i==1 ? 0xffad35 : 0xff592f)
            var tail = fish.placed(-31,0,1,0.28*sin(wave))
            tail.fill(polygon([(2,9),(-25,4),(-25,-4),(2,-9)]),with:.color(ivory))
            tail = tail.placed(-23,0,1,0.55*sin(wave-0.9))
            for side in [-1.0,1.0] {
                tail.placed(0,0,1,-1.57+side*0.38).leaf(31,9,[red,ivory.opacity(0.43)])
                let turn = 2.35+0.22*sin(wave+side)
                fish.placed(18,12*side,1,side>0 ? -turn : turn-3.14).leaf(19,10,[red,ivory.opacity(0.64)])
            }
            fish.wash(body,[paint(0xb38570),ivory,paint(0xe7bea3)],0,-16,0,16)
            var marking = fish
            marking.clip(to:body)
            marking.oval(34,1,11,9,red)
            marking.oval(6,-9,15,16,red)
            marking.oval(-13,7,11,8,i==2 ? ink : red)
            marking.oval(-27,1,7,11,red)
            fish.oval(37,9,3,2,ink)
            fish.oval(37,-9,3,2,ink)
            fish.oval(0,0,24,2,.white.opacity(0.47))
            fish.bar(-23,4,12,4,1.3,.white.opacity(0.4))
        }
        // Willow fronds pivot progressively from their fixed stems.
        for i in 0..<19 {
            let right = i>=11, k = Double(i)
            let x = right ? 1035+21*(k-11) : k*25-10
            let length = (right ? 94.0 : 225.0)+80*grain(57+i)-(right ? 0 : x*0.65)
            var twig = self
            twig.fall(age,920+i)
            twig = twig.placed(x,-3,1,0.14+0.06*sin(t*0.68+k*0.42))
            let segment = length/10
            for j in 0..<10 {
                twig.rotate(by:.radians(0.028*sin(t*0.95-Double(j)*0.39+k*0.43)))
                twig.bar(0,0,0,segment,1.8,paint(0x10283f))
                twig.translateBy(x:0,y:segment)
                let direction = j%2 == 0 ? -1.0 : 1.0
                twig.placed(0,0,1,direction*2.75).leaf(25+segment,6,[paint(0x082137),paint(0x227976)])
            }
        }
    }
}

private extension GraphicsContext {
    func turtleReef(_ t: Double, _ age: Double?) {
        // A long glide between strokes, with a smaller recovery sweep.
        let phase = 2 * Double.pi * cycle(t/5)
        let stroke = sin(phase+0.56*sin(phase))
        let x = 1680*cycle(0.618+t/82)-240
        let y = 413+44*sin(t/8)+5*sin(phase-0.7)
        var turtle = self
        turtle.fall(age,945)
        turtle = turtle.placed(x,y,1.06,0.19*cos(t/8)+0.043*stroke)
        let mint = paint(0x93e6a5), forest = paint(0x125350), gold = paint(0xeccc76)
        func flipper(_ pivot: GraphicsContext, shadow: Bool) {
            var fin = Path()
            fin.move(to:CGPoint(x:6,y:-8))
            fin.addCurve(to:CGPoint(x:-85,y:47),control1:CGPoint(x:-11,y:-37),control2:CGPoint(x:-67,y:16))
            fin.addCurve(to:CGPoint(x:6,y:-8),control1:CGPoint(x:-74,y:50),control2:CGPoint(x:-16,y:33))
            pivot.wash(fin,[shadow ? forest : mint,forest,paint(0x0e383c)],-21,-17,-45,44)
            for j in 0..<7 {
                let d = Double(j)/7
                pivot.oval(-10-68*d,1+39*d*d,4-2*d,4-2*d,mint.opacity(0.42))
            }
        }
        flipper(turtle.placed(39,-7,0.97,1.09-0.57*stroke),shadow:true)
        flipper(turtle.placed(-60,4,0.54,-0.13+0.13*stroke),shadow:false)
        var head = turtle.placed(58,2,1,0.08*cos(phase))
        head.box(-20,-14,54,28,mint,10)
        head.oval(34,-6,28,21,mint)
        head.oval(36,-10,24,15,paint(0x4eab7c))
        head.oval(42,3,20,9,paint(0xf6d986))
        for j in 0..<4 { head.oval(16+5*Double(j),-15+4*cos(Double(j)*2),3,3,forest.opacity(0.69)) }
        head.dot(42,-10,7.4,forest)
        head.dot(44,-12,2.6,.white)
        head.bar(52,1,60,0,1.8,forest)
        turtle.oval(-6,3,80,19,gold)
        let shell = polygon([(-95,5),(-68,-22),(-43,-37),(-11,-43),(21,-38),(44,-27),(64,1),(1,9)])
        turtle.wash(shell,[paint(0x8add96),forest],0,-45,0,7)
        var tiles = turtle
        tiles.clip(to:shell)
        for j in 0..<12 {
            let x = -98.0+Double(j%6)*33+Double(j/6)*16, y = -37+Double(j/6)*27
            let tile = polygon([(x-15,y-8),(x,y-17),(x+15,y-8),(x+15,y+8),(x,y+17),(x-15,y+8)])
            tiles.wash(tile,[paint(j<6 ? 0xa4be50 : 0x46a27a),paint(0x155955)],x,y-15,x+4,y+13)
            tiles.stroke(tile,with:.color(gold.opacity(0.74)),lineWidth:1.5)
        }
        turtle.bar(-92,6,-20,10,4.2,mint)
        turtle.bar(-20,10,62,1,4.2,mint)
        flipper(turtle.placed(38,11,1,-0.42+0.56*stroke),shadow:false)
        for i in 0..<24 {
            let side = i%2 == 0 ? 1.0 : -1.0
            let h = 47+grain(600+i)*134
            var sponge = self
            sponge.fall(age,950+i)
            sponge = sponge.placed(600+side*(210+220*grain(i)),691,1,0.29*sin(Double(i)*2.7))
            let tint = paint(i%3 == 0 ? 0xff905a : 0xcc70c4)
            let tube = polygon([(-12,0),(-20,-h),(20,-h),(12,0)])
            sponge.wash(tube,[paint(0x29194e),tint,paint(0x753368)],-20,-h+24,17,-h-3)
            sponge.oval(0,-h,20,7,tint)
            sponge.oval(0,-h,14,4.7,paint(0x5a2556))
            for n in 0..<6 { sponge.dot(9*sin(Double(n)*4),-h+12+Double(n)*8,2.3,ink.opacity(0.3)) }
        }
    }
}

private extension GraphicsContext {
    func deepSky(_ t: Double, _ age: Double?) {
        // The star nursery drifts much more slowly than the meteors.
        var belt = self
        belt.fall(age,1001)
        belt = belt.placed(548+36*sin(t/192),150,1,-0.35)
        belt.blendMode = .plusLighter
        for i in 0..<28 {
            let x = Double(i)*38-560
            let y = 64*grain(i+147)-32
            glow(&belt,at:CGPoint(x:x,y:y),radius:61+grain(i)*94,
                 color:paint(i%3 == 0 ? 0x3385c7 : 0x813ba7,0.135))
        }
        for i in 0..<244 {
            let u = 1180*grain(i+590)-590
            let v = 116*(grain(i+987)-grain(i+611))
            belt.dot(u,v,0.46+0.75*grain(i),.white.opacity(0.46+0.17*cos(t*0.5+u)))
        }
        // Big Dipper, linked only during the occasional tracing pass.
        let dipper: [(Double,Double)] = [(75,54),(143,65),(191,98),(253,105),(329,83),(320,140),(266,152)]
        let order = [0,1,2,3,4,5,6,3]
        let moment = cycle((t+6)/37)*37
        var group = self
        group.fall(age,1002)
        for (i,p) in dipper.enumerated() {
            let (x,y) = p
            let flash = 0.5+0.5*cos(t*0.83+Double(i))
            glow(&group,at:CGPoint(x:x,y:y),radius:18,color:.cyan.opacity(0.52+0.22*flash))
            group.dot(x,y,2.4,.white)
            group.bar(x-5,y,x+5,y,0.8,.white)
            group.bar(x,y-5,x,y+5,0.8,.white)
            let q = dipper[order[i+1]]
            let f = min(1,max(0,(moment-Double(i)*0.71)/0.71))
            group.bar(x,y,x+(q.0-x)*f,y+(q.1-y)*f,1.4,.cyan.opacity(0.43*min(1,max(0,(10-moment)/3))))
        }
    }
}

private extension GraphicsContext {
    func railTown(_ t: Double, _ age: Double?) {
        for i in 0..<24 {
            let h = 24+101*grain(881+i)
            var house = self
            house.fall(age,1005+i)
            house = house.placed(Double(i)*53,491-h)
            house.box(-28,0,56,h+132,paint(0x241e40))
            house.fill(polygon([(-32,0),(0,-28),(32,0)]),with:.color(paint(0x161630)))
            house.bar(-31,0,0,-28,2,paint(0x745077))
            for j in 0..<6 {
                let bright = grain(i*7+j)
                if bright>0.43 {
                    let x = Double(j%3)*15-18, y = Double(j/3)*22+10
                    house.box(x,y,7,13,honey.opacity(bright*0.78),2)
                }
            }
        }
        for i in 0..<5 {
            let x = Double(i)*266+40
            var lamp = self
            lamp.fall(age,1030+i)
            lamp.bar(x,516,x,411,5)
            lamp.bar(x-11,411,x+11,411,4)
            lamp.box(x-7,394,14,17,honey,3)
            lamp.fill(polygon([(x-12,394),(x,382),(x+12,394)]),with:.color(ink))
            let light = 0.43+0.06*cos(t*1.5+x)
            glow(&lamp,at:CGPoint(x:x,y:404),radius:56,color:honey.opacity(light))
        }
    }
}

private extension GraphicsContext {
    func lanternHarbor(_ t: Double, _ age: Double?) {
        // Two stepped shores frame a quiet opening in the middle of the lake.
        for j in 0..<2 {
            let dir = j == 0 ? 1.0 : -1.0
            var bank = self
            bank.fall(age,1040+j)
            bank = bank.placed(j==0 ? 0 : 1200,443)
            bank.scaleBy(x:dir,y:1)
            let land = polygon([(0,-52),(63,-38),(183,-47),(246,-29),(343,-14),(407,4),(0,16)])
            bank.wash(land,[paint(0x311731),paint(0x100e29)],0,-56,0,16)
            for i in 0..<3 {
                let s = [1.0,0.61,0.38][i] * (j == 0 ? 1 : 0.77)
                let x = [126.0,260,347][i]
                var pagoda = self
                pagoda.fall(age,1042+j*3+i)
                pagoda = pagoda.placed(j==0 ? x : 1200-x,411+Double(i)*12,s)
                for level in 0..<3 {
                    let y = -52.0*Double(level), w = 51.0-Double(level)*9
                    pagoda.box(-w,y-55,2*w,57,paint(0x371631))
                    for a in -2...2 {
                        let u = Double(a)*w*0.37
                        pagoda.box(u-0.114*w,y-34,0.228*w,21,paint(0xff9957,0.91),1)
                        pagoda.bar(u,y-34,u,y-13,1.7,paint(0xad4541))
                    }
                    pagoda.box(-w-6,y-9,w*2+12,5,paint(0x9b3f4f))
                    var roof = Path()
                    roof.move(to:CGPoint(x:-w-24,y:y-56))
                    roof.addQuadCurve(to:CGPoint(x:0,y:y-86),control:CGPoint(x:-w+9,y:y-39))
                    roof.addQuadCurve(to:CGPoint(x:w+24,y:y-56),control:CGPoint(x:w-9,y:y-39))
                    roof.addQuadCurve(to:CGPoint(x:-w-24,y:y-56),control:CGPoint(x:0,y:y-20))
                    pagoda.wash(roof,[paint(0x87354c),paint(0x190e2a)],0,y-85,0,y-46)
                    pagoda.stroke(roof,with:.color(paint(0xeda254,0.64)),lineWidth:1.8)
                    for side in [-1.0,1.0] {
                        let light = CGPoint(x:(w+14)*side,y:y-34+sin(t*1.7+side))
                        pagoda.bar(light.x,y-48,light.x,light.y,1.7,ink)
                        pagoda.oval(light.x,light.y,4.5,7,paint(0xff7535))
                        glow(&pagoda,at:light,radius:17,color:honey.opacity(0.65))
                    }
                }
                pagoda.bar(0,-186,0,-218,3,paint(0xffaf55))
                pagoda.dot(0,-205,5,honey)
            }
        }
        for i in 0..<7 {
            let x = 107+Double(i)*161
            var shimmer = self
            shimmer.fall(age,1052+i)
            for j in 0..<26 {
                let d = Double(j)/26, pulse = sin(t*1.46+Double(j)*2.3+x)
                let width = (7+27*d)*(1+0.42*pulse)
                let light = (0.64-0.57*d)*(i==3 ? 0.19 : 1.0)
                let u = x+18*pulse+(grain(172+j+i)-0.5)*91*d
                shimmer.oval(u,463+208*d, width,1+2*d,paint(j%3==0 ? 0xffbd62 : 0xff633c,light))
            }
        }
    }
}
