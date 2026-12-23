# Edit a screenshot

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

In the menu bar, choose **Screenshot Editor → Open…** or **Screenshot Editor → Open from Clipboard**. You can also double-click a preview or select a [history item](QUICK_ACCESS.md#pins-and-history). Opening multiple image files together stacks them vertically in one image. To add to an open document, use **Insert** in the toolbar.

![The editor with the tool rail, arrow properties and output controls](screenshots/image-editor.png)

Choose a tool on the left. The **Properties** inspector on the right adapts to your selection. Click an active grouped tool again or right-click it for variants. The sidebar button at the bottom left hides or restores the inspector.

For an original vertical scrolling preview, use [**Adjust joins**](SCROLLING.md#adjust-joins-in-the-editor) in **Properties** before you annotate. You can trim both ends and correct an overlap without switching windows.

In shorter windows the tool rail tightens its spacing while keeping the same order. A chevron at either edge of the rail, **Properties**, **Objects** or the background panel means there is more to see in that direction. Click it to move one page or scroll with your mouse or trackpad.

![A compact editor showing the entire tool rail and a chevron for additional arrow properties](screenshots/editor-compact.png)

| Objects | Compare |
| :---: | :---: |
| ![Selecting an arrow from a list with a mask, a text label and the original image](screenshots/layers.png) | ![Annotations hidden while the black mask still covers the review count](screenshots/compare.png) |

Open **Objects** to select a mark hidden behind another one. The list stays open as you switch between objects. Return to **Properties** to edit the selected object. Click **Remove annotation** to delete the selection. The locked original stays in place. **Compare** beside the zoom controls hides annotations and guides while keeping masks visible. Click it again to resume editing. Export and copy still include the edits.

## Copy, move or erase an area

Press **C** or click the two overlapping rectangles below the pointer. Choose an action in **Properties** before dragging a box on the screenshot. Hold **Shift** for a square. Press **Esc** during the drag to cancel.

| Tool rail and Properties | Result |
| :---: | :---: |
| ![Copy area selected below the pointer with the Pixelate effect and an 8 px block size](screenshots/copy-area-controls.png) | ![The same folder label moved, erased, duplicated, pixelated and blurred](screenshots/copy-area-results.png) |

- **Copy** leaves the source in place. Drag the selected copy over another part of the screenshot. For example, copy a clean strip of background and place it over a label. Use the corner handles to resize or the arrow keys to nudge it.
- **Move** trims empty margins around a detail and covers its old position. Leave a little plain background around the detail. Drag the selected object to its new position.
- **Erase** covers the selection using colors from just outside the rectangle. Avoid selecting the entire image. Check the edges, especially over textured backgrounds.

For Copy and Move, pick **Pixelate**, **Blur** or **Simplify** before drawing or after selecting the copy. Adjust block size or blur radius in source pixels. Switching effects starts from the original copy. Choose **None** to restore it. The copy includes visible annotations and existing masks. Effects and background patches remain editable in a private project. Use **Privacy → Black Out** for sensitive data.

**⌘C** still copies the finished PNG. Use [More → Pixel tools…](LOCAL_TOOLS.md#inspect-or-change-pixels) for exact coordinates, Design Inspector and Simplify. [Visual Diff](LOCAL_TOOLS.md#compare-two-exports) compares finished images. The menu bar also offers [batch editing](LOCAL_TOOLS.md#process-several-files).

## Snap objects into place

Drag a shape near the edge or center of the screenshot or another object. Pink guides show where it will land. Lines and arrows also expose their endpoints. A guide catches within 6 screen points and releases beyond 9, so zooming in gives you finer control. Alignment guides stay out of exports.

Press **G** or switch **Snap objects** off in the inspector to disable alignment. Hold **Option** for a single free drag. **Shift** takes precedence when constraining a shape or direction. Masks have their own [snap controls](PRIVACY.md#mask-in-the-editor).

## Draw and change shapes

Click **Shapes** in the left toolbar and choose rectangle (**R**) or ellipse (**O**). Hold **Shift** for a square or circle. **F** starts a solid rectangle. Choose an outline, solid color, pixelation or blur independently of geometry. Filter strength is measured in source pixels.

Press **V**, select the object and change its geometry or fill in **Properties**. Its bounds, color and outline thickness stay with it. A slider drag makes one undo step.

Blur and pixelation sample the screenshot and any images placed beneath the shape. Moving an inserted image refreshes the effect. For sensitive data, use **Black Out**. If a blur or pixelation mask moves beyond its stored pixels, the uncovered part of the mask turns black.

![Shape and fill controls](screenshots/editor-shapes.png)

| Pixelate | Blur |
| :---: | :---: |
| ![An elliptical pixelated region](screenshots/shape-pixelate.png) | ![A blurred rectangle](screenshots/shape-blur.png) |

## Combine screenshots

Choose **Insert → Capture Area** to hide the editor temporarily and select a new area. Escape restores the open document. Choose **Insert → Image from File…** to import a file. You can also drop an image from Finder or an overlay onto the canvas. If an attachment exceeds the canvas limit, the preview stays available and the document keeps its undo history.

![Placing another capture](screenshots/place-screenshot.png)

The image arrives selected. Both menu actions place it below the original by default. Drop in the middle to overlay it at the pointer. Recorte keeps its natural size when it fits. With snapping on, a blue strip near an edge attaches the image to that side. Hold **Option** to bypass the strip. The five buttons in **Properties** also let you center or attach the selection later.

- Drag the image to move it. Drag a corner to resize proportionally with the opposite corner fixed. **Original size** restores its size in screen points.
- **Auto-expand canvas** starts on by default. Change the default for new documents in **Settings → Screenshot Editor**. Drag beyond an edge to preview the new bounds. On release the canvas grows around the composition. Moving an image back or removing it sheds unused space while keeping the original and other objects in view. Turn this off to keep the current dimensions.
- Use the background swatches to fill gaps or keep transparency. Press **B** for wallpaper, alignment, padding, rounded corners and shadows. Selection handles and guides stay out of the PNG.
- Press **V** to reselect an image. Each drag takes one **⌘Z** to undo, including changes to the canvas dimensions.

Pinch on the canvas to zoom around the pointer. The information button on a retained original opens its [collection details](QUICK_ACCESS.md#read-capture-details). The optional OCR and URL describe the original, including any text you later covered. The export renderer does not embed the search index.

## Opening size and zoom

At 100%, the editor displays each capture at its original size in screen points. A Retina capture of 520 × 266 pt contains 1040 × 532 px. Opening the thumbnail or the history entry preserves both dimensions. Copying, dragging or saving the edited PNG keeps the same pixel density. The receiving app controls how large the image appears.

The initial window uses at most two thirds of the usable width and height of the display under the pointer. The title bar, inspector and tools count toward that limit. Larger images fit automatically. You can resize the window or select a zoom level at any time.

| Smaller Retina capture | Larger Retina capture |
| :---: | :---: |
| ![A 1040 by 532 pixel Retina capture fits at 57 percent on a small display](screenshots/editor-original-size.png) | ![A 1680 by 960 pixel capture fits at 35 percent on this display](screenshots/editor-fit.png) |

## Tools

| Tool | Key | How to use it |
| --- | --- | --- |
| Select | **V** | Click a mark, then drag it. Nudge with arrows, hold Shift for ten steps, press Delete to remove or Esc to deselect. |
| [Shapes](#draw-and-change-shapes) | **R** / **O** / **F** | Draw a rectangle, ellipse or filled rectangle. Hold Shift for a square or circle. |
| Line | **L** | Drag between endpoints. Shift constrains the angle to 45° increments. |
| Arrow | **A** | Drag from the tail to the target. [Edit the endpoints and bend](#draw-and-edit-arrows). |
| Text | **T** | Click and type. Choose Standard, Boxed or Monospaced Text. Double-click a text annotation with Select to edit it. |
| Counter | **N** | Click each step in sequence. The next number follows the highest remaining counter. |
| Draw | **P** | Drag a freehand stroke. Enable **Smooth drawing** in [Settings](SETTINGS.md#screenshot-editor). |
| Highlight / Spotlight | **H** / **S** | Tint a rectangle or dim the surrounding image to direct attention. |
| Text highlighter | **M** | [Mark a word or phrase](#highlight-text) while preserving readable text. |
| Black Out / Pixelate / Blur | **D** / **X** / **U** | [Cover text and objects](PRIVACY.md#mask-in-the-editor). Review the result before sharing. |
| Crop & Resize | **K** | Drag a crop. Hold Shift for a square. Use **More → Resize…** for an exact pixel width. |
| Insert | Toolbar menu | Capture an area or choose an image file. Move or resize the selected image on the canvas. |
| Add background | **B** | Open or close the canvas appearance panel. |

| Annotations | Spotlight |
| :---: | :---: |
| ![A sample menu with an arrow, circle, line, numbered counter and rectangular highlights](screenshots/annotated.png) | ![Spotlight dims the area outside a chosen rectangle](screenshots/effects.png) |

Use **⌘Z** to undo and **⇧⌘Z** to redo annotation changes. **⌘+** and **⌘−** change preview magnification. **⌘0** fits the canvas to the window. Zooming leaves the saved dimensions unchanged.

## Draw and edit arrows

Press **A** and choose **Uniform** for a constant width, **Tapered** for a shaft that widens toward the tip, or **Open head** for two angled strokes at the tip. Turn on **Double Arrow** to add a second head to any style. Adjust **Curvature** above or below zero to bend any arrow in either direction. Drag to draw, or hold **Shift** to constrain the direction in 45° steps.

Click the shaft with **A** or **V** active. Drag a blue end to resize, the pink handle to bend the arrow, or the shaft to move the whole arrow. The curve follows the pink handle. Moving an endpoint preserves its offset from the midpoint.

Use **Properties** to change color, thickness or style on the selected arrow. **Reverse direction** swaps the ends of a single-headed arrow. Changing the style keeps the bend and number of heads. The handles stay out of the exported image.

| Editing a double arrow | Exported image |
| --- | --- |
| ![Blue endpoints and a pink bend handle](screenshots/arrow-handles.png) | ![Three profiles and a curved double arrow exported from the editor](screenshots/arrow-styles.png) |

## Highlight text

Press **M** for the text highlighter. When local recognition finishes, click a word or drag across a phrase. The marker follows the text in either direction and can span multiple lines. Use the mode menu in **Properties** to choose **Snap to text**, **Straight line** or **Freehand**. Hold **Shift** before drawing to force a horizontal line, or **Option** for a freehand stroke. When there is no text under the pointer, the marker draws freely.

![Two phrases highlighted with Snap to text on a sample document](screenshots/highlighter.png)

The marker starts yellow and remembers its own color and thickness for this window. It keeps dark letters readable on light pages and light letters readable on dark pages. A highlight leaves the content visible. To conceal sensitive information, select **Privacy** in the left toolbar and choose **Black Out**.

## Crop, resize and transform

A crop opens a new image from the marked source without the decorative background. Check that you are editing the intended copy. **More → Rotate 90°**, **Flip** and **Resize…** also open new rendered images. Resize preserves proportions and accepts widths of 1–16,000 px up to 65 million output pixels.

## Style the background

Press **B**. Try **Presentation**, **Minimal** or **Transparent** in **Presets…**, choose a gradient, select a plain color or use **+** to load a wallpaper. Wallpapers scale to cover the frame. Adjust padding, shadow, corner radius and alignment. **None** clears the decoration. Check the exported size after adding padding.

| Edit the frame | Inspect the rendered result |
| :---: | :---: |
| ![Background settings with gradients, padding, shadow, corners and alignment](screenshots/editor.png) | ![Exported dashboard with an arrow, gradient and rounded corners](screenshots/activity.png) |

## Composition grids

Open the grid menu beside the editor zoom control or right-click in Screen Ruler. Press **⇧G** to cycle through thirds, the golden ratio, a golden spiral, center lines, square cells, diagonals and off. The overlays start off in each new window. The golden grid uses 38.2% and 61.8% of each dimension. The spiral keeps its proportions in both portrait and landscape.

In the editor the grid follows the canvas, including background padding, or the active crop when using **K**. In Screen Ruler it follows the display or the box being measured or captured. Composition guides never change the snap target or the exported pixels. Distances and guides deliberately placed with the ruler still appear in measured captures.

| Editor | Ruler |
| :---: | :---: |
| ![Golden spiral aligned to the padded canvas](screenshots/grid-spiral.png) | ![Golden divisions follow the measured crop](screenshots/ruler-golden-crop.png) |

| Thirds | Golden ratio |
| :---: | :---: |
| ![Even thirds across the canvas](screenshots/grid-thirds.png) | ![Golden divisions across the canvas](screenshots/grid-golden.png) |
| **Center** | **Squares** |
| ![Horizontal and vertical center lines](screenshots/grid-center.png) | ![Regular square cells](screenshots/grid-squares.png) |

[View the diagonal guides](screenshots/grid-diagonals.png) or [measure a crop in Screen Ruler](RULER.md).

## Export an image

| Action | Result |
| --- | --- |
| **⌘C** or **⇧⌘C** with the canvas focused | Copy a flattened PNG. While typing in a text field, finish the edit first. |
| **Export** or **⌘S** | Write a PNG to a location you choose. The editor closes after a successful save. |
| **More → Export JPEG…, Export TIFF… or Export PDF…** | Save another format. JPEG uses the quality preference. PDF contains the rendered image. |
| **Drag PNG** | Drag the rendered PNG into another app. The hand stays beside Compare while you edit masks. |
| **Share**, **Keep on Screen** or **Floating preview** | Pass the current rendering to the macOS share picker, a floating pin or a new thumbnail. |
| **More → Capture Text** | Run [OCR](CAPTURE.md#text-and-codes) on the edited image. |
| Crossed-out eye in the left toolbar | Draw masks or choose **Find sensitive data** in [Privacy](PRIVACY.md). |
| Paper plane | Open [Send to AI](AI.md) on the current rendering. |

The saved PNG contains the visible edits. Choose [More → Save image project…](LOCAL_TOOLS.md#save-an-editable-image) to preserve the original and editable layers. Review masks before using [Bug report…](LOCAL_TOOLS.md#report-a-bug) or [Expiring link…](LOCAL_TOOLS.md#share-for-five-minutes).

---

[All guides](README.md) · [Review sensitive content →](PRIVACY.md)
