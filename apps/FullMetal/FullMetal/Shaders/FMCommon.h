// Declarations shared by the renderer's shaders.
#pragma once

#include <metal_stdlib>

#include "FMShaderTypes.h"

using namespace metal;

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

// Radiance of the sky in a unit direction, without the sun's disc.
static inline float3 fmSkyColor(float3 direction, constant FMSkyParameters &sky) {
  float height = saturate(direction.y);
  return mix(sky.horizonColor, sky.zenithColor, sqrt(height));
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
