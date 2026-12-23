# Record the screen and edit video

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

## Choose a target

Press **⌃⌥R** or select **Record Screen**. For a region already framed in Capture Tools, press **R** there.

| Target | How to select it | During recording |
| --- | --- | --- |
| Region | Drag a box. Move it, resize it or enter dimensions in points and click the **Apply** checkmark. Each side must fit the display and be at least 4 pt. | The rectangle stays fixed as content passes through it. |
| Window | Press **Space**, point to the window and click. Press Space again to leave window picking. | macOS 15+ isolates the selected window. macOS 14 records the fixed screen rectangle. |
| Display | Press **F** or click the viewfinder beside the dimensions. | The full display remains clear. |

![Dark recording panel with a blue Video card, shortcut badges and separate source and pointer controls](screenshots/recording.png)

The selector stays offscreen during the initial screen read. If screen access is missing, follow the [screen recording guide](SETUP.md#permissions-and-optional-tools) and start again. Camera and microphone requests keep the current selection. **Esc** or the **×** button cancels the selector.

Moving or resizing a window selection manually turns it into a region. If you edit a window’s dimensions and click a recording card, Recorte first shows the new area for review. Check for other visible windows, then click again to start. In **Settings → Video Editor**, enable **Remember recording area** to reuse the last valid rectangle. Drag outside to draw a new one. A region supplied by Capture Tools takes priority.

## Choose inputs

- **Camera overlay** starts off. Click the camera or press **C** to see a live circular preview with a soft shadow. The camera has no white outline during recording, in Video Editor or in the exported movie. Click again to switch it off. Recorte prefers the front camera and falls back to the default camera. GIFs and window selections skip the camera.
- The circle lets clicks through. It moves to another corner to avoid the pointer and, with Accessibility access, a focused field. In **Video Editor**, the initial camera position is the last selected corner. The preview disappears during separate recording on macOS 14 so the screen stays clean.
- **Microphone** adds narration. Choose **Allow** for each missing input. After approval Recorte returns to the same rectangle and controls. Closing the hub leaves unavailable inputs off. Choose a recording card when ready.
- **Record computer audio** captures system audio on macOS 15+. Both audio inputs start off. GIF recording ignores both and requests no microphone access.
- **Show pointer** controls cursor visibility on macOS 15+. **Show mouse clicks** adds visible click indicators to the recording. It starts on and is independent of editable zooms.
- **Self-Timer** shows the start delay beside the dimensions. Click the blue seconds button or press **T** to switch it off for this take. The timer then reads **Off**. Click it again to restore the delay. Use the sliders under **Options** to pick 3, 5 or 10 seconds. A shared timer set before selection supplies the initial delay.
- **Stop after** starts at **Stop manually**. The sliders let you set a limit for just this recording. Choose a recurring limit in **Settings → Video Editor**.

## Start and stop

Click a card to start. The blue card carries the **↩** badge. **Return** starts that card and **⇧Return** starts the other video mode for just this take. **Options → Click zooms** changes the default. While editing a dimension, Return applies the size.

| Card | Result |
| --- | --- |
| **Video** | One movie with the camera merged into the screen when enabled. The camera follows the live preview. |
| **GIF** · **⌥Return** | A silent loop converted with [FFmpeg](SETUP.md#permissions-and-optional-tools). Camera and audio stay out of the GIF. |
| **Video Editor** | Editable click zooms. With camera enabled, a project folder holds separate screen and camera movies. |

The target label identifies the area, window or full screen. The bottom row groups camera and sound on the left and pointer effects on the right. When you add a take to an existing project, the panel offers only **Insert recording**.

| Click zooms enabled by default | New take for the open project |
| :---: | :---: |
| ![Borderless circular camera preview with a five-second timer, Video with merged camera and Video Editor with editable camera](screenshots/recording-zooms.png) | ![A single Insert recording action adds a movie at the playhead](screenshots/recording-insert.png) |

![A sample window being recorded. The selected area stays bright and the surrounding desktop darkens.](screenshots/recording-desktop.png)

The example shows the selection around a sample window. Once recording starts, a floating timer replaces the selection controls. The area outside the frame dims by 50% while the app underneath remains interactive. The opening follows an isolated window. The shade stays outside the output.

| Recording | Paused |
| :---: | :---: |
| ![Timer with pause, restart and stop buttons](screenshots/recording-bar.png) | ![Timer paused at one second with resume, restart and stop buttons](screenshots/recording-paused.png) |

- **Pause** ends the current segment, including its audio. **Resume** starts a new segment. The timer and automatic stop count only recorded time.
- **Restart** asks for confirmation. Choose **Cancel** to continue the current take. After confirmation, Recorte keeps the previous segments until the new recording starts. If the restart or the final join fails, check the error for the paths of any recovered files. A partial file may be unplayable.
- If screen recording access is missing when you choose **Resume** or **Restart**, Recorte opens the permission summary and keeps the take paused with its elapsed time. You can still choose **Stop** to save it.
- **Stop** saves the recording even while paused. **Video** produces one movie. **Video Editor** with the camera enabled saves a project and both movies. If joining fails, Recorte offers the recorded parts for recovery.

The timer prefers the space just below the frame, then tries the top and sides. On macOS 15 and later it can sit inside the frame when excluded from capture. If there is no safe position, use the menu bar to stop.

Click the red stop button, click the stop icon beside the menu-bar timer or press **⌃⌥R** again. During the countdown this cancels without writing a movie. The timer starts when recording begins. Wait for saving to finish before quitting.

Recordings go to `~/Movies/Recorte` unless you choose another folder under **Video Editor**. Duplicate names receive a numeric suffix. On macOS 15+, ScreenCaptureKit writes H.264 MP4 with even pixel dimensions within the encoder limit. On macOS 14 the system recorder writes MOV. If GIF conversion fails, check the destination for a recoverable movie.

<img src="screenshots/recording-preview.png" alt="A recording in Previews with a play symbol" width="216">

When previews are enabled, the recording shrinks into a preview card after saving. Drag or copy the card to share the saved file. Hover and click the folder to reveal it in Finder. Double-click a video to edit it or a GIF to open it in its default viewer.

## Record with click zooms

Choose the **Video Editor** card to suggest zooms from left clicks inside the recording. You can also make Click zooms the default Return action in settings. It samples button transitions locally and uses up to 48 spaced clicks. Their timing is approximate. Saving the project retains click positions and times even if you remove the suggested zooms. No keystrokes are collected. **Show mouse clicks** is a separate option that draws click indicators into the movie.

## Edit the pointer

On macOS 15 or later, select an area or display, enable **Show pointer** and open **Options**. Turn on **Editable pointer · click zooms** and choose the **Video Editor** card. The option starts off. Isolated windows, inserted takes and direct GIF or video recordings use their normal pointer behavior.

The raw movie omits the cursor. Recorte samples positions inside the selection about 30 times per second and draws an arrow over the video. In **Clicks**, change its size in source pixels, hide it, smooth movement or hold the position from 0.6 seconds before the trim end. **Show mouse clicks** can still leave permanent click indicators. The original system cursor shape and its changes are not captured.

![Clicks inspector with the editable pointer enabled at 42 pixels, smoothing, freeze and a click marker](screenshots/pointer-options.png)

Save the project before closing to retain the trajectory. The project includes positions and times even when the arrow is hidden. The raw recording shared from its preview has no editable layer. Use an MP4 or GIF export to share the rendered arrow.

## Video Editor

**Export frame** pauses playback and opens an independent screenshot at the playhead. It uses the original video pixels and orientation, without the timeline, zoom overlays or output decorations. The frame enters Collection when enabled. The clipboard stays unchanged.

**Insert recording** pauses the editor, opens the recording selector and returns after you stop. Recorte inserts the new take at the playhead within the trim range, scales it to fit the original dimensions and shifts later clicks and zooms. A zoom that spans the cut extends across the take. Use Undo or Redo to switch between the earlier and combined sources.

The original, the new take and a rendered combined MOV remain separate on disk. The combined file lives beside the new recording. Keep that file beside a project saved after insertion. Undo changes the active source and leaves those files intact.

Choose **Video Editor…** in the menu bar to open a MOV, MP4, M4V or `.recortevideo` project. New recordings open in the editor by default. **General** also offers copying the saved file and revealing it in Finder. Recordings with click zooms always open in the editor.

![Video Editor with a camera preview, three position keyframes and controls for interpolation, mask, size and shadow](screenshots/video-editor.png)

The editor stays in dark mode independently of the macOS appearance. The controls use the system accent color. Use the left rail to choose a task and the inspector on the right to adjust its settings.

1. **Trim.** Drag either handle on the video track, or set the start and end in the Trim inspector. Click a thumbnail to seek. Use the transport buttons to jump to either end. Press **Space** to play or pause. The time beside Timeline reflects trim and speed.
2. **Add zoom.** Choose Add zoom or click an empty part of the zoom track. Drag a block to move it between its neighbors. Drag either edge to adjust its duration. Click a block to inspect its midpoint. Trimming keeps out-of-range zooms available if you later restore the clip.
3. **Adjust focus.** Drag the outlined area in the full frame. Choose Center focus to reset its position. Adjust magnification and duration, then select Smooth, Linear or Quick. Switch to Preview or play to see the result. The guides stay out of exports. Use Trim → Center zoom to magnify the whole clip.
4. **Clicks.** For recordings with click data, the bottom track shows the original events independently of zoom edits. Select a marker to jump to its time. Highlight clicks adds a yellow square to the preview and export. Change its size in source pixels. A pointer or click effect already recorded into the movie cannot be removed.
5. **Background.** Enable the background to choose its color and padding. Adjust the corner radius and shadow of the recorded frame.
6. **Playback.** Choose 0.5×, 1×, 1.5× or 2× and mute if needed. Use **⌘Z** and **⇧⌘Z** to undo and redo edits.

### Camera overlay

Open the `.recortevideo` project and select **Camera** on the left. For a combined movie, the camera is already part of the screen pixels. To record an editable camera, choose **Video Editor** in the recording panel.

1. Pause at the starting position and choose **Add keyframe**. Drag the camera in the preview or use the horizontal and vertical sliders. The first key sets the position for the entire clip until you add another.
2. Move the playhead and drag again. Recorte creates a keyframe at that time. Use the arrows, click a diamond on the video track or click a timestamp to return to a key, change its position or choose **Remove keyframe**.
3. At the starting key of each segment, choose **Hold** to jump at the next key, **Linear** for constant speed or **Smooth** to ease in and out. The last position stays in place. A camera clip supports up to 64 positions.
4. Adjust **Size**, **Mask rounding** and **Shadow** for the entire camera clip. Rounding goes from a square at 0% to a circle at 100%. Save the project to keep the edits or export an MP4 or GIF to render them.

To add a camera to an existing movie, move the playhead to the first frame where it should appear. Open the person menu beside **Insert recording**.

- **Add video overlay…** opens a MOV, MP4 or M4V.
- **Record camera…** shows a live preview. Choose **Start**, then **Stop** to add the take. **Cancel** discards it.
- Select a corner or **Remove**. Adding another clip replaces the current one. Undo restores it. The silent circle plays until the clip or trim ends. The original movie supplies audio. Screen zooms leave the circle in place.

With the camera on, **Video Editor** saves a folder containing `Screen.mp4` (or `Screen.mov`), `Camera.mov` and a `.recortevideo` project. Open the project to edit the overlay. Pause and resume keep both videos aligned. The microphone and computer audio stay with the screen. Moving the camera or removing it leaves both source movies intact. **Video** and **Insert recording** merge the camera into the screen instead.

The project contains the **full camera frame**, including content outside the circle. Share an exported MP4 or GIF to show only the visible crop. Copying the original screen movie shares just the screen. **Export frame** also extracts the screen source.

## Save a project or export

| Choose | What you get | Options |
| --- | --- | --- |
| **Save project…** (**⌘S**) | A `.recortevideo` editing project beside the original movie | Reopen with **Video Editor…**. Keep the project and all its source movies together with their original names. |
| **MP4**, then **Export…** | A rendered movie with optional audio | Original frame rate or 24, 30 or 60 fps |
| **GIF**, then **Export…** | A silent animation | 10, 15 or 24 fps |

Choose **Output** or **Export…** to review the settings, then press **Export…** in the inspector. Choose the original width or 640, 960, 1280 or 1920 px. Width applies before padding. **Cancel** stops an active export.

Keep the full overlay file with the project. Saving copies an external clip or temporary camera take into the project folder, including areas outside the circle and any original audio. Share the rendered export to share only the visible crop. Save before closing to keep a new camera take.

A project stores edit settings, click and pointer times and positions when available, and a relative movie filename. It does not embed the footage. Export a rendered file when sharing a finished clip. [Settings → Video Editor](SETTINGS.md#video-editor) supplies defaults for new edits. Saved projects keep their settings.

---

[All guides](README.md) · [Customize Recorte →](SETTINGS.md)
