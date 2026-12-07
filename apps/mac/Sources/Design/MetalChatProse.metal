// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
#include <metal_stdlib>
using namespace metal;
struct Glyph { float4 rect; float4 uv; };
struct Varying { float4 position [[position]]; float2 uv; };
vertex Varying proseVertex(uint corner [[vertex_id]], uint glyph [[instance_id]],
                           const device Glyph *glyphs [[buffer(0)]], constant float2 &viewport [[buffer(1)]],
                           constant float2 &offset [[buffer(2)]]) {
    float2 cornerUV = float2(corner & 1, corner >> 1);
    Glyph g = glyphs[glyph];
    float2 position = (offset + g.rect.xy + cornerUV * g.rect.zw) / viewport * 2.0 - 1.0;
    return {float4(position.x, -position.y, 0.0, 1.0), g.uv.xy + cornerUV * g.uv.zw};
}
fragment half4 proseInk(Varying in [[stage_in]], texture2d<half> mask [[texture(0)]], constant float4 &ink [[buffer(0)]]) {
    constexpr sampler atlasSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    half3 rgb = clamp(half3(ink.rgb), half3(0.0), half3(1.0));
    half alpha = clamp(mask.sample(atlasSampler, in.uv).r * half(ink.a), half(0.0), half(1.0));
    return half4(rgb * alpha, alpha);
}
