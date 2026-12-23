# Recorte architecture

Recorte uses Swift Package Manager to enforce feature boundaries. The application composes five domain modules with macOS adapters and the desktop interface. Each domain owns its rules, vocabulary and tests. No feature imports a sibling domain. The package has no external Swift dependencies.

## Dependency direction

```text
Recorte (GUI, MCP, bundle checks)      RecorteUITests (debug only)
         |                                       |
         +-------------- RecorteApp -------------+
                          |     |
                          |     +------- MacAdapters
                          |                 |
                          +--------+--------+
                                   |
          Capture   ImageEditing   Privacy   Sharing   VideoStudio
```

The executable also constructs the file store and MCP server directly, so a stdio request can run without creating windows. The UI app and adapters depend on the features they use. Every production target uses Swift 6 language mode. Only RecorteUITests and RecorteAppTests still use Swift 5. Window and session state belong to the main actor. Background work takes immutable image inputs and checks session identity before publishing.

Both Privacy and MacAdapters depend on the standalone RecortePII library. See [how PII detection works](PII_DETECTION.md) for the path from OCR to mask coordinates. It imports Foundation and Natural Language and has no dependencies on the app targets.

## Where a change belongs

| Target | Owns | Example invariant |
| --- | --- | --- |
| [Capture](../Sources/Capture) | Capture requests, selection, snap, frame alignment, history and delivery | A frozen crop converts display points to image pixels exactly once. |
| [ImageEditing](../Sources/ImageEditing) | Annotation tools, geometry, word selection and bounded undo | Dragging in either direction selects the same words. Unrelated columns stay outside the selection. |
| [RecortePII](../Sources/RecortePII) | Text patterns and optional Natural Language name tagging | Each match references the original string and stays within one line. |
| [Privacy](../Sources/Privacy) | Personal rules, findings and review choices | A new review begins with pixelation. Rescanning keeps manual masks and respects explicit overrides. |
| [Sharing](../Sources/Sharing) | Capability tokens and the MCP request handler | A token expires after ten minutes and can be redeemed once. No operation lists captures. |
| [VideoStudio](../Sources/VideoStudio) | Projects, trim, zoom cues, keyframes, focus and timing | Neighboring zoom cues cannot overlap. A trim preserves cues outside the visible interval. |
| [MacAdapters](../Sources/MacAdapters) | Vision, macOS capture, PNG storage, local preferences, marker rendering, project files and FFmpeg | Failures leave the original file intact. |
| [RecorteApp](../Sources/RecorteApp) | AppKit, SwiftUI, view state and application coordination | Only explicitly presented working windows affect Dock visibility. |
| [Recorte](../Sources/Recorte) | Process entry and mode selection | MCP stdout contains only protocol messages. |

## Floating controls

[Shared SwiftUI controls](../Sources/RecorteApp/Support/FloatingControls.swift) define the surface, button states, shortcut badges, menus and dimension fields for Capture Tools, recording, scrolling and preview actions. The dark surface preserves contrast over arbitrary pixels. Each workflow owns its commands, timing, guide targets and keyboard routing.

## State and resource ownership

CaptureWork serializes asynchronous permission checks, timed ruler work and screenshots. It owns the task and observes activation changes only during the permission check. Cancellation reserves the slot until cleanup finishes. The observer and slot are released before a successful check starts the next operation.

AreaPicker moves through preparation, selection, background and completion. ScrollSession owns the read phase, RecordingLifecycle owns recording transitions, MovieEditor tracks encoding through cancellation and PreviewDismissal owns the one undo slot.

[RecordingKeys](../Sources/RecorteApp/Capture/Selection/RecordingKeys.swift) handles recording shortcuts only while the selection is idle. RegionView retains gesture state and completes ruler gestures separately from normal selections. [CanvasHitTesting](../Sources/RecorteApp/Editor/CanvasHitTesting.swift) checks eligible annotations from front to back. Mask handles keep their own gesture path.

RemovalProgress in Capture consumes anonymous list samples. The AppKit adapter reads the pane. Only a fresh permission decision can authorize screen reads. Selection preparation, delayed screenshot revalidation and the Settings watcher await the signed child probe off the main actor. A focus change during preparation invalidates the pending read.

