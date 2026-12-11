// K0 spike: the "mesh16" test image (docs/notes/wallpaper-k0.md). One source, two entry points:
// - mesh16_compute, a Metal compute kernel writing an rgba8Unorm texture (path B);
// - mesh16_ci, a Core Image kernel in Metal Shading Language, built when KOPPSA_CI is defined (path A).
// Every pixel: a Gaussian-weighted blend in OKLab of 16 points, OKLab to linear sRGB, the sRGB transfer, grain and
// dither from an integer hash of the pixel, so both paths give the same values. Rows count from the top.

#ifdef KOPPSA_CI
#include <CoreImage/CoreImage.h>
#endif
#include <metal_stdlib>
using namespace metal;

static uint k_hash(uint x) {
    x ^= x >> 16; x *= 0x7feb352dU;
    x ^= x >> 15; x *= 0x846ca68bU;
    x ^= x >> 16;
    return x;
}

/// 0 to 1 from a pixel and a salt.
static float k_random(uint2 p, uint salt) {
    return float(k_hash(p.x ^ k_hash(p.y ^ k_hash(salt)))) / 4294967295.0f;
}

/// OKLab to linear sRGB (Ottosson).
static float3 k_oklab_to_linear(float3 lab) {
    float l_ = lab.x + 0.3963377774f * lab.y + 0.2158037573f * lab.z;
    float m_ = lab.x - 0.1055613458f * lab.y - 0.0638541728f * lab.z;
    float s_ = lab.x - 0.0894841775f * lab.y - 1.2914855480f * lab.z;
    float l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
    return float3(4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s,
                  -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s,
                  -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s);
}

static float3 k_encode(float3 c) {
    c = clamp(c, 0.0f, 1.0f);
    float3 lo = c * 12.92f;
    float3 hi = 1.055f * pow(c, float3(1.0f / 2.4f)) - 0.055f;
    return select(hi, lo, c <= 0.0031308f);
}

/// The encoded sRGB value of pixel `p` (column, row from the top). `pos[i]` is point i in pixels, `lab[i]` its tone.
/// `cell` is the grid cell in pixels; `spread` the Gaussian sigma in cells.
static float3 k_mesh(uint2 p, float2 cell, float spread, float grain, uint seed,
                     thread const float2 *pos, thread const float3 *lab) {
    float2 c = float2(p) + 0.5f;
    float3 sum = float3(0.0f);
    float total = 0.0f;
    float k = 1.0f / (2.0f * spread * spread);
    for (int i = 0; i < 16; i++) {
        float2 d = (c - pos[i]) / cell;
        float w = exp(-dot(d, d) * k);
        sum += w * lab[i];
        total += w;
    }
    float3 encoded = k_encode(k_oklab_to_linear(sum / max(total, 1e-20f)));
    // Grain: one value for the three channels, amount 0.15 of a 1/8 swing; then dither of half a step.
    float g = (k_random(p, seed) - 0.5f) * grain * 0.125f;
    float d = (k_random(p, seed ^ 0x9e3779b9U) - 0.5f) / 255.0f;
    return clamp(encoded + g + d, 0.0f, 1.0f);
}

struct MeshParams {
    uint width;
    uint height;
    float2 cell;
    float spread;
    float grain;
    uint seed;
};

kernel void mesh16_compute(texture2d<float, access::write> out [[texture(0)]],
                           constant MeshParams &params [[buffer(0)]],
                           constant float4 *points [[buffer(1)]],
                           uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= params.width || gid.y >= params.height) { return; }
    float2 pos[16];
    float3 lab[16];
    for (int i = 0; i < 16; i++) {
        pos[i] = points[2 * i].xy;
        lab[i] = points[2 * i + 1].xyz;
    }
    float3 rgb = k_mesh(gid, params.cell, params.spread, params.grain, params.seed, pos, lab);
    out.write(float4(rgb, 1.0f), gid);
}

#ifdef KOPPSA_CI
/// `points`: a 16 x 2 float image, top row the positions (x, y from the top, in pixels), bottom row the tones (OKLab).
/// `geometry`: width, height, cell width, cell height. `look`: spread, grain, seed.
[[stitchable]] float4 mesh16_ci(coreimage::sampler points, float4 geometry, float3 look, coreimage::destination dest) {
    float2 pos[16];
    float3 lab[16];
    for (int i = 0; i < 16; i++) {
        pos[i] = points.sample(points.transform(float2(float(i) + 0.5f, 1.5f))).xy;
        lab[i] = points.sample(points.transform(float2(float(i) + 0.5f, 0.5f))).xyz;
    }
    float2 coord = dest.coord();
    uint2 p = uint2(uint(floor(coord.x)), uint(floor(geometry.y - coord.y)));
    float3 rgb = k_mesh(p, geometry.zw, look.x, look.y, uint(look.z), pos, lab);
    return float4(rgb, 1.0f);
}
#endif
