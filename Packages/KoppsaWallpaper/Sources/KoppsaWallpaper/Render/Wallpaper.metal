// Wallpaper kernels (doc 10, 7; docs/notes/wallpaper-k0.md). Compiled at run time with makeLibrary(source:), fast
// math off, so the same recipe and size always give the same bytes.
//
// Pass 1, one kernel per form: the composition in linear light into an rgba16Float working texture (at the output
// size, or smaller when the blur is wide). Mesh draws its bent grid with a render pipeline instead (doc 10, 7.2). Then an optional separable Gaussian blur on that texture. Pass 2,
// wp_finish: light falloff, grain, the sRGB transfer and dither into the rgba8Unorm output. With WP_P3 defined (K4b)
// the linear light is Display P3's instead of sRGB's; the transfer is the same.

#include <metal_stdlib>
using namespace metal;

// MARK: Shared

struct FormUniforms {
    float4 m0;      // working.x = m0.x * x + m0.y * y + m0.z, for output pixel coordinates x, y
    float4 m1;      // working.y = m1.x * x + m1.y * y + m1.z
    float4 shape0;  // linear: line centre (xy), direction over length (zw); radial: centre (xy), focal point (zw)
    float4 shape1;  // radial: rows of the matrix from centred working space to the unit circle
    float4 base;    // the first stop in linear sRGB (what a translucent stop sits on)
    float4 misc;    // x: output pixels per working-texture pixel
    float4 extra;   // conic: the mean of the stops (OKLab, alpha)
    uint4 flags;    // repeat mode, blend style, stop count
};

struct Stop {
    float4 lab;    // OKLab, alpha
    float4 shape;  // position, midpoint, easing, 0
};

struct FinishUniforms {
    uint4 size;      // width, height, seed (low and high 32 bits)
    float4 grain;    // working-texture pixels per output pixel, amount, cell side in output pixels, tinted
    float4 falloff;  // signed amount, centre x, centre y, 1 / half diagonal (of the output frame)
    float4 darkLab;
    float4 lightLab;
    float4 darkLinear;
    float4 lightLinear;
    int4 origin;     // the output frame's top left in this render (K5): grain and dither count from it;
                     // z: the first row of this band of the finish pass (audit 6, S9)
};

static uint k_hash(uint x) {
    x ^= x >> 16; x *= 0x7feb352dU;
    x ^= x >> 15; x *= 0x846ca68bU;
    x ^= x >> 16;
    return x;
}

/// 0 to 1 from a pixel and two salts.
static float k_random(uint2 p, uint a, uint b) {
    return float(k_hash(p.x ^ k_hash(p.y ^ k_hash(a ^ k_hash(b))))) / 4294967295.0f;
}

static float3 k_lab_to_linear(float3 lab) {
    float l_ = lab.x + 0.3963377774f * lab.y + 0.2158037573f * lab.z;
    float m_ = lab.x - 0.1055613458f * lab.y - 0.0638541728f * lab.z;
    float s_ = lab.x - 0.0894841775f * lab.y - 1.2914855480f * lab.z;
    float l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_;
#if WP_P3
    // LMS to linear Display P3: linear sRGB to P3 (the inverse of doc 02, 3.4) after LMS to linear sRGB (K4b).
    return float3(3.1277689871f * l - 2.2571357961f * m + 0.1293668090f * s,
                  -1.0910090479f * l + 2.4133317587f * m - 0.3223227108f * s,
                  -0.0260108130f * l - 0.5080413258f * m + 1.5340521390f * s);
#else
    return float3(4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s,
                  -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s,
                  -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s);
#endif
}

static float3 k_linear_to_lab(float3 c) {
#if WP_P3
    // Linear Display P3 to LMS: doc 02's M1 after P3 to linear sRGB (doc 02, 3.4).
    float l = 0.4813798544f * c.r + 0.4621183697f * c.g + 0.0565017758f * c.b;
    float m = 0.2288319449f * c.r + 0.6532168128f * c.g + 0.1179512422f * c.b;
    float s = 0.0839457557f * c.r + 0.2241652688f * c.g + 0.6918889754f * c.b;
#else
    float l = 0.4122214708f * c.r + 0.5363325363f * c.g + 0.0514459929f * c.b;
    float m = 0.2119034982f * c.r + 0.6806995451f * c.g + 0.1073969566f * c.b;
    float s = 0.0883024619f * c.r + 0.2817188376f * c.g + 0.6299787005f * c.b;
#endif
    float l_ = copysign(pow(abs(l), 1.0f / 3.0f), l);
    float m_ = copysign(pow(abs(m), 1.0f / 3.0f), m);
    float s_ = copysign(pow(abs(s), 1.0f / 3.0f), s);
    return float3(0.2104542553f * l_ + 0.7936177850f * m_ - 0.0040720468f * s_,
                  1.9779984951f * l_ - 2.4285922050f * m_ + 0.4505937099f * s_,
                  0.0259040371f * l_ + 0.7827717662f * m_ - 0.8086757660f * s_);
}

