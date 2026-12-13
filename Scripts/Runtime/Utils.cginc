#ifndef UIRECT_UTILS_INCLUDED
#define UIRECT_UTILS_INCLUDED

#include "SDF.cginc"   // sdgRoundedBox (also shared with the masking clip)

// Retrieves 2 floats from a packed value
float2 unpack2floats(float value)
{
    uint valueInt = asuint(value);
    uint aInt = valueInt & 0xffff;
    uint bInt = (valueInt >> 16) & 0xffff;

    return float2((float)aInt, bInt) / 0x0000ffff;
}

// Retrieves a 32-bit color from a packed value
half4 unpackColor(float color)
{
    uint colorInt = asuint(color);
    uint r = colorInt & 0xff;
    uint g = (colorInt >> 8) & 0xff;
    uint b = (colorInt >> 16) & 0xff;
    uint a = (colorInt >> 24) & 0xff;

    // Alpha is clamped to 254 on C# side to avoid IEEE 754 NaN bit patterns when packing Color32 into floats
    uint aFixed = a >= 254 ? 255 : a;
    return half4((float)r / 255, (float)g / 255, (float)b / 255, (float)aFixed / 255);
}

float4 overlayColors(float4 cb, float4 ca)
{
    float alpha = ca.a + (1 - ca.a) * cb.a;
    float3 rgb = ca.rgb * ca.a + (1 - ca.a) * cb.rgb * cb.a;
    return alpha > 0 ? float4(rgb / alpha, alpha) : 0;
}

// Exact piecewise sRGB transfer functions (IEC 61966-2-1). pow(2.2) differs most in dark tones,
// where the GPU's exact sRGB encode on output then crushes them (authored 25/255 rendered ~19/255).
float3 srgbToLinear(float3 c)
{
    c = max(c, 0.0);
    float3 lo = c / 12.92;
    float3 hi = pow((c + 0.055) / 1.055, 2.4);
    return float3(c.r <= 0.04045 ? lo.r : hi.r,
                  c.g <= 0.04045 ? lo.g : hi.g,
                  c.b <= 0.04045 ? lo.b : hi.b);
}

float3 linearToSrgb(float3 c)
{
    c = max(c, 0.0);
    float3 lo = c * 12.92;
    float3 hi = 1.055 * pow(c, 1.0 / 2.4) - 0.055;
    return float3(c.r <= 0.0031308 ? lo.r : hi.r,
                  c.g <= 0.0031308 ? lo.g : hi.g,
                  c.b <= 0.0031308 ? lo.b : hi.b);
}

// Hermite ramp t²(3 − 2t), t = saturate((x − edge0) / (edge1 − edge0)). Unlike smoothstep (undefined
// in GLSL/Metal/SPIR-V for edge0 >= edge1), it is defined for reversed edges, and equal edges become a
// step at edge0 instead of a divide by zero.
float smoothRamp(float edge0, float edge1, float x)
{
    float d = edge1 - edge0;
    float safeD = abs(d) < 1e-6 ? (d < 0.0 ? -1e-6 : 1e-6) : d;
    float t = saturate((x - edge0) / safeD);
    return t * t * (3.0 - 2.0 * t);
}

// Corner radius of a box grown by spread s (CSS backgrounds-3): growing a small radius by the full
// spread would round square corners, so radii under s grow by s·(1 + (r/s − 1)³); a zero radius stays
// zero. Shrinking (s < 0) just subtracts, clamped at 0.
float4 spreadRadius(float4 r, float s)
{
    if (s < 0.0)
        return max(r + s, 0.0);
    float4 ratio = r / max(s, 1e-6) - 1.0;
    float4 grown = r + s * (1.0 + ratio * ratio * ratio);
    return float4(r.x < s ? grown.x : r.x + s,
                  r.y < s ? grown.y : r.y + s,
                  r.z < s ? grown.z : r.z + s,
                  r.w < s ? grown.w : r.w + s);
}

#endif // UIRECT_UTILS_INCLUDED
