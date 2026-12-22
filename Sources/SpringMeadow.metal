#include <metal_stdlib>
using namespace metal;

// All measurements are in the original StandbyValley painting's pixel space.
// The path, trees and skyline stay fixed. Only two soft interior masks sample displaced UVs.
namespace Spring {
constant float2 canvas = float2(1672, 941);
constexpr sampler paint(address::clamp_to_edge, filter::linear);
struct Varying {
    float4 position [[position]];
    float2 uv;
    float4 color;
};
// Use the same flower-side crop for the photograph and every geometry pass.
float2 cropCenter(float4 settings) {
    return float2(.5 + .34 * (1. - settings.z), .5);
}
float4 project(float2 point, float4 settings) {
    return float4((point / canvas - cropCenter(settings)) * float2(2,-2) / settings.zw, 0, 1);
}
float seed(uint k) {
    k ^= k >> 16; k *= 0x7feb352du;
    k ^= k >> 15; k *= 0x846ca68bu;
    return float(k ^ (k >> 16)) * 2.3283064e-10;
}
float2 rotate(float2 v, float a) {
    return v * cos(a) + float2(-v.y,v.x) * sin(a);
}
float wind(float2 root, float t, float phase) {
    // A broad moving front, with smaller eddies lagging behind the crest.
    float wave = t * 1.24 - root.x * .012 - root.y * .019;
    float gust = .54 + .32 * sin(.48*t - .007*root.x) + .14 * sin(.83*t + phase);
    return gust * (.75 * sin(wave + .43 * sin(.7*t + phase)) +
                   .28 * sin(1.68*wave + phase)) + .12*sin(2.6*t + phase);
}
float2 corner(uint v) { return float2(v & 1u, v >> 1u) * 2 - 1; }

// Center and half-extents of individual painted blossoms. Their own highlights,
// dark centers and petal edges are retained when the stems change direction.
constant float4 flowers[] = {
    {1034,913,13,10}, {1095,893,15,13}, {1124,881,13,12},
    {1158,857,17,13}, {1149,882,11,10}, {1164,908,13,11},
    {1274,870,14,10}, {1298,862,14,13}, {1383,836,16,12},
    {1387,865,22,15}, {1419,843,20,15}, {1467,813,21,15},
    {1492,803,11,10}, {1494,895,17,11}, {1560,865,19,13},
    {1578,818,18,13}, {1595,807,17,12}, {1569,753,12,10},
    {1644,721,17,12}, {1624,748,10,9}, {1610,765,10,9}
};

vertex Varying springPlate(uint v [[vertex_id]], constant float4 &s [[buffer(0)]]) {
    float2 p = float2((v << 1u) & 2u, v & 2u);
    // Schedule a single passing breeze per minute, with uneven quiet gaps.
    // Evaluate once per vertex, leaving the usual still plate between events.
    uint slot = uint(s.x / 60.);
    float age = s.x - 60.*float(slot) - 5. - 22.*seed(slot);
    bool mist = (slot & 1u) != 0;
    float phase = saturate(age / (mist ? 14. : 9.));
    float envelope = smoothstep(0.,.24,phase) * smoothstep(0.,.24,1.-phase);
    float4 event = float4(phase, envelope, mist ? 1. : 0., seed(slot+97u));
    return {float4(p * float2(2,-2) + float2(-1,1),0,1), (p-.5)*s.zw+cropCenter(s), event};
}

fragment float4 springGround(Varying in [[stage_in]], texture2d<float> art [[texture(0)]]) {
    float2 p = in.uv * canvas;
    float phase = in.color.x, strength = in.color.y;
    float2 shift = 0;
    float light = 0;
    if (strength > 0.) {
        if (in.color.z > .5) {
            // The ribbon of fog between the cypresses and the distant ridge.
            float2 q = (p-float2(792,233)) / float2(280,23);
            float mask = 1.-smoothstep(.16,1.,dot(q,q));
            float roll = sin(.021*p.x + .062*p.y - 5.*phase);
            // Drift in one direction, dissolving back to the resting fog.
            shift = float2(-26.*phase, 2.6*roll) * mask * strength;
            light = .026*roll*mask*strength;
        } else {
            // Follow the slope inside one field. A leading glint and cooler
            // trailing band suggest grass turning toward and away from the sun.
            float slope = p.y - 448. - .103*(p.x-820.);
            float2 q = float2((p.x-820.)/483., slope/72.);
            float mask = 1.-smoothstep(.24,1.,dot(q,q));
            float front = p.x - (290.+1060.*phase) + .68*slope
                        + 19.*sin(.039*slope + 6.*in.color.w + .007*p.x);
            float crest = 1.-smoothstep(0.,128.,abs(front));
            float wake = 1.-smoothstep(0.,154.,abs(front+130.));
            float lift = strength*mask*(crest-.56*wake);
            shift = float2(-3.4,1.35)*lift;
            light = .068*lift;
        }
    }
    float3 rgb = art.sample(paint,in.uv + shift/canvas).rgb;
    return float4(rgb * (1.+light), 1);
}

// Fill the small areas revealed under the cutouts with nearby unoccupied turf.
// This pass is independent of the clock and wind.
vertex Varying springTurf(uint v [[vertex_id]], uint i [[instance_id]], constant float4 &s [[buffer(0)]]) {
    float4 box = flowers[i];
    float2 q = corner(v);
    float2 p = box.xy + box.zw * q * 1.19;
    float2 offset = float2(-47 - 26*seed(i), -12 + seed(i+42)*22);
    if (i >= 1 && i <= 7) offset = float2(1210 - box.x, -11);
    if (i >= 8 && i <= 10) offset = float2(1338 - box.x, -16);
    if (i == 11 || i == 12) offset = float2(-45, -31);
    if (i == 14) offset = float2(-30, 23);
    if (i == 15 || i == 16) offset = float2(-48, 6);
    if (i >= 17) offset = float2(-91, -4);
    return {project(p,s), q, float4(p / canvas, (p+offset) / canvas)};
}
fragment float4 springFill(Varying in [[stage_in]], texture2d<float> art [[texture(0)]]) {
    float3 grass = art.sample(paint,in.color.zw).rgb;
    float3 old = art.sample(paint,in.color.xy).rgb;
    float red = smoothstep(.035,.22,old.r-old.g);
    float mask = 1-smoothstep(.68,1.04,length(in.uv));
    return float4(grass,max(mask,red*(1-smoothstep(.85,1.,max(abs(in.uv.x),abs(in.uv.y))))));
}

struct Stem {
    float2 root;
    float height, lean, bend;
    float2 point(float f) {
        float dx = lean + bend*f;
        return root + float2(dx, -height + (dx*dx-lean*lean)/max(1.,2.*height))*f;
    }
    float angle() { return atan2(lean+2*bend,height); }
};
constant uint flowerCount = sizeof(flowers) / sizeof(flowers[0]);
float4 flowerSource(uint i) {
    return flowers[i < flowerCount ? i : (i*7u + i/3u) % flowerCount];
}
float flowerScale(uint i) {
    return i < flowerCount ? 1. : .13 + .19*seed(i+233);
}
Stem flowerStem(uint i, float t) {
    float4 box = flowerSource(i);
    if (i >= flowerCount) {
        // Small loose colonies along the sunlit seam behind the taller plants.
        float cluster = float((i-flowerCount)/7);
        box.x = 620. + cluster*156. + 105.*seed(i+29);
        box.y = 927. - .153*box.x + 12.*sin(.008*box.x) + seed(i+367)*36.;
        box.zw *= flowerScale(i);
    }
    float h = box.z * (4.2 + 1.9*seed(i+100));
    float lean = (seed(i+13)-.5)*h*.33;
    float2 root = box.xy + float2(-lean,h + box.w*.44);
    float phase = seed(i+11)*6.28;
    float bend = h * (.143*wind(root,t-.18,phase) + .022*sin(1.73*t+phase));
    return {root,h,lean,bend};
}
vertex Varying springStem(uint v [[vertex_id]], uint i [[instance_id]], constant float4 &s [[buffer(0)]], constant float &age [[buffer(1)]]) {
    Stem stem = flowerStem(i,s.x);
    float f = float(v/2)/6.;
    float side = (v&1u) ? 1. : -1.;
    float2 p = stem.point(f);
    float width = (.65 + stem.height * .006) * (1.-.38*f) * sqrt(flowerScale(i));
    float distance = side * (width/s.y + .68);
    p.x += distance*s.y;
    float3 green = mix(float3(.16,.17,.035),float3(.56,.52,.13),.35*f+.32*(side+1));
    float drop = saturate((age - 1.15*seed(i+93u))/.95);
    p.y += 1100.*drop*drop;
    return {project(p,s),float2(distance,width/s.y),float4(green,smoothstep(0.,.28,f)*(.43+.57*flowerScale(i)))};
}
vertex Varying springPoppy(uint v [[vertex_id]], uint i [[instance_id]], constant float4 &s [[buffer(0)]], constant float &age [[buffer(1)]]) {
    Stem stem = flowerStem(i,s.x);
    float4 box = flowerSource(i);
    float2 q = corner(v);
    float2 hinge = float2(0,box.w*.44);
    // A rigid flower head pivots at the stem tip. No scaling or UV animation.
    float angle = stem.angle() - atan2(stem.lean,stem.height);
    float2 p = stem.point(1.) + rotate((q * box.zw - hinge)*flowerScale(i),angle);
    float drop = saturate((age - 1.15*seed(i+93u))/.95);
    p.y += 1100.*drop*drop;
    return {project(p,s),q,float4((box.xy + q*box.zw)/canvas,angle,flowerScale(i))};
}
fragment float4 springPetal(Varying in [[stage_in]], texture2d<float> art [[texture(0)]]) {
    float3 c = art.sample(paint,in.color.xy).rgb;
    float r = length(in.uv);
    float edge = 1-smoothstep(.86,1.04,r);
    float pigment = smoothstep(.038,.22,c.r-c.g);
    float heart = 1-smoothstep(.28,.62,r);
    return float4(c*(1.+.12*in.color.z), max(heart,pigment*edge)*(.57+.43*in.color.w));
}

// The two belts of grass have different plant heights, wind phases and speeds.
// Each pair of vertices follows a curved stem from its fixed foot to a fine tip.
vertex Varying springGrass(uint v [[vertex_id]], uint i [[instance_id]], constant float4 &s [[buffer(0)]], constant float &age [[buffer(1)]]) {
    float phase = seed(5*i+3)*6.28;
    float depth = seed(5*i+1);
    float x = seed(5*i+2)*1692.-10.;
    float ridge = 923.-.151*x+7.*sin(.008*x+.4);
    float y = mix(ridge, 975., depth);
    float reach = smoothstep(.03,.89,depth)*(.38+.62*smoothstep(350.,1390.,x));
    float h = (7.+68.*reach)*(.42+.77*seed(5*i+4));
    bool distant = i < 2400;
    if (distant) {
        x = 397.+seed(5*i+2)*1290.;
        float crest = min(578.+(x-397.)*.126, 596.-.076*(x-940.));
        y = crest + 4. + depth * (60. + 17.*sin(x*.017)+10.*sin(x*.041));
        h = 4.+9.*seed(5*i+4);
        reach = .02;
    }
    float2 root = float2(x,y);
    float f = float(v/2)/4.;
    float side = (v&1u) ? 1. : -1.;
    float breeze = wind(root,s.x+depth*.45,phase);
    float lean = h*(.27*sin(phase)-.055);
    Stem stem = {root,h,lean,h*(.29*breeze+.13*cos(phase*7.))};
    float2 p = stem.point(f);
    float width = (distant ? .75 : .5+.82*reach)*(1.-.94*f*f);
    // Expand the rasterized ribbon by a subpixel apron. Carry signed distance
    // and half-width in screen pixels for analytical coverage at the tip.
    float distance = side * (width/s.y + .68);
    p.x += distance*s.y;
    float sun = seed(5*i+5);
    float3 foot = mix(float3(.093,.105,.023),float3(.39,.34,.084),sun);
    float3 tip = mix(float3(.33,.39,.09),float3(1.,.77,.33),sun*sun);
    float3 pigment = mix(foot,tip,f) * (1.+side*.13+breeze*.15);
    // Broadside tips turn gold as the front passes over the far hillside.
    if (distant) {
        float catchLight = smoothstep(-.44,.54,breeze);
        pigment = mix(float3(.24,.26,.077),float3(.92,.75,.29),f*catchLight);
    }
    float alpha = distant ? .24*(1.-smoothstep(.48,1.,depth)) : mix(.38,.87,reach);
    float drop = saturate((age - 1.15*seed(i+93u))/.95);
    p.y += 1100.*drop*drop;
    return {project(p,s),float2(distance,width/s.y),float4(pigment,alpha*smoothstep(0.,.28,f))};
}
fragment float4 springFiber(Varying in [[stage_in]]) {
    float halfWidth = in.uv.y;
    float coverage = saturate(.5 + halfWidth - abs(in.uv.x)) - saturate(.5 - halfWidth - abs(in.uv.x));
    return float4(in.color.rgb,in.color.a * coverage);
}

// Loose panicles catch the sun along the crest. The grains grow in pairs
// along the same curved centerline, so none detach in a gust.
vertex Varying springOats(uint v [[vertex_id]], uint i [[instance_id]], constant float4 &s [[buffer(0)]], constant float &age [[buffer(1)]]) {
    uint plant = i / 9;
    uint part = i % 9;
    float depth = seed(plant*9+71);
    float x = 165. + 1515.*seed(plant*9+72);
    float y = 923. - .151*x + 7.*sin(.008*x+.4) + depth*274.;
    float2 root = float2(x,y);
    float variety = seed(plant*9+73);
    float h = (11. + .046*x) * (.27 + .78*variety) * (.65 + depth*.69);
    float phase = 6.28 * seed(plant*9+74);
    float sway = wind(root,s.x-.11,phase);
    Stem stem = {root,h,.21*h*sin(phase),h*(.19*sway+.09*cos(phase*3.))};
    float2 p;
    float z = h/74.;
    float2 uv;
    float f;
    if (part == 0) {
        f = float(v/2)/5.;
        float w = (.29 + z*.28)*(1.-.4*f)/s.y;
        uv = float2(((v&1u) ? 1. : -1.)*(w+.68), w);
        p = stem.point(f) + float2(uv.x*s.y,0);
    } else {
        float grain = seed(i+207);
        f = 1.-(.021+.025*seed(plant+49))*float(part-1);
        float side = (part&1u) ? 1. : -1.;
        float a = stem.angle() + side*(.16+.075*float(part)+.46*grain) + .22*sin(phase);
        float b = float(v/2)/5.;
        float w = (.1 + (.5+.46*grain)*sin(3.14159*b))*z/s.y;
        uv = float2(((v&1u) ? 1. : -1.)*(w+.68),w);
        p = stem.point(f) + rotate(float2(uv.x*s.y + side*b*b*z*1.6,-b*(1.+(2.+grain*4.)*z)),a);
    }
    float3 gold = mix(float3(.46,.38,.09),float3(1.,.81,.4),smoothstep(.2,1.,f));
    float alpha = part == 0 ? .46 : .39+.36*seed(i+502);
    float drop = saturate((age - 1.15*seed(plant+93u))/.95);
    p.y += 1100.*drop*drop;
    return {project(p,s),uv,float4(gold*(.77+.1*sway+.18*seed(plant+80)),alpha*smoothstep(0.,.37,f))};
}
}
