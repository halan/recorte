# Capture scrolling content

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Pick a method

| Goal | Use | Boundary |
| --- | --- | --- |
| One email in a conversation, a document excerpt or part of a desktop app | **Scrolling Capture** (**⌃⌥S**) | A fixed viewport and the start and end cuts you choose |
| A panel in a browser or native app | **Scrolling Capture** (**⌃⌥S**) then click the highlighted panel | The highlighted rectangle stays fixed while the app scrolls |
| A wide board that scrolls sideways | **Scrolling Capture → Use horizontal scrolling** | An overlapping sequence moving right |

## Click a panel to scroll automatically

While **Preparing capture…** is visible, keep the area still. Recorte briefly retries if macOS is still listing the display or capture controls. Choose **Cancel** to stop before the first frame.

Press **⌃⌥S** and move the pointer inside the scrolling part of the page. If there is no outline, press **G** to enable snapping. Use **Tab** and **Shift-Tab** to change the highlighted region. When **Click to scroll** appears, click inside the panel or press **Return**. Recorte saves the first frame before sending scroll steps at that point. **Stop** switches to manual scrolling. If a page jumps too far for a reliable join, Auto can scroll back up to twice and continue in smaller steps. If neither attempt recovers the overlap, scroll back slowly by hand until the height increases. After the first movement, Auto retries when the page pauses. If more content appears during the final check, scrolling continues. Once the view stays still for about two seconds, Recorte finishes the screenshot without another click. Enable **Review on finish** to inspect it first.

![A blue outline encloses the project activity list with Click to scroll above it](screenshots/scroll-suggestion.png)

If the permission guide opens, allow the missing access and start a new capture. Automatic scrolling needs both Screen Recording and Accessibility. Recorte checks Accessibility again before each scroll step. If you turn it off, the captured frames stay available for manual scrolling. To capture without Accessibility, drag a rectangle and scroll manually. If Recorte cannot identify a target window, the manual controls stay available. The highlight marks visible bounds and cannot guarantee that a web element accepts scroll events.

## Capture one long message

Use **Scrolling Capture** in the menu bar. This works from visible pixels with manual scrolling in the app you already have open. It needs Screen Recording permission. Drag a rectangle for manual control. You can also start from **Capture Area** and press **S** on the highlighted region. A browser page uses the same screen coordinates and display scale as other apps. Recorte cannot infer the end of a web element outside the viewport.

