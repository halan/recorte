# Recorte behavior specifications

Unit tests use synthetic images and temporary files. Bundle tests use the built app with `--test`. Run the quiet [local QA workflow](../qa-local.sh) before opening a pull request. Use `./dev desktop` in an idle signed-in session to check interactions across all languages before release. Manual checks need a separate pass before a release.

## Preferences

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| PREF-01 | Change guide snap, area snap and tolerance, then create a new ruler | Keep all three choices. Area capture and scrolling have independent snap settings. | AppKit and manual check |
| PREF-02 | Measure 25 × 40 px on a 2× display in a decimal-comma locale | Show 12,5 × 20 pt and the optional ratio 5:8. CSS emits 12.5 and 20. Physical pixel mode emits 25 and 40. | Unit tests |
| PREF-03 | Change a binding to an occupied shortcut, then switch to an excluded app | Preserve the old binding on rejection. Release global shortcuts for the excluded foreground app and re-register on return. | AppKit collision test and manual app switching |
| PREF-04 | Select JPEG, sRGB and 1× for a 100 × 40 px capture at 2× | Save a 50 × 20 JPEG. Keep the full source for copy, drag and editing. Preserve existing files on name collisions. | ImageIO tests and AppKit |
| PREF-05 | Use Option on Save, then test automatic saving with preview expiration | Invert the destination choice. Keep pending and failed saves visible. Close after success without another write. | AppKit |
| PREF-06 | Enable Click zooms, remember a region, disconnect that display and start another capture | Reject an off-screen region. Allow cancellation during countdown. Video Editor opens for click zooms. The microphone remains opt-in. | Area tests and manual recording |
| PREF-07 | Change export rates, then open a project with no MP4 rate field | Accept older projects with the source rate. Keep MP4 and GIF rates independent. | Codable and FFmpeg argument tests |
| PREF-08 | Visit each page and switch ruler, capture and shortcut tabs | Keep Privacy, AI and Collection separate. Inspect the light and dark glyph samples, code preview, JPEG quality and exceptions list. | AppKit snapshots |
| PREF-09 | Enable the macOS shortcut preset with one key occupied | Keep the prior set. When all five keys are available, register them together. Disabling restores custom bindings. | AppKit and unit tests |
| PREF-10 | Change launch at login | Reflect the current system status, including approval, when the app becomes active. | Manual on an installed copy |
| PREF-11 | Toggle shutter sound and flash independently | Play at most one sound per shot and suppress the flash with Reduce Motion. | Unit tests and manual capture |

## Windows

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| WIN-01 | Launch, capture, display a preview and pin it | The menu bar icon is available. Temporary overlays alone leave the app in accessory mode. | AppKit and manual Dock check |
| WIN-02 | Open two editors, video and AI | Every document can be minimized and recovered from the Dock. | AppKit |
| WIN-03 | Minimize all windows, restore a review from the menu, then click the app icon | The chosen review returns. Reopening prioritizes the most recently focused minimized window. Reopening with none minimized brings the last active window forward. | Window order tests, AppKit and manual click |
| WIN-04 | Close the last working window while a preview remains | Return to accessory mode and keep the menu bar running. Closing one of several windows preserves the Dock icon. | Window order and AppKit |
| WIN-05 | Open a 1040 × 532 px capture from a 2× display via its card or history entry | At 100%, the image occupies 520 × 266 pt. The original raster remains available to export. | Bitmap unit tests and AppKit checks |
| WIN-06 | Open a large image on different displays | Keep the initial outer frame within two thirds of each visible dimension. Scale the view down to fit. Manual zoom and resize remain available. | Layout unit tests and AppKit checks |
| WIN-07 | Grant access, capture, revoke it with the app running, then try again | Confirm access before capture even if the running process still sees the old grant. A denial or an inconclusive check cancels the attempt and shows the summary before Settings. Never request Screen Recording directly. Repeat across area, ruler, scroll and video. A grant only enables a new command. | Simulated revocation, packaged passive check, AppKit menu and manual relaunch |
| WIN-08 | Start an area selection with Collection hidden, then cancel | Every display gets a full-size, shadowless panel with window animations disabled. Only selection panels take keyboard focus. A reopen event cannot bring Collection forward during selection. | Nonactivating panel and window visibility checks |
| WIN-09 | Open Capture settings, request access, deny and grant it later | Opening preferences stays passive. The enable action shows the report first. Keep the running copy recovery controls available if still blocked. Refresh on activation without resuming capture. | Injected checks and settings snapshots, manual system dialog |
| WIN-10 | Start recording, then interrupt the initial screen read with a permission prompt | The full-screen panels stay hidden and cannot take focus until every display is ready. Losing focus during the read, losing access or failing to read a display cancels the selection. Ignore a late snapshot. | Injected read and activation tests, AppKit panel checks and manual system prompt |
| WIN-11 | Start a take with camera or microphone permission undetermined or explicitly request Accessibility access | Cancel the pending operation before requesting access. A grant cannot start the recorder, add a clip, post a scroll event or deliver a partial capture. | Simulated prompt ordering and AppKit checks |
| WIN-12 | Choose Capture Area from the menu without screen access | Show the summary first and open the Screen Recording pane automatically after a short pause. Allow skips the delay. Esc, Back and focus loss cancel automatic opening. With VoiceOver or multiple rows, wait for Allow. Animate the row into a card 46 pt below the first app list when space permits. Keep the peak clear of the plus and minus buttons. Without Accessibility, estimate the lower edge from window height, capped at 447 pt. During signature recovery, advance on two consistent observations of absence in a complete list. Require distinct footer buttons and, after seeing Recorte, one fewer row. Reposition on work area changes even if the Settings window stays fixed. Offer manual Next and Back. Only a successful access check can grant permission. Keep the guide movable for other list lengths. Retry late geometry without moving the source during a drag. Keep the Accessibility arrow peak 12 pt below Settings. With less than 180 pt below the window, use a compact guide on the left with a rightward arrow. The arrow ignores clicks. With Reduce Motion, show a stationary arrow. | Injected timing, focus, late geometry, display changes, 1× and 2× pixel checks, fresh signing checks and synthetic Accessibility attributes. Verify the system pane manually. |
| WIN-13 | Highlight a window and click its center | The picker receives the click. Deliver the highlighted window ID and frame once. Return confirms the highlight and Esc cancels. Leaving the display clears the previous highlight. The picker closes before capture. | AppKit hit testing, mouse and keyboard checks, window argument tests |
| WIN-14 | Drag the running app to the first list, then choose Capture Area again after reopening | Offer a single file URL for the running app. Keep Copy app path and Back available. A drop alone never authorizes or resumes capture. The next menu command checks current access before showing the selector or the summary. | Bundle file URL, private pasteboard and simulated relaunch checks. Verify actual drops, authentication and system relaunch manually. |

