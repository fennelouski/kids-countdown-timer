#include <metal_stdlib>
using namespace metal;

struct Vertex { float4 position,normal,pigment,surface,material; };
struct Uniforms {
    float4x4 viewProjection;
    float4 eyeTime, forwardAspect, rightProgress, upCelebration, tintScene, options, scenery;
    float textureID;
};
struct GeometryOut {
    float4 position [[position]];
    float3 world, normal;
    float4 material;
    float4 pigment, surface;
};
struct SkyOut { float4 position [[position]]; float2 uv; };

static float hash21(float2 p) {
    float3 q=fract(float3(p.xyx)*0.1031);
    q += dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
static float noise21(float2 p) {
    float2 f=fract(p),i=floor(p);
    float2 k=f*f*(3.0-2.0*f);
    return mix(mix(hash21(i),hash21(i+float2(1,0)),k.x),
               mix(hash21(i+float2(0,1)),hash21(i+1),k.x),k.y);
}
static float clouds(float2 p) {
    return noise21(p)*0.54+noise21(p*2.3)*0.26+noise21(p*4.9)*0.13+noise21(p*10.1)*0.07;
}
static float3 tonemap(float3 x) {
    x=max(0.0,x);
    return clamp((x*(2.51*x+0.03))/(x*(2.43*x+0.59)+0.14),0.0,1.0);
}
static float3 sunsetLight() { return normalize(float3(-0.48,0.16,0.86)); }
static float3 moonLight() { return normalize(float3(0.25,0.28,0.90)); }

vertex SkyOut countdown_sky_vertex(uint vid [[vertex_id]]) {
    float2 v = vid==0 ? float2(-1,-1) : vid==1 ? float2(3,-1) : float2(-1,3);
    return {float4(v,0.999999,1),v};
}

// One periodic 3D weather field per renderer. Bake the expensive erosion and
// sunlight integration once, then sample it from the actual moving camera.
static float lattice(int3 p, int period) {
    uint3 q = uint3(p) & uint(period-1);
    uint v = q.x*0x8da6b343u ^ q.y*0xd8163841u ^ q.z*0xcb1ab31fu;
    v = (v ^ (v >> 16)) * 0x7feb352du;
    v = (v ^ (v >> 15)) * 0x846ca68bu;
    return float(v ^ (v >> 16)) * (1.0 / 4294967296.0);
}

static float cloudNoise(float3 p, int period) {
    float3 q = p * float(period);
    int3 cell = int3(floor(q));
    float3 f = smoothstep(0., 1., fract(q));
    float2 planes;
    for (int z=0; z<2; ++z) {
        int3 a = cell + int3(0,0,z);
        planes[z] = mix(mix(lattice(a,period),lattice(a+int3(1,0,0),period),f.x),
                        mix(lattice(a+int3(0,1,0),period),lattice(a+int3(1,1,0),period),f.x),f.y);
    }
    return mix(planes.x,planes.y,f.z);
}

kernel void countdown_condense(texture3d<half,access::write> field [[texture(0)]],
                               uint3 id [[thread_position_in_grid]]) {
    float3 uv = (float3(id)+.5)/float3(field.get_width(),field.get_height(),field.get_depth());
    float3 p = uv * float3(1.,.078,1.) + float3(.17,.432,.23);
    float h = uv.y;
    float weather = cloudNoise(float3(p.x,.3,p.z),4);
    float turbulence = cloudNoise(p,64) - .5;
    p += float3(.015,.007,-.012)*turbulence;
    float billows = cloudNoise(p,8)*.47 + cloudNoise(p,16)*.27 + cloudNoise(p,32)*.13
                  + cloudNoise(p,64)*.075 + cloudNoise(p,128)*.055;
    float base = smoothstep(.015,.14,h);
    float threshold = .48 + (.5-weather)*.32 + .22*h*h;
    float density = smoothstep(threshold-.026,threshold+.06,billows)*base*(1.-smoothstep(.76,.99,h));
    field.write(half4(density),id);
}

constexpr sampler cloudSampler(coord::normalized, s_address::repeat, t_address::clamp_to_zero,
                               r_address::repeat, filter::linear);

kernel void countdown_sunlight(texture3d<half> field [[texture(0)]],
                               texture3d<half,access::write> lit [[texture(1)]],
                               uint3 id [[thread_position_in_grid]]) {
    float3 uv = (float3(id)+.5)/float3(field.get_width(),field.get_height(),field.get_depth());
    float3 step = sunsetLight()*float3(.006,.077,.006);
    float shadow = 0.;
    for (int i=0; i<14; ++i) {
        uv += step;
        shadow += float(field.sample(cloudSampler,uv,level(0)).r);
        step *= 1.09;
    }
    lit.write(half4(field.read(id).r,exp(-shadow*.38),0,1),id);
}

static float3 daylightClouds(float3 sky, float3 ray, float2 pixel, constant Uniforms& u, texture3d<half> volume) {
    if (ray.y <= .045) return sky;
    const int mode = int(u.scenery.y);
    float3 light = mode==2 ? float3(1.62,1.50,1.30) :
                   mode==4 ? float3(1.54,.75,.72) : float3(1.65,.60,.20);
    float3 shade = mode==2 ? float3(.19,.28,.42) :
                   mode==4 ? float3(.29,.13,.39) : float3(.22,.095,.16);
    float forward = pow(saturate(dot(ray,sunsetLight())),12.);
    float2 wind = float2(.00094,.00032)*u.eyeTime.w;
    float2 origin = u.eyeTime.xz/7200. + float2(.37,.81)*u.scenery.w + wind;
    float2 slope = ray.xz/ray.y;
    float2 base = origin + slope*((950.-u.eyeTime.y)/7200.);
    // A higher, sheared layer drifts more slowly across the field of view.
    float2 high = (origin - wind*.43 + slope*.36)*7.;
    float2 filaments = float2(high.x*.44 + high.y*.28, high.y*2.2);
    float ice = smoothstep(.52,.81,clouds(filaments+noise21(high)*1.6));
    sky = mix(sky,light*.73,ice*.095*smoothstep(.12,.55,ray.y));
    float2 spread = slope*.078;
    float transmission = 1.;
    float3 radiance = 0.;
    // Interleave samples across adjacent pixels to hide slicing on grazing rays.
    float jitter = hash21(pixel);
    int steps = ray.y < .32 ? 32 : 24;
    jitter = mix(jitter,.5,smoothstep(.15,.68,ray.y)*.84);
    for (int i=0; i<steps; ++i) {
        float h = (float(i)+jitter)/float(steps);
        float2 xz = base + h*spread;
        float2 sample = float2(volume.sample(cloudSampler,float3(xz.x,h,xz.y),level(0)).rg);
        float opacity = 1.-exp(-sample.x*3.6/(float(steps)*max(ray.y,.24)));
        float3 ambient = shade*(.72+.74*h);
        float3 scatter = ambient + light*sample.y*(.68+.42*h+forward*1.3);
        radiance += scatter*(transmission*opacity);
        transmission *= 1.-opacity;
        if (transmission < .008) break;
    }
    float air = smoothstep(.045,.24,ray.y)*.95;
    return mix(sky,sky*transmission+radiance,air);
}

static float3 skyRay(SkyOut in, constant Uniforms& u) {
    return normalize(u.forwardAspect.xyz+u.rightProgress.xyz*in.uv.x*u.forwardAspect.w*0.66
                     +u.upCelebration.xyz*in.uv.y*0.66);
}

static float3 skyRadiance(float3 cameraRay, constant Uniforms& u, bool volumetric) {
    const bool garden=u.tintScene.w>.5;
    const int mode=int(u.scenery.y);
    const bool night=garden || mode==3 || mode==5;
    const float t=u.eyeTime.w;
    const float3 sun=night ? moonLight() : sunsetLight();
    const float raySun=clamp(dot(cameraRay,sun),0.0,1.0);
    float horizon=pow(max(0.0,1.0-abs(cameraRay.y)*2.5),3.0);
    float zenith=smoothstep(-0.10,0.72,cameraRay.y);
    float3 high=night ? float3(0.014,0.044,0.105) : float3(0.06,0.066,0.23);
    float3 low=night ? float3(0.079,0.23,0.27) : float3(0.72,0.227,0.095);
    float3 haze=night ? float3(0.055,0.14,0.17) : float3(0.41,0.12,0.025);
    if(mode==2) { high=float3(0.051,0.24,0.49); low=float3(0.58,0.68,0.54); haze=float3(0.14,0.26,0.34); }
    else if(mode==3) { high=float3(0.027,0.072,0.23); low=float3(0.17,0.27,0.34); }
    else if(mode==4) { high=float3(0.20,0.08,0.39); low=float3(0.74,0.21,0.39); haze=float3(0.18,0.10,0.28); }
    else if(mode==5) { high=float3(0.020,0.045,0.17); low=float3(0.13,0.07,0.29); haze=float3(0.13,0.13,0.35); }
    // A fixed warmth and cloud phase per ride. Other scenes supply zeroes.
    float3 skyTint = 1.0 + u.scenery.z * float3(0.36, 0.06, -0.35);
    float3 color=(mix(low,high,zenith)+haze*horizon)*skyTint;
    const float3 warm=mode==2 ? float3(0.75,0.65,0.39) : mode==4 ? float3(0.65,0.18,0.29) : float3(0.83,0.17,0.025);
    if (!night) {
        color+=pow(raySun,28.0)*warm+pow(raySun,390.0)*(warm+0.25);
        color+=smoothstep(0.9984,0.99905,raySun)*(warm*3.8+0.35);
        if (volumetric) return color;
    }
    const float theta=atan2(cameraRay.x,cameraRay.z), alt=asin(cameraRay.y);
    float2 cloudUV=float2(theta*5.8+t*0.034+u.scenery.w*24.0,alt*15.9+t*0.002);
    // Fade between equivalent longitudes across the atan2 wrap.
    float density = clouds(cloudUV);
    if (theta > 2.55) {
        float wrapped = clouds(cloudUV - float2(2.0 * M_PI_F * 5.8, 0.0));
        density = mix(density, wrapped, smoothstep(2.55, M_PI_F, theta));
    }
    float cloud=smoothstep(0.51,0.68,density)*smoothstep(0.015,0.18,cameraRay.y);
    float horizonLight=pow(raySun,18.0);
    if (night) {
        float3 moon=float3(0.76,0.89,0.94);
        float resolution=0.99956;
        float moonDisc=smoothstep(resolution-0.00011,resolution+0.000025,raySun);
        float crater=0.78+clouds(cameraRay.xy*364.0)*0.36;
        color+=moon*pow(raySun,85.0)*0.18 + moon*moonDisc*crater*1.9;
        float2 starUV=float2((theta+3.14)*121.0,(alt+1.56)*158.0);
        float starMask=step(0.968,hash21(floor(starUV)));
        float r=length(fract(starUV)-0.5);
        float star=starMask*(1.0-smoothstep(0.04,0.25,r))*smoothstep(0.04,0.35,cameraRay.y);
        color+=star*float3(0.64,0.84,1.0)*(0.54+0.30*sin(t*1.34+hash21(floor(starUV))*50.0));
        color=mix(color,float3(0.108,0.25,0.32)*float3(1.0,0.9,1.0),cloud*0.29);
    } else {
        color=mix(color,mix(float3(0.12,0.106,0.25),warm*0.77,horizonLight),cloud*0.43);
    }
    return color;
}

// Light Show. Mirror the light field in the lake before adding the foreground
// stars. Positions are in clip-space units, with Y pointing up.
static float3 spectrum(float phase) {
    float3 c = .5 + .5*cos(phase + float3(0.,-2.0944,2.0944));
    return .018 + c*c;
}

static float glow(float x) { return 1./(1.+x*x); }

static float spark(float2 p) {
    float2 d = abs(p);
    return 1./(1.+dot(p,p)+40.*d.x*d.y);
}

static float starCharge(float i, float progress) {
    return smoothstep(0.,1.,progress*5.-i);
}

static float2 starCenter(float i, float t) {
    float x = i-2.;
    return float2(.225*x, -.41-.018*x*x + .016*sin(1.8*t+1.5*i));
}

static float3 starDust(float2 p, float t) {
    float2 cell = floor(p);
    float seed = hash21(cell);
    float2 offset = .2+.6*float2(hash21(cell+8.),hash21(cell-2.));
    float2 d = fract(p)-offset;
    float pulse = .68+.32*sin(36.*seed+t*(1.+seed));
    float3 tint = mix(float3(.27,.66,1.),float3(1.,.54,.84),seed);
    float size = .012 + .02*seed;
    return tint*pulse*(1.-smoothstep(0.,size+.018,length(d))
            + (seed>.89 ? 2.*spark(d*24.) : 0.));
}

// A pleated curtain with a hot lower edge and fine, drifting shafts above it.
static float3 curtain(float2 p, float t, float phase) {
    float x = p.x + .08*sin(6.*p.x+t*.47+phase);
    float wave = 3.8*x+.54*t+phase;
    float h = p.y - (.56 + .17*sin(wave) + .085*cos(7.*x-.35*t) - .23*p.x*p.x);
    float striation = noise21(float2((x+.15*h)*95.,t*.42));
    float3 hue = spectrum(x*3.5 + phase + .38*t + 4.5 + h*2.);
    float body = smoothstep(-.025,.045,h)*exp(-max(h,0.)*4.);
    float line = h-.035*sin(wave*2.);
    // Two glints chase the folds, leaving a fine trail in the curtain.
    float trail = fract((p.x-.29*t)*.79);
    float head = min(trail,1.-trail);
    float3 dust = starDust(float2(p.x-.23*t,line)*37.,t);
    float3 gleam = 6.*spark(float2(head,line)*42.) + glow(8.*line)*exp(-7.*(1.-trail))*dust;
    return hue*(.39*glow(h*6.)+body*(.42+striation*1.16)+.71*glow(h*45.))
           + (.34+hue)*(glow(190.*line)*(.74+glow(10.*head)) + gleam);
}

static float3 lightFan(float2 p, float t, float side, float progress) {
    float2 q = float2(side*p.x-.73,p.y+.575);
    float sweep = sin(.73*t+.42*side);
    float spread = .29+.11*cos(t*.51)+progress*.11;
    float angle = atan2(q.x,max(.001,q.y));
    float3 beams = 0.;
    for (int k=-2; k<=2; k++) {
        float f = float(k);
        float a = angle - (.26*sweep-.15+f*spread+.07*sin(f+t*.83));
        float3 hue = spectrum(4.4+side*.98+f*.77+.47*t);
        float width = .055+.022*cos(t+f);
        beams += hue*(.92*glow(a/width)+.92*glow(a*132.));
    }
    float3 lamp = spectrum(4.4+side*.98+.47*t);
    return beams*(1.+progress*.48)*exp(-.91*length(q))
           + (lamp+.25)*(4.*glow(length(q)*26.) + .77*glow(length(q*float2(6.,130.))));
}

static float3 lightShow(float2 uv, constant Uniforms& u) {
    float t = u.eyeTime.w, progress = u.rightProgress.w, aspect = u.forwardAspect.w;
    float2 p = uv;
    float water = max(0.,-.60-uv.y);
    float ripple = 0.;
    if (water > 0.) {
        float2 lake = float2(uv.x*aspect,water);
        ripple = noise21(lake*float2(13.,160.)+float2(t*.58,-t*1.9))-.5;
        ripple += .5*noise21(lake*float2(22.,300.)-t*.83)-.25;
        p.y = -.60 + water*2.6 + ripple*(.06+.58*water);
        p.x += ripple*(.035+.14*water);
    }
    float2 metric = p*float2(aspect,1.);
    float edge = smoothstep(.16,.73,abs(p.y)+.67*p.x*p.x);
    float haze = clouds(metric*float2(2.,3.)+float2(.09*t,.04*t));
    float3 color = float3(.012,.008,.074) + float3(.096,.031,.26)*haze;
    color += float3(.39,.036,.31)*glow((p.y+.60)*6.);
    color += starDust(metric*12.,t)*(.35+.65*edge);
    color += starDust(metric*26.+3.,t)*.38;
    color += (curtain(p,t,0.) + .58*curtain(p-float2(0.,.17),-t*.77,2.1))*edge;
    float energy = progress*u.options.y;
    float3 fans = lightFan(p,t,-1.,energy) + lightFan(p,t,1.,energy);
    color += fans*(.075+.925*edge)*(.35+1.3*haze);
    for (int i=0; i<5; i++) {
        float2 d = (p-starCenter(float(i),t))*float2(aspect,1.);
        float charged = starCharge(float(i),progress);
        float3 aura = mix(float3(.1,.47,1.),float3(1.,.45,.045),charged);
        float radius = min(aspect,1.);
        color += aura*glow(length(d)*10./radius)*(.46+.86*charged);
        if (water > 0.) color += aura*glow(length(d)*17./radius)*1.8;
    }
    if (water > 0.) {
        color *= float3(.75,.83,1.)*(1.+ripple*.92)*exp(-water*1.45);
    }
    return 1.-exp(-color);
}

fragment half4 countdown_sky_fragment(SkyOut in [[stage_in]], constant Uniforms& u [[buffer(1)]]) {
    if (u.tintScene.w < 0.) return half4(half3(lightShow(in.uv,u)),1);
    return half4(half3(tonemap(skyRadiance(skyRay(in,u),u,false))),1);
}

fragment half4 countdown_day_fragment(SkyOut in [[stage_in]], constant Uniforms& u [[buffer(1)]],
                                      texture3d<half> volume [[texture(0)]]) {
    float3 ray = skyRay(in,u);
    return half4(half3(tonemap(daylightClouds(skyRadiance(ray,u,true),ray,in.position.xy,u,volume))),1);
}

static float2 rotatePlane(float2 p, float a) {
    float c = cos(a), s = sin(a);
    return float2(c*p.x - s*p.y, s*p.x + c*p.y);
}

static float2 cookieRoute(float t) {
    float leg = fmod(t,7.5);
    float x = mix(-1.86,1.86,smoothstep(0.,4.8,leg));
    return float2(t < 7.5 ? x : -x, .34+.5*sin(t*4.*M_PI_F/15.));
}

// Walk between the presents and fir, stop to look up, then wave to the train.
// Rest coordinates keep all the icing attached when a limb turns.
static void cookiePose(thread Vertex& v, thread float3& world, float seconds) {
    float t = fmod(seconds + v.position.w, 15.);
    float leg = t < 7.5 ? t : t-7.5;
    float direction = t < 7.5 ? 1. : -1.;
    float walk = smoothstep(0., 4.8, leg);
    float moving = smoothstep(0.,.65,leg)*(1.-smoothstep(4.15,4.8,leg));
    float wave = smoothstep(4.7,5.3,leg)*(1.-smoothstep(6.6,7.3,leg));
    float stride = sin(walk*8.*M_PI_F)*moving;
    float joint = v.material.w;
    float3 p = v.material.xyz, n = v.normal.xyz;
    float heading = v.normal.w;
    float2 rest = rotatePlane(p.xz,-heading);
    float facing = direction * moving * (.90 + .16*sin(leg*2.));
    if (abs(joint)==1.) {
        float angle = joint*stride*.31;
        p.yz = rotatePlane(p.yz-float2(1.19,0),angle)+float2(1.19,0);
        p.y += max(0.,stride*joint)*.16;
        n.yz = rotatePlane(n.yz,angle);
    } else if (abs(joint)==2.) {
        float side = sign(joint);
        float angle = side*(-.43 + (side == direction ? wave*(1.38+.28*sin(10.*leg)) : 0.));
        float2 shoulder = float2(side*.53,2.13);
        p.xy = rotatePlane(p.xy-shoulder,angle)+shoulder;
        n.xy = rotatePlane(n.xy,angle);
        p.yz = rotatePlane(p.yz-float2(2.13,0),stride*.38)+float2(2.13,0);
        n.yz = rotatePlane(n.yz,stride*.38);
    } else if (joint==3.) {
        float tilt = .13*direction*wave + .06*sin(t*2.*M_PI_F/3.);
        p.xy = rotatePlane(p.xy-float2(0,2.55),tilt)+float2(0,2.55);
        n.xy = rotatePlane(n.xy,tilt);
    }
    float2 route = cookieRoute(t);
    world.xz += rotatePlane(rotatePlane(p.xz,-facing)+route,-heading)-rest;
    world.y += p.y-v.material.y + .085*abs(stride);
    n.xz = rotatePlane(n.xz,-heading-facing);
    v.normal.xyz = n;
    v.surface.w = 0;
    v.material = 0;
}

// CoasterWorld.Visitor values. Local hinges move a whole assembly, including
// eyes, antlers and wheel trim, before applying the clearing's world heading.
enum VisitorKind { Snowman=10, Cupid, Pumpkin, Yeti, Sasquatch, Leprechaun, Turkey, Reindeer, Car, ChristmasElf };
static void visitorPose(thread Vertex& v, thread float3& world, float seconds) {
    int kind = int(v.surface.w);
    float joint = v.surface.y, side = sign(joint);
    float heading = v.normal.w;
    float3 p = v.material.xyz, n = v.normal.xyz;
    n.xz = rotatePlane(n.xz,heading);
    float t = seconds + v.position.w;
    float a = t * (kind==Sasquatch ? .51 : kind==Leprechaun ? .94 : .76);
    float stride = sin(a*7.);
    float yaw = .88*cos(a), lift = .11*abs(stride);
    float2 path = float2(1.72*sin(a),.46*sin(2.*a));
    float hinge = 0., pivot = 1.48;
    if (kind==ChristmasElf) {
        // Quick delivery steps with a pause to present the gift.
        float pace = smoothstep(-.84,.84,sin(a));
        path = float2(3.*pace-1.5,.33*cos(a));
        yaw = .72*cos(a);
        float step = sin(6.*M_PI_F*pace);
        lift = .16*abs(step);
        if (abs(joint)==1.) {
            hinge = side*step*.38;
            p.y += .16*max(0.,side*step);
        }
    } else if (kind==Car) {
        // Roll forward and reverse along the same diagonal.
        float travel = 1.46*sin(t*1.21);
        yaw = 1.06;
        path = rotatePlane(float2(0.,travel),-yaw);
        lift = 0.;
        if (abs(joint)==5.) {
            float2 hub = float2(.51,side*1.17);
            float roll = travel/.53;
            p.yz = rotatePlane(p.yz-hub,roll)+hub;
            n.yz = rotatePlane(n.yz,roll);
        } else lift = .036*sin(6.*t);
    } else if (kind==Pumpkin) {
        yaw *= .47;
        path *= .74;
        lift = 1.16*max(0.,sin(4.*a));
        v.surface.z *= 1.+.32*sin(t*7.)+.17*sin(t*13.);
    } else if (kind==Snowman) {
        path = 0.;
        yaw *= .46;
        lift = 0.;
        if (abs(joint)==1.) {
            float2 shoulder = float2(side*.8,2.4);
            float angle = side*.39*sin(2.8*t);
            p.xy = rotatePlane(p.xy-shoulder,angle)+shoulder;
            n.xy = rotatePlane(n.xy,angle);
        }
    } else if (kind==Cupid) {
        lift = 1.26+.62*sin(2.*a)+.11*sin(7.*t);
        yaw *= .54;
        if (abs(joint)==4.) {
            float2 root = float2(side*.54,-.45);
            float flap = side*(.59*sin(7.*t)-.19);
            p.xz = rotatePlane(p.xz-root,flap)+root;
            n.xz = rotatePlane(n.xz,flap);
        }
    } else {
        if (kind==Turkey) {
            yaw *= .54;
            if (joint==4.) {
                float spread = .21*sin(3.*t);
                p.xy = rotatePlane(p.xy-float2(0.,1.31),spread)+float2(0.,1.31);
                n.xy = rotatePlane(n.xy,spread);
            }
        }
        if (kind==Reindeer) { lift *= 2.; yaw *= .81; }
        if (kind==Leprechaun) lift += .44*max(0.,sin(a*3.));
        if (abs(joint)==1.) {
            pivot = kind==Turkey ? .91 : kind==Reindeer ? 1.68 : 1.51;
            hinge = side*stride*.39;
            p.y += .17*max(0.,stride*side);
        } else if (abs(joint)==2.) {
            pivot = 2.48;
            hinge = -side*stride*.57;
        }
    }
    if (joint==3.) {
        float2 neck = kind==Turkey ? float2(2.,.8) : kind==Reindeer ? float2(2.97,1.19) : float2(2.96,0.);
        float nod = kind==Turkey ? .68*pow(max(0.,sin(t*3.)),4.) : .14*sin(2.65*t);
        p.yz = rotatePlane(p.yz-neck,nod)+neck;
        n.yz = rotatePlane(n.yz,nod);
    }
    float2 hip = float2(pivot,kind==Reindeer ? sign(p.z)*.84 : 0.);
    p.yz = rotatePlane(p.yz-hip,hinge)+hip;
    n.yz = rotatePlane(n.yz,hinge);
    world.xz += rotatePlane(rotatePlane(p.xz,-yaw)+path-v.material.xz,-heading);
    world.y += p.y-v.material.y+lift;
    n.xz = rotatePlane(n.xz,-heading-yaw);
    v.normal.xyz = n;
    v.surface.y = 0.;
    v.surface.w = 0.;
    v.material = 0.;
}

// Fly tangent to a gently changing oval. Roll into the tight ends and
// pitch with the climb. The wingtip lags the shoulder on each power stroke.
static void birdPose(thread Vertex& v, thread float3& world, float seconds) {
    float phase = v.position.w, heading = v.normal.w;
    float t = seconds*(.45+.031*cos(phase))+phase;
    float2 path = float2(6.7*sin(t)+.52*sin(2.*t),4.9*cos(t));
    float2 velocity = float2(6.7*cos(t)+1.04*cos(2.*t),-4.9*sin(t));
    float yaw = atan2(velocity.y,velocity.x);
    float bank = .18+.32*pow(max(0.,sin(t)),2.)+.12*sin(t*2.+phase);
    float rise = .82*sin(t*2.+phase)+.27*sin(t*3.);
    float pitch = atan2(1.64*cos(t*2.+phase)+.81*cos(t*3.),length(velocity));
    float beat = seconds*(10.3+.53*cos(phase))+phase+.29*sin(.73*seconds+phase);
    float activity = smoothstep(0.,1.,.46+1.45*sin(1.37*seconds+phase)+.35*sin(t));
    float3 p = v.material.xyz, n = v.normal.xyz;
    n.xz = rotatePlane(n.xz,heading);
    if (v.surface.y > .5) {
        float span = abs(p.z), side = sign(p.z);
        float arm = .16+.61*activity*sin(beat);
        float tip = -.12+activity*(.87*sin(beat-.68)-.13);
        float2 inner = min(span,.92)*float2(sin(arm),cos(arm));
        float2 outer = max(0.,span-.92)*float2(sin(tip),cos(tip));
        p.yz = (inner+outer)*float2(1.,side);
        n.yz = rotatePlane(n.yz,-side*mix(arm,tip,smoothstep(.48,1.36,span)));
    }
    p.yz = rotatePlane(p.yz,-bank);
    n.yz = rotatePlane(n.yz,-bank);
    p.xy = rotatePlane(p.xy,pitch);
    n.xy = rotatePlane(n.xy,pitch);
    world.xz += rotatePlane(rotatePlane(p.xz,yaw)+path-v.material.xz,-heading);
    world.y += p.y-v.material.y+rise-.08*activity*sin(beat-.8);
    n.xz = rotatePlane(n.xz,yaw-heading);
    v.normal.xyz = n;
    v.surface.y = 0.;
    v.surface.w = 0.;
    v.material = 0.;
}

static GeometryOut starLight(Vertex v, constant Uniforms& u) {
    float i = v.surface.x, t = u.eyeTime.w, aspect = u.forwardAspect.w;
    float charge = starCharge(i,u.rightProgress.w);
    float2 center = starCenter(i,t);
    float depth = 9.+abs(i-2.)*1.6;
    float tilt = .48*sin(t*1.24+i*1.8), roll = .14*sin(t+i)-.10*(i-2.);
    float3 p = v.position.xyz, n = v.normal.xyz;
    p.xz = rotatePlane(p.xz,tilt);
    n.xz = rotatePlane(n.xz,tilt);
    p.xy = rotatePlane(p.xy,roll);
    n.xy = rotatePlane(n.xy,roll);
    float radius = min(1.,aspect)*(.087+.014*charge*u.options.y+.019*(i==2.));
    float3 world = depth*(float3(center*float2(aspect,1.)*.66,1.) + p*radius*.66);
    return {u.viewProjection*float4(world,1),world,n,v.material,v.pigment,v.surface};
}

vertex GeometryOut countdown_mesh_vertex(uint id [[vertex_id]], const device Vertex* vertices [[buffer(0)]],
                                           constant Uniforms& u [[buffer(1)]],
                                           constant float& worldDrop [[buffer(2)]]) {
    Vertex v=vertices[id];
    if (u.tintScene.w < 0.) return starLight(v,u);
    float3 world=v.position.xyz+float3(0,worldDrop,0);
    if (u.tintScene.w > .5 && v.normal.w > 0.) {
        float fall = saturate((u.upCelebration.w - v.normal.w) / .95);
        world.y -= 44. * fall * fall;
    }
    if (v.surface.w>=10.) visitorPose(v,world,u.eyeTime.w);
    if (v.surface.w==9.) birdPose(v,world,u.eyeTime.w);
    if (v.surface.w==8.) cookiePose(v,world,u.eyeTime.w);
    if(v.surface.w>4.5 && v.surface.w<5.5) {
        float t=u.eyeTime.w, phase=world.z*0.63+world.x*1.91;
        world += float3(sin(t*0.82+phase)*0.71,cos(t*0.64+phase)*0.40,sin(t*0.42+phase)*0.41);
    }
    return {u.viewProjection*float4(world,1),world,v.normal.xyz,v.material,v.pigment,v.surface};
}

static uint finish_row(uint glyph,uint row) {
    const uint rows[42] = {
        31,16,16,30,16,16,16, // F
        31,4,4,4,4,4,31,     // I
        17,25,25,21,19,19,17,// N
        31,4,4,4,4,4,31,     // I
        15,16,16,14,1,1,30,  // S
        17,17,17,31,17,17,17 // H
    };
    return rows[min(glyph,5u)*7+min(row,6u)];
}

static float3 finish_material(float2 uv,float3 tint) {
    float2 px=(uv-float2(0.216,0.20))*float2(62.8,11.67);
    bool bounds=px.x>=0 && px.x<35 && px.y>=0 && px.y<7;
    uint col=uint(max(0.0,floor(px.x))),row=uint(max(0.0,floor(px.y)));
    uint stripe=(uint(floor(uv.x*36))+uint(floor(uv.y*8)))&1u;
    const bool edges=uv.y<0.13 || uv.y>0.87;
    float3 cloth=mix(float3(0.062,0.049,0.074),tint*0.52,0.8);
    if(edges) return stripe==0 ? float3(0.90,0.88,0.79) : cloth*0.33;
    float3 paint=bounds && col%6<5 && ((finish_row(col/6,row) >> (4-col%6))&1u)!=0
        ? float3(1.22,1.08,0.78) : cloth;
    return paint*(0.90+0.10*sin(uv.x*56.5));
}

// Match RideSurface in CoasterCourse.swift. Unclassified artwork, signal
// lights, water and the entire station retain their authored materials.
enum RideSurface { Art, Ground, Rock, Snow, Foliage, Trunk, Rail, Tie, Brace, Column, Cloth, Wicker };
// Fade each octave toward its average before its features become smaller
// than a pixel. Use the longer footprint axis to handle grazing views.
static float snowDetail(float footprint, float frequency) {
    return 1. - smoothstep(.13, .65, footprint * frequency);
}

static float snowNoise(float2 uv, float footprint, float frequency) {
    return mix(.5, noise21(uv), snowDetail(footprint,frequency));
}

static void applyRideTexture(int pack, float4 material, float3 n, thread float3& color,
                             thread float& rough, thread float& metal, thread float& glow) {
    int role = int(material.w + 0.5);
    float3 p = material.xyz;
    float2 q = p.xz + p.y * float2(0.47,0.83);
    float footprint = max(length(dfdx(p)),length(dfdy(p)));
    float fine = 1.0 - smoothstep(0.025,0.18,footprint);
    float up = saturate(n.y);
    const float3 ice = float3(0.73,0.91,1.0), cream = float3(1.0,0.82,0.56);
    const float3 cyan = float3(0.04,0.85,1.0), bronze = float3(0.65,0.28,0.07);
    bool frost = pack == 1, candy = pack == 2, wood = pack == 3;
    switch (role) {
    case Ground: {
        float drift = noise21(q*0.19) + 0.26*noise21(q*0.71);
        if (frost) {
            float crust = smoothstep(0.49,0.76,drift);
            color = mix(mix(color, float3(0.12,0.34,0.47),0.65),ice,crust);
            rough = mix(0.12,0.91,crust);
        } else if (candy) {
            float crumb = noise21(q*5.0);
            color = mix(color, float3(0.83,0.36,0.18),0.57)*(0.75+0.43*crumb);
            color = mix(color,cream,0.7*smoothstep(0.76,0.85,drift));
            rough = 0.68;
        } else if (wood) {
            float path = smoothstep(0.38,0.73,drift);
            color = mix(color*0.81,float3(0.41,0.54,0.18),path*0.8);
            color *= 0.84+0.28*noise21(q*2.0);
        } else {
            float2 tile = abs(fract(q*0.24)-0.5);
            float grout = smoothstep(0.47,0.49,max(tile.x,tile.y));
            color = mix(color*0.26+float3(0.025,0.06,0.11),cyan*0.47,grout);
            metal = 0.69; rough = 0.39; glow += grout*0.41;
        }
        break;
    }
    case Rock: {
        float bed = p.y*1.3+noise21(p.xz*0.42)*0.62;
        float vein = smoothstep(0.86,0.99,sin(bed*3.2));
        if (frost) {
            color = mix(color*0.82,ice,smoothstep(0.61,1.1,up+0.48*noise21(q)));
            rough = 0.82-0.41*vein;
        } else if (candy) {
            color = mix(color,cream,0.68*vein);
            rough = 0.34;
        } else if (wood) {
            color *= 0.84+0.27*noise21(float2(floor(bed),p.x*0.24));
            color = mix(color,float3(0.29,0.46,0.08),0.67*up);
        } else {
            color *= 0.42; color += cyan*vein*0.38;
            glow += vein*0.74; metal = 0.43;
        }
        break;
    }
    case Snow: {
        float glint = mix(.06, smoothstep(0.78,0.96,noise21(q*3.0)), snowDetail(footprint,4.));
        float3 light = frost ? ice : candy ? float3(1,0.79,0.84) : wood ? cream : float3(0.45,0.75,1);
        color = mix(color,light,0.47)+glint*0.17;
        rough = frost ? 0.51 : 0.88;
        break;
    }
    case Foliage: {
        float tips = smoothstep(0.46,0.84,up+0.36*noise21(q*1.6));
        if (frost) color = mix(color,ice,tips);
        else if (candy) { color = mix(color,float3(0.19,0.96,0.51),0.35); rough = 0.29; }
        else if (wood) color *= float3(0.87,1.19,0.74)*(0.83+0.34*tips);
        else { color = mix(color*0.56,cyan,0.44*tips); glow += tips*0.46; }
        break;
    }
    case Trunk:
        color *= 0.72+0.52*noise21(p.xz*12.0+p.y*0.42);
        color = mix(color,wood ? bronze : frost ? ice : candy ? cream : cyan,wood ? 0.32 : 0.11);
        break;
    case Rail: {
        // Radius 139 mm. The rolling surface is polished steel in every pack.
        float crown = smoothstep(0.068,0.116,p.y);
        float edge = 1.0-smoothstep(0.008,0.034,abs(p.y-0.08));
        float3 side = color*0.82;
        if (frost) side = mix(side,ice,edge*(0.39+0.44*noise21(q*6.0)));
        else if (candy) side = mix(color,cream,0.5*edge);
        else if (wood) side = mix(side,bronze,0.43*edge);
        else { side = mix(color*0.38,cyan,edge); glow += edge*0.85; }
        color = mix(side,mix(color, float3(0.85,0.89,0.93),0.56),crown);
        rough = mix(candy ? 0.19 : 0.36,0.085,crown);
        metal = mix(0.62,0.97,crown);
        break;
    }
    case Tie: {
        float endcap = smoothstep(0.88,0.99,abs(p.x));
        if (wood) {
            float grain = sin(58*p.z+7*noise21(float2(p.x,p.z*7)));
            color = bronze*(0.74+0.19*grain*fine); metal = 0.02; rough = 0.81;
        } else if (frost) {
            color = mix(color,ice,0.48*up*noise21(q*5)); rough = 0.62;
        } else if (candy) {
            color = mix(color,float3(0.97,0.19,0.24),0.62);
            color = mix(color,cream,endcap); rough = 0.23;
        } else { color *= 0.39; color += cyan*endcap; glow += endcap; }
        break;
    }
    case Brace:
        if (wood) { color = mix(color,bronze,0.62); rough = 0.65; metal = 0.13; }
        else if (frost) { color = mix(color,ice,0.12+0.31*up); rough = 0.49; }
        else if (candy) { color = mix(color,cream,0.47); rough = 0.14; }
        else { color = color*0.41+cyan*0.21; metal = 0.88; glow += 0.26; }
        break;
    case Column: {
        float collar = smoothstep(0.89,0.97,cos(p.y*2.4));
        if (wood) {
            color = bronze*(0.51+0.44*noise21(p.xz*9+p.y*0.27));
            color *= 1.0-0.66*collar; metal = collar; rough = 0.63;
        } else if (frost) color = mix(color,ice,0.11+0.38*collar);
        else if (candy) { color = mix(color,cream,0.73*collar); rough = 0.17; }
        else { color = mix(color*0.23,cyan,collar); glow += collar; }
        break;
    }
    case Cloth: {
        // Sixteen sewn gores. Keep the red, ivory and gold panels intact.
        float gore = atan2(p.z,p.x)*2.54647909;
        float seam = 1.0-smoothstep(0.012,0.035,abs(fract(gore+0.5)-0.5));
        float yarn = sin(gore*94.248)*sin(p.y*68.0);
        color *= 0.97+0.078*yarn*fine-0.12*cos(gore*6.283185);
        float3 piping = frost ? ice : candy ? float3(1,0.47,0.58) : wood ? bronze : cyan;
        color = mix(color,piping,seam*0.72);
        rough = candy ? 0.48 : 0.83; metal = 0.0;
        if (pack == 4) glow += seam*0.68;
        break;
    }
    case Wicker: {
        float row = p.y*9.0;
        float strand = (p.x+p.z)*6.0 + 0.5*floor(row);
        float weave = sin(strand*6.283185)*0.17 - 0.19*cos(row*6.283185);
        color *= 0.91+weave*fine;
        float3 binding = frost ? ice : candy ? cream : wood ? bronze : cyan;
        color = mix(color,binding,0.43*smoothstep(1.08,1.16,p.y));
        rough = wood ? 0.55 : 0.86; metal = 0;
        break;
    }
    default: break;
    }
}

// Same solar and lunar directions as the volumetric sky. The shallow
// light angle compresses the caster field into a wide orthographic map.
static float3 lightSpace(float3 p, int mode) {
    float3 l = mode==3 || mode==5 ? moonLight() : sunsetLight();
    float3 x = normalize(cross(float3(0,1,0),l));
    float3 y = cross(l,x);
    return float3(dot(x,p)/710.,dot(y,p)/255.,0.5-dot(p,l)/1550.);
}
vertex float4 coaster_shadow_vertex(uint id [[vertex_id]],const device Vertex* vertices [[buffer(0)]],
                                     constant Uniforms& u [[buffer(1)]]) {
    Vertex v=vertices[id];
    // Exclude the finish cloth and floating lights from the static map.
    if(v.surface.w>4.5) return float4(0,0,2,1);
    return float4(lightSpace(v.position.xyz,int(u.scenery.y)),1);
}

static void rideFinish(GeometryOut in, int mode, float3 v, float pixel,
                       thread float3& n, thread float3& c, thread float& rough,
                       thread float& metal, thread float& emissive) {
    int role=int(in.material.w+.5);
    float3 p=in.material.xyz;
    float2 q=p.xz+float2(.39,.69)*p.y;
    float nearDetail=1.-smoothstep(.06,.38,pixel);
    if(role==Ground || (role==Snow && in.surface.w==2 && length(p-in.world)<.01)) {
        // Broad drainage patterns, wind-scoured patches and fine relief.
        float2 x=in.world.xz;
        // Keep the large drifts visible after the snow crystals and grit
        // disappear. Account for the extra frequency from domain warping.
        float snowPixel = mode==2 ? pixel : 0.;
        float basin=snowNoise(x*.019,snowPixel,.019);
        float drift=snowNoise(x*.064+basin*3.,snowPixel,.105);
        float grains=snowNoise(x*.62+drift*4.,snowPixel,.96);
        float field=.48*basin+.33*drift+.19*grains;
        float scatter=(snowNoise(x*3.4,snowPixel,3.4)-.5)*nearDetail;
        float crest=smoothstep(5.,80.,p.y);
        if(mode==2) {
            float meadow=smoothstep(.31,.7,field);
            c=mix(float3(.038,.119,.060),float3(.37,.48,.134),meadow);
            float frost=smoothstep(.69,.81,field+.06*grains+scatter*.11);
            if (in.pigment.w==0.) frost=.64+.36*smoothstep(.25,.64,field+scatter*.09);
            c=mix(c,float3(.72,.82,.86),frost);
            float scree=snowNoise(x*.084+float2(.027,.013)*p.y,snowPixel,.11);
            float line=smoothstep(47.,68.,p.y-99.*(1.-saturate(n.y))+scree*38.-drift*17.);
            c=mix(c,mix(float3(.096,.125,.155),float3(1.08,1.18,1.28),line),crest);
        } else if(mode==1) {
            float wash=smoothstep(.42,.57,field);
            c=mix(float3(.205,.067,.038),float3(.73,.362,.134),wash);
            float ripple=sin(x.x*2.6+x.y*1.3+11.*drift+3.*grains);
            c*=1.+.095*ripple*nearDetail;
            c=mix(c,float3(.54,.155,.068)*(.73+.26*sin(p.y*.37+drift*2.)),crest);
        } else if(mode==4) {
            c=mix(float3(.46,.085,.23),float3(.94,.48,.54),smoothstep(.27,.69,field));
            c*=.94+.06*sin(x.x*.44+field*15.);
        } else {
            c*=.47+field*1.36;
            c+=float3(.02,.09,.14)*smoothstep(.56,.79,field);
        }
        float grit=snowNoise(x*1.85+grains*2.,snowPixel,3.2);
        float pockets=smoothstep(.62,.82,grit+.13*drift)*nearDetail;
        c*=.79+.31*grains+.27*scatter-.23*pockets+.18*grit;
        c*=1.0-crest*.36*smoothstep(.48,.83,snowNoise(x*.073+p.y*.014,snowPixel,.095));
        float2 slope=float2(snowNoise(x*.26,snowPixel,.26),snowNoise(x*.35+26.,snowPixel,.35))-.5;
        n=normalize(n+float3(slope.x,.0,slope.y)*.26+float3(scatter,0,-scatter)*.17);
    } else if(role==Rock) {
        float chip=noise21(q*2.6);
        float fault=noise21(p.xz*.47+p.y*.09);
        float bed=p.y*4.6+fault*2.1+.24*chip;
        float seam=1.-smoothstep(.04,.21,abs(fract(bed)-.5));
        c*=.71+.41*fault+.22*chip-.28*seam*nearDetail;
        c=mix(c,float3(.86,.61,.34),.18*saturate(n.y)*fault);
        n=normalize(n+float3(chip-.5,.22*sin(bed*6.28),fault-.5)*.29);
    } else if(role==Snow) {
        float frost=snowNoise(q*13.,pixel,17.);
        c*=mix(float3(.50,.67,.91),float3(1.03,1.,.98),saturate(.54+.53*n.y));
        c*=.95+.1*frost;
        rough=.78;
    } else if(role==Foliage) {
        float patch=noise21(q*4.);
        float tips=noise21(p.xz*16.+p.y*2.2);
        c*=.51+.51*patch+.37*tips+.15*saturate(n.y);
        n=normalize(n+float3(tips-.5,patch-.5,.12)*.43);
    } else if(role==Trunk) {
        float board=atan2(p.z,p.x)*(36./6.2831853);
        float groove=smoothstep(.405,.5,abs(fract(board)-.5));
        float grain=noise21(float2(board*6.,p.y*.96));
        c*=.74+.32*grain+.18*hash21(float2(floor(board),1.))-.32*groove;
        rough=.72;
    } else if(role==Rail) {
        float polished=smoothstep(.048,.112,p.y);
        float brushed=noise21(float2(p.x*180.,p.y*63.));
        c=mix(c*.84,float3(.52,.61,.69)*(.89+.17*brushed),polished);
        rough=mix(.29,.105,polished);
        metal=mix(.38,.96,polished);
        emissive=0.;
    } else if(role==Tie) {
        float cap=smoothstep(.00,.056,p.y);
        float plate=smoothstep(.79,.84,abs(p.x));

        float scratch=noise21(float2(p.x*2.,p.z*112.));
        c*=.67+.31*cap+.14*scratch;
        c=mix(c,float3(.138,.175,.205),plate*.82);

        rough=.38; metal=.61; emissive=0.;
    } else if(role==Column || role==Brace) {
        float weld=role==Column ? smoothstep(.466,.49,abs(fract(p.y*.33)-.5)) : 0.;
        c=mix(c,float3(.38,.42,.44),weld*.5);
        c*=.82+.24*noise21(q*3.4);
    } else if(role==Cloth) {
        float panel=abs(fract(atan2(p.x,p.z)*2.54648)-.5);
        c*=1.-.21*smoothstep(.43,.49,panel);
    }
}

static half4 shadeMesh(GeometryOut in, constant Uniforms& u, float visibility) {

    const bool garden=u.tintScene.w>.5;
    const int mode=int(u.scenery.y);
    const bool night=garden || mode==3 || mode==5;
    float3 pigment = in.pigment.xyz;
    float3 n=normalize(in.normal);
    float3 v=normalize(u.eyeTime.xyz-in.world);
    const float3 l=night ? moonLight() : sunsetLight();
    float rough=in.surface.x, metal=in.surface.y, emissive=in.surface.z;
    const float style=in.surface.w;
    const float seconds=u.eyeTime.w;
    if (in.material.w == -1.) {
        // A moving contact shadow on the snow keeps the feet grounded even
        // though the ride's cached shadow texture only includes static props.
        float2 q = in.material.xy-cookieRoute(fmod(seconds+in.material.z,15.));
        float shadow = exp(-dot(q*q,float2(.83,3.6)));
        pigment *= 1.-.54*shadow;
    }
    float finalBurst=max(0.0,u.upCelebration.w);
    // Keep the existing first four seconds, then restore the normal lighting
    // for the parked hold and collapse rather than accumulating white exposure.
    if(u.options.w>0.5) finalBurst*=1.0-smoothstep(4.0,6.0,finalBurst);
    float pixel=max(length(dfdx(in.world)),length(dfdy(in.world)));
    bool ride = u.options.w>.5 && mode>0;
    if(style>5.5) {
        if(u.scenery.x < 0.5) discard_fragment();
        return half4(half3(tonemap(finish_material(in.surface.xy,pigment))),1);
    }
    if(style>1.5 && style<2.5) {
        float stone=0.82+noise21(in.world.xz*0.67+in.world.y*0.43)*0.39;
        float layer=0.93+sin(in.world.y*4.8+noise21(in.world.xz*0.16)*2.4)*0.080;
        pigment*=stone*layer;
        if(garden) pigment*=float3(0.34,0.91,1.13);
    }
    if(style>2.5 && style<3.5) {
        float2 p=in.world.xz;
        if (in.material.z == -3.) {
            // Carry highlights down the cascade independently of pond ripples.
            float stream = noise21(p * 4. + float2(0., in.world.y * .56 + seconds * 3.));
            float foam = sin(in.world.y * 3. + seconds * 17. + stream * 7.);
            pigment += float3(.42,.57,.6) * smoothstep(.64,1.,foam) * stream;
        }
        float wave=sin(p.x*2.1+p.y*0.49+seconds*0.46)*sin(p.y*1.8-p.x*0.36-seconds*0.24);
        n=normalize(float3(wave*0.13,1.0,sin(p.y*1.21+p.x*0.51-seconds*0.43)*0.084));
        float reflection=pow(max(0.0,dot(reflect(-v,n),l)),21.0);
        float ribbon=pow(max(0.0,sin(p.y*3.7+noise21(p*0.61)*3.6+seconds*0.33)),10.0);
        pigment+= (float3(0.12,0.57,0.57)*reflection + float3(0.032,0.141,0.18)*ribbon);
    }
    if(style>3.5 && style<4.5) {
        const float progress=u.rightProgress.w;
        const float distance=progress-in.surface.x;
        const float cursor=exp(-abs(distance)*42.0);
        rough=0.25;
        emissive*=distance>0.0 ? 0.22+cursor*2.5 : 0.055+cursor*1.4;
        pigment*=0.61 + cursor*0.74;
    }
    if(style>4.5) emissive*=0.7+0.30*sin(seconds*1.35+in.world.z*1.79);
    if(garden && style>0.5 && style<1.5) pigment=mix(pigment,u.tintScene.xyz,0.43);
    if (ride) rideFinish(in,mode,v,pixel,n,pigment,rough,metal,emissive);
    if (u.textureID > 0.5 && in.material.w > 0.5)
        applyRideTexture(int(u.textureID),in.material,n,pigment,rough,metal,emissive);
    float diff=max(dot(n,l),0.0);
    float3 h=normalize(v+l);
    float spec=pow(max(dot(n,h),0.0),mix(72.0,6.0,rough));
    float fresnel=pow(1.0-max(dot(n,v),0.0),4.0);
    float hemi=clamp(n.y*0.33+0.57,0.0,1.0);
    float3 lightColor=night ? float3(0.45,0.72,0.94) : mode==2 ? float3(0.98,0.93,0.74) : mode==4 ? float3(1.0,0.63,0.76) : float3(1.0,0.64,0.34);
    float3 shade=pigment*(garden ? (0.14+0.45*hemi) : (0.27+0.52*hemi));
    shade+=pigment*lightColor*diff*(0.72+metal*0.43);
    shade+=mix(float3(0.47),pigment,metal)*lightColor*(0.67*spec+0.28*fresnel);
    if(ride) {
        // Sky fill, warm bounce and direct sunlight share one exposure.
        float3 sky=night ? float3(.17,.26,.48) : mode==2 ? float3(.51,.68,.94) :
                   mode==4 ? float3(.69,.39,.73) : float3(.55,.40,.37);
        float3 bounce=night ? float3(.07,.065,.13) : mode==2 ? float3(.18,.19,.13) :
                      mode==4 ? float3(.34,.10,.19) : float3(.31,.108,.047);
        float3 ambient=mix(bounce,sky,hemi)*(.64+.26*visibility);
        float3 direct=lightColor*visibility*(night ? .73 : 1.31);
        float3 r=reflect(-v,n);
        float3 environment=mix(bounce*.67,sky*1.36,smoothstep(-.12,.32,r.y));
        float horizon=exp(-abs(r.y)*8.);
        environment+=lightColor*horizon*.57;
        float glint=pow(saturate(dot(n,h)),mix(182.,6.,rough*rough));
        float3 f0=mix(float3(.043),pigment,metal);
        float3 F=mix(f0,float3(1.),saturate(fresnel));
        shade=pigment*(ambient+direct*diff)*(1.-metal*.54);
        shade+=F*(environment*(1.-rough)*(.52+.48*metal)+direct*glint*(2.3-rough));
        if(style>2.5 && style<3.5) shade+=environment*(.12+.42*fresnel);
        if(in.material.w==float(Rail)) {
            // A narrow wheel-polished band catches the bright sky. Keep
            // the painted shoulder visible at a grazing camera angle.
            float x=abs(in.material.x);
            float crown=1.-smoothstep(.026,.085,x);
            float line=1.-smoothstep(.002,.014,abs(x-.068));
            float wear=1.-smoothstep(.015,.11,pixel);
            float3 reflection=sky*(.31+.8*crown)+lightColor*line*wear*.94;
            shade=mix(shade,reflection+direct*.18,.63*smoothstep(.05,.12,in.material.y));
            shade+=pigment*.31*(1.-crown);
        }
        if(abs(in.surface.x-.16)<.001 && abs(in.surface.y-.42)<.001) {
            // Colored internal reflections within the cut-crystal facets.
            float veins=noise21(in.world.xz*.9+in.world.y*.64);
            shade+=pigment*(.13+.57*veins*veins)+sky*.43*fresnel;
        }
    }
    shade+=pigment*emissive;
    shade+=pigment*finalBurst*0.14;
    float distance=length(u.eyeTime.xyz-in.world);
    float fog=1.0-exp(-distance*(garden ? 0.019 : 0.011));
    float3 mist=night ? float3(0.074,0.14,0.19) : mode==2 ? float3(0.31,0.41,0.40) : mode==4 ? float3(0.32,0.108,0.22) : float3(0.43,0.175,0.14);
    mist *= 1.0 + u.scenery.z * float3(0.36, 0.06, -0.35);
    if (ride) {
        float high=smoothstep(5.,85.,in.world.y);
        float3 haze=night ? float3(.075,.11,.22) : mode==2 ? float3(.47,.60,.69) :
                    mode==4 ? float3(.51,.16,.34) : float3(.55,.225,.103);
        float density=mix(.0058,.0018,high);
        float scatter=1.-exp(-distance*density);
        shade=mix(shade,haze,scatter*(.9-.19*high));
    } else shade=mix(shade,mist,fog*0.83);
    return half4(half3(tonemap(shade)),1);
}

fragment half4 countdown_mesh_fragment(GeometryOut in [[stage_in]],constant Uniforms& u [[buffer(1)]]) {
    if (u.tintScene.w < 0.) {
        float charge = starCharge(in.surface.x,u.rightProgress.w);
        float3 light = normalize(float3(-.5,.79,-.54));
        float face = saturate(.36+.67*dot(in.normal,light));
        float3 blue = mix(float3(.13,.12,.65),float3(.37,.96,1.),face);
        float3 gold = mix(float3(1.,.36,.04),float3(1.,1.,.53),face);
        float3 color = mix(blue,gold,charge);
        float specular = pow(saturate(dot(in.normal,normalize(light-normalize(in.world)))),12.);
        return half4(half3(color + .48*specular + .36*in.surface.y),1);
    }
    return shadeMesh(in,u,1.);
}

fragment half4 coaster_lit_fragment(GeometryOut in [[stage_in]],constant Uniforms& u [[buffer(1)]],
                                     depth2d<float> shadow [[texture(0)]]) {
    constexpr sampler comparison(coord::normalized, address::clamp_to_edge,
                                 filter::linear, compare_func::less_equal);
    float3 p=lightSpace(in.world,int(u.scenery.y));
    float2 uv=p.xy*float2(.5,-.5)+.5;
    float2 texel=1./float2(shadow.get_width(),shadow.get_height());
    // A grazing snow pixel can span many shadow texels. Spread the four
    // comparisons over its projected area, then retire unresolved stripes.
    float2 dx = dfdx(uv)/texel, dy = dfdy(uv)/texel;
    float width = max(length(dx),length(dy));
    bool snow = in.material.w == float(Snow) && in.surface.w == 2.;
    float wide = snow ? smoothstep(1.,3.,width) : 0.;
    float visible=0.;
    for(int i=0;i<4;i++) {
        float2 offset=float2(i&1,i>>1)-.5;
        float2 area = .5*(offset.x*dx+offset.y*dy);
        float2 tap = mix(offset,area,wide);
        visible+=.25*shadow.sample_compare(comparison,uv+tap*texel,p.z-.00052);
    }
    float edge=smoothstep(.93,.995,max(abs(p.x),abs(p.y)));
    if (snow) edge=max(edge,smoothstep(1.5,5.,width));
    // The stationary shadow field retires before any structure drops.
    visible=mix(visible,1.,max(edge,smoothstep(10.,13.8,u.upCelebration.w)));
    return shadeMesh(in,u,visible);
}

struct ParticleOut { float4 position [[position]]; float pointSize [[point_size]]; half4 color; };

static float seed1(uint n) {
    n=(n^61)^(n>>16); n*=9; n=n^(n>>4); n*=0x27d4eb2d; n=n^(n>>15);
    return float(n & 16777215u)/16777215.0;
}

// Each star launches one shell. Delaying successive points along a trajectory
// draws the rising tail, then spreads that tail into a spherical chrysanthemum.
static ParticleOut starFirework(uint id, constant Uniforms& u) {
    float i = float(id%5), side = i-2.;
    float age = u.upCelebration.w - (2.-abs(side))*.43;
    float tail = float((id/5)%8)/8.;
    uint ray = id/40;
    float t = age-.115*tail;
    float2 start = starCenter(i,u.eyeTime.w-age);
    float2 burst = float2(side*.336,.49-.09*abs(side));
    float rise = saturate(t/.61);
    float2 p = mix(start,burst,rise);
    p.y += .26*rise*(1.-rise);
    float flight = max(0.,t-.61);
    float angle = float(ray)*2.4+i;
    float z = seed1(ray+92)*1.8-.9;
    float3 velocity = float3(cos(angle)*sqrt(1.-z*z),sin(angle)*sqrt(1.-z*z),z);
    float radius = min(1.,u.forwardAspect.w)*(.42+.19*seed1(ray+1));
    float3 d = velocity*radius*(1.-exp(-flight*2.53));
    float3 world = float3(p*float2(u.forwardAspect.w,1.),1./.66)+d;
    world.y -= .36*flight*flight;
    float3 hue = mix(float3(1.,.72,.23),spectrum(i*1.35+4.+.56*z)+.18,smoothstep(0.,.16,flight));
    float alpha = smoothstep(0.,.12,t)*(1.-smoothstep(.65,1.67,flight))*(1.-tail);
    // All rays coincide during ascent. Draw a single trail until they separate.
    if (ray != 0) alpha *= smoothstep(0.,.09,flight);
    float size = max(2.,u.options.x*.013*(1.-.6*tail));
    return {u.viewProjection*float4(world*10.,1.),size,half4(half3(hue),half(alpha))};
}

vertex ParticleOut countdown_particle_vertex(uint id [[vertex_id]],constant Uniforms& u [[buffer(1)]]) {
    if (u.tintScene.w < 0.) return starFirework(id,u);
    float age=u.upCelebration.w;
    float3 origin=u.options.w>0.5 ? u.options.xyz : u.eyeTime.xyz+u.forwardAspect.xyz*15.0+float3(0,2.8,0);
    float radius=1.2+seed1(id*77+9)*15.0;
    float theta=seed1(id*91+33)*6.2831853;
    float y=seed1(id*31+17)*2.0-1.0;
    float3 move=float3(cos(theta)*sqrt(max(0.0,1.0-y*y)),y,sin(theta)*sqrt(max(0.0,1.0-y*y)));
    float ease=1.0-exp(-age*2.05);
    float3 world=origin+move*radius*ease+float3(0,-1.9*age*age,0);
    float3 c=mix(u.tintScene.xyz,float3(1,0.89,0.43),seed1(id*11+12));
    float4 clip=u.viewProjection*float4(world,1);
    float size=clamp((4+seed1(id*3)*12.0)*520/max(80.0,clip.w*48),1.0,14.0);
    return {clip,size,half4(half3(c),half(max(0.0,1.0-age/3.4)))};
}

fragment half4 countdown_particle_fragment(ParticleOut in [[stage_in]],float2 point [[point_coord]]) {
    float mask=1.0-smoothstep(0.17,0.51,length(point-0.5));
    return half4(in.color.rgb,half(mask)*in.color.a);
}
