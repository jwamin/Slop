// Forward-shaded level and model geometry.
#include "FMCommon.h"

struct FMSceneVaryings {
  float4 position [[position]];
  float4 currentClip;
  float4 previousClip;
  float3 worldPosition;
  float3 normal;
  uint material [[flat]];
  float highlight [[flat]];
};

vertex FMSceneVaryings fmSceneVertex(
    uint vertexID [[vertex_id]], uint instanceID [[instance_id]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    const device FMVertex *vertices [[buffer(FMBufferIndexVertices)]],
    const device FMInstanceUniforms *instances [[buffer(FMBufferIndexInstances)]]) {
  FMVertex in = vertices[vertexID];
  const device FMInstanceUniforms &instance = instances[instanceID];
  float4 world = instance.model * float4(in.position, 1.0);

  FMSceneVaryings out;
  out.position = frame.jitteredViewProjection * world;
  out.currentClip = frame.viewProjection * world;
  out.previousClip =
      frame.previousViewProjection * (instance.previousModel * float4(in.position, 1.0));
  out.worldPosition = world.xyz;
  out.normal = instance.normalMatrix * in.normal;
  out.material = instance.materialIndex;
  out.highlight = instance.highlight;
  return out;
}

static float3 fmSurfaceColor(FMSceneVaryings in, FMMaterial material, bool frontFacing,
                             constant FMFrameUniforms &frame,
                             const device FMPointLight *lights) {
  float3 normal = normalize(in.normal);
  if (!frontFacing) {
    normal = -normal;
  }
  float3 color = fmShade(material.baseColor.rgb, material.roughness, material.metallic,
                         in.worldPosition, normal, frame, lights);
  color += material.emissive;
  return mix(color, float3(4.0, 3.5, 3.0), in.highlight * 0.6);
}

fragment FMSceneOutput fmSceneFragment(
    FMSceneVaryings in [[stage_in]], bool frontFacing [[front_facing]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    const device FMMaterial *materials [[buffer(FMBufferIndexMaterials)]],
    const device FMPointLight *lights [[buffer(FMBufferIndexPointLights)]]) {
  FMSceneOutput out;
  out.color =
      float4(fmSurfaceColor(in, materials[in.material], frontFacing, frame, lights), 1.0);
  out.motion = fmMotionVector(in.currentClip, in.previousClip);
  return out;
}

// Blended over the scene; the pipeline does not write its motion.
fragment FMSceneOutput fmGlassFragment(
    FMSceneVaryings in [[stage_in]], bool frontFacing [[front_facing]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    const device FMMaterial *materials [[buffer(FMBufferIndexMaterials)]],
    const device FMPointLight *lights [[buffer(FMBufferIndexPointLights)]]) {
  FMMaterial material = materials[in.material];
  float3 toCamera = normalize(frame.cameraPosition - in.worldPosition);
  float3 normal = normalize(in.normal);
  float grazing = pow(1.0 - saturate(dot(normal, toCamera)), 5.0);
  float3 reflection = fmSkyColor(reflect(-toCamera, normal), frame.sky);

  FMSceneOutput out;
  float opacity = saturate(material.baseColor.a + grazing * (1.0 - material.baseColor.a));
  float3 surface = fmSurfaceColor(in, material, frontFacing, frame, lights);
  out.color = float4(mix(surface, reflection, grazing), opacity);
  out.motion = float2(0.0);
  return out;
}
