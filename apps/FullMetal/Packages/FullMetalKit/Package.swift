// swift-tools-version: 6.4

import PackageDescription

let package = Package(
  name: "FullMetalKit",
  platforms: [.macOS(.v27), .iOS(.v27)],
  products: [
    .library(
      name: "FullMetalKit",
      targets: [
        "FMShaderTypes", "FMCore", "FMSim", "FMInput", "FMAssets", "FMRender", "FMAudio",
      ]
    )
  ],
  targets: [
    .target(name: "FMShaderTypes"),
    .target(name: "FMCore", dependencies: ["FMShaderTypes"]),
    .target(name: "FMSim", dependencies: ["FMCore"]),
    .target(name: "FMInput", dependencies: ["FMCore"]),
    .target(name: "FMAssets", dependencies: ["FMCore"]),
    .target(name: "FMRender", dependencies: ["FMCore"]),
    .target(name: "FMAudio", dependencies: ["FMCore"]),
    .testTarget(name: "FMCoreTests", dependencies: ["FMCore"]),
    .testTarget(name: "FMSimTests", dependencies: ["FMSim"]),
    .testTarget(name: "FMInputTests", dependencies: ["FMInput"]),
    .testTarget(name: "FMAssetsTests", dependencies: ["FMAssets"]),
    .testTarget(name: "FMRenderTests", dependencies: ["FMRender"]),
    .testTarget(name: "FMAudioTests", dependencies: ["FMAudio"]),
  ],
  swiftLanguageModes: [.v6]
)
