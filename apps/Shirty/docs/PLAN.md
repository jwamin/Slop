# Shirty – T-shirt designer (SwiftUI, Apple platforms)

## Context
Build a simple t-shirt design app in the existing `/Users/jossy/Developer/github/Shirty` Xcode project (SwiftUI multiplatform template: iOS/iPadOS/macOS/visionOS, deployment target 27.0, Swift 5, Core Data + CloudKit boilerplate with a placeholder `Item` entity and list `ContentView`). Users pick a shirt colour, add images/logos/SVGs/text to the front, back and sleeves, and export to image. UI stays simple; architecture must allow a 3D preview later without rewriting the design model. Apple platforms only for now. **Platform priority: iOS (iPhone first, then iPad) is primary; macOS is secondary.** Design and test iPhone-first (touch gestures, compact layout, bottom tool strip); macOS gets pointer/keyboard adaptations after the iOS behaviour works. visionOS is not enabled in the project.

## Architecture
- **Model (pure Swift, Codable, no UI):** `Design` → `[Area: Layer stack]`, where `Area` = front, back, leftSleeve, rightSleeve. `Layer` enum/struct: `.text(TextSpec)`, `.image(ImageRef)`, `.svg(SVGRef)`; shared transform (position normalised 0–1 in area, scale, rotation, opacity, z-order). Shirt colour stored on `Design`.
- **Persistence:** swap the `Item` entity for `DesignRecord` (id, name, updatedAt, `designJSON` Data, thumbnail, external-storage `assets`). Keep `Persistence.swift`; CloudKit (`NSPersistentCloudKitContainer`) is the store, so designs, projects and assets sync across iPhone/iPad/Mac. In-memory stores (tests/previews) skip CloudKit. The iCloud container must be selected under Signing & Capabilities.
- **Rendering:** one `AreaCanvasView(area:design:)` SwiftUI view renders a layer stack at a given pixel size. The editor, thumbnails and export all use it, so there is one rendering path. Export uses `ImageRenderer` (scale to print size, transparent background).
- **Shirt template:** vector shirt silhouette (SwiftUI `Shape`, tinted by colour) with defined print-area rects per `Area`. Mockup = shirt shape + each area's canvas composited into its rect. Print-area rects live in one `ShirtTemplate` struct so a 3D model can later map the same area textures to UV regions (SceneKit/RealityKit; area PNGs become material textures).
- **SVG:** `NSImage` loads SVG natively on macOS but `UIImage(data:)` does not on iOS, so both platforms use the SwiftDraw package (Zlib licence, SPM, v0.31). `AssetStore.svgImage(for:pixelWidth:)` rasterises at the size needed (power-of-two buckets, cached), so SVGs stay sharp at print size. Original SVG data is kept in `AssetRecord`.
- **Images:** `PhotosPicker` + `fileImporter` (drag-and-drop on macOS/iPad); stored in `assets`, referenced by ID. Stored as `AssetRecord` (external binary) in Core Data so they sync via CloudKit with the designs (not as local files).

## UI (simple)
- Single editor screen: top segmented picker (Front / Back / L Sleeve / R Sleeve), centre canvas on shirt mockup, bottom/side tool strip: Colour, Add Image, Add Text, Layers, Export.
- Layer interaction: tap to select; drag, pinch, rotate gestures (iOS) / drag + handles (macOS). Inspector for selected layer (colour, font, size, opacity, delete, reorder).
- Shirt colour: preset swatches + `ColorPicker`.
- Home: grid of saved designs (replaces `ContentView` list), New / Duplicate / Delete.
- Adaptive layout, iPhone first: compact sheet-based inspector and bottom tool strip; iPad/macOS get an inspector sidebar (`NavigationSplitView`) as a secondary pass.

