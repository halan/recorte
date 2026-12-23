# Settings reference

[User guide](README.md) · [Shortcuts](SHORTCUTS.md) · [Troubleshooting](TROUBLESHOOTING.md)

Choose **Preferences…** from the menu bar. In a document window, press **⌘,**. Recorte remembers your last section. The examples show some customized values, such as JPEG and CSS output.

[General](#general) · [Shortcuts](#shortcuts) · [Capture](#capture-and-files) · [Ruler](#screen-ruler) · [Previews](#previews) · [Editor](#screenshot-editor) · [Video](#video-editor) · [Privacy](#privacy) · [AI](#ai-and-mcp) · [Collection](#collection)

## General

![After-capture controls with separate columns for screenshots and recordings](screenshots/settings-general.png)

| Setting | Behavior |
| --- | --- |
| Open Recorte at login | Starts the installed copy in the menu bar when you sign in. Approve it in Login Items if prompted. Turn it off before moving the app. |
| Show floating preview | On by default. Turning it off routes standard screenshots to the editor. This is the same switch as **Previews → Show after capture**. |
| Copy automatically | Separate switches for screenshots and recordings. Copies the original screenshot or the saved recording file. Both start off. |
| Automatically save | Choose a folder under **Files** to enable it. Standard screenshot captures use the format in **Capture → Files**. |
| Open in the editor | With previews on, this also opens a working window. With previews off, the editor is the destination. |
| Video Editor | Opens new videos for editing by default. Click zooms keep this on to preserve click zooms. |
| Show in Finder | Reveals the completed recording. When the editor will not open, Recorte reveals the file automatically. |


A dedicated [capture action](CAPTURE.md#choose-a-destination) takes priority over standard delivery. Automatic copies may contain sensitive data before you have reviewed them. Disable automatic copy and save when you need to inspect each image first.

## Shortcuts

| Commands | Disable in apps |
| :---: | :---: |
| ![Search, assign, clear or reset shortcuts](screenshots/settings-shortcuts.png) | ![Per-app exceptions with the Add app button](screenshots/settings-exceptions.png) |

**Use macOS screenshot shortcuts** switches five commands together. **⇧⌘3** captures the configured display, **⇧⌘4** selects an area and **⇧⌘5** opens Capture Tools. Add **⌃** to the first two to copy directly. Turn the switch off to restore your previous Recorte bindings.

If a shortcut is busy, Recorte keeps the previous set. Quit any other app using those keys or disable the matching entries under **System Settings → Keyboard → Keyboard Shortcuts → Screenshots**, then click **Retry**. To switch back to macOS, turn off the preset and re-enable the system entries. Recorte leaves those system preferences under your control.

Search for a command and click its shortcut. Press a letter or digit with at least one of **Control**, **Option** or **Command**. You can include **Shift**. **Esc** cancels recording the key. Use **Clear** to remove the binding, **Reset** for one command or **Restore defaults** for the set. Change a shortcut marked unavailable.

Under **Disable in apps**, use **Add app…** to release global bindings while that app is in front. Remove the entry to use them there again. [View all default keys](SHORTCUTS.md).

## Capture and files

![Capture settings with Screen Recording allowed and an Allow button for Accessibility](screenshots/settings-capture.png)

Under **Capture → Capture**, choose **Allow** next to **Accessibility** to set up automatic scrolling. In the [permission guide](SETUP.md#if-recorte-is-missing-from-the-list), choose **Allow** next to Accessibility and drag Recorte into the list. Once enabled, **Open Settings** takes you directly to the macOS Accessibility list.

| Selection | File output |
| :---: | :---: |
| ![Selection guides around one dashboard card with the magnifier disabled](screenshots/selection-default.png) | ![JPEG selected with a quality slider and Retina scaling option](screenshots/settings-files.png) |

- **Enable screen recording for Recorte** shows the permission summary without starting a capture. System Settings opens automatically for a single Screen Recording request. **Allow** opens it immediately. Drag Recorte to the first list or use **Copy app path** or **Show in Finder** to [locate the running copy](SETUP.md#if-recorte-is-missing-from-the-list). Existing images remain editable without screen recording access.
- **Full-screen display** selects the main or another connected display for **Capture Fullscreen**.
- **Self-Timer** applies a shared delay to native captures. Set **Delay** to 1–99 seconds, initially 5. Toggle it in the menu bar or press **T** in the selector. The [timer guide](CAPTURE.md#self-timer) describes when each countdown starts.
- **Selection guides** starts on. **Snap to edges** starts on and enables [smart selection](CAPTURE.md#smart-selection) for area captures. **Snap while scrolling** starts on. **Magnify while selecting** starts off.
- **Freeze area selection** holds a snapshot for direct area captures. **Include pointer** and **Hide desktop icons during capture** require live capture. Disable both if freezing is unavailable.
- **Remove window shadows** affects window shots. **Flash the captured area** and **Play a shutter sound** are separate switches, both on by default. Reduce Motion suppresses the flash. A scrolling capture gives feedback once when the assembled shot is ready.
- **Filename prefix** defaults to `Recorte`. Generated names append the date and time. Slashes in the prefix become hyphens.
- **File format** defaults to PNG. Choose JPEG for the quality slider, initially 90%. JPEG saves fill transparent areas with white. **Convert to sRGB** and **Scale Retina screenshots to 1×** are optional. A 1600 × 900 px image captured at 2× becomes 800 × 450 px at 1×.
- File preferences apply to automatic screenshot saves and Previews. Clipboard images and drag transfers retain their resolution. The editor has [separate export controls](EDITOR.md#export-an-image).

## Screen Ruler

| Snapping | Units and clipboard |
| :---: | :---: |
| ![Snapping controls with a letter-boundary preview](screenshots/ruler-settings.png) | ![CSS output preview for a Retina measurement](screenshots/settings-units.png) |

**Snapping** controls edges, guides and measured areas independently. Choose straight letter bounds or the local contour. Select the default tolerance and expand **Adjust tolerance** to tune the four levels. A lower threshold picks up fainter boundaries. Test with the light and dark previews.

**Units and clipboard** controls pixels, points, rounding, aspect ratio and copy format. Choose a label, ordered measurements or CSS or Sass declarations. Check the preview before pasting into code.

![Two measurement colors, guide color and automatic contrast](screenshots/settings-colors.png)

**Appearance** sets two measurement colors and a guide color. In the [ruler](RULER.md), **K** switches colors when automatic contrast is off. Automatic contrast selects the more legible of the pair for each background.

## Previews

Look for the screen with a small card in its lower-left corner. The same icon appears in **Previews & Pins** and on the **Show in Previews** button in Collection.

The [miniature desktop in Previews settings](screenshots/settings-quick.png) updates as you adjust the corner, size and overlap. It shows three synthetic cards, newest in front, without accessing your screenshots. Turn off **Show after capture** to see the desktop without cards.

| Default size and overlap | Large cards without overlap |
| :---: | :---: |
| ![Three cards overlapping at the bottom left](screenshots/settings-preview-default.png) | ![Three separate large cards on the right](screenshots/settings-preview-separate.png) |

Choose bottom left or bottom right. **Use the display under the pointer** starts on. Turn it off for the main display. The defaults are bottom left and **Dismiss after drop** on.

- **Fixed thumbnail size** adjusts the width from 162 to 324 pt. The height follows automatically. Cards start at 216 × 136 pt. The image keeps its aspect ratio.
- **Overlap thumbnails** starts on. Set **Overlap** from 1% to 20% of card height. Recorte rounds down to whole points so the overlap never exceeds your choice. The default 20% covers 27 pt on a 136 pt card.
- Each display has one column. Older cards wait offscreen until there is room. Turn overlap off for an 8 pt gap between cards. Turning it back on restores your previous percentage. Changes apply immediately to open cards. Pins keep their own size and position.

**Close after** defaults to Never. Pick 3, 5, 10, 15 or 30 seconds for timed dismissal. **Save before closing** requires both a timeout and a folder. **Save directly to folder** skips the destination dialog for individual saves. Hold **Option** to reverse the save or drag behavior once. [Preview gestures and pins](QUICK_ACCESS.md) explains how to hide the stack without losing it.

## Collection

![Session, searchable metadata and MCP retention](screenshots/settings-collection.png)

- **Store nothing** clears the collection and the five-call MCP activity log and stops further entries. It also discards late OCR results. Manage files, automatic clipboard copies, previews, recordings, explicit token handoffs and privacy rules separately.
- **Keep history for this session** starts enabled. Choose 5, 10, 20, 50 or 100 images. The default is 20. The PNG budget is 100 MB. Quitting clears images and the search index.
- **Keep searchable metadata** controls the optional index. [Recognized text](QUICK_ACCESS.md#read-capture-details) and the source application start enabled. The basic time and size of a retained image remain visible. Turning off any indexed field discards its current values. Re-enabling it applies to future captures.
- **Full browser URL** is off by default. URLs can include queries, fragments or private tokens. Desktop capture uses the window under the center of the selection and can only read a browser document URL when Accessibility access already exists and the focused window matches. Some browsers omit the address. Leave this off for private browsing.
- **Keep the last five calls** controls the [MCP log](AI.md#text-only-access-and-activity) across launches.

## Screenshot Editor

![Editor defaults including arrow direction, smoothing and floating window behavior](screenshots/settings-editor.png)

Choose the opening tool, initial shape fill, arrow profile, second head, direction and shadow. **Snap objects** aligns annotations to each other and the screenshot. Toggle it with **G** or hold **Option** for a free drag. **Auto-expand canvas** lets new images extend the document by default. Turn it off to insert images inside the existing area. The switch in **Properties** applies to the open document. **Smooth drawing** affects new freehand strokes. **Show color names** adds labels. **Always on top** floats new editor windows. **Padding** sets the initial frame around an image. Use **B** to customize the [current canvas](EDITOR.md#style-the-background).

## Video Editor

![Recording folder, click options, countdown, duration and export defaults](screenshots/settings-recording.png)

Set the recording folder, click zooms, visible clicks, remembered area, countdown and automatic stop. The default folder is `~/Movies/Recorte`. The initial countdown is off and stopping is manual. Only a limit chosen here applies to future takes. Changing the timer or **Stop after** in the [recording panel](VIDEO.md#choose-inputs) affects one take. Choose MP4 and GIF frame rates, output width and mute state for new edits.

## Privacy

![Automatic scanning in previews and the editor, with Always mask and Ignore rules](screenshots/settings-privacy.png)

Automatic scanning starts on for previews and images opened in the screenshot editor. Turn it off to scan only on demand. The [Privacy tool](PRIVACY.md) shows an orange count for detected regions still visible. Add, edit or delete [local matching rules](PRIVACY.md#correct-a-detection). Labels are visible in this list, so use non-sensitive descriptions.

## AI and MCP

![Two sample clients with different executable checks and the MCP activity controls](screenshots/settings-ai.png)

| Send an image | Send a request |
| :---: | :---: |
| ![Image and clipboard destination](screenshots/ai-image.png) | ![MCP token mode with an instruction field](screenshots/ai.png) |

The status lists detected configurations and checks whether each absolute path leads to an executable. A client can resolve a relative command independently. Check [recent calls](AI.md#text-only-access-and-activity) to confirm activity.

Choose the sharing window’s default mode and destination. **Image** and **Clipboard only** are the initial choices. MCP mode adds a default instruction field. Use **Copy** in the MCP section to get the launch command for [client configuration](AI.md#connect-an-mcp-client). This copies a command, distinct from a one-time capture token.

---

[All guides](README.md) · [Look up a shortcut →](SHORTCUTS.md)
