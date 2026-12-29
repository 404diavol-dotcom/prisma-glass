// Seven spectral bands, with additional samples near the bevel.
Texture2D<float4> scene : register(t0);
Texture2D<float4> scattered : register(t1);
Texture2D<float4> shoulder : register(t2);
SamplerState smoothSampler : register(s0);
RWTexture2D<uint> target : register(u0);

cbuffer Settings : register(b0)
{
    float2 size, position, tilt;
    float spread, thickness;
    float2 origin, extent;
    float protect, reflectionGain, dispersion, tint;
    float bounce, cornerRadius;
    uint nativeWindow;
    float reserved;
    float2 blurScale, blurBias;
    float2 blurMin, blurMax;
};

float3 encode(float3 v)
{
    v = saturate(v);
    return v <= .0031308 ? 12.92 * v : 1.055 * pow(v, 1. / 2.4) - .055;
}
float bell(float x)
{
    return exp2(-1.442695 * x * x);
}
float fresnel(float n, float a, float b)
{
    float2 u = float2(a, n * a), v = float2(n * b, b);
    float2 f = (u - v) / max(.0001, u + v);
    return .5 * dot(f, f);
}
float2 toBlurUV(float2 uv)
{
    return clamp(uv * blurScale + blurBias, blurMin, blurMax);
}
float3 screenAt(float2 coord, float2 texel)
{
    float2 p = clamp(origin + coord + .5, .5, extent - .5);
    return scene.SampleLevel(smoothSampler, p * texel, 0).rgb;
}
float3 diffuseAt(float2 coord, float2 texel)
{
    float2 uv = clamp(origin + coord + .5, .5, extent - .5) * texel;
    return scattered.SampleLevel(smoothSampler, toBlurUV(uv), 0).rgb;
}
float3 sampleEdge(float2 uv, float d, float w1)
{
    float3 sc = scene.SampleLevel(smoothSampler, uv, 0).rgb;
    if (d <= 4.)
        return sc;
    return lerp(sc, shoulder.SampleLevel(smoothSampler, toBlurUV(uv), 0).rgb, w1);
}
float3 sampleMid(float2 uv, float d, float w1, float w2)
{
    float2 buv = toBlurUV(uv);
    float3 mid = shoulder.SampleLevel(smoothSampler, buv, 0).rgb;
    if (d < 29.)
        mid = lerp(scene.SampleLevel(smoothSampler, uv, 0).rgb, mid, w1);
    if (d > 12.)
        mid = lerp(mid, scattered.SampleLevel(smoothSampler, buv, 0).rgb, w2);
    return mid;
}
float3 studio(float3 ray, float2 uv, float2 eye, float width)
{
    float2 p = ray.xy + .68 * uv + eye * .86;
    float2 q = float2(.91 * p.x + .415 * p.y, -.415 * p.x + .91 * p.y);
    float invW = 1. / width;
    float panel = bell((q.x + .64) * 6 * invW) * bell((q.y + .28) * 1.5);
    float bar = bell((p.y + .77 + .18 * p.x) * 17 * invW) * bell((p.x + .4) * 2.8);
    float strip = bell((q.x - .82) * 31 * invW) * bell((q.y - .09) * 2.8);
    float base = bell((p.y - .78 - .17 * p.x) * 22 * invW) * bell((p.x - .32) * 3.5);
    return .012 +
           ((1.1 * panel + 6 * bar) * float3(.94, .976, 1) + (6 * strip + 3 * base) * float3(1, .978, .944)) *
               invW;
}

static const float3 weights[7] = {float3(.44, 0, 0),      float3(.37, .075, 0), float3(.17, .23, 0),
                                  float3(.02, .38, .035), float3(0, .25, .17),  float3(0, .065, .36),
                                  float3(0, 0, .435)};
static const float band[7] = {-.090, -.061, -.030, 0, .038, .085, .146};