1. Bring the first line of the message into view. Drag from the gap above that line to the other side of the text near the bottom of the visible area. Leave the sender, sidebar, toolbar and reply controls outside. Press **G** to toggle snapping or hold **⌥** for a manual selection.
2. Release to lock the viewport. For this message, enable **Review on finish** on the bar before you scroll. Scroll down in short overlapping steps. Keep the window, zoom level and width unchanged. If the counter stalls or Recorte asks for alignment, scroll back a little and continue more slowly.
3. Stop at the signature and choose **Review**. If Auto reaches the end, the same review opens. A failed final sample first asks whether to **Use part**. Accepting the partial capture still opens your chosen review.
4. Click the gap after the signature. **⌘↑** selects **Start** and **⌘↓** selects **End**. Adjust one pixel with **↑/↓** or ten with **Shift**. Press **G** to toggle **Snap to gaps**. Check the joins, then choose **Use capture** to run your [usual capture actions](SETTINGS.md#general).

**Review on finish** starts off for every new capture. Leave it off for direct delivery with **Finish**. The direction menu also lets you request **Review scrolling capture** immediately. Switching to horizontal clears the review choice. This option checks the crop and joins. For an isolated screenshot with masks, use [Review Area Before Copying](PRIVACY.md#review-area-before-copying) instead.

| Select the body | Mark the end before the reply |
| :---: | :---: |
| ![A fixed-width selection starts at the second message](screenshots/message-selection.png) | ![The signature is inside the cut and the reply is shaded](screenshots/message-review.png) |

The example starts at the **second** message in a thread. The vertical edges remain fixed. Scroll the content through that viewport. When the reply box enters view, keep it below the end cut.

## Direction and automatic scrolling

On narrow displays the actions sit below the preview and status. The blue button shows what will happen when you finish.

![Vertical scrolling bar with Review on finish checked and Review as the main action](screenshots/scroll-controls.png)

- **Manual.** Scroll down slowly. Watch the pixel count. Repeated frames add no rows. If the count stops changing, check the alignment message before continuing.
- **Auto.** Auto starts at **Slow** to keep more overlap on pages that amplify scrolling. Choose **Normal** or **Fast** from the direction menu for longer pages. Center the selection over the intended scrolling panel and click **Auto**. The pointer can stay on the controls. Recorte checks which window receives input at the locked point before each scroll step. It compares frames before advancing. Keep the floating controls and other windows clear of that point. After confirmed movement, repeated stationary samples finish the capture automatically. **Stop** returns to manual scrolling. Without Accessibility, Auto keeps your current frames and leaves manual scrolling active. Finish or cancel, then use **Accessibility** in the Recorte menu to [open the permission guide](SETUP.md#if-recorte-is-missing-from-the-list). A change of target window pauses capture. An actual permission request cancels the session, including an open review. Granting access never resumes it.
- **Horizontal.** Change direction before adding a second frame, with Auto off. Changing direction resets the initial sample. Scroll right, keeping some overlap, and choose **Finish**. Both directions wait for the last sample. If it fails, the direction stays locked. Choose **Use part** to accept the last aligned pixels or cancel to discard the capture. The start, end and join review below applies to vertical captures.

![Auto unavailable with instructions to continue manually and configure access after capture](screenshots/scroll-manual.png)

## Adjust joins in the editor

Double-click the original preview of a vertical scrolling capture. Choose **Adjust joins** in **Properties** before adding annotations. If a deleted mask left an unresolved sensitive region, review it before adjusting joins. Select a numbered line or a join in the inspector. Use **−** to restore rows, **+** to skip rows or **Reset** to undo a correction. Use **Start** and **End** for trimming. **Apply** updates the same editor. **Cancel** discards the draft. Use **⌘Z** and **⇧⌘Z** to undo or redo a change.

![Editing the second join in the screenshot editor](screenshots/editor-joins.png)

The preview and editor keep the source strips and cut positions in memory, including overlaps and trimmed rows. PNG exports, clipboard images, history, MCP results and covered previews contain only the rendered pixels. Reopening a saved PNG does not restore joins. Undo annotations before adjusting joins so a mask cannot shift off its target. Editing does not replace any earlier saved or copied image.

## Repair a join during capture

Choose **Review scrolling capture** from the direction menu if you need to resample the original window.

![The second join is selected, with a one-pixel correction and controls to reset or recapture it](screenshots/message-join.png)

1. Turn on **Show joins**, select a numbered seam and choose **1:1**. Check the last line above and the first line below. Compare repeated headers and line spacing.
2. If a line is missing pixels, use **−** to restore rows from the overlap. If it appears twice, use **+** to skip rows. **Reset** clears that join’s correction.
3. For a larger error, choose **Recapture this join**. In the original viewport, center the faulty region with recognizable content above and below. Press **Recapture**. Recorte needs a unique match on both sides. **Back** keeps the existing join.
4. Choose **Continue scrolling** to add missing content or **Use capture** to pass the trimmed PNG through your [usual capture actions](SETTINGS.md#general). **Cancel** discards the review.

[Open the entire exported message](screenshots/message-output.png) and compare the first and last lines with the review above.

## When stitching stops

The preview keeps a small overlap at each join. A large jump, a repeated paragraph, animated content or a moving overlay can prevent a reliable match. Recorte excludes a fixed bottom toolbar when overlapping frames show where the moving content ends. A small button can change while the rest of the bar stays fixed. When Recorte detects a narrow shadow above the bar, it uses clearer rows from the next frame and keeps the last visible lines as shown on screen. Start on the scrolling content above the bar. If the toolbar changes height, floats over the middle, or covers the last lines even at the end, hide it or select just the scrolling area. Recorte can only stitch rows that become visible. Manual scrolling does not inspect the page structure, sign in to mail or save raw frames.

Native capture accepts at most 500 strips and 60 million assembled pixels, with a separate 85 million pixel budget for retained rows including overlap. If you reach a limit, finish the current capture and start a second one with a recognizable overlap.

---

[All guides](README.md) · [Smart selection →](CAPTURE.md#smart-selection)
