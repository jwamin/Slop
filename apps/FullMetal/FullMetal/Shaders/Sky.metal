// The sky behind all geometry. Its pixels are directions, infinitely far away.
#include "FMCommon.h"

vertex FMScreenVaryings fmSkyVertex(uint vertexID [[vertex_id]]) {
  return fmFullscreenTriangle(vertexID);
}

fragment FMSceneOutput fmSkyFragment(
    FMScreenVaryings in [[stage_in]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]]) {
  // Unprojecting depth 0 gives w = 0: the xyz is the view direction.
  float3 direction = normalize((frame.inverseViewProjection * float4(in.ndc, 0.0, 1.0)).xyz);

  FMSceneOutput out;
  float3 color = fmCloudySky(direction, frame.sky);
  // The sun is about half a degree across; it is drawn a little larger.
  float disc = smoothstep(0.99992, 0.99996, dot(direction, frame.sky.sunDirection));
  color += frame.sky.sunColor * disc * 25.0;
  out.color = float4(color, 1.0);
  out.motion = fmMotionVector(frame.viewProjection * float4(direction, 0.0),
                              frame.previousViewProjection * float4(direction, 0.0));
  return out;
}
