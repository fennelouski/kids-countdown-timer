#include <metal_stdlib>
using namespace metal;

struct IO { float4 position [[position]]; float2 uv; };
struct Trail { float4 scene; float4 finish; float4 tint; float4 heroBounds; float4 rope; float4 pose; float4 spool; };
vertex IO fuse_vertex(uint vid [[vertex_id]]) {
    float2 uv = float2(float((vid << 1) & 2), float(vid & 2));
    return { float4(uv * 2.0 - 1.0, 0, 1), uv };
}
float inkMask(float d) { return 1.0 - smoothstep(-0.003,0.004,d); }
float hashF(float x) { return fract(sin(x*91.7331)*17694.3463); }
// Arc-length coordinates stay fixed on the fibers as the burn advances.
float4 artwork(float2 p, constant Trail &u, texture2d<float> hero) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 uv = float2(p.x,-p.y) / u.rope.yz + .5;
    if (any(uv < 0.) || any(uv > 1.)) return float4(0.);
    return hero.sample(linearSampler, u.heroBounds.xy + uv * u.heroBounds.zw);
}
struct CordIO { float4 position [[position]]; float2 uv; float2 normal; float2 point; };
vertex CordIO fuse_rope_vertex(uint v [[vertex_id]], constant Trail &u [[buffer(0)]],
                               device const float4 *path [[buffer(1)]]) {
    uint i = v / 2;
    float4 knot = path[i];
    float side = (v & 1u) ? 1.0 : -1.0;
    float2 p = knot.xy + knot.zw * (side * .035);
    // Extend the cut face beneath the painting, without adding any time
    // to the visible burn or moving the ember past the silhouette.
    float extra = i == uint(u.rope.x) ? .042 : 0.;
    p += float2(knot.w,-knot.z)*extra;
    float fraction = float(i)/u.rope.x + extra/u.tint.w;
    return {float4(p.x/u.scene.x,p.y,0,1),float2(fraction,side),knot.zw,p};
}

// FuseMaterial IDs. The cut face, halo and individual sparks share a palette.
struct Flame { float3 glow; float3 spark; float3 bright; };
Flame flame(uint material) {
    switch (material) {
        case 1: return {float3(.07,.35,1.),float3(.06,.88,1.),float3(.62,.94,1.)};
        case 2: return {float3(.92,.035,.32),float3(1.,.21,.65),float3(1.,.67,.88)};
        case 3: return {float3(.015,.68,.39),float3(.32,1.,.42),float3(.88,1.,.42)};
        default: return {float3(1.,.22,.018),float3(1.,.57,.055),float3(1.,.94,.56)};
    }
}

