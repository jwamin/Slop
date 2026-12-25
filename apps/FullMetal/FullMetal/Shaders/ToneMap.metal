// HDR to the output's sRGB range; the target format applies the transfer curve.
#include "FMCommon.h"

vertex FMScreenVaryings fmFullscreenVertex(uint vertexID [[vertex_id]]) {
  return fmFullscreenTriangle(vertexID);
}

fragment float4 fmToneMapFragment(
    FMScreenVaryings in [[stage_in]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    texture2d<float> source [[texture(FMTextureIndexColor)]]) {
  constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
  // The sun and sky of the levels are bright: without this, sunlit sand washes out.
  constexpr float baseExposure = 0.68;
  float3 color = max(
      source.sample(linearSampler, fmUV(in.ndc)).rgb * (frame.exposure * baseExposure), 0.0);
  // Narkowicz's fit of the ACES filmic curve.
  float3 mapped = (color * (2.51 * color + 0.03)) / (color * (2.43 * color + 0.59) + 0.14);
  return float4(saturate(mapped), 1.0);
}
