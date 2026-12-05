// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
#include <metal_stdlib>
using namespace metal;

// The SwiftUI overlay uses the same stride and origin for hit testing.
[[ stitchable ]] half4 activityHeatmap(float2 position, float cell, float gap, float corner,
                                      float columns, float displayScale,
                                      device const float *buckets, int bucketCount,
                                      device const half4 *colors, int colorCount) {
    const float stride = cell + gap;
    const float2 slot = floor(position / stride);
    const int index = int(slot.y) * int(columns) + int(slot.x);
    if (slot.x < 0 || slot.y < 0 || slot.x >= columns || index >= bucketCount) {
        return half4(0);
    }

    const int bucket = int(buckets[index]);
    if (bucket < 0 || bucket >= colorCount) {
        return half4(0);
    }

    const float2 local = position - slot * stride;
    const float radius = min(corner, cell * 0.5f);
    const float2 edge = abs(local - cell * 0.5f) - (cell * 0.5f - radius);
    const float distance = length(max(edge, 0.0f)) + min(max(edge.x, edge.y), 0.0f) - radius;
    const half coverage = half(saturate(0.5f - distance * displayScale));
    return colors[bucket] * coverage;
}
