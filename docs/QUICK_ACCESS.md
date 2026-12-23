# Previews, pins and history

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

With previews enabled, each new capture shrinks into its card. Full-screen captures start at the edges of the display. Area captures and recordings start at the selected rectangle. If a capture supplies no screen coordinates, the image starts centered on the display under the pointer. For multiple displays, each capture lands in turn. Older cards slide up to make room. macOS **Reduce Motion** skips the transition. The animation below uses sample images and positions measured during a capture.

![An area shrinks into the newest card while two earlier captures stay visible](media/preview-arrival.gif)

| At rest | On hover |
| :---: | :---: |
| ![A card with just the captured dashboard](screenshots/quick-preview.png) | ![Dark action bars with Privacy, Minimize and Dismiss above the image and a blue Copy button below](screenshots/preview-controls.png) |

For [recordings](VIDEO.md#start-and-stop), drag or copy the card to share the actual video or GIF file. Double-click to open the Video Editor or the default GIF viewer. Dismissing a recording card leaves the saved file in place.

Hover over any card to bring it forward and show its controls. The blue **Copy** button sits at the end of the action row. The open hand marks the draggable part of the card. It closes as you move the card. The arrow marks controls, and macOS shows the destination cursor during a file transfer. Moving away restores the newest card to the front. With VoiceOver enabled, the controls remain available without hovering. Right-click for the full menu.

- The pencil opens the [editor](EDITOR.md). **Copy** sends the current image to the clipboard. Both remove an unpinned preview.
- **Save** uses the [file settings](SETTINGS.md#capture-and-files). **Minimize** at the top right parks the stack at the display edge.
- Open **More** for [Send to AI](AI.md), [Capture Text (OCR)](CAPTURE.md#text-and-codes), **Share…** and [Privacy review](PRIVACY.md).
- An orange shield with a detection count lets you cover matches immediately. A green check indicates opaque coverage on this card. **More → Restore original** reverses it. Earlier saves, clipboard copies and history entries keep their original pixels.

A warning triangle means the scan did not finish. Open the privacy controls and inspect the image before sharing.

![Compact preview with an incomplete scan warning and all five actions visible](screenshots/preview-warning.png)

## Card layout

| With overlap | With overlap turned off |
| :---: | :---: |
| <img src="screenshots/quick-stack.png" width="216" alt="Three cards overlapping vertically in one column"> | <img src="screenshots/quick-separated.png" width="216" alt="Three separate cards with an eight-point gap"> |

Set the width and overlap in [Previews settings](SETTINGS.md#previews). By default, cards overlap by 20% of their height, rounded down to whole points. Each image fits inside the same card without cropping. Each display has a single column. When it fills, the oldest cards wait in memory with their close timers paused. Closing or pinning a visible card brings back the most recent waiting card with a fresh timeout. Making cards smaller can reveal several at once.

**Capture Area** includes any visible part of a card, including in a frozen selection. Drag down to tuck previews before capturing the content underneath. Full-display captures still omit unpinned previews.

Sending the same capture again from Collection or **Reopen Last Capture** brings the existing card forward. This restores a tucked stack, keeps any privacy cover in place and restarts the close timer. Pinning that capture moves the same card. Separate captures remain independent, even when the screen has not changed.

## Drag a screenshot

Quick previews stack in the selected bottom corner. Start a gesture on the image between the action buttons.

| Gesture | Result |
| --- | --- |
| Drag left | Dismiss just that thumbnail. The saved file and history are unchanged. |
| Drag up | Hide the whole stack on this display without leaving a tab. Choose **Previews & Pins → Restore previews** or take another capture on this display to bring it back. |
| Drag down | Tuck the stack into a small tab flush with the bottom edge of the display, in front of the Dock. The close timer pauses. |
| Click the tab or pull it up by half its height | Restore the previews. |
| Drag right | Offer the full PNG to another app. A cancelled drop keeps the preview. |
| Double-click | Open the editor. |

The restore tab counts parked cards on this display, including those waiting for space. Pins stay separate. It uses clear Liquid Glass on macOS 26 and later when built with the macOS 26 SDK. Older systems use a translucent AppKit material. Neither style uses the captured image as a background.

The progress bar grows as you drag. Release when it fills, thickens and turns green. Larger cards need a longer pull. Dismissing a single card takes a little more travel than hiding the stack. Move back toward the start before releasing to cancel. Short pulls and ambiguous diagonals return to their starting point.

Choose **Previews & Pins → Undo Preview Dismissal** within ten seconds of a left swipe. Recorte keeps only the last such card in memory, including its privacy cover. This works with Collection disabled. Reopening the same capture from Collection during that interval also restores the covered card. Closing with **×**, copying, dropping or timing out does not create an undo entry.

A trackpad stroke can trigger one action. A trackpad swipe over an unpinned preview can also hide the stack, minimize it to a tab or dismiss one thumbnail. Swipe up over the tab to restore the stack. Pin an image to move it freely. **Dismiss after drop** defaults to on for successful drops. A rejected drop in Screenshot Editor leaves the preview in place. **Option** reverses this preference for one drop. Dragging transfers the full-resolution image, including any coverage applied on this card. To share edits or redactions, drag **Drag PNG** in the editor or the hand icon in the mask toolbar. A successful drop can leave a private temporary PNG for ten minutes to support delayed file reads.

The gestures are the same in both corners. To share, start by dragging right. Once the drag begins, move in any direction to reach the destination. If the destination expects a file, hold over the drop target until it accepts the image. Avoid starting the drag on an action button.

## Pins and history

**Keep on Screen** keeps a reference above other apps. Drag it to reposition it. Scroll over a pin to zoom, or **Option-scroll** to adjust opacity from 15% to 100%. Right-click to zoom in or out, toggle between full and half opacity, unpin or dismiss. Double-click to edit. Use **Previews & Pins → Keep on Screen…** to choose an image file directly.

![Collection cards with separate Show in Previews and Copy original buttons](screenshots/collection.png)

Press **⌃⌥H** for **Collection**. Type several words to filter as local OCR finishes. Group by date, app or website. Click the thumbnail or pencil to edit. The first button, a screen with a small card in its lower-left corner, runs **Show in Previews**. The fourth button shows two sheets. It runs **Copy original** and copies the stored capture, including any content you later masked in the editor. To copy the reviewed result, use **Copy edit** in the editor. The pin keeps a floating copy on screen. Use the information button for capture time, scale, file size, optional text and source details. The trash removes one item. **Clear history** removes the entire session after confirmation.

Collection keeps up to 20 images by default, within a 100 MB PNG budget. Older entries leave first. A single image larger than the budget is skipped. Quitting clears the collection. Saved files, open editors and previews remain independent. [Configure collection and search](SETTINGS.md#collection).

### Read capture details

Open the information button on a Collection card or in the Screenshot Editor toolbar. Choose **Recognized text** to read, select and copy text with **⌘C**. Scroll within the panel for longer passages. Choose **Back** to return to the summary. **Full browser URL** works the same way when an address is available.

| Capture details | Recognized text |
| --- | --- |
| ![Capture time, file size, scale and links to optional metadata](screenshots/capture-details.png) | ![Selectable field notes with a back arrow in the same panel](screenshots/recognized-text.png) |

These values describe the original screenshot and can include text covered by editor masks. Disabling a field in [Collection settings](SETTINGS.md#collection) removes it from the open panel and search index.

## Manage the stack

From **Previews & Pins** in the menu bar, choose **Reopen Last Capture** (**⌃⌥L**) or **Pin Latest Image** to retrieve the latest history item. **Show or Hide Pins** hides or restores pins together. **Save All Previews…** works on unpinned previews. **Dismiss All Previews** lets you dismiss the stack.

In [Previews settings](SETTINGS.md#previews), choose the corner, display, size and timeout. Hovering, pinning, hiding and minimizing pause expiry. Enable **Save before closing** if you want to keep timed-out captures. A failed write leaves the preview available. A completed automatic save prevents a second save at expiry. Hold **Option** while clicking **Save** to reverse the direct-save preference for that action.

---

[All guides](README.md) · [Open the editor →](EDITOR.md)