## Corner previews

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| PREVIEW-01 | Drag left on compact, standard and large cards | Progress is visible. A short or reversed drag cancels. A deliberate left swipe dismisses only the touched card and takes more travel than minimizing. | Gesture tests and desktop checks |
| PREVIEW-02 | Pull down briefly, then past the completion indicator | Only the completed gesture leaves a counted tab flush with the physical display edge above the Dock and pauses expiry. | Gesture and AppKit checks |
| PREVIEW-03 | Click the tab or pull it up by half its height | Restore the cards without moving pins. Motion is monotonic and Reduce Motion skips animation. | Motion tests and AppKit checks |
| PREVIEW-04 | Drag right on a visible image | Initiate a file drag. The source dims while dragging. The drag image preserves the original aspect ratio. Verify the receiving app can read the full PNG, and check cancellation and Option separately. | Unit tests for payload and geometry, manual cross-app check |
| PREVIEW-05 | Add an area capture with two cards open | A cutout travels from the selected screen coordinates to the newest slot in 0.4 s. Existing cards move up while space permits. Reduce Motion skips the flight. | Geometry tests and AppKit window checks |
| PREVIEW-06 | Hover over each card and leave | Only the hovered card moves to the front. On exit, descending capture order returns. The center accepts drags with controls visible or hidden. | AppKit window order and hit tests |
| PREVIEW-07 | Change size, corner and overlap while cards are open | Size stays fixed across aspect ratios. Rows overlap by up to 20% (27 pt on a 136 pt card). Use one column per display. Disabling overlap adds 8 pt between cards and preserves the previous setting. | Layout tests and settings fixture |
| PREVIEW-08 | Cover a detected match and open Send to AI | The handoff gets the covered pixels. Restore original returns the source to the preview. | Pixel checks and AppKit routing |
| PREVIEW-09 | Double-click an unpinned card or choose Edit | The image expands from its card into the editor at the opening zoom in 0.4 s. A single click keeps the card. Reduce Motion skips the animation. Closing mid-transition removes the floating image. | Geometry tests at 1× and 2× and AppKit window checks |
| PREVIEW-10 | Move from text to an inactive card and drag it | Replace the text cursor with an open hand. Show a closed hand during a swipe, a pointer on the restore tab and an arrow on controls. Leave file drop feedback to macOS. | AppKit simulated mouse movement, swipe and tab checks |
| PREVIEW-11 | Select part of a preview in a live or frozen area capture | Keep the visible pixels inside the selection. Full-display captures still omit transient cards. | Capture policy tests, picker exclusions and manual pixel checks |
| PREVIEW-12 | Restore, pin and unpin the same Collection entry | Reuse its card, including when covered, tucked or queued. Do not merge independent captures of similar content. | Collection identity and AppKit preview checks |
| PREVIEW-13 | Fill a column and add two more previews | The oldest two wait offscreen without expiring. Closing one visible card restores the newer of the two. Closing another restores the oldest. | Layout and AppKit checks |
| PREVIEW-14 | Cancel an upward pull, then complete one | Only the completed pull hides the stack with no tab. Reflow preserves this choice until restore or the next capture on that display. | Gesture and AppKit checks |
| PREVIEW-15 | Swipe mostly vertically with slight horizontal drift in either scroll direction | Hide or minimize the stack. Equal movement on both axes does not dismiss a card. | Preview gesture tests |
| PREVIEW-16 | Reopen during a left swipe exit, then repeat and undo within ten seconds | Restore the same card and privacy state once, independent of Collection. A later dismissal replaces the previous undo entry. | AppKit checks and manual cover verification |
| PREVIEW-17 | Show a long privacy scan failure on the smallest card | Keep a warning visible without displacing the action row or close button. | SwiftUI component regression and visual review |
| PREVIEW-18 | Change corner, size, overlap and visibility in settings | Three synthetic cards follow the real stacking rules. The newest card sits in front. Disabling previews clears the sample. | Geometry tests and component renders |

## Menu bar

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| MENU-01 | Open the menu and inspect each submenu | Each action appears exactly once. The 17 top-level entries include capture, video, OCR, ruler and history. No submenu nests a second submenu. | AppKit menu traversal and window snapshots |
| MENU-02 | Assign a shortcut to a submenu command | The active binding appears beside its command. The desktop icon command reflects the current state under More Capture Options. | Menu tests and manual toggle |

## Guided tour

| ID | Action | Expected outcome | Coverage |
| --- | --- | --- | --- |
| TOUR-01 | Open OCR, navigate the tips and close the window | The two guide panels follow the controls and close with their owner. | AppKit checks |
| TOUR-02 | Skip one feature, open another, disable tips and reset | Seen features stay independent across launches. Reset restores all tips. | Unit and AppKit checks |
| TOUR-03 | Open Capture Tools or move a window to a second display | The tip points to the highlighted control, stays on screen and avoids the target. | Unit geometry, synthetic render, AppKit toolbar checks and manual review |
| TOUR-04 | Type in OCR, cancel a selection or use a second window | The original event reaches its destination. A guide never redirects a shortcut or starts a capture. | Unit key policy and manual review |
| TOUR-05 | Start a drag, request permission, record or export | The guide yields to the first drag or permission prompt. No tip pixels enter the output. | Manual desktop review |

