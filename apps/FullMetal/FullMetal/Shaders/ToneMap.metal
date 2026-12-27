// HDR to the output's sRGB range, graded, then held to the range of the inks by the lookup
// table; the target format applies the transfer curve.
#include "FMCommon.h"

vertex FMScreenVaryings fmFullscreenVertex(uint vertexID [[vertex_id]]) {
  return fmFullscreenTriangle(vertexID);
}

// The bend of every live shockwave at one pixel.
struct FMBlastSample {
  float2 offset;  // uv to add before reading the picture
  float3 glow;    // radiance to add on top
  float depth;    // metres along the view axis to the nearest shell that bends this pixel
};

// Largest total displacement, as a fraction of the picture's height.
constant float fmMaximumBend = 0.055;
// Nothing nearer than this is bent, which keeps the weapon still.
constant float fmNearestBend = 1.15;

// The distance along the view axis of the nearest of the four depth texels round `uv`.
static float fmNearestDistance(depth2d<float> depth, float2 uv,
                               constant FMFrameUniforms &frame) {
  constexpr sampler nearestSampler(filter::nearest, address::clamp_to_edge);
  // The scene was sampled off the pixel centres by the jitter.
  float4 texels = depth.gather(nearestSampler, uv - frame.jitter / frame.renderSize);
  // Reverse-Z: the largest value is the nearest; 0 is the sky.
  float nearest = max(max(texels.x, texels.y), max(texels.z, texels.w));
  return frame.projection[3][2] / max(nearest, 1e-6);
}

static FMBlastSample fmBlastSample(float2 ndc, float2 uv, constant FMFrameUniforms &frame,
                                   constant FMShockwaveList &list,
                                   depth2d<float> depth) {
  FMBlastSample result = {float2(0.0), float3(0.0), 1e6};
  float2 focal = float2(frame.projection[0][0], frame.projection[1][1]);
  // The view ray, one metre deep, so that a distance along it is a depth in the buffer.
  float3 ray = float3(ndc / focal, -1.0);
  float rayLength = length(ray);
  float3 direction = ray / rayLength;
  float scene = fmNearestDistance(depth, uv, frame);
  float aspect = frame.outputSize.x / frame.outputSize.y;

  for (uint index = 0; index < min(list.count, uint(FM_MAX_SHOCKWAVES)); index++) {
    FMShockwave wave = list.waves[index];
    float3 center = (frame.view * float4(wave.center, 1.0)).xyz;
    float along = dot(center, direction);
    float3 away = direction * max(along, 0.0) - center;
    float miss = length(away);
    if (miss > wave.radius + wave.width * 2.0) {
      continue;
    }
    float range = length(center);
    float inside = smoothstep(wave.radius * 0.8, wave.radius * 1.5, range);

    // Where this ray meets the shell: its near side, or its far side from within.
    float half_chord = sqrt(max(wave.radius * wave.radius - miss * miss, 0.0));
    float hit = along - half_chord;
    if (hit * -direction.z < fmNearestBend) {
      hit = along + half_chord;
    }
    float shell = max(hit * -direction.z, fmNearestBend);
    float open = smoothstep(shell - 0.1, shell + 0.25, scene);

    // A thin bright front, seen edge on. From close by it would cover the screen, so it fades.
    float rimWidth = min(0.035 + 0.05 * wave.width, 0.012 * range);
    float rim = (miss - wave.radius) / rimWidth;
    float outside = smoothstep(1.2, 2.1, range / wave.radius) * step(0.0, along);
    result.glow += fmInkShockRim * 1.6 * exp(-rim * rim) * wave.strength * outside * open;

    // The fireball of the first instants, which the wave's small radius stands for.
    float young = saturate(1.0 - (wave.radius - 0.25) / 1.2);
    if (young > 0.0 && along > 0.0) {
      float core = miss / (0.22 + 0.3 * wave.radius);
      float seen = smoothstep(-0.2, 0.3, scene - max(-center.z - 0.6, fmNearestBend));
      result.glow += fmInkFireball * 17.0 * exp(-core * core * 2.0) * young * young * seen
          * smoothstep(0.8, 3.0, range);
    }

    if (open <= 0.0) {
      continue;
    }
    // Push out ahead of the front and pull in behind it, with a lens bulge inside.
    float x = (miss - wave.radius) / wave.width;
    float profile = -2.33 * x * exp(-x * x);
    float within = saturate(miss / wave.radius);
    profile += 0.7 * within * (1.0 - within * within);
    // The band's width on screen, as a fraction of the picture's height.
    float projected = wave.width * focal.y * 0.5 / max(along, 1.0);
    float amount = min(projected * 0.8, fmMaximumBend) * wave.strength * mix(0.5, 1.0, inside)
        * smoothstep(0.0, 0.3 * wave.radius, miss) * open;
    float2 outward = away.xy / max(miss, 1e-4);
    // Sampling nearer the centre pushes the picture outwards. uv has y down.
    float2 bend = -outward * profile * amount;
    result.offset += float2(bend.x / aspect, -bend.y);
    if (amount > 0.0) {
      result.depth = min(result.depth, shell);
    }
  }

  float2 height = result.offset * float2(aspect, 1.0);
  float bent = length(height);
  if (bent > fmMaximumBend) {
    result.offset *= fmMaximumBend / bent;
  }
  return result;
}