fragment float4 fuse_rope_fragment(CordIO in [[stage_in]], constant Trail &u [[buffer(0)]],
                                   texture2d<float> hero [[texture(0)]]) {
    // Anchor the braid to the final contact across timer adjustments.
    float s = (in.uv.x - u.spool.x / u.spool.y) * u.tint.w;
    float remaining = (in.uv.x-u.scene.y)*u.tint.w;
    float y = in.uv.y * 1.93;
    float rim = abs(y);
    float dome = sqrt(saturate(1.-y*y));
    uint material = uint(u.rope.w);
    float arc = asin(clamp(y,-.999,.999));
    float ridge, fibers;
    float3 cord, gloss;
    // Texture follows distance along the rope, so it stays put as the end burns away.
    if (material == 1) {
        // Two interlaced strands with alternating over-under crossings.
        float a = 72.*s + 2.5*arc, b = 72.*s - 2.5*arc;
        float over = smoothstep(-.17,.17,cos(a*.5)*cos(b*.5));
        ridge = .5 + .5*mix(cos(b),cos(a),over);
        fibers = .04*mix(sin(b*5.),sin(a*5.),over);
        cord = mix(float3(.035,.16,.42),mix(float3(.48,.68,1.),float3(.56,1.,1.),over),ridge);
        gloss = float3(.21,.28,.34);
    } else if (material == 2) {
        // Broad satin wraps with a fine metallic selvedge.
        float wrap = fract(8.5*s - .28*y);
        ridge = smoothstep(.0,.14,wrap)*(1.-smoothstep(.77,1.,wrap));
        fibers = .025*sin(31.*y+4.*wrap);
        cord = mix(float3(.38,.015,.14),float3(1.,.23,.53),ridge);
        cord = mix(cord,float3(1.,.81,.48),1.-smoothstep(.025,.085,abs(wrap-.16)));
        gloss = float3(.32,.26,.31)*pow(saturate(1.-abs(y-.23)),3.);
    } else if (material == 3) {
        // Curved overlapping plates with a mint lip and a recessed seam.
        float plate = fract(13.*s + .42*dome);
        ridge = smoothstep(.0,.16,plate)*(1.-smoothstep(.42,1.,plate));
        fibers = .032*cos(13.*arc);
        cord = mix(float3(.012,.21,.19),float3(.1,.88,.53),ridge);
        cord = mix(cord,float3(.81,1.,.53),1.-smoothstep(.025,.13,abs(plate-.19)));
        gloss = float3(.12,.23,.18);
    } else {
        float twist = 94.*s + 2.7*arc;
        fibers = sin(5.*twist + 1.6*sin(51.*s))*.045 + sin(9.*twist)*.026;
        ridge = .5+.5*cos(twist);
        cord = mix(float3(.44,.21,.085),float3(1.,.79,.46),sqrt(ridge));
        gloss = float3(.18,.15,.11);
    }
    float radius = .96+.055*ridge+fibers*.26;
    float edge = max(.045,fwidth(y)*.66);
    float coverage = 1.-smoothstep(radius-edge,radius+edge,rim);
    float light = .42 + .53*dome + .23*y*dot(in.normal,float2(-.48,.87));
    cord *= light + fibers;
    cord += gloss*pow(ridge,4.)*dome;
    float heat = 1.-smoothstep(.003,.085,remaining+fibers*.15);
    Flame fire = flame(material);
    cord = mix(cord,mix(fire.glow,fire.bright,ridge),heat);
    float shadow = .48*(1.-smoothstep(.85,1.86,rim));
    float alpha = mix(shadow,1.,coverage)*smoothstep(-.004,.003,remaining);
    alpha *= 1. - artwork(in.point,u,hero).a;
    return float4(mix(float3(.022,.009,.006),cord,coverage),alpha);
}

struct EmberIO { float4 position [[position]]; float2 local; float energy; float core; float hue; };
vertex EmberIO fuse_ember_vertex(uint n [[vertex_id]], uint i [[instance_id]],
                                constant Trail &u [[buffer(0)]], device const float4 *path [[buffer(1)]]) {
    constexpr float2 corners[6]={float2(-1,-1),float2(1,-1),float2(1,1),float2(-1,-1),float2(1,1),float2(-1,1)};
    float2 q = corners[n];
    float key = float(i)*5.13 + fmod(u.finish.z,991.);
    float period = .31 + .43*hashF(key+.9);
    float cycle = u.scene.z/period + hashF(key);
    float seed = key+floor(cycle)*13.7;
    float time = i == 0 ? 0. : fract(cycle)*period;
    // Sample where the head was at emission so flying sparks don't slide
    // around bends with the rope. Acceleration is in screen coordinates.
    float birth = u.scene.y-time*u.finish.w;
    float f = saturate(birth)*u.rope.x;
    uint j = min(uint(f),uint(u.rope.x)-1);
    float2 tip = mix(path[j].xy,path[j+1].xy,f-float(j));
    float2 p;
    float energy;
    if (i == 0) {
        float flicker = u.finish.y > .5 ? 1. : 1.+.063*sin(37.*u.scene.z)+.04*sin(71.*u.scene.z);
        p = tip + q*.143*flicker;
        energy = 1.;
    } else {
        float angle = 6.283185*hashF(seed+1.37);
        float speed = .16+.68*hashF(seed+2.7);
        float2 velocity = float2(cos(angle),sin(angle))*speed+float2(0,.19);
        float2 gravity = float2(0,-1.32);
        float2 direction = normalize(velocity + gravity*time + float2(.00001,0));
        float2 offset = velocity*time+.5*gravity*time*time;
        float life = time/period;
        energy = (1.-smoothstep(.21,.91,life))*step(0.,birth)*(.55+.45*hashF(seed+3.5));
        float width = .0038+.004*hashF(seed+4.1);
        p = tip + offset + direction*(q.x*(width+.021*speed)) + float2(-direction.y,direction.x)*q.y*width;
    }
    p.x /= u.scene.x;
    return {float4(p,0,1),q,energy,i == 0 ? 1. : 0.,hashF(seed+6.1)};
}
fragment float4 fuse_ember_fragment(EmberIO in [[stage_in]], constant Trail &u [[buffer(0)]]) {
    Flame fire = flame(uint(u.rope.w));
    float r = length(in.local);
    if (in.core > .5) {
        float hot = 1.-smoothstep(.075,.23,r);
        float3 color = mix(fire.glow,mix(fire.bright,float3(1.),.72),hot);
        float halo = exp(-r*3.7)*(1.-smoothstep(.74,1.,r));
        return float4(color,saturate(halo+hot));
    }
    float3 color = mix(fire.glow,mix(fire.spark,fire.bright,in.hue),sqrt(in.energy));
    return float4(color,(1.-smoothstep(.18,1.,r))*in.energy);
}