## Editor sidebars

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| SIDE-01 | Resize the editor to 515 pt of content height with the arrow tool active | All 12 buttons fit, including one for Shapes. The inspector toggle stays fixed. | Layout tests and window snapshots |
| SIDE-02 | Shrink to 335 pt, choose a curved arrow and click the chevrons on each side | Only the selected panel scrolls. The chevrons point toward hidden controls and disappear at each limit. | Page geometry tests and manual click checks |
| SIDE-03 | Switch between a long object list, background options and a short inspector, then enlarge the window | Each panel updates its own indicators. No chevrons appear when all controls fit. | Window snapshots and resize tests |

## Composition guides

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| GRID-01 | Cycle with Shift-G in the editor or ruler | Thirds, golden ratio, golden spiral, center, squares, diagonals, then off. G still controls snap independently. | AppKit and unit tests |
| GRID-02 | Zoom in and drag a crop backwards | Guides follow the crop in either direction. The golden divisions are symmetric and the spiral scales uniformly. | Geometry and canvas tests |
| GRID-03 | Export with each grid visible | The editor PNG matches the same edit with no grid. Ruler captures contain only the retained measurements. | PNG and AppKit checks |

## Arrow editing

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| ARROW-01 | Draw with each style at 75% zoom | Uniform has a constant width. Tapered widens toward each head. Open head uses strokes. All accept a bend and a second head. | AppKit and geometry tests |
| ARROW-02 | Select a shaft and drag the pink handle off center | The path crosses the handle. A click in the empty portion of its bounding box misses. Both heads follow the curve on Double. | Geometry tests and visual check |
| ARROW-03 | Move a blue endpoint, then change color, thickness and style | Only the selected mark changes. The bend offset stays fixed. Undo and redo restore each edit. | AppKit and geometry tests |
| ARROW-04 | Export with a selection and export again after clearing it | The PNG files are identical and contain no selection handles. | AppKit byte comparison |
| ARROW-05 | Choose Reverse direction on a selection | Swap the head and tail while keeping the same bend. | Pointer check |
| ARROW-06 | Click two different shafts with the arrow tool active and change the second profile | Selection follows the pointer without adding a mark or transferring the first arrow’s properties. Both heads keep equal size on an asymmetric bend. | Gesture and geometry tests |
| IMAGE-00 | Use the Insert menu to capture or choose a file | Both actions add an editable object. Accept an image even when the sheet is still attached. Cancel leaves the previous document intact. An unreadable file reports an error. | File decoding and AppKit tests |
| IMAGE-01 | Drop near the center and all four edges at different zoom levels | Use the native size when it fits. Show an attachment target within 22 screen points, limited to one fifth of the shorter side. Option bypasses snapping. | Unit tests and manual cross-app drag |
| IMAGE-02 | Resize a selected image, drag outside, move it back and remove it | Keep the opposite corner fixed, preserve aspect ratio and protect existing masks. Adapt the bounds on release unless locked. Undo restores the image and dimensions. | Geometry and AppKit gesture tests |
| IMAGE-03 | Attach an image with an exposed margin, then select a background | Empty pixels export with zero alpha by default. A gradient with padding fills the expanded frame. | AppKit pixel checks |
| IMAGE-04 | Drop an oversized attachment or fail to reframe it | Report a failed drop and preserve the source preview, document and undo history. | Unit and AppKit checks |
| IMAGE-05 | Copy, drag and save a 128 pt square at 1× and 2× | Both drag representations and the saved and copied PNGs preserve the point size and all 128 or 256 pixels per side. | PNG decoding tests |
| OBJECT-01 | Drag to an endpoint and a screenshot edge, then bypass with Option or G | Snap within 6 screen points, hold through 9, release beyond. Shift preserves constrained geometry. | AppKit and zoom tests |
| OBJECT-02 | Choose Shapes with R, O and F. Change an existing rectangle to an ellipse and then a filled rectangle. | The rail has one Shapes button. Each conversion preserves bounds, color, weight and object count. Undo and redo restore the expected PNG. | Toolbar, gesture and PNG tests |
| OBJECT-03 | Place an image beneath a filtered shape, move it away and return it | Both filters update with the image. Software rendering preserves the region and filters alternating stripes. | Pixel tests |
| OBJECT-04 | Move a privacy mask outside its stored sample or remove its effect | Unsampled pixels inside the mask export as opaque black. | PNG pixel tests |

## Text highlighter

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| MARK-01 | Press M and click a word after local recognition | The marker starts yellow. It covers that word. Switching back restores the previous drawing color and width. | AppKit fixture and keyboard check |
| MARK-02 | Drag across a phrase in both directions and over consecutive lines | The selection follows word bounds without jumping to an adjacent column or a distant paragraph. | Geometry tests |
| MARK-03 | Start a stroke with Shift or Option | Shift keeps a horizontal line. Option draws freehand. The next gesture uses the selected mode. | Unit and AppKit |
| MARK-04 | Mark black text on light paper and white text on dark paper | Ink and background remain distinguishable. Pixels beyond the mark stay unchanged. Copying or exporting after undo and redo produces the same image. | Pixel tests, bundle checks and AppKit |

