# CanvasStudio

An iOS/iPadOS app for fashion design work: build mood boards and sketch pages on an infinite canvas,
collect visual references in an Inspiration Lab, and arrange finished pages into portfolios.
Written in SwiftUI, no third-party dependencies.

This repository holds the CanvasStudio 23 source tree.

## Requirements

| | |
|---|---|
| Xcode | 15 or later (the project uses the SwiftUI `Tab` / `.sidebarAdaptable` APIs behind an `#available(iOS 18)` check, so an SDK with iOS 18 is needed to build those paths) |
| Deployment target | iOS 17.0 |
| Devices | iPhone and iPad (`TARGETED_DEVICE_FAMILY = 1,2`) |
| Swift | 5.0 language mode |
| Bundle id | `com.jv.canvasstudio4` |

Background removal in the Inspiration Lab uses Vision's foreground-instance mask and
**does not run in the Simulator** — `SubjectExtractor` throws on simulator builds. Use a real device
for that feature.

## Opening and running

1. Clone the repository.
2. Open `CanvasStudio 4.xcodeproj` in Xcode.
3. Select the **CanvasStudio** scheme and an iPhone or iPad destination.
4. Set your own signing team under Signing & Capabilities if you are running on a device.
5. Run.

Note: the shared scheme is configured to **Run in the Release configuration without the debugger
attached**, so the app behaves the way it will once installed. Switch the scheme's Run configuration
back to Debug if you need breakpoints and step-through.

## What the app does

The app has three tabs, all reading the same `StudioStore`:

- **Studio** (`ProjectsHomeView`) — design projects, each in one of four categories: Collection,
  Garment Design, Textile & Pattern, Moodboard Study. A project holds pages; each page is its own
  infinite canvas (Blank, Title, Moodboard or Sketch).
- **Inspiration** (`InspirationLabView`) — a library of reference pictures and extracted "elements",
  with tagging, search, an extraction flow that lifts a subject off its background, and an
  onboarding and settings screen.
- **Portfolio** (`PortfoliosTabView`) — portfolios made of entries (a page image plus title and note)
  against a portfolio template.

The canvas (`CanvasScreen` and the panels around it) offers Templates, Text, Frames, Library,
Tools, Mannequin, Draw, Eraser and Pages. `Templates.swift` ships preset layouts — Editorial
Collage, Grid Story, Soft Layers, Colour Story, Croquis Trio, Front & Back, Detail Study, Tech Flat
— plus a worked sample project. The asset catalog contains the mannequin croquis (front/side/back
in several body types, womenswear and menswear), garment flats and inspiration imagery.

### Persistence

`StudioStore` is the single source of truth. All data is encoded as one JSON file,
`canvas_studio4.json`, in the app's Documents directory; user-imported pictures go in
`Documents/Images`. Saves are debounced (600 ms) onto a serial utility queue, and the app saves
synchronously when the scene leaves the active state. There is no server, account or network call.

## Project structure

```
CanvasStudio 4.xcodeproj
CanvasStudio/
  App/            CanvasStudioApp.swift — entry point, tab layout
  Core/           Models, Store (persistence), Elements, Rendering,
                  Templates, Theme, ImageStore, ImageEraser,
                  InspirationData, LiquidGlass
  Components/     Shared SwiftUI components and decorations
  Features/
    Canvas/       CanvasScreen, board items, tool panels, page strip,
                  right-hand panels, image editor, sheets
    Home/         ProjectsHomeView, PortfoliosTabView
    Inspiration/  InspirationLabView, InspirationKit, ExtractElementFlow,
                  SubjectExtractor, onboarding, settings
  Assets.xcassets Mannequins, garment flats, inspiration images, app icon
```

Roughly 13.7k lines of Swift across 29 files.

## History

`CHANGELOG.md` is the version-by-version note kept while the app was built (versions 1 through 23),
carried over as-is.
