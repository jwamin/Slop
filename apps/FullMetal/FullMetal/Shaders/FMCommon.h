// Declarations shared by the renderer's shaders.
#pragma once

#include <metal_stdlib>

#include "FMShaderTypes.h"

using namespace metal;

// The game's colours that the shaders hold, in linear sRGB as FMCore's `InkColor` converts
// the inks in each comment (C M Y K, percent). `InkShaderTests` checks every one.
constant float3 fmInkSunkSand = float3(0.5429, 0.3769, 0.1710);      // ink 16 28 56 6
constant float3 fmInkShockRim = float3(0.1323, 0.4687, 0.7007);      // ink 55 8 0 0
constant float3 fmInkFireball = float3(0.9087, 0.4769, 0.0762);      // ink 0 28 82 0
constant float3 fmInkHitFlash = float3(1.0000, 0.8755, 0.7270);      // ink 0 5 10 0
constant float3 fmInkOverloadGold = float3(0.7965, 0.1923, 0.0243);  // ink 0 60 100 0
constant float3 fmInkOverloadBlue = float3(0.0000, 0.1202, 0.3544);  // ink 100 55 0 0

// The scene passes' colour attachments.
struct FMSceneOutput {
  float4 color [[color(0)]];
  float2 motion [[color(1)]];
};

struct FMScreenVaryings {
  float4 position [[position]];
  float2 ndc;
};

// A triangle covering the whole target, at depth 0.
static inline FMScreenVaryings fmFullscreenTriangle(uint vertexID) {
  float2 corner = float2((vertexID << 1) & 2, vertexID & 2);
  FMScreenVaryings out;
  out.ndc = corner * 2.0 - 1.0;
  out.position = float4(out.ndc, 0.0, 1.0);
  return out;
}

static inline float2 fmUV(float2 ndc) {
  return ndc * float2(0.5, -0.5) + 0.5;
}

// previousUV - currentUV from unjittered clip positions; zero if the point was behind the camera.
static inline float2 fmMotionVector(float4 current, float4 previous) {
  if (current.w <= 0.0 || previous.w <= 0.0) {
    return float2(0.0);
  }
  return fmUV(previous.xy / previous.w) - fmUV(current.xy / current.w);
}

static inline float fmHash(float2 cell) {
  float3 p = fract(float3(cell.xyx) * 0.1031);
  p += dot(p, p.yzx + 33.33);
  return fract((p.x + p.y) * p.z);
}

// Smooth value noise in 0...1, and its gradient in yz.
static inline float3 fmNoiseGradient(float2 point) {
  float2 cell = floor(point);
  float2 f = point - cell;
  float2 u = f * f * (3.0 - 2.0 * f);
  float2 slope = 6.0 * f * (1.0 - f);
  float a = fmHash(cell);
  float b = fmHash(cell + float2(1.0, 0.0));
  float c = fmHash(cell + float2(0.0, 1.0));
  float d = fmHash(cell + float2(1.0, 1.0));
  float twist = a - b - c + d;
  return float3(a + (b - a) * u.x + (c - a) * u.y + twist * u.x * u.y,
                slope * (float2(b - a, c - a) + twist * u.yx));
}

static inline float fmNoise(float2 point) {
  return fmNoiseGradient(point).x;
}

// Five octaves of value noise, about 0...1.
static inline float fmFractalNoise(float2 point) {
  float sum = 0.0;
  float amplitude = 0.5;
  for (int octave = 0; octave < 5; octave++) {
    sum += amplitude * fmNoise(point);
    point = float2x2(float2(1.6, 1.2), float2(-1.2, 1.6)) * point;
    amplitude *= 0.5;
  }
  return sum / 0.97;
}

