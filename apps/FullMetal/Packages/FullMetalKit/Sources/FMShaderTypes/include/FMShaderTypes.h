// Structs and binding indices shared by Swift and the Metal Shading Language.
//
// Units, axes, winding and matrix conventions are documented in FMCore/Conventions.swift.
// All colours are linear (not sRGB). Matrices are column-major: clip = projection * view * model * p.
// When a layout changes, update the size assertions at the bottom; C and MSL both check them.

#ifndef FM_SHADER_TYPES_H
#define FM_SHADER_TYPES_H

#include <simd/simd.h>

// Buffer argument-table indices.
enum {
  FMBufferIndexFrame = 0,        // FMFrameUniforms
  FMBufferIndexVertices = 1,     // FMVertex[]
  FMBufferIndexInstances = 2,    // FMInstanceUniforms[]
  FMBufferIndexMaterials = 3,    // FMMaterial[]
  FMBufferIndexPointLights = 4,  // FMPointLight[]
  FMBufferIndexWater = 5,        // FMWaterParameters
  FMBufferIndexTerrain = 6,      // FMTerrainParameters
  FMBufferIndexHeights = 7,      // float[], row-major, see FMTerrainParameters
  FMBufferIndexPass = 8,         // free for data private to one pass
  FMBufferIndexShockwaves = 9,   // FMShockwaveList
};

// Texture argument-table indices.
enum {
  FMTextureIndexColor = 0,   // HDR scene colour
  FMTextureIndexDepth = 1,   // reverse-Z depth; 0 is sky, see FMFrameUniforms
  FMTextureIndexMotion = 2,  // previousUV - currentUV, computed without jitter
  FMTextureIndexAux = 3,     // free for data private to one pass
};

// Bits of FMMaterial.flags.
enum {
  FMMaterialFlagSand = 1 << 0,     // darkens when wet near the water line
  FMMaterialFlagGlass = 1 << 1,    // baseColor.a is opacity
  FMMaterialFlagFoliage = 1 << 2,  // two-sided
  FMMaterialFlagPond = 1 << 3,     // still water above sea level: rippled sky mirror
};

#define FM_MAX_WAVES 4
#define FM_MAX_POINT_LIGHTS 64
#define FM_MAX_SHOCKWAVES 8

typedef struct {
  simd_float3 position;
  simd_float3 normal;  // unit length
  simd_float2 uv;      // origin top-left
} FMVertex;

typedef struct {
  simd_float4 baseColor;
  simd_float3 emissive;  // radiance, may exceed 1
  float roughness;       // 0...1
  float metallic;        // 0...1
  unsigned int flags;    // FMMaterialFlag*
} FMMaterial;

typedef struct {
  simd_float4x4 model;
  simd_float4x4 previousModel;  // model matrix of the previously rendered frame
  simd_float3x3 normalMatrix;
  unsigned int materialIndex;
  float highlight;  // 0...1 hit flash; above 1, power cell overload by highlight - 1
} FMInstanceUniforms;

typedef struct {
  simd_float3 position;
  simd_float3 color;
  float radius;  // metres; no light beyond it
  float intensity;
} FMPointLight;

// The front of one explosion's blast: a spherical shell that bends the picture behind it.
typedef struct {
  simd_float3 center;  // world
  float radius;        // metres, of the shell now
  float width;         // metres, thickness of the band that distorts
  float strength;      // 0 (none) ... 1, already faded for age
} FMShockwave;

typedef struct {
  FMShockwave waves[FM_MAX_SHOCKWAVES];
  unsigned int count;  // entries of `waves` in use
} FMShockwaveList;

typedef struct {
  simd_float3 sunDirection;  // unit vector from the scene towards the sun
  simd_float3 sunColor;
  simd_float3 zenithColor;
  simd_float3 horizonColor;
  simd_float3 ambientColor;
  float sunIntensity;
} FMSkyParameters;

