// The sea. A flat sheet at the highest the water can reach is rasterised, and each pixel
// marches from there down to the moving surface. Blending with what is behind reads the
// colour attachment directly.
#include "FMWater.h"

struct FMWaterVaryings {
  float4 position [[position]];
  float3 worldPosition;
};

vertex FMWaterVaryings fmWaterVertex(
    uint vertexID [[vertex_id]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    constant FMWaterParameters &water [[buffer(FMBufferIndexWater)]]) {
  // Two triangles reaching to the horizon around the camera.
  constexpr float reach = 6000.0;
  float2 corners[6] = {{-1, -1}, {-1, 1}, {1, -1}, {1, -1}, {-1, 1}, {1, 1}};
  float2 xz = frame.cameraPosition.xz + corners[vertexID] * reach;
  float3 world = float3(xz.x, frame.waterLevel + fmWaterMaximum(water), xz.y);

  FMWaterVaryings out;
  out.position = frame.jitteredViewProjection * float4(world, 1.0);
  out.worldPosition = world;
  return out;
}

struct FMWaterOutput {
  float4 color [[color(0)]];
  float2 motion [[color(1)]];
  // Reverse-Z: the surface is never nearer than the sheet that was rasterised.
  float depth [[depth(less)]];
};

// Distance from a point to the borders between scattered cells: the lace of foam.
static float fmCellEdge(float2 point) {
  float2 cell = floor(point);
  float2 f = point - cell;
  float nearest = 8.0;
  float second = 8.0;
  for (int y = -1; y <= 1; y++) {
    for (int x = -1; x <= 1; x++) {
      float2 offset = float2(x, y);
      float2 id = cell + offset;
      float2 site = offset + float2(fmHash(id), fmHash(id + 17.7)) - f;
      float d = dot(site, site);
      second = min(second, max(nearest, d));
      nearest = min(nearest, d);
    }
  }
  return sqrt(second) - sqrt(nearest);
}

// Slope of small wind ripples.
static float2 fmRippleSlope(float2 xz, float time) {
  float2 slope = fmNoiseGradient(xz * 0.9 + time * float2(0.21, 0.55)).yz * 0.055;
  slope += fmNoiseGradient(xz * 2.3 + time * float2(-0.62, 0.83)).yz * 0.038;
  slope += fmNoiseGradient(xz * 6.1 + time * float2(0.90, 1.40)).yz * 0.016;
  // Broad irregular swell and gusty patches break up the two regular waves.
  slope *= 0.55 + 0.9 * fmNoise(xz * 0.075 - time * 0.06);
  slope += fmNoiseGradient(xz * float2(0.16, 0.33) + time * float2(0.05, -0.35)).yz
      * float2(0.05, 0.09);
  return slope;
}

fragment FMWaterOutput fmWaterFragment(
    FMWaterVaryings in [[stage_in]], float4 behind [[color(0)]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    constant FMWaterParameters &water [[buffer(FMBufferIndexWater)]],
    constant FMTerrainParameters &terrain [[buffer(FMBufferIndexTerrain)]],
    const device float *heights [[buffer(FMBufferIndexHeights)]]) {
  float3 origin = frame.cameraPosition;
  float3 ray = normalize(in.worldPosition - origin);
  if (ray.y >= -1e-5) {
    discard_fragment();
  }

  // Bracket the surface between the sheet and the lowest trough, then close in on it.
  float start = distance(in.worldPosition, origin);
  float end = start + (fmWaterMaximum(water) - fmWaterMinimum(water)) / -ray.y;
  float swell = 1.0 - smoothstep(60.0, 260.0, start);
  auto clearance = [&](float t) {
    float3 p = origin + ray * t;
    float ground = fmSeaBed(p.xz, frame.waterLevel, terrain, heights);
    return p.y - frame.waterLevel
        - fmWaterHeight(p.xz, frame.time, frame.waterLevel - ground, swell, water);
  };
  float near = start;
  float nearClearance = clearance(near);
  float far = end;
  float farClearance = 0.0;
  bool found = false;
  constexpr int steps = 14;
  for (int step = 1; step <= steps; step++) {
    float t = mix(start, end, float(step) / float(steps));
    float value = clearance(t);
    if (value <= 0.0) {
      far = t;
      farClearance = value;
      found = true;
      break;
    }
    near = t;
    nearClearance = value;
  }
  float hit = found ? near + (far - near) * saturate(
                                 nearClearance / max(nearClearance - farClearance, 1e-6))
                    : end;
  float3 position = origin + ray * hit;
  float ground = fmSeaBed(position.xz, frame.waterLevel, terrain, heights);
  float stillDepth = frame.waterLevel - ground;
  float height = fmWaterHeight(position.xz, frame.time, stillDepth, swell, water);
  position.y = frame.waterLevel + height;
  float depth = position.y - ground;
  if (depth <= 0.0) {
    discard_fragment();
  }

  // Normal from the waves, plus ripples that calm with distance and in the thinnest water.
  constexpr float step = 0.12;
  auto heightAt = [&](float2 xz) {
    float below = frame.waterLevel - fmSeaBed(xz, frame.waterLevel, terrain, heights);
    return fmWaterHeight(xz, frame.time, below, swell, water);
  };
  float2 slope = float2(heightAt(position.xz + float2(step, 0.0)) - height,
                        heightAt(position.xz + float2(0.0, step)) - height) / step;
  float calm = 1.0 / (1.0 + hit * 0.02);
  slope += fmRippleSlope(position.xz, frame.time) * calm * smoothstep(0.0, 0.25, depth);
  float3 normal = normalize(float3(-slope.x, 1.0, -slope.y));

  float3 toCamera = -ray;
  float facing = saturate(dot(normal, toCamera));
  float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
  float3 mirrored = reflect(ray, normal);
  // A distant sea is rough: it mirrors higher, bluer sky and less of it.
  float distant = saturate(hit / 90.0);
  mirrored.y = max(abs(mirrored.y), 0.22 * distant);
  mirrored = normalize(mirrored);
  fresnel *= 1.0 - 0.35 * distant;
  float3 reflection = mix(fmCloudySky(mirrored, frame.sky), fmSkyColor(mirrored, frame.sky),
                          0.75 * distant);

  // The sea bed, lit through moving water, then lost in the colour of the depth.
  float path = depth / max(-ray.y, 0.35);
  float3 passed = exp(-path * float3(1.5, 0.45, 0.38) * (2.5 / max(water.absorptionDepth, 0.1)));
  passed *= 1.0 - smoothstep(0.55, 0.95, stillDepth / max(water.absorptionDepth, 0.1));
  // Only the ground inside the grid is drawn; nothing else behind must show through.
  float2 gridSize = float2(terrain.columns - 1, terrain.rows - 1) * terrain.cellSize;
  float2 inside = min(position.xz - terrain.origin, terrain.origin + gridSize - position.xz);
  passed *= smoothstep(0.0, 14.0, min(inside.x, inside.y));
  float2 bent = float2(fmNoise(position.xz * 1.1 + 4.0), fmNoise(position.xz * 1.1 + 23.0));
  float2 caustic = position.xz * 1.6 + slope * 1.5 + bent * 1.4;
  float web = 1.0 - smoothstep(0.0, 0.22, fmCellEdge(caustic + frame.time * float2(0.11, 0.23)));
  float focus = web * smoothstep(0.02, 0.3, depth) * (1.0 - smoothstep(0.6, 2.2, depth));
  float3 bed = behind.rgb * passed * (1.0 + 0.4 * focus * calm * saturate(1.0 - hit / 45.0));

  float3 body = mix(water.shallowColor, water.deepColor,
                    smoothstep(0.0, 1.0, depth / max(water.absorptionDepth, 0.1)));
  float sunHeight = saturate(frame.sky.sunDirection.y);
  float3 light = frame.sky.ambientColor * 2.0 + frame.sky.sunColor * sunHeight * 0.9;
  float3 color = bed + body * light * (1.0 - passed);
  color = mix(color, reflection, fresnel);

  // Sun glitter, broadening with distance so that it does not sparkle away.
  float3 halfway = normalize(frame.sky.sunDirection + toCamera);
  float sharpness = mix(700.0, 140.0, saturate(hit / 120.0));
  float glint = pow(saturate(dot(normal, halfway)), sharpness);
  color += frame.sky.sunColor * min(glint * sharpness * 0.035, 14.0)
      * smoothstep(0.0, 0.08, depth);

  // Foam: a lip at the water's edge, lace drifting behind it, and breaking crests.
  float age = fmSwashAge(position.xz, frame.time, water);
  float foamDepth = max(water.foamDepth, 0.01);
  // Bend the cells and vary their size, so the lace does not read as a net.
  float2 drift = float2(fmFractalNoise(position.xz * 1.7), fmFractalNoise(position.xz * 1.7 + 9.1))
      + 0.35 * float2(fmNoise(position.xz * 6.0 + 2.0), fmNoise(position.xz * 6.0 + 31.0));
  float2 lacePoint = position.xz * 3.1 + drift * 2.8 + float2(0.0, -frame.time * 0.3);
  float detail = saturate(1.0 - hit / 60.0);
  float strand = 0.06 + 0.3 * fmNoise(position.xz * 1.9 - frame.time * 0.2);
  float lace = mix(0.25, 1.0 - smoothstep(strand * 0.2, strand, fmCellEdge(lacePoint)), detail);
  float breakup = smoothstep(0.32, 0.68, fmFractalNoise(position.xz * 0.9 + frame.time * 0.12));

  float lip = 1.0 - smoothstep(0.006, 0.035 + 0.04 * breakup, depth);
  lip *= 0.45 + 0.55 * smoothstep(0.2, 0.6, fmNoise(position.xz * 7.0 + frame.time * 0.4));
  float sheet = 1.0 - smoothstep(foamDepth * 0.2, foamDepth, depth);
  sheet *= lace * breakup * mix(0.95, 0.2, age);

  float crest = sin(fmWavePhase(position.xz, frame.time, 0, water));
  float breaker = smoothstep(0.55, 0.98, crest) * smoothstep(0.2, 0.45, depth)
      * (1.0 - smoothstep(0.55, 1.5, stillDepth));
  breaker *= saturate(lace * 0.8 + breakup * 0.5) * breakup;

  float foam = saturate(max(max(lip, sheet), breaker) * swell);
  // Bubbles, seen only up close.
  float bubbles = fmNoise(position.xz * 17.0 + frame.time * 0.5) * 0.6
      + fmNoise(position.xz * 41.0 - frame.time * 0.7) * 0.4;
  foam *= mix(1.0, 0.45 + 0.9 * smoothstep(0.25, 0.75, bubbles), saturate(1.0 - hit / 14.0));
  foam = saturate(foam);
  float3 foamLight = frame.sky.ambientColor * 1.6
      + frame.sky.sunColor * frame.sky.sunIntensity * saturate(dot(normal, frame.sky.sunDirection))
          / M_PI_F;
  color = mix(color, water.foamColor * foamLight, foam);

  // Haze, so the sea meets the sky softly.
  float3 level = normalize(float3(ray.x, 0.015, ray.z));
  color = mix(color, fmSkyColor(level, frame.sky), (1.0 - exp(-hit / 1400.0)) * 0.85);

  // The very edge thins to nothing, so water and sand meet without a hard line.
  color = mix(behind.rgb, color, smoothstep(0.0, 0.018, depth));

  float4 clip = frame.jitteredViewProjection * float4(position, 1.0);
  // The same point of the sea one rendered frame ago.
  float before = fmWaterHeight(position.xz, frame.time - frame.deltaTime, stillDepth, swell,
                               water);
  float3 previous = float3(position.x, frame.waterLevel + before, position.z);

  FMWaterOutput out;
  out.color = float4(color, 1.0);
  out.motion = fmMotionVector(frame.viewProjection * float4(position, 1.0),
                              frame.previousViewProjection * float4(previous, 1.0));
  out.depth = min(clip.z / clip.w, in.position.z);
  return out;
}
