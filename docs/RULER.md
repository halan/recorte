# Measure distances and balance margins

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Read a gap or a box

Press **⌃⌥M** to open Screen Ruler. Hover over a gap for a live measurement. Click to hold it or drag loosely around a card to preview all four edges. The dashed box follows your hand. The solid outline is the proposed result. Hold **Shift** to lock an axis, **⌥** to measure manually, **⌘C** to copy and **Esc** to close. Retina readouts distinguish physical pixels (px) from screen points (pt).

| Hover over a 24 px gap on a 2× display | Drag loosely around a card |
| :---: | :---: |
| ![The ruler shows 24 px and 12 pt without a click](screenshots/gap.png) | ![The proposed rectangle follows all four edges of the middle card](screenshots/fit.png) |

On a 2× display, a 24 px gap occupies 12 pt. Measure the gap in pixels when inspecting an exported bitmap and in points when specifying macOS layout. Small pointer movements across a curved letter can change the result if you choose contour tracking.

| Straight letter bounds | Follow the contour |
| :---: | :---: |
| ![The ruler projects the outer edge of the letter across the row](screenshots/text-gap-2x.png) | ![Measurement starts at the visible stroke on this scan line](screenshots/text-contour-2x.png) |

**Use straight letter bounds** is on by default. It measures to the [outer edge of each letter](screenshots/text-gap-2x.png). To follow the [contour at the pointer](screenshots/text-contour-2x.png), turn it off in **Settings → Screen Ruler** or right-click in the ruler. The choice persists across sessions and leaves held measurements unchanged.

## Capture an object

With snapping enabled, drag a loose box around a button or trace a loop around it and finish close to where you started. Leave a strip of plain background on all sides. The dashed rectangle shows the search area. The solid outline previews the fit. Release to bring the outline in to the visible edges. With Reduce Motion enabled, it settles immediately.

For a busy background, two separate objects or a faint shadow, check the preview. If a loop has no clear target, try a tighter box. Hold **⌥** during a rectangular drag to keep your exact selection. Press **⌘Z** to undo a measurement.

| Measured object with 8 pt of padding | Clean PNG from the same frozen frame |
| :---: | :---: |
| ![A 228 by 124 point card with the capture and copy shortcuts below it](screenshots/ruler-clean.png) | ![The original Builds card with 16 physical pixels of background on all sides at 2×](screenshots/ruler-clean-output.png) |

Point at a measured object or move outside all objects to target the last one. Right-click to choose **Object padding** for this display during the session. It starts at zero. The dashed preview shows the extra background. If the full margin would cross a screen edge, that object stays tight on all sides.

- **Return** captures the target using your normal screenshot destination and closes the ruler.
- **⇧Return** captures each measured object on this display separately and closes the ruler. Guides and pinned distances do not create images. With automatic copying, the last image stays on the clipboard.
- **⇧⌘C** copies a clean PNG and keeps the session open. **⌘C** still copies a reading.
- **⌘S** lets you frame the board with the measurements visible.

## Hold measurements and guides

- Press **H** or **V** over a gap to keep a horizontal or vertical distance on screen. Drag around more objects to keep their dimensions alongside the first one.
- Press **⇧H** or **⇧V** to place a horizontal or vertical guide. Drag a guide to move it. Repeat its shortcut at the same position to remove it. Neighboring guides show their separation.
- Hover readings stop at screen edges, guides and the edges of measured objects. Hold **Shift** for temporary crosshairs or press **X** to keep them visible.
- Use the arrow keys to move the pointer by 1 pt or hold **Shift** for 10 pt. With a measurement on screen, press **B** to leave the marks visible and interact with the app underneath. Press **⌃⌥M** or choose Screen Ruler again to resume with a fresh snapshot.

| Hold measurements and align guides | Capture an annotated region |
| :---: | :---: |
| ![Two measured cards, a 24 px gap and four aligned guides](screenshots/ruler-multiple.png) | ![The cropped Retina PNG keeps the selected measurements and excludes the controls](screenshots/ruler-2x.png) |

