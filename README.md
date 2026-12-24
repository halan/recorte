# Recorte

Recorte is a macOS menu bar app for taking screenshots and recording walkthroughs. Measure a layout, mark up a bug report or edit a screen recording with a separate camera track. Capture and editing run locally on your Mac.

**0.40.13 · Experimental · macOS 14+ · Swift 6**

[Website](https://halan.github.io/recorte/) · [User guide](docs/README.md) · [Install](docs/SETUP.md#install-with-a-local-package) · [Build and run](#build-and-run) · [Shortcuts](docs/SHORTCUTS.md) · [Troubleshooting](docs/TROUBLESHOOTING.md)

[![Recorte’s screenshot editor with a curved red arrow pointing to the build count on a dashboard](docs/screenshots/image-editor.png)](docs/EDITOR.md)

## What you can do

Open **[Capture Tools](docs/CAPTURE.md)** to choose a capture mode. Look for the blue primary action on the floating toolbar, recording panel, scrolling controls and thumbnail.

- **[Capture](docs/CAPTURE.md)** an area, a window, a full display or a [scrolling page](docs/SCROLLING.md). Click a highlighted panel to scroll automatically or drag for manual scrolling. Extract text and read QR codes.
- **[Inspect a layout](docs/RULER.md)** by measuring gaps, sampling colors and [comparing screenshots](docs/LOCAL_TOOLS.md). Circle a card to [capture it without the ruler marks](docs/RULER.md#capture-an-object).
- **[Annotate](docs/EDITOR.md)** with arrows, highlights and numbered steps. Combine screenshots and save editable projects.
- **[Protect sensitive information](docs/PRIVACY.md)** with local detection and manual masks. Use [Review Area Before Copying](docs/PRIVACY.md#review-area-before-copying) to keep a sensitive capture out of history and automatic copies.
- **[Record a walkthrough](docs/VIDEO.md)** as a video or GIF. In the video editor, add click zooms and move the camera overlay with keyframes.
- **[Organize captures](docs/QUICK_ACCESS.md)** with pins and searchable history. Optionally send a screenshot to your [chat or MCP client](docs/AI.md).

## Build and run

Install Xcode or the Command Line Tools with Swift 6, then run these commands from the repository root.

```sh
./dev run
```

## Your first capture

Press **⌃⌥4** and drag to select an area. If Recorte opens the [permissions guide](docs/SETUP.md#permissions-and-optional-tools), follow the prompts and try again. Double-click the preview to edit, then press **⌘C** to copy the result.

[Developer commands](docs/DEVELOPMENT.md#developer-commands) · [Architecture](docs/ARCHITECTURE.md) · [RecortePII Swift library](docs/PRIVACY.md#swift-library)

## Licensing

Recorte and the RecortePII library use the [Mozilla Public License 2.0](LICENSE). You may use, modify and sell the software. When distributing binaries, tell recipients how to obtain the corresponding MPL-covered source, including your changes to covered files.

See [licensing and attribution](LICENSING.md) for documentation, examples, the app icon and the Recorte name.