Multi-display outputs are one ordered batch. A missing file invalidates the batch before a preview, history item or export can be associated with the wrong screen.

- [SelectionDrag](../Sources/Capture/Selection/SelectionDrag.swift) computes a proposed rectangle in points. RegionView supplies pointer events, the active snap map and the previous proposal. The display scale determines rounding.
- [MaskCoverage](../Sources/ImageEditing/MaskCoverage.swift) tracks protected geometry separately from annotation IDs. An inserted image owns normalized regions. A crop checks only the intersection. Undo restores both targets and marks. OCR strings stay outside image data.
- [MaskTileRenderer](../Sources/RecorteApp/Editor/Masks/MaskTileRenderer.swift) samples the current composition. It retains one input raster and at most 24 filtered tiles totaling up to 32 MiB. Failed samples stay opaque. Undo snapshots store effect settings. History retains up to 60 steps with a soft 256 MiB budget for distinct image objects and always keeps the nearest step. The estimate excludes native caches, scroll frames and temporary render buffers.
- [RecordingLifecycle](../Sources/VideoStudio/RecordingLifecycle.swift) accepts source events and returns stop, pause, restart or finish decisions. RecordingSession owns native controls and timers. [RecordingFiles](../Sources/MacAdapters/Video/RecordingFiles.swift) handles filename collisions and preserves recoverable fragments after failures.
- [KeyframeTrack](../Sources/VideoStudio/KeyframeTrack.swift) stores sorted clip-relative seconds, values and outgoing interpolation. Sample with a fallback for empty tracks. The first and last values extend beyond their keys. Numbers, positions and dimensions conform to `KeyframeValue`. New value types supply interpolation and Codable support. The owning property defines units and limits. Camera positions use fractions of the available travel so resizing the output preserves the path.
- [CollectionPolicy](../Sources/MacAdapters/Capture/CollectionPolicy.swift) governs the desktop index. Collection groups in first-seen order. A dedicated actor decodes thumbnails, and the UI rechecks membership before caching each result.
- Claiming a token renames it atomically. Cleanup allows one extra token lifetime for an interrupted reader before removing a stale claim. Cleanup runs at startup and on subsequent writes.

## Process boundaries

The current app hosts the menu bar, Collection, both editors and capture permissions. Launching Recorte with `--mcp` runs a separate stdio session. RecortePII is a library.

### Proposed split for evaluation

Keep one installable application. Start with a pipe-friendly CLI that links RecortePII directly, accepts UTF-8 on standard input and returns categories and explicit byte offsets by default. Test non-ASCII text and piped input without echoing matches in logs. Desktop scanning would keep calling the library in process.

The video editor is the first candidate for a separate process. Its coordinator already opens movie URLs, exports individual frames and requests new recordings. Keep native capture permissions and recording ownership in the menu app. A prototype could exchange versioned requests over XPC with a per-operation identifier, explicit cancellation and a terminal response. Keep the source alive until the receiver acknowledges it.

The image editor currently shares the Collection index, privacy rules and scroll strips. Before moving it, test cold and warm launch, the animation from a preview, exact 1× and 2× exports, source recovery after a failed launch and the absence of persistent transport copies in private mode. A PNG alone loses editable joins. A successful handoff needs geometry, display scale and edit context as well as pixels.

## Native selection

[SelectionTargets](../Sources/Capture/Selection/SelectionTargets.swift) builds a nested path in display points from visual bounds, adjacent text lines and clipped ancestors. [SelectionGeometryReader](../Sources/MacAdapters/Capture/SelectionGeometryReader.swift) returns rectangles from Vision and optional Accessibility hit testing. [SmartSelection](../Sources/RecorteApp/Capture/Selection/SmartSelection.swift) scopes this work to a display snapshot. It drops stale results and freezes the preview at mouse-down so late detection cannot change the chosen area. A drag keeps the existing margin rules.

A single visible rectangle goes through the same coordinate conversion as manual selection. Scrolling locks that viewport and retains the existing overlap, join editing and delivery pipeline. This keeps browser and desktop captures consistent. An app that exposes few controls may require manual framing.

## Three paths through the app

