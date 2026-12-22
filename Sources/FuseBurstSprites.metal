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
                                               constant uint4 &cells [[buffer(1)]],
                                               constant float4 *launches [[buffer(2)]]) {
    const float2 corners[] = {{-1,-1},{1,-1},{-1,1},{-1,1},{1,-1},{1,1}};
    const float2 corner = corners[vid];
    const float4 launch = launches[instance];
    const bool later = launch.w > .5;
    const uint lane = later ? instance - 12 : instance;
    const uint cellID = cells[later ? (2u+3u*lane)%4u : lane%4u];
    const float scene = timing.z;
    const float seed = scene*31.131 + float(instance)*5.937;
    const float life = (later ? 3.45 : 2.58) + propSeed(seed+8.)*(later ? .79 : .58);
    const float age = timing.y-launch.z;
    const float t = clamp(age/life,0.,1.);
    const float aspect = timing.x;
    // Stagger adjacent directions. Props emerge small, then tumble toward
    // the viewer while horizontal drag and gravity take over.
    const float angle = float(lane)*6.283185/(later ? 10. : 12.) + (later ? .39 : .14)
                      + (propSeed(seed+3.)-.5)*.19;
    const float depth = propSeed(seed+16.);
    const float fly = 1. - exp(-max(0.,age)*(later ? 1.38 : 1.95));
    const float reach = (later ? .78 : .90) + .15*(depth-.5);
    const float drift = (propSeed(seed+22.)-.5) * t*t * .22;
    float2 center = launch.xy / float2(aspect, 1.);
    center += float2(cos(angle)*reach*fly+drift,
                     sin(angle)*.84*fly + .49*t - 1.30*t*t);
    const float size = (later ? .135 : .16) + depth*.075;
    const float easedSize = (.09 + .96*smoothstep(0., .43, age) - .20*t*t) * size;
    const float spin = (propSeed(seed + 0.3) > .5 ? 1. : -1.) * (.8 + propSeed(seed+11.)*1.85);
    const float a = (propSeed(seed+18.)-.5)*.35 + spin*t;
    const float2 turned = float2(corner.x*cos(a)-corner.y*sin(a),corner.x*sin(a)+corner.y*cos(a));
    // Fade returning props before they drift back over the settled illustration.
    const float clearance = smoothstep(.34, .64, length(center * float2(aspect, 1.)));
    const float visibility = mix(1., clearance, smoothstep(4.25, 5.25, timing.y));
    const float opacity = visibility * smoothstep(0.,.055,t)*(1.-smoothstep(.67,1.,t));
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