static float3 k_encode(float3 c) {
    c = clamp(c, 0.0f, 1.0f);
    float3 lo = c * 12.92f;
    float3 hi = 1.055f * pow(c, float3(1.0f / 2.4f)) - 0.055f;
    return select(hi, lo, c <= 0.0031308f);
}

static float k_repeat(float t, uint mode) {
    if (mode == 1) { return t - floor(t); }
    if (mode == 2) {
        float u = t - 2.0f * floor(t * 0.5f);
        return u > 1.0f ? 2.0f - u : u;
    }
    return clamp(t, 0.0f, 1.0f);
}

/// Segment progress `s` biased so the blend is half way at `m`, then eased. Hard: a sharp edge at the midpoint.
static float k_ease(float s, float m, uint easing) {
    if (easing == 4) { return s >= m ? 1.0f : 0.0f; }
    float e = pow(s, log(0.5f) / log(m));
    switch (easing) {
    case 1: return e;
    case 2: return e * e;
    case 3: return 1.0f - (1.0f - e) * (1.0f - e);
    default: return e * e * (3.0f - 2.0f * e);
    }
}

/// OKLab blend of two stops. Natural: straight. Vivid: chroma follows the two ends' chroma (no grey dip).
/// Soft: Natural at 85 % chroma.
static float4 k_blend(float4 a, float4 b, float e, uint blend) {
    float4 r = mix(a, b, e);
    if (blend == 1) {
        float c = length(r.yz);
        float target = mix(length(a.yz), length(b.yz), e);
        if (c > 1e-5f) { r.yz *= target / c; }
    } else if (blend == 2) {
        r.yz *= 0.85f;
    }
    return r;
}

static float4 k_stops(float t, constant Stop *stops, uint n, uint blend) {
    if (n <= 1 || t <= stops[0].shape.x) { return k_blend(stops[0].lab, stops[0].lab, 0.0f, blend); }
    if (t >= stops[n - 1].shape.x) { return k_blend(stops[n - 1].lab, stops[n - 1].lab, 0.0f, blend); }
    for (uint i = 0; i + 1 < n; i++) {
        float p0 = stops[i].shape.x, p1 = stops[i + 1].shape.x;
        if (t < p1) {
            float w = p1 - p0;
            float s = w > 1e-6f ? clamp((t - p0) / w, 0.0f, 1.0f) : 1.0f;
            float e = k_ease(s, stops[i].shape.y, uint(stops[i].shape.z));
            return k_blend(stops[i].lab, stops[i + 1].lab, e, blend);
        }
    }
    return k_blend(stops[n - 1].lab, stops[n - 1].lab, 0.0f, blend);
}

/// The stops as a ring (Conic): after the last stop a blend back to the first, over the segment between them, with
/// the last stop's easing.
static float4 k_ring(float t, constant Stop *stops, uint n, uint blend) {
    if (n <= 1) { return k_blend(stops[0].lab, stops[0].lab, 0.0f, blend); }
    float first = stops[0].shape.x, last = stops[n - 1].shape.x;
    if (t >= first && t < last) { return k_stops(t, stops, n, blend); }
    float w = 1.0f + first - last;
    float x = t >= last ? t - last : t + 1.0f - last;
    float s = w > 1e-6f ? clamp(x / w, 0.0f, 1.0f) : 1.0f;
    float e = k_ease(s, stops[n - 1].shape.y, uint(stops[n - 1].shape.z));
    return k_blend(stops[n - 1].lab, stops[0].lab, e, blend);
}

/// OKLab plus alpha to opaque linear sRGB over the first stop.
static float4 k_shade(float4 lab, constant FormUniforms &u) {
    float3 c = clamp(k_lab_to_linear(lab.xyz), 0.0f, 1.0f);
    return float4(mix(u.base.rgb, c, lab.w), 1.0f);
}

static float2 k_working(uint2 gid, constant FormUniforms &u) {
    float2 p = (float2(gid) + 0.5f) * u.misc.x;
    return float2(dot(u.m0.xy, p) + u.m0.z, dot(u.m1.xy, p) + u.m1.z);
}

// MARK: Forms

kernel void wp_linear(texture2d<float, access::write> out [[texture(0)]],
                      constant FormUniforms &u [[buffer(0)]],
                      constant Stop *stops [[buffer(1)]],
                      uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 w = k_working(gid, u);
    float t = k_repeat(dot(w - u.shape0.xy, u.shape0.zw) + 0.5f, u.flags.x);
    out.write(k_shade(k_stops(t, stops, u.flags.z, u.flags.y), u), gid);
}

