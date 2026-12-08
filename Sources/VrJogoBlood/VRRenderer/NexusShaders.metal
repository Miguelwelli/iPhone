#include <metal_stdlib>
using namespace metal;

struct VertexOut {
    float4 position [[position]];
    float2 uv;
};

struct Uniforms {
    float time;
    float aspect;
    float scale;
    float separation;
    float alignment;
    float distortion;
};

vertex VertexOut nexusVertex(uint vertexID [[vertex_id]]) {
    constexpr float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    constexpr float2 texcoords[3] = { float2(0.0, 1.0), float2(2.0, 1.0), float2(0.0, -1.0) };
    VertexOut out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = texcoords[vertexID];
    return out;
}

fragment float4 nexusFragment(VertexOut in [[stage_in]], constant Uniforms& u [[buffer(0)]]) {
    float2 eyeUV = in.uv;
    float eye = step(0.5, eyeUV.x);
    eyeUV.x = fract(eyeUV.x * 2.0);
    eyeUV.x += eye == 0.0 ? u.separation * 0.5 : -u.separation * 0.5;
    eyeUV.y += u.alignment;

    float2 p = (eyeUV - 0.5) * 2.0;
    float radius2 = dot(p, p);
    float warp = 1.0 + u.distortion * radius2;
    p *= warp;
    p /= max(u.scale, 0.1);
    eyeUV = p * 0.5 + 0.5;

    if (any(eyeUV < 0.0) || any(eyeUV > 1.0)) return float4(0.008, 0.008, 0.012, 1.0);

    float t = u.time;
    float2 uv = eyeUV;
    float wave = 0.5 + 0.5 * sin(uv.x * 19.0 + t * 1.25) * cos(uv.y * 15.0 - t * 0.8);
    float3 color = mix(float3(0.025, 0.035, 0.065), float3(0.18, 0.05, 0.07), wave);
    float2 center = float2(fract(t * 0.07), 0.52 + 0.18 * sin(t * 0.6));
    float glow = exp(-dot((uv - center) * float2(1.0, u.aspect), (uv - center) * float2(1.0, u.aspect)) * 90.0);
    color += float3(0.85, 0.12, 0.10) * glow;
    float grid = smoothstep(0.965, 0.995, max(abs(fract(uv.x * 12.0) - 0.5), abs(fract(uv.y * 8.0) - 0.5)));
    color = mix(color, float3(0.35, 0.09, 0.09), grid * 0.35);
    float vignette = smoothstep(1.18, 0.22, length(p));
    return float4(color * vignette, 1.0);
}
