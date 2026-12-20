#include <metal_stdlib>
using namespace metal;

struct Vertex { float4 position,normal,pigment,surface; };
struct Uniforms {
    float4x4 viewProjection;
    float4 eyeTime, forwardAspect, rightProgress, upCelebration, tintScene, options, scenery;
};
struct GeometryOut {
    float4 position [[position]];
    float3 world, normal;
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

fragment half4 countdown_sky_fragment(SkyOut in [[stage_in]], constant Uniforms& u [[buffer(1)]]) {
    const bool garden=u.tintScene.w>.5;
    const int mode=int(u.scenery.y);
    const bool night=garden || mode==3 || mode==5;
    const float t=u.eyeTime.w;
    const float3 cameraRay=normalize(u.forwardAspect.xyz+u.rightProgress.xyz*in.uv.x*u.forwardAspect.w*0.66
                                     +u.upCelebration.xyz*in.uv.y*0.66);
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
        const float3 warm=mode==2 ? float3(0.75,0.65,0.39) : mode==4 ? float3(0.65,0.18,0.29) : float3(0.83,0.17,0.025);
        color+=pow(raySun,28.0)*warm+pow(raySun,390.0)*(warm+0.25);
        color+=smoothstep(0.9984,0.99905,raySun)*(warm*3.8+0.35);
        color=mix(color,mix(float3(0.12,0.106,0.25),warm*0.77,horizonLight),cloud*0.43);
    }
    return half4(half3(tonemap(color)),1);
}

vertex GeometryOut countdown_mesh_vertex(uint id [[vertex_id]], const device Vertex* vertices [[buffer(0)]],
                                           constant Uniforms& u [[buffer(1)]],
                                           constant float& worldDrop [[buffer(2)]]) {
    Vertex v=vertices[id];
    float3 world=v.position.xyz+float3(0,worldDrop,0);
    if(v.surface.w>4.5 && v.surface.w<5.5) {
        float t=u.eyeTime.w, phase=world.z*0.63+world.x*1.91;
        world += float3(sin(t*0.82+phase)*0.71,cos(t*0.64+phase)*0.40,sin(t*0.42+phase)*0.41);
    }
    return {u.viewProjection*float4(world,1),world,v.normal.xyz,v.pigment,v.surface};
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

fragment half4 countdown_mesh_fragment(GeometryOut in [[stage_in]],constant Uniforms& u [[buffer(1)]]) {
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
    float finalBurst=max(0.0,u.upCelebration.w);
    // Keep the existing first four seconds, then restore the normal lighting
    // for the parked hold and collapse rather than accumulating white exposure.
    if(u.options.w>0.5) finalBurst*=1.0-smoothstep(4.0,6.0,finalBurst);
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
    float diff=max(dot(n,l),0.0);
    float3 h=normalize(v+l);
    float spec=pow(max(dot(n,h),0.0),mix(72.0,6.0,rough));
    float fresnel=pow(1.0-max(dot(n,v),0.0),4.0);
    float hemi=clamp(n.y*0.33+0.57,0.0,1.0);
    float3 lightColor=night ? float3(0.45,0.72,0.94) : mode==2 ? float3(0.98,0.93,0.74) : mode==4 ? float3(1.0,0.63,0.76) : float3(1.0,0.64,0.34);
    float3 shade=pigment*(garden ? (0.14+0.45*hemi) : (0.27+0.52*hemi));
    shade+=pigment*lightColor*diff*(0.72+metal*0.43);
    shade+=mix(float3(0.47),pigment,metal)*lightColor*(0.67*spec+0.28*fresnel);
    shade+=pigment*emissive;
    shade+=pigment*finalBurst*0.14;
    float distance=length(u.eyeTime.xyz-in.world);
    float fog=1.0-exp(-distance*(garden ? 0.019 : 0.011));
    float3 mist=night ? float3(0.074,0.14,0.19) : mode==2 ? float3(0.31,0.41,0.40) : mode==4 ? float3(0.32,0.108,0.22) : float3(0.43,0.175,0.14);
    mist *= 1.0 + u.scenery.z * float3(0.36, 0.06, -0.35);
    shade=mix(shade,mist,fog*0.83);
    return half4(half3(tonemap(shade)),1);
}

struct ParticleOut { float4 position [[position]]; float pointSize [[point_size]]; half4 color; };

static float seed1(uint n) {
    n=(n^61)^(n>>16); n*=9; n=n^(n>>4); n*=0x27d4eb2d; n=n^(n>>15);
    return float(n & 16777215u)/16777215.0;
}

vertex ParticleOut countdown_particle_vertex(uint id [[vertex_id]],constant Uniforms& u [[buffer(1)]]) {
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
