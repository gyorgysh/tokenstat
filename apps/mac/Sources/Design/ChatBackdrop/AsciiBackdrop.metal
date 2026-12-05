// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
#include <metal_stdlib>
using namespace metal;

namespace asciiBackdrop {

static float noise(int2 cell, int tick) {
    uint hash = uint(cell.x) * 0x9E3779B1u;
    hash ^= uint(cell.y) * 0x85EBCA77u;
    hash ^= uint(tick) * 0xC2B2AE3Du;
    hash ^= hash >> 16;
    hash *= 0x7FEB352Du;
    hash ^= hash >> 15;
    hash *= 0x846CA68Bu;
    hash ^= hash >> 16;
    return float(hash) / 4294967295.0;
}

static float coverage(float distance, float radius, float antialias) {
    return 1 - smoothstep(radius - antialias, radius + antialias, distance);
}

static half4 dots(
    float2 position, float2 size, float cell, float time, float style, float light,
    half4 ramp0, half4 ramp1, half4 ramp2, half4 ramp3, half4 ramp4,
    half4 codeLow, half4 codeHigh, half4 codeInk, texture2d<half> atlas
) {
    float2 point = position / cell;
    int2 grid = int2(floor(point));
    float2 centre = float2(grid) + 0.5;
    float distance = length(position - centre * cell);
    float edge = max(fwidth(position.x), fwidth(position.y)) * 0.5;
    float2 gridSize = ceil(size / cell);
    if (style == 0) {
        if ((grid.x + grid.y) % 2 != 0 || distance > cell * 0.38 + edge) { return 0; }
        float2 source = gridSize * float2(0.3 + 0.2 * sin(time * 0.07), 0.4 + 0.25 * cos(time * 0.05));
        float ripple = sin(length((float2(grid) - source) * float2(1, 1.3)) * 0.42 - time * 1.6);
        float swell = sin(float(grid.x) * 0.11 + time * 0.55)
            + sin(float(grid.y) * 0.17 - time * 0.4)
            + sin(float(grid.x - grid.y) * 0.07 + time * 0.3);
        float level = ((ripple * 0.45 + swell / 3 * 0.55 + 1) / 2 - 0.42) / 0.58;
        if (level <= 0) { return 0; }
        half4 ramp[] = {ramp0, ramp1, ramp2, ramp3, ramp4};
        half alpha = half((light > 0 ? 0.18 + level * 0.55 : 0.12 + level * 0.7)
                          * coverage(distance, cell * 0.38, edge));
        return ramp[clamp(int(floor(level * 5)), 0, 4)] * alpha;
    }

    if (grid.x % 2 != 0 || grid.y % 2 != 0) { return 0; }
    int tick = int(floor(time * 0.45 + noise(grid, 61) * 9));
    float2 delta = float2(float(grid.x) - gridSize.x / 2, (float(grid.y) - gridSize.y) * 1.4);
    bool glyph = noise(grid, tick) < 0.012;
    if (!glyph && distance > cell * 0.38 * 0.48 + edge) { return 0; }
    float wave = pow(0.5 + 0.5 * sin(length(delta) * 0.09 + time * 0.7), 6.0);
    if (glyph) {
        constexpr sampler pixels(coord::normalized, address::clamp_to_edge, filter::linear);
        float index = min(13.0, floor(noise(grid, tick + 1) * 14));
        float2 uv = (point - float2(grid) + float2(index, 0)) / float2(14, 1);
        half alpha = atlas.sample(pixels, uv).a * half((light > 0 ? 0.6 : 0.4) + wave * 0.35);
        return codeInk * alpha;
    }
    float radius = cell * 0.38 * (0.3 + wave * 0.18);
    half alpha = half(((light > 0 ? 0.35 : 0.16) + wave * 0.34) * coverage(distance, radius, edge));
    // Match the eight-bit sRGB ramp used by the Canvas.
    half3 ink = half3(round(mix(float3(codeLow.rgb), float3(codeHigh.rgb), wave) * 255) / 255);
    return half4(ink * alpha, alpha);
}

}

[[ stitchable ]] half4 asciiBackdropDots(
    float2 position, half4 painted, float2 size, float cell, float time, float style, float light,
    float lane, float veil, half4 background, half4 ramp0, half4 ramp1, half4 ramp2, half4 ramp3, half4 ramp4,
    half4 codeLow, half4 codeHigh, half4 codeInk, texture2d<half> atlas
) {
    half4 tint = asciiBackdrop::dots(position, size, cell, time, style, light,
                                     ramp0, ramp1, ramp2, ramp3, ramp4, codeLow, codeHigh, codeInk, atlas);
    if (lane <= 0 || veil <= 0) { return tint; }
    float edge = min(cell, lane * 0.45);
    half alpha = half(saturate((lane / 2 - abs(position.x - size.x / 2)) / edge) * veil);
    return background * alpha + tint * (1 - alpha);
}
