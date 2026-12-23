# Troubleshooting

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Permissions](SETUP.md#permissions-and-optional-tools)

## Start here

Open the viewfinder menu and select **Preferences…**. Check the version and confirm that you are running the copy you just built. Before restarting, save any edits you need and finish active recordings. History is session-only.

| Symptom | What to check |
| --- | --- |
| No main window or Dock icon after launch | Recorte starts in the menu bar. Open an editor, settings or another working window to see it in the Dock. Right-click the Dock icon to restore a specific window. |
| A global shortcut does nothing | Try the menu command. Look for conflicts or app exceptions in [Shortcuts](SETTINGS.md#shortcuts). Close an unfinished selection or scrolling review. |
| A capture stops at a permission prompt | Follow the [permission guide](SETUP.md#permissions-and-optional-tools), confirm access in macOS and start a new capture. Recorte cancels the initial action. A warning triangle in the menu bar lets you reopen the guide. |
| Recorte does not appear in the screen recording list | Use **Settings → Capture** to request access. If needed, [add the running app by path](SETUP.md#if-recorte-is-missing-from-the-list). |
| Recorte asks again after reopening | Open the same **Recorte.app** and choose **Capture Area**. Recorte checks access again before it opens the selector. |
| Capture is empty or another app is missing | Check screen recording access for this app copy. Reopen Recorte. Test **Capture Area** on a small region. [Permission guide](SETUP.md#permissions-and-optional-tools). |
| The app still looks like the previous build | Building replaces files on disk. Quit the running copy, then open the app in the repository root. Check for another copy in Applications. |
| The UI uses another language | Change the per-app language and relaunch. Browser language is independent. [Language setup](SETUP.md#choose-a-language). |

## Selection and measurements

| Symptom | What to check |
| --- | --- |
| The magnifier is missing | It starts off. Enable **Capture → Magnify while selecting** and confirm screen access. |
| The selected edge jumps to a neighbor | Hold **Option** for this drag. Try **G** to disable snap, or reduce the ruler tolerance to reveal subtler edges. |
| The second margin will not snap | Check available space. If the opposite gap has 8 px and the first margin needs 12 px, the second edge remains manual. |
| A text measurement changes with pointer height | Enable **Use straight letter bounds** under **Screen Ruler**. |
| A measurement is twice the expected size | Compare px and pt. A 2× display has two physical pixels per point on each axis. Check the [clipboard format](RULER.md#copy-values-and-capture-measurements). |
| The ruler is visible but the app below receives clicks | Resume from the menu or press **⌃⌥M**. Background mode keeps marks visible while passing through input. |
| The saved PNG contains guides | Held ruler measurements are part of a measured capture. Clear them with **⇧Delete** or take a regular screenshot. Composition grids are temporary. |

![An 8 pixel gap cannot accommodate a requested 12 pixel margin](screenshots/short-gap.png)

## Scrolling capture

- **Scroll back slightly to align the image.** Auto tries two small corrections after a jump. If the warning remains, scroll back slowly until the pixel count increases. Choose **Slow** before restarting **Auto**.
- **Fixed footer.** Start above the toolbar so the page receives scroll events. Recorte can exclude a stationary bottom bar even if a small control changes. If it expands or covers text permanently, collapse it before starting.
- **No new rows.** Scroll back to recognizable content and continue in smaller overlapping steps. Hold the window, zoom and viewport width steady. Keep floating controls out of the selection.
- **Could not prepare scrolling capture.** Wait for the display to be available and select the area again. Recorte stops if it cannot identify the selected display or exclude its controls.
- **Click to scroll.** Click inside the highlighted scrollable panel. If the permission guide opens, grant access and repeat the selection. Dragging starts a manual capture.
- **No movement. Scroll manually.** Recorte did not detect any new rows. Check that the panel can scroll farther down. Move floating controls away from the panel and try **Auto** again with the center of the selection over the scrolling content. You can keep the current capture and scroll manually.
- **Auto stops.** If Accessibility is missing, continue manually. After capture, open **Accessibility** in the Recorte menu. Keep the intended panel under the center of the selection. A window change pauses automatic scrolling. If no rows were added, scroll by hand. After confirmed movement, [Auto](SCROLLING.md#direction-and-automatic-scrolling) finishes at the end of the page.
- **A line repeats or disappears.** Use **Show joins → 1:1**. Apply **+** to skip a duplicate or **−** to restore overlap. [Recapture the join](SCROLLING.md#repair-a-join-during-capture) if necessary.
- **The outline covers the whole thread.** Try **↓** or **⇧Tab**. If the app exposes no smaller target, [frame the body manually](SCROLLING.md#capture-one-long-message). Keep fixed controls outside the rectangle.
- **No outline appears.** Check **G**, release **Option** and pause over text or a high-contrast edge. **S** needs at least 60 × 100 pt. For small areas, select a parent or draw a larger rectangle in **Scrolling Capture**.

## Images and privacy

| Symptom | What to check |
| --- | --- |
| A preview disappears after a drag | Turn off **Dismiss after drop** or hold **Option** for one successful drop. Restore the latest capture with **⌃⌥L** if history retained it. |
| The previews disappeared | After an upward swipe, choose **Previews & Pins → Restore previews**. After a downward swipe, click the tab at the bottom edge. If only older cards are missing, dismiss or pin a visible one to make space. |
| The thumbnail dismisses when dragged | Start between buttons and drag right to share. Dragging left dismisses one card. Use a pin to move an image around the desktop. |
| Save options are disabled | Choose a folder in General. **Save before closing** also needs a timeout. Check that the destination is writable. |
| The output format is unexpected | Auto-save and Previews follow [Capture → Files](SETTINGS.md#capture-and-files). The editor saves PNG by default. Use **More** for JPEG, TIFF or PDF. |
| Text or a name is missed | Capture at original resolution. Inspect OCR for line breaks and unusual characters. Add an **Always mask** rule or draw a manual mask. |
| A private value is still visible in a chat preview | Stop before sending. Check the masks in Properties and share from that editor. Only coverage applied on the thumbnail itself changes what that thumbnail transfers. |
| Copy or export waits for a decision | Resolve pending repeated matches in [mask review](PRIVACY.md#mask-in-the-editor). |

## Video and MCP

| Symptom | What to check |
| --- | --- |
| A recording has no visible frame | A whole display stays clear. Draw a smaller region and confirm that only the exterior dims. Verify the running version. |
| A window moves outside its recording area | Use **Space** and select a window on macOS 15+. Dragged rectangles and macOS 14 captures remain fixed. |
| A recording is silent | Check the microphone and computer audio controls before recording. Check **Mute** in Video Editor. GIFs are always silent. |
| The screen movie has no camera in it | When recording with **Video Editor**, open the [project](VIDEO.md#camera-overlay) to see the camera. Export an MP4 to share the combined result. |
| A movie project fails to reopen | Keep every source movie beside the project with its original filename, including `Camera.mov` for a separate camera. Opening a movie directly starts a new edit. |
| Export or GIF capture is unavailable | Verify the [FFmpeg executable](SETUP.md#permissions-and-optional-tools), output folder and free space. Preserve any recovery file reported by the app. |
| An MCP client cannot find Recorte | Copy the launch path again after moving the app. [List the server tools](DEVELOPMENT.md#check-the-mcp-server) and reload the client. |
| A token fails or an image is missing | The token expires after ten minutes and can be used once. Create a new one or [paste a PNG](AI.md#send-an-image). Confirm the client accepts image results. |

When reporting a problem, include the version, macOS release, display scale, command, steps and expected result. Reproduce it with synthetic data. Remove private filenames, account details and live tokens.

---

[All guides](README.md) · [Setup and permissions →](SETUP.md)