struct Surface
{
    float3 incident, normal, backNormal;
    float2 slope, p, texel, base;
    float z, gap, rearHeight, edge, zDiff, zPlusGap, w1, w2;
    float3 transmission, edgeLight, intGhost;
};

Surface surfaceAt(float2 p, float2 n, float d, float2 texel, float2 eye, float wedge, bool isBorder)
{
    Surface r;
    float2 delta = p + .5 - size * .5;
    float2 halfSize = max(size * .5, 1.);
    float2 a = delta / halfSize;
    float2 lean = tilt * .29;
    float2 a2 = a * a;
    float2 gradient = thickness * (.29 * a + .065 * a * a2 + lean) / halfSize;
    float h = thickness * (1.18 - dot(.145 * a2 + .01625 * a2 * a2 + lean * a, float2(1, 1)));
    if (d >= 42.)
    {
        r.z = h;
        r.normal = normalize(float3(gradient, 1));
        r.transmission = 1. - tint * float3(1., .965, .91);
    }
    else
    {
        float lip = min(10., thickness * .36);
        float t = saturate(1 - max(d, .035) / 24.);
        float sag = t * t * t, slope = 3. * t * t / 24.;
        if (d > 6.)
        {
            float x = d - 6., v = saturate(1. - x / 36.), q = 1. / (1. + x / 18.);
            float base = .421875 * v * v * v * q;
            sag = base * v;
            slope = base * (1. / 9. + v * q / 18.);
        }
        float arc = sqrt(max(.0001, 1. - sag));
        float bend = lip * .5 * slope / arc;
        r.z = h - lip * (1 - arc);
        r.normal = normalize(float3(gradient + n * bend, 1));
        r.transmission = 1. - tint * smoothstep(9., 42., d) * float3(1., .965, .91);
    }
    r.slope = delta / 790. + eye * .53;
    r.incident = normalize(float3(r.slope, -1));
    float2 cut = thickness * wedge * float2(.26, -.12) / halfSize;
    r.backNormal = normalize(float3(-cut, 1));
    r.rearHeight = dot(cut, delta);
    r.p = p;
    r.texel = texel;
    r.gap = 21. + .42 * thickness;
    r.edge = d;
    r.zPlusGap = r.gap + r.z;
    r.base = r.p - r.slope * r.zPlusGap;
    r.zDiff = (r.z - r.rearHeight) * r.backNormal.z;
    r.w1 = d < 29. ? smoothstep(4., 29., d) : 1.;
    r.w2 = d > 12. ? smoothstep(12., 62., d) : 0.;
    r.edgeLight = isBorder ? screenAt(p + r.normal.xy * 20., texel) : 0;
    r.intGhost = 0;
    if (!isBorder)
    {
        float3 D0 = refract(r.incident, r.normal, 1. / 1.519);
        float p0 = r.zDiff / max(.18, saturate(-dot(D0, r.backNormal)));
        float3 e0 = refract(D0, r.backNormal, 1.519);
        float2 b0 = D0.xy * p0;
        float2 l0 = r.base + b0 + e0.xy * (r.zPlusGap + D0.z * p0) / max(.29, -e0.z);
        float2 t0 = l0 - r.p;
        l0 = r.p + t0 * rsqrt(1. + dot(t0, t0) * (1. / 1600.));
        float2 uv0 = clamp(origin + l0 + 2. * b0 + .5, .5, extent - .5) * texel;
        r.intGhost = (d >= 62.) ? scattered.SampleLevel(smoothSampler, toBlurUV(uv0), 0).rgb
                                : sampleMid(uv0, d, r.w1, r.w2);
    }
    return r;
}

struct RayPath
{
    float2 uv, ghostUV;
    float front, rear, attenuation;
};