## Projects & tags (optional organisation)
- `ProjectRecord` (capsule / brand / collection) with a to-many `designs` relationship; `DesignRecord.project` is optional and nullified on project delete, so designs are never lost.
- Free-form `tags` live on `Design`. Home has a filter menu (All / No Project / project / #tag), "Move to Project", "Edit Tags". Nothing requires either.

## Shirt styles and previews
- `ShirtStyle` (classic, babydoll, vneck, raglan, longSleeve, tank, oversized) lives on `Design`; each style's silhouette, print areas, print sizes and side-view numbers are a `StyleSpec` in `Shirty/Model/Styles/`, read through `ShirtTemplate`. Unknown style values decode as classic. Older saved designs without the field decode as classic.
- Mockup views: front, back, left, right (`ShirtSide`, wearer's left/right). Sleeve prints are turned to follow the sleeve slope, foreshortened to suggest wrapping round the arm, and clipped to the garment outline. Side views show the sleeve face-on plus a squeezed strip of the front/back print wrapping round the torso (an approximation, not a 3D projection; that is the later 3D milestone).
- The editor edits sleeves flat and face-on; the Preview toggle shows the oriented result.

## Export (v1)
- Per-area transparent PNG at print resolution (e.g. 4500×5400 for front/back, smaller for sleeves).
- Mockup PNGs for front, back, left and right (shirt coloured, all areas placed).
- Share via `ShareLink` / `fileExporter`. PDF/SVG deferred.

## Milestones
1. (done) Replace template: remove `Item`, add model types + `DesignRecord`, home grid (`ShirtyApp.swift`, `ContentView.swift`, `Persistence.swift`, `Shirty.xcdatamodeld`).
2. (done) Shirt template shape + area canvas + colour picker.
3. (done) Text and image layers with gesture editing and inspector.
4. (done) SVG import.
5. (done) Export (area PNGs + mockup) and save/load.
6. (done: undo/redo; thumbnails use the live mockup) Polish: undo/redo (snapshot `Design` values), thumbnails, platform tweaks.
7. Later: 3D preview (`SceneView`/RealityKit) using area textures.

## Critical files
- `Shirty/ShirtyApp.swift`, `Shirty/ContentView.swift`, `Shirty/Persistence.swift`, `Shirty/Shirty.xcdatamodeld/…/contents`, `Shirty/Shirty.entitlements`
- New: `Shirty/Model/` (Design, Layer, ShirtTemplate), `Shirty/Views/` (Editor, AreaCanvasView, Inspector, Home), `Shirty/Export/Exporter.swift`
- Tests: `ShirtyTests/` for model Codable round-trip and export sizes.

## Verification
- `xcodebuild` build for iOS Simulator and macOS destinations.
- Unit tests: Design JSON round-trip; transform normalisation; exporter output pixel dimensions and transparency.
- Verify on an iPhone simulator first (run unit tests with an iOS Simulator destination), then macOS.
- Manual: create design with colour + image + SVG + text on all four areas, export, open PNGs and confirm placement matches the editor; relaunch to confirm persistence; try on iPhone, iPad and Mac.

## More shirt styles (implemented on `integration/styles`, awaiting merge)

Add five styles next to `classic` and `babydoll`, chosen from common neckline/sleeve/fit categories in blank-apparel guides (Vistaprint, Printful, Real Men Real Style, T-Shirt Wholesaler, COS): `vneck`, `raglan`, `longSleeve`, `tank`, `oversized`.

### Findings
1. Adding a style forces edits to `Design.swift`, `ShirtTemplate.swift` and `ShirtShape.swift` together (exhaustive switches on style), so styles cannot be added one per task in parallel until the code is refactored.
2. **Existing risk:** `Design` decoding throws on an unknown `style` value, and `DesignRecord.design` falls back to an empty design. A device running an older build would open a design using a new style as empty, and its next edit would overwrite the saved JSON and sync the loss through CloudKit. Unknown styles must decode as `classic`; builds already installed on other devices cannot be fixed this way.
3. No Core Data, CloudKit, pbxproj or entitlements change is needed (`style` lives inside `designJSON`; synchronized folder groups pick up new files).
4. Some geometry is hard-coded in `ShirtMockupView` (side-view strip x positions 0.31/0.60); it moves into the per-style spec.

### Design
- **Per-style spec:** `StyleSpec` (aspect, print sizes, placements with one sleeve side mirrored, sleeve tilt, available areas, side-view numbers, `showsInPicker`) plus `SilhouetteSpec` (front/back neckline: crew/scoop/V; sleeve: set-in short/cap/long or none; body, waist, hem; dropped shoulder; seams). One path builder replaces per-style path code. Raglan seams are a separate overlay shape so fill and clip mask stay one outline. Each style's numbers live in `Shirty/Model/Styles/<Name>Style.swift`.
- **Available areas:** `ShirtTemplate.areas(for:)` (tank: front/back only). Sleeve layers are hidden, never deleted, when switching style. The editor lists only available areas, the mockup draws no sleeves for tank, and the exporter skips unavailable areas.
- **Picker:** text menu in `allCases` order; styles with `showsInPicker == false` stay hidden until finished.
- Tilt values stay explicit numbers (47 and 55 today) so existing output is unchanged. Classic and babydoll output must be byte-for-byte equivalent (golden tests).

### Tasks (all done and reviewed individually)
- **A (alone, first):** spec refactor, all enum cases with placeholder specs, available areas, mockup/exporter wiring, tolerant style decoding, golden regression tests. Touches `Design.swift`, `ShirtTemplate.swift`, `ShirtShape.swift`, `ShirtMockupView.swift`, `Exporter.swift`, new `StyleSpec.swift` and `Styles/*`, tests.
- **B-F (parallel after A, one per style):** `vneck`, `raglan`, `longSleeve`, `tank`, `oversized`. Each touches only its `Styles/<Name>Style.swift` and its own test file; each adds four-sided mockup snapshots as attachments.
- **G (parallel after A):** `EditorView.swift` (area picker from available areas, fallback to Front when the area disappears, style menu) plus a small pure helper `StylePickerModel.swift` with unit tests.
- **H (integration):** merge B-G and I, flip `showsInPicker` for the five new styles, add `StyleMatrixTests` (7 styles x 4 sides), run the full macOS suite and the iOS compile check.
- Practical limits: at most 3 worktree builds at once; one simulator run at a time. All tasks avoid `Shirty/Shirty.entitlements`, `project.pbxproj`, the Core Data model and `Persistence.swift`.

### Answers from the user
- Only this Mac uses the CloudKit container, so no older build can wipe designs once style decoding is tolerant.
- Raglan: seams only; two-tone (trim colour field + control) is a later task.
- Long sleeve: tall strip print, about 1050x4500 px down the sleeve, tilted along it.
- Add **task I** (separate, small): never save back JSON that failed to decode (`DesignRecord.design` / `EditorView`), with a test. Touches `DesignStore.swift` and `EditorView.swift`, so it runs after task G (shares `EditorView.swift`) or is merged into it.

### Decided unless you object
Text-only style menu; tank hides sleeve art with a footnote; right sleeve placement stays mirrored from the left; `ShirtTemplate.placement` stays; tank print 3600x4800; oversized print 4500x5400 (same as classic).

### Result
Branches (all reviewed, merged without conflicts into `integration/styles`): `task/style-spec` (A), `task/style-vneck` (B), `task/style-raglan` (C), `task/style-longsleeve` (D), `task/style-tank` (E), `task/style-oversized` (F), `task/editor-styles` (G), `task/data-safety` (I). Integration commit adds the picker flip and `StyleMatrixTests`.
- macOS: full suite passes (86 tests). iOS: compile check only; **iOS tests and the iOS simulator have not been run**. The editor UI (area picker, style menu, hidden-area footnote, unreadable-design notice) and all visuals were judged from rendered snapshots, not on a device.
- Final style numbers live in `Shirty/Model/Styles/*Style.swift`; each file documents its tilt arithmetic.
- Data safety (task I): a design whose stored JSON cannot be decoded is never overwritten. The editor shows a notice with a confirmed "Discard and Start Fresh"; duplicating such a record copies the raw bytes; reloading after the record becomes readable resets undo history.

### Known limitations and follow-ups
- Home screen still shows an unreadable design as a blank shirt with an unconfirmed Delete (small `HomeView` task).
- A design saved by a newer build with an unknown style opens as classic here, and the first edit writes `classic` back (accepted; builds on other devices cannot be fixed).
- Raglan seams are a thin hairline, easy to miss at thumbnail size; stroke weight/colour is not in the spec (shared `ShirtShape`/`ShirtMockupView` change).
- Tank armholes are real but shallow (fixed bow in `SilhouetteBuilder`); the tank back neck is only slightly shallower than the front (fixed neck depths).
- V-neck and tank share one body print placement for front and back, so the V-neck back print sits as low as the front.
- Hardening ideas from reviews: test for the sleeve-availability gate in `ShirtMockupView`; long-sleeve side trapezoid clears the wrap strips by only about 1 px (assert 0.003); oversized tilt test tolerance 3 deg could be 1 deg and its armhole line choice documented; `isDesignUndecodable` decodes the JSON on every body evaluation; an already-readable record changed remotely while the editor is open is not reloaded (pre-existing).
- Two-tone raglan (trim colour) and the 3D preview milestone are not started.