// Radiance of the clear sky in a unit direction, without clouds or the sun's disc.
static inline float3 fmSkyColor(float3 direction, constant FMSkyParameters &sky) {
  float height = saturate(direction.y);
  float3 color = mix(sky.horizonColor, sky.zenithColor, pow(height, 0.45));
  // A pale band of haze on the horizon.
  color = mix(color, sky.horizonColor * 1.15, pow(1.0 - height, 8.0) * 0.6);
  float toSun = saturate(dot(direction, sky.sunDirection));
  color += sky.sunColor * (0.10 * pow(toSun, 8.0) + 0.45 * pow(toSun, 180.0));
  return color;
}

// The sky with its clouds, which stand still so that sky motion is the camera's alone.
static inline float3 fmCloudySky(float3 direction, constant FMSkyParameters &sky) {
  float3 color = fmSkyColor(direction, sky);
  if (direction.y <= 0.0) {
    return color;
  }
  float2 point = direction.xz / (direction.y + 0.2) * 2.1;
  float2 warp = float2(fmNoise(point * 2.3 + 3.1), fmNoise(point * 2.3 + 11.7));
  point += warp * 0.3;
  // Broad gaps and banks, with billows inside them.
  float density = fmFractalNoise(point) + (fmNoise(point * 0.45 + 5.0) - 0.5) * 0.35
      + (fmFractalNoise(point * 4.0) - 0.5) * 0.16;
  float cover = smoothstep(0.54, 0.68, density) * smoothstep(0.0, 0.14, direction.y);
  if (cover <= 0.0) {
    return color;
  }
  // Denser towards the sun means this part is shaded by the rest of the cloud.
  float2 sunward = sky.sunDirection.xz * 0.16;
  float shade = saturate((fmFractalNoise(point) - fmFractalNoise(point + sunward)) * -4.0 + 0.35);
  float toSun = saturate(dot(direction, sky.sunDirection));
  float3 lit = sky.sunColor * (0.95 + 0.6 * pow(toSun, 6.0));
  float3 shadow = mix(sky.horizonColor, sky.zenithColor, 0.35) * 0.95;
  return mix(color, mix(lit, shadow, shade), cover * 0.92);
}

// Sun, sky ambient and point lights on a surface. No shadows.
static inline float3 fmShade(float3 albedo, float roughness, float metallic, float3 position,
                             float3 normal, constant FMFrameUniforms &frame,
                             const device FMPointLight *lights) {
  float3 toCamera = normalize(frame.cameraPosition - position);
  float alpha = max(roughness * roughness, 0.03);
  float3 f0 = mix(float3(0.04), albedo, metallic);
  float3 diffuse = albedo * (1.0 - metallic);

  // Radiance reflected from one light; `radiance` is the incoming light times pi.
  auto reflect = [&](float3 toLight, float3 radiance) {
    float cosine = saturate(dot(normal, toLight));
    float3 halfway = normalize(toLight + toCamera);
    float nh = saturate(dot(normal, halfway));
    float denominator = nh * nh * (alpha * alpha - 1.0) + 1.0;
    float distribution = alpha * alpha / (denominator * denominator);
    float3 fresnel = f0 + (1.0 - f0) * pow(1.0 - saturate(dot(toCamera, halfway)), 5.0);
    return (diffuse + fresnel * distribution * 0.25) * radiance * cosine / M_PI_F;
  };

  float3 ambient = frame.sky.ambientColor * (0.75 + 0.25 * normal.y);
  float3 result = (diffuse + f0 * 0.5) * ambient;
  result += reflect(frame.sky.sunDirection, frame.sky.sunColor * frame.sky.sunIntensity);

  for (uint index = 0; index < frame.pointLightCount; index++) {
    FMPointLight light = lights[index];
    float3 offset = light.position - position;
    float distanceSquared = dot(offset, offset);
    float ratio = distanceSquared / max(light.radius * light.radius, 1e-4);
    float window = saturate(1.0 - ratio * ratio);
    if (window <= 0.0) {
      continue;
    }
    float falloff = window * window / max(distanceSquared, 0.04);
    result += reflect(offset * rsqrt(max(distanceSquared, 1e-6)),
                      light.color * light.intensity * falloff);
  }
  return result;
}