// Share the same refraction and Fresnel math across all sampling paths.
RayPath traceRay(Surface surface, float index, float3 incident)
{
    float3 inside = refract(incident, surface.normal, 1. / index);
    float cosIn = saturate(-dot(incident, surface.normal));
    float cosBack = saturate(-dot(inside, surface.backNormal));
    float path = surface.zDiff / max(.18, cosBack);
    float3 exitRay = refract(inside, surface.backNormal, index);
    float2 back = inside.xy * path;
    float remain = surface.zPlusGap + inside.z * path;
    float2 landing = surface.base + back + exitRay.xy * remain / max(.29, -exitRay.z);
    float2 travel = landing - surface.p;
    landing = surface.p + travel * rsqrt(1. + dot(travel, travel) * (1. / 1600.));

    RayPath ray;
    ray.front = fresnel(index, cosIn, saturate(-dot(inside, surface.normal)));
    ray.rear = fresnel(1. / index, cosBack, saturate(-dot(exitRay, surface.backNormal)));
    ray.uv = clamp(origin + landing + .5, .5, extent - .5) * surface.texel;
    ray.ghostUV = clamp(origin + landing + 2. * back + .5, .5, extent - .5) * surface.texel;
    ray.attenuation = exp(-path * .00039);
    return ray;
}

float3 traceCenter(Surface r, float n, float3 env, bool pureCenter)
{
    RayPath ray = traceRay(r, n, r.incident);
    float3 transmitted = pureCenter ? scattered.SampleLevel(smoothSampler, toBlurUV(ray.uv), 0).rgb
                                    : sampleMid(ray.uv, r.edge, r.w1, r.w2);
    float3 energy = lerp(transmitted * r.transmission, r.intGhost * ray.front, ray.rear) * ray.attenuation;
    return lerp(energy, env, ray.front);
}

float3 sampleBevel(Surface r, float2 uv, bool edge)
{
    return edge ? sampleEdge(uv, r.edge, r.w1) : sampleMid(uv, r.edge, r.w1, r.w2);
}

float3 shadeBevel(Surface r, RayPath ray, float3 env, float3 ghost, bool edge)
{
    float3 transmitted = sampleBevel(r, ray.uv, edge);
    float3 reflected = lerp(ghost * ray.front, r.edgeLight, smoothstep(.10, .93, ray.rear));
    float3 energy = lerp(transmitted * r.transmission, reflected, ray.rear) * ray.attenuation;
    return lerp(energy, env, ray.front);
}

// The two outer samples reuse the central ray's internal reflection.
float3 traceEdge(Surface r, float n, float2 offset, float3 env)
{
    RayPath center = traceRay(r, n, r.incident);
    RayPath plus = traceRay(r, n, normalize(float3(r.slope + offset, -1)));
    RayPath minus = traceRay(r, n, normalize(float3(r.slope - offset, -1)));
    float3 ghost = sampleBevel(r, center.ghostUV, true);
    return shadeBevel(r, center, env, ghost, true) * .28 +
           .36 * (shadeBevel(r, plus, env, ghost, true) + shadeBevel(r, minus, env, ghost, true));
}

float3 traceShoulder(Surface r, float n, float2 x, float2 y, float3 env)
{
    RayPath center = traceRay(r, n, r.incident);
    float3 ghost = sampleBevel(r, center.ghostUV, false);
    float3 light = shadeBevel(r, center, env, ghost, false) * .28;
    light += .18 * (shadeBevel(r, traceRay(r, n, normalize(float3(r.slope + x, -1))), env, ghost, false) +
                    shadeBevel(r, traceRay(r, n, normalize(float3(r.slope - x, -1))), env, ghost, false) +
                    shadeBevel(r, traceRay(r, n, normalize(float3(r.slope + y, -1))), env, ghost, false) +
                    shadeBevel(r, traceRay(r, n, normalize(float3(r.slope - y, -1))), env, ghost, false));
    return light;
}

#include "Corners.hlsli"