kernel void wp_radial(texture2d<float, access::write> out [[texture(0)]],
                      constant FormUniforms &u [[buffer(0)]],
                      constant Stop *stops [[buffer(1)]],
                      uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 d = k_working(gid, u) - u.shape0.xy;
    // The ellipse (ratio, rotation) mapped to the unit circle.
    float2 q = float2(dot(u.shape1.xy, d), dot(u.shape1.zw, d));
    // Focal-point radial gradient: circles from the focal point (t = 0) to the unit circle (t = 1).
    // |q - f (1 - t)| = t  =>  (|f|^2 - 1) t^2 + 2 (g.f) t + |g|^2 = 0 with g = q - f; the positive root.
    float2 f = u.shape0.zw;
    float2 g = q - f;
    float a = dot(f, f) - 1.0f;
    float b = 2.0f * dot(g, f);
    float c = dot(g, g);
    float t = (-b - sqrt(max(b * b - 4.0f * a * c, 0.0f))) / (2.0f * a);
    t = k_repeat(t, u.flags.x);
    out.write(k_shade(k_stops(t, stops, u.flags.z, u.flags.y), u), gid);
}

/// shape0: centre (xy), start angle, sweep (degrees); shape1: repeat count, centre softness radius (working units).
kernel void wp_conic(texture2d<float, access::write> out [[texture(0)]],
                     constant FormUniforms &u [[buffer(0)]],
                     constant Stop *stops [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 d = k_working(gid, u) - u.shape0.xy;
    // CSS angles: 0 up, clockwise (y runs down).
    float theta = atan2(d.x, -d.y) * 57.29577951308232f;
    float rel = theta - u.shape0.z;
    rel -= 360.0f * floor(rel / 360.0f);
    float sweep = u.shape0.w, repeats = u.shape1.x;
    uint n = u.flags.z, blend = u.flags.y;
    float4 lab;
    if (sweep >= 359.999f) {
        float x = rel / 360.0f * repeats;
        lab = k_ring(x - floor(x), stops, n, blend);
    } else if (rel < sweep) {
        // Joins between repeats blend through the ring; the last repeat ends on the last stop.
        float x = rel / sweep * repeats, k = floor(x);
        lab = k < repeats - 1.0f ? k_ring(x - k, stops, n, blend) : k_stops(x - k, stops, n, blend);
    } else {
        // The rest of the circle: a smooth blend from the last stop back to the first.
        float s = (rel - sweep) / (360.0f - sweep);
        lab = k_blend(stops[n - 1].lab, stops[0].lab, s * s * (3.0f - 2.0f * s), blend);
    }
    if (u.shape1.y > 0.0f) {
        float k = 1.0f - smoothstep(0.0f, u.shape1.y, length(d));
        lab = mix(lab, k_blend(u.extra, u.extra, 0.0f, blend), k);
    }
    out.write(k_shade(lab, u), gid);
}

// MARK: Aurora, Bands, Rings

/// A Natural or Vivid mix of two OKLab colours (Soft is applied once at the end, so layers never compound it).
static float3 k_mix(float3 a, float3 b, float t, uint blend) {
    float3 r = mix(a, b, t);
    if (blend == 1) {
        float c = length(r.yz);
        if (c > 1e-5f) { r.yz *= mix(length(a.yz), length(b.yz), t) / c; }
    }
    return r;
}

static float3 k_soft(float3 lab, uint blend) {
    if (blend == 2) { lab.yz *= 0.85f; }
    return lab;
}

struct AuroraLight {
    float4 geom;    // centre (xy, drift applied), cos and sin of the rotation
    float4 axes;    // 1 / major radius, 1 / minor radius, fade width e, opacity
    float4 colour;  // linear sRGB, blend (0 normal, 1 screen, 2 soft light, 3 multiply)
};

static float k_soft_light_d(float b) { return b <= 0.25f ? ((16.0f * b - 12.0f) * b + 4.0f) * b : sqrt(b); }

/// shape0: the ground in linear sRGB; shape1: glow, lightest tone's OKLab lightness.
kernel void wp_aurora(texture2d<float, access::write> out [[texture(0)]],
                      constant FormUniforms &u [[buffer(0)]],
                      constant AuroraLight *lights [[buffer(1)]],
                      uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 w = k_working(gid, u);
    float3 c = u.shape0.rgb;
    float covered = 0.0f;
    for (uint i = 0; i < u.flags.z; i++) {
        AuroraLight l = lights[i];
        float2 d = w - l.geom.xy;
        float2 local = float2(l.geom.z * d.x + l.geom.w * d.y, -l.geom.w * d.x + l.geom.z * d.y);
        float r = length(local * l.axes.xy);
        float a = l.axes.w * (1.0f - smoothstep(1.0f - l.axes.z, 1.0f, r));
        if (a <= 0.0f) { continue; }
        float3 s = l.colour.rgb, mixed;
        uint mode = uint(l.colour.w);
        if (mode == 1) {
            mixed = 1.0f - (1.0f - c) * (1.0f - s);
        } else if (mode == 2) {
            // W3C soft light.
            mixed = float3(0.0f);
            for (int k = 0; k < 3; k++) {
                mixed[k] = s[k] <= 0.5f ? c[k] - (1.0f - 2.0f * s[k]) * c[k] * (1.0f - c[k])
                                        : c[k] + (2.0f * s[k] - 1.0f) * (k_soft_light_d(c[k]) - c[k]);
            }
        } else if (mode == 3) {
            mixed = c * s;
        } else {
            mixed = s;
        }
        c = mix(c, mixed, a);
        covered += a;
    }
    float3 lab = k_linear_to_lab(max(c, 0.0f));
    if (u.shape1.x > 0.0f && covered > 1.0f) {
        float lifted = min(lab.x + u.shape1.x * 0.15f * (covered - 1.0f), u.shape1.y);
        lab.x = max(lab.x, lifted);
    }
    lab = k_soft(lab, u.flags.y);
    out.write(float4(clamp(k_lab_to_linear(lab), 0.0f, 1.0f), 1.0f), gid);
}

struct BandShape {
    float4 lab;     // OKLab (depth applied)
    float4 wave;    // offset, amplitude, 2 pi / length, phase (radians)
    float4 misc;    // half the soft edge (working units), node count
    float4 nodesA;
    float4 nodesB;
};

static float k_node(constant BandShape &b, int i) { return i < 4 ? b.nodesA[i] : b.nodesB[i - 4]; }

/// The nodes joined with Catmull-Rom over 0...1 along the edge (held flat past the ends).
static float k_nodes(constant BandShape &b, float x) {
    int n = int(b.misc.y);
    if (n < 2) { return 0.0f; }
    float s = clamp(x, 0.0f, 1.0f) * float(n - 1);
    int i = min(int(floor(s)), n - 2);
    float t = s - float(i);
    float p0 = k_node(b, max(i - 1, 0)), p1 = k_node(b, i), p2 = k_node(b, i + 1), p3 = k_node(b, min(i + 2, n - 1));
    return 0.5f * (2.0f * p1 + (p2 - p0) * t + (2.0f * p0 - 5.0f * p1 + 4.0f * p2 - p3) * t * t
                   + (3.0f * p1 - p0 - 3.0f * p2 + p3) * t * t * t);
}

/// shape0: cos and sin of the direction, one working-texture pixel in working units.
kernel void wp_bands(texture2d<float, access::write> out [[texture(0)]],
                     constant FormUniforms &u [[buffer(0)]],
                     constant BandShape *bands [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 d = k_working(gid, u) - 0.5f;
    // The band frame: the stack turned clockwise by the direction.
    float2 p = float2(u.shape0.x * d.x + u.shape0.y * d.y, -u.shape0.y * d.x + u.shape0.x * d.y) + 0.5f;
    float3 lab = bands[0].lab.xyz;
    for (uint i = 1; i < u.flags.z; i++) {
        constant BandShape &b = bands[i];
        float y = b.wave.x + b.wave.y * sin(b.wave.z * p.x + b.wave.w) + k_nodes(b, p.x);
        float h = max(b.misc.x, u.shape0.z);
        lab = k_mix(lab, b.lab.xyz, smoothstep(y - h, y + h, p.y), u.flags.y);
    }
    out.write(float4(clamp(k_lab_to_linear(k_soft(lab, u.flags.y)), 0.0f, 1.0f), 1.0f), gid);
}

struct RingShape {
    float4 geom;  // centre (xy), outer radius, half the blend width (working units)
    float4 lab;   // OKLab
};

/// shape0: cos and sin of the rotation, 1 / ellipse ratio, one working-texture pixel in working units.
/// Drawn from the outside in: the last ring fills everything, each inner ring is a filled ellipse on top.
kernel void wp_rings(texture2d<float, access::write> out [[texture(0)]],
                     constant FormUniforms &u [[buffer(0)]],
                     constant RingShape *rings [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 w = k_working(gid, u);
    uint n = u.flags.z;
    float3 lab = rings[n - 1].lab.xyz;
    for (int j = int(n) - 2; j >= 0; j--) {
        RingShape r = rings[j];
        float2 d = w - r.geom.xy;
        float2 local = float2(u.shape0.x * d.x + u.shape0.y * d.y, -u.shape0.y * d.x + u.shape0.x * d.y);
        float rho = length(float2(local.x * u.shape0.z, local.y));
        float h = max(r.geom.w, u.shape0.w);
        lab = k_mix(lab, r.lab.xyz, 1.0f - smoothstep(r.geom.z - h, r.geom.z + h, rho), u.flags.y);
    }
    out.write(float4(clamp(k_lab_to_linear(k_soft(lab, u.flags.y)), 0.0f, 1.0f), 1.0f), gid);
}

// MARK: Stripes, Tiles, Dots

struct StripeShape {
    float4 lab;   // OKLab of the stripe
    float4 edge;  // its far boundary (0...1 across), half the soft width (same units)
};

/// shape0: direction (x, y), 1 / projected extent, 0; shape1: bend amplitude (across units), 2 pi / bend length.
kernel void wp_stripes(texture2d<float, access::write> out [[texture(0)]],
                       constant FormUniforms &u [[buffer(0)]],
                       constant StripeShape *stripes [[buffer(1)]],
                       uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 d = k_working(gid, u) - 0.5f;
    float2 dir = u.shape0.xy, along = float2(-dir.y, dir.x);
    float s = dot(d, dir) * u.shape0.z + 0.5f;
    s += u.shape1.x * sin(u.shape1.y * dot(d, along));
    float3 lab = stripes[0].lab.xyz;
    for (uint i = 0; i + 1 < u.flags.z; i++) {
        float b = stripes[i].edge.x, h = stripes[i].edge.y;
        lab = k_mix(lab, stripes[i + 1].lab.xyz, smoothstep(b - h, b + h, s), u.flags.y);
    }
    out.write(float4(clamp(k_lab_to_linear(k_soft(lab, u.flags.y)), 0.0f, 1.0f), 1.0f), gid);
}

struct TileShape {
    float4 lab;    // OKLab
    float4 soft;   // OKLab it blends toward, w: 1 when soft
    float4 geom;   // offset (cells), scale, corner radius override (working units, -1 none)
    float4 misc;   // direction of the soft blend (x, y), hidden
};

static float k_round_box(float2 p, float2 h, float r) {
    float2 q = abs(p) - (h - r);
    return length(max(q, 0.0f)) + min(max(q.x, q.y), 0.0f) - r;
}

/// shape0: columns, rows, gap, corner radius (working units); shape1: shape (0 square, 1 rounded, 2 circle, 3 pill),
/// one working pixel; extra: the ground in OKLab.
kernel void wp_tiles(texture2d<float, access::write> out [[texture(0)]],
                     constant FormUniforms &u [[buffer(0)]],
                     constant TileShape *tiles [[buffer(1)]],
                     uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 w = k_working(gid, u);
    int cols = int(u.shape0.x), rows = int(u.shape0.y);
    float2 cell = float2(1.0f / u.shape0.x, 1.0f / u.shape0.y);
    int ci = int(floor(w.x * u.shape0.x)), cj = int(floor(w.y * u.shape0.y));
    float px = u.shape1.y;
    uint shape = uint(u.shape1.x);
    float3 lab = u.extra.xyz;
    // The cell and its neighbours, row by row, so a jittered tile can reach past its cell.
    for (int j = cj - 1; j <= cj + 1; j++) {
        for (int i = ci - 1; i <= ci + 1; i++) {
            if (i < 0 || j < 0 || i >= cols || j >= rows) { continue; }
            TileShape t = tiles[j * cols + i];
            if (t.misc.z > 0.5f) { continue; }
            float2 c = (float2(i, j) + 0.5f + t.geom.xy) * cell;
            float2 h = max((cell - u.shape0.z) * 0.5f * t.geom.z, 0.0f);
            float r = 0.0f;
            if (shape == 1) { r = u.shape0.w; }
            else if (shape == 2) { h = float2(min(h.x, h.y)); r = h.x; }
            else if (shape == 3) { r = min(h.x, h.y); }
            if (t.geom.w >= 0.0f) { r = t.geom.w; }
            r = min(r, min(h.x, h.y));
            float2 p = w - c;
            float cover = clamp(0.5f - k_round_box(p, h, r) / px, 0.0f, 1.0f);
            if (cover <= 0.0f) { continue; }
            float3 colour = t.lab.xyz;
            if (t.soft.w > 0.5f) {
                float reach = abs(t.misc.x) * h.x + abs(t.misc.y) * h.y;
                float f = reach > 1e-6f ? clamp(dot(p, t.misc.xy) / reach * 0.5f + 0.5f, 0.0f, 1.0f) : 0.5f;
                colour = k_mix(colour, t.soft.xyz, f * f * (3.0f - 2.0f * f), u.flags.y);
            }
            lab = k_mix(lab, colour, cover, u.flags.y);
        }
    }
    out.write(float4(clamp(k_lab_to_linear(k_soft(lab, u.flags.y)), 0.0f, 1.0f), 1.0f), gid);
}

/// shape0: start (xy), end (zw); shape1: spacing, smallest and largest size (working units), one working pixel;
/// extra: the ground in OKLab; misc.y: shape (0 circle, 1 rounded square, 2 line); flags: grid (0 square, 1 hex),
/// blend, stop count, drive (0 size, 1 tone, 2 both).
kernel void wp_dots(texture2d<float, access::write> out [[texture(0)]],
                    constant FormUniforms &u [[buffer(0)]],
                    constant Stop *stops [[buffer(1)]],
                    uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 w = k_working(gid, u);
    float s = u.shape1.x, px = u.shape1.w;
    float2 a = u.shape0.xy, ab = u.shape0.zw - u.shape0.xy;
    float len2 = max(dot(ab, ab), 1e-8f);
    float2 axis = ab * rsqrt(len2);
    uint n = u.flags.z, drive = u.flags.w, shape = uint(u.misc.y);
    // Soft applies once, at the end.
    float4 fixedTone = stops[n - 1].lab;
    bool hex = u.flags.x == 1;
    float rowH = hex ? s * 0.8660254f : s;
    int cj = int(floor(w.y / rowH));
    float3 lab = u.extra.xyz;
    for (int j = cj - 1; j <= cj + 1; j++) {
        float shift = (hex && (j & 1) != 0) ? s * 0.5f : 0.0f;
        float cy = (float(j) + 0.5f) * rowH;
        int ci = hex ? int(round((w.x - shift) / s)) : int(floor(w.x / s));
        for (int i = ci - 1; i <= ci + 1; i++) {
            float cx = hex ? float(i) * s + shift : (float(i) + 0.5f) * s;
            float2 c = float2(cx, cy);
            float t = clamp(dot(c - a, ab) / len2, 0.0f, 1.0f);
            float size = drive == 1 ? u.shape1.z : mix(u.shape1.y, u.shape1.z, t);
            float4 tone = drive == 0 ? fixedTone : k_stops(t, stops, n, u.flags.y == 2 ? 0 : u.flags.y);
            float2 p = w - c;
            float dist;
            if (shape == 0) {
                dist = length(p) - size * 0.5f;
            } else if (shape == 1) {
                dist = k_round_box(p, float2(size * 0.5f), size * 0.25f);
            } else {
                // A bar along the gradient: length = size, thickness = size x 0.3, round ends.
                float along = clamp(dot(p, axis), -size * 0.35f, size * 0.35f);
                dist = length(p - along * axis) - size * 0.15f;
            }
            float cover = clamp(0.5f - dist / px, 0.0f, 1.0f) * tone.w;
            if (cover > 0.0f) { lab = k_mix(lab, tone.xyz, cover, u.flags.y); }
        }
    }
    out.write(float4(clamp(k_lab_to_linear(k_soft(lab, u.flags.y)), 0.0f, 1.0f), 1.0f), gid);
}

// MARK: Flow

constexpr sampler k_field_sampler(coord::normalized, address::clamp_to_edge, filter::linear);

static uint k_hash(int x, int y, uint seed) {
    uint h = uint(x) * 0x8da6b343u ^ uint(y) * 0xd8163841u ^ seed * 0xcb1ab31fu;
    h ^= h >> 16; h *= 0x7feb352du; h ^= h >> 15; h *= 0x846ca68bu; h ^= h >> 16;
    return h;
}

/// Gradient noise, about -0.7...0.7: a seeded unit gradient at every lattice point, quintic blend.
static float k_noise(float2 p, uint seed) {
    float2 i = floor(p), f = p - i;
    float2 u = f * f * f * (f * (f * 6.0f - 15.0f) + 10.0f);
    int ix = int(i.x), iy = int(i.y);
    float g[4];
    for (int k = 0; k < 4; k++) {
        int dx = k & 1, dy = k >> 1;
        float a = float(k_hash(ix + dx, iy + dy, seed)) * (6.2831853f / 4294967296.0f);
        g[k] = dot(float2(cos(a), sin(a)), f - float2(dx, dy));
    }
    return mix(mix(g[0], g[1], u.x), mix(g[2], g[3], u.x), u.y);
}

/// Fractal noise: `octaves` layers, each twice the frequency and half the amplitude, turned a little so layers do
/// not line up; normalised by the summed amplitude.
static float k_fbm(float2 p, int octaves, uint seed) {
    float sum = 0.0f, amp = 1.0f, total = 0.0f;
    const float2x2 turn = float2x2(float2(0.8f, 0.6f), float2(-0.6f, 0.8f));
    for (int o = 0; o < octaves; o++) {
        sum += amp * k_noise(p, seed + uint(o) * 0x9e3779b9u);
        total += amp;
        p = turn * p * 2.0f + 17.0f;
        amp *= 0.5f;
    }
    return sum / total;
}

/// Contrast: inside each segment between two stops the position is pushed toward the nearer stop with a smoothstep
/// whose width shrinks from the whole segment (contrast 0) to 5 % of it (contrast 1).
static float k_sharpen(float t, constant Stop *stops, uint n, float contrast) {
    if (n < 2) { return t; }
    for (uint i = 0; i + 1 < n; i++) {
        float p0 = stops[i].shape.x, p1 = stops[i + 1].shape.x;
        if (t <= p1 || i + 2 == n) {
            if (t < p0 || p1 - p0 < 1e-6f) { return t; }
            float f = clamp((t - p0) / (p1 - p0), 0.0f, 1.0f);
            float w = 1.0f - 0.95f * contrast;
            return p0 + smoothstep(0.5f - 0.5f * w, 0.5f + 0.5f * w, f) * (p1 - p0);
        }
    }
    return t;
}

/// shape0: noise frequency (cycles across the square), warp (working units), stretch direction (x, y);
/// shape1: 1 / stretch factor, contrast, spread of t, 1 when there is a push field. flags: seed, blend, stop count,
/// octaves. texture(1): the push field (working space, rg = where each point samples from, minus the point).
kernel void wp_flow(texture2d<float, access::write> out [[texture(0)]],
                    texture2d<float, access::sample> field [[texture(1)]],
                    constant FormUniforms &u [[buffer(0)]],
                    constant Stop *stops [[buffer(1)]],
                    uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 w = k_working(gid, u);
    if (u.shape1.w > 0.5f) { w += field.sample(k_field_sampler, w).xy; }
    // Stretch: lengthen features along the stretch direction.
    float2 dir = u.shape0.zw, across = float2(-dir.y, dir.x);
    float2 p = float2(dot(w - 0.5f, across), dot(w - 0.5f, dir) * u.shape1.x) * u.shape0.x;
    uint seed = u.flags.x;
    int octaves = int(u.flags.w);
    // Domain warp (swirl), in working units turned into noise units.
    float2 warp = float2(k_fbm(p + float2(5.2f, 1.3f), octaves, seed ^ 0x51ed270bu),
                         k_fbm(p + float2(1.7f, 9.2f), octaves, seed ^ 0xa3b1c2d5u)) * 2.0f;
    p += warp * u.shape0.y * u.shape0.x;
    float n = k_fbm(p, octaves, seed);
    float t = 0.5f + 0.5f * tanh(n * u.shape1.z);
    t = k_sharpen(t, stops, u.flags.z, u.shape1.y);
    float4 lab = k_stops(t, stops, u.flags.z, u.flags.y == 2 ? 0 : u.flags.y);
    out.write(float4(clamp(k_lab_to_linear(k_soft(lab.xyz, u.flags.y)), 0.0f, 1.0f), 1.0f), gid);
}

struct PushUniforms {
    float4 stroke;  // point count, radius, strength x 0.15, 1 for the first push (no earlier field)
    float4 box;     // texels it can reach: min x, min y, max x, max y
};

/// One push on top of the earlier field: d is the push's own displacement (against the stroke's direction, so the
/// colour moves along it), and the new field is d plus the earlier field where d lands.
kernel void wp_flow_push(texture2d<float, access::sample> earlier [[texture(0)]],
                         texture2d<float, access::write> out [[texture(1)]],
                         constant PushUniforms &u [[buffer(0)]],
                         constant float2 *points [[buffer(1)]],
                         constant float4 *chunks [[buffer(2)]],
                         uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= out.get_width() || gid.y >= out.get_height()) { return; }
    float2 q = (float2(gid) + 0.5f) / float2(out.get_width(), out.get_height());
    bool first = u.stroke.w > 0.5f;
    float2 g = float2(gid);
    float2 d = float2(0.0f);
    if (all(g >= u.box.xy) && all(g <= u.box.zw)) {
        float radius = u.stroke.y, best = 0.0f;
        float2 dirSum = float2(0.0f);
        uint n = uint(u.stroke.x);
        // Segments in chunks of 4, each with its reach box: a chunk out of reach is skipped whole.
        for (uint i = 0; i + 1 < n; i++) {
            if ((i & 3) == 0) {
                float4 c = chunks[i >> 2];
                if (any(q < c.xy) || any(q > c.zw)) { i += 3; continue; }
            }
            float2 a = points[i], b = points[i + 1], ab = b - a;
            float len = length(ab);
            if (len < 1e-6f) { continue; }
            float s = clamp(dot(q - a, ab) / (len * len), 0.0f, 1.0f);
            float dist = length(q - (a + s * ab));
            // The radius is the brush's reach: two sigmas. Past twice the radius the weight is under 0.0004.
            if (dist > 2.0f * radius) { continue; }
            float z = dist / (0.5f * radius);
            float fall = exp(-0.5f * z * z);
            best = max(best, fall);
            dirSum += fall * len * (ab / len);
        }
        float m = length(dirSum);
        if (m > 1e-8f) { d = -(dirSum / m) * best * u.stroke.z; }
    }
    float2 before = first ? float2(0.0f) : earlier.sample(k_field_sampler, q + d).xy;
    out.write(float4(d + before, 0.0f, 0.0f), gid);
}

// MARK: Mesh

struct MeshUniforms {
    float4 inv0;   // pixel.x = inv0.x * w.x + inv0.y * w.y + inv0.z, for working-space point w
    float4 inv1;   // pixel.y = inv1.x * w.x + inv1.y * w.y + inv1.z
    float4 size;   // the working texture's extent in output pixels (width, height)
    float4 look;   // sigma
    uint4 flags;   // blend style, point count
};

struct MeshPoint {
    float4 lab;    // OKLab, opacity
    float4 shape;  // column, row, spread, pinch
};

struct MeshVertexOut {
    float4 position [[position]];
    float2 uv;
};

/// v: working-space position (xy) and grid coordinate in cells (zw).
vertex MeshVertexOut wp_mesh_vertex(uint vid [[vertex_id]],
                                    constant float4 *vertices [[buffer(0)]],
                                    constant MeshUniforms &u [[buffer(1)]]) {
    float4 v = vertices[vid];
    float2 px = float2(dot(u.inv0.xy, v.xy) + u.inv0.z, dot(u.inv1.xy, v.xy) + u.inv1.z);
    MeshVertexOut out;
    out.position = float4(px.x / u.size.x * 2.0f - 1.0f, 1.0f - px.y / u.size.y * 2.0f, 0.0f, 1.0f);
    out.uv = v.zw;
    return out;
}

/// The colour at grid coordinate uv: every point weighs opacity x (1 + boost pinch) x
/// exp(-0.5 (max(0, d - 0.35 pinch) / (sigma spread)) ^ (2 + 6 pinch)), d its distance in cells; normalised (in log space, so far points never divide by zero), blended in OKLab.
fragment float4 wp_mesh_fragment(MeshVertexOut in [[stage_in]],
                                 constant MeshUniforms &u [[buffer(0)]],
                                 constant MeshPoint *points [[buffer(1)]]) {
    uint n = min(u.flags.y, 36u);
    float lw[36];
    float top = -INFINITY;
    for (uint i = 0; i < n; i++) {
        float pinch = points[i].shape.w;
        float x = max(0.0f, distance(in.uv, points[i].shape.xy) - 0.35f * pinch) / (u.look.x * points[i].shape.z);
        lw[i] = log(max(points[i].lab.w, 1e-6f)) + log(1.0f + u.look.y * pinch) - 0.5f * pow(x, 2.0f + 6.0f * pinch);
        top = max(top, lw[i]);
    }
    float3 sum = float3(0.0f);
    float chroma = 0.0f, total = 0.0f;
    for (uint i = 0; i < n; i++) {
        float w = exp(lw[i] - top);
        sum += w * points[i].lab.xyz;
        chroma += w * length(points[i].lab.yz);
        total += w;
    }
    float3 lab = sum / total;
    if (u.flags.x == 1) {
        float c = length(lab.yz);
        if (c > 1e-5f) { lab.yz *= (chroma / total) / c; }
    } else if (u.flags.x == 2) {
        lab.yz *= 0.85f;
    }
    return float4(clamp(k_lab_to_linear(lab), 0.0f, 1.0f), 1.0f);
}

// MARK: Finish

/// One direction of a Gaussian blur in linear light. p: sigma, radius, horizontal (1) or vertical (0).
kernel void wp_blur(texture2d<float, access::read> src [[texture(0)]],
                    texture2d<float, access::write> dst [[texture(1)]],
                    constant float4 &p [[buffer(0)]],
                    uint2 gid [[thread_position_in_grid]]) {
    if (gid.x >= dst.get_width() || gid.y >= dst.get_height()) { return; }
    int r = int(p.y);
    float k = -0.5f / (p.x * p.x);
    int2 dir = p.z > 0.5f ? int2(1, 0) : int2(0, 1);
    int2 last = int2(int(src.get_width()) - 1, int(src.get_height()) - 1);
    float4 sum = float4(0.0f);
    float total = 0.0f;
    for (int i = -r; i <= r; i++) {
        float w = exp(float(i * i) * k);
        int2 c = clamp(int2(gid) + dir * i, int2(0), last);
        sum += w * src.read(uint2(c));
        total += w;
    }
    dst.write(sum / total, gid);
}

kernel void wp_finish(texture2d<float, access::sample> src [[texture(0)]],
                      texture2d<float, access::write> out [[texture(1)]],
                      constant FinishUniforms &u [[buffer(0)]],
                      uint2 band [[thread_position_in_grid]]) {
    uint2 gid = uint2(band.x, band.y + uint(u.origin.z));
    if (gid.x >= u.size.x || gid.y >= u.size.y) { return; }
    constexpr sampler sm(coord::pixel, filter::linear, address::clamp_to_edge);
    float2 centre = float2(gid) + 0.5f;
    float3 c = src.sample(sm, centre * u.grain.x).rgb;

    // Light falloff: toward the darkest or lightest tone near the edges of the frame, never black or white.
    if (u.falloff.x != 0.0f) {
        float r = length((centre - u.falloff.yz) * u.falloff.w);
        float k = abs(u.falloff.x) * smoothstep(0.3f, 1.0f, r);
        c = mix(c, u.falloff.x < 0.0f ? u.darkLinear.rgb : u.lightLinear.rgb, k);
    }

    // Grain and dither count pixels from the output frame's corner, so a preview showing more than the output
    // matches the export inside the frame (K5).
    int2 framed = int2(gid) - u.origin.xy;
    uint2 fp = uint2(framed);

    // Grain: one value per cell from the seed; up to 0.12 of lightness at amount 1.
    if (u.grain.y > 0.0f) {
        uint2 cell = uint2(int2(floor(float2(framed) / u.grain.z)));
        float n = k_random(cell, u.size.z, u.size.w) * 2.0f - 1.0f;
        float shift = n * u.grain.y * 0.12f;
        float3 lab = k_linear_to_lab(max(c, 0.0f));
        if (u.grain.w > 0.5f) {
            float3 target = shift > 0.0f ? u.lightLab.xyz : u.darkLab.xyz;
            float span = max(abs(target.x - lab.x), 0.12f);
            lab = mix(lab, target, clamp(abs(shift) / span, 0.0f, 1.0f));
        } else {
            lab.x += shift;
        }
        c = clamp(k_lab_to_linear(lab), 0.0f, 1.0f);
    }

    // Triangular dither of one step, the same for every seed.
    float d = (k_random(fp, 0x68e31da4U, 1U) + k_random(fp, 0xb5297a4dU, 2U) - 1.0f) / 255.0f;
    out.write(float4(clamp(k_encode(c) + d, 0.0f, 1.0f), 1.0f), gid);
}