// sRGB's transfer curve.
static float3 fmEncodeSRGB(float3 linear) {
  return select(1.055 * pow(linear, 1.0 / 2.4) - 0.055, linear * 12.92, linear <= 0.0031308);
}

// sRGB's transfer curve, removed.
static float3 fmDecodeSRGB(float3 srgb) {
  return select(pow((srgb + 0.055) / 1.055, 2.4), srgb / 12.92, srgb <= 0.04045);
}

// A livelier picture: more colour and more contrast, on the encoded values. Greys stay grey.
static float3 fmVivid(float3 color) {
  constexpr float saturation = 1.18;
  constexpr float contrast = 0.22;
  float grey = dot(color, float3(0.2126, 0.7152, 0.0722));
  color = saturate(mix(float3(grey), color, saturation));
  return mix(color, color * color * (3.0 - 2.0 * color), contrast);
}

fragment float4 fmToneMapFragment(
    FMScreenVaryings in [[stage_in]],
    constant FMFrameUniforms &frame [[buffer(FMBufferIndexFrame)]],
    constant FMShockwaveList &shockwaves [[buffer(FMBufferIndexShockwaves)]],
    texture2d<float> source [[texture(FMTextureIndexColor)]],
    depth2d<float> depth [[texture(FMTextureIndexDepth)]],
    texture3d<float> inks [[texture(FMTextureIndexAux)]]) {
  constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
  // The sun and sky of the levels are bright: without this, sunlit sand washes out.
  constexpr float baseExposure = 0.68;
  float2 uv = fmUV(in.ndc);
  float3 radiance = source.sample(linearSampler, uv).rgb;
  if (shockwaves.count > 0) {
    FMBlastSample blast = fmBlastSample(in.ndc, uv, frame, shockwaves, depth);
    // A slight split of the colours along the bend.
    float3 split = float3(1.1, 1.0, 0.9);
    // Never drag something in front of the shell, a wall or the weapon, across it: where the
    // full bend would, take the largest part of it that does not, down to a quarter, the same
    // for all three colours.
    float reach = any(blast.offset != 0.0) ? 1.0 : 0.0;
    for (; reach > 0.2; reach -= 0.125) {
      bool clear = true;
      for (int channel = 0; channel < 3; channel++) {
        float2 from = uv + blast.offset * (split[channel] * reach);
        clear = clear && fmNearestDistance(depth, from, frame) >= blast.depth - 0.1;
      }
      if (clear) {
        for (int channel = 0; channel < 3; channel++) {
          float2 from = uv + blast.offset * (split[channel] * reach);
          radiance[channel] = source.sample(linearSampler, from)[channel];
        }
        break;
      }
    }
    radiance += blast.glow;
  }
  float3 color = max(radiance * (frame.exposure * baseExposure), 0.0);
  // Narkowicz's fit of the ACES filmic curve.
  float3 mapped = (color * (2.51 * color + 0.03)) / (color * (2.43 * color + 0.59) + 0.14);
  float3 graded = fmVivid(fmEncodeSRGB(saturate(mapped)));
  // The first and last entries are at the centres of the first and last texels.
  float size = inks.get_width();
  float3 entry = (graded * (size - 1.0) + 0.5) / size;
  return float4(fmDecodeSRGB(inks.sample(linearSampler, entry).rgb), 1.0);
}