typedef struct {
  simd_float2 direction;  // unit vector in (x, z), the way the wave travels
  float amplitude;        // metres
  float wavelength;       // metres
  float speed;            // metres per second
  float steepness;        // 0 (sine) ... 1 (sharp crest)
} FMWave;

typedef struct {
  FMWave waves[FM_MAX_WAVES];
  simd_float3 shallowColor;
  simd_float3 deepColor;
  simd_float3 foamColor;
  unsigned int waveCount;
  float absorptionDepth;  // water depth at which deepColor is reached
  float foamDepth;        // foam appears where the water is shallower than this
  float wetSandHeight;    // height above the water line that looks wet
  // With `radial` above 0 the waves roll in from every side, for an island: each wave's
  // crests are circles closing on the point `center + 20 * direction`. Otherwise they are
  // straight and travel along `direction`.
  simd_float2 center;  // world (x, z)
  float radial;
} FMWaterParameters;

typedef struct {
  simd_float2 origin;  // world (x, z) of sample (0, 0)
  float cellSize;      // metres between samples
  unsigned int columns;  // samples along +x
  unsigned int rows;     // samples along +z; heights[row * columns + column]
} FMTerrainParameters;

// Jitter: `jitter` is the offset of this frame's sample point from the pixel centre, in render
// pixels, x right and y down, each within -0.5...0.5. Zero when not upscaling. In clip space
//   clip.x += -2 * jitter.x / renderSize.x * clip.w
//   clip.y +=  2 * jitter.y / renderSize.y * clip.w
// MetalFX: jitterOffsetX = -jitter.x, jitterOffsetY = -jitter.y (negated; measured with
// MTLFXTemporalScaler), motionVectorScaleX/Y = renderSize.x/y, depthReversed = true.
//
// Sky: depth 0 is infinitely far, so unprojecting it gives w = 0. Treat the xyz as a direction
// (normalise, do not divide by w), and reproject it with w = 0 for its motion vector.
typedef struct {
  simd_float4x4 view;
  simd_float4x4 projection;              // reverse-Z, unjittered
  simd_float4x4 viewProjection;          // unjittered; use for motion vectors
  simd_float4x4 jitteredViewProjection;  // use for rasterisation
  simd_float4x4 inverseViewProjection;   // inverse of jitteredViewProjection; depth to world
  simd_float4x4 previousViewProjection;  // unjittered, previous rendered frame
  FMSkyParameters sky;
  simd_float3 cameraPosition;
  simd_float2 renderSize;  // pixels
  simd_float2 outputSize;  // pixels
  simd_float2 jitter;      // see above
  float time;              // seconds, drives water and sky animation
  float deltaTime;         // change in time since the previous frame; 0 when paused or first
  float exposure;
  float waterLevel;  // world y of the still water surface
  unsigned int pointLightCount;
  unsigned int frameIndex;
} FMFrameUniforms;

#ifdef __METAL_VERSION__
#define FM_CHECK_SIZE(type, size) static_assert(sizeof(type) == size, #type " layout changed")
#else
#define FM_CHECK_SIZE(type, size) _Static_assert(sizeof(type) == size, #type " layout changed")
#endif

FM_CHECK_SIZE(FMVertex, 48);
FM_CHECK_SIZE(FMMaterial, 48);
FM_CHECK_SIZE(FMInstanceUniforms, 192);
FM_CHECK_SIZE(FMPointLight, 48);
FM_CHECK_SIZE(FMShockwave, 32);
FM_CHECK_SIZE(FMShockwaveList, 272);
FM_CHECK_SIZE(FMSkyParameters, 96);
FM_CHECK_SIZE(FMWave, 24);
FM_CHECK_SIZE(FMWaterParameters, 176);
FM_CHECK_SIZE(FMTerrainParameters, 24);
FM_CHECK_SIZE(FMFrameUniforms, 544);

#endif