## Editable masks

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| MASK-01 | Choose the mask tool, hover over part of an email and click | The outline spans the full address. The first click creates one opaque mask. Moving the pointer alone leaves the image unchanged. | Local Vision and AppKit checks |
| MASK-02 | Inspect a second occurrence, then choose to mask it or leave it visible | Matching text has an orange outline. No other area changes until the user decides. A pending sensitive match pauses copy, save and the local AI handoff even after changing tools. Cancel preserves clipboard contents. The approved handoff image matches the copied PNG. | UI fixture with an isolated pasteboard |
| MASK-03 | Click a round avatar or drag loosely around a button | A clear target snaps on four sides. Unrelated short marks cannot frame a target. G toggles snapping and Option bypasses it for one gesture. | Curved and ambiguous targets at 1× and 2× plus AppKit gestures |
| MASK-04 | Shift-click masks, change effect, move or delete the group, then undo | Regions remain independently editable. A handle click alone leaves geometry unchanged. A single resize changes just one region. | AppKit, geometry tests and screenshots |
| MASK-05 | Copy an edit containing opaque masks, including one under a blur | The pasteboard item contains only a flattened PNG. Every covered pixel is opaque black. Any system-provided TIFF conversion keeps those pixels covered. No text, file reference, preview outline or source layer is supplied. | Private pasteboard, rendered pixels and output review |
| MASK-06 | Check the narrowest editor window in each supported language | The toolbar and Save action stay visible. Match actions and Copy edit remain readable and reachable. | Toolbar visibility assertion and visual inspection |

## Capture

| ID | Given and when | Expected behavior | Verification |
| --- | --- | --- | --- |
| CAP-01 | In Capture Tools, drag a new box and release | The selection remains editable. Four corner brackets and four edge grips appear. The combined toolbar follows the selection. No capture is delivered yet. | UI selection review |
| CAP-02 | Drag a corner, an edge, or the interior | The opposite edge stays fixed on resize. Moving preserves size. The box stays on its display and measures at least three points per side. | UI resize and move, unit tests for handles and bounds |
| CAP-03 | Type whole dimensions and apply | Width and height are in screen points. A side shorter than three points or larger than the display prevents submission. Return in a field applies the size. | Manual |
| CAP-04 | With the box focused, press an arrow or Shift plus an arrow | The box moves one or ten points respectively, stopping at the display edge. | Manual |
| CAP-05 | Press Esc during review | All overlays close without delivering an image. | UI cancel |
| CAP-06 | Click Area, double-click inside the selection, or press Return outside a field | Exactly one image is delivered, without the toolbar. Reopening Capture Tools restores the last adjusted area, including cancelled selections, if it still fits on a display. | Manual on single and multiple displays |
| CAP-07 | Press Control Option 4, then drag and release | Capture immediately. Shift constrains the new area to a square. Magnification starts off. With magnification enabled and permission granted, the lens shows a pixel grid. | Manual on Retina and standard displays |
| CAP-08 | Switch to window, fullscreen, text, or recording from the strip | Close the overlay and start the chosen mode. OCR and scrolling reuse the selection. Recording can use the same region. Cancelling must leave no overlay behind. | Manual |
| CAP-09 | Pick a portrait or landscape ratio and resize | Resizing uses the selected ratio, preserves the opposite anchor and stays inside the display. Locking size allows movement only. | Unit geometry, manual menu and lock |
| CAP-10 | Confirm a frozen selection | The PNG contains the selected pixels of the snapshot, with the correct vertical orientation and display scale. Cursor capture, hiding desktop icons, or an unavailable snapshot use live capture instead. | Unit pixel comparison and UI history PNG checks |
| CAP-11 | Review wide and narrow selections | Keep Area prominent, show shortcut hints and group size controls in the same toolbar. Stack the controls on narrower displays. Keep the toolbar in bounds. | Layout, component and desktop checks |
| CAP-12 | Delay a full-screen capture | Show the remaining seconds, remove the countdown before capture and animate from the display bounds into Previews. Honor Reduce Motion. | Timed display fixture and frame geometry |
| CAP-13 | Toggle the timer by menu, button or T | Preserve the current selection without opening a setup window. Remember the 1–99 second delay after disabling the timer. A timed window uses the chosen window ID. | AppKit and capture argument checks |
| CAP-14 | Enable the shared timer and a recording countdown | Apply only the shared delay. Disabling it restores the recording preference. | Settings tests |

## Processing and delivery

| ID | Given and when | Expected behavior | Verification |
| --- | --- | --- | --- |
| IMG-01 | Compare textured, shifted frames or duplicates | Return the matching overlap, including full height for duplicates. Reject flat or incompatible frames. | Unit scroll alignment and rejection |
| IMG-02 | Join images or rotate a horizontal capture | Count shared pixels once and add padding on both sides. Reject empty or oversized output. Opposite quarter turns restore the pixels. | Unit composition and rotation, UI scroll |
| IMG-03 | Render a blackout and undo an edit | The covered pixels are opaque black. Undo restores the earlier edit state. | Bundle and UI editor checks |
| SAVE-01 | Save twice with the same name | Sanitize path separators and suffix the second file without modifying the first. | Unit save and bundle checks |
| EXPORT-01 | Request trimmed MP4 or GIF export | Preserve paths with spaces and use the selected duration. Adjust audio tempo or mute. GIF uses a palette and no audio. | Unit argument tests, manual playback with FFmpeg |
| LANG-01 | Launch in each supported language | The app strings and permission prompts match the English keys and placeholders. The selected translation loads from the bundle. | Bundle checks across all catalogs |
| LANG-02 | Hover over a nested region in each locale | Selector hints use the application language and fit the visible screen. | Catalog checks and desktop fixture |
| PRIV-01 | Decline screen access or cancel a recording | The app remains usable. No new capture should be added to history. | Manual with a test account |

## Video Editor