fragment float4 fuse_fragment(IO in [[stage_in]], constant Trail &u [[buffer(0)]],
                             texture2d<float> hero [[texture(0)]],
                             texture2d<float, access::read> pile [[texture(1)]]) {
    float2 p=(in.uv-.5)*2.0*float2(u.scene.x,1.0);
    float done=u.finish.x;
    uint id=uint(u.scene.w+.5);
    float3 accent=u.tint.xyz;
    float3 ink=float3(.027,.040,.063)+accent*.030;
    float3 sky=ink+accent*.14+float3(.037,.030,.059);
    float3 c=mix(ink,sky,smoothstep(-.79,.41,p.y));
    float lighthouse=exp(-length((p-float2(.012,-.050))*float2(.84,.99))*2.8);
    c+=accent*lighthouse*.135;
    float ground=-.48+.07*cos(p.x*3.04+float(id)*.71);
    c=mix(c,ink*.80,inkMask(p.y-ground)*.43);
    c-=c*.42*exp(-length((p-float2(0,-.73))*float2(1.22,9.1)));
    float2 st=floor((p+.07)*39.);
    float n=dot(st,float2(17.7,65.1));
    float2 star=fract((p+.07)*39.)-float2(hashF(n),hashF(n+2.));
    c+=float3(.64,.82,1.)*(1.-smoothstep(.01,.10,length(star)))*step(.85,hashF(n+6.))*smoothstep(-.54,-.22,p.y)*.31;
    float wake=done<0.?0.: u.finish.y>.5 ? .86 : mix(.72,1.,exp(-done*1.6))*smoothstep(0.,.3,done);
    // A real bundled image texture, not a procedurally drawn stand-in. Fit the
    // authored texture without stretching; transparent perimeter blends over the scene.
    // UV origin is top-left, while our trail coordinates run bottom-to-top.
    // Inverse of the finish pose. The rope mask uses the resting silhouette.
    float2 local = p;
    if (done > 0. && u.finish.y < .5) {
        float2 rel = p - u.pose.xy;
        local = float2(dot(rel, u.pose.zw), rel.y * u.pose.z - rel.x * u.pose.w);
    }
    // A warm, expanding pressure wave behind the cutout. No full-screen flash.
    float impact = done - (done >= 1.85 ? 1.85 : 0.) - .09;
    if (impact > 0. && impact < 1.25 && u.finish.y < .5) {
        float r = length(local);
        float a = atan2(local.y, local.x);
        float front = 1.95*(1.-exp(-2.65*impact));
        float envelope = smoothstep(0.,.08,impact)*(1.-smoothstep(.24,1.25,impact));
        float ribs = pow(abs(sin(17.*a + 1.6*sin(7.*a))), 8.);
        float halo = exp(-8.*abs(r-front));
        float rays = (1.-smoothstep(.2,front+.3,r))*(.32+.68*ribs);
        c += mix(accent,float3(1.,.78,.39),.54)*envelope*(.39*halo+.73*rays);
    }
    float4 art = artwork(local,u,hero);
    c = c * (1.0 - art.a) + art.rgb;
    c += accent * wake * lighthouse * .045;
    float grain=(hashF(dot(floor(in.uv*float2(1547.,921.)),float2(23.7,11.75)))-.5)*.014;
    c = clamp(c+grain,0.,1.);
    if (u.spool.z > 0.) {
        float4 loops = pile.read(uint2(in.position.xy));
        c = loops.rgb + c * (1. - loops.a);
    }
    return float4(c,1.);
}

