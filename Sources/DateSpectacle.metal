#include <metal_stdlib>
using namespace metal;

struct FireworkPoint {
    float4 position [[position]];
    float diameter [[point_size]];
    half4 color;
};

static float variation(uint key) {
    uint n = key * 747796405u + 2891336453u;
    n = ((n >> ((n >> 28u) + 4u)) ^ n) * 277803737u;
    return float((n >> 22u) ^ n) / 4294967296.;
}

// Each instance is a single shell. The launch time, side and sequence number
// determine every spark, including the older points along its curved trail.
vertex FireworkPoint date_firework_vertex(uint id [[vertex_id]], uint instance [[instance_id]],
                                         constant float2 &size [[buffer(0)]],
                                         constant float4 *launches [[buffer(1)]]) {
    float4 cue = launches[instance];
    float age = cue.x, side = cue.y;
    uint index = uint(cue.z);
    uint seed = 113u * index + (side > 0. ? 19u : 0u);
    float unit = min(size.x,size.y);
    float2 fit = unit / size;
    float portrait = saturate(1.5-size.x/size.y);
    float flight = .64 + .16*variation(seed);
    float2 target = float2(side*(.38+.32*variation(seed+1)),.49+.16*variation(seed+2));
    // Keep both opening blooms clear of the central readout on tall screens.
    target.x *= 1.-.19*portrait;
    target.y -= .17*portrait;
    float2 p;
    float diameter, opacity;
    float3 tint;
    if (id < 128) {
        float lag = float(id)/128.;
        float t = (age - lag*.46)/flight;
        if (t < 0. || t > 1.) return {float4(2,2,0,1),1,half4(0)};
        float2 origin = float2(.84*side,-.88);
        p = mix(origin,target,float2(t,t*(1.78-.78*t)));
        p.x += side*.074*sin(t*M_PI_F);
        float2 scatter = float2(variation(id+seed),variation(id+seed+73))-.5;
        p += fit*scatter*lag*.13;
        diameter = id == 0 ? .052 : .016*variation(id+1)+.006;
        tint = mix(float3(1.,.93,.65),float3(1.,.33,.045),lag);
        opacity = (1.-lag)*smoothstep(0.,.09,age)*(1.-smoothstep(flight,flight+.28,age));
    } else {
        uint ray = (id-128)/16;
        float lag = float(id%16)/16.;
        float time = age-flight;
        uint style = index%5;
        float t = time-lag*(style==3 ? .62 : .31);
        if (t < 0.) return {float4(2,2,0,1),1,half4(0)};

        // Distribute stars around a sphere, with alternate shells tracing
        // nested rings, a heart, a falling willow and a five-point star.
        float u = (float(ray)+.5)/112.;
        float a = float(ray)*2.399963 + float(seed);
        float z = u*2.-1.;
        float speed = .72+.32*variation(seed+ray*13);
        float2 dir = float2(cos(a),sin(a))*sqrt(1.-z*z);
        if (style==1) {
            dir = float2(cos(a),sin(a));
            speed = ray%3==0 ? .59 : .95;
            z *= .16;
        } else if (style==2) {
            float c=cos(a), s=sin(a);
            dir = float2(s*s*s,(13.*c-5.*cos(2.*a)-2.*cos(3.*a)-cos(4.*a))/16.);
            speed = 1.;
            z *= .15;
        } else if (style==4) {
            float edge = u*10.;
            float angle = M_PI_F*.2*floor(edge);
            float r = uint(edge)%2==0 ? 1. : .47;
            float next = angle+M_PI_F*.2;
            dir = mix(r*float2(sin(angle),cos(angle)),(1.47-r)*float2(sin(next),cos(next)),fract(edge));
            speed = 1.08;
            z *= .1;
        }
        float reach = speed*(1.-exp(-2.6*t));
        float perspective = 1./(1.-.21*z*reach);
        float2 offset = dir*reach*(.50+.075*variation(seed+5));
        offset.y -= (style==3 ? .26 : .135)*t*t;
        offset.x += .035*t*sin(float(seed)+t);
        p = target+fit*offset*perspective;

        const float3 palette[] = {float3(1.,.45,.05),float3(.09,.83,1.),float3(1.,.13,.42),
                                  float3(1.,.7,.18),float3(.65,.28,1.),float3(.08,1.,.58)};
        uint color = (index*5+(side>0. ? 1 : 0))%6;
        tint = palette[color];
        if (style==2) tint = float3(1.,.085,.32);
        if (style==3) tint = float3(1.,.56,.12);
        if (ray%4==0) tint = mix(tint,float3(1.,.93,.77),.76);
        if (lag==0.) tint += .43;
        float lifetime = 1.68+.86*variation(seed+ray*41);
        float twinkle = .82+.18*sin(t*7.+a);
        opacity = (1.-smoothstep(.75,lifetime,time))*(1.-lag)*twinkle;
        diameter = perspective*(lag==0. ? .026 : .014)*(1.-lag*.61);
        // The core blooms locally. Never flash the whole frame.
        if (ray==0 && lag==0.) {
            diameter = .37;
            opacity = .56*exp(-4.*time);
        }
    }
    // Soften the falling embers behind the central clock. Side launches
    // and the upper sky retain their full brightness.
    float clearance = max(smoothstep(.04,.27,abs(p.y)),smoothstep(.53,.78,abs(p.x)));
    opacity *= mix(.32,1.,clearance);
    return {float4(p,0,1),max(2.,diameter*unit),half4(half3(tint),half(opacity*cue.w))};
}

fragment half4 date_firework_fragment(FireworkPoint in [[stage_in]], float2 point [[point_coord]]) {
    float2 d = point*2.-1.;
    float r2 = dot(d,d);
    float glow = .35*exp(-4.5*r2)+.95*exp(-44.*r2);
    half alpha = in.color.a*half(glow);
    return half4(in.color.rgb*alpha,alpha);
}