| ID | Given and when | Expected behavior | Verification |
| --- | --- | --- | --- |
| VID-01 | Press the recording shortcut and draw a rectangle | Show one panel under the area when space allows. Return starts the blue card, Shift-Return the other video mode and Option-Return a GIF. Insertion always records video. Review a manually resized window as an area before starting. Do not open a file dialog. Space targets a window, F selects the display and Escape cancels. | AppKit |
| VID-02 | Open a supported movie or a saved project | The editor shows a preview, a thumbnail strip and a zoom track. A project reads its neighboring source and restores edits. Invalid dimensions, settings and paths outside the folder must be rejected. | Project round-trip unit test and UI fixture |
| VID-03 | Drag either trim handle and play | The clock starts inside the trim and playback stops at the right handle. The original duration remains visible. | Interactive UI |
| VID-04 | Add, move and remove a zoom | The blocks stay disjoint. The preview eases to the chosen focus and back. The inspector controls strength and duration. Dragging an edge adjusts the duration while keeping the opposite edge fixed. | Unit tests for interpolation and overlap, interactive UI |
| VID-05 | Change padding, color, speed and audio, then export | Export retains the chosen background and both zooms. A 5.1 second clip at 2× lasts 2.55 seconds within one output frame. Muted MP4 and GIF have no audio. | FFmpeg export and visual frame inspection |
| VID-06 | Open Recording with an explicit selection after a previous full-screen recording | Selected area is the initial target. Show the recording panel on that area. Pressing F changes it to the current display. | UI and manual recording |
| VID-07 | Enable Click zooms and record spaced left clicks | Clicks inside the capture may create editable zooms. Ignore clicks outside and events beyond the clip. Standard recording does not collect click positions for zooms. | Unit tests with synthetic samples, manual live recording |
| VID-08 | Record a 400 × 240 pt synthetic window with changing colors at 2× | The MP4 decodes at 800 × 480, contains both colors and has no audio track. Never capture other applications in automated tests. | ScreenCaptureKit and AVAssetReader on macOS 15 or later |
| VID-09 | Cancel during countdown, then stop a new recording twice | Cancellation writes nothing. Repeated stop requests publish one file without overwriting an existing file. | AppKit and file tests |
| VID-10 | Select GIF with the microphone and computer audio preferences on | Request neither audio source. A successful export delivers the GIF. If conversion fails, retain the playable recording. | Unit tests and FFmpeg fixture |
| VID-11 | Record an area, move a recorded window and stop | Dim the exterior by 50% during countdown and capture. Keep all four inside edges clear, pass clicks through, follow a window on macOS 15+ and remove the shade on cancellation, error or stop. Leave full-screen targets clear. | Geometry, AppKit and decoded MP4 checks |
| VID-12 | Open the editor in light or dark macOS appearance | The editor stays dark with native controls. The application name is Recorte. The window title uses Video Editor in English and Vídeo Editor in Brazilian Portuguese. | Localized window snapshots, normal and compact |
| VID-13 | Reopen a project with no click or transition fields | Use smooth transitions and omit the click track. A newer project preserves the original clicks even after the user removes a zoom. | Legacy JSON and round-trip tests |
| VID-14 | Export a zoomed video with a click highlight, shadow and rounded corners | Both MP4 and GIF retain the matte and a scaled click cue. Temporary files are removed. | FFmpeg export with decoded pixel checks when FFmpeg is installed |
| VID-15 | Resize a zoom near its neighbors | Preserve chronological order, clamp both edges and show evenly spaced time labels in the compact and full windows. | Edge drag, interval and UI tests |
| VID-16 | Restart, pause, resume, pause and stop | Show controls outside the area when possible. Join only the retained segments and close the bar. | Geometry tests, fixture duration and native MP4 decoding |
| VID-17 | Start with a countdown and finish a video or GIF | Show the remaining seconds over the target. Clear the counter on start or cancellation. Animate the poster into a card that shares the recording file. | Countdown, movie and GIF card fixtures |
| VID-18 | Fail a restart before recording begins | Preserve the previous take and report recovered paths. Never overwrite existing movies. | Recording state, filesystem and AppKit tests |

## Measurement and alignment