[Inspect all four screen margins while measuring a window](screenshots/ruler.png).

## Tune snapping

Press **G** or click the snap indicator to toggle alignment to nearby high-contrast edges. The ruler and area capture both start with snapping on. Each remembers its own setting. Edge detection needs screen recording access and works best on solid backgrounds.

Right-click to toggle snapping to guides and measured areas separately. Press **T** to cycle through four tolerance levels. The defaults are 0, 7, 13 and 26. The initial level is 13. Adjust them under **Screen Ruler → Snapping**. Both toggles and the active level persist across sessions. Use **+** or **−** to step one level without wrapping. Lower values reveal faint edges and higher values ignore softer edges. Right-drag for a manual measurement or hold **Space** during a drag to reposition the box.

## Cut with matching margins

With capture snapping on, start a drag near the middle of the space between two elements. A 24 px gap leaves 12 px beside the selected element. Move the other side into a 40 px gap and the preview shows **12 px ↔ 12 px**. In an 8 px gap the opposite cut stays exactly under the pointer. Hold **⌥** during a drag to bypass the proposal without changing your preference. Use the handles to refine the result in Capture Tools.

For an isolated card on a uniform background, start just outside the card. The first horizontal margin sets the opposite horizontal margin, and the first vertical margin sets the opposite vertical margin. The two distances can differ. The preview reports both in physical pixels.

| Proposed cut in gaps of 24 and 40 px | Export at the original resolution |
| :---: | :---: |
| ![Preview with two 12 px margins](screenshots/margin.png) | ![The exported card with equal margins and no overlays](screenshots/margin-output.png) |

![Manual cut when only 8 pixels are available for a 12 pixel margin](screenshots/short-gap.png)

### Frame several items

When framing a group on a plain background, leave space around the visible items. The outermost icons, labels and selection highlights determine the bounds even when the last row is incomplete. Starting at the upper left mirrors the left padding onto the right and the top padding onto the bottom. Each axis is checked independently. Hold **⌥** to keep the exact rectangle you drew.

The shaded bands show the space that will surround the group. When **E** appears, press it during the drag to give all four sides the same padding. The suggestion rounds the smaller starting margin to the nearest 4 pt step, with a minimum of 4 pt. For example, 25 px horizontally and 39 px vertically suggest 24 px on a 2× display. Press **E** again to restore the original pair. The next drag starts with independent margins.

| Start with two pairs of margins | Press E to match all four sides |
| :---: | :---: |
| ![The widest label and the pale edge of the last document define the group](screenshots/group-margin.png) | ![The four bands now measure 24 px each](screenshots/group-uniform.png) |

[Inspect the exported PNG with 24 px around the group](screenshots/group-output.png).

## Copy values and capture measurements

- Under **Screen Ruler → Units and clipboard**, choose pixels, points, rounded points or both. Optionally include the aspect ratio. Copy the label, dimensions, ordered values, CSS or Sass. A 25 × 40 px region at 2× yields CSS dimensions of 12.5 × 20 logical pixels. Select **px** for physical values. Code always uses decimal points.
- Under **Appearance**, choose two measurement colors and a separate guide color. With automatic contrast off, press **K** to switch measurement colors. Enable automatic contrast to choose the more legible of the pair for each background.
- Use **⌘Z** or **Delete** to undo and **⇧Delete** to clear. **⌘S** starts a screenshot with the measurements. Drag a crop or press **Return** for the full display. **Esc** returns to measuring. The editor receives a native-resolution image with the measurements baked in. Cursor, hints and temporary readings stay out of the image.

![Crop preview for a measured screenshot, with the area outside the box shaded](screenshots/ruler-capture.png)

To send a layout correction, hold a gap, press **⌘S** and crop the area. In the [editor](EDITOR.md), label it with the observed and desired values, such as **18 → 12 pt**. The measurement is now part of the image. [Composition grids](EDITOR.md#composition-grids) remain temporary.

---

[All guides](README.md) · [Capture a long message →](SCROLLING.md)