struct Spark { float2 xy; float size; float spin; float opacity; };
Spark burst(uint id, uint i, float age, uint layer) {
    // First release is bold; smaller echo and pin-light layers continue out
    // from the hero without looping or reusing the same particle paths.
    float delay = layer == 0 ? 0.0 : layer == 1 ? 1.85 : 4.12;
    delay += (layer == 0 ? .11 : .47)*hashF(float(i)*3.33+7.2);
    float localAge=age-delay;
    float k=float(i), j=hashF(k*4.7+3.1);
    float a=hashF(k+2.7)*6.283185;
    float2 d=float2(cos(a),sin(a));
    float life=clamp(localAge,0.,3.4), f=1.-exp(-life*(1.3+j*.64));
    float size=.023+j*.020, spin=a+life*(j-.5)*6.;
    float opacity=(1.-smoothstep(1.72,3.37,life))*smoothstep(0.,.12,life);
    float2 offset=d*f*(.28+j*.91);
    switch(id) {
        case 0: { float n=max(0.,life-(i%2==0?0.:.32)); offset=d*(1.-exp(-n*2.8))*(.50+j*.82)+float2(0,-n*n*.11); break; }
        case 1: offset=d*f*(.62+j*.89)+float2(life*.15,-life*life*(.02+j*.055)); break;
        case 2: offset=float2(d.x*f*(.55+j*.46)+sin(life*3.3+k)*life*.048,(.16+j*.34)*life); size*=.55; break;
        case 3: { float m=.04+life*(.44+j*.38); offset=d*(m>.73?.73-(m-.73)*.76:m); size*=.72; break; }
        case 4: { float v=a+life*(.7+j*.78); offset=float2(cos(v)*f*(.7+j*.85),sin(v)*f*.68+life*.13); size*=1.4; spin=v; break; }
        case 5: offset=float2(d.x*f*(.53+j*.88),abs(d.y)*f*.63-life*life*.15); offset.y=-.51+abs(offset.y+.51); break;
        case 6: offset=float2(d.x*f*(.22+j*.72), f*(.25+j*.95)); size*=smoothstep(0.,.67,life); break;
        case 7: { float v=a+life*2.47+(i%2==0?0.:.12); offset=float2(cos(v),sin(v))*life*(.18+j*.21); size*=.77; break; }
        case 8: offset=float2(d.x*f*(1.1+.43*j),d.y*f*(.11+.52*fract(k*.23))+sin(life*2.+k)*f*.15); break;
        case 9: offset=float2(d.x*f*.83,d.y*f*.59+life*.032); size*=.45+f*1.15; spin=a+life*.32; break;
        case 10: { float h=a, hsin=sin(h); float2 heart=float2(.045*hsin*hsin*hsin*11.,(.72*cos(h)-.29*cos(2.*h)-.14*cos(3.*h)-.06*cos(4.*h))*.62);
            offset=mix(d*f*.80,heart,smoothstep(.32,1.32,life)*(1.-smoothstep(1.71,2.73,life))); size*=.56; break; }
        case 11: offset=float2(sin(life*(1.3+j)+k)*f*.22,life*(.21+j*.32)); size*=.48; break;
        case 12: offset=float2((-.28+j*1.35)*f+life*.19,d.y*f*.45+life*.057+sin(k+life)*f*.13); size*=.57; break;
        case 13: offset=d*f*(.23+j*1.17); spin=a; size*=.60; break;
        case 14: offset=(i%8==0) ? float2(0) : float2(d.x*f*.93,abs(d.y)*f*.61-life*life*.16); size*=i%8==0 ? life*(4.+j*4.) : .62; break;
        case 15: { float q=max(0.,life-float(i%4)*.12); offset=float2(d.x*f*.75,abs(sin(q*3.1))*exp(-q*.68)*(.26+j*.83)); break; }
        case 16: offset=d*(.22+j)*f; size*=.33+life*(.7+j); opacity*=1.-smoothstep(.97+j*.25,2.6+j*.16,life); break;
        case 17: offset=float2((d.x+float(i%2)*.18)*f*.82,abs(d.y)*f*.58-life*life*.14); spin=life*9.+j*9.; break;
        case 18: offset=floor(d*f*float2(13.,11.))*.066; spin=0.; break;
        case 19: offset=float2(d.x*f*.78+life*.22, d.y*f*.53-life*.16+sin(life*4.+k)*f*.12); spin=a+sin(life*4.+k); break;
        case 20: offset=float2(d.x*f*.99, d.y*f*.62-life*.14)+float2(sin(k+life*3.7),cos(k+life*3.7))*f*.15; size*=1.25; break;
        case 21: { float q=max(0.,life-(float(i)*.020)); offset=d*(1.-exp(-q*2.3))*(.28+j*.79); spin=a+min(q*2.7,1.4); break; }
        case 22: offset=float2(d.x*life*(.16+j*.16),-.39*f+sin(k*1.7+life*2.3)*f*.11); spin=life*12.; break;
        case 23: offset=float2(d.x*.91*f,floor((d.y*f*.44-life*life*.12)*12.)*.084); spin=floor(life*6.)*.19; break;
        case 24: { float g=a+life*.57*(1.-smoothstep(1.0,1.95,life)); offset=float2(cos(g),sin(g))*(.52+j*.18)*f; size*=1.1; spin=g; break; }
        case 25: offset=float2(d.x*f*1.16,d.y*abs(d.y)*f*.75-life*life*.12); size*=.57+j*.85; break;
        case 26: {
            // The last flurry circles the snow house outside its silhouette.
            float g=a+life*(2.1+j);
            float radius = layer == 2 ? .91+j*.31 : .08+j*.228;
            offset=float2(cos(g),sin(g))*radius*f;
            size*=.38;
            break;
        }
        case 27: offset=i%2==0 ? float2(d.x*f*.34,-life*.23) : float2(d.x*f*.95,abs(d.y)*f*.29-life*life*.105); size*=i%2==0?.48:.91; break;
        case 28: {
            // The last egg sparks need room after the echo layer contracts.
            float reach = layer == 2 ? 1.04 : .61;
            offset=float2(d.x*f*reach,abs(d.y)*f*.58-life*life*.12);
            spin=life*8.4+a;
            break;
        }
        case 29: offset=float2(d.x*f*(.48+j*.52),abs(d.y)*f*.51-life*life*.09); spin=life*10.3; break;
        case 30: offset=float2(d.x*f*(.71+j*.47),abs(d.y)*f*.62-life*life*.12); spin=life*(4.+j*8.); break;
        case 31: offset=float2(d.x*f*.84 + sin(life*4.+k)*f*.14, d.y*f*.73-life*.19); size*=.74; break;
    }
    if(life<.06) offset*=life/.06;
    if(layer == 1) {
        float pin = .14*sin(float(id)*.9+k)*f;
        // Wide secondary bloom lifts off the first wave's axis.
        float2 broad=float2(0.86*offset.x+0.52*offset.y,-0.52*offset.x+0.86*offset.y);
        offset = float2(broad.x*1.10+pin,broad.y*.93+.23*f);
        size*=1.06; spin+=.38; opacity*=.90;
    } else if(layer == 2) {
        // The late layer stays nearer the subject to avoid an overpowering reset.
        offset=float2(offset.x*.78+.17*cos(a*1.7)*f,offset.y*.64-.19*f);
        size*=.82; spin-=.37; opacity*=.78;
    }
    return {offset,size,spin,opacity*step(0.,localAge)*(1.-smoothstep(6.30,7.0,age))};
}
struct ParticleIO { float4 position [[position]]; float2 local; float shade; float opacity; float hue; uint id [[flat]]; uint layer [[flat]]; };
vertex ParticleIO fuse_spark_vertex(uint n [[vertex_id]], uint i [[instance_id]], constant Trail &u [[buffer(0)]]) {
    constexpr float2 corners[6]={float2(-1,-1),float2(1,-1),float2(1,1),float2(-1,-1),float2(1,1),float2(-1,1)};
    float2 corner=corners[n];
    uint style=uint(u.scene.w+.5);
    uint layer = i < 76 ? 0 : i < 126 ? 1 : 2;
    // Preserve the original 18 quiet trailing paths after both larger releases.
    uint pathID = layer == 2 ? i - 66 : i;
    Spark s=burst(style,pathID,u.finish.x,layer);
    float2 local=float2(cos(s.spin)*corner.x+sin(s.spin)*corner.y,-sin(s.spin)*corner.x+cos(s.spin)*corner.y);
    float waveAge = u.finish.x - (layer == 0 ? 0. : 1.85);
    if (layer < 2) {
        s.xy *= float2(1.29,1.12);
        s.xy += u.pose.xy * (1.-smoothstep(.12,.65,waveAge));
        s.size *= 1.42;
    } else {
        // Let the artwork settle unobscured as the last sparks drift away.
        s.opacity *= smoothstep(.29, .58, length(s.xy));
    }
    float2 p=s.xy+corner*s.size;
    p.x/=u.scene.x;
    return {float4(p,0,1),local,.67+.33*sin(float(pathID)*2.71+u.finish.x*3.),s.opacity,fract(float(pathID)*.618),style,layer};
}
float tile2(float2 p,float2 sz) { return max(abs(p.x)-sz.x,abs(p.y)-sz.y); }
fragment float4 fuse_spark_fragment(ParticleIO in [[stage_in]], constant Trail &u [[buffer(0)]]) {
    float2 p=in.local;
    float l=length(p), a=atan2(p.y,p.x), hue=in.hue;
    float d=l-.49, gleam=.22;
    float3 color=mix(u.tint.xyz,float3(1.,.93,.68),.57);
    switch(in.id) {
        case 0: d=l-(.60+.22*cos(a*5.)); break;
        case 1: { float branch=abs(sin(a*3.))*l; d=max(branch-.081,l-.87); color=float3(.77,.93,1.); break; }
        case 2: d=l-.43; gleam=.72; break;
        case 3: d=l-.53; color=mix(float3(.50,.61,.76),float3(1.),pow(saturate((p.y-p.x)*.58+.43),4.)); break;
        case 4: d=max(abs(p.y-.23*sin(p.x*5.8))-.11,abs(p.x)-.90); color=mix(float3(.99,.21,.17),float3(1,.72,.29),hue*.6); break;
        case 5: d=min(tile2(p,float2(.39,.31)),max(abs(p.x)-.85,abs(p.y)-(abs(p.x)-.23)*.78)); break;
        case 6: d=l-(.55+.18*cos(a*5.)); if(l<.19)color=float3(1,.79,.25); break;
        case 7: d=min(length(p-float2(.33,0.))-.33,length(p+float2(.27,0.))-.27); break;
        case 8: d=tile2(p,float2(.57,.57)); color=mix(u.tint.xyz,float3(1),pow(saturate((p.x+p.y)*.64+.59),5.)); break;
        case 9: d=length(p*float2(1.5,.83))-.72; color=float3(.97,.93,.81); break;
        case 10: d=l-.39; gleam=.56; break;
        case 11: d=(abs(p.x)+abs(p.y))-.74; color=mix(float3(1,.31,.10),float3(1,.80,.23),in.opacity); break;
        case 12: d=min(tile2(p-float2(0,-.26),float2(.075,.43)),length((p-float2(0,.24))*float2(.87,1.3))-.49); break;
        case 13: d=tile2(p,float2(.83,.098)); color=float3(.90,.97,1.); break;
        case 14: d=hue<.18 ? abs(l-.71)-.045 : length(p*float2(1.1,.75))-.41; color=float3(.45,.81,1); break;
        case 15: d=min(length(p-float2(.19,.09)),min(length(p+float2(.20,.02)),length(p-float2(-.12,.22))))-.34; color=float3(1,.91,.59); break;
        case 16: d=abs(l-.62)-.055; color=mix(float3(.48,.86,1.),float3(.92,.68,.98),hue); break;
        case 17: d=hue<.5 ? tile2(p,float2(.46,.46)) : length(p*float2(1.34,.77))-.53; color=hue<.5?float3(1,.85,.33):float3(.86,.50,.20); break;
        case 18: d=tile2(p,float2(.49,.49)); color=mix(float3(.30,1,.75),float3(.67,.89,1.),hue); break;
        case 19: d=length(float2(p.x-.19*sin(p.y*3.),p.y*.58))-.42; color=float3(1,.97,.84); break;
        case 20: d=min(tile2(p+float2(0,.015),float2(.19,.68)),length(p-float2(.26,-.46))-.23); break;
        case 21: d=tile2(p,float2(.35,.67)); if(length(p-float2(0,.24))<.12 || length(p-float2(0,-.26))<.12) color=float3(.18,.22,.37); break;
        case 22: d=l-.58; if(sin(p.x*8.+p.y*6.)>.5) color=mix(color,float3(.89,.50,.73),.69); break;
        case 23: d=tile2(p,float2(.63,.51)); if(p.y>.03) color*=1.12; else color*=.72; break;
        case 24: d=min(tile2(p,float2(.53,.48)),length(p-float2(0,.51))-.20); d=max(d,-(length(p-float2(-.53,0))-.20)); break;
        case 25: d=(l/(1.+.29*sin(a*3.+1.4)))-.62; break;
        case 26: d=l-.35; color=float3(.90,.96,1.); break;
        case 27: d=hue<.52 ? (abs(p.x)+abs(p.y))-.63 : l-.54; color=hue<.52?float3(.8,.46,.23):float3(1.,.48,.68); break;
        case 28: d=tile2(p,float2(.45,.26)); color=float3(.96,.87,.72); break;
        case 30: d=tile2(p,float2(.56,.48)); color=mix(float3(1,.40,.26),float3(1,.85,.47),hue); break;
        case 31: d=abs(l-.57)-.061; color=mix(float3(.31,.92,.53),float3(1,.85,.48),hue); break;
        case 29: d=length(p/float2(.35+.39*abs(sin(u.finish.x*9.+hue*16.)),.66))-.82; color=mix(float3(.88,.55,.19),float3(1,.91,.49),in.shade); break;
    }
    if(in.id==4 || in.id==5 || in.id==7 || in.id==8 || in.id==20 || in.id==21 || in.id==23 || in.id==24 || in.id==25){
        float3 rainbow=.58+.42*cos(6.283185*(hue+float3(0.,.33,.66)));
        color=mix(color,rainbow,.67);
    }
    float fluff=in.layer==2 ? .82 : .94;
    float alpha=(inkMask(d)*fluff + exp(-max(d,0.)*8.)*gleam)*in.opacity*in.shade;
    return float4(color,clamp(alpha,0.,1.));
}