- At 2×, a row of 200 × 120 pt cards separated by 12, 20 and 4 pt must read as 400 × 240 px with 24, 40 and 8 px gaps. The live ruler stops at the display, crossing guides and measured rectangles. These stops never create crop margins.
- Measure between “Recorte” and “Yesterday” in a shaded 20 pt list row. The horizontal gap begins after the outermost ink of the o and ends before the left arm of the Y. Hover and click must agree at every interior raster height, including above the lowercase letters. Ignore adjacent rows and keep the measured rectangle unchanged on export. The outline must stay inside the gap. Verify at 1× and 2×.
- **Use straight letter bounds** defaults to on. Turn it off in Capture settings or the ruler context menu. The next reading must follow the first contrast along each cursor axis, including the stem of the Y. Toggling in the menu refreshes the reading at a stationary cursor. Opening another ruler retains the choice. Held marks, exported dimensions of existing marks and ordinary screenshot snapping stay unchanged.
- At factory settings T cycles through 0, 7, 13 (default) and 26. Plus and minus stop at the ends. On the cursor row and column, an edge requires an absolute difference strictly above the active tolerance in at least one RGB channel between adjacent pixels. Verify one-channel changes of 1, 7, 8, 13, 14, 26, 27 and a simultaneous change of 6 on all three channels at both scales. Changing tolerance refreshes hover and preserves held marks. Shift temporarily shows crosshairs before a drag, while X latches them.
- Open Screen Ruler with Control–Option–M. Each display uses its own screenshot and scale. Drag in either direction to show pixel width, height, diagonal and distances to display edges. Shift constrains the longer axis. Clicking a gap searches horizontally and vertically for contrast boundaries. Escape exits without creating a capture.
- Command–C copies a live gap or the fixed measurement and its margins. In a 2× fixture, a 410 × 379 point window should read 820 × 758 px.
- Arrow keys move the pointer by one point or ten with Shift. Keep the caption quadrant within 20 pt of its anchor when unobstructed. For held distances, move the caption below short horizontal segments or to the right of short vertical segments. Text stays horizontal.
- With held marks, B or the ruler shortcut releases clicks to the underlying app and removes the frozen backdrop. The ruler shortcut restores editing and refreshes the image without measuring the overlay. A fresh capture command exits background mode.
- G or the snap indicator toggles alignment independently for the ruler and area capture. Check both states and toggle back. A nearby contrast boundary within seven points should attract the selection. With snapping off, preserve the original pointer coordinates. Fixed-size selections remain centered on the pointer.

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| SNAP-01 | Hover over a bounded 24 px gap without pressing a button | Show 24 px, plus 12 pt on a 2× display. Do not commit a box. | Unit and AppKit fixture |
| SNAP-02 | Drag just outside the corners of a card | Show both the gesture and the four proposed boundaries. Retain a previously acquired edge during small pointer movements. Leave ambiguous sides manual. | Unit and AppKit fixture |
| SNAP-03 | Begin at the center of a 24 px gap and end near the center of a 40 px gap | Leave 12 px on both sides. This works in either direction on both axes and at 1× and 2×. The PNG preserves those boundaries. | Unit, AppKit and PNG checks |
| SNAP-04 | Repeat with only 8 px available | Report the shortage and leave the opposite cut under the cursor. Never shrink the requested margin, cross into the neighbor or choose another midpoint. | Unit and AppKit fixture |
| SNAP-05 | Press and release Option during a drag | Immediately suspend and restore proposals without moving the pointer or changing the G preference. Releasing the mouse with Option held commits the manual bounds. | AppKit fixture |
| SNAP-06 | Capture a half-point region on a 2× secondary display with a negative origin | Capture enclosing whole points, then trim the live PNG to the same raster boundaries as a frozen crop. | Adapter and pixel tests |
| SNAP-07 | Drag around an isolated outlined card on a uniform background | Preserve the starting margins independently on both axes, including reverse drags and resize handles. Leave cuts manual when a neighbor or screen edge blocks the mirror. | Synthetic 1× and 2× crop tests |
| SNAP-08 | Select a group of icons and captions with one empty cell on a uniform surface | Mirror the leading horizontal and vertical padding around the visible union. Preserve manual cuts on blocked axes, including diagonal neighbors. Option restores the drawn frame. | 1× and 2× tests, AppKit and exported PNG |
| SNAP-09 | Drag around a two-row grid with 25 px and 39 px starting margins, grazing a faint shadow | Show 25 px and 39 px until E accepts the 24 px suggestion. A second E restores the original pair. Option bypasses both. A new drag resets the choice. | AppKit and decoded 1× and 2× PNG tests |
| SNAP-10 | Place an obstacle 23 px or 24 px from each side of a group with 22 px starting margins | Offer the rounded 24 px frame only when all four strips and corners are clear. A single missing pixel suppresses the offer. | Unit tests in both densities |
| SNAP-11 | Deliver the frozen image after mouse-down while dragging | Recover the initial point at native density and show the same frame as when the image was ready at mouse-down. | AppKit at 1× and 2× |
| SNAP-12 | Draw a wide rectangle or a closed loop around a single card | Fit its outer extent on plain backgrounds beyond the usual snap radius. Reject retraced strokes and targets outside the loop. Keep the final geometry independent of motion. | Unit and AppKit fixtures |
| SNAP-13 | Capture one or all measured objects | Export unmarked native pixels in board order. Omit distances and guides. Skip padding if any side cannot fit. Check access again before delivery. | PNG decoding, keyboard and permission checks |

## Native scrolling capture

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| SCROLL-01 | Frame the second message in a conversation with two long messages | The first cut finds the gap before the first line. The selected width, origin and viewport stay locked during manual scrolling. No DOM, account access or extension is needed. | Synthetic AppKit thread and pixel checks |
| SCROLL-02 | Scroll past fixed bands and overlapping text | Keep fixed menus and bars once at the outer edges. Measure displacement using the moving body. Preserve the first top and replace the previous bottom with each successful join. A fixed footer with a changing button or blank padding must leave the complete visible body pixel-identical. In a split reading pane, preserve the final stroke under a translucent shadow without repeating that shadow at each join. An idle frame adds nothing. Ambiguous repeated paragraphs must leave the previous content unchanged. | 1× and 2× frame tests |
| SCROLL-03 | Request a live review after the signature | Wait for the last frame. Open a review without delivering anything. Click the final gap to mirror the first margin or hold Option to trim freely. If the requested margin cannot fit, preserve the manual cut. | Unit and AppKit checks |
| SCROLL-04 | Inspect an individual join | Restore up to 96 available overlap rows or skip up to 96 repeated rows. Keep adjacent joins and trim anchors on their content. Reset must restore the initial seam. | Unit and AppKit checks |
| SCROLL-05 | Confirm the review | The decoded PNG equals the selected body from first line through signature, without controls, header, prior message or reply. Changing or cancelling the preview must not deliver the source. | Synthetic conversation, exact RGBA comparison |
| SCROLL-06 | Repeat in an actual browser or mail app with live scrolling | Check OS capture permissions, trackpad momentum, sticky controls, display scale and odd viewport sizes. A simulated source is not a substitute for this check. | Manual |
| SCROLL-14 | Start while macOS is updating the list of capture sources | Retry briefly on incomplete lists. Use only the selected display and exclude Recorte or both overlay windows. Cancel must discard late results. | Synthetic source tests and desktop cancellation check |
| SCROLL-10 | Start Auto with the pointer on the controls | Start at Slow. Export a pane that triples wheel movement and ignores reverse steps at 1× and 2×. Target the center of the locked viewport. Check the receiving window at that point before sending each step. Never post through an obstructing window. After an unmatched jump, retry up to two smaller reverse steps and require confirmed progress before finishing. After a correction, require two fresh forward probes and nine stationary samples against the last aligned frame. Redraws confined to known overlays must not trigger reverse scrolling or require Finish. Retry stationary samples, continue on late movement, ignore a fading scrollbar over stationary content, finish once after progress, and stay manual on a blocked initial step. Stop sending steps on a target change or Stop. | State tests and synthetic window, manual external wheel routing |
| SCROLL-11 | Enable Review on finish before a vertical capture ends | Manual finish, stable Auto completion and explicit partial acceptance all wait for review. A menu request survives a failed sample. Continue preserves review. Switching to horizontal clears it. | Session tests and desktop conversation fixture |
| SCROLL-12 | Click Auto without Accessibility after three frames | Pause sampling, hide controls and show the hub immediately. Drop pending samples. After dismissal require Auto or manual Resume on the original window. Keep all frames and cancel if screen access is lost. Capture settings must offer Allow or open the Accessibility pane if already trusted. | Session tests, synthetic hub and desktop pixel comparison |
| SCROLL-13 | Click a highlighted viewport in Scrolling Capture | The live picker receives clicks inside the outline, including its center and corners. Keep the clicked window and point fixed. Save the first frame before scrolling. Missing Accessibility opens the guide before sampling. Dragging stays manual. | Synthetic input, session and desktop checks |
| SCROLL-08 | With review off, finish a vertical or horizontal scroll twice | Wait for the last sample and deliver one PNG without a review. A failed sample offers an inline choice without delivering a partial result or opening review. | AppKit scroll view and failed sample |
| SCROLL-09 | Open a scroll preview, cancel a correction, apply one, undo and redo | Retain cut boundaries, adjust joins in the same editor and preserve exact pixels on undo. Prevent changes while annotations, masks or unresolved sensitive regions are present. | AppKit inspector and PNG checks |
| SCROLL-07 | Recapture one join after a bad alignment | Hide review, preserve the viewport and sample only on command. Reject a wrong or ambiguous sample. Replace just the band between two unique anchors, preserving neighboring content. | Synthetic AppKit retake and pixel equality tests |

