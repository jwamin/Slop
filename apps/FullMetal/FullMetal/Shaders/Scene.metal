// Forward-shaded level and model geometry.
#include "FMCommon.h"
#include "Water/FMWater.h"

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

// Where the water is, for the sand it wets.
struct FMShore {
  constant FMWaterParameters &water;
  constant FMTerrainParameters &terrain;
  const device float *heights;
};

// Grain and ripples, and the dark glossy band the waves leave behind.
static float3 fmSandColor(float3 position, float3 normal, FMMaterial material,
                          constant FMFrameUniforms &frame, const device FMPointLight *lights,
                          FMShore shore) {
  float2 xz = position.xz;
  float nearness = saturate(1.0 - distance(frame.cameraPosition, position) / 35.0);
  float patches = fmFractalNoise(xz * 0.55) - 0.5;
  float grain = (fmNoise(xz * 23.0) - 0.5) * nearness;
  float above = position.y - frame.waterLevel;
  // Under water every sandy material meets in one colour, so their borders do not show,
  // and it darkens evenly with depth.
  float sunk = smoothstep(0.15, 0.42, -above + patches * 0.08);
  float3 base = mix(material.baseColor.rgb, fmInkSunkSand, sunk);
  base *= 1.0 - 0.4 * smoothstep(0.5, 2.0, -above);
  float3 albedo = base * float3(0.93, 0.87, 0.78) * (1.0 + patches * 0.4 + grain * 0.35);

  // Wind ripples, mostly across x.
  float2 ripplePoint = float2(xz.x * 1.3, xz.y * 5.0 + fmNoise(xz * 0.8) * 4.0);
  float2 ripple = fmNoiseGradient(ripplePoint).yz * float2(1.3, 5.0) * 0.022 * nearness;

  float stillDepth =
      frame.waterLevel - fmTerrainHeight(xz, shore.terrain, shore.heights);
  float edge = (fmNoise(xz * 2.1) - 0.5) * 0.03;
  // How long ago the water covered this point, and how much it still shines.
  float shine = 0.0;
  float soaked = 0.0;
  float reach = above - edge;
  if (reach < fmWaterMinimum(shore.water) - 0.012) {
    // Below every trough: always under water.
    shine = 1.0;
    soaked = 1.0;
  } else if (reach < (stillDepth <= fmShoreDepth ? fmSwashRise : fmWaterMaximum(shore.water))
                         + 0.012) {
    FMSeaNoise noise = fmSeaNoise(xz, shore.water);
    for (int step = 0; step < 10; step++) {
      float age = float(step) * 0.45;
      float fresh = exp(-age / 1.6);
      float recent = exp(-age / 9.0);
      // Nothing from longer ago can add to what is already known.
      if (shine >= fresh && soaked >= recent) {
        break;
      }
      float height =
          fmWaterHeight(xz, frame.time - age, stillDepth, 1.0, shore.water, noise);
      float covered = smoothstep(-0.012, 0.004, height - reach);
      shine = max(shine, covered * fresh);
      soaked = max(soaked, covered * recent);
    }
  }
  float damp =
      1.0 - smoothstep(shore.water.wetSandHeight * 0.25,
                       shore.water.wetSandHeight * 0.7, above + edge * 3.0 + patches * 0.08);
  float wet = max(soaked, damp * 0.75);
  albedo *= mix(float3(1.0), float3(0.48, 0.45, 0.42), wet);
  normal = normalize(normal + float3(-ripple.x, 0.0, -ripple.y) * (1.0 - shine));

  float roughness = mix(material.roughness, 0.45, wet);
  float3 color = fmShade(albedo, roughness, 0.0, position, normal, frame, lights);

  // The film of water left by a wave mirrors the sky.
  float3 toCamera = normalize(frame.cameraPosition - position);
  float3 mirrored = reflect(-toCamera, float3(0.0, 1.0, 0.0));
  float fresnel = 0.02 + 0.98 * pow(1.0 - saturate(toCamera.y), 5.0);
  float mirror = saturate(fresnel * shine * 1.3);
  if (mirror > 0.004) {
    color = mix(color, fmCloudySky(mirrored, frame.sky), mirror);
  }
  return color;
}

