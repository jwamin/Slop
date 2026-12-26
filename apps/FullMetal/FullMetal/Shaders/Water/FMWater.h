// The shape of the sea, shared by the water and by the sand it wets.
#pragma once

#include "../FMCommon.h"

// How far the thin sheet of water running up the beach moves about the still level.
constant float fmSwashRise = 0.12;
constant float fmSwashFall = 0.06;

// Ground height at `xz`, following the triangles of `Heightfield` in FMCore.
static inline float fmTerrainHeight(float2 xz, constant FMTerrainParameters &terrain,
                                    const device float *heights) {
  float2 limit = float2(terrain.columns - 1, terrain.rows - 1);
  float2 grid = clamp((xz - terrain.origin) / terrain.cellSize, float2(0.0), limit);
  uint2 cell = min(uint2(grid), uint2(terrain.columns - 2, terrain.rows - 2));
  float2 f = grid - float2(cell);
  uint index = cell.y * terrain.columns + cell.x;
  float h10 = heights[index + 1];
  float h01 = heights[index + terrain.columns];
  if (f.x + f.y <= 1.0) {
    float h00 = heights[index];
    return h00 + (h10 - h00) * f.x + (h01 - h00) * f.y;
  }
  float h11 = heights[index + terrain.columns + 1];
  return h11 + (h01 - h11) * (1.0 - f.x) + (h10 - h11) * (1.0 - f.y);
}

// The ground as the sea sees it: where the edge of the grid is under water, the bed goes on
// falling away beyond it, so the deep water has no visible border.
static inline float fmSeaBed(float2 xz, float waterLevel, constant FMTerrainParameters &terrain,
                             const device float *heights) {
  float height = fmTerrainHeight(xz, terrain, heights);
  float2 size = float2(terrain.columns - 1, terrain.rows - 1) * terrain.cellSize;
  float2 outside = max(max(terrain.origin - xz, xz - terrain.origin - size), float2(0.0));
  float drop = min(length(outside) * 0.12, 6.0) * step(height, waterLevel);
  return height - drop;
}

static inline float fmWaveAmplitude(constant FMWaterParameters &water) {
  float sum = 0.0;
  for (uint index = 0; index < water.waveCount; index++) {
    sum += water.waves[index].amplitude;
  }
  return sum;
}

// The surface stays within these heights of the still level.
static inline float fmWaterMaximum(constant FMWaterParameters &water) {
  return max(fmWaveAmplitude(water), fmSwashRise);
}

static inline float fmWaterMinimum(constant FMWaterParameters &water) {
  return -max(fmWaveAmplitude(water), fmSwashFall);
}

// The slow noise that bends the crests and staggers the run-up, taken at one point with its
// slope. It changes over many metres, so a caller looking around that point computes it once
// and extends it linearly, which costs far less than sampling the noise every time.
struct FMSeaNoise {
  float2 origin;
  // Value and gradient in world (x, z) at `origin`: one per wave, then the run-up.
  float3 bend[FM_MAX_WAVES];
  float3 offset;
};

static inline FMSeaNoise fmSeaNoise(float2 xz, constant FMWaterParameters &water) {
  FMSeaNoise noise;
  noise.origin = xz;
  for (uint index = 0; index < water.waveCount; index++) {
    float3 sample = fmNoiseGradient(xz * 0.06 + float(index) * 7.3);
    noise.bend[index] = float3((sample.x - 0.5) * 4.5, sample.yz * (0.06 * 4.5));
  }
  float2 scale = float2(0.16, 0.05);
  float3 sample = fmNoiseGradient(xz * scale);
  noise.offset = float3((sample.x - 0.5) * 0.55, sample.yz * scale * 0.55);
  return noise;
}

static inline float fmExtend(float3 sample, float2 step) {
  return sample.x + dot(sample.yz, step);
}

// The phase of one wave, bent so that crests are not ruler straight.
static inline float fmWavePhase(float2 xz, float time, uint index,
                                constant FMWaterParameters &water, thread const FMSeaNoise &noise) {
  FMWave wave = water.waves[index];
  // Round an island the crests are circles closing in; each wave has its own centre, so
  // that they cross.
  float travelled = water.radial > 0.0
      ? -distance(xz, water.center + wave.direction * 20.0)
      : dot(wave.direction, xz);
  return 2.0 * M_PI_F / wave.wavelength * (travelled - wave.speed * time)
      + fmExtend(noise.bend[index], xz - noise.origin);
}

// Where the run-up is in its cycle: 0 as it starts up the beach, towards 1 as it drains.
// The first wave sets the rhythm.
static inline float fmSwashAge(float2 xz, float time, constant FMWaterParameters &water,
                               thread const FMSeaNoise &noise) {
  return fract(-fmWavePhase(xz, time, 0, water, noise) / (2.0 * M_PI_F)
               + fmExtend(noise.offset, xz - noise.origin));
}

// A quick run up the beach and a slow drain back.
static inline float fmSwashHeight(float age) {
  float level = age < 0.3 ? smoothstep(0.0, 0.3, age) : 1.0 - smoothstep(0.3, 1.0, age);
  return mix(-fmSwashFall, fmSwashRise, level);
}

// Water shallower than this is all run-up, and deeper than the second all open waves.
constant float fmShoreDepth = 0.1;
constant float fmOpenDepth = 1.3;

// Height of the surface above the still level. `stillDepth` is the still level less the
// ground, and `swell` scales the open-water waves, which fade out far away.
static inline float fmWaterHeight(float2 xz, float time, float stillDepth, float swell,
                                  constant FMWaterParameters &water,
                                  thread const FMSeaNoise &noise) {
  if (water.waveCount == 0) {
    return 0.0;
  }
  float shore = 1.0 - smoothstep(fmShoreDepth, fmOpenDepth, stillDepth);
  float open = 0.0;
  if (shore < 1.0) {
    for (uint index = 0; index < water.waveCount; index++) {
      FMWave wave = water.waves[index];
      float crest = 0.5 + 0.5 * sin(fmWavePhase(xz, time, index, water, noise));
      open += wave.amplitude * (2.0 * pow(crest, 1.0 + 2.0 * wave.steepness) - 1.0);
    }
    open *= swell;
  }
  float swash = 0.0;
  if (shore > 0.0) {
    swash = fmSwashHeight(fmSwashAge(xz, time, water, noise));
  }
  return mix(open, swash, shore);
}

// The height at one point on its own.
static inline float fmWaterHeight(float2 xz, float time, float stillDepth, float swell,
                                  constant FMWaterParameters &water) {
  return fmWaterHeight(xz, time, stillDepth, swell, water, fmSeaNoise(xz, water));
}
