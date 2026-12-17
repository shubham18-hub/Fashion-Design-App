# CanvasStudio 23

## What changed in 23
Copy of CanvasStudio 22 (22 is untouched). Open `CanvasStudio 4.xcodeproj`.

- Inspiration Lab detail sheets (Library picture and My Element): the pencil turns into a **tick (checkmark)** while editing, as before; tap the tick to save. Still no Done button.

# CanvasStudio 22 (previous)

## What changed in 22
Copy of CanvasStudio 21 (21 is untouched; keeps all of 21's lag fixes). Open `CanvasStudio 4.xcodeproj`.

1. **Eraser is silent.** The last eraser message ("Rub over a photo or strokes to erase" toast in `startErasing`) is removed, along with 21's "Eraser active" pill. Selecting Eraser just turns it on.
2. **Inspiration detail sheets have no Done button.** Library picture and My Element sheets show only the `square.and.pencil` button: tap to edit the card in place, tap again (highlighted while editing) to save. Swiping the sheet down while editing also saves.

# CanvasStudio 21 (previous)

## What changed in 21
Copy of CanvasStudio 20 (20 is untouched). Open `CanvasStudio 4.xcodeproj`.

- **Eraser pop-up removed.** Choosing the eraser no longer shows the "Eraser active" pill.
- **Inspiration Lab detail sheets (Library picture and My Elements):** while editing, the Done button is hidden; only the pencil / checkmark is shown. Done comes back after you save.
- **App-wide lag:**
  - Liquid Glass buttons and the Sort/Filter/close circles no longer use a live blur (`.ultraThinMaterial`); they use a solid glass-white fill with one light shadow. The look stays almost the same but the work per frame is much lower.
  - Project cards, Library/Element cards and Inspiration cards draw their shadow on a plain shape behind the card, not on the picture and text.
  - Shared scheme **CanvasStudio** (`xcshareddata/xcschemes`) now **runs the Release build without the debugger attached**, which is how the app will feel when you install it. Debug builds also use whole-module optimisation.

# CanvasStudio 20 (previous)

## What changed in 20 (canvas lag, round 4)
Copy of CanvasStudio 19 (19 is untouched). Open `CanvasStudio 4.xcodeproj`.

- **Tapping an element selects it instantly.** Single tap no longer waits ~0.3 s to rule out a double tap (it runs alongside the double-tap gesture).
- **Only changed elements re-render.** Each element on the board is its own equatable cell, and the element's drawing (`BoardItemContent`) is equatable too, so dragging, resizing or rotating one element no longer re-draws it (or any other element) on every frame.
- **Paper grain drawn once.** The 7,000-fleck grain texture is rendered once per frame size into a cached image instead of being re-drawn on every update.
- **No mid-gesture panel animation.** The Pages panel closes instantly when you start panning or dragging, instead of animating the canvas width while you move.
- **Fewer main-thread snapshots.** Slide thumbnails refresh ~1 s after the last change (one render per burst of edits); the project cover is captured when you leave the canvas, not every few seconds while you work.
- **Eraser is cheaper.** The eraser trail lives in its own small view and strokes are cut in batches (~every 50 ms) instead of once per touch point.
- Rotation readout uses a solid pill instead of live blur.

# CanvasStudio 19

Copy of CanvasStudio 18 (CanvasStudio 18 is untouched). Open `CanvasStudio 4.xcodeproj`.

## What changed in 19

- **Optimised Run builds.** The Debug configuration (what ▶ Run in Xcode uses) compiled Swift with `-Onone` (no
  optimisation), which makes SwiftUI drawing apps several times slower. It now uses `-O` (like Release),
  `ENABLE_TESTABILITY = NO`, `GCC_OPTIMIZATION_LEVEL = s`. No app code changed. (Breakpoints / step-through are less
  precise in this mode; set `SWIFT_OPTIMIZATION_LEVEL` back to `-Onone` in Build Settings if you need to debug.)
- For a true speed check: run on a real iPad (not the Simulator), with Low Power Mode off.

---

# CanvasStudio 18

Copy of CanvasStudio 17 (CanvasStudio 17 is untouched; 17 already contains the lag fixes made after 16).

## What changed in 18

1. **One tool at a time** – a single `activeTool: StudioTool?` drives the rail highlight, the open panel, the Library
   panel, the Pages column and Draw / Eraser mode. Tapping a tool selects it and deselects every other (tap again to
   close). Draw ↔ Eraser switch each other off. Library's ✕ clears it. Tapping / panning the canvas or selecting /
   dragging an element closes open panels (Draw and Eraser stay on). PencilKit only takes touches while Draw is the tool.
2. **No Done pop-ups on the canvas** – the "Drawing … Done" bar and the eraser bar with Done are removed; tap Draw /
   Eraser on the rail to finish. (The lasso bar keeps its Done, since the lasso is not a rail tool.)
3. **Slide thumbnails** are cached snapshot images per page version, rendered just after the interaction ends –
   no live mini-canvases in the page column.
4. **Pictures** – `AppImage` / `InspAppImage` never read the disk in `body`: cached pictures show at once, others load
   and decode in the background. Exports / snapshots load synchronously (`syncImageLoading`). Present mode prefetches.
5. Saves debounce 600 ms (serial background queue); cover snapshots wait for 2 s of inactivity or leaving the canvas.

---

# CanvasStudio 17

Copy of CanvasStudio 16 (CanvasStudio 16 is untouched).

## What changed in 17 (canvas lag fix – no UI or feature changes)

1. **Working copy while the canvas is open** – edits (strokes, typing, moves, colours …) update a local copy of the
   project, so only the canvas redraws. It is written to the store after a 0.6 s pause, at once for page add / delete /
   reorder / rename, undo / redo and page switches, and when you leave. Before, every stroke and keystroke made Studio,
   Inspiration, Portfolio and all slide thumbnails redraw.
2. **Slide column** thumbnails follow the saved copy, so they update when you pause, not on every stroke.
3. **Grid dots / lines** are drawn once per zoom level and slid while panning (no rebuild of thousands of dots per frame).
4. **Pen strokes** no longer re-hash all their drawing data on every redraw (a cached key per stroke element).
5. **Floating canvas bars** (context, lasso, eraser) are solid instead of a live blur over the moving canvas.

---

# CanvasStudio 16

Copy of CanvasStudio 15 (CanvasStudio 15 is untouched).

## What changed in 16 (smoothness – no UI or feature changes)

1. **Gestures** – element drag / resize / rotate and board pan / pinch keep live deltas in `@GestureState`
   with `transaction.animation = nil`; the store is written once on release, inside a no-animation transaction.
2. **Images** – `ImageStore` has two NSCache tiers: full-resolution pictures decoded ahead of display
   (`preparingForDisplay`) and ~400 px ImageIO thumbnails made off the main thread. Grids, the slide column and
   the Library panel use `ThumbnailImage` (`.task(id:)` + fade-in). Aspect ratios come from the file header.
   A page's photos are prefetched in the background when it opens.
3. **Pencil & trace** – `InkOverlay.updateUIView` only touches the PKCanvasView when a value changed; Extract
   traces keep only points more than 1.5 pt apart.
4. **Saving & covers** – saves (500 ms debounce) encode and write on one serial background queue; `saveNow()`
   is async, `saveNowAndWait()` is used when the app backgrounds. Cover snapshots run 1.5 s after edits settle
   (never mid-typing / drawing) or when leaving the canvas; the JPEG is written in the background. Slide
   thumbnails use `.drawingGroup()`.
5. **Lighter grids & motion** – project / element cards: one shallow shadow (radius 4, y 2) and solid ellipsis
   chips instead of glass. Panels use one spring (0.28 / 0.86); glass buttons press to 0.97 with a 0.15 s ease-out.

---

# CanvasStudio 15

Copy of CanvasStudio 14 (CanvasStudio 14 is untouched).

## What changed in 15

1. **Edit Cover** – no "Latest Work (Automatic)" button; the caption reads "Current project cover". Upload Photo,
   Presets and Library are unchanged.
2. **Blank pages** – a completely clean sheet: no frame, no label, no dot/grid guides. Moodboard / Sketch keep their labels.
3. **Pages panel on the left** – the bottom page strip is replaced by a vertical slide column between the tool rail
   and the canvas: numbered slide cards with titles, a border on the current slide, long-press Rename Page /
   Duplicate / Add to Portfolio / Move Up / Move Down / Delete, drag to reorder, and + Add Page at the bottom.
4. **Auto-collapse** – the pages panel closes by itself when you tap or pan/zoom the canvas, select or move an element,
   start typing, draw, erase, lasso, or open a tool panel, Library or Layers. The Pages button on the tool rail
   opens / closes it.

---

# CanvasStudio 14

Copy of CanvasStudio 13 (CanvasStudio 13 is untouched).

## What changed in 14

1. **Studio sort** – `arrow.up.arrow.down` menu inline with the "Projects" title: Newest → Oldest, Oldest → Newest,
   Recently Modified, Name (A–Z).
2. **Edit Cover** – a picker: your Library pictures (Inspiration + canvas Library), presets, Upload Photo and
   Latest Work (Automatic). Tap a picture to use it. Replaced cover files are deleted only when nothing else uses them.
3. **Text panel** – font family (New York / SF Pro / SF Mono), bold / italic / underline, size − pt +, alignment,
   colour circles + wheel, pill highlight with padding and corner radius. **Save Now** removed from the canvas.
4. **Eraser** – turning it on shows a short "Eraser active" pill at the top of the canvas (~2.5 s).
5. **+ Add Page** – Moodboard, Sketch or Blank (no Story), then the name prompt. The type label on the slide is large,
   bold and dark; Blank stays blank.
6. **Add to Portfolio** – no Short Note field.
7. **Library / element details** – `square.and.pencil` Edit beside Done edits name, tags and notes in place
   (checkmark saves); Delete removed from the card.
8. **Extract** – Undo · Redo · Continue at the top right; "Continue to details" removed from the tool panel.
10. **Sort / filter buttons** – in Studio and Inspiration Lab they sit on the right edge of the subheading row
    (same line, aligned with the grid) as Liquid Glass capsules (`GlassIconButtonLabel`, 38 pt, frosted white glass,
    specular border, soft shadow). The Studio Library panel keeps its plain icon.
9. **Sample project** – "Ruffle Romance – Complete Flow": Inspiration → Moodboard → Extracted Element → Sketch, all
   linked (Library picture, My Elements cutout, mannequin). Added once to new and existing saves; no portfolio.

---

# CanvasStudio 13

(Previous version notes.)

## What changed in 13

1. **+ Add Page** – a compact menu: Story, Moodboard, Sketch or Blank, then a simple "New … Page" name alert.
   Story / Moodboard / Sketch pages get a small type label on the slide; Blank is a clean frame with no label.
2. **Library / element details** are read-only: full image + name, date created, category, tags, notes, source /
   extracted elements. No pencil button and no "Add to Project".
3. **New projects** – + opens a new project straight away; if you go back without changing anything it is discarded.
   **Live cover** – the cover is a snapshot of the last slide you worked on (updated when you leave a slide or the
   project). Edit Cover (preset / upload) pins a cover; "Latest Work (Automatic)" goes back to the live cover.
4. **Extract** – no top-right Continue / Save Element (Save Element only at the bottom, saves to My Elements);
   Undo / Redo for traces, crops, rotations and background removal; the original picture fills its panel.
5. **Add tag** – always looks active; tap to type, Return or + adds the tag.
6. Library label, icon-only sort, sort options, no black bars and no AI – kept from 12.

---

# CanvasStudio 12

(Previous version notes.)

## What changed in 12

1. **+ creates a project instantly** ("Untitled Project N", Story/Moodboard/Sketch pages, default cover) and opens it –
   no Create Project sheet. **Edit Cover** in each card's ••• menu: three presets or Upload Photo… (Photos).
2. **New page** – + Add Page shows a simple "New Page" alert (name only); the big sheet is gone. The new page uses the
   current page's type.
3. **Save Element** in Extract saves straight to My Elements (no project picker); the "Element saved" card is unchanged.
4. **Inspiration Lab** – "References" is now **Library** (Library | My Elements).
5. **Sort buttons** are icon-only `line.3.horizontal.decrease` menus (Studio, Inspiration Lab, Studio Library panel).
6. **Sort options everywhere:** Date Created (Newest First), Date Created (Oldest First), Date Modified (Newest First),
   Name (A–Z, case-insensitive). Sample projects get distinct created dates.
7. **Reference thumbnails** in the Studio Library panel fill their cards (scaled to fill, clipped) – no dark bars.
8. **Details** – tapping a Library picture or an element opens its details (full image, name, category, tags, date
   created, source / extracted elements, notes); the pencil button switches to editing name, category, tags and notes.
9. **AI removed** from Portfolio, Portfolio detail and Add to Portfolio; `AIPortfolioAssistant.swift` moved to
   `_to_delete/`. Portfolio is the manual CanvasStudio 10 flow (Add to Portfolio, Portfolio tab, detail, PDF export).

---

# CanvasStudio 10

Copy of CanvasStudio9 (CanvasStudio9 and CanvasStudio 7 are untouched). Open `CanvasStudio 4.xcodeproj`.

## Update (6 changes, applied in place)

1. **No page name on the canvas** – slides start as a clean frame (no "STORY" / "SKETCH" / Story title block); saved
   pages are cleaned once (`StudioData.pageHeadersRemoved`). The page-name pill in the canvas top bar and the page
   name in the floating page bar are gone. Rename pages by long-pressing their thumbnail.
2. **Studio** – the Portfolio button and the bottom Portfolios section are removed (the Portfolio tab is unchanged).
3. **Inline text editing** – double-tap a text (or Edit) to type straight into it on the canvas
   (`InlineTextEditor`); tap outside to finish. The Edit Text sheet is removed.
4. **Archive removed** – Delete deletes the project. `ArchivedProjectsSheet.swift` moved to `_to_delete/`.
5. **Sort** – native Sort menu in the Studio header: Date Modified (Newest First), Date Created (Newest First),
   Date Created (Oldest First), Name (A–Z).
6. **Open Canvas** removed from the project card's ••• menu.

## What changed in 10 (iPad review fixes)

1. **Flat tool rail** – the left purple rail has no glass: flat icons + labels, a subtle white tint behind the active tool.
2. **Close ✕ buttons** – one `CloseButton` (Components.swift): xmark centred in a 36×36 pt circle, whole circle tappable.
   Used by every sheet's cancel/close, the Library / Layers / Mannequin / Tools / tool panels, Extract (full screen),
   Profile (which had no close before) and Present mode (now inside the safe area).
3. **Rename pages** – tap the header label on the slide ("SKETCH") → Rename Page; long-press a page thumbnail →
   Rename Page. Renaming keeps the slide header in step; new pages show their chosen title on the slide.
4. **No counts** on Projects, Archived, Portfolios or their cards.
5. **Profile** – symbol-only `person.crop.circle` in a circle.
6. **Portfolio tab** – Studio | Inspiration | Portfolio again (floating bar and sidebar). Studio's Portfolio / See All switch to it.
7. **References / My Elements** – no counts; no + buttons on My Elements (top + and floating + removed).

---

# CanvasStudio 9

Copy of CanvasStudio 7 (the original folder is untouched). Open `CanvasStudio 4.xcodeproj`.

## What changed in 9

1. **Liquid Glass buttons** – `Core/LiquidGlass.swift`: `LiquidGlassButtonStyle` / `.liquidGlassButton()` and
   `.liquidGlass()` (ultraThinMaterial or tinted glass, white top-leading→bottom-trailing specular border,
   soft ambient shadows, continuous corners). `PrimaryButtonStyle`, `SecondaryButtonStyle`,
   `CircleIconButtonStyle`, `Chip` and the Insp* styles all use it, plus Profile, + buttons, the tool rail,
   Undo/Redo, modal Cancel/Create/Save, Portfolio actions.
2. **One theme** – `InspTheme` now maps 1:1 to `Theme` (background, card fill, hairlines, ink, primary);
   Inspiration header/padding match Studio.
3. **Landing** – tab bar is Studio + Inspiration. Portfolio opens as a sheet (Studio header "Portfolio",
   "See All", Add to Portfolio, or any `router.section = .portfolio`).
4. **No Draft/Completed** – `isDraft` removed. Studio shows "Projects" + count bubble and an
   "Archived (N)" glass pill. Delete = archive (`archivedProjects`, `archivedAt`), `ArchivedProjectsSheet`
   offers Restore / Delete Permanently.
5. **Cover fix** – project cards show the chosen cover (they used to show a page thumbnail). Create Project
   has a live preview card and 4 options: 3 editorial presets (option 1 default) + Upload (Photos/Files);
   uploads are saved to ImageStore on Create.
6. **New page prompt** – + Add Page opens `CreateNewCanvasSheet` (form sheet): Page Title + Canvas Type
   (Story / Moodboard / Sketch / Canvas). The page title shows next to the project title and on each
   page-strip pill.
7. **Sketch background** – Sketch pages no longer pin their own Background bar; they use the same
   tap-the-slide background as Story and Moodboard. Mannequin, PencilKit picker and text styling unchanged.
8. **Counts & sorting** – References (N), My Elements (N), Pages (N), Layers (N). Sort menu
   (Date Created / Date Modified / Name A–Z). Glass + in My Elements (Inspiration and Studio Library panel).
9. **Extract** – opens in freehand Trace with no crop box (Remove Background also ready); Crop & Rotate is an
   optional mode (with Rotate 90°). On-canvas rotation handle is −180…+180° with a live angle readout.
10. **AI Enhance** – `AIPortfolioAssistantSheet` (Portfolio header, Portfolio detail toolbar, Add to Portfolio):
    fills Cover, Design Story (polished Short Note), Sketches and Moodboard from a project with balanced grid
    layouts. Uses Apple Intelligence (Foundation Models) when available, otherwise on-device rules.

Build: `xcodebuild -project "CanvasStudio 4.xcodeproj" -scheme CanvasStudio -destination 'generic/platform=iOS' build`

---

# CanvasStudio 7 – UI, navigation and canvas fixes (4 Dec 2026)

A copy of **CanvasStudio 6** (unchanged on your Desktop) with the 11 fixes below. It keeps CanvasStudio 6's Xcode project, your signing Team, the bundle ID `com.appname.canvasstudio4` and the save file `canvas_studio4.json`, so it opens your existing data. Gestures, auto-save and every other workflow are unchanged.

| # | Fix | Where |
| --- | --- | --- |
| 1 | Inspiration search bar and search filtering removed | `InspirationLabView` |
| 2 | Floating 56 pt circular **+** (bottom-right, inside the safe area): Photo Library · Camera · Files. "Paste Image" removed | `InspirationLabView`, `InspirationData` |
| 3 | **Profile** pill (person.crop.circle) replaces the initials avatar; Profile screen has no "Replay Introduction"; the onboarding replay cover is gone | `InspirationKit`, `InspirationSettingsView`, `CanvasStudioApp` |
| 4 | Trace has no box: draw anywhere over the picture (even past its edges); on release the path closes itself and the selection fits it tightly | `ExtractElementFlow` (`CropCanvas`) |
| 5 | iPad sidebar (iPadOS 18): faint croquis line art + editorial guide lines in Mauve tones, plus a header mark. Labels keep full contrast | `Decorations`, `Theme`, `CanvasStudioApp` |
| 6 | Studio home: plain **+** button; no Project Type anywhere (Create Project sheet, Inspiration "New Project", cards) | `ProjectsHomeView`, `ExtractElementFlow` |
| 7 | Drag a slide in the bottom strip to reorder; one Undo step per drag, saved straight away | `PageStrip`, `CanvasScreen` |
| 8 | Present: slides edge-to-edge (no card, border, rounding, shadow or margin); tap shows a small close button that hides itself | `RightPanels` (`PresentView`) |
| 9 | Studio Elements tab shows only extracted cutouts with transparent backgrounds | `RightPanels`, `InspirationData` |
| 10 | Eraser: strokes erase on contact as you rub, gap-free when the Pencil moves fast; palette's object eraser removes whole strokes; Eraser in the toolbar also switches Apple's palette to the eraser; stroke images re-render reliably | `CanvasScreen`, `Elements`, `Rendering`, `BoardItemView` |
| 11 | Text Style popover (Text Color, Text Background with padding + corner radius, size, alignment) and Page Background (colour + Dot Grid / Grid / Lined / Grain paper) | `ToolPanels`, `Rendering`, `CanvasScreen`, `Models`, `Sheets` |

### Round 2 (4 Dec, 11:30)
| # | Fix | Where |
| --- | --- | --- |
| 12 | Story and Moodboard: no Background bar pinned at the top of the canvas. Tap the slide itself to get **Background** in its context bar (Sketch pages and pages without a frame keep the small page bar) | `CanvasScreen` |
| 13 | **Profile** is the top-right item of every tab's navigation bar (`ToolbarItem(.topBarTrailing)`), in the same row as the floating Studio · Inspiration · Portfolio bar on iPadOS 18 – the system lays them out, so nothing overlaps | `CanvasStudioApp`, `InspirationLabView` |
| 14 | Trace cutouts: the picture is drawn by SwiftUI at the exact aspect-fit rectangle the Pencil is measured against (the wrapped UIImageView it replaces could lay out at its own pixel size, shifting the picture); points are mapped into the upright image's true pixels; the closed path masks the picture and the PNG is cropped to the path's bounding box + 8 px, clamped to the picture | `ExtractElementFlow`, `InspirationKit` |

### Test checklist (iPad simulator)
1. Inspiration: no search bar; **+** bottom-right offers Photo Library, Camera, Files only.
2. Top-right **Profile** opens Profile; there's no Replay Introduction.
3. Open a picture → **Trace** → draw around a detail, starting outside the picture → release: the shape closes, the preview shows a tight cutout.
4. iPadOS 18: open the sidebar – croquis art sits under the three tabs.
5. Studio: **+** only; Create Project has no Project type.
6. In a project, long-press a slide in the bottom strip and drag it to a new place; Undo puts it back.
7. Present: the slide fills the screen; tap → close button, which fades after 2.5 s.
8. Library → Elements: only transparent cutouts.
9. Draw strokes, pick the palette eraser (or Eraser in the toolbar) and rub quickly: ink disappears under the Pencil immediately. Undo restores the whole rub.
10. Select a text: **Text Style** → change colour, add a background, padding, radius, size, alignment. Tap empty canvas → **Background** → pick a colour and paper; it fills the whole frame (also on Sketch pages while drawing).
11. Story / Moodboard: nothing pinned at the top of the canvas; tap the slide → **Background**.
12. Profile sits top-right on Studio, Inspiration and Portfolio, beside the tab bar.
13. Trace an irregular shape touching a corner of a photo → save → place it on a slide: the cutout matches the trace exactly, with a small even margin.

---

# CanvasStudio 4 – element layers, real eraser, project-wide undo, Inspiration tab

A copy of CanvasStudio 2 with the fixes below. CanvasStudio 2 is unchanged. CanvasStudio 4 has its own bundle ID (`com.appname.canvasstudio4`) and its own save file (`canvas_studio4.json`).

> **Not compiled or Simulator-tested yet.** This was written without Xcode. Build it once and send back any errors, then run the checklist at the end.
>
> **Free Apple ID:** a device holds only 3 of your own apps. Delete one first (for example the old `com.manish.FashionAtelier`).

## Open and run
1. Unzip the project and double-click `CanvasStudio 4.xcodeproj` (Xcode 16 or newer).
2. Select the blue project, then the **CanvasStudio** target, then **Signing & Capabilities**, and choose your Team.
3. Choose an iPad simulator and press **⌘R**.

## Merged: Inspiration tab from FashionAtelier-Fixed 3 (1 Dec)
The Inspiration module from your **FashionAtelier-Fixed 3** project now lives in this app. It includes the Inspiration Lab, the upload sheet (Photos, Files, Camera, Paste), crop, freehand Apple Pencil trace, Remove Background, element extraction, Save to Project and the detail sheets. The screens were copied unchanged.

- **Navigation:** three tabs – **Studio · Inspiration · Portfolio** – in the system adaptive tab bar (`.sidebarAdaptable` on iPadOS 18, standard tab bar on iOS 17). On iPadOS 18 the bar floats at the top and turns into a sidebar with the system's own control.
- **One shared store:** Studio and Inspiration read and write the same live `StudioStore`. Everything is saved in one file (`canvas_studio4.json`), with pictures in `Documents/Images`. The app uses a JSON file, not SwiftData, so there is no ModelContainer to set up.
- **Canvas Library panel**, opened with the Library button:
  - **References** lists every Inspiration picture, plus anything added with **+** in the panel.
  - **Elements** lists every cutout extracted in the Inspiration tab first (shown on a checkerboard so transparency is visible), then the ready-made elements.
  - Tap or drag any of them onto the current page – Story, Moodboard or Sketch. Placed pictures keep `sourceReferenceID` (and `sourceElementID` for cutouts).
- **Open Project** in the Inspiration tab switches to Studio and opens that project's canvas. **Add to Project** links the inspiration to the Studio project.
- **Profile button** (Inspiration header) opens the Settings screen ported with the module, which also gives access to the introduction and reset.
- **Portfolio tab** shows CanvasStudio's portfolios with the same cards and detail sheet as the Studio screen.
- **Name clashes:** both apps had helpers with the same names (`Theme`, `AppImage`, `Chip`, button styles, `.fieldStyle`, `.toast`…). The ported Inspiration copies use an `Insp` prefix (`InspTheme`, `InspAppImage`, `.inspFieldStyle`…), so each side keeps its exact look. Identical helpers are shared: `ImageStore`, `Color(hex:)`, `Haptics`, UIImage helpers.
- **New files:**
  - `Features/Inspiration/` – the ported screens and `InspirationKit.swift`
  - `Core/InspirationData.swift` – models, router, store functions and sample inspiration
  - `Features/Home/PortfoliosTabView.swift`
  - The project uses a synchronized folder, so Xcode picks the files up automatically.
- **Older saves still open:** saves made before the merge load fine and get the Inspiration sample library.

> **Not compiled here.** I can't run Xcode or the Simulator in my workspace. Build it and test with the steps below; send any errors back.

### Test: Inspiration → Studio
1. **Inspiration** tab → **Add Inspiration → Photos**, then pick a photo and save it.
2. Tap the new photo and choose **Extract**. Crop or trace an area, tap **Save Element**, then choose My Library.
3. Go to the **Studio** tab, open a project, and tap **Library** in the left rail.
   - **References:** the new photo is first.
   - **Elements:** the cutout is first, with a transparent background.
4. Tap or drag both onto the page. Move, resize, rotate, change opacity in Layers, and erase.

## 1. Every element is its own layer (Figma-style)
- Each of these is an independent layer: photos, mannequins, garments, frames, text, shapes, stickers, swatches, **and every drawn pen or pencil stroke**.
- New strokes and new elements always go on top.
- **Layers panel** (top right) lists every element on the page, top layer first, with a thumbnail and a name. Each row has:
  - **≡ drag handles** to reorder. The canvas order updates immediately.
  - an eye (show/hide) and a lock.
- **Selected element:**
  - **Opacity** slider, 0–100 %, for any type of element.
  - **Rotation** slider, 0–360°.
  - **Duplicate**, **Merge Down** (joins two strokes into one) and **Delete**.
- **On the canvas**, any element (including strokes) can be tapped to select, dragged, resized with the corner handle, rotated freely with the top handle (no 15° steps or snapping) and deleted.
- **Arrange menu:** Bring to Front, Bring Forward, Send Backward, Send to Back.

## 2. Eraser for photos and strokes
- Turn it on from the left rail (**Eraser**), from the eraser in Apple's drawing palette, or by tapping a photo or stroke and choosing **Erase**.
- **A photo or stroke is selected:** only that element is erased.
- **Nothing selected:** every stroke under the eraser is cut and split. If no strokes are touched, the topmost photo under the eraser is erased.
- Photos get real transparency (offscreen CGContext with `.clear` blend mode). Strokes are split into the parts left over. **Restore** brings a photo back to its original.
- While you drag, only a light trail is drawn. The change is made once, when you lift your finger or Pencil, and recorded as one undo step.

## 3. Workspace-specific tools
- **Templates** appears only on Moodboard pages.
- **Mannequin** and **Tools** appear only on Sketch pages.
- **Body types:** Standard / Runway, Slim, Petite, Tall, Athletic, Curvy, Plus Size, Menswear, Menswear Athletic, Menswear Plus. Each comes in Front, Back and Side.
- **To switch a mannequin on the canvas,** select it, then either:
  - choose **Body Type** or **View** in its context bar, or
  - tap a body type in the Mannequin panel.

## 4. Panels and toolbars
- **Right panel:** the **Library** button opens one panel with a **References | Elements** picker at the top.
- **Left rail:** Templates (Moodboard) · Text · Frames · Library · Tools (Sketch) · Mannequin (Sketch) · Draw · Eraser · **Page Viewing** (renamed from More).
- **Top bar:** back · name · undo · redo · Share · Present · Layers · **Add to Portfolio**.
  - There is no Done button. Changes save automatically: debounced while you work, and flushed when you switch pages, go back or leave the screen.
  - Saving uses the app's own JSON file, not SwiftData.
- **Add to Portfolio:** pick or name a portfolio, add a title and note. There is no template step.

## 5. Undo / redo everywhere
One history covers the whole project, up to 60 steps. Each of these actions is one step:
- strokes and erasing
- adding, deleting, moving and resizing elements
- free rotation and the rotation slider
- layer reordering, the opacity slider, show/hide and lock
- text edits and picture edits
- mannequin body-type and view changes
- template use and page add, delete, reorder and rename

Undo can switch you back to the page where the change happened. The Undo and Redo buttons are enabled only when there is something to undo or redo.

## Simulator test checklist
1. Open a project's **Sketch** page. Tap **Draw** and draw 3 strokes. Open **Layers** and check that 3 "Stroke" rows sit at the top.
2. Drag the bottom stroke row to the top. The canvas order should change.
3. Select a stroke, set Opacity to 30 % and Rotation to 200°. Drag its rotate handle and check it turns smoothly with no snapping.
4. Use **Library → References** and drag a photo onto the canvas. Tap it, choose **Erase**, rub over it and lift. That area should become transparent.
5. Tap **Eraser** with nothing selected and rub across strokes. They should be cut. Rub over a photo with no strokes on it and the photo should be erased.
6. **Mannequin:** add Standard Front, select it, then switch to Petite and to Side.
7. Check that Templates shows only on Moodboard pages, and Mannequin and Tools only on Sketch pages.
8. Press **Undo** repeatedly. Each step above should reverse in order. Then **Redo**.
9. Switch pages, go back to the projects screen and reopen the project. Everything should still be there.