float3 ambientHue(float2 p, float2 texel, float2 eye, float2 n, float d)
{
    float2 center = lerp(p, size * .5, .05) + eye * 14. - n * (10. * exp(-d * .07));
    float2 axis = float2(7., 3.5), side = float2(-3.5, 7.);
    float3 light = .32 * diffuseAt(center, texel) +
                   .17 * (diffuseAt(center + axis, texel) + diffuseAt(center - axis, texel) +
                          diffuseAt(center + side, texel) + diffuseAt(center - side, texel));
    float high = max(light.r, max(light.g, light.b));
    float low = min(light.r, min(light.g, light.b));
    float span = high - low;
    return (light - low) * rcp(high + .35) * min(1., 1.35 * smoothstep(0., .35, span));
}

[numthreads(4, 8, 1)] void main(uint3 id : SV_DispatchThreadID)
{
    uint2 pix = id.xy;
    if (any(pix >= uint2(size)))
        return;
    uint w, h;
    scene.GetDimensions(w, h);
    float2 texel = 1. / float2(w, h);
    float2 p = pix, delta = p + .5 - size * .5, uv = delta / size;
    float rad = min(cornerRadius, min(size.x, size.y) * .5);
    float2 q = abs(delta) - size * .5 + rad;
    float2 v = max(0, q);
    float d = rad - length(v) - min(max(q.x, q.y), 0);
    if (d <= -.708)
    {
        target[pix] = 0u;
        return;
    }
    float2 n = sign(delta) * (any(v > 0) ? normalize(v) : (q.x > q.y ? float2(1, 0) : float2(0, 1)));
    float2 eye = position * .62 + tilt * 2.18;
    float facing = dot(n, normalize(float2(-.6, -.8) + eye * .64));
    float across = uv.x + .47 * uv.y + eye.x * .7 + eye.y * .36;
    float ridge = across + .29 + .09 * uv.y + .055 * uv.y * uv.y;
    float pane = bell(ridge * 6.1) * smoothstep(-.2, -.095, ridge) * smoothstep(0, .6, .37 - uv.y);
    float acrossBell = bell((across - .31) * 12);
    float dispScale = dispersion * 1.22;
    float wedge = saturate(dispersion);
    float3 color = 0;

    [branch] if (d >= 23.)
    {
        Surface r = surfaceAt(p, n, d, texel, eye, wedge, false);
        float3 env = studio(reflect(r.incident, r.normal), uv, eye, 1. + .65 * smoothstep(3., 56., d));
        env = lerp(.028 + pane * .3, env,
                   saturate(exp(-.84 * d) + .055 * bell((d - 7.) / 8.) + .24 * smoothstep(6., 56., d)));
        env = (env * lerp(.24, 1., exp(-d * .62)) + .67 * pane + .08 * acrossBell) * reflectionGain;
        bool pureCenter = d >= 62.;
        if (dispersion <= 0.)
        {
            color = traceCenter(r, 1.519, env, pureCenter);
        }
        else
        {
            [loop] for (int i = 0; i < 7; i++)
                color += weights[i] * traceCenter(r, 1.519 + band[i] * dispScale, env, pureCenter);
        }
    }
    else if (d >= 8.)
    {
        Surface r = surfaceAt(p, n, d, texel, eye, wedge, true);
        float3 env = studio(reflect(r.incident, r.normal), uv, eye, 1. + .65 * smoothstep(3., 56., d));
        env = lerp(.028 + pane * .3, env,
                   saturate(exp(-.84 * d) + .055 * bell((d - 7.) / 8.) + .24 * smoothstep(6., 56., d)));
        env = (env * lerp(.24, 1., exp(-d * .62)) + .67 * pane + .08 * acrossBell) * reflectionGain;
        float cone =
            (.0012 + .047 * spread) * (.68 + .32 * smoothstep(0, 38, d)) * (1. - smoothstep(10., 23., d));
        float2 d0 = cone * float2(.91712082, .39860933), d1 = cone * float2(-.39860933, .91712082);
        if (dispersion <= 0.)
        {
            color = traceShoulder(r, 1.519, d0, d1, env);
        }
        else
        {
            [loop] for (int j = 0; j < 7; j++)
            {
                float nG = 1.519 + band[j] * dispScale;
                color += weights[j] * traceShoulder(r, nG, d0, d1, env);
            }
        }
    }
    else
    {
        [loop] for (int s = 0; s < 4; s++)
        {
            float st = (s - 1.5) * .25;
            float ds = d - st;
            Surface r = surfaceAt(p + n * st, n, ds, texel, eye, wedge, true);
            float3 env = studio(reflect(r.incident, r.normal), uv, eye, 1. + .65 * smoothstep(3., 56., ds));
            env = lerp(
                .028 + pane * .3, env,
                saturate(exp(-.84 * max(0, ds)) + .055 * bell((ds - 7.) / 8.) + .24 * smoothstep(6., 56., ds)));
            env =
                (env * lerp(.24, 1., exp(-max(ds, 0) * .62)) + .67 * pane + .08 * acrossBell) * reflectionGain;
            float cone = (.0012 + .047 * spread) * (.68 + .32 * smoothstep(0, 38, ds));
            float2 dir = cone * (((s & 1) == 0) ? float2(.91712082, .39860933) : float2(-.39860933, .91712082));
            float3 sub = 0;
            if (dispersion <= 0.)
            {
                sub = traceEdge(r, 1.519, dir, env);
            }
            else
            {
                [loop] for (int j = 0; j < 7; j++)
                {
                    float nG = 1.519 + band[j] * dispScale;
                    sub += weights[j] * traceEdge(r, nG, dir, env);
                }
            }
            color += .25 * sub;
        }
    }

    float3 hue = 0;
    if (bounce > 0.)
    {
        hue = bounce * ambientHue(p, texel, eye, n, d);
        float inner = bell(ridge * 5.2);
        float bandLight = exp(-.065 * max(0., d)) * (.136 + .17 * facing * facing);
        color += reflectionGain * hue * (bandLight + .064 * inner + .05 * bell((across - .31) * 9.)) *
                 (1. - saturate(color));
    }
    if (protect > 0.)
    {
        float innerMask = smoothstep(10., 38., d);
        float Y = dot(color, float3(.2126, .7152, .0722));
        float compression = rcp(1. + Y * 4.2 * protect);
        float3 smoke = float3(.92, .97, 1.05) * compression;
        color *= lerp(1., smoke, innerMask * saturate(protect));
    }
    if (d < 23.)
    {
        float key = bell((across + .52) * 5.8);
        float kick = bell((across - .53) * 7);
        float rim = bell((d - .78) * 1.55) * (.038 + 1.55 * key + 1.18 * kick + .32 * pow(abs(facing), 9));
        float glint = bell((d - 1.16) * .86) * bell((across + .476) * 24);
        float glow = bell((d - 4) * .28) * bell((across + .465) * 14);
        float flare = bell((d - 1.8) * .65) * bell((across - .56) * 38);
        float3 rimTint = 1. + 1.12 * (hue - max(hue.r, max(hue.g, hue.b)) * .63);
        [branch] if (d < 2.4 && all(q > 0.))
        {
            float3 body = color + reflectionGain * (glint * .84 + glow * .18 * (1. + hue) + flare * .94);
            float3 radiance =
                reflectionGain * rimTint * (.038 + 1.55 * key + 1.18 * kick + .32 * pow(abs(facing), 9));
            target[pix] = shadeCorner(pix, q, rad, d, body, radiance);
            return;
        }
        color = encode(color +
                       reflectionGain * (rim * rimTint + glint * .84 + glow * .18 * (1. + hue) + flare * .94));
    }
    else
    {
        color = encode(color);
    }
    if (d < .5)
    {
        float alpha = saturate(d + .5);
        uint3 c = round(saturate(color) * alpha * 255.);
        target[pix] = ((uint)round(255. * alpha) << 24) | (c.x << 16) | (c.y << 8) | c.z;
    }
    else
    {
        uint3 c = round(saturate(color) * 255.);
        target[pix] = 0xff000000u | (c.x << 16) | (c.y << 8) | c.z;
    }
}