1. **Capture**. An AppKit shortcut or menu tag becomes an `AppCommand`. The command router starts a selection or a capture. Capture rules choose a frozen crop or a live source. The delivery policy determines which actions run after a successful capture.
2. **Review and share**. The editor renders its current image. The Privacy tool draws manual masks. Find sensitive data starts a local scan in the same inspector using the supplied scanner and rule repository. The paper plane opens a separate handoff for the rendered image. Each review holds its own selected regions. Choosing **Copy edit** flattens the selected masks into a new image. A one-time token refers to the flattened PNG explicitly passed to the handoff.
3. **Open and restore**. The desktop controller presents working windows through `WindowCoordinator`. `WindowOrder` tracks registration separately from focus order. Minimizing keeps the window registered. The Dock menu can target one open window, including when several share a title. Closing the last one restores menu-bar mode on the next event loop turn. Temporary capture surfaces and pins are owned by their respective sessions.

## Extending a feature

- Start with an observable outcome in [SPECS.md](SPECS.md). Write a focused test in the matching directory under [Tests](../Tests).
- Put decisions about valid input and state transitions in the owning domain. Share value types or narrow protocols at the package boundary. Keep framework callbacks, permissions, screen coordinates and persistence details outside domain policy.
- Implement platform services under `MacAdapters/<feature>` and inject them where the feature is assembled. Use the application layer to coordinate features and keep windows alive. Avoid global application singletons.
- Add controls under `RecorteApp/<feature>`. Use `L(...)` and update all localization tables in [Resources](../Resources). Keep the source and documentation in English.
- Run `zsh unit.sh`, `zsh build.sh` and the [packaged and visual checks](DEVELOPMENT.md#tests). Test real screen permissions and multi-display behavior separately. Use only synthetic material for public screenshots.

### Editable masks

The editor prepares [edge geometry](../Sources/Capture/Measurement/ObjectBounds.swift) and [local Vision results](../Sources/MacAdapters/ImageEditing/VisionMaskTargets.swift) on demand. The adapter combines sensitive spans from RecortePII with ordinary words. [MaskTargets](../Sources/ImageEditing/MaskTargets.swift) retains rectangles, a per-image group number and a sensitivity flag. Recognized strings are used only while building that index.

[Mask gestures](../Sources/RecorteApp/Editor/Masks/MaskGestures.swift) use the capture selector for approximate rectangles. An edit stores source coordinates, effect and related regions. Suggestions stay outside the renderer. A pending sensitive repeat pauses outgoing actions for a choice. The renderer paints opaque covers last, and Copy edit writes a single flattened PNG item. [Mask properties](../Sources/RecorteApp/Editor/Masks/MaskProperties.swift) share the editor viewport and footer. Scan results create ordinary editable masks. A result arriving after a tool change leaves the active annotation selected.

### Visual selection

[EdgeMap](../Sources/Capture/Measurement/EdgeMap.swift) owns a frozen RGB raster. Its probes use physical pixels with a bottom-left origin. [The selector](../Sources/Capture/Measurement/VisualSelection.swift) samples a band across each proposed side, scores continuous edges and keeps the first margin independent on each axis. Callers supply the previous proposal for stability. A proposal contains both the manual and proposed rectangles in points, plus the exact pixel margins. The view owns gesture state and modifier keys. No overlays are part of the source image.

### Native scrolling

[Frame alignment](../Sources/Capture/Stitching/FrameAlignment.swift) compares luminance profiles at the original row density. It rejects conflicting shifts and removes fixed bands only when they disagree with the moving content. [ScrollDocument](../Sources/Capture/Stitching/ScrollDocument.swift) stores compact strips with up to 96 extra rows per join. It bounds the output to 60 million pixels, retained strips to 85 million pixels and accepted frames to 500. [ScrollCuts](../Sources/Capture/Stitching/ScrollCuts.swift) uses half-open, top-down raster ranges. The review renders visible rows on demand and generates the final PNG only on confirmation. These in-memory strips do not constitute an archive of original frames.

The build uses the same source modules for production and QA. The signed applications, generated test media, diagnostics and release screenshots are local build artifacts. Only selected documentation images belong in [docs/screenshots](screenshots).