## Privacy review

Moving either mask of a repeated sensitive match, or deleting the last mask, must restore review for every uncovered region. Approving a crop must not approve the original. Blur and pixelation must sample current edits at 1× and 2×. Tests check source movement, deletion, undo, cancellation, copy and local handoff.

| ID | Action | Expected result | Verification |
| --- | --- | --- | --- |
| PRIV-02 | Open privacy from a preview or an editor | A preview opens an editor with suggestions. An existing editor displays the scan in Properties without a new window. | UI routes and screenshots |
| PRIV-03 | Scan the synthetic account card | Both full names, email, telephone and card number receive separate boxes. Pixelate is selected. Portuguese and English names work regardless of the interface language. | Unit tests and Vision fixture |
| PRIV-04 | Toggle a suggestion, undo, rescan and export | Editable masks stay aligned and rescanning avoids duplicates. The renderer excludes badges. | UI and pixel checks |
| PRIV-05 | Ignore one phone number or enter a missed value in Always mask | Re-scan the current image. Keep unrelated regions, manual masks and their selections. New reviews use the updated rules. An unchecked box alone does not create a rule. | Unit tests and interactive UI |
| PRIV-06 | Edit, reclassify or remove a rule and reopen preferences | Keep a single entry per fingerprint. Removing a rule restores automatic detection. Saved matching data excludes the raw value. Labels are visible. | Isolated preferences, unit tests and interactive UI |
| PRIV-07 | Compare neighboring fields, credentials and numbers | Separate a phone and a card on one line. Accept nonbreaking and thin spaces. Do not ignore a different credential that differs in case or punctuation. Avoid interpreting dates and IP addresses as phone numbers. | Unit tests |
| PRIV-08 | Scan long and partially masked cards | Cover up to 19 digits, including visible prefixes and suffixes around hidden digits. Keep neighboring phones separate. Detect labeled CVV and CVC values without masking a bare heading. | Unit tests |
| PRIV-09 | Scan a receipt with the same payer in two rows | Suggest both names, excluding the payment label and currency. Leave timestamps alone and retain a phone beside the timestamp. | Receipt tests and local OCR check |
| PRIV-10 | Select Privacy, scan, switch to Arrow before the result and return | Manual use opens Properties without applying suggestions. With the inspector visible, the canvas frame and zoom stay fixed. Late suggestions leave Arrow active. Returning preserves the scan and exported pixels. | Editor state and desktop regression tests |
| PRIV-12 | Review one area before copying | Bypass the usual destinations and last area. Block concurrent recording and capture. Respect local detection settings. Discard late suggestions. Back invalidates the inspected PNG. Only explicit approval writes its exact bytes once. | 1× and 2× mask tests, clipboard sentinel and desktop checks |
| PRIV-11 | Open a preview or image, cover one of two matches and undo | The orange badge counts visible detections before review, changes to a neutral mask count when covered and updates on undo. Opening the editor never applies masks. Automatic scanning respects the Privacy preference. | 1× and 2× unit tests and desktop checks |

## Send to AI

- Choose Send to AI from a preview with automatic scanning off. No scan starts and no clipboard data changes. The image and MCP choices work without a privacy window. Opening either action alone issues no token.
- Open a pixelated copy in the editor, annotate it and open Send to AI. Compare the handoff image to the current editor PNG. Verify both image and token modes using a private pasteboard and temporary storage.
- Select a running app and use Copy & switch. Verify it comes forward without pasting or submitting anything.
- Launch the executable with `--mcp` over stdio. Check initialize, tools/list and tools/call. Use a synthetic PNG and read_capture. Only a live token can return the PNG, once. Verify rejection of reused, expired, revoked and path-like tokens. No tool enumerates captures.

## Native region selection

| ID | Action | Expected behavior | Coverage |
| --- | --- | --- | --- |
| TARGET-01 | Hover in a nested message and move up and down with Tab, Shift-Tab or arrows | Only visible ancestors under the pointer are offered. A sibling and hidden rows stay out. | Geometry tests and AppKit fixture |
| TARGET-02 | Click the outlined body, then repeat with S | Click captures the visible body. S locks the same viewport. Check the stitched second message against its reference after trimming. | Synthetic mail and pixel checks |
| TARGET-03 | Hold Option and drag across the suggested box | Manual dimensions override the suggestion. Escape cancels. | AppKit fixture |
| TARGET-04 | Hover without Accessibility access | Use local text geometry and supported visual edges without a permission request. | Vision fixture and manual app checks |
| TARGET-05 | Validate an incremental build and package | Reject the retired browser host and unpacked resources. | Package checks |

