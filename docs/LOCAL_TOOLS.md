# Local tools

[User guide](README.md) · [Editor](EDITOR.md) · [Video](VIDEO.md) · [Privacy](PRIVACY.md)

These tools work without a model, a chat client or an account. The optional link starts a server on your Mac only after you confirm sharing. Existing automatic privacy scans and Collection settings are independent.

## Save an editable image

Choose **More (…) → Save image project…** in Screenshot Editor. Reopen the `.recorteimage` file from **Screenshot Editor → Open...** or Finder. You can still change a label, move an arrow, resize an inserted image or change the background. The project embeds the original pixels, wallpaper, marks and mask coverage. Scroll joins are flattened and undo history starts fresh.

**Keep the project private.** Anyone with it can remove masks and recover the underlying content. For delivery, use **Copy edit** or export the reviewed PNG.

## Inspect or change pixels

Press **C** for [Copy, Move and Erase](EDITOR.md#copy-move-or-erase-an-area) directly on the canvas. For exact coordinates, open **More → Pixel tools…**. Drag a rectangle or type X, Y, Width and Height in pixels. The origin is the upper left of the image. The working image includes visible annotations and masks and excludes the decorative frame.

![Design Inspector with a selection around a sample folder label, pixel coordinates, dimensions, color and contrast](screenshots/pixel-tools.png)

- **Design Inspector** measures the box in pixels and points. The second line gives its distances to the left, top, right and bottom edges. Hover to sample sRGB, HEX and HSL. Contrast compares the sample with the upper-left pixel of the selection. Use opaque pixels away from anti-aliased edges. **Copy** keeps the last sample.
- **Copy CSS ≈** estimates the geometry and appearance of one control inside a plain margin. It uses edge colors, center lines and remaining ink to estimate padding, borders, corner radius, vertical gradients, shadows and centered text. Check the result against the image. A photograph, textured surface or tightly cropped selection can give misleading values.
- **Copy area** turns the exact rectangle into a selected image object. Move or resize it on the canvas and set its effect in Properties.
- **Simplify** groups strokes into schematic bands. Try a few lines of dark text on a light background. It works best on a uniform field with whitespace between rows.

Zoom in to check the original position. The editor combines the repair with the underlying pixels before magnifying them. On patterned backgrounds, inspect the result and retry with a different selection if necessary.

![The same label moved, erased, copied and filtered on a solid background](screenshots/copy-area-results.png)

Use **Reset** to select the entire image or **Esc** to cancel. After applying a change, use **⌘Z** to restore the previous layers. Use **Black Out** for secrets. The patches are editable objects and can be moved away.

[See the compact panel](screenshots/pixel-tools-compact.png). For a presentation, press **S** in the editor and drag a **Spotlight** rectangle to dim the surrounding pixels.

## Compare two exports

Choose **More → Visual Diff…** and select an image with the same pixel dimensions as the current output, including its frame. Recorte counts exact differences in 8-bit premultiplied sRGB, including alpha. Changed pixels appear pink on a darkened copy in another editor. Identical images give a count of zero. Align the images before comparing them. A one-pixel offset or JPEG compression can generate many differences.

## Process several files

Choose **Screenshot Editor → Batch editor…** in the menu bar. Select source images and adjust the maximum content width, background, padding and corner radius. The width cap preserves aspect ratio and never enlarges the image. Padding adds pixels on both sides. **Original size** preserves the content dimensions. Export to a parent folder. The numbered PNGs appear in a new directory when all inputs succeed. Original files are left untouched.

![Batch editor with two files, a width cap, an indigo background and padding and radius sliders](screenshots/batch-editor.png)

## Keep a region in view

Choose **More Capture Options → Live Pin**, then select a rectangle on one display. Move or resize the floating window. The pin refreshes several times per second while visible. **Pause** freezes the latest frame. **Resume** requests a fresh one. Minimize to pause or close to stop. The pin follows screen coordinates, so switching apps or moving the underlying window changes what you see. Screen Recording access is required.

Only one monitor can run at a time. Close it before switching between Live Pin and Capture workflow.

![Live Pin showing a sample account card and the pause control](screenshots/live-pin.png)

## Document a procedure

Choose **More Capture Options → Capture workflow**. Select the smallest region that contains the task. Wait for the first preview, then click through the procedure. Each detected left click inside the area keeps the most recent sampled frame and the click position. No keys are recorded. A fast click or a rapidly changing screen may be missed. Monitor windows are excluded.

![Paused workflow with a ring around the workspace icon, an editable step caption, delete, resume and export controls](screenshots/workflow-review.png)

1. Pause and use the stepper to review each frame. Replace the default coordinates with an instruction. Delete mistakes or resume to add more steps.
2. Check all content before saving. Workflow frames do not pass through automatic redaction. Recording pauses at 50 frames or about 256 MB. Delete a step to continue or start another procedure.
3. Choose **Export…** to write a Markdown guide with numbered PNGs and a ring at each click. Keep the directory together. Closing discards the in-memory steps.

## Report a bug

Choose **More → Bug report…**. Edit the application name if needed, add reproduction steps and describe expected and actual results. Review the included macOS and Recorte versions. Export writes a new directory with a Markdown report and the rendered screenshot. No ticket is submitted.

## Share for five minutes

Review the final image. Choose **More → Expiring link…** only on a trusted network. Confirm the prompt and allow local network access if requested. Copy the address to share the rendered PNG. Recorte uses the first available private IPv4 address on an Ethernet or Wi-Fi interface and accepts peers on the same subnet. Firewall and network isolation settings can prevent access.

The address is a bearer link over **unencrypted HTTP**. Anyone on that subnet with the link can fetch the PNG until the five-minute deadline. Avoid sensitive images. Choose **Revoke**, close the link window or quit Recorte to stop serving it earlier. Expiration cannot remove downloaded copies.