// Still water that mirrors the sky, stirred by a light breeze.
static float3 fmPondColor(float3 position, FMMaterial material,
                          constant FMFrameUniforms &frame, const device FMPointLight *lights) {
  float2 xz = position.xz;
  float2 slope = fmNoiseGradient(xz * 1.4 + frame.time * float2(0.25, 0.4)).yz * 0.03
      + fmNoiseGradient(xz * 3.7 - frame.time * float2(0.5, 0.3)).yz * 0.012;
  float3 normal = normalize(float3(-slope.x, 1.0, -slope.y));
  float3 toCamera = normalize(frame.cameraPosition - position);
  float3 mirrored = reflect(-toCamera, normal);
  mirrored.y = abs(mirrored.y);
  float fresnel = 0.04 + 0.96 * pow(1.0 - saturate(dot(normal, toCamera)), 5.0);
  float3 body = fmShade(material.baseColor.rgb, 0.9, 0.0, position, normal, frame, lights);
  return mix(body, fmCloudySky(mirrored, frame.sky) * 0.7, saturate(fresnel * 1.3 + 0.08));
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
  // Above 1 the highlight is an overload, which has no hit flash in it.
  float overload = saturate(in.highlight - 1.0);
  float flash = in.highlight > 1.0 ? 0.0 : saturate(in.highlight);
  color = mix(color, fmInkHitFlash * 4.0, flash * 0.6);
  // A power cell about to blow: hot gold where it faces the eye, electric blue at the edges.
  if (overload > 0.0) {
    float facing = saturate(dot(normal, normalize(frame.cameraPosition - in.worldPosition)));
    float3 hot = mix(fmInkOverloadGold * 4.5 * (0.3 + 1.4 * pow(facing, 4.0)),
                     fmInkOverloadBlue * 3.0, smoothstep(0.08, 0.6, 1.0 - facing));
    // Squared, so that the first of a glow this bright does not show as a jump.
    color = mix(color, hot, overload * overload);
  }
  return color;
}

fragment FMSceneOutput fmSceneFragment(
    FMSceneVaryings in [[stage_in]], bool frontFacing [[front_facing]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    const device FMMaterial *materials [[buffer(FMBufferIndexMaterials)]],
    const device FMPointLight *lights [[buffer(FMBufferIndexPointLights)]],
    constant FMWaterParameters &water [[buffer(FMBufferIndexWater)]],
    constant FMTerrainParameters &terrain [[buffer(FMBufferIndexTerrain)]],
    const device float *heights [[buffer(FMBufferIndexHeights)]]) {
  FMMaterial material = materials[in.material];
  float3 color;
  if (material.flags & FMMaterialFlagSand) {
    FMShore shore = {water, terrain, heights};
    color = fmSandColor(in.worldPosition, normalize(in.normal), material, frame, lights, shore);
  } else if (material.flags & FMMaterialFlagPond) {
    color = fmPondColor(in.worldPosition, material, frame, lights);
  } else {
    color = fmSurfaceColor(in, material, frontFacing, frame, lights);
  }
  FMSceneOutput out;
  out.color = float4(color, 1.0);
  out.motion = fmMotionVector(in.currentClip, in.previousClip);
  return out;
}

struct FMGlassOutput {
  float4 accumulation [[color(0)]];
  float revealage [[color(1)]];
};

// Weighted blended order-independent transparency (McGuire and Bavoil, 2013).
fragment FMGlassOutput fmGlassFragment(
    FMSceneVaryings in [[stage_in]], bool frontFacing [[front_facing]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    const device FMMaterial *materials [[buffer(FMBufferIndexMaterials)]],
    const device FMPointLight *lights [[buffer(FMBufferIndexPointLights)]]) {
  FMMaterial material = materials[in.material];
  float3 toCamera = normalize(frame.cameraPosition - in.worldPosition);
  float3 normal = normalize(in.normal) * (frontFacing ? 1.0 : -1.0);
  float grazing = pow(1.0 - saturate(dot(normal, toCamera)), 5.0);
  float3 reflection = fmSkyColor(reflect(-toCamera, normal), frame.sky);

  float opacity = saturate(material.baseColor.a + grazing * (1.0 - material.baseColor.a));
  float3 surface = fmSurfaceColor(in, material, frontFacing, frame, lights);
  float3 color = mix(surface, reflection, grazing);

  // Nearer layers count for more. The limits keep the sum within half precision.
  float viewDepth = distance(frame.cameraPosition, in.worldPosition);
  float weight = opacity * clamp(10.0 / (1e-5 + pow(viewDepth / 10.0, 4.0)), 0.01, 300.0);

  FMGlassOutput out;
  out.accumulation = float4(color * opacity, opacity) * weight;
  out.revealage = opacity;
  return out;
}

fragment float4 fmGlassCompositeFragment(
    FMScreenVaryings in [[stage_in]],
    texture2d<float> accumulation [[texture(FMTextureIndexColor)]],
    texture2d<float> revealage [[texture(FMTextureIndexAux)]]) {
  uint2 pixel = uint2(in.position.xy);
  float4 sum = accumulation.read(pixel);
  return float4(sum.rgb / max(sum.a, 1e-5), 1.0 - revealage.read(pixel).r);
}
