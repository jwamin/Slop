# Shirty

A simple t-shirt designer for iPhone, iPad and Mac, built with SwiftUI.

Pick a shirt colour, then add images, logos, SVGs and lettering to the **front**, **back** and **sleeves**. Export your design as PNG images.

> Status: planning. See [docs/PLAN.md](docs/PLAN.md) for the full plan and milestones.

## Features (v1 goals)

- Shirt colour: preset swatches and a colour picker
- Shirt styles: classic tee, babydoll, V-neck, raglan, long sleeve, tank top and oversized (dropped shoulder); tank tops have front and back print areas only
- Four print areas: front, back, left sleeve, right sleeve (sleeve art follows the sleeve and is clipped to the garment)
- Previews from the front, back, left and right
- Layers: text, images, SVGs, with move / scale / rotate / opacity / reorder
- Export: transparent print-resolution PNG per area, plus shirt mockups from each side
- Undo/redo
- Designs saved and synced via iCloud (CloudKit), optionally organised into projects (capsules/brands) and tags
- Simple single-screen editor that adapts to iPhone, iPad and Mac

## Design notes

- The design model (`Design` → areas → layers) is plain Codable Swift, independent of the UI.
- One SwiftUI renderer draws each print area. The editor, thumbnails and export share it, using `ImageRenderer` for export.
- Print-area rectangles live in a single shirt template, so a 3D preview (SceneKit/RealityKit) can later reuse the area images as textures.

## Requirements

- Xcode 27+
- iOS / iPadOS / macOS 27.0 deployment target

## Build

Open `Shirty.xcodeproj` in Xcode and run the `Shirty` scheme on an iPhone simulator or device, or on My Mac:

```sh
xcodebuild -project Shirty.xcodeproj -scheme Shirty -destination 'generic/platform=iOS Simulator' build
xcodebuild -project Shirty.xcodeproj -scheme Shirty -destination 'platform=macOS' build
```

## Roadmap

1. Replace template code with the design model and a home grid
2. Shirt template, area canvas, colour picker
3. Text and image layers with gesture editing
4. SVG import
5. Export and save/load
6. Undo/redo, thumbnails, polish
7. 3D preview (later)