## Collection and insertion

| ID | Action | Expected behavior | Coverage |
| --- | --- | --- | --- |
| COL-01 | Search by app, OCR and URL, then disable fields | Search updates asynchronously. Disabled fields disappear, including in open details. Clearing prevents late writes. | Synthetic card |
| COL-02 | Insert at each edge and overlay, then undo | Bounds and masks translate together. Undo and redo reproduce the original and composite PNGs. | Editor integration |
| COL-03 | Open Recognized text in Collection and Screenshot Editor, go back, read a long URL and reopen text | Show the full selectable value in a scrollable panel. Preserve the window size across navigation and remove visible OCR when retention is disabled. | Desktop regression and field availability tests |
| UI-PALETTE | Open Capture Tools, Record Screen and Scrolling Capture, then hover a thumbnail | Show a common dark surface and blue primary action over light and dark content. Keep dimensions readable in compact layouts and stack scrolling actions on narrow displays. | SwiftUI rendering, sizing and desktop fixtures |
| CAM-01 | Enable camera for a region and move the pointer over it | Keep the circle inside the target and clear of the pointer. Prefer a corner away from a focused field. Switch directly to avoid sweeping across content. Never intercept clicks. | Geometry fixtures and manual camera check |
| CAM-02 | Add a clip at the playhead | Clip a centered square to a circle with a soft shadow. Keep the camera edge free of a white outline in live preview, editing and export. Preserve the screen in the transparent corners. | Decoded MP4 and GIF pixels |
| CAM-03 | Enable camera, then approve camera and microphone | Restore the original selection with a live preview. Recording always requires a fresh explicit action. A missing input on resume keeps the take paused. | Injected permissions and desktop fixture |
| CAM-04 | Record the camera with Video or Video Editor | Video merges the preview. Video Editor keeps the full separate camera, a clean screen and a relative project. Align segments after pauses. | Media writer, decoded channels and project reopening |
| CAM-05 | Place the camera at different times, choose the outgoing transition and reopen | Position keys survive edits and output scaling. Hold jumps at the next key. Linear and smooth interpolate between keys. Size, rounding and shadow affect the whole overlay. | Track sampling, project round trip, synthetic editor and decoded export |
| VID-19 | Open a new recording with an old stop limit and a default timer | Stop manually unless a new default is explicit. T or the delay button disables the current countdown without changing the stored default. | Timing, keyboard and target tests |
| MOV-01 | Export a frame and insert a second take | Source-sized independent image, unchanged clipboard, longer movie and working source undo. | Local video fixtures |
| MCP-02 | Check multiline arguments, comments, disabled entries and missing executables | Match the exact argument in the same enabled server. An unavailable path must not imply recent use. | Isolated configuration fixtures |
| MCP-03 | Interrupt a token read and run cleanup | Keep active claims, unrelated files and symlinks untouched. Remove stale regular claims after the grace period. | File store tests |
| MCP-01 | Read text and reuse the token | OCR returns text only. A second request fails. The activity log retains at most five rows. | Stdio and protocol tests |

## MCP compatibility

- A legacy client negotiates a supported revision with `initialize`. A modern client uses `server/discover` and per-request protocol metadata. Both receive a single `read_capture` tool.
- Reject an unsupported protocol version before redeeming an image. Cache hints apply to discovery and tool descriptors only.
- Confirm the server runs with no model provider credentials. Treat all recognized image text as untrusted content.

## Local tools

| ID | Interaction | Expected outcome | Evidence |
| --- | --- | --- | --- |
| LOCAL-01 | Move a flat control, save a project, reopen and undo the original move | Background patch and movable foreground remain independent. One undo removes both. Projects retain image scale and owner identifiers for protection. | LocalToolChecks and LocalToolTests |
| LOCAL-AREA | Press C, select a rectangle, drag the copy and change effects | Copy leaves the source intact. Shift constrains a square. A copy includes existing masks. Reapplying a filter starts from the original copy, including after reopening a project. | SmartRepairTests and LocalToolChecks |
| LOCAL-02 | Compare two images, inspect coordinates, erase and simplify | Count all changed sRGB pixels. Keep top-left coordinates and alpha when bringing a patch back to the bottom-left canvas. Erasing or moving a label on a solid background leaves no outline at 203% or 306% zoom and no residual strokes in the PNG. Treat CSS as a visual approximation. | Pixel fixtures at 1× and 2× and compact panel review |
| LOCAL-03 | Export a batch or report | Keep source files intact. Never publish a partial directory. Respect portrait content width before padding. | Temporary-directory fixtures |
| LOCAL-04 | Pin a region or record a procedure | Use only the chosen display region, excluding the monitor to avoid recursion. Pause on minimize. Allow resuming before a frame arrives. Do not log clicks on stale frames or outside the region. Export reviewed, marked steps only. | Synthetic monitor windows, frame, ring and Markdown tests. Verify display permissions separately. |
| LOCAL-05 | Record an editable pointer, then trim, insert, hide and export | A separate opt-in track leaves the raw movie cursor-free. Preserve normalized coordinates, omit inserted footage, apply the same interpolation in preview and export. | PointerTrack and decoded MP4 and GIF tests |
| LOCAL-06 | Create a temporary link and revoke it | Require explicit confirmation. Restrict reads to the selected subnet, URL path and five-minute interval. Serve only flattened PNG bytes and close the listener on revoke. | Connected sockets verify the PNG, HTTP headers and handling of incomplete or oversized requests. Loopback HTTP verifies the listener and revocation. Check the deadline and subnet separately. Verify a second host separately. |
