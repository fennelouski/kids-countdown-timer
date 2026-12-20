#include <metal_stdlib>
using namespace metal;

struct FuseSpriteVertex {
    float4 position [[position]];
    float2 uv;
    float opacity;
    uint atlas [[flat]];
    uint cell [[flat]];
};

static float propSeed(float v) {
    return fract(sin(v * 12.9898 + 18.315) * 43758.5453);
}

vertex FuseSpriteVertex fuse_sprite_vertex(uint vid [[vertex_id]], uint instance [[instance_id]],
                                               constant float4 &timing [[buffer(0)]],
                                               constant uint4 &cells [[buffer(1)]]) {
    const float2 corners[] = {{-1,-1},{1,-1},{-1,1},{-1,1},{1,-1},{1,1}};
    const float2 corner = corners[vid];
    const bool later = instance >= 5;
    const uint lane = later ? instance - 5 : instance;
    // Each object gets a turn, rather than dumping a stack of copies. The
    // secondary launch reverses lane order but still passes each asset once.
    const uint cellID = cells[later ? (2u+3u*lane)%4u : lane%4u];
    const float scene = timing.z;
    const float seed = scene*31.131 + float(instance)*5.937;
    const float start = (later ? 2.15 : .045) + float(lane)*(later ? .115 : .075)
                        + propSeed(seed+4.)*.075;
    const float life = (later ? 3.45 : 2.58) + propSeed(seed+8.)*(later ? .79 : .58);
    const float age = timing.y-start;
    const float t = clamp(age/life,0.,1.);
    const float aspect = timing.x;
    // Simulated horizontal drag and vertical gravity. Every path starts at
    // exactly the hero center; no pop at a pre-offset circle. Vary depth with
    // a size change, not perspective warping of the illustrated sprite.
    const float angle = later ? float(lane)*1.57 + .54 : float(lane)*1.256637 + 0.22;
    const float yaw = (propSeed(scene+83.)-.5)*.36 + (propSeed(seed+3.)-.5)*.25;
    const float dx = cos(angle+yaw);
    const float dy = sin(angle+yaw);
    const float fly = 1.0-pow(1.0-t, 2.45);
    const float drift = (propSeed(seed+22.)-.5) * t*t * .22;
    float2 center = float2(dx*(later ? .66 : .77)*fly+drift,
                           dy*(later ? .60 : .68)*fly + .29*t - .98*t*t);
    const float size = (later ? .105 : .140) + propSeed(seed+16.)*.04;
    const float easedSize = (0.53 + 0.53*smoothstep(0., .28, t) - .12*t*t) * size;
    const float spin = (propSeed(seed + 0.3) > .5 ? 1. : -1.) * (.8 + propSeed(seed+11.)*1.85);
    const float a = (propSeed(seed+18.)-.5)*.35 + spin*t;
    const float2 turned = float2(corner.x*cos(a)-corner.y*sin(a),corner.x*sin(a)+corner.y*cos(a));
    const float opacity = smoothstep(0.,.055,t)*(1.-smoothstep(.67,1.,t));
    const float2 quad = turned * float2(easedSize/aspect,easedSize);
    return {float4(center+quad,0.,1.),float2(corner.x,-corner.y)*.5+.5,
            opacity, cellID/16u, cellID%16u};
}

fragment float4 fuse_sprite_fragment(FuseSpriteVertex in [[stage_in]],
                                      texture2d<float> atlas0 [[texture(0)]],
                                      texture2d<float> atlas1 [[texture(1)]],
                                      texture2d<float> atlas2 [[texture(2)]]) {
    if (in.opacity <= 0.) return 0.;
    constexpr sampler linearClamp(coord::normalized, address::clamp_to_edge, filter::linear);
    const float2 cell = float2(in.cell % 4u,in.cell / 4u);
    const float2 tileUV = (cell + clamp(in.uv,0.004,0.996))*.25;
    const float4 prop = in.atlas == 0u ? atlas0.sample(linearClamp,tileUV)
                      : in.atlas == 1u ? atlas1.sample(linearClamp,tileUV)
                                      : atlas2.sample(linearClamp,tileUV);
    // CPU uploaded premultiplied RGBA. Scale RGB and alpha together, then
    // composite .one/.oneMinusSourceAlpha without a second alpha multiply.
    return prop * in.opacity;
}
